-- VCL.BarEffects (Core/BarEffects.lua; spec docs/plan/vcl-media.md, sections 6.2 and 6.3): the 14
-- effects and 7 presets, values fed without being read, unit sources coalesced through one dirty
-- set and one shared timer, curve alpha only on containers, the PvP fallback, caps, hidden bars,
-- the media pack and reduced motion.

local IDS = {
    "wake",
    "current",
    "undertow",
    "updraft",
    "edge-lamp",
    "wavefront",
    "sheen",
    "ping",
    "redline",
    "throb",
    "brim",
    "spectrum",
    "barber",
    "breathe",
}
local PRESETS = { "molten", "frost", "arcane", "verdant", "void", "holy", "class" }
local BAR_TEXTURES = { "bar-fire", "bar-frost", "bar-arcane", "bar-nature", "bar-shadow", "bar-holy", "bar-soft" }

-- A session with spies: every frame CreateFrame makes (with RegisterEvent and RegisterUnitEvent
-- calls recorded on it), every C_Timer.After call, and every Animate call BarEffects makes.
local function boot(opts)
    opts = opts or {}
    local session = Harness.new()
    session:boot({ "VaultComponentsLib" })
    local env = session.env
    local VCL = env.LibStub("VaultComponentsLib-1.0")
    local ns = session.ns.VaultComponentsLib
    local spy = { frames = {}, statusBars = {}, after = 0, fades = {}, groups = {}, plays = {} }

    local createFrame = env.CreateFrame
    env.CreateFrame = function(kind, ...)
        local frame = createFrame(kind, ...)
        frame._registered = {}
        local registerEvent = frame.RegisterEvent
        frame.RegisterEvent = function(self, event)
            table.insert(self._registered, { "RegisterEvent", event })
            return registerEvent(self, event)
        end
        local registerUnit = frame.RegisterUnitEvent
        frame.RegisterUnitEvent = function(self, event, unit)
            table.insert(self._registered, { "RegisterUnitEvent", event, unit })
            return registerUnit(self, event, unit)
        end
        table.insert(spy.frames, frame)
        if kind == "StatusBar" then
            table.insert(spy.statusBars, frame)
        end
        return frame
    end
    local after = env.C_Timer.After
    env.C_Timer.After = function(seconds, fn)
        spy.after = spy.after + 1
        return after(seconds, fn)
    end

    local Animate = ns.Animate
    local play, group = Animate.Play, Animate.Group
    local function note(region, specs, result)
        for _, spec in ipairs(specs) do
            if spec.kind == "fade" then
                spy.fades[region] = true
            end
        end
        table.insert(spy.plays, { region = region, specs = specs })
        if result then
            table.insert(spy.groups, result)
        end
    end
    Animate.Play = function(region, spec)
        if opts.refuseScroll and spec.kind == "scroll" then
            note(region, { spec }, nil)
            return nil
        end
        local result = play(region, spec)
        note(region, { spec }, result)
        return result
    end
    Animate.Group = function(region, specs, groupOpts)
        local result = group(region, specs, groupOpts)
        note(region, specs, result)
        return result
    end
    return session, VCL, ns, env, spy
end

-- A StatusBar of the caller's, with a fill texture (the stub has no GetStatusBarTexture).
local function newBar(env)
    local bar = env.CreateFrame("StatusBar", nil, env.UIParent)
    bar:SetSize(200, 14)
    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetTexture("Interface\\TargetingFrame\\UI-StatusBar")
    bar.GetStatusBarTexture = function()
        return fill
    end
    return bar
end

-- The curve containers of the effects on a bar: frames whose parent is one of the bar's roots.
local function gatesOf(spy, bar)
    local out = {}
    for _, frame in ipairs(spy.frames) do
        local parent = frame:GetParent()
        if frame:GetObjectType() == "Frame" and parent and parent:GetParent() == bar then
            out[#out + 1] = frame
        end
    end
    return out
end

-- Frames that hold a secret alpha (the containers fed a curve result).
local function secretAlphaFrames(spy)
    local out = {}
    for _, frame in ipairs(spy.frames) do
        if bit.band(frame._aspects or 0, 128) ~= 0 then
            out[#out + 1] = frame
        end
    end
    return out
end

local function playing(spy)
    local n = 0
    for _, g in ipairs(spy.groups) do
        if g:IsPlaying() then
            n = n + 1
        end
    end
    return n
end

local function addMediaPack(VCL)
    local manifest = {}
    for _, name in ipairs(BAR_TEXTURES) do
        manifest[name] = { width = 256, height = 32, kind = "bar", tile = true, lsm = { "statusbar" }, ext = "tga" }
    end
    manifest["flow-noise-wide"] = { width = 256, height = 32, kind = "fill", tile = true, ext = "tga" }
    assert.is_true(VCL.Textures.AddPack({
        name = "VaultUI Media",
        version = "1.0.0",
        contract = "0.8",
        folder = "Interface\\AddOns\\VaultUI_Media\\Textures",
        manifest = manifest,
    }))
end

describe("VCL.BarEffects lists", function()
    it("is public with the documented members", function()
        local _, VCL = boot()
        for _, name in ipairs({
            "Attach",
            "Detach",
            "SetValue",
            "SetLevel",
            "Ping",
            "ApplyPreset",
            "Effects",
            "Presets",
        }) do
            assert.are.equal("function", type(VCL.BarEffects[name]), name)
        end
    end)

    it("lists the 14 effects with labels, as new tables", function()
        local _, VCL = boot()
        local list = VCL.BarEffects.Effects()
        assert.are.equal(#IDS, #list)
        for i, id in ipairs(IDS) do
            assert.are.equal(id, list[i].id)
            assert.are.equal("string", type(list[i].label))
            assert.is_nil(list[i].needs, id)
        end
        list[1].id = "changed"
        assert.are.equal("wake", VCL.BarEffects.Effects()[1].id)
        assert.are.equal("Edge lamp", VCL.BarEffects.Effects()[5].label)
    end)

    it("lists the 7 presets, needing the media AddOn until its pack is added", function()
        local _, VCL = boot()
        local list = VCL.BarEffects.Presets()
        assert.are.equal(#PRESETS, #list)
        for i, id in ipairs(PRESETS) do
            assert.are.equal(id, list[i].id)
            assert.are.equal(BAR_TEXTURES[i], list[i].texture)
            assert.are.equal("media", list[i].needs, id)
            assert.is_true(#list[i].effects >= 1)
        end
        assert.are.same({ "current", "edge-lamp" }, list[1].effects)
        assert.are.equal("$warning", list[1].color)
        assert.are.equal("class:player", list[7].color)
        addMediaPack(VCL)
        for _, p in ipairs(VCL.BarEffects.Presets()) do
            assert.is_nil(p.needs, p.id)
        end
    end)
end)

describe("VCL.BarEffects.Attach and Detach", function()
    it("attaches and detaches every effect with no error, with and without a source", function()
        local session, VCL, _, env = boot()
        for _, id in ipairs(IDS) do
            for _, source in ipairs({ false, { level = 0.4 }, { unit = "player" } }) do
                local bar = newBar(env)
                local handle, reason = VCL.BarEffects.Attach(bar, id, { source = source or nil, speed = 2 })
                assert.is_not_nil(handle, id .. " " .. tostring(reason))
                assert.are.equal(id, handle.id)
                assert.are.equal(id, handle.key)
                session:flush()
                VCL.BarEffects.Ping(bar)
                VCL.BarEffects.Detach(bar)
            end
        end
        assert.are.same({}, session:errors())
    end)

    it("refuses an unknown id", function()
        local _, VCL, _, env = boot()
        local handle, reason = VCL.BarEffects.Attach(newBar(env), "lightning")
        assert.is_nil(handle)
        assert.are.equal("unknown", reason)
    end)

    it("puts each effect in a root frame of ours over the bar, one level up", function()
        local _, VCL, _, env, spy = boot()
        local bar = newBar(env)
        bar:SetFrameLevel(5)
        VCL.BarEffects.Attach(bar, "current", { intensity = 0.5 })
        local root
        for _, frame in ipairs(spy.frames) do
            if frame:GetParent() == bar then
                root = frame
            end
        end
        assert.is_not_nil(root)
        assert.are.equal(6, root:GetFrameLevel())
        assert.are.equal(0.5, root:GetAlpha())
    end)

    it("detaches one key, or all", function()
        local _, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "current")
        VCL.BarEffects.Attach(bar, "breathe")
        assert.are.equal(2, playing(spy))
        VCL.BarEffects.Detach(bar, "current")
        assert.are.equal(1, playing(spy))
        VCL.BarEffects.Detach(bar)
        assert.are.equal(0, playing(spy))
    end)

    it("reuses a released effect's frames for the next Attach of the same id", function()
        local _, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "spectrum")
        VCL.BarEffects.Detach(bar)
        local before = #spy.frames
        VCL.BarEffects.Attach(newBar(env), "spectrum")
        -- Only the new caller bar is a new frame.
        assert.are.equal(before + 1, #spy.frames)
    end)

    it("replaces an effect with the same key instead of adding one", function()
        local _, VCL, _, env = boot()
        local bar = newBar(env)
        for _ = 1, 5 do
            assert.is_not_nil(VCL.BarEffects.Attach(bar, "sheen"))
        end
        assert.is_not_nil(VCL.BarEffects.Attach(bar, "current"))
        assert.is_not_nil(VCL.BarEffects.Attach(bar, "breathe"))
    end)
end)

describe("VCL.BarEffects caps", function()
    it("allows 3 effects per bar", function()
        local _, VCL, _, env = boot()
        local bar = newBar(env)
        assert.is_not_nil(VCL.BarEffects.Attach(bar, "current"))
        assert.is_not_nil(VCL.BarEffects.Attach(bar, "sheen"))
        assert.is_not_nil(VCL.BarEffects.Attach(bar, "redline"))
        local handle, reason = VCL.BarEffects.Attach(bar, "brim")
        assert.is_nil(handle)
        assert.are.equal("cap", reason)
        VCL.BarEffects.Detach(bar, "sheen")
        assert.is_not_nil(VCL.BarEffects.Attach(bar, "brim"))
    end)

    it("allows 200 animation groups across all bars", function()
        local _, VCL, _, env = boot()
        local bars = {}
        for i = 1, 33 do -- 6 groups each: 198
            bars[i] = newBar(env)
            assert.is_not_nil(VCL.BarEffects.Attach(bars[i], "updraft"), i)
        end
        local extra = newBar(env)
        local handle, reason = VCL.BarEffects.Attach(extra, "updraft")
        assert.is_nil(handle)
        assert.are.equal("cap", reason)
        assert.is_not_nil(VCL.BarEffects.Attach(extra, "undertow")) -- 2 more: 200
        assert.are.equal("cap", select(2, VCL.BarEffects.Attach(extra, "sheen")))
        -- Effects without animation groups still fit.
        assert.is_not_nil(VCL.BarEffects.Attach(extra, "spectrum"))
        VCL.BarEffects.Detach(bars[1])
        assert.is_not_nil(VCL.BarEffects.Attach(newBar(env), "updraft"))
    end)
end)

describe("VCL.BarEffects values", function()
    it("passes a secret value and range to the caller's bar and every effect bar, never reading it", function()
        local session, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "wake")
        VCL.BarEffects.Attach(bar, "spectrum")
        local ours = {}
        for _, sb in ipairs(spy.statusBars) do
            if sb ~= bar then
                ours[#ours + 1] = sb
            end
        end
        assert.are.equal(5, #ours) -- wake 2, spectrum 3
        local value, max = Harness.secret(40), Harness.secret(100)
        VCL.BarEffects.SetValue(bar, value, 0, max, true)
        assert.are.equal(value, bar._value)
        assert.are.equal(max, bar._max)
        assert.are.equal(1, bar._interpolation)
        for _, sb in ipairs(ours) do
            assert.are.equal(value, sb._value)
            assert.are.equal(max, sb._max)
        end
        VCL.BarEffects.SetValue(bar, value)
        assert.is_nil(bar._interpolation)
        -- The wake loss bar always eases; the instant bar does not.
        local eased, instant = 0, 0
        for _, sb in ipairs(ours) do
            if sb._interpolation == 1 then
                eased = eased + 1
            else
                instant = instant + 1
            end
        end
        assert.are.equal(1, eased)
        assert.are.equal(4, instant)
        assert.are.same({}, session:errors())
    end)

    it("SetLevel feeds our bars and evaluates each curve on a plain level", function()
        local _, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "redline")
        VCL.BarEffects.Attach(bar, "brim")
        VCL.BarEffects.Attach(bar, "spectrum")
        local gates = gatesOf(spy, bar)
        -- redline gate, brim gate, three spectrum gates (in that order of creation)
        local function alphas()
            local out = {}
            for i, frame in ipairs(gates) do
                out[i] = frame:GetAlpha()
            end
            return out
        end
        VCL.BarEffects.SetLevel(bar, 1)
        assert.are.same({ 0, 1, 0, 0, 1 }, alphas())
        VCL.BarEffects.SetLevel(bar, 0.5)
        assert.are.same({ 0, 0, 0, 1, 0 }, alphas())
        VCL.BarEffects.SetLevel(bar, 0.3)
        local a = alphas()
        assert.are.equal(1, a[1])
        assert.are.equal(0, a[2])
        VCL.BarEffects.SetLevel(bar, 0.1)
        assert.are.same({ 1, 0, 1, 0, 0 }, alphas())
        for _, sb in ipairs(spy.statusBars) do
            if sb ~= bar then
                assert.are.equal(0.1, sb._value)
            end
        end
    end)

    it("takes thresholds from the options", function()
        local _, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "redline", { thresholds = { low = 0.6 } })
        local gate = spy.frames[#spy.frames]
        VCL.BarEffects.SetLevel(bar, 0.5)
        assert.are.equal(1, gate:GetAlpha())
        VCL.BarEffects.SetLevel(bar, 0.7)
        assert.are.equal(0, gate:GetAlpha())
    end)
end)

describe("VCL.BarEffects unit sources", function()
    it("registers unit events with RegisterUnitEvent on one frame per unit", function()
        local _, VCL, _, env, spy = boot()
        VCL.BarEffects.Attach(newBar(env), "wake", { source = { unit = "player" } })
        VCL.BarEffects.Attach(newBar(env), "wake", { source = { unit = "player" } })
        VCL.BarEffects.Attach(newBar(env), "wake", { source = { unit = "target", power = 0 } })
        local watchers = {}
        for _, frame in ipairs(spy.frames) do
            if #frame._registered > 0 then
                watchers[#watchers + 1] = frame
            end
        end
        assert.are.equal(2, #watchers)
        local seen = {}
        for _, frame in ipairs(watchers) do
            for _, call in ipairs(frame._registered) do
                if call[2] ~= "PLAYER_TARGET_CHANGED" then
                    assert.are.equal("RegisterUnitEvent", call[1])
                    seen[call[2] .. ":" .. call[3]] = true
                end
            end
        end
        assert.is_true(seen["UNIT_HEALTH:player"])
        assert.is_true(seen["UNIT_MAXHEALTH:player"])
        assert.is_true(seen["UNIT_POWER_UPDATE:target"])
        assert.is_true(seen["UNIT_MAXPOWER:target"])
        assert.is_nil(seen["UNIT_POWER_UPDATE:player"])
    end)

    it("coalesces a burst of events into one timer and one read per bar", function()
        local session, VCL, _, env, spy = boot()
        local a, b = newBar(env), newBar(env)
        VCL.BarEffects.Attach(a, "redline", { source = { unit = "player" } })
        VCL.BarEffects.Attach(b, "wake", { source = { unit = "player" } })
        session:flush()
        spy.after = 0
        session.world.unitCalls = {}
        for _ = 1, 10 do
            session:fire("UNIT_HEALTH", "player")
            session:fire("UNIT_MAXHEALTH", "player")
        end
        assert.are.equal(1, spy.after)
        session:flush()
        local reads = 0
        for _, call in ipairs(session.world.unitCalls) do
            if call[1] == "UnitHealth" then
                reads = reads + 1
            end
        end
        assert.are.equal(2, reads)
        -- The next burst queues the timer again.
        session:fire("UNIT_HEALTH", "player")
        assert.are.equal(2, spy.after)
    end)

    it("feeds UnitHealth and UnitHealthMax into the bars and curve results into containers", function()
        local session, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "wake", { source = { unit = "player" } })
        VCL.BarEffects.Attach(bar, "redline")
        VCL.BarEffects.Attach(bar, "throb")
        session.world.units.player.health = 20
        session:fire("UNIT_HEALTH", "player")
        session:flush()
        assert.are.equal(20, Harness.reveal(bar._value))
        assert.are.equal(100, bar._max)
        for _, sb in ipairs(spy.statusBars) do
            assert.are.equal(20, Harness.reveal(sb._value))
        end
        local gated = secretAlphaFrames(spy)
        assert.are.equal(3, #gated) -- redline gate, throb slow, throb fast
        assert.are.equal(1, Harness.reveal(gated[1]._alpha))
        assert.are.equal(0, Harness.reveal(gated[2]._alpha))
        assert.are.equal(1, Harness.reveal(gated[3]._alpha))
        session.world.units.player.health = 80
        session:fire("UNIT_HEALTH", "player")
        session:flush()
        assert.are.equal(0, Harness.reveal(gated[1]._alpha))
        assert.are.equal(1, Harness.reveal(gated[2]._alpha))
        -- A container fed a curve never gets an alpha animation, and only containers get one.
        for _, frame in ipairs(gated) do
            assert.is_nil(spy.fades[frame])
            assert.are.equal("Frame", frame:GetObjectType())
        end
        assert.are.same({}, session:errors())
    end)

    it("uses UnitPower, UnitPowerMax and UnitPowerPercent for a power source", function()
        local session, VCL, _, env = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "redline", { source = { unit = "player", power = 0 } })
        session:flush()
        local names = {}
        for _, call in ipairs(session.world.unitCalls) do
            names[call[1]] = true
        end
        assert.is_true(names.UnitPower)
        assert.is_true(names.UnitPowerMax)
        assert.is_true(names.UnitPowerPercent)
        assert.is_nil(names.UnitHealth)
        assert.are.equal(50, Harness.reveal(bar._value))
    end)

    it("shows the still look for a unit the client refuses", function()
        local session, VCL, _, env, spy = boot()
        session.world.units.arena1 = { refused = true }
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "redline", { source = { unit = "arena1" } })
        VCL.BarEffects.Attach(bar, "wake")
        session:flush()
        -- A preview level first, so the still look is a change.
        VCL.BarEffects.SetLevel(bar, 0.1)
        assert.are.equal(1, gatesOf(spy, bar)[1]:GetAlpha())
        session:fire("UNIT_HEALTH", "arena1")
        session:flush()
        assert.are.same({}, session:errors())
        assert.are.same({}, secretAlphaFrames(spy))
        local gate = gatesOf(spy, bar)[1]
        assert.are.equal(0, gate:GetAlpha())
        for _, sb in ipairs(spy.statusBars) do
            if sb ~= bar then
                assert.are.equal(1, sb._value)
            end
        end
    end)

    it("feeds the new unit when a token points at another one, with no health event", function()
        local session, VCL, _, env, spy = boot()
        local bar = newBar(env)
        session.world.units.target = session.world.units.target or {}
        session.world.units.target.health = 20
        VCL.BarEffects.Attach(bar, "wake", { source = { unit = "target" } })
        session:flush()
        assert.are.equal(20, Harness.reveal(bar._value))
        session.world.units.target.health = 100
        session:fire("PLAYER_TARGET_CHANGED")
        session:flush()
        assert.are.equal(100, Harness.reveal(bar._value))
        -- The other tokens that can be reassigned listen for theirs too.
        local cases = {
            focus = "PLAYER_FOCUS_CHANGED",
            mouseover = "UPDATE_MOUSEOVER_UNIT",
            party2 = "GROUP_ROSTER_UPDATE",
            nameplate7 = "NAME_PLATE_UNIT_ADDED",
            boss1 = "INSTANCE_ENCOUNTER_ENGAGE_UNIT",
            arena3 = "ARENA_OPPONENT_UPDATE",
            pet = "UNIT_PET",
            targettarget = "UNIT_TARGET",
        }
        for unit, event in pairs(cases) do
            local other = newBar(env)
            VCL.BarEffects.Attach(other, "wake", { source = { unit = unit } })
            local found = false
            for _, frame in ipairs(spy.frames) do
                for _, call in ipairs(frame._registered or {}) do
                    if call[2] == event then
                        found = true
                    end
                end
            end
            assert.is_true(found, unit)
        end
        assert.are.same({}, session:errors())
    end)

    it("stops listening when the last bar of a unit is detached", function()
        local session, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "redline", { source = { unit = "focus" } })
        local watcher
        for _, frame in ipairs(spy.frames) do
            if #frame._registered > 0 then
                watcher = frame
            end
        end
        assert.is_true(watcher:IsEventRegistered("UNIT_HEALTH"))
        VCL.BarEffects.Detach(bar)
        assert.is_false(watcher:IsEventRegistered("UNIT_HEALTH"))
        session.world.unitCalls = {}
        session:fire("UNIT_HEALTH", "focus")
        session:flush()
        assert.are.same({}, session.world.unitCalls)
    end)
end)

describe("VCL.BarEffects motion", function()
    it("stops ambient groups while the bar is hidden and starts them when it shows", function()
        local session, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "current")
        VCL.BarEffects.Attach(bar, "updraft")
        session:flush() -- the sprites' start delays
        assert.are.equal(7, playing(spy))
        bar:Hide()
        assert.are.equal(0, playing(spy))
        bar:Show()
        assert.is_true(playing(spy) > 0)
    end)

    it("does not start ambient groups on a bar that is hidden", function()
        local _, VCL, _, env, spy = boot()
        local bar = newBar(env)
        bar:Hide()
        VCL.BarEffects.Attach(bar, "breathe")
        assert.are.equal(0, playing(spy))
        bar:Show()
        assert.are.equal(1, playing(spy))
    end)

    it("scrolls current with a TextureCoordTranslation and divides the period by speed", function()
        local _, VCL, _, env, spy = boot()
        VCL.BarEffects.Attach(newBar(env), "current", { speed = 2 })
        local group = spy.groups[1]
        local anim = group:GetAnimations()
        assert.are.equal("TextureCoordTranslation", anim._kind)
        assert.are.equal(4, anim._duration)
        assert.are.equal("REPEAT", group._looping)
    end)

    it("falls back to a tiled Translation when the client refuses the scroll", function()
        local _, VCL, ns, env, spy = boot({ refuseScroll = true })
        VCL.BarEffects.Attach(newBar(env), "current")
        local slide
        for _, p in ipairs(spy.plays) do
            if p.specs[1].kind == "slide" then
                slide = p
            end
        end
        assert.is_not_nil(slide)
        assert.are.equal(-ns.Textures.Info("flow-noise").width, slide.specs[1].x)
        assert.are.equal("vcl-fx-current-fallback", slide.specs[1].key)
        assert.are.equal(1, playing(spy))
    end)

    it("grows the fallback texture on the side it slides from, inside a clipping parent", function()
        local _, VCL, ns, env, spy = boot({ refuseScroll = true })
        VCL.BarEffects.Attach(newBar(env), "undertow")
        VCL.BarEffects.Attach(newBar(env), "wavefront")
        local tile = ns.Textures.Info("flow-noise").width
        local waveH = ns.Textures.Info("wave-edge").height
        local seen = {}
        for _, p in ipairs(spy.plays) do
            local spec = p.specs[1]
            if spec.kind == "slide" then
                local tex = p.region
                local _, _, _, leftX, topY = tex:GetPoint(1)
                local _, _, _, rightX, bottomY = tex:GetPoint(2)
                assert.is_true(tex:GetParent()._clipsChildren, spec.key)
                seen[spec.key] = { spec.x, spec.y, leftX, rightX, topY, bottomY }
            end
        end
        -- Slides left: grows right. Slides right: grows left. Slides up: grows down.
        assert.are.same({ -tile, 0, 0, tile, 0, 0 }, seen["vcl-fx-undertow-a-fallback"])
        assert.are.same({ tile, 0, -tile, 0, 0, 0 }, seen["vcl-fx-undertow-b-fallback"])
        assert.are.same({ 0, waveH, 0, 0, 0, -waveH }, seen["vcl-fx-wave-fallback"])
    end)

    it("plays ping only when asked", function()
        local _, VCL, _, env, spy = boot()
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "ping")
        assert.are.equal(0, playing(spy))
        VCL.BarEffects.Ping(bar)
        assert.are.equal(1, playing(spy))
        local kinds = {}
        for _, anim in ipairs({ spy.groups[1]:GetAnimations() }) do
            kinds[anim._kind] = true
        end
        assert.is_true(kinds.Scale and kinds.Alpha)
    end)

    it("under reduced motion leaves loops still and keeps the information effects", function()
        local _, VCL, ns, env, spy = boot()
        ns.Animate.SetReducedMotion(true)
        local bar = newBar(env)
        VCL.BarEffects.Attach(bar, "current")
        VCL.BarEffects.Attach(bar, "redline", { source = { level = 0.1 } })
        VCL.BarEffects.Attach(bar, "spectrum")
        assert.are.equal(0, playing(spy))
        -- redline's gate still follows the level, and its pulse rests visible.
        local gate, pulse
        for _, p in ipairs(spy.plays) do
            if p.specs[1].kind == "fade" then
                pulse = p.region
            end
        end
        gate = pulse:GetParent()
        assert.are.equal(1, gate:GetAlpha())
        assert.are.equal(1, pulse:GetAlpha())
        VCL.BarEffects.SetLevel(bar, 0.9)
        assert.are.equal(0, gate:GetAlpha())
    end)
end)

describe("VCL.BarEffects.ApplyPreset", function()
    it("uses VCL's white texture and the preset's tint without the media AddOn", function()
        local session, VCL, _, env = boot()
        local bar = newBar(env)
        local texture
        bar.SetStatusBarTexture = function(_, path)
            texture = path
        end
        local handles = VCL.BarEffects.ApplyPreset(bar, "molten")
        assert.are.equal(2, #handles)
        assert.are.equal("current", handles[1].id)
        assert.are.equal("edge-lamp", handles[2].id)
        assert.is_not_nil(string.find(texture, "white", 1, true))
        assert.are.same({}, session:errors())
    end)

    it("uses the pack's bar texture with the media AddOn, and replaces the bar's effects", function()
        local _, VCL, _, env, spy = boot()
        addMediaPack(VCL)
        local bar = newBar(env)
        local texture
        bar.SetStatusBarTexture = function(_, path)
            texture = path
        end
        VCL.BarEffects.Attach(bar, "breathe")
        local handles = VCL.BarEffects.ApplyPreset(bar, "frost")
        assert.are.equal(2, #handles)
        assert.are.equal("Interface\\AddOns\\VaultUI_Media\\Textures\\bar-frost.tga", texture)
        -- breathe is gone: three effects fit again.
        assert.is_not_nil(VCL.BarEffects.Attach(bar, "breathe"))
        assert.is_true(#spy.groups > 0)
    end)

    it("refuses an unknown preset", function()
        local _, VCL, _, env = boot()
        local handles, reason = VCL.BarEffects.ApplyPreset(newBar(env), "lava")
        assert.is_nil(handles)
        assert.are.equal("unknown", reason)
    end)
end)
