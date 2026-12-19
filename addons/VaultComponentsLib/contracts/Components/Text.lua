---@meta
-- VaultComponentsLib public API, contract 0.7: Text (since contract 0.7). Read by the Lua
-- language server, never loaded by the game.

---@class VCL
local VCL = {}

---A font string painted from the theme. Since contract 0.7.
---Part: `text`. State: `disabled`. Variant order: `size`, `tone`, `align`.
---@class VCL.TextProps: VCL.CommonProps
---@field text? any                       # default ""; shown with VCL.Secrets.ShowText; secret text is never measured. Since contract 0.7
---@field size? "xs"|"sm"|"base"|"lg"|"xl"|"2xl"|"3xl"|"4xl" # the fontSize tokens; default "base". Since contract 0.7
---@field tone? "default"|"muted"|"destructive" # default "default". "default" and "muted" meet the theme's contrast rule on background, card and popover; "destructive" does not: use it only beside words that say the same thing, never as the only sign of an error. Since contract 0.7
---@field align? "left"|"center"|"right"  # default "left"; since contract 0.7
---@field width? number                   # none: one line, no wrapping. A number wraps at that width. Since contract 0.7
---@field maxLines? integer               # with width only; 1 keeps the text to one line, cut off at the width. Since contract 0.7
---@field layer? DrawLayer                # default "ARTWORK"; since contract 0.7
---@field disabled? boolean               # dims the text; since contract 0.7

---A Text is a font string, not a frame: it cannot take the mouse. Change the text with
---SetProps({ text = ... }) or the font string's own SetText; a repaint never changes the text.
---Since contract 0.7.
---@class VCL.Text: VCL.WidgetBase, FontString
local Text = {}

---Creates a Text on `parent`. Since contract 0.7.
---@param parent Frame
---@param props? VCL.TextProps
---@return VCL.Text
function VCL.Text(parent, props) end
