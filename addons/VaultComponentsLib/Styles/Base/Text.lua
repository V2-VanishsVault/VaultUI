-- Base's Text recipe (ns.BaseRecipes.Text), since contract 0.7. A font string painted from the
-- theme. `default` and `muted` tones meet the theme's contrast rule on background, card and
-- popover; `destructive` does not, so it only ever sits beside words that say the same thing.
--
-- Since contract 0.8: the `variant` axis. `heading` is the owner's heading look (size xl in the
-- display font) and names its default gradient in the text part's `stops` field, a list of color
-- references the component colors the text along (Components/Text.lua). `stops` is a list, so a
-- later step replaces it whole; `stops = false` removes it. It comes first in variantOrder, so a
-- `size` prop still wins over the heading's xl; the size axis has no default for that reason (the
-- base part's fontSize is already "base").
--
-- Since contract 0.8: the `divider` part, read only while a Text's `divider` prop is true. Its
-- `gap` (a space token or UI units; Base "1", 3 units) is the space between the text and the
-- gradient Separator drawn under it. The divider's own look is the Separator's gradient variant.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local SIZES = { "xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl" }

local size = {}
for _, name in ipairs(SIZES) do
    size[name] = { text = { fontSize = name } }
end

local Text = {
    surface = "text",
    variantOrder = { "variant", "size", "tone", "align" },
    base = {
        text = { fontSize = "base", color = "$foreground", justifyH = "LEFT" },
        divider = { gap = "1" },
    },
    variants = {
        variant = {
            default = {},
            heading = {
                text = { fontSize = "xl", font = "display", stops = { "$primary", "$secondary", "$tertiary" } },
            },
        },
        size = size,
        tone = {
            default = {},
            muted = { text = { color = "$muted-foreground" } },
            destructive = { text = { color = "$destructive" } },
        },
        align = {
            left = {},
            center = { text = { justifyH = "CENTER" } },
            right = { text = { justifyH = "RIGHT" } },
        },
    },
    defaultVariants = { variant = "default", tone = "default", align = "left" },
    states = {
        disabled = { text = { opacity = "disabled" } },
    },
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Text = Text

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Text"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Text", {
    text = { kind = "text", label = "Text", states = { "disabled" } },
    divider = { kind = "line", label = "Divider", edge = "bottom" },
})
