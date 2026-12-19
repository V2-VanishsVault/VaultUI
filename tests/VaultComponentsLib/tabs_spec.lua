-- The Tabs component and its TabsTrigger widgets (since contract 0.7): layout, values, states,
-- behaviour props and the Base recipes.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env
end

local ITEMS = {
    { value = "one", label = "One" },
    { value = "two", label = "Two" },
    { value = "three", label = "Three", disabled = true },
}

local function items()
    local out = {}
    for i, item in ipairs(ITEMS) do
        out[i] = { value = item.value, label = item.label, disabled = item.disabled }
    end
    return out
end

local function fillOf(ref, ns)
    local r, g, b, a = ns.Color.Resolve(ref, ns.Style.Tokens("Base"))
    return { r, g, b, a }
end

-- The frame's width in the stubs (one pixel per unit): DEFAULT, 1.5 units, snaps to 2.
local FRAME = 2

-- The color a framed box's inner fill shows.
local function innerOf(tabs)
    return tabs.vcl.box.inner._color
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t.vcl.item.value == value then
            return t
        end
    end
end

describe("Tabs", function()
    it("has its defaults: segmented, horizontal, md, the first enabled item selected", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tokens = ns.Style.Tokens("Base")
        local tabs = VCL.Tabs(env.UIParent, { items = items() })
        assert.are.equal("one", tabs:GetValue())
        assert.are.equal(3, #tabs.vcl.triggers)
        assert.are.equal("TabsTrigger", tabs.vcl.triggers[1].vcl.component)
        -- Since contract 0.8: a 26-unit trigger inside the frame, no inset and no gap.
        assert.are.equal(FRAME, tabs.vcl.box.frameWidth)
        assert.are.equal(26 + 2 * FRAME, tabs:GetHeight())
        assert.are.equal(26, tabs.vcl.triggers[1]:GetHeight())
        local inset, gap, pad = FRAME, 0, tokens.space["3"]
        -- Widths: each label (6 units per character in the stubs) plus padding, gap apart.
        local widths = { 18 + 2 * pad, 18 + 2 * pad, 30 + 2 * pad }
        assert.are.equal(widths[1], tabs.vcl.triggers[1]:GetWidth())
        assert.are.equal(widths[3], tabs.vcl.triggers[3]:GetWidth())
        assert.are.equal(widths[1] + widths[2] + widths[3] + 2 * gap + 2 * inset, tabs:GetWidth())
        local _, _, _, x2, y2 = tabs.vcl.triggers[2]:GetPoint(1)
        assert.are.same({ inset + widths[1] + gap, -inset }, { x2, y2 })
        assert.is_true(tabs.vcl.triggers[1]:HasState("selected"))
        assert.is_true(tabs.vcl.triggers[3]:HasState("disabled"))
        -- The list: a $border frame around a $background fill, rounded md.
        assert.are.same(fillOf("$border", ns), tabs.vcl.box.fill._color)
        assert.are.same(fillOf("$background", ns), innerOf(tabs))
        local list = VCL.ResolveStyle("Base", "Tabs", {}).parts.root
        assert.are.same(
            { "DEFAULT", "$border", "md", true, "0", "0" },
            { list.frame.width, list.frame.color, list.radius, list.mask, list.inset, list.gap }
        )
        assert.are.same({}, session:errors())
    end)

    it("selects on a click and calls back with value and previous", function()
        local _, VCL, env = boot()
        local got = {}
        local tabs = VCL.Tabs(env.UIParent, {
            items = items(),
            onValueChange = function(widget, details)
                got[#got + 1] = { widget, details.value, details.previous }
            end,
        })
        trigger(tabs, "two"):Click()
        assert.are.equal("two", tabs:GetValue())
        assert.are.equal("two", tabs:GetProp("value"))
        assert.are.same({ { tabs, "two", "one" } }, got)
        assert.is_true(trigger(tabs, "two"):HasState("selected"))
        assert.is_false(trigger(tabs, "one"):HasState("selected"))
    end)

    it("ignores clicks on the selected trigger and on a disabled item", function()
        local _, VCL, env = boot()
        local calls = 0
        local tabs = VCL.Tabs(env.UIParent, {
            items = items(),
            onValueChange = function()
                calls = calls + 1
            end,
        })
        trigger(tabs, "one"):Click()
        local three = trigger(tabs, "three")
        three:Click()
        -- Even if the client sent the click, the widget refuses it.
        three:GetScript("OnClick")(three, "LeftButton")
        assert.are.equal(0, calls)
        assert.are.equal("one", tabs:GetValue())
    end)

    it("does not call back from SetValue, and ignores an unknown value", function()
        local _, VCL, env = boot()
        local calls = 0
        local tabs = VCL.Tabs(env.UIParent, {
            items = items(),
            onValueChange = function()
                calls = calls + 1
            end,
        })
        tabs:SetValue("two")
        assert.are.equal("two", tabs:GetValue())
        assert.is_true(trigger(tabs, "two"):HasState("selected"))
        tabs:SetValue("nope")
        assert.are.equal("two", tabs:GetValue())
        tabs:SetProps({ value = "one" })
        assert.are.equal("one", tabs:GetValue())
        assert.are.equal(0, calls)
    end)

    it("keeps the value on SetItems when it is still there, else takes the first enabled item", function()
        local _, VCL, env = boot()
        local calls = 0
        local tabs = VCL.Tabs(env.UIParent, {
            items = items(),
            value = "two",
            onValueChange = function()
                calls = calls + 1
            end,
        })
        local first = tabs.vcl.triggers[1]
        tabs:SetItems({ { value = "zero" }, { value = "two", label = "Two" } })
        assert.are.equal("two", tabs:GetValue())
        assert.are.equal(2, #tabs.vcl.triggers)
        -- Triggers come from the pool.
        assert.are.equal(first, tabs.vcl.triggers[1])
        assert.are.equal("zero", tabs.vcl.triggers[1].vcl.label:GetText())
        assert.is_false(tabs.vcl.pool[3]:IsShown())
        tabs:SetItems({ { value = "x", disabled = true }, { value = "y" } })
        assert.are.equal("y", tabs:GetValue())
        assert.are.equal(0, calls)
    end)

    it("clears hover and pressed on a trigger when hidden", function()
        local session, VCL, env = boot()
        local tabs = VCL.Tabs(env.UIParent, { items = items() })
        local two = trigger(tabs, "two")
        session:script(two, "OnEnter")
        session:script(two, "OnMouseDown")
        tabs:Hide()
        tabs:Show()
        assert.is_false(two:HasState("hover"))
        assert.is_false(two:HasState("pressed"))
        assert.are.same({}, session:errors())
    end)

    it("does not carry hover onto a pooled trigger reused by SetItems", function()
        local session, VCL, env = boot()
        local tabs = VCL.Tabs(env.UIParent, { items = { { value = "a" }, { value = "b" } } })
        local b = trigger(tabs, "b")
        session:script(b, "OnEnter")
        tabs:SetItems({ { value = "a" } })
        tabs:SetItems({ { value = "a" }, { value = "c" } })
        local c = trigger(tabs, "c")
        assert.are.equal(b, c)
        assert.is_false(c:HasState("hover"))
        assert.are.same({}, session:errors())
    end)

    it("stacks a vertical list with its headings", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tokens = ns.Style.Tokens("Base")
        local tabs = VCL.Tabs(env.UIParent, {
            orientation = "vertical",
            variant = "nav",
            items = {
                { heading = "Settings" },
                { value = "a", label = "Appearance" },
                { value = "b", label = "Motion" },
                { heading = "Developer" },
                { value = "c", label = "Testing" },
            },
        })
        assert.are.equal(160, tabs:GetWidth())
        assert.are.equal(2, #tabs.vcl.headings)
        local gap, pad = tokens.space["1"], tokens.space["4"]
        local h = tokens.size.md
        -- nav: no inset.
        local heading = tabs.vcl.headings[1]
        assert.are.equal("Settings", heading:GetText())
        assert.are.equal(24, heading:GetHeight())
        local _, _, _, hx, hy = heading:GetPoint(1)
        assert.are.same({ pad, 0 }, { hx, hy })
        local a = trigger(tabs, "a")
        assert.are.equal(160, a:GetWidth())
        assert.are.equal(h, a:GetHeight())
        local _, _, _, ax, ay = a:GetPoint(1)
        assert.are.same({ 0, -(24 + gap) }, { ax, ay })
        local _, _, _, _, dy = tabs.vcl.headings[2]:GetPoint(1)
        assert.are.equal(-(24 + gap + 2 * (h + gap)), dy)
        local _, _, _, _, cy = trigger(tabs, "c"):GetPoint(1)
        assert.are.equal(-(2 * (24 + gap) + 2 * (h + gap)), cy)
        assert.are.equal(2 * 24 + 3 * h + 4 * gap, tabs:GetHeight())
        -- The heading part's look.
        assert.are.equal(tokens.fontSize.sm, select(2, heading:GetFont()))
        assert.are.equal("LEFT", heading._justifyH)
        -- A horizontal list leaves headings out.
        local row = VCL.Tabs(env.UIParent, { items = { { heading = "x" }, { value = "a" } } })
        assert.are.equal(0, #row.vcl.headings)
        assert.are.equal(1, #row.vcl.triggers)
        assert.are.same({}, session:errors())
    end)

    it(
        "fills the selected segmented trigger with primary-muted, keeps foreground text, and washes hover and pressed",
        function()
            local session, VCL, env = boot()
            local ns = session.ns.VaultComponentsLib
            local tabs = VCL.Tabs(env.UIParent, { items = items() })
            local one, two = trigger(tabs, "one"), trigger(tabs, "two")
            -- The web's toggle group: --color-accent-muted (the primary at 18%) and text-primary text.
            assert.are.same(fillOf("$primary-muted", ns), one.vcl.box.fill._color)
            assert.are.same(fillOf("$foreground", ns), { one.vcl.label:GetTextColor() })
            assert.are.same(fillOf("$foreground", ns), { two.vcl.label:GetTextColor() })
            session:script(two, "OnEnter")
            assert.are.same(fillOf("$hover-wash", ns), two.vcl.box.fill._color)
            assert.are.same(fillOf("$foreground", ns), { two.vcl.label:GetTextColor() })
            session:script(two, "OnMouseDown")
            assert.are.same(fillOf("$press-wash", ns), two.vcl.box.fill._color)
            session:script(two, "OnLeave")
            session:script(one, "OnEnter")
            assert.are.same(fillOf("$primary-muted-hover", ns), one.vcl.box.fill._color)
            session:script(one, "OnMouseDown")
            assert.are.same(fillOf("$primary-muted-pressed", ns), one.vcl.box.fill._color)
            session:script(one, "OnLeave")
            local function root(states)
                return VCL.ResolveStyle("Base", "TabsTrigger", {}, states).parts.root
            end
            assert.are.same({ "transparent", "$foreground", "sm", true }, {
                root({}).bg,
                root({}).fg,
                root({}).radius,
                root({}).mask,
            })
            assert.are.same({ "$primary-muted", "$foreground" }, {
                root({ selected = true }).bg,
                root({ selected = true }).fg,
            })
            assert.are.same({ "$primary-muted-pressed", "$foreground" }, {
                root({ selected = true, hover = true, pressed = true }).bg,
                root({ selected = true, hover = true, pressed = true }).fg,
            })
            -- A segmented trigger has no indicator.
            assert.is_nil(VCL.ResolveStyle("Base", "TabsTrigger", {}, { selected = true }).parts.indicator)
            assert.is_true(one.vcl.indicator == nil or not one.vcl.indicator:IsShown())
            assert.are.same({}, session:errors())
        end
    )

    it("marks the selected nav trigger with bold text and an indicator, and no $accent", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tabs = VCL.Tabs(env.UIParent, { items = items(), variant = "nav", orientation = "vertical" })
        local one, two = trigger(tabs, "one"), trigger(tabs, "two")
        -- Nav keeps muted text at rest.
        assert.are.same(fillOf("$muted-foreground", ns), { two.vcl.label:GetTextColor() })
        -- Transparent: no tint behind the selected nav trigger.
        assert.are.same({ 0, 0, 0, 0 }, one.vcl.box.fill._color)
        assert.are.same(fillOf("$foreground", ns), { one.vcl.label:GetTextColor() })
        -- The indicator: a $primary bar on the left edge, as wide as a frame, 6 units in.
        local bar = one.vcl.indicator
        assert.is_true(bar:IsShown())
        assert.are.same(fillOf("$primary", ns), bar._color)
        assert.are.equal(FRAME, bar:GetWidth())
        local p1, _, rel1, x1, y1 = bar:GetPoint(1)
        local p2, _, rel2, x2, y2 = bar:GetPoint(2)
        assert.are.same({ "TOPLEFT", "TOPLEFT", 0, -6 }, { p1, rel1, x1, y1 })
        assert.are.same({ "BOTTOMLEFT", "BOTTOMLEFT", 0, 6 }, { p2, rel2, x2, y2 })
        assert.is_true(two.vcl.indicator == nil or not two.vcl.indicator:IsShown())
        -- Hover and pressed wash; the indicator moves with a click.
        session:script(two, "OnEnter")
        assert.are.same(fillOf("$hover-wash", ns), two.vcl.box.fill._color)
        session:script(two, "OnMouseDown")
        assert.are.same(fillOf("$press-wash", ns), two.vcl.box.fill._color)
        two:Click()
        session:script(two, "OnMouseUp")
        session:script(two, "OnLeave")
        assert.is_true(two.vcl.indicator:IsShown())
        assert.is_false(bar:IsShown())
        local function resolved(states)
            return VCL.ResolveStyle("Base", "TabsTrigger", { variant = "nav" }, states).parts
        end
        local selected = resolved({ selected = true })
        assert.are.same({ "transparent", "$foreground", "sansBold" }, {
            selected.root.bg,
            selected.root.fg,
            selected.label.font,
        })
        assert.are.same({ color = "$primary", thickness = "DEFAULT" }, selected.indicator)
        assert.are.equal("$hover-wash", resolved({ selected = true, hover = true }).root.bg)
        assert.are.equal("$press-wash", resolved({ selected = true, hover = true, pressed = true }).root.bg)
        assert.are.equal("$press-wash", resolved({ hover = true, pressed = true }).root.bg)
        assert.is_nil(resolved({}).label.font)
        -- No state of a nav trigger uses the purple $accent.
        for _, states in ipairs({
            {},
            { hover = true },
            { pressed = true },
            { selected = true },
            { selected = true, hover = true },
            { selected = true, pressed = true },
        }) do
            local root = resolved(states).root
            assert.is_nil(string.find(tostring(root.bg) .. tostring(root.fg), "accent", 1, true))
        end
        local list = VCL.ResolveStyle("Base", "Tabs", { variant = "nav" }).parts.root
        assert.are.same({ "transparent", false, "0" }, { list.bg, list.frame, list.inset })
        assert.are.equal(0, tabs.vcl.box.frameWidth)
        assert.are.same({}, session:errors())
    end)

    it("puts a horizontal nav trigger's indicator on its bottom edge, in by its padding", function()
        local session, VCL, env = boot()
        local tokens = session.ns.VaultComponentsLib.Style.Tokens("Base")
        local tabs = VCL.Tabs(env.UIParent, { items = items(), variant = "nav" })
        local bar = trigger(tabs, "one").vcl.indicator
        local pad = tokens.space["4"]
        assert.are.equal(FRAME, bar:GetHeight())
        local p1, _, rel1, x1, y1 = bar:GetPoint(1)
        local p2, _, rel2, x2, y2 = bar:GetPoint(2)
        assert.are.same({ "BOTTOMLEFT", "BOTTOMLEFT", pad, 0 }, { p1, rel1, x1, y1 })
        assert.are.same({ "BOTTOMRIGHT", "BOTTOMRIGHT", -pad, 0 }, { p2, rel2, x2, y2 })
        -- A style without the part hides it.
        VCL.RegisterStyle("NoIndicator", {
            components = {
                TabsTrigger = {
                    compoundVariants = { { when = { variant = "nav", selected = true }, indicator = false } },
                },
            },
        })
        VCL.SetGlobalStyle("NoIndicator")
        session:flush()
        assert.is_false(bar:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("is a 22-unit trigger plus the frame at size sm", function()
        local _, VCL, env = boot()
        local tabs = VCL.Tabs(env.UIParent, { items = items(), size = "sm" })
        assert.are.equal(22 + 2 * FRAME, tabs:GetHeight())
        tabs:SetProps({ size = "md" })
        assert.are.equal(26 + 2 * FRAME, tabs:GetHeight())
    end)

    it("keeps its triggers inside the frame at any pixel scale", function()
        local _, VCL, env = boot()
        env.PixelUtil.ConvertPixelsToUIForRegion = function(n)
            return n * 0.5
        end
        local tabs = VCL.Tabs(env.UIParent, { items = items() })
        -- DEFAULT: 3 pixels of half a unit.
        assert.are.equal(1.5, tabs.vcl.box.frameWidth)
        local _, _, _, x, y = tabs.vcl.triggers[1]:GetPoint(1)
        assert.are.same({ 1.5, -1.5 }, { x, y })
        assert.are.equal(26 + 3, tabs:GetHeight())
    end)

    it("shares a width evenly, or uses itemWidth", function()
        local session, VCL, env = boot()
        local tokens = session.ns.VaultComponentsLib.Style.Tokens("Base")
        local inset, gap = FRAME, 0
        assert.are.equal(0, tokens.space["0"])
        local tabs = VCL.Tabs(env.UIParent, { items = items(), width = 300 })
        assert.are.equal(300, tabs:GetWidth())
        assert.are.equal((300 - 2 * inset - 2 * gap) / 3, tabs.vcl.triggers[1]:GetWidth())
        local fixed = VCL.Tabs(env.UIParent, { items = items(), itemWidth = 50 })
        assert.are.equal(50, fixed.vcl.triggers[3]:GetWidth())
        assert.are.equal(150 + 2 * gap + 2 * inset, fixed:GetWidth())
    end)

    it("disables every trigger, dims once, and undims when it ends", function()
        local _, VCL, env = boot()
        local calls = 0
        local tabs = VCL.Tabs(env.UIParent, {
            items = items(),
            disabled = true,
            onValueChange = function()
                calls = calls + 1
            end,
        })
        assert.is_true(tabs:IsDisabled())
        assert.is_true(tabs:HasState("disabled"))
        assert.are.equal(0.5, tabs:GetAlpha())
        local two = trigger(tabs, "two")
        assert.is_false(two:IsEnabled())
        assert.are.equal(1, two:GetAlpha())
        two:GetScript("OnClick")(two, "LeftButton")
        assert.are.equal(0, calls)
        tabs:SetDisabled(false)
        assert.are.equal(1, tabs:GetAlpha())
        assert.is_true(two:IsEnabled())
        two:Click()
        assert.are.equal(1, calls)
        -- A disabled item dims its own trigger.
        assert.are.equal(0.5, trigger(tabs, "three"):GetAlpha())
    end)

    it("runs a registered command with its args", function()
        local _, VCL, env = boot()
        local got
        VCL.RegisterCommand("test.tab", {
            run = function(args, _, details)
                got = { args.page, details.value, details.previous }
            end,
        })
        local tabs =
            VCL.Tabs(env.UIParent, { items = items(), onValueChange = { command = "test.tab", args = { page = "p" } } })
        trigger(tabs, "two"):Click()
        assert.are.same({ "p", "two", "one" }, got)
    end)

    it("stays disabled until an unknown command is registered", function()
        local session, VCL, env = boot()
        local tabs = VCL.Tabs(env.UIParent, { items = items(), onValueChange = { command = "late.tab" } })
        assert.is_true(tabs:IsDisabled())
        trigger(tabs, "two"):GetScript("OnClick")(trigger(tabs, "two"), "LeftButton")
        assert.are.equal("one", tabs:GetValue())
        session:flush()
        assert.matches("late.tab", session:errors()[1])
        local ran = false
        VCL.RegisterCommand("late.tab", {
            run = function()
                ran = true
            end,
        })
        assert.is_false(tabs:IsDisabled())
        trigger(tabs, "two"):Click()
        assert.is_true(ran)
    end)

    it("reports a wrong onValueChange and stays disabled", function()
        local session, VCL, env = boot()
        local tabs = VCL.Tabs(env.UIParent, { items = items(), onValueChange = "print(1)" })
        assert.is_true(tabs:IsDisabled())
        assert.matches("cannot be a string", session:errors()[1])
        tabs:SetOnValueChange(function() end)
        assert.is_false(tabs:IsDisabled())
    end)

    it("restyles its list and triggers after a mode change", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tabs = VCL.Tabs(env.UIParent, { items = items() })
        local dark = fillOf("$background", ns)
        VCL.SetMode("light")
        session:flush()
        local light = fillOf("$background", ns)
        assert.are_not.same(dark, light)
        assert.are.same(light, innerOf(tabs))
        assert.are.same(fillOf("$primary-muted", ns), trigger(tabs, "one").vcl.box.fill._color)
        assert.are.same(fillOf("$border", ns), tabs.vcl.box.fill._color)
        VCL.RegisterStyle("TallTabs", {
            components = { TabsTrigger = { base = { root = { height = "lg" } } } },
        })
        VCL.SetGlobalStyle("TallTabs")
        session:flush()
        assert.are.equal(38 + 2 * FRAME, tabs:GetHeight())
    end)

    it("shows forced states without changing what it does", function()
        local session, VCL, env = boot()
        local calls = 0
        local tabs = VCL.Tabs(env.UIParent, {
            items = items(),
            forceStates = { disabled = true },
            onValueChange = function()
                calls = calls + 1
            end,
        })
        assert.are.equal(0.5, tabs:GetAlpha())
        assert.is_false(tabs:HasState("disabled"))
        trigger(tabs, "two"):Click()
        assert.are.equal(1, calls)
        assert.are.same({}, session:errors())
    end)

    it("shows a secret label without measuring it", function()
        local session, VCL, env = boot()
        local tabs = VCL.Tabs(env.UIParent, { items = { { value = "a", label = Harness.secret("Arthas") } } })
        assert.are.same({}, session:errors())
        local pad = session.ns.VaultComponentsLib.Style.Tokens("Base").space["3"]
        assert.are.equal(2 * pad, tabs.vcl.triggers[1]:GetWidth())
        -- A secret value cannot be compared, so it is refused like a missing one.
        local refused = VCL.Tabs(env.UIParent, { items = { { value = Harness.secret("x") }, { value = "ok" } } })
        assert.are.equal(1, #refused.vcl.triggers)
        assert.matches("item 1 needs a string value", session:errors()[1])
    end)

    it("reports bad items and keeps the good ones", function()
        local session, VCL, env = boot()
        local tabs = VCL.Tabs(env.UIParent, { items = { "x", { label = "no value" }, { value = "ok" } } })
        assert.are.equal(1, #tabs.vcl.triggers)
        assert.are.equal("ok", tabs:GetValue())
        assert.are.equal(2, #session:errors())
    end)
end)
