-- The part model (since contract 0.9, ADR-0071; docs/plan/frames-and-windows.md section 2).
--
-- Every component declares its parts once, next to its Base recipe (Styles/Base/<Name>.lua calls
-- ns.Parts.Declare). VCL.Parts(scope) gives a read-only copy: kind, label, the states a part can
-- be themed in, the field kinds it accepts, and the edge it sits on.
--
-- The key grammar is frozen here and public (contract 0.9); keys are public names under ADR-0034:
--   part key      lower camel case, ^[a-z][a-zA-Z0-9]*$               root, hoverFace, healthBg
--   element key   two or more dotted part-key segments, owner first   vaultui.hud.targetCast
--   scope         a component name, optionally narrowed to one value of its variant axis
--                 (Button, Button[ghost]), or an element key
--   path          <scope>/<part>, exactly one "/"                     Button[ghost]/label
-- A bad key in a declaration is refused (left out) and reported once; the rest is kept. Nothing
-- here guesses a kind from a key's name. Element registration and the theme step that reads
-- paths arrive in a later phase (F4); this file gives them the grammar.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Parts = {}

Parts.KINDS = { box = true, text = true, icon = true, bar = true, slot = true, line = true }
Parts.EDGES = { top = true, right = true, bottom = true, left = true }

-- The field kinds (section 5.5). The catalogue with validation and limits is VCL.ThemeFields in a
-- later phase; contract 0.9 fixes the names.
Parts.FIELD_KINDS = {
    corners = true,
    ends = true,
    frame = true,
    fill = true,
    texture = true,
    shadow = true,
    glow = true,
    space = true,
    size = true,
    fontSize = true,
    font = true,
    color = true,
}

-- The field kinds a part of each kind accepts when its declaration lists none (section 2.2).
Parts.DEFAULT_FIELDS = {
    box = { "corners", "ends", "frame", "fill", "texture", "shadow", "glow", "space", "size" },
    text = { "font", "fontSize", "color", "space" },
    icon = { "size", "color", "corners" },
    bar = { "corners", "ends", "frame", "fill", "texture" },
    slot = {},
    line = { "color", "size" },
}

-- component name -> { [key] = decl }
local declared = {}
-- Each report once per message, so a declaration loaded twice does not repeat it.
local reported = {}

local function report(message)
    if reported[message] then
        return
    end
    reported[message] = true
    ns.Report("VaultComponentsLib: " .. message)
end

--- True when `key` is a part key: lower camel case, a lower-case letter then letters and digits.
function Parts.IsPartKey(key)
    return type(key) == "string" and string.find(key, "^[a-z][a-zA-Z0-9]*$") ~= nil
end

--- True when `key` is an element key: two or more dotted part-key segments (vaultui.window).
function Parts.IsElementKey(key)
    if type(key) ~= "string" or string.sub(key, -1) == "." then
        return false
    end
    local count = 0
    for segment in string.gmatch(key .. ".", "([^.]*)%.") do
        if not Parts.IsPartKey(segment) then
            return false
        end
        count = count + 1
    end
    return count >= 2
end

--- True when `name` is a component name: an upper-case letter, then letters and digits.
function Parts.IsComponentName(name)
    return type(name) == "string" and string.find(name, "^[A-Z][a-zA-Z0-9]*$") ~= nil
end

--- Splits a theme scope. Returns ("component", name, variant or nil) for Button and Button[ghost],
--- ("element", key) for an element key, or nil when the scope breaks the grammar.
function Parts.ParseScope(scope)
    if type(scope) ~= "string" then
        return nil
    end
    local name, variant = string.match(scope, "^([A-Z][a-zA-Z0-9]*)%[([a-zA-Z0-9][a-zA-Z0-9%-]*)%]$")
    if name then
        return "component", name, variant
    end
    if Parts.IsComponentName(scope) then
        return "component", scope, nil
    end
    if Parts.IsElementKey(scope) then
        return "element", scope
    end
    return nil
end

--- Splits a theme path `<scope>/<part>` (exactly one "/"). Returns scope, part, or nil and a reason.
function Parts.ParsePath(path)
    if type(path) ~= "string" then
        return nil, "a path must be a string"
    end
    local scope, part = string.match(path, "^([^/]+)/([^/]+)$")
    if not scope then
        return nil, 'a path is "<scope>/<part>" with exactly one "/"'
    end
    if not Parts.ParseScope(scope) then
        return nil, 'bad scope "' .. scope .. '"'
    end
    if not Parts.IsPartKey(part) then
        return nil, 'bad part key "' .. part .. '"'
    end
    return scope, part
end

local function copyList(list)
    local out = {}
    for i, v in ipairs(list) do
        out[i] = v
    end
    return out
end

-- States in Style.STATE_ORDER order (weakest first), unknown names refused.
local function cleanStates(component, key, states)
    local wanted = {}
    if states ~= nil and type(states) ~= "table" then
        report(component .. "/" .. key .. ": states must be a list")
        return {}
    end
    for _, state in ipairs(states or {}) do
        if ns.Style.STATE_BIT[state] then
            wanted[state] = true
        else
            report(component .. "/" .. key .. ': unknown state "' .. tostring(state) .. '" left out')
        end
    end
    local out = {}
    for _, state in ipairs(ns.Style.STATE_ORDER) do
        if wanted[state] then
            out[#out + 1] = state
        end
    end
    return out
end

local function cleanFields(component, key, kind, fields)
    if fields == nil then
        return copyList(Parts.DEFAULT_FIELDS[kind])
    end
    local out, seen = {}, {}
    for _, field in ipairs(type(fields) == "table" and fields or {}) do
        if Parts.FIELD_KINDS[field] then
            if not seen[field] then
                seen[field] = true
                out[#out + 1] = field
            end
        else
            report(component .. "/" .. key .. ': unknown field kind "' .. tostring(field) .. '" left out')
        end
    end
    return out
end

-- One checked declaration, or nil (reported) when it cannot be kept.
local function cleanPart(component, key, spec)
    if not Parts.IsPartKey(key) then
        report(
            component .. ': part key "' .. tostring(key) .. '" is not lower camel case (^[a-z][a-zA-Z0-9]*$); refused'
        )
        return nil
    end
    if type(spec) ~= "table" then
        report(component .. "/" .. key .. ": a part declaration must be a table; refused")
        return nil
    end
    if not Parts.KINDS[spec.kind] then
        report(component .. "/" .. key .. ': unknown kind "' .. tostring(spec.kind) .. '"; refused')
        return nil
    end
    local decl = {
        kind = spec.kind,
        label = type(spec.label) == "string" and spec.label or key,
        states = cleanStates(component, key, spec.states),
        fields = cleanFields(component, key, spec.kind, spec.fields),
    }
    if spec.edge ~= nil then
        if Parts.EDGES[spec.edge] then
            decl.edge = spec.edge
        else
            report(component .. "/" .. key .. ': unknown edge "' .. tostring(spec.edge) .. '" left out')
        end
    end
    if spec.kind == "slot" then
        if Parts.IsComponentName(spec.component) then
            decl.component = spec.component
        else
            report(component .. "/" .. key .. ": a slot names its child component; refused")
            return nil
        end
    end
    return decl
end

--- Declares a component's parts (internal: the library's own components, from their Base recipe
--- files). Replaces an earlier declaration of the same component. Bad parts are left out and
--- reported once; returns the number of parts kept.
function Parts.Declare(component, parts)
    if not Parts.IsComponentName(component) then
        report('component name "' .. tostring(component) .. '" is not a component name; its parts are refused')
        return 0
    end
    if type(parts) ~= "table" then
        report(component .. ": parts must be a table of key = declaration")
        return 0
    end
    local out, count = {}, 0
    for key, spec in pairs(parts) do
        local decl = cleanPart(component, key, spec)
        if decl then
            out[key] = decl
            count = count + 1
        end
    end
    declared[component] = out
    return count
end

local function copyDecl(decl)
    local out = { kind = decl.kind, label = decl.label, edge = decl.edge, component = decl.component }
    out.states = copyList(decl.states)
    out.fields = copyList(decl.fields)
    return out
end

-- True when `value` is one of the component's Base recipe's `variant` axis values.
local function isVariant(name, value)
    local recipe = ns.Style and ns.Style.Recipe("Base", name)
    local axis = recipe and recipe.variants and recipe.variants.variant
    return type(axis) == "table" and axis[value] ~= nil
end

--- The declared parts of a component scope (Button, Button[ghost]) as a new copy, or nil. A
--- narrowed scope must name a value of the component's `variant` axis (Button[bogus] is nil).
function Parts.Get(scope)
    local kind, name, variant = Parts.ParseScope(scope)
    if kind ~= "component" then
        return nil
    end
    local parts = declared[name]
    if not parts then
        return nil
    end
    if variant and not isVariant(name, variant) then
        return nil
    end
    local out = {}
    for key, decl in pairs(parts) do
        out[key] = copyDecl(decl)
    end
    return out
end

--- Component names that have declarations, sorted (for specs and a later editor).
function Parts.Components()
    local names = {}
    for name in pairs(declared) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

VCL.Parts = Parts.Get
ns.Parts = Parts
