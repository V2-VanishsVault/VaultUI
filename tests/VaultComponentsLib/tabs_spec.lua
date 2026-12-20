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

    -- Sub-items and the mark (since contract 0.8): the sidebar's section links.
    local function sections()
        return {
            { heading = "Settings" },
            { value = "a", label = "Appearance" },
            { value = "a.colors", label = "Colors", indent = 1 },
            { value = "a.fonts", label = "Fonts", indent = 1 },
            { value = "b", label = "Motion" },
        }
    end

    it("indents a sub-item in a vertical list, with a smaller muted label and no indicator of its own", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tokens = ns.Style.Tokens("Base")
        local got = {}
        local tabs = VCL.Tabs(env.UIParent, {
            orientation = "vertical",
            variant = "nav",
            items = sections(),
            onValueChange = function(_, details)
                got[#got + 1] = { details.value, details.previous }
            end,
        })
        local gap, h, sub = tokens.space["1"], tokens.size.md, tokens.size.sm
        local step = tokens.space["4"]
        assert.are.equal(12, step)
        local a, colors, fonts = trigger(tabs, "a"), trigger(tabs, "a.colors"), trigger(tabs, "a.fonts")
        assert.are.equal(1, colors.vcl.props.indent)
        assert.are.equal(0, a.vcl.props.indent)
        -- In by one step, narrower by the same, and a sm-tall row.
        local _, _, _, ax = a:GetPoint(1)
        local _, _, _, cx, cy = colors:GetPoint(1)
        assert.are.equal(0, ax)
        assert.are.equal(step, cx)
        assert.are.equal(-(24 + gap + h + gap), cy)
        assert.are.equal(160 - step, colors:GetWidth())
        assert.are.equal(160, a:GetWidth())
        assert.are.equal(sub, colors:GetHeight())
        assert.are.equal(h, a:GetHeight())
        assert.are.equal(24 + 2 * h + 2 * sub + 4 * gap, tabs:GetHeight())
        -- A smaller, muted label; the top-level item keeps its own look.
        assert.are.equal(tokens.fontSize.sm, select(2, colors.vcl.label:GetFont()))
        assert.are.equal(tokens.fontSize.base, select(2, a.vcl.label:GetFont()))
        assert.are.same(fillOf("$muted-foreground", ns), { fonts.vcl.label:GetTextColor() })
        -- Washes on hover and press, as other items.
        session:script(fonts, "OnEnter")
        assert.are.same(fillOf("$hover-wash", ns), fonts.vcl.box.fill._color)
        session:script(fonts, "OnMouseDown")
        assert.are.same(fillOf("$press-wash", ns), fonts.vcl.box.fill._color)
        session:script(fonts, "OnMouseUp")
        session:script(fonts, "OnLeave")
        -- A click is a choice like any other, and the selected sub-item draws no indicator.
        fonts:Click()
        assert.are.same({ { "a.fonts", "a" } }, got)
        assert.are.equal("a.fonts", tabs:GetValue())
        assert.is_true(fonts:HasState("selected"))
        assert.is_true(fonts.vcl.indicator == nil or not fonts.vcl.indicator:IsShown())
        local function parts(props, states)
            props.variant = "nav"
            return VCL.ResolveStyle("Base", "TabsTrigger", props, states).parts
        end
        assert.falsy(parts({ indent = 1 }, { selected = true }).indicator)
        assert.are.same({ "sm", "$muted-foreground", "4" }, {
            parts({ indent = 1 }).label.fontSize,
            parts({ indent = 1 }).root.fg,
            parts({ indent = 1 }).root.indent,
        })
        -- Indent 0 is the unchanged item.
        assert.are.same(parts({}, { selected = true }), parts({ indent = 0 }, { selected = true }))
        assert.are.same(parts({}), parts({ indent = 0 }))
        assert.are.same({}, session:errors())
    end)

    it("leaves a horizontal list's items unindented and reports a bad indent", function()
        local session, VCL, env = boot()
        local row = VCL.Tabs(env.UIParent, {
            variant = "nav",
            items = { { value = "a" }, { value = "b", indent = 1 } },
        })
        assert.are.equal(0, trigger(row, "b").vcl.props.indent)
        assert.are.same({}, session:errors())
        local list = VCL.Tabs(env.UIParent, {
            orientation = "vertical",
            variant = "nav",
            items = { { value = "a", indent = "deep" }, { value = "b", indent = 3 } },
        })
        assert.are.equal(0, trigger(list, "a").vcl.props.indent)
        -- Deeper levels are one level in this version.
        assert.are.equal(1, trigger(list, "b").vcl.props.indent)
        assert.are.equal(1, #session:errors())
        assert.matches("item 1 indent must be a number", session:errors()[1])
    end)

    it("marks one item, apart from the selection, with a quieter look", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local calls = 0
        local tabs = VCL.Tabs(env.UIParent, {
            orientation = "vertical",
            variant = "nav",
            items = sections(),
            onValueChange = function()
                calls = calls + 1
            end,
        })
        assert.is_nil(tabs:GetMarked())
        local a, colors, fonts = trigger(tabs, "a"), trigger(tabs, "a.colors"), trigger(tabs, "a.fonts")
        tabs:SetMarked("a.colors")
        assert.are.equal("a.colors", tabs:GetMarked())
        assert.are.equal("a", tabs:GetValue())
        assert.are.equal(0, calls)
        -- Foreground text and a thin indicator in $primary at half alpha; the selection is unchanged.
        assert.is_true(colors.vcl.props.marked)
        assert.are.same(fillOf("$foreground", ns), { colors.vcl.label:GetTextColor() })
        assert.are.same(fillOf("$primary/50", ns), colors.vcl.indicator._color)
        assert.is_true(colors.vcl.indicator:IsShown())
        assert.are.equal(1, colors.vcl.indicator:GetWidth())
        assert.are.same(fillOf("$primary", ns), a.vcl.indicator._color)
        assert.are.equal(FRAME, a.vcl.indicator:GetWidth())
        assert.is_false(colors:HasState("selected"))
        -- Moving the mark clears the old one; an unknown value is ignored; nil clears.
        tabs:SetMarked("a.fonts")
        assert.is_false(colors.vcl.props.marked)
        assert.is_false(colors.vcl.indicator:IsShown())
        assert.are.same(fillOf("$muted-foreground", ns), { colors.vcl.label:GetTextColor() })
        assert.is_true(fonts.vcl.indicator:IsShown())
        tabs:SetMarked("nope")
        assert.are.equal("a.fonts", tabs:GetMarked())
        -- A secret value cannot be compared, so it is ignored too (ADR-0016).
        tabs:SetMarked(Harness.secret("a"))
        assert.are.equal("a.fonts", tabs:GetMarked())
        tabs:SetMarked(nil)
        assert.is_nil(tabs:GetMarked())
        assert.is_false(fonts.vcl.indicator:IsShown())
        -- The selected item marked keeps its full indicator; a selected sub-item marked shows the mark.
        tabs:SetMarked("a")
        assert.are.same(fillOf("$primary", ns), a.vcl.indicator._color)
        tabs:SetValue("a.fonts")
        tabs:SetMarked("a.fonts")
        assert.is_true(fonts.vcl.indicator:IsShown())
        assert.are.same(fillOf("$primary/50", ns), fonts.vcl.indicator._color)
        -- The mark is a prop too, and SetItems drops a mark whose item is gone.
        local marked =
            VCL.Tabs(env.UIParent, { orientation = "vertical", variant = "nav", items = sections(), marked = "b" })
        assert.are.equal("b", marked:GetMarked())
        assert.is_true(trigger(marked, "b").vcl.props.marked)
        marked:SetItems({ { value = "a" }, { value = "c" } })
        assert.is_nil(marked:GetMarked())
        assert.are.equal(0, calls)
        -- Without a mark, every item resolves as before.
        local function parts(props, states)
            return VCL.ResolveStyle("Base", "TabsTrigger", props, states).parts
        end
        assert.are.same(parts({ variant = "nav" }), parts({ variant = "nav", marked = false }))
        assert.are.same(
            { color = "$primary/50", thickness = "thin" },
            parts({ variant = "nav", marked = true }).indicator
        )
        assert.are.same({}, session:errors())
    end)

    it("keeps a sm list's sub-items no taller than its items", function()
        local session, VCL, env = boot()
        local tokens = session.ns.VaultComponentsLib.Style.Tokens("Base")
        local function root(props)
            props.variant = "nav"
            return VCL.ResolveStyle("Base", "TabsTrigger", props).parts.root
        end
        -- md: a sm-tall sub-item under a md item; sm: the sub-item keeps the sm item's height and padding.
        assert.are.same({ "sm", "3" }, { root({ indent = 1 }).height, root({ indent = 1 }).paddingX })
        assert.are.same(
            { "xs", "2" },
            { root({ size = "sm", indent = 1 }).height, root({ size = "sm", indent = 1 }).paddingX }
        )
        local tabs =
            VCL.Tabs(env.UIParent, { orientation = "vertical", variant = "nav", size = "sm", items = sections() })
        assert.are.equal(tokens.size.xs, trigger(tabs, "a"):GetHeight())
        assert.are.equal(tokens.size.xs, trigger(tabs, "a.colors"):GetHeight())
        assert.are.same({}, session:errors())
    end)

    it("lines headings up with the top-level items when a sub-item comes first", function()
        local session, VCL, env = boot()
        local tokens = session.ns.VaultComponentsLib.Style.Tokens("Base")
        local tabs = VCL.Tabs(env.UIParent, {
            orientation = "vertical",
            variant = "nav",
            items = { { heading = "Settings" }, { value = "s", indent = 1 }, { value = "a" } },
        })
        local _, _, _, hx = tabs.vcl.headings[1]:GetPoint(1)
        assert.are.equal(tokens.space["4"], hx)
        assert.are.same({}, session:errors())
    end)
end)

-- A gradient behind the selected item (since contract 0.8, the window's sidebar of 2026-12-19):
-- `selectedGradient` replaces the selected wash and indicator with a left-to-right gradient that
-- fills the trigger, and the label takes a color that reads 4.5:1 on every point of it
-- (VCL.ReadableGradient), unless `selectedForeground` names one.
describe("Tabs selectedGradient", function()
    local SIDEBAR = { { "$primary", 0 }, { "$secondary", 0.5 }, { "$tertiary", 0.85 }, { "#000000", 1 } }

    local function nav(VCL, env, extra)
        local props = {
            orientation = "vertical",
            variant = "nav",
            width = 168,
            items = { { value = "one", label = "One" }, { value = "two", label = "Two" } },
            value = "one",
        }
        for k, v in pairs(extra or {}) do
            props[k] = v
        end
        return VCL.Tabs(env.UIParent, props)
    end

    -- The pieces' colors along the gradient, left to right: { { r, g, b }, ... } per piece end.
    local function pieceColors(t)
        local canvas = t.vcl.box.gradientCanvas
        local out = {}
        for i = 1, canvas.used do
            local g = canvas.pieces[i]._gradient
            out[#out + 1] = { g[2][1], g[2][2], g[2][3] }
            out[#out + 1] = { g[3][1], g[3][2], g[3][3] }
        end
        return out
    end

    -- The lowest contrast of (r, g, b) text over the pieces, sampled as the GPU blends them (sRGB).
    local function worst(ns, colors, r, g, b)
        local low = math.huge
        for i = 1, #colors, 2 do
            local a, z = colors[i], colors[i + 1]
            for k = 0, 32 do
                local p = k / 32
                local c = ns.Color.Contrast(
                    r,
                    g,
                    b,
                    a[1] + (z[1] - a[1]) * p,
                    a[2] + (z[2] - a[2]) * p,
                    a[3] + (z[3] - a[3]) * p
                )
                low = math.min(low, c)
            end
        end
        return low
    end

    local function shownCanvas(t)
        local canvas = t.vcl.box.gradientCanvas
        return canvas ~= nil and canvas.used > 0
    end

    it("keeps today's look without the prop", function()
        local session, VCL, env = boot()
        local tabs = nav(VCL, env)
        local one = trigger(tabs, "one")
        assert.is_false(shownCanvas(one))
        assert.is_true(one.vcl.indicator:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("fills the selected trigger with the gradient, without the indicator, in readable text", function()
        for _, mode in ipairs({ "dark", "light" }) do
            local session, VCL, env = boot()
            local ns = session.ns.VaultComponentsLib
            VCL.SetMode(mode)
            session:flush()
            local tabs = nav(VCL, env, { selectedGradient = SIDEBAR })
            local one, two = trigger(tabs, "one"), trigger(tabs, "two")
            assert.is_true(shownCanvas(one), mode)
            assert.are.equal(3, one.vcl.box.gradientCanvas.used)
            assert.are.equal(90, one.vcl.box.gradientCanvas.model.angle)
            -- It fills the trigger: the canvas is on the trigger's fill, which covers the trigger.
            assert.are.equal(one, one.vcl.box.gradientCanvas.frame)
            assert.is_true(one.vcl.indicator == nil or not one.vcl.indicator:IsShown())
            assert.is_false(shownCanvas(two))
            local colors = pieceColors(one)
            -- The last stop is black.
            assert.are.same({ 0, 0, 0 }, colors[#colors])
            local r, g, b = one.vcl.label:GetTextColor()
            assert.is_true(worst(ns, colors, r, g, b) >= 4.5, mode)
            -- The other trigger keeps its own text color.
            local mr, mg, mb = ns.Color.Resolve("$muted-foreground", ns.Widget.Resolve(two).tokens)
            local tr, tg, tb = two.vcl.label:GetTextColor()
            assert.are.same({ mr, mg, mb }, { tr, tg, tb })
            -- Selection moves the gradient.
            tabs:SetValue("two")
            assert.is_false(shownCanvas(one))
            assert.is_true(shownCanvas(two))
            local fr, fg, fb = ns.Color.Resolve("$muted-foreground", ns.Widget.Resolve(one).tokens)
            local or_, og, ob = one.vcl.label:GetTextColor()
            assert.are.same({ fr, fg, fb }, { or_, og, ob })
            assert.are.same({}, session:errors())
        end
    end)

    it("uses the caller's selectedForeground when given", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tabs = nav(VCL, env, { selectedGradient = SIDEBAR, selectedForeground = "#ff0000" })
        local r, g, b = trigger(tabs, "one").vcl.label:GetTextColor()
        assert.are.same({ 1, 0, 0 }, { r, g, b })
        -- A caller's color is used as given: the gradient is drawn as given, not darkened for it.
        local light = VCL.Tabs(env.UIParent, {
            orientation = "vertical",
            variant = "nav",
            items = items(),
            selectedGradient = { { "#ffdd55", 0 }, { "#ffffff", 1 } },
            selectedForeground = "$foreground",
        })
        local canvas = trigger(light, "one").vcl.box.gradientCanvas
        local first = canvas and canvas.used > 0 and canvas.pieces[1]._gradient
            or trigger(light, "one").vcl.box.fill._gradient
        local yr, yg, yb = ns.Color.Resolve("#ffdd55")
        assert.are.same({ yr, yg, yb }, { first[2][1], first[2][2], first[2][3] })
        assert.are.same({}, session:errors())
    end)

    it("turns off with selectedGradient = false and works in a horizontal list", function()
        local session, VCL, env = boot()
        local tabs = nav(VCL, env, { selectedGradient = SIDEBAR })
        local one = trigger(tabs, "one")
        tabs:SetProps({ selectedGradient = false })
        assert.is_false(shownCanvas(one))
        assert.is_true(one.vcl.indicator:IsShown())
        local row = VCL.Tabs(env.UIParent, { items = items(), selectedGradient = SIDEBAR })
        assert.is_true(shownCanvas(trigger(row, "one")))
        assert.are.same({}, session:errors())
    end)

    it("darkens a light gradient until white text reads 4.5:1 on it", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local yellow = { { "#ffdd55", 0 }, { "#ffffff", 0.5 }, { "#000000", 1 } }
        local tabs = nav(VCL, env, { selectedGradient = yellow })
        local one = trigger(tabs, "one")
        local colors = pieceColors(one)
        local lr, lg, lb = one.vcl.label:GetTextColor()
        assert.are.same({ 1, 1, 1 }, { lr, lg, lb })
        assert.is_true(worst(ns, colors, 1, 1, 1) >= 4.5)
        assert.are.same({}, session:errors())
    end)

    it("gives the label back its recipe color when the gradient turns off", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tabs = nav(VCL, env, { selectedGradient = SIDEBAR, selectedForeground = "#ff0000" })
        local one = trigger(tabs, "one")
        tabs:SetProps({ selectedGradient = false })
        local fr, fg, fb = ns.Color.Resolve("$foreground", ns.Widget.Resolve(one).tokens)
        local r, g, b = one.vcl.label:GetTextColor()
        assert.are.same({ fr, fg, fb }, { r, g, b })
        assert.are.same({}, session:errors())
    end)

    it("draws the gradient and chooses the label again on a mode change", function()
        local session, VCL, env = boot()
        local ns = session.ns.VaultComponentsLib
        VCL.SetMode("dark")
        session:flush()
        local tabs = nav(VCL, env, { selectedGradient = SIDEBAR })
        local one = trigger(tabs, "one")
        for _, mode in ipairs({ "light", "dark" }) do
            VCL.SetMode(mode)
            session:flush()
            local tokens = ns.Widget.Resolve(one).tokens
            local expected = ns.ReadableGradient(SIDEBAR, tokens)
            local colors = pieceColors(one)
            local first = expected.stops[1]
            assert.is_true(math.abs(colors[1][1] - first[1]) < 1e-9, mode)
            assert.is_true(math.abs(colors[1][3] - first[3]) < 1e-9, mode)
            local r, g, b = one.vcl.label:GetTextColor()
            assert.are.same(expected.foreground, { r, g, b })
            assert.is_true(worst(ns, colors, r, g, b) >= 4.5, mode)
        end
        assert.are.same({}, session:errors())
    end)

    it("reports a selectedGradient that is not a list of { color, position }", function()
        local session, VCL, env = boot()
        nav(VCL, env, { selectedGradient = { "$primary" } })
        assert.matches("selectedGradient must be a list", session:errors()[1])
    end)
end)

describe("VCL.ReadableGradient", function()
    it("picks near-black text on a light gradient and keeps its stops", function()
        local session, VCL = boot()
        local result = VCL.ReadableGradient({ { "#ffffff", 0 }, { "#ffff80", 1 } })
        assert.are.same({ 17 / 255, 17 / 255, 17 / 255 }, result.foreground)
        assert.is_false(result.darkened)
        assert.is_true(result.contrast >= 4.5)
        assert.are.same({ 1, 1, 1, 1, 0 }, result.stops[1])
        assert.are.same({}, session:errors())
    end)

    it("picks white on a dark gradient", function()
        local _, VCL = boot()
        local result = VCL.ReadableGradient({ { "#202020", 0 }, { "#000000", 1 } })
        assert.are.same({ 1, 1, 1 }, result.foreground)
        assert.is_false(result.darkened)
    end)

    it("darkens the stops white fails on, in OKLCH, and keeps the ones it passes", function()
        local session, VCL = boot()
        local ns = session.ns.VaultComponentsLib
        local result = VCL.ReadableGradient({ { "#ffcc00", 0 }, { "#000000", 1 } })
        assert.are.same({ 1, 1, 1 }, result.foreground)
        assert.is_true(result.darkened)
        assert.is_true(result.contrast >= 4.5)
        local s = result.stops[1]
        assert.is_true(ns.Color.Contrast(1, 1, 1, s[1], s[2], s[3]) >= 4.5)
        -- Hue kept: still a yellow-orange (red above green above blue).
        assert.is_true(s[1] > s[2] and s[2] > s[3])
        assert.are.same({ 0, 0, 0, 1, 1 }, result.stops[2])
    end)

    it("resolves color references in a mode and against a host's style", function()
        local session, VCL = boot()
        local ns = session.ns.VaultComponentsLib
        local stops = { { "$primary", 0 }, { "#000000", 1 } }
        local dark = VCL.ReadableGradient(stops, { mode = "dark" })
        local light = VCL.ReadableGradient(stops, { mode = "light" })
        assert.is_not_nil(dark)
        assert.is_not_nil(light)
        local r, g, b = ns.Color.Resolve("$primary", ns.Style.Tokens("Base", "dark"))
        if not dark.darkened then
            assert.are.same({ r, g, b }, { dark.stops[1][1], dark.stops[1][2], dark.stops[1][3] })
        end
        assert.are.equal(4.5, dark.ratio)
        local strict = VCL.ReadableGradient(stops, { mode = "dark", ratio = 7 })
        assert.is_true(strict.contrast >= 7)
        assert.are.same({}, session:errors())
    end)

    it("returns nil for stops that are not a list or do not resolve", function()
        local session, VCL = boot()
        assert.is_nil(VCL.ReadableGradient("red"))
        assert.is_nil(VCL.ReadableGradient({ { "$no-such-role", 0 }, { "#000000", 1 } }))
        assert.is_nil(VCL.ReadableGradient({ { "#000000", 0 } }))
        assert.are.same({}, session:errors())
    end)
end)
