---@meta
-- VaultComponentsLib public API, contract 0.9: ScrollArea (since contract 0.7). Read by the Lua
-- language server, never loaded by the game.

-- Since contract 0.9 (ADR-0071), VCL.Parts("ScrollArea") declares its parts: `root` (box),
-- `scrollbar` (box; highlighted, pressed; edge right), `thumb` (box; highlighted, pressed). Kinds
-- and states are VCL.PartDecl's; a theme may set only the field kinds in a part's `fields`.
-- Changed in contract 0.9 for every component: a part's `frame` merges field by field and keyed
-- `layers` merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).

---@class VCL
local VCL = {}

---A clipped area that scrolls its content with the mouse wheel and a thin scrollbar. Parts:
---`root` (a box), `scrollbar` (a box: the track) and `thumb` (a box), each on its own frame.
---States: `highlighted` (the pointer is over the scrollbar) and `pressed` (the thumb is being
---dragged). No callbacks in this version. Since contract 0.7.
---@class VCL.ScrollAreaProps: VCL.CommonProps
---@field width? number                    # set with SetWidth when given; otherwise anchor it. Since contract 0.7
---@field height? number                   # set with SetHeight when given; otherwise anchor it. Since contract 0.7
---@field scrollStep? number               # UI units per notch of the mouse wheel; default 40. Since contract 0.7
---@field scrollbar? "auto"|"hover"|"never" # default "auto": the bar shows only when the content is taller than the area, and its 12-unit gutter is always kept free, so text never re-wraps when it appears. "never": no bar, no gutter. Since contract 0.7. "hover" (since contract 0.8): the same gutter and the same rule for tall content, but the bar stays invisible (and does not take the mouse) until the pointer is over the area (its content's children count) or the wheel scrolls it; it fades in, stays while the pointer is inside or the thumb is dragged, and fades out about 0.6 s after the pointer leaves. Under VCL.Animate reduced motion it shows and hides without a fade

---Since contract 0.7.
---@class VCL.ScrollArea: VCL.Widget, Frame
local ScrollArea = {}

---The frame to put content in. It is as wide as the visible area (the area less the gutter);
---give it a height with SetContentHeight. Since contract 0.7.
---@return Frame
function ScrollArea:GetContent() end

---Sets the content's height and updates the scroll range, the thumb and (with "auto") whether
---the bar shows; the scroll offset is clamped to the new range. Since contract 0.7.
---@param height number
function ScrollArea:SetContentHeight(height) end

---The scroll offset in UI units, 0 at the top. Since contract 0.7.
---@return number
function ScrollArea:GetScroll() end

---Scrolls to `offset` UI units from the top, clamped to 0 and GetScrollRange(). Since contract 0.7.
---@param offset number
function ScrollArea:SetScroll(offset) end

---Scrolls to the top. Since contract 0.7.
function ScrollArea:ScrollToTop() end

---How far the content can scroll: max(0, content height - visible height). Since contract 0.7.
---@return number
function ScrollArea:GetScrollRange() end

---Creates a ScrollArea widget. Since contract 0.7.
---@param parent Frame
---@param props? VCL.ScrollAreaProps
---@return VCL.ScrollArea
function VCL.ScrollArea(parent, props) end
