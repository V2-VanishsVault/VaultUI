---@meta
-- VaultComponentsLib public API, contract 0.9: Input (since contract 0.7). Read by the Lua
-- language server, never loaded by the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Input") declares its parts: `root` (box; hover,
-- focused, invalid, disabled), `placeholder` (text; focused, disabled), `text` (text; focused,
-- invalid, disabled). Kinds and states are VCL.PartDecl's; a theme may set only the field kinds in
-- a part's `fields`. Changed in contract 0.9 for every component: a part's `frame` merges field by
-- field and keyed `layers` merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).

---@class VCL
local VCL = {}

---Input props. Since contract 0.7.
---
---`value` is the field's current text, and the field owns it: when the player types, it stores the
---text in this props table, then calls onValueChange. SetValue and SetProps change it with no
---callback. These are not React-style controlled props: to refuse a change, set the old value back
---in the callback (input:SetValue(old)).
---
---Parts: root (a box), text (the field's font), placeholder (text). States: hover, focused,
---invalid, disabled. Enter calls onSubmit, then clears the focus; Escape and Tab clear the focus.
---
---Base's look (since contract 0.8, ADR-0057): a rounded field with a frame (borderWidth DEFAULT)
---in `$input` over `$field`; hover draws nothing; focused turns the frame to `$ring` and adds the
---`field-ring` ring in `$field-ring`; invalid uses `$destructive-field-border` and, while focused,
---`$destructive-ring`; disabled fills `$field-disabled` at the disabled opacity. The text and the
---placeholder sit the root's paddingX plus its frame width (Paint.FrameWidth) in from each side.
---@class VCL.InputProps: VCL.CommonProps
---@field value? string                   # default ""
---@field placeholder? string             # shown while the field is empty
---@field width? number                   # default 160
---@field size? "sm"|"md"                 # heights 26 or 32; default "md"
---@field maxLetters? integer             # default 64
---@field disabled? boolean               # default false
---@field invalid? boolean                # default false; draws the field as wrong
---@field selectOnFocus? boolean          # default true; selects all text when the field takes the focus
---@field onValueChange? VCL.Action       # details = { value = string }; each change the player types
---@field onSubmit? VCL.Action            # details = { value = string }; on Enter

---A one-line text field. Since contract 0.7. The edit box's own SetFocus, ClearFocus and HasFocus
---work as usual.
---@class VCL.Input: VCL.Widget, EditBox
local Input = {}

---Sets the text. Never calls onValueChange. Since contract 0.7.
---@param text string
function Input:SetValue(text) end

---Since contract 0.7.
---@return string
function Input:GetValue() end

---Since contract 0.7.
---@param invalid boolean
function Input:SetInvalid(invalid) end

---Disabled clears the focus and turns the edit box off. Since contract 0.7.
---@param disabled boolean
function Input:SetDisabled(disabled) end

---True while `disabled` is set or a behaviour prop is blocked (a wrong value, or a command not yet
---registered). Since contract 0.7.
---@return boolean
function Input:IsDisabled() end

---Since contract 0.7.
---@param action VCL.Action|nil
function Input:SetOnValueChange(action) end

---Since contract 0.7.
---@param action VCL.Action|nil
function Input:SetOnSubmit(action) end

---Creates an Input. Since contract 0.7.
---@param parent Frame
---@param props? VCL.InputProps
---@return VCL.Input
function VCL.Input(parent, props) end
