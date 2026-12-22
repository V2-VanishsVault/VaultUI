---@meta
-- VaultComponentsLib public API, contract 0.9: Tabs and TabsTrigger (since contract 0.7). Read by
-- the Lua language server, never loaded by the game.
--
-- Tabs draws the tab list only: a row or column of choices with one selected, like shadcn's
-- TabsList with its TabsTriggers. The caller shows the content for the selected value. There is no
-- TabsContent in this version.
--
-- The widget owns its value. A player's click changes it, stores it in the props table, and then
-- runs onValueChange. SetValue, SetItems and SetProps change it without a callback. For web
-- developers: this is not a React-style controlled prop; to refuse a change, set the old value back
-- in the callback.
--
-- Parts of Tabs: root (a box with inset and gap), heading (text). States: disabled.
-- Parts of TabsTrigger: root (a box), label (text), indicator (since contract 0.8). States: hover,
-- pressed, selected, disabled.
--
-- Since contract 0.8 (ADR-0057, the web look):
-- - A framed list (Base's segmented list: `$background` with a DEFAULT `$border` frame, radius
--   md, inset and gap "0") lays its triggers out inside the frame: the inset is the root's
--   `inset` plus the frame's width. A md segmented list is a 26-unit trigger plus a frame on each
--   side (it was 32 tall before 0.8), sm a 22-unit one.
-- - Base's segmented triggers are rounded sm with `$foreground` text, wash `$hover-wash` on hover
--   and `$press-wash` when pressed, and the selected one is `$primary-muted` (the primary at 18%
--   over the page, the web's accent-muted) with `$foreground` text (`$primary-muted-hover` and
--   `$primary-muted-pressed` in those states).
-- - Base's nav triggers have `$muted-foreground` text at rest and wash the same way; the
--   selected one has `$foreground` text, a
--   `sansBold` label and the indicator. Nav no longer uses `$accent`.
-- - The `indicator` part `{ color, thickness }` (thickness measured like a frame) is a bar on
--   the trigger's leading edge: a vertical list's left edge, 6 units in from top and bottom; a
--   horizontal list's bottom edge, in by the trigger's paddingX. Without the part (Base: every
--   trigger except the selected nav one) it is hidden.
-- - Sub-items: an item's `indent` (1 = one level in; 0, the default, is the unchanged item). In a
--   vertical list the layout moves a sub-item's trigger in by its root's `indent` (a space token;
--   Base "4", 12 units) and narrows it by the same; a horizontal list sets every trigger's indent
--   to 0. The trigger gets `indent` as a variant prop (0 or 1). Base's sub-item: in a md list
--   height sm (26 units) and paddingX "3", in a sm list the sm item's xs and "2"; a sm label in `$muted-foreground`, the same washes on hover and
--   pressed, and no indicator of its own (`indicator = false` when selected, so a style keeps it
--   off too). A click selects it like any item.
-- - The mark: a second, quieter selection independent of the value (Tabs:SetMarked, the `marked`
--   prop), for "the section in view". The marked trigger gets `marked = true` as a variant prop
--   (false on the others), so a style targets it with `when = { marked = true }`; the mark is
--   applied before states, so hover, pressed and selected looks beat it. Base's mark:
--   `$foreground` text and an indicator `{ color = "$primary/50", thickness = "thin" }`; the
--   selected nav trigger keeps its full indicator, and a selected sub-item that is marked shows
--   the mark's. A host style that sets its own TabsTrigger `variantOrder` must list `indent` and
--   `marked` in it.
-- - A gradient behind the selected item: `selectedGradient`, a list of VCL.GradientStop, fills the
--   selected trigger left to right under its label, in any variant and orientation. It takes the
--   place of the recipe's selected fill and of the indicator (none is drawn on that trigger;
--   other triggers keep the mark's). It is the trigger root's `gradient`, so the root's mask
--   rounds it. The label: `selectedForeground` when set (the stops are then drawn as given);
--   else VCL.ReadableGradient picks white or near-black (#111111) at 4.5:1 on every point, and
--   darkens the stops in OKLCH for white text when neither reads. Without the prop, today's look.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Tabs") declares its parts: `root` (box; disabled),
-- `heading` (text; disabled). Kinds and states are VCL.PartDecl's; a theme may set only the field
-- kinds in a part's `fields`. Changed in contract 0.9 for every component: a part's `frame` merges
-- field by field and keyed `layers` merge by key (contracts/VaultComponentsLib.lua,
-- VCL.PartFields).
--
-- Since contract 0.9 (ADR-0071), VCL.Parts("TabsTrigger") declares its parts: `root` (box; hover,
-- pressed, selected, disabled), `indicator` (line; hover, pressed, selected), `label` (text;
-- hover, pressed, selected, disabled).

---@class VCL
local VCL = {}

--- One entry of a Tabs list (since contract 0.7): a choice `{ value, label, disabled }`, or a
--- group label `{ heading }`, like shadcn's sidebar group labels (vertical lists only; a horizontal
--- list leaves headings out).
---@class VCL.TabsItem
---@field value? string                   # a choice's value
---@field label? string                   # a choice's text; its value when not given
---@field disabled? boolean               # the choice cannot be selected by a click
---@field heading? string                 # a group label instead of a choice (vertical only)
---@field indent? integer                 # since contract 0.8: 1 = a sub-item one level in (vertical only); default 0; above 1 is 1

--- Since contract 0.7.
---@class VCL.TabsProps: VCL.CommonProps
---@field items? VCL.TabsItem[]           # default {}
---@field value? string                   # the selected value; default the first enabled item
---@field orientation? "horizontal"|"vertical" # default "horizontal"
---@field variant? "segmented"|"nav"      # default "segmented"
---@field size? "sm"|"md"                 # default "md"
---@field width? number                   # horizontal: none (the triggers' widths); vertical: 160. Horizontal with a width: the triggers share it evenly
---@field itemWidth? number               # horizontal: each trigger this wide instead of its label's width plus padding
---@field disabled? boolean               # every trigger
---@field onValueChange? VCL.Action       # details = { value = <string>, previous = <string or nil> }; only for the player's clicks
---@field marked? string                  # since contract 0.8: the marked value (see Tabs:SetMarked); default none
---@field selectedGradient? VCL.GradientStop[]|false # since contract 0.8: a left-to-right gradient behind the selected item, in place of its selected fill and indicator; false or nil: none
---@field selectedForeground? VCL.ColorRef # since contract 0.8: the selected label's color with selectedGradient; default: white or near-black, chosen to read 4.5:1 (VCL.ReadableGradient)

--- A Tabs list (since contract 0.7). Its triggers are TabsTrigger widgets.
---@class VCL.Tabs: VCL.Widget, Frame
local Tabs = {}

--- Selects a value without running onValueChange. An unknown value is ignored.
---@param value string
function Tabs:SetValue(value) end

---@return string|nil
function Tabs:GetValue() end

--- Replaces the items. Keeps the value when it is still there, else selects the first enabled item.
--- No callback. Triggers are reused.
---@param items VCL.TabsItem[]
function Tabs:SetItems(items) end

---@param disabled boolean
function Tabs:SetDisabled(disabled) end

---@return boolean
function Tabs:IsDisabled() end

---@param action VCL.Action|nil
function Tabs:SetOnValueChange(action) end

--- Marks one item (since contract 0.8): a second, quieter selection, independent of the value,
--- for "the section in view". nil clears the mark; a value no item has is ignored. Never runs
--- onValueChange. SetItems clears a mark whose item is gone.
---@param value string|nil
function Tabs:SetMarked(value) end

--- The marked value (since contract 0.8), or nil.
---@return string|nil
function Tabs:GetMarked() end

--- One choice of a Tabs list (since contract 0.7). Made by Tabs and never created directly. It gets
--- variant, size, orientation and host from its Tabs, and (since contract 0.8) `indent` and
--- `marked` from its item and the list's mark. Styles restyle it under the component name
--- "TabsTrigger".
---@class VCL.TabsTrigger: VCL.Widget, Button

--- Creates a Tabs list (since contract 0.7).
---@param parent Frame
---@param props? VCL.TabsProps
---@return VCL.Tabs
function VCL.Tabs(parent, props) end
