-- Base's Input recipe (ns.BaseRecipes.Input, since contract 0.7). Styles/Base.lua registers the
-- Base style from ns.BaseRecipes after every Styles/Base/<Name>.lua has loaded.
--
-- The web look (since contract 0.8, ADR-0057; docs/plan/web-look.md section 5.3): a rounded field
-- with a DEFAULT frame (1.5 units, snapped to whole pixels) in `$input` over the opaque `$field`
-- fill. Hover changes nothing (the web has no hover look). Focused turns the frame to `$ring` and
-- adds the `field-ring` texture in `$field-ring` (the web's 3 px ring at 50%); invalid turns the
-- frame to `$destructive-field-border` and shows the ring in `$destructive-ring`, focused or not
-- (the web's fieldBox.invalid always has its ring); `focused+invalid` keeps that ring over the
-- focused one. Frames are written out whole in each state for clarity; since contract 0.9 `frame`
-- merges field by field (ADR-0071), so this is not required.
-- Sizes are token names (Core/Tokens.lua): height a size step, paddingX a space step.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Input = {
    surface = "root",
    variantOrder = { "size" },
    base = {
        root = {
            frame = { width = "DEFAULT", color = "$input" },
            bg = "$field",
            radius = "lg",
            mask = true,
            height = "md",
            paddingX = "3",
        },
        text = { fontSize = "base", color = "$foreground" },
        -- A font string without a template centres its text; the typed text starts at the left.
        placeholder = { fontSize = "base", color = "$muted-foreground", justifyH = "LEFT" },
    },
    variants = {
        size = {
            sm = {
                root = { height = "sm", paddingX = "2" },
                text = { fontSize = "sm" },
                placeholder = { fontSize = "sm" },
            },
            md = {},
        },
    },
    defaultVariants = { size = "md" },
    states = {
        focused = {
            root = {
                frame = { width = "DEFAULT", color = "$ring" },
                ring = { texture = "field-ring", color = "$field-ring", offset = 0 },
            },
        },
        invalid = {
            root = {
                frame = { width = "DEFAULT", color = "$destructive-field-border" },
                ring = { texture = "field-ring", color = "$destructive-ring", offset = 0 },
            },
        },
        ["focused+invalid"] = {
            root = {
                frame = { width = "DEFAULT", color = "$destructive-field-border" },
                ring = { texture = "field-ring", color = "$destructive-ring", offset = 0 },
            },
        },
        disabled = { root = { bg = "$field-disabled", opacity = "disabled" } },
    },
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Input = Input

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Input"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Input", {
    root = { kind = "box", label = "Field", states = { "hover", "focused", "invalid", "disabled" } },
    text = { kind = "text", label = "Text", states = { "focused", "invalid", "disabled" } },
    placeholder = { kind = "text", label = "Placeholder", states = { "focused", "disabled" } },
})
