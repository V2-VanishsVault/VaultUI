-- Base's Text recipe (ns.BaseRecipes.Text), since contract 0.7. A font string painted from the
-- theme. `default` and `muted` tones meet the theme's contrast rule on background, card and
-- popover; `destructive` does not, so it only ever sits beside words that say the same thing.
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
    variantOrder = { "size", "tone", "align" },
    base = {
        text = { fontSize = "base", color = "$foreground", justifyH = "LEFT" },
    },
    variants = {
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
    defaultVariants = { size = "base", tone = "default", align = "left" },
    states = {
        disabled = { text = { opacity = "disabled" } },
    },
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Text = Text
