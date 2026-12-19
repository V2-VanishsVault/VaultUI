-- Error isolation for plugins and modules (ADR-0012). Every callback a plugin gives VaultUI runs
-- through its owner's guard:
--   * errors go to the global error handler (so Lightning Bug sees them), unchanged: an error
--     message can be a secret value, so it is never concatenated or inspected here;
--   * repeats are rate-limited: at most FORWARD_PER_WINDOW errors per owner per window reach the
--     handler, the rest are counted;
--   * the circuit breaker: TRIP_PER_WINDOW errors in one window turn the owner off until reload.
local _, ns = ...

local WINDOW = 10
local FORWARD_PER_WINDOW = 3
local TRIP_PER_WINDOW = 10

local Errors = {}

local function report(err)
    if CallErrorHandler then
        return CallErrorHandler(err)
    end
    return geterrorhandler()(err)
end

local Guard = {}
Guard.__index = Guard

--- Runs fn(...) under the guard. Returns true plus fn's results, or false when fn errored or the
--- guard has tripped (then fn is not called).
function Guard:Call(fn, ...)
    if self.tripped then
        return false
    end
    return xpcall(fn, self.handler, ...)
end

--- A guard for one owner. `onTrip(name)` runs once, on the next frame, when it trips.
function Errors.NewGuard(name, onTrip)
    local guard = setmetatable({
        name = name,
        tripped = false,
        total = 0,
        suppressed = 0,
        windowStart = -math.huge,
        windowCount = 0,
    }, Guard)
    guard.handler = function(err)
        guard.total = guard.total + 1
        local now = GetTime()
        if now - guard.windowStart > WINDOW then
            guard.windowStart = now
            guard.windowCount = 0
        end
        guard.windowCount = guard.windowCount + 1
        if guard.windowCount <= FORWARD_PER_WINDOW then
            report(err)
        else
            guard.suppressed = guard.suppressed + 1
        end
        if guard.windowCount >= TRIP_PER_WINDOW and not guard.tripped then
            guard.tripped = true
            if onTrip then
                C_Timer.After(0, function()
                    pcall(onTrip, name)
                end)
            end
        end
        return err
    end
    return guard
end

Errors.WINDOW = WINDOW
Errors.FORWARD_PER_WINDOW = FORWARD_PER_WINDOW
Errors.TRIP_PER_WINDOW = TRIP_PER_WINDOW
Errors.Report = report
ns.Errors = Errors
