-- Slider: a horizontal slider for a number (since contract 0.7).
--
--   VCL.Slider(parent, {
--       min = 0, max = 100, step = 1,                  -- values snap to min + n * step
--       value = 0,                                     -- the current value (it owns it); clamped, snapped
--       width = 160,
--       disabled = false,
--       onValueChange = function(slider, details) end, -- or { command = "owner.name", args = {...} }
--   })
--
-- The slider owns `value`: when the player moves it, it snaps the value, stores it in the props
-- table, then calls onValueChange with { value = <number> }. SetValue, SetMinMax, SetStep and
-- SetProps change it with no callback. These are not React-style controlled props: to refuse a
-- change, set the old value back in the callback.
--
-- The root is a plain Frame, because a native Slider's own SetValue and GetValue would clash with
-- ours. The native Slider covers the root (frame.vcl.native, internal). Its thumb texture is the
-- library's white texture made invisible with its vertex alpha; the `thumb` frame is anchored to
-- that texture's centre, so it moves with the value (probe P4). Every box part has its own frame.
-- The optional thumbCenter part (a disc on the thumb) is drawn only when the style sets it; Base
-- has none since contract 0.8 (ADR-0057).
-- The mouse wheel is left off, so a page under the pointer scrolls.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style, Widget, Paint = ns.Style, ns.Widget, ns.Paint
local floor, max, min = math.floor, math.max, math.min

local DEFAULT_MIN, DEFAULT_MAX, DEFAULT_STEP, DEFAULT_WIDTH = 0, 100, 1, 160

local function isDisabled(slider)
    local state = slider.vcl
    return state.props.disabled == true or state.blocked == true
end

local function syncEnabled(slider)
    local disabled = isDisabled(slider)
    slider.vcl.native:SetEnabled(not disabled)
    if disabled then
        Widget.SetState(slider, "hover", false)
        Widget.SetState(slider, "pressed", false)
    end
    Widget.SetState(slider, "disabled", disabled)
end

-- Checks onValueChange. A wrong kind of value, or a command nobody has registered yet, leaves the
-- slider disabled (ADR-0008). A command registered later enables it.
local function checkBehaviour(slider)
    local state = slider.vcl
    local prop = state.props.onValueChange
    local kind, reason = ns.Commands.Kind(prop)
    state.blocked = nil
    if prop ~= nil and not kind then
        state.blocked = true
        ns.Report("VCL.Slider: onValueChange " .. reason)
    elseif kind == "command" and not ns.Commands.Has(prop.command) then
        state.blocked = true
        ns.Commands.Watch(prop.command, function()
            if slider.vcl.props.onValueChange == prop then
                slider.vcl.blocked = nil
                syncEnabled(slider)
            end
        end)
    end
end

-- Digits after the decimal point in a number's shortest form (0.05 -> 2), at most 10.
local function decimals(n)
    local text = string.format("%.10f", n)
    local fraction = string.match(text, "%.(%d-)0*$") or ""
    return #fraction
end

-- The range and step from the props, with defaults for anything that is not a usable number. A
-- wrong value is reported. syncRange keeps the result in state.low, state.high and state.step.
local function range(state)
    local props = state.props
    local low, high, step = props.min, props.max, props.step
    if low == nil then
        low = DEFAULT_MIN
    end
    if high == nil then
        high = DEFAULT_MAX
    end
    if step == nil then
        step = DEFAULT_STEP
    end
    if type(low) ~= "number" or type(high) ~= "number" or high < low then
        ns.Report("VCL.Slider: min and max must be numbers with min <= max")
        low, high = DEFAULT_MIN, DEFAULT_MAX
    end
    if type(step) ~= "number" or step <= 0 then
        ns.Report("VCL.Slider: step must be a number above 0")
        step = DEFAULT_STEP
    end
    return low, high, step
end

-- Clamps and snaps a value to min + n * step, rounded to the step's and min's decimals so a step
-- of 0.05 gives 0.35, not 0.35000000000000003.
local function normalise(state, value)
    local low, high, step = state.low, state.high, state.step
    if type(value) ~= "number" then
        value = low
    end
    value = max(low, min(high, value))
    local n = floor((value - low) / step + 0.5)
    local snapped = low + n * step
    if snapped > high then
        snapped = snapped - step
    end
    local digits = max(decimals(step), decimals(low))
    snapped = tonumber(string.format("%." .. digits .. "f", snapped))
    return max(low, min(high, snapped))
end

-- Sets the native slider's value without running our OnValueChanged logic.
local function setNative(state, value)
    state.quiet = true
    local ok, err = pcall(state.native.SetValue, state.native, value)
    state.quiet = false
    if not ok then
        error(err, 0)
    end
end

-- Applies min, max and step to the native slider and the value, with no callback.
local function syncRange(slider)
    local state = slider.vcl
    local low, high, step = range(state)
    state.low, state.high, state.step = low, high, step
    state.quiet = true
    local ok, err = pcall(function()
        state.native:SetMinMaxValues(low, high)
        state.native:SetValueStep(step)
    end)
    state.quiet = false
    if not ok then
        error(err, 0)
    end
    state.props.value = normalise(state, state.props.value)
    setNative(state, state.props.value)
end

local function opacityOf(value, tokens)
    if type(value) == "string" then
        return tokens.opacity and tokens.opacity[value]
    end
    return value
end

local function apply(slider, resolved)
    local state = slider.vcl
    local tokens, parts = resolved.tokens, resolved.parts
    local root = parts.root or {}
    slider:SetAlpha(opacityOf(root.opacity, tokens) or 1)
    slider:SetSize(state.props.width or DEFAULT_WIDTH, Style.Scale(tokens, "size", root.height) or 20)

    local trackPart = parts.track or {}
    local trackHeight = Style.Scale(tokens, "size", trackPart.height) or 4
    state.track:SetHeight(trackHeight)
    Paint.ApplyBox(state.trackBox, trackPart, tokens)

    state.range:SetHeight(trackHeight)
    Paint.ApplyBox(state.rangeBox, parts.range or {}, tokens)

    local thumbPart = parts.thumb or {}
    local thumbSize = Style.Scale(tokens, "size", thumbPart.height) or 15
    state.thumbTexture:SetSize(thumbSize, thumbSize)
    state.thumb:SetSize(thumbSize, thumbSize)
    Paint.ApplyBox(state.thumbBox, thumbPart, tokens)

    -- Base has no thumbCenter since contract 0.8 (ADR-0057); a style that sets one still gets it.
    local centerPart = parts.thumbCenter
    if centerPart then
        local centerSize = Style.Scale(tokens, "size", centerPart.height) or 6
        state.thumbCenter:SetSize(centerSize, centerSize)
        Paint.ApplyBox(state.thumbCenterBox, centerPart, tokens)
        state.thumbCenter:Show()
    else
        state.thumbCenter:Hide()
    end
end

local methods = {}

--- Sets the value, clamped and snapped. Never calls onValueChange.
function methods:SetValue(value)
    local state = self.vcl
    state.props.value = normalise(state, value)
    setNative(state, state.props.value)
end

function methods:GetValue()
    return self.vcl.props.value
end

--- Sets the range and clamps the value again. Never calls onValueChange.
function methods:SetMinMax(low, high)
    self.vcl.props.min, self.vcl.props.max = low, high
    syncRange(self)
end

--- Sets the step and snaps the value again. Never calls onValueChange.
function methods:SetStep(step)
    self.vcl.props.step = step
    syncRange(self)
end

function methods:SetDisabled(disabled)
    self.vcl.props.disabled = disabled and true or false
    syncEnabled(self)
end

function methods:IsDisabled()
    return isDisabled(self)
end

function methods:SetOnValueChange(action)
    self.vcl.props.onValueChange = action
    checkBehaviour(self)
    syncEnabled(self)
end

local function onValueChanged(native, value)
    local slider = native:GetParent()
    local state = slider.vcl
    if state.quiet then
        return
    end
    local current = state.props.value
    if isDisabled(slider) then
        setNative(state, current)
        return
    end
    local snapped = normalise(state, value)
    if snapped ~= value then
        setNative(state, snapped)
    end
    if snapped == current then
        return
    end
    state.props.value = snapped
    ns.Commands.Invoke(state.props.onValueChange, slider, { value = snapped })
end

--- Creates a Slider widget. See the header comment for props.
function VCL.Slider(parent, props)
    props = props or {}
    local slider = CreateFrame("Frame", nil, parent)
    local state = Widget.Init(slider, "Slider", props, apply)

    local native = CreateFrame("Slider", nil, slider)
    native:SetAllPoints(slider)
    native:SetOrientation("HORIZONTAL")
    native:SetObeyStepOnDrag(true)
    native:EnableMouseWheel(false)
    native:SetThumbTexture(ns.Textures.Path("white"))
    state.native = native
    state.thumbTexture = native:GetThumbTexture()
    state.thumbTexture:SetVertexColor(1, 1, 1, 0)

    state.track = CreateFrame("Frame", nil, slider)
    state.track:SetPoint("LEFT", slider, "LEFT", 0, 0)
    state.track:SetPoint("RIGHT", slider, "RIGHT", 0, 0)
    state.trackBox = Paint.Box(state.track)

    state.range = CreateFrame("Frame", nil, slider)
    state.range:SetPoint("LEFT", state.track, "LEFT", 0, 0)
    state.range:SetPoint("RIGHT", state.thumbTexture, "CENTER", 0, 0)
    state.rangeBox = Paint.Box(state.range)

    state.thumb = CreateFrame("Frame", nil, slider)
    state.thumb:SetPoint("CENTER", state.thumbTexture, "CENTER", 0, 0)
    state.thumbBox = Paint.Box(state.thumb)

    state.thumbCenter = CreateFrame("Frame", nil, state.thumb)
    state.thumbCenter:SetPoint("CENTER", state.thumb, "CENTER", 0, 0)
    state.thumbCenterBox = Paint.Box(state.thumbCenter)

    state.onProps = function(self, changes)
        if changes.onValueChange ~= nil then
            checkBehaviour(self)
        end
        if changes.min ~= nil or changes.max ~= nil or changes.step ~= nil or changes.value ~= nil then
            syncRange(self)
        end
        if changes.onValueChange ~= nil or changes.disabled ~= nil then
            syncEnabled(self)
        end
    end
    for name, fn in pairs(methods) do
        slider[name] = fn
    end

    native:SetScript("OnValueChanged", onValueChanged)
    native:SetScript("OnEnter", function(self)
        local owner = self:GetParent()
        if not isDisabled(owner) then
            Widget.SetState(owner, "hover", true)
        end
    end)
    native:SetScript("OnLeave", function(self)
        Widget.SetState(self:GetParent(), "hover", false)
    end)
    -- A hide can come before OnMouseUp or OnLeave (Escape mid-drag); clear both, as IconButton does.
    native:SetScript("OnHide", function(self)
        local owner = self:GetParent()
        Widget.SetState(owner, "hover", false)
        Widget.SetState(owner, "pressed", false)
    end)
    native:SetScript("OnMouseDown", function(self)
        local owner = self:GetParent()
        if not isDisabled(owner) then
            Widget.SetState(owner, "pressed", true)
        end
    end)
    native:SetScript("OnMouseUp", function(self)
        Widget.SetState(self:GetParent(), "pressed", false)
    end)

    if props.value == nil then
        props.value = props.min
    end
    syncRange(slider)
    checkBehaviour(slider)
    syncEnabled(slider)
    Widget.Refresh(slider)
    return slider
end
