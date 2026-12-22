-- Base's Separator recipe (ns.BaseRecipes.Separator), since contract 0.7. A line in the border
-- color. `thickness` is a borderWidth token, physical pixels or { units = n }; since contract 0.8
-- Base uses "DEFAULT" (1.5 units, snapped), as thick as a frame (ADR-0057).
--
-- Since contract 0.8 the `glow` variant: a core line in `$primary` (the accent) plus a `halo`
-- part, a soft glow on both sides drawn with the 'edge-glow' texture. The halo's values:
--   texture  the glow texture, white with its strength in alpha ("edge-glow")
--   color    its tint; nil means the root's `bg`
--   spread   how far it reaches past each side of the line: a space token or UI units ("2", 6)
--   alpha    its strength, a number or an opacity token, times the root's opacity
--   blend    a blend mode; nil means ADD in dark mode (light on a dark surface) and BLEND in
--            light mode, where adding light to a light surface would not show
-- The default variant has no halo part and is unchanged.
--
-- Since contract 0.8 the `gradient` variant (the heading divider, 2026-12-19): a line 2 units
-- thick (snapped to whole pixels) drawn with the root's `stops`, a list of { color, position }:
-- black at 0, $primary at 0.06, $secondary at 0.5, $tertiary at 0.94 and black at 1, so it fades
-- in and out at its ends. `lightEnds = "on"` gives the first and last stops the color of the
-- surface under the line (the Separator's `on` prop, default "$background") in light mode, where
-- black ends would not fade out. A list, so a later step replaces it whole. No halo.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Separator = {
    surface = "root",
    variantOrder = { "variant" },
    base = {
        root = { bg = "$border", thickness = "DEFAULT" },
    },
    variants = {
        variant = {
            default = {},
            glow = {
                root = { bg = "$primary" },
                halo = { texture = "edge-glow", spread = "2", alpha = 0.7 },
            },
            gradient = {
                root = {
                    bg = "$primary",
                    thickness = { units = 2 },
                    stops = {
                        { "#000000", 0 },
                        { "$primary", 0.06 },
                        { "$secondary", 0.5 },
                        { "$tertiary", 0.94 },
                        { "#000000", 1 },
                    },
                    lightEnds = "on",
                },
            },
        },
    },
    defaultVariants = { variant = "default" },
    states = {},
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Separator = Separator

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Separator"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Separator", {
    root = { kind = "line", label = "Line" },
    halo = { kind = "line", label = "Glow", fields = { "color", "texture", "space" } },
})
