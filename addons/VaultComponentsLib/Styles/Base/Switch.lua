-- Base's Switch recipe (ns.BaseRecipes.Switch, since contract 0.7). Styles/Base.lua registers the
-- Base style from ns.BaseRecipes after every Styles/Base/<Name>.lua has loaded.
--
-- The web look (since contract 0.8, ADR-0057, docs/plan/web-look.md section 5.4):
--   track  a dark well in the primary family: a rounded `frame` (1.5 units, snapped) in
--          $switch-well-border around $switch-well, with the well-shade texture inside the frame
--          for the web's inset shadows. Checked: the brighter $switch-well-on and its border.
--          No hover or pressed change (the web has none).
--   thumb  spun (radial brushed) aluminium that keeps its colors when checked: a
--          $switch-thumb-border frame over a $switch-thumb-dark base, then, inside the frame and in
--          this order, the machined rings (thumb-brushed in $switch-thumb), the sheen's two
--          opposite wedges on the light's diagonal (thumb-sheen in $switch-thumb-sheen), and a
--          narrow bevel: a lit rim at the top left (thumb-bevel-light in $switch-thumb-bevel-light)
--          and a shaded rim at the bottom right (thumb-bevel-shade in $switch-thumb-bevel-shade),
--          plus a small drop shadow. Every layer uses BLEND, so the lit rim is never added up to
--          white. Every role is a V2 neutral step (Core/Theme.lua): a mid-light gray face, a lit
--          rim a light tone of the metal (not white), a shaded rim a darker one (not black), and
--          a frame darker than the face so the lit rim shows; light mode is a step lighter.
--   focused  the focus-ring outline (radius 12) around the track.
-- Every role is built by Core/Theme.lua (Theme.DERIVED) from the primary slot's family, so a
-- custom accent changes the well. The thumb uses the fixed V2 neutral family.
--
--
-- The icon switch and the tone (since contract 0.8, the vanishs-vault icon switch):
--   tone       "primary" (the default, the well above) or "secondary": the well, its border and
--              their checked colors from the secondary slot's family ($switch-well-secondary,
--              -border, -on, -on-border), the same in both modes.
--   iconThumb  the thumb when the switch has onIcon or offIcon: a neutral dome
--              ($switch-icon-thumb) in a lighter rim ($switch-icon-thumb-border), a soft centre
--              glow and a top gloss in white (BLEND), and the thumb's drop shadow. Host `parts`
--              overrides for `thumb` do not reach it: override `iconThumb`.
--   thumbIcon  the icon on the thumb: $switch-thumb-icon (neutral-35).
--   wellIcon   the icon in the well: neutral-95 at 58% over the well, premixed per tone and state
--              ($switch-well-icon, -on, and the -secondary pair), opaque so stroke overlaps never
--              show.
--   size "lg"  a 21-unit well (1.75 rem at 12 units per rem); icons 12 units (sm 9, md 11).
--
-- The checked state writes its whole frame, width included, for clarity: since contract 0.9
-- `frame` merges field by field (Core/Style.lua, ADR-0071), so the width need not be repeated.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Switch = {
    surface = "track",
    variantOrder = { "size", "tone" },
    base = {
        root = {},
        track = {
            radius = "full",
            mask = true,
            height = 20,
            frame = { width = "DEFAULT", color = "$switch-well-border" },
            bg = "$switch-well",
            layers = { { texture = "well-shade", area = "inner" } },
        },
        thumb = {
            radius = "full",
            mask = true,
            frame = { width = "DEFAULT", color = "$switch-thumb-border" },
            bg = "$switch-thumb-dark",
            shadow = { offsetY = 1, blur = 2, color = "black/32" },
            layers = {
                { texture = "thumb-brushed", color = "$switch-thumb", area = "inner" },
                { texture = "thumb-sheen", color = "$switch-thumb-sheen", area = "inner" },
                {
                    texture = "thumb-bevel-light",
                    color = "$switch-thumb-bevel-light",
                    blend = "BLEND",
                    area = "inner",
                },
                { texture = "thumb-bevel-shade", color = "$switch-thumb-bevel-shade", area = "inner" },
            },
        },
        iconThumb = {
            radius = "full",
            mask = true,
            frame = { width = "DEFAULT", color = "$switch-icon-thumb-border" },
            bg = "$switch-icon-thumb",
            shadow = { offsetY = 1, blur = 2, color = "black/32" },
            layers = {
                { texture = "soft-radial", color = "white/35", blend = "BLEND", area = "inner" },
                { texture = "gloss", color = "white/60", blend = "BLEND", area = "inner" },
            },
        },
        thumbIcon = { size = 11, color = "$switch-thumb-icon" },
        wellIcon = { size = 11, color = "$switch-well-icon" },
        label = { fontSize = "base", color = "$foreground" },
    },
    variants = {
        size = {
            sm = {
                track = { height = 16 },
                thumbIcon = { size = 9 },
                wellIcon = { size = 9 },
                label = { fontSize = "sm" },
            },
            md = {},
            lg = { track = { height = 21 }, thumbIcon = { size = 12 }, wellIcon = { size = 12 } },
        },
        tone = {
            primary = {},
            secondary = {
                track = {
                    frame = { width = "DEFAULT", color = "$switch-well-secondary-border" },
                    bg = "$switch-well-secondary",
                },
                wellIcon = { color = "$switch-well-icon-secondary" },
            },
        },
    },
    defaultVariants = { size = "md", tone = "primary" },
    states = {
        checked = {
            track = {
                frame = { width = "DEFAULT", color = "$switch-well-on-border" },
                bg = "$switch-well-on",
            },
            wellIcon = { color = "$switch-well-icon-on" },
        },
        focused = { track = { ring = { texture = "focus-ring", color = "$ring", offset = 2.25 } } },
        disabled = { root = { opacity = "disabled" } },
    },
    compoundVariants = {
        {
            when = { tone = "secondary", checked = true },
            track = {
                frame = { width = "DEFAULT", color = "$switch-well-secondary-on-border" },
                bg = "$switch-well-secondary-on",
            },
            wellIcon = { color = "$switch-well-icon-secondary-on" },
        },
    },
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Switch = Switch

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Switch"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Switch", {
    root = { kind = "box", label = "Switch", states = { "disabled" }, fields = { "size" } },
    track = { kind = "box", label = "Well", states = { "hover", "focused", "pressed", "checked", "disabled" } },
    thumb = { kind = "box", label = "Thumb", states = { "hover", "pressed", "checked", "disabled" } },
    iconThumb = { kind = "box", label = "Icon thumb", states = { "hover", "pressed", "checked", "disabled" } },
    thumbIcon = { kind = "icon", label = "Thumb icon", states = { "checked", "disabled" } },
    wellIcon = { kind = "icon", label = "Well icon", states = { "checked", "disabled" } },
    label = { kind = "text", label = "Label", states = { "checked", "disabled" } },
})
