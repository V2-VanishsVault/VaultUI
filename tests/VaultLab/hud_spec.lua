-- VaultLab's HUD probes HD1 to HD14 (tools/VaultLab/Probes/Hud.lua), headless. The stubs cannot show
-- what the probes are for (secret values in combat, taint, looks); these specs prove that every
-- probe registers with all its fields, and that its run, events and timers never raise a Lua error:
-- an API the stubs lack must end as "missing" or a logged failure. A second pass adds fake versions
-- of the Forever APIs the probes use, per session, so their code paths run too.

local ADDON = "VaultLab"
local IDS = { "HD1", "HD2", "HD3", "HD4", "HD5", "HD6", "HD7", "HD8", "HD9", "HD10", "HD11", "HD12", "HD13", "HD14" }

local function boot()
    local session = Harness.new()
    session:boot({ ADDON })
    local ns = session.ns[ADDON]
    return session, ns.Lab
end

local function joined(record)
    return table.concat(record.log, "\n")
end

-- A duration object: plain unless `secret` (then HasSecretValues says so).
local function fakeDuration(secret)
    local d = { _secret = secret == true }
    function d:SetTimeFromStart(start, seconds)
        assert(type(start) == "number" and type(seconds) == "number", "fake: SetTimeFromStart needs numbers")
        self._start, self._seconds = start, seconds
    end
    function d:HasSecretValues()
        return self._secret
    end
    function d:IsZero()
        return self._seconds == nil
    end
    return d
end

local function fakeBinding()
    local b = {}
    function b:SetToDefaults()
        self._fs, self._formatter, self._duration, self._enabled = nil, nil, nil, false
    end
    function b:SetFormatter(f)
        self._formatter = f
    end
    function b:SetFontString(fs)
        self._fs = fs
    end
    function b:SetDuration(d)
        assert(type(d) == "table", "fake: SetDuration needs a duration object")
        self._duration = d
    end
    function b:Enable()
        self._enabled = true
    end
    function b:Disable()
        self._enabled = false
    end
    function b:CanFormatText()
        return self._fs ~= nil and self._formatter ~= nil
    end
    return b
end

--- Adds fake Forever APIs to one session: durations, bindings, the formatter, cast durations, a
--- secret raid marker, auras (secret fields in combat), a colour curve, the Blizzard frames the
--- parking probes need, and StatusBar fills and sprite cells on frames made from now on.
local function installFakes(session)
    local env, world = session.env, session.world
    world.bindings = {}
    env.C_DurationUtil = {
        CreateDuration = function()
            return fakeDuration(false)
        end,
        CreateDurationTextBinding = function()
            local b = fakeBinding()
            table.insert(world.bindings, b)
            return b
        end,
    }
    env.C_StringUtil.CreateSecondsFormatter = function()
        return {
            SetDefaultAbbreviation = function(_, value)
                assert(value == 2, "fake: OneLetter is 2")
            end,
        }
    end
    env.UnitCastingDuration = function()
        return fakeDuration(true)
    end
    env.UnitChannelDuration = function()
        return fakeDuration(true)
    end
    env.GetRaidTargetIndex = function()
        return Harness.secret(world.marker)
    end
    env.UnitIsUnit = function(a, b)
        return a == b
    end
    env.CurveConstants = { ScaleTo100 = { scale = 100 } }
    local colorCurve = { _points = {} }
    function colorCurve:AddPoint(x, color)
        assert(type(x) == "number" and type(color) == "table", "fake: AddPoint(x, color)")
        table.insert(self._points, { x, color })
    end
    function colorCurve:EvaluateUnpacked(x)
        assert(not Harness.isSecret(x), "secret value: EvaluateUnpacked refuses secrets from AddOn code")
        return 1, 1, 1, 1
    end
    env.C_CurveUtil.CreateColorCurve = function()
        return colorCurve
    end
    env.UnitHealthPercent = function(_, _, curve)
        if curve == colorCurve then
            return Harness.secret(env.CreateColor(0, 1, 0, 1))
        end
        return Harness.secret(50)
    end
    env.UnitHealth = function()
        return Harness.secret(50)
    end
    env.UnitHealthMax = function()
        return Harness.secret(100)
    end
    world.units.target = { hostile = true, health = 50, healthMax = 100 }
    world.auras = {
        HARMFUL = {
            { icon = 136197, applications = 2, auraInstanceID = 11, duration = 12, expirationTime = 1012, spellId = 1 },
        },
        HELPFUL = {
            { icon = 135987, applications = 0, auraInstanceID = 12, duration = 30, expirationTime = 1030, spellId = 2 },
        },
    }
    env.C_UnitAuras = {
        GetAuraDataByIndex = function(unit, i, filter)
            assert(unit == "target", "fake: target only")
            local aura = (world.auras[filter] or {})[i]
            if not aura or not world.combat then
                return aura
            end
            local copy = {}
            for k, v in pairs(aura) do
                copy[k] = Harness.secret(v)
            end
            return copy
        end,
        GetAuraDuration = function(_, id)
            assert(not Harness.isSecret(id), "secret value: GetAuraDuration refuses secrets from AddOn code")
            return fakeDuration(false)
        end,
        GetUnitAuras = function()
            return {}
        end,
        GetAuraSlots = function()
            return nil, 1, 2
        end,
    }
    env.CreateFrame("Button", "TargetFrame", env.UIParent)
    env.CreateFrame("StatusBar", "PlayerCastingBarFrame", env.UIParent)
    env.CreateFrame("Frame", "BottomManagedFrameContainer", env.UIParent)

    local create = env.CreateFrame
    env.CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "StatusBar" then
            local fill
            frame.GetStatusBarTexture = function(self)
                fill = fill or self:CreateTexture(nil, "ARTWORK")
                return fill
            end
            frame.SetTimerDuration = function(_, duration)
                assert(type(duration) == "table", "fake: SetTimerDuration needs a duration object")
            end
        end
        local createTexture = frame.CreateTexture
        frame.CreateTexture = function(self, ...)
            local texture = createTexture(self, ...)
            texture.SetSpriteSheetCell = function(_, _, rows, columns)
                assert(rows == 4 and columns == 4, "fake: a 4 by 4 sheet")
            end
            return texture
        end
        return frame
    end
end

--- Runs one probe and drives it: target change, combat with casts, health and auras, then the end
--- of combat and every timer. Returns the record.
local function drive(session, Lab, id)
    assert.is_true((Lab.Run(id, { force = true })))
    session:fire("PLAYER_TARGET_CHANGED")
    session:fire("RAID_TARGET_UPDATE")
    session:setCombat(true)
    session:fire("UNIT_SPELLCAST_START", "target", Harness.secret("guid"), Harness.secret(1), 7)
    session:fire("UNIT_SPELLCAST_CHANNEL_START", "target", Harness.secret("guid"), Harness.secret(1), nil)
    session:fire("UNIT_SPELLCAST_START", "player", "guid", 1, 8)
    session:fire("UNIT_HEALTH", "target")
    session:fire("UNIT_HEALTH", "player")
    session:fire("UNIT_AURA", "target", {})
    session:flush()
    session:setCombat(false)
    session:flush()
    return Lab.Result(id)
end

describe("VaultLab HUD probes", function()
    it("registers HD1 to HD14 in the HUD group, with every field", function()
        local _, Lab = boot()
        local list = Lab.List("HUD")
        local ids = {}
        for _, spec in ipairs(list) do
            ids[#ids + 1] = spec.id
            assert.are.equal("HUD", spec.group)
            assert.are.equal("string", type(spec.title))
            assert.are.equal("string", type(spec.question))
            assert.are.equal("string", type(spec.gates))
            assert.are.equal("string", type(spec.expected))
            assert.are.equal("function", type(spec.run))
            assert.is_true(#spec.steps > 0)
        end
        assert.are.same(IDS, ids)
    end)

    it("runs every probe on the plain stubs with no Lua error", function()
        local session, Lab = boot()
        session.world.units.target = { hostile = true, health = 50, healthMax = 100 }
        for _, id in ipairs(IDS) do
            local record = drive(session, Lab, id)
            assert.are_not.equal("error", record.status, id .. ": " .. tostring(record.detail))
            Lab.Reset()
        end
    end)

    it("names the missing APIs on the plain stubs", function()
        local session, Lab = boot()
        session.world.units.target = { hostile = true }
        Lab.Run("HD1", { force = true })
        assert.are.equal("missing", Lab.Result("HD1").status)
        Lab.Run("HD2", { force = true })
        assert.are.equal("missing", Lab.Result("HD2").status)
        Lab.Run("HD7", { force = true })
        assert.are.equal("missing", Lab.Result("HD7").status)
        assert.matches("TargetFrame", Lab.Result("HD7").detail)
        Lab.Run("HD13", { force = true })
        assert.are.equal("missing", Lab.Result("HD13").status)
    end)

    it("runs every probe on fake Forever APIs with no Lua error", function()
        local session, Lab = boot()
        installFakes(session)
        for _, id in ipairs(IDS) do
            local record = drive(session, Lab, id)
            assert.are_not.equal("error", record.status, id .. ": " .. tostring(record.detail))
            Lab.Reset()
        end
        assert.are.same({}, session:errors())
    end)

    it("HD3 and HD4 keep the mask and the slant on the fake fill", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD3")
        session:flush()
        local record = Lab.Result("HD3")
        assert.are.equal(0, record.checks.failed, joined(record))
        assert.is_true(record.checks.passed >= 5)
        Lab.Run("HD4")
        session:flush()
        record = Lab.Result("HD4")
        assert.are.equal(0, record.checks.failed, joined(record))
        assert.are.equal("ask", record.status)
    end)

    it("HD1 and HD2 hand the secret cast duration to the setters", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD1")
        session:setCombat(true)
        session:fire("UNIT_SPELLCAST_START", "target", Harness.secret("guid"), Harness.secret(1), 3)
        local record = Lab.Result("HD1")
        assert.matches("PASS SetTimerDuration with the cast duration, in combat", joined(record))
        assert.matches("castBarID 3", joined(record))
        session:setCombat(false)
        Lab.Run("HD2")
        session:fire("UNIT_SPELLCAST_START", "target", Harness.secret("guid"), Harness.secret(1), nil)
        record = Lab.Result("HD2")
        assert.matches("PASS Bind a plain 10 s duration", joined(record))
        assert.matches("PASS Bind the target's cast duration", joined(record))
        Lab.Reset()
        for _, binding in ipairs(session.world.bindings) do
            assert.is_false(binding._enabled)
            assert.is_nil(binding._fs)
        end
    end)

    it("HD7 parks TargetFrame out of combat and restores it only after combat", function()
        local session, Lab = boot()
        installFakes(session)
        local frame = session.env.TargetFrame
        assert.are.equal(session.env.UIParent, frame:GetParent())
        Lab.Run("HD7")
        assert.are_not.equal(session.env.UIParent, frame:GetParent())
        assert.is_false(frame:GetParent():IsShown())
        session.env.EventRegistry:TriggerEvent("EditMode.Exit")
        assert.matches("PASS Still parked: after Edit Mode closed", joined(Lab.Result("HD7")))
        session:setCombat(true)
        Lab.Reset()
        assert.are_not.equal(session.env.UIParent, frame:GetParent(), "restored in combat")
        session:setCombat(false)
        assert.are.equal(session.env.UIParent, frame:GetParent())
        -- A Blizzard SetParent while parked is logged by the hook, never undone.
        Lab.Run("HD7")
        frame:SetParent(session.env.UIParent)
        assert.matches("Something called TargetFrame:SetParent", joined(Lab.Result("HD7")))
        assert.are.equal(session.env.UIParent, frame:GetParent())
        Lab.Reset()
    end)

    it("HD7 refuses to run in combat", function()
        local session, Lab = boot()
        installFakes(session)
        session:setCombat(true)
        local ok, why = Lab.Run("HD7")
        assert.is_false(ok)
        assert.matches("Leave combat", why)
    end)

    it("HD12 parks PlayerCastingBarFrame and puts it back on reset", function()
        local session, Lab = boot()
        installFakes(session)
        local frame = session.env.PlayerCastingBarFrame
        Lab.Run("HD12")
        assert.are_not.equal(session.env.UIParent, frame:GetParent())
        session:flush()
        assert.matches("PASS Still parked after 1 s", joined(Lab.Result("HD12")))
        Lab.Reset()
        assert.are.equal(session.env.UIParent, frame:GetParent())
    end)

    it("HD8 sets togglemenu on its own secure button and hides it on reset", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD8")
        local record = Lab.Result("HD8")
        assert.are.equal(0, record.checks.failed, joined(record))
        assert.matches("PASS Attribute type2 reads back", joined(record))
        local button
        for _, frame in ipairs(session.world.frames) do
            if frame._template == "SecureUnitButtonTemplate" then
                button = frame
            end
        end
        assert.is_not_nil(button)
        assert.are.equal(session.env.UIParent, button:GetParent())
        assert.is_true(button:IsShown())
        session:script(button, "OnClick", "RightButton")
        assert.matches("Click 1: RightButton, in combat: false", joined(record))
        Lab.Reset()
        assert.is_false(button:IsShown())
        -- The button is made once and reused.
        Lab.Run("HD11")
        local count = 0
        for _, frame in ipairs(session.world.frames) do
            if frame._template == "SecureUnitButtonTemplate" then
                count = count + 1
            end
        end
        assert.are.equal(1, count)
        Lab.Reset()
    end)

    it("HD11 makes its combat calls once, in lockdown", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD11")
        session:setCombat(true)
        session:flush()
        session:setCombat(false)
        session:setCombat(true)
        session:flush()
        local record = Lab.Result("HD11")
        local log = joined(record)
        assert.matches("Combat started; lockdown has not begun yet", log)
        assert.matches("PASS Colour works in combat", log)
        assert.matches("SetVertexColor: lockdown true", log)
        local _, count = string.gsub(log, "SetVertexColor: lockdown", "")
        assert.are.equal(1, count)
        session:setCombat(false)
        Lab.Reset()
    end)

    it("HD11 makes no call while InCombatLockdown() is false", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD11")
        -- The combat-start event with no lockdown after it.
        session:fire("PLAYER_REGEN_DISABLED")
        session:flush(100)
        local log = joined(Lab.Result("HD11"))
        assert.matches("lockdown never began", log)
        assert.is_nil(string.find(log, "SetVertexColor: lockdown", 1, true))
        assert.are.equal(0, Lab.Result("HD11").checks.passed + Lab.Result("HD11").checks.failed)
        Lab.Reset()
    end)

    it("HD12 leaves a frame Blizzard re-parented while parked, and keeps HD7 anchors safe", function()
        local session, Lab = boot()
        installFakes(session)
        local frame = session.env.PlayerCastingBarFrame
        local other = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        Lab.Run("HD12")
        assert.are_not.equal(session.env.UIParent, frame:GetParent())
        frame:SetParent(other)
        Lab.Reset()
        assert.are.equal(other, frame:GetParent())
        assert.matches("re%-parented by Blizzard", table.concat(session:chat(), "\n"))
        -- A secret offset on an anchor to the screen (nil relativeTo) is never compared.
        local target = session.env.TargetFrame
        target:ClearAllPoints()
        target:SetPoint("CENTER", nil, "CENTER", Harness.secret(5), 0)
        Lab.Run("HD7")
        Lab.Reset()
        assert.are.equal(session.env.UIParent, target:GetParent())
        assert.is_nil(string.find(joined(Lab.Result("HD7")), "Cleanup failed", 1, true))
        assert.are.same({}, session:errors())
    end)

    it("HD13 judges a moment only once an aura reached the setters", function()
        local session, Lab = boot()
        installFakes(session)
        local auras = session.world.auras
        session.world.auras = { HARMFUL = {}, HELPFUL = {} }
        Lab.Run("HD13")
        local record = Lab.Result("HD13")
        assert.are.equal(0, record.checks.passed + record.checks.failed, joined(record))
        session.world.auras = auras
        session:fire("UNIT_AURA", "target", {})
        session:flush()
        assert.matches("PASS Read 2 auras out of combat", joined(Lab.Result("HD13")))
        Lab.Reset()
    end)

    it("HD14 gives a slot its demo timer back when its aura goes", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD14")
        local binding = session.world.bindings[2]
        local helpful = session.world.auras.HELPFUL
        assert.is_true(binding._enabled)
        session.world.auras.HELPFUL = {}
        session:fire("UNIT_AURA", "target", {})
        session:flush()
        assert.is_true(binding._enabled)
        session.world.auras.HELPFUL = helpful
        -- Slot 2 showed the helpful aura at Run; now it holds its 6 s demo duration again.
        assert.are.equal(6, binding._duration._seconds)
        Lab.Reset()
    end)

    it("HD13 passes aura fields straight to setters and logs which are secret", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD13")
        local log = joined(Lab.Result("HD13"))
        assert.matches("icon number", log)
        session:setCombat(true)
        session:fire("UNIT_AURA", "target", {})
        session:flush()
        log = joined(Lab.Result("HD13"))
        assert.matches("icon secret", log)
        -- The fake refuses a secret aura id, as the docs say the game does: logged, not an error.
        assert.matches("GetAuraDuration", log)
        assert.are_not.equal("error", Lab.Result("HD13").status)
        session:setCombat(false)
    end)

    it("HD14 binds 16 demo timers", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD14")
        local log = joined(Lab.Result("HD14"))
        assert.matches("PASS 16 demo timers bound", log)
        Lab.Reset()
        for _, binding in ipairs(session.world.bindings) do
            assert.is_false(binding._enabled)
        end
    end)

    it("HD6 hands the secret marker index to SetSpriteSheetCell", function()
        local session, Lab = boot()
        installFakes(session)
        session.world.marker = 8
        Lab.Run("HD6")
        local log = joined(Lab.Result("HD6"))
        assert.matches("the index is secret", log)
        assert.matches("PASS SetSpriteSheetCell took the index", log)
    end)

    it("HD10 records the GetRGB step on a secret curve result as a failed call", function()
        local session, Lab = boot()
        installFakes(session)
        Lab.Run("HD10")
        local record = Lab.Result("HD10")
        assert.matches("the curve result is secret", joined(record))
        assert.matches("FAIL GetRGB on the curve result", joined(record))
        assert.matches("EvaluateUnpacked with a secret percent was refused", joined(record))
        assert.are_not.equal("error", record.status)
    end)
end)
