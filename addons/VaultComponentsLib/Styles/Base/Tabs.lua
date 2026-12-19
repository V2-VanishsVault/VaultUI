-- Base's Tabs and TabsTrigger recipes (ns.BaseRecipes.Tabs, ns.BaseRecipes.TabsTrigger), since
-- contract 0.7. Styles/Base.lua registers the Base style from ns.BaseRecipes after every
-- Styles/Base/<Name>.lua has loaded.
--
-- Tabs is the list: a framed box ("segmented") or a bare column ("nav"). Each choice is a
-- TabsTrigger widget with its own recipe, so a style can restyle it by that name. Hover and
-- pressed fills are opaque tokens (ADR-0025).
--
-- Since contract 0.8 (ADR-0057, the web look):
-- - Segmented is the web's toggle group: a `$background` list with a DEFAULT `$border` frame and
--   no inset, the triggers inside the frame's inner rectangle. A md list is a 26-unit trigger plus
--   the frame on each side; sm a 22-unit one. Triggers wash on hover and pressed
--   (`$hover-wash`, `$press-wash`), and the selected one takes `$primary-muted` (the web's
--   --color-accent-muted: the primary at 18% over the page). Segmented text is `$foreground` at
--   rest and selected, as the web's toggle group (text-primary) writes it.
-- - Nav is the web's underline tab list turned on its side: `$muted-foreground` text at rest,
--   triggers wash on hover and pressed;
--   the selected one has `$foreground` bold text and an `indicator` bar in `$primary` on its
--   leading edge (Components/Tabs.lua draws it). No `$accent` fills.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Tabs = {
    surface = "root",
    variantOrder = { "variant", "orientation" },
    base = {
        root = {
            bg = "$background",
            frame = { width = "DEFAULT", color = "$border" },
            radius = "md",
            mask = true,
            inset = "0",
            gap = "0",
        },
        heading = { fontSize = "sm", color = "$muted-foreground", justifyH = "LEFT" },
    },
    variants = {
        variant = {
            segmented = {},
            nav = { root = { bg = "transparent", frame = false, mask = false, inset = "0", gap = "1" } },
        },
        orientation = {
            horizontal = {},
            vertical = {},
        },
    },
    defaultVariants = { variant = "segmented", orientation = "horizontal" },
    states = {
        disabled = { root = { opacity = "disabled" } },
    },
    compoundVariants = {},
}

local TabsTrigger = {
    surface = "root",
    variantOrder = { "variant", "size" },
    base = {
        root = {
            bg = "transparent",
            fg = "$muted-foreground",
            height = "sm",
            paddingX = "3",
            radius = "sm",
            mask = true,
        },
        label = { fontSize = "base", justifyH = "CENTER" },
    },
    variants = {
        variant = {
            -- The web's toggle group writes its items in text-primary at rest and when pressed.
            segmented = { root = { fg = "$foreground" } },
            nav = { root = { height = "md", paddingX = "4", radius = "md" }, label = { justifyH = "LEFT" } },
        },
        size = {
            sm = { root = { height = "xs", paddingX = "2" }, label = { fontSize = "sm" } },
            md = {},
        },
    },
    defaultVariants = { variant = "segmented", size = "md" },
    -- Single states apply weakest first (Style.STATE_ORDER: hover, pressed, selected, disabled);
    -- the combinations after them.
    states = {
        hover = { root = { bg = "$hover-wash", fg = "$foreground" } },
        pressed = { root = { bg = "$press-wash", fg = "$foreground" } },
        selected = { root = { bg = "$primary-muted", fg = "$foreground" } },
        ["selected+hover"] = { root = { bg = "$primary-muted-hover" } },
        ["selected+pressed"] = { root = { bg = "$primary-muted-pressed" } },
        disabled = { root = { opacity = "disabled" } },
    },
    -- Nav's selected trigger keeps the washes and shows the indicator instead of a tint. Three
    -- conditions beat the two-state combinations above; a pressed entry comes after its hover
    -- entry, so it wins when both hold.
    compoundVariants = {
        {
            when = { variant = "nav", selected = true },
            root = { bg = "transparent", fg = "$foreground" },
            label = { font = "sansBold" },
            indicator = { color = "$primary", thickness = "DEFAULT" },
        },
        { when = { variant = "nav", selected = true, hover = true }, root = { bg = "$hover-wash" } },
        { when = { variant = "nav", selected = true, pressed = true }, root = { bg = "$press-wash" } },
    },
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Tabs = Tabs
ns.BaseRecipes.TabsTrigger = TabsTrigger
