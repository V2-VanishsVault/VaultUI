-- VCL.Glow (Core/Glow.lua; spec docs/plan/vcl-media.md, section 8): the 17 effects, parenting and
-- anchoring to the host (in combat too, never queued), pooling that cancels timers, the per-owner
-- and total caps, the media AddOn's effects, the gate (plain and secret), hidden hosts and
-- reduced motion.

local ENGINE = {
    "border-glow",
    "marching-ants",
    "corner-lock",
    "shine-sweep",
    "pulse-ring",
    "double-thump",
    "flash",
    "star-scatter",
    "satellites",
    "cinders",
    "light-pillar",
    "ground-rings",
    "firefly",
}
local MEDIA = { "rune-circle", "whirl", "bloom", "candle" }
local WORLD = {
    ["light-pillar"] = true,
    ["ground-rings"] = true,
    ["rune-circle"] = true,
    firefly = true,
    whirl = true,
    candle = true,
}

-- A session with spies on every AnimationGroup the glows play and every timer made.
-- With options.refuseScroll every texture's client refuses TextureCoordTranslation (as Forever
-- 1.60.1 does) and answers GetTexCoord from the stub's _texCoord.
local function boot(options)
    options = options or {}
    local session = Harness.new()
    session:boot({ "VaultComponentsLib" })
    local env = session.env
    local VCL = env.LibStub("VaultComponentsLib-1.0")
    local ns = session.ns.VaultComponentsLib
    local spy = { groups = {}, byRegion = {}, timers = {}, textures = {} }
    -- Records the textures each frame makes (the stub frames have no GetRegions).
    local createFrame = env.CreateFrame
    env.CreateFrame = function(...)
        local frame = createFrame(...)
        local createTexture = frame.CreateTexture
        frame.CreateTexture = function(self, ...)
            local texture = createTexture(self, ...)
            if options.refuseScroll then
                local makeGroup = texture.CreateAnimationGroup
                texture.CreateAnimationGroup = function(region, ...)
                    local g = makeGroup(region, ...)
                    local create = g.CreateAnimation
                    g.CreateAnimation = function(gg, kind, ...)
                        if kind == "TextureCoordTranslation" then
                            error("refused")
                        end
                        return create(gg, kind, ...)
                    end
                    return g
                end
                texture.GetTexCoord = function(region)
                    local c = region._texCoord or { 0, 1, 0, 1 }
                    if #c == 4 then
                        return c[1], c[3], c[1], c[4], c[2], c[3], c[2], c[4]
                    end
                    return unpack(c)
                end
            end
            spy.textures[self] = spy.textures[self] or {}
            table.insert(spy.textures[self], texture)
            return texture
        end
        return frame
    end
    local Animate = ns.Animate
    local play, group = Animate.Play, Animate.Group
    local function note(region, result)
        if result then
            table.insert(spy.groups, result)
            spy.byRegion[region] = result
        end
    end
    Animate.Play = function(region, spec)
        local result = play(region, spec)
        note(region, result)
        return result
    end
    Animate.Group = function(region, specs, opts)
        local result = group(region, specs, opts)
        note(region, result)
        return result
    end
    local newTimer = env.C_Timer.NewTimer
    env.C_Timer.NewTimer = function(seconds, fn)
        local handle = newTimer(seconds, fn)
        table.insert(spy.timers, handle)
        return handle
    end
    return session, VCL, ns, env, spy
end

local function newHost(env)
    local host = env.CreateFrame("Button", nil, env.UIParent)
    host:SetSize(40, 40)
    return host
end

-- Distinct AnimationGroups playing now (a group is reused for each play of its region and key).
local function playing(spy)
    local n, seen = 0, {}
    for _, g in ipairs(spy.groups) do
        if not seen[g] and g:IsPlaying() then
            n = n + 1
        end
        seen[g] = true
    end
    return n
end

-- The glow roots on a host: frames of ours parented to it.
local function rootsOf(host)
    local out = {}
    for _, child in ipairs(host._children) do
        out[#out + 1] = child
    end
    return out
end

local function gateOf(root)
    return root._children[1]
end

-- The textures shown in a glow's gate container.
local function shownTextures(spy, root)
    local out = {}
    for _, t in ipairs(spy.textures[gateOf(root)] or {}) do
        if t:IsShown() then
            out[#out + 1] = t
        end
    end
    return out
end

local function addMediaPack(VCL)
    local manifest = {
        ["rune-ring-a"] = { width = 128, height = 128, kind = "highlight", ext = "tga" },
        ["rune-ring-b"] = { width = 128, height = 128, kind = "highlight", ext = "tga" },
        ["spiral-noise"] = { width = 128, height = 128, kind = "fill", ext = "tga" },
        ["fx-bloom-sheet"] = { width = 256, height = 128, kind = "highlight", ext = "tga" },
        ["fx-loop-sheet"] = { width = 128, height = 128, kind = "highlight", ext = "tga" },
        ["fx-candle-sheet"] = { width = 128, height = 128, kind = "highlight", ext = "tga" },
    }
    assert.is_true(VCL.Textures.AddPack({
        name = "VaultUI Media",
        version = "1.0.0",
        contract = "0.8",
        folder = "Interface\\AddOns\\VaultUI_Media\\Textures",
        manifest = manifest,
    }))
end

describe("VCL.Glow lists", function()
    it("is public with the documented members", function()
        local _, VCL = boot()
        for _, name in ipairs({ "Start", "Stop", "SetGate", "Effects" }) do
            assert.are.equal("function", type(VCL.Glow[name]), name)
        end
    end)

    it("lists the 17 effects with labels and groups, media ones needing the media AddOn", function()
        local _, VCL = boot()
        local list = VCL.Glow.Effects()
        assert.are.equal(17, #list)
        for i, id in ipairs(ENGINE) do
            assert.are.equal(id, list[i].id)
            assert.is_nil(list[i].needs, id)
        end
        for i, id in ipairs(MEDIA) do
            assert.are.equal(id, list[#ENGINE + i].id)
            assert.are.equal("media", list[#ENGINE + i].needs, id)
        end
        for _, e in ipairs(list) do
            assert.are.equal("string", type(e.label))
            assert.are.equal(WORLD[e.id] and "world" or "icon", e.group, e.id)
        end
        list[1].id = "changed"
        assert.are.equal("border-glow", VCL.Glow.Effects()[1].id)
        addMediaPack(VCL)
        for _, e in ipairs(VCL.Glow.Effects()) do
            assert.is_nil(e.needs, e.id)
        end
    end)
end)

describe("VCL.Glow.Start and Stop", function()
    it("starts and stops every engine effect with no error", function()
        local session, VCL, _, env, spy = boot()
        for _, id in ipairs(ENGINE) do
            local host = newHost(env)
            local handle, reason = VCL.Glow.Start(host, id, { color = "$primary", speed = 2, size = 1.5 })
            assert.is_not_nil(handle, id .. " " .. tostring(reason))
            assert.are.equal(id, handle.id)
            assert.are.equal(id, handle.key)
            session:flush()
            assert.is_true(playing(spy) > 0, id)
            VCL.Glow.Stop(host)
            assert.are.equal(0, playing(spy), id)
            assert.is_false(rootsOf(host)[1] ~= nil and rootsOf(host)[1]:IsShown(), id)
        end
        assert.are.same({}, session:errors())
    end)

    it("refuses an unknown id", function()
        local _, VCL, _, env = boot()
        local handle, reason = VCL.Glow.Start(newHost(env), "lightning")
        assert.is_nil(handle)
        assert.are.equal("unknown", reason)
    end)

    it("returns needs-media for the media effects without the pack, and starts them with it", function()
        local session, VCL, _, env, spy = boot()
        for _, id in ipairs(MEDIA) do
            local handle, reason = VCL.Glow.Start(newHost(env), id)
            assert.is_nil(handle, id)
            assert.are.equal("needs-media", reason, id)
        end
        addMediaPack(VCL)
        for _, id in ipairs(MEDIA) do
            local host = newHost(env)
            assert.is_not_nil(VCL.Glow.Start(host, id), id)
            session:flush()
            VCL.Glow.Stop(host)
        end
        assert.are.equal(0, playing(spy))
        assert.are.same({}, session:errors())
    end)

    it("returns needs-media while the pack's files are not known to the client yet", function()
        local session, VCL, _, env = boot()
        local folder = "Interface\\AddOns\\VaultUI_Media\\Textures\\"
        for _, name in ipairs({
            "rune-ring-a",
            "rune-ring-b",
            "spiral-noise",
            "fx-bloom-sheet",
            "fx-loop-sheet",
            "fx-candle-sheet",
        }) do
            session.world.unknownFiles[folder .. name .. ".tga"] = true
        end
        addMediaPack(VCL)
        for _, id in ipairs(MEDIA) do
            local handle, reason = VCL.Glow.Start(newHost(env), id)
            assert.is_nil(handle, id)
            assert.are.equal("needs-media", reason, id)
        end
        for _, e in ipairs(VCL.Glow.Effects()) do
            for _, id in ipairs(MEDIA) do
                if e.id == id then
                    assert.are.equal("media", e.needs, id)
                end
            end
        end
    end)

    it("parents its root to the host, anchored round it, one frame level above it", function()
        local _, VCL, _, env = boot()
        local host = newHost(env)
        host:SetFrameLevel(7)
        VCL.Glow.Start(host, "border-glow", { intensity = 0.5 })
        local root = rootsOf(host)[1]
        assert.is_not_nil(root)
        assert.are.equal(8, root:GetFrameLevel())
        assert.are.equal(0.5, root:GetAlpha())
        assert.are.equal(2, root:GetNumPoints())
        for i = 1, 2 do
            local _, relativeTo = root:GetPoint(i)
            assert.are.equal(host, relativeTo)
        end
    end)

    it("parents a texture host's glow to the texture's frame and anchors it to the texture", function()
        local _, VCL, _, env = boot()
        local frame = newHost(env)
        local icon = frame:CreateTexture(nil, "ARTWORK")
        icon:SetSize(30, 30)
        VCL.Glow.Start(icon, "pulse-ring")
        local root = rootsOf(frame)[1]
        assert.is_not_nil(root)
        local _, relativeTo = root:GetPoint(1)
        assert.are.equal(icon, relativeTo)
    end)

    it("never writes fields onto the host", function()
        local _, VCL, _, env = boot()
        local host = newHost(env)
        local before = {}
        for k in pairs(host) do
            before[k] = true
        end
        VCL.Glow.Start(host, "corner-lock", { key = "a" })
        VCL.Glow.SetGate(host, "a", false)
        VCL.Glow.Stop(host)
        for k in pairs(host) do
            assert.is_true(before[k] == true, "new field " .. tostring(k))
        end
    end)

    it("anchors to a protected host in combat at once, with nothing queued", function()
        local session, VCL, ns, env, spy = boot()
        local host = newHost(env)
        host._protected = true
        session:setCombat(true)
        local handle = VCL.Glow.Start(host, "pulse-ring")
        assert.is_not_nil(handle)
        local root = rootsOf(host)[1]
        assert.is_not_nil(root)
        assert.are.equal(2, root:GetNumPoints())
        local combat, restricted = ns.Combat.Pending()
        assert.are.equal(0, combat)
        assert.are.equal(0, restricted)
        session:flush()
        assert.are.equal(2, playing(spy))
    end)

    it("replaces a glow with the same key and stops only the key given", function()
        local _, VCL, _, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "border-glow", { key = "a" })
        VCL.Glow.Start(host, "flash", { key = "a" })
        VCL.Glow.Start(host, "border-glow", { key = "b" })
        -- The replaced root went back to the pool, parented to UIParent again.
        assert.are.equal(2, #rootsOf(host))
        VCL.Glow.Stop(host, "a")
        assert.are.equal(1, playing(spy))
        VCL.Glow.Stop(host, "b")
        assert.are.equal(0, playing(spy))
    end)
end)

describe("VCL.Glow pooling", function()
    it("reuses a released glow's frames for the next Start of the same effect", function()
        local session, VCL, _, env = boot()
        local first = newHost(env)
        VCL.Glow.Start(first, "satellites")
        local root = rootsOf(first)[1]
        VCL.Glow.Stop(first)
        local second = newHost(env)
        local before = #session.world.frames
        VCL.Glow.Start(second, "satellites")
        assert.are.equal(before, #session.world.frames)
        assert.are.equal(root, rootsOf(second)[1])
        assert.is_true(root:IsShown())
        assert.is_nil(rootsOf(first)[1])
    end)

    it("shows a pooled shine-sweep's mask again, so the reused sweep is clipped", function()
        local _, VCL, _, env = boot()
        local masks = {}
        local createFrame = env.CreateFrame
        env.CreateFrame = function(...)
            local frame = createFrame(...)
            local createMask = frame.CreateMaskTexture
            frame.CreateMaskTexture = function(self, ...)
                local mask = createMask(self, ...)
                table.insert(masks, mask)
                return mask
            end
            return frame
        end
        local a, b = newHost(env), newHost(env)
        VCL.Glow.Start(a, "shine-sweep")
        assert.are.equal(1, #masks)
        assert.is_true(masks[1]:IsShown())
        VCL.Glow.Stop(a)
        assert.is_false(masks[1]:IsShown())
        VCL.Glow.Start(b, "shine-sweep")
        assert.are.equal(1, #masks)
        assert.is_true(masks[1]:IsShown())
    end)

    it("cancels pending start timers on Stop, so a released glow never plays later", function()
        local session, VCL, _, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "star-scatter")
        assert.is_true(#spy.timers > 0)
        VCL.Glow.Stop(host)
        for _, timer in ipairs(spy.timers) do
            assert.is_true(timer:IsCancelled())
        end
        session:flush()
        assert.are.equal(0, playing(spy))
    end)

    it("does not start a one-shot's follow-up after the glow is released", function()
        local session, VCL, _, env, spy = boot()
        addMediaPack(VCL)
        local host = newHost(env)
        VCL.Glow.Start(host, "bloom")
        local root = rootsOf(host)[1]
        local birth, loop
        for _, region in ipairs(spy.textures[gateOf(root)]) do
            if region:GetTexture() and region:GetTexture():find("fx%-bloom%-sheet") then
                birth = region
            elseif region:GetTexture() and region:GetTexture():find("fx%-loop%-sheet") then
                loop = region
            end
        end
        assert.is_not_nil(birth)
        assert.is_not_nil(loop)
        local birthGroup = spy.byRegion[birth]
        VCL.Glow.Stop(host)
        birthGroup:Finish()
        session:flush()
        assert.is_nil(spy.byRegion[loop])
        -- While it runs, the birth's end starts the loop.
        VCL.Glow.Start(host, "bloom")
        spy.byRegion[birth]:Finish()
        assert.is_true(spy.byRegion[loop]:IsPlaying())
    end)
end)

describe("VCL.Glow caps", function()
    it("allows 40 glows per owner and returns cap after", function()
        local _, VCL, _, env = boot()
        for _ = 1, 40 do
            assert.is_not_nil(VCL.Glow.Start(newHost(env), "border-glow", { owner = "A" }))
        end
        local handle, reason = VCL.Glow.Start(newHost(env), "border-glow", { owner = "A" })
        assert.is_nil(handle)
        assert.are.equal("cap", reason)
        assert.is_not_nil(VCL.Glow.Start(newHost(env), "border-glow", { owner = "B" }))
        -- Without an owner, glows count against "?".
        assert.is_not_nil(VCL.Glow.Start(newHost(env), "border-glow"))
    end)

    it("allows 120 glows in all, and frees a slot on Stop", function()
        local _, VCL, _, env = boot()
        local last
        for i = 1, 120 do
            last = newHost(env)
            assert.is_not_nil(VCL.Glow.Start(last, "border-glow", { owner = "owner" .. math.floor((i - 1) / 30) }))
        end
        local handle, reason = VCL.Glow.Start(newHost(env), "border-glow", { owner = "new" })
        assert.is_nil(handle)
        assert.are.equal("cap", reason)
        VCL.Glow.Stop(last)
        assert.is_not_nil(VCL.Glow.Start(newHost(env), "border-glow", { owner = "new" }))
    end)

    it("does not count a replaced glow twice", function()
        local _, VCL, _, env = boot()
        local host = newHost(env)
        for _ = 1, 50 do
            assert.is_not_nil(VCL.Glow.Start(host, "border-glow", { owner = "A" }))
        end
    end)
end)

describe("VCL.Glow gate", function()
    it("puts a plain gate on the gate container and stops the animations when false", function()
        local _, VCL, _, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "pulse-ring", { gate = false })
        local root = rootsOf(host)[1]
        local gate = gateOf(root)
        assert.are.equal(0, gate:GetAlpha())
        assert.are.equal(0, playing(spy))
        VCL.Glow.SetGate(host, "pulse-ring", true)
        assert.are.equal(1, gate:GetAlpha())
        assert.are.equal(1, playing(spy)) -- the second ring waits for its start delay
        VCL.Glow.SetGate(host, "pulse-ring", false)
        assert.are.equal(0, gate:GetAlpha())
        assert.are.equal(0, playing(spy))
        -- The intensity stays on the root; the gate never touches it.
        assert.are.equal(1, root:GetAlpha())
    end)

    it("hands a secret gate to SetAlphaFromBoolean and keeps the animations running", function()
        local session, VCL, _, env, spy = boot()
        local host = newHost(env)
        local secret = Harness.secret(false)
        VCL.Glow.Start(host, "border-glow", { gate = secret })
        local gate = gateOf(rootsOf(host)[1])
        assert.are.equal(secret, gate._alphaFromBoolean.value)
        assert.are.equal(1, playing(spy))
        VCL.Glow.SetGate(host, "border-glow", false)
        assert.are.equal(0, playing(spy))
        VCL.Glow.SetGate(host, "border-glow", Harness.secret(true))
        assert.are.equal(1, playing(spy))
        assert.are.same({}, session:errors())
    end)

    it("never animates the alpha of the gate container", function()
        local _, VCL, _, env, spy = boot()
        for _, id in ipairs(ENGINE) do
            local host = newHost(env)
            VCL.Glow.Start(host, id)
            local root = rootsOf(host)[1]
            assert.is_nil(spy.byRegion[gateOf(root)], id)
            assert.is_nil(spy.byRegion[root], id)
        end
    end)
end)

describe("VCL.Glow visibility and reduced motion", function()
    it("stops ambient groups while the host is hidden and starts them when it shows", function()
        local _, VCL, _, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "border-glow")
        assert.are.equal(1, playing(spy))
        host:Hide()
        assert.are.equal(0, playing(spy))
        host:Show()
        assert.are.equal(1, playing(spy))
    end)

    it("keeps sprites that pop after a pause hidden in the gaps (startDelay and each cycle's delay)", function()
        local _, VCL, _, env, spy = boot()
        for _, id in ipairs({ "pulse-ring", "double-thump", "star-scatter", "ground-rings" }) do
            local host = newHost(env)
            VCL.Glow.Start(host, id)
            local regions = shownTextures(spy, rootsOf(host)[1])
            assert.is_true(#regions > 1, id)
            for _, region in ipairs(regions) do
                assert.is_not_nil(spy.byRegion[region], id)
                assert.are.equal(0, region:GetAlpha(), id)
            end
        end
    end)

    it("ignores a Stop or SetGate key that is not a plain string, a secret included", function()
        local _, VCL, _, env = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "border-glow")
        local root = rootsOf(host)[1]
        local secret = Harness.secret("border-glow")
        for _, key in ipairs({ 42, secret }) do
            VCL.Glow.Stop(host, key)
            VCL.Glow.SetGate(host, key, false)
        end
        assert.is_true(root:IsShown())
        assert.are.equal(1, gateOf(root):GetAlpha())
    end)

    it("plays a one-shot flash once, not again when the host shows again", function()
        local _, VCL, _, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "flash")
        local flash = spy.groups[1]
        assert.are.equal(1, flash._plays)
        host:Hide()
        host:Show()
        assert.are.equal(1, flash._plays)
    end)

    it("shows every glow as a still border-glow under reduced motion", function()
        local _, VCL, _, env, spy = boot()
        VCL.Animate.SetReducedMotion(true)
        local host = newHost(env)
        local handle = VCL.Glow.Start(host, "star-scatter")
        assert.are.equal("star-scatter", handle.id)
        assert.are.equal(0, playing(spy))
        local regions = shownTextures(spy, rootsOf(host)[1])
        assert.are.equal(1, #regions)
        assert.is_not_nil(regions[1]:GetTexture():find("soft%-shadow"))
        assert.are.equal(0.8, regions[1]:GetAlpha())
    end)
end)

-- The owner's report of 2026-12-19: marching ants and the pillar's noise did not move (the client
-- refuses the scroll), the light pillar was a solid white bar, and the flash was easy to miss.
describe("VCL.Glow on a client that refuses scrolls", function()
    local function tick(ns, seconds)
        local ticker = ns.Animate.ticker
        local fn = ticker and ticker:GetScript("OnUpdate")
        if fn then
            fn(ticker, seconds)
        end
    end

    local function byTexture(spy, root, path)
        for _, t in ipairs(spy.textures[gateOf(root)] or {}) do
            if t:IsShown() and t:GetTexture():find(path, 1, true) then
                return t
            end
        end
    end

    it("marches the ants from the shared ticker, and Stop puts the strips back", function()
        local session, VCL, ns, env, spy = boot({ refuseScroll = true })
        local host = newHost(env)
        assert.is_not_nil(VCL.Glow.Start(host, "marching-ants"))
        local strips = shownTextures(spy, rootsOf(host)[1])
        assert.are.equal(4, #strips)
        local before = {}
        for i, strip in ipairs(strips) do
            before[i] = { strip:GetTexCoord() }
        end
        tick(ns, 0.25)
        for i, strip in ipairs(strips) do
            local now = { strip:GetTexCoord() }
            assert.are_not.same(before[i], now, "strip " .. i)
        end
        host:Hide()
        local hidden = { strips[1]:GetTexCoord() }
        tick(ns, 0.25)
        assert.are.same(hidden, { strips[1]:GetTexCoord() })
        host:Show()
        VCL.Glow.Stop(host)
        assert.is_nil(ns.Animate.ticker:GetScript("OnUpdate"))
        assert.are.same({}, session:errors())
    end)

    it("drifts the light pillar's noise upward", function()
        local _, VCL, ns, env, spy = boot({ refuseScroll = true })
        local host = newHost(env)
        assert.is_not_nil(VCL.Glow.Start(host, "light-pillar"))
        local noise = byTexture(spy, rootsOf(host)[1], "noise")
        local _, v0 = noise:GetTexCoord()
        tick(ns, 1)
        local _, v1 = noise:GetTexCoord()
        -- The coordinates grow on v, so the texture's content climbs the beam.
        assert.is_true(v1 > v0, "the noise moves on v")
    end)
end)

describe("VCL.Glow light pillar", function()
    it("fades upward from the host and never adds up past 0.85 in dark mode", function()
        local _, VCL, _, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "light-pillar", { color = "$primary" })
        local root = rootsOf(host)[1]
        local bottom = 0
        for _, t in ipairs(shownTextures(spy, root)) do
            local g = t._gradient
            assert.is_not_nil(g, t:GetTexture())
            assert.are.equal("VERTICAL", g[1])
            -- minColor is the bottom of a VERTICAL gradient: lit at the host, clear at the top.
            assert.is_true(g[2][4] > 0)
            assert.are.equal(0, g[3][4])
            assert.are.equal("ADD", t:GetBlendMode())
            bottom = bottom + g[2][4]
        end
        assert.is_true(bottom <= 0.85, "the layers add up to " .. bottom)
    end)

    it("blends instead of adding in light mode, where added light turns white", function()
        local _, VCL, _, env, spy = boot()
        VCL.SetMode("light")
        local host = newHost(env)
        VCL.Glow.Start(host, "light-pillar", { color = "$primary" })
        for _, t in ipairs(shownTextures(spy, rootsOf(host)[1])) do
            assert.are.equal("BLEND", t:GetBlendMode())
        end
    end)
end)

describe("VCL.Glow flash replay (opts.replay)", function()
    it("repeats the flash every `replay` seconds while shown, as a preview needs", function()
        local _, VCL, _, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "flash", { replay = 1.5 })
        local group = spy.groups[1]
        assert.are.equal(2, #group._animations)
        assert.are.equal("REPEAT", group._looping)
        local length = 0
        for _, anim in ipairs(group._animations) do
            length = math.max(length, (anim._delay or 0) + anim._duration + (anim._endDelay or 0))
        end
        assert.is_true(math.abs(length - 1.5) < 1e-9, "one cycle is " .. length)
        assert.is_true(group:IsPlaying())
        host:Hide()
        assert.is_false(group:IsPlaying())
        host:Show()
        assert.is_true(group:IsPlaying())
    end)

    it("plays once without replay, or with a replay that is not a plain number above the flash", function()
        local _, VCL, _, env, spy = boot()
        for _, replay in ipairs({ false, 0, -1, "often" }) do
            local host = newHost(env)
            VCL.Glow.Start(host, "flash", { replay = replay })
            local group = spy.byRegion[shownTextures(spy, rootsOf(host)[1])[1]]
            assert.are.equal("NONE", group._looping or "NONE", tostring(replay))
        end
    end)
end)

describe("VCL.Glow default color", function()
    it("tints a glow with no color in $primary, not white (there is no $highlight token)", function()
        local _, VCL, ns, env, spy = boot()
        local host = newHost(env)
        VCL.Glow.Start(host, "border-glow")
        local halo = shownTextures(spy, rootsOf(host)[1])[1]
        local r, g, b = ns.Color.Resolve("$primary", ns.Style.Tokens(ns.Style.Active()))
        assert.are.same({ r, g, b, 1 }, halo._vertex)
    end)
end)
