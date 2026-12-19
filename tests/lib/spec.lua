-- A small test runner with busted's names (describe, it, before_each, after_each, pending and
-- assert.*), so specs read like busted specs and could move to busted unchanged. We use our own
-- because busted needs LuaRocks, which this machine and CI do not have (ADR-0017).
local Spec = {}

local root = { name = "", children = {}, before = {}, after = {} }
local current = root
local results = { passed = 0, failed = 0, pending = 0, failures = {} }

function Spec.describe(name, fn)
    local node = { name = name, children = {}, before = {}, after = {}, parent = current }
    table.insert(current.children, node)
    local previous = current
    current = node
    local ok, err = pcall(fn)
    current = previous
    if not ok then
        table.insert(node.children, {
            name = "(describe body)",
            fn = function()
                error(err, 0)
            end,
        })
    end
end

function Spec.it(name, fn)
    table.insert(current.children, { name = name, fn = fn })
end

function Spec.pending(name)
    table.insert(current.children, { name = name, pending = true })
end

function Spec.before_each(fn)
    table.insert(current.before, fn)
end

function Spec.after_each(fn)
    table.insert(current.after, fn)
end

-- Deep equality with a path to the first difference.
local function same(a, b, path, seen)
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false, path
    end
    seen = seen or {}
    if seen[a] == b then
        return true
    end
    seen[a] = b
    for k, v in pairs(a) do
        local ok, where = same(v, b[k], path .. "." .. tostring(k), seen)
        if not ok then
            return false, where
        end
    end
    for k in pairs(b) do
        if a[k] == nil then
            return false, path .. "." .. tostring(k)
        end
    end
    return true
end

local function show(value)
    if type(value) == "string" then
        return string.format("%q", value)
    end
    if type(value) == "table" then
        local parts = {}
        for k, v in pairs(value) do
            parts[#parts + 1] = tostring(k) .. "=" .. (type(v) == "table" and "{...}" or tostring(v))
            if #parts > 8 then
                parts[#parts + 1] = "..."
                break
            end
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(value)
end

local function fail(message, level)
    error(message, (level or 1) + 2)
end

local A = {}

function A.same(expected, actual, message)
    local ok, where = same(expected, actual, "")
    if not ok then
        fail(
            (message and message .. ": " or "")
                .. "tables differ at "
                .. (where ~= "" and where or "the top")
                .. "\n  expected: "
                .. show(expected)
                .. "\n  actual:   "
                .. show(actual)
        )
    end
end

function A.equal(expected, actual, message)
    if expected ~= actual then
        fail((message and message .. ": " or "") .. "expected " .. show(expected) .. ", got " .. show(actual))
    end
end

function A.near(expected, actual, tolerance, message)
    if type(actual) ~= "number" or math.abs(expected - actual) > tolerance then
        fail(
            (message and message .. ": " or "")
                .. "expected "
                .. tostring(expected)
                .. " +/- "
                .. tostring(tolerance)
                .. ", got "
                .. show(actual)
        )
    end
end

function A.is_true(value, message)
    if value ~= true then
        fail((message and message .. ": " or "") .. "expected true, got " .. show(value))
    end
end

function A.is_false(value, message)
    if value ~= false then
        fail((message and message .. ": " or "") .. "expected false, got " .. show(value))
    end
end

function A.is_nil(value, message)
    if value ~= nil then
        fail((message and message .. ": " or "") .. "expected nil, got " .. show(value))
    end
end

function A.is_not_nil(value, message)
    if value == nil then
        fail((message and message .. ": " or "") .. "expected a value, got nil")
    end
end

function A.truthy(value, message)
    if not value then
        fail((message and message .. ": " or "") .. "expected a truthy value, got " .. show(value))
    end
end

function A.falsy(value, message)
    if value then
        fail((message and message .. ": " or "") .. "expected a falsy value, got " .. show(value))
    end
end

function A.has_error(fn, pattern, message)
    local ok, err = pcall(fn)
    if ok then
        fail((message and message .. ": " or "") .. "expected an error")
    end
    if pattern and not string.find(tostring(err), pattern, 1, true) then
        fail((message and message .. ": " or "") .. "error " .. show(tostring(err)) .. " lacks " .. show(pattern))
    end
end

function A.has_no_error(fn, message)
    local ok, err = pcall(fn)
    if not ok then
        fail((message and message .. ": " or "") .. "unexpected error: " .. tostring(err))
    end
end

function A.matches(pattern, actual, message)
    if type(actual) ~= "string" or not string.find(actual, pattern) then
        fail((message and message .. ": " or "") .. show(actual) .. " does not match " .. show(pattern))
    end
end

function A.not_equal(unexpected, actual, message)
    if unexpected == actual then
        fail((message and message .. ": " or "") .. "expected a value other than " .. show(actual))
    end
end

function A.not_same(unexpected, actual, message)
    if pcall(A.same, unexpected, actual) then
        fail((message and message .. ": " or "") .. "expected a value other than " .. show(actual))
    end
end

-- busted spellings: assert.are.same, assert.are.equal, assert.are_not.equal, assert.is_true, ...
A.are = { same = A.same, equal = A.equal, near = A.near }
A.is = { ["true"] = A.is_true, ["false"] = A.is_false, ["nil"] = A.is_nil }
A.are_not = { same = A.not_same, equal = A.not_equal }
A.equals = A.equal
A.has = { error = A.has_error, no_error = A.has_no_error }
A.has_errors = A.has_error

Spec.assert = setmetatable(A, {
    __call = function(_, value, message, ...)
        if not value then
            fail(message or "assertion failed!")
        end
        return value, message, ...
    end,
})

local function collectHooks(node, kind)
    local chain = {}
    local n = node
    while n do
        table.insert(chain, 1, n)
        n = n.parent
    end
    local hooks = {}
    for _, item in ipairs(chain) do
        for _, fn in ipairs(item[kind]) do
            hooks[#hooks + 1] = fn
        end
    end
    return hooks
end

local function runNode(node, prefix, file)
    for _, child in ipairs(node.children) do
        local name = prefix ~= "" and (prefix .. " " .. child.name) or child.name
        if child.children then
            runNode(child, name, file)
        elseif child.pending then
            results.pending = results.pending + 1
        else
            local ok, err = true, nil
            for _, hook in ipairs(collectHooks(node, "before")) do
                if ok then
                    ok, err = xpcall(hook, debug.traceback)
                end
            end
            if ok then
                ok, err = xpcall(child.fn, debug.traceback)
            end
            local afters = collectHooks(node, "after")
            for i = #afters, 1, -1 do
                local aok, aerr = xpcall(afters[i], debug.traceback)
                if ok and not aok then
                    ok, err = false, aerr
                end
            end
            if ok then
                results.passed = results.passed + 1
            else
                results.failed = results.failed + 1
                table.insert(results.failures, { file = file, name = name, err = err })
            end
        end
    end
end

--- Runs a spec file's chunk to collect its tests, then runs them.
function Spec.runFile(file, chunk)
    root = { name = "", children = {}, before = {}, after = {} }
    current = root
    local ok, err = pcall(chunk)
    if not ok then
        results.failed = results.failed + 1
        table.insert(results.failures, { file = file, name = "(loading the spec)", err = err })
        return
    end
    runNode(root, "", file)
end

function Spec.results()
    return results
end

return Spec
