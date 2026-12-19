-- Base's Separator recipe (ns.BaseRecipes.Separator), since contract 0.7. A line in the border
-- color. `thickness` is a borderWidth token, physical pixels or { units = n }; since contract 0.8
-- Base uses "DEFAULT" (1.5 units, snapped), as thick as a frame (ADR-0057).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Separator = {
    surface = "root",
    variantOrder = {},
    base = {
        root = { bg = "$border", thickness = "DEFAULT" },
    },
    variants = {},
    defaultVariants = {},
    states = {},
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Separator = Separator
