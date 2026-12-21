-- Resolver snapshots (phase F0, ADR-0071): proves that contract 0.9's merge changes (field-by-field
-- `frame`, keyed `layers`, the new nested fields) leave every existing look exactly as it was.
--
-- It resolves every Base component, in every variant combination, in a fixed list of state sets,
-- with and without host shape props, under Base and under the VaultUI style, in both modes, and
-- walks every live widget of the VaultUI window (every page, developer pages included) in both
-- modes. Each group is serialised with sorted keys and reduced to two 32-bit sums, so the fixture
-- stays small. The fixture was first written from contract 0.8's resolver, before F0 changed it;
-- it was written again on 2026-12-21 at 12-digit precision, after the 0.9 resolver had matched
-- the 0.8 sums exactly.
-- The window keys were written again when the settings pages changed (ADR-0088 to ADR-0090).
--
-- Used by tests/VaultComponentsLib/snapshot_spec.lua and tests/VaultUI/window_snapshot_spec.lua.
-- To write the fixture again (only when a look is meant to change):
--   luajit tests/lib/resolve_snapshot.lua --write
local Snapshot = {}

Snapshot.FIXTURE = "tests/lib/resolve_snapshot_fixture.lua"

-- Token scales added by contract 0.9 (empty in F0). Left out of the token sums, so the sums prove
-- that nothing else in the tokens moved.
Snapshot.NEW_TOKEN_SCALES = { shape = true, cut = true, depth = true }

local function sortKey(v)
    return type(v) .. ":" .. tostring(v)
end

-- A deterministic text form of any value: tables with sorted keys, numbers to 12 significant
-- digits. Full precision (%.17g) made the sums depend on the platform's math library: computed
-- colors differ in the last bits between macOS and Linux, so CI disagreed with a fixture written on
-- a Mac. Twelve digits still catch any real change.
local function serialise(value, out, seen)
    local kind = type(value)
    if kind == "table" then
        if seen[value] then
            out[#out + 1] = "<cycle>"
            return
        end
        seen[value] = true
        local keys = {}
        for k in pairs(value) do
            keys[#keys + 1] = k
        end
        table.sort(keys, function(a, b)
            return sortKey(a) < sortKey(b)
        end)
        out[#out + 1] = "{"
        for _, k in ipairs(keys) do
            out[#out + 1] = sortKey(k)
            out[#out + 1] = "="
            serialise(value[k], out, seen)
            out[#out + 1] = ";"
        end
        out[#out + 1] = "}"
        seen[value] = nil
    elseif kind == "number" then
        out[#out + 1] = string.format("%.12g", value)
    elseif kind == "string" then
        out[#out + 1] = string.format("%q", value)
    elseif kind == "function" or kind == "userdata" then
        out[#out + 1] = "<" .. kind .. ">"
    else
        out[#out + 1] = tostring(value)
    end
end

function Snapshot.Serialise(value)
    local out = {}
    serialise(value, out, {})
    return table.concat(out)
end

-- Two running sums over the bytes, kept below 2^32 with plain arithmetic (no bit library).
local Digest = {}
Digest.__index = Digest

local function newDigest()
    return setmetatable({ a = 7, b = 11, n = 0 }, Digest)
end

function Digest:add(text)
    local a, b = self.a, self.b
    for i = 1, #text do
        local c = string.byte(text, i)
        a = (a * 31 + c) % 4294967296
        b = (b * 131 + c + i) % 4294967296
    end
    self.a, self.b = a, b
    self.n = self.n + 1
end

function Digest:value()
    return string.format("%08x%08x/%d", self.a, self.b, self.n)
end

-- State sets every component is resolved in: none, each single state, a few pairs, and every
-- combination the recipe names (state keys and compound variants' state conditions).
local PAIRS = {
    { "hover", "pressed" },
    { "checked", "hover" },
    { "selected", "hover" },
    { "selected", "pressed" },
    { "focused", "invalid" },
    { "disabled", "hover" },
    { "checked", "disabled" },
    { "open", "focused" },
}

local function stateSets(ns, recipe)
    local Style = ns.Style
    local sets, seen = {}, {}
    local function add(list)
        table.sort(list)
        local key = table.concat(list, "+")
        if seen[key] then
            return
        end
        seen[key] = true
        local set = {}
        for _, s in ipairs(list) do
            set[s] = true
        end
        sets[#sets + 1] = { key = key, states = set }
    end
    add({})
    for _, s in ipairs(Style.STATE_ORDER) do
        add({ s })
    end
    for _, pair in ipairs(PAIRS) do
        add({ pair[1], pair[2] })
    end
    for key in pairs(recipe.states) do
        local list = {}
        for s in string.gmatch(key, "[^+]+") do
            list[#list + 1] = s
        end
        add(list)
    end
    for _, entry in ipairs(recipe.compoundVariants) do
        local list = {}
        for k in pairs(entry.when or {}) do
            if Style.STATE_BIT[k] then
                list[#list + 1] = k
            end
        end
        if #list > 0 then
            add(list)
        end
    end
    table.sort(sets, function(a, b)
        return a.key < b.key
    end)
    return sets
end

-- Every combination of the recipe's variant values, each axis also left unset (its default).
local function variantCombos(recipe)
    local combos = { {} }
    for _, axis in ipairs(recipe.variantOrder) do
        local values = {}
        for v in pairs(recipe.variants[axis] or {}) do
            values[#values + 1] = v
        end
        table.sort(values, function(a, b)
            return sortKey(a) < sortKey(b)
        end)
        local nextCombos = {}
        for _, combo in ipairs(combos) do
            nextCombos[#nextCombos + 1] = combo
            for _, v in ipairs(values) do
                local c = {}
                for k, x in pairs(combo) do
                    c[k] = x
                end
                c[axis] = v
                nextCombos[#nextCombos + 1] = c
            end
        end
        combos = nextCombos
    end
    return combos
end

-- Host props tried on each component's default variants (resolution steps 6 and 9). A partial
-- `frame` table is left out on purpose: it is the one input whose result changes in contract 0.9
-- (it now keeps the recipe's other frame fields), and style_spec.lua tests that change itself.
local HOST_PROPS = {
    { radius = "sm" },
    { border = 3 },
    { border = { width = "thick", color = "$ring" } },
    { shadow = "floating" },
    { shadow = { offsetY = 4 } },
    { parts = { root = { frame = { width = "thick", color = "$ring" } } } },
    { parts = { root = { layers = { { texture = "gloss" } } } } },
    { parts = { root = { layers = false } } },
    { parts = { root = { bg = "$muted", frame = false } } },
}

local function componentNames(ns)
    local names = {}
    for name in pairs(ns.BaseRecipes) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

-- { ["<style>|<Component>"] = digest } over parts only (the mode does not change parts).
local function componentDigests(ns, styleName, label, out)
    local Style = ns.Style
    for _, component in ipairs(componentNames(ns)) do
        local recipe = Style.Recipe(styleName, component)
        if recipe then
            local digest = newDigest()
            local sets = stateSets(ns, recipe)
            local propsList = variantCombos(recipe)
            for _, extra in ipairs(HOST_PROPS) do
                propsList[#propsList + 1] = extra
            end
            for _, props in ipairs(propsList) do
                for _, set in ipairs(sets) do
                    local resolved = Style.Resolve(styleName, component, props, set.states)
                    digest:add(Snapshot.Serialise(props) .. "|" .. set.key .. "|")
                    digest:add(Snapshot.Serialise(resolved and resolved.parts or false))
                end
            end
            out[label .. "|" .. component] = digest:value()
        end
    end
end

local function tokenDigest(ns, styleName)
    local tokens = ns.Style.Tokens(styleName)
    local kept = {}
    for k, v in pairs(tokens) do
        if not Snapshot.NEW_TOKEN_SCALES[k] then
            kept[k] = v
        end
    end
    local digest = newDigest()
    digest:add(Snapshot.Serialise(kept))
    return digest:value()
end

--- Digests of the library alone and with the VaultUI style. `Harness` is tests/lib/harness.lua.
function Snapshot.Library(Harness)
    local out = {}
    local session = Harness.new()
    session:boot({ "VaultComponentsLib" })
    local ns = session.ns.VaultComponentsLib
    for _, mode in ipairs({ "dark", "light" }) do
        ns.Style.SetMode(mode)
        out["tokens|Base|" .. mode] = tokenDigest(ns, "Base")
    end
    ns.Style.SetMode("dark")
    componentDigests(ns, "Base", "Base", out)

    session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    ns = session.ns.VaultComponentsLib
    local styleName = ns.Style.GetGlobal()
    assert(styleName, "resolve_snapshot: the VaultUI style is not the global style")
    for _, mode in ipairs({ "dark", "light" }) do
        ns.Style.SetMode(mode)
        out["tokens|VaultUI|" .. mode] = tokenDigest(ns, styleName)
    end
    ns.Style.SetMode("dark")
    componentDigests(ns, styleName, "VaultUI", out)
    return out
end

-- One live widget's resolved parts in no state and in each single state.
local function widgetText(ns, frame)
    local state = frame.vcl
    local Style = ns.Style
    local styleName = Style.Active(state.props.host)
    local out = { state.component, Snapshot.Serialise(state.props.parts or false) }
    local resolved = Style.Resolve(styleName, state.component, state.props, nil)
    out[#out + 1] = Snapshot.Serialise(resolved and resolved.parts or false)
    for _, s in ipairs(Style.STATE_ORDER) do
        resolved = Style.Resolve(styleName, state.component, state.props, { [s] = true })
        out[#out + 1] = s .. Snapshot.Serialise(resolved and resolved.parts or false)
    end
    return table.concat(out, "|")
end

--- Digests of every live widget in the VaultUI window, every page open once, in both modes.
function Snapshot.Window(Harness)
    local out = {}
    local session = Harness.new({ saved = { VaultUIDB = { schema = 1, global = { developerMode = true } } } })
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    local lib = session.ns.VaultComponentsLib
    for _, mode in ipairs({ "dark", "light" }) do
        lib.Style.SetMode(mode)
        for _, page in ipairs(ns.Window.Pages()) do
            ns.Window.Open(page.id)
            session:flush()
        end
        ns.Window.Refresh()
        session:flush()
        local digest = newDigest()
        local count = 0
        for _, frame in ipairs(session.world.frames) do
            local state = rawget(frame, "vcl")
            if type(state) == "table" and state.component and state.props then
                count = count + 1
                digest:add(widgetText(lib, frame))
            end
        end
        out["window|" .. mode] = digest:value()
        out["window|" .. mode .. "|widgets"] = tostring(count)
    end
    return out
end

function Snapshot.All(Harness)
    local out = Snapshot.Library(Harness)
    for k, v in pairs(Snapshot.Window(Harness)) do
        out[k] = v
    end
    return out
end

function Snapshot.ReadFixture()
    local chunk = assert(loadfile(Snapshot.FIXTURE))
    return chunk()
end

function Snapshot.WriteFixture(values)
    local keys = {}
    for k in pairs(values) do
        keys[#keys + 1] = k
    end
    table.sort(keys)
    local file = assert(io.open(Snapshot.FIXTURE, "w"))
    file:write("-- Generated by `luajit tests/lib/resolve_snapshot.lua --write`. Do not edit by hand.\n")
    file:write("-- Each value is two sums and a count. See tests/lib/resolve_snapshot.lua for when to write it.\n")
    file:write("return {\n")
    for _, k in ipairs(keys) do
        file:write(string.format("    [%q] = %q,\n", k, values[k]))
    end
    file:write("}\n")
    file:close()
end

-- Run as a script: print the digests, or write the fixture with --write.
if arg and arg[0] and string.match(arg[0], "resolve_snapshot%.lua$") then
    local Harness = dofile("tests/lib/harness.lua")
    local values = Snapshot.All(Harness)
    if arg[1] == "--write" then
        Snapshot.WriteFixture(values)
        print("wrote " .. Snapshot.FIXTURE)
    else
        local keys = {}
        for k in pairs(values) do
            keys[#keys + 1] = k
        end
        table.sort(keys)
        for _, k in ipairs(keys) do
            print(k, values[k])
        end
    end
end

return Snapshot
