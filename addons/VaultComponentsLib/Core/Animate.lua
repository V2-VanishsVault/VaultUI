-- VCL.Animate: motion on top of Blizzard's AnimationGroups, with durations from motion tokens.
--
--   VCL.Animate.Play(region, spec)                 -> group or nil
--   VCL.Animate.Group(region, specs, opts)         -> group or nil (since contract 0.8)
--   VCL.Animate.Fade(region, fromAlpha, toAlpha, opts)
--   VCL.Animate.Scale(region, from, to, opts)      from/to: a number or { x, y }
--   VCL.Animate.Slide(region, x, y, opts)          offset in UI units
--   VCL.Animate.Rotate(region, degrees, opts)
--   VCL.Animate.Color(region, fromRef, toRef, opts) vertex color, color references or { r, g, b, a }
--   VCL.Animate.Flipbook(region, rows, columns, frames, opts)
--   VCL.Animate.Path(region, points, opts)         points: { { x, y }, ... }, curve SMOOTH or NONE
--   VCL.Animate.Stop(region, key)
--   VCL.Animate.SetReducedMotion(on), VCL.Animate.IsReducedMotion()
--
-- spec fields: kind (fade, scale, slide, rotate, color, flipbook, path, scroll), the kind's own
-- fields, duration (a duration token "fast", "standard", "emphasis", "instant", or seconds; default
-- "standard"), delay (seconds, each cycle), smoothing (NONE, IN, OUT, IN_OUT; default OUT, NONE for
-- scroll), loop (NONE, REPEAT, BOUNCE; default NONE, REPEAT for scroll), key (default the kind: one
-- group per region and key, reused on every play), host (picks the style whose tokens give
-- durations), onFinished(region). Since contract 0.8 also: u and v (scroll), ambient, rest,
-- startDelay, speed and hold.
--
-- hold (seconds, or true for 3600; since contract 0.8, ADR-0057) gives the group's last animation
-- that end delay (SetEndDelay), so its end state stays on screen until Stop: a button pressed
-- down stays at its pressed scale while the mouse is held. It is not divided by speed. Under
-- reduced motion there is nothing to hold (scale and the other passing kinds are skipped).
--
-- scroll is a TextureCoordTranslation animation (the texture must use wrap mode REPEAT). It is
-- created under pcall: if the client refuses it, or makes one without SetOffset (Forever 1.60.1;
-- probe A1), Play and Group return nil without an error, and from then on every scroll returns nil
-- at once so the caller uses its fallback.
--
-- The ticked scroll (internal, ns.Animate.PlayScroll; 2026-12-19): for a caller of ours that wants a
-- scroll to move even where the client refuses one, PlayScroll tries Play first and, when the
-- scroll is refused, moves the texture's coordinates from the library's one shared ticker (a
-- single hidden frame whose OnUpdate is set only while a ticked scroll runs; never one per widget).
-- It keeps Play's meaning: duration, delay, startDelay, speed, u, v, loop (NONE ends at the start
-- coordinates and calls onFinished), ambient, Stop (puts the coordinates back), reduced motion (no
-- movement), the forbidden and combat rules. It pauses while the region is not visible, adds to
-- the coordinates the texture had when it started (eight values, so a transposed strip scrolls
-- along its own u), allocates nothing per tick, and runs at most MAX_TICKED scrolls at once.
-- VCL.Animate.Play itself still returns nil for a refused scroll, so callers with their own
-- fallback (VCL.BarEffects) keep it.
--
-- Group plays several specs in one AnimationGroup (a flipbook at most once); the group-wide fields
-- (key, default "group"; loop; ambient; rest; startDelay; speed; onFinished) come from its opts.
--
-- speed (a plain number above 0, default 1; anything else is reported and counts as 1) divides
-- every duration, every `delay` and startDelay when the group is built. startDelay waits once
-- before the first cycle through a C_Timer.NewTimer that Stop, a new Play on the same key and
-- reduced motion cancel; `delay` is the engine's own start delay and repeats each cycle. A fade
-- sets its `from` alpha when it starts; an ambient fade waiting on startDelay sits at the dimmer
-- end of its fade until then, so staggered sprites do not show still before their turn.
--
-- Reduced motion (one switch, off by default; VaultUI persists it) jumps to the end state at
-- once: a fade sets the alpha, a color sets the vertex color; scale, slide, rotate, path, scroll and
-- flipbook are passing effects that the game undoes when they end, so they are skipped. Either
-- way onFinished runs. An ambient animation (a background loop) is different: it stops and leaves
-- the region still, at its `rest` alpha when one is given, and onFinished does not run (a loop has
-- no end). Turning reduced motion on also stops every running ambient group the same way, and
-- turning it off plays those groups again (unless Stop or a new Play on their key came first).
--
-- Never on a forbidden region, and never on a protected frame in combat: Play does nothing and
-- returns nil when the region is forbidden, or when InCombatLockdown() and the region (or the frame
-- that owns a texture) is protected. IsForbidden and IsProtected can return secrets; a secret or a
-- failed call counts as forbidden or protected. A delayed start checks the combat rule again when
-- its timer fires. Groups live in a weak-keyed table here, never as fields on the region.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Animate = {}

local TYPES = {
    fade = "Alpha",
    scale = "Scale",
    slide = "Translation",
    rotate = "Rotation",
    color = "VertexColor",
    flipbook = "FlipBook",
    path = "Path",
    scroll = "TextureCoordTranslation",
}
Animate.KINDS = TYPES

local SMOOTHING = { NONE = true, IN = true, OUT = true, IN_OUT = true }
local LOOPS = { NONE = true, REPEAT = true, BOUNCE = true }

local reducedMotion = false
-- True once the client refused a TextureCoordTranslation animation (not reported: probe A1 shows it).
local scrollRefused = false
local REFUSED = {}
-- groups[region][key] = { group = AnimationGroup, anims = { { anim, kind, points? }, ... },
--   signature = string, onFinished = fn, ambient = bool, rest = number, timer = handle }
local groups = setmetatable({}, { __mode = "k" })

-- A plain number, never a secret (a secret is never compared, ADR-0016).
local function plainNumber(value)
    return type(value) == "number" and not ns.Secrets.IsSecret(value) and value == value
end

-- Stops a group and cancels its pending startDelay timer.
local function stopEntry(entry)
    entry.paused = nil
    if entry.timer then
        entry.timer:Cancel()
        entry.timer = nil
    end
    entry.group:Stop()
end

-- The alpha an ambient animation leaves on its region when it stops.
local function rest(region, entry)
    if plainNumber(entry.rest) then
        region:SetAlpha(entry.rest)
    end
end

local isProtected

-- Sets the from alpha of the group's fade, when it has one.
local function setFromAlpha(region, entry)
    if entry.fromAlpha ~= nil then
        region:SetAlpha(entry.fromAlpha)
    end
end

-- ---------------------------------------------------------------------------------------------
-- The shared ticker: ticked scrolls (see the header)
-- ---------------------------------------------------------------------------------------------

Animate.MAX_TICKED = 256

-- ticked[i] = entry; tickedBy[region][key] = entry. An entry: region, key, u, v, period, delay,
-- wait (startDelay left), t (seconds into the cycle), cycles, loop, ambient, onFinished, paused,
-- base (the eight coordinates it started from).
local ticked = {}
local tickedBy = setmetatable({}, { __mode = "k" })
-- Entries that ended during a tick, kept here (reused) so their onFinished runs after the loop.
local ended, endedCount = {}, 0

local function setCoords(region, base, du, dv)
    region:SetTexCoord(
        base[1] + du,
        base[2] + dv,
        base[3] + du,
        base[4] + dv,
        base[5] + du,
        base[6] + dv,
        base[7] + du,
        base[8] + dv
    )
end

-- The coordinates the region shows now (UL, LL, UR, LR), or the whole texture when it cannot say.
local function readCoords(region, base)
    local ok, a, b, c, d, e, f, g, h = false, nil, nil, nil, nil, nil, nil, nil, nil
    if type(region.GetTexCoord) == "function" then
        ok, a, b, c, d, e, f, g, h = pcall(region.GetTexCoord, region)
    end
    if ok and plainNumber(a) and plainNumber(b) and plainNumber(c) and plainNumber(d) then
        if plainNumber(h) then
            base[1], base[2], base[3], base[4], base[5], base[6], base[7], base[8] = a, b, c, d, e, f, g, h
        else
            -- A four-value answer: left, right, top, bottom.
            base[1], base[2], base[3], base[4], base[5], base[6], base[7], base[8] = a, c, a, d, b, c, b, d
        end
    else
        base[1], base[2], base[3], base[4], base[5], base[6], base[7], base[8] = 0, 0, 0, 1, 1, 0, 1, 1
    end
end

local onTick

local function syncTicker()
    if #ticked > 0 then
        if not Animate.ticker then
            Animate.ticker = CreateFrame("Frame")
        end
        if not Animate.ticker:GetScript("OnUpdate") then
            Animate.ticker:SetScript("OnUpdate", onTick)
        end
    elseif Animate.ticker and Animate.ticker:GetScript("OnUpdate") then
        Animate.ticker:SetScript("OnUpdate", nil)
    end
end

-- Removes an entry from both lists and puts the region's coordinates back.
local function untick(entry)
    for i = #ticked, 1, -1 do
        if ticked[i] == entry then
            ticked[i] = ticked[#ticked]
            ticked[#ticked] = nil
            break
        end
    end
    local byKey = tickedBy[entry.region]
    if byKey and byKey[entry.key] == entry then
        byKey[entry.key] = nil
    end
    setCoords(entry.region, entry.base, 0, 0)
    syncTicker()
end

local function stopTicked(region, key)
    local byKey = tickedBy[region]
    if not byKey then
        return
    end
    for k, entry in pairs(byKey) do
        if key == nil or k == key then
            untick(entry)
        end
    end
end

-- Moves one entry on by `elapsed` seconds. True when a one-shot reached its end.
local function advance(entry, elapsed)
    if entry.paused or not entry.region:IsVisible() then
        return false
    end
    if entry.wait > 0 then
        entry.wait = entry.wait - elapsed
        if entry.wait > 0 then
            return false
        end
        elapsed = -entry.wait
        entry.wait = 0
    end
    local cycle = entry.delay + entry.period
    local t = entry.t + elapsed
    if t >= cycle then
        if entry.loop == "NONE" then
            return true
        end
        local passed = math.floor(t / cycle)
        entry.cycles = (entry.cycles + passed) % 2
        t = t - passed * cycle
    end
    entry.t = t
    local phase = t - entry.delay
    phase = phase > 0 and phase / entry.period or 0
    if entry.loop == "BOUNCE" and entry.cycles == 1 then
        phase = 1 - phase
    end
    setCoords(entry.region, entry.base, entry.u * phase, entry.v * phase)
    return false
end

function onTick(_, elapsed)
    if not plainNumber(elapsed) or elapsed <= 0 then
        return
    end
    for i = #ticked, 1, -1 do
        local entry = ticked[i]
        if entry and advance(entry, elapsed) then
            endedCount = endedCount + 1
            ended[endedCount] = entry
        end
    end
    while endedCount > 0 do
        local entry = ended[endedCount]
        ended[endedCount] = nil
        endedCount = endedCount - 1
        untick(entry)
        if entry.onFinished then
            ns.Safe.Call(entry.onFinished, entry.region)
        end
    end
end

--- Turns reduced motion on or off for every animation the library plays. Turning it on stops
--- every running ambient group and leaves its region at its rest alpha; turning it off plays
--- those groups again.
function Animate.SetReducedMotion(on)
    reducedMotion = on and true or false
    -- Ticked scrolls: still under reduced motion (a one-shot ends at once), moving again after.
    for i = #ticked, 1, -1 do
        local entry = ticked[i]
        if reducedMotion then
            if entry.ambient or entry.loop ~= "NONE" then
                entry.paused = true
                entry.t, entry.cycles = 0, 0
                setCoords(entry.region, entry.base, 0, 0)
            else
                untick(entry)
                if entry.onFinished then
                    ns.Safe.Call(entry.onFinished, entry.region)
                end
            end
        else
            entry.paused = nil
        end
    end
    for region, byKey in pairs(groups) do
        for _, entry in pairs(byKey) do
            if reducedMotion then
                if entry.ambient and (entry.timer or entry.group:IsPlaying()) then
                    stopEntry(entry)
                    rest(region, entry)
                    entry.paused = true
                end
            elseif entry.paused then
                entry.paused = nil
                if not (InCombatLockdown() and isProtected(region)) then
                    setFromAlpha(region, entry)
                    entry.group:Play()
                end
            end
        end
    end
end

function Animate.IsReducedMotion()
    return reducedMotion
end

--- Seconds for a duration token or a number. Unknown names fall back to "standard".
function Animate.Duration(value, host)
    if type(value) == "number" then
        return value
    end
    local tokens = ns.Style.Tokens(ns.Style.Active(host))
    local durations = tokens.duration or {}
    return durations[value or "standard"] or durations.standard or 0.2
end

-- True when a guarded boolean query says yes, fails, or answers with a secret: a secret is never
-- tested in an `if` (ADR-0016), and the careful answer is "yes".
local function claims(object, method)
    if type(object[method]) ~= "function" then
        return false
    end
    local ok, value = pcall(object[method], object)
    return not ok or ns.Secrets.IsSecret(value) or value == true
end

-- True when the region is forbidden: no method may be called on it.
local function isForbidden(region)
    return claims(region, "IsForbidden")
end

-- True when the region is a protected frame, or a texture or font string owned by one. A failed
-- call or a secret answer counts as protected.
function isProtected(region)
    local target = region
    if not (target.IsProtected and target.IsObjectType and target:IsObjectType("Frame")) then
        target = region.GetParent and region:GetParent() or nil
    end
    if type(target) ~= "table" then
        return false
    end
    return claims(target, "IsForbidden") or claims(target, "IsProtected")
end

local function resolveColor(ref, host)
    local tokens = ns.Style.Tokens(ns.Style.Active(host))
    return ns.Color.Resolve(ref, tokens)
end

-- The end state for reduced motion: only what stays after an animation ends.
local function jumpToEnd(region, spec)
    if spec.kind == "fade" then
        -- The same default as configure(): a fade with no target ends at 1.
        region:SetAlpha(spec.to == nil and 1 or spec.to)
    elseif spec.kind == "color" and region.SetVertexColor then
        local r, g, b, a = resolveColor(spec.to, spec.host)
        if r then
            region:SetVertexColor(r, g, b, a)
        end
    end
end

-- Every spec's end state, then onFinished once.
local function finishAll(region, specs, onFinished)
    for _, spec in ipairs(specs) do
        jumpToEnd(region, spec)
    end
    if onFinished then
        ns.Safe.Call(onFinished, region)
    end
end

local function pair(value, default)
    if type(value) == "table" then
        return value[1] or default, value[2] or value[1] or default
    end
    if value == nil then
        return default, default
    end
    return value, value
end

-- Sets up one animation for its spec. Errors from a bad spec surface to the caller.
local function configureAnim(state, spec, speed)
    local anim = state.anim
    local kind = spec.kind
    if kind == "fade" then
        anim:SetFromAlpha(spec.from or 0)
        anim:SetToAlpha(spec.to or 1)
    elseif kind == "scale" then
        local fx, fy = pair(spec.from, 1)
        local tx, ty = pair(spec.to, 1)
        anim:SetScaleFrom(fx, fy)
        anim:SetScaleTo(tx, ty)
        anim:SetOrigin(spec.origin or "CENTER", 0, 0)
    elseif kind == "slide" then
        anim:SetOffset(spec.x or 0, spec.y or 0)
    elseif kind == "rotate" then
        anim:SetDegrees(spec.degrees or 360)
        anim:SetOrigin(spec.origin or "CENTER", 0, 0)
    elseif kind == "color" then
        local fr, fg, fb, fa = resolveColor(spec.from, spec.host)
        local tr, tg, tb, ta = resolveColor(spec.to, spec.host)
        if not fr or not tr then
            error("VCL.Animate: color needs from and to colors that resolve", 0)
        end
        anim:SetStartColor(CreateColor(fr, fg, fb, fa))
        anim:SetEndColor(CreateColor(tr, tg, tb, ta))
    elseif kind == "flipbook" then
        anim:SetFlipBookRows(spec.rows or 1)
        anim:SetFlipBookColumns(spec.columns or 1)
        anim:SetFlipBookFrames(spec.frames or (spec.rows or 1) * (spec.columns or 1))
        if spec.frameWidth then
            anim:SetFlipBookFrameWidth(spec.frameWidth)
        end
        if spec.frameHeight then
            anim:SetFlipBookFrameHeight(spec.frameHeight)
        end
    elseif kind == "path" then
        if not state.points then
            state.points = {}
        end
        anim:SetCurveType(spec.curve or "SMOOTH")
        for i, point in ipairs(spec.points or {}) do
            local control = state.points[i]
            if not control then
                control = anim:CreateControlPoint(nil, nil, i)
                state.points[i] = control
            end
            control:SetOffset(point[1] or 0, point[2] or 0)
        end
    elseif kind == "scroll" then
        anim:SetOffset(spec.u or 1, spec.v or 0)
    end
    anim:SetDuration(Animate.Duration(spec.duration, spec.host) / speed)
    anim:SetStartDelay((plainNumber(spec.delay) and spec.delay or 0) / speed)
    -- A scroll moves at an even pace, so each cycle meets the next without a seam in speed.
    local default = kind == "scroll" and "NONE" or "OUT"
    local smoothing = spec.smoothing or default
    anim:SetSmoothing(SMOOTHING[smoothing] and smoothing or default)
end

-- The reused group for a region and key, made (or remade for other kinds) on demand. Returns
-- REFUSED when the client will not create a TextureCoordTranslation animation.
local function entryFor(region, key, kinds, signature)
    local byKey = groups[region]
    if not byKey then
        byKey = {}
        groups[region] = byKey
    end
    local entry = byKey[key]
    if entry and entry.signature == signature then
        return entry
    end
    if entry then
        stopEntry(entry)
        byKey[key] = nil
    end
    local group = region:CreateAnimationGroup()
    local anims = {}
    for i, kind in ipairs(kinds) do
        local ok, anim = pcall(group.CreateAnimation, group, TYPES[kind])
        -- Forever 1.60.1 (71542) creates a TextureCoordTranslation without SetOffset, so it
        -- could never move: that counts as refused too (probe A1).
        if kind == "scroll" and ok and anim ~= nil and type(anim.SetOffset) ~= "function" then
            ok = false
        end
        if not ok or anim == nil then
            if kind == "scroll" then
                return REFUSED
            end
            error(anim or ("cannot create " .. TYPES[kind]), 0)
        end
        anims[i] = { anim = anim, kind = kind }
    end
    entry = { group = group, anims = anims, signature = signature }
    group:SetScript("OnFinished", function()
        if entry.onFinished then
            ns.Safe.Call(entry.onFinished, region)
        end
    end)
    byKey[key] = entry
    return entry
end

-- The speed to divide durations by: a plain number above 0, else 1 (a wrong one is reported).
local function speedOf(speed)
    if speed == nil then
        return 1
    end
    if plainNumber(speed) and speed > 0 then
        return speed
    end
    ns.Report("VCL.Animate: speed must be a plain number above 0; using 1")
    return 1
end

-- The end delay `hold` asks for: seconds above 0, true for an hour, else 0.
local function holdOf(hold)
    if hold == true then
        return 3600
    end
    if plainNumber(hold) and hold > 0 then
        return hold
    end
    return 0
end

-- Plays specs (one for Play, several for Group) as one group on region under key.
-- opts: loop, ambient, rest, startDelay, speed, hold, onFinished.
local function run(region, key, specs, opts)
    if isForbidden(region) then
        return nil
    end
    if InCombatLockdown() and isProtected(region) then
        return nil
    end
    local kinds, hasScroll, hasFade = {}, false, false
    for i, spec in ipairs(specs) do
        kinds[i] = spec.kind
        hasScroll = hasScroll or spec.kind == "scroll"
        hasFade = hasFade or spec.kind == "fade"
    end
    if reducedMotion or not region.CreateAnimationGroup then
        -- A group already playing for this key would otherwise finish later and undo the jump.
        Animate.Stop(region, key)
        if opts.ambient then
            rest(region, opts)
            return nil
        end
        finishAll(region, specs, opts.onFinished)
        return nil
    end
    if hasScroll and scrollRefused then
        return nil
    end
    local speed = speedOf(opts.speed)
    local signature = (#specs > 1 or opts.isGroup) and ("group:" .. table.concat(kinds, ",")) or kinds[1]
    local ok, entry = pcall(entryFor, region, key, kinds, signature)
    if ok and entry == REFUSED then
        scrollRefused = true
        -- Not an error: it is what the client can do, and the Testing page's probe A1 shows it.
        return nil
    end
    if ok then
        stopEntry(entry)
        ok, entry = pcall(function()
            local hold = holdOf(opts.hold)
            local last = #entry.anims
            for i, state in ipairs(entry.anims) do
                configureAnim(state, specs[i], speed)
                -- Always set, so a reused group never keeps an earlier play's hold.
                if state.anim.SetEndDelay then
                    state.anim:SetEndDelay(i == last and hold or 0)
                end
            end
            local loop = opts.loop or (hasScroll and "REPEAT" or "NONE")
            entry.group:SetLooping(LOOPS[loop] and loop or "NONE")
            -- A fade keeps its final alpha after the group ends; the other kinds are passing effects.
            entry.group:SetToFinalAlpha(hasFade)
            return entry
        end)
    end
    if not ok then
        ns.Report("VCL.Animate: " .. tostring(entry))
        finishAll(region, specs, opts.onFinished)
        return nil
    end
    entry.onFinished = opts.onFinished
    entry.ambient = opts.ambient and true or false
    entry.rest = opts.rest
    entry.fromAlpha = nil
    local waitAlpha
    for _, spec in ipairs(specs) do
        if spec.kind == "fade" then
            entry.fromAlpha = spec.from or 0
            waitAlpha = math.min(entry.fromAlpha, spec.to or 1)
            break
        end
    end
    local startDelay = opts.startDelay
    if plainNumber(startDelay) and startDelay > 0 then
        startDelay = startDelay / speed
        if not entry.ambient then
            setFromAlpha(region, entry)
        elseif waitAlpha ~= nil then
            region:SetAlpha(waitAlpha)
        end
        local timer
        timer = C_Timer.NewTimer(startDelay, function()
            if entry.timer ~= timer then
                return
            end
            entry.timer = nil
            if InCombatLockdown() and isProtected(region) then
                return
            end
            -- Reduced motion turned on during the wait (an ambient wait was already cancelled then):
            -- jump to the end as an immediate play would.
            if reducedMotion then
                finishAll(region, specs, opts.onFinished)
                return
            end
            setFromAlpha(region, entry)
            entry.group:Play()
        end)
        entry.timer = timer
    else
        setFromAlpha(region, entry)
        entry.group:Play()
    end
    return entry.group
end

--- Plays an animation on a region (one of our own frames, textures or font strings). Returns the
--- AnimationGroup, or nil when it jumped to the end (reduced motion), was refused (protected frame
--- in combat, or a scroll the client refuses) or the spec was wrong (reported to the error handler).
function Animate.Play(region, spec)
    if type(region) ~= "table" or type(spec) ~= "table" or not TYPES[spec.kind] then
        ns.Report("VCL.Animate: Play(region, spec) needs a region and a spec with a known kind")
        return nil
    end
    return run(region, spec.key or spec.kind, { spec }, spec)
end

--- Plays several animations in one AnimationGroup. specs: a list of specs (their key and loop are
--- ignored); opts: key (default "group"), loop, ambient, rest, startDelay, speed, hold, onFinished.
function Animate.Group(region, specs, opts)
    opts = opts or {}
    local valid = type(region) == "table" and type(specs) == "table" and #specs > 0 and type(opts) == "table"
    local flipbooks = 0
    if valid then
        for _, spec in ipairs(specs) do
            if type(spec) ~= "table" or not TYPES[spec.kind] then
                valid = false
                break
            end
            if spec.kind == "flipbook" then
                flipbooks = flipbooks + 1
            end
        end
    end
    if not valid or flipbooks > 1 then
        ns.Report(
            "VCL.Animate: Group(region, specs, opts) needs a region and a list of specs with known kinds, "
                .. "and at most one flipbook"
        )
        return nil
    end
    local groupOpts = {
        loop = opts.loop,
        ambient = opts.ambient,
        rest = opts.rest,
        startDelay = opts.startDelay,
        speed = opts.speed,
        hold = opts.hold,
        onFinished = opts.onFinished,
        isGroup = true,
    }
    return run(region, opts.key or "group", specs, groupOpts)
end

--- Stops a region's animation for `key` (or every one when key is nil), and cancels a pending
--- startDelay.
function Animate.Stop(region, key)
    stopTicked(region, key)
    local byKey = groups[region]
    if not byKey then
        return
    end
    for k, entry in pairs(byKey) do
        if key == nil or k == key then
            stopEntry(entry)
        end
    end
end

-- A positive plain number of seconds, else 0.
local function seconds(value)
    return plainNumber(value) and value > 0 and value or 0
end

--- Internal (ns only): plays a scroll spec with the engine, or, when the client refuses a scroll,
--- on the shared ticker. Returns the AnimationGroup, true for a ticked scroll, or nil (reduced
--- motion, forbidden, protected in combat, a bad spec, or MAX_TICKED reached).
function Animate.PlayScroll(region, spec)
    local group = Animate.Play(region, spec)
    if group or not scrollRefused or type(spec) ~= "table" or spec.kind ~= "scroll" then
        return group
    end
    -- Play returned nil for the refusal, or for a rule it already handled (and reported).
    if reducedMotion or isForbidden(region) or (InCombatLockdown() and isProtected(region)) then
        return nil
    end
    if type(region.SetTexCoord) ~= "function" or type(region.IsVisible) ~= "function" then
        return nil
    end
    local key = spec.key or spec.kind
    stopTicked(region, key)
    if #ticked >= Animate.MAX_TICKED then
        return nil
    end
    local speed = speedOf(spec.speed)
    local period = Animate.Duration(spec.duration, spec.host)
    period = (plainNumber(period) and period > 0 and period or 1) / speed
    local loop = LOOPS[spec.loop] and spec.loop or "REPEAT"
    local entry = {
        region = region,
        key = key,
        u = plainNumber(spec.u) and spec.u or 1,
        v = plainNumber(spec.v) and spec.v or 0,
        period = period,
        delay = seconds(spec.delay) / speed,
        wait = seconds(spec.startDelay) / speed,
        t = 0,
        cycles = 0,
        loop = loop,
        ambient = spec.ambient and true or false,
        onFinished = spec.onFinished,
        base = {},
    }
    readCoords(region, entry.base)
    local byKey = tickedBy[region]
    if not byKey then
        byKey = {}
        tickedBy[region] = byKey
    end
    byKey[key] = entry
    ticked[#ticked + 1] = entry
    syncTicker()
    return true
end

-- Copies opts into a new spec with the kind's own fields set.
local function specFrom(kind, opts, fields)
    local spec = {}
    for k, v in pairs(opts or {}) do
        spec[k] = v
    end
    for k, v in pairs(fields) do
        spec[k] = v
    end
    spec.kind = kind
    return spec
end

function Animate.Fade(region, from, to, opts)
    return Animate.Play(region, specFrom("fade", opts, { from = from, to = to }))
end

function Animate.Scale(region, from, to, opts)
    return Animate.Play(region, specFrom("scale", opts, { from = from, to = to }))
end

function Animate.Slide(region, x, y, opts)
    return Animate.Play(region, specFrom("slide", opts, { x = x, y = y }))
end

function Animate.Rotate(region, degrees, opts)
    return Animate.Play(region, specFrom("rotate", opts, { degrees = degrees }))
end

function Animate.Color(region, from, to, opts)
    return Animate.Play(region, specFrom("color", opts, { from = from, to = to }))
end

function Animate.Flipbook(region, rows, columns, frames, opts)
    return Animate.Play(region, specFrom("flipbook", opts, { rows = rows, columns = columns, frames = frames }))
end

function Animate.Path(region, points, opts)
    return Animate.Play(region, specFrom("path", opts, { points = points }))
end

ns.Animate = Animate
VCL.Animate = {
    Play = Animate.Play,
    Group = Animate.Group,
    Fade = Animate.Fade,
    Scale = Animate.Scale,
    Slide = Animate.Slide,
    Rotate = Animate.Rotate,
    Color = Animate.Color,
    Flipbook = Animate.Flipbook,
    Path = Animate.Path,
    Stop = Animate.Stop,
    Duration = Animate.Duration,
    SetReducedMotion = Animate.SetReducedMotion,
    IsReducedMotion = Animate.IsReducedMotion,
}
