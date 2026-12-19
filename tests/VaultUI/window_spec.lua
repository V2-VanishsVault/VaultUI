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
        assert.is_not_nil(string.find(lines[1], "needs VaultComponentsLib contract 0.7 or newer", 1, true))
        assert.is_nil(string.find(lines[12], "could not open", 1, true))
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
        assert.are.equal("ghost", close:GetProp("variant"))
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
        local allowed = { VaultUI = true, VaultUIDB = true, SLASH_VAULTUI1 = true }
        for key in pairs(session.env) do
            if not before[key] then
                assert.is_true(allowed[key] == true, "new global " .. tostring(key))
            end
        end
    end)
end)

describe("the theme bar", function()
    it("has the swatch button and the mode tabs, and no previous or next arrows (ADR-0057)", function()
        local session, ns = boot()
        ns.Window.Open()
        local bar = ns.Window.ThemeBar()
        local keys = {}
        for key in pairs(bar) do
            keys[#keys + 1] = key
        end
        table.sort(keys)
        assert.same({ "mode", "swatch" }, keys)
        assert.is_nil(ns.WindowKit.StepFamily)
        local swatch = bar.swatch
        assert.are.equal("Button", swatch:GetObjectType())
        assert.are.equal(20, swatch:GetWidth())
        assert.are.equal(20, swatch:GetHeight())
        assert.are.equal("$primary", swatch.swatch:GetProp("parts").root.bg)
        local point, relativeTo, relativePoint, x = swatch:GetPoint(1)
        assert.same({ "RIGHT", bar.mode, "LEFT", -12 }, { point, relativeTo, relativePoint, x })
        local titleBar = bar.mode:GetParent()
        assert.are.equal(titleBar:GetFrameLevel() + 2, swatch:GetFrameLevel())
        assert.are.equal(titleBar:GetFrameLevel() + 2, bar.mode:GetFrameLevel())
        assert.same({}, session:errors())
    end)

    it("the swatch shows Change colors below it on hover, rings its frame, and opens Appearance", function()
        local session, ns = boot()
        local tooltip = session.env.GameTooltip
        local setOwner = tooltip.SetOwner
        local anchors = {}
        tooltip.SetOwner = function(self, owner, anchor)
            anchors[#anchors + 1] = anchor
            return setOwner(self, owner, anchor)
        end
        ns.Window.Open("about")
        local swatch = ns.Window.ThemeBar().swatch
        assert.is_nil(swatch.swatch:GetProp("parts").root.frame)

        session:script(swatch, "OnEnter")
        assert.is_true(tooltip:IsOwned(swatch))
        assert.same({ "Change colors" }, tooltip._lines)
        assert.are.equal("ANCHOR_BOTTOM", anchors[#anchors])
        assert.is_true(tooltip:IsShown())
        assert.same({ width = "DEFAULT", color = "$ring" }, swatch.swatch:GetProp("parts").root.frame)
        assert.are.equal("$primary", swatch.swatch:GetProp("parts").root.bg, "the fill stays")

        session:script(swatch, "OnLeave")
        assert.is_false(tooltip:IsShown())
        assert.is_nil(swatch.swatch:GetProp("parts").root.frame)

        -- Leaving after another frame took the tooltip leaves it alone.
        session:script(swatch, "OnEnter")
        tooltip:SetOwner(session.env.UIParent, "ANCHOR_TOP")
        tooltip:Show()
        session:script(swatch, "OnLeave")
        assert.is_true(tooltip:IsShown())

        click(session, swatch)
        assert.are.equal("appearance", ns.Window.Current())
        session:script(swatch, "OnClick", "RightButton")
        assert.are.equal("appearance", ns.Window.Current(), "a right-click does nothing more")
        ns.Window.ShowPage("about")
        session:script(swatch, "OnClick", "RightButton")
        assert.are.equal("about", ns.Window.Current(), "only a left-click opens Appearance")
        assert.same({}, session:errors())
    end)

    it("the swatch follows the accent", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local swatch = ns.Window.ThemeBar().swatch.swatch
        local before = swatch.vcl.box.inner._color
        ns.Modules.Style.Set("accent", "forest")
        session:flush()
        local after = swatch.vcl.box.inner._color
        local tokens = VCL.ResolveStyle(VCL.GetGlobalStyle(), "Surface", {}).tokens
        local r, g, b = VCL.Color.Resolve("$primary", tokens)
        assert.are_not.same(before, after)
        assert.is_true(
            math.abs(after[1] - r) < 0.01 and math.abs(after[2] - g) < 0.01 and math.abs(after[3] - b) < 0.01
        )
        assert.same({}, session:errors())
    end)

    it("the mode tabs set the mode, and Refresh reads the mode again", function()
        local session, ns, VCL = boot()
        ns.Window.Open()
        local mode = ns.Window.ThemeBar().mode
        assert.are.equal(VCL.GetMode(), mode:GetValue())
        click(session, trigger(mode, "light"))
        assert.are.equal("light", VCL.GetMode())
        assert.are.equal("light", ns.Modules.Style.Get("mode"))
        VCL.SetMode("dark")
        ns.Window.Refresh()
        assert.are.equal("dark", mode:GetValue())
        assert.same({}, session:errors())
    end)

    it("disables the mode tabs while the Style module is off; the swatch still opens Appearance", function()
        local session, ns = boot()
        ns.Window.Open("about")
        local bar = ns.Window.ThemeBar()
        assert.is_false(bar.mode:IsDisabled())
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        assert.is_true(bar.mode:IsDisabled())
        assert.is_true(bar.swatch:IsEnabled())
        click(session, bar.swatch)
        assert.are.equal("appearance", ns.Window.Current())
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
