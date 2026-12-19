-- The Input component (since contract 0.7): defaults, typing and callbacks, setters without
-- callbacks, Enter, Escape and Tab, focused and invalid frames and rings (the web look, since
-- contract 0.8, ADR-0057), disabled, the placeholder, maxLetters, selectOnFocus, behaviour props
-- and size sm.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env
end

local function color(VCL, ref)
    local tokens = VCL.ResolveStyle("Base", "Input", {}).tokens
    local r, g, b, a = VCL.Color.Resolve(ref, tokens)
    return { r, g, b, a }
end

-- The root box as painted: the frame (the outer fill), the field (the inner fill) and the ring.
local function frameColor(input)
    return input.vcl.box.fill._color
end

local function fieldColor(input)
    return input.vcl.box.inner._color
end

local function ringShown(input)
    local ring = input.vcl.box.ringTexture
    return ring ~= nil and ring:IsShown()
end

local function recorder()
    local calls = {}
    return calls,
        function(widget, details)
            calls[#calls + 1] = { widget = widget, value = details.value }
        end
end

describe("Input", function()
    it("defaults to an empty 160 x 32 field with its text painted", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, {})
        assert.are.equal("EditBox", input:GetObjectType())
        assert.are.equal("", input:GetValue())
        assert.are.equal("", input:GetText())
        assert.are.same({ 160, 32 }, { input:GetWidth(), input:GetHeight() })
        assert.are.equal(12, input._font[2])
        assert.are.same(color(VCL, "$foreground"), input._textColor)
        assert.are.same(color(VCL, "$input"), frameColor(input))
        assert.are.same(color(VCL, "$field"), fieldColor(input))
        assert.is_true(input.vcl.box.inner:IsShown())
        assert.is_false(ringShown(input))
        assert.is_false(input.vcl.placeholder:IsShown())
        assert.is_false(input:HasFocus())
        assert.is_true(input:IsEnabled())
        assert.are.equal(1, input:GetAlpha())
        assert.are.same({}, session:errors())
    end)

    it("takes its first value only after it has a font", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { value = "Bags" })
        assert.are.equal("Bags", input:GetText())
        assert.are.equal("table", type(input._font))
        assert.are.same({}, session:errors())
    end)

    it("changes the text with SetValue and SetProps without a callback", function()
        local _, VCL, env = boot()
        local calls, onValueChange = recorder()
        local props = { onValueChange = onValueChange }
        local input = VCL.Input(env.UIParent, props)
        input:SetValue("forest")
        assert.are.equal("forest", input:GetText())
        assert.are.equal("forest", input:GetValue())
        assert.are.equal("forest", props.value)
        input:SetProps({ value = "azure" })
        assert.are.equal("azure", input:GetText())
        assert.are.equal(0, #calls)
    end)

    it("calls onValueChange for each change the player types", function()
        local session, VCL, env = boot()
        local calls, onValueChange = recorder()
        local props = { onValueChange = onValueChange }
        local input = VCL.Input(env.UIParent, props)
        session:type(input, "f")
        session:type(input, "fo")
        assert.are.equal(2, #calls)
        assert.are.same({ input, "fo" }, { calls[2].widget, calls[2].value })
        assert.are.equal("fo", props.value)
        assert.are.equal("fo", input:GetValue())
    end)

    it("calls onSubmit on Enter and clears the focus", function()
        local session, VCL, env = boot()
        local calls, onSubmit = recorder()
        local input = VCL.Input(env.UIParent, { onSubmit = onSubmit })
        input:SetFocus()
        assert.is_true(input:HasFocus())
        session:type(input, "zinc")
        session:script(input, "OnEnterPressed")
        assert.are.same({ input, "zinc" }, { calls[1].widget, calls[1].value })
        assert.is_false(input:HasFocus())
        assert.is_false(input:HasState("focused"))
    end)

    it("clears the focus on Escape and on Tab", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, {})
        input:SetFocus()
        session:script(input, "OnEscapePressed")
        assert.is_false(input:HasFocus())
        input:SetFocus()
        session:script(input, "OnTabPressed")
        assert.is_false(input:HasFocus())
    end)

    it("has a rounded lg field with a DEFAULT frame, and its text inset by the frame", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { placeholder = "Search" })
        local root = VCL.ResolveStyle("Base", "Input", {}).parts.root
        assert.are.same({ "DEFAULT", "$input" }, { root.frame.width, root.frame.color })
        assert.are.same({ "lg", true, "$field" }, { root.radius, root.mask, root.bg })
        assert.is_nil(root.border)
        local ns = session.ns.VaultComponentsLib
        local tokens = VCL.ResolveStyle("Base", "Input", {}).tokens
        local width = input.vcl.box.frameWidth
        assert.is_true(width > 0)
        assert.are.equal(ns.Paint.FrameWidth(input, tokens, "DEFAULT"), width)
        -- paddingX "3" plus the frame.
        local padding = ns.Style.Scale(tokens, "space", "3")
        assert.are.same({ "LEFT", input, "LEFT", padding + width, 0 }, input.vcl.placeholder._points[1])
        assert.are.same({ "RIGHT", input, "RIGHT", -(padding + width), 0 }, input.vcl.placeholder._points[2])
        -- At another UI scale the frame snaps to whole pixels and the text follows it.
        session.world.pixelsPerUnit = 0.64
        VCL.SetMode("light")
        session:flush()
        local snapped = input.vcl.box.frameWidth
        assert.are.equal(ns.Paint.FrameWidth(input, tokens, "DEFAULT"), snapped)
        assert.are.same({ "LEFT", input, "LEFT", padding + snapped, 0 }, input.vcl.placeholder._points[1])
        session.world.pixelsPerUnit = 1
        assert.are.same({}, session:errors())
    end)

    it("changes nothing on hover, and draws the focused frame and field ring", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, {})
        session:script(input, "OnEnter")
        assert.is_true(input:HasState("hover"))
        assert.are.same(color(VCL, "$input"), frameColor(input))
        assert.are.same(color(VCL, "$field"), fieldColor(input))
        session:script(input, "OnLeave")
        input:SetFocus()
        assert.is_true(input:HasState("focused"))
        assert.are.same(color(VCL, "$ring"), frameColor(input))
        assert.are.same(color(VCL, "$field"), fieldColor(input))
        assert.is_true(ringShown(input))
        local ring = input.vcl.box.ringTexture
        assert.are.equal("field-ring", ring.vclName)
        assert.are.same(color(VCL, "$field-ring"), ring._vertex)
        assert.are.same({ "OVERLAY" }, { (ring:GetDrawLayer()) })
        input:ClearFocus()
        assert.is_false(ringShown(input))
        assert.are.same(color(VCL, "$input"), frameColor(input))
        local focused = VCL.ResolveStyle("Base", "Input", {}, { focused = true }).parts.root
        assert.are.same({ "DEFAULT", "$ring" }, { focused.frame.width, focused.frame.color })
        assert.are.same(
            { "field-ring", "$field-ring", 0 },
            { focused.ring.texture, focused.ring.color, focused.ring.offset }
        )
        assert.are.same({}, session:errors())
    end)

    it("draws the invalid frame and the destructive ring, focused or not (the web's fieldBox.invalid)", function()
        local _, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { invalid = true })
        assert.is_true(input:HasState("invalid"))
        assert.are.same(color(VCL, "$destructive-field-border"), frameColor(input))
        assert.is_true(ringShown(input))
        assert.are.same(color(VCL, "$destructive-ring"), input.vcl.box.ringTexture._vertex)
        input:SetFocus()
        assert.are.same(color(VCL, "$destructive-field-border"), frameColor(input))
        assert.are.same(color(VCL, "$destructive-ring"), input.vcl.box.ringTexture._vertex)
        input:SetInvalid(false)
        assert.are.same(color(VCL, "$ring"), frameColor(input))
        assert.are.same(color(VCL, "$field-ring"), input.vcl.box.ringTexture._vertex)
        input:ClearFocus()
        assert.are.same(color(VCL, "$input"), frameColor(input))
    end)

    it("takes the border host prop and a parts border as its frame's width and color", function()
        local _, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { border = "thin" })
        local thin = input.vcl.box.frameWidth
        local plain = VCL.Input(env.UIParent, {})
        assert.is_true(thin < plain.vcl.box.frameWidth, "thin is narrower than DEFAULT")
        assert.are.same(color(VCL, "$input"), frameColor(input))
        local red = VCL.Input(env.UIParent, { parts = { root = { border = { color = "$destructive" } } } })
        assert.are.same(color(VCL, "$destructive"), frameColor(red))
        assert.are.equal(plain.vcl.box.frameWidth, red.vcl.box.frameWidth)
    end)

    it("fills the disabled field with field-disabled", function()
        local _, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { disabled = true })
        assert.are.same(color(VCL, "$field-disabled"), fieldColor(input))
        input:SetDisabled(false)
        assert.are.same(color(VCL, "$field"), fieldColor(input))
    end)

    it("clears the focus and takes no text while disabled, and its alpha is back to 1 after", function()
        local session, VCL, env = boot()
        local calls, onValueChange = recorder()
        local input = VCL.Input(env.UIParent, { onValueChange = onValueChange })
        input:SetFocus()
        input:SetDisabled(true)
        assert.is_true(input:IsDisabled())
        assert.is_false(input:HasFocus())
        assert.is_false(input:IsEnabled())
        assert.is_true(input:HasState("disabled"))
        assert.are.equal(0.5, input:GetAlpha())
        session:type(input, "x")
        session:script(input, "OnEnter")
        assert.is_false(input:HasState("hover"))
        assert.are.equal(0, #calls)
        input:SetDisabled(false)
        assert.is_true(input:IsEnabled())
        assert.are.equal(1, input:GetAlpha())
        session:type(input, "x")
        assert.are.equal(1, #calls)
    end)

    it("shows the placeholder only while the field is empty", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { placeholder = "Search" })
        local placeholder = input.vcl.placeholder
        assert.is_true(placeholder:IsShown())
        assert.are.equal("Search", placeholder:GetText())
        assert.are.same(color(VCL, "$muted-foreground"), placeholder._textColor)
        session:type(input, "a")
        assert.is_false(placeholder:IsShown())
        session:type(input, "")
        assert.is_true(placeholder:IsShown())
        input:SetValue("b")
        assert.is_false(placeholder:IsShown())
        assert.is_false(VCL.Input(env.UIParent, { placeholder = "Search", value = "x" }).vcl.placeholder:IsShown())
    end)

    it("clears hover when hidden", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, {})
        session:script(input, "OnEnter")
        assert.is_true(input:HasState("hover"))
        input:Hide()
        input:Show()
        assert.is_false(input:HasState("hover"))
        assert.are.same({}, session:errors())
    end)

    it("left-aligns the placeholder, where typed text starts", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { placeholder = "Search", width = 160 })
        assert.are.equal("LEFT", input.vcl.placeholder._justifyH)
        assert.are.same({}, session:errors())
    end)

    it("sets maxLetters, 64 by default", function()
        local _, VCL, env = boot()
        -- The stub does not record SetMaxLetters: record it on the one EditBox this test creates.
        local got
        local realCreateFrame = env.CreateFrame
        env.CreateFrame = function(kind, ...)
            local frame = realCreateFrame(kind, ...)
            if kind == "EditBox" then
                frame.SetMaxLetters = function(_, n)
                    got = n
                end
            end
            return frame
        end
        local input = VCL.Input(env.UIParent, {})
        env.CreateFrame = realCreateFrame
        assert.are.equal(64, got)
        input:SetProps({ maxLetters = 12 })
        assert.are.equal(12, got)
        assert.are.equal(12, input:GetProp("maxLetters"))
    end)

    it("keeps its value equal to the text the field holds when the field cuts it", function()
        local _, VCL, env = boot()
        local submitted
        local input = VCL.Input(env.UIParent, {
            onSubmit = function(_, details)
                submitted = details.value
            end,
        })
        -- The stub does not cut text at maxLetters: cut at 4 on this one test frame, as the client would.
        local realSetText = input.SetText
        input.SetText = function(self, text)
            realSetText(self, string.sub(text, 1, 4))
        end
        input:SetValue("hearthstone")
        assert.are.equal("hear", input:GetValue())
        input:SetProps({ value = "teleport" })
        assert.are.equal("tele", input:GetValue())
        input:GetScript("OnEnterPressed")(input)
        assert.are.equal("tele", submitted)
    end)

    it("selects all text on focus unless selectOnFocus is false, and clears it on focus lost", function()
        local _, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { value = "abc" })
        input:SetFocus()
        assert.is_true(input._highlighted)
        assert.are.same({}, input._highlight)
        input:ClearFocus()
        assert.are.same({ 0, 0 }, input._highlight)
        local plain = VCL.Input(env.UIParent, { value = "abc", selectOnFocus = false })
        plain:SetFocus()
        assert.is_nil(plain._highlighted)
    end)

    it("runs commands, and stays disabled until an unregistered one is registered", function()
        local session, VCL, env = boot()
        local got
        VCL.RegisterCommand("test.search", {
            run = function(args, _, details)
                got = { args.where, details.value }
            end,
        })
        local input = VCL.Input(env.UIParent, { onSubmit = { command = "test.search", args = { where = "bags" } } })
        session:type(input, "hearth")
        session:script(input, "OnEnterPressed")
        assert.are.same({ "bags", "hearth" }, got)

        local late = VCL.Input(env.UIParent, { onValueChange = { command = "late.search" } })
        assert.is_true(late:IsDisabled())
        assert.is_false(late:IsEnabled())
        VCL.RegisterCommand("late.search", { run = function() end })
        assert.is_false(late:IsDisabled())
        assert.is_true(late:IsEnabled())

        local wrong = VCL.Input(env.UIParent, { onSubmit = "print(1)" })
        assert.is_true(wrong:IsDisabled())
        assert.matches("VCL.Input: onSubmit", session:errors()[1])
        wrong:SetOnSubmit(function() end)
        assert.is_false(wrong:IsDisabled())
    end)

    it("is 26 high with small text at size sm", function()
        local _, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { size = "sm", placeholder = "x", width = 90 })
        assert.are.same({ 90, 26 }, { input:GetWidth(), input:GetHeight() })
        assert.are.equal(10, input._font[2])
        assert.are.equal(10, select(2, input.vcl.placeholder:GetFont()))
    end)

    it("shows forced states and repaints after the mode changes", function()
        local session, VCL, env = boot()
        local input = VCL.Input(env.UIParent, { forceStates = { focused = true } })
        assert.is_false(input:HasState("focused"))
        assert.is_true(ringShown(input))
        VCL.SetMode("light")
        session:flush()
        assert.are.same(color(VCL, "$field"), fieldColor(input))
        assert.are.same(color(VCL, "$ring"), frameColor(input))
        assert.are.same(color(VCL, "$field-ring"), input.vcl.box.ringTexture._vertex)
        assert.are.same({}, session:errors())
    end)
end)
