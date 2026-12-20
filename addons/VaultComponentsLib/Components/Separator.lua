-- Separator: a line between sections (since contract 0.7).
--
--   VCL.Separator(parent, {
--       variant = "default" | "glow" | "gradient",     -- since contract 0.8
--       orientation = "horizontal" | "vertical",
--       length = 200,                                  -- optional; otherwise anchor both ends
--       layer = "BORDER",                              -- draw layer
--       parts = { root = { bg = "$primary", thickness = "thick" } },
--       stops = { { "#000000", 0 }, { "$primary", 0.5 }, { "#000000", 1 } }, -- since 0.8: gradient line
--       on = "$card",                                  -- since 0.8: the surface under the line
--   })
--
-- It is a texture on the parent, not a frame. The color comes from ns.Color.Resolve and is set
-- with SetColorTexture. The thickness is measured as frames are, with Paint.FrameWidth (since
-- contract 0.8): a borderWidth token, a number (physical pixels) or { units = n } (UI units
-- snapped to whole physical pixels). Base uses "DEFAULT", as thick as a frame (ADR-0057). A
-- thickness of 0 ("none") hides the line.
--
-- The glow variant (since contract 0.8) adds a `halo` part: a second texture on the parent, under
-- the line on its draw layer, drawn with the 'edge-glow' texture (a soft band, brightest in the
-- middle, fading at both ends). It is anchored to the line's own corners and reaches `spread`
-- past each side, so it never changes the line's size or anchors, and a texture never takes the
-- mouse. It shows and hides with the line (Show, Hide and SetShown are wrapped). It is static:
-- nothing animates, so reduced motion changes nothing.
--
-- The gradient variant (since contract 0.8, the heading divider) draws the line with a multi-stop
-- gradient along its length: left to right on a horizontal line, top to bottom on a vertical one.
-- The stops are the `stops` prop, else the root part's `stops` (Base: black at 0, $primary at
-- 0.06, $secondary at 0.5, $tertiary at 0.94, black at 1), each { color, position } or
-- { color = ..., position = ... }, positions 0..1 (missing ones spread evenly, as CSS does). A
-- `stops` prop draws the gradient in any variant. When the root's `lightEnds` is "on" (Base's
-- gradient variant) and the mode is light, the first and last stops take the `on` color (the
-- surface the line sits on, default "$background"), so the line still fades out on a light
-- surface. Two stops at 0 and 1 are one SetGradient on the line itself; more are drawn by a
-- gradient canvas (ns.Gradient.Canvas, through Paint.Gradient): one texture per stop-to-stop
-- segment on the parent, one sublevel above the line, which then shows nothing of its own. The
-- pieces show and hide with the line, also after the canvas lays them out again on a resize.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget, Paint = ns.Widget, ns.Paint

local ORIENTATIONS = { horizontal = true, vertical = true }
local VARIANTS = { default = true, glow = true, gradient = true }
local WHITE = "Interface\\Buttons\\WHITE8X8"

-- Texture coordinates for the halo. 'edge-glow' glows across x and runs along y: a vertical line
-- uses it as drawn; a horizontal line turns it a quarter turn (upper left, lower left, upper
-- right, lower right corners).
local COORDS_VERTICAL = { 0, 1, 0, 1 }
local COORDS_HORIZONTAL = { 0, 0, 1, 0, 0, 1, 1, 1 }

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
    local variant = props.variant
    if variant ~= nil and not VARIANTS[variant] then
        ns.Report("VCL.Separator: unknown variant " .. tostring(variant))
    end
    local stops = props.stops
    if stops ~= nil and not ns.GradientStops(stops) then
        ns.Report("VCL.Separator: stops must be a list of { color, position } (positions 0 to 1)")
    end
end

local function isVertical(texture)
    return texture.vcl.props.orientation == "vertical"
end

-- The gradient canvas's pieces show only while the line shows.
local function syncPieces(texture)
    local canvas = texture.vcl.paint.gradientCanvas
    if not canvas then
        return
    end
    local shown = texture:IsShown()
    for i = 1, canvas.used do
        canvas.pieces[i]:SetShown(shown)
    end
end

-- The halo is shown only while the line is shown and the resolved style has a halo part; the
-- gradient's pieces only while the line is shown.
local function syncHalo(texture)
    local halo = texture.vcl.halo
    if halo then
        halo:SetShown(texture.vcl.haloOn == true and texture:IsShown())
    end
    syncPieces(texture)
end

-- Show, Hide and SetShown on the line also show or hide its halo and gradient pieces. Textures do
-- not inherit each other's visibility, so the line's own methods are wrapped, once, when the halo
-- or the gradient canvas is made.
local function wrapVisibility(texture)
    if texture.vcl.wrapped then
        return
    end
    texture.vcl.wrapped = true
    local show, hide, setShown = texture.Show, texture.Hide, texture.SetShown
    function texture:Show()
        show(self)
        syncHalo(self)
    end
    function texture:Hide()
        hide(self)
        syncHalo(self)
    end
    function texture:SetShown(shown)
        setShown(self, shown)
        syncHalo(self)
    end
end

local function drawLayerOf(texture)
    return texture.vcl.props.layer or "BORDER"
end

local function applyHalo(texture, part, root, tokens, thickness)
    local state = texture.vcl
    local path = part and part.texture and ns.Textures.Resolve(part.texture)
    if not path or thickness <= 0 then
        state.haloOn = nil
        syncHalo(texture)
        return
    end
    local halo = state.halo
    if not halo then
        halo = state.parent:CreateTexture(nil, drawLayerOf(texture))
        state.halo = halo
        wrapVisibility(texture)
    end
    halo:SetDrawLayer(drawLayerOf(texture), -1)
    halo:SetTexture(path, "CLAMP", "CLAMP")
    local coords = isVertical(texture) and COORDS_VERTICAL or COORDS_HORIZONTAL
    halo:SetTexCoord(unpack(coords))
    local blend = part.blend
    if blend == nil then
        blend = ns.Style.GetMode() == "light" and "BLEND" or "ADD"
    end
    halo:SetBlendMode(blend)
    local r, g, b, a = ns.Color.Resolve(part.color or root.bg or "$border", tokens)
    if r then
        halo:SetVertexColor(r, g, b, a or 1)
    end
    local spread = ns.Style.Scale(tokens, "space", part.spread or "2") or 0
    halo:ClearAllPoints()
    if isVertical(texture) then
        halo:SetPoint("TOPLEFT", texture, "TOPLEFT", -spread, 0)
        halo:SetPoint("BOTTOMRIGHT", texture, "BOTTOMRIGHT", spread, 0)
    else
        halo:SetPoint("TOPLEFT", texture, "TOPLEFT", 0, spread)
        halo:SetPoint("BOTTOMRIGHT", texture, "BOTTOMRIGHT", 0, -spread)
    end
    local alpha = opacityOf(part.alpha, tokens) or 1
    halo:SetAlpha(alpha * (opacityOf(root.opacity, tokens) or 1))
    state.haloOn = true
    syncHalo(texture)
end

-- The gradient reference for the line, or nil for a plain line: the stops prop, else the root's,
-- with the light-mode end rule. Kept while its inputs are the same, so Gradient.Resolve's cache
-- returns the same model and the canvas skips unchanged work.
local function gradientRef(texture, root)
    local state = texture.vcl
    local source = state.props.stops
    if source == nil or source == false then
        source = root.stops
    end
    local list = source and ns.GradientStops(source)
    if not list or #list < 2 then
        return nil
    end
    local angle = isVertical(texture) and 180 or 90
    local ends = nil
    if root.lightEnds == "on" and ns.Style.GetMode() == "light" then
        ends = state.props.on or "$background"
    end
    local cached = state.gradient
    if cached and cached.source == source and cached.angle == angle and cached.ends == ends then
        return cached.ref
    end
    local stops = {}
    for i, stop in ipairs(list) do
        local color = stop.color
        if ends ~= nil and (i == 1 or i == #list) then
            color = ends
        end
        stops[i] = { color = color, pos = stop.pos }
    end
    local ref = { kind = "linear", angle = angle, stops = stops }
    state.gradient = { source = source, angle = angle, ends = ends, ref = ref }
    return ref
end

-- After the canvas laid its pieces out again (OnSizeChanged): they take the line's opacity, the
-- stand-in under them shows nothing, and they show only while the line does.
local function afterLayout(texture)
    local state = texture.vcl
    local canvas = state.paint.gradientCanvas
    if not canvas or not state.gradientOn then
        return
    end
    if canvas.used > 0 then
        texture:SetVertexColor(1, 1, 1, 0)
        local alpha = state.opacity or 1
        for i = 1, canvas.used do
            canvas.pieces[i]:SetAlpha(alpha)
        end
    end
    syncPieces(texture)
end

-- Draws the line's gradient, or clears it. True when the line shows a gradient.
local function applyGradient(texture, root, tokens)
    local state = texture.vcl
    local ref = gradientRef(texture, root)
    local model = ref and ns.Gradient.Resolve(ref, tokens)
    if not model then
        if state.gradientOn then
            state.gradientOn = nil
            Paint.Gradient(state.paint, texture, nil)
            texture:SetVertexColor(1, 1, 1, 1)
        end
        return false
    end
    if not state.gradientOn then
        state.gradientOn = true
        state.paint.gradientOn = nil
        texture:SetTexture(WHITE)
    end
    local where = Paint.Gradient(state.paint, texture, model)
    if where == "canvas" then
        -- The pieces draw the line; the line itself shows nothing under them.
        texture:SetVertexColor(1, 1, 1, 0)
    end
    local canvas = state.paint.gradientCanvas
    if canvas then
        -- Also when the line had no size yet ("region": a two-color stand-in): the canvas then
        -- draws later, from its OnSizeChanged, and those pieces must follow the line too.
        wrapVisibility(texture)
        if canvas.sizer and not state.sizerHooked then
            state.sizerHooked = true
            canvas.sizer:HookScript("OnSizeChanged", function()
                afterLayout(texture)
            end)
        end
    end
    return true
end

local function apply(texture, resolved)
    local tokens = resolved.tokens
    local root = resolved.parts.root or {}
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
    -- The size first: the gradient canvas measures the line.
    if not applyGradient(texture, root, tokens) then
        local r, g, b, a = ns.Color.Resolve(root.bg or "$border", tokens)
        if r then
            texture:SetColorTexture(r, g, b, a)
        end
    end
    texture.vcl.opacity = opacityOf(root.opacity, tokens) or 1
    texture:SetAlpha(texture.vcl.opacity)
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
    applyHalo(texture, resolved.parts.halo, root, tokens, thickness)
    -- The canvas pieces' opacity follows the line's, and they show only while it does.
    local canvas = texture.vcl.paint.gradientCanvas
    if canvas then
        local alpha = opacityOf(root.opacity, tokens) or 1
        for i = 1, canvas.used do
            canvas.pieces[i]:SetAlpha(alpha)
        end
    end
    syncPieces(texture)
end

--- Creates a Separator widget. See the header comment for props.
function VCL.Separator(parent, props)
    props = props or {}
    local texture = parent:CreateTexture(nil, props.layer or "BORDER")
    Widget.Init(texture, "Separator", props, apply)
    texture.vcl.parent = parent
    -- Paint.Gradient's own state for this line: its canvas and what it drew.
    texture.vcl.paint = {}
    texture.vcl.onProps = function(self, changes)
        if changes.orientation ~= nil or changes.variant ~= nil or changes.stops ~= nil then
            checkProps(self.vcl.props)
        end
        if changes.layer ~= nil then
            self:SetDrawLayer(changes.layer)
            if self.vcl.halo then
                self.vcl.halo:SetDrawLayer(changes.layer, -1)
            end
        end
    end
    checkProps(props)
    Widget.Refresh(texture)
    return texture
end
