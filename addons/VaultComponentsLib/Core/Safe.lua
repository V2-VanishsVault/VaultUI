-- Calling code we do not control (host callbacks, renderers, queued jobs) without letting its
-- errors break ours. Errors still reach the global error handler, so Lightning Bug sees them.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local xpcall = xpcall

-- Blizzard's CallErrorHandler (ErrorUtil.lua) reports through geterrorhandler() and keeps the
-- reported stack pointed at the caller. Fall back to the handler itself on clients without it.
local function report(err)
    if CallErrorHandler then
        return CallErrorHandler(err)
    end
    return geterrorhandler()(err)
end

local Safe = {}

--- Runs fn(...) and reports an error instead of raising it. Returns true plus fn's results, or false.
function Safe.Call(fn, ...)
    return xpcall(fn, report, ...)
end

local Guard = {}
Guard.__index = Guard

--- Like Safe.Call, but after `limit` errors the guard trips and stops calling anything until the
--- next reload. Returns false without calling once tripped.
function Guard:Call(fn, ...)
    if self.tripped then
        return false
    end
    return xpcall(fn, self.handler, ...)
end

--- A guard for one owner (a renderer, a plugin). `onTrip(name)` runs once when it trips.
function Safe.NewGuard(name, limit, onTrip)
    local guard = setmetatable({ name = name, limit = limit or 3, errors = 0, tripped = false }, Guard)
    guard.handler = function(err)
        guard.errors = guard.errors + 1
        if guard.errors >= guard.limit and not guard.tripped then
            guard.tripped = true
            if onTrip then
                pcall(onTrip, name)
            end
        end
        return report(err)
    end
    return guard
end

ns.Safe = Safe
ns.Report = report
