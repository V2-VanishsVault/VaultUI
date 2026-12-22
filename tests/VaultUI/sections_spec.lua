-- The window's section links (Core/Window.lua, Core/WindowKit.lua; the owner's request of
-- 2026-12-19): a page with two or more declared sections lists them under its own navigation item,
-- one level in, while it is the current page; a click shows the page and scrolls its body so the
-- section's heading is at the top; while the player scrolls, the navigation marks the section in
-- view. These specs register test pages of their own (zzsec..., zzdev...) and, where they say so,
-- read the real pages.

-- The sidebar's height for the navigation (Core/Window.lua: 580 - 56 - 12).
local NAV_HEIGHT = 512

local function boot(saved)
    local session = Harness.new({ saved = saved })
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

-- A page whose build stacks each section's heading (bound with Kit.Section's sectionId) above
-- `filler` units of space.
local function addSectionPage(session, ns, id, group, order, sections, filler)
    filler = filler or 300
    ns.Window.AddPage({
        id = id,
        title = "Test " .. id,
        group = group,
        order = order,
        sections = sections,
        build = function(page)
            local kit = page.kit
            local stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })
            page.state.headings = {}
            for _, section in ipairs(sections) do
                page.state.headings[section.id] = kit.Section(stack, section.title, nil, section.id)
                local space = session.env.CreateFrame("Frame", nil, page.content)
                space:SetSize(10, filler)
                stack:Add(space, filler)
            end
            page.body:SetContentHeight(stack:Extent())
        end,
    })
end

local THREE = {
    { id = "one", title = "One" },
    { id = "two", title = "Two" },
    { id = "three", title = "Three" },
}

local function navEntries(ns)
    local out = {}
    for _, item in ipairs(ns.Window.Navigation():GetProp("items")) do
        if item.heading then
            out[#out + 1] = "#" .. item.heading
        else
            out[#out + 1] = item.value .. ((item.indent or 0) > 0 and " >" or "")
        end
    end
    return out
end

local function indexOf(list, value)
    for i, v in ipairs(list) do
        if v == value then
            return i
        end
    end
    return nil
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t:IsShown() and t.vcl.item and t.vcl.item.value == value then
            return t
        end
    end
    return nil
end

local function click(session, widget)
    session:script(widget, "OnClick", "LeftButton")
end

-- How far a region's top is below the top of the page's content: its TOPLEFT offsets up to it.
local function offsetIn(page, region)
    local offset, node = 0, region
    while node and node ~= page.content do
        local _, relativeTo, _, _, y = node:GetPoint(1)
        offset = offset - y
        node = relativeTo
    end
    return offset
end

-- Scrolls a page's body as the player does: the ScrollArea moves, and the game fires the
-- ScrollFrame's OnVerticalScroll (the stubs do not fire it from SetVerticalScroll).
local function scrollBody(session, page, offset)
    page.body:SetScroll(offset)
    session:script(page.content:GetParent(), "OnVerticalScroll", page.body:GetScroll())
end

describe("section links", function()
    it("refuses bad sections", function()
        local _, ns = boot()
        local function add(sections)
            return pcall(ns.Window.AddPage, {
                id = "zzbad",
                group = "settings",
                sections = sections,
                build = function() end,
            })
        end
        local cases = {
            { sections = "one", message = "sections must be a list" },
            { sections = { "one" }, message = "section 1 must be a table" },
            { sections = { { id = "One", title = "x" } }, message = "lower-case letters, digits and hyphens" },
            { sections = { { id = "-one", title = "x" } }, message = "lower-case letters, digits and hyphens" },
            { sections = { { id = "a#b", title = "x" } }, message = "lower-case letters, digits and hyphens" },
            { sections = { { id = "one", title = "x" }, { id = "one", title = "y" } }, message = "used twice" },
            { sections = { { id = "one" } }, message = 'section "one" needs a title' },
            { sections = { { id = "one", title = "" } }, message = 'section "one" needs a title' },
        }
        for _, case in ipairs(cases) do
            local ok, err = add(case.sections)
            assert.is_false(ok, case.message)
            assert.is_not_nil(string.find(err, case.message, 1, true), err)
        end
        assert.is_true(add({ { id = "bar-textures", title = "Bar textures" }, { id = "2d", title = "2D" } }))
    end)

    it("lists the current page's sections under its item, one level in; other pages show none", function()
        local session, ns = boot()
        addSectionPage(session, ns, "zzseca", "settings", 9001, THREE)
        addSectionPage(session, ns, "zzsecb", "settings", 9002, THREE)
        addSectionPage(session, ns, "zzsecc", "settings", 9003, { { id = "only", title = "Only" } })
        ns.Window.Open("zzseca")
        local entries = navEntries(ns)
        local at = indexOf(entries, "zzseca")
        assert.same(
            { "zzseca", "zzseca#one >", "zzseca#two >", "zzseca#three >", "zzsecb", "zzsecc" },
            { unpack(entries, at, at + 5) }
        )
        local items = ns.Window.Navigation():GetProp("items")
        assert.same({ value = "zzseca#two", label = "Two", indent = 1 }, items[at + 2])
        assert.are.equal("zzseca", ns.Window.Navigation():GetValue())
        -- Another page: its links replace the first page's.
        ns.Window.ShowPage("zzsecb")
        entries = navEntries(ns)
        assert.is_nil(indexOf(entries, "zzseca#one >"))
        assert.is_not_nil(indexOf(entries, "zzsecb#one >"))
        -- One section is not enough for links.
        ns.Window.ShowPage("zzsecc")
        assert.is_nil(indexOf(navEntries(ns), "zzsecc#only >"))
        assert.is_nil(indexOf(navEntries(ns), "zzsecb#one >"))
        assert.same({}, session:errors())
    end)

    it("a link click scrolls the page so the heading is at the top, keeps the page selected, marks the link", function()
        local session, ns = boot()
        addSectionPage(session, ns, "zzseca", "settings", 9001, THREE)
        ns.Window.Open("zzseca")
        local nav = ns.Window.Navigation()
        local page = ns.Window.Page("zzseca")
        local two = page.state.headings.two
        assert.is_true(offsetIn(page, two) > 0)
        click(session, trigger(nav, "zzseca#two"))
        assert.are.equal(offsetIn(page, two), page.body:GetScroll())
        assert.are.equal("zzseca", nav:GetValue(), "the page stays selected")
        assert.are.equal("zzseca#two", nav:GetMarked())
        -- A second click on the same link works again (the value is the page, not the link).
        page.body:SetScroll(0)
        click(session, trigger(nav, "zzseca#two"))
        assert.are.equal(offsetIn(page, two), page.body:GetScroll())
        -- The first section: back to its heading at the top.
        click(session, trigger(nav, "zzseca#one"))
        assert.are.equal(offsetIn(page, page.state.headings.one), page.body:GetScroll())
        assert.are.equal("zzseca#one", nav:GetMarked())
        assert.same({}, session:errors())
    end)

    it("clamps to the scroll range when the last section cannot reach the top", function()
        local session, ns = boot()
        addSectionPage(session, ns, "zzseca", "settings", 9001, THREE, 200)
        ns.Window.Open("zzseca")
        local page = ns.Window.Page("zzseca")
        local three = page.state.headings.three
        local range = page.body:GetScrollRange()
        assert.is_true(range > 0 and offsetIn(page, three) > range, "the last heading is below the range")
        click(session, trigger(ns.Window.Navigation(), "zzseca#three"))
        assert.are.equal(range, page.body:GetScroll())
        assert.are.equal("zzseca#three", ns.Window.Navigation():GetMarked(), "the clicked link stays marked")
        assert.same({}, session:errors())
    end)

    it("ShowSection builds a page that was never shown, then scrolls it", function()
        local session, ns = boot()
        local log = {}
        addSectionPage(session, ns, "zzseca", "settings", 9001, THREE)
        addSectionPage(session, ns, "zzsecb", "settings", 9002, THREE)
        ns.Window.Open("zzseca")
        assert.is_nil(ns.Window.Page("zzsecb"))
        assert.is_true(ns.Window.ShowSection("zzsecb", "two"))
        local page = ns.Window.Page("zzsecb")
        assert.is_true(page.built)
        assert.are.equal("zzsecb", ns.Window.Current())
        assert.are.equal(offsetIn(page, page.state.headings.two), page.body:GetScroll())
        assert.is_false(ns.Window.ShowSection("zzsecb", "nope"), "an unknown section does nothing")
        assert.is_false(ns.Window.ShowSection("zznopage", "one"))
        assert.same({}, log)
        assert.same({}, session:errors())
    end)

    it("marks the section whose heading has reached the top as the player scrolls", function()
        local session, ns = boot()
        addSectionPage(session, ns, "zzseca", "settings", 9001, THREE)
        ns.Window.Open("zzseca")
        local nav = ns.Window.Navigation()
        local page = ns.Window.Page("zzseca")
        assert.are.equal("zzseca#one", nav:GetMarked(), "at the top, the first section")
        local two = offsetIn(page, page.state.headings.two)
        scrollBody(session, page, two - 100)
        assert.are.equal("zzseca#one", nav:GetMarked(), "two is still well below the top")
        scrollBody(session, page, two - 10)
        assert.are.equal("zzseca#two", nav:GetMarked(), "within a heading's height of the top")
        scrollBody(session, page, two + 200)
        assert.are.equal("zzseca#two", nav:GetMarked())
        scrollBody(session, page, 0)
        assert.are.equal("zzseca#one", nav:GetMarked())
        -- A link click pins its mark until the player scrolls away.
        click(session, trigger(nav, "zzseca#three"))
        assert.are.equal("zzseca#three", nav:GetMarked())
        session:script(page.content:GetParent(), "OnVerticalScroll", page.body:GetScroll())
        assert.are.equal("zzseca#three", nav:GetMarked())
        scrollBody(session, page, 0)
        assert.are.equal("zzseca#one", nav:GetMarked())
        assert.same({}, session:errors())
    end)

    it("a page without links clears the mark; a scroll on a hidden page changes nothing", function()
        local session, ns = boot()
        addSectionPage(session, ns, "zzseca", "settings", 9001, THREE)
        addSectionPage(session, ns, "zzsecc", "settings", 9003, { { id = "only", title = "Only" } })
        ns.Window.Open("zzseca")
        local nav = ns.Window.Navigation()
        local first = ns.Window.Page("zzseca")
        ns.Window.ShowPage("zzsecc")
        assert.is_nil(nav:GetMarked())
        scrollBody(session, first, 400)
        assert.is_nil(nav:GetMarked(), "zzseca is not the current page")
        assert.same({}, session:errors())
    end)

    it("shows a developer page's links only while developer mode is on", function()
        local session, ns = boot()
        addSectionPage(session, ns, "zzdeva", "developer", 9001, THREE)
        ns.Window.Open("zzdeva")
        assert.are_not.equal("zzdeva", ns.Window.Current(), "refused while developer mode is off")
        assert.is_nil(indexOf(navEntries(ns), "zzdeva#one >"))
        assert.is_false(ns.Window.ShowSection("zzdeva", "two"))
        ns.Window.SetDeveloperMode(true)
        assert.is_true(ns.Window.ShowSection("zzdeva", "two"))
        assert.is_not_nil(indexOf(navEntries(ns), "zzdeva#two >"))
        ns.Window.SetDeveloperMode(false)
        assert.is_nil(indexOf(navEntries(ns), "zzdeva#two >"))
        assert.is_nil(indexOf(navEntries(ns), "zzdeva"))
        assert.same({}, session:errors())
    end)

    it("vaultui.openWindow takes page#section and args.section; a plain page id still works", function()
        local session, ns, VCL = boot()
        addSectionPage(session, ns, "zzseca", "settings", 9001, THREE)
        addSectionPage(session, ns, "zzsecb", "settings", 9002, THREE)
        assert.is_true(VCL.RunCommand("vaultui.openWindow", { page = "zzseca#two" }))
        local page = ns.Window.Page("zzseca")
        assert.are.equal("zzseca", ns.Window.Current())
        assert.are.equal(offsetIn(page, page.state.headings.two), page.body:GetScroll())
        assert.is_true(VCL.RunCommand("vaultui.openWindow", { page = "zzsecb", section = "two" }))
        local second = ns.Window.Page("zzsecb")
        assert.are.equal(offsetIn(second, second.state.headings.two), second.body:GetScroll())
        assert.is_true(VCL.RunCommand("vaultui.openWindow", { page = "zzseca" }))
        assert.are.equal("zzseca", ns.Window.Current())
        assert.is_true(VCL.RunCommand("vaultui.openWindow", { page = "zzseca#nope" }))
        assert.are.equal("zzseca", ns.Window.Current(), "an unknown section still opens the page")
        assert.same({}, session:errors())
    end)

    it("Kit.Section binds its heading for a sectionId; Kit.BindSection binds any frame", function()
        local session, ns = boot()
        local Kit = ns.WindowKit
        local content = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        Kit.SectionHost(content)
        local block = session.env.CreateFrame("Frame", nil, content)
        local stack = Kit.Stack(block, { width = 300 })
        local heading = Kit.Section(stack, "Use", "A caption.", "use")
        assert.are.equal(heading, Kit.SectionFrame(content, "use"), "bound through the block to its page")
        assert.are.equal("$card", heading:GetProp("on"))
        local other = Kit.Heading(content, "Other")
        Kit.BindSection(content, "other", other)
        assert.are.equal(other, Kit.SectionFrame(content, "other"))
        assert.is_nil(Kit.SectionFrame(content, "nope"))
        -- Outside a page nothing is bound, and no sectionId binds nothing.
        local loose = Kit.Stack(session.env.CreateFrame("Frame", nil, session.env.UIParent), {})
        Kit.Section(loose, "Loose", nil, "loose")
        Kit.Section(stack, "Plain")
        assert.is_nil(Kit.SectionFrame(content, "loose"))
        assert.same({}, session:errors())
    end)
end)

-- The real pages, with developer mode on.

-- Every page's sections, in order (plugin API 0.3: section ids are part of the surface).
local EXPECTED = {
    appearance = { "colors", "motion" },
    fonts = { "use", "fonts" },
    about = { "versions", "modules", "launchers", "developer", "window" },
    palette = { "families", "theme-roles", "adjustments" },
    textures = {
        "library-textures",
        "mask-textures",
        "texture-packs",
        "blend-modes",
        "lighting",
        "masks",
        "shadows",
    },
    gradients = { "in-this-group", "checks", "theme-gradients" },
    classcolors = { "your-class", "every-class" },
    components = {
        "button",
        "icon-button",
        "switch",
        "slider",
        "input",
        "tabs",
        "select",
        "surface-and-separator",
        "text",
        "scroll-area",
    },
    animation = { "effects", "bars", "presets", "bar-textures", "glows" },
    icons = { "icons", "sets" },
    testing = { "errors", "broker-launcher", "libsharedmedia", "probes", "web-look-probes" },
}

local function bootDeveloper()
    local session = Harness.new({ saved = { VaultUIDB = { schema = 1, global = { developerMode = true } } } })
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    return session, ns, session.env.LibStub("VaultComponentsLib-1.0")
end

-- Every item: each page and, for each page with links, its links (as if all were always shown).
local function everyLink(ns, plainHeading)
    local items = {}
    local function add(spec)
        items[#items + 1] = { value = spec.id, label = spec.title }
        local sections = spec.sections
        if type(sections) == "table" and #sections >= 2 then
            for _, section in ipairs(sections) do
                items[#items + 1] = { value = spec.id .. "#" .. section.id, label = section.title, indent = 1 }
            end
        end
    end
    local developer = false
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.group == "developer" and not developer then
            developer = true
            items[#items + 1] = { heading = plainHeading }
        end
        add(spec)
    end
    return items
end

describe("section links on the real pages", function()
    it("every page declares its sections, and its build binds each one to a frame of its page", function()
        local session, ns = bootDeveloper()
        ns.Window.Open("appearance")
        for _, spec in ipairs(ns.Window.Pages()) do
            local want = EXPECTED[spec.id]
            local got = {}
            for _, section in ipairs(spec.sections or {}) do
                got[#got + 1] = section.id
                assert.is_true(type(section.title) == "string" and section.title ~= "", spec.id .. "#" .. section.id)
            end
            if want then
                assert.same(want, got, spec.id)
                ns.Window.ShowPage(spec.id)
                local page = ns.Window.Page(spec.id)
                for _, id in ipairs(want) do
                    local region = ns.WindowKit.SectionFrame(page.content, id)
                    assert.is_not_nil(region, spec.id .. "#" .. id .. " is bound")
                    assert.is_true(region:IsShown(), spec.id .. "#" .. id .. " shows")
                end
            else
                assert.is_true(#got < 2, spec.id .. " has links but no expected list")
            end
        end
        assert.same({}, session:errors())
    end)

    it("every link of every page scrolls to its heading, clamped, and marks itself", function()
        local session, ns = bootDeveloper()
        ns.Window.Open("appearance")
        local nav = ns.Window.Navigation()
        local checked = 0
        for id, sections in pairs(EXPECTED) do
            ns.Window.ShowPage(id)
            local page = ns.Window.Page(id)
            for _, sectionId in ipairs(sections) do
                local value = id .. "#" .. sectionId
                local link = trigger(nav, value)
                assert.is_not_nil(link, value .. " is listed")
                page.body:SetScroll(0)
                click(session, link)
                local region = ns.WindowKit.SectionFrame(page.content, sectionId)
                local want = math.min(offsetIn(page, region), page.body:GetScrollRange())
                assert.are.equal(want, page.body:GetScroll(), value)
                assert.are.equal(id, nav:GetValue(), value)
                assert.are.equal(value, nav:GetMarked(), value)
                checked = checked + 1
            end
        end
        assert.are.equal(46, checked)
        assert.same({}, session:errors())
    end)

    -- The decision of 2026-12-19: links for every page at once unless that overflows the 512-unit
    -- sidebar with developer pages on. Measured with the real Tabs.
    it("measures the sidebar: every page's links at once overflow 512, so only the current page's show", function()
        local session, ns, VCL = bootDeveloper()
        ns.Window.Open("appearance")
        local probe = VCL.Tabs(session.env.UIParent, {
            orientation = "vertical",
            variant = "nav",
            width = 168,
            items = everyLink(ns, "Developer"),
        })
        local always = probe:GetHeight()
        print(string.format("  sidebar with every page's links: %d units (limit %d)", always, NAV_HEIGHT))
        assert.is_true(always > NAV_HEIGHT)
        -- Only the current page's links: the tallest list, page by page.
        local tallest, tallestId = 0, nil
        for _, spec in ipairs(ns.Window.Pages()) do
            ns.Window.ShowPage(spec.id)
            local height = ns.Window.Navigation():GetHeight()
            if height > tallest then
                tallest, tallestId = height, spec.id
            end
        end
        print(string.format("  tallest with the current page's links only: %d units (%s)", tallest, tallestId))
        assert.is_true(tallest < always)
        assert.same({}, session:errors())
    end)

    it("the navigation scrolls when taller than the sidebar and keeps the current page's links in view", function()
        local session, ns = bootDeveloper()
        ns.Window.Open("appearance")
        local area = ns.Window.NavigationArea()
        local nav = ns.Window.Navigation()
        assert.are.equal("ScrollArea", area.vcl.component)
        -- The owner, 2026-12-19: "Hide the sidebar scroll bar unless hovering."
        assert.are.equal("hover", area.vcl.props.scrollbar, "the bar shows only on hover")
        assert.are.equal(NAV_HEIGHT, area:GetHeight())
        assert.are.equal(180, area:GetWidth(), "the list keeps 168 units beside the 12-unit gutter")
        assert.are.equal(168, nav:GetWidth())
        assert.same({ "TOPLEFT", ns.Window.Frame(), "TOPLEFT", 12, -56 }, { area:GetPoint(1) })
        for _, id in ipairs({ "components", "testing", "appearance", "about" }) do
            ns.Window.ShowPage(id)
            assert.are.equal(nav:GetHeight(), area:GetContent():GetHeight(), id)
            -- The current page's item and its last link are inside the visible part.
            local first = trigger(nav, id)
            local sections = EXPECTED[id]
            local last = trigger(nav, id .. "#" .. sections[#sections])
            local _, _, _, _, top = first:GetPoint(1)
            local _, _, _, _, lastTop = last:GetPoint(1)
            local scroll = area:GetScroll()
            assert.is_true(-top >= scroll - 0.5, id .. ": its item is not above the view")
            assert.is_true(-lastTop + last:GetHeight() <= scroll + NAV_HEIGHT + 0.5, id .. ": its last link shows")
        end
        assert.same({}, session:errors())
    end)

    it("without developer mode the settings pages' links fit: the navigation does not scroll", function()
        local session, ns = boot()
        ns.Window.Open("appearance")
        local area = ns.Window.NavigationArea()
        for _, id in ipairs({ "appearance", "fonts", "about" }) do
            ns.Window.ShowPage(id)
            assert.is_true(ns.Window.Navigation():GetHeight() <= NAV_HEIGHT, id)
            assert.are.equal(0, area:GetScrollRange(), id)
        end
        assert.same({}, session:errors())
    end)
    -- The owner's request of 2026-12-19 (second round): "The section links for a settings page
    -- should not be shown in the sidebar unless that settings is currently selected." Checked on the
    -- triggers the list really shows, not only its items: after a page click, a link click, a
    -- Refresh, a mode change and closing and opening the window again.
    it("shows only the current page's links on the real pages, whatever brought the page up", function()
        local session, ns = bootDeveloper()
        ns.Window.Open("appearance")
        local nav = ns.Window.Navigation()
        local function check(current, how)
            local own = 0
            for _, t in ipairs(nav.vcl.triggers) do
                if t:IsShown() then
                    local page, section = ns.Window.SplitValue(t.vcl.item.value)
                    if section then
                        assert.are.equal(current, page, how .. ": " .. t.vcl.item.value .. " shows")
                        own = own + 1
                    end
                end
            end
            local want = EXPECTED[current] and #EXPECTED[current] or 0
            assert.are.equal(want, own, how .. ": " .. current .. "'s own links")
        end
        for _, spec in ipairs(ns.Window.Pages()) do
            click(session, trigger(nav, spec.id))
            check(spec.id, "a page click")
            local sections = EXPECTED[spec.id]
            if sections then
                click(session, trigger(nav, spec.id .. "#" .. sections[#sections]))
                check(spec.id, "a link click")
            end
            ns.Window.Refresh()
            check(spec.id, "Refresh")
        end
        ns.Modules.Style.Set("mode", "light")
        ns.Window.Refresh()
        check(ns.Window.Current(), "a mode change")
        ns.Window.Close()
        ns.Window.Open("fonts")
        check("fonts", "opening again")
        ns.Window.Open("about#window")
        check("about", "opening at a section")
        assert.same({}, session:errors())
    end)
end)
