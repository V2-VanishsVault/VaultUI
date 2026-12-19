-- Base's Switch recipe (ns.BaseRecipes.Switch, since contract 0.7). Styles/Base.lua registers the
-- Base style from ns.BaseRecipes after every Styles/Base/<Name>.lua has loaded.
--
-- The web look (since contract 0.8, ADR-0057, docs/plan/web-look.md section 5.4):
--   track  a dark well in the primary family: a rounded `frame` (1.5 units, snapped) in
--          $switch-well-border around $switch-well, with the well-shade texture inside the frame
--          for the web's inset shadows. Checked: the brighter $switch-well-on and its border.
--          No hover or pressed change (the web has none).
--   thumb  a silver dome that keeps its colors when checked: $switch-thumb-border frame, a
--          $switch-thumb-dark base, two radial body ramps ($switch-thumb, $switch-thumb-light)
--          and a white dome highlight, all inside the frame, plus a small drop shadow.
--   focused  the focus-ring outline (radius 12) around the track.
-- Every role is built by Core/Theme.lua (Theme.DERIVED) from the primary slot's family, so a
-- custom accent changes the well. The thumb uses the fixed V2 neutral family.
--
-- `frame` is not merged field by field (Core/Style.lua), so the checked state repeats the width.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Switch = {
    surface = "track",
    variantOrder = { "size" },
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
                { texture = "thumb-body-outer", color = "$switch-thumb", area = "inner" },
                { texture = "thumb-body-inner", color = "$switch-thumb-light", area = "inner" },
                { texture = "thumb-dome", color = "white", blend = "BLEND", area = "inner" },
            },
        },
        label = { fontSize = "base", color = "$foreground" },
    },
    variants = {
        size = {
            sm = { track = { height = 16 }, label = { fontSize = "sm" } },
            md = {},
        },
    },
    defaultVariants = { size = "md" },
    states = {
        checked = {
            track = {
                frame = { width = "DEFAULT", color = "$switch-well-on-border" },
                bg = "$switch-well-on",
            },
        },
        focused = { track = { ring = { texture = "focus-ring", color = "$ring", offset = 2.25 } } },
        disabled = { root = { opacity = "disabled" } },
    },
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Switch = Switch
