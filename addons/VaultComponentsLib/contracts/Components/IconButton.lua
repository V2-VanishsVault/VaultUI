---@meta
-- VaultComponentsLib public API, contract 0.9: IconButton (since contract 0.7; the web look,
-- ADR-0057, amended in place in contract 0.8). Read by the Lua language server, never loaded by
-- the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("IconButton") declares its parts: `root` (box; hover,
-- focused, pressed, disabled), `hoverFace` (box; hover, pressed), `icon` (icon; hover, focused,
-- pressed, disabled), `ripple` (box). Kinds and states are VCL.PartDecl's; a theme may set only
-- the field kinds in a part's `fields`. Changed in contract 0.9 for every component: a part's
-- `frame` merges field by field and keyed `layers` merge by key (contracts/VaultComponentsLib.lua,
-- VCL.PartFields).

---@class VCL
local VCL = {}

---A square button that shows an icon instead of a label. Since contract 0.7.
---Parts: `root` (a box), `icon` (`size`, `color`, `opacity`; its color defaults to the root's
---`fg`; since contract 0.8 also `brightness`, which dims its color). Since contract 0.8 it also
---has Button's `hoverFace` and `ripple` parts and the root's `pressScale`, with the same effects;
---it has no `label` or `underline` part. States: `hover`, `pressed`, `focused`, `disabled`.
---Variant order: `variant`, `size`.
---A style that restyles Button does not restyle IconButton: set `IconButton` too (there is no
---recipe inheritance between components in this version).
---@class VCL.IconButtonProps: VCL.CommonProps
---@field icon VCL.IconName               # required; an unknown name is reported, the button shows no icon and still works. Since contract 0.7
---@field label string                    # required: what the button does; the tooltip text. Since contract 0.7
---@field variant? VCL.ButtonVariant     # as Button, default "default"; toolbars usually pass "ghost". Since contract 0.7; every Button variant since contract 0.8 (an unknown one is reported)
---@field size? "xs"|"sm"|"md"|"lg"|"xl"  # squares of 22, 26, 32, 38, 44 with icons of 12, 14, 16, 20, 24; default "md". Since contract 0.7; "xl" since contract 0.8
---@field disabled? boolean               # since contract 0.7
---@field tooltip? boolean                # default true: shows label in GameTooltip on hover, also while disabled. Since contract 0.7
---@field onClick? VCL.Action             # details = { button = mouseButton }; since contract 0.7

---@class VCL.IconButton: VCL.Widget, Button
local IconButton = {}

---Shows another icon; an unknown name is reported and shows no icon. Since contract 0.7.
---@param name VCL.IconName
function IconButton:SetIcon(name) end

---Since contract 0.7.
---@return VCL.IconName
function IconButton:GetIcon() end

---Sets the label (the tooltip text). Since contract 0.7.
---@param text string
function IconButton:SetLabel(text) end

---Since contract 0.7.
---@return string
function IconButton:GetLabel() end

---Since contract 0.7.
---@param disabled boolean
function IconButton:SetDisabled(disabled) end

---True when the disabled prop is set or onClick is blocked. Since contract 0.7.
---@return boolean
function IconButton:IsDisabled() end

---Since contract 0.7.
---@param onClick VCL.Action|nil
function IconButton:SetOnClick(onClick) end

---Creates an IconButton. Since contract 0.7.
---@param parent Frame
---@param props VCL.IconButtonProps
---@return VCL.IconButton
function VCL.IconButton(parent, props) end
