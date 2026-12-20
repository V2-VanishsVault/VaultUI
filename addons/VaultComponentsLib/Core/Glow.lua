-- VCL.Glow: glows on a frame or region, built from the engine's own AnimationGroups (since
-- contract 0.8, the Effects surface; ADR-0050; spec docs/plan/vcl-media.md, section 8).
--
--   VCL.Glow.Start(host, id, opts)   -> handle, or nil and "cap"|"needs-media"|"unknown"
--   VCL.Glow.Stop(host, key?)
--   VCL.Glow.SetGate(host, key, value)
--   VCL.Glow.Effects()
--
-- Each glow lives in a frame of ours (its "root"), parented to the host frame (a texture host's
-- parent), anchored around the host at once, in or out of combat, one frame level above it. It
-- hides, scales and fades with the host. Anchoring our own unprotected frame to a protected button
-- is not a change to the protected frame (ADR-0016 rules 5 and 6), so nothing is queued until
-- combat ends; probe G7 checks this in game. Nothing is ever written onto the host: the glows of a
-- host are kept in a weak-keyed table here.
--
-- Three layers, so that no region gets both a gate alpha and an alpha animation (spec section 2):
-- the root carries the plain intensity; its child, the gate container, gets the gate through
-- ns.Secrets.GateAlpha (a gate may be secret, so its alpha is never read); the animated textures
-- sit inside the gate container. A plain false gate also stops the animations; a secret gate keeps
-- them running behind alpha 0, because AnimationGroup:Play refuses secrets from AddOn code.
--
-- A scroll (marching-ants, light-pillar's noise) goes through ns.Animate.PlayScroll: the engine's
-- TextureCoordTranslation, or, where the client refuses it (Forever 1.60.1), the library's one
-- shared ticker, which pauses while the texture is hidden.
--
-- Released roots go back to a pool per built effect and are reused; their animations are stopped
-- with VCL.Animate.Stop, which also cancels pending startDelay timers, and a one-shot's onFinished
-- checks that its glow is still the one using the root, so a released glow never plays later.
--
-- Caps (until probe G6): 40 glows per owner (default owner "?") and 120 in all; Start returns
-- nil, "cap". Ambient groups stop when the root hides (the host hides) and start when it shows.
-- Under reduced motion (VCL.Animate.IsReducedMotion at Start) every glow is built as a still
-- border-glow. A glow already running when reduced motion turns on stops moving (VCL.Animate stops
-- every ambient group and leaves it at its rest alpha).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Glow = {}

Glow.MAX_PER_OWNER = 40
Glow.MAX_TOTAL = 120

-- The size, in UI units, used when a host's size cannot be read (a region with no size yet).
local FALLBACK_EXTENT = 36

-- ---------------------------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------------------------

-- hosts[host] = { handles = { [key] = handle }, order = { key, ... } }
local hosts = setmetatable({}, { __mode = "k" })
-- pools[builtId] = { kit, ... }
local pools = {}
local perOwner = {}
local total = 0

local function plainNumber(value)
    return type(value) == "number" and not ns.Secrets.IsSecret(value) and value == value
end

local function clamp01(x)
    if x < 0 then
        return 0
    end
    if x > 1 then
        return 1
    end
    return x
end

local function tokens()
    return ns.Style.Tokens(ns.Style.Active())
end

local function rgba(ref, fallback)
    local t = tokens()
    local r, g, b, a = ns.Color.Resolve(ref, t)
    if not r and fallback then
        r, g, b, a = ns.Color.Resolve(fallback, t)
    end
    if not r then
        return 1, 1, 1, 1
    end
    return r, g, b, a or 1
end

-- True when the texture is there to draw: known by name, and its file known to the client (a pack
-- file copied in while the game runs resolves to "white" until a restart).
local function hasTexture(name)
    return ns.Textures ~= nil and ns.Textures.Info(name) ~= nil and not ns.Textures.IsMissing(name)
end

local function texturePath(name)
    return ns.Textures.Path(name) or ns.Textures.Path("white") or "Interface\\Buttons\\WHITE8X8"
end

local function isFrame(object)
    local ok, yes = pcall(function()
        return object:IsObjectType("Frame")
    end)
    return ok and yes == true
end

-- The frame a glow is parented to: the host itself, or the frame that owns a texture host.
local function parentFrameOf(host)
    if isFrame(host) then
        return host
    end
    local ok, parent = pcall(function()
        return host:GetParent()
    end)
    if ok and type(parent) == "table" then
        return parent
    end
    return UIParent
end

local function frameLevelOf(frame)
    local ok, level = pcall(function()
        return frame:GetFrameLevel()
    end)
    return ok and ns.Secrets.Number(level, 1) or 1
end

-- The host's plain width and height, or the fallback for a size that is secret, zero or unknown.
local function extentOf(host)
    local ok, w, h = pcall(function()
        return host:GetWidth(), host:GetHeight()
    end)
    w = ok and ns.Secrets.Number(w, nil) or nil
    h = ok and ns.Secrets.Number(h, nil) or nil
    if not w or w <= 0 then
        w = FALLBACK_EXTENT
    end
    if not h or h <= 0 then
        h = w
    end
    return w, h
end

-- ---------------------------------------------------------------------------------------------
-- Kits: a root, its gate container and its pieces, made once and reused
-- ---------------------------------------------------------------------------------------------

local Kit = {}
Kit.__index = Kit

local startAmbient, stopAmbient

local function newKit(id)
    local root = CreateFrame("Frame", nil, UIParent)
    local gate = CreateFrame("Frame", nil, root)
    gate:SetAllPoints(root)
    local kit = setmetatable({ id = id, root = root, gate = gate, pieces = {} }, Kit)
    root:HookScript("OnHide", function()
        if kit.handle then
            stopAmbient(kit.handle)
        end
    end)
    root:HookScript("OnShow", function()
        if kit.handle then
            startAmbient(kit.handle)
        end
    end)
    return kit
end

-- A texture piece in the gate container, made on first use and reset on every use.
function Kit:Texture(name, layer)
    local piece = self.pieces[name]
    if not piece then
        piece = self.gate:CreateTexture(nil, layer or "ARTWORK")
        self.pieces[name] = piece
    end
    piece:ClearAllPoints()
    piece:SetAlpha(1)
    piece:SetVertexColor(1, 1, 1, 1)
    piece:SetTexCoord(0, 1, 0, 1)
    piece:SetBlendMode("ADD")
    piece:Show()
    return piece
end

-- A mask texture in the gate container, made on first use.
function Kit:Mask(name)
    local piece = self.pieces[name]
    if not piece then
        piece = self.gate:CreateMaskTexture()
        self.pieces[name] = piece
    end
    piece:ClearAllPoints()
    -- releaseKit hid it; a hidden mask does not clip.
    piece:Show()
    return piece
end

local function takeKit(id)
    local pool = pools[id]
    if pool and #pool > 0 then
        return table.remove(pool)
    end
    return newKit(id)
end

local function releaseKit(kit)
    kit.handle = nil
    kit.root:Hide()
    kit.root:ClearAllPoints()
    kit.root:SetParent(UIParent)
    for _, piece in pairs(kit.pieces) do
        if piece.Hide then
            piece:Hide()
        end
    end
    local pool = pools[kit.id]
    if not pool then
        pool = {}
        pools[kit.id] = pool
    end
    pool[#pool + 1] = kit
end

-- ---------------------------------------------------------------------------------------------
-- Building blocks
-- ---------------------------------------------------------------------------------------------

local Build = {}

-- Records an animation to play while the glow is shown and its gate is not plainly off. `p` has
-- region and key, and spec (Animate.Play) or specs and opts (Animate.Group). `once` marks a
-- one-shot that plays the first time the glow shows and never again. `base` is the alpha the
-- region keeps while none of its fades runs (a startDelay wait, a `delay` inside each cycle):
-- Animate sets the region to its first fade's `from` before it plays, which would leave a sprite
-- that should be hidden showing in those gaps.
local function play(h, p)
    h.plays[#h.plays + 1] = p
end

local function tint(h, tex, alpha)
    tex:SetVertexColor(h.r, h.g, h.b, alpha or 1)
end

-- A texture centred on the host, `w` by `h` UI units.
local function centred(h, name, texture, w, hh, layer)
    local tex = h.kit:Texture(name, layer or "OVERLAY")
    tex:SetTexture(texturePath(texture))
    tex:SetSize(w, hh or w)
    tex:SetPoint("CENTER", h.host, "CENTER", 0, 0)
    tint(h, tex)
    return tex
end

-- A soft halo round the border: the nine-sliced soft-shadow texture over the root.
local function halo(h, name)
    local tex = h.kit:Texture(name, "BACKGROUND")
    tex:SetTexture(texturePath("soft-shadow"))
    local info = ns.Textures.Info("soft-shadow")
    local m = info and info.slice or 0
    if m > 0 then
        tex:SetTextureSliceMargins(m, m, m, m)
        tex:SetTextureSliceMode(0)
    end
    tex:SetAllPoints(h.kit.root)
    tint(h, tex)
    return tex
end

-- Where the root sits round the host: `pad` UI units outside each edge (before size).
local PADS = {
    ["border-glow"] = 8,
    ["marching-ants"] = 2,
    ["corner-lock"] = 2,
}

Build["border-glow"] = function(h)
    local tex = halo(h, "halo")
    if h.still then
        tex:SetAlpha(0.8)
        return
    end
    play(h, {
        region = tex,
        key = "vcl-glow-halo",
        spec = {
            kind = "fade",
            from = 0.6,
            to = 1,
            duration = 1,
            smoothing = "IN_OUT",
            loop = "BOUNCE",
            ambient = true,
            rest = 0.8,
            speed = h.speed,
            key = "vcl-glow-halo",
        },
    })
end

-- Four edge strips of the tiled dash texture, each scrolled along its edge, clockwise.
local DASH = 8
Build["marching-ants"] = function(h)
    local root = h.kit.root
    local thick = 2 * h.size
    local w, hh = h.w + 2 * h.pad, h.hh + 2 * h.pad
    local edges = {
        { "ants-top", "TOPLEFT", "TOPRIGHT", w, true, -1 },
        { "ants-right", "TOPRIGHT", "BOTTOMRIGHT", hh, false, -1 },
        { "ants-bottom", "BOTTOMRIGHT", "BOTTOMLEFT", w, true, 1 },
        { "ants-left", "BOTTOMLEFT", "TOPLEFT", hh, false, 1 },
    }
    for _, e in ipairs(edges) do
        local name, from, to, length, horizontal, dir = e[1], e[2], e[3], e[4], e[5], e[6]
        local tex = h.kit:Texture(name, "OVERLAY")
        tex:SetTexture(texturePath("dash"), "REPEAT", "REPEAT")
        tex:SetBlendMode("BLEND")
        tex:SetPoint(from, root, from)
        tex:SetPoint(to, root, to)
        local n = length / DASH
        if horizontal then
            tex:SetHeight(thick)
            tex:SetTexCoord(0, n, 0, 1)
        else
            tex:SetWidth(thick)
            -- Transposed: the texture's u axis runs down the strip.
            tex:SetTexCoord(0, 0, n, 0, 0, 1, n, 1)
        end
        tint(h, tex)
        play(h, {
            region = tex,
            key = "vcl-glow-" .. name,
            spec = {
                kind = "scroll",
                u = dir,
                v = 0,
                duration = 1,
                loop = "REPEAT",
                ambient = true,
                speed = h.speed,
                key = "vcl-glow-" .. name,
            },
        })
    end
end

-- Four bracket corners that slide in once, then breathe. The bracket texture is a top-left corner;
-- the others are mirrored with texture coordinates.
Build["corner-lock"] = function(h)
    local root = h.kit.root
    local size = 12 * h.size
    local travel = 6 * h.size
    local corners = {
        { "lock-tl", "TOPLEFT", -1, 1, 0, 1, 0, 1 },
        { "lock-tr", "TOPRIGHT", 1, 1, 1, 0, 0, 1 },
        { "lock-br", "BOTTOMRIGHT", 1, -1, 1, 0, 1, 0 },
        { "lock-bl", "BOTTOMLEFT", -1, -1, 0, 1, 1, 0 },
    }
    for _, c in ipairs(corners) do
        local name, point, dx, dy = c[1], c[2], c[3], c[4]
        local tex = h.kit:Texture(name, "OVERLAY")
        tex:SetTexture(texturePath("bracket-corner"))
        tex:SetBlendMode("BLEND")
        tex:SetSize(size, size)
        tex:SetTexCoord(c[5], c[6], c[7], c[8])
        tex:SetPoint(point, root, point, dx * travel, dy * travel)
        tint(h, tex)
        local key = "vcl-glow-" .. name
        local function breathe()
            tex:ClearAllPoints()
            tex:SetPoint(point, root, point, 0, 0)
            ns.Animate.Play(tex, {
                kind = "fade",
                from = 0.55,
                to = 1,
                duration = 1.2,
                smoothing = "IN_OUT",
                loop = "BOUNCE",
                ambient = true,
                rest = 1,
                speed = h.speed,
                key = key .. "-breathe",
            })
        end
        play(h, {
            region = tex,
            key = key,
            extraKeys = { key .. "-breathe" },
            specs = { { kind = "slide", x = -dx * travel, y = -dy * travel, duration = 0.35, smoothing = "OUT" } },
            opts = {
                key = key,
                speed = h.speed,
                onFinished = h:Guard(breathe),
            },
            once = true,
            afterOnce = breathe,
        })
    end
end

-- A glint that crosses the host every few seconds, masked to a rounded host shape.
Build["shine-sweep"] = function(h)
    local host = h.host
    local band = math.max(12, h.w * 0.45)
    local tex = h.kit:Texture("sweep", "OVERLAY")
    tex:SetTexture(texturePath("sheen-band"))
    tex:SetPoint("TOPRIGHT", host, "TOPLEFT")
    tex:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT")
    tex:SetWidth(band)
    tint(h, tex, 0.9)
    local maskName = ns.Textures.Round(8) or "round-8"
    local mask = h.kit:Mask("sweep-mask")
    mask:SetAllPoints(host)
    mask:SetTexture(texturePath(maskName), "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    local info = ns.Textures.Info(maskName)
    local m = info and info.slice or 0
    mask:SetTextureSliceMargins(m, m, m, m)
    if not h.kit.masked then
        tex:AddMaskTexture(mask)
        h.kit.masked = true
    end
    local sweep = 0.8
    play(h, {
        region = tex,
        key = "vcl-glow-sweep",
        spec = {
            kind = "slide",
            x = h.w + band,
            y = 0,
            duration = sweep,
            delay = 3 - sweep,
            smoothing = "IN_OUT",
            loop = "REPEAT",
            ambient = true,
            speed = h.speed,
            startDelay = 0.5,
            key = "vcl-glow-sweep",
        },
    })
end

-- Two soft rings that grow and fade from the centre, half a period apart.
local function rings(h, prefix, count, period, squash, from, to)
    local extent = math.max(h.w, h.hh) * h.size
    for i = 1, count do
        local name = prefix .. i
        local tex = centred(h, name, "ring-soft", extent, extent / squash)
        tex:SetAlpha(0)
        play(h, {
            region = tex,
            key = "vcl-glow-" .. name,
            base = 0,
            specs = {
                { kind = "scale", from = from, to = to, duration = period, smoothing = "OUT" },
                { kind = "fade", from = 1, to = 0, duration = period, smoothing = "IN" },
            },
            opts = {
                key = "vcl-glow-" .. name,
                loop = "REPEAT",
                ambient = true,
                rest = 0,
                speed = h.speed,
                startDelay = (i - 1) * period / count,
            },
        })
    end
end

Build["pulse-ring"] = function(h)
    rings(h, "pulse-", 2, 1.6, 1, 0.6, 1.6)
end

-- Two quick pops of a soft glow over the host, then a pause.
Build["double-thump"] = function(h)
    local extent = math.max(h.w, h.hh) * h.size * 1.2
    local beat, pause = 0.25, 1.35
    for i = 1, 2 do
        local name = "thump-" .. i
        local tex = centred(h, name, "glow-core", extent)
        tex:SetAlpha(0)
        play(h, {
            region = tex,
            key = "vcl-glow-" .. name,
            base = 0,
            specs = {
                { kind = "scale", from = 1, to = 1.15, duration = beat, delay = pause, smoothing = "OUT" },
                { kind = "fade", from = 0.9, to = 0, duration = beat, delay = pause, smoothing = "IN" },
            },
            opts = {
                key = "vcl-glow-" .. name,
                loop = "REPEAT",
                ambient = true,
                rest = 0,
                speed = h.speed,
                startDelay = (i - 1) * 0.3,
            },
        })
    end
end

-- One additive flash over the host: 0.1 s in, 0.15 s out. Once by default; with opts.replay (a
-- plain number of seconds above the flash's 0.25) it repeats every `replay` seconds while shown,
-- as an ambient loop, so a gallery or preview shows it more than once.
local FLASH_IN, FLASH_OUT = 0.1, 0.15
Build.flash = function(h)
    local tex = h.kit:Texture("flash", "OVERLAY")
    tex:SetTexture(texturePath("white"))
    tex:SetAllPoints(h.host)
    tint(h, tex)
    tex:SetAlpha(0)
    local specs = {
        { kind = "fade", from = 0, to = 0.8, duration = FLASH_IN, smoothing = "OUT" },
        { kind = "fade", from = 0.8, to = 0, duration = FLASH_OUT, delay = FLASH_IN, smoothing = "IN" },
    }
    local flash = FLASH_IN + FLASH_OUT
    if h.replay and h.replay > flash then
        -- The last fade's end delay (Animate's hold, not divided by speed) fills the rest of the
        -- cycle, so the next flash comes `replay` seconds on.
        play(h, {
            region = tex,
            key = "vcl-glow-flash",
            base = 0,
            specs = specs,
            opts = {
                key = "vcl-glow-flash",
                loop = "REPEAT",
                ambient = true,
                rest = 0,
                speed = h.speed,
                hold = (h.replay - flash) / h.speed,
            },
        })
        return
    end
    play(h, {
        region = tex,
        key = "vcl-glow-flash",
        specs = specs,
        opts = { key = "vcl-glow-flash", speed = h.speed },
        once = true,
    })
end

-- Four-point sparkles that fly out from the centre, turning and fading, in a slow cycle.
local SCATTER = 8
Build["star-scatter"] = function(h)
    local reach = math.max(h.w, h.hh) * 0.65 * h.size
    local sprite = 10 * h.size
    for i = 1, SCATTER do
        local name = "star-" .. i
        local angle = (i - 1) / SCATTER * 2 * math.pi
        local tex = centred(h, name, "twinkle", sprite)
        tex:SetAlpha(0)
        play(h, {
            region = tex,
            key = "vcl-glow-" .. name,
            base = 0,
            specs = {
                {
                    kind = "slide",
                    x = math.cos(angle) * reach,
                    y = math.sin(angle) * reach,
                    duration = 0.9,
                    delay = 1.1,
                    smoothing = "OUT",
                },
                { kind = "rotate", degrees = 90, duration = 0.9, delay = 1.1, smoothing = "NONE" },
                { kind = "fade", from = 1, to = 0, duration = 0.9, delay = 1.1, smoothing = "IN" },
            },
            opts = {
                key = "vcl-glow-" .. name,
                loop = "REPEAT",
                ambient = true,
                rest = 0,
                speed = h.speed,
                startDelay = (i - 1) * 0.06,
            },
        })
    end
end

-- Points on a circle of radius r, closed (the last point is the first), starting at angle 0.
local function circle(r, ry, steps)
    local points = {}
    for i = 0, steps do
        local a = i / steps * 2 * math.pi
        points[#points + 1] = { math.cos(a) * r, math.sin(a) * (ry or r) }
    end
    return points
end

-- Three small lights on a circular path round the host, a third of a period apart.
local SATELLITES = 3
Build.satellites = function(h)
    local r = math.max(h.w, h.hh) * 0.6 * h.size
    local period = 4
    local points = circle(r, r, 8)
    for i = 1, SATELLITES do
        local name = "satellite-" .. i
        local tex = centred(h, name, "soft-radial", 10 * h.size)
        play(h, {
            region = tex,
            key = "vcl-glow-" .. name,
            spec = {
                kind = "path",
                points = points,
                curve = "SMOOTH",
                duration = period,
                smoothing = "NONE",
                loop = "REPEAT",
                ambient = true,
                speed = h.speed,
                startDelay = (i - 1) * period / SATELLITES,
                key = "vcl-glow-" .. name,
            },
        })
    end
end

-- Warm motes that rise from the host's lower edge and fade.
local CINDERS = 6
Build.cinders = function(h)
    local rise = h.hh * 1.2 * h.size
    local sprite = 6 * h.size
    for i = 1, CINDERS do
        local name = "cinder-" .. i
        local tex = h.kit:Texture(name, "OVERLAY")
        tex:SetTexture(texturePath("teardrop"))
        tex:SetSize(sprite, sprite)
        local x = ((i - 0.5) / CINDERS - 0.5) * h.w * 0.8
        tex:SetPoint("BOTTOM", h.host, "BOTTOM", x, 0)
        tint(h, tex)
        tex:SetAlpha(0)
        local period = 1.8 + (i % 3) * 0.3
        play(h, {
            region = tex,
            key = "vcl-glow-" .. name,
            specs = {
                { kind = "slide", x = 0, y = rise, duration = period, smoothing = "OUT" },
                { kind = "fade", from = 0, to = 1, duration = period * 0.25, smoothing = "OUT" },
                { kind = "fade", from = 1, to = 0, duration = period * 0.75, delay = period * 0.25, smoothing = "IN" },
            },
            opts = {
                key = "vcl-glow-" .. name,
                loop = "REPEAT",
                ambient = true,
                rest = 0,
                speed = h.speed,
                startDelay = (i - 1) * 0.35,
            },
        })
    end
end

-- A beam rising from the host: an accent quad fading upwards, with noise drifting up through it.
-- Both layers ADD in dark mode and BLEND in light mode (added light on a light ground turns white;
-- the glow Separator's rule, ADR-0063), and their alphas stay low enough that added together they
-- never pass 0.85, so the beam keeps its color instead of clipping to white (the owner's report of
-- 2026-12-19). VERTICAL's minColor is the bottom.
local PILLAR_BEAM, PILLAR_NOISE = 0.5, 0.3
Build["light-pillar"] = function(h)
    local width = h.w * 0.5 * h.size
    local height = h.w * 2.5 * h.size
    local blend = ns.Style.GetMode() == "light" and "BLEND" or "ADD"
    local beam = h.kit:Texture("pillar", "ARTWORK")
    beam:SetTexture(texturePath("white"))
    beam:SetBlendMode(blend)
    beam:SetSize(width, height)
    beam:SetPoint("BOTTOM", h.host, "CENTER", 0, 0)
    beam:SetGradient("VERTICAL", CreateColor(h.r, h.g, h.b, PILLAR_BEAM), CreateColor(h.r, h.g, h.b, 0))
    local noise = h.kit:Texture("pillar-noise", "OVERLAY")
    noise:SetTexture(texturePath("noise"), "REPEAT", "REPEAT")
    noise:SetBlendMode(blend)
    noise:SetAllPoints(beam)
    -- One noise tile across the beam's width, repeated up its height.
    noise:SetTexCoord(0, 1, 0, height / math.max(width, 1))
    noise:SetGradient("VERTICAL", CreateColor(h.r, h.g, h.b, PILLAR_NOISE), CreateColor(h.r, h.g, h.b, 0))
    play(h, {
        region = noise,
        key = "vcl-glow-pillar-noise",
        spec = {
            kind = "scroll",
            u = 0,
            -- Coordinates growing on v carry the texture's content up the beam.
            v = 1,
            duration = 4,
            loop = "REPEAT",
            ambient = true,
            speed = h.speed,
            key = "vcl-glow-pillar-noise",
        },
    })
    play(h, {
        region = beam,
        key = "vcl-glow-pillar",
        spec = {
            kind = "fade",
            from = 0.7,
            to = 1,
            duration = 1.5,
            smoothing = "IN_OUT",
            loop = "BOUNCE",
            ambient = true,
            rest = 1,
            speed = h.speed,
            key = "vcl-glow-pillar",
        },
    })
end

-- Flat ripples spreading on the ground: rings squashed 3:1, three staggered.
Build["ground-rings"] = function(h)
    rings(h, "ground-", 3, 2.4, 3, 0.3, 1.5)
end

-- A light drifting on a figure-8, with two smaller, dimmer copies trailing it.
Build.firefly = function(h)
    local rx = h.w * 0.8 * h.size
    local ry = h.w * 0.4 * h.size
    local steps = 12
    local points = {}
    for i = 0, steps do
        local a = i / steps * 2 * math.pi
        points[#points + 1] = { math.sin(a) * rx, math.sin(2 * a) * ry }
    end
    local period = 5
    local trail = { { 1, 1 }, { 0.75, 0.6 }, { 0.55, 0.35 } }
    for i, t in ipairs(trail) do
        local name = "firefly-" .. i
        local tex = centred(h, name, "soft-radial", 12 * h.size * t[1])
        tint(h, tex, t[2])
        play(h, {
            region = tex,
            key = "vcl-glow-" .. name,
            spec = {
                kind = "path",
                points = points,
                curve = "SMOOTH",
                duration = period,
                smoothing = "NONE",
                loop = "REPEAT",
                ambient = true,
                speed = h.speed,
                startDelay = (i - 1) * 0.15,
                key = "vcl-glow-" .. name,
            },
        })
    end
end

-- With the media AddOn.

-- Two rune rings turning opposite ways.
Build["rune-circle"] = function(h)
    local extent = h.w * 1.4 * h.size
    local specs = { { "rune-a", "rune-ring-a", 360, 12 }, { "rune-b", "rune-ring-b", -360, 18 } }
    for _, s in ipairs(specs) do
        local tex = centred(h, s[1], s[2], extent)
        play(h, {
            region = tex,
            key = "vcl-glow-" .. s[1],
            spec = {
                kind = "rotate",
                degrees = s[3],
                duration = s[4],
                smoothing = "NONE",
                loop = "REPEAT",
                ambient = true,
                speed = h.speed,
                key = "vcl-glow-" .. s[1],
            },
        })
    end
end

-- A turning spiral of noise.
Build.whirl = function(h)
    local tex = centred(h, "whirl", "spiral-noise", h.w * 1.2 * h.size)
    play(h, {
        region = tex,
        key = "vcl-glow-whirl",
        spec = {
            kind = "rotate",
            degrees = -360,
            duration = 6,
            smoothing = "NONE",
            loop = "REPEAT",
            ambient = true,
            speed = h.speed,
            key = "vcl-glow-whirl",
        },
    })
end

-- A flipbook on a texture: sheet, rows, columns, frames.
local function flipbook(rows, columns, frames, duration)
    return {
        kind = "flipbook",
        rows = rows,
        columns = columns,
        frames = frames,
        duration = duration,
        smoothing = "NONE",
    }
end

-- A burst (the birth sheet, once) that settles into a loop (the loop sheet).
Build.bloom = function(h)
    local extent = math.max(h.w, h.hh) * 1.6 * h.size
    local birth = centred(h, "bloom-birth", "fx-bloom-sheet", extent)
    local loop = centred(h, "bloom-loop", "fx-loop-sheet", extent)
    loop:Hide()
    local function settle()
        birth:Hide()
        loop:Show()
        ns.Animate.Group(loop, { flipbook(4, 4, 16, 1) }, {
            key = "vcl-glow-bloom-loop",
            loop = "REPEAT",
            ambient = true,
            speed = h.speed,
        })
    end
    play(h, {
        region = birth,
        key = "vcl-glow-bloom-birth",
        extra = { { region = loop, key = "vcl-glow-bloom-loop" } },
        specs = { flipbook(4, 8, 24, 0.6) },
        opts = { key = "vcl-glow-bloom-birth", speed = h.speed, onFinished = h:Guard(settle) },
        once = true,
        afterOnce = settle,
    })
end

-- A small flickering flame standing on the host.
Build.candle = function(h)
    local extent = h.w * 0.6 * h.size
    local tex = h.kit:Texture("candle", "OVERLAY")
    tex:SetTexture(texturePath("fx-candle-sheet"))
    tex:SetSize(extent, extent)
    tex:SetPoint("BOTTOM", h.host, "CENTER", 0, 0)
    tint(h, tex)
    play(h, {
        region = tex,
        key = "vcl-glow-candle",
        specs = { flipbook(4, 4, 16, 1.2) },
        opts = { key = "vcl-glow-candle", loop = "REPEAT", ambient = true, speed = h.speed },
    })
end

-- id, label, group, default color, the media textures it needs.
local EFFECTS = {
    { id = "border-glow", label = "Border glow", group = "icon" },
    { id = "marching-ants", label = "Marching ants", group = "icon" },
    { id = "corner-lock", label = "Corner lock", group = "icon" },
    { id = "shine-sweep", label = "Shine sweep", group = "icon", color = "#ffffff" },
    { id = "pulse-ring", label = "Pulse ring", group = "icon" },
    { id = "double-thump", label = "Double thump", group = "icon" },
    { id = "flash", label = "Flash", group = "icon", color = "#ffffff" },
    { id = "star-scatter", label = "Star scatter", group = "icon" },
    { id = "satellites", label = "Satellites", group = "icon" },
    { id = "cinders", label = "Cinders", group = "icon", color = "$warning" },
    { id = "light-pillar", label = "Light pillar", group = "world" },
    { id = "ground-rings", label = "Ground rings", group = "world" },
    { id = "firefly", label = "Firefly", group = "world" },
    { id = "rune-circle", label = "Rune circle", group = "world", needs = { "rune-ring-a", "rune-ring-b" } },
    { id = "whirl", label = "Whirl", group = "world", needs = { "spiral-noise" } },
    { id = "bloom", label = "Bloom", group = "icon", needs = { "fx-bloom-sheet", "fx-loop-sheet" } },
    { id = "candle", label = "Candle", group = "world", needs = { "fx-candle-sheet" } },
}
local byId = {}
for _, e in ipairs(EFFECTS) do
    byId[e.id] = e
end

local function needsMedia(entry)
    if not entry.needs then
        return false
    end
    for _, name in ipairs(entry.needs) do
        if not hasTexture(name) then
            return true
        end
    end
    return false
end

-- ---------------------------------------------------------------------------------------------
-- Playing
-- ---------------------------------------------------------------------------------------------

local function playOne(p)
    if p.specs then
        ns.Animate.Group(p.region, p.specs, p.opts)
    elseif p.spec.kind == "scroll" then
        -- The engine's scroll, or the shared ticker where the client refuses it (Forever 1.60.1).
        ns.Animate.PlayScroll(p.region, p.spec)
    else
        ns.Animate.Play(p.region, p.spec)
    end
    if p.base then
        p.region:SetAlpha(p.base)
    end
end

function startAmbient(h)
    if h.released or h.gateOff or not h.kit.root:IsVisible() then
        return
    end
    for _, p in ipairs(h.plays) do
        if not p.once then
            playOne(p)
        elseif not h.onceDone then
            playOne(p)
        elseif p.afterOnce then
            -- A one-shot that already ran (the glow hid or was gated off since): go straight to
            -- what follows it.
            p.afterOnce()
        end
    end
    h.onceDone = true
end

function stopAmbient(h)
    for _, p in ipairs(h.plays) do
        ns.Animate.Stop(p.region, p.key)
        for _, k in ipairs(p.extraKeys or {}) do
            ns.Animate.Stop(p.region, k)
        end
        for _, e in ipairs(p.extra or {}) do
            ns.Animate.Stop(e.region, e.key)
        end
    end
end

-- A one-shot's follow-up that runs only while the same glow still uses the kit and may play.
local Handle = {}
Handle.__index = Handle

function Handle:Guard(fn)
    return function()
        if self.released or self.gateOff or self.kit.handle ~= self then
            return
        end
        fn()
    end
end

-- ---------------------------------------------------------------------------------------------
-- Gate
-- ---------------------------------------------------------------------------------------------

-- Applies a gate value (nil means shown). A plain value off stops the animations; a secret one
-- only sets the container's alpha, never read, and the animations keep running.
local function applyGate(h, value)
    if value == nil then
        value = true
    end
    local wasOff = h.gateOff
    ns.Secrets.GateAlpha(h.kit.gate, value)
    if ns.Secrets.IsSecret(value) then
        h.gateOff = false
    else
        h.gateOff = value ~= true
    end
    if h.gateOff then
        stopAmbient(h)
    elseif wasOff then
        startAmbient(h)
    end
end

-- ---------------------------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------------------------

local function release(state, key)
    local h = state.handles[key]
    if not h then
        return
    end
    h.released = true
    stopAmbient(h)
    perOwner[h.owner] = (perOwner[h.owner] or 1) - 1
    if perOwner[h.owner] <= 0 then
        perOwner[h.owner] = nil
    end
    total = total - 1
    state.handles[key] = nil
    for i, k in ipairs(state.order) do
        if k == key then
            table.remove(state.order, i)
            break
        end
    end
    releaseKit(h.kit)
end

--- Starts a glow on a frame or region. Returns a handle { id, key }, or nil and "cap",
--- "needs-media" or "unknown".
function Glow.Start(host, id, opts)
    if type(host) ~= "table" then
        error("VCL.Glow.Start(host, id, opts): host must be a frame or region", 2)
    end
    opts = type(opts) == "table" and opts or {}
    local entry = byId[id]
    if not entry then
        return nil, "unknown"
    end
    if needsMedia(entry) then
        return nil, "needs-media"
    end
    local key = ns.Secrets.String(opts.key, id)
    local owner = ns.Secrets.String(opts.owner, "?")
    local state = hosts[host]
    local replacing = state and state.handles[key]
    local sameOwner = replacing and replacing.owner == owner
    local ownerCount = (perOwner[owner] or 0) - (sameOwner and 1 or 0)
    local totalCount = total - (replacing and 1 or 0)
    if ownerCount >= Glow.MAX_PER_OWNER or totalCount >= Glow.MAX_TOTAL then
        return nil, "cap"
    end
    if not state then
        state = { handles = {}, order = {} }
        hosts[host] = state
    end
    if replacing then
        release(state, key)
    end

    local still = ns.Animate.IsReducedMotion()
    local built = still and "border-glow" or id
    local kit = takeKit(built)
    local root = kit.root
    local parent = parentFrameOf(host)
    local size = plainNumber(opts.size) and opts.size > 0 and opts.size or 1
    local pad = (PADS[built] or 0) * size
    -- Our own frame: parented and anchored now, in or out of combat (spec section 8; probe G7).
    root:SetParent(parent)
    root:ClearAllPoints()
    root:SetPoint("TOPLEFT", host, "TOPLEFT", -pad, pad)
    root:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", pad, -pad)
    root:SetFrameLevel(frameLevelOf(parent) + 1)
    local intensity = plainNumber(opts.intensity) and clamp01(opts.intensity) or 1
    root:SetAlpha(intensity)

    local w, hh = extentOf(host)
    local r, g, b = rgba(opts.color or entry.color, "$primary")
    local h = setmetatable({
        id = id,
        built = built,
        key = key,
        owner = owner,
        host = host,
        kit = kit,
        still = still,
        size = size,
        pad = pad,
        w = w,
        hh = hh,
        speed = plainNumber(opts.speed) and opts.speed > 0 and opts.speed or 1,
        replay = plainNumber(opts.replay) and opts.replay > 0 and opts.replay or nil,
        r = r,
        g = g,
        b = b,
        plays = {},
    }, Handle)
    kit.handle = h
    local ok, err = pcall(Build[built], h)
    if not ok then
        kit.handle = nil
        releaseKit(kit)
        ns.Report("VCL.Glow: " .. tostring(err))
        return nil, "unknown"
    end
    state.handles[key] = h
    state.order[#state.order + 1] = key
    perOwner[owner] = (perOwner[owner] or 0) + 1
    total = total + 1

    -- The gate first (nothing plays yet, so applying it starts nothing), so a glow that starts
    -- gated off never plays. Then show: a pooled root was hidden, so showing it runs its OnShow
    -- hook; a new root is already shown and starts here.
    h.gateOff = false
    applyGate(h, opts.gate)
    local wasShown = root:IsShown()
    root:Show()
    if wasShown then
        startAmbient(h)
    end

    return { id = id, key = key }
end

--- Stops a glow (by key), or every glow on the host: cancels its timers and pools its pieces.
function Glow.Stop(host, key)
    local state = hosts[host]
    if not state then
        return
    end
    if key ~= nil then
        -- A key that is not a plain string names no glow (and a secret is never used as a key).
        key = ns.Secrets.String(key, nil)
        if key == nil then
            return
        end
        release(state, key)
    else
        for i = #state.order, 1, -1 do
            release(state, state.order[i])
        end
    end
    if #state.order == 0 then
        hosts[host] = nil
    end
end

--- Applies a new gate value (a boolean that may be secret).
function Glow.SetGate(host, key, value)
    local state = hosts[host]
    key = ns.Secrets.String(key, nil)
    local h = state and key and state.handles[key]
    if h then
        applyGate(h, value)
    end
end

--- The built effects, as new tables: { id, label, group, needs? }.
function Glow.Effects()
    local out = {}
    for _, e in ipairs(EFFECTS) do
        out[#out + 1] = { id = e.id, label = e.label, group = e.group, needs = needsMedia(e) and "media" or nil }
    end
    return out
end

ns.Glow = Glow
VCL.Glow = {
    Start = Glow.Start,
    Stop = Glow.Stop,
    SetGate = Glow.SetGate,
    Effects = Glow.Effects,
}
