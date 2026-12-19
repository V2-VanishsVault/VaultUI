-- Turns Blizzard's generated API documentation into JSON.
--
--   luajit tools/forever-api/extract.lua <docs dir> [file.lua ...]
--
-- Each file in Interface/AddOns/Blizzard_APIDocumentationGenerated builds a table and hands
-- it to APIDocumentation:AddDocumentationTable. This runs the files (the ones named, or else
-- the ones the folder's .toc lists) with a stand-in APIDocumentation that keeps each table,
-- then prints them to stdout as a JSON array of { "file": ..., "table": ... }.
--
-- Nothing is dropped or renamed: every key a file sets reaches the JSON as it was written.
-- Some values name game globals the docs never define (Enum.SecretAspect.Text, Constants.X.Y,
-- NUM_BAG_SLOTS). Those become { "$expr": "Enum.SecretAspect.Text" }, plus "value" when the
-- docs themselves define it (an enumeration's EnumValue or a constants table's Value).
--
-- A tool for LuaJIT, not AddOn code: it needs io, os and setfenv (to run each doc file in a
-- sandbox), which the game rules forbid in AddOns. Plain Lua 5.1, no libraries; fetch.ts runs it.

local dir, files = arg[1], {}
if not dir then
    io.stderr:write("usage: luajit extract.lua <docs dir> [file.lua ...]\n")
    os.exit(2)
end
for i = 2, #arg do
    files[#files + 1] = arg[i]
end

-- The .toc lists every documentation file, one per line.
if #files == 0 then
    local toc
    local listing = io.open(dir .. "/Blizzard_APIDocumentationGenerated.toc", "r")
    if listing then
        toc = listing:read("*a")
        listing:close()
    end
    if not toc then
        io.stderr:write("extract.lua: no files named and no Blizzard_APIDocumentationGenerated.toc in " .. dir .. "\n")
        os.exit(2)
    end
    for line in toc:gmatch("[^\r\n]+") do
        local name = line:match("^%s*([^#%s][^%s]*%.lua)%s*$")
        if name then
            files[#files + 1] = name
        end
    end
end

-- References to globals the docs don't define. A reference remembers how it was written,
-- so it can be printed back ("Enum.SecretAspect.Text") and, later, resolved to a value.
local Ref = {}
local function isRef(v)
    return getmetatable(v) == Ref
end
local function makeRef(node)
    return setmetatable({ node = node }, Ref)
end

local function exprOf(v, wrap)
    if not isRef(v) then
        if type(v) == "string" then
            return string.format("%q", v)
        end
        return tostring(v)
    end
    local node = rawget(v, "node")
    if node.path then
        return node.path
    end
    local text
    if node.op == "unm" then
        text = "-" .. exprOf(node.a, true)
    elseif node.op == "call" then
        text = exprOf(node.a, true) .. "()"
    else
        text = exprOf(node.a, true) .. " " .. node.op .. " " .. exprOf(node.b, true)
    end
    if wrap then
        return "(" .. text .. ")"
    end
    return text
end

Ref.__index = function(self, key)
    local node = rawget(self, "node")
    if node.parts then
        local parts = { unpack(node.parts) }
        parts[#parts + 1] = key
        return makeRef({ path = node.path .. "." .. tostring(key), parts = parts })
    end
    return makeRef({ path = exprOf(self, true) .. "." .. tostring(key) })
end
local OPERATORS = {
    __add = "+",
    __sub = "-",
    __mul = "*",
    __div = "/",
    __mod = "%",
    __pow = "^",
    __concat = "..",
}
for op, symbol in pairs(OPERATORS) do
    Ref[op] = function(a, b)
        return makeRef({ op = symbol, a = a, b = b })
    end
end
Ref.__unm = function(a)
    return makeRef({ op = "unm", a = a })
end
Ref.__call = function(a)
    return makeRef({ op = "call", a = a })
end
Ref.__tostring = function(v)
    return exprOf(v)
end

-- Reading `Enum` gives a reference whose path grows with each index: Enum.SecretAspect.Text.
-- The parts are kept so the path can be walked when resolving.
local function rootRef(name)
    return makeRef({ path = name, parts = { name } })
end

local collected = {}
local current
local APIDocumentation = {}
function APIDocumentation:AddDocumentationTable(t)
    collected[#collected + 1] = { file = current, table = t }
end

local env = setmetatable({ APIDocumentation = APIDocumentation }, {
    __index = function(_, name)
        return rootRef(name)
    end,
    __newindex = function(t, name, value)
        rawset(t, name, value)
    end,
})

local failures = 0
for _, file in ipairs(files) do
    current = file
    local chunk, err = loadfile(dir .. "/" .. file)
    if not chunk then
        io.stderr:write("extract.lua: could not load " .. file .. ": " .. tostring(err) .. "\n")
        failures = failures + 1
    else
        setfenv(chunk, env)
        local ok, runErr = pcall(chunk)
        if not ok then
            io.stderr:write("extract.lua: " .. file .. " failed: " .. tostring(runErr) .. "\n")
            failures = failures + 1
        end
    end
end

-- What the docs themselves define: Enum.<Name>.<Field> and Constants.<Name>.<Field>.
local known = { Enum = {}, Constants = {} }
for _, doc in ipairs(collected) do
    for _, t in ipairs(type(doc.table.Tables) == "table" and doc.table.Tables or {}) do
        if t.Type == "Enumeration" and type(t.Name) == "string" then
            local values = {}
            for _, field in ipairs(t.Fields or {}) do
                if type(field.Name) == "string" and type(field.EnumValue) == "number" then
                    values[field.Name] = field.EnumValue
                end
            end
            known.Enum[t.Name] = values
        elseif t.Type == "Constants" and type(t.Name) == "string" then
            local values = {}
            for _, field in ipairs(t.Values or {}) do
                if type(field.Name) == "string" and not isRef(field.Value) then
                    values[field.Name] = field.Value
                end
            end
            known.Constants[t.Name] = values
        end
    end
end

local function resolve(v, depth)
    depth = depth or 0
    if not isRef(v) then
        return v
    end
    if depth > 20 then
        return nil
    end
    local node = rawget(v, "node")
    if node.path and not node.parts then
        return nil
    elseif node.parts then
        local at = known
        for _, part in ipairs(node.parts) do
            if type(at) ~= "table" then
                return nil
            end
            at = at[part]
        end
        if type(at) == "table" then
            return nil
        end
        return at
    end
    local a = resolve(node.a, depth + 1)
    local b = node.b ~= nil and resolve(node.b, depth + 1) or nil
    if type(a) ~= "number" or (node.b ~= nil and type(b) ~= "number") then
        return nil
    end
    if node.op == "+" then
        return a + b
    elseif node.op == "-" then
        return a - b
    elseif node.op == "*" then
        return a * b
    elseif node.op == "/" then
        return a / b
    elseif node.op == "%" then
        return a % b
    elseif node.op == "^" then
        return a ^ b
    elseif node.op == "unm" then
        return -a
    end
    return nil
end

-- JSON. Objects come out with sorted keys so two runs over the same docs match byte for byte.
local escapes = {
    ['"'] = '\\"',
    ["\\"] = "\\\\",
    ["\b"] = "\\b",
    ["\f"] = "\\f",
    ["\n"] = "\\n",
    ["\r"] = "\\r",
    ["\t"] = "\\t",
}
local function encodeString(s)
    return '"'
        .. s:gsub('[%c"\\]', function(c)
            return escapes[c] or string.format("\\u%04x", c:byte())
        end)
        .. '"'
end

local function encodeNumber(n)
    if n ~= n or n == math.huge or n == -math.huge then
        return "null"
    end
    if n == math.floor(n) and math.abs(n) < 2 ^ 53 then
        return string.format("%d", n)
    end
    return string.format("%.17g", n)
end

local encode
local function isArray(t)
    local count = 0
    for k in pairs(t) do
        if type(k) ~= "number" or k < 1 or k ~= math.floor(k) then
            return false
        end
        count = count + 1
    end
    return count == #t
end

encode = function(v, out, depth)
    if depth > 64 then
        error("tables nested too deep")
    end
    local kind = type(v)
    if v == nil then
        out[#out + 1] = "null"
    elseif kind == "boolean" then
        out[#out + 1] = v and "true" or "false"
    elseif kind == "number" then
        out[#out + 1] = encodeNumber(v)
    elseif kind == "string" then
        out[#out + 1] = encodeString(v)
    elseif isRef(v) then
        out[#out + 1] = '{"$expr":' .. encodeString(exprOf(v))
        local value = resolve(v)
        if value ~= nil then
            out[#out + 1] = ',"value":'
            encode(value, out, depth + 1)
        end
        out[#out + 1] = "}"
    elseif kind == "table" then
        if isArray(v) then
            out[#out + 1] = "["
            for i = 1, #v do
                if i > 1 then
                    out[#out + 1] = ","
                end
                encode(v[i], out, depth + 1)
            end
            out[#out + 1] = "]"
        else
            local keys = {}
            for k in pairs(v) do
                keys[#keys + 1] = tostring(k)
            end
            table.sort(keys)
            local byName = {}
            for k, value in pairs(v) do
                byName[tostring(k)] = value
            end
            out[#out + 1] = "{"
            for i, k in ipairs(keys) do
                if i > 1 then
                    out[#out + 1] = ","
                end
                out[#out + 1] = encodeString(k) .. ":"
                encode(byName[k], out, depth + 1)
            end
            out[#out + 1] = "}"
        end
    else
        -- Functions or userdata never appear in the docs; say what was there rather than fail.
        out[#out + 1] = '{"$expr":' .. encodeString("<" .. kind .. ">") .. "}"
    end
end

local out = { "[" }
for i, doc in ipairs(collected) do
    if i > 1 then
        out[#out + 1] = ",\n"
    end
    out[#out + 1] = '{"file":' .. encodeString(doc.file) .. ',"table":'
    encode(doc.table, out, 0)
    out[#out + 1] = "}"
end
out[#out + 1] = "]\n"
io.write(table.concat(out))

if failures > 0 then
    io.stderr:write(string.format("extract.lua: %d of %d files failed\n", failures, #files))
    os.exit(1)
end
