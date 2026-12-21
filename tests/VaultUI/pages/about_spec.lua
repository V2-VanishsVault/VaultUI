-- The About page (Pages/About.lua; window spec section 4.3): versions, modules and plugins, the
-- launchers, the developer-pages switch and Reset window position.

local function boot(addons)
    local session = Harness.new()
    session:boot(addons or { "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

local function openAbout(ns)
    ns.Window.Open("about")
    return ns.Window.Page("about")
end

local function specOf(ns, id)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == id then
            return spec
        end
    end
    return nil
end

-- The texts of the shown font strings among `regions`.
local function shownTexts(regions)
    local out = {}
    for _, region in ipairs(regions) do
        if region:IsShown() then
            out[#out + 1] = region:GetText()
        end
    end
    return out
end

describe("the About page", function()
    it("registers as about, a settings page with order 30 and no controls", function()
        local _, ns = boot()
        local spec = specOf(ns, "about")
        assert.is_not_nil(spec)
        assert.are.equal("settings", spec.group)
        assert.are.equal(30, spec.order)
        assert.are.equal(0, spec.controlsHeight)
        assert.are.equal("About", spec.title)
    end)

    it("builds and refreshes with no error", function()
        local session, ns = boot()
        local page = openAbout(ns)
        assert.are.equal("about", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        assert.same({}, session:errors())
    end)

    it("shows the version lines", function()
        local session, ns, VCL = boot()
        local s = openAbout(ns).state
        assert.are.equal(
            string.format("VaultUI %s, plugin API %d.%d", ns.VERSION, ns.API_MAJOR, ns.API_MINOR),
            s.vaultLine:GetText()
        )
        assert.are.equal("VaultComponentsLib " .. VCL.VERSION, s.libraryLine:GetText())
        assert.are.equal("Lightning Bug: not loaded", s.lightningLine:GetText())
        assert.are.equal(
            string.format(
                "Client: %s, build %d, interface %d",
                VCL.Client.version,
                VCL.Client.build,
                VCL.Client.interface
            ),
            s.clientLine:GetText()
        )
        assert.are.equal(
            string.format("Style: %s, mode: %s, reduced motion: off", VCL.GetGlobalStyle() or "Base", VCL.GetMode()),
            s.styleLine:GetText()
        )
        VCL.Animate.SetReducedMotion(true)
        ns.Window.Refresh()
        assert.matches("reduced motion: on$", s.styleLine:GetText())
        assert.same({}, session:errors())
    end)

    it("reads Lightning Bug's version from its metadata when it is loaded", function()
        local session, ns = boot({ "!LightningBug", "VaultComponentsLib", "VaultUI" })
        local s = openAbout(ns).state
        local version = session.world.metadata["!LightningBug"].Version
        assert.are.equal("Lightning Bug " .. version, s.lightningLine:GetText())
    end)

    it("shows Lightning Bug as ? when its metadata cannot be read", function()
        local session, ns = boot({ "!LightningBug", "VaultComponentsLib", "VaultUI" })
        session.env.C_AddOns.GetAddOnMetadata = function()
            error("no metadata")
        end
        local s = openAbout(ns).state
        assert.are.equal("Lightning Bug ?", s.lightningLine:GetText())
        assert.same({}, session:errors())
    end)

    it("shows one line per module and plugin, as /vui plugins prints them, and the features", function()
        local session, ns = boot()
        local s = openAbout(ns).state
        local expected = {}
        for _, info in ipairs(ns.Kernel.List()) do
            local line = string.format("%s (%s): %s", info.name, info.internal and "module" or "plugin", info.state)
            if info.reason then
                line = line .. " - " .. info.reason
            end
            expected[#expected + 1] = line
        end
        assert.is_true(#expected > 0)
        assert.same(expected, shownTexts(s.kernelLines))
        assert.matches("^Plugin API features: ", s.featuresLine:GetText())
        assert.matches("commands", s.featuresLine:GetText())
        -- Refreshing reuses the pooled lines: no new font strings.
        local pooled = #s.linePool.used + #s.linePool.free
        ns.Window.Refresh()
        assert.are.equal(pooled, #s.linePool.used + #s.linePool.free)
        assert.same(expected, shownTexts(s.kernelLines))
        assert.same({}, session:errors())
    end)

    it("sorts the feature names", function()
        local _, ns = boot()
        local s = openAbout(ns).state
        local names = {}
        for name in pairs(ns.FEATURES) do
            names[#names + 1] = name
        end
        table.sort(names)
        assert.are.equal("Plugin API features: " .. table.concat(names, ", "), s.featuresLine:GetText())
    end)

    it("shows the launcher lines", function()
        local session = Harness.new()
        local compartment = {}
        function compartment:RegisterAddon() end
        session.env.AddonCompartmentFrame = compartment
        session:boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultUI
        local s = openAbout(ns).state
        assert.are.equal("AddOns menu by the minimap: registered", s.compartmentLine:GetText())
        assert.are.equal("Broker launcher: registered", s.brokerLine:GetText())

        local _, ns2 = boot()
        ns2.Launcher.broker = nil
        local s2 = openAbout(ns2).state
        assert.are.equal("AddOns menu by the minimap: not available", s2.compartmentLine:GetText())
        assert.are.equal("Broker launcher: not available", s2.brokerLine:GetText())
    end)

    it("shows the minimap button's line and its two switches in the Launchers section", function()
        local session = Harness.new()
        local minimap = session.env.CreateFrame("Frame")
        minimap:SetSize(140, 140)
        session.env.Minimap = minimap
        session:boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultUI
        local MinimapButton = ns.MinimapButton
        local s = openAbout(ns).state
        assert.are.equal("Minimap button: shown at 150 degrees", s.minimapLine:GetText())
        assert.are.equal("Show minimap button", s.minimapShowSwitch:GetProp("label"))
        assert.are.equal("Lock its position", s.minimapLockSwitch:GetProp("label"))
        assert.is_true(s.minimapShowSwitch:GetChecked())
        assert.is_false(s.minimapLockSwitch:GetChecked())

        session:script(s.minimapLockSwitch, "OnClick", "LeftButton")
        assert.is_true(MinimapButton.IsLocked())
        assert.are.equal("Minimap button: shown at 150 degrees, locked", s.minimapLine:GetText())
        session:script(s.minimapShowSwitch, "OnClick", "LeftButton")
        assert.is_false(MinimapButton.Button():IsShown())
        assert.are.equal("Minimap button: hidden", s.minimapLine:GetText())
        assert.same({ hide = true, lock = true }, ns.DB.Global().minimap)

        -- A change from /vui minimap shows on the next refresh.
        session.env.SlashCmdList.VAULTUI("minimap show")
        session.env.SlashCmdList.VAULTUI("minimap unlock")
        assert.is_true(s.minimapShowSwitch:GetChecked())
        assert.is_false(s.minimapLockSwitch:GetChecked())
        assert.are.equal("Minimap button: shown at 150 degrees", s.minimapLine:GetText())
        assert.is_nil(ns.DB.Global().minimap)
        assert.same({}, session:errors())
    end)

    it("says the minimap button is not available without a Minimap", function()
        local session, ns = boot()
        local s = openAbout(ns).state
        assert.are.equal("Minimap button: not available", s.minimapLine:GetText())
        assert.is_true(s.minimapShowSwitch:IsShown())
        assert.same({}, session:errors())
    end)

    it("the developer switch calls SetDeveloperMode and follows it", function()
        local session, ns = boot()
        local s = openAbout(ns).state
        local calls = {}
        local set = ns.Window.SetDeveloperMode
        ns.Window.SetDeveloperMode = function(on)
            calls[#calls + 1] = on
            return set(on)
        end
        assert.is_false(s.developerSwitch:GetChecked())
        assert.are.equal("Show developer pages", s.developerSwitch:GetProp("label"))
        assert.are.equal(
            "Pages for testing VaultUI and VaultComponentsLib: the palette, textures, gradients, class colors, "
                .. "media, every component, animation, icons, and test tools. Saved for this account.",
            s.developerCaption:GetText()
        )
        session:script(s.developerSwitch, "OnClick", "LeftButton")
        assert.same({ true }, calls)
        assert.is_true(ns.Window.DeveloperMode())
        session:script(s.developerSwitch, "OnClick", "LeftButton")
        assert.same({ true, false }, calls)
        assert.is_false(ns.Window.DeveloperMode())
        ns.Window.SetDeveloperMode = set
        set(true)
        ns.Window.Refresh()
        assert.is_true(s.developerSwitch:GetChecked())
        assert.same({}, session:errors())
    end)

    it("shows the refused-page line only while Refused() returns an id", function()
        local session, ns = boot()
        ns.Window.AddPage({
            id = "zzabouttest",
            title = "Hidden test",
            group = "developer",
            order = 9001,
            build = function() end,
        })
        ns.Window.Open("zzabouttest")
        assert.are.equal("about", ns.Window.Current())
        assert.are.equal("zzabouttest", ns.Window.Refused())
        local s = ns.Window.Page("about").state
        assert.is_true(s.refusedLine:IsShown())
        assert.are.equal("Turn on developer pages to see the Hidden test page.", s.refusedLine:GetText())

        ns.Window.SetDeveloperMode(true)
        assert.is_nil(ns.Window.Refused())
        ns.Window.Refresh()
        assert.is_false(s.refusedLine:IsShown())
        assert.same({}, session:errors())
    end)

    it("the developer switch clears the refused-page line at once", function()
        local session, ns = boot()
        ns.Window.AddPage({
            id = "zzabouttest",
            title = "Hidden test",
            group = "developer",
            order = 9001,
            build = function() end,
        })
        ns.Window.Open("zzabouttest")
        local s = ns.Window.Page("about").state
        assert.is_true(s.refusedLine:IsShown())
        session:script(s.developerSwitch, "OnClick", "LeftButton")
        assert.is_true(ns.Window.DeveloperMode())
        assert.is_false(s.refusedLine:IsShown())
        assert.same({}, session:errors())
    end)

    it("shows the refused-page line on the open that refuses a developer page", function()
        local session, ns = boot()
        ns.Window.AddPage({
            id = "zzabouttest",
            title = "Hidden test",
            group = "developer",
            order = 9001,
            build = function() end,
        })
        assert.is_false(ns.Window.DeveloperMode())
        -- About is built and shown first, then reopened from closed while already current.
        local s = openAbout(ns).state
        assert.is_false(s.refusedLine:IsShown())
        ns.Window.Close()
        ns.Window.Open("zzabouttest")
        assert.are.equal("about", ns.Window.Current())
        assert.is_true(s.refusedLine:IsShown())
        assert.are.equal("Turn on developer pages to see the Hidden test page.", s.refusedLine:GetText())
        assert.same({}, session:errors())
    end)

    it("has no refused-page line on a plain open", function()
        local _, ns = boot()
        local s = openAbout(ns).state
        assert.is_false(s.refusedLine:IsShown())
    end)

    it("Reset window position runs ns.Window.ResetPosition", function()
        local session, ns = boot()
        local s = openAbout(ns).state
        assert.are.equal("Reset window position", s.resetButton:GetLabel())
        local frame = ns.Window.Frame()
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", session.env.UIParent, "BOTTOMLEFT", 10, 500)
        local reset = ns.Window.ResetPosition
        local called = 0
        ns.Window.ResetPosition = function()
            called = called + 1
            return reset()
        end
        session:script(s.resetButton, "OnClick", "LeftButton")
        assert.are.equal(1, called)
        local point = frame:GetPoint(1)
        assert.are.equal("CENTER", point)
        ns.Window.ResetPosition = reset
        assert.same({}, session:errors())
    end)

    it("has no test tools", function()
        local _, ns = boot()
        local s = openAbout(ns).state
        assert.is_nil(s.errorButton)
        assert.is_nil(s.registerButton)
    end)
end)
