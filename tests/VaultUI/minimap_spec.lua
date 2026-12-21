-- VaultUI's minimap button (Core/MinimapButton.lua, ADR-0091): a thin layer over LibDBIcon-1.0.
-- These specs load the real embedded library (addons/VaultUI/Libs/LibDBIcon-1.0, through the
-- .toc's lib.xml) against the stubs, with VaultComponentsLib's LibStub and CallbackHandler and
-- VaultUI's LibDataBroker. The stubs' Minimap is 198 by 198, its centre at (1791, 951) in UIParent's
-- units; LibDBIcon places a ROUND minimap's buttons at radius width / 2 + 5.

local CENTRE_X, CENTRE_Y = 1791, 951
local RADIUS = 198 / 2 + 5

local function boot(opts)
    opts = opts or {}
    local session = Harness.new({ saved = opts.saved, skipFiles = opts.skipFiles })
    if opts.compartment then
        local compartment = { added = {} }
        function compartment:RegisterAddon(data)
            table.insert(self.added, data)
        end
        session.env.AddonCompartmentFrame = compartment
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    return session, ns, ns.MinimapButton
end

local function near(expected, actual, what)
    assert.is_true(math.abs(expected - actual) < 1e-6, string.format("%s: expected %s, got %s", what, expected, actual))
end

local function expectAngle(button, degrees)
    local point, relativeTo, relativePoint, x, y = button:GetPoint(1)
    assert.are.equal("CENTER", point)
    assert.are.equal("CENTER", relativePoint)
    assert.are.equal(button:GetParent(), relativeTo)
    near(math.cos(math.rad(degrees)) * RADIUS, x, "x")
    near(math.sin(math.rad(degrees)) * RADIUS, y, "y")
end

local function chatSince(session, from)
    local lines = {}
    for i = from + 1, #session:chat() do
        lines[#lines + 1] = session:chat()[i]
    end
    return table.concat(lines, "\n")
end

-- One drag as the player does it: start, one frame with the cursor at (x, y), stop. LibDBIcon sets
-- its OnUpdate only between the two.
local function drag(session, button, x, y)
    session:script(button, "OnDragStart", "LeftButton")
    session.world.cursor = { x, y }
    if button:GetScript("OnUpdate") then
        session:script(button, "OnUpdate", 0.016)
    end
    session:script(button, "OnDragStop")
end

describe("the minimap button", function()
    it("is registered with the embedded LibDBIcon at PLAYER_LOGIN, not before", function()
        local session = Harness.new()
        session:load("VaultComponentsLib")
        local ns = session:load("VaultUI")
        local lib = session.env.LibStub("LibDBIcon-1.0", true)
        assert.is_not_nil(lib)
        assert.is_false(lib:IsRegistered("VaultUI"))
        assert.is_nil(ns.MinimapButton.Button())
        session:fire("PLAYER_LOGIN")
        assert.is_true(lib:IsRegistered("VaultUI"))
        local button = ns.MinimapButton.Button()
        assert.are.equal(lib:GetMinimapButton("VaultUI"), button)
        assert.are.equal("LibDBIcon10_VaultUI", button:GetName())
        assert.are.equal(session.env.Minimap, button:GetParent())
        assert.are.equal(ns.Launcher.broker, button.dataObject)
        assert.are.equal(ns.DB.Global().minimap, button.db)
        assert.same({}, session:errors())
    end)

    it("shows the launcher object's icon, the .toc icon", function()
        local _, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        assert.are.equal("Interface\\AddOns\\VaultUI\\Media\\icon.png", ns.Launcher.broker.icon)
        assert.are.equal(ns.Launcher.broker.icon, button.icon:GetTexture())
    end)

    it("sits at 150 degrees by default, written to minimapPos at login", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        assert.same({ minimapPos = 150 }, ns.DB.Global().minimap)
        assert.are.equal(150, MinimapButton.Angle())
        assert.is_true(button:IsShown())
        expectAngle(button, 150)
        assert.are.equal("Minimap button: shown at 150 degrees", MinimapButton.Describe())
        assert.same({}, session:errors())
    end)

    it("left-click opens and closes the window; right-click lists modules and plugins", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        session:script(button, "OnClick", "LeftButton")
        assert.is_true(ns.Window.IsShown())
        session:script(button, "OnClick", "LeftButton")
        assert.is_false(ns.Window.IsShown())
        local from = #session:chat()
        session:script(button, "OnClick", "RightButton")
        assert.matches("Style %(module%)", chatSince(session, from))
        assert.same({}, session:errors())
    end)

    it("shows the launcher tooltip in LibDBIcon's tooltip", function()
        local session, _, MinimapButton = boot()
        local button = MinimapButton.Button()
        local tip = session.env.LibStub("LibDBIcon-1.0").tooltip
        session:script(button, "OnEnter")
        assert.are.equal(button, tip._owner)
        assert.same({
            "VaultUI",
            "Left-click: open or close the window",
            "Right-click: modules and plugins",
        }, tip._lines)
        session:script(button, "OnLeave")
        assert.is_false(tip:IsShown())
        assert.same({}, session:errors())
    end)

    it("adds no second AddOn compartment entry", function()
        local session, ns, MinimapButton = boot({ compartment = true })
        local button = MinimapButton.Button()
        assert.are.equal(1, #session.env.AddonCompartmentFrame.added)
        assert.are.equal(ns.Launcher.compartment, session.env.AddonCompartmentFrame.added[1])
        assert.is_nil(button.compartmentData)
        assert.is_nil(ns.DB.Global().minimap.showInCompartment)
    end)

    it("follows a drag and saves the position in minimapPos", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        drag(session, button, CENTRE_X, CENTRE_Y + 50) -- straight above the centre
        near(90, MinimapButton.Angle(), "angle")
        expectAngle(button, 90)
        near(90, ns.DB.Global().minimap.minimapPos, "saved")
        assert.is_nil(button:GetScript("OnUpdate"))
        assert.are.equal("Minimap button: shown at 90 degrees", MinimapButton.Describe())
        assert.same({}, session:errors())
    end)
end)

describe("the minimap button's settings", function()
    it("hide and show write hide and move the button", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        MinimapButton.SetShown(false)
        assert.is_false(button:IsShown())
        assert.is_true(MinimapButton.IsHidden())
        assert.same({ minimapPos = 150, hide = true }, ns.DB.Global().minimap)
        assert.are.equal("Minimap button: hidden", MinimapButton.Describe())
        MinimapButton.SetShown(true)
        assert.is_true(button:IsShown())
        assert.same({ minimapPos = 150 }, ns.DB.Global().minimap)
        assert.same({}, session:errors())
    end)

    it("lock and unlock write lock and take the drag scripts away and back", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        MinimapButton.SetLocked(true)
        assert.is_true(MinimapButton.IsLocked())
        assert.same({ minimapPos = 150, lock = true }, ns.DB.Global().minimap)
        assert.is_nil(button:GetScript("OnDragStart"))
        drag(session, button, CENTRE_X, CENTRE_Y + 50)
        assert.are.equal(150, MinimapButton.Angle())
        assert.are.equal("Minimap button: shown at 150 degrees, locked", MinimapButton.Describe())

        MinimapButton.SetLocked(false)
        assert.is_false(MinimapButton.IsLocked())
        assert.same({ minimapPos = 150 }, ns.DB.Global().minimap)
        assert.is_not_nil(button:GetScript("OnDragStart"))
        assert.same({}, session:errors())
    end)

    it("reset puts it back at 150 degrees and keeps hide and lock", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        drag(session, button, CENTRE_X, CENTRE_Y + 50)
        MinimapButton.SetLocked(true)
        MinimapButton.Reset()
        assert.are.equal(150, MinimapButton.Angle())
        expectAngle(button, 150)
        assert.same({ minimapPos = 150, lock = true }, ns.DB.Global().minimap)
        assert.is_nil(button:GetScript("OnDragStart"))
        assert.same({}, session:errors())
    end)

    it("keeps the position, hide and lock across a reload, account-wide", function()
        local session, _, MinimapButton = boot()
        drag(session, MinimapButton.Button(), CENTRE_X, CENTRE_Y + 50)
        MinimapButton.SetLocked(true)
        MinimapButton.SetShown(false)
        local saved = session:logout()
        local db = saved.VaultUIDB.global.minimap
        near(90, db.minimapPos, "saved position")
        assert.is_true(db.hide)
        assert.is_true(db.lock)

        local session2, _, MinimapButton2 = boot({ saved = saved })
        local button = MinimapButton2.Button()
        assert.is_false(button:IsShown())
        assert.is_true(MinimapButton2.IsLocked())
        assert.is_nil(button:GetScript("OnDragStart"))
        expectAngle(button, 90)
        assert.same({}, session2:errors())
    end)

    it("points LibDBIcon at a new saved table when the old one was replaced", function()
        local session, ns, MinimapButton = boot()
        ns.DB.Global().minimap = { minimapPos = 30 }
        MinimapButton.SetShown(false)
        local button = MinimapButton.Button()
        assert.are.equal(ns.DB.Global().minimap, button.db)
        assert.is_false(button:IsShown())
        assert.same({ minimapPos = 30, hide = true }, ns.DB.Global().minimap)
        assert.same({}, session:errors())
    end)
end)

describe("the minimap button without LibDBIcon", function()
    it("is not made when the library is missing, and its settings still save", function()
        local session, ns, MinimapButton = boot({ skipFiles = { "LibDBIcon" } })
        assert.is_nil(session.env.LibStub("LibDBIcon-1.0", true))
        assert.is_nil(MinimapButton.Button())
        assert.is_false(MinimapButton.Register())
        assert.are.equal("Minimap button: not available", MinimapButton.Describe())
        MinimapButton.SetShown(false)
        MinimapButton.SetLocked(true)
        MinimapButton.Reset()
        assert.same({ minimapPos = 150, hide = true, lock = true }, ns.DB.Global().minimap)
        assert.same({}, session:errors())
    end)

    it("is not made without the launcher object", function()
        local session = Harness.new()
        session:load("VaultComponentsLib")
        local ns = session:load("VaultUI")
        ns.Launcher.broker = nil
        session:fire("PLAYER_LOGIN")
        assert.is_nil(ns.MinimapButton.Button())
        assert.is_false(session.env.LibStub("LibDBIcon-1.0"):IsRegistered("VaultUI"))
        assert.same({}, session:errors())
    end)

    it("reports an error from Register to the error handler and goes on", function()
        local session = Harness.new()
        session:load("VaultComponentsLib")
        local ns = session:load("VaultUI")
        local lib = session.env.LibStub("LibDBIcon-1.0")
        lib.Register = function()
            error("broken register")
        end
        session:fire("PLAYER_LOGIN")
        assert.is_nil(ns.MinimapButton.Button())
        assert.are.equal("Minimap button: not available", ns.MinimapButton.Describe())
        assert.are.equal(1, #session:errors())
        assert.matches("broken register", tostring(session:errors()[1]))
    end)
end)
