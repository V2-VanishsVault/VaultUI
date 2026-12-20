-- The Appearance page of the VaultUI window (window spec section 4.1, controls replaced by build
-- spec select-and-swatch-picker.md section 6; ADR-0054): the player's four colors (accent,
-- secondary, tertiary and background), then every Button variant in every state, the sizes, the
-- text sizes and the surfaces, drawn live. The mode is the window header's Switch: the owner's
-- request of 2026-12-19 removed this page's Mode row ("We provide that same feature in the window
-- header").
--
-- The page has no controls band: the colors sit at the top of the scrolling body, above the
-- examples, so everything scrolls together and the body has the page's whole height.
--
-- Colors block (232 tall, at the top of the body, placed by offset; columns: label 0, picker 104,
-- Input 468, Reset 580, all inside the body's 652-unit content column):
--   Accent      y 0: the label and the family name, a swatch picker (every V2 family at step 50),
--               a hex Input and Reset
--   Secondary   y 54: the same, for the secondary color
--   Tertiary    y 108: the same, for the tertiary color
--   Background  y 162: the same, for the Style module's surface setting (the player reads
--               "Background"; the setting keeps its saved name)
--   Status      y 216, from x 104 to the column's end: one line, empty unless there is something
--               to explain (a second line, rare, runs into the gap above the separator)
--
-- Then a separator, and the examples: Buttons, Sizes, Text and Surfaces.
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
local BUTTONS_CAPTION = "Each variant at rest and with each state forced on. Hover and pressed fills must "
    .. "look clearly different from rest, and every label must stay crisp."
local WRAPPED_TEXT = "Wrapped text uses the line spacing of its size. "
    .. "This paragraph wraps at 420 units so you can judge "
    .. "the space between lines: it should read comfortably, neither cramped nor loose."
local DESCRIPTION = "Your colors. Every change shows at once in the examples below and in every "
    .. "VaultUI window. The switch in the title bar sets light or dark mode."

-- Every Button variant (Kit.BUTTON_VARIANTS, web-look.md section 5.1): the row label is the
-- full name, the buttons show the short one.
local VARIANTS = ns.WindowKit.BUTTON_VARIANTS

-- The matrix columns: the head, and the props each column adds.
local COLUMNS = {
    { head = "Rest" },
    { head = "Hover", forceStates = { hover = true } },
    { head = "Pressed", forceStates = { pressed = true } },
    { head = "Focused", forceStates = { focused = true } },
    { head = "Disabled", disabled = true },
}

local TEXT_SIZES = { "xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl" }

local ROW_LABEL_WIDTH = 108 -- fits "Outline secondary"
local MATRIX_BUTTON_WIDTH = 100 -- five columns end at 648 of the 652-unit column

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

-- Builds the colors block at the top of the body's column.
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

-- The break between the colors and the examples: a separator with a section gap above it. The
-- Buttons section that follows adds the same gap below it. The glow variant, as every divider in
-- the window: an accent line with a soft halo (the owner's request of 2026-12-19).
local function buildBreak(page, stack)
    local kit = page.kit
    local rule = VCL.Separator(page.content, { variant = "glow", length = kit.CONTENT_WIDTH })
    stack:Space(math.max(0, kit.SECTION_GAP - stack.gap))
    stack:Add(rule, 1)
    page.state.colorsBreak = rule
end

-- A plain frame for one line of the body, so the column can place it.
local function rowFrame(parent, width, height)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, height)
    return frame
end

local function buildButtons(page, stack)
    local kit = page.kit
    kit.Section(stack, L["Buttons"], L[BUTTONS_CAPTION], "buttons")
    local step = MATRIX_BUTTON_WIDTH + kit.GAP
    local left = ROW_LABEL_WIDTH + kit.GAP

    local heads = rowFrame(page.content, kit.CONTENT_WIDTH, 16)
    for i, column in ipairs(COLUMNS) do
        local head = VCL.Text(heads, {
            text = L[column.head],
            size = "sm",
            tone = "muted",
            align = "center",
            width = MATRIX_BUTTON_WIDTH,
            maxLines = 1,
        })
        head:SetPoint("TOPLEFT", heads, "TOPLEFT", left + (i - 1) * step, 0)
    end
    stack:Add(heads, 16)
    page.state.matrixHeads = heads

    page.state.matrix = {}
    for _, variant in ipairs(VARIANTS) do
        local line = rowFrame(page.content, kit.CONTENT_WIDTH, 32)
        local label = kit.Label(line, L[variant.label], ROW_LABEL_WIDTH)
        label:SetPoint("LEFT", line, "LEFT", 0, 0)
        for i, column in ipairs(COLUMNS) do
            local props = {
                label = L[variant.short],
                variant = variant.value,
                size = "md",
                width = MATRIX_BUTTON_WIDTH,
            }
            if column.forceStates then
                props.forceStates = { [next(column.forceStates)] = true }
            end
            if column.disabled then
                props.disabled = true
            end
            local button = VCL.Button(line, props)
            button:SetPoint("LEFT", line, "LEFT", left + (i - 1) * step, 0)
            page.state.matrix[#page.state.matrix + 1] = button
        end
        stack:Add(line, 32)
    end
end

local function buildSizes(page, stack)
    local kit = page.kit
    kit.Section(stack, L["Sizes"], nil, "sizes")
    local line = rowFrame(page.content, kit.CONTENT_WIDTH, 40)
    local row = kit.Stack(line, { direction = "horizontal", height = 40 })
    for _, size in ipairs({ { "sm", "Small" }, { "md", "Medium" }, { "lg", "Large" } }) do
        row:Add(VCL.Button(line, { label = L[size[2]], size = size[1] }))
    end
    for _, size in ipairs({ { "xs", "Extra small" }, { "sm", "Small" }, { "md", "Medium" }, { "lg", "Large" } }) do
        row:Add(
            VCL.IconButton(line, { icon = "plus", label = L[size[2]], variant = "outline-neutral", size = size[1] })
        )
    end
    stack:Add(line, 40)
end

-- The font size, in UI units, of a Text size in the current style. nil when it cannot be read.
local function fontSizeOf(size)
    local ok, resolved = pcall(VCL.ResolveStyle, VCL.GetGlobalStyle() or "Base", "Text", { size = size })
    if ok and type(resolved) == "table" and type(resolved.tokens) == "table" then
        local sizes = resolved.tokens.fontSize
        if type(sizes) == "table" and type(sizes[size]) == "number" then
            return sizes[size]
        end
    end
    return nil
end

local function sampleText(size)
    return string.format(
        L["%s: %d units. The quick brown fox jumps over the lazy dog."],
        size,
        math.floor((fontSizeOf(size) or 0) + 0.5)
    )
end

local function buildText(page, stack)
    local kit = page.kit
    kit.Section(stack, L["Text"], nil, "text")
    page.state.samples = {}
    for _, size in ipairs(TEXT_SIZES) do
        local sample = VCL.Text(page.content, { text = sampleText(size), size = size, width = kit.CONTENT_WIDTH })
        page.state.samples[size] = sample
        stack:Add(sample)
    end
    stack:Add(
        VCL.Text(page.content, { text = L["Muted text, for captions and hints."], size = "base", tone = "muted" })
    )
    stack:Add(VCL.Text(page.content, {
        text = L["Error text, for problems the player must fix."],
        size = "base",
        tone = "destructive",
    }))
    stack:Add(VCL.Text(page.content, {
        text = L[WRAPPED_TEXT],
        size = "base",
        width = 420,
    }))
end

local function buildSurfaces(page, stack)
    local kit = page.kit
    kit.Section(stack, L["Surfaces"], nil, "surfaces")
    local line = rowFrame(page.content, kit.CONTENT_WIDTH, 72)
    local row = kit.Stack(line, { direction = "horizontal" })
    page.state.surfaces = {}
    local surfaces = { { "card", "Card" }, { "muted", "Muted" }, { "popover", "Popover" }, { "inset", "Inset" } }
    for _, info in ipairs(surfaces) do
        local surface = VCL.Surface(line, { variant = info[1], width = 150, height = 72 })
        local name = VCL.Text(surface, { text = L[info[2]], size = "base" })
        name:SetPoint("CENTER", surface, "CENTER", 0, 0)
        row:Add(surface, 150)
        page.state.surfaces[#page.state.surfaces + 1] = surface
    end
    stack:Add(line, 72)
end

local function build(page)
    local stack = page.kit.Stack(page.content, { width = page.kit.CONTENT_WIDTH })
    buildControls(page, stack)
    buildBreak(page, stack)
    buildButtons(page, stack)
    buildSizes(page, stack)
    buildText(page, stack)
    buildSurfaces(page, stack)
    page.body:SetContentHeight(stack:Extent())
end

-- The text under a color's label: the family's name, or "Custom #rrggbb" for a hex value.
local function nameText(Style, key, value)
    if VCL.Palette.IsV2(value) then
        return VCL.Palette.Label(value) or value
    end
    return string.format(L["Custom %s"], Style.Swatch(key))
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
    for size, sample in pairs(state.samples) do
        sample:SetProps({ text = sampleText(size) })
    end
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
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "buttons", title = L["Buttons"] },
        { id = "sizes", title = L["Sizes"] },
        { id = "text", title = L["Text"] },
        { id = "surfaces", title = L["Surfaces"] },
    },
    build = build,
    refresh = refresh,
    hide = hide,
})
