-- The Appearance page of the VaultUI window (window spec section 4.1, controls replaced by build
-- spec select-and-swatch-picker.md section 6; ADR-0054; merged with the Motion page's setting by
-- ADR-0088): the player's four colors (accent, secondary, tertiary and background), then Reduce
-- motion. Settings only: the examples that were here (Buttons, Sizes, Text and Surfaces) are on
-- the Components developer page, and the animation examples on the Animation developer page
-- (ADR-0088: settings pages hold settings; examples live on developer pages). The mode is the
-- window header's Switch: the owner's request of 2026-12-19 removed this page's Mode row ("We
-- provide that same feature in the window header").
--
-- The page has no controls band: both sections sit in the scrolling body, each under its heading
-- (Kit.Section), so the section links scroll to them.
--
-- Colors (section `colors`; 232 tall, placed by offset under its heading; columns: label 0,
-- picker 104, Input 468, Reset 580, all inside the body's 652-unit content column):
--   Accent      y 0: the label and the family name, a swatch picker (every V2 family at step 50),
--               a hex Input and Reset
--   Secondary   y 54: the same, for the secondary color
--   Tertiary    y 108: the same, for the tertiary color
--   Background  y 162: the same, for the Style module's surface setting (the player reads
--               "Background"; the setting keeps its saved name)
--   Status      y 216, from x 104 to the column's end: one line, empty unless there is something
--               to explain (a second line, rare, runs into the gap below)
--
-- Motion (section `motion`; one 32-unit row, the Motion page's first control row moved into the
-- body): the label "Reduce motion", a Switch bound to the Style module's reducedMotion, its
-- caption, and a "Follow the game" button anchored right of the caption (Kit.Stack places items
-- at Add time, so it is not added to the row). The Switch shows the effective value. While it
-- follows the game's Motion Sickness setting (Style.ReducedMotionSource() is "game", ADR-0056)
-- the caption says so; once the player sets it, the caption explains the setting and the button
-- goes back to following. While the Style module is off it shows the library's own value
-- (ADR-0060). refresh calls Style.SyncGame(true), so a Motion Sickness change the event has not
-- delivered yet shows.
--
-- The selected swatch of each picker shows VCL.Glow's Corner Lock (Kit.SwatchPicker); hide stops
-- the four glows and refresh starts them again.
--
-- A swatch click sets the family. The Input holds only a hex color (it is empty while the value
-- is a family), but typing a V2 family name or a full #rrggbb still applies it at once; a
-- three-digit hex waits for Enter, so typing #ff8800 never flashes #ff8 on the way. Enter on a
-- value the Style module refuses marks the field invalid and explains in the status line. Every
-- change goes through the Style module (Modules/Style.lua), then ns.Window.Refresh(). refresh
-- re-reads the values, never creates frames, and never writes into a field that has the keyboard
-- focus.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

-- Locale keys too long for one line.
local DESCRIPTION = "Your colors, and whether VaultUI animates. Every change shows at once in every "
    .. "VaultUI window. The switch in the title bar sets light or dark mode."
local FOLLOWING_GAME = "Following the game's Motion Sickness setting."

-- The color blocks, in the order they show: the setting, its label and its top in the colors
-- block. ROW_STEP apart: a 44-tall picker and a 10-unit gap.
local ROW_STEP = 54
local COLOR_ROWS = {
    { key = "accent", label = "Accent", y = 0 },
    { key = "secondary", label = "Secondary", y = ROW_STEP },
    { key = "tertiary", label = "Tertiary", y = ROW_STEP * 2 },
    { key = "surface", label = "Background", y = ROW_STEP * 3 },
}

-- The colors block's layout (section 6.1, moved into the body): the Input and Reset sit 4 and 12
-- units further left than in the old band, so a Reset of up to 72 units ends at 652, inside the
-- body's content column (the scroll bar keeps the last 12 units).
local LABEL_WIDTH = 96
local PICKER_X = 104
local INPUT_X = 468
local INPUT_WIDTH = 104
local RESET_X = 580
local CONTROL_Y = 6
-- The status line takes the old Mode row's place: one 16-unit line under the last picker's row.
local STATUS_Y = ROW_STEP * #COLOR_ROWS
local STATUS_HEIGHT = 16
local COLORS_HEIGHT = STATUS_Y + STATUS_HEIGHT
local STATUS_X = PICKER_X
local STATUS_WIDTH = 548 -- ends at 652

local guard = ns.Errors.NewGuard("VaultUI page appearance swatches")

-- The Style module while it is on, else nil.
local function styleOn()
    local Style = ns.Modules and ns.Modules.Style
    if Style and Style.IsOn() then
        return Style
    end
    return nil
end

local function trim(text)
    return string.lower(string.match(tostring(text or ""), "^%s*(.-)%s*$"))
end

-- True for text that applies while the player types: a V2 family name or a full #rrggbb.
local function appliesWhileTyping(text)
    text = trim(text)
    if string.match(text, "^#%x%x%x%x%x%x$") then
        return true
    end
    return VCL.Palette.IsV2(text) == true
end

local function setStatus(page, text, key)
    page.state.status = text
    page.state.statusKey = key
    page.state.statusLine:SetProps({ text = text or "" })
end

-- Runs Style.Set and refreshes the window. A refusal because the module is off explains itself
-- in the status line. Returns what Style.Set returns.
local function change(page, key, value)
    local Style = ns.Modules and ns.Modules.Style
    if not Style then
        setStatus(page, L["The Style module is turned off, so its colors cannot change."])
        return false, "off"
    end
    local ok, why = Style.Set(key, value)
    if not ok and why == "off" then
        setStatus(page, L["The Style module is turned off, so its colors cannot change."])
    end
    ns.Window.Refresh()
    return ok, why
end

local function onTyped(page, row, text)
    -- Any change clears a refused value's mark and its explanation.
    row.input:SetInvalid(false)
    if page.state.statusKey == row.key then
        setStatus(page, nil)
    end
    local Style = styleOn()
    if not Style or not appliesWhileTyping(text) then
        return
    end
    local parsed = Style.Parse(row.key, text)
    if parsed == nil or parsed == Style.Get(row.key) then
        return
    end
    change(page, row.key, text)
end

local function onSubmitted(page, row, text)
    local Style = ns.Modules and ns.Modules.Style
    if not Style then
        return
    end
    local parsed = Style.Parse(row.key, text)
    if parsed == nil then
        row.input:SetInvalid(true)
        setStatus(page, Style.UnknownColorText(text), row.key)
        return
    end
    row.input:SetInvalid(false)
    if parsed ~= Style.Get(row.key) then
        change(page, row.key, text)
    end
    row.input:ClearFocus()
end

local function buildColorRow(page, info)
    local kit = page.kit
    local controls = page.state.colors
    local row = { key = info.key }

    row.label = VCL.Text(controls, { text = L[info.label], size = "base", width = LABEL_WIDTH, maxLines = 1 })
    row.label:SetPoint("TOPLEFT", controls, "TOPLEFT", 0, -(info.y + 4))
    row.name = VCL.Text(controls, {
        text = "",
        size = "base",
        tone = "muted",
        width = LABEL_WIDTH,
        maxLines = 1,
    })
    row.name:SetPoint("TOPLEFT", controls, "TOPLEFT", 0, -(info.y + 24))

    row.picker = kit.SwatchPicker(controls, {
        guard = guard,
        onPick = function(name)
            change(page, info.key, name)
        end,
    })
    row.picker:SetPoint("TOPLEFT", controls, "TOPLEFT", PICKER_X, -info.y)

    row.input = VCL.Input(controls, {
        width = INPUT_WIDTH,
        size = "md",
        placeholder = L["#rrggbb"],
        onValueChange = function(_, details)
            onTyped(page, row, details and details.value)
        end,
        onSubmit = function(_, details)
            onSubmitted(page, row, details and details.value)
        end,
    })
    row.input:SetPoint("TOPLEFT", controls, "TOPLEFT", INPUT_X, -(info.y + CONTROL_Y))

    row.reset = VCL.Button(controls, {
        label = L["Reset"],
        variant = "outline-neutral",
        size = "md",
        onClick = function()
            change(page, info.key, "default")
        end,
    })
    row.reset:SetPoint("TOPLEFT", controls, "TOPLEFT", RESET_X, -(info.y + CONTROL_Y))

    return row
end

-- Builds the colors block under the Colors heading.
local function buildControls(page, stack)
    local state = page.state
    local controls = CreateFrame("Frame", nil, page.content)
    controls:SetSize(page.kit.CONTENT_WIDTH, COLORS_HEIGHT)
    state.colors = controls
    stack:Add(controls, COLORS_HEIGHT)
    state.rows = {}
    state.order = {}
    for i, info in ipairs(COLOR_ROWS) do
        local row = buildColorRow(page, info)
        state.rows[info.key] = row
        state.order[i] = row
    end

    state.statusLine = VCL.Text(controls, {
        text = "",
        size = "base",
        tone = "default",
        width = STATUS_WIDTH,
        maxLines = 2,
    })
    state.statusLine:SetPoint("TOPLEFT", controls, "TOPLEFT", STATUS_X, -STATUS_Y)
end

-- What the library does now: the Style module's effective value while it is on (it keeps the
-- library in step), else the library's own value (a module that is off no longer follows the game).
local function reducedMotion()
    local Style = styleOn()
    if Style then
        return Style.Get("reducedMotion") == true
    end
    return VCL.Animate.IsReducedMotion() == true
end

-- Builds the Motion section's one row: Reduce motion, its Switch, caption and "Follow the game".
local function buildMotion(page, stack)
    local kit = page.kit
    local state = page.state
    local holder = CreateFrame("Frame", nil, page.content)
    holder:SetSize(kit.CONTENT_WIDTH, kit.ROW_HEIGHT)
    stack:Add(holder, kit.ROW_HEIGHT)
    state.motionRow = holder

    local row = kit.ControlRow(holder, 1, L["Reduce motion"])
    state.switch = VCL.Switch(holder, {
        checked = reducedMotion(),
        onCheckedChange = function(switch, details)
            local Style = ns.Modules and ns.Modules.Style
            local ok = false
            if Style then
                ok = Style.Set("reducedMotion", details and details.checked == true)
            end
            if not ok then
                -- Refused (the module is off): the switch shows the setting as it is.
                switch:SetChecked(reducedMotion())
            end
            ns.Window.Refresh()
        end,
    })
    row:Add(state.switch)
    state.switchCaption = kit.Caption(holder, L["Animations end at once instead of playing."])
    row:Add(state.switchCaption)
    state.followButton = VCL.Button(holder, {
        label = L["Follow the game"],
        variant = "ghost",
        size = "sm",
        onClick = function()
            local Style = styleOn()
            if Style then
                Style.Set("reducedMotion", "default")
            end
            ns.Window.Refresh()
        end,
    })
    state.followButton:SetPoint("LEFT", state.switchCaption, "RIGHT", kit.GAP, 0)
    state.followButton:Hide()
end

local function build(page)
    local kit = page.kit
    local stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })
    kit.Section(stack, L["Colors"], nil, "colors")
    buildControls(page, stack)
    kit.Section(stack, L["Motion"], nil, "motion")
    buildMotion(page, stack)
    page.body:SetContentHeight(stack:Extent())
end

-- The text under a color's label: the family's name, or "Custom #rrggbb" for a hex value.
local function nameText(Style, key, value)
    if VCL.Palette.IsV2(value) then
        return VCL.Palette.Label(value) or value
    end
    return string.format(L["Custom %s"], Style.Swatch(key))
end

-- The Motion row: the switch, its caption and the "Follow the game" button.
local function refreshMotion(page)
    local state = page.state
    local Style = styleOn()
    local on = Style ~= nil
    if Style then
        -- Picks up a Motion Sickness change the event has not delivered yet.
        Style.SyncGame(true)
    end
    state.switch:SetChecked(reducedMotion())
    state.switch:SetDisabled(not on)
    local followsGame = on and Style.ReducedMotionSource() == "game"
    if not on then
        state.switchCaption:SetProps({ text = L["The Style module is turned off, so this setting cannot change."] })
    elseif followsGame then
        state.switchCaption:SetProps({ text = L[FOLLOWING_GAME] })
    else
        state.switchCaption:SetProps({ text = L["Animations end at once instead of playing."] })
    end
    state.followButton:SetShown(on and not followsGame)
end

local function refresh(page)
    local state = page.state
    local Style = ns.Modules and ns.Modules.Style
    local on = styleOn() ~= nil
    for _, info in ipairs(COLOR_ROWS) do
        local row = state.rows[info.key]
        row.input:SetDisabled(not on)
        row.picker:SetDisabled(not on)
        row.reset:SetDisabled(not on)
        if Style then
            local value = Style.Get(info.key)
            local isFamily = VCL.Palette.IsV2(value) == true
            -- The Input holds only a hex color; the picker shows families.
            local shown = isFamily and "" or tostring(value or "")
            if not row.input:HasFocus() and row.input:GetValue() ~= shown then
                row.input:SetValue(shown)
                row.input:SetInvalid(false)
                if state.statusKey == info.key then
                    setStatus(page, nil)
                end
            end
            row.picker:SetSelected(isFamily and value or nil)
            row.name:SetProps({ text = nameText(Style, info.key, value) })
        else
            row.picker:SetSelected(nil)
            row.name:SetProps({ text = "" })
        end
    end
    if on then
        state.statusLine:SetProps({ text = state.status or "" })
    else
        state.statusLine:SetProps({ text = L["The Style module is turned off, so its colors cannot change."] })
    end
    refreshMotion(page)
end

-- The page goes away (another page, or the window hides): the selection glows stop; refresh
-- starts them again on show.
local function hide(page)
    for _, row in pairs(page.state.rows or {}) do
        row.picker:StopGlow()
    end
end

ns.Window.AddPage({
    id = "appearance",
    title = L["Appearance"],
    description = L[DESCRIPTION],
    group = "settings",
    order = 10,
    controlsHeight = 0,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id. The examples' old sections (buttons,
    -- sizes, text, surfaces) were removed with no alias (ADR-0088; contracts/Deprecations.lua): an
    -- unknown section opens the page alone.
    sections = {
        { id = "colors", title = L["Colors"] },
        { id = "motion", title = L["Motion"] },
    },
    build = build,
    refresh = refresh,
    hide = hide,
})
