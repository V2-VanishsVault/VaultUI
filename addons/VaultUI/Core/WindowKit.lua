-- ns.WindowKit: layout helpers for the VaultUI window and its pages (internal; ADR-0034: anything
-- on ns may change in any release). Pages reach it as page.kit.
--
--   Kit.ControlRow(controls, index, labelText)   row `index` of a page's controls band
--   Kit.Stack(parent, opts)                      a column or a row of children
--   Kit.Grid(parent, opts)                       equal cells, left to right, then down
--   Kit.Section(stack, title, caption)           a heading and an optional caption in a column
--   Kit.Caption, Kit.Label                       Text, size base (muted for captions)
--   Kit.Swatch(parent, colorRef, width, height)  a card filled with one color
--   Kit.SwatchButton(parent, colorRef, size, opts) a button showing a swatch, with a tooltip
--   Kit.Texture(parent, width, height, layer)    a texture that already shows the white texture
--   Kit.SwatchPicker(parent, opts)               a grid of clickable V2 family swatches (ADR-0054)
--   Kit.BUTTON_VARIANTS                          every Button variant, in the gallery's order
--   Kit.Format(number, decimals)                 a number without trailing zeros
--   Kit.Pool(create)                             reusable rows for lists rebuilt on refresh
--
-- Nothing here creates a frame at load.
local _, ns = ...
local VCL = ns.VCL

local Kit = {
    ROW_HEIGHT = 32,
    ROW_GAP = 10,
    LABEL_WIDTH = 96,
    GAP = 8,
    SECTION_GAP = 24,
    CONTENT_WIDTH = 652,
    CONTROLS_WIDTH = 560,
}

-- Every Button (and IconButton) variant, in the order of web-look.md section 5.1: the gradient
-- tones, then the tinted outlines, outline-neutral and its old name neutral (ADR-0039), ghost and
-- link. `label` is the full name; `short` fits a 104-unit button whose row already names it.
Kit.BUTTON_VARIANTS = {
    { value = "default", label = "Default", short = "Default" },
    { value = "secondary", label = "Secondary", short = "Secondary" },
    { value = "tertiary", label = "Tertiary", short = "Tertiary" },
    { value = "success", label = "Success", short = "Success" },
    { value = "info", label = "Info", short = "Info" },
    { value = "warning", label = "Warning", short = "Warning" },
    { value = "destructive", label = "Destructive", short = "Destructive" },
    { value = "outline", label = "Outline", short = "Outline" },
    { value = "outline-primary", label = "Outline primary", short = "Primary" },
    { value = "outline-secondary", label = "Outline secondary", short = "Secondary" },
    { value = "outline-tertiary", label = "Outline tertiary", short = "Tertiary" },
    { value = "outline-neutral", label = "Outline neutral", short = "Neutral" },
    { value = "neutral", label = "Neutral", short = "Neutral" },
    { value = "ghost", label = "Ghost", short = "Ghost" },
    { value = "link", label = "Link", short = "Link" },
}

local WHITE_FALLBACK = "Interface\\Buttons\\WHITE8X8"

-- The extent of a region along a stack's direction. A font string uses its text height when it
-- can be measured (never a secret text), else its own height.
local function naturalExtent(region, vertical)
    if vertical then
        if region.GetObjectType and region:GetObjectType() == "FontString" then
            if VCL.Secrets.CanMeasure(region) then
                return region:GetStringHeight() or 0
            end
        end
        return region:GetHeight() or 0
    end
    if region.GetObjectType and region:GetObjectType() == "FontString" then
        if VCL.Secrets.CanMeasure(region) then
            return region:GetStringWidth() or 0
        end
    end
    return region:GetWidth() or 0
end

local Stack = {}
Stack.__index = Stack

--- Anchors `region` after the previous child. `extent` is its height in a column or its width in
--- a row; it defaults to the region's own.
function Stack:Add(region, extent)
    local vertical = self.direction ~= "horizontal"
    extent = extent or naturalExtent(region, vertical)
    local offset = self.used
    if self.count > 0 then
        offset = offset + self.gap
    end
    region:ClearAllPoints()
    if vertical then
        region:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x, -(self.y + offset))
    elseif self.height then
        region:SetPoint("LEFT", self.parent, "TOPLEFT", self.x + offset, -(self.y + self.height / 2))
    else
        region:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x + offset, -self.y)
    end
    self.count = self.count + 1
    self.used = offset + extent
    return region
end

--- Adds `n` units of space before the next child (on top of the gap).
function Stack:Space(n)
    self.used = self.used + (n or 0)
end

--- The height (column) or width (row) used so far.
function Stack:Extent()
    return self.used
end

--- Forgets the children without hiding them.
function Stack:Reset()
    self.used = 0
    self.count = 0
end

--- A column (opts.direction "vertical", the default) or a row ("horizontal").
--- opts: gap (default 8), x and y (start, from the parent's top-left), width (a column's width,
--- for captions), height (a row's height; children are centred on it, else top-aligned).
function Kit.Stack(parent, opts)
    opts = opts or {}
    return setmetatable({
        parent = parent,
        direction = opts.direction == "horizontal" and "horizontal" or "vertical",
        gap = opts.gap or Kit.GAP,
        x = opts.x or 0,
        y = opts.y or 0,
        width = opts.width,
        height = opts.height,
        used = 0,
        count = 0,
    }, Stack)
end

local Grid = {}
Grid.__index = Grid

--- Anchors the region's top-left at the next cell's.
function Grid:Add(region)
    local index = self.count
    local column = index % self.columns
    local row = math.floor(index / self.columns)
    region:ClearAllPoints()
    region:SetPoint(
        "TOPLEFT",
        self.parent,
        "TOPLEFT",
        self.x + column * (self.cellWidth + self.gap),
        -(self.y + row * (self.cellHeight + self.gap))
    )
    self.count = index + 1
    return region
end

--- The height the cells use.
function Grid:Extent()
    if self.count == 0 then
        return 0
    end
    local rows = math.ceil(self.count / self.columns)
    return rows * self.cellHeight + (rows - 1) * self.gap
end

function Grid:Reset()
    self.count = 0
end

--- Equal cells left to right, then down. opts: columns, cellWidth, cellHeight, gap (default 8),
--- x, y.
function Kit.Grid(parent, opts)
    opts = opts or {}
    return setmetatable({
        parent = parent,
        columns = math.max(1, opts.columns or 1),
        cellWidth = opts.cellWidth or 0,
        cellHeight = opts.cellHeight or 0,
        gap = opts.gap or Kit.GAP,
        x = opts.x or 0,
        y = opts.y or 0,
        count = 0,
    }, Grid)
end

--- Text, size base, tone muted, wrapping at `width`.
function Kit.Caption(parent, text, width)
    return VCL.Text(parent, { text = text, size = "base", tone = "muted", width = width })
end

--- Text, size base.
function Kit.Label(parent, text, width)
    return VCL.Text(parent, { text = text, size = "base", width = width })
end

--- Adds a heading (size lg) and, when given, a caption to a column, with SECTION_GAP above
--- unless it is the column's first child. Returns the heading and the caption.
function Kit.Section(stack, title, caption)
    if stack.count > 0 then
        stack:Space(math.max(0, Kit.SECTION_GAP - stack.gap))
    end
    local heading = VCL.Text(stack.parent, { text = title, size = "lg" })
    stack:Add(heading)
    local captionText
    if caption then
        captionText = Kit.Caption(stack.parent, caption, stack.width)
        stack:Add(captionText)
    end
    return heading, captionText
end

-- A swatch's parts: its fill, and its frame in `frameColor` when one is set (a part's `frame`
-- replaces the recipe's whole frame table, so the width goes with it).
local function paintSwatch(self)
    local root = { bg = self.vclColor }
    if self.vclFrameColor then
        root.frame = { width = "DEFAULT", color = self.vclFrameColor }
    end
    self:SetProps({ parts = { root = root } })
end

local function setSwatchColor(self, ref)
    self.vclColor = ref
    paintSwatch(self)
end

local function setSwatchFrameColor(self, ref)
    if self.vclFrameColor == ref then
        return
    end
    self.vclFrameColor = ref
    paintSwatch(self)
end

--- A card filled with `colorRef`. swatch:SetColor(ref) sets a new fill; swatch:SetFrameColor(ref)
--- colors its frame (nil gives back the card's own). It repaints itself when the style, the colors
--- or the mode change.
function Kit.Swatch(parent, colorRef, width, height)
    local swatch = VCL.Surface(parent, {
        variant = "card",
        width = width,
        height = height,
        parts = { root = { bg = colorRef } },
    })
    swatch.vclColor = colorRef
    swatch.SetColor = setSwatchColor
    swatch.SetFrameColor = setSwatchFrameColor
    return swatch
end

-- The swatch button's scripts. Hover colors the swatch's frame $ring and shows the tooltip.
local function onSwatchButtonEnter(button)
    button.swatch:SetFrameColor("$ring")
    if button.vclTooltip and GameTooltip then
        GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
        GameTooltip:SetText(button.vclTooltip)
        GameTooltip:Show()
    end
end

local function onSwatchButtonLeave(button)
    button.swatch:SetFrameColor(nil)
    if not GameTooltip then
        return
    end
    -- Hide the tooltip only while this button owns it: another frame may have taken it since.
    if GameTooltip.IsOwned and not GameTooltip:IsOwned(button) then
        return
    end
    GameTooltip:Hide()
end

local function onSwatchButtonClick(button, mouseButton)
    if mouseButton ~= nil and mouseButton ~= "LeftButton" then
        return
    end
    if type(button.vclOnClick) == "function" then
        button.vclOnClick(button)
    end
end

--- A size x size button of our own holding a Kit.Swatch that fills it (the title bar's accent
--- swatch, ADR-0057). opts: tooltip (a string shown below it on hover), onClick (function(button);
--- run it through a guard). button.swatch is the Swatch; button:SetColor(ref) sets its fill.
function Kit.SwatchButton(parent, colorRef, size, opts)
    opts = opts or {}
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(size, size)
    local swatch = Kit.Swatch(button, colorRef, size, size)
    swatch:ClearAllPoints()
    swatch:SetAllPoints(button)
    button.swatch = swatch
    button.vclTooltip = opts.tooltip
    button.vclOnClick = opts.onClick
    button.SetColor = function(self, ref)
        self.swatch:SetColor(ref)
    end
    button:SetScript("OnEnter", onSwatchButtonEnter)
    button:SetScript("OnLeave", onSwatchButtonLeave)
    button:SetScript("OnClick", onSwatchButtonClick)
    return button
end

-- The library's white texture: its path from VCL.TextureList("fill"), else Blizzard's white.
local function whitePath()
    local ok, list = pcall(VCL.TextureList, "fill")
    if ok and type(list) == "table" then
        for _, info in ipairs(list) do
            if info.name == "white" and type(info.path) == "string" then
                return info.path
            end
        end
    end
    return WHITE_FALLBACK
end

--- A texture on `parent` that already shows the white texture, so VCL.Paint with only a color
--- tints it and VCL.Unpaint returns it to plain white. Every texture a page paints comes from here.
function Kit.Texture(parent, width, height, layer)
    local texture = parent:CreateTexture(nil, layer or "ARTWORK")
    texture:SetTexture(whitePath())
    if width and height then
        texture:SetSize(width, height)
    end
    return texture
end

-- The swatch picker (build spec select-and-swatch-picker.md section 5). Internal to VaultUI, not
-- a VCL component (ADR-0054).
local SWATCH_DEFAULTS = { step = "50", columns = 15, cell = 20, gap = 4 }
local OUTLINE_THICKNESS = 2
local OUTLINE_OFFSET = 1 -- the gap between the cell and its outline
local DISABLED_ALPHA = 0.5 -- when the tokens give no opacity.disabled
local kitGuard

-- The tokens' opacity.disabled in the current style, else DISABLED_ALPHA.
local function disabledAlpha()
    local ok, resolved = pcall(VCL.ResolveStyle, VCL.GetGlobalStyle() or "Base", "Text", {})
    if ok and type(resolved) == "table" and type(resolved.tokens) == "table" then
        local opacity = resolved.tokens.opacity
        if type(opacity) == "table" and type(opacity.disabled) == "number" then
            return opacity.disabled
        end
    end
    return DISABLED_ALPHA
end

local SwatchPicker = {}

--- Outlines `name`'s swatch; nil or a name not in the picker's families (a hex color) hides the
--- outline.
function SwatchPicker:SetSelected(name)
    local state = self.vcl
    local cell = name ~= nil and state.byName[name] or nil
    state.selected = cell and name or nil
    if not cell then
        for _, edge in ipairs(state.outline) do
            edge:Hide()
        end
        return
    end
    local out = OUTLINE_OFFSET + OUTLINE_THICKNESS
    local size = state.cell + 2 * out
    local x, y = cell.vclX - out, cell.vclY - out
    local top, bottom, left, right = state.outline[1], state.outline[2], state.outline[3], state.outline[4]
    top:ClearAllPoints()
    top:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
    top:SetSize(size, OUTLINE_THICKNESS)
    bottom:ClearAllPoints()
    bottom:SetPoint("TOPLEFT", self, "TOPLEFT", x, -(y + size - OUTLINE_THICKNESS))
    bottom:SetSize(size, OUTLINE_THICKNESS)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", self, "TOPLEFT", x, -y)
    left:SetSize(OUTLINE_THICKNESS, size)
    right:ClearAllPoints()
    right:SetPoint("TOPLEFT", self, "TOPLEFT", x + size - OUTLINE_THICKNESS, -y)
    right:SetSize(OUTLINE_THICKNESS, size)
    for _, edge in ipairs(state.outline) do
        edge:Show()
    end
end

--- The family whose swatch is outlined, or nil.
function SwatchPicker:GetSelected()
    return self.vcl.selected
end

--- Every cell stops (or starts again) taking clicks; the picker takes the disabled opacity.
function SwatchPicker:SetDisabled(disabled)
    local state = self.vcl
    state.disabled = disabled == true
    for _, cell in ipairs(state.cells) do
        cell:SetEnabled(not state.disabled)
    end
    self:SetAlpha(state.disabled and disabledAlpha() or 1)
end

function SwatchPicker:IsDisabled()
    return self.vcl.disabled == true
end

local function onSwatchClick(cell, mouseButton)
    if mouseButton ~= nil and mouseButton ~= "LeftButton" then
        return
    end
    local picker = cell.vclPicker
    local state = picker.vcl
    if state.disabled or type(state.onPick) ~= "function" then
        return
    end
    state.guard:Call(state.onPick, cell.vclName)
end

local function onSwatchEnter(cell)
    if not GameTooltip then
        return
    end
    GameTooltip:SetOwner(cell, "ANCHOR_TOP")
    GameTooltip:SetText(cell.vclLabel)
    GameTooltip:Show()
end

local function onSwatchLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

--- A grid of clickable swatches, one per family, each filled with the family's `step` color.
--- opts: families ({ name, label }; default VCL.Palette.Families()), step ("50"), columns (15),
--- cell (20), gap (4), onPick (function(name)), guard (an ns.Errors guard for onPick).
--- Returns a plain frame of our own with SetSelected, GetSelected, SetDisabled and IsDisabled;
--- picker.vcl.cells lists the swatch Buttons in order.
function Kit.SwatchPicker(parent, opts)
    opts = opts or {}
    local families = opts.families or VCL.Palette.Families()
    local step = opts.step or SWATCH_DEFAULTS.step
    local columns = math.max(1, opts.columns or SWATCH_DEFAULTS.columns)
    local cellSize = opts.cell or SWATCH_DEFAULTS.cell
    local gap = opts.gap or SWATCH_DEFAULTS.gap
    if not opts.guard and not kitGuard then
        kitGuard = ns.Errors.NewGuard("VaultUI window kit")
    end

    local picker = CreateFrame("Frame", nil, parent)
    local count = #families
    local shownColumns = math.max(1, math.min(columns, count))
    local rows = math.max(1, math.ceil(count / columns))
    picker:SetSize(shownColumns * cellSize + (shownColumns - 1) * gap, rows * cellSize + (rows - 1) * gap)
    local state = {
        cells = {},
        byName = {},
        cell = cellSize,
        onPick = opts.onPick,
        guard = opts.guard or kitGuard,
        disabled = false,
    }
    picker.vcl = state
    for key, fn in pairs(SwatchPicker) do
        picker[key] = fn
    end

    for i, family in ipairs(families) do
        local column = (i - 1) % columns
        local row = math.floor((i - 1) / columns)
        local cell = CreateFrame("Button", nil, picker)
        cell:SetSize(cellSize, cellSize)
        cell.vclX = column * (cellSize + gap)
        cell.vclY = row * (cellSize + gap)
        cell:SetPoint("TOPLEFT", picker, "TOPLEFT", cell.vclX, -cell.vclY)
        cell.vclName = family.name
        cell.vclLabel = family.label or family.name
        cell.vclPicker = picker
        local fill = cell:CreateTexture(nil, "ARTWORK")
        fill:SetAllPoints(cell)
        local r, g, b = VCL.Palette.Get(family.name .. "-" .. step)
        if r then
            fill:SetColorTexture(r, g, b, 1)
        end
        cell.fill = fill
        cell:SetScript("OnClick", onSwatchClick)
        cell:SetScript("OnEnter", onSwatchEnter)
        cell:SetScript("OnLeave", onSwatchLeave)
        state.cells[i] = cell
        state.byName[family.name] = cell
    end

    -- The outline: top, bottom, left, right, painted $foreground so they follow the mode.
    state.outline = {
        Kit.Texture(picker, cellSize, OUTLINE_THICKNESS, "OVERLAY"),
        Kit.Texture(picker, cellSize, OUTLINE_THICKNESS, "OVERLAY"),
        Kit.Texture(picker, OUTLINE_THICKNESS, cellSize, "OVERLAY"),
        Kit.Texture(picker, OUTLINE_THICKNESS, cellSize, "OVERLAY"),
    }
    for _, edge in ipairs(state.outline) do
        VCL.Paint(edge, "$foreground")
        edge:Hide()
    end
    return picker
end

--- `number` with at most `decimals` decimals, trailing zeros removed: Format(1.50, 2) is "1.5".
function Kit.Format(number, decimals)
    local text = string.format("%." .. math.max(0, math.floor(decimals or 0)) .. "f", number)
    if string.find(text, "%.") then
        text = string.gsub(text, "0+$", "")
        text = string.gsub(text, "%.$", "")
    end
    if text == "-0" then
        text = "0"
    end
    return text
end

local Pool = {}
Pool.__index = Pool

--- A hidden row from earlier, or a new one from create().
function Pool:Acquire()
    local row = table.remove(self.free)
    if not row then
        row = self.create()
    end
    self.used[#self.used + 1] = row
    return row
end

--- Hides every row for reuse.
function Pool:ReleaseAll()
    for i = 1, #self.used do
        local row = self.used[i]
        row:Hide()
        self.free[#self.free + 1] = row
    end
    self.used = {}
end

--- Rows reused on refresh, so refresh never creates frames once the list has been as long.
function Kit.Pool(create)
    return setmetatable({ create = create, free = {}, used = {} }, Pool)
end

--- Row `index` (from 1) of a controls band: places the label (none when labelText is nil) and
--- returns a horizontal stack that starts at x 104, centred on the row.
function Kit.ControlRow(controls, index, labelText)
    local top = (index - 1) * (Kit.ROW_HEIGHT + Kit.ROW_GAP)
    if labelText then
        local label = VCL.Text(controls, { text = labelText, size = "base" })
        label:SetPoint("LEFT", controls, "TOPLEFT", 0, -(top + Kit.ROW_HEIGHT / 2))
    end
    return Kit.Stack(controls, {
        direction = "horizontal",
        x = Kit.LABEL_WIDTH + Kit.GAP,
        y = top,
        height = Kit.ROW_HEIGHT,
        gap = Kit.GAP,
    })
end

ns.WindowKit = Kit
