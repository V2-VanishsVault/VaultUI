-- Hook points: the places where plugins and modules extend each other (ADR-0012). A hook point is
-- declared by its owner only, its name starts with the owner's id ("vaultui.unitframe.created"),
-- and it is one of:
--   event   the owner fires it; listeners are told, and their return values are ignored
--   filter  the owner passes a value through every filter, lowest priority number first
--           (default 10, ties in registration order); a filter returning nil or erroring keeps
--           the value it was given
--   slot    a container the owner declares; others add builders, the owner calls them
-- Listening before the owner declares the point is fine (load order varies): the entries wait,
-- and entries of the wrong kind are dropped with an error when it is declared.
-- Lists are copied on change, so dispatch never allocates and is safe against changes mid-dispatch.
local _, ns = ...

local HookPoints = {}

local KINDS = { event = true, filter = true, slot = true }
local DEFAULT_PRIORITY = 10

local points = {} -- name -> { kind, owner, list, n }
local sequence = 0

local function point(name)
    local p = points[name]
    if not p then
        p = { list = {}, n = 0 }
        points[name] = p
    end
    return p
end

local function setList(p, list)
    p.list = list
    p.n = #list
end

local function sortEntries(list)
    table.sort(list, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        return a.seq < b.seq
    end)
end

--- Declares a hook point. `owner.id` must prefix the name.
function HookPoints.Define(owner, name, kind)
    if type(name) ~= "string" or string.sub(name, 1, #owner.id + 1) ~= owner.id .. "." then
        error('DefineHook: the name must start with "' .. owner.id .. '."', 3)
    end
    if not KINDS[kind] then
        error("DefineHook: kind must be event, filter or slot", 3)
    end
    local p = point(name)
    if p.kind then
        error('DefineHook: "' .. name .. '" is already declared', 3)
    end
    p.kind, p.owner = kind, owner
    local kept = {}
    for _, entry in ipairs(p.list) do
        if entry.kind == kind then
            kept[#kept + 1] = entry
        else
            ns.Errors.Report(
                "VaultUI: " .. entry.owner.name .. " used " .. name .. " as a " .. entry.kind .. "; it is a " .. kind
            )
        end
    end
    setList(p, kept)
end

--- Adds an entry: a listener (event), a filter, or a builder (slot).
function HookPoints.Add(owner, name, kind, fn, priority)
    if type(fn) ~= "function" then
        error("the callback must be a function", 3)
    end
    local p = point(name)
    if p.kind and p.kind ~= kind then
        error('"' .. name .. '" is a ' .. p.kind .. " hook, not a " .. kind .. " hook", 3)
    end
    sequence = sequence + 1
    local list = {}
    for i = 1, p.n do
        list[i] = p.list[i]
    end
    list[#list + 1] = { owner = owner, fn = fn, kind = kind, priority = priority or DEFAULT_PRIORITY, seq = sequence }
    sortEntries(list)
    setList(p, list)
end

local function requireOwner(owner, name, kind)
    local p = points[name]
    if not p or not p.kind then
        error('"' .. name .. '" is not declared', 3)
    end
    if p.owner ~= owner then
        error('only the owner of "' .. name .. '" may use it this way', 3)
    end
    if p.kind ~= kind then
        error('"' .. name .. '" is a ' .. p.kind .. " hook", 3)
    end
    return p
end

--- Tells every listener of an event hook. Owner only.
function HookPoints.Fire(owner, name, ...)
    local p = points[name]
    if not p or p.owner ~= owner or p.kind ~= "event" then
        requireOwner(owner, name, "event")
    end
    if p.n == 0 then
        return
    end
    local list = p.list
    for i = 1, #list do
        local entry = list[i]
        entry.owner.guard:Call(entry.fn, ...)
    end
end

local function applyFilter(guard, fn, value, ...)
    local ok, result = guard:Call(fn, value, ...)
    if ok and result ~= nil then
        return result
    end
    return value
end

--- Passes `value` through every filter of a filter hook and returns the result. Owner only.
function HookPoints.Apply(owner, name, value, ...)
    local p = points[name]
    if not p or p.owner ~= owner or p.kind ~= "filter" then
        requireOwner(owner, name, "filter")
    end
    local list = p.list
    for i = 1, #list do
        local entry = list[i]
        value = applyFilter(entry.owner.guard, entry.fn, value, ...)
    end
    return value
end

--- Calls every builder in a slot with (container, ...). Owner only.
function HookPoints.Build(owner, name, container, ...)
    local p = points[name]
    if not p or p.owner ~= owner or p.kind ~= "slot" then
        requireOwner(owner, name, "slot")
    end
    local list = p.list
    for i = 1, #list do
        local entry = list[i]
        entry.owner.guard:Call(entry.fn, container, ...)
    end
end

--- Removes everything `owner` added. Hook points it declared stay declared but are emptied of
--- its own entries; other owners' entries stay so they work again after a reload.
function HookPoints.RemoveOwner(owner)
    for _, p in pairs(points) do
        local kept = {}
        for _, entry in ipairs(p.list) do
            if entry.owner ~= owner then
                kept[#kept + 1] = entry
            end
        end
        if #kept ~= p.n then
            setList(p, kept)
        end
    end
end

--- Number of entries on a hook point (for tests and the debug panel).
function HookPoints.Count(name)
    return points[name] and points[name].n or 0
end

ns.HookPoints = HookPoints
