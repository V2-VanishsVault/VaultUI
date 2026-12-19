-- Surface: a box with a fill, frame and shadow (since contract 0.7). Cards, panels, popovers,
-- the window itself.
--
--   VCL.Surface(parent, {
--       variant = "card" | "muted" | "popover" | "inset" | "window",
--       width = 200, height = 120,                     -- optional; otherwise anchor it
--       radius = "lg", border = "thin", shadow = "floating", -- host shape props, on the root part
--       parts = { root = { bg = "$primary" } },         -- instance overrides (a swatch)
--   })
--
-- Since contract 0.8 Base's surfaces are framed (root.frame, ADR-0057). On a framed surface the
-- `border` host prop (or a part's `border`) sets the frame's width and color instead of drawing
-- square edges (Paint.ApplyBox does this for every framed part); on a surface without a frame
-- (muted) it draws the edges as before.
--
-- It does not take the mouse; the caller decides.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget, Paint = ns.Widget, ns.Paint

local VARIANTS = { card = true, muted = true, popover = true, inset = true, window = true }

local function checkProps(props)
    local variant = props.variant
    if variant ~= nil and not VARIANTS[variant] then
        ns.Report("VCL.Surface: unknown variant " .. tostring(variant))
    end
end

local function applySize(frame)
    local props = frame.vcl.props
    if type(props.width) == "number" then
        frame:SetWidth(props.width)
    end
    if type(props.height) == "number" then
        frame:SetHeight(props.height)
    end
end

local function apply(frame, resolved)
    Paint.ApplyBox(frame.vcl.box, resolved.parts.root or {}, resolved.tokens)
end

--- Creates a Surface widget. See the header comment for props.
function VCL.Surface(parent, props)
    props = props or {}
    local frame = CreateFrame("Frame", nil, parent)
    local state = Widget.Init(frame, "Surface", props, apply)
    state.box = Paint.Box(frame)
    state.onProps = function(self, changes)
        if changes.variant ~= nil then
            checkProps(self.vcl.props)
        end
        if changes.width ~= nil or changes.height ~= nil then
            applySize(self)
        end
    end
    checkProps(props)
    applySize(frame)
    Widget.Refresh(frame)
    return frame
end
