-- Base's IconButton recipe (ns.BaseRecipes.IconButton), since contract 0.7. Built from Base's
-- Button recipe (Styles/Base/Button.lua loads first): its variant axis, states, compound variants
-- and default variants are deep copies, so Base's IconButton always matches Base's Button in
-- color, hover, pressed, focus and disabled. Then its own parts: a square root with no paddingX,
-- an icon, and a size axis that sets both (replacing Button's).
--
-- The icon's color is the root's fg, as Button's label is. A style that restyles Button does not
-- restyle IconButton: there is no recipe inheritance between components in this version.
--
-- Since contract 0.8 (ADR-0057) the copies bring the web look's variants, hover faces, ripples
-- and press scale (Core/ButtonFace.lua). Button's `label` entries in compound variants (the
-- pressed brightness) become `icon` entries, and the `underline` part (link) is dropped: an
-- IconButton has no label to underline. Sizes gain xl (44, icon 24).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local function copy(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for k, v in pairs(value) do
        out[k] = copy(v)
    end
    return out
end

ns.BaseRecipes = ns.BaseRecipes or {}
local Button = ns.BaseRecipes.Button or {}

local root = copy(Button.base and Button.base.root or {})
root.height = "md"
root.paddingX = nil

local size = {}
for _, name in ipairs({ "xs", "sm", "md", "lg", "xl" }) do
    size[name] = { root = { height = name }, icon = { size = name } }
end

local variants = { size = size }
variants.variant = copy(Button.variants and Button.variants.variant or {})

-- Button's label settings that matter to an icon (its brightness) move to the icon part; an
-- entry left with no parts (the link's underline) is dropped.
local compoundVariants = {}
for _, entry in ipairs(copy(Button.compoundVariants or {})) do
    if type(entry.label) == "table" then
        entry.icon = { brightness = entry.label.brightness }
        entry.label = nil
    end
    entry.underline = nil
    local hasPart = false
    for key in pairs(entry) do
        hasPart = hasPart or key ~= "when"
    end
    if hasPart then
        compoundVariants[#compoundVariants + 1] = entry
    end
end

local defaultVariants = copy(Button.defaultVariants or {})
defaultVariants.variant = defaultVariants.variant or "default"
defaultVariants.size = "md"

ns.BaseRecipes.IconButton = {
    surface = "root",
    variantOrder = { "variant", "size" },
    base = {
        root = root,
        icon = { size = "md" },
    },
    variants = variants,
    defaultVariants = defaultVariants,
    states = copy(Button.states or {}),
    compoundVariants = compoundVariants,
}

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("IconButton"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("IconButton", {
    root = { kind = "box", label = "Button", states = { "hover", "focused", "pressed", "disabled" } },
    icon = { kind = "icon", label = "Icon", states = { "hover", "focused", "pressed", "disabled" } },
    hoverFace = { kind = "box", label = "Hover face", states = { "hover", "pressed" } },
    ripple = { kind = "box", label = "Ripple", fields = { "color" } },
})
