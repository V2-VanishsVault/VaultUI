-- Painting resolved parts onto regions: a box (shadow, fill, gradient, layers, mask, border, ring,
-- opacity) and text. The box painter works on our own frames and textures: its skip-unchanged
-- fields (vcl*) are written onto textures this file created. Paint.Gradient is the one gradient
-- primitive, shared with VCL.Paint (Core/Region.lua), and keeps its state in the caller's table.
--
-- How a box is drawn, bottom to top (draw layer, sublevel):
--   shadow   BACKGROUND -8  eight pieces of the soft-shadow texture around the frame (corners shrink
--                           on a frame smaller than 2 * blur, so they never overlap)
--   fill     BACKGROUND -7  a color (SetColorTexture), or a two-stop gradient (SetGradient); with a
--                           `frame`, the frame's color instead (the outer fill)
--   inner    BACKGROUND -6  with a `frame` only: the part's bg or gradient, inset by the frame width
--   gradient BACKGROUND -6+ any other gradient: pieces from Core/Gradient.lua one sublevel above
--                           the texture that shows it (-5 over the inner fill; a mesh uses one
--                           sublevel per layer, up to 0)
--   layers   BACKGROUND 1+  textures above the fill: gloss, bevel, noise, glows, each tinted with
--                           a vertex color and blended with a blend mode (BLEND, ADD, MOD, ...)
--   border   BORDER         four edge textures, physical pixels (hidden while `frame` is set)
--   ring     OVERLAY        four edge textures outside the frame, or one nine-sliced outline
--                           texture ("focus-ring", "field-ring") placed offset + stroke outside
-- A mask (a nine-sliced rounded-rectangle MaskTexture, or for a "full" radius the two pill caps,
-- ADR-0041) clips the fill, the gradient and the layers. Borders and edge rings are not masked
-- and stay square; rounded outlines are the ring textures.
--
-- The web look (since contract 0.8, ADR-0057, docs/plan/web-look.md section 4):
--   frame = { width, color }  a rounded border drawn as two fills: the outer fill in the frame's
--                             color under the outer mask, and an inner texture inset by the width
--                             (Paint.FrameWidth: UI units snapped to whole physical pixels) under
--                             an inner mask: the largest round-<r> at or below radius - width, or
--                             a second pair of pill caps on the inset rectangle. color = false
--                             hides the outer fill. Layers take the inner mask; a layer's
--                             area = "inner" anchors it to the inset rectangle (default "outer").
--   brightness = n            multiplies the RGB of every color set for the part: frame, inner
--                             fill, gradient stops and layer tints (and a text part's color).
--   Paint.ClipTo              clips a texture the caller owns (a ripple) to a box's mask.
--
-- WoW has no shaders, no run-time blur and no overlay blend. ADD only lightens, MOD only darkens,
-- so lighting is a pair of layers (a highlight and a shade texture), see scripts/textures.ts.
-- A layer shows one texture, so a layer's gradient is drawn with SetGradient: a gradient that
-- needs more than two colors on one axis is approximated there (Gradient.Approximate).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Paint = {}
local min, max = math.min, math.max
local SIDES = { "TOP", "BOTTOM", "LEFT", "RIGHT" }

-- Border widths are physical pixels; turn them into UI units for this region so a 1px border is
-- one screen pixel at any UI scale.
local function pixels(region, px)
    if PixelUtil and PixelUtil.ConvertPixelsToUIForRegion then
        return PixelUtil.ConvertPixelsToUIForRegion(px, region)
    end
    return px
end

--- A frame, border, ring or separator width in UI units for `region` (since contract 0.8,
--- ADR-0057). `token` is a borderWidth token name, a number (physical pixels) or { units = n }.
--- A token's value is physical pixels (a number, as before 0.8) or { units = n }: n UI units
--- snapped to whole physical pixels, never fewer than one, so a frame is crisp and even on every
--- side at any UI scale. Without PixelUtil the units are returned as they are. 0 for "none", an
--- unknown token or a width of 0 or less.
function Paint.FrameWidth(region, tokens, token)
    local value = token
    if type(token) ~= "number" and type(token) ~= "table" then
        local widths = tokens and tokens.borderWidth
        value = type(widths) == "table" and token ~= nil and widths[token] or nil
    end
    if type(value) == "number" then
        if value <= 0 then
            return 0
        end
        return pixels(region, value)
    end
    if type(value) ~= "table" or type(value.units) ~= "number" or value.units <= 0 then
        return 0
    end
    local n = value.units
    if not (PixelUtil and PixelUtil.ConvertPixelsToUIForRegion) then
        return n
    end
    local one = ns.Secrets.Number(PixelUtil.ConvertPixelsToUIForRegion(1, region))
    if not one or one <= 0 then
        return n
    end
    local px = max(1, math.floor(n / one + 0.5))
    return pixels(region, px)
end

-- A part's brightness: a plain number above 0, else 1.
local function brightnessOf(value)
    if type(value) == "number" and value > 0 and value == value then
        return value
    end
    return 1
end

-- The frame's size, or nil when it is unknown or its anchoring is secret.
local function frameSize(frame)
    if frame.IsAnchoringSecret then
        local secret = frame:IsAnchoringSecret()
        if ns.Secrets.IsSecret(secret) or secret == true then
            return nil
        end
    end
    local w, h = ns.Secrets.Number(frame:GetWidth()), ns.Secrets.Number(frame:GetHeight())
    if not w or not h or w <= 0 or h <= 0 then
        return nil
    end
    return w, h
end

-- Sets a texture to a color reference with its RGB times `k` (brightness, default 1), skipping
-- the call when nothing changed.
local function setColor(texture, ref, tokens, k)
    k = k or 1
    if texture.vclRef == ref and texture.vclTokens == tokens and texture.vclK == k then
        return
    end
    texture.vclRef, texture.vclTokens, texture.vclK = ref, tokens, k
    local r, g, b, a
    if ref ~= nil and ref ~= false then
        r, g, b, a = ns.Color.Resolve(ref, tokens)
    end
    if r then
        texture:SetColorTexture(r * k, g * k, b * k, a)
        texture:Show()
    else
        texture:Hide()
    end
end

local function edges(frame, layer)
    local set = {}
    for _, side in ipairs(SIDES) do
        set[side] = frame:CreateTexture(nil, layer)
    end
    return set
end

-- Places four edge textures `width` thick, `outset` outside the frame. The side edges sit
-- between the top and bottom ones, so corners never overlap (no double alpha at the corners).
local function placeEdges(set, frame, width, outset)
    local top, bottom, left, right = set.TOP, set.BOTTOM, set.LEFT, set.RIGHT
    top:ClearAllPoints()
    top:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, outset)
    top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", outset, outset)
    top:SetHeight(width)
    bottom:ClearAllPoints()
    bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -outset, -outset)
    bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, -outset)
    bottom:SetHeight(width)
    left:ClearAllPoints()
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, outset - width)
    left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -outset, -outset + width)
    left:SetWidth(width)
    right:ClearAllPoints()
    right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", outset, outset - width)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, -outset + width)
    right:SetWidth(width)
end

local function paintEdges(set, frame, spec, tokens, defaultColor, outset)
    local width = spec and Paint.FrameWidth(frame, tokens, spec.width or "DEFAULT") or 0
    if width <= 0 then
        for _, side in ipairs(SIDES) do
            set[side]:Hide()
        end
        return
    end
    placeEdges(set, frame, width, outset or 0)
    local color = spec.color or defaultColor
    for _, side in ipairs(SIDES) do
        setColor(set[side], color, tokens)
    end
end

local WHITE = "Interface\\Buttons\\WHITE8X8"
-- Stored in a texture's vclRef while it shows a gradient, so the next color paint is never skipped.
local GRADIENT = {}
local TINT_WHITE, TINT_BLACK = { 1, 1, 1, 1 }, { 0, 0, 0, 1 }

local function opacityOf(value, tokens)
    if type(value) == "string" then
        return tokens.opacity and tokens.opacity[value]
    end
    return value
end

-- A space token or a number, in UI units; 0 when unknown.
local function units(tokens, value)
    if value == nil then
        return 0
    end
    return ns.Style.Scale(tokens, "space", value) or 0
end

-- Brightened copies of gradient models: brightened[model][k] (models are cached by
-- Gradient.Resolve, so the copy is stable and Paint.Gradient's skip-unchanged check holds).
local brightened = setmetatable({}, { __mode = "k" })

-- A model with every stop's RGB times k (mesh layers too). The model's own `simple` cache is
-- left behind: the copy builds its own.
local function brighten(model, k)
    if not model or k == 1 then
        return model
    end
    local byK = brightened[model]
    if not byK then
        byK = {}
        brightened[model] = byK
    end
    local out = byK[k]
    if out then
        return out
    end
    out = {}
    for key, value in pairs(model) do
        if key ~= "simple" then
            out[key] = value
        end
    end
    if model.stops then
        out.stops = {}
        for i, s in ipairs(model.stops) do
            out.stops[i] = { s[1] * k, s[2] * k, s[3] * k, s[4], s[5] }
        end
    end
    if model.layers then
        out.layers = {}
        for i, layer in ipairs(model.layers) do
            out.layers[i] = brighten(layer, k)
        end
    end
    byK[k] = out
    return out
end

-- A layer's gradient: any gradient reference, drawn with one SetGradient call (the nearest
-- two-color form when the gradient needs more). False when it does not resolve.
local function applyGradient(texture, ref, tokens, k)
    local model = brighten(ns.Gradient.Resolve(ref, tokens), k or 1)
    if not model then
        return false
    end
    local orientation, minColor, maxColor = ns.Gradient.Simple(model)
    if not orientation then
        orientation, minColor, maxColor = ns.Gradient.Approximate(model)
    end
    texture:SetGradient(orientation, minColor, maxColor)
    return true
end

--- The gradient primitive for a region, shared by widgets and VCL.Paint. `state` is the caller's
--- own table (a box, or VCL.Paint's entry for the region): the canvas and what was drawn live
--- there, never on the region. A gradient one SetGradient call can draw goes on the region
--- itself; any other is drawn by a canvas over the region (textures on the region's parent),
--- clipped by `mask` or the region's rectangle. Returns "region", "canvas" or nil (no gradient).
--- When the canvas cannot measure the region (its size is secret or zero), the region shows the
--- gradient's two-color approximation instead, and the canvas draws once a size is known.
function Paint.Gradient(state, region, model, mask)
    if not model then
        if state.gradientCanvas then
            ns.Gradient.Clear(state.gradientCanvas)
        end
        state.gradientOn = nil
        return nil
    end
    local orientation, minColor, maxColor = ns.Gradient.Simple(model)
    if orientation then
        if state.gradientCanvas then
            ns.Gradient.Clear(state.gradientCanvas)
        end
        if state.gradientOn ~= model then
            region:SetGradient(orientation, minColor, maxColor)
            state.gradientOn = model
        end
        return "region"
    end
    state.gradientOn = nil
    local canvas = state.gradientCanvas
    if not canvas then
        canvas = ns.Gradient.Canvas(region)
        state.gradientCanvas = canvas
    end
    if not ns.Gradient.Draw(canvas, model, mask) then
        region:SetGradient(ns.Gradient.Approximate(model))
        return "region"
    end
    return "canvas"
end

-- A fill texture: a gradient when the part has one, else a color. A gradient one texture can draw
-- goes on the texture; any other is drawn above it, and the texture shows the part's bg below it
-- (as a CSS background-color under a background-image). `state` holds the gradient canvas for
-- this texture (the box for the fill, box.innerState for the inner fill). Skips unchanged paints.
local function setFill(state, texture, ref, gradientRef, tokens, mask, k)
    local model = gradientRef and brighten(ns.Gradient.Resolve(gradientRef, tokens), k) or nil
    if model and ns.Gradient.Simple(model) then
        if texture.vclRef ~= GRADIENT then
            texture.vclRef, texture.vclTokens = GRADIENT, nil
            texture:SetTexture(WHITE)
            state.gradientOn = nil
        end
        Paint.Gradient(state, texture, model, mask)
        texture:Show()
        return
    end
    if texture.vclRef == GRADIENT then
        -- Leaving gradient mode: clear the gradient's vertex colors; vclRef is still GRADIENT, so
        -- setColor below always paints.
        texture:SetVertexColor(1, 1, 1, 1)
        state.gradientOn = nil
    end
    setColor(texture, ref, tokens, k)
    Paint.Gradient(state, texture, model, mask)
end

-- Hides a fill texture and its canvas, so the next setFill paints it again.
local function hideFill(state, texture)
    Paint.Gradient(state, texture, nil)
    if texture.vclRef == GRADIENT then
        texture:SetVertexColor(1, 1, 1, 1)
    end
    texture.vclRef, texture.vclTokens, texture.vclK = nil, nil, nil
    state.gradientOn = nil
    texture:Hide()
end

-- Adds `mask` (a MaskTexture or a group of them) to a texture, or removes its mask when nil,
-- skipping when nothing changed.
local function attachMask(texture, mask)
    if texture.vclMask == mask then
        return
    end
    ns.Textures.SwapMask(texture, texture.vclMask, mask)
    texture.vclMask = mask
end

-- Pills (ADR-0041). A "full" radius is not a sliced texture: sliced corners on a mask drew an
-- ellipse in game. It is two masks, one cap on each end of the long side, each half the short
-- side deep and the short side long. A cap's flat edge is solid and its wrap along the long side
-- is CLAMP, so it clips nothing past that edge; across, CLAMPTOBLACKADDITIVE clears what lies
-- beyond the frame. Every masked texture takes both caps, and their overlap is the pill: exact
-- at any size, a circle when the frame is square. A frame taller than wide gets the top and
-- bottom caps. The caps follow the frame's size through the box's sizer.
local PILL = {
    wide = { "pill-left", "pill-right", "CLAMP", "CLAMPTOBLACKADDITIVE" },
    tall = { "pill-top", "pill-bottom", "CLAMPTOBLACKADDITIVE", "CLAMP" },
}

-- Lays a pair of caps on the frame's rectangle inset by `inset` on every side (0: the frame; a
-- frame width: the inner rectangle of a framed part, since contract 0.8).
local function placeCaps(caps, frame, inset)
    local w, h = frameSize(frame)
    if not w then
        return
    end
    w, h = w - 2 * inset, h - 2 * inset
    if w <= 0 or h <= 0 then
        return
    end
    local shape = w >= h and "wide" or "tall"
    local depth = (shape == "wide" and h or w) / 2
    if caps.shape ~= shape then
        caps.shape = shape
        local spec = PILL[shape]
        caps[1]:SetTexture(ns.Textures.Path(spec[1]), spec[3], spec[4])
        caps[2]:SetTexture(ns.Textures.Path(spec[2]), spec[3], spec[4])
        caps.depth = nil
    end
    if caps.depth == depth and caps.inset == inset then
        return
    end
    caps.depth, caps.inset = depth, inset
    local a, b = caps[1], caps[2]
    local i = inset
    a:ClearAllPoints()
    b:ClearAllPoints()
    if shape == "wide" then
        a:SetPoint("TOPLEFT", frame, "TOPLEFT", i, -i)
        a:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", i, i)
        a:SetWidth(depth)
        b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -i, -i)
        b:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -i, i)
        b:SetWidth(depth)
    else
        a:SetPoint("TOPLEFT", frame, "TOPLEFT", i, -i)
        a:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -i, -i)
        a:SetHeight(depth)
        b:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", i, i)
        b:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -i, i)
        b:SetHeight(depth)
    end
end

-- The outer caps on the frame, and a framed part's inner caps on its inset rectangle.
local function placePill(box)
    if box.pill and box.pillOn then
        placeCaps(box.pill, box.frame, 0)
    end
    if box.innerPill and box.innerPillOn then
        placeCaps(box.innerPill, box.frame, box.frameWidth or 0)
    end
end

local placeShadow

-- One frame of ours on the box's frame whose OnSizeChanged lays out what depends on the size:
-- the shadow pieces and the pill caps. No regions, no mouse: it draws and blocks nothing.
local function ensureSizer(box)
    if box.sizer then
        return
    end
    local sizer = CreateFrame("Frame", nil, box.frame)
    sizer:SetAllPoints(box.frame)
    sizer:SetScript("OnSizeChanged", function()
        placeShadow(box)
        placePill(box)
    end)
    box.sizer = sizer
    box.shadowSizer = sizer
end

-- The pill's two caps as a mask group, created on first use.
local function pillFor(box)
    local caps = box.pill
    if not caps then
        local frame = box.frame
        caps = { frame:CreateMaskTexture(), frame:CreateMaskTexture(), vclGroup = true }
        box.pill = caps
    end
    box.pillOn = true
    ensureSizer(box)
    placePill(box)
    return caps
end

-- The corner radius a part's mask asks for, in UI units, or nil (no mask).
local function maskRadius(part, tokens)
    local want = part.mask
    if want == nil or want == false then
        return nil
    end
    local radius = want == true and part.radius or want
    return ns.Style.Scale(tokens, "radius", radius)
end

-- A framed part's inner mask (since contract 0.8): a second pair of pill caps on the inset
-- rectangle for a "full" radius, else the largest round-<r> at or below radius - fw, nine-sliced
-- and anchored to the inset rectangle. When the inner corner is too small for any round texture,
-- the outer mask clips the inner textures instead. nil when the part has no mask.
local function innerMaskFor(box, part, tokens, fw, outer)
    box.innerPillOn = nil
    local px = maskRadius(part, tokens)
    if type(px) ~= "number" or px <= 0 then
        return nil
    end
    local frame = box.frame
    if px >= ns.Textures.FULL then
        local caps = box.innerPill
        if not caps then
            caps = { frame:CreateMaskTexture(), frame:CreateMaskTexture(), vclGroup = true }
            box.innerPill = caps
        end
        box.innerPillOn = true
        ensureSizer(box)
        placeCaps(caps, frame, fw)
        return caps
    end
    local name = ns.Textures.RoundAtOrBelow(px - fw)
    if not name then
        return outer
    end
    local mask = box.innerMask
    if not mask then
        mask = frame:CreateMaskTexture()
        box.innerMask = mask
    end
    if mask.vclInset ~= fw then
        mask.vclInset = fw
        mask:ClearAllPoints()
        mask:SetPoint("TOPLEFT", frame, "TOPLEFT", fw, -fw)
        mask:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -fw, fw)
    end
    if mask.vclName ~= name then
        mask.vclName = name
        mask:SetTexture(ns.Textures.Path(name), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        local m = ns.Textures.Info(name).slice or 0
        mask:SetTextureSliceMargins(m, m, m, m)
    end
    return mask
end

-- The box's mask for a part, or nil. part.mask = true uses the part's radius; a radius token or
-- a number names its own. "full" (9999 or more) gives the pill's caps; any other radius the
-- nearest round-<r> texture, nine-sliced.
local function maskFor(box, part, tokens)
    box.pillOn = nil
    local px = maskRadius(part, tokens)
    if px == nil then
        return nil
    end
    if type(px) == "number" and px >= ns.Textures.FULL then
        return pillFor(box)
    end
    local name = ns.Textures.Round(px)
    if not name then
        return nil
    end
    local mask = box.mask
    if not mask then
        mask = box.frame:CreateMaskTexture()
        mask:SetAllPoints(box.frame)
        box.mask = mask
    end
    if mask.vclName ~= name then
        mask.vclName = name
        mask:SetTexture(ns.Textures.Path(name), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        local m = ns.Textures.Info(name).slice or 0
        mask:SetTextureSliceMargins(m, m, m, m)
    end
    return mask
end

local function sliceMargins(spec, info)
    local m = spec.slice
    if m == nil and info then
        m = info.slice
    end
    if m == nil or m == false then
        return nil
    end
    if type(m) == "number" then
        return m, m, m, m
    end
    return m[1] or 0, m[2] or 0, m[3] or 0, m[4] or 0
end

-- Paints one layer spec onto its texture. Layer specs come from resolved (cached) parts, so the
-- same spec table, tokens, brightness `k` and inner inset `fw` mean nothing changed. A layer with
-- area = "inner" (since contract 0.8) is anchored to the frame's rectangle inset by `fw` (a framed
-- part's inner rectangle), before its own inset.
local function paintLayer(frame, texture, spec, tokens, index, k, fw)
    local area = spec.area == "inner" and fw or 0
    if texture.vclSpec == spec and texture.vclTokens == tokens and texture.vclK == k and texture.vclArea == area then
        return
    end
    texture.vclSpec, texture.vclTokens, texture.vclK, texture.vclArea = spec, tokens, k, area
    local info = spec.texture and ns.Textures.Info(spec.texture)
    local path = WHITE
    if spec.texture ~= nil then
        path = ns.Textures.Resolve(spec.texture)
    end
    if not path then
        texture:Hide()
        return
    end
    local tile = spec.tile
    local tileH, tileV = tile == true or tile == "H", tile == true or tile == "V"
    texture:SetTexture(path, tileH and "REPEAT" or "CLAMP", tileV and "REPEAT" or "CLAMP")
    texture:SetHorizTile(tileH)
    texture:SetVertTile(tileV)
    texture:SetDrawLayer(spec.drawLayer or "BACKGROUND", spec.subLevel or math.min(index, 7))
    local l, t, r, b = sliceMargins(spec, info)
    if l then
        texture:SetTextureSliceMargins(l, t, r, b)
        texture:SetTextureSliceMode(spec.sliceMode == "tiled" and 1 or 0)
    elseif texture.vclSliced then
        texture:SetTextureSliceMargins(0, 0, 0, 0)
    end
    texture.vclSliced = l ~= nil
    local coords = spec.coords
    if coords then
        texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
    else
        texture:SetTexCoord(0, 1, 0, 1)
    end
    local blend = spec.blend or (info and ns.Textures.BLEND[info.kind]) or "BLEND"
    texture:SetBlendMode(blend)
    texture:SetDesaturation(spec.desaturate or 0)
    texture:SetRotation(spec.rotation or 0)
    texture:SetVertexColor(1, 1, 1, 1)
    if spec.gradient ~= nil and spec.gradient ~= false then
        applyGradient(texture, spec.gradient, tokens, k)
    else
        -- Shade textures darken when tinted black with BLEND; with MOD they keep their own gray.
        local default = (info and info.kind == "shade" and blend ~= "MOD") and TINT_BLACK or TINT_WHITE
        local cr, cg, cb, ca = ns.Color.Resolve(spec.color or default, tokens)
        if cr then
            texture:SetVertexColor(cr * k, cg * k, cb * k, ca)
        end
    end
    texture:SetAlpha(opacityOf(spec.alpha, tokens) or 1)
    local inset = spec.inset
    local il, it, ir, ib
    if type(inset) == "table" then
        il, it, ir, ib =
            units(tokens, inset[1]), units(tokens, inset[2]), units(tokens, inset[3]), units(tokens, inset[4])
    else
        il = units(tokens, inset)
        it, ir, ib = il, il, il
    end
    texture:ClearAllPoints()
    texture:SetPoint("TOPLEFT", frame, "TOPLEFT", il + area, -(it + area))
    texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -(ir + area), ib + area)
    texture:Show()
end

--- Paints a list of layer specs above a box's fill, reusing its layer textures. Extra textures
--- from an earlier, longer list are hidden. `mask` clips every layer whose `masked` is not false.
--- `k` is the part's brightness (default 1) and `fw` its frame width (default 0), which
--- area = "inner" layers are inset by (both since contract 0.8).
function Paint.ApplyLayers(box, layers, tokens, mask, k, fw)
    k, fw = k or 1, fw or 0
    box.layers = box.layers or {}
    local count = type(layers) == "table" and #layers or 0
    for i = 1, count do
        local texture = box.layers[i]
        if not texture then
            texture = box.frame:CreateTexture(nil, "BACKGROUND")
            box.layers[i] = texture
        end
        local spec = layers[i]
        paintLayer(box.frame, texture, spec, tokens, i, k, fw)
        attachMask(texture, spec.masked ~= false and mask or nil)
    end
    for i = count + 1, #box.layers do
        local texture = box.layers[i]
        if texture.vclSpec ~= false then
            texture.vclSpec = false
            texture:Hide()
        end
    end
end

-- The eight shadow pieces: four corners (point, x sign, y sign) and four edges.
local CORNERS = {
    { "TOPLEFT", -1, 1 },
    { "TOPRIGHT", 1, 1 },
    { "BOTTOMLEFT", -1, -1 },
    { "BOTTOMRIGHT", 1, -1 },
}
-- edge name, from corner and its point, to corner and its point
local EDGES = {
    { "TOP", "TOPLEFT", "TOPRIGHT", "TOPRIGHT", "BOTTOMLEFT" },
    { "BOTTOM", "BOTTOMLEFT", "TOPRIGHT", "BOTTOMRIGHT", "BOTTOMLEFT" },
    { "LEFT", "TOPLEFT", "BOTTOMLEFT", "BOTTOMLEFT", "TOPRIGHT" },
    { "RIGHT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT", "TOPRIGHT" },
}

--- The numbers of a shadow spec: a token preset ("surface", "floating") with any field overridden.
--- Returns offsetX, offsetY (down is positive, as in CSS), blur, spread and the color reference.
--- A preset's color is its mode's `$shadow-<preset>` token (ADR-0042): V2's own color in light
--- mode, `$shadow` in dark mode, so the shadow follows VCL.SetMode with the rest of the tokens.
function Paint.ShadowGeometry(spec, tokens)
    local token = spec.preset and tokens.shadow and tokens.shadow[spec.preset] or {}
    local function field(key)
        local value = spec[key]
        if value == nil then
            value = token[key]
        end
        return value
    end
    return units(tokens, field("offsetX")),
        units(tokens, field("offsetY")),
        units(tokens, field("blur")),
        units(tokens, field("spread")),
        field("color") or "$shadow"
end

-- Places the shadow pieces for box.shadowGeometry and the frame's current size. Each corner
-- reaches `blur` outside the shadow box's corner and `inner` inside it: inner is blur, or half
-- the shadow box's side when that side is shorter than 2 * blur, so opposite corners meet instead
-- of overlapping (no double alpha) and the edges between them shrink to nothing instead of
-- turning inside out. Texcoords follow: the soft-shadow texture's box edge is at 0.25, and 0.25
-- of the texture spans `blur` units.
placeShadow = function(box)
    local g, pieces = box.shadowGeometry, box.shadow
    if not g or not pieces then
        return
    end
    local frame = box.frame
    local ox, oy, blur, spread = g[1], g[2], g[3], g[4]
    local innerX, innerY = blur, blur
    local w, h = frameSize(frame)
    if w then
        innerX = max(0, min(blur, (w + 2 * spread) / 2))
        innerY = max(0, min(blur, (h + 2 * spread) / 2))
    end
    local reachX, reachY = 0.25 + 0.25 * innerX / blur, 0.25 + 0.25 * innerY / blur
    for _, c in ipairs(CORNERS) do
        local texture = pieces[c[1]]
        local sx, sy = c[2], c[3]
        texture:ClearAllPoints()
        texture:SetPoint(c[1], frame, c[1], sx * (spread + blur) + ox, sy * (spread + blur) - oy)
        texture:SetSize(blur + innerX, blur + innerY)
        local left, right = 0, reachX
        if sx > 0 then
            left, right = 1 - reachX, 1
        end
        local top, bottom = 0, reachY
        if sy < 0 then
            top, bottom = 1 - reachY, 1
        end
        texture:SetTexCoord(left, right, top, bottom)
    end
    pieces.TOP:SetTexCoord(0.5, 0.5, 0, reachY)
    pieces.BOTTOM:SetTexCoord(0.5, 0.5, 1 - reachY, 1)
    pieces.LEFT:SetTexCoord(0, reachX, 0.5, 0.5)
    pieces.RIGHT:SetTexCoord(1 - reachX, 1, 0.5, 0.5)
end

-- A drop shadow from the soft-shadow texture, cut into four corners and four edges between them,
-- so blur maps exactly to UI units at any size. The middle is left out: CSS draws no shadow under
-- the box either. A small frame of ours on the box's frame lays the pieces out again when its size
-- changes (small frames shrink the corners, see placeShadow).
local function paintShadow(box, spec, tokens)
    if type(spec) ~= "table" or (spec.preset == nil and next(spec) == nil) then
        spec = nil
    end
    if box.shadowSpec == (spec or false) and box.shadowTokens == tokens then
        return
    end
    box.shadowSpec, box.shadowTokens = spec or false, tokens
    local pieces = box.shadow
    if not spec then
        box.shadowGeometry = nil
        if pieces then
            for _, texture in pairs(pieces) do
                texture:Hide()
            end
        end
        return
    end
    local frame = box.frame
    if not pieces then
        pieces = {}
        local path = ns.Textures.Path("soft-shadow") or WHITE
        for _, c in ipairs(CORNERS) do
            local texture = frame:CreateTexture(nil, "BACKGROUND")
            texture:SetTexture(path)
            texture:SetDrawLayer("BACKGROUND", -8)
            pieces[c[1]] = texture
        end
        for _, e in ipairs(EDGES) do
            local texture = frame:CreateTexture(nil, "BACKGROUND")
            texture:SetTexture(path)
            texture:SetDrawLayer("BACKGROUND", -8)
            texture:SetPoint("TOPLEFT", pieces[e[2]], e[3])
            texture:SetPoint("BOTTOMRIGHT", pieces[e[4]], e[5])
            pieces[e[1]] = texture
        end
        box.shadow = pieces
        ensureSizer(box)
    end
    local ox, oy, blur, spread, ref = Paint.ShadowGeometry(spec, tokens)
    if blur < 0.5 then
        blur = 0.5
    end
    box.shadowGeometry = { ox, oy, blur, spread }
    placeShadow(box)
    local r, g, b, a = ns.Color.Resolve(ref, tokens)
    for _, texture in pairs(pieces) do
        if r then
            texture:SetVertexColor(r, g, b, a)
            texture:Show()
        else
            texture:Hide()
        end
    end
end

--- Creates the regions a box part needs on `frame`. Call once per frame. Layers, the mask and the
--- shadow are created the first time a part asks for them.
function Paint.Box(frame)
    local box = { frame = frame, layers = {}, innerState = {} }
    box.fill = frame:CreateTexture(nil, "BACKGROUND")
    box.fill:SetDrawLayer("BACKGROUND", -7)
    box.fill:SetAllPoints(frame)
    box.border = edges(frame, "BORDER")
    return box
end

-- The inner fill of a framed part, created on first use and anchored `fw` inside the frame.
local function innerFor(box, fw)
    local inner = box.inner
    if not inner then
        inner = box.frame:CreateTexture(nil, "BACKGROUND")
        inner:SetDrawLayer("BACKGROUND", -6)
        box.inner = inner
    end
    if box.innerInset ~= fw then
        box.innerInset = fw
        local frame = box.frame
        inner:ClearAllPoints()
        inner:SetPoint("TOPLEFT", frame, "TOPLEFT", fw, -fw)
        inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -fw, fw)
    end
    return inner
end

local function hideEdges(set)
    if set then
        for _, side in ipairs(SIDES) do
            set[side]:Hide()
        end
    end
end

-- The ring: one nine-sliced outline texture when ring.texture names one (since contract 0.8),
-- placed offset + the texture's stroke outside the frame and never masked; else four edge
-- textures, ring.width (default 2 physical pixels) thick, `offset` outside the frame.
local function paintRing(box, ring, tokens)
    local frame = box.frame
    local name = type(ring) == "table" and ring.texture or nil
    local texture = box.ringTexture
    if not name then
        if texture and texture.vclName then
            texture.vclName, texture.vclColor, texture.vclTokens = nil, nil, nil
            texture:Hide()
        end
        if type(ring) ~= "table" then
            hideEdges(box.ring)
            return
        end
        box.ring = box.ring or edges(frame, "OVERLAY")
        local width = Paint.FrameWidth(frame, tokens, ring.width or 2)
        if width <= 0 then
            hideEdges(box.ring)
            return
        end
        placeEdges(box.ring, frame, width, (ring.offset or 0) + width)
        for _, side in ipairs(SIDES) do
            setColor(box.ring[side], ring.color or "$ring", tokens)
        end
        return
    end
    hideEdges(box.ring)
    if not texture then
        texture = frame:CreateTexture(nil, "OVERLAY")
        box.ringTexture = texture
    end
    if texture.vclName ~= name then
        local path = ns.Textures.Resolve(name)
        if not path then
            texture.vclName = nil
            texture:Hide()
            return
        end
        texture.vclName = name
        texture:SetTexture(path)
        local m = ns.Textures.Info(name)
        m = m and m.slice
        if m then
            texture:SetTextureSliceMargins(m, m, m, m)
            texture:SetTextureSliceMode(0)
        else
            texture:SetTextureSliceMargins(0, 0, 0, 0)
        end
        texture.vclOutset = nil
    end
    local outset = (ring.offset or 0) + (ns.Textures.Stroke(name) or 0)
    if texture.vclOutset ~= outset then
        texture.vclOutset = outset
        texture:ClearAllPoints()
        texture:SetPoint("TOPLEFT", frame, "TOPLEFT", -outset, outset)
        texture:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", outset, -outset)
    end
    local color = ring.color or "$ring"
    if texture.vclColor ~= color or texture.vclTokens ~= tokens then
        texture.vclColor, texture.vclTokens = color, tokens
        local r, g, b, a = ns.Color.Resolve(color, tokens)
        if not r then
            texture:Hide()
            return
        end
        texture:SetVertexColor(r, g, b, a)
    end
    texture:Show()
end

--- Paints a resolved box part: shadow, frame, bg (or gradient), masks, layers, border, ring,
--- opacity. Since contract 0.8 a part with `frame` gets an outer fill in the frame's color and an
--- inner fill inset by Paint.FrameWidth under an inner mask, and `brightness` scales its colors.
--- A framed part's `border` table sets the frame's width and color instead of drawing edges, so
--- every framed component honours the `border` host prop.
function Paint.ApplyBox(box, part, tokens)
    local frame = box.frame
    local k = brightnessOf(part.brightness)
    paintShadow(box, part.shadow, tokens)
    local mask = maskFor(box, part, tokens)
    local spec = part.frame
    local fw = 0
    local frameColor
    if type(spec) == "table" then
        -- A framed part's `border` (the host's border prop, or a parts border) sets the frame's
        -- width and color, field by field: a framed part draws no separate border.
        local border = part.border
        local width, color = spec.width, spec.color
        if type(border) == "table" then
            if border.width ~= nil then
                width = border.width
            end
            if border.color ~= nil then
                color = border.color
            end
        end
        fw = Paint.FrameWidth(frame, tokens, width or "DEFAULT")
        frameColor = color
    end
    box.frameWidth = fw
    local clip = mask
    if fw > 0 then
        local inner = innerFor(box, fw)
        clip = innerMaskFor(box, part, tokens, fw, mask)
        local color = frameColor
        if color == nil then
            color = "$border"
        end
        setFill(box, box.fill, color, nil, tokens, mask, k)
        attachMask(box.fill, mask)
        setFill(box.innerState, inner, part.bg, part.gradient, tokens, clip, k)
        attachMask(inner, clip)
        hideEdges(box.border)
        box.innerOn = true
    else
        box.innerPillOn = nil
        if box.innerOn then
            box.innerOn = nil
            hideFill(box.innerState, box.inner)
            attachMask(box.inner, nil)
        end
        setFill(box, box.fill, part.bg, part.gradient, tokens, mask, k)
        attachMask(box.fill, mask)
        paintEdges(box.border, frame, part.border, tokens, "$border", 0)
    end
    box.outerMask, box.innerClip = mask, clip
    Paint.ApplyLayers(box, part.layers, tokens, clip, k, fw)
    paintRing(box, part.ring, tokens)
    local opacity = part.opacity
    if type(opacity) == "string" then
        opacity = tokens.opacity and tokens.opacity[opacity]
    end
    frame:SetAlpha(opacity or 1)
end

--- Clips a texture the caller owns (a button's ripple) to a box's inner mask (`which` "inner",
--- the default: a framed part's inner mask, else its mask) or its outer mask ("outer"), as the
--- box was last painted; no mask when the part has none. Call it again after the part's radius
--- or frame changes. Returns the mask (a MaskTexture or a pill's group) or nil. Internal; since
--- contract 0.8.
function Paint.ClipTo(box, texture, which)
    local mask
    if which == "outer" then
        mask = box.outerMask
    else
        mask = box.innerClip
    end
    attachMask(texture, mask)
    return mask
end

-- The font token names (since contract 0.8). A part's `font` that is one of these reads the
-- tokens; anything else is a font file path.
local FONT_TOKENS = { sans = true, sansBold = true, mono = true, condensed = true, display = true }

--- The font file and size scale for a part's `font` (a token name, default "sans", or a path).
--- A token's value is a family key (VCL.Fonts.Path, bold for sansBold), "game"
--- (STANDARD_TEXT_FONT) or a path; a path holds a slash, a family key never does. An unknown,
--- disabled or unusable family falls back to STANDARD_TEXT_FONT at scale 1.
function Paint.ResolveFont(name, tokens)
    name = name or "sans"
    local value
    if FONT_TOKENS[name] then
        local fonts = tokens and tokens.font
        value = type(fonts) == "table" and fonts[name] or "game"
    else
        value = name
    end
    if type(value) ~= "string" or value == "game" or value == "" then
        return STANDARD_TEXT_FONT, 1
    end
    if string.find(value, "[\\/]") then
        return value, 1
    end
    if ns.Fonts then
        local path, scale = ns.Fonts.Path(value, name == "sansBold")
        return path, scale or 1
    end
    return STANDARD_TEXT_FONT, 1
end

local failedFonts = {} -- failedFonts[path] = true: reported once per session

-- A font that fails while the player logs in can load a moment later (seen on Forever 1.60.1
-- build 71542: Atkinson failed once at login, and the same SetFont returned true after it;
-- ADR-0061). So a failed font string shows the game font, waits in `pendingFonts` and is tried
-- again after each of RETRY_DELAYS seconds. Only a font that still fails then is reported.
-- Weak keys: a font string that is thrown away does not stay here.
local pendingFonts = setmetatable({}, { __mode = "k" }) -- [target] = { font, size, flags, tries }
local RETRY_DELAYS = { 1, 2, 4, 8 }
local retryStep = 0 -- which RETRY_DELAYS entry the next retry uses; 0 while none is scheduled

local function reportFont(font)
    if not failedFonts[font] then
        failedFonts[font] = true
        ns.Report("VaultComponentsLib: could not load font " .. tostring(font) .. "; using the game font")
    end
end

local function trySetFont(target, font, size, flags)
    local ok, result = pcall(target.SetFont, target, font, size, flags)
    return ok and result ~= false
end

-- First use: the first time a font is set in a session, SetFont can succeed while the glyphs are
-- not ready yet, and the text draws empty until it is painted again (Forever 1.60.1 build 71542,
-- a fresh client start: the selected nav tab in sansBold showed no label on the first /vui). So
-- every font string that takes a font during its first use joins a batch, and one shared timer,
-- FIRST_USE_DELAY seconds later, sets the font again on each and re-sets its text. Only the first
-- batch per font, never every paint. VCL.Fonts also warms each registered file at login
-- (Core/Fonts.lua, at one size); this covers whatever the warm-up did not.
--
-- A font here is the key (path, size, flags), not the path alone (since contract 0.8, amended
-- 2026-12-19): the client appears to load glyphs per size, and the nav labels that were not
-- selected drew empty when their path had already been used at another size. Each key batches
-- once per session, so the set of keys is bounded by the sizes and flags in use.
--
-- A font string that is hidden when its batch runs (a window builds its pages before it shows)
-- waits in `firstUseHidden` and is repainted at the first poll after it shows: polls every
-- FIRST_USE_POLL seconds, at most FIRST_USE_POLLS of them after the last font string joined the
-- wait, then the rest are dropped. A font string painted with another font since is dropped too.
local FIRST_USE_DELAY = 0.5
local FIRST_USE_POLL = 1
local FIRST_USE_POLLS = 60
local currentKey = setmetatable({}, { __mode = "k" }) -- [target] = the key its last paint asked for
local firstUse = {} -- firstUse[key] = "batch" while its first batch waits, then "done"
local firstUseBatch = setmetatable({}, { __mode = "k" }) -- [target] = { key, font, size, flags }
local firstUseHidden = setmetatable({}, { __mode = "k" }) -- [target] = want, waiting to be shown
local firstUseScheduled = false
local hiddenPolls = 0 -- polls run since a font string last joined the wait
local hiddenScheduled = false
local scheduleRetry -- defined with the retry below

-- The first-use key of a font: path, size and flags.
local function fontKey(font, size, flags)
    return tostring(font) .. "\031" .. tostring(size) .. "\031" .. tostring(flags or "")
end

-- True only when the target says plainly that it is not visible. No IsVisible, an error or a
-- secret answer counts as visible, so the repaint runs as before.
local function isHidden(target)
    if not target.IsVisible then
        return false
    end
    local ok, visible = pcall(target.IsVisible, target)
    if not ok or ns.Secrets.IsSecret(visible) then
        return false
    end
    return not visible
end

-- Sets the font again on one target and re-sets its text, unless it was painted with another
-- font since (or waits for a retry of one).
local function repaintOne(target, want)
    if currentKey[target] ~= want.key then
        return
    end
    if trySetFont(target, want.font, want.size, want.flags) then
        -- Re-set the text so the client lays it out with the loaded glyphs. Only on a font
        -- string (an EditBox would fire OnTextChanged), and never a secret: its font only.
        -- The secret check comes before any comparison (ADR-0016).
        if target.GetObjectType and target:GetObjectType() == "FontString" then
            local got, text = pcall(target.GetText, target)
            if got and not ns.Secrets.IsSecret(text) and type(text) == "string" and text ~= "" then
                pcall(target.SetText, target, "")
                pcall(target.SetText, target, text)
            end
        end
    else
        -- A refused SetFont may have left the font string in any state: the game font, then
        -- the ADR-0061 retry (no new entry is added to firstUseBatch here).
        pcall(target.SetFont, target, STANDARD_TEXT_FONT, want.size, want.flags)
        if not failedFonts[want.font] then
            pendingFonts[target] = { font = want.font, size = want.size, flags = want.flags, tries = 0 }
        end
    end
end

local pollHidden

local function scheduleHiddenPoll()
    if hiddenScheduled or not next(firstUseHidden) then
        return
    end
    hiddenScheduled = true
    C_Timer.After(FIRST_USE_POLL, pollHidden)
end

pollHidden = function()
    hiddenScheduled = false
    hiddenPolls = hiddenPolls + 1
    for target, want in pairs(firstUseHidden) do
        if currentKey[target] ~= want.key then
            firstUseHidden[target] = nil
        elseif not isHidden(target) then
            firstUseHidden[target] = nil
            repaintOne(target, want)
        end
    end
    if hiddenPolls >= FIRST_USE_POLLS then
        for target in pairs(firstUseHidden) do
            firstUseHidden[target] = nil
        end
    end
    if scheduleRetry then
        scheduleRetry()
    end
    scheduleHiddenPoll()
end

local function repaintFirstUse()
    firstUseScheduled = false
    local waiting = false
    for target, want in pairs(firstUseBatch) do
        firstUseBatch[target] = nil
        if currentKey[target] == want.key then
            if isHidden(target) then
                firstUseHidden[target] = want
                waiting = true
            else
                repaintOne(target, want)
            end
        end
    end
    if waiting then
        hiddenPolls = 0
        scheduleHiddenPoll()
    end
    if scheduleRetry then
        scheduleRetry()
    end
    for key, state in pairs(firstUse) do
        if state == "batch" then
            firstUse[key] = "done"
        end
    end
end

-- Called after every SetFont that took: joins the key's first-use batch while it is open.
local function noteFontSet(target, font, size, flags)
    local key = fontKey(font, size, flags)
    currentKey[target] = key
    local state = firstUse[key]
    if state == "done" or font == STANDARD_TEXT_FONT then
        return
    end
    if not (C_Timer and C_Timer.After) then
        firstUse[key] = "done"
        return
    end
    firstUse[key] = "batch"
    local want = firstUseBatch[target]
    if want then
        want.key, want.font, want.size, want.flags = key, font, size, flags
    else
        firstUseBatch[target] = { key = key, font = font, size = size, flags = flags }
    end
    if not firstUseScheduled then
        firstUseScheduled = true
        C_Timer.After(FIRST_USE_DELAY, repaintFirstUse)
    end
end

local retryFonts

scheduleRetry = function()
    if retryStep > 0 or not next(pendingFonts) then
        return
    end
    if not (C_Timer and C_Timer.After) then
        -- No timer: report at once, as before the retry existed.
        for target, want in pairs(pendingFonts) do
            pendingFonts[target] = nil
            reportFont(want.font)
        end
        return
    end
    retryStep = 1
    C_Timer.After(RETRY_DELAYS[1], retryFonts)
end

retryFonts = function()
    for target, want in pairs(pendingFonts) do
        want.tries = want.tries + 1
        if trySetFont(target, want.font, want.size, want.flags) then
            pendingFonts[target] = nil
            noteFontSet(target, want.font, want.size, want.flags)
        else
            -- A refused SetFont may have left the font string in any state: the game font again.
            pcall(target.SetFont, target, STANDARD_TEXT_FONT, want.size, want.flags)
            if want.tries >= #RETRY_DELAYS then
                pendingFonts[target] = nil
                reportFont(want.font)
            end
        end
    end
    if next(pendingFonts) then
        retryStep = math.min(retryStep + 1, #RETRY_DELAYS)
        C_Timer.After(RETRY_DELAYS[retryStep], retryFonts)
    else
        retryStep = 0
    end
end

-- SetFont under pcall (contract 0.8 rule): when it throws or returns false, the game font is set
-- instead. The font is tried again a few times (above) and reported once per session only when
-- every try fails. A later paint of the same font string replaces or clears its pending retry.
local function setFont(target, font, size, flags)
    if trySetFont(target, font, size, flags) then
        pendingFonts[target] = nil
        noteFontSet(target, font, size, flags)
        return true
    end
    currentKey[target] = fontKey(font, size, flags)
    pcall(target.SetFont, target, STANDARD_TEXT_FONT, size, flags)
    if failedFonts[font] then
        pendingFonts[target] = nil
        return false
    end
    pendingFonts[target] = { font = font, size = size, flags = flags, tries = 0 }
    scheduleRetry()
    return false
end

--- Paints a resolved text part on a FontString (or another text target, such as an EditBox).
--- `inherited` is the parent part's fg color. The part's `brightness` multiplies its RGB.
function Paint.ApplyText(fontString, part, tokens, inherited)
    -- "base" (12 units at 12 units per rem) is WoW's standard body text size.
    local fontSize = part.fontSize or "base"
    local size = ns.Style.Scale(tokens, "fontSize", fontSize) or 12
    local font, scale = Paint.ResolveFont(part.font, tokens)
    if tokens.fontNormalize ~= false then
        size = size * scale
    end
    setFont(fontString, font, size, part.flags or "")
    -- Extra UI units between wrapped lines: the part's lineHeight (number or token), else the token
    -- paired with its fontSize name in V2's type scale. A numeric fontSize has no paired token, so
    -- it gets 0 unless the part names a lineHeight. Always set, so a FontString painted again
    -- never keeps the spacing of an earlier paint. Only matters for text that wraps.
    local lineHeight = part.lineHeight
    if lineHeight == nil and type(fontSize) == "string" then
        lineHeight = fontSize
    end
    fontString:SetSpacing(lineHeight ~= nil and ns.Style.Scale(tokens, "lineHeight", lineHeight) or 0)
    local r, g, b, a = ns.Color.Resolve(part.color or inherited or "$foreground", tokens)
    if r then
        -- A text part's brightness (since contract 0.8) dims its color as a box part's does.
        local k = brightnessOf(part.brightness)
        fontString:SetTextColor(r * k, g * k, b * k, a)
    end
    if part.justifyH then
        fontString:SetJustifyH(part.justifyH)
    end
    -- The drop shadow is always set: none unless the part asks for one ({ color, x, y }). A font
    -- string made from one of the game's font templates starts with a black shadow one pixel down
    -- and right, which smudges dark text on a light fill.
    local shadow = part.textShadow
    local sr, sg, sb, sa
    if type(shadow) == "table" then
        sr, sg, sb, sa = ns.Color.Resolve(shadow.color or "$shadow", tokens)
    end
    if sr then
        fontString:SetShadowColor(sr, sg, sb, sa)
        fontString:SetShadowOffset(shadow.x or 1, shadow.y or -1)
    else
        fontString:SetShadowColor(0, 0, 0, 0)
        fontString:SetShadowOffset(0, 0)
    end
    -- A font string's alpha is always set, so a label dimmed by one paint (disabled) is not left
    -- dim by the next. Other targets (an EditBox) keep their alpha: their root box sets it.
    if fontString.GetObjectType and fontString:GetObjectType() == "FontString" then
        fontString:SetAlpha(opacityOf(part.opacity, tokens) or 1)
    end
end

ns.Paint = Paint
