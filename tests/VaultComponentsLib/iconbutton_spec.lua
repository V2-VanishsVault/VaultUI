-- The IconButton component (since contract 0.7): Button's colors, the icon, sizes, the tooltip,
-- disabled, onClick and commands.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env, session.ns.VaultComponentsLib
end

local function color(ns, widget, ref)
    local r, g, b, a = ns.Color.Resolve(ref, ns.Widget.Resolve(widget).tokens)
    return { r, g, b, a }
end

local function shownLines(button)
    local out = {}
    for _, line in ipairs(button.vcl.icon.vcl.lines) do
        if line:IsShown() then
            out[#out + 1] = line
        end
    end
    return out
end

describe("IconButton", function()
    it("paints the defaults: default variant, 32 x 32, a 16-unit icon of two lines for x", function()
        local session, VCL, env = boot()
        local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close" })
        assert.are.equal("Button", button:GetObjectType())
        assert.are.same({ 32, 32 }, { button:GetWidth(), button:GetHeight() })
        local holder = button.vcl.icon
        assert.are.same({ 16, 16 }, { holder:GetWidth(), holder:GetHeight() })
        assert.is_true(holder:IsShown())
        assert.are.equal(2, #shownLines(button))
        assert.are.equal("x", button:GetIcon())
        assert.are.equal("Close", button:GetLabel())
        assert.is_true(button._motionWhileDisabled)
        local root = VCL.ResolveStyle("Base", "IconButton", {}).parts.root
        assert.is_nil(root.paddingX)
        assert.are.same({}, session:errors())
    end)

    it("matches Button's fill for every variant at rest, on hover and when pressed", function()
        local session, VCL, env, ns = boot()
        for _, variant in ipairs(ns.ButtonFace.VARIANTS) do
            local icon = VCL.IconButton(env.UIParent, { icon = "plus", label = "Add", variant = variant })
            local plain = VCL.Button(env.UIParent, { label = "Add", variant = variant })
            local function same(what)
                assert.are.same(plain.vcl.box.fill._color, icon.vcl.box.fill._color, variant .. what)
                local a, b = plain.vcl.box.inner, icon.vcl.box.inner
                assert.are.same(a and a._color, b and b._color, variant .. what .. " inner")
            end
            same("")
            session:script(icon, "OnEnter")
            session:script(plain, "OnEnter")
            same(" hover")
            session:script(icon, "OnMouseDown")
            session:script(plain, "OnMouseDown")
            same(" pressed")
            for _, state in ipairs({ "hover", "pressed", "focused", "disabled" }) do
                local where = variant .. " " .. state
                local a = VCL.ResolveStyle("Base", "IconButton", { variant = variant }, { [state] = true }).parts
                local b = VCL.ResolveStyle("Base", "Button", { variant = variant }, { [state] = true }).parts
                assert.are.same(
                    { b.root.bg, b.root.fg, b.root.opacity, b.root.frame, b.root.brightness, b.root.pressScale },
                    { a.root.bg, a.root.fg, a.root.opacity, a.root.frame, a.root.brightness, a.root.pressScale },
                    where
                )
                assert.are.same(b.hoverFace, a.hoverFace, where)
                assert.are.same(b.ripple, a.ripple, where)
                -- The label's pressed brightness is the icon's; there is no label or underline part.
                assert.are.equal(b.label.brightness, a.icon.brightness, where)
                assert.is_nil(a.label, where)
                assert.is_nil(a.underline, where)
            end
        end
    end)

    it("colors the icon with the root's fg, also on hover", function()
        local session, VCL, env, ns = boot()
        local button = VCL.IconButton(env.UIParent, { icon = "check", label = "Done", variant = "ghost" })
        local function lineColor()
            return shownLines(button)[1]._color
        end
        assert.are.same(color(ns, button, "$foreground"), lineColor())
        session:script(button, "OnEnter")
        assert.are.same(color(ns, button, "$primary-tint-foreground"), lineColor())
        local tinted =
            VCL.IconButton(env.UIParent, { icon = "check", label = "Done", parts = { icon = { color = "#ff0000" } } })
        assert.are.same({ 1, 0, 0, 1 }, shownLines(tinted)[1]._color)
    end)

    it("reports an unknown icon, hides it, and still works", function()
        local session, VCL, env = boot()
        local clicks = 0
        local button = VCL.IconButton(env.UIParent, {
            icon = "star",
            label = "Favourite",
            onClick = function()
                clicks = clicks + 1
            end,
        })
        assert.matches("unknown icon star", session:errors()[1])
        assert.is_false(button.vcl.icon:IsShown())
        button:Click()
        assert.are.equal(1, clicks)
    end)

    it("shows its label in GameTooltip on enter and hides it on leave", function()
        local session, VCL, env = boot()
        local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close" })
        local tooltip = env.GameTooltip
        session:script(button, "OnEnter")
        assert.are.equal(button, tooltip._owner)
        assert.are.same({ "Close" }, tooltip._lines)
        assert.is_true(tooltip:IsShown())
        session:script(button, "OnLeave")
        assert.is_false(tooltip:IsShown())
    end)

    it("updates an open tooltip with SetLabel, and hides it when the label goes away", function()
        local session, VCL, env = boot()
        local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close" })
        local tooltip = env.GameTooltip
        session:script(button, "OnEnter")
        button:SetLabel("Shut")
        assert.are.same({ "Shut" }, tooltip._lines)
        assert.is_true(tooltip:IsShown())
        button:SetProps({ label = false })
        assert.is_false(tooltip:IsShown())
    end)

    it("shows no tooltip with tooltip = false, and leaves another owner's tooltip alone", function()
        local session, VCL, env = boot()
        local tooltip = env.GameTooltip
        local quiet = VCL.IconButton(env.UIParent, { icon = "x", label = "Close", tooltip = false })
        tooltip:Hide()
        tooltip._owner = nil
        session:script(quiet, "OnEnter")
        assert.is_nil(tooltip._owner)
        assert.is_false(tooltip:IsShown())
        tooltip:Show()
        session:script(quiet, "OnLeave")
        assert.is_true(tooltip:IsShown())

        local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close" })
        session:script(button, "OnEnter")
        local other = env.CreateFrame("Frame", nil, env.UIParent)
        tooltip:SetOwner(other, "ANCHOR_TOP")
        tooltip:Show()
        session:script(button, "OnLeave")
        assert.is_true(tooltip:IsShown())
    end)

    it("does not click or hover while disabled, still shows the tooltip, and undims", function()
        local session, VCL, env, ns = boot()
        local clicks = 0
        local button = VCL.IconButton(env.UIParent, {
            icon = "minus",
            label = "Remove",
            disabled = true,
            onClick = function()
                clicks = clicks + 1
            end,
        })
        assert.is_true(button:IsDisabled())
        button:Click()
        assert.are.equal(0, clicks)
        session:script(button, "OnEnter")
        assert.is_false(button:HasState("hover"))
        assert.are.equal(button, env.GameTooltip._owner)
        assert.is_true(env.GameTooltip:IsShown())
        session:script(button, "OnMouseDown")
        assert.is_false(button:HasState("pressed"))
        assert.are.equal(ns.Style.Tokens("Base").opacity.disabled, button:GetAlpha())
        button:SetDisabled(false)
        assert.are.equal(1, button:GetAlpha())
        button:Click()
        assert.are.equal(1, clicks)
    end)

    it("runs onClick with the widget and the mouse button", function()
        local _, VCL, env = boot()
        local got
        local button = VCL.IconButton(env.UIParent, {
            icon = "x",
            label = "Close",
            onClick = function(widget, details)
                got = { widget, details.button }
            end,
        })
        button:Click("RightButton")
        assert.are.same({ button, "RightButton" }, got)
    end)

    it("runs a named command, waits for an unregistered one, and refuses a wrong value", function()
        local session, VCL, env = boot()
        local page
        VCL.RegisterCommand("test.icon", {
            run = function(args)
                page = args.page
            end,
        })
        local registered = VCL.IconButton(env.UIParent, {
            icon = "plus",
            label = "Open",
            onClick = { command = "test.icon", args = { page = "bags" } },
        })
        registered:Click()
        assert.are.equal("bags", page)

        local late =
            VCL.IconButton(env.UIParent, { icon = "plus", label = "Later", onClick = { command = "late.icon" } })
        assert.is_true(late:IsDisabled())
        assert.is_true(late:HasState("disabled"))
        local ran = false
        VCL.RegisterCommand("late.icon", {
            run = function()
                ran = true
            end,
        })
        assert.is_false(late:IsDisabled())
        late:Click()
        assert.is_true(ran)

        local wrong = VCL.IconButton(env.UIParent, { icon = "plus", label = "Bad", onClick = "ToggleAllBags()" })
        assert.is_true(wrong:IsDisabled())
        local errors = table.concat(session:errors(), "\n")
        assert.matches("VCL.IconButton: onClick", errors)
    end)

    it("changes icon with SetIcon, reusing the lines", function()
        local _, VCL, env = boot()
        local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close" })
        local first = button.vcl.icon.vcl.lines[1]
        button:SetIcon("minus")
        assert.are.equal("minus", button:GetIcon())
        assert.are.equal(1, #shownLines(button))
        assert.are.equal(first, button.vcl.icon.vcl.lines[1])
        button:SetIcon("chevron-down")
        assert.are.equal(2, #shownLines(button))
    end)

    it("sizes its square and icon from size", function()
        local _, VCL, env = boot()
        local expected = { xs = { 22, 12 }, sm = { 26, 14 }, md = { 32, 16 }, lg = { 38, 20 }, xl = { 44, 24 } }
        for size, want in pairs(expected) do
            local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close", size = size })
            assert.are.same({ want[1], want[1] }, { button:GetWidth(), button:GetHeight() }, size)
            assert.are.equal(want[2], button.vcl.icon:GetWidth(), size)
        end
    end)

    it("restyles after VCL.SetMode", function()
        local session, VCL, env, ns = boot()
        local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close" })
        -- The face's glow differs by mode (the face's steps do not).
        local glow = button.vcl.box.layers[3]
        local before = glow._vertex
        VCL.SetMode(VCL.GetMode() == "dark" and "light" or "dark")
        session:flush()
        assert.are_not.same(before, glow._vertex)
        assert.are.same(color(ns, button, "$primary-face-glow"), glow._vertex)
    end)

    it("shows forced states without changing what it does", function()
        local session, VCL, env, ns = boot()
        local clicks = 0
        local button = VCL.IconButton(env.UIParent, {
            icon = "x",
            label = "Close",
            forceStates = { disabled = true },
            onClick = function()
                clicks = clicks + 1
            end,
        })
        assert.are.equal(ns.Style.Tokens("Base").opacity.disabled, button:GetAlpha())
        assert.is_false(button:HasState("disabled"))
        button:Click()
        assert.are.equal(1, clicks)
        button:SetProps({ forceStates = { hover = true } })
        assert.are.equal(1, button.vcl.face.hover:GetAlpha())
        assert.are.same({}, session:errors())
    end)

    it("sits its icon on the content frame and dims it when a gradient variant is pressed", function()
        local session, VCL, env, ns = boot()
        local button = VCL.IconButton(env.UIParent, { icon = "check", label = "Done" })
        assert.are.equal(button.vcl.face.content, button.vcl.icon:GetParent())
        local fg = color(ns, button, "$primary-face-foreground")
        assert.are.same(fg, shownLines(button)[1]._color)
        session:script(button, "OnMouseDown", "LeftButton")
        assert.are.same({ fg[1] * 0.9, fg[2] * 0.9, fg[3] * 0.9, fg[4] }, shownLines(button)[1]._color)
        assert.are.equal(1, button.vcl.face.ripples)
        local scale = button.vcl.face.pressGroup:GetAnimations()
        assert.are.same({ 1, 0.98 }, { scale._scaleFrom[1], scale._scaleTo[1] })
        session:script(button, "OnMouseUp")
        assert.are.same(fg, shownLines(button)[1]._color)
    end)

    it("accepts every Button variant and reports an unknown one", function()
        local session, VCL, env, ns = boot()
        for _, variant in ipairs(ns.ButtonFace.VARIANTS) do
            VCL.IconButton(env.UIParent, { icon = "x", label = "Close", variant = variant })
        end
        assert.are.same({}, session:errors())
        VCL.IconButton(env.UIParent, { icon = "x", label = "Close", variant = "fancy" })
        assert.matches("unknown variant fancy", session:errors()[1])
    end)

    it("reports a missing label", function()
        local session, VCL, env = boot()
        VCL.IconButton(env.UIParent, { icon = "x" })
        assert.matches("label is required", session:errors()[1])
    end)
end)
