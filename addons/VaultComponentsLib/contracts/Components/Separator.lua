---@meta
-- VaultComponentsLib public API, contract 0.9: Separator (since contract 0.7; the glow and gradient
-- variants, `stops` and `on` since contract 0.8). Read by the Lua
-- language server, never loaded by the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Separator") declares its parts: `root` (line), `halo`
-- (line). Kinds and states are VCL.PartDecl's; a theme may set only the field kinds in a part's
-- `fields`. Changed in contract 0.9 for every component: a part's `frame` merges field by field
-- and keyed `layers` merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).

---@class VCL
local VCL = {}

---A line between sections. Since contract 0.7.
---Part: `root`, with `bg` (the color) and `thickness`: a borderWidth token, a number (physical
---pixels) or `{ units = n }`. Since contract 0.8 it is measured with the painter's frame width
---(UI units snapped to whole physical pixels, at least one) and Base's is "DEFAULT", as thick as
---a frame (1.5 units; it was "thin", one pixel, before 0.8). A thickness of 0 ("none") hides the
---line; the next non-zero thickness shows it again, unless the caller hid it.
---
---Variants (since contract 0.8): "default", the line above, unchanged; and "glow", a line in
---`$primary` (the accent) at the same thickness, plus a second part, `halo`: a soft glow on both
---sides of the line, drawn with the 'edge-glow' texture (brightest in the middle, fading at both
---ends of the line), tinted with the halo's `color` or else the root's `bg`. Halo fields, all
---values a style can override: `texture` (default "edge-glow"), `color`, `spread` (how far past
---each side, a space token or UI units; Base "2", 6 units), `alpha` (Base 0.7, times the root's
---opacity) and `blend` (nil: ADD in dark mode, BLEND in light mode). The halo is a second
---texture on the parent, one sublevel under the line on its draw layer, anchored to the line's
---corners: it never changes the line's size or anchor points and never takes the mouse. It shows
---and hides with the line (Show, Hide and SetShown; a thickness of 0 hides both) and is hidden
---when the variant changes back to "default". It is static, so reduced motion changes nothing.
---Tokens it reads: color `$primary` (or the halo's color), borderWidth (the thickness), space
---(the spread) and opacity (alpha, when a token).
---
---The "gradient" variant (since contract 0.8, the heading divider): the line drawn with a
---multi-stop gradient along its length, left to right on a horizontal line and top to bottom on
---a vertical one. Its stops are the `stops` prop, else the root part's `stops`; Base: black at 0,
---`$primary` at 0.06, `$secondary` at 0.5, `$tertiary` at 0.94 and black at 1, 2 UI units thick
---(`{ units = 2 }`, snapped to whole pixels), no halo. When the root's `lightEnds` is "on" (Base's
---gradient variant) and the mode is light, the first and last stops take the `on` color (the
---surface under the line, default "$background"), so the line still fades out. A `stops` prop
---draws the gradient in any variant (the glow variant keeps its halo). Two stops at 0 and 1 are
---one SetGradient on the line; more are drawn by one texture per stop-to-stop segment on the
---parent, one sublevel above the line (which then shows nothing of its own). The segments show
---and hide with the line, follow its opacity, and are laid out again when the line's size
---changes. Tokens it reads: the stops' colors, borderWidth (the thickness).
---@alias VCL.SeparatorVariant "default"|"glow"|"gradient"

---One gradient stop (since contract 0.8): `{ color, position }` or `{ color = ..., position = ... }`
---(`pos` works too). The color is a VCL.ColorRef or an `{ r, g, b, a }` table; the position is
---0..1, or nil to spread it evenly between its neighbours, as CSS does. Used by the Separator's
---`stops`, Tabs' `selectedGradient` and VCL.ReadableGradient.
---@alias VCL.GradientStop { [1]: VCL.ColorRef|number[], [2]?: number }|{ color: VCL.ColorRef|number[], position?: number, pos?: number }

---Since contract 0.8: the Separator's root part reads two more fields. `stops` (declared with the
---Text contract's `stops`) is the gradient variant's list of VCL.GradientStop.
---@class VCL.PartFields
---@field lightEnds? "on"|false          # Separator's root: in light mode, the first and last
---                                       # stops take the Separator's `on` color. Since 0.8

---@class VCL.SeparatorProps: VCL.CommonProps
---@field variant? VCL.SeparatorVariant   # default "default"; "glow" since contract 0.8
---@field orientation? "horizontal"|"vertical" # default "horizontal"; since contract 0.7
---@field length? number                  # width (horizontal) or height (vertical); otherwise anchor both ends. Since contract 0.7
---@field layer? DrawLayer                # default "BORDER"; since contract 0.7
---@field stops? VCL.GradientStop[]|false # the line's gradient, two or more stops; replaces the
---                                       # recipe's. false uses the recipe's. Since contract 0.8
---@field on? VCL.ColorRef                # the surface under the line, default "$background": the
---                                       # gradient's end stops in light mode (`lightEnds`). Since 0.8

---A Separator is a texture on its parent, not a frame. Since contract 0.7.
---@class VCL.Separator: VCL.WidgetBase, Texture
local Separator = {}

---Creates a Separator on `parent`. Since contract 0.7.
---@param parent Frame
---@param props? VCL.SeparatorProps
---@return VCL.Separator
function VCL.Separator(parent, props) end
