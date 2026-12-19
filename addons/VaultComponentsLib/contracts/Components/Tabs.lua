---@meta
-- VaultComponentsLib public API, contract 0.7: Tabs and TabsTrigger (since contract 0.7). Read by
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

--- One choice of a Tabs list (since contract 0.7). Made by Tabs and never created directly. It gets
--- variant, size, orientation and host from its Tabs. Styles restyle it under the component name
--- "TabsTrigger".
---@class VCL.TabsTrigger: VCL.Widget, Button

--- Creates a Tabs list (since contract 0.7).
---@param parent Frame
---@param props? VCL.TabsProps
---@return VCL.Tabs
function VCL.Tabs(parent, props) end
