-- The Switch component (since contract 0.7): defaults, clicks and callbacks, setters without
-- callbacks, disabled, behaviour props, size, label and forceStates. Since contract 0.8 (ADR-0057,
-- docs/plan/web-look.md section 5.4): the framed well track off and on, the spun-aluminium thumb
-- (brushed rings, sheen and a narrow bevel) and its layers in both modes, the thumb's size and
-- points, the focus ring, and the slide on a player's toggle (never on SetChecked, SetProps,
-- forceStates or under reduced motion).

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

    it("draws the thumb as spun aluminium with a narrow bevel, in both modes, checked or not", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, {})
        local box = switch.vcl.thumbBox
        -- The documented order: brushed rings, the sheen's two wedges, then the bevel's lit rim
        -- (top left) and shaded rim (bottom right). Every layer blends (no ADD, so the lit rim
        -- never washes out to white) and sits inside the frame.
        local expected = {
            { "thumb%-brushed", "$switch-thumb" },
            { "thumb%-sheen", "$switch-thumb-sheen" },
            { "thumb%-bevel%-light", "$switch-thumb-bevel-light" },
            { "thumb%-bevel%-shade", "$switch-thumb-bevel-shade" },
        }
        local function check(label)
            assert.are.same(fill(VCL, "$switch-thumb-border"), frameColor(box), label)
            assert.are.same(fill(VCL, "$switch-thumb-dark"), innerColor(box), label)
            for i, case in ipairs(expected) do
                local layer = box.layers[i]
                assert.matches(case[1], layer._texture, label)
                assert.are.same(fill(VCL, case[2]), { layer:GetVertexColor() }, label .. " " .. case[1])
                assert.are.equal("BLEND", layer:GetBlendMode(), label .. " " .. case[1])
                assert.is_true(layer:IsShown(), label .. " " .. case[1])
                local _, _, _, x, y = layer:GetPoint(1)
                assert.are.same({ 2, -2 }, { x, y }, case[1] .. " sits inside the frame")
            end
            local extra = box.layers[#expected + 1]
            assert.is_true(extra == nil or not extra:IsShown(), label .. ": no fifth layer")
            assert.is_not_nil(box.shadow)
        end
        check("dark")
        switch:SetChecked(true)
        check("dark checked")
        local darkRim = { box.layers[3]:GetVertexColor() }
        VCL.SetMode("light")
        session:flush()
        check("light checked")
        switch:SetChecked(false)
        check("light")
        -- The bevel's lit rim is never pure white.
        for _, rim in ipairs({ darkRim, { box.layers[3]:GetVertexColor() } }) do
            assert.is_true(rim[1] + rim[2] + rim[3] < 3, "the lit rim is not pure white")
        end
        local thumb = VCL.ResolveStyle("Base", "Switch", {}, { checked = true }).parts.thumb
        assert.are.same({ offsetY = 1, blur = 2, color = "black/32" }, thumb.shadow)
        assert.are.same({}, session:errors())
    end)

    it("ships the thumb's textures with the kinds the recipe relies on", function()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        local ns = session.ns.VaultComponentsLib
        assert.are.equal("fill", ns.Textures.Info("thumb-brushed").kind)
        assert.are.equal("fill", ns.Textures.Info("thumb-sheen").kind)
        assert.are.equal("highlight", ns.Textures.Info("thumb-bevel-light").kind)
        assert.are.equal("shade", ns.Textures.Info("thumb-bevel-shade").kind)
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

-- The icon switch and the tone (since contract 0.8): the vanishs-vault icon switch, for the light
-- and dark mode toggle. onIcon and offIcon put the current state's icon on a dome thumb and the
-- other one in the well; tone = "secondary" takes the well from the secondary slot's family;
-- size "lg" is a 21-unit well (1.75 rem).
describe("Switch with icons and a tone (since contract 0.8)", function()
    local function iconSwitch(VCL, env, extra)
        local props = { size = "lg", tone = "secondary", onIcon = "moon", offIcon = "sun" }
        for k, v in pairs(extra or {}) do
            props[k] = v
        end
        return VCL.Switch(env.UIParent, props)
    end

    it("draws no icons and keeps today's geometry without onIcon or offIcon", function()
        local session, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { size = "lg" })
        -- Size lg without icons: 21 high, floor(21 * 1.8) wide, an 18-unit thumb 1.5 in.
        assert.are.same({ 37, 21 }, { switch.vcl.track:GetWidth(), switch.vcl.track:GetHeight() })
        assert.are.same({ 18, 18 }, { switch.vcl.thumb:GetWidth(), switch.vcl.thumb:GetHeight() })
        assert.are.equal(1.5, thumbPoint(switch)[4])
        assert.is_true(switch.vcl.thumbIcon == nil or not switch.vcl.thumbIcon:IsShown())
        assert.is_true(switch.vcl.wellIcon == nil or not switch.vcl.wellIcon:IsShown())
        assert.are.same(fill(VCL, "$switch-thumb-dark"), innerColor(switch.vcl.thumbBox))
        assert.are.same({}, session:errors())
    end)

    it("is a well twice as wide as high, with a dome 2 taller flush with each end", function()
        local session, VCL, env = boot()
        local switch = iconSwitch(VCL, env)
        assert.are.same({ 42, 21 }, { switch.vcl.track:GetWidth(), switch.vcl.track:GetHeight() })
        assert.are.same({ 42, 21 }, { switch:GetWidth(), switch:GetHeight() })
        assert.are.same({ 23, 23 }, { switch.vcl.thumb:GetWidth(), switch.vcl.thumb:GetHeight() })
        assert.are.same({ "LEFT", switch.vcl.track, "LEFT", 0 }, thumbPoint(switch))
        switch:SetChecked(true)
        assert.are.equal(42 - 23, thumbPoint(switch)[4])
        -- At md the well is 20 high: 40 x 20, a 22-unit dome.
        local md = VCL.Switch(env.UIParent, { onIcon = "moon", offIcon = "sun" })
        assert.are.same({ 40, 20 }, { md.vcl.track:GetWidth(), md.vcl.track:GetHeight() })
        assert.are.same({ 22, 22 }, { md.vcl.thumb:GetWidth(), md.vcl.thumb:GetHeight() })
        assert.are.same({}, session:errors())
    end)

    it("shows the current state's icon on the thumb and the other one in the empty end of the well", function()
        local session, VCL, env = boot()
        local switch = iconSwitch(VCL, env)
        local thumbIcon, wellIcon = switch.vcl.thumbIcon, switch.vcl.wellIcon
        -- Off: the sun on the thumb (centred on it), the moon waiting at the well's right end.
        assert.are.equal(switch.vcl.thumb, thumbIcon:GetParent())
        assert.are.equal("sun", thumbIcon.vcl.name)
        assert.is_true(thumbIcon:IsShown())
        local point, relativeTo = thumbIcon:GetPoint()
        assert.are.same({ "CENTER", switch.vcl.thumb }, { point, relativeTo })
        assert.are.equal("moon", wellIcon.vcl.name)
        assert.is_true(wellIcon:IsShown())
        local wp, wrel, wrp, wx = wellIcon:GetPoint()
        -- 21 * 3 / 14 = 4.5 in from the end (the web's 0.2143 of the height).
        assert.are.same({ "RIGHT", switch.vcl.track, "RIGHT", -4.5 }, { wp, wrel, wrp, wx })
        -- Icons read at 12 units on a 21-unit well.
        assert.are.equal(12, thumbIcon:GetWidth())
        assert.are.equal(12, wellIcon:GetWidth())
        -- The thumb draws over the well's icon while it slides past it.
        assert.is_true(switch.vcl.thumb:GetFrameLevel() > wellIcon:GetFrameLevel())
        assert.is_true(thumbIcon:GetFrameLevel() > switch.vcl.thumb:GetFrameLevel())
        -- On: the moon on the thumb, the sun at the well's left end.
        switch:SetChecked(true)
        assert.are.equal("moon", thumbIcon.vcl.name)
        assert.are.equal("sun", wellIcon.vcl.name)
        wp, wrel, wrp, wx = wellIcon:GetPoint()
        assert.are.same({ "LEFT", switch.vcl.track, "LEFT", 4.5 }, { wp, wrel, wrp, wx })
        assert.are.same({}, session:errors())
    end)

    it("carries the thumb's icon with the slide, or jumps under reduced motion", function()
        local session, VCL, env = boot()
        local got
        local switch = iconSwitch(VCL, env, {
            onCheckedChange = function(_, details)
                got = details.checked
            end,
        })
        switch:Click()
        assert.is_true(got)
        local group = switch.vcl.slideGroup
        assert.is_true(group:IsPlaying())
        assert.are.same({ 19, 0 }, group:GetAnimations()._offset)
        -- The icon is a child of the sliding thumb, and already the new state's.
        assert.are.equal(switch.vcl.thumb, switch.vcl.thumbIcon:GetParent())
        assert.are.equal("moon", switch.vcl.thumbIcon.vcl.name)
        group:Finish()
        assert.are.equal(19, thumbPoint(switch)[4])
        VCL.Animate.SetReducedMotion(true)
        switch:Click()
        assert.is_false(got)
        assert.are.equal(0, thumbPoint(switch)[4])
        assert.are.equal("sun", switch.vcl.thumbIcon.vcl.name)
        VCL.Animate.SetReducedMotion(false)
        assert.are.same({}, session:errors())
    end)

    it("takes the well from the secondary family with tone = secondary, off and on", function()
        local session, VCL, env = boot()
        local switch = iconSwitch(VCL, env)
        local box = switch.vcl.trackBox
        assert.are.same(fill(VCL, "$switch-well-secondary-border"), frameColor(box))
        assert.are.same(fill(VCL, "$switch-well-secondary"), innerColor(box))
        assert.are.same(fill(VCL, "$switch-well-icon-secondary"), switch.vcl.wellIcon.vcl.lines[1]._color)
        switch:SetChecked(true)
        assert.are.same(fill(VCL, "$switch-well-secondary-on-border"), frameColor(box))
        assert.are.same(fill(VCL, "$switch-well-secondary-on"), innerColor(box))
        assert.are.same(fill(VCL, "$switch-well-icon-secondary-on"), switch.vcl.wellIcon.vcl.lines[1]._color)
        -- The shade stays inside the frame.
        assert.matches("well%-shade", box.layers[1]._texture)
        -- A tone without icons changes only the well: the aluminium thumb stays.
        local plain = VCL.Switch(env.UIParent, { tone = "secondary" })
        assert.are.same(fill(VCL, "$switch-well-secondary"), innerColor(plain.vcl.trackBox))
        assert.are.same(fill(VCL, "$switch-thumb-dark"), innerColor(plain.vcl.thumbBox))
        assert.are.same({}, session:errors())
    end)

    it("keeps the primary well and its own well-icon color without a tone", function()
        local _, VCL, env = boot()
        local switch = VCL.Switch(env.UIParent, { onIcon = "moon", offIcon = "sun" })
        assert.are.same(fill(VCL, "$switch-well"), innerColor(switch.vcl.trackBox))
        assert.are.same(fill(VCL, "$switch-well-icon"), switch.vcl.wellIcon.vcl.lines[1]._color)
        switch:SetChecked(true)
        assert.are.same(fill(VCL, "$switch-well-icon-on"), switch.vcl.wellIcon.vcl.lines[1]._color)
        switch:SetProps({ tone = "secondary" })
        assert.are.same(fill(VCL, "$switch-well-secondary-on"), innerColor(switch.vcl.trackBox))
        assert.are.same(fill(VCL, "$switch-well-icon-secondary-on"), switch.vcl.wellIcon.vcl.lines[1]._color)
    end)

    it("draws the dome thumb in neutral with a lighter rim and a dark icon, in both modes", function()
        local session, VCL, env = boot()
        local switch = iconSwitch(VCL, env)
        local box = switch.vcl.thumbBox
        local function check(label)
            assert.are.same(fill(VCL, "$switch-icon-thumb-border"), frameColor(box), label)
            assert.are.same(fill(VCL, "$switch-icon-thumb"), innerColor(box), label)
            assert.are.same(fill(VCL, "$switch-thumb-icon"), switch.vcl.thumbIcon.vcl.lines[1]._color, label)
            -- No aluminium layer on the dome.
            for _, layer in ipairs(box.layers) do
                if layer:IsShown() then
                    assert.is_nil(string.find(layer._texture, "thumb-", 1, true), label)
                end
            end
            assert.is_not_nil(box.shadow, label)
        end
        check("dark")
        VCL.SetMode("light")
        session:flush()
        check("light")
        switch:SetChecked(true)
        check("light checked")
        assert.are.same({}, session:errors())
    end)

    it("changes, drops and reports icons through SetProps", function()
        local session, VCL, env = boot()
        local switch = iconSwitch(VCL, env)
        switch:SetProps({ offIcon = "check", onIcon = "x" })
        assert.are.equal("check", switch.vcl.thumbIcon.vcl.name)
        assert.are.equal("x", switch.vcl.wellIcon.vcl.name)
        switch:SetProps({ offIcon = false, onIcon = false })
        assert.is_false(switch.vcl.thumbIcon:IsShown())
        assert.is_false(switch.vcl.wellIcon:IsShown())
        -- Back to the plain geometry: floor(21 * 1.8) wide, an 18-unit aluminium thumb.
        assert.are.same({ 37, 21 }, { switch.vcl.track:GetWidth(), switch.vcl.track:GetHeight() })
        assert.are.same(fill(VCL, "$switch-thumb-dark"), innerColor(switch.vcl.thumbBox))
        assert.are.same({}, session:errors())
        switch:SetProps({ offIcon = "star", onIcon = "moon" })
        assert.matches('VCL.Switch: unknown icon "star"', session:errors()[1])
        assert.is_false(switch.vcl.thumbIcon:IsShown())
        assert.are.equal("moon", switch.vcl.wellIcon.vcl.name)
    end)

    it("sizes its icons 9 at sm and 11 at md", function()
        local _, VCL, env = boot()
        for size, want in pairs({ sm = 9, md = 11 }) do
            local switch = VCL.Switch(env.UIParent, { size = size, onIcon = "moon", offIcon = "sun" })
            assert.are.equal(want, switch.vcl.thumbIcon:GetWidth(), size)
            assert.are.equal(want, switch.vcl.wellIcon:GetWidth(), size)
        end
    end)
end)
