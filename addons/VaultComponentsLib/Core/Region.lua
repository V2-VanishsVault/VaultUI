-- VCL.Paint and VCL.Unpaint: paint any texture or FontString by token, our own or Blizzard's
-- (VaultUI skins), and repaint it whenever the style, mode, accent, tokens or class colors change.
--
-- Taint rules (ADR-0016): nothing is ever written onto the region or its frame. Per-region state
-- lives in `entries`, a weak-keyed table (the Lua version of a WeakMap). A forbidden region is
-- skipped. Secret values are never read: an original value that is secret is not remembered, and
-- an area whose size is secret gets no multi-texture gradient (see Paint.Gradient). Extra textures
-- for a gradient go on the region's parent frame; when that frame is protected and the player is
-- in combat, they wait for the combat queue.
--
-- Repainting rides on Widget.ScheduleRestyleAll: whatever restyles every widget also repaints
-- every painted region, in the same next-frame pass. Paint skips a region whose spec and tokens
-- are unchanged.
--
-- Unpaint puts back only what Paint changed, as it was before the first Paint (or white / the
-- default when the original could not be read), drops the extra textures and forgets the region.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Region = {}

local entries = setmetatable({}, { __mode = "k" })
local Secrets = ns.Secrets

local TEXTURE_TYPES = { Texture = true, Line = true }

-- The region's object type when we may paint it: "texture", "text", or nil.
local function kindOf(region)
    if type(region) ~= "table" or type(region.GetObjectType) ~= "function" then
        return nil
    end
    if type(region.IsForbidden) == "function" then
        local ok, forbidden = pcall(region.IsForbidden, region)
        if not ok or Secrets.IsSecret(forbidden) or forbidden then
            return nil
        end
    end
    local kind = region:GetObjectType()
    if TEXTURE_TYPES[kind] then
        return "texture"
    elseif kind == "FontString" then
        return "text"
    end
    return nil
end

-- A spec in its table form. Strings: a gradient id ("pop/carnival", "class/MAGE") is a gradient;
-- anything else ("$primary", "azure-50/80", "class:MAGE") is a color.
local function normalise(spec)
    if type(spec) == "string" then
        if ns.Gradient.Has(spec) then
            return { gradient = spec }
        end
        return { color = spec }
    end
    if type(spec) ~= "table" then
        return nil
    end
    if spec.class ~= nil and spec.color == nil then
        local out = {}
        for k, v in pairs(spec) do
            out[k] = v
        end
        out.color = "class:" .. tostring(spec.class)
        return out
    end
    return spec
end

-- Remembers a property's value from before the first change. `read` returns the value(s); any
-- secret or missing value is remembered as false ("unknown").
local function remember(entry, key, read)
    if entry.saved[key] ~= nil then
        return
    end
    local values = { pcall(read) }
    local ok = table.remove(values, 1)
    local known = ok and #values > 0
    for i = 1, #values do
        if Secrets.IsSecret(values[i]) then
            known = false
        end
    end
    entry.saved[key] = known and values or false
end

-- Puts one remembered property back.
local RESTORE = {
    vertex = function(region, v)
        if v then
            region:SetVertexColor(v[1], v[2], v[3], v[4] or 1)
        else
            region:SetVertexColor(1, 1, 1, 1)
        end
    end,
    textColor = function(region, v)
        if v then
            region:SetTextColor(v[1], v[2], v[3], v[4] or 1)
        end
    end,
    texture = function(region, v)
        if not v then
            return
        end
        local atlas, file = v[1], v[2]
        if type(atlas) == "string" and atlas ~= "" then
            region:SetAtlas(atlas)
        else
            region:SetTexture(file)
        end
    end,
    blend = function(region, v)
        region:SetBlendMode(v and v[1] or "BLEND")
    end,
    desaturation = function(region, v)
        region:SetDesaturation(v and v[1] or 0)
    end,
    alpha = function(region, v)
        region:SetAlpha(v and v[1] or 1)
    end,
}

local function restore(region, entry, key)
    local value = entry.saved[key]
    if value == nil then
        return
    end
    entry.saved[key] = nil
    RESTORE[key](region, value)
end

local READ = {
    vertex = function(region)
        return function()
            return region:GetVertexColor()
        end
    end,
    textColor = function(region)
        return function()
            return region:GetTextColor()
        end
    end,
    texture = function(region)
        return function()
            local atlas = region.GetAtlas and region:GetAtlas() or false
            return atlas or false, region:GetTexture()
        end
    end,
    blend = function(region)
        return function()
            return region:GetBlendMode()
        end
    end,
    desaturation = function(region)
        return function()
            return region:GetDesaturation()
        end
    end,
    alpha = function(region)
        return function()
            return region:GetAlpha()
        end
    end,
}

local function change(region, entry, key)
    remember(entry, key, READ[key](region))
end

local function opacityOf(value, tokens)
    if type(value) == "string" then
        return tokens.opacity and tokens.opacity[value]
    end
    return value
end

local apply

-- Paints one region now. Returns true when it painted (or was already up to date).
apply = function(region, entry)
    local kind = kindOf(region)
    if not kind then
        return false
    end
    local tokens = ns.Style.Tokens(ns.Style.Active(entry.host))
    if entry.paintedSpec == entry.spec and entry.paintedTokens == tokens then
        return true
    end
    local spec = entry.spec
    local used = {}
    local model = spec.gradient ~= nil
        and spec.gradient ~= false
        and ns.Gradient.Resolve(
            spec.angle ~= nil and { id = spec.gradient, angle = spec.angle } or spec.gradient,
            tokens
        )
    if kind == "texture" then
        if spec.texture ~= nil then
            local path = ns.Textures.Resolve(spec.texture)
            if path then
                change(region, entry, "texture")
                used.texture = true
                region:SetTexture(path)
            end
        end
        if spec.blend ~= nil then
            change(region, entry, "blend")
            used.blend = true
            region:SetBlendMode(spec.blend)
        end
        if spec.desaturate ~= nil then
            change(region, entry, "desaturation")
            used.desaturation = true
            region:SetDesaturation(spec.desaturate)
        end
        if model then
            change(region, entry, "vertex")
            used.vertex = true
            if not ns.Gradient.CanvasAllowed(region) and not ns.Gradient.Simple(model) then
                -- Extra textures on a protected frame wait for the end of combat. A canvas from an
                -- earlier paint is hidden so the stand-in shows, and gradientOn is forgotten so a
                -- later simple gradient (Paint.Gradient skips an unchanged one) is drawn again.
                if entry.gradientCanvas then
                    ns.Gradient.Clear(entry.gradientCanvas)
                end
                region:SetGradient(ns.Gradient.Approximate(model))
                entry.gradientOn = nil
                ns.Combat.AfterCombat(function()
                    entry.paintedSpec = nil
                    if entries[region] == entry then
                        apply(region, entry)
                    end
                end, entry)
            else
                local drawn = ns.Paint.Gradient(entry, region, model, nil)
                if drawn == "canvas" then
                    region:SetVertexColor(1, 1, 1, 1)
                end
            end
        else
            ns.Paint.Gradient(entry, region, nil)
            if spec.color ~= nil then
                local r, g, b, a = ns.Color.Resolve(spec.color, tokens)
                if r then
                    change(region, entry, "vertex")
                    used.vertex = true
                    region:SetVertexColor(r, g, b, a)
                end
            end
        end
    else
        -- Text cannot show a gradient in WoW: a FontString takes one color, so a gradient paints
        -- its first stop's color.
        local r, g, b, a
        if model then
            local first = model.kind == "mesh" and model.layers[1].stops[1] or model.stops[1]
            r, g, b, a = first[1], first[2], first[3], first[4]
        elseif spec.color ~= nil then
            r, g, b, a = ns.Color.Resolve(spec.color, tokens)
        end
        if r then
            change(region, entry, "textColor")
            used.textColor = true
            region:SetTextColor(r, g, b, a)
        end
    end
    if spec.alpha ~= nil then
        local alpha = opacityOf(spec.alpha, tokens)
        if type(alpha) == "number" then
            change(region, entry, "alpha")
            used.alpha = true
            region:SetAlpha(alpha)
        end
    end
    -- A property an earlier spec changed and this one does not goes back.
    for key in pairs(entry.saved) do
        if not used[key] then
            restore(region, entry, key)
        end
    end
    entry.paintedSpec, entry.paintedTokens = spec, tokens
    return true
end

--- Paints `region` by `spec` and keeps it painted. Returns true when the region was painted;
--- false (and nothing remembered) when it is forbidden or not a texture or FontString.
function Region.Paint(region, spec, opts)
    local normalised = normalise(spec)
    if not normalised then
        error("VCL.Paint: spec must be a string or a table", 2)
    end
    if not kindOf(region) then
        return false
    end
    local entry = entries[region]
    if not entry then
        entry = { saved = {} }
        entries[region] = entry
    end
    entry.spec = normalised
    entry.host = opts and opts.host or nil
    entry.paintedSpec = nil
    return apply(region, entry)
end

--- Stops painting `region` and puts back what Paint changed. Returns true when it was painted.
function Region.Unpaint(region)
    local entry = entries[region]
    if not entry then
        return false
    end
    entries[region] = nil
    if entry.gradientCanvas then
        ns.Gradient.Clear(entry.gradientCanvas)
    end
    if not kindOf(region) then
        return true
    end
    for key in pairs(entry.saved) do
        restore(region, entry, key)
    end
    return true
end

--- True while `region` is painted by VCL.Paint.
function Region.IsPainted(region)
    return entries[region] ~= nil
end

--- Repaints every painted region whose tokens changed. Widget.ScheduleRestyleAll calls this.
function Region.RepaintAll()
    for region, entry in pairs(entries) do
        ns.Safe.Call(apply, region, entry)
    end
end

--- Number of painted regions (tests and the debug panel).
function Region.Count()
    local n = 0
    for _ in pairs(entries) do
        n = n + 1
    end
    return n
end

VCL.Paint = Region.Paint
VCL.Unpaint = Region.Unpaint
VCL.IsPainted = Region.IsPainted
ns.Region = Region
