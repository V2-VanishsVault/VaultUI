---@meta
-- VaultComponentsLib public API, contract 0.7: Separator (since contract 0.7). Read by the Lua
-- language server, never loaded by the game.

---@class VCL
local VCL = {}

---A line between sections. Since contract 0.7.
---Part: `root`, with `bg` (the color) and `thickness`: a borderWidth token, a number (physical
---pixels) or `{ units = n }`. Since contract 0.8 it is measured with the painter's frame width
---(UI units snapped to whole physical pixels, at least one) and Base's is "DEFAULT", as thick as
---a frame (1.5 units; it was "thin", one pixel, before 0.8). A thickness of 0 ("none") hides the
---line; the next non-zero thickness shows it again, unless the caller hid it.
---@class VCL.SeparatorProps: VCL.CommonProps
---@field orientation? "horizontal"|"vertical" # default "horizontal"; since contract 0.7
---@field length? number                  # width (horizontal) or height (vertical); otherwise anchor both ends. Since contract 0.7
---@field layer? DrawLayer                # default "BORDER"; since contract 0.7

---A Separator is a texture on its parent, not a frame. Since contract 0.7.
---@class VCL.Separator: VCL.WidgetBase, Texture
local Separator = {}

---Creates a Separator on `parent`. Since contract 0.7.
---@param parent Frame
---@param props? VCL.SeparatorProps
---@return VCL.Separator
function VCL.Separator(parent, props) end
