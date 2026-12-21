-- Base's Slider recipe (ns.BaseRecipes.Slider, since contract 0.7). Styles/Base.lua registers the
-- Base style from ns.BaseRecipes after every Styles/Base/<Name>.lua has loaded.
--
-- The web look (since contract 0.8, ADR-0057, docs/plan/web-look.md section 5.5): a 4-unit pill
-- track in the theme's `track` role (ADR-0043), the range in $primary, and a 15-unit primary
-- disc for the thumb with no centre dot (the thumbCenter part is gone from Base; a style that
-- sets it still gets it drawn). Focused: the focus-ring outline around the thumb. Hover and
-- pressed fills are the theme's opaque "-hover" and "-pressed" tokens (ADR-0025).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Slider = {
    surface = "track",
    variantOrder = {},
    base = {
        root = { height = 20 },
        track = { bg = "$track", radius = "full", mask = true, height = 4 },
        range = { bg = "$primary", radius = "full", mask = true },
        thumb = { bg = "$primary", radius = "full", mask = true, height = 15 },
    },
    variants = {},
    defaultVariants = {},
    states = {
        hover = { thumb = { bg = "$primary-hover" } },
        pressed = { thumb = { bg = "$primary-pressed" } },
        focused = { thumb = { ring = { texture = "focus-ring", color = "$ring", offset = 2.25 } } },
        disabled = { root = { opacity = "disabled" } },
    },
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Slider = Slider

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Slider"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Slider", {
    root = { kind = "box", label = "Slider", states = { "disabled" }, fields = { "size" } },
    track = { kind = "box", label = "Track", states = { "hover", "pressed", "focused", "disabled" } },
    range = { kind = "box", label = "Range", states = { "hover", "pressed", "focused", "disabled" } },
    thumb = { kind = "box", label = "Thumb", states = { "hover", "focused", "pressed", "disabled" } },
    thumbCenter = { kind = "box", label = "Thumb center", states = { "hover", "focused", "pressed", "disabled" } },
})
