-- ns.Window: the VaultUI window (internal; ADR-0034, ADR-0040). The frame (a `window` Surface:
-- rounded, framed; ADR-0057), title bar, theme bar (the mode Switch), navigation with section
-- links, developer mode, page registry and page host, open, close, toggle, the saved position and
-- page, refresh, and the named command vaultui.openWindow (plugin API 0.2).
-- Since the owner's feedback of 2026-12-19 the mode is the library's icon Switch (a sun when
-- light, a moon when dark), not the Dark and Light tabs, and the title bar's accent swatch is gone
-- (the owner's request of 2026-12-19: Appearance is the sidebar's first item).
-- Since the owner's request of 2026-12-20 the title "VaultUI" draws in the display font (Fredoka
-- by default) and every heading, page titles and the navigation's group heading included, is plain
-- $foreground, not gradient text; the gradient dividers under them stay.
--
-- The window is a card (the owner's request of 2026-12-19; "azure" there means the Accent
-- setting, the theme's $primary, never a fixed color):
--   frame      2 UI units (snapped to whole pixels) of $primary all round, through the Surface's
--              `border` host prop; the window variant's xl radius stays
--   title bar  a gradient from top to bottom, light to dark, in the accent's own palette family
--              (the theme's primary slot; a hex accent is Style's vaultuiaccent), the same in both
--              modes, like vanishs-vault's header band. The regular band is step 45 to step 25
--              with light text (step 95, else 90). Where no light text reads 4.5:1 on every point
--              of it, a bright band with dark text: 65 to 45, else 70 to 50 (text step 05, else
--              10), so bright hues never become a dark, muddy band (the owner's request of
--              2026-12-19: dark text on 45 to 25 never reaches 4.5:1, best 3.95). See TitleBand
--   dividers   glowing accent lines (VCL.Separator's `glow` variant) under the title bar and
--              under a page's controls band; no divider beside the navigation
--   shades     the sidebar shows the window's own $background; the page body, from the sidebar's
--              right edge to the window's, shows $card, the theme's next lighter surface
--   shadow     a dark glow: black, larger and stronger than the 'floating' preset, in both modes
-- The title band and the body shade are layers of the window Surface itself, so its inner mask
-- rounds their outer corners and its style follows the background and the mode with every other
-- widget. The band's steps name the accent's family, so they are worked out again on Open and on
-- Refresh, which every VaultUI control that changes a color calls.
--
-- Nothing is built at load: the window is built the first time it opens, and each page the first
-- time it shows. Pages register with ns.Window.AddPage(spec) from Pages/<Name>.lua.
--
-- Section links (the owner's request of 2026-12-19): a page that declares two or more sections
-- (spec.sections = { { id = "colors", title = L["Colors"] }, ... }) lists their titles under its
-- own navigation item, one level in (a Tabs sub-item, `indent = 1`), with the value
-- "<pageId>#<sectionId>". Only the current page shows its links: with developer pages on, every
-- page's links at once would make the list 1778 units tall against the sidebar's 512 (measured in
-- sections_spec.lua with VaultComponentsLib's Base nav: item 32, sub-item 26, heading 24, gap 3).
-- Even one page's links can pass 512 then (Components: 734), so the list sits in a ScrollArea
-- that keeps the current page and its links in view. A click shows the page (building it if
-- needed) and scrolls its body so the section's heading is at the top, clamped to the scroll
-- range, at once (VCL.ScrollArea has no smooth scrolling, so reduced motion needs nothing more);
-- the list's value stays the page and the link gets the Tabs mark. While the player scrolls (the
-- body's ScrollFrame's OnVerticalScroll, a WoW script we hook on our own frame), the mark moves
-- to the last section whose heading has reached the top (within MARK_SLACK), else the first.
-- Kit.Section(stack, title, caption, sectionId) and Kit.BindSection bind each section's frame.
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
local SIDEBAR_WIDTH = 192 -- the navigation's column; the page body's shade starts here
local PAGE_X, PAGE_Y, PAGE_WIDTH, PAGE_HEIGHT = 204, 56, 664, 512
local HEADER_HEIGHT = 60
-- The navigation's ScrollArea: from y 56 to 12 above the window's bottom, and 12 units wider than
-- the list, so its scroll bar's gutter (always kept free) ends at the sidebar's edge (x 192).
local NAV_HEIGHT = HEIGHT - NAV_Y - 12
local NAV_AREA_WIDTH = NAV_WIDTH + 12

-- Section ids: lower-case letters and digits, hyphens inside. A navigation value joins the page
-- id and the section id with SECTION_SEPARATOR (page ids never contain it).
local SECTION_PATTERN = "^[%l%d][%l%d%-]*$"
local SECTION_SEPARATOR = "#"
-- Old page and section ids that still work (plugin API 0.3; ADR-0088), the one alias table: a key
-- is an old page id or an old "<page>#<section>", the value where it opens now. Open, ShowPage,
-- ShowSection, Toggle, vaultui.openWindow (through Open) and the saved page all read it through
-- Window.Resolve. AddPage refuses an id that is a key here, so no page can shadow an alias. Each
-- entry is listed, with its end of support, in contracts/Deprecations.lua; the Appearance page's
-- old example sections (buttons, sizes, text, surfaces) have no alias: an unknown section opens
-- the page alone.
local ALIASES = {
    motion = { page = "appearance", section = "motion" },
    ["motion#bars"] = { page = "animation", section = "bars" },
    ["motion#presets"] = { page = "animation", section = "presets" },
    ["motion#bar-textures"] = { page = "animation", section = "bar-textures" },
    ["motion#glows"] = { page = "animation", section = "glows" },
}
-- A heading this close below the top of the body already counts as at the top (a heading's
-- height): the mark moves to it as it arrives.
local MARK_SLACK = 24
-- VaultComponentsLib Base's nav heights (contract 0.8): an item, a sub-item, a heading, the gap.
-- Only for keeping the current page in view; scaled by the list's real height, so another style's
-- sizes are near enough.
local NAV_ITEM, NAV_SUB, NAV_HEADING, NAV_GAP = 32, 26, 24, 3
-- The group heading's divider: its top this far below the heading row's top, so the 2-unit line
-- ends at the row's bottom (the xl words, about 17 units, are centred in the 24-unit row).
local NAV_DIVIDER_Y = NAV_HEADING - 2

local GROUPS = { settings = 1, developer = 2 }

-- The window's frame: 2 UI units snapped to whole physical pixels (Paint.FrameWidth's units form),
-- in the accent.
local WINDOW_BORDER = { width = { units = 2 }, color = "$primary" }

-- The dark glow. Merged field by field over the window variant's 'floating' preset (blur 18,
-- offsetY 6, spread -3, 24% in light mode, $shadow in dark mode), every field replaced:
--   blur 36      twice as wide, so the glow reaches well past the frame on every side
--   offsetY 10   still lit from above, so the window reads as raised, not as a hole
--   spread 4     a positive spread puts the glow on the top edge too (10 down, 4 out, 36 of blur)
--   black/60     the backdrop is the game world, often bright and busy, not a light page, so a
--                strong black reads in both modes; a colored glow is not wanted
-- The library leaves the middle of a shadow out and shrinks its corners only for a box smaller
-- than 2 x blur (72 units); the window is far larger, so all eight pieces keep their full size.
-- The shadow is textures on the window outside its rectangle: clamping to the screen and dragging
-- use the window's own rectangle and are unchanged.
local WINDOW_SHADOW = { offsetX = 0, offsetY = 10, blur = 36, spread = 4, color = "black/60" }

-- The title band (vanishs-vault's header band, in the accent's family): BAND_TRIES in order, each a
-- band (top and bottom steps) and its text steps; the first text that reads at TITLE_CONTRAST on
-- every point of its band wins. `dark` marks dark text on a bright band.
-- When none reads (coral, of the 30 V2 families: 4.41:1 at best on 45 to 25), the old rule: the
-- light band moves down BAND_SHIFT steps at a time (the bottom never below BAND_FLOOR), with the
-- light text steps, down to a top of BAND_LOWEST_TOP. That keeps such a family nearest the regular
-- band (the agent's choice of 2026-12-19, reversible).
local BAND_TOP, BAND_BOTTOM = 45, 25
local BAND_TEXT_STEPS = { 95, 90 }
local BAND_TRIES = {
    { top = BAND_TOP, bottom = BAND_BOTTOM, text = BAND_TEXT_STEPS },
    { top = 65, bottom = 45, text = { 5, 10 }, dark = true },
    { top = 70, bottom = 50, text = { 5, 10 }, dark = true },
}
local BAND_SHIFT = 5
local BAND_FLOOR = 10
local BAND_LOWEST_TOP = 25
local TITLE_CONTRAST = 4.5
local BAND_SAMPLES = 32 -- points checked along the band (the GPU blends the two ends in sRGB)

-- Before a family is known (and for one TitleBand cannot read): the theme's own accent fills.
local FALLBACK_BAND = { from = "$primary", to = "$primary-pressed", text = "$primary-foreground" }

-- A linear gradient from `top` (at the top) to `bottom`: CSS 180 degrees is "to bottom".
local function bandGradient(top, bottom)
    return { kind = "linear", angle = 180, stops = { { top, 0 }, { bottom, 1 } } }
end

-- Layers of the window Surface, above its $background fill and under its inner mask (insets in
-- UI units from the window's outer edge: left, top, right, bottom; the mask trims them to the
-- inside of the frame and rounds the corners they reach). Fresh tables each call.
local function windowLayers(top, bottom)
    return {
        { inset = { 0, 0, 0, HEIGHT - TITLE_HEIGHT }, gradient = bandGradient(top, bottom) }, -- the title band
        { inset = { SIDEBAR_WIDTH, TITLE_HEIGHT, 0, 0 }, color = "$card" }, -- the page body's shade
    }
end

-- The navigation's group headings ("Developer"). Two type-scale steps above a tab label (base,
-- 12 units): xl, 17 units, the size of a page title and of every heading (VCL.Text's heading
-- variant), so the group reads as a heading over its tabs and still fits the Tabs heading row
-- (24 units). The display font token: VaultUI's heading font (the fontDisplay setting, ADR-0046).
-- Plain words in $foreground, as every heading (the owner's request of 2026-12-20: "Remove the
-- gradient from the headings. White/Black should do fine"); $foreground meets 4.5:1 on the
-- sidebar's $background by the theme's contrast rules. Base's heading part is muted.
local HEADING_PARTS = { heading = { fontSize = "xl", font = "display", color = "$foreground" } }

-- The selected navigation item's background (the owner's request of 2026-12-19: "use the heading
-- gradient as a background for the selected settings page ... with a black stop at the right end
-- so the background fades to black"): left to right, the accent, secondary and tertiary colors
-- (the headings' gradient then; the headings are plain since 2026-12-20), then black from
-- 85% on, under the label, in both modes. Tabs' selectedGradient (VaultComponentsLib, since
-- contract 0.8) replaces the selected wash and its $primary indicator bar; the mark on a section
-- link stays. The library picks the label's color (white or near-black) so it reads 4.5:1 on every
-- point, and darkens the colored stops in OKLCH until white does when neither reads.
local NAV_SELECTED_STOPS = {
    { "$primary", 0 },
    { "$secondary", 0.4 },
    { "$tertiary", 0.7 },
    { "#000000", 0.85 },
    { "#000000", 1 },
}

local guard = ns.Errors.NewGuard("VaultUI window")
local owner = { name = "VaultUI window", id = "vaultui", guard = guard }

local specs = {} -- id -> page spec
local checkSections -- defined beside AddPage
local updateMark -- defined beside createRecord
local records = {} -- id -> page record (built on first show)
local pageGuards = {} -- id -> guard

local frame -- the window, once built
local nav -- the navigation Tabs
local navDivider -- the gradient divider under the navigation's group heading, once made
local navArea -- the ScrollArea that holds them
local navSignature -- the items the navigation shows now, as one string (refreshNav)
local closeButton
local themeBar -- { mode }
local chrome -- { titleBar, title, version, titleSeparator, titleBand, bodyShade }
local band -- the title band now: { family, top, bottom, text } (refs), see readTitleBand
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

--- Splits a navigation value: "appearance#colors" gives "appearance", "colors"; a page id gives
--- the id and nil. Nil for anything that is not a string.
function Window.SplitValue(value)
    if type(value) ~= "string" then
        return nil, nil
    end
    local pageId, sectionId = string.match(value, "^([^#]+)#(.+)$")
    if pageId then
        return pageId, sectionId
    end
    return value, nil
end

local function sectionValue(pageId, sectionId)
    return pageId .. SECTION_SEPARATOR .. sectionId
end

--- Where a page id (or "<pageId>#<sectionId>") and an optional section id open now: the old ids
--- in the alias table give their new page and section; anything else comes back as it was, the
--- joined form split. An old "<page>#<section>" is looked up first, then the old page alone,
--- whose section applies only when the caller gave none. Returns pageId, sectionId (either may be
--- nil; a non-string pageId gives nil).
function Window.Resolve(pageId, sectionId)
    local plainId, joined = Window.SplitValue(pageId)
    if type(sectionId) ~= "string" then
        sectionId = joined
    end
    if plainId == nil then
        return nil, sectionId
    end
    if sectionId then
        local alias = ALIASES[sectionValue(plainId, sectionId)]
        if alias then
            return alias.page, alias.section
        end
    end
    local alias = ALIASES[plainId]
    if alias then
        return alias.page, sectionId or alias.section
    end
    return plainId, sectionId
end

-- A page's sections when it has two or more (the ones that get links), else nil.
local function linkedSections(spec)
    local sections = spec and spec.sections
    if type(sections) == "table" and #sections >= 2 then
        return sections
    end
    return nil
end

-- A page's item and, for the current page, its section links one level in.
local function addPageItems(items, spec)
    items[#items + 1] = { value = spec.id, label = spec.title or spec.id }
    local sections = spec.id == current and linkedSections(spec)
    if not sections then
        return
    end
    for _, section in ipairs(sections) do
        items[#items + 1] = { value = sectionValue(spec.id, section.id), label = section.title, indent = 1 }
    end
end

-- The navigation's items: settings pages, then (developer mode only) the heading and the
-- developer pages, the current page followed by its section links. Fresh tables each call. A
-- heading item's `heading` is its plain words (HEADING_PARTS colors them).
local function navItems()
    local items = {}
    for _, spec in ipairs(sortedGroup("settings")) do
        addPageItems(items, spec)
    end
    if Window.DeveloperMode() then
        local developer = sortedGroup("developer")
        if #developer > 0 then
            items[#items + 1] = { heading = L["Developer"] }
            for _, spec in ipairs(developer) do
                addPageItems(items, spec)
            end
        end
    end
    return items
end

-- The items as one string, to set them only when something shows differently.
local function itemsSignature(items)
    local parts = {}
    for i, item in ipairs(items) do
        parts[i] = table.concat({
            tostring(item.value),
            tostring(item.label),
            tostring(item.heading),
            tostring(item.indent or 0),
        }, "\001")
    end
    return table.concat(parts, "\002")
end

-- Scrolls the navigation so the current page's item and its links are in view. The rows' places
-- come from Base's heights, scaled to the list's real height.
local function keepCurrentInView()
    if not nav or not navArea or not current then
        return
    end
    local y, top, bottom = 0, nil, nil
    for i, item in ipairs(nav:GetProp("items") or {}) do
        local height = NAV_ITEM
        if item.heading then
            height = NAV_HEADING
        elseif item.indent == 1 then
            height = NAV_SUB
        end
        if i > 1 then
            y = y + NAV_GAP
        end
        if not item.heading and Window.SplitValue(item.value) == current then
            top = top or y
            bottom = y + height
        end
        y = y + height
    end
    if not top or y <= 0 then
        return
    end
    local real = nav:GetHeight()
    local scale = (type(real) == "number" and real > 0) and real / y or 1
    top, bottom = top * scale, bottom * scale
    local scroll = navArea:GetScroll()
    if top < scroll then
        navArea:SetScroll(top)
    elseif bottom > scroll + NAV_HEIGHT then
        navArea:SetScroll(math.min(top, bottom - NAV_HEIGHT))
    end
end

-- The divider under the navigation's group heading ("Developer"; the owner's request of
-- 2026-12-19: a divider under every heading). The heading is a font string inside the Tabs, not a
-- VCL.Text, so it gets no divider of its own: this is the same gradient Separator (black, $primary,
-- $secondary, $tertiary, black; in light mode its ends take `on`, the sidebar's $background), from
-- the list's left edge to the sidebar's (NAV_AREA_WIDTH). It is anchored to the heading itself, so
-- it moves and scrolls with it; the x offset comes from the heading's own anchor in the Tabs
-- (tabs.vcl.headings is VaultComponentsLib's internal list, read only). Hidden with the heading.
local function placeNavDivider()
    if not nav then
        return
    end
    local headings = nav.vcl and nav.vcl.headings
    local heading = type(headings) == "table" and headings[1] or nil
    if not heading or not heading:IsShown() then
        if navDivider then
            navDivider:Hide()
        end
        return
    end
    local _, _, _, x = heading:GetPoint(1)
    if VCL.Secrets.IsSecret(x) or type(x) ~= "number" then
        x = 0
    end
    if not navDivider then
        navDivider = VCL.Separator(nav, {
            variant = "gradient",
            orientation = "horizontal",
            length = NAV_AREA_WIDTH,
            on = "$background",
        })
    end
    navDivider:ClearAllPoints()
    navDivider:SetPoint("TOPLEFT", heading, "TOPLEFT", -x, -NAV_DIVIDER_Y)
    navDivider:Show()
end

-- Sets the navigation's items when what it shows changed (a page added, developer mode, the
-- current page and so its links), then its value and the list's height.
local function refreshNav()
    if not nav then
        return
    end
    local items = navItems()
    local signature = itemsSignature(items)
    if signature ~= navSignature then
        navSignature = signature
        nav:SetItems(items)
        navArea:SetContentHeight(nav:GetHeight())
        placeNavDivider()
    end
    if current and nav:GetValue() ~= current then
        nav:SetValue(current)
    end
end

-- The page Open shows without a usable pageId: the saved page, else the current one, else
-- appearance, else the first visible page in navigation order.
local function defaultPage()
    local saved = savedWindow(false)
    -- A page saved by an older build may have an old id: it reopens where that id leads now.
    local savedPage = saved and Window.Resolve(saved.page)
    if savedPage and isVisible(savedPage) then
        return savedPage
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

-- Why spec.sections is not usable, or nil: a list of { id, title }, ids matching SECTION_PATTERN
-- and unique, titles non-empty strings.
checkSections = function(sections)
    if type(sections) ~= "table" then
        return "sections must be a list"
    end
    local seen = {}
    for i, section in ipairs(sections) do
        if type(section) ~= "table" then
            return "section " .. i .. " must be a table"
        end
        if type(section.id) ~= "string" or not string.match(section.id, SECTION_PATTERN) then
            return "section " .. i .. " needs an id of lower-case letters, digits and hyphens"
        end
        if seen[section.id] then
            return 'section id "' .. section.id .. '" is used twice'
        end
        seen[section.id] = true
        if type(section.title) ~= "string" or section.title == "" then
            return 'section "' .. section.id .. '" needs a title'
        end
    end
    return nil
end

--- Registers a page. Errors on a missing id or build, an id that is not lower-case letters and
--- digits, an unknown group, a duplicate id, or bad sections. spec.sections (optional) lists the
--- page's sections in order, { { id = "colors", title = L["Colors"] }, ... }; with two or more
--- they get links under the page's item while it is current, and the page binds each one's frame
--- in build with Kit.Section(stack, title, caption, sectionId) or Kit.BindSection. Section ids
--- matter like page ids (plugin API 0.3). An id that is an old page id in the alias table is
--- refused too: it opens another page. A page added after the window is built joins the
--- navigation.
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
    if ALIASES[spec.id] then
        error('ns.Window.AddPage: page id "' .. spec.id .. '" is an old id that opens another page', 2)
    end
    if spec.sections ~= nil then
        local problem = checkSections(spec.sections)
        if problem then
            error('ns.Window.AddPage: page "' .. spec.id .. '": ' .. problem, 2)
        end
    end
    specs[spec.id] = spec
    pageGuards[spec.id] = ns.Errors.NewGuard("VaultUI page " .. spec.id)
    refreshNav()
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

-- How far `region`'s top is below the top of the page's content, or nil: the TOPLEFT offsets from
-- it up to the content (a stack anchors every child that way), else the game's measured tops.
local function sectionOffset(page, region)
    local offset, node, depth = 0, region, 0
    while node and node ~= page.content and depth < 8 do
        local point, relativeTo, relativePoint, _, y = node:GetPoint(1)
        if VCL.Secrets.IsSecret(y) or point ~= "TOPLEFT" or relativePoint ~= "TOPLEFT" or type(y) ~= "number" then
            node = nil
        else
            offset = offset - y
            node = relativeTo
        end
        depth = depth + 1
    end
    if node == page.content then
        return offset
    end
    local top, own = page.content:GetTop(), region:GetTop()
    if VCL.Secrets.IsSecret(top) or VCL.Secrets.IsSecret(own) then
        return nil
    end
    if type(top) == "number" and type(own) == "number" then
        return top - own
    end
    return nil
end

-- The section in view: the one the player last clicked while the body has not moved since, else
-- the last whose heading has reached the top (within MARK_SLACK), else the first. Nil for a page
-- without links.
local function sectionInView(page)
    local sections = linkedSections(page.spec)
    if not sections then
        return nil
    end
    local scroll = page.body:GetScroll()
    local pin = page.pin
    if pin and math.abs(scroll - pin.scroll) < 0.5 then
        return pin.section
    end
    page.pin = nil
    local passed, passedAt, first, firstAt
    for _, section in ipairs(sections) do
        local region = Kit.SectionFrame(page.content, section.id)
        local at = region and region:IsShown() and sectionOffset(page, region)
        if at then
            if at <= scroll + MARK_SLACK and (not passedAt or at >= passedAt) then
                passed, passedAt = section.id, at
            end
            if not firstAt or at < firstAt then
                first, firstAt = section.id, at
            end
        end
    end
    return passed or first
end

-- Marks the current page's section in view in the navigation (none for a page without links).
updateMark = function(page)
    if not nav or not nav.SetMarked or not page or current ~= page.id then
        return
    end
    local section = page.active and page.built and not page.failed and sectionInView(page) or nil
    local value = section and sectionValue(page.id, section) or nil
    if nav:GetMarked() ~= value then
        nav:SetMarked(value)
    end
end

-- Scrolls a shown page's body so the section's heading is at the top (clamped by the
-- ScrollArea), at once, and marks it. False when the page has no such section bound.
local function scrollToSection(page, sectionId)
    if not page or not page.active or not page.built or page.failed or type(sectionId) ~= "string" then
        return false
    end
    local region = Kit.SectionFrame(page.content, sectionId)
    local at = region and sectionOffset(page, region)
    if not at then
        return false
    end
    -- At once, with or without reduced motion: VCL.ScrollArea has no smooth scrolling to turn off.
    page.body:SetScroll(at)
    page.pin = { section = sectionId, scroll = page.body:GetScroll() }
    updateMark(page)
    return true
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

    -- A heading (xl, the display font, plain $foreground) on the $card body, its divider across
    -- the page (PAGE_WIDTH). In the game the title and its divider take about 22 units (17 + a 3-unit
    -- gap + 2), so the description at 24 stays clear.
    local title = Kit.Heading(pageFrame, spec.title or id, "$card", PAGE_WIDTH)
    title:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, 0)
    page.title = title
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
        local separator = VCL.Separator(pageFrame, { variant = "glow", length = PAGE_WIDTH })
        separator:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, -(HEADER_HEIGHT + controlsHeight + 8))
        page.separator = separator
        bodyTop = HEADER_HEIGHT + controlsHeight + 16
    end
    local body = VCL.ScrollArea(pageFrame, { width = PAGE_WIDTH, height = PAGE_HEIGHT - bodyTop })
    body:SetPoint("TOPLEFT", pageFrame, "TOPLEFT", 0, -bodyTop)
    page.body = body
    page.content = body:GetContent()
    -- Kit.Section and Kit.BindSection on anything inside the content bind to this page.
    Kit.SectionHost(page.content)

    -- The section in view follows the player's scrolling. VCL.ScrollArea has no scroll callback
    -- (contract 0.8), so hook the WoW script on its ScrollFrame, the content's parent: our own
    -- frame (the library's, inside our window), never a Blizzard one. No OnUpdate.
    local scroller = linkedSections(spec) and page.content:GetParent()
    if scroller and scroller.HookScript then
        scroller:HookScript("OnVerticalScroll", function()
            guard:Call(updateMark, page)
        end)
    end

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
    refreshNav()
    keepCurrentInView()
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
    updateMark(page)
end

--- Shows a visible page, building it on first show, and saves it as the last page. Does nothing
--- for an unknown or hidden id, or before the window is built. An old id (Window.Resolve) shows
--- the page it leads to, scrolled to its section when it names one.
function Window.ShowPage(id)
    local pageId, sectionId = Window.Resolve(id)
    if sectionId then
        Window.ShowSection(pageId, sectionId)
        return
    end
    showPage(pageId, nil)
end

--- Shows a visible page (as ShowPage) and scrolls its body so the section's heading is at the
--- top, clamped to the scroll range. True when it scrolled; false for an unknown or hidden page,
--- a section the page has not bound, or while the window is closed.
function Window.ShowSection(pageId, sectionId)
    pageId, sectionId = Window.Resolve(pageId, sectionId)
    if not frame or not isVisible(pageId) then
        return false
    end
    showPage(pageId, nil)
    return scrollToSection(records[pageId], sectionId)
end

-- A navigation click: a page, or a section link.
local function navigate(value)
    local pageId, sectionId = Window.SplitValue(value)
    if sectionId then
        Window.ShowSection(pageId, sectionId)
    else
        Window.ShowPage(pageId)
    end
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
    refreshNav()
    if current and not isVisible(current) then
        if isVisible("about") then
            Window.ShowPage("about")
        else
            showDefault()
        end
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

-- The lowest contrast of text `t` against any point of the sRGB blend from `a` to `b` (each
-- { r, g, b }): the GPU blends SetGradient's two colors in sRGB.
local function lowestOnBand(t, a, b)
    local Color = VCL.Color
    local lowest = math.huge
    for i = 0, BAND_SAMPLES do
        local k = i / BAND_SAMPLES
        local c = Color.Contrast(
            t[1],
            t[2],
            t[3],
            a[1] + (b[1] - a[1]) * k,
            a[2] + (b[2] - a[2]) * k,
            a[3] + (b[3] - a[3]) * k
        )
        if c < lowest then
            lowest = c
        end
    end
    return lowest
end

-- A palette reference for a family's step: "gold-05", "azure-45".
local function stepRef(family, step)
    return string.format("%s-%02d", family, step)
end

local function stepColor(family, step)
    local r, g, b = VCL.Palette.Get(stepRef(family, step))
    if not r then
        return nil
    end
    return { r, g, b }
end

-- The first of `steps` that reads at TITLE_CONTRAST on every point of the band from `top` to
-- `bottom` (step numbers) of `family`, or nil.
local function readableText(family, top, bottom, steps)
    local from, to = stepColor(family, top), stepColor(family, bottom)
    if not from or not to then
        return nil
    end
    for _, textStep in ipairs(steps) do
        local text = stepColor(family, textStep)
        if text and lowestOnBand(text, from, to) >= TITLE_CONTRAST then
            return textStep
        end
    end
    return nil
end

--- The title band for a palette family: { top, bottom, text, dark } (step numbers; `dark` is true
--- for dark text on a bright band), or nil for a family the palette does not know. The first of
--- BAND_TRIES whose text reads at TITLE_CONTRAST on every point of its band: 45 to 25 with light
--- text (95, 90), 65 to 45 with dark text (05, 10), 70 to 50 with dark text (05, 10). Else the light
--- band moves down BAND_SHIFT steps at a time (bottom at least BAND_FLOOR) with the light text
--- steps; a family where nothing reads gets the darkest light band and the lightest text step. For
--- specs and the window.
function Window.TitleBand(family)
    if type(family) ~= "string" or not stepColor(family, BAND_TOP) then
        return nil
    end
    for _, try in ipairs(BAND_TRIES) do
        local text = readableText(family, try.top, try.bottom, try.text)
        if text then
            return { top = try.top, bottom = try.bottom, text = text, dark = try.dark == true }
        end
    end
    local top, bottom = BAND_TOP - BAND_SHIFT, math.max(BAND_FLOOR, BAND_BOTTOM - BAND_SHIFT)
    while true do
        local text = readableText(family, top, bottom, BAND_TEXT_STEPS)
        if text then
            return { top = top, bottom = bottom, text = text, dark = false }
        end
        if top - BAND_SHIFT < BAND_LOWEST_TOP then
            return { top = top, bottom = bottom, text = BAND_TEXT_STEPS[1], dark = false }
        end
        top = top - BAND_SHIFT
        bottom = math.max(BAND_FLOOR, bottom - BAND_SHIFT)
    end
end

-- The accent's palette family: the family of the active style's $primary ("azure-65" gives
-- "azure"; a hex accent gives Style's "vaultuiaccent"), or nil.
local function accentFamily()
    local ok, resolved = pcall(VCL.ResolveStyle, VCL.GetGlobalStyle() or "Base", "Surface", {})
    local color = ok and type(resolved) == "table" and type(resolved.tokens) == "table" and resolved.tokens.color
    local primary = type(color) == "table" and color.primary or nil
    if type(primary) ~= "string" then
        return nil
    end
    return string.match(primary, "^(.+)%-%d+$")
end

-- The band's color references for the accent now: { family, top, bottom, text }.
local function currentBand()
    local family = accentFamily()
    local steps = family and Window.TitleBand(family)
    if not steps then
        return { top = FALLBACK_BAND.from, bottom = FALLBACK_BAND.to, text = FALLBACK_BAND.text }
    end
    return {
        family = family,
        top = stepRef(family, steps.top),
        bottom = stepRef(family, steps.bottom),
        text = stepRef(family, steps.text),
        dark = steps.dark,
    }
end

-- The mode Switch's look for the band now. On a bright band (dark text) the Switch's well, in the
-- secondary family, can sit near the band's own lightness (1.9:1 measured), so its frame takes the
-- band's text color, which reads 4.5:1 on every point of the band; `parts` replaces the recipe's
-- frame in every state (checked included). On a light-text band the well and the thumb read (4.1:1
-- at worst) and the Switch keeps its own look.
local function paintModeFrame()
    local mode = themeBar and themeBar.mode
    if not mode or not band then
        return
    end
    local parts = {}
    if band.dark then
        parts = { track = { frame = { width = "DEFAULT", color = band.text } } }
    end
    mode:SetProps({ parts = parts })
end

-- The title's parts for the band's text color: the display font token, VaultUI's heading font
-- (the owner's request of 2026-12-20: "The AddOn Title in the header should be using Fredoka";
-- the Style module's fontDisplay, Fredoka SemiBold by default, the game font on ruRU, koKR, zhCN
-- and zhTW). Every repaint passes the font again, so a new color never drops it.
local function titleParts(color)
    return { text = { color = color, font = "display" } }
end

-- The version's parts: the band's text color in the body font.
local function versionParts(color)
    return { text = { color = color } }
end

-- Paints the band, the title and the version for the accent now. Only what
-- changed is set again. A hex accent keeps the name vaultuiaccent when its hex changes: the
-- window Surface repaints those references itself; only a change of step needs this.
local function readTitleBand()
    if not frame then
        return
    end
    local now = currentBand()
    if band and band.top == now.top and band.bottom == now.bottom and band.text == now.text then
        return
    end
    if not band or band.top ~= now.top or band.bottom ~= now.bottom then
        frame:SetProps({ parts = { root = { layers = windowLayers(now.top, now.bottom) } } })
    end
    if not band or band.text ~= now.text then
        chrome.title:SetProps({ parts = titleParts(now.text) })
        chrome.version:SetProps({ parts = versionParts(now.text) })
    end
    band = now
    paintModeFrame()
end

local function readThemeBar()
    if not themeBar then
        return
    end
    local mode = themeBar.mode
    mode:SetDisabled(styleModule() == nil)
    -- SetChecked ends a slide at once: set it only when the mode changed elsewhere.
    local dark = VCL.GetMode() == "dark"
    if mode:GetChecked() ~= dark then
        mode:SetChecked(dark)
    end
end

local function setMode(value)
    local Style = styleModule()
    if Style then
        Style.Set("mode", value)
    end
    Window.Refresh()
end

-- The close icon and the mode switch, both vertically centred on the bar at its right edge. The
-- accent swatch that opened Appearance (ADR-0057) is gone: the owner's request of 2026-12-19 found
-- it unnecessary, as Appearance is the sidebar's first item.
local function buildThemeBar(titleBar)
    local level = titleBar:GetFrameLevel() + 2
    -- outline-neutral: an opaque field face, so its icon reads on its own face whatever the band.
    closeButton = VCL.IconButton(titleBar, {
        icon = "x",
        label = L["Close"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            guard:Call(Window.Close)
        end,
    })
    closeButton:SetPoint("RIGHT", titleBar, "RIGHT", -9, 0)

    -- vanishs-vault's mode toggle (the owner's feedback of 2026-12-19: the Dark and Light tabs were
    -- unreadable on the band): the library's icon Switch on the secondary well, 21 units high,
    -- vertically centred on the bar like the close icon. Checked is dark: the thumb shows a moon,
    -- the well the sun; unchecked the other way round.
    local mode = VCL.Switch(titleBar, {
        size = "lg",
        tone = "secondary",
        onIcon = "moon",
        offIcon = "sun",
        checked = VCL.GetMode() == "dark",
        onCheckedChange = function(_, details)
            guard:Call(setMode, details and details.checked and "dark" or "light")
        end,
    })
    mode:SetPoint("RIGHT", closeButton, "LEFT", -16, 0)

    -- Two levels above the title bar, so a click on them never starts a drag.
    for _, widget in ipairs({ closeButton, mode }) do
        widget:SetFrameLevel(level)
    end
    themeBar = { mode = mode }
    paintModeFrame()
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
    band = currentBand()
    local window = VCL.Surface(UIParent, {
        variant = "window",
        width = WIDTH,
        height = HEIGHT,
        border = WINDOW_BORDER,
        shadow = WINDOW_SHADOW,
        parts = { root = { layers = windowLayers(band.top, band.bottom) } },
    })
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

    -- Both in the band's text step: the muted tone is for the window's surfaces, not the accent.
    -- The title is xl in the display font (titleParts), not a heading: no divider on the band.
    local title = VCL.Text(titleBar, { text = "VaultUI", size = "xl", parts = titleParts(band.text) })
    title:SetPoint("LEFT", titleBar, "LEFT", 16, 0)
    local version = VCL.Text(titleBar, {
        text = string.format(L["version %s, plugin API %d.%d"], ns.VERSION, ns.API_MAJOR, ns.API_MINOR),
        size = "sm",
        parts = versionParts(band.text),
    })
    version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 8, 0)

    local titleSeparator = VCL.Separator(window, { variant = "glow", length = WIDTH })
    titleSeparator:SetPoint("TOPLEFT", window, "TOPLEFT", 0, -TITLE_HEIGHT)

    -- The navigation scrolls when it is taller than the sidebar (developer pages and a page's
    -- section links); its bar shows only then, and only while the pointer is over the sidebar or the
    -- wheel scrolls it (the owner, 2026-12-19: "Hide the sidebar scroll bar unless hovering").
    local area = VCL.ScrollArea(window, { width = NAV_AREA_WIDTH, height = NAV_HEIGHT, scrollbar = "hover" })
    area:SetPoint("TOPLEFT", window, "TOPLEFT", NAV_X, -NAV_Y)
    local items = navItems()
    local navigation = VCL.Tabs(area:GetContent(), {
        orientation = "vertical",
        variant = "nav",
        width = NAV_WIDTH,
        items = items,
        parts = HEADING_PARTS,
        selectedGradient = NAV_SELECTED_STOPS,
        onValueChange = function(_, details)
            guard:Call(navigate, details and details.value)
        end,
    })
    navigation:SetPoint("TOPLEFT", area:GetContent(), "TOPLEFT", 0, 0)
    area:SetContentHeight(navigation:GetHeight())
    navSignature = itemsSignature(items)
    -- No divider beside the navigation: the body's lighter shade marks the edge.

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
    navArea = area
    placeNavDivider()
    local layers = window.vcl.box and window.vcl.box.layers or {}
    chrome = {
        titleBar = titleBar,
        title = title,
        version = version,
        titleSeparator = titleSeparator,
        titleBand = layers[1],
        bodyShade = layers[2],
    }
    buildThemeBar(titleBar)
    if ns.WindowKeys then
        ns.WindowKeys.Attach(window, owner)
    end
end

local function open(pageId, sectionId)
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
    readTitleBand()
    readThemeBar()
    refreshNav()
    if sectionId and target == pageId then
        scrollToSection(records[target], sectionId)
    end
end

--- Builds the window on first use and shows it at a page (section 3.6 of the window spec):
--- pageId when it names a visible page; About when it names a developer page while developer
--- mode is off (Refused() then returns it); otherwise the saved page, else appearance, else the
--- first visible page. Runs through the window's guard; an error is reported, never raised.
--- sectionId (or a pageId of the form "<pageId>#<sectionId>") then scrolls that page to the
--- section, when that page is the one shown. Old ids open where Window.Resolve leads.
--- With a VaultComponentsLib too old for the window (Core/Version.lua), it says so and stays shut.
function Window.Open(pageId, sectionId)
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
    if type(sectionId) ~= "string" then
        sectionId = nil
    end
    local plainId
    plainId, sectionId = Window.Resolve(pageId, sectionId)
    guard:Call(open, plainId, sectionId)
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

--- Closes the window when it is shown and pageId is nil or already current (an old id counts as
--- the page it leads to); otherwise opens it. Returns true when the window ends up shown.
function Window.Toggle(pageId)
    local resolved = Window.Resolve(pageId)
    if Window.IsShown() and (pageId == nil or resolved == current) then
        Window.Close()
        return false
    end
    Window.Open(pageId)
    return Window.IsShown()
end

--- When the window is shown: paints the title band for the accent again, reads the theme bar
--- again, sets the navigation's items again when they changed, then runs
--- the current page's refresh and marks its section in view.
function Window.Refresh()
    if not Window.IsShown() then
        return
    end
    guard:Call(readTitleBand)
    guard:Call(readThemeBar)
    guard:Call(refreshNav)
    local page = current and records[current]
    if page and page.built and not page.failed then
        runPage(page, "refresh")
        guard:Call(updateMark, page)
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

--- For specs and pages: the window frame, a page record, the theme bar's widgets ({ mode }; the
--- accent swatch is gone, so `swatch` is always nil), the navigation Tabs and the close button.
--- Nil before they are built.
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

--- For specs: the gradient Separator under the navigation's group heading, or nil before a heading
--- has shown.
function Window.NavigationDivider()
    return navDivider
end

--- For specs: the ScrollArea that holds the navigation, or nil before the build.
function Window.NavigationArea()
    return navArea
end

function Window.CloseButton()
    return closeButton
end

--- For specs: the window's chrome, { titleBar, title, version, titleSeparator, titleBand,
--- bodyShade } (the last two are the window Surface's layer textures), or nil before the build.
function Window.Chrome()
    return chrome
end

-- The named command (ADR-0008), since plugin API 0.2. It never closes the window and returns
-- nothing: VCL.RunCommand reports only whether it ran without an error.
VCL.RegisterCommand("vaultui.openWindow", {
    label = L["Open the VaultUI window"],
    description = L["Opens the VaultUI window, at the page args.page names when there is one."],
    -- args.page: a page id, or "<pageId>#<sectionId>"; args.section: a section id of that page.
    run = function(args)
        local page = type(args) == "table" and args.page or nil
        if type(page) ~= "string" then
            page = nil
        end
        local section = type(args) == "table" and args.section or nil
        if type(section) ~= "string" then
            section = nil
        end
        Window.Open(page, section)
    end,
})

ns.Window = Window
