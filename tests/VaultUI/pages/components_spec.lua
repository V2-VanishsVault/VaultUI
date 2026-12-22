-- The Components page (addons/VaultUI/Pages/Components.lua; window spec sections 4.9 and 11.1).
-- Every section builds; the Switch, Slider, Input and Tabs examples write the event line;
-- "Disable all" turns every example off and gives each back its own value; "Open About" shows the
-- About page.

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

local function findSpec(ns, id)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == id then
            return spec
        end
    end
    return nil
end

-- The About page is another unit's: stand in for it until it exists.
local function ensureAbout(ns)
    if not findSpec(ns, "about") then
        ns.Window.AddPage({ id = "about", title = "About", group = "settings", order = 30, build = function() end })
    end
end

-- Boots, turns developer mode on and opens the Components page. Returns the page record too.
local function open()
    local session, ns, VCL = boot()
    ns.Window.SetDeveloperMode(true)
    ns.Window.Open("components")
    session:flush()
    return session, ns, VCL, ns.Window.Page("components")
end

local function eventText(page)
    return page.state.eventLine:GetText()
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t.vcl.item.value == value then
            return t
        end
    end
    return nil
end

-- A Select's row for `value` while it is open.
local function selectItem(select, value)
    for _, r in ipairs(select.vcl.items) do
        if r.vcl.item.value == value then
            return r
        end
    end
    return nil
end

describe("the Components page", function()
    it("registers as components in the developer group, order 160, with one controls row", function()
        local _, ns = boot()
        local spec = findSpec(ns, "components")
        assert.is_not_nil(spec)
        assert.are.equal("developer", spec.group)
        assert.are.equal(160, spec.order)
        assert.are.equal(32, spec.controlsHeight)
        assert.are.equal("Components", spec.title)
    end)

    it("builds every section and refreshes with no error", function()
        local session, ns, VCL = boot()
        ensureAbout(ns)
        -- Record every heading (Text widgets created in the heading variant, since 2026-12-19) and
        -- every scroll area line.
        local headings, lines = {}, 0
        local text = VCL.Text
        VCL.Text = function(parent, props)
            if props and props.variant == "heading" then
                headings[props.text] = true
            end
            if props and type(props.text) == "string" and string.match(props.text, "^Line %d+$") then
                lines = lines + 1
            end
            return text(parent, props)
        end
        ns.Window.SetDeveloperMode(true)
        ns.Window.Open("components")
        session:flush()
        VCL.Text = text
        local page = ns.Window.Page("components")
        assert.are.equal("components", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        assert.same({}, session:errors())
        assert.are.equal("No events yet", eventText(page))
        for _, title in ipairs({
            "Button",
            "Icon button",
            "Switch",
            "Slider",
            "Input",
            "Tabs",
            "Select",
            "Surface and separator",
            "Text",
            "Scroll area",
        }) do
            assert.is_true(headings[title] == true, "missing section " .. title)
        end
        assert.are.equal(20, lines)
        -- The page body is taller than the page area, so it scrolls.
        assert.is_true(page.body:GetScrollRange() > 0)
        -- A second show neither builds again nor errors.
        local examples, count = page.state.examples, #page.state.examples
        ns.Window.ShowPage("about")
        assert.are.equal("about", ns.Window.Current())
        ns.Window.ShowPage("components")
        assert.are.equal("components", ns.Window.Current())
        assert.are.equal(examples, page.state.examples)
        assert.are.equal(count, #page.state.examples)
        assert.same({}, session:errors())
    end)

    it("shows every icon, the tooltip = false example, and a scroll area that scrolls", function()
        local _, _, VCL, page = open()
        local icons = {}
        for _, example in ipairs(page.state.examples) do
            if example.widget.vcl.component == "IconButton" then
                icons[example.widget:GetIcon()] = true
            end
        end
        for _, name in ipairs(VCL.IconNames()) do
            assert.is_true(icons[name] == true, "no IconButton for " .. name)
        end
        assert.is_false(page.state.widgets.noTooltip:GetProp("tooltip"))
        local area = page.state.widgets.scrollArea
        assert.is_true(area:GetScrollRange() > 0)
    end)

    it("the Switch, Slider, Input and Tabs examples write the event line", function()
        local session, _, _, page = open()
        local w = page.state.widgets

        session:script(w.switchOff, "OnClick", "LeftButton")
        assert.are.equal("Last event: Switch: checked = true", eventText(page))

        session:drag(w.sliderFraction.vcl.native, 0.35)
        assert.are.equal("Last event: Slider: value = 0.35", eventText(page))

        session:type(w.inputEmpty, "hello")
        assert.are.equal("Last event: Input: value = hello", eventText(page))

        session:type(w.inputSubmit, "sent")
        session:script(w.inputSubmit, "OnEnterPressed")
        assert.are.equal("Last event: Input: submit = sent", eventText(page))

        session:script(trigger(w.tabsMd, "second"), "OnClick", "LeftButton")
        assert.are.equal("Last event: Tabs: value = second, previous = first", eventText(page))

        session:script(w.selectMd, "OnClick", "LeftButton")
        assert.is_true(w.selectMd:IsOpen())
        session:script(selectItem(w.selectMd, "third"), "OnClick", "LeftButton")
        assert.is_false(w.selectMd:IsOpen())
        assert.are.equal("Last event: Select: value = third", eventText(page))

        assert.same({}, session:errors())
    end)

    it(
        "shows nav sub-items and the mark (since contract 0.8): a sub-item click marks it and keeps its parent",
        function()
            local session, _, _, page = open()
            local nav = page.state.widgets.tabsNav
            local first, intro, details =
                trigger(nav, "first"), trigger(nav, "first-intro"), trigger(nav, "first-details")
            assert.are.equal(0, first.vcl.props.indent)
            assert.are.equal(1, intro.vcl.props.indent)
            assert.are.equal(1, details.vcl.props.indent)
            assert.are.equal("first", nav:GetValue())
            assert.are.equal("first-intro", nav:GetMarked())
            session:script(details, "OnClick", "LeftButton")
            assert.are.equal("Last event: Tabs: value = first-details, previous = first", eventText(page))
            -- As the window's sidebar does: the page stays selected and the section is marked.
            assert.are.equal("first", nav:GetValue())
            assert.are.equal("first-details", nav:GetMarked())
            assert.is_true(details.vcl.props.marked)
            assert.is_false(intro.vcl.props.marked)
            assert.same({}, session:errors())
        end
    )

    it("shows the icon switch (since contract 0.8): the mode toggle, a primary one and a disabled one", function()
        local session, _, _, page = open()
        local w = page.state.widgets
        local mode = w.switchMode
        assert.are.equal("lg", mode:GetProp("size"))
        assert.are.equal("secondary", mode:GetProp("tone"))
        assert.are.equal("moon", mode:GetProp("onIcon"))
        assert.are.equal("sun", mode:GetProp("offIcon"))
        -- Off: the sun on the thumb; a 42 x 21 well.
        assert.are.equal("sun", mode.vcl.thumbIcon.vcl.name)
        assert.are.same({ 42, 21 }, { mode.vcl.track:GetWidth(), mode.vcl.track:GetHeight() })
        session:script(mode, "OnClick", "LeftButton")
        assert.are.equal("Last event: Switch: checked = true", eventText(page))
        assert.are.equal("moon", mode.vcl.thumbIcon.vcl.name)
        assert.is_nil(w.switchModePrimary:GetProp("tone"))
        assert.are.equal("sun", w.switchModePrimary:GetProp("offIcon"))
        assert.is_true(w.switchModeDisabled:IsDisabled())
        assert.same({}, session:errors())
    end)

    it("Disable all turns every example off and gives each back its own value", function()
        local session, _, _, page = open()
        local examples = page.state.examples
        assert.is_true(#examples > 30)
        local own = 0
        for _, example in ipairs(examples) do
            if example.disabled then
                own = own + 1
            end
        end
        assert.is_true(own >= 4, "the disabled examples keep their own value")

        session:script(page.state.disableAll, "OnClick", "LeftButton")
        for _, example in ipairs(examples) do
            assert.is_true(example.widget:IsDisabled(), example.widget.vcl.component .. " stays enabled")
        end
        -- A disabled example writes nothing.
        session:script(page.state.widgets.switchOff, "OnClick", "LeftButton")
        assert.are.equal("No events yet", eventText(page))

        session:script(page.state.disableAll, "OnClick", "LeftButton")
        for _, example in ipairs(examples) do
            assert.are.equal(example.disabled, example.widget:IsDisabled())
        end
        assert.same({}, session:errors())
    end)

    it("shows the Select examples: grouped, sizes, disabled, fonts and forced states", function()
        local session, _, VCL, page = open()
        local w = page.state.widgets
        assert.are.equal("first", w.selectMd:GetValue())
        assert.are.equal(200, w.selectMd:GetWidth())
        assert.is_nil(w.selectGrouped:GetValue())
        assert.are.equal("Choose", w.selectGrouped.vcl.placeholder:GetText())
        assert.are.equal(26, w.selectSm:GetHeight())
        local groups = {}
        for _, option in ipairs(w.selectGrouped:GetOptions()) do
            groups[option.group] = true
        end
        assert.same({ Fruit = true, Vegetables = true }, groups)
        -- The fonts example: the game font, each enabled family, and a missing one with the note.
        local fonts = w.selectFonts
        local options = fonts:GetOptions()
        assert.are.equal("game", options[1].value)
        assert.are.equal("vcl-gallery-missing", options[#options].value)
        local enabled = 0
        for _, family in ipairs(VCL.Fonts.Families()) do
            if family.enabled then
                enabled = enabled + 1
            end
        end
        assert.are.equal(enabled + 2, #options)
        session:script(fonts, "OnClick", "LeftButton")
        local missing = selectItem(fonts, "vcl-gallery-missing")
        assert.is_true(missing.vcl.note:IsShown())
        assert.are.equal("(not loaded)", missing.vcl.note:GetText())
        assert.is_false(selectItem(fonts, "game").vcl.note:IsShown())
        fonts:Close()
        -- The interactive Selects join Disable all; the disabled one keeps its own value.
        local selects, own = 0, 0
        for _, example in ipairs(page.state.examples) do
            if example.widget.vcl.component == "Select" then
                selects = selects + 1
                if example.disabled then
                    own = own + 1
                end
            end
        end
        assert.are.equal(5, selects)
        assert.are.equal(1, own)
        assert.same({}, session:errors())
    end)

    it("lists every Button variant at md and sm, then with hover, pressed and focused forced on", function()
        local session, ns, _, page = open()
        local variants = ns.WindowKit.BUTTON_VARIANTS
        local buttons = page.state.buttons
        assert.are.equal(#variants * 5, #buttons)
        local rows = {
            { "md", nil },
            { "sm", nil },
            { "md", { hover = true } },
            { "md", { pressed = true } },
            -- Since ADR-0088 (it was only on the Appearance page's matrix before).
            { "md", { focused = true } },
        }
        for r, row in ipairs(rows) do
            for i, variant in ipairs(variants) do
                local button = buttons[(r - 1) * #variants + i]
                assert.are.equal(variant.value, button:GetProp("variant"))
                assert.are.equal(variant.label, button:GetProp("label"))
                assert.are.equal(row[1], button:GetProp("size"))
                assert.same(row[2], button:GetProp("forceStates"))
            end
        end
        -- The gradient tones come first (web-look.md section 5.1).
        assert.are.equal("default", buttons[1]:GetProp("variant"))
        assert.are.equal("destructive", buttons[7]:GetProp("variant"))
        -- Every size, xs to xl, for Button and IconButton.
        local buttonSizes, iconSizes = {}, {}
        for _, example in ipairs(page.state.examples) do
            local widget = example.widget
            if widget.vcl.component == "Button" then
                buttonSizes[widget:GetProp("size")] = true
            elseif widget.vcl.component == "IconButton" then
                iconSizes[widget:GetProp("size")] = true
            end
        end
        for _, size in ipairs({ "xs", "sm", "md", "lg", "xl" }) do
            assert.is_true(buttonSizes[size] == true, "no Button of size " .. size)
            assert.is_true(iconSizes[size] == true, "no IconButton of size " .. size)
        end
        -- Neutral samples use outline-neutral; "outline" is now the primary tint.
        assert.are.equal("outline-neutral", page.state.widgets.noTooltip:GetProp("variant"))
        -- A click writes the event line.
        session:script(buttons[#variants + 3], "OnClick", "LeftButton")
        assert.are.equal("Last event: Button: variant = tertiary, size = sm, button = LeftButton", eventText(page))
        assert.same({}, session:errors())
    end)

    -- Since ADR-0088 the Text section has what only the Appearance page showed: each size with its
    -- resolved size in units, and a 420-unit paragraph for line spacing.
    it("shows each text size with its resolved size in units, and the line-spacing paragraph", function()
        local session, ns, VCL, page = open()
        local function check()
            local style = VCL.GetGlobalStyle() or "Base"
            for _, size in ipairs({ "xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl" }) do
                local px = VCL.ResolveStyle(style, "Text", { size = size }).tokens.fontSize[size]
                local sample = page.state.samples[size]
                assert.are.equal(
                    string.format("%s: %d units. The quick brown fox jumps over the lazy dog.", size, px),
                    sample:GetProp("text")
                )
                assert.are.equal(size, sample:GetProp("size"))
            end
        end
        check()
        local wrapped = page.state.widgets.wrappedText
        assert.are.equal(420, wrapped:GetProp("width"))
        assert.are.equal("base", wrapped:GetProp("size"))
        assert.is_nil(wrapped:GetProp("maxLines"), "it wraps freely")
        assert.truthy(string.find(wrapped:GetProp("text"), "wraps at 420 units", 1, true))
        -- refresh writes the numbers again for the style in use (the Style module off: Base). The
        -- VaultUI style changes no font size, so each sample's text is blanked first: only a
        -- refresh that rewrites it passes.
        ns.Modules.Style.handle:Disable("test")
        for _, sample in pairs(page.state.samples) do
            sample:SetProps({ text = "sentinel" })
        end
        ns.Window.Refresh()
        check()
        assert.same({}, session:errors())
    end)

    it("shows the Separator in both variants, the glow one horizontal and vertical", function()
        local session, _, _, page = open()
        local widgets = page.state.widgets
        for _, name in ipairs({ "separator", "separatorVertical", "separatorGlow", "separatorGlowVertical" }) do
            assert.are.equal("Separator", widgets[name].vcl.component, name)
        end
        assert.is_nil(widgets.separator.vcl.halo)
        assert.are.equal("glow", widgets.separatorGlow:GetProp("variant"))
        assert.are.equal("vertical", widgets.separatorGlowVertical:GetProp("orientation"))
        assert.is_true(widgets.separatorGlow.vcl.halo:IsShown())
        assert.is_true(widgets.separatorGlowVertical.vcl.halo:IsShown())
        assert.same({}, session:errors())
    end)

    it("shows the gradient additions of contract 0.8: separator, heading divider and nav gradient", function()
        local session, _, _, page = open()
        local widgets = page.state.widgets
        -- The gradient Separator, horizontal and vertical, fading to the page body ($card).
        for _, name in ipairs({ "separatorGradient", "separatorGradientVertical" }) do
            local separator = widgets[name]
            assert.are.equal("Separator", separator.vcl.component, name)
            assert.are.equal("gradient", separator:GetProp("variant"), name)
            assert.are.equal("$card", separator:GetProp("on"), name)
            assert.is_nil(separator.vcl.halo, name)
        end
        assert.are.equal("vertical", widgets.separatorGradientVertical:GetProp("orientation"))
        assert.is_true(widgets.separatorGradient.vcl.paint.gradientCanvas.used > 0)
        -- A heading with its divider, as wide as the column, measured with it.
        local heading = widgets.headingDivider
        assert.are.equal("heading", heading:GetProp("variant"))
        assert.is_true(heading:GetProp("divider"))
        assert.are.equal(page.kit.CONTENT_WIDTH, heading:GetDivider():GetWidth())
        assert.are.equal("$card", heading:GetDivider():GetProp("on"))
        assert.is_true(heading:GetStringHeight() > 12)
        -- A nav list with the sidebar's selected gradient: no indicator on the selected item.
        local nav = widgets.tabsNavGradient
        assert.are.equal("nav", nav:GetProp("variant"))
        assert.are.equal(4, #nav:GetProp("selectedGradient"))
        local selected = trigger(nav, nav:GetValue())
        assert.is_true(selected.vcl.box.gradientCanvas.used > 0)
        assert.is_true(selected.vcl.indicator == nil or not selected.vcl.indicator:IsShown())
        assert.same({}, session:errors())
    end)

    it("Open About shows the About page through the named command", function()
        local session, ns = boot()
        ensureAbout(ns)
        ns.Window.SetDeveloperMode(true)
        ns.Window.Open("components")
        session:flush()
        local page = ns.Window.Page("components")
        local button = page.state.widgets.openAbout
        assert.are.same({ command = "vaultui.openWindow", args = { page = "about" } }, button:GetProp("onClick"))
        session:script(button, "OnClick", "LeftButton")
        session:flush()
        assert.are.equal("about", ns.Window.Current())
        assert.is_true(ns.Window.IsShown())
        assert.same({}, session:errors())
    end)
end)
