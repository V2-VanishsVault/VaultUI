-- What every component shares: its props, its states, its cached resolved style, and repainting.
--
-- A widget is our own frame with the library's methods mixed in. Per-widget state lives in
-- frame.vcl (our frames only; never write fields onto Blizzard frames, ADR-0016 rule 2).
-- A state change repaints at once from a cache keyed by the state bitmask. A style, token or mode
-- change repaints every live widget once, on the next frame.
--
-- props.forceStates (since contract 0.7) shows states as always on, for galleries and previews:
-- Resolve paints the union of the real and the forced states. It changes the look only; HasState
-- and the widget's behaviour keep reading the real states.
--
-- Since contract 0.8 (ADR-0057) frame widths are UI units snapped to whole physical pixels
-- (Paint.FrameWidth), so they change with the UI scale: this file's one event frame listens for
-- UI_SCALE_CHANGED and DISPLAY_SIZE_CHANGED and schedules a restyle of every widget.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget = {}

local live = setmetatable({}, { __mode = "k" })
local guards = {}
local restyleQueued = false
-- forceStates names already reported as unknown, so each is reported once.
local reportedUnknown = {}

local function guardFor(component)
    local guard = guards[component]
    if not guard then
        guard = ns.Safe.NewGuard("component " .. component, 3)
        guards[component] = guard
    end
    return guard
end

local methods = {}

--- Merges `changes` into the widget's props and repaints.
function methods:SetProps(changes)
    local state = self.vcl
    for key, value in pairs(changes) do
        state.props[key] = value
    end
    state.cache = {}
    if state.onProps then
        state.onProps(self, changes)
    end
    Widget.Refresh(self)
end

--- One prop's current value.
function methods:GetProp(key)
    return self.vcl.props[key]
end

--- True when the widget is in `state` ("hover", "disabled", ...).
function methods:HasState(state)
    return self.vcl.states[state] == true
end

--- Sets up a frame as a widget of `component`. `apply(frame, resolved)` paints it.
function Widget.Init(frame, component, props, apply)
    frame.vcl = {
        component = component,
        props = props or {},
        states = {},
        mask = 0,
        cache = {},
        generation = -1,
        apply = apply,
    }
    for name, fn in pairs(methods) do
        frame[name] = fn
    end
    live[frame] = true
    return frame.vcl
end

-- The states to paint and their bitmask: the real states, plus props.forceStates when it turns at
-- least one known state on (a new table then, with the union's bitmask). Unknown names are
-- reported once each and ignored.
local function paintedStates(state)
    local forced = state.props.forceStates
    if type(forced) ~= "table" then
        return state.states, state.mask
    end
    local union, mask
    for name, on in pairs(forced) do
        local bit = ns.Style.STATE_BIT[name]
        if not bit then
            local key = tostring(name)
            if not reportedUnknown[key] then
                reportedUnknown[key] = true
                ns.Report("VCL." .. state.component .. ": forceStates has an unknown state " .. key)
            end
        elseif on == true and not state.states[name] then
            if not union then
                union, mask = {}, state.mask
                for real, value in pairs(state.states) do
                    union[real] = value
                end
            end
            if not union[name] then
                union[name] = true
                mask = mask + bit
            end
        end
    end
    if union then
        return union, mask
    end
    return state.states, state.mask
end

--- The widget's resolved style for its current states (with any forceStates), from cache when it can.
function Widget.Resolve(frame)
    local state = frame.vcl
    local generation = ns.Style.Generation()
    if state.generation ~= generation then
        state.cache = {}
        state.generation = generation
    end
    local states, mask = paintedStates(state)
    local resolved = state.cache[mask]
    if resolved == nil then
        local styleName = ns.Style.Active(state.props.host)
        resolved = ns.Style.Resolve(styleName, state.component, state.props, states) or false
        state.cache[mask] = resolved
    end
    return resolved or nil
end

--- Repaints a widget now.
function Widget.Refresh(frame)
    local state = frame.vcl
    local resolved = Widget.Resolve(frame)
    if resolved and state.apply then
        guardFor(state.component):Call(state.apply, frame, resolved)
    end
end

--- Turns a state on or off and repaints when it changed.
function Widget.SetState(frame, name, on)
    local bit = ns.Style.STATE_BIT[name]
    if not bit then
        error("VaultComponentsLib: unknown state " .. tostring(name), 2)
    end
    local state = frame.vcl
    on = on and true or nil
    if state.states[name] == on then
        return
    end
    state.states[name] = on
    state.mask = on and state.mask + bit or state.mask - bit
    Widget.Refresh(frame)
end

--- Repaints every live widget once, on the next frame, then every region VCL.Paint keeps painted
--- (Core/Region.lua): one pass for both. Called when styles, tokens or the mode change.
function Widget.ScheduleRestyleAll()
    if restyleQueued then
        return
    end
    restyleQueued = true
    C_Timer.After(0, function()
        restyleQueued = false
        for frame in pairs(live) do
            Widget.Refresh(frame)
        end
        if ns.Region then
            ns.Region.RepaintAll()
        end
    end)
end

-- Snapped widths follow a UI scale or window size change: one restyle pass on the next frame.
local scaleEvents = CreateFrame("Frame")
scaleEvents:RegisterEvent("UI_SCALE_CHANGED")
scaleEvents:RegisterEvent("DISPLAY_SIZE_CHANGED")
scaleEvents:SetScript("OnEvent", function()
    Widget.ScheduleRestyleAll()
end)
Widget.scaleEvents = scaleEvents

--- Number of live widgets (for tests and the debug panel).
function Widget.Count()
    local n = 0
    for _ in pairs(live) do
        n = n + 1
    end
    return n
end

ns.Widget = Widget
