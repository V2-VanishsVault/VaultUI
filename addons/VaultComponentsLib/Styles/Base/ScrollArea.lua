-- Base's ScrollArea recipe (ns.BaseRecipes.ScrollArea). See Styles/Base/Button.lua for the rules
-- every recipe follows.
--
-- The thumb is round and filled, with no border (a border cannot be rounded). It darkens toward
-- the text color while the pointer is over the bar and while it is dragged: opaque tokens only.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local ScrollArea = {
    surface = "root",
    variantOrder = {},
    base = {
        root = { bg = "transparent" },
        scrollbar = { bg = "transparent" },
        thumb = { bg = "$border", radius = "full", mask = true },
    },
    variants = {},
    defaultVariants = {},
    states = {
        highlighted = { thumb = { bg = "$muted-foreground" } },
        pressed = { thumb = { bg = "$foreground" } },
    },
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.ScrollArea = ScrollArea

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("ScrollArea"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("ScrollArea", {
    root = { kind = "box", label = "Scroll area" },
    scrollbar = { kind = "box", label = "Scroll bar", states = { "highlighted", "pressed" }, edge = "right" },
    thumb = { kind = "box", label = "Scroll thumb", states = { "highlighted", "pressed" } },
})
