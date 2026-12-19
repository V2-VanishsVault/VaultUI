-- Escape for the VaultUI window (Core/WindowKeys.lua; window spec section 3.7): the read-back
-- invariant, no updates inside ADDON_RESTRICTION_STATE_CHANGED, and the game's own Escape cases.

local ENCOUNTER, CHALLENGE, CHAT = 1, 2, 5

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    return session, ns, VCL
end

local function open(session)
    session.env.SlashCmdList.VAULTUI("")
    return session.ns.VaultUI.Window.Frame()
end

-- The keyboard calls logged on `frame` since entry `from`.
local function logSince(frame, from)
    local out = {}
    for i = from + 1, #(frame._keyboardLog or {}) do
        out[#out + 1] = frame._keyboardLog[i]
    end
    return out
end

local function enabledOnSince(frame, from)
    for _, entry in ipairs(logSince(frame, from)) do
        if entry[1] == "EnableKeyboard" and entry[2] == true then
            return true
        end
    end
    return false
end

local function propagateCalls(world)
    local n = 0
    for _, call in ipairs(world.restrictedCalls) do
        if call == "SetPropagateKeyboardInput" then
            n = n + 1
        end
    end
    return n
end

describe("Escape for the VaultUI window", function()
    it("turns propagation on and reads it back before the keyboard turns on", function()
        local session, ns = boot()
        local frame = open(session)
        assert.is_true(ns.Window.IsShown())
        local log = frame._keyboardLog
        local n = #log
        assert.same({ "SetPropagateKeyboardInput", true }, { log[n - 2][1], log[n - 2][2] })
        assert.same({ "GetPropagateKeyboardInput", true }, { log[n - 1][1], log[n - 1][2] })
        assert.same({ "EnableKeyboard", true }, { log[n][1], log[n][2] })
        assert.same({}, session:errors())
    end)

    it("Escape hides the window without propagating; propagation is back on a frame later", function()
        local session, ns = boot()
        local frame = open(session)
        assert.is_true(session:key(frame, "W"), "other keys propagate")
        assert.is_true(ns.Window.IsShown())
        assert.is_false(session:key(frame, "ESCAPE"))
        assert.is_false(ns.Window.IsShown())
        assert.is_false(frame._keyboard, "hidden means off")
        assert.is_false(frame._propagate)
        session:flush()
        assert.is_true(frame._propagate)
        assert.is_false(ns.Window.IsShown())
        assert.same({}, session:errors())
    end)

    describe("with a Select list open (select-and-swatch-picker.md section 8)", function()
        local function openSelect(VCL, frame)
            local select = VCL.Select(frame, {
                options = { { value = "a", label = "A" }, { value = "b", label = "B" } },
                value = "a",
            })
            select:Open()
            assert.is_true(select:IsOpen())
            assert.is_true(VCL.IsPopupOpen())
            return select
        end

        it("Escape closes the list, consumes the key and keeps the window", function()
            local session, ns, VCL = boot()
            local frame = open(session)
            local select = openSelect(VCL, frame)
            assert.is_false(session:key(frame, "ESCAPE"))
            assert.is_false(select:IsOpen())
            assert.is_false(VCL.IsPopupOpen())
            assert.is_true(ns.Window.IsShown())
            assert.is_false(frame._propagate)
            session:flush()
            assert.is_true(frame._propagate, "propagation back on a frame later")
            assert.is_true(frame._keyboard)
            -- A second Escape closes the window.
            assert.is_false(session:key(frame, "ESCAPE"))
            assert.is_false(ns.Window.IsShown())
            assert.same({}, session:errors())
        end)

        it("while restricted nothing changes", function()
            local session, ns, VCL = boot()
            local frame = open(session)
            local select = openSelect(VCL, frame)
            local restricted = VCL.IsRestricted
            VCL.IsRestricted = function()
                return true
            end
            session:key(frame, "ESCAPE")
            VCL.IsRestricted = restricted
            assert.is_true(select:IsOpen())
            assert.is_true(ns.Window.IsShown())
            assert.is_false(frame._keyboard)
            select:Close()
            assert.same({}, session:errors())
        end)

        it("a refused propagation change leaves the list open and the key goes to the game", function()
            local session, ns, VCL = boot()
            local frame = open(session)
            local select = openSelect(VCL, frame)
            local set = frame.SetPropagateKeyboardInput
            frame.SetPropagateKeyboardInput = function(self, on)
                if on then
                    set(self, on)
                end
            end
            assert.is_true(session:key(frame, "ESCAPE"))
            assert.is_true(select:IsOpen())
            assert.is_true(ns.Window.IsShown())
            assert.is_false(frame._keyboard)
            select:Close()
            assert.same({}, session:errors())
        end)
    end)

    describe("leaves Escape to the game", function()
        local function leftToGame(setup)
            local session, ns = boot()
            local frame = open(session)
            setup(session)
            assert.is_true(session:key(frame, "ESCAPE"))
            assert.is_true(ns.Window.IsShown())
            assert.is_true(frame._propagate)
            return session
        end

        it("while casting", function()
            leftToGame(function(session)
                session.world.casting = "Fireball"
            end)
        end)

        it("while channelling", function()
            leftToGame(function(session)
                session.world.channeling = "Drain Life"
            end)
        end)

        it("while channelling with a secret name", function()
            leftToGame(function(session)
                session.world.channeling = Harness.secret("Drain Life")
            end)
        end)

        it("while a spell waits for a target", function()
            leftToGame(function(session)
                session.world.targeting = true
            end)
        end)

        it("with a menu open", function()
            leftToGame(function(session)
                session.world.menuOpen = true
            end)
        end)

        it("with a popup shown that Escape hides", function()
            leftToGame(function(session)
                session.world.popups = { { hideOnEscape = 1 } }
            end)
        end)

        local names = {
            "GameMenuFrame",
            "SettingsPanel",
            "EditModeManagerFrame",
            "HelpFrame",
            "OpacityFrame",
            "SpellFlyout",
            "DropDownList1",
            "DropDownList2",
            "ReportFrame",
            "TimeManagerFrame",
            "HouseEditorFrame",
            "HousingBlueprintExportFrame",
            "HousingBlueprintImportFrame",
            "HousingBlueprintRenameFrame",
        }
        for _, name in ipairs(names) do
            it("with " .. name .. " shown", function()
                leftToGame(function(session)
                    local blizzard = session.env[name]
                    if blizzard == nil then
                        blizzard = session.env.CreateFrame("Frame", nil, session.env.UIParent)
                        session.env[name] = blizzard
                    end
                    blizzard._shown = true
                end)
            end)
        end

        it("with the frame list matching the spec", function()
            local _, ns = boot()
            assert.same(names, ns.WindowKeys.FRAMES)
        end)

        it("with a forbidden Blizzard frame, even when hidden", function()
            leftToGame(function(session)
                local blizzard = session.env.CreateFrame("Frame", nil, session.env.UIParent)
                blizzard._shown = false
                blizzard._forbidden = true
                session.env.HelpFrame = blizzard
            end)
        end)

        it("with the chat dock's overflow list shown", function()
            leftToGame(function(session)
                local list = session.env.CreateFrame("Frame", nil, session.env.UIParent)
                session.env.GENERAL_CHAT_DOCK = { overflowButton = { list = list } }
            end)
        end)

        it("when a check raises an error", function()
            leftToGame(function(session)
                session.env.SpellIsTargeting = function()
                    error("broken check")
                end
            end)
        end)

        it("but not with hidden Blizzard frames or a hidden overflow list", function()
            local session, ns = boot()
            local frame = open(session)
            local list = session.env.CreateFrame("Frame", nil, session.env.UIParent)
            list._shown = false
            session.env.GENERAL_CHAT_DOCK = { overflowButton = { list = list } }
            session.env.HelpFrame = "not a frame"
            assert.is_false(ns.WindowKeys.GameWantsEscape())
            assert.is_false(session:key(frame, "ESCAPE"))
            assert.is_false(ns.Window.IsShown())
        end)

        it("but not with a popup Escape does not hide (the death popup)", function()
            local session, ns = boot()
            local frame = open(session)
            session.world.popups = { { which = "DEATH" } }
            assert.is_false(ns.WindowKeys.GameWantsEscape())
            assert.is_false(session:key(frame, "ESCAPE"))
            assert.is_false(ns.Window.IsShown())
        end)
    end)

    it("PLAYER_REGEN_DISABLED turns the keyboard off; no propagation call is made in combat", function()
        local session = boot()
        local frame = open(session)
        session:setCombat(true)
        assert.is_false(frame._keyboard)
        assert.is_true(session:key(frame, "ESCAPE"), "the game gets Escape")
        session.env.SlashCmdList.VAULTUI("")
        session.env.SlashCmdList.VAULTUI("")
        session:flush()
        assert.is_false(frame._keyboard)
        assert.are.equal(0, propagateCalls(session.world))
        session:setCombat(false)
        assert.is_false(frame._keyboard, "not inside the event")
        session:flush()
        assert.is_true(frame._keyboard)
        assert.is_true(frame._propagate)
        assert.same({}, session:errors())
    end)

    it("a restriction turns the keyboard off; it comes back a frame after the restriction ends", function()
        local session = boot()
        local frame = open(session)
        session:setRestriction(ENCOUNTER, true)
        assert.is_false(frame._keyboard)
        local from = #frame._keyboardLog
        session:setRestriction(ENCOUNTER, false)
        assert.is_false(enabledOnSince(frame, from), "nothing changes while the event is dispatched")
        assert.is_false(frame._keyboard)
        session:flush()
        assert.is_true(frame._keyboard)
        assert.are.equal(0, propagateCalls(session.world))
        assert.same({}, session:errors())
    end)

    it("ignores the Chat restriction", function()
        local session = boot()
        local frame = open(session)
        session:setRestriction(CHAT, true)
        assert.is_true(frame._keyboard)
        session:flush()
        assert.is_true(frame._keyboard)
    end)

    it("never traps the keyboard when one of two restrictions ends", function()
        local session, ns = boot()
        local frame = open(session)
        -- Close with Escape: propagation is off until the next frame.
        assert.is_false(session:key(frame, "ESCAPE"))
        assert.is_false(frame._propagate)
        session:setRestriction(ENCOUNTER, true)
        session:setRestriction(CHALLENGE, true)
        session.env.SlashCmdList.VAULTUI("")
        assert.is_true(ns.Window.IsShown())
        assert.is_false(frame._keyboard)

        local from = #frame._keyboardLog
        session:setRestriction(ENCOUNTER, false)
        assert.is_false(enabledOnSince(frame, from), "off during A's event")
        assert.is_false(frame._keyboard)
        assert.is_true(session:key(frame, "W"))
        session:flush()
        assert.is_false(enabledOnSince(frame, from), "off after A's event")
        assert.is_false(frame._keyboard)
        assert.is_true(session:key(frame, "W"))

        session:setRestriction(CHALLENGE, false)
        session:flush()
        assert.is_true(frame._propagate)
        assert.is_true(frame._keyboard)
        assert.same({}, session:errors())
    end)

    it("leaves the keyboard off when the propagation flag does not read back", function()
        local session, ns, VCL = boot()
        local frame = open(session)
        session:key(frame, "ESCAPE")
        assert.is_false(frame._propagate)
        session.env.SlashCmdList.VAULTUI("")
        assert.is_true(ns.Window.IsShown())
        -- A restriction is on, so the stub ignores SetPropagateKeyboardInput; the restriction check
        -- wrongly reads false.
        session.world.restrictions[ENCOUNTER] = true
        frame:EnableKeyboard(false)
        frame._propagate = false
        local restricted = VCL.IsRestricted
        VCL.IsRestricted = function()
            return false
        end
        ns.WindowKeys.Update()
        VCL.IsRestricted = restricted
        assert.is_false(frame._keyboard)
        assert.is_true(session:key(frame, "W"))
    end)

    it("a refused Escape leaves the window shown and the key propagates", function()
        local session, ns = boot()
        local frame = open(session)
        local set = frame.SetPropagateKeyboardInput
        frame.SetPropagateKeyboardInput = function(self, on)
            if on then
                set(self, on)
            end
        end
        assert.is_true(session:key(frame, "ESCAPE"))
        assert.is_true(ns.Window.IsShown())
        assert.is_false(frame._keyboard)
        assert.same({}, session:errors())
    end)

    it("Keys.ENABLED = false never turns the keyboard on, and hidden means off", function()
        local session, ns = boot()
        ns.WindowKeys.ENABLED = false
        local frame = open(session)
        assert.is_false(frame._keyboard == true)
        assert.is_true(session:key(frame, "ESCAPE"))
        assert.is_true(ns.Window.IsShown())
        ns.WindowKeys.ENABLED = true
        ns.WindowKeys.Update()
        assert.is_true(frame._keyboard)
        ns.Window.Close()
        assert.is_false(frame._keyboard)
        ns.WindowKeys.Update()
        assert.is_false(frame._keyboard)
        assert.same({}, session:errors())
    end)

    it("hiding UIParent turns the keyboard off and showing it again turns it back on", function()
        local session = boot()
        local frame = open(session)
        assert.is_true(frame._keyboard)
        session.env.UIParent:Hide()
        assert.is_true(frame:IsShown())
        assert.is_false(frame._keyboard)
        session.env.UIParent:Show()
        assert.is_true(frame._keyboard)
        assert.same({}, session:errors())
    end)

    it("Show on a shown window and Hide on a hidden one run no OnShow or OnHide", function()
        local session = boot()
        local frame = open(session)
        local from = #frame._keyboardLog
        frame:Show()
        assert.same({}, logSince(frame, from))
        frame:Hide()
        from = #frame._keyboardLog
        frame:Hide()
        assert.same({}, logSince(frame, from))
        assert.same({}, session:errors())
    end)

    it("hiding the window while UIParent is hidden runs no OnHide", function()
        local session = boot()
        local frame = open(session)
        session.env.UIParent:Hide()
        local from = #frame._keyboardLog
        frame:Hide()
        assert.same({}, logSince(frame, from))
        session.env.UIParent:Show()
        assert.same({}, logSince(frame, from))
        assert.is_false(frame._keyboard)
        assert.same({}, session:errors())
    end)
end)
