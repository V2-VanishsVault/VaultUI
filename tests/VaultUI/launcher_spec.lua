-- The launcher (Core/Launcher.lua, ADR-0028): the "VaultUI" LibDataBroker launcher and the entry
-- in Blizzard's AddOn compartment. LibDataBroker-1.1 is the embedded copy in Libs/; the
-- compartment is a stub of AddonCompartmentFrame:RegisterAddon (Blizzard_Minimap).

local function boot(withCompartment)
    local session = Harness.new()
    local compartment
    if withCompartment then
        compartment = { added = {} }
        function compartment:RegisterAddon(data)
            table.insert(self.added, data)
        end
        session.env.AddonCompartmentFrame = compartment
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, compartment
end

local function chatSince(session, from)
    local lines = {}
    for i = from + 1, #session:chat() do
        lines[#lines + 1] = session:chat()[i]
    end
    return table.concat(lines, "\n")
end

describe("the VaultUI broker launcher", function()
    it("is an LDB launcher called VaultUI with the .toc icon", function()
        local session = boot()
        local LDB = session.env.LibStub("LibDataBroker-1.1")
        local object = LDB:GetDataObjectByName("VaultUI")
        assert.is_not_nil(object)
        assert.are.equal("launcher", object.type)
        assert.are.equal("VaultUI", object.label)
        assert.are.equal("Interface\\AddOns\\VaultUI\\Media\\icon.png", object.icon)
        assert.same({}, session:errors())
    end)

    it("left-click opens and closes the window; right-click lists modules and plugins", function()
        local session, ns = boot()
        local object = session.env.LibStub("LibDataBroker-1.1"):GetDataObjectByName("VaultUI")
        object.OnClick(nil, "LeftButton")
        assert.is_true(ns.Window.IsShown())
        object.OnClick(nil, "LeftButton")
        assert.is_false(ns.Window.IsShown())
        local from = #session:chat()
        object.OnClick(nil, "RightButton")
        assert.matches("Style %(module%)", chatSince(session, from))
        assert.is_false(ns.Window.IsShown())
        assert.same({}, session:errors())
    end)

    it("fills a tooltip", function()
        local session = boot()
        local object = session.env.LibStub("LibDataBroker-1.1"):GetDataObjectByName("VaultUI")
        local lines = {}
        object.OnTooltipShow({
            AddLine = function(_, text)
                lines[#lines + 1] = text
            end,
        })
        assert.are.equal("VaultUI", lines[1])
        assert.are.equal("Left-click: open or close the window", lines[2])
        assert.are.equal("Right-click: modules and plugins", lines[3])
        assert.are.equal(3, #lines)
    end)

    it("creates no global beyond the documented ones", function()
        local session = boot()
        assert.is_nil(rawget(session.env, "VaultUILauncher"))
        assert.is_nil(rawget(session.env, "VaultUI_OnAddonCompartmentClick"))
    end)
end)

describe("the AddOn compartment entry", function()
    it("registers once through AddonCompartmentFrame:RegisterAddon", function()
        local session, ns, compartment = boot(true)
        assert.are.equal(1, #compartment.added)
        local entry = compartment.added[1]
        assert.are.equal("VaultUI", entry.text)
        assert.are.equal("Interface\\AddOns\\VaultUI\\Media\\icon.png", entry.icon)
        assert.is_false(ns.Launcher.RegisterCompartment(), "a second call adds nothing")
        assert.are.equal(1, #compartment.added)
        assert.same({}, session:errors())
    end)

    it("runs the launcher on click, with the button from Blizzard's menu input", function()
        local session, ns, compartment = boot(true)
        local entry = compartment.added[1]
        local from = #session:chat()
        entry.func(nil, { buttonName = "RightButton" }, nil)
        assert.matches("Style %(module%)", chatSince(session, from))
        entry.func(nil, nil, nil)
        assert.is_true(ns.Window.IsShown(), "a left-click opens the window")
        entry.func(nil, { buttonName = "LeftButton" }, nil)
        assert.is_false(ns.Window.IsShown())
    end)

    it("shows and hides the tooltip on enter and leave", function()
        local session, _, compartment = boot(true)
        local entry = compartment.added[1]
        local owner = session.env.CreateFrame("Frame")
        entry.funcOnEnter(owner)
        local tip = session.env.GameTooltip
        assert.are.equal(owner, tip._owner)
        assert.are.equal("VaultUI", tip._lines[1])
        assert.is_true(tip:IsShown())
        entry.funcOnLeave(owner)
        assert.is_false(tip:IsShown())
    end)

    it("is skipped without error when the compartment does not exist", function()
        local session, ns = boot(false)
        assert.is_nil(ns.Launcher.compartment)
        assert.same({}, session:errors())
    end)
end)
