-- The Switch component (since contract 0.7): defaults, clicks and callbacks, setters without
-- callbacks, disabled, behaviour props, size, label and forceStates. Since contract 0.8 (ADR-0057,
-- docs/plan/web-look.md section 5.4): the framed well track off and on, the silver dome thumb and
-- its layers, the thumb's size and points, the focus ring, and the slide on a player's toggle
-- (never on SetChecked, SetProps, forceStates or under reduced motion).

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env
end

-- The color a token reference resolves to in the Base style, as SetColorTexture records it.
local function fill(VCL, ref)
    local tokens = VCL.ResolveStyle("Base", "Switch", {}).tokens
    local r, g, b, a = VCL.Color.Resolve(ref, tokens)
    return { r, g, b, a }
end

-- A framed box: the outer fill shows the frame's color, the inner texture the part's bg.
local function frameColor(box)
    return box.fill._color
end

local function innerColor(box)
    return box.inner._color
end

-- The thumb's anchor: point, relative frame, relative point, x.
local function thumbPoint(switch)
    local point, relativeTo, relativePoint, x = switch.vcl.thumb:GetPoint()
    return { point, relativeTo, relativePoint, x }
end

describe("Switch", function()
    it("starts off, 36 x 20, with a 17-unit thumb 1.5 in from the left", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        assert.is_false(switch:GetChecked())
        assert.is_false(switch:HasState("checked"))
        assert.are.same({ 36, 20 }, { switch.vcl.track:GetWidth(), switch.vcl.track:GetHeight() })
        assert.are.same({ 36, 20 }, { switch:GetWidth(), switch:GetHeight() })
        assert.are.same({ 17, 17 }, { switch.vcl.thumb:GetWidth(), switch.vcl.thumb:GetHeight() })
        assert.are.same({ "LEFT", switch.vcl.track, "LEFT", 1.5 }, thumbPoint(switch))
        assert.are.equal(1, switch:GetAlpha())
        assert.is_false(switch.vcl.label:IsShown())
        assert.is_nil(switch.vcl.slideGroup)
        assert.are.same({}, session:errors())
    end)

    it("turns on with a click, calls back with true, then false, and slides the thumb each time", function()
        local session, VCL, env = boot()
        local got = {}
        local props = {
            onCheckedChange = function(widget, details)
                got[#got + 1] = { widget, details.checked }
            end,
        }
        local switch = VCL.Switch(env.UIParent, props)
        local track = switch.vcl.track
        switch:Click()
        assert.is_true(switch:GetChecked())
        assert.is_true(props.checked)
        assert.is_true(switch:HasState("checked"))
        assert.are.same({ { switch, true } }, got)
        -- The thumb stays anchored at its start while the Translation plays.
        local group = switch.vcl.slideGroup
        assert.is_true(group:IsPlaying())
        local anim = group:GetAnimations()
        assert.are.equal("Translation", anim._kind)
        assert.are.same({ 16, 0 }, anim._offset)
        assert.are.equal(0.12, anim._duration)
        assert.are.equal("IN_OUT", anim._smoothing)
        assert.are.same({ "LEFT", track, "LEFT", 1.5 }, thumbPoint(switch))
        group:Finish()
        assert.are.same({ "LEFT", track, "LEFT", 17.5 }, thumbPoint(switch))

        switch:Click()
        assert.is_false(switch:GetChecked())
        assert.are.same({ switch, false }, got[2])
        assert.is_true(group:IsPlaying())
        assert.are.same({ -16, 0 }, group:GetAnimations()._offset)
        assert.are.equal(17.5, thumbPoint(switch)[4])
        group:Finish()
        assert.are.equal(1.5, thumbPoint(switch)[4])
        assert.are.same({}, session:errors())
    end)

    it("moves the thumb at once from SetChecked, Toggle and SetProps, and never calls back", function()
        local _, VCL, env = boot()
        local calls = 0
        local switch = VCL.Switch(env.UIParent, {
            onCheckedChange = function()
                calls = calls + 1
            end,
        })
        switch:SetChecked(true)
        assert.is_true(switch:GetChecked())
        assert.is_true(switch:HasState("checked"))
        assert.are.equal(17.5, thumbPoint(switch)[4])
        assert.is_nil(switch.vcl.slideGroup)
        switch:Toggle()
        assert.is_false(switch:GetChecked())
        assert.are.equal(1.5, thumbPoint(switch)[4])
        switch:SetProps({ checked = true })
        assert.is_true(switch:HasState("checked"))
        assert.are.equal(17.5, thumbPoint(switch)[4])
        assert.is_nil(switch.vcl.slideGroup)
        assert.are.equal(0, calls)
    end)

    it("jumps instead of sliding under reduced motion", function()
        local session, VCL, env = boot()
        VCL.Animate.SetReducedMotion(true)
        local switch = VCL.Switch(env.UIParent, {})
        switch:Click()
        assert.is_true(switch:GetChecked())
        assert.are.equal(17.5, thumbPoint(switch)[4])
        assert.is_nil(switch.vcl.slideTo)
        VCL.Animate.SetReducedMotion(false)
        assert.are.same({}, session:errors())
    end)

    it("keeps a slide going through hover and pressed repaints", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        switch:Click()
        local group = switch.vcl.slideGroup
        session:script(switch, "OnEnter")
        session:script(switch, "OnMouseDown")
        session:script(switch, "OnMouseUp")
        assert.is_true(group:IsPlaying())
        assert.are.equal(1.5, thumbPoint(switch)[4])
        group:Finish()
        assert.are.equal(17.5, thumbPoint(switch)[4])
    end)

    it("drops a slide when toggled back mid-slide, and when SetChecked or a hide comes first", function()
        local _, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        switch:Click()
        local group = switch.vcl.slideGroup
        -- Clicked back: the thumb never left its start, so it stays there.
        switch:Click()
        assert.is_false(switch:GetChecked())
        assert.is_false(group:IsPlaying())
        assert.are.equal(1.5, thumbPoint(switch)[4])
        group:Finish()
        assert.are.equal(1.5, thumbPoint(switch)[4])

        switch:Click()
        switch:SetChecked(false)
        assert.is_false(group:IsPlaying())
        assert.are.equal(1.5, thumbPoint(switch)[4])

        switch:Click()
        switch:Hide()
        assert.is_false(group:IsPlaying())
        assert.are.equal(17.5, thumbPoint(switch)[4])
        switch:Show()
        assert.are.equal(17.5, thumbPoint(switch)[4])
    end)

    it("ignores clicks while disabled, and its alpha is back to 1 after", function()
        local _, VCL, env = boot()
        local calls = 0
        local switch = VCL.Switch(env.UIParent, {
            disabled = true,
            onCheckedChange = function()
                calls = calls + 1
            end,
        })
        assert.is_true(switch:IsDisabled())
        assert.is_true(switch:HasState("disabled"))
        assert.are.equal(0.5, switch:GetAlpha())
        switch:Click()
        assert.is_false(switch:GetChecked())
        assert.are.equal(0, calls)
        switch:SetDisabled(false)
        assert.are.equal(1, switch:GetAlpha())
        switch:Click()
        assert.is_true(switch:GetChecked())
        assert.are.equal(1, calls)
    end)

    it("clears hover and pressed when hidden mid-press, so a reopen is not stuck pressed", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        session:script(switch, "OnEnter")
        session:script(switch, "OnMouseDown")
        switch:Hide()
        switch:Show()
        assert.is_false(switch:HasState("hover"))
        assert.is_false(switch:HasState("pressed"))
        assert.are.same({}, session:errors())
    end)

    it("does not take hover or pressed while disabled", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { disabled = true })
        session:script(switch, "OnEnter")
        session:script(switch, "OnMouseDown")
        assert.is_false(switch:HasState("hover"))
        assert.is_false(switch:HasState("pressed"))
    end)

    it("runs a registered command with its args and the details", function()
        local _, VCL, env = boot()
        local got
        VCL.RegisterCommand("test.toggle", {
            run = function(args, widget, details)
                got = { args.which, widget, details.checked }
            end,
        })
        local switch =
            VCL.Switch(env.UIParent, { onCheckedChange = { command = "test.toggle", args = { which = "a" } } })
        switch:Click()
        assert.are.same({ "a", switch, true }, got)
    end)

    it("stays disabled until an unregistered command is registered", function()
        local _, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { onCheckedChange = { command = "late.toggle" } })
        assert.is_true(switch:IsDisabled())
        switch:Click()
        assert.is_false(switch:GetChecked())
        local ran = false
        VCL.RegisterCommand("late.toggle", {
            run = function()
                ran = true
            end,
        })
        assert.is_false(switch:IsDisabled())
        assert.are.equal(1, switch:GetAlpha())
        switch:Click()
        assert.is_true(ran)
    end)

    it("reports a wrong onCheckedChange and stays disabled", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { onCheckedChange = "ToggleMinimap()" })
        assert.is_true(switch:IsDisabled())
        assert.matches("VCL.Switch: onCheckedChange", session:errors()[1])
        switch:SetOnCheckedChange(function() end)
        assert.is_false(switch:IsDisabled())
    end)

    it("paints the track as a framed well, brighter when checked, with no hover or pressed change", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        local box = switch.vcl.trackBox
        assert.are.same(fill(VCL, "$switch-well-border"), frameColor(box))
        assert.are.same(fill(VCL, "$switch-well"), innerColor(box))
        -- The stubs' pixel is one unit, so 1.5 units snap to 2.
        assert.are.equal(2, box.frameWidth)
        session:script(switch, "OnEnter")
        session:script(switch, "OnMouseDown")
        assert.are.same(fill(VCL, "$switch-well"), innerColor(box))
        assert.are.same(fill(VCL, "$switch-well-border"), frameColor(box))
        session:script(switch, "OnMouseUp")
        session:script(switch, "OnLeave")
        switch:SetChecked(true)
        assert.are.same(fill(VCL, "$switch-well-on-border"), frameColor(box))
        assert.are.same(fill(VCL, "$switch-well-on"), innerColor(box))
        assert.are.equal(2, box.frameWidth)
        session:script(switch, "OnEnter")
        session:script(switch, "OnMouseDown")
        assert.are.same(fill(VCL, "$switch-well-on"), innerColor(box))
        for _, ref in ipairs({ "$switch-well", "$switch-well-on", "$switch-well-border", "$switch-well-on-border" }) do
            assert.are.equal(1, fill(VCL, ref)[4], ref .. " must be opaque")
        end
        assert.are.same({}, session:errors())
    end)

    it("shades the well inside its frame", function()
        local _, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        local box = switch.vcl.trackBox
        local shade = box.layers[1]
        assert.matches("well%-shade", shade._texture)
        assert.is_true(shade:IsShown())
        -- A shade texture is tinted black with BLEND, so it darkens.
        assert.are.same({ 0, 0, 0, 1 }, { shade:GetVertexColor() })
        assert.are.equal("BLEND", shade:GetBlendMode())
        local point, _, _, x, y = shade:GetPoint(1)
        assert.are.same({ "TOPLEFT", 2, -2 }, { point, x, y })
    end)

    it("draws the thumb as a silver dome that keeps its colors when checked", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        local box = switch.vcl.thumbBox
        local function check()
            assert.are.same(fill(VCL, "$switch-thumb-border"), frameColor(box))
            assert.are.same(fill(VCL, "$switch-thumb-dark"), innerColor(box))
            local expected = {
                { "thumb%-body%-outer", "$switch-thumb" },
                { "thumb%-body%-inner", "$switch-thumb-light" },
                { "thumb%-dome", "white" },
            }
            for i, case in ipairs(expected) do
                local layer = box.layers[i]
                assert.matches(case[1], layer._texture)
                assert.are.same(fill(VCL, case[2]), { layer:GetVertexColor() })
                assert.are.equal("BLEND", layer:GetBlendMode())
                local _, _, _, x, y = layer:GetPoint(1)
                assert.are.same({ 2, -2 }, { x, y }, case[1] .. " sits inside the frame")
            end
            assert.is_not_nil(box.shadow)
        end
        check()
        switch:SetChecked(true)
        check()
        local thumb = VCL.ResolveStyle("Base", "Switch", {}, { checked = true }).parts.thumb
        assert.are.same({ offsetY = 1, blur = 2, color = "black/32" }, thumb.shadow)
        assert.are.same({}, session:errors())
    end)

    it("masks the pill track and round thumb, inside and out", function()
        local _, VCL, env = boot()
        for _, size in ipairs({ "md", "sm" }) do
            local switch = VCL.Switch(env.UIParent, { size = size })
            for _, box in ipairs({ switch.vcl.trackBox, switch.vcl.thumbBox }) do
                assert.is_true(box.fill:GetNumMaskTextures() > 0, size)
                assert.is_true(box.inner:GetNumMaskTextures() > 0, size)
                assert.is_not_nil(box.innerPill, size)
            end
        end
    end)

    it("draws the focus-ring outline around the track while focused", function()
        local session, VCL, env = boot()
        local ring = VCL.ResolveStyle("Base", "Switch", {}, { focused = true }).parts.track.ring
        assert.are.same({ texture = "focus-ring", color = "$ring", offset = 2.25 }, ring)
        local switch = VCL.Switch(env.UIParent, { forceStates = { focused = true } })
        local texture = switch.vcl.trackBox.ringTexture
        assert.is_true(texture:IsShown())
        assert.matches("focus%-ring", texture._texture)
        switch:SetProps({ forceStates = {} })
        assert.is_false(texture:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("is 28 x 16 with a 14-unit thumb at 1 and 13, and small text, at size sm", function()
        local _, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { size = "sm", label = "Map" })
        assert.are.same({ 28, 16 }, { switch.vcl.track:GetWidth(), switch.vcl.track:GetHeight() })
        assert.are.same({ 14, 14 }, { switch.vcl.thumb:GetWidth(), switch.vcl.thumb:GetHeight() })
        assert.are.equal(1, thumbPoint(switch)[4])
        switch:SetChecked(true)
        assert.are.equal(13, thumbPoint(switch)[4])
        assert.are.equal(10, select(2, switch.vcl.label:GetFont()))
    end)

    it("makes the label part of the click area", function()
        local _, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { label = "Show minimap" })
        assert.is_true(switch.vcl.label:IsShown())
        assert.are.equal("Show minimap", switch.vcl.label:GetText())
        assert.are.equal(12, select(2, switch.vcl.label:GetFont()))
        -- The root is the click area: the track, 8 units, then the label.
        assert.are.same({ 36 + 8 + 12 * 6, 20 }, { switch:GetWidth(), switch:GetHeight() })
        switch:SetLabel("Map")
        assert.are.equal(36 + 8 + 3 * 6, switch:GetWidth())
        switch:Click()
        assert.is_true(switch:GetChecked())
    end)

    it("shows forced checked without changing its value or sliding", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { forceStates = { checked = true } })
        assert.is_false(switch:GetChecked())
        assert.is_false(switch:HasState("checked"))
        assert.are.same(fill(VCL, "$switch-well-on"), innerColor(switch.vcl.trackBox))
        assert.are.equal(17.5, thumbPoint(switch)[4])
        switch:SetProps({ forceStates = {} })
        assert.are.same(fill(VCL, "$switch-well"), innerColor(switch.vcl.trackBox))
        assert.are.equal(1.5, thumbPoint(switch)[4])
        assert.is_nil(switch.vcl.slideGroup)
        assert.are.same({}, session:errors())
    end)

    it("repaints after the mode or the global style changes", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        local dark = innerColor(switch.vcl.trackBox)
        VCL.SetMode("light")
        session:flush()
        assert.are.same(fill(VCL, "$switch-well"), innerColor(switch.vcl.trackBox))
        assert.are_not.same(dark, innerColor(switch.vcl.trackBox))
        VCL.RegisterStyle("Wide", { components = { Switch = { base = { track = { height = 30 } } } } })
        VCL.SetGlobalStyle("Wide")
        session:flush()
        assert.are.same({ 54, 30 }, { switch.vcl.track:GetWidth(), switch.vcl.track:GetHeight() })
        -- floor(30 * 0.87 + 0.5) = 26, 2 from the left.
        assert.are.same({ 26, 26 }, { switch.vcl.thumb:GetWidth(), switch.vcl.thumb:GetHeight() })
        assert.are.equal(2, thumbPoint(switch)[4])
    end)
end)
