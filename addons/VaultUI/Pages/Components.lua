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
-- (every variant at md, at sm, then at md with hover and with pressed forced on).
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

-- Every Button variant, gradient tones first (Kit.BUTTON_VARIANTS, web-look.md section 5.1).
local VARIANTS = ns.WindowKit.BUTTON_VARIANTS
local SIZE_LABELS = { xs = "Extra small", sm = "Small", md = "Medium", lg = "Large", xl = "Extra large" }
-- The Button rows: every variant at md and sm, then md with hover and pressed forced on.
local BUTTON_ROWS = {
    { size = "md" },
    { size = "sm" },
    { size = "md", force = "hover", label = "Hover" },
    { size = "md", force = "pressed", label = "Pressed" },
}
local TEXT_SIZES = { "xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl" }

-- Locale keys too long for one line (the key is the whole English text, section 8).
local DESCRIPTION = "Every VaultComponentsLib component in every variant and state. "
    .. "They follow the style, the colors and the mode as you change them."
local WRAP_TEXT = "This text wraps at 300 units and stops after two lines, "
    .. "so the end of this long sentence is cut off when it runs past the second line."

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
    kit.Section(stack, L["Button"])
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
    kit.Section(stack, L["Icon button"])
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
    kit.Section(stack, L["Switch"])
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
end

local function buildSliders(page, kit, stack)
    kit.Section(stack, L["Slider"])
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
    kit.Section(stack, L["Input"])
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
    kit.Section(stack, L["Tabs"])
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
    local nav = VCL.Tabs(page.content, {
        orientation = "vertical",
        variant = "nav",
        width = 160,
        items = {
            { heading = L["Group"] },
            { value = "first", label = L["First"] },
            { value = "second", label = L["Second"] },
        },
        onValueChange = onValueChange,
    })
    local height = nav:GetHeight()
    stack:Add(nav, (type(height) == "number" and height > 0) and height or 100)
    track(page, nav, "tabsNav")
end

-- The Select section (build spec select-and-swatch-picker.md section 9).
local SELECT_WIDTH = 200

local function buildSelects(page, kit, stack)
    kit.Section(stack, L["Select"])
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

local function buildSurfaces(_, kit, stack)
    kit.Section(stack, L["Surface and separator"])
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
    local block = addBlock(kit, stack, 48)
    local horizontal = VCL.Separator(block, { orientation = "horizontal", length = BOX_WIDTH })
    horizontal:SetPoint("LEFT", block, "LEFT", 0, 0)
    local vertical = VCL.Separator(block, { orientation = "vertical", length = 48 })
    vertical:SetPoint("TOPLEFT", block, "TOPLEFT", BOX_WIDTH + 16, 0)
end

local function buildText(page, kit, stack)
    kit.Section(stack, L["Text"])
    for _, size in ipairs(TEXT_SIZES) do
        stack:Add(VCL.Text(page.content, { text = size, size = size }))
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
end

local function buildScrollArea(page, kit, stack)
    kit.Section(
        stack,
        L["Scroll area"],
        L["Scroll this area with the mouse wheel; the page scrolls when the pointer is outside it."]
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

ns.Window.AddPage({
    id = "components",
    title = L["Components"],
    description = L[DESCRIPTION],
    group = "developer",
    order = 160,
    controlsHeight = 32,
    build = build,
})
