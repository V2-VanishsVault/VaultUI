-- The owner's requests of 2026-12-19 (second round) on the window (Core/Window.lua,
-- Core/WindowKit.lua):
--   - the title band: the regular 45 to 25 band with light text where it reads, else a bright
--     band (65 to 45, then 70 to 50) with dark text, never a dark muddy yellow;
--   - the selected navigation item on the accent, secondary and tertiary gradient (the headings'
--     gradient then), fading to black at its right end;
--   - a gradient divider under every heading (the headings are plain $foreground since the
--     owner's request of 2026-12-20; the dividers stay).
-- These specs read the real pages where they say so and register test pages of their own
-- (zzgrad...) otherwise.

local function boot(saved)
    local session = Harness.new({ saved = saved })
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

local function addTestPage(ns, id, group, order, controlsHeight)
    ns.Window.AddPage({
        id = id,
        title = "Test " .. id,
        description = "A test page.",
        group = group or "settings",
        order = order or 9100,
        controlsHeight = controlsHeight or 0,
        build = function() end,
    })
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t:IsShown() and t.vcl.item and t.vcl.item.value == value then
            return t
        end
    end
    return nil
end

local function tokens(VCL, component)
    return VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", component or "Surface", {}).tokens
end

local function rgb(VCL, ref, component)
    local r, g, b = VCL.Color.Resolve(ref, tokens(VCL, component))
    return { r, g, b }
end

-- The lowest contrast of `text` on the sRGB blend from `from` to `to`, 33 points.
local function lowestOn(VCL, text, from, to)
    local lowest = math.huge
    for i = 0, 32 do
        local k = i / 32
        lowest = math.min(
            lowest,
            VCL.Color.Contrast(
                text[1],
                text[2],
                text[3],
                from[1] + (to[1] - from[1]) * k,
                from[2] + (to[2] - from[2]) * k,
                from[3] + (to[3] - from[3]) * k
            )
        )
    end
    return lowest
end

-- The title band's painted top and bottom ({ r, g, b }): a VERTICAL SetGradient's min color is the
-- bottom one.
local function bandColors(ns)
    local gradient = ns.Window.Chrome().titleBand._gradient
    return gradient[3], gradient[2]
end

local function setAndRefresh(session, ns, key, value)
    assert.is_true(ns.Modules.Style.Set(key, value), key .. " " .. tostring(value))
    ns.Window.Refresh()
    session:flush()
end

-- ---------------------------------------------------------------------------------------------
-- The title band
-- ---------------------------------------------------------------------------------------------

-- The owner: "dark yellows will look muddy and terrible ... use the regular 45 to 25 and use a dark
-- text instead". Dark text on 45 to 25 never reaches 4.5:1 (best 3.95), so: "Build it with the 65
-- to 45 band for bright hues". The rule per accent family: 45 to 25 with light text (step 95,
-- then 90); else 65 to 45 with dark text (step 05, then 10); else 70 to 50 with dark text (05,
-- then 10). Coral reaches none of the three (45 to 25 with 95: 4.41:1; 70 to 50 with 05: 4.18:1),
-- so it falls back to the old rule, the light band moved down five steps at a time (40 to 20 with
-- 95: 5.29:1), which keeps it nearest the regular band (the agent's choice, reversible).
describe("the title band rule", function()
    local LIGHT, BRIGHT, BRIGHTER, CORAL = { 45, 25, 95 }, { 65, 45, 5 }, { 70, 50, 5 }, { 40, 20, 95 }
    local EXPECTED = {
        crimson = LIGHT,
        strawberry = LIGHT,
        olive = LIGHT,
        sapphire = LIGHT,
        azure = LIGHT,
        cobalt = LIGHT,
        royal = LIGHT,
        violet = LIGHT,
        purple = LIGHT,
        amethyst = LIGHT,
        fuchsia = LIGHT,
        pink = LIGHT,
        gray = LIGHT,
        neutral = LIGHT,
        scarlet = BRIGHT,
        pumpkin = BRIGHT,
        mahogany = BRIGHT,
        chestnut = BRIGHT,
        amber = BRIGHT,
        gold = BRIGHT,
        lime = BRIGHT,
        forest = BRIGHT,
        meadow = BRIGHT,
        turquoise = BRIGHT,
        teal = BRIGHT,
        sky = BRIGHT,
        wheat = BRIGHTER,
        rose = BRIGHTER,
        slate = BRIGHTER,
        coral = CORAL,
    }

    it("pins every V2 family's band and text step", function()
        local _, ns, VCL = boot()
        local seen = 0
        for _, family in ipairs(VCL.Palette.Families()) do
            local want = EXPECTED[family.name]
            assert.is_not_nil(want, family.name .. " is pinned")
            local got = ns.Window.TitleBand(family.name)
            assert.same(
                { top = want[1], bottom = want[2], text = want[3], dark = want[3] < 50 },
                { top = got.top, bottom = got.bottom, text = got.text, dark = got.dark == true },
                family.name
            )
            seen = seen + 1
        end
        assert.are.equal(30, seen)
        assert.is_nil(ns.Window.TitleBand("no-such-family"))
    end)

    it("paints a bright hue's band 65 to 45 with dark step-05 text, in both modes", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local chrome = ns.Window.Chrome()
        for _, family in ipairs({ "gold", "amber", "teal" }) do
            setAndRefresh(session, ns, "accent", family)
            for _, mode in ipairs({ "dark", "light" }) do
                setAndRefresh(session, ns, "mode", mode)
                local top, bottom = bandColors(ns)
                local want65, want45, want05 =
                    { VCL.Palette.Get(family .. "-65") }, { VCL.Palette.Get(family .. "-45") }, {
                        VCL.Palette.Get(family .. "-05"),
                    }
                for i = 1, 3 do
                    assert.is_true(math.abs(top[i] - want65[i]) < 0.01, family .. " " .. mode .. " top is 65")
                    assert.is_true(math.abs(bottom[i] - want45[i]) < 0.01, family .. " " .. mode .. " bottom is 45")
                end
                for _, text in ipairs({ chrome.title, chrome.version }) do
                    local color = { text:GetTextColor() }
                    for i = 1, 3 do
                        assert.is_true(math.abs(color[i] - want05[i]) < 0.01, family .. " text is 05")
                    end
                    assert.is_true(lowestOn(VCL, color, top, bottom) >= 4.5)
                end
            end
        end
        assert.same({}, session:errors())
    end)

    -- On a bright band the mode Switch's well (in the secondary family) can sit near the band's own
    -- lightness (1.9:1 measured), so the well's frame takes the band's text color there, which reads
    -- 4.5:1 on every point of the band. On a light-text band the well and the thumb already read
    -- (4.1:1 at worst), and the Switch keeps its own look.
    it("keeps the mode Switch and the close icon visible on both kinds of band", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local mode = ns.Window.ThemeBar().mode
        local kinds = {}
        for _, family in ipairs(VCL.Palette.Families()) do
            setAndRefresh(session, ns, "accent", family.name)
            for _, m in ipairs({ "dark", "light" }) do
                setAndRefresh(session, ns, "mode", m)
                local top, bottom = bandColors(ns)
                local band = ns.Window.TitleBand(family.name)
                kinds[band.dark and "dark" or "light"] = true
                local parts = mode:GetProp("parts") or {}
                local frame = parts.track and parts.track.frame
                local label = family.name .. " " .. m
                if band.dark then
                    assert.is_not_nil(frame, label .. ": the well is framed on a bright band")
                    assert.are.equal(string.format("%s-%02d", family.name, band.text), frame.color, label)
                    assert.is_true(lowestOn(VCL, rgb(VCL, frame.color, "Switch"), top, bottom) >= 4.5, label)
                else
                    assert.is_nil(frame, label .. ": the Switch keeps its own frame")
                    for _, roles in ipairs({
                        { "$switch-well-secondary", "$switch-well-secondary-border", "$switch-icon-thumb" },
                        { "$switch-well-secondary-on", "$switch-well-secondary-on-border", "$switch-icon-thumb" },
                    }) do
                        local best = 0
                        for _, ref in ipairs(roles) do
                            best = math.max(best, lowestOn(VCL, rgb(VCL, ref, "Switch"), top, bottom))
                        end
                        assert.is_true(best >= 3, label .. ": " .. best)
                    end
                end
                -- The close icon: its face or its glyph reads at 3:1 on every point of the band.
                local face = lowestOn(VCL, rgb(VCL, "$field", "IconButton"), top, bottom)
                local glyph = lowestOn(VCL, rgb(VCL, "$foreground", "IconButton"), top, bottom)
                assert.is_true(face >= 3 or glyph >= 3, label .. ": close " .. face .. ", " .. glyph)
            end
        end
        assert.is_true(kinds.dark and kinds.light, "both kinds of band were checked")
        assert.same({}, session:errors())
    end)
end)

-- ---------------------------------------------------------------------------------------------
-- The selected navigation item
-- ---------------------------------------------------------------------------------------------

-- The owner: "use the heading gradient as a background for the selected settings page ... with a
-- black stop at the right end so the background fades to black". $primary, $secondary, $tertiary,
-- then black from 85% on, the same stops in light mode. The label reads 4.5:1 on every point
-- (VCL.ReadableGradient picks white or near-black, else darkens the colored stops in OKLCH).
describe("the selected navigation item", function()
    local STOPS = {
        { "$primary", 0 },
        { "$secondary", 0.4 },
        { "$tertiary", 0.7 },
        { "#000000", 0.85 },
        { "#000000", 1 },
    }
    -- The combinations whose stops are drawn as given, pinned: "<role> <family> <mode>". In every
    -- other one (169 of 180, the defaults azure, strawberry and purple in both modes among them)
    -- neither white nor near-black reads 4.5:1 on every point, so the library darkens the colored
    -- stops in OKLCH until white does: the selected item is darker than the stops as given.
    local AS_DRAWN = {
        "secondary amethyst light",
        "secondary azure light",
        "secondary cobalt light",
        "secondary coral light",
        "secondary fuchsia light",
        "secondary olive light",
        "secondary pink light",
        "secondary purple light",
        "secondary royal light",
        "secondary sapphire light",
        "secondary violet light",
    }

    -- The painted pieces' colors, left to right, two per piece.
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

    it("fills the current page's item with the gradient, without the indicator; the mark stays", function()
        local session, ns = boot()
        ns.Window.Open("appearance")
        session:flush()
        local nav = ns.Window.Navigation()
        assert.same(STOPS, nav:GetProp("selectedGradient"))
        local selected = trigger(nav, "appearance")
        assert.is_not_nil(selected)
        local canvas = selected.vcl.box.gradientCanvas
        assert.is_true(canvas ~= nil and canvas.used == 4, "four pieces")
        assert.are.equal(90, canvas.model.angle)
        assert.is_true(selected.vcl.indicator == nil or not selected.vcl.indicator:IsShown(), "no indicator bar")
        local colors = pieceColors(selected)
        assert.same({ 0, 0, 0 }, colors[#colors], "black at the right end")
        assert.same({ 0, 0, 0 }, colors[#colors - 1], "black from 85% on")
        -- Another page's item has no gradient.
        local other = trigger(nav, "fonts")
        assert.is_true(other.vcl.box.gradientCanvas == nil or other.vcl.box.gradientCanvas.used == 0)
        -- The mark on a section link still shows.
        ns.Window.ShowSection("appearance", "motion")
        session:flush()
        assert.are.equal("appearance#motion", nav:GetMarked())
        local link = trigger(nav, "appearance#motion")
        assert.is_true(link.vcl.props.marked)
        assert.same({}, session:errors())
    end)

    it("reads at 4.5:1 for every V2 family as accent, secondary and tertiary, in both modes", function()
        local session, ns, VCL = boot()
        ns.Window.Open("appearance")
        local nav = ns.Window.Navigation()
        local asDrawn, darkened, checked = {}, 0, 0
        for _, role in ipairs({ "accent", "secondary", "tertiary" }) do
            for _, family in ipairs(VCL.Palette.Families()) do
                for _, key in ipairs({ "accent", "secondary", "tertiary" }) do
                    ns.Modules.Style.Set(key, key == role and family.name or "default")
                end
                for _, mode in ipairs({ "dark", "light" }) do
                    setAndRefresh(session, ns, "mode", mode)
                    local selected = trigger(nav, "appearance")
                    local label = role .. " " .. family.name .. " " .. mode
                    local text = { selected.vcl.label:GetTextColor() }
                    local colors = pieceColors(selected)
                    local low = math.huge
                    for i = 1, #colors, 2 do
                        low = math.min(low, lowestOn(VCL, text, colors[i], colors[i + 1]))
                    end
                    assert.is_true(low >= 4.5, label .. ": " .. low)
                    local result = VCL.ReadableGradient(STOPS, { mode = mode })
                    if result.darkened then
                        darkened = darkened + 1
                    else
                        asDrawn[#asDrawn + 1] = label
                    end
                    checked = checked + 1
                end
            end
        end
        assert.are.equal(30 * 3 * 2, checked)
        table.sort(asDrawn)
        assert.same(AS_DRAWN, asDrawn)
        assert.are.equal(checked - #AS_DRAWN, darkened)
        assert.same({}, session:errors())
    end)
end)

-- ---------------------------------------------------------------------------------------------
-- Heading dividers
-- ---------------------------------------------------------------------------------------------

-- The owner: "For the Headings, lets add a divider under them with the following gradient: Black
-- -> Accent -> Secondary -> Tertiary -> Black". Every heading gets the library's divider
-- (VCL.Text `divider = true`, a gradient Separator), as wide as its container: the page content
-- (652; a page title 664, the page frame), or the sidebar for the navigation's group heading. It
-- fades to the surface it sits on in light mode (`on`): $card in the body, $background in the
-- sidebar.
describe("heading dividers", function()
    it("Kit.Heading and Kit.Section draw the divider as wide as the column", function()
        local session, ns = boot()
        local Kit = ns.WindowKit
        local parent = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        local heading = Kit.Heading(parent, "Own")
        assert.is_true(heading:GetProp("divider"))
        assert.are.equal(Kit.CONTENT_WIDTH, heading:GetProp("dividerWidth"))
        local divider = heading:GetDivider()
        assert.is_not_nil(divider)
        assert.are.equal("gradient", divider:GetProp("variant"))
        assert.are.equal("$card", divider:GetProp("on"))
        assert.are.equal(300, Kit.Heading(parent, "Narrow", nil, 300):GetProp("dividerWidth"))
        local stack = Kit.Stack(parent, { width = 400 })
        local section = Kit.Section(stack, "Buttons", "A caption.")
        assert.is_true(section:GetProp("divider"))
        assert.are.equal(400, section:GetProp("dividerWidth"))
        local plain = Kit.Section(Kit.Stack(parent, {}), "No width")
        assert.are.equal(Kit.CONTENT_WIDTH, plain:GetProp("dividerWidth"))
        -- The column measures the heading with its divider, so the caption sits below it.
        local sizes, caption = Kit.Section(stack, "Sizes", "Caption two.")
        local _, _, _, _, headingY = sizes:GetPoint(1)
        local _, _, _, _, captionY = caption:GetPoint(1)
        assert.is_true(
            -captionY >= -headingY + sizes:GetStringHeight(),
            "the caption starts below the heading's divider"
        )
        assert.same({}, session:errors())
    end)

    it("draws a page title's divider across the page, above the description", function()
        local session, ns = boot()
        addTestPage(ns, "zzgrada")
        ns.Window.Open("zzgrada")
        local page = ns.Window.Page("zzgrada")
        assert.is_true(page.title:GetProp("divider"))
        assert.are.equal(664, page.title:GetProp("dividerWidth"))
        assert.are.equal("$card", page.title:GetDivider():GetProp("on"))
        assert.is_true(page.title:GetDivider():IsShown())
        assert.is_true(page.title:GetStringHeight() <= 24, "the description at 24 stays clear")
        assert.same({}, session:errors())
    end)

    it("every heading on every page has its divider", function()
        local session, ns, VCL = boot()
        ns.Window.SetDeveloperMode(true)
        local made = {}
        local text = VCL.Text
        VCL.Text = function(parent, props)
            local widget = text(parent, props)
            made[#made + 1] = widget
            return widget
        end
        ns.Window.Open()
        for _, spec in ipairs(ns.Window.Pages()) do
            ns.Window.ShowPage(spec.id)
        end
        VCL.Text = text
        local headings = 0
        for _, widget in ipairs(made) do
            if widget:GetProp("variant") == "heading" then
                headings = headings + 1
                local label = tostring(widget:GetPlainText())
                assert.is_true(widget:GetProp("divider") == true, label)
                local width = widget:GetProp("dividerWidth")
                assert.is_true(type(width) == "number" and width >= 600, label .. " " .. tostring(width))
                assert.are.equal("$card", widget:GetProp("on"), label)
            end
        end
        assert.is_true(headings > #ns.Window.Pages() * 2, headings .. " headings")
        assert.same({}, session:errors())
    end)

    it("draws the navigation's group heading divider across the sidebar, on $background", function()
        local session, ns = boot()
        addTestPage(ns, "zzgradb", "developer", 9100)
        ns.Window.Open()
        assert.is_nil(ns.Window.NavigationDivider(), "no heading, no divider")
        ns.Window.SetDeveloperMode(true)
        local divider = ns.Window.NavigationDivider()
        assert.is_not_nil(divider)
        assert.is_true(divider:IsShown())
        assert.are.equal("gradient", divider:GetProp("variant"))
        assert.are.equal("$background", divider:GetProp("on"))
        assert.are.equal(180, divider:GetProp("length"), "from the list's left edge to the sidebar's")
        local nav = ns.Window.Navigation()
        local heading = nav.vcl.headings[1]
        local point, relativeTo, relativePoint, x = divider:GetPoint(1)
        assert.are.equal("TOPLEFT", point)
        assert.are.equal(heading, relativeTo, "under the heading, and scrolls with it")
        assert.are.equal("TOPLEFT", relativePoint)
        local _, _, _, hx = heading:GetPoint(1)
        assert.are.equal(-hx, x, "starts at the list's left edge")
        ns.Window.SetDeveloperMode(false)
        assert.is_false(divider:IsShown(), "hidden with the heading")
        ns.Window.SetDeveloperMode(true)
        assert.is_true(divider:IsShown())
        assert.same({}, session:errors())
    end)

    it("leaves no glow line directly under a heading; the title bar's glow stays", function()
        local session, ns = boot()
        addTestPage(ns, "zzgradc", "settings", 9101, 32)
        ns.Window.Open("zzgradc")
        local page = ns.Window.Page("zzgradc")
        assert.are.equal("glow", ns.Window.Chrome().titleSeparator:GetProp("variant"))
        -- The controls band's glow line sits below the band, not under the title.
        local _, _, _, _, y = page.separator:GetPoint(1)
        assert.is_true(-y > 60, "below the 60-unit header")
        assert.same({}, session:errors())
    end)
end)
