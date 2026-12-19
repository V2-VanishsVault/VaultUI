-- The Appearance page of the VaultUI window (window spec section 4.1, controls replaced by build
-- spec select-and-swatch-picker.md section 6; ADR-0054): the player's accent and surface colors
-- and light or dark mode, then every Button variant in every state, the sizes, the text sizes and
-- the surfaces, drawn live.
--
-- Controls band (140 tall, placed by offset):
--   Accent   the label and the family name, a swatch picker (every V2 family at step 50), a hex
--            Input and Reset
--   Surface  the same, 54 lower
--   Mode     Tabs: Dark, Light; then the status line, empty unless there is something to explain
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
local DESCRIPTION = "Colors and light or dark mode. Every change shows at once in "
    .. "the examples below and in every VaultUI window."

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

-- The color blocks: the setting, its label and its top in the controls band.
local COLOR_ROWS = {
    { key = "accent", label = "Accent", y = 0 },
    { key = "surface", label = "Surface", y = 54 },
}

-- The controls band's layout (section 6.1).
local LABEL_WIDTH = 96
local PICKER_X = 104
local INPUT_X = 472
local INPUT_WIDTH = 112
local RESET_X = 592
local CONTROL_Y = 6
local MODE_Y = 108
local MODE_WIDTH = 160
local STATUS_X = 280
local STATUS_WIDTH = 384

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
    local controls = page.controls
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

local function buildControls(page)
    local state = page.state
    local controls = page.controls
    state.rows = {}
    for _, info in ipairs(COLOR_ROWS) do
        state.rows[info.key] = buildColorRow(page, info)
    end

    state.modeLabel = VCL.Text(controls, { text = L["Mode"], size = "base", width = LABEL_WIDTH, maxLines = 1 })
    state.modeLabel:SetPoint("LEFT", controls, "TOPLEFT", 0, -(MODE_Y + 16))
    state.mode = VCL.Tabs(controls, {
        variant = "segmented",
        size = "md",
        width = MODE_WIDTH,
        items = { { value = "dark", label = L["Dark"] }, { value = "light", label = L["Light"] } },
        value = VCL.GetMode(),
        onValueChange = function(_, details)
            change(page, "mode", details and details.value)
        end,
    })
    state.mode:SetPoint("TOPLEFT", controls, "TOPLEFT", PICKER_X, -MODE_Y)

    state.statusLine = VCL.Text(controls, {
        text = "",
        size = "base",
        tone = "default",
        width = STATUS_WIDTH,
        maxLines = 2,
    })
    state.statusLine:SetPoint("TOPLEFT", controls, "TOPLEFT", STATUS_X, -MODE_Y)
end

-- A plain frame for one line of the body, so the column can place it.
local function rowFrame(parent, width, height)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(width, height)
    return frame
end

local function buildButtons(page, stack)
    local kit = page.kit
    kit.Section(stack, L["Buttons"], L[BUTTONS_CAPTION])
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
    kit.Section(stack, L["Sizes"])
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
    kit.Section(stack, L["Text"])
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
    kit.Section(stack, L["Surfaces"])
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
    buildControls(page)
    local stack = page.kit.Stack(page.content, { width = page.kit.CONTENT_WIDTH })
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
    state.mode:SetDisabled(not on)
    state.mode:SetValue(VCL.GetMode())
    if on then
        state.statusLine:SetProps({ text = state.status or "" })
    else
        state.statusLine:SetProps({ text = L["The Style module is turned off, so its colors cannot change."] })
    end
    for size, sample in pairs(state.samples) do
        sample:SetProps({ text = sampleText(size) })
    end
end

ns.Window.AddPage({
    id = "appearance",
    title = L["Appearance"],
    description = L[DESCRIPTION],
    group = "settings",
    order = 10,
    controlsHeight = 140,
    build = build,
    refresh = refresh,
})
