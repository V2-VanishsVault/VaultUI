-- The Textures page (developer; window spec section 4.5): the library's white textures, tinted at
-- run time, and the layers, masks and shadows built from them (ADR-0029). Textures that packs add
-- (VCL.Textures.AddPack, contract 0.8; VaultUI Media is one) are listed under their pack's name
-- (vcl-media spec section 7.3). Every tile shows the name the texture has in LibSharedMedia.
--
-- Controls: the fill color, and the Width and Height of the example boxes. Every control changes
-- its examples at once with SetProps or VCL.Paint; the library repaints them itself when the
-- style, colors or mode change. Everything is our own frames and textures.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

local TILE_WIDTH, TILE_HEIGHT, TILE_COLUMNS = 208, 72, 3
local TILE_BOX, TILE_TEXTURE, TILE_TEXT_WIDTH = 72, 56, 128
local GRID_WIDTH = TILE_COLUMNS * TILE_WIDTH + (TILE_COLUMNS - 1) * 8
local SMALL_WIDTH, SMALL_HEIGHT = 120, 32

local FILLS = {
    { value = "$primary", label = L["Primary"] },
    { value = "$secondary", label = L["Secondary"] },
    { value = "$destructive", label = L["Destructive"] },
    { value = "$muted", label = L["Neutral"] },
}

local CORNERS = {
    { value = "none", label = L["None"] },
    { value = "sm", label = L["Small"] },
    { value = "md", label = L["Medium"] },
    { value = "lg", label = L["Large"] },
    { value = "xl", label = L["Extra large"] },
    { value = "full", label = L["Full"] },
}

-- "none" stands for `false`: a part field set to false is removed.
local SHADOWS = {
    { value = "none", label = L["None"] },
    { value = "surface", label = L["Surface"] },
    { value = "floating", label = L["Floating"] },
}

local LIGHTING_FILLS = { "azure-50", "crimson-50" } -- then the chosen fill

-- The shadows stand on a stage painted with the mode's own background, so they look as they do
-- anywhere else in that mode. A light backdrop used to stand here in both modes, because V2's
-- dark blue shadow color left the dark background's luminance unchanged; since ADR-0042 dark mode
-- draws shadows in its `$shadow` color, which reads on the dark background. SHADOW_PAD leaves room
-- for the floating shadow's reach (blur 18, 6 down) inside the stage.
local SHADOW_STAGE = "$background"
local SHADOW_PAD = 32

local PACKS_CAPTION = "A texture pack another AddOn added. The last line of each tile is the name other AddOns "
    .. "find the texture under in LibSharedMedia."
local NO_PACKS = "No texture pack is loaded. VaultUI Media adds one."

local DESCRIPTION = "The library's white textures, tinted at run time, and the layers, masks and shadows "
    .. "built from them."
local SHADOWS_CAPTION = "Drawn on the background of the current mode: V2's own colors in light mode, the "
    .. "mode's shadow color in dark mode. A soft falloff on all four sides, offset downward: no seams, and no "
    .. "darker band on the small button."
local LIGHTING_CAPTION = "Gloss and bevel layers on white textures. Each bevel is tinted with a lighter and a "
    .. "darker tone of the box's own color, so its edges look part of the box."
local MASKS_CAPTION = "Corners keep their size as the box grows; Full makes a pill. These boxes have no border: "
    .. "borders cannot be rounded yet."

local spec = {
    id = "textures",
    title = L["Textures"],
    description = L[DESCRIPTION],
    group = "developer",
    order = 120,
    controlsHeight = 116,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "library-textures", title = L["Library textures"] },
        { id = "mask-textures", title = L["Mask textures"] },
        { id = "texture-packs", title = L["Texture packs"] },
        { id = "blend-modes", title = L["Blend modes"] },
        { id = "lighting", title = L["Lighting"] },
        { id = "masks", title = L["Masks"] },
        { id = "shadows", title = L["Shadows"] },
    },
}

-- Fresh parts tables for every box, so no widget shares a props table with another.

local function blendParts(st, which)
    local layer
    if which == 1 then
        layer = { texture = "gloss", color = "azure-50", blend = "ADD", alpha = st.alpha }
    else
        layer = { texture = "bevel-shade", blend = "MOD", alpha = st.alpha }
    end
    return { root = { bg = st.fill, layers = { layer } } }
end

-- Bevel tints. The bevel textures stay white shapes with their strength in alpha; the color is
-- chosen here, from the box's own fill, so a lit edge reads as part of the object and not as
-- white light on top of it (the owner: pure white looked washed out).
--   highlight = color-mix(in oklch, fill 65%, white), drawn with BLEND at alpha 0.7
--   shade     = color-mix(in oklch, fill 55%, black), drawn with BLEND at alpha 0.85
-- OKLCH keeps the fill's hue (white and black take the fill's hue in VCL.Color.MixOKLCH), so the
-- edges are the same color family a few steps lighter and darker. BLEND moves the edge toward
-- that tone and never past it; the texture's ADD default adds light, which clips a light fill to
-- white. At full texture strength the lit edge is the fill about a quarter of the way to white,
-- the shaded edge the fill about 40% of the way to black. The fill is resolved with the current
-- mode's tokens, so spec.refresh works the tints out again after a mode or color change.
local BEVEL_LIGHT, BEVEL_LIGHT_ALPHA = 0.65, 0.7
local BEVEL_DARK, BEVEL_DARK_ALPHA = 0.55, 0.85
local WHITE, BLACK = { 1, 1, 1 }, { 0, 0, 0 }

local function currentTokens()
    local ok, resolved = pcall(VCL.ResolveStyle, VCL.GetGlobalStyle() or "Base", "Surface", { variant = "card" })
    return ok and type(resolved) == "table" and resolved.tokens or nil
end

-- The fill mixed toward `toward` (white or black), `p` of the fill, as an opaque color table;
-- nil when the fill does not resolve (the layer then keeps the texture's own default tint).
local function bevelTone(bg, tokens, toward, p)
    local r, g, b = VCL.Color.Resolve(bg, tokens)
    if not r then
        return nil
    end
    local mr, mg, mb = VCL.Color.MixOKLCH(r, g, b, toward[1], toward[2], toward[3], p)
    return { mr, mg, mb, 1 }
end

local function lightingParts(bg)
    local tokens = currentTokens()
    return {
        root = {
            bg = bg,
            layers = {
                { texture = "gloss", blend = "ADD", alpha = 0.25 },
                {
                    texture = "bevel-highlight",
                    color = bevelTone(bg, tokens, WHITE, BEVEL_LIGHT),
                    blend = "BLEND",
                    alpha = BEVEL_LIGHT_ALPHA,
                },
                {
                    texture = "bevel-shade",
                    color = bevelTone(bg, tokens, BLACK, BEVEL_DARK),
                    blend = "BLEND",
                    alpha = BEVEL_DARK_ALPHA,
                },
            },
        },
    }
end

local function paintLighting(st)
    for i, box in ipairs(st.lightingBoxes) do
        box:SetProps({ parts = lightingParts(LIGHTING_FILLS[i] or st.fill) })
    end
end

local function maskParts(st, radius)
    return { root = { bg = st.fill, mask = true, radius = radius or st.corners } }
end

local function shadowParts(st)
    local shadow = st.shadow
    if shadow == "none" then
        shadow = false
    end
    return { root = { shadow = shadow } }
end

-- The body column. Items are replayed by layout() whenever a height changes.

local function addItem(st, region, extent, section)
    st.items[#st.items + 1] = { region = region, extent = extent, section = section }
end

-- A section heading and its caption; with sectionId, the heading is bound as that section for the
-- window's section links.
local function addSection(page, title, caption, sectionId)
    local st = page.state
    local heading = page.kit.Heading(page.content, title)
    page.kit.BindSection(page.content, sectionId, heading)
    addItem(st, heading, nil, true)
    if caption then
        addItem(st, page.kit.Caption(page.content, caption, page.kit.CONTENT_WIDTH))
    end
end

local function layout(page)
    local st, kit = page.state, page.kit
    local stack = st.stack
    stack:Reset()
    for _, item in ipairs(st.items) do
        if item.section and stack.count > 0 then
            stack:Space(math.max(0, kit.SECTION_GAP - stack.gap))
        end
        local extent = item.extent
        if type(extent) == "function" then
            extent = extent()
        end
        stack:Add(item.region, extent)
    end
    page.body:SetContentHeight(stack:Extent())
end

-- A plain row frame in the body, `height` tall (a number or a function giving it).
local function rowFrame(page, height)
    local row = CreateFrame("Frame", nil, page.content)
    row:SetSize(page.kit.CONTENT_WIDTH, type(height) == "function" and height() or height)
    addItem(page.state, row, height)
    return row
end

-- A body row with a label, then controls 8 apart from x 104, centred on 32 units.
local function labelledRow(page, labelText)
    local kit = page.kit
    local row = rowFrame(page, kit.ROW_HEIGHT)
    local label = VCL.Text(row, { text = labelText, size = "base" })
    label:SetPoint("LEFT", row, "TOPLEFT", 0, -kit.ROW_HEIGHT / 2)
    return row,
        kit.Stack(row, {
            direction = "horizontal",
            x = kit.LABEL_WIDTH + kit.GAP,
            height = kit.ROW_HEIGHT,
        })
end

-- Texture tiles (the library's and the packs'): an inset box with the texture, and four lines of text.

local function paintTile(st, tile)
    local entry = tile.entry
    if entry.kind == "mask" then
        VCL.Paint(tile.texture, { texture = entry.name, color = "$foreground" })
    else
        VCL.Paint(tile.texture, { texture = entry.name, color = st.fill, blend = entry.blend })
    end
end

-- The tile's last line: the LibSharedMedia name, or that the texture is not registered there
-- (masks, sprites and sheets have no LSM type; a file the client does not know yet is skipped).
local function lsmText(entry)
    if entry.lsmName then
        return string.format(L["LSM: %s"], entry.lsmName)
    end
    return L["Not in LibSharedMedia"]
end

local function textureTile(page, parent, entry)
    local kit = page.kit
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(TILE_WIDTH, TILE_HEIGHT)
    local box = VCL.Surface(frame, { variant = "inset", width = TILE_BOX, height = TILE_BOX })
    box:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local texture = kit.Texture(box, TILE_TEXTURE, TILE_TEXTURE)
    texture:SetPoint("CENTER", box, "CENTER", 0, 0)

    local lines = kit.Stack(frame, { x = TILE_BOX + kit.GAP, y = 2, gap = 4, width = TILE_TEXT_WIDTH })
    local name = VCL.Text(frame, { text = entry.name, size = "base", width = TILE_TEXT_WIDTH, maxLines = 1 })
    lines:Add(name, 14)
    local size = VCL.Text(frame, {
        text = string.format(L["%s, %d x %d"], tostring(entry.kind), entry.width or 0, entry.height or 0),
        size = "base",
        tone = "muted",
        width = TILE_TEXT_WIDTH,
        maxLines = 1,
    })
    lines:Add(size, 14)
    local blend = VCL.Text(frame, {
        text = string.format(L["Blend: %s"], tostring(entry.blend)),
        size = "base",
        tone = "muted",
        width = TILE_TEXT_WIDTH,
        maxLines = 1,
    })
    lines:Add(blend, 14)
    local lsm = VCL.Text(frame, {
        text = lsmText(entry),
        size = "base",
        tone = "muted",
        width = TILE_TEXT_WIDTH,
        maxLines = 1,
    })
    lines:Add(lsm, 14)

    local tile = { frame = frame, box = box, texture = texture, entry = entry, lsm = lsm }
    paintTile(page.state, tile)
    return tile
end

local function tileGrid(page, entries, into)
    local kit = page.kit
    local holder = CreateFrame("Frame", nil, page.content)
    local grid = kit.Grid(holder, { columns = TILE_COLUMNS, cellWidth = TILE_WIDTH, cellHeight = TILE_HEIGHT })
    for _, entry in ipairs(entries) do
        local tile = textureTile(page, holder, entry)
        grid:Add(tile.frame)
        into[#into + 1] = tile
    end
    holder:SetSize(GRID_WIDTH, grid:Extent())
    addItem(page.state, holder, grid:Extent())
    return holder
end

local function textureList()
    local ok, list = pcall(VCL.TextureList)
    if not ok or type(list) ~= "table" then
        return {}
    end
    return list
end

-- The library's own textures of the given kinds (pack textures have their own sections).
local function libraryEntries(kinds)
    local out = {}
    for _, entry in ipairs(textureList()) do
        if entry.pack == nil and kinds[entry.kind] then
            out[#out + 1] = entry
        end
    end
    return out
end

-- Every pack's textures, grouped by pack name: { { name, entries } }, packs sorted by name and
-- textures in TextureList's (name) order.
local function packGroups()
    local byName, groups = {}, {}
    for _, entry in ipairs(textureList()) do
        local pack = entry.pack
        if pack ~= nil then
            local group = byName[pack]
            if not group then
                group = { name = tostring(pack), entries = {} }
                byName[pack] = group
                groups[#groups + 1] = group
            end
            group.entries[#group.entries + 1] = entry
        end
    end
    table.sort(groups, function(a, b)
        return a.name < b.name
    end)
    return groups
end

-- Changes made by the controls.

local function setFill(page, fill)
    local st = page.state
    st.fill = fill
    for _, tile in ipairs(st.fillTiles) do
        paintTile(st, tile)
    end
    for _, tile in ipairs(st.packTiles) do
        paintTile(st, tile)
    end
    st.blendBoxes[1]:SetProps({ parts = blendParts(st, 1) })
    st.blendBoxes[2]:SetProps({ parts = blendParts(st, 2) })
    paintLighting(st)
    st.maskBoxes[1]:SetProps({ parts = maskParts(st) })
    st.maskBoxes[2]:SetProps({ parts = maskParts(st) })
    st.maskBoxes[3]:SetProps({ parts = maskParts(st, "full") })
end

local function setSize(page, width, height)
    local st, kit = page.state, page.kit
    st.width = width or st.width
    st.height = height or st.height
    st.widthValue:SetProps({ text = kit.Format(st.width, 0) })
    st.heightValue:SetProps({ text = kit.Format(st.height, 0) })
    for _, list in ipairs({ st.blendBoxes, st.lightingBoxes }) do
        for _, box in ipairs(list) do
            box:SetProps({ width = st.width, height = st.height })
        end
    end
    st.maskBoxes[1]:SetProps({ width = st.width, height = st.height })
    st.shadowBox:SetProps({ width = st.width, height = st.height })
    st.shadowStage:SetProps({ height = st.shadowExtent() })
    for _, row in ipairs(st.sizedRows) do
        row.frame:SetHeight(row.extent())
    end
    layout(page)
end

local function setAlpha(page, alpha)
    local st = page.state
    st.alpha = alpha
    st.alphaValue:SetProps({ text = page.kit.Format(alpha, 2) })
    st.blendBoxes[1]:SetProps({ parts = blendParts(st, 1) })
    st.blendBoxes[2]:SetProps({ parts = blendParts(st, 2) })
end

local function setCorners(page, corners)
    local st = page.state
    st.corners = corners
    st.maskBoxes[1]:SetProps({ parts = maskParts(st) })
    st.maskBoxes[2]:SetProps({ parts = maskParts(st) })
end

local function setShadow(page, shadow)
    local st = page.state
    st.shadow = shadow
    st.shadowBox:SetProps({ parts = shadowParts(st) })
    st.shadowButton:SetProps({ parts = shadowParts(st) })
end

-- A row of boxes, `gap` apart, top-aligned; its height follows the tallest.
local function boxRow(page, extent)
    local st = page.state
    local row = rowFrame(page, extent)
    st.sizedRows[#st.sizedRows + 1] = { frame = row, extent = extent }
    return row
end

local function chain(row, boxes)
    for i, box in ipairs(boxes) do
        box:ClearAllPoints()
        if i == 1 then
            box:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
        else
            box:SetPoint("TOPLEFT", boxes[i - 1], "TOPRIGHT", 8, 0)
        end
    end
end

local function buildControls(page)
    local st, kit = page.state, page.kit
    local controls = page.controls

    local fillRow = kit.ControlRow(controls, 1, L["Fill"])
    st.fillTabs = VCL.Tabs(controls, {
        variant = "segmented",
        size = "sm",
        items = FILLS,
        value = st.fill,
        onValueChange = function(_, details)
            setFill(page, details.value)
        end,
    })
    fillRow:Add(st.fillTabs)

    local widthRow = kit.ControlRow(controls, 2, L["Width"])
    st.widthSlider = VCL.Slider(controls, {
        min = 60,
        max = 208,
        step = 4,
        value = st.width,
        width = 160,
        onValueChange = function(_, details)
            setSize(page, details.value, nil)
        end,
    })
    widthRow:Add(st.widthSlider, 160)
    st.widthValue = VCL.Text(controls, { text = kit.Format(st.width, 0), size = "base" })
    widthRow:Add(st.widthValue)

    local heightRow = kit.ControlRow(controls, 3, L["Height"])
    st.heightSlider = VCL.Slider(controls, {
        min = 24,
        max = 120,
        step = 4,
        value = st.height,
        width = 160,
        onValueChange = function(_, details)
            setSize(page, nil, details.value)
        end,
    })
    heightRow:Add(st.heightSlider, 160)
    st.heightValue = VCL.Text(controls, { text = kit.Format(st.height, 0), size = "base" })
    heightRow:Add(st.heightValue)
end

local function buildBody(page)
    local st, kit = page.state, page.kit
    local function sized()
        return st.height
    end

    -- 1 and 2: the library's textures.
    local libraryCaption = "Every white texture VaultComponentsLib ships, tinted with the fill color and drawn "
        .. "with its own blend mode."
    addSection(page, L["Library textures"], L[libraryCaption], "library-textures")
    tileGrid(page, libraryEntries({ fill = true, highlight = true, shade = true }), st.fillTiles)
    addSection(page, L["Mask textures"], nil, "mask-textures")
    tileGrid(page, libraryEntries({ mask = true }), st.maskTiles)

    -- 2b: the texture packs added, one section headed by each pack's name.
    local groups = packGroups()
    if #groups == 0 then
        addSection(page, L["Texture packs"], L[NO_PACKS], "texture-packs")
    end
    for index, group in ipairs(groups) do
        local section = { name = group.name, tiles = {} }
        local first = #st.items + 1
        -- The packs are known only at build: the first pack's heading is the "texture-packs" section.
        addSection(page, group.name, L[PACKS_CAPTION], index == 1 and "texture-packs" or nil)
        section.heading = st.items[first].region
        tileGrid(page, group.entries, section.tiles)
        for _, tile in ipairs(section.tiles) do
            st.packTiles[#st.packTiles + 1] = tile
        end
        st.packSections[#st.packSections + 1] = section
    end

    -- 3: blend modes, with the layer alpha.
    addSection(page, L["Blend modes"], nil, "blend-modes")
    local _, alphaRow = labelledRow(page, L["Layer alpha"])
    st.alphaSlider = VCL.Slider(alphaRow.parent, {
        min = 0,
        max = 1,
        step = 0.05,
        value = st.alpha,
        width = 160,
        onValueChange = function(_, details)
            setAlpha(page, details.value)
        end,
    })
    alphaRow:Add(st.alphaSlider, 160)
    st.alphaValue = VCL.Text(alphaRow.parent, { text = kit.Format(st.alpha, 2), size = "base" })
    alphaRow:Add(st.alphaValue)
    local blendRow = boxRow(page, sized)
    for which = 1, 2 do
        st.blendBoxes[which] = VCL.Surface(blendRow, {
            variant = "card",
            width = st.width,
            height = st.height,
            parts = blendParts(st, which),
        })
    end
    chain(blendRow, st.blendBoxes)
    addItem(st, kit.Caption(page.content, L["ADD only lightens what is behind it."], kit.CONTENT_WIDTH))
    addItem(
        st,
        kit.Caption(
            page.content,
            L["MOD only darkens what is behind it. Watch whether the layer alpha changes it."],
            kit.CONTENT_WIDTH
        )
    )

    -- 4: lighting.
    addSection(page, L["Lighting"], L[LIGHTING_CAPTION], "lighting")
    local lightingRow = boxRow(page, sized)
    for i = 1, 3 do
        st.lightingBoxes[i] = VCL.Surface(lightingRow, {
            variant = "card",
            width = st.width,
            height = st.height,
            parts = lightingParts(LIGHTING_FILLS[i] or st.fill),
        })
    end
    chain(lightingRow, st.lightingBoxes)

    -- 5: masks. Muted surfaces have no border: a border would draw square corners.
    addSection(page, L["Masks"], nil, "masks")
    local _, cornersRow = labelledRow(page, L["Corners"])
    st.cornersTabs = VCL.Tabs(cornersRow.parent, {
        variant = "segmented",
        size = "sm",
        items = CORNERS,
        value = st.corners,
        onValueChange = function(_, details)
            setCorners(page, details.value)
        end,
    })
    cornersRow:Add(st.cornersTabs)
    local maskRow = boxRow(page, function()
        return math.max(st.height, SMALL_HEIGHT)
    end)
    st.maskBoxes[1] = VCL.Surface(maskRow, {
        variant = "muted",
        width = st.width,
        height = st.height,
        parts = maskParts(st),
    })
    st.maskBoxes[2] = VCL.Surface(maskRow, {
        variant = "muted",
        width = SMALL_WIDTH,
        height = SMALL_HEIGHT,
        parts = maskParts(st),
    })
    st.maskBoxes[3] = VCL.Surface(maskRow, {
        variant = "muted",
        width = SMALL_WIDTH,
        height = SMALL_HEIGHT,
        parts = maskParts(st, "full"),
    })
    chain(maskRow, st.maskBoxes)
    addItem(st, kit.Caption(page.content, L[MASKS_CAPTION], kit.CONTENT_WIDTH))

    -- 6: shadows.
    addSection(page, L["Shadows"], nil, "shadows")
    local _, shadowRow = labelledRow(page, L["Shadow"])
    st.shadowTabs = VCL.Tabs(shadowRow.parent, {
        variant = "segmented",
        size = "sm",
        items = SHADOWS,
        value = st.shadow,
        onValueChange = function(_, details)
            setShadow(page, details.value)
        end,
    })
    shadowRow:Add(st.shadowTabs)
    st.shadowExtent = function()
        return math.max(st.height, 32) + 2 * SHADOW_PAD
    end
    local stageRow = boxRow(page, st.shadowExtent)
    st.shadowStage = VCL.Surface(stageRow, {
        variant = "muted",
        width = kit.CONTENT_WIDTH,
        height = st.shadowExtent(),
        parts = { root = { bg = SHADOW_STAGE } },
    })
    st.shadowStage:SetPoint("TOPLEFT", stageRow, "TOPLEFT", 0, 0)
    st.shadowBox = VCL.Surface(st.shadowStage, {
        variant = "card",
        width = st.width,
        height = st.height,
        parts = shadowParts(st),
    })
    st.shadowBox:SetPoint("TOPLEFT", st.shadowStage, "TOPLEFT", SHADOW_PAD, -SHADOW_PAD)
    st.shadowButton = VCL.Button(st.shadowStage, { label = L["Shadow"], size = "md", parts = shadowParts(st) })
    st.shadowButton:SetPoint("TOPLEFT", st.shadowBox, "TOPRIGHT", 2 * SHADOW_PAD, 0)
    addItem(st, kit.Caption(page.content, L[SHADOWS_CAPTION], kit.CONTENT_WIDTH))
end

function spec.build(page)
    local st, kit = page.state, page.kit
    st.fill, st.width, st.height = "$primary", 160, 64
    st.alpha, st.corners, st.shadow = 1, "md", "surface"
    st.items, st.sizedRows = {}, {}
    st.fillTiles, st.maskTiles = {}, {}
    st.packTiles, st.packSections = {}, {}
    st.blendBoxes, st.lightingBoxes, st.maskBoxes = {}, {}, {}
    st.stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })

    buildControls(page)
    buildBody(page)
    layout(page)
end

-- The bevel tints are colors worked out from the mode's tokens, not token names, so they are
-- worked out again on each show and after a mode, accent or surface change (ns.Window.Refresh).
-- SetProps only: refresh creates no frames.
function spec.refresh(page)
    paintLighting(page.state)
end

ns.Window.AddPage(spec)
