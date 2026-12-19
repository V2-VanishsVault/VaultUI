-- ns.Window: the VaultUI window (internal; ADR-0034, ADR-0040). The frame (a `window` Surface:
-- rounded, framed; ADR-0057), title bar, theme bar (the accent swatch that opens Appearance, then
-- Dark and Light), navigation, developer mode, page registry and page host, open, close, toggle,
-- the saved position and page, refresh, and the named command vaultui.openWindow (plugin API 0.2).
--
-- Nothing is built at load: the window is built the first time it opens, and each page the first
-- time it shows. Pages register with ns.Window.AddPage(spec) from Pages/<Name>.lua.
--
-- Saved account-wide in VaultUIDB.global (DB.Load keeps unknown keys there):
--   developerMode = true                                   (absent when off)
--   window = { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = left, y = top, page = id }
--
-- The window's own code runs through the "VaultUI window" guard; each page's build, refresh and
-- hide run through "VaultUI page <id>", so a failing page never breaks the window. Everything
-- here is our own frames: no Blizzard frame or table is written, no named frame, no template.
-- Escape lives in Core/WindowKeys.lua.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L
local Kit = ns.WindowKit

local Window = {}

local WIDTH, HEIGHT = 880, 580
local TITLE_HEIGHT = 44
local NAV_X, NAV_Y, NAV_WIDTH = 12, 56, 168
local NAV_SEPARATOR_X = 192
local PAGE_X, PAGE_Y, PAGE_WIDTH, PAGE_HEIGHT = 204, 56, 664, 512
local HEADER_HEIGHT = 60
local SWATCH_SIZE = 20 -- the title bar's accent swatch button

local GROUPS = { settings = 1, developer = 2 }

local guard = ns.Errors.NewGuard("VaultUI window")
local owner = { name = "VaultUI window", id = "vaultui", guard = guard }

local specs = {} -- id -> page spec
local records = {} -- id -> page record (built on first show)
local pageGuards = {} -- id -> guard

local frame -- the window, once built
local nav -- the navigation Tabs
local closeButton
local themeBar -- { swatch, mode }
local current -- the current page id
local refused -- the developer page id Open refused, until another page shows

-- ---------------------------------------------------------------------------------------------
-- Saved state
-- ---------------------------------------------------------------------------------------------

local function savedWindow(create)
    if not ns.DB.IsLoaded() then
        return nil
    end
    local global = ns.DB.Global()
    if type(global.window) ~= "table" then
        if not create then
            return nil
        end
        global.window = {}
    end
    return global.window
end

local function centre(window)
    window:ClearAllPoints()
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
end

local function isNumberIn(value, low, high)
    return type(value) == "number" and value >= low and value <= high
end

-- Puts the window at the saved point when it is valid, else in the middle of the screen.
local function restorePosition(window)
    local saved = savedWindow(false)
    if
        saved
        and saved.point == "TOPLEFT"
        and saved.relativePoint == "BOTTOMLEFT"
        and isNumberIn(saved.x, 0, UIParent:GetWidth())
        and isNumberIn(saved.y, 0, UIParent:GetHeight())
    then
        window:ClearAllPoints()
        window:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", saved.x, saved.y)
    else
        centre(window)
    end
end

-- After a drag: stores the top-left corner and anchors the window to exactly that point.
local function savePosition()
    if not frame or not ns.DB.IsLoaded() then
        return
    end
    local left, top = frame:GetLeft(), frame:GetTop()
    if VCL.Secrets.IsSecret(left) or VCL.Secrets.IsSecret(top) then
        return
    end
    if type(left) ~= "number" or type(top) ~= "number" then
        return
    end
    local x, y = math.floor(left + 0.5), math.floor(top + 0.5)
    local saved = savedWindow(true)
    saved.point = "TOPLEFT"
    saved.relativePoint = "BOTTOMLEFT"
    saved.x = x
    saved.y = y
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
end

local function savePage(id)
    local saved = savedWindow(true)
    if saved then
        saved.page = id
    end
end

-- ---------------------------------------------------------------------------------------------
-- Pages
-- ---------------------------------------------------------------------------------------------

--- True when developer pages show: VaultUIDB.global.developerMode is true.
function Window.DeveloperMode()
    return ns.DB.IsLoaded() and ns.DB.Global().developerMode == true
end

local function isVisible(id)
    local spec = type(id) == "string" and specs[id]
    if not spec then
        return false
    end
    return spec.group == "settings" or Window.DeveloperMode()
end

local function sortedGroup(group)
    local out = {}
    for _, spec in pairs(specs) do
        if spec.group == group then
            out[#out + 1] = spec
        end
    end
    table.sort(out, function(a, b)
        local oa, ob = tonumber(a.order) or 0, tonumber(b.order) or 0
        if oa ~= ob then
            return oa < ob
        end
        return a.id < b.id
    end)
    return out
end

--- The page specs in navigation order, developer pages included.
function Window.Pages()
    local out = sortedGroup("settings")
    for _, spec in ipairs(sortedGroup("developer")) do
        out[#out + 1] = spec
    end
    return out
end

-- The navigation's items: settings pages, then (developer mode only) the heading and the
-- developer pages. Fresh tables each call.
local function navItems()
    local items = {}
    for _, spec in ipairs(sortedGroup("settings")) do
        items[#items + 1] = { value = spec.id, label = spec.title or spec.id }
    end
    if Window.DeveloperMode() then
        local developer = sortedGroup("developer")
        if #developer > 0 then
            items[#items + 1] = { heading = L["Developer"] }
            for _, spec in ipairs(developer) do
                items[#items + 1] = { value = spec.id, label = spec.title or spec.id }
            end
        end
    end
    return items
end

-- The page Open shows without a usable pageId: the saved page, else the current one, else
-- appearance, else the first visible page in navigation order.
local function defaultPage()
    local saved = savedWindow(false)
    if saved and isVisible(saved.page) then
        return saved.page
    end
    if isVisible(current) then
        return current
    end
    if isVisible("appearance") then
        return "appearance"
    end
    for _, spec in ipairs(Window.Pages()) do
        if isVisible(spec.id) then
            return spec.id
        end
    end
    return nil
end

--- Registers a page. Errors on a missing id or build, an id that is not lower-case letters and
--- digits, an unknown group, or a duplicate id. A page added after the window is built joins
--- the navigation.
function Window.AddPage(spec)
    if type(spec) ~= "table" then
        error("ns.Window.AddPage: spec must be a table", 2)
    end
    if type(spec.id) ~= "string" or spec.id == "" then
        error("ns.Window.AddPage: the page needs an id", 2)
    end
    if not string.match(spec.id, "^[%l%d]+$") then
        error('ns.Window.AddPage: page id "' .. spec.id .. '" must be lower-case letters and digits', 2)
    end
    if type(spec.build) ~= "function" then
        error('ns.Window.AddPage: page "' .. spec.id .. '" needs a build function', 2)
    end
    if not GROUPS[spec.group] then
        error('ns.Window.AddPage: page "' .. spec.id .. '" has an unknown group "' .. tostring(spec.group) .. '"', 2)
    end
    if specs[spec.id] then
        error('ns.Window.AddPage: a page "' .. spec.id .. '" is already registered', 2)
    end
    specs[spec.id] = spec
    pageGuards[spec.id] = ns.Errors.NewGuard("VaultUI page " .. spec.id)
    if nav then
        nav:SetItems(navItems())
        if current then
            nav:SetValue(current)
        end
    end
end

-- Runs a page's build, refresh or hide through its guard. True when it ran without an error
-- (or the page has no such function).
local function runPage(page, name)
    local fn = page.spec[name]
    if type(fn) ~= "function" then
        return true
    end
    return (pageGuards[page.id]:Call(fn, page))
end

-- Creates the page's frame, header, controls band, separator and body.
local function createRecord(id)
    local spec = specs[id]
    local page = { id = id, spec = spec, kit = Kit, state = {}, built = false, failed = false }
    local pageFrame = CreateFrame("Frame", nil, frame)
    pageFrame:SetPoint("TOPLEFT", frame, "TOPLEFT", PAGE_X, -PAGE_Y)
    pageFrame:SetSize(PAGE_WIDTH, PAGE_HEIGHT)
    pageFrame:Hide()
    page.frame = pageFrame

    local title = VCL.Text(pageFrame, { text = spec.title or id, size = "xl" })
    title:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, 0)
    local description = VCL.Text(pageFrame, {
        text = spec.description or "",
        size = "base",
        tone = "muted",
        width = PAGE_WIDTH,
        maxLines = 2,
    })
    description:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, -24)

    local controlsHeight = tonumber(spec.controlsHeight) or 0
    local controls = CreateFrame("Frame", nil, pageFrame)
    controls:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, -HEADER_HEIGHT)
    controls:SetSize(PAGE_WIDTH, controlsHeight)
    page.controls = controls

    local bodyTop = HEADER_HEIGHT
    if controlsHeight > 0 then
        local separator = VCL.Separator(pageFrame, { length = PAGE_WIDTH })
        separator:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, -(HEADER_HEIGHT + controlsHeight + 8))
        bodyTop = HEADER_HEIGHT + controlsHeight + 16
    end
    local body = VCL.ScrollArea(pageFrame, { width = PAGE_WIDTH, height = PAGE_HEIGHT - bodyTop })
    body:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, -bodyTop)
    page.body = body
    page.content = body:GetContent()

    records[id] = page
    return page
end

local function showFailure(page)
    page.failure =
        Kit.Caption(page.content, L["This page failed to load. Lightning Bug has the details."], Kit.CONTENT_WIDTH)
    page.failure:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, 0)
    page.body:SetContentHeight(40)
end

-- Runs a shown page's hide once: when another page shows or the window hides.
local function deactivate(page)
    if not page or not page.active then
        return
    end
    page.active = false
    if page.built and not page.failed then
        runPage(page, "hide")
    end
end

-- Shows a visible page as Window.ShowPage does, with Refused() returning refusedId (nil clears it)
-- before the page refreshes, so About's refused-page line shows on the open that refused.
local function showPage(id, refusedId)
    if not frame or not isVisible(id) then
        return
    end
    local page = records[id] or createRecord(id)
    if current and current ~= id and records[current] then
        deactivate(records[current])
        records[current].frame:Hide()
    end
    current = id
    refused = refusedId
    page.frame:Show()
    if nav:GetValue() ~= id then
        nav:SetValue(id)
    end
    savePage(id)
    if not frame:IsShown() then
        -- The window is closed (developer mode turned off, say): the page builds or refreshes
        -- when the window opens, so a refresh is never left without its hide.
        return
    end
    page.active = true
    if not page.built then
        page.built = true
        if runPage(page, "build") then
            runPage(page, "refresh")
        else
            page.failed = true
            showFailure(page)
        end
    elseif not page.failed then
        runPage(page, "refresh")
    end
end

--- Shows a visible page, building it on first show, and saves it as the last page. Does nothing
--- for an unknown or hidden id, or before the window is built.
function Window.ShowPage(id)
    showPage(id, nil)
end

local function showDefault()
    local id = defaultPage()
    if id then
        Window.ShowPage(id)
    elseif current and records[current] then
        deactivate(records[current])
        records[current].frame:Hide()
        current = nil
    end
end

--- Turns developer pages on or off for the account. Turning it off while a developer page shows
--- shows About.
function Window.SetDeveloperMode(on)
    if ns.DB.IsLoaded() then
        ns.DB.Global().developerMode = on and true or nil
    end
    if Window.DeveloperMode() then
        refused = nil
    end
    if not nav then
        return
    end
    nav:SetItems(navItems())
    if current and not isVisible(current) then
        if isVisible("about") then
            Window.ShowPage("about")
        else
            showDefault()
        end
    elseif current then
        nav:SetValue(current)
    end
end

--- The developer page id Open last refused (it showed About instead), until another page shows
--- or developer mode turns on.
function Window.Refused()
    return refused
end

-- ---------------------------------------------------------------------------------------------
-- The theme bar
-- ---------------------------------------------------------------------------------------------

local function styleModule()
    local Style = ns.Modules and ns.Modules.Style
    if Style and Style.IsOn() then
        return Style
    end
    return nil
end

local function readThemeBar()
    if not themeBar then
        return
    end
    themeBar.mode:SetDisabled(styleModule() == nil)
    themeBar.mode:SetValue(VCL.GetMode())
end

local function setMode(value)
    local Style = styleModule()
    if Style then
        Style.Set("mode", value)
    end
    Window.Refresh()
end

-- The close icon, the Dark and Light tabs, and the accent swatch (ADR-0057, replacing ADR-0040's
-- previous and next arrows): a click on the swatch opens the Appearance page, where the colors are
-- picked. The swatch is never disabled: the page explains when the Style module is off.
local function buildThemeBar(titleBar)
    local level = titleBar:GetFrameLevel() + 2
    closeButton = VCL.IconButton(titleBar, {
        icon = "x",
        label = L["Close"],
        variant = "ghost",
        size = "sm",
        onClick = function()
            guard:Call(Window.Close)
        end,
    })
    closeButton:SetPoint("RIGHT", titleBar, "RIGHT", -9, 0)

    local mode = VCL.Tabs(titleBar, {
        variant = "segmented",
        size = "sm",
        items = { { value = "dark", label = L["Dark"] }, { value = "light", label = L["Light"] } },
        value = VCL.GetMode(),
        onValueChange = function(_, details)
            guard:Call(setMode, details and details.value)
        end,
    })
    mode:SetPoint("RIGHT", closeButton, "LEFT", -16, 0)

    local swatch = Kit.SwatchButton(titleBar, "$primary", SWATCH_SIZE, {
        tooltip = L["Change colors"],
        onClick = function()
            guard:Call(Window.ShowPage, "appearance")
        end,
    })
    swatch:SetPoint("RIGHT", mode, "LEFT", -12, 0)

    -- Two levels above the title bar, so a click on them never starts a drag.
    for _, widget in ipairs({ closeButton, mode, swatch }) do
        widget:SetFrameLevel(level)
    end
    themeBar = { swatch = swatch, mode = mode }
    readThemeBar()
end

-- ---------------------------------------------------------------------------------------------
-- Building, opening and closing
-- ---------------------------------------------------------------------------------------------

local function onWindowHide()
    if current then
        deactivate(records[current])
    end
end

-- True while open() shows the window: showPage then turns the page on itself.
local opening = false

-- The window became visible without open(): its parent (UIParent, after Alt+Z or a cinematic)
-- was shown again. OnHide turned the current page off, so turn it back on, paired with its hide.
local function onWindowShow()
    if opening then
        return
    end
    local page = current and records[current]
    if page and page.built and not page.failed and not page.active then
        page.active = true
        runPage(page, "refresh")
    end
end

local function build()
    local window = VCL.Surface(UIParent, { variant = "window", width = WIDTH, height = HEIGHT })
    window:Hide()
    window:SetFrameStrata("HIGH")
    window:SetToplevel(true)
    window:SetClampedToScreen(true)
    window:SetMovable(true)
    window:EnableMouse(true)

    local titleBar = CreateFrame("Frame", nil, window)
    titleBar:SetPoint("TOPLEFT", window, "TOPLEFT", 0, 0)
    titleBar:SetSize(WIDTH, TITLE_HEIGHT)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function()
        guard:Call(window.StartMoving, window)
    end)
    titleBar:SetScript("OnDragStop", function()
        guard:Call(window.StopMovingOrSizing, window)
        guard:Call(savePosition)
    end)

    local title = VCL.Text(titleBar, { text = "VaultUI", size = "xl" })
    title:SetPoint("LEFT", titleBar, "LEFT", 16, 0)
    local version = VCL.Text(titleBar, {
        text = string.format(L["version %s, plugin API %d.%d"], ns.VERSION, ns.API_MAJOR, ns.API_MINOR),
        size = "sm",
        tone = "muted",
    })
    version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 0)

    local titleSeparator = VCL.Separator(window, { length = WIDTH })
    titleSeparator:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -TITLE_HEIGHT)

    local navigation = VCL.Tabs(window, {
        orientation = "vertical",
        variant = "nav",
        width = NAV_WIDTH,
        items = navItems(),
        onValueChange = function(_, details)
            guard:Call(Window.ShowPage, details and details.value)
        end,
    })
    navigation:SetPoint("TOPLEFT", window, "TOPLEFT", NAV_X, -NAV_Y)

    local navSeparator = VCL.Separator(window, { orientation = "vertical", length = PAGE_HEIGHT })
    navSeparator:SetPoint("TOPLEFT", window, "TOPLEFT", NAV_SEPARATOR_X, -NAV_Y)

    restorePosition(window)
    -- Our own frame's scripts; Core/WindowKeys.lua hooks OnShow and OnHide after this.
    window:SetScript("OnHide", function()
        guard:Call(onWindowHide)
    end)
    window:HookScript("OnShow", function()
        guard:Call(onWindowShow)
    end)

    frame = window
    nav = navigation
    buildThemeBar(titleBar)
    if ns.WindowKeys then
        ns.WindowKeys.Attach(window, owner)
    end
end

local function open(pageId)
    if not frame then
        build()
    end
    local target, refusedId
    if isVisible(pageId) then
        target = pageId
    elseif type(pageId) == "string" and specs[pageId] and specs[pageId].group == "developer" then
        refusedId = pageId
        target = isVisible("about") and "about" or defaultPage()
    else
        target = defaultPage()
    end
    opening = true
    frame:Show()
    opening = false
    if target then
        showPage(target, refusedId)
    elseif refusedId then
        refused = refusedId
    end
    readThemeBar()
end

--- Builds the window on first use and shows it at a page (section 3.6 of the window spec):
--- pageId when it names a visible page; About when it names a developer page while developer
--- mode is off (Refused() then returns it); otherwise the saved page, else appearance, else the
--- first visible page. Runs through the window's guard; an error is reported, never raised.
--- With a VaultComponentsLib too old for the window (Core/Version.lua), it says so and stays shut.
function Window.Open(pageId)
    if ns.VCL_TOO_OLD then
        ns.Say(
            string.format(
                L["VaultUI needs VaultComponentsLib contract %s or newer (found %s). Update VaultComponentsLib."],
                ns.VCL_CONTRACT,
                ns.VCL_TOO_OLD
            )
        )
        return
    end
    guard:Call(open, pageId)
end

--- Hides the window.
function Window.Close()
    if frame then
        frame:Hide()
    end
end

--- True while the window is shown.
function Window.IsShown()
    return frame ~= nil and frame:IsShown() == true
end

--- Closes the window when it is shown and pageId is nil or already current; otherwise opens it.
--- Returns true when the window ends up shown.
function Window.Toggle(pageId)
    if Window.IsShown() and (pageId == nil or pageId == current) then
        Window.Close()
        return false
    end
    Window.Open(pageId)
    return Window.IsShown()
end

--- When the window is shown: reads the theme bar again, then runs the current page's refresh.
function Window.Refresh()
    if not Window.IsShown() then
        return
    end
    guard:Call(readThemeBar)
    local page = current and records[current]
    if page and page.built and not page.failed then
        runPage(page, "refresh")
    end
end

--- Forgets the saved x and y and centres the window.
function Window.ResetPosition()
    local saved = savedWindow(false)
    if saved then
        saved.x = nil
        saved.y = nil
    end
    if frame then
        centre(frame)
    end
end

--- The current page id, or nil before the first open.
function Window.Current()
    return current
end

--- For specs and pages: the window frame, a page record, the theme bar's widgets
--- ({ swatch, mode }; the swatch is a Kit.SwatchButton), the navigation Tabs and the close button. Nil before
--- they are built.
function Window.Frame()
    return frame
end

function Window.Page(id)
    return records[id]
end

function Window.ThemeBar()
    return themeBar
end

function Window.Navigation()
    return nav
end

function Window.CloseButton()
    return closeButton
end

-- The named command (ADR-0008), since plugin API 0.2. It never closes the window and returns
-- nothing: VCL.RunCommand reports only whether it ran without an error.
VCL.RegisterCommand("vaultui.openWindow", {
    label = L["Open the VaultUI window"],
    description = L["Opens the VaultUI window, at the page args.page names when there is one."],
    run = function(args)
        local page = type(args) == "table" and args.page or nil
        if type(page) ~= "string" then
            page = nil
        end
        Window.Open(page)
    end,
})

ns.Window = Window
