-- A small JSON reader for the specs, so they can check generated Lua data against V2's own token
-- files without trusting the generator. Test-only: AddOns use C_EncodingUtil in game.
-- Objects become Lua tables keyed by string; arrays become sequences; null becomes nil.
local Json = {}

local function fail(pos, what)
    error(string.format("json: %s at character %d", what, pos), 0)
end

local function skip(text, pos)
    return (string.find(text, "[^ \t\r\n]", pos)) or (#text + 1)
end

local decodeValue

local ESCAPES = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }

local function decodeString(text, pos)
    local out, i = {}, pos + 1
    while true do
        local c = string.sub(text, i, i)
        if c == "" then
            fail(i, "unterminated string")
        elseif c == '"' then
            return table.concat(out), i + 1
        elseif c == "\\" then
            local e = string.sub(text, i + 1, i + 1)
            if e == "u" then
                local code = tonumber(string.sub(text, i + 2, i + 5), 16)
                if not code then
                    fail(i, "bad \\u escape")
                end
                -- The token files are ASCII; keep anything else as a placeholder.
                out[#out + 1] = code < 128 and string.char(code) or "?"
                i = i + 6
            else
                local ch = ESCAPES[e]
                if not ch then
                    fail(i, "bad escape")
                end
                out[#out + 1] = ch
                i = i + 2
            end
        else
            out[#out + 1] = c
            i = i + 1
        end
    end
end

local function decodeObject(text, pos)
    local out = {}
    pos = skip(text, pos + 1)
    if string.sub(text, pos, pos) == "}" then
        return out, pos + 1
    end
    while true do
        if string.sub(text, pos, pos) ~= '"' then
            fail(pos, "expected a key")
        end
        local key
        key, pos = decodeString(text, pos)
        pos = skip(text, pos)
        if string.sub(text, pos, pos) ~= ":" then
            fail(pos, "expected ':'")
        end
        out[key], pos = decodeValue(text, skip(text, pos + 1))
        pos = skip(text, pos)
        local c = string.sub(text, pos, pos)
        if c == "}" then
            return out, pos + 1
        elseif c ~= "," then
            fail(pos, "expected ',' or '}'")
        end
        pos = skip(text, pos + 1)
    end
end

local function decodeArray(text, pos)
    local out = {}
    pos = skip(text, pos + 1)
    if string.sub(text, pos, pos) == "]" then
        return out, pos + 1
    end
    while true do
        out[#out + 1], pos = decodeValue(text, pos)
        pos = skip(text, pos)
        local c = string.sub(text, pos, pos)
        if c == "]" then
            return out, pos + 1
        elseif c ~= "," then
            fail(pos, "expected ',' or ']'")
        end
        pos = skip(text, pos + 1)
    end
end

decodeValue = function(text, pos)
    pos = skip(text, pos)
    local c = string.sub(text, pos, pos)
    if c == "{" then
        return decodeObject(text, pos)
    elseif c == "[" then
        return decodeArray(text, pos)
    elseif c == '"' then
        return decodeString(text, pos)
    end
    for word, value in pairs({ ["true"] = true, ["false"] = false }) do
        if string.sub(text, pos, pos + #word - 1) == word then
            return value, pos + #word
        end
    end
    if string.sub(text, pos, pos + 3) == "null" then
        return nil, pos + 4
    end
    local number = string.match(text, "^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
    if number and number ~= "" and number ~= "-" then
        return tonumber(number), pos + #number
    end
    fail(pos, "unexpected character")
end

--- Decodes a JSON text.
function Json.decode(text)
    local value, pos = decodeValue(text, 1)
    if skip(text, pos) <= #text then
        fail(pos, "trailing characters")
    end
    return value
end

--- Reads and decodes a JSON file.
function Json.read(path)
    local file = assert(io.open(path, "r"), "json: cannot open " .. path)
    local text = file:read("*a")
    file:close()
    return Json.decode(text)
end

return Json
