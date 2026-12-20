-- VCL.Animate (Core/Animate.lua): AnimationGroups with token durations, reuse, reduced motion and
-- the combat rule for protected frames. Since contract 0.8: the scroll kind, Group, ambient and
-- rest, startDelay and speed (spec docs/plan/vcl-media.md, section 6.1).

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    return session, VCL, session.ns.VaultComponentsLib, session.env
end

local function frameIn(env)
    return env.CreateFrame("Frame", nil, env.UIParent)
end

-- Makes every animation group on region refuse TextureCoordTranslation, as a client might.
local function refuseScroll(region)
    local original = region.CreateAnimationGroup
    region.CreateAnimationGroup = function(self, ...)
        local group = original(self, ...)
        local create = group.CreateAnimation
        group.CreateAnimation = function(g, kind, ...)
            if kind == "TextureCoordTranslation" then
                error("refused")
            end
            return create(g, kind, ...)
        end
        return group
    end
end

-- Records the seconds and handle of every C_Timer.NewTimer call. With `late`, a cancelled timer
-- still runs its callback, so a spec can see that a stale timer does nothing on its own.
local function recordTimers(env, late)
    local seconds, handles = {}, {}
    local original = env.C_Timer.NewTimer
    env.C_Timer.NewTimer = function(delay, fn)
        table.insert(seconds, delay)
        local handle
        if late then
            handle = original(delay, function()
                fn(handle)
            end)
            local cancel = handle.Cancel
            handle.Cancel = function(self)
                self.cancelledLate = true
                return cancel ~= nil
            end
        else
            handle = original(delay, fn)
        end
        table.insert(handles, handle)
        return handle
    end
    return seconds, handles
end

describe("VCL.Animate", function()
    it("is public with the documented members", function()
        local _, VCL = boot()
        for _, name in ipairs({
            "Play",
            "Group",
            "Fade",
            "Scale",
            "Slide",
            "Rotate",
            "Color",
            "Flipbook",
            "Path",
            "Stop",
            "Duration",
            "SetReducedMotion",
            "IsReducedMotion",
        }) do
            assert.are.equal("function", type(VCL.Animate[name]), name)
        end
    end)

    it("fades with a token duration, OUT smoothing and the final alpha kept", function()
        local session, VCL, ns, env = boot()
        local frame = frameIn(env)
        local group = VCL.Animate.Fade(frame, 0, 1, { duration = "fast" })
        local anim = group._animations[1]
        assert.are.equal("Alpha", anim._kind)
        assert.are.same({ 0, 1 }, { anim._from, anim._to })
        assert.are.equal(ns.Style.Tokens("Base").duration.fast, anim._duration)
        assert.are.equal("OUT", anim._smoothing)
        assert.is_true(group._toFinalAlpha)
        assert.are.equal("NONE", group._looping)
        assert.is_true(group:IsPlaying())
        assert.are.equal(0, frame:GetAlpha())
        assert.are.equal(0.2, VCL.Animate.Duration("standard"))
        assert.are.equal(0.5, VCL.Animate.Duration(0.5))
        assert.are.equal(0.2, VCL.Animate.Duration("unknown"))
        assert.are.same({}, session:errors())
    end)

    it("reuses one group per region and key, and replaces it for a new kind", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        local first = VCL.Animate.Fade(frame, 0, 1)
        local again = VCL.Animate.Fade(frame, 1, 0, { duration = 0.1 })
        assert.are.equal(first, again)
        assert.are.equal(2, again._plays)
        assert.are.equal(1, #again._animations)
        assert.are.equal(1, again._animations[1]._from)
        local other = VCL.Animate.Play(frame, { kind = "scale", key = "fade", from = 0.9, to = 1 })
        assert.is_true(other ~= first)
        assert.is_false(first:IsPlaying())
        local separate = VCL.Animate.Fade(frame, 0, 1, { key = "intro" })
        assert.is_true(separate ~= other)
    end)

    it("configures every kind", function()
        local _, VCL, ns, env = boot()
        local frame = frameIn(env)
        local texture = frame:CreateTexture(nil, "ARTWORK")
        local scale = VCL.Animate.Scale(frame, 0.95, { 1, 1.1 }, { smoothing = "IN_OUT", loop = "BOUNCE" })
        local s = scale._animations[1]
        assert.are.same({ 0.95, 0.95 }, s._scaleFrom)
        assert.are.same({ 1, 1.1 }, s._scaleTo)
        assert.are.same({ "CENTER", 0, 0 }, s._origin)
        assert.are.equal("IN_OUT", s._smoothing)
        assert.are.equal("BOUNCE", scale._looping)
        assert.is_false(scale._toFinalAlpha)
        local slide = VCL.Animate.Slide(frame, 0, -12, { delay = 0.05 })._animations[1]
        assert.are.same({ 0, -12 }, slide._offset)
        assert.are.equal(0.05, slide._delay)
        assert.are.equal(90, VCL.Animate.Rotate(texture, 90)._animations[1]._degrees)
        local color = VCL.Animate.Color(texture, "azure-40", "#ff000080")._animations[1]
        assert.are.equal("VertexColor", color._kind)
        local a = ns.Palette.colors["azure-40"]
        assert.are.same({ a[1], a[2], a[3], 1 }, color._startColor)
        assert.are.same({ 1, 0, 0 }, { color._endColor[1], color._endColor[2], color._endColor[3] })
        local flip = VCL.Animate.Flipbook(texture, 4, 4, 15)._animations[1]
        assert.are.same({ 4, 4, 15 }, { flip._rows, flip._columns, flip._frames })
        local path = VCL.Animate.Path(frame, { { 10, 0 }, { 10, 10 } })._animations[1]
        assert.are.equal("SMOOTH", path._curve)
        assert.are.equal(2, #path._points)
        assert.are.same({ 10, 10 }, path._points[2]._offset)
    end)

    it("runs onFinished when the group finishes", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        local done = {}
        local group = VCL.Animate.Fade(frame, 1, 0, {
            onFinished = function(region)
                table.insert(done, region)
            end,
        })
        group:Finish()
        assert.are.same({ frame }, done)
    end)

    it("jumps to the end state under reduced motion", function()
        local _, VCL, ns, env = boot()
        local frame = frameIn(env)
        local texture = frame:CreateTexture(nil, "ARTWORK")
        local finished = 0
        local function onFinished()
            finished = finished + 1
        end
        VCL.Animate.SetReducedMotion(true)
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.is_nil(VCL.Animate.Fade(frame, 0, 0.4, { onFinished = onFinished }))
        assert.are.equal(0.4, frame:GetAlpha())
        assert.is_nil(VCL.Animate.Color(texture, "black", "azure-40", { onFinished = onFinished }))
        local a = ns.Palette.colors["azure-40"]
        assert.are.same({ a[1], a[2], a[3], 1 }, texture._vertex)
        assert.is_nil(VCL.Animate.Slide(frame, 0, 10, { onFinished = onFinished }))
        assert.are.equal(3, finished)
        VCL.Animate.SetReducedMotion(false)
        assert.is_true(VCL.Animate.Fade(frame, 0, 1) ~= nil)
    end)

    it("never animates a protected frame, or its textures, in combat", function()
        local session, VCL, _, env = boot()
        local frame = frameIn(env)
        frame._protected = true
        local texture = frame:CreateTexture(nil, "ARTWORK")
        session:setCombat(true)
        assert.is_nil(VCL.Animate.Fade(frame, 0, 1))
        assert.is_nil(VCL.Animate.Fade(texture, 0, 1))
        assert.are.equal(1, frame:GetAlpha())
        -- An unprotected frame still animates in combat.
        assert.is_true(VCL.Animate.Fade(frameIn(env), 0, 1) ~= nil)
        session:setCombat(false)
        assert.is_true(VCL.Animate.Fade(frame, 0, 1) ~= nil)
    end)

    it("never touches a forbidden region, and treats a secret or failing IsProtected as protected", function()
        local session, VCL, _, env = boot()
        local forbidden = frameIn(env)
        forbidden._forbidden = true
        assert.is_nil(VCL.Animate.Fade(forbidden, 0, 1))
        assert.is_nil(forbidden._alpha)
        VCL.Animate.SetReducedMotion(true)
        assert.is_nil(VCL.Animate.Fade(forbidden, 0, 0.5))
        assert.is_nil(forbidden._alpha)
        VCL.Animate.SetReducedMotion(false)
        local secretForbidden = frameIn(env)
        secretForbidden.IsForbidden = function()
            return Harness.secret(false)
        end
        assert.is_nil(VCL.Animate.Fade(secretForbidden, 0, 1))

        local secret = frameIn(env)
        secret.IsProtected = function()
            return Harness.secret(true), Harness.secret(true)
        end
        local failing = frameIn(env)
        failing.IsProtected = function()
            error("no")
        end
        local child = secret:CreateTexture(nil, "ARTWORK")
        session:setCombat(true)
        assert.is_nil(VCL.Animate.Fade(secret, 0, 1))
        assert.is_nil(VCL.Animate.Fade(child, 0, 1))
        assert.is_nil(VCL.Animate.Fade(failing, 0, 1))
        session:setCombat(false)
        assert.is_true(VCL.Animate.Fade(secret, 0, 1) ~= nil)
        assert.are.same({}, session:errors())
    end)

    it("stops the running group before it plays again", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        local group = VCL.Animate.Fade(frame, 0, 1)
        local stops = group._stops or 0
        VCL.Animate.Fade(frame, 1, 0)
        assert.are.equal(stops + 1, group._stops)
        assert.is_true(group:IsPlaying())
    end)

    it("under reduced motion stops a running group and fades to 1 by default", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        local group = VCL.Animate.Fade(frame, 0, 1)
        assert.is_true(group:IsPlaying())
        VCL.Animate.SetReducedMotion(true)
        assert.is_nil(VCL.Animate.Fade(frame, 1, 0))
        assert.is_false(group:IsPlaying())
        assert.are.equal(0, frame:GetAlpha())
        assert.is_nil(VCL.Animate.Fade(frame, 0))
        assert.are.equal(1, frame:GetAlpha())
        VCL.Animate.SetReducedMotion(false)
    end)

    it("reports a bad spec and stops one or every animation", function()
        local session, VCL, _, env = boot()
        local frame = frameIn(env)
        assert.is_nil(VCL.Animate.Play(frame, { kind = "wobble" }))
        assert.is_nil(VCL.Animate.Color(frame:CreateTexture(), "not-a-color", "azure-40"))
        assert.are.equal(2, #session:errors())
        local fade = VCL.Animate.Fade(frame, 0, 1)
        local slide = VCL.Animate.Slide(frame, 4, 0)
        VCL.Animate.Stop(frame, "fade")
        assert.is_false(fade:IsPlaying())
        assert.is_true(slide:IsPlaying())
        VCL.Animate.Stop(frame)
        assert.is_false(slide:IsPlaying())
    end)

    describe("since contract 0.8", function()
        it("scrolls a texture with a TextureCoordTranslation, looping at an even pace", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local group = VCL.Animate.Play(texture, { kind = "scroll", duration = 8 })
            local anim = group._animations[1]
            assert.are.equal("TextureCoordTranslation", anim._kind)
            assert.are.same({ 1, 0 }, anim._offset)
            assert.are.equal(8, anim._duration)
            assert.are.equal("REPEAT", group._looping)
            assert.are.equal("NONE", anim._smoothing)
            assert.is_false(group._toFinalAlpha)
            assert.is_true(group:IsPlaying())
            local other = frameIn(env):CreateTexture(nil, "ARTWORK")
            local bounced =
                VCL.Animate.Play(other, { kind = "scroll", u = 0, v = -1, loop = "BOUNCE", smoothing = "IN" })
            assert.are.same({ 0, -1 }, bounced._animations[1]._offset)
            assert.are.equal("BOUNCE", bounced._looping)
            assert.are.equal("IN", bounced._animations[1]._smoothing)
            assert.are.same({}, session:errors())
        end)

        it("treats a TextureCoordTranslation without SetOffset as refused (Forever 1.60.1)", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local original = texture.CreateAnimationGroup
            texture.CreateAnimationGroup = function(self, ...)
                local group = original(self, ...)
                local create = group.CreateAnimation
                group.CreateAnimation = function(g, kind, ...)
                    local anim = create(g, kind, ...)
                    if kind == "TextureCoordTranslation" then
                        anim.SetOffset = false -- the stub inherits methods, so mask it
                    end
                    return anim
                end
                return group
            end
            for _ = 1, 5 do
                assert.is_nil(VCL.Animate.Play(texture, { kind = "scroll" }))
            end
            assert.are.same({}, session:errors())
            assert.is_true(VCL.Animate.Fade(texture, 0, 1) ~= nil)
        end)

        it("returns nil for a refused scroll, without an error, from then on", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            refuseScroll(texture)
            assert.is_nil(VCL.Animate.Play(texture, { kind = "scroll" }))
            assert.is_nil(VCL.Animate.Play(texture, { kind = "scroll", key = "second" }))
            assert.is_nil(VCL.Animate.Group(texture, { { kind = "scroll" }, { kind = "fade" } }))
            local unrefused = frameIn(env):CreateTexture(nil, "ARTWORK")
            assert.is_nil(VCL.Animate.Play(unrefused, { kind = "scroll" }))
            assert.are.same({}, session:errors())
            -- Other kinds still play on the same region.
            assert.is_true(VCL.Animate.Fade(texture, 0, 1) ~= nil)
        end)

        it("builds one group with several animations from Group", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local done = 0
            local group = VCL.Animate.Group(texture, {
                { kind = "slide", x = 0, y = 20, duration = 2.5, smoothing = "NONE" },
                { kind = "fade", from = 1, to = 0, duration = 2.5, key = "ignored", loop = "BOUNCE" },
            }, {
                key = "rise",
                loop = "REPEAT",
                onFinished = function()
                    done = done + 1
                end,
            })
            assert.are.equal(2, #group._animations)
            local slide, fade = group._animations[1], group._animations[2]
            assert.are.same({ "Translation", "Alpha" }, { slide._kind, fade._kind })
            assert.are.same({ 0, 20 }, slide._offset)
            assert.are.same({ 1, 0 }, { fade._from, fade._to })
            assert.are.same({ 2.5, 2.5 }, { slide._duration, fade._duration })
            assert.are.equal("REPEAT", group._looping)
            assert.is_true(group._toFinalAlpha)
            assert.is_true(group:IsPlaying())
            assert.are.equal(1, texture:GetAlpha())
            group:Finish()
            assert.are.equal(1, done)
            -- The same key and kinds reuse the group; Stop takes the key.
            local again = VCL.Animate.Group(
                texture,
                { { kind = "slide", y = 10 }, { kind = "fade" } },
                { key = "rise" }
            )
            assert.are.equal(group, again)
            assert.are.equal(2, #again._animations)
            VCL.Animate.Stop(texture, "rise")
            assert.is_false(again:IsPlaying())
            -- A scroll in a group loops by default.
            local scroll = VCL.Animate.Group(texture, { { kind = "scroll" }, { kind = "fade" } }, { key = "flow" })
            assert.are.equal("REPEAT", scroll._looping)
            assert.are.same({}, session:errors())
        end)

        it("refuses a group with two flipbooks or an unknown kind", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            assert.is_nil(VCL.Animate.Group(texture, { { kind = "flipbook" }, { kind = "flipbook" } }))
            assert.is_nil(VCL.Animate.Group(texture, { { kind = "wobble" } }))
            assert.is_nil(VCL.Animate.Group(texture, {}))
            assert.are.equal(3, #session:errors())
            assert.is_true(
                VCL.Animate.Group(texture, { { kind = "flipbook", rows = 2, columns = 2 }, { kind = "fade" } }) ~= nil
            )
        end)

        it("stops an ambient animation under reduced motion and leaves it at its rest alpha", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local finished = 0
            local function onFinished()
                finished = finished + 1
            end
            local pulse = VCL.Animate.Fade(texture, 0, 0.15, { loop = "BOUNCE", ambient = true, rest = 0.05 })
            assert.is_true(pulse:IsPlaying())
            VCL.Animate.SetReducedMotion(true)
            assert.is_false(pulse:IsPlaying())
            assert.are.equal(0.05, texture:GetAlpha())
            -- Played while reduced motion is on: still, at rest, no onFinished, nil.
            texture:SetAlpha(1)
            local nothing = VCL.Animate.Fade(texture, 0, 0.15, { ambient = true, rest = 0.2, onFinished = onFinished })
            assert.is_nil(nothing)
            assert.are.equal(0.2, texture:GetAlpha())
            local sprite = frameIn(env):CreateTexture(nil, "ARTWORK")
            sprite:SetAlpha(0.7)
            assert.is_nil(
                VCL.Animate.Group(sprite, { { kind = "slide", y = 10 }, { kind = "fade", from = 1, to = 0 } }, {
                    ambient = true,
                    onFinished = onFinished,
                })
            )
            -- No rest: the region is left as it was.
            assert.are.equal(0.7, sprite:GetAlpha())
            assert.are.equal(0, finished)
            VCL.Animate.SetReducedMotion(false)
            -- A one-shot (not ambient) keeps running when reduced motion turns on.
            local oneShot = VCL.Animate.Slide(sprite, 0, 4)
            VCL.Animate.SetReducedMotion(true)
            assert.is_true(oneShot:IsPlaying())
            VCL.Animate.SetReducedMotion(false)
            assert.are.same({}, session:errors())
        end)

        it("waits startDelay once before the first cycle, and Stop cancels the wait", function()
            local session, VCL, _, env = boot()
            local seconds, handles = recordTimers(env)
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local group = VCL.Animate.Group(
                texture,
                { { kind = "slide", y = 10 }, { kind = "fade", from = 0, to = 1 } },
                {
                    loop = "REPEAT",
                    startDelay = 1.5,
                }
            )
            assert.are.same({ 1.5 }, seconds)
            assert.is_false(group:IsPlaying())
            -- The start delay is not the per-cycle delay.
            assert.are.same({ 0, 0 }, { group._animations[1]._delay, group._animations[2]._delay })
            assert.are.equal(0, texture:GetAlpha())
            session:flush()
            assert.is_true(group:IsPlaying())
            assert.are.equal(1, group._plays)

            local cancelled = VCL.Animate.Fade(texture, 0, 1, { key = "late", startDelay = 2 })
            VCL.Animate.Stop(texture, "late")
            assert.is_true(handles[2]:IsCancelled())
            session:flush()
            assert.is_false(cancelled:IsPlaying())
            assert.are.equal(0, cancelled._plays)

            -- A new play on the key replaces the pending wait: one play, not two.
            local replay = VCL.Animate.Fade(texture, 0, 1, { key = "twice", startDelay = 2 })
            VCL.Animate.Fade(texture, 0, 1, { key = "twice", startDelay = 3 })
            assert.is_true(handles[3]:IsCancelled())
            session:flush()
            assert.are.equal(1, replay._plays)

            -- Reduced motion cancels an ambient wait.
            local ambient =
                VCL.Animate.Fade(texture, 0, 1, { key = "glow", ambient = true, rest = 0.3, startDelay = 1 })
            VCL.Animate.SetReducedMotion(true)
            session:flush()
            assert.are.equal(0, ambient._plays)
            assert.are.equal(0.3, texture:GetAlpha())
            VCL.Animate.SetReducedMotion(false)
            assert.are.same({}, session:errors())
        end)

        it("jumps a delayed one-shot to its end when reduced motion turns on during the wait", function()
            local session, VCL, _, env = boot()
            recordTimers(env)
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local finished = 0
            local group = VCL.Animate.Fade(texture, 0, 0.8, {
                startDelay = 1,
                onFinished = function()
                    finished = finished + 1
                end,
            })
            assert.are.equal(0, texture:GetAlpha())
            VCL.Animate.SetReducedMotion(true)
            session:flush()
            assert.are.equal(0, group._plays)
            assert.are.equal(0.8, texture:GetAlpha())
            assert.are.equal(1, finished)
            VCL.Animate.SetReducedMotion(false)
            assert.are.same({}, session:errors())
        end)

        it("ignores a stale timer that fires after its wait was cancelled", function()
            local session, VCL, _, env = boot()
            local _, handles = recordTimers(env, true)
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local group = VCL.Animate.Fade(texture, 0, 1, { startDelay = 1 })
            VCL.Animate.Stop(texture)
            local replay = VCL.Animate.Fade(texture, 0, 1, { key = "again", startDelay = 1 })
            VCL.Animate.Fade(texture, 0, 1, { key = "again", startDelay = 2 })
            assert.is_true(handles[1].cancelledLate and handles[2].cancelledLate)
            session:flush()
            assert.are.equal(0, group._plays)
            assert.are.equal(1, replay._plays)
        end)

        it("divides each cycle's delay and the startDelay by speed too", function()
            local session, VCL, _, env = boot()
            local seconds = recordTimers(env)
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local sheen = VCL.Animate.Play(texture, {
                kind = "slide",
                x = 100,
                duration = 1.2,
                delay = 3.8,
                loop = "REPEAT",
                ambient = true,
                startDelay = 1,
                speed = 2,
            })
            assert.are.equal(0.6, sheen._animations[1]._duration)
            assert.are.equal(1.9, sheen._animations[1]._delay)
            assert.are.same({ 0.5 }, seconds)
            assert.are.same({}, session:errors())
        end)

        it("keeps an ambient fade at its dim end while it waits on startDelay", function()
            local session, VCL, _, env = boot()
            recordTimers(env)
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            texture:SetAlpha(0)
            local group = VCL.Animate.Group(texture, {
                { kind = "slide", y = 10, duration = 2.5 },
                { kind = "fade", from = 1, to = 0, duration = 2.5 },
            }, { loop = "REPEAT", ambient = true, rest = 0, startDelay = 1 })
            assert.is_false(group:IsPlaying())
            assert.are.equal(0, texture:GetAlpha())
            session:flush()
            assert.is_true(group:IsPlaying())
            assert.are.equal(1, texture:GetAlpha())
        end)

        it("plays the ambient groups reduced motion stopped again when it turns off", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local pulse = VCL.Animate.Fade(texture, 0, 0.5, { loop = "BOUNCE", ambient = true, rest = 0.2 })
            local other = frameIn(env):CreateTexture(nil, "ARTWORK")
            local stopped = VCL.Animate.Fade(other, 0, 0.5, { loop = "BOUNCE", ambient = true, rest = 0.2 })
            VCL.Animate.SetReducedMotion(true)
            assert.is_false(pulse:IsPlaying())
            -- Stopped by its owner while reduced motion was on: stays stopped.
            VCL.Animate.Stop(other)
            VCL.Animate.SetReducedMotion(false)
            assert.is_true(pulse:IsPlaying())
            assert.is_false(stopped:IsPlaying())
            assert.are.same({}, session:errors())
        end)

        it("does not start a delayed animation on a protected frame once combat began", function()
            local session, VCL, _, env = boot()
            local frame = frameIn(env)
            frame._protected = true
            local group = VCL.Animate.Fade(frame, 0, 1, { startDelay = 1 })
            session:setCombat(true)
            session:flush()
            assert.are.equal(0, group._plays)
            session:setCombat(false)
        end)

        it("divides every duration by speed when the group is built", function()
            local session, VCL, _, env = boot()
            local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
            local scroll = VCL.Animate.Play(texture, { kind = "scroll", duration = 8, speed = 2 })
            assert.are.equal(4, scroll._animations[1]._duration)
            local group = VCL.Animate.Group(texture, {
                { kind = "slide", y = 10, duration = 3, delay = 1 },
                { kind = "fade", duration = "standard" },
            }, { speed = 0.5 })
            assert.are.equal(6, group._animations[1]._duration)
            assert.are.equal(2, group._animations[1]._delay)
            assert.are.equal(VCL.Animate.Duration("standard") * 2, group._animations[2]._duration)
            assert.are.same({}, session:errors())
            -- Zero, a string or a secret is reported and counts as 1.
            for i, wrong in ipairs({ 0, "fast", Harness.secret(2) }) do
                local g =
                    VCL.Animate.Play(texture, { kind = "scroll", key = "wrong" .. i, duration = 8, speed = wrong })
                assert.are.equal(8, g._animations[1]._duration)
            end
            assert.are.equal(3, #session:errors())
        end)
    end)
end)

describe("VCL.Animate hold (since contract 0.8, ADR-0057)", function()
    local function anims(group)
        return { group:GetAnimations() }
    end

    it("gives the last animation an end delay, so the end state stays until Stop", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        local group =
            VCL.Animate.Scale(frame, 1, 0.98, { duration = "fast", smoothing = "OUT", hold = true, key = "press" })
        local scale = anims(group)[1]
        assert.are.equal(3600, scale._endDelay)
        assert.are.same({ 0.98, 0.98 }, scale._scaleTo)
        assert.is_true(group:IsPlaying())
        VCL.Animate.Stop(frame, "press")
        assert.is_false(group:IsPlaying())
        -- Seconds hold that long; a reused group without hold has no end delay.
        group = VCL.Animate.Scale(frame, 1, 0.98, { hold = 2, key = "press" })
        assert.are.equal(2, anims(group)[1]._endDelay)
        group = VCL.Animate.Scale(frame, 1, 0.98, { key = "press" })
        assert.are.equal(0, anims(group)[1]._endDelay)
    end)

    it("holds only the last animation of a Group, and is not divided by speed", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        local group = VCL.Animate.Group(frame, {
            { kind = "scale", from = 0.001, to = 1 },
            { kind = "fade", from = 0.58, to = 0 },
        }, { key = "ripple", hold = 1.5, speed = 2 })
        local list = anims(group)
        assert.are.equal(0, list[1]._endDelay)
        assert.are.equal(1.5, list[2]._endDelay)
    end)

    it("ignores a hold that is not a plain number above 0 or true", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        for _, hold in ipairs({ -1, 0, "long", false }) do
            local group = VCL.Animate.Scale(frame, 1, 0.98, { hold = hold, key = "press" })
            assert.are.equal(0, anims(group)[1]._endDelay)
        end
    end)

    it("skips a held scale under reduced motion: nothing is held", function()
        local _, VCL, _, env = boot()
        local frame = frameIn(env)
        VCL.Animate.SetReducedMotion(true)
        assert.is_nil(VCL.Animate.Scale(frame, 1, 0.98, { hold = true, key = "press" }))
        VCL.Animate.SetReducedMotion(false)
    end)
end)

-- The scroll fallback (2026-12-19): Forever 1.60.1 makes a TextureCoordTranslation without
-- SetOffset, so ns.Animate.PlayScroll moves the texture coordinates from the library's one shared
-- ticker instead. Internal (ns only); VCL.Animate.Play still returns nil for a refused scroll.
describe("ns.Animate.PlayScroll on the shared ticker", function()
    -- A texture whose client refuses the scroll, with a GetTexCoord (the stub keeps only
    -- _texCoord) and a SetTexCoord that stores eight plain fields, so a tick allocates nothing.
    local function refusedTexture(env, parent)
        local texture = (parent or frameIn(env)):CreateTexture(nil, "ARTWORK")
        refuseScroll(texture)
        texture._coords = { 0, 0, 0, 1, 1, 0, 1, 1 }
        texture.SetTexCoord = function(self, a, b, c, d, e, f, g, h)
            local t = self._coords
            if e == nil then
                -- left, right, top, bottom
                t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8] = a, c, a, d, b, c, b, d
            else
                t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8] = a, b, c, d, e, f, g, h
            end
        end
        texture.GetTexCoord = function(self)
            local t = self._coords
            return t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8]
        end
        return texture
    end

    local function tick(ns, seconds)
        local ticker = ns.Animate.ticker
        local fn = ticker and ticker:GetScript("OnUpdate")
        if fn then
            fn(ticker, seconds)
        end
    end

    local function near(expected, actual, message)
        assert.is_true(math.abs(expected - actual) < 1e-9, (message or "") .. " " .. expected .. " vs " .. actual)
    end

    -- The upper-left corner's u and v.
    local function ul(texture)
        return texture._coords[1], texture._coords[2]
    end

    it("uses the engine's animation when the client makes one", function()
        local _, _, ns, env = boot()
        local texture = frameIn(env):CreateTexture(nil, "ARTWORK")
        local group = ns.Animate.PlayScroll(texture, { kind = "scroll", duration = 8, ambient = true })
        assert.are.equal("TextureCoordTranslation", group._animations[1]._kind)
        assert.is_nil(ns.Animate.ticker)
    end)

    it("moves a refused scroll's coordinates by u and v per cycle, looping, at the given speed", function()
        local session, VCL, ns, env = boot()
        local texture = refusedTexture(env)
        assert.is_nil(VCL.Animate.Play(texture, { kind = "scroll" }))
        assert.are.equal(true, ns.Animate.PlayScroll(texture, { kind = "scroll", u = 1, v = 0, duration = 4 }))
        tick(ns, 1)
        near(0.25, (ul(texture)))
        tick(ns, 2)
        near(0.75, (ul(texture)))
        tick(ns, 2) -- past the end of the cycle: it wraps, never grows
        near(0.25, (ul(texture)))
        -- v, a negative direction and speed 2 (a 2-second cycle).
        local other = refusedTexture(env)
        ns.Animate.PlayScroll(other, { kind = "scroll", u = 0, v = -1, duration = 4, speed = 2 })
        tick(ns, 0.5)
        local u, v = ul(other)
        near(0, u)
        near(-0.25, v)
        assert.are.same({}, session:errors())
    end)

    it("moves along the texture's own axes from its current, transposed coordinates", function()
        local _, _, ns, env = boot()
        local texture = refusedTexture(env)
        texture:SetTexCoord(0, 0, 3, 0, 0, 1, 3, 1)
        ns.Animate.PlayScroll(texture, { kind = "scroll", u = -1, duration = 2 })
        tick(ns, 0.5)
        local c = texture._coords
        near(-0.25, c[1])
        near(0, c[2])
        near(2.75, c[3])
        near(-0.25, c[5])
        near(2.75, c[7])
        near(1, c[8])
    end)

    it("shares one ticker, which runs only while a scroll needs it, and Stop puts the coordinates back", function()
        local _, VCL, ns, env = boot()
        local a, b = refusedTexture(env), refusedTexture(env)
        ns.Animate.PlayScroll(a, { kind = "scroll", key = "a", duration = 4 })
        local ticker = ns.Animate.ticker
        ns.Animate.PlayScroll(b, { kind = "scroll", key = "b", duration = 4 })
        assert.are.equal(ticker, ns.Animate.ticker)
        assert.are.equal("function", type(ticker:GetScript("OnUpdate")))
        tick(ns, 1)
        VCL.Animate.Stop(a, "a")
        assert.are.same({ 0, 0, 0, 1, 1, 0, 1, 1 }, a._coords)
        tick(ns, 1)
        near(0.5, (ul(b)))
        near(0, (ul(a)))
        VCL.Animate.Stop(b)
        assert.is_nil(ticker:GetScript("OnUpdate"))
        -- Playing the same key again restarts from the coordinates it began with.
        ns.Animate.PlayScroll(b, { kind = "scroll", key = "b", duration = 4 })
        tick(ns, 1)
        ns.Animate.PlayScroll(b, { kind = "scroll", key = "b", duration = 4 })
        near(0, (ul(b)))
    end)

    it("pauses while the region is hidden and goes on from there when it shows", function()
        local _, _, ns, env = boot()
        local parent = frameIn(env)
        local texture = refusedTexture(env, parent)
        ns.Animate.PlayScroll(texture, { kind = "scroll", duration = 4, ambient = true })
        tick(ns, 1)
        parent:Hide()
        tick(ns, 1)
        near(0.25, (ul(texture)))
        parent:Show()
        tick(ns, 1)
        near(0.5, (ul(texture)))
    end)

    it("waits startDelay and each cycle's delay", function()
        local _, _, ns, env = boot()
        local texture = refusedTexture(env)
        ns.Animate.PlayScroll(texture, { kind = "scroll", duration = 2, startDelay = 1, delay = 1 })
        tick(ns, 1)
        near(0, (ul(texture)))
        tick(ns, 1) -- the cycle's own delay
        near(0, (ul(texture)))
        tick(ns, 1)
        near(0.5, (ul(texture)))
    end)

    it("bounces, and a one-shot ends at its start coordinates and calls onFinished", function()
        local _, _, ns, env = boot()
        local bounce = refusedTexture(env)
        ns.Animate.PlayScroll(bounce, { kind = "scroll", duration = 2, loop = "BOUNCE" })
        tick(ns, 2.5)
        near(0.75, (ul(bounce)))
        local once = refusedTexture(env)
        local done = {}
        ns.Animate.PlayScroll(once, {
            kind = "scroll",
            duration = 2,
            loop = "NONE",
            onFinished = function(region)
                table.insert(done, region)
            end,
        })
        tick(ns, 1)
        near(0.5, (ul(once)))
        tick(ns, 1.5)
        near(0, (ul(once)))
        assert.are.same({ once }, done)
        tick(ns, 1)
        assert.are.equal(1, #done)
    end)

    it("does not move under reduced motion, and stops and resumes with it", function()
        local _, VCL, ns, env = boot()
        VCL.Animate.SetReducedMotion(true)
        local still = refusedTexture(env)
        assert.is_nil(ns.Animate.PlayScroll(still, { kind = "scroll", ambient = true }))
        tick(ns, 1)
        near(0, (ul(still)))
        VCL.Animate.SetReducedMotion(false)
        local texture = refusedTexture(env)
        ns.Animate.PlayScroll(texture, { kind = "scroll", duration = 4, ambient = true })
        tick(ns, 1)
        VCL.Animate.SetReducedMotion(true)
        near(0, (ul(texture)))
        tick(ns, 1)
        near(0, (ul(texture)))
        VCL.Animate.SetReducedMotion(false)
        tick(ns, 1)
        near(0.25, (ul(texture)))
    end)

    it("refuses forbidden regions, protected ones in combat, and more than the cap", function()
        local session, _, ns, env = boot()
        local forbidden = refusedTexture(env)
        forbidden._forbidden = true
        assert.is_nil(ns.Animate.PlayScroll(forbidden, { kind = "scroll" }))
        local guarded = frameIn(env)
        guarded._protected = true
        session:setCombat(true)
        assert.is_nil(ns.Animate.PlayScroll(refusedTexture(env, guarded), { kind = "scroll" }))
        session:setCombat(false)
        local parent = frameIn(env)
        local made = 0
        for i = 1, ns.Animate.MAX_TICKED + 5 do
            if ns.Animate.PlayScroll(refusedTexture(env, parent), { kind = "scroll", key = "k" .. i }) then
                made = made + 1
            end
        end
        assert.are.equal(ns.Animate.MAX_TICKED, made)
        assert.are.same({}, session:errors())
    end)

    it("allocates nothing per tick", function()
        local _, _, ns, env = boot()
        for _ = 1, 20 do
            ns.Animate.PlayScroll(refusedTexture(env), { kind = "scroll", duration = 3, loop = "BOUNCE" })
        end
        tick(ns, 0.016)
        -- The JIT compiler allocates its own traces; measure the interpreter.
        local jit = rawget(_G, "jit")
        if jit then
            jit.off()
        end
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 500 do
            tick(ns, 0.016)
        end
        local after = collectgarbage("count")
        collectgarbage("restart")
        if jit then
            jit.on()
        end
        assert.is_true(after - before < 1, "allocated " .. (after - before) .. " KiB")
    end)
end)
