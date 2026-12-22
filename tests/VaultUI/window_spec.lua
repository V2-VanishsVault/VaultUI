-- The VaultUI window (Core/Window.lua, Core/WindowKit.lua; window spec section 3). These specs
-- register test pages with ids of their own (zztesta, zztestc in settings, zztestb in developer)
-- and must pass before and after the page units add the real pages, so they never count all the
-- pages.

local function boot(saved)
    local session = Harness.new({ saved = saved })
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

-- Adds the three test pages. Each logs build, refresh and hide to `log`.
local function addTestPages(ns, log)
    log = log or {}
    local function add(id, group, order)
        ns.Window.AddPage({
            id = id,
            title = "Test " .. id,
            description = "A test page.",
            group = group,
            order = order,
            controlsHeight = 32,
            build = function(page)
                log[#log + 1] = "build:" .. id
                page.state.built = true
            end,
            refresh = function()
                log[#log + 1] = "refresh:" .. id
            end,
            hide = function()
                log[#log + 1] = "hide:" .. id
            end,
        })
    end
    add("zztesta", "settings", 9001)
    add("zztestc", "settings", 9002)
    add("zztestb", "developer", 9001)
    return log
end

local function count(log, entry)
    local n = 0
    for _, e in ipairs(log) do
        if e == entry then
            n = n + 1
        end
    end
    return n
end

local function slash(session, input)
    session.env.SlashCmdList.VAULTUI(input)
end

local function click(session, widget)
    session:script(widget, "OnClick", "LeftButton")
end

local function navValues(ns)
    local out = {}
    for _, item in ipairs(ns.Window.Navigation():GetProp("items")) do
        -- A heading item's `heading` is its words.
        out[#out + 1] = item.heading and ("#" .. item.heading) or item.value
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
        if t.vcl.item.value == value then
            return t
        end
    end
    return nil
end

local function isRegistered(ns, id)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == id then
            return true
        end
    end
    return false
end

describe("the VaultUI window", function()
    it("/vui builds and shows the window, a second /vui hides it, and neither prints", function()
        local session, ns = boot()
        addTestPages(ns)
        assert.is_nil(ns.Window.Frame(), "nothing is built at load")
        local from = #session:chat()
        slash(session, "")
        local frame = ns.Window.Frame()
        assert.is_not_nil(frame)
        assert.is_true(frame:IsShown())
        slash(session, "")
        assert.is_false(frame:IsShown())
        assert.are.equal(from, #session:chat())
        assert.same({}, session:errors())
    end)

    it("is a HIGH, top-level, clamped, movable 880 x 580 window surface", function()
        local session, ns = boot()
        ns.Window.Open()
        local frame = ns.Window.Frame()
        assert.are.equal("Surface", frame.vcl.component)
        assert.are.equal("window", frame:GetProp("variant"))
        assert.are.equal("HIGH", frame:GetFrameStrata())
        assert.are.equal(880, frame:GetWidth())
        assert.are.equal(580, frame:GetHeight())
        assert.is_true(frame:IsToplevel())
        assert.is_true(frame._clamped)
        assert.is_true(frame:IsMovable())
        assert.is_true(frame:IsMouseEnabled())
        assert.are.equal("CENTER", (frame:GetPoint(1)))
        assert.same({}, session:errors())
    end)

    it("opens at appearance when it exists, else at the first visible page", function()
        local session, ns = boot()
        addTestPages(ns)
        local expected = "appearance"
        if not isRegistered(ns, "appearance") then
            expected = ns.Window.Pages()[1].id
        end
        ns.Window.Open()
        assert.are.equal(expected, ns.Window.Current())
        assert.same({}, session:errors())
    end)

    it("prefers a page called appearance over the first page", function()
        local session, ns = boot()
        addTestPages(ns)
        if not isRegistered(ns, "appearance") then
            ns.Window.AddPage({ id = "appearance", group = "settings", order = 99999, build = function() end })
        end
        ns.Window.Open()
        assert.are.equal("appearance", ns.Window.Current())
        assert.same({}, session:errors())
    end)

    it("opens at the saved page after a reload, and ignores an unknown or hidden saved page", function()
        local session, ns = boot()
        addTestPages(ns)
        ns.Window.Open("zztestc")
        assert.are.equal("zztestc", ns.Window.Current())
        ns.Window.Close()
        local saved = session:logout()
        assert.are.equal("zztestc", saved.VaultUIDB.global.window.page)

        local second, ns2 = boot(saved)
        addTestPages(ns2)
        ns2.Window.Open()
        assert.are.equal("zztestc", ns2.Window.Current())
        assert.same({}, second:errors())

        for _, page in ipairs({ "nope", "zztestb" }) do
            saved.VaultUIDB.global.window.page = page
            local third, ns3 = boot(saved)
            addTestPages(ns3)
            local fallback = isRegistered(ns3, "appearance") and "appearance" or ns3.Window.Pages()[1].id
            ns3.Window.Open()
            assert.are.equal(fallback, ns3.Window.Current(), page)
            assert.same({}, third:errors())
        end
    end)

    it("lists the settings pages in order, and the developer pages only in developer mode", function()
        local session, ns = boot()
        addTestPages(ns)
        ns.Window.Open()
        local values = navValues(ns)
        assert.is_true(indexOf(values, "zztesta") < indexOf(values, "zztestc"))
        assert.is_nil(indexOf(values, "zztestb"))
        assert.is_nil(indexOf(values, "#Developer"))
        local orders = {}
        for _, value in ipairs(values) do
            for _, spec in ipairs(ns.Window.Pages()) do
                if spec.id == value then
                    orders[#orders + 1] = spec.order
                end
            end
        end
        for i = 2, #orders do
            assert.is_true(orders[i - 1] <= orders[i], "settings pages by order")
        end

        ns.Window.SetDeveloperMode(true)
        values = navValues(ns)
        local heading = indexOf(values, "#Developer")
        assert.is_not_nil(heading)
        assert.is_true(indexOf(values, "zztestc") < heading)
        assert.is_true(heading < indexOf(values, "zztestb"))
        assert.same({}, session:errors())
    end)

    it("shows a page when its navigation item is clicked", function()
        local session, ns = boot()
        local log = addTestPages(ns)
        ns.Window.Open("zztesta")
        click(session, trigger(ns.Window.Navigation(), "zztestc"))
        assert.are.equal("zztestc", ns.Window.Current())
        assert.are.equal(1, count(log, "build:zztestc"))
        assert.is_true(ns.Window.Page("zztestc").frame:IsShown())
        assert.is_false(ns.Window.Page("zztesta").frame:IsShown())
    end)

    it("saves developer mode across a reload, updates the navigation, and leaves a developer page", function()
        local session, ns = boot()
        addTestPages(ns)
        assert.is_false(ns.Window.DeveloperMode(), "off by default")
        ns.Window.SetDeveloperMode(true)
        assert.is_true(ns.DB.Global().developerMode)
        local saved = session:logout()

        local second, ns2 = boot(saved)
        addTestPages(ns2)
        assert.is_true(ns2.Window.DeveloperMode())
        ns2.Window.Open("zztestb")
        assert.are.equal("zztestb", ns2.Window.Current())
        ns2.Window.SetDeveloperMode(false)
        assert.is_nil(ns2.DB.Global().developerMode, "off removes the key")
        assert.is_nil(indexOf(navValues(ns2), "zztestb"))
        if isRegistered(ns2, "about") then
            assert.are.equal("about", ns2.Window.Current())
        else
            assert.are_not.equal("zztestb", ns2.Window.Current())
        end
        assert.is_false(ns2.Window.Page("zztestb").frame:IsShown())
        assert.same({}, second:errors())
    end)

    it("refuses a developer page while developer mode is off, until another page shows", function()
        local session, ns, VCL = boot()
        addTestPages(ns)
        assert.is_true(VCL.HasCommand("vaultui.openWindow"))
        assert.is_true(VCL.RunCommand("vaultui.openWindow", { page = "zztestb" }))
        assert.is_true(ns.Window.IsShown())
        assert.are.equal("zztestb", ns.Window.Refused())
        assert.are_not.equal("zztestb", ns.Window.Current())
        if isRegistered(ns, "about") then
            assert.are.equal("about", ns.Window.Current())
        end
        ns.Window.ShowPage("zztesta")
        assert.is_nil(ns.Window.Refused())

        ns.Window.Open("zztestb")
        assert.are.equal("zztestb", ns.Window.Refused())
        ns.Window.SetDeveloperMode(true)
        assert.is_nil(ns.Window.Refused(), "developer mode clears it")
        assert.same({}, session:errors())
    end)

    it("vaultui.openWindow opens at args.page, ignores unknown pages and never closes", function()
        local session, ns, VCL = boot()
        addTestPages(ns)
        local results = { VCL.RunCommand("vaultui.openWindow", { page = "zztestc" }) }
        assert.same({ true }, results)
        assert.are.equal("zztestc", ns.Window.Current())
        VCL.RunCommand("vaultui.openWindow", { page = "zztestc" })
        assert.is_true(ns.Window.IsShown(), "never closes")
        VCL.RunCommand("vaultui.openWindow", { page = "nope" })
        assert.is_true(ns.Window.IsShown())
        assert.are.equal("zztestc", ns.Window.Current(), "an unknown page opens the saved page")
        VCL.RunCommand("vaultui.openWindow", { page = 5 })
        VCL.RunCommand("vaultui.openWindow")
        assert.are.equal("zztestc", ns.Window.Current())
        ns.Window.Close()
        VCL.RunCommand("vaultui.openWindow", { page = "zztesta" })
        assert.is_true(ns.Window.IsShown())
        assert.are.equal("zztesta", ns.Window.Current())
        assert.same({}, session:errors())
    end)

    it("builds a page once and refreshes it on each show; hide runs when it leaves", function()
        local session, ns = boot()
        local log = addTestPages(ns)
        ns.Window.Open("zztesta")
        ns.Window.ShowPage("zztestc")
        ns.Window.ShowPage("zztesta")
        assert.are.equal(1, count(log, "build:zztesta"))
        assert.are.equal(2, count(log, "refresh:zztesta"))
        assert.are.equal(1, count(log, "hide:zztesta"))
        ns.Window.Close()
        assert.are.equal(2, count(log, "hide:zztesta"), "closing hides the current page")
        ns.Window.Open()
        assert.are.equal(3, count(log, "refresh:zztesta"))
        assert.are.equal(1, count(log, "build:zztesta"))
        local page = ns.Window.Page("zztesta")
        assert.is_true(page.built)
        assert.is_false(page.failed)
        assert.is_true(page.state.built)
        assert.are.equal(ns.WindowKit, page.kit)
        assert.are.equal(page.body:GetContent(), page.content)
        assert.are.equal(32, page.controls:GetHeight())
        assert.same({}, session:errors())
    end)

    it("turns the page back on when UIParent hides and shows again, so its hide still runs", function()
        local session, ns = boot()
        local log = addTestPages(ns)
        ns.Window.Open("zztesta")
        local UIParent = session.env.UIParent
        UIParent:Hide()
        assert.are.equal(1, count(log, "hide:zztesta"))
        assert.is_true(ns.Window.IsShown(), "the window itself stays shown")
        UIParent:Show()
        assert.is_true(ns.Window.Page("zztesta").active)
        assert.are.equal(2, count(log, "refresh:zztesta"), "back on, with a refresh")
        ns.Window.ShowPage("zztestc")
        assert.are.equal(2, count(log, "hide:zztesta"), "every refresh is followed by its hide")
        assert.are.equal(1, count(log, "refresh:zztestc"))
        ns.Window.Close()
        ns.Window.Open()
        assert.are.equal(2, count(log, "refresh:zztestc"), "open refreshes once, not twice")
        assert.same({}, session:errors())
    end)

    it("says once per /vui that VaultComponentsLib is too old, with no error, and stays shut", function()
        local session = Harness.new()
        session:load("VaultComponentsLib")
        session.env.LibStub("VaultComponentsLib-1.0").Surface = nil
        session:boot({ "VaultUI" })
        local ns = session.ns.VaultUI
        local before = #session:chat()
        for _ = 1, 12 do
            slash(session, "")
        end
        assert.is_false(ns.Window.IsShown())
        assert.same({}, session:errors())
        local lines = {}
        for i = before + 1, #session:chat() do
            lines[#lines + 1] = session:chat()[i]
        end
        assert.are.equal(12, #lines)
        assert.is_not_nil(string.find(lines[1], "needs VaultComponentsLib contract 0.8 or newer", 1, true))
        assert.is_nil(string.find(lines[12], "could not open", 1, true))
    end)

    -- VaultUI needs library contract 0.8 (Core/Version.lua): the Font Manager and Animation pages,
    -- the Appearance page's Motion section, the Select dropdowns, Escape over an open list, and the colors that mix in OKLCH. A library
    -- missing any one of the 0.8 parts it checks is too old, and the window stays shut.
    for _, path in ipairs({
        "Select",
        "IsPopupOpen",
        "ClosePopups",
        "Color.MixOKLCH",
        "Fonts.Status",
        "Textures.AddPack",
        "BarEffects.Attach",
        "Glow.Start",
        "ReadableGradient",
    }) do
        it("counts a library with no " .. path .. " as too old", function()
            local session = Harness.new()
            session:load("VaultComponentsLib")
            local VCL = session.env.LibStub("VaultComponentsLib-1.0")
            local owner, name = string.match(path, "^(%a+)%.(%a+)$")
            if owner then
                -- A copy, so the library's own table is left as it was.
                local copy = {}
                for k, v in pairs(VCL[owner]) do
                    copy[k] = v
                end
                copy[name] = nil
                VCL[owner] = copy
            else
                VCL[path] = nil
            end
            session:boot({ "VaultUI" })
            local ns = session.ns.VaultUI
            assert.are.equal("0.8", ns.VCL_CONTRACT)
            assert.are.equal(tostring(VCL.VERSION), ns.VCL_TOO_OLD)
            slash(session, "")
            assert.is_false(ns.Window.IsShown())
            assert.same({}, session:errors())
        end)
    end

    it("counts the library it ships with as new enough", function()
        local _, ns = boot()
        assert.are.equal("0.8", ns.VCL_CONTRACT)
        assert.is_nil(ns.VCL_TOO_OLD)
    end)

    it("ShowPage while the window is closed waits for the window to open before build or refresh", function()
        local session, ns = boot()
        local log = addTestPages(ns)
        ns.Window.Open("zztesta")
        ns.Window.Close()
        local refreshes = count(log, "refresh:zztesta")
        ns.Window.ShowPage("zztestc")
        assert.are.equal("zztestc", ns.Window.Current())
        assert.are.equal(0, count(log, "build:zztestc"), "not built while closed")
        assert.are.equal(refreshes, count(log, "refresh:zztesta"))
        ns.Window.Open()
        assert.are.equal("zztestc", ns.Window.Current())
        assert.are.equal(1, count(log, "build:zztestc"))
        assert.are.equal(1, count(log, "refresh:zztestc"))
        ns.Window.Close()
        assert.are.equal(1, count(log, "hide:zztestc"), "every refresh is followed by its hide")
        assert.same({}, session:errors())
    end)

    it("shows the failure text when a page's build raises, and keeps working", function()
        local session, ns = boot()
        addTestPages(ns)
        local builds = 0
        ns.Window.AddPage({
            id = "zzbroken",
            title = "Broken",
            group = "settings",
            order = 9100,
            build = function()
                builds = builds + 1
                error("broken page")
            end,
        })
        ns.Window.Open("zzbroken")
        local page = ns.Window.Page("zzbroken")
        assert.is_true(page.failed)
        assert.are.equal("This page failed to load. Lightning Bug has the details.", page.failure:GetText())
        assert.are.equal(1, #session:errors())
        assert.matches("broken page", tostring(session:errors()[1]))
        ns.Window.ShowPage("zztesta")
        assert.are.equal("zztesta", ns.Window.Current())
        ns.Window.ShowPage("zzbroken")
        assert.are.equal(1, builds, "not built again until /reload")
        assert.is_true(ns.Window.IsShown())
    end)

    it("refuses bad page specs", function()
        local _, ns = boot()
        addTestPages(ns)
        local function build() end
        assert.has_error(function()
            ns.Window.AddPage({ group = "settings", build = build })
        end)
        assert.has_error(function()
            ns.Window.AddPage({ id = "zzx", group = "settings" })
        end)
        assert.has_error(function()
            ns.Window.AddPage({ id = "zzx", group = "other", build = build })
        end)
        assert.has_error(function()
            ns.Window.AddPage({ id = "zztesta", group = "settings", build = build })
        end)
        assert.has_error(function()
            ns.Window.AddPage({ id = "Zz-x", group = "settings", build = build })
        end)
    end)

    it("adds a page registered after the window is built to the navigation", function()
        local _, ns = boot()
        addTestPages(ns)
        ns.Window.Open("zztesta")
        ns.Window.AddPage({ id = "zzlate", group = "settings", order = 9500, build = function() end })
        assert.is_not_nil(indexOf(navValues(ns), "zzlate"))
        assert.are.equal("zztesta", ns.Window.Navigation():GetValue())
    end)

    it("saves the position on drag stop, which survives a reload", function()
        local session, ns = boot()
        addTestPages(ns)
        ns.Window.Open()
        local frame = ns.Window.Frame()
        local titleBar = ns.Window.ThemeBar().mode:GetParent()
        assert.same({ "LeftButton" }, titleBar._drag)
        session:script(titleBar, "OnDragStart")
        assert.is_true(frame._moving)
        -- The player moved it 100 right and 50 up.
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", session.env.UIParent, "CENTER", 100, 50)
        session:script(titleBar, "OnDragStop")
        assert.is_false(frame._moving)
        local window = ns.DB.Global().window
        assert.are.equal("TOPLEFT", window.point)
        assert.are.equal("BOTTOMLEFT", window.relativePoint)
        assert.are.equal(620, window.x)
        assert.are.equal(880, window.y)
        local point, relativeTo, relativePoint, x, y = frame:GetPoint(1)
        assert.same(
            { "TOPLEFT", session.env.UIParent, "BOTTOMLEFT", 620, 880 },
            { point, relativeTo, relativePoint, x, y }
        )
        ns.Window.Close()
        local saved = session:logout()

        local second, ns2 = boot(saved)
        addTestPages(ns2)
        ns2.Window.Open()
        assert.are.equal(620, ns2.Window.Frame():GetLeft())
        assert.are.equal(880, ns2.Window.Frame():GetTop())
        assert.same({}, second:errors())
    end)

    it("centres the window when the saved position is invalid", function()
        local cases = {
            { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = 5000, y = 10 },
            { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = 10, y = -1 },
            { point = "CENTER", relativePoint = "BOTTOMLEFT", x = 10, y = 10 },
            { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = "10", y = 10 },
        }
        for _, window in ipairs(cases) do
            local session, ns = boot({ VaultUIDB = { schema = 1, global = { window = window } } })
            ns.Window.Open()
            assert.are.equal("CENTER", (ns.Window.Frame():GetPoint(1)))
            assert.same({}, session:errors())
        end
    end)

    it("ResetPosition forgets x and y and centres the window", function()
        local session, ns = boot({
            VaultUIDB = {
                schema = 1,
                global = { window = { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = 10, y = 600, page = "x" } },
            },
        })
        ns.Window.Open()
        assert.are.equal("TOPLEFT", (ns.Window.Frame():GetPoint(1)))
        ns.Window.ResetPosition()
        assert.are.equal("CENTER", (ns.Window.Frame():GetPoint(1)))
        local window = ns.DB.Global().window
        assert.is_nil(window.x)
        assert.is_nil(window.y)
        assert.same({}, session:errors())
    end)

    it("the close icon hides the window", function()
        local session, ns = boot()
        ns.Window.Open()
        local close = ns.Window.CloseButton()
        assert.are.equal("x", close:GetIcon())
        assert.are.equal("Close", close:GetLabel())
        -- outline-neutral, not ghost, since the title bar became an accent gradient (2026-12-19):
        -- ghost's resting icon is $foreground on a transparent face, unreadable on some accents.
        assert.are.equal("outline-neutral", close:GetProp("variant"))
        click(session, close)
        assert.is_false(ns.Window.IsShown())
        assert.same({}, session:errors())
    end)

    it("opens in combat", function()
        local session, ns = boot()
        addTestPages(ns)
        session:setCombat(true)
        slash(session, "")
        assert.is_true(ns.Window.IsShown())
        ns.Window.ShowPage("zztestc")
        assert.are.equal("zztestc", ns.Window.Current())
        assert.same({}, session:errors())
    end)

    it("creates no new globals", function()
        local session = Harness.new()
        session:load("VaultComponentsLib")
        local before = {}
        for key in pairs(session.env) do
            before[key] = true
        end
        session:load("VaultUI")
        session:fire("PLAYER_LOGIN")
        session:flush()
        session.ns.VaultUI.Window.Open()
        session.ns.VaultUI.Window.Close()
        -- The two LibDBIcon names come from the embedded library, not from our code (ADR-0091).
        local allowed = {
            VaultUI = true,
            VaultUIDB = true,
            SLASH_VAULTUI1 = true,
            LibDBIcon10_VaultUI = true,
            LibDBIconTooltip = true,
        }
        for key in pairs(session.env) do
            if not before[key] then
                assert.is_true(allowed[key] == true, "new global " .. tostring(key))
            end
        end
    end)
end)

-- ADR-0088: the Motion page's setting moved to Appearance and its examples to the Animation
-- developer page. Old ids keep working through Core/Window.lua's one alias table, used by Open,
-- ShowPage, ShowSection, Toggle, vaultui.openWindow and the saved page; AddPage refuses an id that
-- is an old page id. The Appearance page's old example sections have no alias.
describe("old page and section ids", function()
    -- The section the page was last scrolled to by a link or an open, or nil.
    local function pinned(ns, id)
        local page = ns.Window.Page(id)
        return page and page.pin and page.pin.section or nil
    end

    it("Window.Resolve maps the old ids and leaves every other id alone", function()
        local _, ns = boot()
        local R = ns.Window.Resolve
        assert.same({ "appearance", "motion" }, { R("motion") })
        assert.same({ "animation", "glows" }, { R("motion#glows") })
        assert.same({ "animation", "bars" }, { R("motion", "bars") })
        assert.same({ "animation", "presets" }, { R("motion#presets") })
        assert.same({ "animation", "bar-textures" }, { R("motion#bar-textures") })
        -- An old page with a section it never had: the new page, that section (which opens it alone).
        assert.same({ "appearance", "nope" }, { R("motion#nope") })
        assert.same({ "appearance", "buttons" }, { R("appearance#buttons") })
        assert.same({ "fonts" }, { R("fonts") })
        assert.same({ "fonts", "use" }, { R("fonts", "use") })
        assert.is_nil((R(nil)))
        assert.is_nil((R(5)))
    end)

    it('Open("motion") shows Appearance at its Motion section', function()
        local session, ns = boot()
        ns.Window.Open("motion")
        assert.are.equal("appearance", ns.Window.Current())
        assert.are.equal("motion", pinned(ns, "appearance"))
        assert.are.equal("appearance", session.env.VaultUIDB.global.window.page, "the new id is saved")
        assert.same({}, session:errors())
    end)

    it('vaultui.openWindow with page "motion" does the same', function()
        local session, ns, VCL = boot()
        assert.is_true(VCL.RunCommand("vaultui.openWindow", { page = "motion" }))
        assert.are.equal("appearance", ns.Window.Current())
        assert.are.equal("motion", pinned(ns, "appearance"))
        assert.same({}, session:errors())
    end)

    it("motion#glows opens animation#glows in developer mode, else About refusing animation", function()
        local session, ns, VCL = boot()
        ns.Window.Open("motion#glows")
        assert.are.equal("about", ns.Window.Current())
        assert.are.equal("animation", ns.Window.Refused())
        ns.Window.Close()
        ns.Window.SetDeveloperMode(true)
        VCL.RunCommand("vaultui.openWindow", { page = "motion", section = "glows" })
        assert.are.equal("animation", ns.Window.Current())
        assert.are.equal("glows", pinned(ns, "animation"))
        ns.Window.ShowSection("motion", "bars")
        assert.are.equal("bars", pinned(ns, "animation"))
        ns.Window.ShowPage("motion")
        assert.are.equal("appearance", ns.Window.Current())
        assert.are.equal("motion", pinned(ns, "appearance"))
        assert.same({}, session:errors())
    end)

    it('a saved page "motion" reopens at Appearance after a reload', function()
        local session = boot()
        local saved = session:logout()
        saved.VaultUIDB.global.window = { page = "motion" }
        local second, ns2 = boot(saved)
        ns2.Window.Open()
        assert.are.equal("appearance", ns2.Window.Current())
        assert.same({}, second:errors())
    end)

    it('Toggle("motion") closes the window while Appearance is current', function()
        local session, ns = boot()
        ns.Window.Open("appearance")
        assert.is_false(ns.Window.Toggle("motion"))
        assert.is_false(ns.Window.IsShown())
        assert.is_true(ns.Window.Toggle("motion"))
        assert.are.equal("appearance", ns.Window.Current())
        assert.same({}, session:errors())
    end)

    it("AddPage refuses an old page id", function()
        local _, ns = boot()
        local ok, err = pcall(ns.Window.AddPage, {
            id = "motion",
            title = "Motion",
            group = "settings",
            order = 9001,
            build = function() end,
        })
        assert.is_false(ok)
        assert.truthy(string.find(tostring(err), "old id", 1, true))
    end)

    it("appearance#buttons, a removed section, opens Appearance at the top", function()
        local session, ns = boot()
        for _, section in ipairs({ "buttons", "sizes", "text", "surfaces" }) do
            ns.Window.Open("appearance#" .. section)
            assert.are.equal("appearance", ns.Window.Current(), section)
            assert.is_nil(pinned(ns, "appearance"), section)
            assert.are.equal(0, ns.Window.Page("appearance").body:GetScroll(), section)
            ns.Window.Close()
        end
        assert.same({}, session:errors())
    end)
end)

describe("the theme bar", function()
    -- The owner's request of 2026-12-19: the "Choose colors" swatch in the header was not needed;
    -- Appearance is the sidebar's first item. The theme bar keeps only the mode Switch.
    it("has only the mode switch: no accent swatch and no previous or next arrows", function()
        local session, ns = boot()
        ns.Window.Open()
        local bar = ns.Window.ThemeBar()
        local keys = {}
        for key in pairs(bar) do
            keys[#keys + 1] = key
        end
        table.sort(keys)
        assert.same({ "mode" }, keys)
        assert.is_nil(bar.swatch)
        assert.is_nil(ns.WindowKit.StepFamily)
        assert.is_nil(ns.WindowKit.SwatchButton, "the swatch button helper is gone with its only user")
        local titleBar = bar.mode:GetParent()
        assert.are.equal(titleBar:GetFrameLevel() + 2, bar.mode:GetFrameLevel())
        -- Nothing but the title, the version, the mode and the close icon on the title bar.
        local buttons = 0
        for _, child in ipairs({ titleBar:GetChildren() }) do
            if child.GetObjectType and child:GetObjectType() == "Button" and not child.vcl then
                buttons = buttons + 1
            end
        end
        assert.are.equal(0, buttons, "no plain Button (the old swatch) on the title bar")
        assert.same({}, session:errors())
    end)

    it("keeps the remaining controls centred on the title bar, at the right edge", function()
        local session, ns = boot()
        ns.Window.Open()
        local mode = ns.Window.ThemeBar().mode
        local close = ns.Window.CloseButton()
        local titleBar = mode:GetParent()
        assert.are.equal(titleBar, close:GetParent())
        assert.same({ "RIGHT", titleBar, "RIGHT", -9, 0 }, { close:GetPoint(1) })
        assert.same({ "RIGHT", close, "LEFT", -16, 0 }, { mode:GetPoint(1) })
        -- Both vertically centred: RIGHT to RIGHT (and to LEFT) with no vertical offset puts
        -- each one's middle on the bar's middle (the stubs measure only frames on UIParent).
        assert.are.equal(1, close:GetNumPoints())
        assert.are.equal(1, mode:GetNumPoints())
        -- Appearance is still one click away: the sidebar's first item.
        local items = ns.Window.Navigation():GetProp("items")
        assert.are.equal("appearance", items[1].value)
        assert.same({}, session:errors())
    end)

    -- The owner's feedback of 2026-12-19: the Dark and Light tabs were unreadable on the title bar;
    -- vanishs-vault's mode toggle replaces them. The library's icon Switch: the secondary well, the
    -- 21-unit size, a sun when light and a moon when dark (checked is dark).
    it("the mode is the library's icon switch: secondary, lg, sun and moon, checked when dark", function()
        local session, ns = boot()
        ns.Modules.Style.Set("mode", "dark")
        ns.Window.Open()
        local bar = ns.Window.ThemeBar()
        local mode = bar.mode
        assert.are.equal("Switch", mode.vcl.component)
        assert.are.equal("lg", mode:GetProp("size"))
        assert.are.equal("secondary", mode:GetProp("tone"))
        assert.are.equal("moon", mode:GetProp("onIcon"))
        assert.are.equal("sun", mode:GetProp("offIcon"))
        assert.is_nil(mode:GetProp("label"), "no visible label on the title bar")
        assert.are.equal(21, mode:GetHeight())
        assert.is_true(mode:GetChecked())
        -- Vertically centred on the title bar, next to the close icon (itself centred).
        local close = ns.Window.CloseButton()
        assert.same({ "RIGHT", close, "LEFT", -16, 0 }, { mode:GetPoint(1) })
        assert.same({ "RIGHT", mode:GetParent(), "RIGHT", -9, 0 }, { close:GetPoint(1) })
        assert.are.equal(mode:GetParent(), close:GetParent())
        assert.is_nil(mode.vcl.triggers, "no tabs any more")
        assert.same({}, session:errors())
    end)

    it("the mode switch sets the mode, and Refresh reads the mode again", function()
        local session, ns, VCL = boot()
        ns.Modules.Style.Set("mode", "dark")
        ns.Window.Open()
        local mode = ns.Window.ThemeBar().mode
        assert.is_true(mode:GetChecked())
        click(session, mode)
        assert.are.equal("light", VCL.GetMode())
        assert.are.equal("light", ns.Modules.Style.Get("mode"))
        assert.is_false(mode:GetChecked())
        click(session, mode)
        assert.are.equal("dark", VCL.GetMode())
        assert.are.equal("dark", ns.Modules.Style.Get("mode"))
        VCL.SetMode("light")
        ns.Window.Refresh()
        assert.is_false(mode:GetChecked())
        VCL.SetMode("dark")
        ns.Window.Refresh()
        assert.is_true(mode:GetChecked())
        assert.same({}, session:errors())
    end)

    it("disables the mode switch while the Style module is off", function()
        local session, ns = boot()
        ns.Window.Open("about")
        local bar = ns.Window.ThemeBar()
        assert.is_false(bar.mode:IsDisabled())
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        assert.is_true(bar.mode:IsDisabled())
        assert.same({}, session:errors())
    end)

    it("a successful /vui accent refreshes the current page", function()
        local session, ns = boot()
        local log = addTestPages(ns)
        ns.Window.Open("zztesta")
        local before = count(log, "refresh:zztesta")
        slash(session, "accent forest")
        assert.are.equal(before + 1, count(log, "refresh:zztesta"))
        slash(session, "accent zinc-is-no-color")
        assert.are.equal(before + 1, count(log, "refresh:zztesta"), "a failed change does not")
        slash(session, "surface forest")
        assert.are.equal(before + 2, count(log, "refresh:zztesta"))
        assert.same({}, session:errors())
    end)
end)

describe("WindowKit", function()
    it("formats numbers without trailing zeros", function()
        local _, ns = boot()
        local Kit = ns.WindowKit
        assert.are.equal("1.5", Kit.Format(1.5, 2))
        assert.are.equal("2", Kit.Format(2.0, 2))
        assert.are.equal("0.33", Kit.Format(1 / 3, 2))
        assert.are.equal("10", Kit.Format(10, 0))
    end)

    it("stacks, grids, control rows and pools", function()
        local session, ns = boot()
        local Kit = ns.WindowKit
        local parent = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        local stack = Kit.Stack(parent, { width = 200 })
        local a = session.env.CreateFrame("Frame", nil, parent)
        a:SetSize(10, 20)
        local b = session.env.CreateFrame("Frame", nil, parent)
        b:SetSize(10, 30)
        stack:Add(a)
        stack:Add(b)
        assert.are.equal(58, stack:Extent())
        local _, _, _, _, y = b:GetPoint(1)
        assert.are.equal(-28, y)
        stack:Reset()
        assert.are.equal(0, stack:Extent())

        local grid = Kit.Grid(parent, { columns = 2, cellWidth = 50, cellHeight = 20, gap = 4 })
        for _ = 1, 3 do
            grid:Add(session.env.CreateFrame("Frame", nil, parent))
        end
        assert.are.equal(44, grid:Extent())

        local controls = session.env.CreateFrame("Frame", nil, parent)
        local row = Kit.ControlRow(controls, 2, "Label")
        local c = session.env.CreateFrame("Frame", nil, controls)
        c:SetSize(40, 20)
        row:Add(c)
        local point, _, _, x, cy = c:GetPoint(1)
        assert.same({ "LEFT", 104, -58 }, { point, x, cy })

        local made = 0
        local pool = Kit.Pool(function()
            made = made + 1
            return session.env.CreateFrame("Frame", nil, parent)
        end)
        local first = pool:Acquire()
        pool:Acquire()
        pool:ReleaseAll()
        assert.is_false(first:IsShown())
        pool:Acquire()
        pool:Acquire()
        assert.are.equal(2, made)

        local swatch = Kit.Swatch(parent, "$primary", 16, 16)
        swatch:SetColor("forest-50")
        assert.are.equal("forest-50", swatch:GetProp("parts").root.bg)
        swatch:SetFrameColor("$ring")
        assert.same({ bg = "forest-50", frame = { width = "DEFAULT", color = "$ring" } }, swatch:GetProp("parts").root)
        swatch:SetColor("amber-50")
        assert.are.equal("$ring", swatch:GetProp("parts").root.frame.color, "a new fill keeps the frame")
        swatch:SetFrameColor(nil)
        assert.same({ bg = "amber-50" }, swatch:GetProp("parts").root)
        local variants = {}
        for _, v in ipairs(Kit.BUTTON_VARIANTS) do
            variants[#variants + 1] = v.value
            assert.are.equal("string", type(v.label))
            assert.are.equal("string", type(v.short))
        end
        assert.same({
            "default",
            "secondary",
            "tertiary",
            "success",
            "info",
            "warning",
            "destructive",
            "outline",
            "outline-primary",
            "outline-secondary",
            "outline-tertiary",
            "outline-neutral",
            "neutral",
            "ghost",
            "link",
        }, variants)
        local texture = Kit.Texture(parent, 10, 10)
        assert.is_not_nil(texture:GetTexture())
        assert.same({}, session:errors())
    end)
end)

-- The navigation's group headings ("Developer"): larger than a tab label, in the display font,
-- plain words in $foreground on the sidebar's $background (the owner's request of 2026-12-20:
-- "Remove the gradient from the headings. White/Black should do fine"). The gradient Separator
-- under the heading stays (window_gradients_spec.lua).
describe("the navigation's group headings", function()
    local FREDOKA_SEMIBOLD = "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\Fredoka\\Fredoka-SemiBold.ttf"

    local function devHeading(ns)
        local nav = ns.Window.Navigation()
        for _, item in ipairs(nav:GetProp("items")) do
            if item.heading then
                return item, nav.vcl.headings[1]
            end
        end
        return nil
    end

    local function tokens(VCL)
        return VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Tabs", {}).tokens
    end

    local function close(a, b)
        for i = 1, 3 do
            if math.abs(a[i] - b[i]) > 1.5 / 255 then
                return false
            end
        end
        return true
    end

    it("draws the heading larger than a tab label, in the display font (Fredoka SemiBold)", function()
        local session, ns = boot()
        addTestPages(ns)
        ns.Window.Open()
        ns.Window.SetDeveloperMode(true)
        session:flush()
        local _, heading = devHeading(ns)
        assert.is_not_nil(heading)
        local font, headingSize = heading:GetFont()
        local _, labelSize = trigger(ns.Window.Navigation(), "zztesta").vcl.label:GetFont()
        assert.is_true(headingSize > labelSize, headingSize .. " > " .. labelSize)
        assert.are.equal(FREDOKA_SEMIBOLD, font)
        assert.same({}, session:errors())
    end)

    it("shows the plain words in $foreground, 4.5:1 on $background, in both modes", function()
        local session, ns, VCL = boot()
        addTestPages(ns)
        ns.Window.Open()
        ns.Window.SetDeveloperMode(true)
        for _, mode in ipairs({ "light", "dark" }) do
            ns.Modules.Style.Set("mode", mode)
            ns.Window.Refresh()
            session:flush()
            local item, heading = devHeading(ns)
            assert.are.equal("Developer", item.heading, mode)
            assert.are.equal("Developer", heading:GetText(), mode)
            assert.is_nil(string.find(heading:GetText(), "|c", 1, true), "no color escapes " .. mode)
            local t = tokens(VCL)
            local fr, fg, fb = VCL.Color.Resolve("$foreground", t)
            local br, bg, bb = VCL.Color.Resolve("$background", t)
            assert.is_true(close({ heading:GetTextColor() }, { fr, fg, fb }), "$foreground " .. mode)
            local c = VCL.Color.Contrast(fr, fg, fb, br, bg, bb)
            assert.is_true(c >= 4.5, mode .. " " .. c .. ":1")
        end
        assert.same({}, session:errors())
    end)

    it("does not build gradient text for it", function()
        local session, ns, VCL = boot()
        local gradient = VCL.GradientText
        local calls = 0
        VCL.GradientText = function(...)
            calls = calls + 1
            return gradient(...)
        end
        addTestPages(ns)
        ns.Window.Open()
        ns.Window.SetDeveloperMode(true)
        ns.Window.Refresh()
        VCL.GradientText = gradient
        assert.are.equal(0, calls)
        assert.are.equal("Developer", devHeading(ns).heading)
        assert.same({}, session:errors())
    end)
end)

-- The owner's feedback of 2026-12-19 made every heading the size of the Developer heading, and
-- that of 2026-12-20 made them plain: "Remove the gradient from the headings. White/Black should
-- do fine. With the gradient dividers the gradient text is just too much." Every page title,
-- section title and other page heading is the library's heading Text (variant "heading": xl, the
-- display font) in $foreground, measured against the $card body it sits on, with its gradient
-- divider. The title bar's "VaultUI" is in the display font too (the owner's request of
-- 2026-12-20: "The AddOn Title in the header should be using Fredoka"), in the band's text color.
describe("headings", function()
    local CORE = "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\"
    local FREDOKA_SEMIBOLD = CORE .. "Fredoka\\Fredoka-SemiBold.ttf"
    local NEXT = CORE .. "AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Regular.ttf"

    local function close(a, b)
        for i = 1, 3 do
            if math.abs(a[i] - b[i]) > 1.5 / 255 then
                return false
            end
        end
        return true
    end

    local function foregroundOn(VCL, surface)
        local t = VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Text", {}).tokens
        local fr, fg, fb = VCL.Color.Resolve("$foreground", t)
        local sr, sg, sb = VCL.Color.Resolve(surface, t)
        return { fr, fg, fb }, VCL.Color.Contrast(fr, fg, fb, sr, sg, sb)
    end

    it("draws each page title as a plain $foreground heading on the $card body, in both modes", function()
        local session, ns, VCL = boot()
        addTestPages(ns)
        ns.Window.Open("zztesta")
        local page = ns.Window.Page("zztesta")
        local title = page.title
        assert.is_not_nil(title)
        assert.are.equal("heading", title:GetProp("variant"))
        assert.are.equal("$card", title:GetProp("on"))
        assert.is_nil(title:GetProp("size"), "the variant's xl")
        for _, mode in ipairs({ "light", "dark" }) do
            ns.Modules.Style.Set("mode", mode)
            ns.Window.Refresh()
            session:flush()
            assert.are.equal("Test zztesta", title:GetPlainText())
            assert.are.equal("Test zztesta", title:GetText(), "plain words " .. mode)
            assert.is_nil(string.find(title:GetText(), "|c", 1, true), "no color escapes " .. mode)
            local want, contrast = foregroundOn(VCL, "$card")
            assert.is_true(close({ title:GetTextColor() }, want), "$foreground " .. mode)
            assert.is_true(contrast >= 4.5, mode .. " " .. contrast .. ":1 on $card")
            assert.are.equal(FREDOKA_SEMIBOLD, (title:GetFont()), mode)
            assert.is_true(title:GetDivider():IsShown(), "the gradient divider stays " .. mode)
        end
        assert.same({}, session:errors())
    end)

    it("draws the window title in the display font (Fredoka SemiBold), its version in sans", function()
        local session, ns = boot()
        ns.Window.Open()
        session:flush()
        local chrome = ns.Window.Chrome()
        assert.are_not.equal("heading", chrome.title:GetProp("variant"), "not a heading: no divider")
        assert.are.equal("VaultUI", chrome.title:GetText())
        assert.are.equal("display", chrome.title:GetProp("parts").text.font)
        assert.are.equal(FREDOKA_SEMIBOLD, (chrome.title:GetFont()))
        assert.are.equal(NEXT, (chrome.version:GetFont()))
        local _, size = chrome.title:GetFont()
        local _, versionSize = chrome.version:GetFont()
        assert.is_true(size > versionSize, "xl over the sm version")
        -- Amber's band takes dark text: the band repaints the title's color and keeps the font.
        local before = { chrome.title:GetTextColor() }
        assert.is_true(ns.Modules.Style.Set("accent", "amber"))
        ns.Window.Refresh()
        session:flush()
        assert.is_false(close({ chrome.title:GetTextColor() }, before), "the band's text color moved")
        assert.are.equal("display", chrome.title:GetProp("parts").text.font)
        assert.are.equal(FREDOKA_SEMIBOLD, (chrome.title:GetFont()))
        assert.are.equal(NEXT, (chrome.version:GetFont()))
        assert.is_nil(chrome.version:GetProp("parts").text.font)
        assert.same({}, session:errors())
    end)

    it("Kit.Section and Kit.Heading draw plain headings on $card unless told otherwise", function()
        local session, ns, VCL = boot()
        local Kit = ns.WindowKit
        local parent = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        local stack = Kit.Stack(parent, { width = 300 })
        local heading, caption = Kit.Section(stack, "Buttons", "A caption.")
        assert.are.equal("heading", heading:GetProp("variant"))
        assert.are.equal("$card", heading:GetProp("on"))
        assert.are.equal("Buttons", heading:GetPlainText())
        assert.are.equal("muted", caption:GetProp("tone"))
        local _, size = heading:GetFont()
        local plain = Kit.Label(parent, "x")
        local _, labelSize = plain:GetFont()
        assert.is_true(size > labelSize, "xl, larger than body text")
        local second = Kit.Section(stack, "Sizes", nil, nil, "$background")
        assert.are.equal("$background", second:GetProp("on"))
        local own = Kit.Heading(parent, "Own")
        assert.are.equal("heading", own:GetProp("variant"))
        assert.are.equal("$card", own:GetProp("on"))
        assert.are.equal("$popover", Kit.Heading(parent, "On popover", "$popover"):GetProp("on"))
        session:flush()
        for _, widget in ipairs({ heading, second, own }) do
            assert.are.equal(widget:GetPlainText(), widget:GetText(), "plain words")
            assert.is_true(close({ widget:GetTextColor() }, (foregroundOn(VCL, "$card"))))
        end
        assert.same({}, session:errors())
    end)

    -- Kit.Heading turns the gradient off itself, so it is plain under any global style, the
    -- library's Base (the Style module off) included.
    it("Kit.Heading is plain even when the Style module is off", function()
        local session, ns, VCL = boot()
        ns.Kernel.Disable("Style", "test")
        assert.are_not.equal("VaultUI", VCL.GetGlobalStyle())
        local parent = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        local heading = ns.WindowKit.Heading(parent, "Plain")
        session:flush()
        assert.are.equal("Plain", heading:GetText())
        assert.is_true(close({ heading:GetTextColor() }, (foregroundOn(VCL, "$card"))))
        assert.is_true(heading:GetDivider():IsShown(), "the divider stays")
        -- The library's own heading variant keeps its gradient under Base.
        local base = VCL.Text(parent, { text = "Base", variant = "heading" })
        session:flush()
        assert.is_not_nil(string.find(base:GetText(), "|cff", 1, true))
        assert.same({}, session:errors())
    end)

    -- Records every Text the pages create, then checks none of them is an old plain heading (size
    -- lg or xl without the heading variant). The type samples on Components (one Text per size,
    -- to show the sizes) are not headings and are left out.
    it("every page shows its headings as heading Texts, in $foreground with no color escapes", function()
        local session, ns, VCL = boot()
        ns.Window.SetDeveloperMode(true)
        local made = {}
        local text = VCL.Text
        VCL.Text = function(parent, props)
            local widget = text(parent, props)
            made[#made + 1] = { widget = widget, props = props or {} }
            return widget
        end
        ns.Window.Open()
        local headings = 0
        for _, spec in ipairs(ns.Window.Pages()) do
            ns.Window.ShowPage(spec.id)
        end
        VCL.Text = text
        session:flush()
        local samples = {}
        local components = ns.Window.Page("components")
        if components and components.state.samples then
            for _, sample in pairs(components.state.samples) do
                samples[sample] = true
            end
        end
        local want = foregroundOn(VCL, "$card")
        for _, entry in ipairs(made) do
            local props = entry.props
            local isSample = samples[entry.widget]
            if entry.widget ~= ns.Window.Chrome().title and not isSample then
                assert.is_false(
                    props.size == "lg" or props.size == "xl",
                    "a plain heading: " .. tostring(props.text) .. " (size " .. tostring(props.size) .. ")"
                )
            end
            if props.variant == "heading" then
                headings = headings + 1
                local widget = entry.widget
                assert.are.equal("$card", props.on, tostring(props.text))
                local shown = widget:GetText()
                assert.is_nil(string.find(tostring(shown), "|c", 1, true), "plain: " .. tostring(shown))
                assert.is_true(close({ widget:GetTextColor() }, want), "$foreground: " .. tostring(shown))
            end
        end
        -- Every page title plus the section titles: well over the page count.
        assert.is_true(headings > #ns.Window.Pages() * 2, headings .. " headings")
        assert.same({}, session:errors())
    end)
end)

-- The owner's request of 2026-12-19: the window is a card. A 2-unit frame in the accent ($primary)
-- all round, the title bar on an accent gradient, glowing accent dividers and no navigation
-- divider, the page body one surface step lighter ($card) than the sidebar ($background), and a
-- dark glow (a larger, stronger black shadow) so it floats above the game.
describe("the window as a card", function()
    local HEIGHT, TITLE_HEIGHT, SIDEBAR_WIDTH = 580, 44, 192

    local function surfaceTokens(VCL)
        return VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Surface", {}).tokens
    end

    local function close(a, b, tolerance)
        tolerance = tolerance or 0.01
        return math.abs(a[1] - b[1]) <= tolerance
            and math.abs(a[2] - b[2]) <= tolerance
            and math.abs(a[3] - b[3]) <= tolerance
    end

    local function resolved(VCL, ref)
        local r, g, b, a = VCL.Color.Resolve(ref, surfaceTokens(VCL))
        return { r, g, b, a }
    end

    -- The lowest contrast between `text` and any point of the sRGB blend from `from` to `to`
    -- (the GPU blends SetGradient's corner colors in sRGB).
    local function lowestContrast(VCL, text, from, to)
        local lowest = math.huge
        for i = 0, 32 do
            local k = i / 32
            local r = from[1] + (to[1] - from[1]) * k
            local g = from[2] + (to[2] - from[2]) * k
            local b = from[3] + (to[3] - from[3]) * k
            lowest = math.min(lowest, VCL.Color.Contrast(text[1], text[2], text[3], r, g, b))
        end
        return lowest
    end

    -- The title band's gradient as the painter set it: top, bottom and the orientation. A
    -- VERTICAL SetGradient's min color is the bottom one.
    local function bandColors(ns)
        local band = ns.Window.Chrome().titleBand
        local gradient = band._gradient
        return gradient[3], gradient[2], gradient[1]
    end

    local function step(VCL, ref)
        local r, g, b = VCL.Palette.Get(ref)
        return { r, g, b }
    end

    -- Sets the accent, then refreshes the window as every VaultUI control does after a change.
    local function setAccent(session, ns, value)
        assert.is_true(ns.Modules.Style.Set("accent", value), tostring(value))
        ns.Window.Refresh()
        session:flush()
    end

    it("frames the window 2 units in $primary all round and keeps its xl radius", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local frame = ns.Window.Frame()
        assert.same({ width = { units = 2 }, color = "$primary" }, frame:GetProp("border"))
        local box = frame.vcl.box
        assert.are.equal(2, box.frameWidth)
        assert.is_true(close(box.fill._color, resolved(VCL, "$primary")), "the frame is the accent")
        assert.is_nil(frame:GetProp("radius"), "the window variant's xl radius stays")
        ns.Modules.Style.Set("accent", "forest")
        session:flush()
        assert.is_true(close(box.fill._color, resolved(VCL, "$primary")), "and follows it")
        assert.same({}, session:errors())
    end)

    -- The owner's feedback of 2026-12-19: the band reads too light. Like vanishs-vault's header band
    -- (step 45 at the top to step 25 at the bottom, light text, the same in both themes), in the
    -- accent's own family, never a fixed azure. Light text is step 95 first, then 90 (the owner's
    -- request of 2026-12-19, second round).
    it("paints the title bar top to bottom from the accent family's step 45 to its step 25, in both modes", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local frame = ns.Window.Frame()
        local band = ns.Window.Chrome().titleBand
        assert.is_not_nil(band)
        assert.are.equal(frame, band:GetParent())
        -- The band is the top TITLE_HEIGHT of the window; the inner mask rounds its top corners.
        assert.same({ "TOPLEFT", frame, "TOPLEFT", 0, 0 }, { band:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, HEIGHT - TITLE_HEIGHT }, { band:GetPoint(2) })
        assert.are.equal(1, band:GetNumMaskTextures())
        assert.are.equal(frame.vcl.box.innerMask or frame.vcl.box.mask, band._masks[1])
        for _, family in ipairs({ "azure", "royal", "olive" }) do
            setAccent(session, ns, family)
            for _, mode in ipairs({ "dark", "light" }) do
                ns.Modules.Style.Set("mode", mode)
                session:flush()
                local top, bottom, orientation = bandColors(ns)
                assert.are.equal("VERTICAL", orientation)
                assert.is_true(close(top, step(VCL, family .. "-45")), family .. " " .. mode .. ": top is 45")
                assert.is_true(close(bottom, step(VCL, family .. "-25")), family .. " " .. mode .. ": bottom is 25")
                local lt = VCL.Color.Luminance(top[1], top[2], top[3])
                local lb = VCL.Color.Luminance(bottom[1], bottom[2], bottom[3])
                assert.is_true(lt > lb, "light to dark")
                local chrome = ns.Window.Chrome()
                for _, text in ipairs({ chrome.title, chrome.version }) do
                    assert.is_true(close({ text:GetTextColor() }, step(VCL, family .. "-95")), family .. " text is 95")
                end
            end
        end
        assert.same({}, session:errors())
    end)

    it("follows a hex accent's own family, and a /vui accent change", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        slash(session, "accent cobalt")
        session:flush()
        local top, bottom = bandColors(ns)
        assert.is_true(close(top, step(VCL, "cobalt-45")))
        assert.is_true(close(bottom, step(VCL, "cobalt-25")))
        slash(session, "accent #8040c0")
        session:flush()
        top, bottom = bandColors(ns)
        local s = ns.Window.TitleBand("vaultuiaccent")
        assert.is_true(close(top, step(VCL, "vaultuiaccent-" .. s.top)))
        assert.is_true(close(bottom, step(VCL, "vaultuiaccent-" .. s.bottom)))
        assert.same({}, session:errors())
    end)

    -- Which band and text step each V2 family gets (45 to 25 with light text, else a bright band
    -- with dark text) is pinned in window_gradients_spec.lua, "the title band rule".

    it("keeps the title bar's text at 4.5:1 on every point of the gradient", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local chrome = ns.Window.Chrome()
        local checked = 0
        for _, family in ipairs(VCL.Palette.Families()) do
            setAccent(session, ns, family.name)
            for _, mode in ipairs({ "dark", "light" }) do
                ns.Modules.Style.Set("mode", mode)
                session:flush()
                local top, bottom = bandColors(ns)
                for _, text in ipairs({ chrome.title, chrome.version }) do
                    local c = lowestContrast(VCL, { text:GetTextColor() }, top, bottom)
                    assert.is_true(c >= 4.5, family.name .. " " .. mode .. ": text at " .. c .. ":1")
                end
                checked = checked + 1
            end
        end
        assert.is_true(checked >= 40, "every V2 family in both modes")
        assert.same({}, session:errors())
    end)

    -- A hex accent builds its own family (Style's `vaultui<key>`), so the V2 loop above does not
    -- cover it. Grays and saturated colors at every lightness.
    it("keeps the title bar's text at 4.5:1 on every point of the gradient for hex accents too", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local chrome = ns.Window.Chrome()
        local hexes = {}
        for _, v in ipairs({ "20", "50", "70", "80", "90", "a0", "b0", "c0", "e0", "ff" }) do
            for _, pattern in ipairs({ "%s%s%s", "%s0000", "00%s00", "0000%s", "%s%s00", "00%s%s", "%s00%s" }) do
                hexes[#hexes + 1] = "#" .. string.format(pattern, v, v, v)
            end
        end
        local checked = 0
        for _, hex in ipairs(hexes) do
            setAccent(session, ns, hex)
            for _, mode in ipairs({ "dark", "light" }) do
                ns.Modules.Style.Set("mode", mode)
                session:flush()
                local top, bottom = bandColors(ns)
                for _, text in ipairs({ chrome.title, chrome.version }) do
                    local c = lowestContrast(VCL, { text:GetTextColor() }, top, bottom)
                    assert.is_true(c >= 4.5, hex .. " " .. mode .. ": text at " .. c .. ":1")
                end
                checked = checked + 1
            end
        end
        assert.are.equal(#hexes * 2, checked)
        assert.same({}, session:errors())
    end)

    -- The close icon keeps outline-neutral, an opaque field face with a $foreground glyph. On the
    -- darker band its face can match the band in dark mode (mahogany: 1:1), so what must read
    -- there is the glyph itself; in light mode the light face stands out from the dark band.
    it("keeps the close icon visible on the darker band: its face or its glyph reads at 3:1", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        assert.are.equal("outline-neutral", ns.Window.CloseButton():GetProp("variant"))
        for _, family in ipairs(VCL.Palette.Families()) do
            setAccent(session, ns, family.name)
            for _, mode in ipairs({ "dark", "light" }) do
                ns.Modules.Style.Set("mode", mode)
                session:flush()
                local tokens = VCL.ResolveStyle(VCL.GetGlobalStyle(), "IconButton", {}).tokens
                local top, bottom = bandColors(ns)
                local face = { VCL.Color.Resolve("$field", tokens) }
                local glyph = { VCL.Color.Resolve("$foreground", tokens) }
                local faceReads = lowestContrast(VCL, face, top, bottom)
                local glyphReads = lowestContrast(VCL, glyph, top, bottom)
                assert.is_true(
                    faceReads >= 3 or glyphReads >= 3,
                    family.name .. " " .. mode .. ": face " .. faceReads .. ", glyph " .. glyphReads
                )
                assert.is_true(VCL.Color.Contrast(glyph[1], glyph[2], glyph[3], face[1], face[2], face[3]) >= 4.5)
            end
        end
        assert.same({}, session:errors())
    end)

    it("draws glowing dividers under the title bar and a page band, and none beside the navigation", function()
        local session, ns, VCL = boot()
        addTestPages(ns)
        local made = {}
        local separator = VCL.Separator
        VCL.Separator = function(parent, props)
            local line = separator(parent, props)
            made[#made + 1] = line
            return line
        end
        ns.Window.Open("zztesta")
        VCL.Separator = separator
        local chrome = ns.Window.Chrome()
        local frame = ns.Window.Frame()
        assert.is_not_nil(chrome.titleSeparator)
        assert.are.equal("glow", chrome.titleSeparator:GetProp("variant"))
        assert.same({ "TOPLEFT", frame, "TOPLEFT", 0, -TITLE_HEIGHT }, { chrome.titleSeparator:GetPoint(1) })
        local band = ns.Window.Page("zztesta").separator
        assert.is_not_nil(band, "the test page has a controls band")
        assert.are.equal("glow", band:GetProp("variant"))
        assert.is_true(#made >= 2)
        for _, line in ipairs(made) do
            -- The headings' dividers (since the owner's request of 2026-12-19) are gradient lines;
            -- every other divider glows.
            local variant = line:GetProp("variant")
            assert.is_true(variant == "glow" or variant == "gradient", tostring(variant))
            assert.are_not.equal("vertical", line:GetProp("orientation"), "no navigation divider")
        end
        assert.is_not_nil(chrome.titleSeparator.vcl.halo, "the glow's halo is drawn")
        assert.same({}, session:errors())
    end)

    it("shades the page body $card and the sidebar $background, the body lighter in both modes", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local frame = ns.Window.Frame()
        local body = ns.Window.Chrome().bodyShade
        assert.is_not_nil(body)
        assert.are.equal(frame, body:GetParent())
        assert.same({ "TOPLEFT", frame, "TOPLEFT", SIDEBAR_WIDTH, -TITLE_HEIGHT }, { body:GetPoint(1) })
        assert.same({ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0 }, { body:GetPoint(2) })
        assert.are.equal(1, body:GetNumMaskTextures(), "clipped to the window's rounded corner")
        local sidebar = frame.vcl.box.inner
        for _, family in ipairs({ "neutral", "azure", "forest", "amber", "strawberry" }) do
            ns.Modules.Style.Set("surface", family)
            for _, mode in ipairs({ "dark", "light" }) do
                ns.Modules.Style.Set("mode", mode)
                session:flush()
                local card, background = resolved(VCL, "$card"), resolved(VCL, "$background")
                assert.is_true(close(body._vertex, card), family .. " " .. mode .. ": the body is $card")
                assert.is_true(close(sidebar._color, background), family .. " " .. mode .. ": the sidebar")
                local lb = VCL.Color.Luminance(body._vertex[1], body._vertex[2], body._vertex[3])
                local ls = VCL.Color.Luminance(sidebar._color[1], sidebar._color[2], sidebar._color[3])
                assert.is_true(lb > ls, family .. " " .. mode .. ": the body is lighter")
            end
        end
        assert.same({}, session:errors())
    end)

    it("floats on a dark glow: a black shadow larger and stronger than 'floating', in both modes", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local frame = ns.Window.Frame()
        local shadow = frame:GetProp("shadow")
        assert.same({ offsetX = 0, offsetY = 10, blur = 36, spread = 4, color = "black/60" }, shadow)
        local box = frame.vcl.box
        assert.same({ 0, 10, 36, 4 }, box.shadowGeometry)
        local floating = surfaceTokens(VCL).shadow.floating
        assert.is_true(36 > floating.blur and 10 > floating.offsetY and 4 > floating.spread)
        for _, mode in ipairs({ "dark", "light" }) do
            ns.Modules.Style.Set("mode", mode)
            session:flush()
            for name, piece in pairs(box.shadow) do
                local r, g, b, a = piece:GetVertexColor()
                assert.same({ 0, 0, 0 }, { r, g, b }, mode .. " " .. name)
                assert.is_true(math.abs(a - 0.6) < 0.01, mode .. " " .. name .. " alpha " .. a)
                assert.is_true(piece:IsShown())
            end
        end
        assert.is_true(frame._clamped, "still clamped to the screen")
        assert.same({}, session:errors())
    end)
end)
