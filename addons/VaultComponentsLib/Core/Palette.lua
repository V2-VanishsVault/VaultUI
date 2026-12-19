-- The palette: the V2 Color Palette's families (data in Palettes/V2/Palette.lua, under V2's own
-- license, ADR-0024) plus custom families that AddOns register, converted to sRGB (ADR-0023).
--
-- A palette color's name is "<family>-<step>" with a two-digit step ("azure-50", "neutral-05"),
-- or "white" or "black". VCL.RegisterColorFamily builds a custom family from one color: each of
-- its 19 steps has V2's average lightness for that step and V2's average chroma curve, scaled
-- to the seed's chroma, at the seed's hue. Steps outside sRGB lose chroma until they fit.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local V2 = ns.V2Palette
if not V2 then
    error("VaultComponentsLib: Palettes/V2/Palette.lua did not load; check the .toc order", 0)
end

local Color = ns.Color

local Palette = {}

-- "azure-50" -> { r, g, b }. Tokens share this table (tokens.palette), so a custom family
-- registered later is seen everywhere once styles are rebuilt.
local colors = {}
-- "azure-50" -> { L, C, H }
local oklch = {}
local v2Family = {}
local customFamily = {}
local labels = {}

-- Reserved: they are colors or keywords, not families.
local RESERVED = { white = true, black = true, transparent = true }

local function store(name, L, C, H)
    oklch[name] = { L, C, H }
    local r, g, b = Color.FromOKLCH(L, C, H)
    colors[name] = { r, g, b }
end

for _, family in ipairs(V2.families) do
    v2Family[family.name] = true
    labels[family.name] = family.label
end
for name, value in pairs(V2.oklch) do
    store(name, value[1], value[2], value[3])
end

Palette.colors = colors

--- The 19 steps, darkest first: "05", "10", ..., "95". A new table each call.
function Palette.Steps()
    local out = {}
    for i, step in ipairs(V2.steps) do
        out[i] = step
    end
    return out
end

--- V2's families in V2's display order: { { name = "crimson", label = "Crimson" }, ... }.
--- A new table each call; custom families are not listed.
function Palette.Families()
    local out = {}
    for i, family in ipairs(V2.families) do
        out[i] = { name = family.name, label = family.label }
    end
    return out
end

--- True when `name` is a V2 family or a registered custom family.
function Palette.Has(name)
    return v2Family[name] == true or customFamily[name] == true
end

--- True when `name` is one of V2's own families.
function Palette.IsV2(name)
    return v2Family[name] == true
end

--- True when `name` is a registered custom family.
function Palette.IsCustom(name)
    return customFamily[name] == true
end

--- A family's display name: V2's label, or the name itself for a custom family. nil if unknown.
function Palette.Label(name)
    if v2Family[name] then
        return labels[name]
    end
    if customFamily[name] then
        return name
    end
    return nil
end

--- r, g, b (0..1) of a palette color ("azure-50", "white"), or nil.
function Palette.Get(name)
    local rgb = type(name) == "string" and colors[name]
    if not rgb then
        return nil
    end
    return rgb[1], rgb[2], rgb[3]
end

--- L, C, H of a palette color, or nil.
function Palette.OKLCH(name)
    local value = type(name) == "string" and oklch[name]
    if not value then
        return nil
    end
    return value[1], value[2], value[3]
end

local function isNumber(x)
    return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- The seed's L, C, H, or nil and a reason.
local function seedOf(color)
    if type(color) == "string" then
        if not string.match(color, "^#%x%x%x$") and not string.match(color, "^#%x%x%x%x%x%x$") then
            return nil, 'a hex color must look like "#rrggbb" or "#rgb"'
        end
        return Color.ToOKLCH(Color.FromHex(color))
    end
    if type(color) == "table" then
        local L, C, H = color[1], color[2], color[3]
        if not (isNumber(L) and isNumber(C) and isNumber(H)) then
            return nil, "OKLCH values must be three numbers { L, C, H }"
        end
        if L < 0 or L > 1 or C < 0 then
            return nil, "OKLCH lightness must be 0 to 1 and chroma 0 or more"
        end
        return L, C, H % 360
    end
    return nil, "color must be a hex string or { L, C, H }"
end

--- VCL.RegisterColorFamily: builds the family `name` from one color and adds it to the palette.
--- Registering a name again replaces that family. Every widget restyles on the next frame.
function Palette.RegisterFamily(name, color)
    if type(name) ~= "string" or not string.match(name, "^%l[%l%d]*$") then
        error("VCL.RegisterColorFamily: name must be lower-case letters and digits, starting with a letter", 2)
    end
    if v2Family[name] then
        error('VCL.RegisterColorFamily: "' .. name .. '" is a V2 family and cannot be replaced', 2)
    end
    if RESERVED[name] then
        error('VCL.RegisterColorFamily: "' .. name .. '" is reserved', 2)
    end
    local L, C, H = seedOf(color)
    if not L then
        error("VCL.RegisterColorFamily: " .. C, 2)
    end
    for _, step in ipairs(V2.steps) do
        local stepL = V2.custom.lightness[step]
        local stepC = Color.FitChroma(stepL, C * V2.custom.chroma[step], H)
        store(name .. "-" .. step, stepL, stepC, H)
    end
    customFamily[name] = true
    if ns.Style then
        ns.Style.Invalidate()
    end
    return true
end

VCL.Palette = {
    Steps = Palette.Steps,
    Families = Palette.Families,
    Has = Palette.Has,
    IsV2 = Palette.IsV2,
    IsCustom = Palette.IsCustom,
    Label = Palette.Label,
    Get = Palette.Get,
    OKLCH = Palette.OKLCH,
}
VCL.RegisterColorFamily = Palette.RegisterFamily
ns.Palette = Palette
