-- The shared combat queue (ADR-0016, rule 5). Every layout, attribute or visibility change on a
-- protected frame goes through here instead of checking InCombatLockdown() by hand.
--
--   VCL.AfterCombat(fn, key)        runs fn now, or when combat ends (PLAYER_REGEN_ENABLED)
--   VCL.AfterRestrictions(fn, key)  runs fn now, or one frame after combat and every addon
--                                   restriction have ended
--   VCL.IsRestricted()              true in combat lockdown or under a restriction (since 0.7)
--
-- A `key` makes the call replace an earlier queued call with the same key, so a burst of layout
-- requests runs once with the latest values. Queued calls run in the order they were first queued.
--
-- The restriction queue never runs inside ADDON_RESTRICTION_STATE_CHANGED: while the client
-- dispatches that event, C_RestrictedActions.IsAddOnRestrictionActive reads false for every kind,
-- even one that is still on. Each event (and PLAYER_REGEN_ENABLED) schedules a check one frame
-- later, which flushes only when nothing is restricted then.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Combat = {}

local function newQueue()
    return { order = {}, byKey = {}, count = 0 }
end

local combatQueue = newQueue()
local restrictionQueue = newQueue()

local function push(queue, fn, key)
    if key ~= nil and queue.byKey[key] then
        queue.byKey[key].fn = fn
        return
    end
    local job = { fn = fn, key = key }
    queue.count = queue.count + 1
    queue.order[queue.count] = job
    if key ~= nil then
        queue.byKey[key] = job
    end
end

local function flush(queue)
    -- Jobs queued while flushing wait for the next flush, so a job that re-queues cannot loop.
    local jobs, count = queue.order, queue.count
    queue.order, queue.byKey, queue.count = {}, {}, 0
    for i = 1, count do
        ns.Safe.Call(jobs[i].fn)
    end
end

--- True while the player is in combat lockdown.
function Combat.InLockdown()
    return InCombatLockdown() == true
end

--- True while any addon restriction other than Chat is active (Forever's C_RestrictedActions).
function Combat.Restricted()
    if not ns.Client.hasRestrictions or not Enum or not Enum.AddOnRestrictionType then
        return false
    end
    for name, value in pairs(Enum.AddOnRestrictionType) do
        if name ~= "Chat" and C_RestrictedActions.IsAddOnRestrictionActive(value) then
            return true
        end
    end
    return false
end

--- True in combat lockdown or while any addon restriction other than Chat is active: what
--- AfterRestrictions waits for. Reads false inside an ADDON_RESTRICTION_STATE_CHANGED handler,
--- because the client's own check does.
function Combat.IsRestricted()
    return Combat.InLockdown() or Combat.Restricted()
end

--- Runs fn now when out of combat, otherwise when combat ends. Returns true when it ran now.
function Combat.AfterCombat(fn, key)
    if not Combat.InLockdown() then
        ns.Safe.Call(fn)
        return true
    end
    push(combatQueue, fn, key)
    return false
end

--- Runs fn now when out of combat and unrestricted, otherwise one frame after both have ended.
function Combat.AfterRestrictions(fn, key)
    if not Combat.IsRestricted() then
        ns.Safe.Call(fn)
        return true
    end
    push(restrictionQueue, fn, key)
    return false
end

--- Number of calls waiting (for tests and the debug panel).
function Combat.Pending()
    return combatQueue.count, restrictionQueue.count
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
if ns.Client.hasRestrictions then
    events:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
end
-- Flushes the restriction queue when it has calls and nothing is restricted. Runs a frame after
-- the event, never inside it (see the header).
local function tryFlush()
    if restrictionQueue.count > 0 and not Combat.InLockdown() and not Combat.Restricted() then
        flush(restrictionQueue)
    end
end

events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        flush(combatQueue)
    end
    C_Timer.After(0, tryFlush)
end)

VCL.AfterCombat = Combat.AfterCombat
VCL.AfterRestrictions = Combat.AfterRestrictions
VCL.InCombat = Combat.InLockdown
VCL.IsRestricted = Combat.IsRestricted
ns.Combat = Combat
