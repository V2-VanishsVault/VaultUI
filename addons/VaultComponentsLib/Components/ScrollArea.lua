-- ScrollArea: a clipped area that scrolls its content with the mouse wheel and a thin scrollbar
-- (since contract 0.7).
--
--   local area = VCL.ScrollArea(parent, {
--       width = 300, height = 200,        -- optional; otherwise anchor it
--       scrollStep = 40,                  -- UI units per notch of the mouse wheel
--       scrollbar = "auto" | "never",     -- auto: a 12-unit gutter is always kept; the bar shows
--   })                                    -- only when the content is taller than the area
--   local content = area:GetContent()     -- put children here
--   area:SetContentHeight(600)
--
-- Frames: the root (part "root") holds a ScrollFrame (the root less the gutter) whose scroll child
-- is the content frame, and a bar frame (part "scrollbar", 8 wide at the right edge) holding a
-- native vertical Slider. The slider's thumb texture is the library's white texture made
-- invisible; the thumb frame (part "thumb", 6 wide) is anchored to it, so it moves with the value.
-- The slider's value is the scroll offset. A `quiet` flag stops the slider and the scroll frame
-- from echoing each other while the widget itself sets them.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget, Paint = ns.Widget, ns.Paint
local max, min = math.max, math.min

local GUTTER = 12
local BAR_WIDTH = 8
local THUMB_WIDTH = 6
local MIN_THUMB = 24
local DEFAULT_STEP = 40

local function clamp(value, low, high)
    return max(low, min(high, value))
end

local function mode(area)
    return area.vcl.props.scrollbar == "never" and "never" or "auto"
end

local function scrollStep(area)
    local step = area.vcl.props.scrollStep
    if type(step) == "number" and step > 0 then
        return step
    end
    return DEFAULT_STEP
end

-- Reports wrong prop values once per SetProps; the widget falls back to the defaults.
local function checkProps(changes)
    local bar = changes.scrollbar
    if bar ~= nil and bar ~= "auto" and bar ~= "never" then
        ns.Report('VCL.ScrollArea: scrollbar must be "auto" or "never", not ' .. tostring(bar))
    end
    local step = changes.scrollStep
    if step ~= nil and (type(step) ~= "number" or step <= 0) then
        ns.Report("VCL.ScrollArea: scrollStep must be a positive number, not " .. tostring(step))
    end
end

-- Sets the slider's value without running the widget's own OnValueChanged work.
local function setBarQuietly(state, value)
    local was = state.quiet
    state.quiet = true
    state.native:SetValue(value)
    state.quiet = was
end

local function scrollTo(area, offset)
    local state = area.vcl
    offset = clamp(offset, 0, state.range)
    state.scroll:SetVerticalScroll(offset)
    setBarQuietly(state, offset)
end

-- The range, the thumb, the bar's visibility and a clamped scroll, from the current sizes.
local function update(area)
    local state = area.vcl
    local visible = area:GetHeight()
    local contentHeight = state.content:GetHeight()
    local range = max(0, contentHeight - visible)
    state.range = range

    local was = state.quiet
    state.quiet = true
    state.native:SetMinMaxValues(0, range)
    state.quiet = was
    scrollTo(area, state.scroll:GetVerticalScroll())

    -- The bar runs from top to bottom, so the track is the area's height.
    local length = visible
    if contentHeight > visible and contentHeight > 0 then
        length = visible * visible / contentHeight
    end
    length = max(MIN_THUMB, length)
    state.thumbTexture:SetSize(BAR_WIDTH, length)
    state.thumb:SetSize(THUMB_WIDTH, length)

    state.bar:SetShown(mode(area) == "auto" and range > 0)
end

-- Anchors the scroll frame for the current gutter, sizes the content's width, then updates.
local function layout(area)
    local state = area.vcl
    local gutter = mode(area) == "never" and 0 or GUTTER
    if state.gutter ~= gutter then
        state.gutter = gutter
        state.scroll:ClearAllPoints()
        state.scroll:SetPoint("TOPLEFT", area, "TOPLEFT", 0, 0)
        state.scroll:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -gutter, 0)
    end
    state.content:SetWidth(max(0, area:GetWidth() - gutter))
    update(area)
end

local function applySize(area)
    local props = area.vcl.props
    if type(props.width) == "number" then
        area:SetWidth(props.width)
    end
    if type(props.height) == "number" then
        area:SetHeight(props.height)
    end
end

local function apply(area, resolved)
    local state = area.vcl
    local tokens = resolved.tokens
    local parts = resolved.parts
    Paint.ApplyBox(state.box, parts.root or {}, tokens)
    Paint.ApplyBox(state.barBox, parts.scrollbar or {}, tokens)
    Paint.ApplyBox(state.thumbBox, parts.thumb or {}, tokens)
end

local methods = {}

--- The frame to put content in.
function methods:GetContent()
    return self.vcl.content
end

--- Sets the content's height, then updates the range, the thumb and the bar, and clamps the scroll.
function methods:SetContentHeight(height)
    -- NaN and infinity would reach the native slider's SetMinMaxValues as the range.
    if type(height) ~= "number" or height ~= height or height == math.huge then
        ns.Report("VCL.ScrollArea: SetContentHeight needs a finite number, not " .. tostring(height))
        return
    end
    local state = self.vcl
    state.content:SetHeight(max(0, height))
    state.scroll:UpdateScrollChildRect()
    update(self)
end

--- The scroll offset in UI units, 0 at the top.
function methods:GetScroll()
    return self.vcl.scroll:GetVerticalScroll()
end

--- Scrolls to `offset`, clamped to 0 and the scroll range.
function methods:SetScroll(offset)
    if type(offset) ~= "number" then
        ns.Report("VCL.ScrollArea: SetScroll needs a number, not " .. tostring(offset))
        return
    end
    scrollTo(self, offset)
end

function methods:ScrollToTop()
    scrollTo(self, 0)
end

--- max(0, content height - visible height).
function methods:GetScrollRange()
    return self.vcl.range
end

local function onWheel(area, delta)
    scrollTo(area, area:GetScroll() - delta * scrollStep(area))
end

--- Creates a ScrollArea widget. See the header comment for props.
function VCL.ScrollArea(parent, props)
    props = props or {}
    local area = CreateFrame("Frame", nil, parent)
    local state = Widget.Init(area, "ScrollArea", props, apply)
    state.range = 0
    state.box = Paint.Box(area)

    local scroll = CreateFrame("ScrollFrame", nil, area)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetHeight(0)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    state.scroll, state.content = scroll, content

    local bar = CreateFrame("Frame", nil, area)
    bar:SetPoint("TOPRIGHT", area, "TOPRIGHT", 0, 0)
    bar:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", 0, 0)
    bar:SetWidth(BAR_WIDTH)
    state.bar = bar
    state.barBox = Paint.Box(bar)

    local native = CreateFrame("Slider", nil, bar)
    native:SetAllPoints(bar)
    native:SetOrientation("VERTICAL")
    native:SetMinMaxValues(0, 0)
    native:EnableMouse(true)
    native:EnableMouseWheel(true)
    native:SetThumbTexture(ns.Textures.Path("white"))
    local thumbTexture = native:GetThumbTexture()
    thumbTexture:SetVertexColor(1, 1, 1, 0)
    state.native, state.thumbTexture = native, thumbTexture

    local thumb = CreateFrame("Frame", nil, native)
    thumb:SetPoint("CENTER", thumbTexture, "CENTER", 0, 0)
    state.thumb = thumb
    state.thumbBox = Paint.Box(thumb)

    for name, fn in pairs(methods) do
        area[name] = fn
    end
    state.onProps = function(self, changes)
        checkProps(changes)
        if changes.width ~= nil or changes.height ~= nil then
            applySize(self)
        end
        layout(self)
    end

    scroll:SetScript("OnMouseWheel", function(_, delta)
        onWheel(area, delta)
    end)
    native:SetScript("OnMouseWheel", function(_, delta)
        onWheel(area, delta)
    end)
    -- The game fires this when the content's size changes.
    scroll:SetScript("OnScrollRangeChanged", function()
        update(area)
    end)
    -- The game scrolled by itself (an edit box keeping its cursor in view): follow with the bar.
    scroll:SetScript("OnVerticalScroll", function(_, offset)
        setBarQuietly(area.vcl, offset)
    end)
    native:SetScript("OnValueChanged", function(_, value)
        local s = area.vcl
        if s.quiet then
            return
        end
        s.scroll:SetVerticalScroll(clamp(value, 0, s.range))
    end)
    native:SetScript("OnEnter", function()
        Widget.SetState(area, "highlighted", true)
    end)
    native:SetScript("OnLeave", function()
        Widget.SetState(area, "highlighted", false)
    end)
    native:SetScript("OnMouseDown", function()
        Widget.SetState(area, "pressed", true)
    end)
    native:SetScript("OnMouseUp", function()
        Widget.SetState(area, "pressed", false)
    end)
    native:SetScript("OnHide", function()
        Widget.SetState(area, "highlighted", false)
        Widget.SetState(area, "pressed", false)
    end)
    area:SetScript("OnSizeChanged", function(self)
        layout(self)
    end)

    checkProps(props)
    applySize(area)
    layout(area)
    Widget.Refresh(area)
    return area
end
