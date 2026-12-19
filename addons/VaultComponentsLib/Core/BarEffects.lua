-- VCL.BarEffects: effects on a StatusBar the caller owns, built from the engine's own
-- AnimationGroups, anchors and curves (since contract 0.8, the Effects surface; ADR-0049; spec
-- docs/plan/vcl-media.md, sections 6.2 and 6.3).
--
--   VCL.BarEffects.Attach(statusBar, id, opts)       -> handle, or nil and "cap"|"needs-media"|"unknown"
--   VCL.BarEffects.Detach(statusBar, key?)
--   VCL.BarEffects.SetValue(statusBar, value, min, max, smooth)
--   VCL.BarEffects.SetLevel(statusBar, level)
--   VCL.BarEffects.Ping(statusBar)
--   VCL.BarEffects.ApplyPreset(statusBar, presetId, opts) -> handles, or nil and "unknown"
--   VCL.BarEffects.Effects(), VCL.BarEffects.Presets()
--
-- Each effect lives in a container frame of ours (its "root"), a child of the caller's bar that
-- covers it one frame level up. Its pieces are textures, frames and StatusBars inside that root.
-- Released roots go back to a pool per effect id and are reused, so a page that attaches and
-- detaches again does not make new frames each time.
--
-- Secret values (ADR-0016). Health and power are secret: nothing here reads, compares or measures
-- them. They pass through ns.Secrets to SetValue and SetMinMaxValues, and a curve result
-- (UnitHealthPercent or UnitPowerPercent with a curve) passes to a container's SetAlpha. A
-- container that gets curve alpha never has an alpha animation; the animated textures sit inside it
-- (spec section 2). A plain level (SetLevel, previews) is evaluated with the curve's own Evaluate.
--
-- Unit sources. One frame per unit token registers UNIT_HEALTH and UNIT_MAXHEALTH (or
-- UNIT_POWER_UPDATE and UNIT_MAXPOWER) with RegisterUnitEvent. Events only mark the unit dirty; one
-- shared C_Timer.After(0) flushes every dirty unit, so a burst of events costs one flush and no
-- closure per event. The flush passes UnitHealth and UnitHealthMax (or UnitPower and UnitPowerMax)
-- to the caller's bar and to ours, and each curve's UnitHealthPercent(unit, true, curve) (or
-- UnitPowerPercent(unit, power, false, curve)) to its container, all under pcall: these take
-- UnitTokenPvPRestrictedForAddOns, so a unit the client refuses shows the effect's still look.
--
-- Caps (until probe A6): 3 effects per bar and 200 AnimationGroups across every attached effect.
-- Ambient groups stop when the root hides (the bar or one of its parents hides) and start again
-- when it shows. Reduced motion (VCL.Animate.IsReducedMotion): ambient loops stop and stay still,
-- the ping one-shot is skipped (it fades to nothing at once), and the effects that carry
-- information (wake, spectrum, redline) stay.
--
-- Probe-dependent parts (spec section 11): the fill-anchored pieces use the bar's fill texture
-- (probe A2); a client that refuses TextureCoordTranslation (probe A1) gets the Translation
-- fallback; wake is built as its A3 fallback (a loss chunk, no clip) until probe A3 passes.
-- luacheck: read globals UnitHealth UnitHealthMax UnitPower UnitPowerMax UnitHealthPercent
-- luacheck: read globals UnitPowerPercent C_CurveUtil
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local BarEffects = {}

BarEffects.MAX_PER_BAR = 3
BarEffects.MAX_GROUPS = 200

-- Where a threshold sits when the caller gives none (plain 0..1 levels).
local LOW = 0.35
local HIGH = 0.95

-- ---------------------------------------------------------------------------------------------
-- State
-- ---------------------------------------------------------------------------------------------

-- bars[statusBar] = { handles = { [key] = handle }, order = { key, ... }, source = table or nil,
--   level = number or nil }
local bars = setmetatable({}, { __mode = "k" })
-- pools[id] = { kit, ... }: released roots with their pieces, reused by the next Attach of id.
local pools = {}
-- The AnimationGroups every attached effect counts against MAX_GROUPS.
local groupsInUse = 0
-- public handle -> internal handle (weak: a dropped public handle costs nothing).
local internal = setmetatable({}, { __mode = "k" })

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

-- A plain 0..1 level option, or the default.
local function levelOpt(value, default)
    if plainNumber(value) then
        return clamp01(value)
    end
    return default
end

local function tokens()
    return ns.Style.Tokens(ns.Style.Active())
end

-- r, g, b, a for a color reference, or the fallback reference, or white.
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

-- True when a texture exists (ours, or the media AddOn's pack) and its file is known.
local function hasTexture(name)
    local info = ns.Textures and ns.Textures.Info(name)
    return info ~= nil
end

local function texturePath(name)
    return ns.Textures.Path(name) or ns.Textures.Path("white") or "Interface\\Buttons\\WHITE8X8"
end

-- The caller's fill texture, or nil (a bar without one, or a call that fails).
local function fillOf(statusBar)
    local ok, fill = pcall(function()
        return statusBar:GetStatusBarTexture()
    end)
    if ok and type(fill) == "table" then
        return fill
    end
    return nil
end

-- The asset the caller's fill draws (a path or file id), or VCL's white texture.
local function fillAsset(fill)
    if fill then
        local ok, asset = pcall(function()
            return fill:GetTexture()
        end)
        asset = ok and ns.Secrets.Plain(asset) or nil
        if type(asset) == "string" or type(asset) == "number" then
            return asset
        end
    end
    return texturePath("white")
end

local function frameLevelOf(statusBar)
    local ok, level = pcall(function()
        return statusBar:GetFrameLevel()
    end)
    return ok and ns.Secrets.Number(level, 1) or 1
end

-- ---------------------------------------------------------------------------------------------
-- Kits: a root frame and its pieces, made once and reused
-- ---------------------------------------------------------------------------------------------

local Kit = {}
Kit.__index = Kit

-- Stops the handle's ambient groups while its root is hidden and starts them when it shows. The
-- hooks are set once per root; they act on whichever handle uses the root now.
local startAmbient, stopAmbient

local function newKit(id)
    local root = CreateFrame("Frame", nil, UIParent)
    local kit = setmetatable({ id = id, root = root, pieces = {} }, Kit)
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

-- A texture piece, made on first use. `parent` is a frame piece or the root.
function Kit:Texture(name, parent, layer)
    local piece = self.pieces[name]
    if not piece then
        piece = (parent or self.root):CreateTexture(nil, layer or "ARTWORK")
        self.pieces[name] = piece
    end
    piece:ClearAllPoints()
    piece:SetAlpha(1)
    piece:SetVertexColor(1, 1, 1, 1)
    piece:Show()
    return piece
end

-- A frame piece (a container), made on first use.
function Kit:Frame(name, parent)
    local piece = self.pieces[name]
    if not piece then
        piece = CreateFrame("Frame", nil, parent or self.root)
        self.pieces[name] = piece
    end
    piece:ClearAllPoints()
    piece:Show()
    return piece
end

-- A StatusBar piece, made on first use.
function Kit:Bar(name, parent)
    local piece = self.pieces[name]
    if not piece then
        piece = CreateFrame("StatusBar", nil, parent or self.root)
        self.pieces[name] = piece
    end
    piece:ClearAllPoints()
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
    local pool = pools[kit.id]
    if not pool then
        pool = {}
        pools[kit.id] = pool
    end
    pool[#pool + 1] = kit
end

-- ---------------------------------------------------------------------------------------------
-- Building blocks for the effects
-- ---------------------------------------------------------------------------------------------

local Build = {}

-- The front of the fill: a narrow frame on the fill's leading edge (the bar's right edge when
-- there is no fill texture).
local function front(h, width)
    local frame = h.kit:Frame("front")
    local fill = h.fill
    if fill then
        frame:SetPoint("TOP", fill, "TOPRIGHT")
        frame:SetPoint("BOTTOM", fill, "BOTTOMRIGHT")
    else
        frame:SetPoint("TOP", h.kit.root, "TOPRIGHT")
        frame:SetPoint("BOTTOM", h.kit.root, "BOTTOMRIGHT")
    end
    frame:SetWidth(width or 16)
    return frame
end

-- A frame that clips its children to the filled part of the bar (the whole bar when there is no
-- fill texture). Probe A3 checks clip frames anchored to a fill that shows a secret value.
local function fillClip(h)
    local frame = h.kit:Frame("clip")
    frame:SetClipsChildren(true)
    if h.fill then
        frame:SetPoint("TOPLEFT", h.kit.root, "TOPLEFT")
        frame:SetPoint("BOTTOMRIGHT", h.fill, "BOTTOMRIGHT")
    else
        frame:SetAllPoints(h.kit.root)
    end
    return frame
end

-- One of our StatusBars that follows the caller's value: fed by SetValue, SetLevel and the unit
-- flush. `eased` bars always use ExponentialEaseOut.
local function followBar(h, name, parent, r, g, b, a, eased)
    local bar = h.kit:Bar(name, parent)
    bar:SetAllPoints(parent or h.kit.root)
    bar:SetStatusBarTexture(fillAsset(h.fill))
    bar:SetStatusBarColor(r, g, b, a)
    ns.Secrets.FeedRange(bar, 0, 1)
    ns.Secrets.FeedValue(bar, 1)
    h.bars[#h.bars + 1] = { bar = bar, eased = eased }
    return bar
end

-- A container whose alpha comes from a curve. `points` are { x, y } pairs on 0..1; `step` makes a
-- step curve. `still` is the alpha when no level can be had (a refused unit, no source).
local function curveContainer(h, name, points, step, still)
    local frame = h.kit:Frame(name)
    frame:SetAllPoints(h.kit.root)
    local curve = C_CurveUtil.CreateCurve()
    if step then
        curve:SetType(Enum.LuaCurveType.Step)
    end
    for _, p in ipairs(points) do
        curve:AddPoint(p[1], p[2])
    end
    h.curves[#h.curves + 1] = { container = frame, curve = curve, still = still }
    frame:SetAlpha(still)
    return frame
end

-- Records an ambient animation to play while the root is shown. `spec` for Animate.Play, or
-- `specs` and `opts` for Animate.Group. `fallback` runs when a scroll is refused (probe A1).
local function ambient(h, region, play)
    h.plays[#h.plays + 1] = {
        region = region,
        spec = play.spec,
        specs = play.specs,
        opts = play.opts,
        fallback = play.fallback,
        key = play.key,
    }
end

-- A scrolled texture in `parent`: u and v per cycle over `period` seconds, texture wrap REPEAT.
-- The fallback (probe A1 refused): the texture grows one tile past the parent on the scrolling
-- axis, on the side it slides from, tiles, and slides one tile per cycle with a Translation
-- animation. The parent clips it, so the extra tile never draws outside the bar.
local function scroller(h, name, parent, texture, period, u, v, blend, alpha)
    local tex = h.kit:Texture(name, parent, "OVERLAY")
    tex:SetTexture(texturePath(texture), "REPEAT", "REPEAT")
    tex:SetBlendMode(blend or "ADD")
    tex:SetAllPoints(parent)
    tex:SetAlpha(alpha or 1)
    tex:SetVertexColor(h.r, h.g, h.b, 1)
    local info = ns.Textures.Info(texture) or {}
    local tileW, tileH = info.width or 64, info.height or 16
    local key = "vcl-fx-" .. name
    local function fallback()
        parent:SetClipsChildren(true)
        tex:ClearAllPoints()
        -- A texture that slides left (u > 0) or up (v > 0) grows right or down; one that slides
        -- right or down grows left or up, so no edge of the parent is ever left uncovered.
        tex:SetPoint("TOPLEFT", parent, "TOPLEFT", (u < 0) and -tileW or 0, (v < 0) and tileH or 0)
        tex:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", (u > 0) and tileW or 0, (v > 0) and -tileH or 0)
        tex:SetHorizTile(true)
        tex:SetVertTile(true)
        local x = (u > 0 and -tileW) or (u < 0 and tileW) or 0
        local y = (v > 0 and tileH) or (v < 0 and -tileH) or 0
        ns.Animate.Play(tex, {
            kind = "slide",
            x = x,
            y = y,
            duration = period,
            smoothing = "NONE",
            loop = "REPEAT",
            ambient = true,
            speed = h.speed,
            key = key .. "-fallback",
        })
    end
    ambient(h, tex, {
        key = key,
        spec = {
            kind = "scroll",
            u = u,
            v = v,
            duration = period,
            loop = "REPEAT",
            ambient = true,
            speed = h.speed,
            key = key,
        },
        fallback = fallback,
    })
    return tex
end

-- A soft pulse texture (alpha BOUNCE) over `parent`.
local function pulse(h, name, parent, period, low, rest)
    local tex = h.kit:Texture(name, parent, "OVERLAY")
    tex:SetTexture(texturePath("glow-core"))
    tex:SetBlendMode("ADD")
    tex:SetAllPoints(parent)
    tex:SetVertexColor(h.r, h.g, h.b, 1)
    ambient(h, tex, {
        key = "vcl-fx-" .. name,
        spec = {
            kind = "fade",
            from = low or 0.25,
            to = 1,
            duration = period / 2,
            smoothing = "IN_OUT",
            loop = "BOUNCE",
            ambient = true,
            rest = rest,
            speed = h.speed,
            key = "vcl-fx-" .. name,
        },
    })
    return tex
end

-- ---------------------------------------------------------------------------------------------
-- The 14 effects (spec section 6.3). Default periods are slow on purpose; `speed` divides them.
-- ---------------------------------------------------------------------------------------------

-- An eased loss bar under an instant bar: after a loss, the eased bar drains behind the instant
-- one. Built as the probe A3 fallback (loss chunk only, no clip).
function Build.wake(h)
    local lr, lg, lb, la = rgba(h.opts.lossColor, "$destructive")
    local gr, gg, gb, ga = rgba(h.opts.gainColor or h.opts.color, "$primary")
    followBar(h, "loss", nil, lr, lg, lb, la, true)
    local main = followBar(h, "main", nil, gr, gg, gb, ga, false)
    main:SetFrameLevel(frameLevelOf(h.kit.root) + 1)
end

local function currentTexture()
    return hasTexture("flow-noise-wide") and "flow-noise-wide" or "flow-noise"
end

function Build.current(h)
    local clip = fillClip(h)
    scroller(h, "current", clip, currentTexture(), 8, 1, 0, "ADD", 0.6)
end

function Build.undertow(h)
    local clip = fillClip(h)
    scroller(h, "undertow-a", clip, currentTexture(), 9, 1, 0, "ADD", 0.45)
    scroller(h, "undertow-b", clip, currentTexture(), 13, -1, 0, "ADD", 0.45)
end

local UPDRAFT_SPRITES = 6

function Build.updraft(h)
    local overlay = front(h, 24)
    local height = ns.Secrets.Number(h.bar:GetHeight(), 14)
    for i = 1, UPDRAFT_SPRITES do
        local name = "updraft-" .. i
        local tex = h.kit:Texture(name, overlay, "OVERLAY")
        tex:SetTexture(texturePath("dot-glow"))
        tex:SetBlendMode("ADD")
        tex:SetSize(6, 6)
        tex:SetPoint("BOTTOM", overlay, "BOTTOMRIGHT", -2 - ((i * 7) % 20), 0)
        tex:SetVertexColor(h.r, h.g, h.b, 1)
        tex:SetAlpha(0)
        ambient(h, tex, {
            key = "vcl-fx-" .. name,
            specs = {
                { kind = "slide", x = 0, y = height, duration = 2.5, smoothing = "OUT" },
                { kind = "fade", from = 1, to = 0, duration = 2.5, smoothing = "IN" },
            },
            opts = {
                key = "vcl-fx-" .. name,
                loop = "REPEAT",
                ambient = true,
                rest = 0,
                speed = h.speed,
                startDelay = (i - 1) * 2.5 / UPDRAFT_SPRITES,
            },
        })
    end
end

Build["edge-lamp"] = function(h)
    local overlay = front(h, 16)
    local tex = h.kit:Texture("lamp", overlay, "OVERLAY")
    tex:SetTexture(texturePath("glow-core"))
    tex:SetBlendMode("ADD")
    tex:SetPoint("CENTER", overlay, "RIGHT")
    tex:SetSize(24, ns.Secrets.Number(h.bar:GetHeight(), 14) * 2)
    tex:SetVertexColor(h.r, h.g, h.b, 1)
    ambient(h, tex, {
        key = "vcl-fx-lamp",
        spec = {
            kind = "fade",
            from = 0.35,
            to = 1,
            duration = 1,
            smoothing = "IN_OUT",
            loop = "BOUNCE",
            ambient = true,
            rest = 0.6,
            speed = h.speed,
            key = "vcl-fx-lamp",
        },
    })
end

function Build.wavefront(h)
    local overlay = front(h, 8)
    scroller(h, "wave", overlay, "wave-edge", 3, 0, 1, "ADD", 0.9)
end

function Build.sheen(h)
    local root = h.kit.root
    root:SetClipsChildren(true)
    local tex = h.kit:Texture("sheen", root, "OVERLAY")
    tex:SetTexture(texturePath("sheen-band"))
    tex:SetBlendMode("ADD")
    tex:SetPoint("TOPRIGHT", root, "TOPLEFT")
    tex:SetPoint("BOTTOMRIGHT", root, "BOTTOMLEFT")
    tex:SetWidth(48)
    tex:SetVertexColor(h.r, h.g, h.b, 1)
    local width = ns.Secrets.Number(h.bar:GetWidth(), 200)
    local sweep = 1.2
    ambient(h, tex, {
        key = "vcl-fx-sheen",
        spec = {
            kind = "slide",
            x = width + 48,
            y = 0,
            duration = sweep,
            delay = 5 - sweep,
            smoothing = "IN_OUT",
            loop = "REPEAT",
            ambient = true,
            speed = h.speed,
            startDelay = 1,
            key = "vcl-fx-sheen",
        },
    })
end

function Build.ping(h)
    local overlay = front(h, 16)
    local tex = h.kit:Texture("ping", overlay, "OVERLAY")
    tex:SetTexture(texturePath("glow-core"))
    tex:SetBlendMode("ADD")
    tex:SetPoint("CENTER", overlay, "RIGHT")
    tex:SetSize(24, 24)
    tex:SetVertexColor(h.r, h.g, h.b, 1)
    tex:SetAlpha(0)
    h.oneshots[#h.oneshots + 1] = {
        region = tex,
        specs = {
            { kind = "scale", from = 0.5, to = 1.6, duration = 0.4 },
            { kind = "fade", from = 1, to = 0, duration = 0.4 },
        },
        opts = { key = "vcl-fx-ping", speed = h.speed },
    }
end

-- Visible below the low threshold: a step curve, 1 under `low` and 0 from it.
function Build.redline(h)
    local low = levelOpt(h.thresholds.low, LOW)
    local gate = curveContainer(h, "redline-gate", { { 0, 1 }, { low, 0 } }, true, 0)
    pulse(h, "redline", gate, 1.2, 0.3, 1)
end

-- A slow pulse above the low threshold and a fast one below, crossfaded by complementary curves.
function Build.throb(h)
    local low = levelOpt(h.thresholds.low, LOW)
    local a, b = clamp01(low - 0.1), clamp01(low + 0.1)
    local slow = curveContainer(h, "throb-slow", { { a, 0 }, { b, 1 } }, false, 1)
    local fast = curveContainer(h, "throb-fast", { { a, 1 }, { b, 0 } }, false, 0)
    pulse(h, "throb-slow-pulse", slow, 2, 0.2, 0.6)
    pulse(h, "throb-fast-pulse", fast, 0.8, 0.2, 0.6)
end

local BRIM_SPRITES = 3

-- Sparkles near full: a step curve, 0 under `high` and 1 from it.
function Build.brim(h)
    local high = levelOpt(h.thresholds.high, HIGH)
    local gate = curveContainer(h, "brim-gate", { { 0, 0 }, { high, 1 } }, true, 0)
    for i = 1, BRIM_SPRITES do
        local name = "brim-" .. i
        local tex = h.kit:Texture(name, gate, "OVERLAY")
        tex:SetTexture(texturePath("twinkle"))
        tex:SetBlendMode("ADD")
        tex:SetSize(10, 10)
        tex:SetPoint("CENTER", gate, "RIGHT", -6 - (i - 1) * 14, (i % 2 == 0) and 2 or -2)
        tex:SetVertexColor(h.r, h.g, h.b, 1)
        ambient(h, tex, {
            key = "vcl-fx-" .. name,
            spec = {
                kind = "fade",
                from = 0,
                to = 1,
                duration = 1.5,
                smoothing = "IN_OUT",
                loop = "BOUNCE",
                ambient = true,
                rest = 1,
                speed = h.speed,
                startDelay = (i - 1) * 3 / BRIM_SPRITES,
                key = "vcl-fx-" .. name,
            },
        })
    end
end

-- Three tinted fills, each in a container crossfaded by a curve: low, middle and high.
function Build.spectrum(h)
    local layers = {
        { "spectrum-low", "$destructive", { { 0.2, 1 }, { 0.45, 0 } }, 0 },
        { "spectrum-mid", "$warning", { { 0.2, 0 }, { 0.45, 1 }, { 0.55, 1 }, { 0.8, 0 } }, 0 },
        { "spectrum-high", "$success", { { 0.55, 0 }, { 0.8, 1 } }, 1 },
    }
    for _, layer in ipairs(layers) do
        local container = curveContainer(h, layer[1] .. "-gate", layer[3], false, layer[4])
        local r, g, b, a = rgba(layer[2])
        followBar(h, layer[1], container, r, g, b, a, false)
    end
end

function Build.barber(h)
    local clip = fillClip(h)
    scroller(h, "barber", clip, "stripes", 4, 1, 1, "BLEND", 0.35)
end

function Build.breathe(h)
    local tex = h.kit:Texture("breathe", h.kit.root, "OVERLAY")
    tex:SetTexture(fillAsset(h.fill))
    tex:SetBlendMode("ADD")
    if h.fill then
        tex:SetAllPoints(h.fill)
    else
        tex:SetAllPoints(h.kit.root)
    end
    tex:SetVertexColor(h.r, h.g, h.b, 1)
    tex:SetAlpha(0)
    ambient(h, tex, {
        key = "vcl-fx-breathe",
        spec = {
            kind = "fade",
            from = 0,
            to = 0.15,
            duration = 2,
            smoothing = "IN_OUT",
            loop = "BOUNCE",
            ambient = true,
            rest = 0,
            speed = h.speed,
            key = "vcl-fx-breathe",
        },
    })
end

-- id, label, groups (AnimationGroups it plays, for the cap), default color, needs.
local EFFECTS = {
    { id = "wake", label = "Wake", groups = 0 },
    { id = "current", label = "Current", groups = 1, color = "$highlight" },
    { id = "undertow", label = "Undertow", groups = 2, color = "$highlight" },
    { id = "updraft", label = "Updraft", groups = UPDRAFT_SPRITES, color = "$highlight" },
    { id = "edge-lamp", label = "Edge lamp", groups = 1, color = "$highlight" },
    { id = "wavefront", label = "Wavefront", groups = 1, color = "$highlight" },
    { id = "sheen", label = "Sheen", groups = 1, color = "#ffffff" },
    { id = "ping", label = "Ping", groups = 1, color = "#ffffff" },
    { id = "redline", label = "Redline", groups = 1, color = "$destructive" },
    { id = "throb", label = "Throb", groups = 2, color = "$destructive" },
    { id = "brim", label = "Brim", groups = BRIM_SPRITES, color = "#ffffff" },
    { id = "spectrum", label = "Spectrum", groups = 0 },
    { id = "barber", label = "Barber", groups = 1, color = "#ffffff" },
    { id = "breathe", label = "Breathe", groups = 1, color = "#ffffff" },
}
local byId = {}
for _, e in ipairs(EFFECTS) do
    byId[e.id] = e
end

local PRESETS = {
    { id = "molten", label = "Molten", texture = "bar-fire", effects = { "current", "edge-lamp" }, color = "$warning" },
    { id = "frost", label = "Frost", texture = "bar-frost", effects = { "sheen", "wavefront" }, color = "$info" },
    {
        id = "arcane",
        label = "Arcane",
        texture = "bar-arcane",
        effects = { "undertow", "updraft" },
        color = "$primary",
    },
    {
        id = "verdant",
        label = "Verdant",
        texture = "bar-nature",
        effects = { "breathe", "updraft" },
        color = "$success",
    },
    { id = "void", label = "Void", texture = "bar-shadow", effects = { "current", "throb" }, color = "$tertiary" },
    { id = "holy", label = "Holy", texture = "bar-holy", effects = { "sheen", "brim" }, color = "$highlight" },
    { id = "class", label = "Class", texture = "bar-soft", effects = { "sheen" }, color = "class:player" },
}
local presetById = {}
for _, p in ipairs(PRESETS) do
    presetById[p.id] = p
end

-- ---------------------------------------------------------------------------------------------
-- Playing
-- ---------------------------------------------------------------------------------------------

local function playOne(p)
    if p.specs then
        return ns.Animate.Group(p.region, p.specs, p.opts)
    end
    return ns.Animate.Play(p.region, p.spec)
end

function startAmbient(h)
    if h.released or not h.kit.root:IsVisible() then
        return
    end
    for _, p in ipairs(h.plays) do
        local group = playOne(p)
        if not group and p.fallback and not ns.Animate.IsReducedMotion() then
            p.fallback()
        end
    end
end

function stopAmbient(h)
    for _, p in ipairs(h.plays) do
        ns.Animate.Stop(p.region, p.key)
        if p.fallback then
            ns.Animate.Stop(p.region, p.key .. "-fallback")
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Feeding values
-- ---------------------------------------------------------------------------------------------

local EASE = function()
    return Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
end

-- Our bars and the caller's bar get the range and value; nothing is read.
local function feedBars(statusBar, state, value, low, high, smooth, withCaller)
    local ease = EASE()
    local hasRange = type(low) ~= "nil" and type(high) ~= "nil"
    if withCaller then
        if hasRange then
            ns.Secrets.FeedRange(statusBar, low, high)
        end
        ns.Secrets.FeedValue(statusBar, value, smooth and ease or nil)
    end
    for _, key in ipairs(state.order) do
        for _, entry in ipairs(state.handles[key].bars) do
            if hasRange then
                ns.Secrets.FeedRange(entry.bar, low, high)
            end
            ns.Secrets.FeedValue(entry.bar, value, (entry.eased or smooth) and ease or nil)
        end
    end
end

-- The still look: full bars, each curve container at its still alpha.
local function still(state)
    for _, key in ipairs(state.order) do
        local h = state.handles[key]
        for _, entry in ipairs(h.bars) do
            ns.Secrets.FeedRange(entry.bar, 0, 1)
            ns.Secrets.FeedValue(entry.bar, 1)
        end
        for _, c in ipairs(h.curves) do
            c.container:SetAlpha(c.still)
        end
    end
end

local function feedUnit(statusBar, state)
    local source = state.source
    local unit, power = source.unit, source.power
    local value, max
    if power ~= nil then
        value, max = UnitPower(unit, power), UnitPowerMax(unit, power)
    else
        value, max = UnitHealth(unit), UnitHealthMax(unit)
    end
    feedBars(statusBar, state, value, 0, max, false, true)
    for _, key in ipairs(state.order) do
        for _, c in ipairs(state.handles[key].curves) do
            local alpha
            if power ~= nil then
                alpha = UnitPowerPercent(unit, power, false, c.curve)
            else
                alpha = UnitHealthPercent(unit, true, c.curve)
            end
            ns.Secrets.FeedAlpha(c.container, alpha)
        end
    end
end

local function feedFromUnit(statusBar)
    local state = bars[statusBar]
    if not state or not state.source or state.source.unit == nil then
        return
    end
    if not pcall(feedUnit, statusBar, state) then
        still(state)
    end
end

-- Unit watchers: one frame per unit token, one dirty set, one shared flush.
local watchers = {} -- unit -> { frame, bars = weak set }
local frameUnit = setmetatable({}, { __mode = "k" }) -- watcher frame -> unit
local dirty = {}
local flushQueued = false

-- Two sets that swap, so the flush makes no table: a unit marked dirty while the flush runs (a
-- caller's OnValueChanged script that attaches another effect) goes into the fresh set and gets the
-- next flush, and the set being walked never gains a key mid-walk.
local spare = {}
local function flush()
    flushQueued = false
    local walking = dirty
    dirty, spare = spare, walking
    for unit in pairs(walking) do
        walking[unit] = nil
        local w = watchers[unit]
        if w then
            for statusBar in pairs(w.bars) do
                feedFromUnit(statusBar)
            end
        end
    end
end

local function markDirty(unit)
    dirty[unit] = true
    if not flushQueued then
        flushQueued = true
        C_Timer.After(0, flush)
    end
end

local function onUnitEvent(frame)
    local unit = frameUnit[frame]
    if unit then
        markDirty(unit)
    end
end

local HEALTH_EVENTS = { "UNIT_HEALTH", "UNIT_MAXHEALTH" }
local POWER_EVENTS = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER" }

-- The events that point a unit token at a different unit. No health or power event fires then,
-- so without these a bar would keep the old unit's value until the new one's changes.
local TOKEN_EVENTS = {
    target = "PLAYER_TARGET_CHANGED",
    focus = "PLAYER_FOCUS_CHANGED",
    mouseover = "UPDATE_MOUSEOVER_UNIT",
}
local NUMBERED_EVENTS = {
    party = "GROUP_ROSTER_UPDATE",
    raid = "GROUP_ROSTER_UPDATE",
    partypet = "GROUP_ROSTER_UPDATE",
    raidpet = "GROUP_ROSTER_UPDATE",
    nameplate = "NAME_PLATE_UNIT_ADDED",
    arena = "ARENA_OPPONENT_UPDATE",
    boss = "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
}

-- Registers on `frame` the events that can reassign `unit` (and, for "<unit>target", its base).
local function registerReassign(frame, unit)
    unit = string.lower(unit)
    local base = string.match(unit, "^(.+)target$")
    if base then
        frame:RegisterUnitEvent("UNIT_TARGET", base)
        registerReassign(frame, base)
        return
    end
    if TOKEN_EVENTS[unit] then
        frame:RegisterEvent(TOKEN_EVENTS[unit])
    elseif unit == "pet" then
        frame:RegisterUnitEvent("UNIT_PET", "player")
    else
        local prefix = string.match(unit, "^(%a+)%d+$")
        if prefix and NUMBERED_EVENTS[prefix] then
            frame:RegisterEvent(NUMBERED_EVENTS[prefix])
        end
    end
end

-- Registers the events the unit's bars need: health, power, both or none.
local function registerWatcher(unit)
    local w = watchers[unit]
    if not w then
        return
    end
    local health, power = false, false
    for statusBar in pairs(w.bars) do
        local state = bars[statusBar]
        local source = state and state.source
        if source and source.unit == unit then
            if source.power ~= nil then
                power = true
            else
                health = true
            end
        end
    end
    w.frame:UnregisterAllEvents()
    if health then
        for _, event in ipairs(HEALTH_EVENTS) do
            w.frame:RegisterUnitEvent(event, unit)
        end
    end
    if power then
        for _, event in ipairs(POWER_EVENTS) do
            w.frame:RegisterUnitEvent(event, unit)
        end
    end
    if health or power then
        registerReassign(w.frame, unit)
    end
end

local function watch(statusBar, unit)
    local w = watchers[unit]
    if not w then
        local frame = CreateFrame("Frame")
        frame:SetScript("OnEvent", onUnitEvent)
        w = { frame = frame, bars = setmetatable({}, { __mode = "k" }) }
        watchers[unit] = w
        frameUnit[frame] = unit
    end
    w.bars[statusBar] = true
    registerWatcher(unit)
    markDirty(unit)
end

local function unwatch(statusBar, unit)
    local w = watchers[unit]
    if not w then
        return
    end
    w.bars[statusBar] = nil
    registerWatcher(unit)
end

-- A copy of a source, checked: a plain unit token string, or a plain level. nil otherwise.
local function sourceOf(source)
    if type(source) ~= "table" then
        return nil
    end
    local unit = ns.Secrets.String(source.unit, nil)
    if unit then
        return { unit = unit, power = ns.Secrets.Number(source.power, nil) }
    end
    if plainNumber(source.level) then
        return { level = clamp01(source.level) }
    end
    return nil
end

local function setSource(statusBar, state, source)
    local old = state.source and state.source.unit
    state.source = source
    if old and old ~= (source and source.unit) then
        unwatch(statusBar, old)
    end
    if source and source.unit then
        watch(statusBar, source.unit)
    end
end

-- ---------------------------------------------------------------------------------------------
-- Public API
-- ---------------------------------------------------------------------------------------------

local function needsMedia(entry)
    return entry.needs == "media" and not hasTexture("bar-soft")
end

local function release(state, key)
    local h = state.handles[key]
    if not h then
        return
    end
    h.released = true
    stopAmbient(h)
    for _, o in ipairs(h.oneshots) do
        ns.Animate.Stop(o.region, o.opts.key)
    end
    groupsInUse = groupsInUse - h.groups
    state.handles[key] = nil
    for i, k in ipairs(state.order) do
        if k == key then
            table.remove(state.order, i)
            break
        end
    end
    releaseKit(h.kit)
end

--- Builds an effect on a StatusBar the caller owns. Returns a handle { id, key }, or nil and
--- "cap", "needs-media" or "unknown".
function BarEffects.Attach(statusBar, id, opts)
    if type(statusBar) ~= "table" then
        error("VCL.BarEffects.Attach(statusBar, id, opts): statusBar must be a StatusBar", 2)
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
    local state = bars[statusBar]
    if not state then
        state = { handles = {}, order = {} }
        bars[statusBar] = state
    end
    local replacing = state.handles[key]
    local count = #state.order - (replacing and 1 or 0)
    local groups = groupsInUse - (replacing and replacing.groups or 0)
    if count >= BarEffects.MAX_PER_BAR or groups + entry.groups > BarEffects.MAX_GROUPS then
        return nil, "cap"
    end
    if replacing then
        release(state, key)
    end

    local kit = takeKit(id)
    local root = kit.root
    root:SetParent(statusBar)
    root:ClearAllPoints()
    root:SetAllPoints(statusBar)
    root:SetFrameLevel(frameLevelOf(statusBar) + 1)
    root:SetClipsChildren(false)
    local intensity = plainNumber(opts.intensity) and clamp01(opts.intensity) or 1
    root:SetAlpha(intensity)

    local r, g, b = rgba(opts.color or entry.color, "#ffffff")
    local h = {
        id = id,
        key = key,
        bar = statusBar,
        kit = kit,
        opts = opts,
        fill = fillOf(statusBar),
        speed = plainNumber(opts.speed) and opts.speed > 0 and opts.speed or 1,
        thresholds = type(opts.thresholds) == "table" and opts.thresholds or {},
        r = r,
        g = g,
        b = b,
        bars = {},
        curves = {},
        plays = {},
        oneshots = {},
        groups = entry.groups,
    }
    kit.handle = h
    local ok, err = pcall(Build[id], h)
    if not ok then
        kit.handle = nil
        releaseKit(kit)
        ns.Report("VCL.BarEffects: " .. tostring(err))
        return nil, "unknown"
    end
    state.handles[key] = h
    state.order[#state.order + 1] = key
    groupsInUse = groupsInUse + h.groups
    -- A pooled root was hidden: showing it runs its OnShow hook, which starts the ambient groups
    -- when the bar is visible. A new root is already shown, so it starts them below.
    local wasShown = root:IsShown()
    root:Show()

    local source = sourceOf(opts.source)
    if source then
        setSource(statusBar, state, source)
    end
    if state.source and state.source.level then
        BarEffects.SetLevel(statusBar, state.source.level)
    elseif state.source and state.source.unit then
        markDirty(state.source.unit)
    end
    if wasShown then
        startAmbient(h)
    end

    local public = { id = id, key = key }
    internal[public] = h
    return public
end

--- Stops and releases one effect (by key), or every effect on the bar.
function BarEffects.Detach(statusBar, key)
    local state = bars[statusBar]
    if not state then
        return
    end
    if key ~= nil then
        release(state, key)
    else
        for i = #state.order, 1, -1 do
            release(state, state.order[i])
        end
    end
    if #state.order == 0 then
        setSource(statusBar, state, nil)
        bars[statusBar] = nil
    end
end

--- Passes a value (secret or not) and its range to the caller's bar and to every effect bar of
--- ours, without reading them. `smooth` eases with ExponentialEaseOut.
function BarEffects.SetValue(statusBar, value, low, high, smooth)
    local state = bars[statusBar] or { handles = {}, order = {} }
    feedBars(statusBar, state, value, low, high, smooth and true or false, true)
end

--- A plain 0..1 level for a bar whose effects preview a level: our bars and every curve follow it.
function BarEffects.SetLevel(statusBar, level)
    local state = bars[statusBar]
    if not state or not plainNumber(level) then
        return
    end
    level = clamp01(level)
    state.level = level
    feedBars(statusBar, state, level, 0, 1, false, false)
    for _, key in ipairs(state.order) do
        for _, c in ipairs(state.handles[key].curves) do
            c.container:SetAlpha(clamp01(c.curve:Evaluate(level)))
        end
    end
end

--- Plays the bar's one-shot effects now (ping).
function BarEffects.Ping(statusBar)
    local state = bars[statusBar]
    if not state then
        return
    end
    for _, key in ipairs(state.order) do
        for _, o in ipairs(state.handles[key].oneshots) do
            ns.Animate.Group(o.region, o.specs, o.opts)
        end
    end
end

--- Sets a preset's bar texture and tint and attaches its effects, after detaching the bar's
--- effects. Without the media AddOn it uses VCL's "white" texture. Returns the handles attached.
function BarEffects.ApplyPreset(statusBar, presetId, opts)
    local preset = presetById[presetId]
    if not preset then
        return nil, "unknown"
    end
    BarEffects.Detach(statusBar)
    local texture = hasTexture(preset.texture) and preset.texture or "white"
    pcall(function()
        statusBar:SetStatusBarTexture(texturePath(texture))
    end)
    local r, g, b, a = rgba(preset.color, "#ffffff")
    pcall(function()
        statusBar:SetStatusBarColor(r, g, b, a)
    end)
    local handles = {}
    for _, effect in ipairs(preset.effects) do
        local each = {}
        for k, v in pairs(type(opts) == "table" and opts or {}) do
            each[k] = v
        end
        each.key = nil
        if each.color == nil then
            each.color = preset.color
        end
        local handle = BarEffects.Attach(statusBar, effect, each)
        if handle then
            handles[#handles + 1] = handle
        end
    end
    return handles
end

--- The built effects, as new tables: { id, label, needs? }.
function BarEffects.Effects()
    local out = {}
    for _, e in ipairs(EFFECTS) do
        out[#out + 1] = { id = e.id, label = e.label, needs = needsMedia(e) and "media" or nil }
    end
    return out
end

--- The presets, as new tables: { id, label, texture, effects, color, needs? }.
function BarEffects.Presets()
    local out = {}
    for _, p in ipairs(PRESETS) do
        local effects = {}
        for i, id in ipairs(p.effects) do
            effects[i] = id
        end
        out[#out + 1] = {
            id = p.id,
            label = p.label,
            texture = p.texture,
            effects = effects,
            color = p.color,
            needs = (not hasTexture(p.texture)) and "media" or nil,
        }
    end
    return out
end

ns.BarEffects = BarEffects
VCL.BarEffects = {
    Attach = BarEffects.Attach,
    Detach = BarEffects.Detach,
    SetValue = BarEffects.SetValue,
    SetLevel = BarEffects.SetLevel,
    Ping = BarEffects.Ping,
    ApplyPreset = BarEffects.ApplyPreset,
    Effects = BarEffects.Effects,
    Presets = BarEffects.Presets,
}
