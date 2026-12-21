-- Base's Select and SelectItem recipes (ns.BaseRecipes.Select, ns.BaseRecipes.SelectItem), since
-- contract 0.8 (ADR-0054). Styles/Base.lua registers the Base style from ns.BaseRecipes after every
-- Styles/Base/<Name>.lua has loaded.
--
-- The web look (ADR-0057; docs/plan/web-look.md section 5.7). The trigger has Input's field look:
-- a rounded `lg` field with a DEFAULT frame in `$input` over `$field`, no hover change, and while
-- the list is open Input's focused look (frame `$ring`, the `field-ring` texture in
-- `$field-ring`). The list (`popup`) is a rounded `lg` popover with a `thin` (one pixel) frame in
-- `$popover-ring` and the surface shadow. Each option row is a SelectItem widget with its own
-- recipe, so a style can restyle the rows by that name: rounded `md` rows whose hover and pressed
-- fills are the opaque accent tokens (VCL's purple `$accent`, not the web's azure "accent";
-- ADR-0025), each paired with accent-foreground. `selected` paints nothing: it shows the check
-- indicator. Base draws nothing for `focused` (the field has no keyboard focus in this version).
-- Frames are written out whole in each state for clarity; since contract 0.9 `frame` merges
-- field by field (ADR-0071), so this is not required.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Select = {
    surface = "root",
    variantOrder = { "size" },
    base = {
        root = {
            frame = { width = "DEFAULT", color = "$input" },
            bg = "$field",
            fg = "$foreground",
            radius = "lg",
            mask = true,
            height = "md",
            paddingX = "3",
        },
        value = { fontSize = "base", color = "$foreground", justifyH = "LEFT" },
        placeholder = { fontSize = "base", color = "$muted-foreground", justifyH = "LEFT" },
        icon = { size = "md", color = "$muted-foreground" },
        popup = {
            bg = "$popover",
            frame = { width = "thin", color = "$popover-ring" },
            radius = "lg",
            mask = true,
            shadow = "surface",
            inset = "1",
        },
        groupLabel = { fontSize = "sm", color = "$muted-foreground", justifyH = "LEFT" },
        separator = { color = "$border", thickness = "thin" },
    },
    variants = {
        size = {
            sm = {
                root = { height = "sm", paddingX = "2" },
                value = { fontSize = "sm" },
                placeholder = { fontSize = "sm" },
                icon = { size = "sm" },
            },
            md = {},
        },
    },
    defaultVariants = { size = "md" },
    states = {
        open = {
            root = {
                frame = { width = "DEFAULT", color = "$ring" },
                ring = { texture = "field-ring", color = "$field-ring", offset = 0 },
            },
            icon = { color = "$foreground" },
        },
        disabled = { root = { bg = "$field-disabled", opacity = "disabled" } },
    },
    compoundVariants = {},
}

local SelectItem = {
    surface = "root",
    variantOrder = { "size" },
    base = {
        root = {
            bg = "transparent",
            fg = "$popover-foreground",
            radius = "md",
            mask = true,
            height = "sm",
            paddingX = "2",
        },
        -- The web's weight 400. An option's own font replaces it (Components/Select.lua).
        label = { font = "sans", fontSize = "base", justifyH = "LEFT" },
        indicator = { size = "sm", color = "$muted-foreground" },
        note = { fontSize = "base", color = "$muted-foreground", justifyH = "RIGHT" },
    },
    variants = {
        size = {
            sm = { root = { height = "xs" }, label = { fontSize = "sm" }, note = { fontSize = "sm" } },
            md = {},
        },
    },
    defaultVariants = { size = "md" },
    states = {
        hover = {
            root = { bg = "$accent", fg = "$accent-foreground" },
            indicator = { color = "$accent-foreground" },
            note = { color = "$accent-foreground" },
        },
        -- Pressed sorts after hover, so a pressed row under the pointer shows the pressed fill.
        pressed = {
            root = { bg = "$accent-pressed", fg = "$accent-foreground" },
            indicator = { color = "$accent-foreground" },
            note = { color = "$accent-foreground" },
        },
        disabled = { root = { opacity = "disabled" } },
    },
    compoundVariants = {},
}

ns.BaseRecipes = ns.BaseRecipes or {}
ns.BaseRecipes.Select = Select
ns.BaseRecipes.SelectItem = SelectItem

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("Select"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("Select", {
    root = { kind = "box", label = "Select", states = { "hover", "focused", "pressed", "open", "disabled" } },
    value = { kind = "text", label = "Value", states = { "open", "disabled" } },
    placeholder = { kind = "text", label = "Placeholder", states = { "open", "disabled" } },
    icon = { kind = "icon", label = "Chevron", states = { "hover", "open", "disabled" } },
    popup = { kind = "box", label = "List" },
    groupLabel = { kind = "text", label = "Group label" },
    separator = { kind = "line", label = "Separator" },
})

-- The part declarations (since contract 0.9, ADR-0071): VCL.Parts("SelectItem"). Keys match this recipe's
-- parts; states are the single states each part can be themed in.
ns.Parts.Declare("SelectItem", {
    root = { kind = "box", label = "Option", states = { "hover", "pressed", "selected", "disabled" } },
    label = { kind = "text", label = "Label", states = { "hover", "pressed", "selected", "disabled" } },
    indicator = { kind = "icon", label = "Check", states = { "hover", "pressed", "selected" } },
    note = { kind = "text", label = "Note", states = { "hover", "pressed", "disabled" } },
})
