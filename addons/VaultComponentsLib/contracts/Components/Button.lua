---@meta
-- VaultComponentsLib public API, contract 0.9: Button. Moved unchanged from
-- contracts/VaultComponentsLib.lua in contract 0.7; the web look (ADR-0057) is amended in place in
-- contract 0.8. The rest of the API is there. Read by the Lua language server, never loaded by
-- the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Button") declares its parts: `root` (box; hover,
-- focused, pressed, disabled), `hoverFace` (box; hover, pressed), `label` (text; hover, focused,
-- pressed, disabled), `ripple` (box), `underline` (line; hover, pressed; edge bottom). Kinds and
-- states are VCL.PartDecl's; a theme may set only the field kinds in a part's `fields`. Changed in
-- contract 0.9 for every component: a part's `frame` merges field by field and keyed `layers`
-- merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).

---@class VCL
local VCL = {}

---The Button variants. Since contract 0.8 (ADR-0057, docs/plan/web-look.md section 5.1):
---- gradient variants `default` (the primary tone), `secondary`, `tertiary`, `success`, `info`,
---  `warning`, `destructive`: a 1.5-unit frame in the tone's `-edge` role, a radial face, a hover
---  face that fades in over `emphasis`, a ripple on a left-button press, and brightness 0.9 while
---  pressed. `tertiary`, `success`, `info` and `warning` are new in 0.8;
---- tinted outlines `outline` (the primary tint, as `outline-primary`; before 0.8 a neutral
---  outline that hovered in `$accent`), `outline-primary`, `outline-secondary`,
---  `outline-tertiary`: new in 0.8 except `outline`;
---- `outline-neutral` (new) and its old name `neutral` (since contract 0.6): the field look;
---- `ghost`: no frame, hovers in the primary tint with primary text (before 0.8: `$accent`);
---- `link` (new): no frame, primary text, an underline on hover and while pressed.
---Every variant keeps the press scale (Scale 1 to 0.98 held while the mouse is down).
---@alias VCL.ButtonVariant "default"|"secondary"|"tertiary"|"success"|"info"|"warning"|"destructive"|"outline"|"outline-primary"|"outline-secondary"|"outline-tertiary"|"outline-neutral"|"neutral"|"ghost"|"link"

---Parts: `root` (a box; also `pressScale`, a number: the press scale, default 0.98, 1 or none for
---no scale; since contract 0.8), `label` (text), and since contract 0.8 `hoverFace` (a box painted
---on its own frame above the root and faded in on hover; none means no hover face), `ripple`
---(`{ color }`, the ripple's color; none means no ripple) and `underline` (`{ color, thickness,
---offset }`: a line `offset` units under the label, `thickness` a borderWidth token, as wide as the
---label's text; never under a secret label). States: `hover`, `pressed`, `focused`, `disabled`.
---Variant order: `variant`, `size`. Frames, by level above the button: the hover face (+1), the
---ripple (+2), the label (+3). Under reduced motion the hover face switches at once and there is
---no scale and no ripple.
---@class VCL.ButtonProps: VCL.CommonProps
---@field label? string
---@field variant? VCL.ButtonVariant   # default "default"; "neutral" since contract 0.6 (gray and filled until 0.8, the field look since); see VCL.ButtonVariant
---@field size? "xs"|"sm"|"md"|"lg"|"xl" # heights 22, 26, 32, 38, 44; "xs" and "xl" since contract 0.8
---@field disabled? boolean
---@field width? number
---@field onClick? VCL.Action             # details = { button = mouseButton }

---@class VCL.Button: VCL.Widget, Button
local Button = {}

---@param text any                        # secret text is shown but never measured
function Button:SetLabel(text) end

---@return any
function Button:GetLabel() end

---@param disabled boolean
function Button:SetDisabled(disabled) end

---@return boolean
function Button:IsDisabled() end

---@param onClick VCL.Action|nil
function Button:SetOnClick(onClick) end

---@param parent Frame
---@param props? VCL.ButtonProps
---@return VCL.Button
function VCL.Button(parent, props) end
