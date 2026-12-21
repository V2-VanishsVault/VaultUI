-- The Gradients page (developer; window spec section 4.6): the V2 gradient sampler the library
-- ships, drawn with textures, plus check tiles for each drawing technique.
--
-- Controls: the pack, the group (arrows that wrap) with Unpaint, and the preview's Width and
-- Height. The strips select a gradient into the preview with a plain Button (no visuals) over
-- each. Every texture comes from Kit.Texture; VCL.Paint repaints them itself when the theme
-- changes, so the theme gradient tiles follow the theme bar.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

local STRIP_WIDTH, STRIP_HEIGHT, STRIP_TOP, STRIP_ROW = 640, 24, 16, 40
local CHECK_WIDTH, CHECK_HEIGHT, CHECK_CELL = 200, 50, 114
local THEME_WIDTH, THEME_HEIGHT, THEME_CELL = 96, 40, 60

-- Short pack names keyed by id: the packs' own labels do not fit in the Tabs.
local SHORT_PACKS = {
    color = L["Color"],
    synthwave = L["Synthwave"],
    cyberpunk = L["Cyberpunk"],
    pastel = L["Pastel"],
    pop = L["Pop"],
    ["rare-earth"] = L["Rare earth"],
}

local SUBLEVEL_CAPTION = "Drawn at sublevel 6: a two-color stand-in, because there are not enough sublevels left "
    .. "for the pieces."
local DESCRIPTION = "The V2 gradient packs VaultComponentsLib ships, drawn with textures. Pick a pack and a group, "
    .. "then a gradient."

-- The check tiles, in order. `id` is set for a sampler id, so a missing one shows a note instead.
local CHECKS = {
    {
        paint = { gradient = { kind = "linear", angle = 0, stops = { "white", "black" } } },
        caption = L["Angle 0: black at the top, white at the bottom."],
    },
    {
        paint = { gradient = { kind = "linear", angle = 90, stops = { "white", "black" } } },
        caption = L["Angle 90: black on the right."],
    },
    { paint = "$primary", caption = L["The accent color, flat."] },
    { id = "pop/carnival", caption = L["Smooth bands left to right, with no gaps between them."] },
    {
        id = "rare-earth/weathered-dirt",
        caption = L["Diagonal stripes clipped exactly to the box, nothing outside it."],
    },
    { id = "synthwave/black-hole", caption = L["A roughly elliptical radial gradient with no seams."] },
    {
        id = "synthwave/black-hole",
        sublevel = 6,
        caption = L[SUBLEVEL_CAPTION],
    },
    { id = "synthwave/coral-whirl-vortex", caption = L["A conic sweep: look for a seam or pinch near the center."] },
    { id = "cyberpunk/digital-cluster", caption = L["Three soft blobs: right of center, left, and bottom right."] },
}

local THEME_GRADIENTS = {
    { token = "$primary", label = L["Primary"] },
    { token = "$secondary", label = L["Secondary"] },
    { token = "$tertiary", label = L["Tertiary"] },
    { token = "$accent", label = L["Accent"] },
    { token = "$destructive", label = L["Destructive"] },
    { token = "$success", label = L["Success"] },
    { token = "$warning", label = L["Warning"] },
    { token = "$info", label = L["Info"] },
}

local spec = {
    id = "gradients",
    title = L["Gradients"],
    description = L[DESCRIPTION],
    group = "developer",
    order = 130,
    controlsHeight = 116,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "in-this-group", title = L["In this group"] },
        { id = "checks", title = L["Checks"] },
        { id = "theme-gradients", title = L["Theme gradients"] },
    },
}

--- The Tabs items for the packs: every VCL.Gradient.Packs() entry except "class", with the short
--- labels (a pack id not in the table keeps its own label). Internal, for specs.
function spec.PackItems()
    local items = {}
    for _, pack in ipairs(VCL.Gradient.Packs()) do
        if pack.id ~= "class" then
            items[#items + 1] = { value = pack.id, label = SHORT_PACKS[pack.id] or pack.label or pack.id }
        end
    end
    return items
end

spec.CHECKS = CHECKS

-- The body column. Items are replayed by layout() whenever a height changes.

local function addItem(st, region, extent, section)
    st.items[#st.items + 1] = { region = region, extent = extent, section = section }
end

-- A section heading; with sectionId, bound as that section for the window's section links.
local function addSection(page, title, sectionId)
    local heading = page.kit.Heading(page.content, title)
    page.kit.BindSection(page.content, sectionId, heading)
    addItem(page.state, heading, nil, true)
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

-- The preview.

local function techniqueText(id)
    local model = VCL.Gradient.Get(id)
    local technique = model and VCL.Gradient.Technique(model)
    return string.format(L["Technique: %s"], tostring(technique or "-"))
end

local function selectGradient(page, id)
    local st = page.state
    st.selected = id
    if id then
        VCL.Paint(st.preview, id)
        st.idText:SetProps({ text = id })
        st.techniqueText:SetProps({ text = techniqueText(id) })
    else
        VCL.Unpaint(st.preview)
        st.idText:SetProps({ text = "" })
        st.techniqueText:SetProps({ text = "" })
    end
end

local function unpaint(page)
    local st = page.state
    VCL.Unpaint(st.preview)
    st.techniqueText:SetProps({ text = L["Unpainted: plain white, with no tint left."] })
end

-- The strips of the current group, from a pool.

local function createStrip(page)
    local kit = page.kit
    local st = page.state
    local frame = CreateFrame("Frame", nil, st.stripHolder)
    frame:SetSize(STRIP_WIDTH, STRIP_ROW)
    local idText = VCL.Text(frame, { text = "", size = "sm", tone = "muted" })
    idText:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    local texture = kit.Texture(frame, STRIP_WIDTH, STRIP_HEIGHT)
    texture:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -STRIP_TOP)
    local strip = { frame = frame, idText = idText, texture = texture }
    local button = CreateFrame("Button", nil, frame)
    button:SetAllPoints(texture)
    button:SetScript("OnClick", function()
        if strip.gradientId then
            selectGradient(page, strip.gradientId)
        end
    end)
    strip.button = button
    function strip.Hide()
        frame:Hide()
    end
    return strip
end

local function groupIds(pack, group)
    if group then
        return VCL.Gradient.List(pack, group.name)
    end
    return VCL.Gradient.List(pack)
end

local function showGroup(page)
    local st = page.state
    local groups = VCL.Gradient.Groups(st.pack) or {}
    local count = #groups
    local group
    if count > 0 then
        st.groupIndex = math.max(1, math.min(count, st.groupIndex or 1))
        group = groups[st.groupIndex]
        st.groupText:SetProps({ text = string.format(L["%s (%d of %d)"], tostring(group.name), st.groupIndex, count) })
    else
        st.groupIndex = 1
        st.groupText:SetProps({ text = "" })
    end
    st.previousGroup:SetDisabled(count < 2)
    st.nextGroup:SetDisabled(count < 2)

    local ids = groupIds(st.pack, group) or {}
    st.strips:ReleaseAll()
    st.stripCount = 0
    for i = 1, math.min(6, #ids) do
        local strip = st.strips:Acquire()
        strip.gradientId = ids[i]
        strip.idText:SetProps({ text = ids[i] })
        VCL.Paint(strip.texture, ids[i])
        strip.frame:ClearAllPoints()
        strip.frame:SetPoint("TOPLEFT", st.stripHolder, "TOPLEFT", 0, -((i - 1) * (STRIP_ROW + 8)))
        strip.frame:Show()
        st.stripCount = i
    end
    st.stripHeight = st.stripCount * STRIP_ROW + math.max(0, st.stripCount - 1) * 8
    st.stripHolder:SetHeight(math.max(1, st.stripHeight))
    st.groupIds = ids
    selectGradient(page, ids[1])
    layout(page)
end

local function stepGroup(page, delta)
    local st = page.state
    local count = #(VCL.Gradient.Groups(st.pack) or {})
    if count == 0 then
        return
    end
    st.groupIndex = (st.groupIndex - 1 + delta) % count + 1
    showGroup(page)
end

local function setPack(page, pack)
    local st = page.state
    st.pack = pack
    st.groupIndex = 1
    showGroup(page)
end

local function setSize(page, width, height)
    local st, kit = page.state, page.kit
    st.width = width or st.width
    st.height = height or st.height
    st.widthValue:SetProps({ text = kit.Format(st.width, 0) })
    st.heightValue:SetProps({ text = kit.Format(st.height, 0) })
    st.preview:SetSize(st.width, st.height)
    st.previewHolder:SetHeight(st.height)
    layout(page)
end

local function buildControls(page)
    local st, kit = page.state, page.kit
    local controls = page.controls

    local packRow = kit.ControlRow(controls, 1, L["Pack"])
    local items = spec.PackItems()
    st.pack = items[1] and items[1].value
    st.packTabs = VCL.Tabs(controls, {
        variant = "segmented",
        size = "sm",
        items = items,
        value = st.pack,
        onValueChange = function(_, details)
            setPack(page, details.value)
        end,
    })
    packRow:Add(st.packTabs)

    local groupRow = kit.ControlRow(controls, 2, L["Group"])
    st.previousGroup = VCL.IconButton(controls, {
        icon = "chevron-left",
        label = L["Previous group"],
        variant = "ghost",
        size = "sm",
        onClick = function()
            stepGroup(page, -1)
        end,
    })
    groupRow:Add(st.previousGroup)
    st.groupText = VCL.Text(controls, { text = "", size = "base", width = 220, maxLines = 1 })
    groupRow:Add(st.groupText, 220)
    st.nextGroup = VCL.IconButton(controls, {
        icon = "chevron-right",
        label = L["Next group"],
        variant = "ghost",
        size = "sm",
        onClick = function()
            stepGroup(page, 1)
        end,
    })
    groupRow:Add(st.nextGroup)
    st.unpaintButton = VCL.Button(controls, {
        label = L["Unpaint"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            unpaint(page)
        end,
    })
    groupRow:Add(st.unpaintButton)

    local sizeRow = kit.ControlRow(controls, 3, L["Size"])
    sizeRow:Add(VCL.Text(controls, { text = L["Width"], size = "base" }))
    st.widthSlider = VCL.Slider(controls, {
        min = 120,
        max = 640,
        step = 8,
        value = st.width,
        width = 140,
        onValueChange = function(_, details)
            setSize(page, details.value, nil)
        end,
    })
    sizeRow:Add(st.widthSlider, 140)
    st.widthValue = VCL.Text(controls, { text = kit.Format(st.width, 0), size = "base", width = 36, maxLines = 1 })
    sizeRow:Add(st.widthValue, 36)
    sizeRow:Add(VCL.Text(controls, { text = L["Height"], size = "base" }))
    st.heightSlider = VCL.Slider(controls, {
        min = 24,
        max = 200,
        step = 4,
        value = st.height,
        width = 140,
        onValueChange = function(_, details)
            setSize(page, nil, details.value)
        end,
    })
    sizeRow:Add(st.heightSlider, 140)
    st.heightValue = VCL.Text(controls, { text = kit.Format(st.height, 0), size = "base", width = 36, maxLines = 1 })
    sizeRow:Add(st.heightValue, 36)
end

local function buildChecks(page)
    local st, kit = page.state, page.kit
    local holder = CreateFrame("Frame", nil, page.content)
    local grid = kit.Grid(holder, { columns = 3, cellWidth = CHECK_WIDTH, cellHeight = CHECK_CELL })
    for _, check in ipairs(CHECKS) do
        local cell = CreateFrame("Frame", nil, holder)
        cell:SetSize(CHECK_WIDTH, CHECK_CELL)
        grid:Add(cell)
        local texture = kit.Texture(cell, CHECK_WIDTH, CHECK_HEIGHT)
        texture:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0)
        if check.sublevel then
            texture:SetDrawLayer("ARTWORK", check.sublevel)
        end
        local caption = check.caption
        if check.id and not VCL.Gradient.Has(check.id) then
            caption = string.format(L["Not in this sampler: %s"], check.id)
            texture:Hide()
        else
            VCL.Paint(texture, check.id or check.paint)
        end
        local text = VCL.Text(cell, {
            text = caption,
            size = "base",
            tone = "muted",
            width = CHECK_WIDTH,
            maxLines = 3,
        })
        text:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -(CHECK_HEIGHT + 6))
        st.checkTiles[#st.checkTiles + 1] = { cell = cell, texture = texture, caption = text, check = check }
    end
    holder:SetSize(3 * CHECK_WIDTH + 2 * kit.GAP, grid:Extent())
    addItem(st, holder, grid:Extent())
end

local function buildThemeGradients(page)
    local st, kit = page.state, page.kit
    local holder = CreateFrame("Frame", nil, page.content)
    local grid = kit.Grid(holder, { columns = 6, cellWidth = THEME_WIDTH, cellHeight = THEME_CELL })
    for _, entry in ipairs(THEME_GRADIENTS) do
        local cell = CreateFrame("Frame", nil, holder)
        cell:SetSize(THEME_WIDTH, THEME_CELL)
        grid:Add(cell)
        local texture = kit.Texture(cell, THEME_WIDTH, THEME_HEIGHT)
        texture:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0)
        VCL.Paint(texture, { gradient = entry.token })
        local label = VCL.Text(cell, { text = entry.label, size = "base", width = THEME_WIDTH, maxLines = 1 })
        label:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, -(THEME_HEIGHT + 4))
        st.themeTiles[#st.themeTiles + 1] = { cell = cell, texture = texture, label = label, token = entry.token }
    end
    holder:SetSize(6 * THEME_WIDTH + 5 * kit.GAP, grid:Extent())
    addItem(st, holder, grid:Extent())
end

local function buildBody(page)
    local st, kit = page.state, page.kit

    -- 1: the preview, its id and technique.
    st.previewHolder = CreateFrame("Frame", nil, page.content)
    st.previewHolder:SetSize(kit.CONTENT_WIDTH, st.height)
    st.preview = kit.Texture(st.previewHolder, st.width, st.height)
    st.preview:SetPoint("TOPLEFT", st.previewHolder, "TOPLEFT", 0, 0)
    addItem(st, st.previewHolder, function()
        return st.height
    end)
    st.idText = VCL.Text(page.content, { text = "", size = "sm", tone = "muted" })
    addItem(st, st.idText, 12)
    st.techniqueText = VCL.Text(page.content, { text = "", size = "base" })
    addItem(st, st.techniqueText, 14)

    -- 2: the group's strips.
    addSection(page, L["In this group"], "in-this-group")
    st.stripHolder = CreateFrame("Frame", nil, page.content)
    st.stripHolder:SetSize(STRIP_WIDTH, 1)
    st.strips = kit.Pool(function()
        return createStrip(page)
    end)
    -- The strips' height as we set it, never read back from the frame.
    st.stripHeight = 0
    addItem(st, st.stripHolder, function()
        return st.stripHeight
    end)

    -- 3 and 4: the checks and the theme gradients.
    addSection(page, L["Checks"], "checks")
    buildChecks(page)
    addSection(page, L["Theme gradients"], "theme-gradients")
    buildThemeGradients(page)
end

function spec.build(page)
    local st, kit = page.state, page.kit
    st.width, st.height, st.groupIndex = 400, 80, 1
    st.items, st.checkTiles, st.themeTiles = {}, {}, {}
    st.stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })

    buildControls(page)
    buildBody(page)
    showGroup(page)
end

ns.Window.AddPage(spec)
