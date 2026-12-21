-- The Icons developer page (docs/plan/settings-minimap-icons.md section 3.5; ADR-0090): every icon
-- of a registered icon set (VCL.IconSets, since contract 0.9), drawn at a chosen size, with its
-- key. VaultUI Media adds the two sets, "vault-mono" and "vault-color"; any AddOn may add more.
-- With no set registered (VaultUI Media off) the page says where the sets come from; with a
-- VaultComponentsLib older than contract 0.9 (no VCL.IconSets) it says the library is too old.
--
-- Controls (3 rows): the set (a VCL.Select of every registered set), the size (Tabs: 16, 24, 32,
-- 48, 64 units) and the mono tint (Kit.SwatchPicker over V2's families at step 50, and a
-- Foreground button that goes back to "$foreground"). The tint applies to a mono set only; the
-- picker is off while a color set is shown. The choices are this session's only (page.state):
-- no player setting yet, one arrives with the first window that draws these icons.
--
-- Sections: `icons` (the grid of the chosen set) and `sets` (one line per registered set).
-- Tiles and set lines come from pools, so refresh creates no frames once the lists have been as
-- long. refresh lists the sets again (an AddOn can add one at any time) and draws every icon
-- again with VCL.IconSets.Apply, which resolves its colors with the current mode's tokens: a mono
-- icon's default "$foreground" tint follows a mode or accent change at once, while VaultUI Media's
-- color recipes are fixed V2 palette colors and look the same in every mode. hide stops the tint
-- picker's selection glow.
-- VCL.IconSets' functions are looked up at each call, so specs can wrap them.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

local SIZES = { 16, 24, 32, 48, 64 }
local DEFAULT_SIZE = 32
local DEFAULT_SET = "vault-mono"
local DEFAULT_TINT = "$foreground"
local TINT_STEP = "50"

local TILE_WIDTH, TILE_COLUMNS = 120, 5
local ICON_BOX = 64 -- the largest size: every icon is centred in a box this tall
local KEY_GAP, KEY_HEIGHT = 6, 16
local TILE_HEIGHT = ICON_BOX + KEY_GAP + KEY_HEIGHT
local SET_LINE_HEIGHT = 20
local SELECT_WIDTH = 200
local SUMMARY_WIDTH = 240
-- The tint picker: V2's 30 families in two rows of 15, small enough for one 32-unit control row.
local PICKER_COLUMNS, PICKER_CELL, PICKER_GAP = 15, 14, 2

local DESCRIPTION = "Every icon of the icon sets other AddOns add, drawn at the size you choose. "
    .. "VaultUI Media adds a white set you can tint and a full-color set."
local NO_SETS = "No icon set is loaded. The sets come from VaultUI Media: turn it on and reload."
local NO_REGISTRY = "This VaultComponentsLib has no icon-set registry (it needs contract 0.9). "
    .. "Update VaultComponentsLib and reload."
local MONO_CAPTION = "%s: %d icons, one white layer each, tinted with the color you choose."
local COLOR_CAPTION = "%s: %d icons, each a white base with highlight and shade layers, colored by its "
    .. "recipe. The tint does not apply."
local SETS_CAPTION = 'Every registered set. An icon is named "<set>:<name>" in VCL.IconSets.'

local spec = {
    id = "icons",
    title = L["Icons"],
    description = L[DESCRIPTION],
    group = "developer",
    order = 168,
    controlsHeight = 116,
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "icons", title = L["Icons"] },
        { id = "sets", title = L["Icon sets"] },
    },
}

local function api()
    return VCL.IconSets
end

-- Every registered set's summary, or an empty list (the library has no registry).
local function setList()
    local sets = api()
    if not sets or type(sets.List) ~= "function" then
        return {}
    end
    local ok, list = pcall(sets.List)
    if not ok or type(list) ~= "table" then
        return {}
    end
    return list
end

local function findSet(list, id)
    for _, set in ipairs(list) do
        if set.id == id then
            return set
        end
    end
    return nil
end

-- The set to show: the one chosen, else vault-mono, else the first.
local function pickSet(list, chosen)
    return findSet(list, chosen) or findSet(list, DEFAULT_SET) or list[1]
end

local function sizesText(sizes)
    local parts = {}
    for i, size in ipairs(sizes or {}) do
        parts[i] = tostring(size)
    end
    return table.concat(parts, ", ")
end

-- The body column, replayed by layout() whenever a list's length changes.

local function layout(page)
    local st, kit = page.state, page.kit
    local stack = st.stack
    stack:Reset()
    stack:Add(st.iconsHeading)
    stack:Add(st.iconsCaption)
    stack:Add(st.grid, st.gridExtent)
    stack:Space(math.max(0, kit.SECTION_GAP - stack.gap))
    stack:Add(st.setsHeading)
    stack:Add(st.setsCaption)
    stack:Add(st.setLines, st.setLinesExtent)
    page.body:SetContentHeight(stack:Extent())
end

-- One pooled tile: a box the icon is centred in, and the icon's key under it.
local function createTile(page)
    local tile = CreateFrame("Frame", nil, page.state.grid)
    tile:SetSize(TILE_WIDTH, TILE_HEIGHT)
    tile.box = CreateFrame("Frame", nil, tile)
    tile.box:SetSize(TILE_WIDTH, ICON_BOX)
    tile.box:SetPoint("TOPLEFT", tile, "TOPLEFT", 0, 0)
    tile.icon = CreateFrame("Frame", nil, tile.box)
    tile.icon:SetSize(DEFAULT_SIZE, DEFAULT_SIZE)
    tile.icon:SetPoint("CENTER", tile.box, "CENTER", 0, 0)
    tile.key = VCL.Text(tile, { text = "", size = "base", width = TILE_WIDTH, maxLines = 1 })
    tile.key:SetPoint("TOPLEFT", tile, "TOPLEFT", 0, -(ICON_BOX + KEY_GAP))
    return tile
end

local function createSetLine(page)
    local line = VCL.Text(page.state.setLines, { text = "", size = "base", width = page.kit.CONTENT_WIDTH })
    return line
end

-- Draws one icon on its tile. A mono set takes the tint; a color set keeps its recipe's colors.
local function drawTile(st, tile, set, name)
    local sets = api()
    local ref = set.id .. ":" .. name
    tile.ref = ref
    tile.key:SetProps({ text = name })
    local opts = { size = st.size }
    if set.style == "mono" then
        opts.color = st.tint
    end
    local ok, drawn = pcall(sets.Apply, tile.icon, ref, opts)
    tile.drawn = ok and drawn == true
    tile:Show()
end

local function drawGrid(page, set)
    local st, kit = page.state, page.kit
    st.tiles:ReleaseAll()
    st.shown = {}
    local names = {}
    if set then
        local ok, list = pcall(api().Names, set.id)
        names = ok and type(list) == "table" and list or {}
    end
    local grid = kit.Grid(st.grid, { columns = TILE_COLUMNS, cellWidth = TILE_WIDTH, cellHeight = TILE_HEIGHT })
    for _, name in ipairs(names) do
        local tile = st.tiles:Acquire()
        grid:Add(tile)
        drawTile(st, tile, set, name)
        st.shown[#st.shown + 1] = tile
    end
    st.gridExtent = grid:Extent()
    st.grid:SetHeight(math.max(1, st.gridExtent))
end

local function drawSetLines(page, list)
    local st = page.state
    st.lines:ReleaseAll()
    st.setTexts = {}
    for i, set in ipairs(list) do
        local line = st.lines:Acquire()
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", st.setLines, "TOPLEFT", 0, -(i - 1) * SET_LINE_HEIGHT)
        local text = string.format(
            L["%s (%s): %s, %d icons, %s px files"],
            tostring(set.name),
            tostring(set.id),
            tostring(set.style),
            tonumber(set.count) or 0,
            sizesText(set.sizes)
        )
        line:SetProps({ text = text })
        line:Show()
        st.setTexts[i] = text
    end
    st.setLinesExtent = #list * SET_LINE_HEIGHT
    st.setLines:SetHeight(math.max(1, st.setLinesExtent))
end

-- Brings the controls in line with the chosen set: the Select's options and value, the summary
-- next to it, and whether the tint applies.
local function syncControls(page, list, set)
    local st = page.state
    local options = {}
    for i, entry in ipairs(list) do
        options[i] = { value = entry.id, label = tostring(entry.name) }
    end
    st.setSelect:SetOptions(options)
    st.setSelect:SetValue(set and set.id or nil)
    st.setSelect:SetDisabled(set == nil)
    st.sizeTabs:SetDisabled(set == nil)

    local tintable = set ~= nil and set.style == "mono"
    st.tintPicker:SetDisabled(not tintable)
    st.tintPicker:SetSelected(st.tintFamily)
    st.foregroundButton:SetDisabled(not tintable or st.tintFamily == nil)

    local summary = ""
    if set then
        summary = string.format(L["%s, %d icons"], tostring(set.style), tonumber(set.count) or 0)
    end
    st.summary:SetProps({ text = summary })
end

-- Lists the sets again and draws the chosen one.
local function draw(page)
    local st = page.state
    local list = setList()
    local set = pickSet(list, st.setId)
    st.setId = set and set.id or nil

    syncControls(page, list, set)
    local sets = api()
    local empty = (sets and type(sets.List) == "function") and L[NO_SETS] or L[NO_REGISTRY]
    if not set then
        st.iconsCaption:SetProps({ text = empty })
    elseif set.style == "mono" then
        st.iconsCaption:SetProps({
            text = string.format(L[MONO_CAPTION], tostring(set.name), tonumber(set.count) or 0),
        })
    else
        st.iconsCaption:SetProps({
            text = string.format(L[COLOR_CAPTION], tostring(set.name), tonumber(set.count) or 0),
        })
    end
    st.setsCaption:SetProps({ text = #list > 0 and L[SETS_CAPTION] or empty })
    drawGrid(page, set)
    drawSetLines(page, list)
    layout(page)
end

-- Changes made by the controls.

local function chooseSet(page, id)
    page.state.setId = id
    draw(page)
end

local function chooseSize(page, value)
    local size = tonumber(value)
    if not size then
        return
    end
    page.state.size = size
    draw(page)
end

local function chooseTint(page, family)
    local st = page.state
    st.tintFamily = family
    st.tint = family and (family .. "-" .. TINT_STEP) or DEFAULT_TINT
    draw(page)
end

local function sizeItems()
    local out = {}
    for i, size in ipairs(SIZES) do
        out[i] = { value = tostring(size), label = tostring(size) }
    end
    return out
end

local function buildControls(page)
    local st, kit = page.state, page.kit
    local controls = page.controls

    local setRow = kit.ControlRow(controls, 1, L["Set"])
    st.setSelect = VCL.Select(controls, {
        width = SELECT_WIDTH,
        size = "sm",
        placeholder = L["No icon sets"],
        onValueChange = function(_, details)
            if details and type(details.value) == "string" then
                chooseSet(page, details.value)
            end
        end,
    })
    setRow:Add(st.setSelect, SELECT_WIDTH)
    st.summary = VCL.Text(controls, { text = "", size = "base", tone = "muted", width = SUMMARY_WIDTH, maxLines = 1 })
    setRow:Add(st.summary, SUMMARY_WIDTH)

    local sizeRow = kit.ControlRow(controls, 2, L["Size"])
    st.sizeTabs = VCL.Tabs(controls, {
        variant = "segmented",
        size = "sm",
        items = sizeItems(),
        value = tostring(st.size),
        onValueChange = function(_, details)
            if details then
                chooseSize(page, details.value)
            end
        end,
    })
    sizeRow:Add(st.sizeTabs)

    local tintRow = kit.ControlRow(controls, 3, L["Tint"])
    st.tintPicker = kit.SwatchPicker(controls, {
        step = TINT_STEP,
        columns = PICKER_COLUMNS,
        cell = PICKER_CELL,
        gap = PICKER_GAP,
        guard = st.guard,
        onPick = function(name)
            chooseTint(page, name)
        end,
    })
    tintRow:Add(st.tintPicker)
    st.foregroundButton = VCL.Button(controls, {
        label = L["Foreground"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            chooseTint(page, nil)
        end,
    })
    tintRow:Add(st.foregroundButton)
end

local function buildBody(page)
    local st, kit = page.state, page.kit
    local content = page.content
    st.stack = kit.Stack(content, { width = kit.CONTENT_WIDTH })

    st.iconsHeading = kit.Heading(content, L["Icons"])
    kit.BindSection(content, "icons", st.iconsHeading)
    st.iconsCaption = kit.Caption(content, "", kit.CONTENT_WIDTH)
    st.grid = CreateFrame("Frame", nil, content)
    st.grid:SetSize(TILE_COLUMNS * TILE_WIDTH + (TILE_COLUMNS - 1) * kit.GAP, 1)
    st.gridExtent = 0

    st.setsHeading = kit.Heading(content, L["Icon sets"])
    kit.BindSection(content, "sets", st.setsHeading)
    st.setsCaption = kit.Caption(content, "", kit.CONTENT_WIDTH)
    st.setLines = CreateFrame("Frame", nil, content)
    st.setLines:SetSize(kit.CONTENT_WIDTH, 1)
    st.setLinesExtent = 0

    st.tiles = kit.Pool(function()
        return createTile(page)
    end)
    st.lines = kit.Pool(function()
        return createSetLine(page)
    end)
end

function spec.build(page)
    local st = page.state
    st.size = DEFAULT_SIZE
    st.tint = DEFAULT_TINT
    st.tintFamily = nil
    st.setId = nil
    st.shown, st.setTexts = {}, {}
    st.guard = ns.Errors.NewGuard("VaultUI page icons tint")
    buildControls(page)
    buildBody(page)
    draw(page)
end

-- Every show and every style, mode or accent change: list the sets again and draw every icon.
-- SetProps, Apply and pooled frames only, once the lists have been as long.
function spec.refresh(page)
    draw(page)
end

function spec.hide(page)
    page.state.tintPicker:StopGlow()
end

ns.Window.AddPage(spec)
