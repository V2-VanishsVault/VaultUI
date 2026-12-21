-- The Components page (developer group): every VaultComponentsLib component in every variant and
-- state, following the style, the colors and the mode as they change. This is the gallery that
-- /vui gallery opens (window spec section 4.9; ADR-0044).
--
-- Controls: "Disable all" sets `disabled` on every interactive example and, when turned off,
-- gives each example back its own value; the "Last event" line shows what the last example
-- callback received, as "<component>: <details>".
--
-- Internal, for specs: page.state.examples lists { widget, disabled } for every interactive
-- example; page.state.widgets names the ones the specs drive; page.state.eventLine and
-- page.state.disableAll are the controls; page.state.buttons lists the Button grid in order
-- (every variant at md, at sm, then at md with hover, with pressed and with focused forced on);
-- page.state.samples holds the Text section's size samples by size.
--
-- Since ADR-0088 this page also shows what only the Appearance page's examples showed, so nothing
-- was lost when Appearance became settings only: the Focused row of Buttons, each text size with
-- its resolved size in units (refresh writes the numbers again, since the style can change), and
-- a 420-unit paragraph for judging line spacing.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

-- Every Button variant, gradient tones first (Kit.BUTTON_VARIANTS, web-look.md section 5.1).
local VARIANTS = ns.WindowKit.BUTTON_VARIANTS
local SIZE_LABELS = { xs = "Extra small", sm = "Small", md = "Medium", lg = "Large", xl = "Extra large" }
-- The Button rows: every variant at md and sm, then md with hover, pressed and focused forced on.
local BUTTON_ROWS = {
    { size = "md" },
    { size = "sm" },
    { size = "md", force = "hover", label = "Hover" },
    { size = "md", force = "pressed", label = "Pressed" },
    { size = "md", force = "focused", label = "Focused" },
}
local TEXT_SIZES = { "xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl" }

-- Locale keys too long for one line (the key is the whole English text, section 8).
local DESCRIPTION = "Every VaultComponentsLib component in every variant and state. "
    .. "They follow the style, the colors and the mode as you change them."
local WRAP_TEXT = "This text wraps at 300 units and stops after two lines, "
    .. "so the end of this long sentence is cut off when it runs past the second line."
local SAMPLE_TEXT = "%s: %d units. The quick brown fox jumps over the lazy dog."
local WRAPPED_TEXT = "Wrapped text uses the line spacing of its size. "
    .. "This paragraph wraps at 420 units so you can judge "
    .. "the space between lines: it should read comfortably, neither cramped nor loose."
local WRAPPED_WIDTH = 420

local BUTTON_WIDTH = 156 -- four to a row: 4 x 156 + 3 x 8 = 648 of the 652-unit column
local BUTTON_COLUMNS = 4
local ICON_BUTTON_SIZES = { xs = 22, sm = 26, md = 32, lg = 38, xl = 44 } -- IconButton squares
local ICON_ROW_HEIGHT = 44 -- the tallest IconButton (xl)
local SLIDER_WIDTH = 160
local SLIDER_VALUE_WIDTH = 40
local INPUT_WIDTH = 160
local SURFACE_WIDTH, SURFACE_HEIGHT = 120, 64
local BOX_WIDTH = 300
local SCROLL_WIDTH, SCROLL_HEIGHT, SCROLL_LINES = 300, 120, 20
-- The selected nav item's gradient (since contract 0.8): the three theme colors, then black from
-- 85% on, as the window's sidebar uses it.
local NAV_GRADIENT = { { "$primary", 0 }, { "$secondary", 0.5 }, { "$tertiary", 0.85 }, { "#000000", 1 } }

-- "k = v, k = v" from a list of { key, value } pairs: plain data for the event line.
local function describe(pairsList)
    local out = {}
    for i, pair in ipairs(pairsList) do
        out[i] = pair[1] .. " = " .. tostring(pair[2])
    end
    return table.concat(out, ", ")
end

local function setEvent(page, component, details)
    page.state.lastEvent = string.format(L["%s: %s"], component, details)
    local line = page.state.eventLine
    if line then
        line:SetProps({ text = string.format(L["Last event: %s"], page.state.lastEvent) })
    end
end

-- Keeps an interactive example with its own `disabled` value, for "Disable all".
local function track(page, widget, name)
    local list = page.state.examples
    list[#list + 1] = { widget = widget, disabled = widget:GetProp("disabled") == true }
    if name then
        page.state.widgets[name] = widget
    end
    if page.state.allDisabled then
        widget:SetDisabled(true)
    end
    return widget
end

local function setAllDisabled(page, on)
    page.state.allDisabled = on
    for _, example in ipairs(page.state.examples) do
        if on then
            example.widget:SetDisabled(true)
        else
            example.widget:SetDisabled(example.disabled)
        end
    end
end

-- A plain frame `height` tall across the column, added to it, with a horizontal stack inside
-- whose children are centred on the row.
local function addRow(kit, stack, height)
    local row = CreateFrame("Frame", nil, stack.parent)
    row:SetSize(kit.CONTENT_WIDTH, height)
    stack:Add(row, height)
    return kit.Stack(row, { direction = "horizontal", height = height, gap = kit.GAP }), row
end

-- A plain frame `height` tall across the column, added to it: a box for grids and free layouts.
local function addBlock(kit, stack, height)
    local block = CreateFrame("Frame", nil, stack.parent)
    block:SetSize(kit.CONTENT_WIDTH, height)
    stack:Add(block, height)
    return block
end

local function buildButtons(page, kit, stack)
    kit.Section(stack, L["Button"], nil, "button")
    page.state.buttons = {}
    for _, info in ipairs(BUTTON_ROWS) do
        if info.label then
            stack:Add(kit.Caption(page.content, L[info.label], kit.CONTENT_WIDTH))
        end
        local height = ICON_BUTTON_SIZES[info.size]
        local rows = math.ceil(#VARIANTS / BUTTON_COLUMNS)
        local block = addBlock(kit, stack, rows * height + (rows - 1) * kit.GAP)
        local grid = kit.Grid(block, { columns = BUTTON_COLUMNS, cellWidth = BUTTON_WIDTH, cellHeight = height })
        for _, variant in ipairs(VARIANTS) do
            local value, size = variant.value, info.size
            local button = VCL.Button(block, {
                label = L[variant.label],
                variant = value,
                size = size,
                width = BUTTON_WIDTH,
                forceStates = info.force and { [info.force] = true } or nil,
                onClick = function(_, details)
                    setEvent(
                        page,
                        L["Button"],
                        describe({ { "variant", value }, { "size", size }, { "button", details.button } })
                    )
                end,
            })
            grid:Add(button)
            track(page, button)
            local list = page.state.buttons
            list[#list + 1] = button
        end
    end
    -- Every size, in the default (primary) variant.
    local sizes = addRow(kit, stack, ICON_BUTTON_SIZES.xl)
    for _, size in ipairs({ "xs", "sm", "md", "lg", "xl" }) do
        local button = VCL.Button(sizes.parent, { label = L[SIZE_LABELS[size]], size = size })
        sizes:Add(button)
        track(page, button)
    end
    local open = VCL.Button(page.content, {
        label = L["Open About"],
        variant = "default",
        size = "md",
        onClick = { command = "vaultui.openWindow", args = { page = "about" } },
    })
    stack:Add(open, 32)
    track(page, open, "openAbout")
    stack:Add(kit.Caption(page.content, L["A named command: opens the About page."], kit.CONTENT_WIDTH))
end

local function iconButton(page, row, props)
    local icon = props.icon
    props.onClick = function(_, details)
        setEvent(page, L["Icon button"], describe({ { "icon", icon }, { "button", details.button } }))
    end
    local button = VCL.IconButton(row.parent, props)
    row:Add(button, ICON_BUTTON_SIZES[props.size or "md"])
    return track(page, button)
end

local function buildIconButtons(page, kit, stack)
    kit.Section(stack, L["Icon button"], nil, "icon-button")
    local names = addRow(kit, stack, ICON_ROW_HEIGHT)
    for _, name in ipairs(VCL.IconNames()) do
        iconButton(page, names, { icon = name, label = name, variant = "ghost", size = "md" })
    end
    local variants = addRow(kit, stack, ICON_ROW_HEIGHT)
    for _, variant in ipairs(VARIANTS) do
        iconButton(page, variants, { icon = "x", label = L[variant.label], variant = variant.value, size = "md" })
    end
    local sizes = addRow(kit, stack, ICON_ROW_HEIGHT)
    for _, size in ipairs({ "xs", "sm", "md", "lg", "xl" }) do
        iconButton(
            page,
            sizes,
            { icon = "plus", label = L[SIZE_LABELS[size]], variant = "outline-neutral", size = size }
        )
    end
    page.state.widgets.noTooltip = iconButton(page, sizes, {
        icon = "check",
        label = L["Icon button"],
        variant = "outline-neutral",
        size = "md",
        tooltip = false,
    })
end

local function buildSwitches(page, kit, stack)
    kit.Section(stack, L["Switch"], nil, "switch")
    local block = addBlock(kit, stack, 20 * 2 + kit.GAP)
    local grid = kit.Grid(block, { columns = 4, cellWidth = 150, cellHeight = 20 })
    local function add(name, props)
        props.onCheckedChange = function(_, details)
            setEvent(page, L["Switch"], describe({ { "checked", details.checked } }))
        end
        local switch = VCL.Switch(block, props)
        grid:Add(switch)
        return track(page, switch, name)
    end
    add("switchOff", { label = L["Off"], checked = false, size = "md" })
    add("switchOn", { label = L["On"], checked = true, size = "md" })
    add(nil, { label = L["Off"], checked = false, size = "md", disabled = true })
    add(nil, { label = L["On"], checked = true, size = "md", disabled = true })
    add(nil, { label = L["Small"], size = "sm" })
    add(nil, { label = L["Hover"], forceStates = { hover = true } })
    add(nil, { label = L["Pressed"], forceStates = { pressed = true } })

    -- The icon switch (since contract 0.8): the light and dark mode toggle's look (the secondary
    -- tone at lg, the sun off and the moon on), the same icons on the primary well, and disabled.
    -- The row is the dome's height: 2 units taller than the 21-unit well.
    stack:Add(kit.Caption(page.content, L["Icon switch"], kit.CONTENT_WIDTH))
    local row = addRow(kit, stack, 23)
    local function addIcon(name, props)
        props.onCheckedChange = function(_, details)
            setEvent(page, L["Switch"], describe({ { "checked", details.checked } }))
        end
        local switch = VCL.Switch(row.parent, props)
        row:Add(switch)
        return track(page, switch, name)
    end
    addIcon("switchMode", { size = "lg", tone = "secondary", onIcon = "moon", offIcon = "sun" })
    addIcon("switchModePrimary", { size = "lg", onIcon = "moon", offIcon = "sun", checked = true })
    addIcon("switchModeDisabled", {
        size = "lg",
        tone = "secondary",
        onIcon = "moon",
        offIcon = "sun",
        disabled = true,
    })
end

local function buildSliders(page, kit, stack)
    kit.Section(stack, L["Slider"], nil, "slider")
    local row = addRow(kit, stack, 20)
    local function add(name, props)
        local value = VCL.Text(row.parent, { text = "", size = "base", width = SLIDER_VALUE_WIDTH, maxLines = 1 })
        props.width = SLIDER_WIDTH
        props.onValueChange = function(_, details)
            value:SetProps({ text = kit.Format(details.value, 2) })
            setEvent(page, L["Slider"], describe({ { "value", kit.Format(details.value, 2) } }))
        end
        local slider = VCL.Slider(row.parent, props)
        row:Add(slider, SLIDER_WIDTH)
        row:Add(value, SLIDER_VALUE_WIDTH)
        value:SetProps({ text = kit.Format(slider:GetValue(), 2) })
        return track(page, slider, name)
    end
    add("sliderWhole", { min = 0, max = 100, step = 1, value = 40 })
    add("sliderFraction", { min = 0, max = 1, step = 0.05, value = 0.5 })
    add(nil, { min = 0, max = 100, step = 1, value = 60, disabled = true })
end

local function buildInputs(page, kit, stack)
    kit.Section(stack, L["Input"], nil, "input")
    local block = addBlock(kit, stack, 32 * 2 + kit.GAP)
    local grid = kit.Grid(block, { columns = 3, cellWidth = INPUT_WIDTH, cellHeight = 32 })
    local function add(name, props)
        props.width = INPUT_WIDTH
        props.onValueChange = function(_, details)
            setEvent(page, L["Input"], describe({ { "value", details.value } }))
        end
        local input = VCL.Input(block, props)
        grid:Add(input)
        return track(page, input, name)
    end
    add("inputEmpty", { placeholder = L["Placeholder text"] })
    add(nil, { value = L["Some text"] })
    add(nil, { value = L["Some text"], invalid = true })
    add(nil, { value = L["Some text"], disabled = true })
    add(nil, { placeholder = L["Placeholder text"], size = "sm" })
    local submit = add("inputSubmit", { placeholder = L["Placeholder text"] })
    submit:SetOnSubmit(function(_, details)
        setEvent(page, L["Input"], describe({ { "submit", details.value } }))
    end)
    stack:Add(kit.Caption(page.content, L["Press Enter to send the text to the event line."], kit.CONTENT_WIDTH))
end

local function buildTabs(page, kit, stack)
    kit.Section(stack, L["Tabs"], nil, "tabs")
    local function onValueChange(_, details)
        setEvent(page, L["Tabs"], describe({ { "value", details.value }, { "previous", details.previous } }))
    end
    local md = VCL.Tabs(page.content, {
        variant = "segmented",
        size = "md",
        items = {
            { value = "first", label = L["First"] },
            { value = "second", label = L["Second"] },
            { value = "third", label = L["Third"] },
        },
        onValueChange = onValueChange,
    })
    stack:Add(md, 32)
    track(page, md, "tabsMd")
    local sm = VCL.Tabs(page.content, {
        variant = "segmented",
        size = "sm",
        items = {
            { value = "first", label = L["First"] },
            { value = "second", label = L["Second"] },
            { value = "unavailable", label = L["Unavailable"], disabled = true },
        },
        onValueChange = onValueChange,
    })
    stack:Add(sm, 28)
    track(page, sm, "tabsSm")
    -- Sub-items and the mark (since contract 0.8), as the window's sidebar uses them for section
    -- links: a sub-item's click keeps its parent selected and marks the sub-item.
    local parentOf = { ["first-intro"] = "first", ["first-details"] = "first" }
    local nav = VCL.Tabs(page.content, {
        orientation = "vertical",
        variant = "nav",
        width = 160,
        items = {
            { heading = L["Group"] },
            { value = "first", label = L["First"] },
            { value = "first-intro", label = L["Introduction"], indent = 1 },
            { value = "first-details", label = L["Details"], indent = 1 },
            { value = "second", label = L["Second"] },
        },
        marked = "first-intro",
        onValueChange = function(tabs, details)
            onValueChange(tabs, details)
            local parent = parentOf[details.value]
            if parent then
                tabs:SetValue(parent)
                tabs:SetMarked(details.value)
            end
        end,
    })
    local height = nav:GetHeight()
    stack:Add(nav, (type(height) == "number" and height > 0) and height or 100)
    track(page, nav, "tabsNav")
    -- The selected gradient (since contract 0.8), as the window's sidebar draws it: the accent,
    -- secondary and tertiary fading to black, with a label that reads 4.5:1 on all of it.
    stack:Add(kit.Caption(page.content, L["Selected gradient"], kit.CONTENT_WIDTH))
    local gradientNav = VCL.Tabs(page.content, {
        orientation = "vertical",
        variant = "nav",
        width = 160,
        items = {
            { value = "first", label = L["First"] },
            { value = "second", label = L["Second"] },
            { value = "third", label = L["Third"] },
        },
        selectedGradient = NAV_GRADIENT,
        onValueChange = onValueChange,
    })
    local gradientHeight = gradientNav:GetHeight()
    stack:Add(gradientNav, (type(gradientHeight) == "number" and gradientHeight > 0) and gradientHeight or 100)
    track(page, gradientNav, "tabsNavGradient")
end

-- The Select section (build spec select-and-swatch-picker.md section 9).
local SELECT_WIDTH = 200

local function buildSelects(page, kit, stack)
    kit.Section(stack, L["Select"], nil, "select")
    local function onValueChange(_, details)
        setEvent(page, L["Select"], describe({ { "value", details.value } }))
    end
    local function add(row, name, props)
        props.width = props.width or SELECT_WIDTH
        props.onValueChange = onValueChange
        local select = VCL.Select(row.parent, props)
        row:Add(select, props.width)
        return track(page, select, name)
    end

    local first = addRow(kit, stack, 32)
    add(first, "selectMd", {
        size = "md",
        value = "first",
        options = {
            { value = "first", label = L["First"] },
            { value = "second", label = L["Second"] },
            { value = "third", label = L["Third"] },
            { value = "unavailable", label = L["Unavailable"], disabled = true },
        },
    })
    add(first, "selectGrouped", {
        size = "md",
        placeholder = L["Choose"],
        options = {
            { value = "apple", label = L["Apple"], group = L["Fruit"] },
            { value = "pear", label = L["Pear"], group = L["Fruit"] },
            { value = "leek", label = L["Leek"], group = L["Vegetables"] },
            { value = "kale", label = L["Kale"], group = L["Vegetables"] },
        },
    })

    local second = addRow(kit, stack, 32)
    local small = {
        { value = "first", label = L["First"] },
        { value = "second", label = L["Second"] },
    }
    add(second, "selectSm", { size = "sm", value = "first", options = small })
    add(second, nil, { size = "md", value = "first", options = small, disabled = true })

    -- Each font's name in its own font; the missing one shows the "(not loaded)" note.
    local fonts = { { value = "game", label = L["Game default"], font = "game" } }
    if VCL.Fonts then
        for _, family in ipairs(VCL.Fonts.Families()) do
            if family.enabled then
                fonts[#fonts + 1] = { value = family.key, label = family.label, font = family.key }
            end
        end
    end
    fonts[#fonts + 1] = { value = "vcl-gallery-missing", label = L["Missing font"], font = "vcl-gallery-missing" }
    local third = addRow(kit, stack, 32)
    add(third, "selectFonts", { size = "md", width = 280, value = "game", options = fonts, maxVisible = 10 })

    -- Forced states paint the trigger only; they are not interactive examples.
    local fourth = addRow(kit, stack, 32)
    for _, entry in ipairs({ { "hover", "Hover" }, { "open", "Open" } }) do
        local select = VCL.Select(fourth.parent, {
            width = SELECT_WIDTH,
            value = "first",
            options = { { value = "first", label = L[entry[2]] } },
            forceStates = { [entry[1]] = true },
        })
        fourth:Add(select, SELECT_WIDTH)
    end
end

local function buildSurfaces(page, kit, stack)
    kit.Section(stack, L["Surface and separator"], nil, "surface-and-separator")
    local row = addRow(kit, stack, SURFACE_HEIGHT)
    for _, entry in ipairs({
        { "card", "Card" },
        { "muted", "Muted" },
        { "popover", "Popover" },
        { "inset", "Inset" },
        { "window", "Window" },
    }) do
        local surface = VCL.Surface(row.parent, { variant = entry[1], width = SURFACE_WIDTH, height = SURFACE_HEIGHT })
        local name = VCL.Text(surface, { text = L[entry[2]], size = "base" })
        name:SetPoint("CENTER", surface, "CENTER", 0, 0)
        row:Add(surface, SURFACE_WIDTH)
    end
    -- Separators: the default line, then the glow and gradient variants (since contract 0.8), each
    -- horizontal and vertical. The glow's halo reaches a few units past the line, inside its
    -- block. The gradient line fades to the page body ($card) at its ends in light mode.
    local widgets = page.state.widgets
    for _, entry in ipairs({
        { "default", "separator" },
        { "glow", "separatorGlow" },
        { "gradient", "separatorGradient" },
    }) do
        local block = addBlock(kit, stack, 48)
        local on = entry[1] == "gradient" and "$card" or nil
        local horizontal =
            VCL.Separator(block, { variant = entry[1], orientation = "horizontal", length = BOX_WIDTH, on = on })
        horizontal:SetPoint("LEFT", block, "LEFT", 0, 0)
        local vertical = VCL.Separator(block, { variant = entry[1], orientation = "vertical", length = 48, on = on })
        vertical:SetPoint("TOPLEFT", block, "TOPLEFT", BOX_WIDTH + 16, 0)
        widgets[entry[2]] = horizontal
        widgets[entry[2] .. "Vertical"] = vertical
    end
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

-- A size sample: the size's name, its resolved size in units, and a pangram.
local function sampleText(size)
    return string.format(L[SAMPLE_TEXT], size, math.floor((fontSizeOf(size) or 0) + 0.5))
end

local function buildText(page, kit, stack)
    kit.Section(stack, L["Text"], nil, "text")
    page.state.samples = {}
    for _, size in ipairs(TEXT_SIZES) do
        local sample = VCL.Text(page.content, { text = sampleText(size), size = size, width = kit.CONTENT_WIDTH })
        page.state.samples[size] = sample
        stack:Add(sample)
    end
    for _, entry in ipairs({
        { "default", "Default" },
        { "muted", "Muted" },
        { "destructive", "Destructive" },
    }) do
        stack:Add(VCL.Text(page.content, { text = L[entry[2]], size = "base", tone = entry[1] }))
    end
    for _, entry in ipairs({ { "left", "Left" }, { "center", "Center" }, { "right", "Right" } }) do
        local box = VCL.Surface(page.content, { variant = "inset", width = BOX_WIDTH, height = 28 })
        local text = VCL.Text(box, { text = L[entry[2]], size = "base", align = entry[1], width = BOX_WIDTH - 16 })
        text:SetPoint("LEFT", box, "LEFT", 8, 0)
        stack:Add(box, 28)
    end
    stack:Add(VCL.Text(page.content, {
        text = L[WRAP_TEXT],
        size = "base",
        width = BOX_WIDTH,
        maxLines = 2,
    }))
    -- Line spacing: a paragraph that wraps freely, so the gap between its lines shows.
    local wrapped = VCL.Text(page.content, { text = L[WRAPPED_TEXT], size = "base", width = WRAPPED_WIDTH })
    stack:Add(wrapped)
    page.state.widgets.wrappedText = wrapped
    -- A heading with its divider (since contract 0.8): the gradient line under it, as wide as the
    -- column. The stack measures the heading with its divider. Under the VaultUI style the heading
    -- variant is plain $foreground (Modules/Style.lua); Base's own heading is gradient text.
    local heading = VCL.Text(page.content, {
        text = L["Heading with a divider"],
        variant = "heading",
        divider = true,
        dividerWidth = kit.CONTENT_WIDTH,
        on = "$card",
    })
    stack:Add(heading)
    page.state.widgets.headingDivider = heading
end

local function buildScrollArea(page, kit, stack)
    kit.Section(
        stack,
        L["Scroll area"],
        L["Scroll this area with the mouse wheel; the page scrolls when the pointer is outside it."],
        "scroll-area"
    )
    local area = VCL.ScrollArea(page.content, { width = SCROLL_WIDTH, height = SCROLL_HEIGHT })
    local content = area:GetContent()
    local lines = kit.Stack(content, { gap = 4, x = 8, y = 4 })
    for i = 1, SCROLL_LINES do
        lines:Add(VCL.Text(content, { text = string.format(L["Line %d"], i), size = "base" }), 16)
    end
    area:SetContentHeight(lines:Extent() + 8)
    stack:Add(area, SCROLL_HEIGHT)
    page.state.widgets.scrollArea = area
end

local function build(page)
    local kit = page.kit
    page.state.examples = {}
    page.state.widgets = {}
    page.state.allDisabled = false

    local row = kit.ControlRow(page.controls, 1, L["Examples"])
    local disableAll = VCL.Switch(page.controls, {
        label = L["Disable all"],
        size = "sm",
        onCheckedChange = function(_, details)
            setAllDisabled(page, details.checked == true)
        end,
    })
    row:Add(disableAll)
    page.state.disableAll = disableAll
    local eventLine = VCL.Text(page.controls, {
        text = L["No events yet"],
        size = "base",
        width = 380,
        maxLines = 1,
    })
    row:Add(eventLine, 380)
    page.state.eventLine = eventLine

    local stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })
    buildButtons(page, kit, stack)
    buildIconButtons(page, kit, stack)
    buildSwitches(page, kit, stack)
    buildSliders(page, kit, stack)
    buildInputs(page, kit, stack)
    buildTabs(page, kit, stack)
    buildSelects(page, kit, stack)
    buildSurfaces(page, kit, stack)
    buildText(page, kit, stack)
    buildScrollArea(page, kit, stack)
    page.body:SetContentHeight(stack:Extent())
end

-- The size samples' numbers follow the style (the Style module turned on or off changes it).
local function refresh(page)
    for size, sample in pairs(page.state.samples or {}) do
        sample:SetProps({ text = sampleText(size) })
    end
end

ns.Window.AddPage({
    id = "components",
    title = L["Components"],
    description = L[DESCRIPTION],
    group = "developer",
    order = 160,
    controlsHeight = 32,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "button", title = L["Button"] },
        { id = "icon-button", title = L["Icon button"] },
        { id = "switch", title = L["Switch"] },
        { id = "slider", title = L["Slider"] },
        { id = "input", title = L["Input"] },
        { id = "tabs", title = L["Tabs"] },
        { id = "select", title = L["Select"] },
        { id = "surface-and-separator", title = L["Surface and separator"] },
        { id = "text", title = L["Text"] },
        { id = "scroll-area", title = L["Scroll area"] },
    },
    build = build,
    refresh = refresh,
})
