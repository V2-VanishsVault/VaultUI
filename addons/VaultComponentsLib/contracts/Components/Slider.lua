---@meta
-- VaultComponentsLib public API, contract 0.9: Slider (since contract 0.7). Read by the Lua
-- language server, never loaded by the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Slider") declares its parts: `root` (box; disabled),
-- `range` (box; hover, focused, pressed, disabled), `thumb` (box; hover, focused, pressed,
-- disabled), `thumbCenter` (box; hover, focused, pressed, disabled), `track` (box; hover, focused,
-- pressed, disabled). Kinds and states are VCL.PartDecl's; a theme may set only the field kinds in
-- a part's `fields`. Changed in contract 0.9 for every component: a part's `frame` merges field by
-- field and keyed `layers` merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).

---@class VCL
local VCL = {}

---Slider props. Since contract 0.7.
---
---`value` is the slider's current value, and the slider owns it: when the player moves it, it
---snaps the value, stores it in this props table, then calls onValueChange. SetValue, SetMinMax,
---SetStep and SetProps change it with no callback. These are not React-style controlled props: to
---refuse a change, set the old value back in the callback (slider:SetValue(old)).
---
---Parts: root (opacity, height), track, range, thumb and thumbCenter (boxes, each on its own frame).
---States: hover (the pointer is over it), pressed (dragging), focused, disabled. The mouse wheel is
---off, so a page under the pointer scrolls.
---
---Since contract 0.8 (ADR-0057, the web look): Base's thumb is a 15-unit $primary disc with no
---centre; thumbCenter is optional and drawn only when a style sets it. Base's track uses the
---theme's `track` role; focused draws the `focus-ring` outline around the thumb.
---@class VCL.SliderProps: VCL.CommonProps
---@field min? number                     # default 0
---@field max? number                     # default 100
---@field step? number                    # default 1; values snap to min + n * step
---@field value? number                   # default min; clamped and snapped
---@field width? number                   # default 160
---@field disabled? boolean               # default false
---@field onValueChange? VCL.Action       # details = { value = number }; only when the player moves it

---A horizontal slider for a number. Since contract 0.7. The root is a Frame that holds the native
---Slider, because the native slider's own SetValue and GetValue would clash with these.
---@class VCL.Slider: VCL.Widget, Frame
local Slider = {}

---Sets the value, clamped to the range and snapped to the step. Never calls onValueChange.
---Since contract 0.7.
---@param value number
function Slider:SetValue(value) end

---Since contract 0.7.
---@return number
function Slider:GetValue() end

---Sets the range and clamps the value again. Never calls onValueChange. Since contract 0.7.
---@param min number
---@param max number
function Slider:SetMinMax(min, max) end

---Sets the step and snaps the value again. Never calls onValueChange. Since contract 0.7.
---@param step number
function Slider:SetStep(step) end

---Since contract 0.7.
---@param disabled boolean
function Slider:SetDisabled(disabled) end

---True while `disabled` is set or onValueChange is blocked (a wrong value, or a command not yet
---registered). Since contract 0.7.
---@return boolean
function Slider:IsDisabled() end

---Since contract 0.7.
---@param action VCL.Action|nil
function Slider:SetOnValueChange(action) end

---Creates a Slider. Since contract 0.7.
---@param parent Frame
---@param props? VCL.SliderProps
---@return VCL.Slider
function VCL.Slider(parent, props) end
