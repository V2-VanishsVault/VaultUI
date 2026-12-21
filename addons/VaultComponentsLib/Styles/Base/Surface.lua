-- Base's Surface recipe (ns.BaseRecipes.Surface), since contract 0.7. A box with a fill, frame
-- and shadow: cards, panels, popovers, the window itself.
--
-- Since contract 0.8 (ADR-0057, the web look) surfaces are rounded and framed: a `frame` (an
-- outer fill in the frame color and an inner fill inset by the frame's width, both masked; see
-- Core/Paint.lua) replaces the square one-pixel border. "DEFAULT" is 1.5 units snapped to whole
-- physical pixels; popovers use a one-pixel ring in `$popover-ring`. `muted` has no frame.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Surface = {
    surface = "root",
    variantOrder = { "variant" },
    base = {
        root = {
            bg = "$card",
            frame = { width = "DEFAULT", color = "$border" },
            radius = "lg",
            mask = true,
        },
    },
    variants = {
        variant = {
            card = {},
            muted = { root = { bg = "$muted", frame = false } },
            popover = {
                root = { bg = "$popover", frame = { width = "thin", color = "$popover-ring" }, shadow = "surface" },
            },
            inset = { root = { bg = "$background" } },
            window = { root = { bg = "$background", radius = "xl", shadow = "floating" } },
        },
    },
    defaultVariants = { variant = "card" },
    states = {},
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Surface = Surface

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Surface"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Surface", {
    root = { kind = "box", label = "Surface" },
})
