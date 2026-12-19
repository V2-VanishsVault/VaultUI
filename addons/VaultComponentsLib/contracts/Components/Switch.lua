---@meta
-- VaultComponentsLib public API: Switch (since contract 0.7). Read by the Lua language server,
-- never loaded by the game.

---@class VCL
local VCL = {}

---Switch props. Since contract 0.7.
---
---`checked` is the switch's current state, and the switch owns it: a click flips it, stores it in
---this props table, then calls onCheckedChange. SetChecked, Toggle and SetProps change it with no
---callback. These are not React-style controlled props: to refuse a change, set the old value back
---in the callback (switch:SetChecked(false)).
---
---Parts: root (opacity only), track (a box), thumb (a box), label (text). States: hover, pressed,
---checked, focused, disabled. The surface part (host shape props) is track.
---
---Since contract 0.8 (ADR-0057, the web look): the thumb is a circle floor(height * 0.87 + 0.5)
---across (md 17, sm 14), as far from the track's end as from its top. Base's track is a framed
---well in the primary family ($switch-well, $switch-well-on and their borders) and its thumb a
---silver dome that keeps its colors when checked; hover and pressed change nothing; focused draws
---the `focus-ring` outline around the track. When the player toggles the switch the thumb slides
---to its new point (`fast`, IN_OUT); SetChecked, Toggle, SetProps, forceStates and reduced motion
---move it at once.
---@class VCL.SwitchProps: VCL.CommonProps
---@field checked? boolean                # default false
---@field disabled? boolean               # default false
---@field label? string                   # text to the right of the track; clicking it toggles too
---@field size? "sm"|"md"                 # track 28 x 16 or 36 x 20; default "md"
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
