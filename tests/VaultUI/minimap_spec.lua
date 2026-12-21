-- VaultUI's own minimap button (Core/MinimapButton.lua, ADR-0089). The stubs have no Minimap, so
-- each spec injects one before boot, as launcher_spec injects the AddOn compartment: a stub frame
-- 140 wide (radius 80) whose centre and effective scale the spec sets.

local WIDTH = 140
local RADIUS = WIDTH / 2 + 10

local function boot(opts)
    opts = opts or {}
    local session = Harness.new({ saved = opts.saved })
    local minimap
    if opts.minimap ~= false then
        minimap = session.env.CreateFrame("Frame")
        minimap:SetSize(WIDTH, WIDTH)
        minimap.centre = { 500, 400 }
        minimap.scale = 1
        function minimap:GetCenter()
            return self.centre[1], self.centre[2]
        end
        function minimap:GetEffectiveScale()
            return self.scale
        end
        session.env.Minimap = minimap
    end
    if opts.shape ~= nil then
        session.env.GetMinimapShape = opts.shape
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    return session, ns, ns.MinimapButton, minimap
end

local function near(expected, actual, what)
    assert.is_true(math.abs(expected - actual) < 1e-6, string.format("%s: expected %s, got %s", what, expected, actual))
end

-- The button's offset from Minimap's centre.
local function offset(button)
    local point, relativeTo, relativePoint, x, y = button:GetPoint(1)
    assert.are.equal("CENTER", point)
    assert.are.equal("CENTER", relativePoint)
    return x, y, relativeTo
end

local function expectAngle(button, degrees, radius)
    local x, y = offset(button)
    near(math.cos(math.rad(degrees)) * (radius or RADIUS), x, "x")
    near(math.sin(math.rad(degrees)) * (radius or RADIUS), y, "y")
end

local function chatSince(session, from)
    local lines = {}
    for i = from + 1, #session:chat() do
        lines[#lines + 1] = session:chat()[i]
    end
    return table.concat(lines, "\n")
end

-- One drag: start, one step with the cursor at (x, y), stop.
local function drag(session, button, x, y)
    session:script(button, "OnDragStart", "LeftButton")
    session.world.cursor = { x, y }
    local step = button:GetScript("OnUpdate")
    if step then
        session:script(button, "OnUpdate", 0.016)
    end
    session:script(button, "OnDragStop")
end

describe("the minimap button", function()
    it("is an unnamed 31 by 31 Button on Minimap, MEDIUM strata, fixed level 8", function()
        local session, _, MinimapButton, minimap = boot()
        local button = MinimapButton.Button()
        assert.is_not_nil(button)
        assert.are.equal("Button", button:GetObjectType())
        assert.is_nil(button:GetName())
        assert.are.equal(minimap, button:GetParent())
        assert.are.equal("MEDIUM", button:GetFrameStrata())
        assert.is_true(button._fixedStrata)
        assert.are.equal(8, button:GetFrameLevel())
        assert.is_true(button._fixedLevel)
        assert.are.equal(31, button:GetWidth())
        assert.are.equal(31, button:GetHeight())
        assert.same({ "LeftButton" }, button._drag)
        assert.is_true(button:IsShown())
        assert.same({}, session:errors())
    end)

    it("draws our own art: ring, disc, the .toc icon masked round, a hidden hover overlay", function()
        local _, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        assert.are.equal(ns.Launcher.Icon(), button.icon._texture or button.icon:GetTexture())
        assert.are.equal("Interface\\AddOns\\VaultUI\\Media\\icon.png", ns.Launcher.Icon())
        assert.is_true(ns.VCL.IsPainted(button.ring))
        assert.is_true(ns.VCL.IsPainted(button.disc))
        assert.is_true(ns.VCL.IsPainted(button.hover))
        assert.is_not_nil(button.mask)
        assert.matches("VaultComponentsLib", tostring(button.mask._texture or button.mask:GetTexture()))
        assert.is_false(button.hover:IsShown())
    end)

    it("sits at 150 degrees, at radius width / 2 + 10, with nothing saved", function()
        local session, ns, MinimapButton, minimap = boot()
        assert.are.equal(150, MinimapButton.Angle())
        expectAngle(MinimapButton.Button(), 150)
        local _, _, relativeTo = offset(MinimapButton.Button())
        assert.are.equal(minimap, relativeTo)
        assert.is_nil(ns.DB.Global().minimap)
        assert.are.equal("Minimap button: shown at 150 degrees", MinimapButton.Describe())
        assert.same({}, session:errors())
    end)

    it("reads Minimap's width each time it places the button", function()
        local _, _, MinimapButton, minimap = boot()
        minimap:SetSize(200, 200)
        MinimapButton.Reset()
        expectAngle(MinimapButton.Button(), 150, 110)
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

    it("shows the launcher tooltip plus the drag line while unlocked, and brightens on hover", function()
        local session, _, MinimapButton = boot()
        local button = MinimapButton.Button()
        local tip = session.env.GameTooltip
        session:script(button, "OnEnter")
        assert.are.equal(button, tip._owner)
        assert.same({
            "VaultUI",
            "Left-click: open or close the window",
            "Right-click: modules and plugins",
            "Drag: move around the minimap",
        }, tip._lines)
        assert.is_true(button.hover:IsShown())
        session:script(button, "OnLeave")
        assert.is_false(tip:IsShown())
        assert.is_false(button.hover:IsShown())

        MinimapButton.SetLocked(true)
        session:script(button, "OnEnter")
        assert.are.equal(3, #tip._lines)
    end)

    it("creates no global and defines no GetMinimapShape", function()
        local session = boot()
        assert.is_nil(rawget(session.env, "GetMinimapShape"))
    end)

    it("is not made without a Minimap, and its settings still save", function()
        local session, ns, MinimapButton = boot({ minimap = false })
        assert.is_nil(MinimapButton.Button())
        assert.are.equal("Minimap button: not available", MinimapButton.Describe())
        MinimapButton.SetShown(false)
        MinimapButton.SetLocked(true)
        assert.same({ hide = true, lock = true }, ns.DB.Global().minimap)
        assert.same({}, session:errors())
    end)
end)

describe("dragging the minimap button", function()
    it("runs an OnUpdate only between drag start and drag stop", function()
        local session, _, MinimapButton = boot()
        local button = MinimapButton.Button()
        assert.is_nil(button:GetScript("OnUpdate"))
        session:script(button, "OnDragStart", "LeftButton")
        assert.is_not_nil(button:GetScript("OnUpdate"))
        session:script(button, "OnDragStop")
        assert.is_nil(button:GetScript("OnUpdate"))
    end)

    it("follows the cursor around Minimap's centre and saves the angle", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        drag(session, button, 500, 450) -- straight above the centre
        assert.are.equal(90, MinimapButton.Angle())
        expectAngle(button, 90)
        assert.same({ angle = 90 }, ns.DB.Global().minimap)
        drag(session, button, 400, 300) -- down and left
        assert.are.equal(225, MinimapButton.Angle())
        expectAngle(button, 225)
        assert.are.equal("Minimap button: shown at 225 degrees", MinimapButton.Describe())
        assert.same({}, session:errors())
    end)

    it("divides the cursor by Minimap's effective scale", function()
        local session, _, MinimapButton, minimap = boot()
        minimap.scale = 2
        drag(session, MinimapButton.Button(), 1200, 800) -- (600, 400) in Minimap's units: right
        assert.are.equal(0, MinimapButton.Angle())
    end)

    it("clears the saved angle when dragged back to 150", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        drag(session, button, 500, 450)
        local rad = math.rad(150)
        drag(session, button, 500 + math.cos(rad) * 50, 400 + math.sin(rad) * 50)
        assert.are.equal(150, MinimapButton.Angle())
        assert.is_nil(ns.DB.Global().minimap)
    end)

    it("skips a step when a value is secret or missing", function()
        local cases = {
            function(_, minimap)
                minimap.centre = { Harness.secret(500), 400 }
            end,
            function(_, minimap)
                minimap.centre = { nil, nil }
            end,
            function(_, minimap)
                minimap.scale = Harness.secret(1)
            end,
            function(session)
                session.env.GetCursorPosition = function()
                    return Harness.secret(500), 450
                end
            end,
            function(session)
                session.env.GetCursorPosition = function()
                    return nil
                end
            end,
        }
        for i, spoil in ipairs(cases) do
            local session, ns, MinimapButton, minimap = boot()
            local button = MinimapButton.Button()
            spoil(session, minimap)
            drag(session, button, 500, 450)
            assert.are.equal(150, MinimapButton.Angle(), "case " .. i)
            expectAngle(button, 150)
            assert.is_nil(ns.DB.Global().minimap, "case " .. i)
            assert.is_nil(button:GetScript("OnUpdate"), "case " .. i)
            assert.same({}, session:errors(), "case " .. i)
        end
    end)

    it("leaves the button where it is when Minimap's width is secret", function()
        local session, _, MinimapButton, minimap = boot()
        local button = MinimapButton.Button()
        function minimap:GetWidth()
            return Harness.secret(WIDTH)
        end
        drag(session, button, 500, 450)
        expectAngle(button, 150)
        assert.same({}, session:errors())
    end)

    it("does not move while locked, and locking ends a drag", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        MinimapButton.SetLocked(true)
        assert.same({ lock = true }, ns.DB.Global().minimap)
        session:script(button, "OnDragStart", "LeftButton")
        assert.is_nil(button:GetScript("OnUpdate"))
        drag(session, button, 500, 450)
        assert.are.equal(150, MinimapButton.Angle())
        assert.are.equal("Minimap button: shown at 150 degrees, locked", MinimapButton.Describe())

        MinimapButton.SetLocked(false)
        assert.is_nil(ns.DB.Global().minimap)
        session:script(button, "OnDragStart", "LeftButton")
        assert.is_not_nil(button:GetScript("OnUpdate"))
        MinimapButton.SetLocked(true)
        assert.is_nil(button:GetScript("OnUpdate"))
    end)

    it("stops the OnUpdate when the button hides mid-drag", function()
        local session, _, MinimapButton = boot()
        local button = MinimapButton.Button()
        session:script(button, "OnDragStart", "LeftButton")
        MinimapButton.SetShown(false)
        assert.is_nil(button:GetScript("OnUpdate"))
    end)
end)

describe("the minimap button's settings", function()
    it("hides and shows, saving hide only while hidden", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        MinimapButton.SetShown(false)
        assert.is_false(button:IsShown())
        assert.is_true(MinimapButton.IsHidden())
        assert.same({ hide = true }, ns.DB.Global().minimap)
        assert.are.equal("Minimap button: hidden", MinimapButton.Describe())
        MinimapButton.SetShown(true)
        assert.is_true(button:IsShown())
        assert.is_nil(ns.DB.Global().minimap)
        assert.same({}, session:errors())
    end)

    it("reset puts it back at 150 degrees", function()
        local session, ns, MinimapButton = boot()
        local button = MinimapButton.Button()
        drag(session, button, 500, 450)
        MinimapButton.SetLocked(true)
        MinimapButton.Reset()
        assert.are.equal(150, MinimapButton.Angle())
        expectAngle(button, 150)
        assert.same({ lock = true }, ns.DB.Global().minimap)
    end)

    it("keeps the angle, hide and lock across a reload, account-wide", function()
        local session, _, MinimapButton = boot()
        drag(session, MinimapButton.Button(), 500, 450)
        MinimapButton.SetLocked(true)
        MinimapButton.SetShown(false)
        local saved = session:logout()
        assert.same({ angle = 90, hide = true, lock = true }, saved.VaultUIDB.global.minimap)

        local session2, _, MinimapButton2 = boot({ saved = saved })
        local button = MinimapButton2.Button()
        assert.is_false(button:IsShown())
        assert.is_true(MinimapButton2.IsLocked())
        expectAngle(button, 90)
        assert.same({}, session2:errors())
    end)

    it("saves nothing while every setting has its default", function()
        local session, _, MinimapButton = boot()
        MinimapButton.SetShown(true)
        MinimapButton.SetLocked(false)
        MinimapButton.Reset()
        local saved = session:logout()
        assert.is_nil(saved.VaultUIDB.global.minimap)
    end)
end)

describe("the minimap shape", function()
    it("is ROUND when GetMinimapShape is missing", function()
        local _, _, MinimapButton = boot()
        assert.are.equal("ROUND", MinimapButton.Shape())
    end)

    it("is ROUND when GetMinimapShape errors, with nothing reported", function()
        local session, _, MinimapButton = boot({
            shape = function()
                error("broken shape")
            end,
        })
        assert.are.equal("ROUND", MinimapButton.Shape())
        expectAngle(MinimapButton.Button(), 150)
        assert.same({}, session:errors())
    end)

    it("is ROUND for a non-function, a secret, a non-string or an unknown answer", function()
        local answers = {
            function()
                return Harness.secret("SQUARE")
            end,
            function()
                return 42
            end,
            function()
                return "HEXAGON"
            end,
        }
        for i, answer in ipairs(answers) do
            local _, _, MinimapButton = boot({ shape = answer })
            assert.are.equal("ROUND", MinimapButton.Shape(), "answer " .. i)
        end
        local _, _, MinimapButton = boot({ shape = "SQUARE" })
        assert.are.equal("ROUND", MinimapButton.Shape(), "a string global, not a function")
    end)

    it("puts the button on the square's edge when the minimap is square", function()
        local session, _, MinimapButton = boot({
            shape = function()
                return "SQUARE"
            end,
        })
        assert.are.equal("SQUARE", MinimapButton.Shape())
        local x, y = offset(MinimapButton.Button())
        near(-RADIUS, x, "x")
        near(RADIUS * math.tan(math.rad(30)), y, "y")
        assert.same({}, session:errors())
    end)

    it("clamps only the square quadrants of a corner shape", function()
        local shape = "CORNER-TOPLEFT"
        local session, _, MinimapButton = boot({
            shape = function()
                return shape
            end,
        })
        local button = MinimapButton.Button()
        expectAngle(button, 150) -- top left is the round corner
        shape = "CORNER-BOTTOMRIGHT"
        MinimapButton.Reset()
        local x = offset(button)
        near(-RADIUS, x, "x on the square edge")
        drag(session, button, 600, 300) -- 315 degrees, the round corner
        expectAngle(button, 315)
    end)
end)
