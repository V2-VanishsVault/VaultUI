-- Separator: a line between sections (since contract 0.7).
--
--   VCL.Separator(parent, {
--       orientation = "horizontal" | "vertical",
--       length = 200,                                  -- optional; otherwise anchor both ends
--       layer = "BORDER",                              -- draw layer
--       parts = { root = { bg = "$primary", thickness = "thick" } },
--   })
--
-- It is a texture on the parent, not a frame. The color comes from ns.Color.Resolve and is set
-- with SetColorTexture. The thickness is measured as frames are, with Paint.FrameWidth (since
-- contract 0.8): a borderWidth token, a number (physical pixels) or { units = n } (UI units
-- snapped to whole physical pixels). Base uses "DEFAULT", as thick as a frame (ADR-0057). A
-- thickness of 0 ("none") hides the line.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget, Paint = ns.Widget, ns.Paint

local ORIENTATIONS = { horizontal = true, vertical = true }

local function opacityOf(value, tokens)
    if type(value) == "string" then
        return tokens.opacity and tokens.opacity[value]
    end
    return value
end

local function checkProps(props)
    local orientation = props.orientation
    if orientation ~= nil and not ORIENTATIONS[orientation] then
        ns.Report("VCL.Separator: unknown orientation " .. tostring(orientation))
    end
end

local function isVertical(texture)
    return texture.vcl.props.orientation == "vertical"
end

local function apply(texture, resolved)
    local tokens = resolved.tokens
    local root = resolved.parts.root or {}
    local r, g, b, a = ns.Color.Resolve(root.bg or "$border", tokens)
    if r then
        texture:SetColorTexture(r, g, b, a)
    end
    local thickness = Paint.FrameWidth(texture, tokens, root.thickness or "DEFAULT")
    local length = texture.vcl.props.length
    if isVertical(texture) then
        texture:SetWidth(thickness)
        if type(length) == "number" then
            texture:SetHeight(length)
        end
    else
        texture:SetHeight(thickness)
        if type(length) == "number" then
            texture:SetWidth(length)
        end
    end
    texture:SetAlpha(opacityOf(root.opacity, tokens) or 1)
    -- Hidden at width 0, and shown again only when this code hid it: a caller's own Hide stays.
    if thickness <= 0 then
        if texture:IsShown() then
            texture.vcl.hiddenByWidth = true
            texture:Hide()
        end
    elseif texture.vcl.hiddenByWidth then
        texture.vcl.hiddenByWidth = nil
        texture:Show()
    end
end

--- Creates a Separator widget. See the header comment for props.
function VCL.Separator(parent, props)
    props = props or {}
    local texture = parent:CreateTexture(nil, props.layer or "BORDER")
    Widget.Init(texture, "Separator", props, apply)
    texture.vcl.onProps = function(self, changes)
        if changes.orientation ~= nil then
            checkProps(self.vcl.props)
        end
        if changes.layer ~= nil then
            self:SetDrawLayer(changes.layer)
        end
    end
    checkProps(props)
    Widget.Refresh(texture)
    return texture
end
