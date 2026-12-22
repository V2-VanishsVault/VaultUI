-- Base's Button recipe (ns.BaseRecipes.Button). Styles/Base.lua registers the Base style from
-- ns.BaseRecipes after every Styles/Base/<Name>.lua has loaded.
--
-- Since contract 0.8 (ADR-0057, docs/plan/web-look.md section 5.1) it takes the look of the
-- vanishs-vault web buttons at VCL's own sizes:
--   gradient variants  default (primary), secondary, tertiary, success, info, warning, destructive:
--                      a 1.5-unit frame in the tone's -edge role, a radial face drawn by three
--                      tinted face-* layers over the tone's -face role, a hover face that fades
--                      in (Core/ButtonFace.lua), a ripple, and brightness 0.9 while pressed
--   tinted outlines    outline (= outline-primary), outline-secondary, outline-tertiary
--   outline-neutral    and its old name neutral (ADR-0039): the field look
--   ghost, link        no frame; ghost hovers in the primary tint, link shows an underline
-- Every variant keeps the press scale (root.pressScale). The theme roles used here are built by
-- Core/Theme.lua (Theme.DERIVED). Every fill is opaque and paired with its own -foreground role
-- in every state; the web's "accent" is our $primary, not $accent (the purple menu highlight).
--
-- Sizes are token names (Core/Tokens.lua, from V2's primitives): paddingX is a space step
-- ("4" = 1 rem), radius a radius step, fontSize a V2 type-scale name. Button labels are one
-- type step above shadcn/ui's (base, not sm): V2's sm is 10 units here, too small for WoW, and
-- base/sm/lg (12/10/14) keep the label sizes the buttons had before the V2 scale (12/10/13).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local ButtonFace = ns.ButtonFace

local variant = {}
local compoundVariants = {}
local gradientNames = {}

-- A gradient variant for tone T (web-look.md section 3.2): the resting face stops are face-c
-- (T-face-shade), face-b (T-face-tone) and face-a (T-face-glow) over T-face; the hover face's
-- are face-hover-c (T-face-tone), face-hover-b (T-face-hover-mid) and face-hover-a
-- (T-face-hover-glow) over T-face-shade. T-face-tone is the role itself except for warning,
-- whose gradient the web draws from the family's step 40 in both modes. The hover face takes the
-- root's radius and mask (Core/ButtonFace.lua), so a host's `radius` prop reshapes both.
local function gradient(tone)
    local t = "$" .. tone
    return {
        root = {
            frame = { width = "DEFAULT", color = t .. "-edge" },
            bg = t .. "-face",
            fg = t .. "-face-foreground",
            shadow = { offsetY = 1, blur = 2, color = t .. "-face-tone/15" },
            layers = {
                { texture = "face-c", color = t .. "-face-shade" },
                { texture = "face-b", color = t .. "-face-tone" },
                { texture = "face-a", color = t .. "-face-glow" },
            },
        },
        hoverFace = {
            frame = { width = "DEFAULT", color = false },
            bg = t .. "-face-shade",
            layers = {
                { texture = "face-hover-c", color = t .. "-face-tone" },
                { texture = "face-hover-b", color = t .. "-face-hover-mid" },
                { texture = "face-hover-a", color = t .. "-face-hover-glow" },
            },
        },
        ripple = { color = "$ripple" },
    }
end

for _, entry in ipairs(ButtonFace.TONES) do
    variant[entry[1]] = gradient(entry[2])
    gradientNames[#gradientNames + 1] = entry[1]
end

-- Tinted outlines: the tone at 10% (rest), 20% or 15% (hover) and 25% or 20% (pressed) over the
-- page, a 45% frame, and text moved to 4.5:1 on the pressed tint (web-look.md section 3.3).
local function tinted(tone)
    local t = "$" .. tone
    return {
        root = {
            frame = { width = "DEFAULT", color = t .. "-tint-border" },
            bg = t .. "-tint",
            fg = t .. "-tint-foreground",
        },
    }
end

local TINTS = {
    { "outline", "primary" },
    { "outline-primary", "primary" },
    { "outline-secondary", "secondary" },
    { "outline-tertiary", "tertiary" },
}
for _, entry in ipairs(TINTS) do
    local name, t = entry[1], "$" .. entry[2]
    variant[name] = tinted(entry[2])
    compoundVariants[#compoundVariants + 1] =
        { when = { variant = name, hover = true }, root = { bg = t .. "-tint-hover" } }
    compoundVariants[#compoundVariants + 1] =
        { when = { variant = name, pressed = true }, root = { bg = t .. "-tint-pressed" } }
end

-- The field look, for everyday actions next to a coloured one.
local neutral =
    { root = { frame = { width = "DEFAULT", color = "$outline-border" }, bg = "$field", fg = "$foreground" } }
variant["outline-neutral"] = neutral
variant.neutral = neutral
compoundVariants[#compoundVariants + 1] =
    { when = { variant = { "outline-neutral", "neutral" }, hover = true }, root = { bg = "$field-hover" } }
compoundVariants[#compoundVariants + 1] =
    { when = { variant = { "outline-neutral", "neutral" }, pressed = true }, root = { bg = "$field-pressed" } }

variant.ghost = { root = { bg = "transparent", fg = "$foreground" } }
compoundVariants[#compoundVariants + 1] = {
    when = { variant = "ghost", hover = true },
    root = { bg = "$ghost-hover", fg = "$primary-tint-foreground" },
}
compoundVariants[#compoundVariants + 1] = {
    when = { variant = "ghost", pressed = true },
    root = { bg = "$ghost-pressed", fg = "$primary-tint-foreground" },
}

-- The link's underline is its own part, shown on hover and while pressed (Components/Button.lua
-- draws it under the label; never under a secret label). The web writes links in its accent
-- (our $primary); here they use $primary-tint-foreground, the primary moved until it reaches
-- 4.5:1 on its own pressed tint, so it also reads on the page: plain $primary falls below 4.5:1
-- on the light page for some families.
variant.link = { root = { bg = "transparent", fg = "$primary-tint-foreground" } }
local UNDERLINE = { color = "$primary-tint-foreground", thickness = "thin", offset = 3 }
compoundVariants[#compoundVariants + 1] = { when = { variant = "link", hover = true }, underline = UNDERLINE }
compoundVariants[#compoundVariants + 1] = { when = { variant = "link", pressed = true }, underline = UNDERLINE }

-- Pressed gradient buttons dim (CSS filter: brightness(0.9)): the face, the hover face and the label.
compoundVariants[#compoundVariants + 1] = {
    when = { variant = gradientNames, pressed = true },
    root = { brightness = 0.9 },
    hoverFace = { brightness = 0.9 },
    label = { brightness = 0.9 },
}

local Button = {
    surface = "root",
    variantOrder = { "variant", "size" },
    base = {
        root = {
            radius = "lg",
            mask = true,
            height = "md",
            paddingX = "4",
            pressScale = 0.98,
        },
        label = { fontSize = "base", justifyH = "CENTER" },
    },
    variants = {
        variant = variant,
        size = {
            xs = { root = { height = "xs", paddingX = "2" }, label = { fontSize = "sm" } },
            sm = { root = { height = "sm", paddingX = "3" }, label = { fontSize = "sm" } },
            md = {},
            lg = { root = { height = "lg", paddingX = "6" }, label = { fontSize = "lg" } },
            xl = { root = { height = "xl", paddingX = "6" }, label = { fontSize = "base" } },
        },
    },
    defaultVariants = { variant = "default", size = "md" },
    states = {
        focused = { root = { ring = { texture = "focus-ring", color = "$ring", offset = 2.25 } } },
        disabled = { root = { opacity = "disabled" } },
    },
    -- Equal condition counts apply in list order, so each pressed entry wins over its hover entry.
    compoundVariants = compoundVariants,
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Button = Button

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Button"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Button", {
    root = { kind = "box", label = "Button", states = { "hover", "focused", "pressed", "disabled" } },
    label = { kind = "text", label = "Label", states = { "hover", "focused", "pressed", "disabled" } },
    hoverFace = { kind = "box", label = "Hover face", states = { "hover", "pressed" } },
    ripple = { kind = "box", label = "Ripple", fields = { "color" } },
    underline = { kind = "line", label = "Underline", states = { "hover", "pressed" }, edge = "bottom" },
})
