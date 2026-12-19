-- The Class colors page (Pages/ClassColors.lua; window spec section 4.7).

local function boot(setup)
    local session = Harness.new()
    if setup then
        setup(session)
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    return session, ns, session.env.LibStub("VaultComponentsLib-1.0")
end

local function open(setup)
    local session, ns, VCL = boot(setup)
    ns.Window.SetDeveloperMode(true)
    ns.Window.Open("classcolors")
    return session, ns, VCL, ns.Window.Page("classcolors")
end

local function specOf(ns)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == "classcolors" then
            return spec
        end
    end
end

local function rowFor(page, file)
    for _, entry in ipairs(page.state.ui.rows) do
        if entry.file == file then
            return entry
        end
    end
end

describe("the Class colors page", function()
    it("registers as a developer page, classcolors, order 140, with one control row", function()
        local _, ns = boot()
        local spec = specOf(ns)
        assert.is_not_nil(spec)
        assert.are.equal("developer", spec.group)
        assert.are.equal(140, spec.order)
        assert.are.equal(32, spec.controlsHeight)
    end)

    it("builds and refreshes with no error in developer mode", function()
        local session, ns, _, page = open()
        assert.are.equal("classcolors", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        assert.same({}, session:errors())
    end)

    it("has one row per class file, named from LOCALIZED_CLASS_NAMES_MALE", function()
        local session, _, VCL, page = open()
        local files = VCL.ClassFiles()
        assert.are.equal(#files, #page.state.ui.rows)
        for i, file in ipairs(files) do
            local entry = page.state.ui.rows[i]
            assert.are.equal(file, entry.file)
            assert.are.equal(session.env.LOCALIZED_CLASS_NAMES_MALE[file], entry.name:GetText())
            assert.are.equal(file, entry.fileText:GetText())
            local r, g, b = VCL.ClassColor(file)
            assert.are.equal(VCL.Color.ToHex(r, g, b), entry.hex:GetText())
            assert.is_true(VCL.IsPainted(entry.chip))
            assert.is_true(VCL.IsPainted(entry.strip))
        end
        assert.are.equal("Mage", rowFor(page, "MAGE").name:GetText())
        assert.same({}, session:errors())
    end)

    it("shows the file when the name is missing, secret or the table is gone", function()
        local session, _, _, page = open(function(s)
            s.env.LOCALIZED_CLASS_NAMES_MALE.MAGE = nil
            s.env.LOCALIZED_CLASS_NAMES_MALE.ROGUE = Harness.secret("Rogue")
            s.env.LOCALIZED_CLASS_NAMES_MALE.DRUID = 42
        end)
        assert.are.equal("MAGE", rowFor(page, "MAGE").name:GetText())
        assert.are.equal("ROGUE", rowFor(page, "ROGUE").name:GetText())
        assert.are.equal("DRUID", rowFor(page, "DRUID").name:GetText())
        assert.are.equal("Warrior", rowFor(page, "WARRIOR").name:GetText())
        assert.same({}, session:errors())

        local session2, _, _, page2 = open(function(s)
            s.env.LOCALIZED_CLASS_NAMES_MALE = nil
        end)
        assert.are.equal("MAGE", rowFor(page2, "MAGE").name:GetText())
        assert.same({}, session2:errors())
    end)

    it("marks the player's class and paints the player's color", function()
        local session, _, VCL, page = open()
        assert.are.equal("You", rowFor(page, "WARRIOR").you:GetText())
        assert.are.equal("", rowFor(page, "MAGE").you:GetText())
        assert.are.equal("Warrior", page.state.ui.playerName:GetText())
        assert.is_true(VCL.IsPainted(page.state.ui.playerChip))
        assert.is_true(VCL.IsPainted(page.state.ui.playerStrip))
        assert.same({}, session:errors())
    end)

    it("marks no class when UnitClass raises or returns a secret", function()
        local session, ns, _, page = open()
        session.env.UnitClass = function()
            error("no unit")
        end
        ns.Window.Refresh()
        assert.are.equal("", rowFor(page, "WARRIOR").you:GetText())
        assert.are.equal("", page.state.ui.playerName:GetText())
        session.env.UnitClass = function()
            return "Warrior", Harness.secret("WARRIOR"), 1
        end
        ns.Window.Refresh()
        assert.are.equal("", rowFor(page, "WARRIOR").you:GetText())
        assert.are.equal("", page.state.ui.playerName:GetText())
        assert.same({}, session:errors())
    end)

    it("leaves the hex empty when the class has no color", function()
        local session, ns, VCL, page = open()
        local real = VCL.ClassColor
        VCL.ClassColor = function(file)
            if file == "MAGE" then
                return nil
            end
            return real(file)
        end
        ns.Window.Refresh()
        VCL.ClassColor = real
        assert.are.equal("", rowFor(page, "MAGE").hex:GetText())
        assert.are_not.equal("", rowFor(page, "WARRIOR").hex:GetText())
        assert.same({}, session:errors())
    end)

    it("names the source, with and without CUSTOM_CLASS_COLORS", function()
        local session, ns, _, page = open()
        assert.are.equal("The game's class colors", page.state.ui.source:GetText())
        session.env.CUSTOM_CLASS_COLORS = {}
        ns.Window.Refresh()
        assert.are.equal("CUSTOM_CLASS_COLORS from another AddOn", page.state.ui.source:GetText())
        session.env.CUSTOM_CLASS_COLORS = nil
        ns.Window.Refresh()
        assert.are.equal("The game's class colors", page.state.ui.source:GetText())
        assert.same({}, session:errors())
    end)
end)
