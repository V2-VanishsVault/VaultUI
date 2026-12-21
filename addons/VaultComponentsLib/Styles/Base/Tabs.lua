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
-- - Sub-items (`indent` 1, vertical lists): in by the root's `indent` ("4", 12 units), height sm
--   and paddingX "3" in a md list (a sm list's keep the sm item's xs and "2"), a sm label in
--   `$muted-foreground`, the same washes, and no indicator of their own.
-- - The mark (`marked`, Tabs:SetMarked): `$foreground` text and a thin indicator in `$primary`
--   at 50% alpha. Both are variant props, applied before states, so hover, pressed and selected
--   win over the mark; the selected nav trigger keeps its full indicator.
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

-- The mark's indicator: thin and half as strong as the selection's.
local MARKED_INDICATOR = { color = "$primary/50", thickness = "thin" }

local TabsTrigger = {
    surface = "root",
    -- indent and marked are listed so the compiled cache tells their values apart. `marked` has no
    -- variants table: its look is the compound variant below.
    variantOrder = { "variant", "size", "indent", "marked" },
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
        -- Since contract 0.8: a sub-item, one level in (Components/Tabs.lua moves it by `indent`).
        indent = {
            [0] = {},
            -- Its height and padding are the md compound variant's below, so a sm list's sub-item
            -- keeps the sm item's height and is never taller than its parent.
            [1] = {
                root = { fg = "$muted-foreground", indent = "4" },
                label = { fontSize = "sm" },
            },
        },
    },
    defaultVariants = { variant = "segmented", size = "md", indent = 0, marked = false },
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
        -- The mark (since contract 0.8): no states, so it applies before them.
        { when = { marked = true }, root = { fg = "$foreground" }, indicator = MARKED_INDICATOR },
        -- A md sub-item is sm-tall with paddingX "3" (a sm list's keeps xs and "2").
        { when = { size = "md", indent = 1 }, root = { height = "sm", paddingX = "3" } },
        {
            when = { variant = "nav", selected = true },
            root = { bg = "transparent", fg = "$foreground" },
            label = { font = "sansBold" },
            indicator = { color = "$primary", thickness = "DEFAULT" },
        },
        { when = { variant = "nav", selected = true, hover = true }, root = { bg = "$hover-wash" } },
        { when = { variant = "nav", selected = true, pressed = true }, root = { bg = "$press-wash" } },
        -- A sub-item has no indicator of its own; marked, it shows the mark's.
        { when = { variant = "nav", indent = 1, selected = true }, indicator = false },
        { when = { variant = "nav", indent = 1, selected = true, marked = true }, indicator = MARKED_INDICATOR },
    },
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Tabs = Tabs
ns.BaseRecipes.TabsTrigger = TabsTrigger

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Tabs"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Tabs", {
    root = { kind = "box", label = "Tab list", states = { "disabled" } },
    heading = { kind = "text", label = "Group heading", states = { "disabled" } },
})

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("TabsTrigger"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("TabsTrigger", {
    root = { kind = "box", label = "Tab", states = { "hover", "pressed", "selected", "disabled" } },
    label = { kind = "text", label = "Label", states = { "hover", "pressed", "selected", "disabled" } },
    indicator = { kind = "line", label = "Indicator", states = { "hover", "pressed", "selected" } },
})
