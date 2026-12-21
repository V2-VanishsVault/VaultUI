---@meta
-- VaultComponentsLib public API, contract 0.9: Surface (since contract 0.7). Read by the Lua
-- language server, never loaded by the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Surface") declares its parts: `root` (box). Kinds and
-- states are VCL.PartDecl's; a theme may set only the field kinds in a part's `fields`. Changed in
-- contract 0.9 for every component: a part's `frame` merges field by field and keyed `layers`
-- merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).

---@class VCL
local VCL = {}

---A box with a fill, frame and shadow: cards, panels, popovers, windows. Since contract 0.7.
---Part: `root` (a box). The Base style gives it no states. The host shape props (`radius`,
---`border`, `shadow`) apply to `root`.
---
---Since contract 0.8 (ADR-0057, the web look) Base's surfaces are rounded (`mask = true`) and
---framed with the `frame` part field instead of a square one-pixel border:
---
---| Variant | Fill | Frame | Radius | Shadow |
---| --- | --- | --- | --- | --- |
---| `card` | `$card` | DEFAULT, `$border` | lg | none |
---| `muted` | `$muted` | none | lg | none |
---| `popover` | `$popover` | thin, `$popover-ring` | lg | surface |
---| `inset` | `$background` | DEFAULT, `$border` | lg | none |
---| `window` | `$background` | DEFAULT, `$border` | xl | floating |
---
---On a framed surface the `border` host prop (or a part's `border` field) sets the frame's width
---and color instead of drawing square edges (since contract 0.8); on a surface without a frame
---(`muted`, or a style's `frame = false`) it draws the edges as before. A part's `bg` fills the
---frame's inner rectangle.
---@class VCL.SurfaceProps: VCL.CommonProps
---@field variant? "card"|"muted"|"popover"|"inset"|"window" # default "card"; since contract 0.7
---@field width? number                   # set with SetSize when given; otherwise anchor it. Since contract 0.7
---@field height? number                  # since contract 0.7

---A Surface does not take the mouse; the caller decides. Its methods are those of every widget.
---Since contract 0.7.
---@class VCL.Surface: VCL.Widget, Frame
local Surface = {}

---Creates a Surface. Since contract 0.7.
---@param parent Frame
---@param props? VCL.SurfaceProps
---@return VCL.Surface
function VCL.Surface(parent, props) end
