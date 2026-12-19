-- ns.ButtonFace (Core/ButtonFace.lua, since contract 0.8, ADR-0057): the hover face fade, the
-- held press scale and the ripple of Button and IconButton (docs/plan/web-look.md sections 5.1
-- and 6).

local function boot(opts)
    local session = Harness.new(opts):boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env, session.ns.VaultComponentsLib
end

-- A button with one point on UIParent, so GetLeft and GetBottom answer (100, 50), 80 x 32.
local function placed(VCL, env, props)
    props = props or {}
    props.label = props.label or "Bags"
    props.width = props.width or 80
    local button = VCL.Button(env.UIParent, props)
    button:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 100, 50)
    return button
end

local function anims(group)
    return { group:GetAnimations() }
end

describe("ButtonFace", function()
    it("builds the hover, ripple and content frames above the button", function()
        local _, VCL, env, ns = boot()
        local button = placed(VCL, env)
        local face = button.vcl.face
        assert.are.equal("table", type(ns.ButtonFace))
        for _, name in ipairs({ "hover", "ripple", "content" }) do
            assert.are.equal(button, face[name]:GetParent(), name)
        end
        -- The hover face's box frame sits inside the container: fade and box opacity never share
        -- a region.
        assert.are.equal(face.hover, face.hoverBox.frame:GetParent())
        assert.are_not.equal(face.hover, face.hoverBox.frame)
        assert.are.equal(face.ripple, face.rippleBox.frame)
    end)

    it("paints the hover face in the root's shape: a pill root gets pill caps on the hover box", function()
        local _, VCL, env = boot()
        for _, make in ipairs({
            function()
                return placed(VCL, env, { radius = "full" })
            end,
            function()
                return placed(VCL, env, { parts = { root = { radius = "full" } } })
            end,
        }) do
            local button = make()
            local root, hover = button.vcl.box, button.vcl.face.hoverBox
            assert.truthy(root.pill and root.pill[1]:IsShown(), "the root is a pill")
            assert.truthy(hover.pill and hover.pill[1], "the hover face has pill caps")
            assert.is_true(hover.pill[1]:IsShown())
            assert.are.equal(root.pill[1]._texture, hover.pill[1]._texture)
            assert.are.equal(root.pill[2]._texture, hover.pill[2]._texture)
        end
        -- A smaller radius follows too: the hover face's mask is the root's.
        local small = placed(VCL, env, { radius = "sm" })
        assert.are.equal(small.vcl.box.mask._texture, small.vcl.face.hoverBox.mask._texture)
    end)

    it("paints the hover face hidden at rest, with its frame color off and the hover stops", function()
        local _, VCL, env, ns = boot()
        local button = placed(VCL, env)
        local face = button.vcl.face
        local tokens = ns.Widget.Resolve(button).tokens
        assert.is_true(face.hover:IsShown())
        assert.are.equal(0, face.hover:GetAlpha())
        local box = face.hoverBox
        -- color = false: no outer fill; the inner fill is the face-shade base.
        assert.is_false(box.fill:IsShown())
        local r, g, b = ns.Color.Resolve("$primary-face-shade", tokens)
        assert.are.same({ r, g, b, 1 }, box.inner._color)
        assert.are.equal(ns.Textures.Path("face-hover-a"), box.layers[3]._texture)
    end)

    it("fades the hover face in over emphasis and out again", function()
        local session, VCL, env, ns = boot()
        local button = placed(VCL, env)
        local face = button.vcl.face
        session:script(button, "OnEnter")
        local group = face.fadeGroup
        assert.is_true(group:IsPlaying())
        local fade = anims(group)[1]
        local emphasis = ns.Style.Tokens("Base").duration.emphasis
        assert.are.same({ 0, 1, emphasis, "IN_OUT" }, { fade._from, fade._to, fade._duration, fade._smoothing })
        group:Finish()
        assert.are.equal(1, face.hover:GetAlpha())
        session:script(button, "OnLeave")
        fade = anims(face.fadeGroup)[1]
        assert.are.same({ 1, 0 }, { fade._from, fade._to })
        face.fadeGroup:Finish()
        assert.are.equal(0, face.hover:GetAlpha())
    end)

    it("starts a reversed fade from where the running one has got to", function()
        local session, VCL, env = boot()
        local button = placed(VCL, env)
        local face = button.vcl.face
        session:script(button, "OnEnter")
        local duration = anims(face.fadeGroup)[1]._duration
        session.world.now = session.world.now + duration / 4
        session:script(button, "OnLeave")
        local fade = anims(face.fadeGroup)[1]
        assert.is_true(math.abs(fade._from - 0.25) < 1e-9)
        assert.are.equal(0, fade._to)
    end)

    it("sets the hover face at once under reduced motion and for a forced hover", function()
        local session, VCL, env = boot()
        VCL.Animate.SetReducedMotion(true)
        local button = placed(VCL, env)
        session:script(button, "OnEnter")
        assert.are.equal(1, button.vcl.face.hover:GetAlpha())
        session:script(button, "OnLeave")
        assert.are.equal(0, button.vcl.face.hover:GetAlpha())
        VCL.Animate.SetReducedMotion(false)

        local forced = placed(VCL, env, { forceStates = { hover = true } })
        assert.are.equal(1, forced.vcl.face.hover:GetAlpha())
        assert.is_nil(forced.vcl.face.fadeGroup)
        forced:SetProps({ forceStates = {} })
        assert.are.same(
            { 1, 0 },
            { anims(forced.vcl.face.fadeGroup)[1]._from, anims(forced.vcl.face.fadeGroup)[1]._to }
        )
    end)

    it("fades the hover face out when the button turns disabled", function()
        local session, VCL, env = boot()
        local button = placed(VCL, env)
        session:script(button, "OnEnter")
        button.vcl.face.fadeGroup:Finish()
        button:SetDisabled(true)
        local fade = anims(button.vcl.face.fadeGroup)[1]
        assert.are.same({ 1, 0 }, { fade._from, fade._to })
    end)

    it("keeps the hover face hidden on variants without one", function()
        local session, VCL, env = boot()
        for _, variant in ipairs({ "outline", "neutral", "ghost", "link" }) do
            local button = placed(VCL, env, { variant = variant })
            session:script(button, "OnEnter")
            assert.is_false(button.vcl.face.hover:IsShown(), variant)
            assert.are.equal(0, button.vcl.face.hover:GetAlpha(), variant)
        end
        -- A variant change takes the hover face away.
        local button = placed(VCL, env)
        session:script(button, "OnEnter")
        button:SetProps({ variant = "ghost" })
        assert.is_false(button.vcl.face.hover:IsShown())
    end)

    it("plays the held press scale on press and the release scale on release", function()
        local session, VCL, env, ns = boot()
        local button = placed(VCL, env)
        local face = button.vcl.face
        session:script(button, "OnMouseDown", "LeftButton")
        local press = face.pressGroup
        assert.is_true(press:IsPlaying())
        local scale = anims(press)[1]
        local fast = ns.Style.Tokens("Base").duration.fast
        assert.are.same({ 1, 1 }, scale._scaleFrom)
        assert.are.same({ 0.98, 0.98 }, scale._scaleTo)
        assert.are.same({ fast, "OUT", 3600 }, { scale._duration, scale._smoothing, scale._endDelay })
        assert.are.same({ "CENTER", 0, 0 }, scale._origin)
        session:script(button, "OnMouseUp")
        assert.is_false(press:IsPlaying())
        local release = anims(face.releaseGroup)[1]
        assert.is_true(face.releaseGroup:IsPlaying())
        assert.are.same({ { 0.98, 0.98 }, { 1, 1 }, fast, 0 }, {
            release._scaleFrom,
            release._scaleTo,
            release._duration,
            release._endDelay,
        })
        -- A second release plays nothing more.
        local plays = face.releaseGroup._plays
        session:script(button, "OnLeave")
        assert.are.equal(plays, face.releaseGroup._plays)
    end)

    it("scales every variant, and releases on leave and hide", function()
        local session, VCL, env = boot()
        for _, variant in ipairs({ "outline", "ghost", "link", "neutral" }) do
            local button = placed(VCL, env, { variant = variant })
            session:script(button, "OnMouseDown", "LeftButton")
            assert.is_true(button.vcl.face.pressGroup:IsPlaying(), variant)
            session:script(button, "OnLeave")
            assert.is_false(button.vcl.face.pressGroup:IsPlaying(), variant)
            assert.is_true(button.vcl.face.releaseGroup:IsPlaying(), variant)
        end
        local button = placed(VCL, env)
        session:script(button, "OnMouseDown", "LeftButton")
        session:script(button, "OnHide")
        assert.is_false(button.vcl.face.pressGroup:IsPlaying())
        assert.is_false(button:HasState("pressed"))
    end)

    it("plays one ripple per left press on gradient variants, from the cursor", function()
        local session, VCL, env, ns = boot()
        local button = placed(VCL, env)
        local face = button.vcl.face
        session.world.cursor = { 110, 60 }
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.equal(1, face.ripples)
        local wave = face.waves[1]
        assert.are.equal(face.ripple, wave:GetParent())
        assert.are.equal(ns.Textures.Path("round-full"), wave._texture)
        assert.are.equal("ARTWORK", wave:GetDrawLayer())
        assert.are.same({ "CENTER", face.ripple, "BOTTOMLEFT", 10, 10 }, { wave:GetPoint(1) })
        assert.are.same({ 2.45 * 80, 2.45 * 80 }, { wave:GetWidth(), wave:GetHeight() })
        local tokens = ns.Widget.Resolve(button).tokens
        assert.are.same({ ns.Color.Resolve("$ripple", tokens) }, wave._vertex)
        local list = anims(face.rippleGroup)
        assert.are.same({ { 0.001, 0.001 }, { 1, 1 }, 0.62, "OUT" }, {
            list[1]._scaleFrom,
            list[1]._scaleTo,
            list[1]._duration,
            list[1]._smoothing,
        })
        assert.are.same({ 0.58, 0, 0.62, "OUT" }, { list[2]._from, list[2]._to, list[2]._duration, list[2]._smoothing })
        -- Clipped to the ripple frame's inner mask (the button's rounded inner rectangle).
        assert.are.same({ face.rippleBox.innerMask }, wave._masks)
        assert.are.equal(ns.Textures.Path("round-6"), face.rippleBox.innerMask._texture)
        -- The second press uses the other texture; the third the first again.
        session:script(button, "OnMouseUp")
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.equal(2, face.ripples)
        assert.is_not_nil(face.waves[2])
        session:script(button, "OnMouseUp")
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.equal(3, face.ripples)
        assert.are.equal(1, face.nextWave)
        assert.are.equal(2, #face.waves)
    end)

    it("centres the ripple when the cursor is secret or off the button", function()
        local session, VCL, env = boot()
        local button = placed(VCL, env)
        local face = button.vcl.face
        session.world.cursor = { Harness.secret(110), 60 }
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.same({ "CENTER", face.ripple, "BOTTOMLEFT", 40, 16 }, { face.waves[1]:GetPoint(1) })
        session:script(button, "OnMouseUp")
        session.world.cursor = { 500, 500 }
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.same({ "CENTER", face.ripple, "BOTTOMLEFT", 40, 16 }, { face.waves[2]:GetPoint(1) })
        assert.are.same({}, session:errors())
    end)

    it("plays no ripple on other variants, for other mouse buttons, or with forceStates", function()
        local session, VCL, env = boot()
        for _, variant in ipairs({ "outline", "outline-neutral", "ghost", "link" }) do
            local button = placed(VCL, env, { variant = variant })
            session:script(button, "OnMouseDown", "LeftButton")
            assert.is_nil(button.vcl.face.ripples, variant)
        end
        local right = placed(VCL, env)
        session:script(right, "OnMouseDown", "RightButton")
        assert.is_nil(right.vcl.face.ripples)
        assert.is_true(right.vcl.face.pressGroup:IsPlaying())
        local forced = placed(VCL, env, { forceStates = { pressed = true } })
        assert.is_nil(forced.vcl.face.ripples)
        assert.is_nil(forced.vcl.face.pressGroup)
    end)

    it("plays no ripple and no scale on a disabled button", function()
        local session, VCL, env, ns = boot()
        local button = placed(VCL, env, { disabled = true })
        session:script(button, "OnMouseDown", "LeftButton")
        assert.is_nil(button.vcl.face.ripples)
        assert.is_nil(button.vcl.face.pressGroup)
        -- Directly too: Press refuses a disabled button.
        ns.ButtonFace.Press(button, true, "LeftButton")
        assert.is_nil(button.vcl.face.ripples)
        assert.is_nil(button.vcl.face.pressGroup)
        -- Turning disabled while pressed releases the scale.
        local live = placed(VCL, env)
        session:script(live, "OnMouseDown", "LeftButton")
        live:SetDisabled(true)
        assert.is_false(live.vcl.face.pressGroup:IsPlaying())
    end)

    it("draws no ripple and no scale under reduced motion, and still dims", function()
        local session, VCL, env, ns = boot()
        VCL.Animate.SetReducedMotion(true)
        local button = placed(VCL, env)
        session:script(button, "OnMouseDown", "LeftButton")
        assert.is_nil(button.vcl.face.ripples)
        assert.is_nil(button.vcl.face.pressGroup)
        assert.are.equal(0.9, ns.Widget.Resolve(button).parts.root.brightness)
        session:script(button, "OnMouseUp")
        assert.is_nil(button.vcl.face.releaseGroup)
    end)

    it("dims the hover face with the pressed brightness", function()
        local session, VCL, env, ns = boot()
        local button = placed(VCL, env)
        local tokens = ns.Widget.Resolve(button).tokens
        local r, g, b = ns.Color.Resolve("$primary-face-shade", tokens)
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.same({ r * 0.9, g * 0.9, b * 0.9, 1 }, button.vcl.face.hoverBox.inner._color)
        session:script(button, "OnMouseUp")
        assert.are.same({ r, g, b, 1 }, button.vcl.face.hoverBox.inner._color)
    end)

    it("hides the ripples when the variant loses its ripple", function()
        local session, VCL, env = boot()
        local button = placed(VCL, env)
        session:script(button, "OnMouseDown", "LeftButton")
        session:script(button, "OnMouseUp")
        button:SetProps({ variant = "ghost" })
        assert.is_false(button.vcl.face.waves[1]:IsShown())
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.equal(1, button.vcl.face.ripples)
    end)
end)
