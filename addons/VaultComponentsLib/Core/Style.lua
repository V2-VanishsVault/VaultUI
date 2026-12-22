-- Styles and the recipe resolver (ADR-0013).
--
-- A style is tokens plus one recipe per component. A recipe uses cva's names:
--   base, variants, defaultVariants, compoundVariants, states (plus variantOrder and surface)
-- and every section maps part names ("root", "label", ...) to that part's fields.
--
-- Resolution order, earliest first (a later step wins a conflict):
--   1-3. base of every style in the inheritance chain, Base first
--   4.   variants, one axis at a time, in variantOrder (alphabetical when not given)
--   5.   compound variants that mention only props
--   6.   the host's shape props (radius, border, shadow) on the surface part, unless locked
--   7.   single states, in STATE_ORDER (weakest first, so "disabled" wins)
--   8.   state combinations ("checked+hover") and compound variants that mention states,
--        fewer conditions first
--   9.   the instance's `parts` overrides, unless locked
-- Shorthands are normalised before merging (border = 2 becomes { width = 2 }), so every merge
-- is field by field and no step replaces a whole table by accident. The exceptions: a preset name
-- replaces the whole table, shadow = "floating" since contract 0.8 and shape = "card" since 0.9.
--
-- Contract 0.9 (ADR-0071) adds `shape`, `glow` and a table `texture` to the fields that merge field
-- by field, and changes two merges (each "changed in contract 0.9"): `frame` merges field by field
-- (it replaced the whole table), and a `layers` list whose entries all have a `key`, over an
-- earlier list whose entries all have one, merges by key; `layers = { replace = true, ... }`
-- restores replacement. Every Base look resolves exactly as before
-- (tests/VaultComponentsLib/snapshot_spec.lua).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style = {}

Style.STATE_ORDER = {
    "highlighted",
    "hover",
    "focused",
    "pressed",
    "open",
    "selected",
    "checked",
    "readonly",
    "invalid",
    "disabled",
}
Style.STATE_BIT = {}
for i, name in ipairs(Style.STATE_ORDER) do
    Style.STATE_BIT[name] = 2 ^ (i - 1)
end

-- Fields whose values are tables merged field by field, and their shorthand key: a string or
-- number becomes { [shorthand] = value }. `true` means no shorthand: a value that is not a table
-- replaces, and a table merges field by field. Since contract 0.9: shape, glow and texture (a
-- Separator halo's `texture = "edge-glow"` stays a string), and frame (changed in contract 0.9:
-- it replaced the whole table before).
local NESTED = {
    border = "width",
    ring = "width",
    shadow = "preset",
    padding = "all",
    frame = true,
    shape = "preset",
    glow = true,
    texture = true,
}
-- The host's shape props (step 6); `shape` since contract 0.9.
local SHAPE_PROPS = { "radius", "border", "shadow", "shape" }

local styles = {}
local globalStyle = nil
local fallbackByHost = {}
local mode = "dark"
local generation = 0

local tokenCache = {}
local recipeCache = {}
local compiledCache = {}
-- style name -> the VCL.Theme result built from its `theme` options for the current palette.
local themeCache = {}

local function normalise(field, value)
    local shorthand = NESTED[field]
    if shorthand and shorthand ~= true and value ~= false and type(value) ~= "table" then
        -- Only a string names a shape preset; mergeFields drops any other non-table shape first.
        return { [shorthand] = value }
    end
    return value
end

-- Sub-tables of a nested field that merge too (since contract 0.9), so a later step that changes
-- one corner, one end or one glow keeps the rest. `true` merges that sub-table field by field;
-- a table goes one level further; "corners" merges by corner, a single earlier value standing for
-- all four. Any other sub-table (a frame's `width = { units = 2 }`, a color) replaces whole.
local DEEP = {
    shape = { corners = "corners", ends = { left = true, right = true, top = true, bottom = true } },
    glow = { inner = true, outer = true },
}
local CORNERS = { "tl", "tr", "br", "bl" }

local function copy(t)
    local out = {}
    for k, v in pairs(t) do
        out[k] = v
    end
    return out
end

-- Merges `later` into a copy of `earlier` along a DEEP map (nil: one level, sub-tables replace).
local function mergeNested(earlier, later, spec)
    local out = copy(earlier)
    for k, v in pairs(later) do
        local sub = spec and spec[k]
        if sub and type(v) == "table" then
            local base = out[k]
            if sub == "corners" and base ~= nil and base ~= false and type(base) ~= "table" then
                local all = {}
                for _, corner in ipairs(CORNERS) do
                    all[corner] = base
                end
                base = all
            end
            out[k] =
                mergeNested(type(base) == "table" and base or {}, v, sub ~= true and sub ~= "corners" and sub or nil)
        else
            out[k] = v
        end
    end
    return out
end

-- Fields whose shorthand names a whole preset: a shorthand replaces the table rather than merging
-- into it, so `shadow = "floating"` drops a recipe's explicit offsets, blur and color (which
-- Paint.ShadowGeometry would otherwise prefer over the preset's). A table still merges.
local REPLACING_SHORTHAND = { shadow = true, shape = true }

-- Merged keyed-layer entries, cached by (earlier entry, later entry) so the same inputs give the
-- same table and the painter's skip-unchanged check (by identity) still holds.
local mergedEntries = setmetatable({}, { __mode = "k" })

local function mergeEntry(earlier, later)
    local byLater = mergedEntries[earlier]
    if not byLater then
        byLater = setmetatable({}, { __mode = "k" })
        mergedEntries[earlier] = byLater
    end
    local merged = byLater[later]
    if not merged then
        merged = copy(earlier)
        for k, v in pairs(later) do
            merged[k] = v
        end
        byLater[later] = merged
    end
    return merged
end

-- True when `list` has at least one entry and every entry is a table with a string `key`.
local function keyedList(list)
    if type(list) ~= "table" or list[1] == nil then
        return false
    end
    for _, entry in ipairs(list) do
        if type(entry) ~= "table" or type(entry.key) ~= "string" then
            return false
        end
    end
    return true
end

-- A later step's `layers` over an earlier one (changed in contract 0.9). Both keyed: an entry
-- with a known key merges into that entry field by field, in its place; a new key goes at the
-- end, in the later list's order. Otherwise, or with `replace = true`, the later list replaces
-- the earlier one, as in contract 0.8 (`replace = false` is the same as no flag). A list with
-- `replace = true` is kept as given, flag and all, and a keyed list merged into such a list keeps
-- the flag, so it still replaces at the next step after a style chain's recipes are merged (the
-- painter reads only the array part).
local function mergeLayers(earlier, later)
    if not later.replace and keyedList(earlier) and keyedList(later) then
        local out, index = {}, {}
        if earlier.replace then
            out.replace = earlier.replace
        end
        for i, entry in ipairs(earlier) do
            out[i] = entry
            index[entry.key] = i
        end
        for _, entry in ipairs(later) do
            local at = index[entry.key]
            if at then
                out[at] = mergeEntry(out[at], entry)
            else
                out[#out + 1] = entry
                index[entry.key] = #out
            end
        end
        return out
    end
    return later
end

-- Merges one part's fields from `source` into a copy of `target`. `false` removes a field.
local function mergeFields(target, source)
    local out = target and copy(target) or {}
    for field, value in pairs(source) do
        -- Since contract 0.9 a shape is a preset name, a table or false; any other value (a
        -- number, true) is ignored and the earlier shape kept.
        local ignored = field == "shape" and value ~= false and type(value) ~= "string" and type(value) ~= "table"
        local replaces = REPLACING_SHORTHAND[field] and type(value) == "string"
        -- A shape that names a preset starts from that preset (since contract 0.9): it replaces
        -- the whole earlier shape, also after a recipe's `shape = "card"` became { preset = ... }.
        if field == "shape" and type(value) == "table" and value.preset ~= nil then
            replaces = true
        end
        value = normalise(field, value)
        if ignored then
            value = out[field]
        end
        if ignored or replaces then
            out[field] = value
        elseif field == "layers" and type(value) == "table" then
            out[field] = mergeLayers(out[field], value)
        elseif type(value) == "table" and DEEP[field] then
            local base = type(out[field]) == "table" and out[field] or {}
            out[field] = mergeNested(base, value, DEEP[field])
        elseif type(value) == "table" and NESTED[field] then
            local base = type(out[field]) == "table" and out[field] or {}
            out[field] = mergeFields(base, value)
        else
            out[field] = value
        end
    end
    return out
end

-- Merges a { part = fields } table into a copy of `target`. A part set to `false` is removed.
local function mergeParts(target, source)
    if not source then
        return target
    end
    local out = copy(target)
    for part, fields in pairs(source) do
        if fields == false then
            out[part] = false
        elseif type(fields) == "table" then
            out[part] = mergeFields(out[part] or nil, fields)
        end
    end
    return out
end

-- The part tables of a compound variant entry: every key except `when`.
local function entryParts(entry)
    local parts = {}
    for key, value in pairs(entry) do
        if key ~= "when" then
            parts[key] = value
        end
    end
    return parts
end

local function deepMerge(target, source)
    local out = copy(target)
    for k, v in pairs(source) do
        if type(v) == "table" and type(out[k]) == "table" then
            out[k] = deepMerge(out[k], v)
        else
            out[k] = v
        end
    end
    return out
end

local function invalidate()
    generation = generation + 1
    tokenCache, recipeCache, compiledCache, themeCache = {}, {}, {}, {}
    if ns.Widget then
        ns.Widget.ScheduleRestyleAll()
    end
end

--- Drops every cached token set and recipe and repaints every widget on the next frame. Called
--- when anything a style depends on changes outside the style itself (a custom color family).
Style.Invalidate = invalidate

-- Copies theme options, so a caller changing its table later cannot change the style.
local function copyOptions(options)
    local out = {}
    for slot, family in pairs(options) do
        out[slot] = family
    end
    return out
end

--- Registers or replaces a style. `def` fields: label, inherits (a style name, default "Base"),
--- theme (VCL.Theme options: its colors are rebuilt whenever the palette changes), tokens,
--- modes ({ light = { color = ... } }), components ({ Button = recipe }), lock.
function Style.Register(name, def)
    if type(name) ~= "string" or name == "" then
        error("VCL.RegisterStyle: name must be a non-empty string", 2)
    end
    if type(def) ~= "table" then
        error("VCL.RegisterStyle: def must be a table", 2)
    end
    local theme = def.theme
    if theme ~= nil then
        if type(theme) ~= "table" then
            error("VCL.RegisterStyle: theme must be a table of slot = family", 2)
        end
        theme = copyOptions(theme)
        -- Build it once now, so a bad slot or family fails here and not while painting.
        local ok, err = pcall(VCL.Theme, theme)
        if not ok then
            local reason = string.match(tostring(err), "VCL%.Theme: (.*)$") or tostring(err)
            error("VCL.RegisterStyle: " .. reason, 2)
        end
    end
    local inherits = def.inherits
    if inherits == nil then
        inherits = name ~= "Base" and "Base" or false
    end
    styles[name] = {
        name = name,
        label = def.label or name,
        inherits = inherits,
        theme = theme,
        tokens = def.tokens or {},
        modes = def.modes or {},
        components = def.components or {},
        lock = def.lock or {},
    }
    invalidate()
end

--- True when a style with this name is registered.
function Style.Has(name)
    return styles[name] ~= nil
end

--- Sets the global style every widget uses (VaultUI calls this). nil clears it.
function Style.SetGlobal(name)
    if name ~= nil and not styles[name] then
        error('VCL.SetGlobalStyle: no style named "' .. tostring(name) .. '"', 2)
    end
    globalStyle = name
    invalidate()
end

function Style.GetGlobal()
    return globalStyle
end

--- Sets the style a host AddOn's widgets use when no global style is set.
function Style.SetFallback(host, name)
    if not styles[name] then
        error('VCL.SetFallbackStyle: no style named "' .. tostring(name) .. '"', 2)
    end
    fallbackByHost[host] = name
    invalidate()
end

--- Sets the color mode ("dark" or "light") for every style.
function Style.SetMode(newMode)
    mode = newMode or "dark"
    invalidate()
end

function Style.GetMode()
    return mode
end

function Style.Generation()
    return generation
end

--- The style name a widget of `host` uses: the global style, else the host's fallback, else Base.
function Style.Active(host)
    return globalStyle or (host and fallbackByHost[host]) or "Base"
end

--- The inheritance chain of a style, outermost (Base) first.
function Style.Chain(name)
    local chain, seen = {}, {}
    local current = name
    while current do
        if seen[current] then
            error('VaultComponentsLib: style "' .. name .. '" inherits from itself', 0)
        end
        seen[current] = true
        local def = styles[current]
        if not def then
            break
        end
        table.insert(chain, 1, def)
        current = def.inherits or nil
    end
    return chain
end

local defaultTokens

-- The colors a style's `theme` options give for the current palette. Rebuilt after every
-- invalidation, so a re-registered custom family gets the contrast rules on its new colors.
local function themeColors(def, forMode)
    local theme = themeCache[def.name]
    if not theme then
        theme = VCL.Theme(def.theme)
        themeCache[def.name] = theme
    end
    return theme[forMode] or theme.dark
end

--- Tokens for a style and mode: the library defaults, then each style in the chain (its theme's
--- colors, then its tokens), then the mode's color overrides of each style in the chain.
function Style.Tokens(name, forMode)
    forMode = forMode or mode
    local key = name .. "|" .. forMode
    local cached = tokenCache[key]
    if cached then
        return cached
    end
    defaultTokens = defaultTokens or ns.Tokens.Defaults()
    -- A new table per rebuild, so the painter sees that colors may have changed (a custom family
    -- can change palette colors without changing any style).
    local tokens = copy(defaultTokens)
    if forMode ~= "dark" and ns.Tokens.modes[forMode] then
        tokens = deepMerge(tokens, { color = ns.Tokens.modes[forMode] })
    end
    local chain = Style.Chain(name)
    for i = 1, #chain do
        if chain[i].theme then
            tokens = deepMerge(tokens, { color = themeColors(chain[i], forMode) })
        end
        tokens = deepMerge(tokens, chain[i].tokens)
    end
    for i = 1, #chain do
        local overlay = chain[i].modes[forMode]
        if overlay then
            tokens = deepMerge(tokens, overlay)
        end
    end
    tokenCache[key] = tokens
    return tokens
end

--- The lock policy of a style: each field's last value along the chain.
function Style.Lock(name)
    local lock = {}
    local chain = Style.Chain(name)
    for i = 1, #chain do
        for field, value in pairs(chain[i].lock) do
            lock[field] = value
        end
    end
    return lock
end

--- One component's recipe merged along a style's chain, or nil when no style defines it.
function Style.Recipe(name, component)
    local key = name .. "|" .. component
    local cached = recipeCache[key]
    if cached ~= nil then
        return cached or nil
    end
    local recipe
    local chain = Style.Chain(name)
    for i = 1, #chain do
        local r = chain[i].components[component]
        if r then
            recipe = recipe or { base = {}, variants = {}, defaultVariants = {}, compoundVariants = {}, states = {} }
            recipe.base = mergeParts(recipe.base, r.base)
            for axis, values in pairs(r.variants or {}) do
                recipe.variants[axis] = recipe.variants[axis] or {}
                for value, parts in pairs(values) do
                    recipe.variants[axis][value] = mergeParts(recipe.variants[axis][value] or {}, parts)
                end
            end
            for axis, value in pairs(r.defaultVariants or {}) do
                recipe.defaultVariants[axis] = value
            end
            for _, entry in ipairs(r.compoundVariants or {}) do
                table.insert(recipe.compoundVariants, entry)
            end
            for state, parts in pairs(r.states or {}) do
                recipe.states[state] = mergeParts(recipe.states[state] or {}, parts)
            end
            recipe.variantOrder = r.variantOrder or recipe.variantOrder
            recipe.surface = r.surface or recipe.surface
        end
    end
    if recipe then
        recipe.surface = recipe.surface or "root"
        if not recipe.variantOrder then
            local axes = {}
            for axis in pairs(recipe.variants) do
                axes[#axes + 1] = axis
            end
            table.sort(axes)
            recipe.variantOrder = axes
        end
    end
    recipeCache[key] = recipe or false
    return recipe
end

-- A `when` table mentions states when any key is a state name.
local function mentionsStates(when)
    for key in pairs(when) do
        if Style.STATE_BIT[key] then
            return true
        end
    end
    return false
end

local function conditionCount(when)
    local n = 0
    for _ in pairs(when) do
        n = n + 1
    end
    return n
end

-- True when every condition holds. A list value means "any of these".
local function matches(when, variants, states)
    for key, wanted in pairs(when) do
        local actual
        if Style.STATE_BIT[key] then
            actual = states and states[key] == true or false
        else
            actual = variants[key]
        end
        if type(wanted) == "table" then
            local any = false
            for _, option in ipairs(wanted) do
                if option == actual then
                    any = true
                    break
                end
            end
            if not any then
                return false
            end
        elseif wanted ~= actual then
            return false
        end
    end
    return true
end

--- The variant values a widget uses: its props, else the recipe's defaultVariants.
function Style.Variants(recipe, props)
    local variants = {}
    for _, axis in ipairs(recipe.variantOrder) do
        local value = props[axis]
        if value == nil then
            value = recipe.defaultVariants[axis]
        end
        variants[axis] = value
    end
    for axis, value in pairs(recipe.defaultVariants) do
        if variants[axis] == nil then
            variants[axis] = props[axis] == nil and value or props[axis]
        end
    end
    return variants
end

local function variantKey(recipe, variants)
    local parts = {}
    for i, axis in ipairs(recipe.variantOrder) do
        parts[i] = axis .. "=" .. tostring(variants[axis])
    end
    return table.concat(parts, ",")
end

--- Steps 1 to 5 for one style, mode, component and set of variant values. Cached.
function Style.Compile(name, component, props)
    local recipe = Style.Recipe(name, component)
    if not recipe then
        return nil
    end
    local variants = Style.Variants(recipe, props)
    local key = name .. "|" .. component .. "|" .. variantKey(recipe, variants)
    local cached = compiledCache[key]
    if cached then
        return cached
    end
    local parts = mergeParts({}, recipe.base)
    for _, axis in ipairs(recipe.variantOrder) do
        local options = recipe.variants[axis]
        local chosen = options and options[variants[axis]]
        if chosen then
            parts = mergeParts(parts, chosen)
        end
    end
    local stateRules = {}
    for index, entry in ipairs(recipe.compoundVariants) do
        local when = entry.when or {}
        if mentionsStates(when) then
            stateRules[#stateRules + 1] = { when = when, parts = entryParts(entry), order = index }
        elseif matches(when, variants) then
            parts = mergeParts(parts, entryParts(entry))
        end
    end
    local comboIndex = #recipe.compoundVariants
    for stateKey, stateParts in pairs(recipe.states) do
        if string.find(stateKey, "+", 1, true) then
            local when = {}
            for state in string.gmatch(stateKey, "[^+]+") do
                when[state] = true
            end
            comboIndex = comboIndex + 1
            stateRules[#stateRules + 1] = { when = when, parts = stateParts, order = comboIndex, key = stateKey }
        end
    end
    table.sort(stateRules, function(a, b)
        local ca, cb = conditionCount(a.when), conditionCount(b.when)
        if ca ~= cb then
            return ca < cb
        end
        if a.key and b.key then
            return a.key < b.key
        end
        return a.order < b.order
    end)
    local compiled = {
        recipe = recipe,
        variants = variants,
        parts = parts,
        stateRules = stateRules,
        surface = recipe.surface,
        tokens = Style.Tokens(name),
        lock = Style.Lock(name),
    }
    compiledCache[key] = compiled
    return compiled
end

-- True when a table holds a raw number at any depth.
local function hasNumber(t)
    for _, v in pairs(t) do
        if type(v) == "number" or (type(v) == "table" and hasNumber(v)) then
            return true
        end
    end
    return false
end

local function shapeAllowed(lockValue, value, field)
    if lockValue == "fixed" then
        return false
    end
    if lockValue == "scale" then
        if field == "shape" then
            -- Since contract 0.9: a preset name, or a shape table of token names only.
            return type(value) == "string" or (type(value) == "table" and not hasNumber(value))
        end
        return type(value) == "string" or (type(value) == "table" and type(value.width) ~= "number")
    end
    return true
end

local function lockedParts(lock, overrides)
    if lock.parts == "fixed" then
        return nil
    end
    if lock.parts ~= "scale" then
        return overrides
    end
    -- "scale": keep token references (strings) and drop raw numbers. Since contract 0.9 a `shape`
    -- or `glow` table with a raw number at any depth is dropped too, as the host `shape` prop is.
    local kept = {}
    for part, fields in pairs(overrides) do
        if type(fields) == "table" then
            local f = {}
            for field, value in pairs(fields) do
                local raw = type(value) == "number"
                    or ((field == "shape" or field == "glow") and type(value) == "table" and hasNumber(value))
                if not raw then
                    f[field] = value
                end
            end
            kept[part] = f
        end
    end
    return kept
end

--- Steps 6 to 9 on a compiled recipe. `states` is { hover = true, ... }.
--- Returns { parts = { part = fields }, tokens = tokens }.
function Style.Finish(compiled, props, states)
    local parts = compiled.parts
    local lock = compiled.lock
    local shape = {}
    local any = false
    for _, field in ipairs(SHAPE_PROPS) do
        local value = props[field]
        if value ~= nil and shapeAllowed(lock[field], value, field) then
            shape[field] = value
            any = true
        end
    end
    if any then
        parts = mergeParts(parts, { [compiled.surface] = shape })
    end
    local stateParts = compiled.recipe.states
    if states then
        for _, state in ipairs(Style.STATE_ORDER) do
            if states[state] and stateParts[state] then
                parts = mergeParts(parts, stateParts[state])
            end
        end
        for _, rule in ipairs(compiled.stateRules) do
            if matches(rule.when, compiled.variants, states) then
                parts = mergeParts(parts, rule.parts)
            end
        end
    end
    if type(props.parts) == "table" then
        local overrides = lockedParts(lock, props.parts)
        if overrides then
            parts = mergeParts(parts, overrides)
        end
    end
    return { parts = parts, tokens = compiled.tokens }
end

--- Resolves a component in full for a style name, props and states.
function Style.Resolve(name, component, props, states)
    local compiled = Style.Compile(name, component, props or {})
    if not compiled then
        return nil
    end
    return Style.Finish(compiled, props or {}, states)
end

--- A token value from a scale ("md" in tokens.radius) or a raw number. nil when unknown.
function Style.Scale(tokens, scale, value)
    if type(value) == "number" then
        return value
    end
    local values = tokens[scale]
    if values and value ~= nil then
        return values[value]
    end
    return nil
end

VCL.RegisterStyle = Style.Register
VCL.HasStyle = Style.Has
VCL.SetGlobalStyle = Style.SetGlobal
VCL.GetGlobalStyle = Style.GetGlobal
VCL.SetFallbackStyle = Style.SetFallback
VCL.SetMode = Style.SetMode
VCL.GetMode = Style.GetMode
VCL.ResolveStyle = Style.Resolve
ns.Style = Style
