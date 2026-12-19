-- The Slider component (since contract 0.7): defaults, clamping and snapping, player changes and
-- callbacks, float noise, disabled, behaviour props, fills for each state and the thumb anchoring.
-- Since contract 0.8 (ADR-0057, the web look): a 15-unit thumb, the `track` role, no thumbCenter
-- in Base (a style that sets one still gets it), and the focus-ring on the focused thumb.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env
end

local function fill(VCL, ref)
    local tokens = VCL.ResolveStyle("Base", "Slider", {}).tokens
    local r, g, b, a = VCL.Color.Resolve(ref, tokens)
    return { r, g, b, a }
end

local function recorder()
    local calls = {}
    return calls,
        function(widget, details)
            calls[#calls + 1] = { widget = widget, value = details.value }
        end
end

describe("Slider", function()
    it("defaults to 0 to 100, value 0, 160 x 20, on a horizontal native slider", function()
        local session, VCL, env = boot()
        local slider = VCL.Slider(env.UIParent, {})
        local native = slider.vcl.native
        assert.are.equal(0, slider:GetValue())
        assert.are.same({ 160, 20 }, { slider:GetWidth(), slider:GetHeight() })
        assert.are.equal("Slider", native:GetObjectType())
        assert.are.equal("HORIZONTAL", native:GetOrientation())
        assert.are.same({ 0, 100 }, { native:GetMinMaxValues() })
        assert.are.equal(1, native:GetValueStep())
        assert.is_true(native._obeyStep)
        assert.are.equal(0, native:GetValue())
        assert.are.equal(4, slider.vcl.track:GetHeight())
        assert.are.same({ 15, 15 }, { slider.vcl.thumb:GetWidth(), slider.vcl.thumb:GetHeight() })
        assert.are.same(fill(VCL, "$track"), slider.vcl.trackBox.fill._color)
        assert.are.same(fill(VCL, "$primary"), slider.vcl.rangeBox.fill._color)
        assert.are.same(fill(VCL, "$primary"), slider.vcl.thumbBox.fill._color)
        assert.are.same({}, session:errors())
    end)

    it("has no thumbCenter in Base, and draws one a style sets", function()
        local session, VCL, env = boot()
        assert.is_nil(VCL.ResolveStyle("Base", "Slider", {}).parts.thumbCenter)
        local slider = VCL.Slider(env.UIParent, {})
        assert.is_false(slider.vcl.thumbCenter:IsShown())
        VCL.RegisterStyle("Dot", {
            components = {
                Slider = {
                    base = { thumbCenter = { bg = "$primary-foreground", radius = "full", mask = true, height = 6 } },
                },
            },
        })
        VCL.SetGlobalStyle("Dot")
        session:flush()
        assert.is_true(slider.vcl.thumbCenter:IsShown())
        assert.are.same({ 6, 6 }, { slider.vcl.thumbCenter:GetWidth(), slider.vcl.thumbCenter:GetHeight() })
        assert.are.same(fill(VCL, "$primary-foreground"), slider.vcl.thumbCenterBox.fill._color)
        VCL.SetGlobalStyle(nil)
        session:flush()
        assert.is_false(slider.vcl.thumbCenter:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("draws the focus-ring outline around the thumb while focused", function()
        local session, VCL, env = boot()
        local ring = VCL.ResolveStyle("Base", "Slider", {}, { focused = true }).parts.thumb.ring
        assert.are.same({ texture = "focus-ring", color = "$ring", offset = 2.25 }, ring)
        local slider = VCL.Slider(env.UIParent, { forceStates = { focused = true } })
        local texture = slider.vcl.thumbBox.ringTexture
        assert.is_not_nil(texture)
        assert.is_true(texture:IsShown())
        assert.matches("focus%-ring", texture._texture)
        slider:SetProps({ forceStates = {} })
        assert.is_false(texture:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("starts at value, clamped and snapped, and at min when value is not given", function()
        local _, VCL, env = boot()
        assert.are.equal(10, VCL.Slider(env.UIParent, { min = 10, max = 20 }):GetValue())
        assert.are.equal(20, VCL.Slider(env.UIParent, { min = 10, max = 20, value = 99 }):GetValue())
        assert.are.equal(15, VCL.Slider(env.UIParent, { min = 0, max = 20, step = 5, value = 13 }):GetValue())
    end)

    it("clamps and snaps SetValue without a callback", function()
        local _, VCL, env = boot()
        local calls, onValueChange = recorder()
        local props = { onValueChange = onValueChange }
        local slider = VCL.Slider(env.UIParent, props)
        slider:SetValue(42.6)
        assert.are.equal(43, slider:GetValue())
        assert.are.equal(43, props.value)
        assert.are.equal(43, slider.vcl.native:GetValue())
        slider:SetValue(500)
        assert.are.equal(100, slider:GetValue())
        slider:SetValue(-5)
        assert.are.equal(0, slider:GetValue())
        slider:SetProps({ value = 7 })
        assert.are.equal(7, slider:GetValue())
        assert.are.equal(0, #calls)
    end)

    it("calls back once with the snapped value when the player moves it", function()
        local session, VCL, env = boot()
        local calls, onValueChange = recorder()
        local props = { onValueChange = onValueChange }
        local slider = VCL.Slider(env.UIParent, props)
        session:drag(slider.vcl.native, 37.4)
        assert.are.equal(1, #calls)
        assert.are.equal(37, calls[1].value)
        assert.are.equal(slider, calls[1].widget)
        assert.are.equal(37, props.value)
        -- A value between steps (the client can report one) is snapped, then called back once.
        slider.vcl.native:SetValue(61.7, true)
        assert.are.equal(2, #calls)
        assert.are.equal(62, calls[2].value)
        assert.are.equal(62, slider.vcl.native:GetValue())
        -- The same snapped value again calls nothing.
        slider.vcl.native:SetValue(62.2, true)
        assert.are.equal(2, #calls)
    end)

    it("snaps steps of 0.05 without float noise", function()
        local session, VCL, env = boot()
        local calls, onValueChange = recorder()
        local slider = VCL.Slider(env.UIParent, { min = 0, max = 1, step = 0.05, onValueChange = onValueChange })
        session:drag(slider.vcl.native, 0.35)
        assert.are.equal(0.35, slider:GetValue())
        assert.are.equal(0.35, calls[1].value)
        assert.are.equal("0.35", tostring(calls[1].value))
        slider:SetValue(0.7000001)
        assert.are.equal(0.7, slider:GetValue())
        slider:SetValue(0.1 + 0.2)
        assert.are.equal(0.3, slider:GetValue())
    end)

    it("ignores input while disabled, and its alpha is back to 1 after", function()
        local session, VCL, env = boot()
        local calls, onValueChange = recorder()
        local slider = VCL.Slider(env.UIParent, { disabled = true, value = 20, onValueChange = onValueChange })
        assert.is_true(slider:IsDisabled())
        assert.is_false(slider.vcl.native:IsEnabled())
        assert.are.equal(0.5, slider:GetAlpha())
        session:drag(slider.vcl.native, 80)
        slider.vcl.native:SetValue(80, true)
        assert.are.equal(20, slider:GetValue())
        assert.are.equal(20, slider.vcl.native:GetValue())
        session:script(slider.vcl.native, "OnEnter")
        assert.is_false(slider:HasState("hover"))
        assert.are.equal(0, #calls)
        slider:SetDisabled(false)
        assert.are.equal(1, slider:GetAlpha())
        assert.is_true(slider.vcl.native:IsEnabled())
        session:drag(slider.vcl.native, 80)
        assert.are.equal(1, #calls)
    end)

    it("clamps the value again after SetMinMax, and snaps again after SetStep, without callbacks", function()
        local _, VCL, env = boot()
        local calls, onValueChange = recorder()
        local slider = VCL.Slider(env.UIParent, { value = 50, onValueChange = onValueChange })
        slider:SetMinMax(0, 8)
        assert.are.equal(8, slider:GetValue())
        assert.are.same({ 0, 8 }, { slider.vcl.native:GetMinMaxValues() })
        slider:SetMinMax(10, 20)
        assert.are.equal(10, slider:GetValue())
        slider:SetValue(17)
        slider:SetStep(5)
        assert.are.equal(15, slider:GetValue())
        assert.are.equal(5, slider.vcl.native:GetValueStep())
        assert.are.equal(0, #calls)
    end)

    it("reports a wrong range or step and uses the defaults", function()
        local session, VCL, env = boot()
        local slider = VCL.Slider(env.UIParent, { min = 5, max = 1, step = 0 })
        assert.are.same({ 0, 100 }, { slider.vcl.native:GetMinMaxValues() })
        assert.are.equal(1, slider.vcl.native:GetValueStep())
        assert.are.equal(2, #session:errors())
    end)

    it("paints the thumb for hover and pressed with opaque fills", function()
        local session, VCL, env = boot()
        local slider = VCL.Slider(env.UIParent, {})
        local native = slider.vcl.native
        session:script(native, "OnEnter")
        assert.is_true(slider:HasState("hover"))
        assert.are.same(fill(VCL, "$primary-hover"), slider.vcl.thumbBox.fill._color)
        session:script(native, "OnMouseDown")
        assert.is_true(slider:HasState("pressed"))
        assert.are.same(fill(VCL, "$primary-pressed"), slider.vcl.thumbBox.fill._color)
        session:script(native, "OnMouseUp")
        session:script(native, "OnLeave")
        assert.is_false(slider:HasState("hover"))
        assert.are.same(fill(VCL, "$primary"), slider.vcl.thumbBox.fill._color)
    end)

    it("clears hover and pressed when hidden mid-drag", function()
        local session, VCL, env = boot()
        local slider = VCL.Slider(env.UIParent, {})
        local native = slider.vcl.native
        session:script(native, "OnEnter")
        session:script(native, "OnMouseDown")
        slider:Hide()
        slider:Show()
        assert.is_false(slider:HasState("hover"))
        assert.is_false(slider:HasState("pressed"))
        assert.are.same(fill(VCL, "$primary"), slider.vcl.thumbBox.fill._color)
        assert.are.same({}, session:errors())
    end)

    it("anchors the thumb frame to the native thumb texture, which is invisible", function()
        local _, VCL, env = boot()
        local slider = VCL.Slider(env.UIParent, {})
        local state = slider.vcl
        local texture = state.native:GetThumbTexture()
        assert.are.equal(texture, state.thumbTexture)
        assert.matches("white", texture._texture)
        assert.are.equal(0, select(4, texture:GetVertexColor()))
        assert.are.same({ 15, 15 }, { texture:GetWidth(), texture:GetHeight() })
        local point, relativeTo, relativePoint = state.thumb:GetPoint()
        assert.are.same({ "CENTER", texture, "CENTER" }, { point, relativeTo, relativePoint })
        assert.are.equal(state.thumb, state.thumbCenter:GetParent())
        -- The range runs from the track's left edge to the thumb texture's centre.
        local left = { state.range:GetPoint(1) }
        local right = { state.range:GetPoint(2) }
        assert.are.same({ "LEFT", state.track, "LEFT" }, { left[1], left[2], left[3] })
        assert.are.same({ "RIGHT", texture, "CENTER" }, { right[1], right[2], right[3] })
    end)

    it("runs commands, and stays disabled until an unregistered one is registered", function()
        local session, VCL, env = boot()
        local got
        VCL.RegisterCommand("test.volume", {
            run = function(args, _, details)
                got = { args.channel, details.value }
            end,
        })
        local slider =
            VCL.Slider(env.UIParent, { onValueChange = { command = "test.volume", args = { channel = "music" } } })
        session:drag(slider.vcl.native, 30)
        assert.are.same({ "music", 30 }, got)

        local late = VCL.Slider(env.UIParent, { onValueChange = { command = "late.volume" } })
        assert.is_true(late:IsDisabled())
        session:drag(late.vcl.native, 30)
        assert.are.equal(0, late:GetValue())
        VCL.RegisterCommand("late.volume", { run = function() end })
        assert.is_false(late:IsDisabled())

        local wrong = VCL.Slider(env.UIParent, { onValueChange = 42 })
        assert.is_true(wrong:IsDisabled())
        assert.matches("VCL.Slider: onValueChange", session:errors()[1])
    end)

    it("shows forced states and repaints after a style change", function()
        local session, VCL, env = boot()
        local slider = VCL.Slider(env.UIParent, { forceStates = { pressed = true } })
        assert.is_false(slider:HasState("pressed"))
        assert.are.same(fill(VCL, "$primary-pressed"), slider.vcl.thumbBox.fill._color)
        VCL.RegisterStyle("Thick", { components = { Slider = { base = { track = { height = 8 } } } } })
        VCL.SetGlobalStyle("Thick")
        assert.are.equal(4, slider.vcl.track:GetHeight())
        session:flush()
        assert.are.equal(8, slider.vcl.track:GetHeight())
        assert.are.same({}, session:errors())
    end)
end)
