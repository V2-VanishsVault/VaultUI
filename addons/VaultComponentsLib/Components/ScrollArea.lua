-- ScrollArea: a clipped area that scrolls its content with the mouse wheel and a thin scrollbar
-- (since contract 0.7).
--
--   local area = VCL.ScrollArea(parent, {
--       width = 300, height = 200,        -- optional; otherwise anchor it
--       scrollStep = 40,                  -- UI units per notch of the mouse wheel
--       scrollbar = "auto" | "hover" | "never", -- auto: a 12-unit gutter is always kept; the bar
--   })                                    -- shows only when the content is taller than the area
--   local content = area:GetContent()     -- put children here
--   area:SetContentHeight(600)
--
-- Frames: the root (part "root") holds a ScrollFrame (the root less the gutter) whose scroll child
-- is the content frame, and an unpainted bar layer (the root's size) holding the bar frame (part
-- "scrollbar", 8 wide at the right edge), which holds a
-- native vertical Slider. The slider's thumb texture is the library's white texture made
-- invisible; the thumb frame (part "thumb", 6 wide) is anchored to it, so it moves with the value.
-- The slider's value is the scroll offset. A `quiet` flag stops the slider and the scroll frame
-- from echoing each other while the widget itself sets them.
--
-- scrollbar "hover" (since contract 0.8) lays the bar out as "auto" does (same gutter, so the
-- content's width never jumps) but keeps it at alpha 0, with the slider not taking the mouse, until
-- the bar is wanted: the pointer enters the area (the root, the scroll frame or the bar), or the
-- wheel scrolls it. It fades in ("fast"), and while it shows a C_Timer polls every POLL seconds
-- (never an OnUpdate) whether the pointer is still inside the area's rectangle (IsMouseOver, which
-- counts the content's own children, such as a list's buttons, that take the pointer from us) or
-- the thumb is being dragged. HIDE_DELAY seconds after neither is true it fades out ("standard")
-- and the poll stops. Under reduced motion VCL.Animate jumps, so it just shows and hides. In hover
-- mode the root is made motion-enabled (SetMouseMotionEnabled: OnEnter and OnLeave without
-- taking clicks) so the pointer over the gutter counts.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget, Paint, Animate = ns.Widget, ns.Paint, ns.Animate
local max, min = math.max, math.min

local GUTTER = 12
local BAR_WIDTH = 8
local THUMB_WIDTH = 6
local MIN_THUMB = 24
local DEFAULT_STEP = 40
local POLL = 0.1
local HIDE_DELAY = 0.6
local FADE_KEY = "scrollbarReveal"
local MODES = { auto = true, hover = true, never = true }

local function clamp(value, low, high)
    return max(low, min(high, value))
end

local function mode(area)
    local value = area.vcl.props.scrollbar
    return MODES[value] and value or "auto"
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
    if bar ~= nil and not MODES[bar] then
        ns.Report('VCL.ScrollArea: scrollbar must be "auto", "hover" or "never", not ' .. tostring(bar))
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

-- ---------------------------------------------------------------------------------------------
-- scrollbar "hover"
-- ---------------------------------------------------------------------------------------------

-- The bar's alpha right now: the running fade's estimate (GetAlpha keeps the fade's start value
-- until the group finishes), else the frame's alpha.
local function currentAlpha(state)
    local fade = state.fade
    if fade then
        local elapsed = GetTime() - fade.start
        if fade.duration > 0 and elapsed >= 0 and elapsed < fade.duration then
            return fade.from + (fade.to - fade.from) * elapsed / fade.duration
        end
    end
    return ns.Secrets.Number(state.barLayer:GetAlpha(), 0)
end

local function stopPoll(state)
    if state.poll then
        state.poll:Cancel()
        state.poll = nil
    end
    state.leftAt = nil
end

-- Shows (on) or hides the bar: the slider takes the mouse only while it shows. `instant` sets the
-- alpha with no fade.
local function setRevealed(area, on, instant)
    local state = area.vcl
    on = on and true or false
    if state.revealed == on and not instant then
        return
    end
    state.revealed = on
    state.native:EnableMouse(on)
    local target = on and 1 or 0
    local from = currentAlpha(state)
    if instant or from == target then
        Animate.Stop(state.barLayer, FADE_KEY)
        state.fade = nil
        state.barLayer:SetAlpha(target)
        return
    end
    local duration = on and "fast" or "standard"
    local host = state.props.host
    local fade = { from = from, to = target, start = GetTime(), duration = Animate.Duration(duration, host) }
    state.fade = fade
    state.barFade = Animate.Fade(state.barLayer, from, target, {
        duration = duration,
        smoothing = "IN_OUT",
        key = FADE_KEY,
        host = host,
        onFinished = function()
            if state.fade == fade then
                state.fade = nil
            end
            state.barLayer:SetAlpha(target)
        end,
    })
end

-- True while the pointer is inside the area's rectangle, the content's children included. A secret
-- or a failed answer counts as over: the bar stays, which is the careful side.
local function pointerOver(area)
    local ok, over = pcall(area.IsMouseOver, area)
    if not ok or ns.Secrets.IsSecret(over) then
        return true
    end
    return over == true
end

local poll

local function schedulePoll(area)
    local state = area.vcl
    if not state.poll then
        state.poll = C_Timer.NewTimer(POLL, function()
            state.poll = nil
            poll(area)
        end)
    end
end

function poll(area)
    local state = area.vcl
    if mode(area) ~= "hover" or not state.revealed then
        stopPoll(state)
        return
    end
    if not area:IsVisible() then
        stopPoll(state)
        setRevealed(area, false, true)
        return
    end
    if pointerOver(area) or area:HasState("pressed") then
        state.leftAt = nil
    else
        local now = GetTime()
        state.leftAt = state.leftAt or now
        if now - state.leftAt >= HIDE_DELAY then
            stopPoll(state)
            setRevealed(area, false)
            return
        end
    end
    schedulePoll(area)
end

-- The pointer or the wheel wants the bar: shows it and polls until it is no longer wanted.
local function reveal(area)
    local state = area.vcl
    if mode(area) ~= "hover" or not state.bar:IsShown() then
        return
    end
    state.leftAt = nil
    setRevealed(area, true)
    schedulePoll(area)
end

-- Brings the bar in line with the mode: hover keeps it hidden until wanted; auto and never show it
-- plainly (whether the bar frame itself shows is update's work).
local function syncHover(area)
    local state = area.vcl
    local hover = mode(area) == "hover"
    if state.setMotion and state.motion ~= hover then
        state.motion = hover
        state.setMotion(area, hover)
    end
    if not hover then
        if state.revealed ~= nil then
            stopPoll(state)
            Animate.Stop(state.barLayer, FADE_KEY)
            state.fade, state.revealed = nil, nil
            state.barLayer:SetAlpha(1)
            state.native:EnableMouse(true)
        end
        return
    end
    if state.revealed == nil or not state.bar:IsShown() then
        stopPoll(state)
        setRevealed(area, false, true)
    end
    -- Content grew under a resting pointer: the bar may show now.
    if state.bar:IsShown() and not state.revealed and area:IsVisible() and pointerOver(area) then
        reveal(area)
    end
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

    state.bar:SetShown(mode(area) ~= "never" and range > 0)
    syncHover(area)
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
    reveal(area)
end

--- Creates a ScrollArea widget. See the header comment for props.
function VCL.ScrollArea(parent, props)
    props = props or {}
    local area = CreateFrame("Frame", nil, parent)
    local state = Widget.Init(area, "ScrollArea", props, apply)
    state.range = 0
    state.box = Paint.Box(area)
    -- Looked up under pcall: the test stubs refuse methods they do not have.
    local found, setMotion = pcall(function()
        return area.SetMouseMotionEnabled
    end)
    state.setMotion = found and type(setMotion) == "function" and setMotion or nil

    local scroll = CreateFrame("ScrollFrame", nil, area)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetHeight(0)
    scroll:SetScrollChild(content)
    scroll:EnableMouseWheel(true)
    state.scroll, state.content = scroll, content

    -- An unpainted layer over the area that holds the bar: scrollbar "hover" fades it, since
    -- painting sets the bar's and the thumb's own alpha (a part's opacity).
    local barLayer = CreateFrame("Frame", nil, area)
    barLayer:SetAllPoints(area)
    state.barLayer = barLayer
    local bar = CreateFrame("Frame", nil, barLayer)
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
        reveal(area)
    end)
    -- scrollbar "hover": the pointer entering any of our frames shows the bar; the poll decides
    -- when it leaves (a child taking the pointer sends OnLeave here while it is still inside).
    area:SetScript("OnEnter", reveal)
    scroll:SetScript("OnEnter", function()
        reveal(area)
    end)
    area:SetScript("OnHide", function(self)
        local s = self.vcl
        stopPoll(s)
        if s.revealed then
            setRevealed(self, false, true)
        end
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
