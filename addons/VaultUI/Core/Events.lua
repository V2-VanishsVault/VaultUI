-- The kernel's one event frame (ADR-0012). Modules and plugins receive game events through their
-- handle (handle:RegisterEvent); nobody else creates an event frame for them.
--
-- Listener lists are copied on change, never edited in place, so a listener added or removed while
-- an event is being dispatched takes effect from the next dispatch. Dispatch allocates nothing.
-- A coalesced listener (bursty events such as UNIT_AURA) runs at most once per frame, with the
-- event name only, on the next frame.
local _, ns = ...

local Events = {}

local frame = CreateFrame("Frame")
local listeners = {} -- event -> array of { owner, fn, coalesce }
local pendingCoalesced = {} -- listener entry -> true

local function without(list, predicate)
    local out = {}
    for i = 1, #list do
        if not predicate(list[i]) then
            out[#out + 1] = list[i]
        end
    end
    return out
end

local function runCoalesced(entry, event)
    pendingCoalesced[entry] = nil
    if entry.removed then
        return
    end
    entry.owner.guard:Call(entry.fn, event)
end

frame:SetScript("OnEvent", function(_, event, ...)
    local list = listeners[event]
    if not list then
        return
    end
    for i = 1, #list do
        local entry = list[i]
        if entry.coalesce then
            if not pendingCoalesced[entry] then
                pendingCoalesced[entry] = true
                C_Timer.After(0, function()
                    runCoalesced(entry, event)
                end)
            end
        else
            entry.owner.guard:Call(entry.fn, event, ...)
        end
    end
end)

--- Calls fn(event, ...) for `event` on behalf of `owner` (a kernel record with a guard).
--- opts.coalesce = true: at most once per frame, on the next frame, as fn(event).
function Events.Register(owner, event, fn, opts)
    if type(fn) ~= "function" then
        error("RegisterEvent: fn must be a function", 3)
    end
    local list = listeners[event]
    if not list then
        list = {}
        frame:RegisterEvent(event)
    end
    local copy = { owner = owner, fn = fn, coalesce = opts and opts.coalesce or false }
    local out = {}
    for i = 1, #list do
        out[i] = list[i]
    end
    out[#out + 1] = copy
    listeners[event] = out
end

local function setList(event, list)
    if #list == 0 then
        listeners[event] = nil
        frame:UnregisterEvent(event)
    else
        listeners[event] = list
    end
end

--- Removes `owner`'s listeners for one event.
function Events.Unregister(owner, event)
    local list = listeners[event]
    if not list then
        return
    end
    setList(
        event,
        without(list, function(entry)
            if entry.owner == owner then
                entry.removed = true
                return true
            end
            return false
        end)
    )
end

--- Removes every listener `owner` registered.
function Events.UnregisterOwner(owner)
    for event in pairs(listeners) do
        Events.Unregister(owner, event)
    end
end

--- Number of listeners for an event (for tests and the debug panel).
function Events.Count(event)
    return listeners[event] and #listeners[event] or 0
end

ns.Events = Events
