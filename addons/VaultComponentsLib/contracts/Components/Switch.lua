---@meta
-- VaultComponentsLib public API, contract 0.9: Switch (since contract 0.7). Read by the Lua
-- language server, never loaded by the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Switch") declares its parts: `root` (box; disabled),
-- `iconThumb` (box; hover, pressed, checked, disabled), `label` (text; checked, disabled), `thumb`
-- (box; hover, pressed, checked, disabled), `thumbIcon` (icon; checked, disabled), `track` (box;
-- hover, focused, pressed, checked, disabled), `wellIcon` (icon; checked, disabled). Kinds and
-- states are VCL.PartDecl's; a theme may set only the field kinds in a part's `fields`. Changed in
-- contract 0.9 for every component: a part's `frame` merges field by field and keyed `layers`
-- merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).

---@class VCL
local VCL = {}

---Switch props. Since contract 0.7.
---
---`checked` is the switch's current state, and the switch owns it: a click flips it, stores it in
---this props table, then calls onCheckedChange. SetChecked, Toggle and SetProps change it with no
---callback. These are not React-style controlled props: to refuse a change, set the old value back
---in the callback (switch:SetChecked(false)).
---
---Parts: root (opacity only), track (a box), thumb (a box), label (text); since contract 0.8,
---iconThumb (a box), thumbIcon and wellIcon (icon parts). States: hover, pressed, checked,
---focused, disabled. The surface part (host shape props) is track.
---
---Since contract 0.8 (ADR-0057, the web look): the thumb is a circle floor(height * 0.87 + 0.5)
---across (md 17, sm 14), as far from the track's end as from its top. Base's track is a framed
---well in the primary family ($switch-well, $switch-well-on and their borders) and its thumb a
---silver dome that keeps its colors when checked; hover and pressed change nothing; focused draws
---the `focus-ring` outline around the track. When the player toggles the switch the thumb slides
---to its new point (`fast`, IN_OUT); SetChecked, Toggle, SetProps, forceStates and reduced motion
---move it at once.
---
---Since contract 0.8, the icon switch (the vanishs-vault icon switch, for a light and dark mode
---toggle): with onIcon or offIcon the well is twice as wide as it is high, and the thumb is the
---`iconThumb` part, a neutral dome 2 units taller than the well, flush with the well's left end
---(off) or right end (on). The thumb carries the current state's icon (`thumbIcon` part: onIcon
---while checked, else offIcon) and slides with it; the well shows the other icon (`wellIcon`
---part) at its empty end. An unknown icon name is reported and not drawn. Host `parts` overrides
---for `thumb` do not reach the dome: override `iconThumb`. `tone` picks the well's family:
---"primary" (the default) or "secondary" ($switch-well-secondary, -border, -on, -on-border, the
---same in both modes). Size "lg" is a 21-unit well (1.75 rem); icons are 9, 11 or 12 units at sm,
---md and lg. Without onIcon, offIcon and tone a Switch looks and moves as before. Example:
---VCL.Switch(parent, { size = "lg", tone = "secondary", onIcon = "moon", offIcon = "sun",
---checked = mode == "dark", onCheckedChange = fn }).
---@class VCL.SwitchProps: VCL.CommonProps
---@field checked? boolean                # default false
---@field disabled? boolean               # default false
---@field label? string                   # text to the right of the track; clicking it toggles too
---@field size? "sm"|"md"|"lg"            # track 28 x 16, 36 x 20 or (lg, since contract 0.8) 37 x 21; with icons twice as wide as high; default "md"
---@field tone? "primary"|"secondary"     # the well's family; default "primary" (since contract 0.8)
---@field onIcon? VCL.IconName|false      # the thumb's icon while checked, in the well while not (since contract 0.8)
---@field offIcon? VCL.IconName|false     # the thumb's icon while not checked, in the well while checked (since contract 0.8)
---@field onCheckedChange? VCL.Action     # details = { checked = boolean }; only when the player toggles it

---An on/off control with a track and a thumb. Since contract 0.7.
---@class VCL.Switch: VCL.Widget, Button
local Switch = {}

---Turns the switch on or off at once (no slide). Never calls onCheckedChange. Since contract 0.7.
---@param checked boolean
function Switch:SetChecked(checked) end

---Flips the switch. Never calls onCheckedChange. Since contract 0.7.
function Switch:Toggle() end

---Since contract 0.7.
---@return boolean
function Switch:GetChecked() end

---Secret text is shown but never measured. Since contract 0.7.
---@param text any
function Switch:SetLabel(text) end

---Since contract 0.7.
---@param disabled boolean
function Switch:SetDisabled(disabled) end

---True while `disabled` is set or onCheckedChange is blocked (a wrong value, or a command not yet
---registered). Since contract 0.7.
---@return boolean
function Switch:IsDisabled() end

---Since contract 0.7.
---@param action VCL.Action|nil
function Switch:SetOnCheckedChange(action) end

---Creates a Switch. Since contract 0.7.
---@param parent Frame
---@param props? VCL.SwitchProps
---@return VCL.Switch
function VCL.Switch(parent, props) end
