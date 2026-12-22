-- VaultLab's core (tools/VaultLab, dev-only): registering probes, running them, the ctx helpers,
-- stored results (with no names), the report, reset, the slash command, and the window and its
-- stage, which is cleared between runs.

local ADDON = "VaultLab"

-- The core specs load VaultLab without its probe files, so they start with no probes registered.
local function boot(opts)
    opts = opts or {}
    opts.skipFiles = opts.skipFiles or { "/Probes/" }
    local session = Harness.new(opts)
    session.world.playerName = "Testchar"
    session.world.realmName = "Secret Realm"
    session:boot({ ADDON })
    local ns = session.ns[ADDON]
    return session, ns.Lab, ns.Window, ns
end

local function spec(overrides)
    local s = {
        id = "T1",
        group = "Shapes",
        title = "A test probe",
        question = "Does the lab work?",
        steps = { "Press Run." },
        expected = "It works.",
        run = function() end,
    }
    for k, v in pairs(overrides or {}) do
        s[k] = v
    end
    return s
end

local function slash(session, input)
    local from = #session:chat() + 1
    session.env.SlashCmdList.VAULTLAB(input)
    return table.concat(session:chat(), "\n", from)
end

local function joined(record)
    return table.concat(record.log, "\n")
end

describe("VaultLab", function()
    it("loads from tools/ with its slash command and an empty results table", function()
        local session, Lab = boot()
        assert.are.equal("/vlab", session.env.SLASH_VAULTLAB1)
        assert.are.equal("function", type(session.env.SlashCmdList.VAULTLAB))
        assert.are.same({}, session.env.VaultLabDB.results)
        assert.are.same({}, Lab.List())
    end)

    describe("Register", function()
        it("keeps probes in order and by group", function()
            local _, Lab = boot()
            Lab.Register(spec({ id = "SH1" }))
            Lab.Register(spec({ id = "HD1", group = "HUD" }))
            Lab.Register(spec({ id = "SH2" }))
            assert.are.equal(3, #Lab.List())
            assert.are.equal("SH2", Lab.List("Shapes")[2].id)
            assert.are.equal("HD1", Lab.List("HUD")[1].id)
            assert.are.equal("SH1", Lab.Get("sh1").id)
        end)

        it("refuses a duplicate id and bad fields", function()
            local _, Lab = boot()
            Lab.Register(spec())
            assert.has_error(function()
                Lab.Register(spec())
            end, "already registered")
            assert.has_error(function()
                Lab.Register(spec({ id = "T2", group = "Other" }))
            end, "group")
            assert.has_error(function()
                Lab.Register(spec({ id = "T3", steps = {} }))
            end, "step")
            assert.has_error(function()
                Lab.Register(spec({ id = "T4", run = "no" }))
            end, "run")
            assert.has_error(function()
                Lab.Register(spec({ id = "bad id" }))
            end, "id must be")
            assert.has_error(function()
                Lab.Register(spec({ id = "T5", needs = { target = "friend" } }))
            end, "needs.target")
            assert.has_error(function()
                Lab.Register(spec({ id = "T6", title = 3 }))
            end, "title")
        end)
    end)

    describe("Run", function()
        it("runs a probe and stores its result without names", function()
            local session, Lab = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Log("hello %s", "world")
                    ctx:Result("pass", "it worked")
                end,
            }))
            assert.is_true((Lab.Run("T1")))
            local record = session.env.VaultLabDB.results.T1
            assert.are.equal("pass", record.status)
            assert.are.equal("it worked", record.detail)
            assert.are.equal("1.60.1.71427", record.build)
            assert.are.equal(1767225600, record.at)
            assert.is_not_nil(record.uiScale)
            assert.matches("hello world", joined(record))
            -- No names anywhere in what is saved.
            local saved = session:logout().VaultLabDB
            local function walk(value)
                if type(value) == "table" then
                    for k, v in pairs(value) do
                        walk(k)
                        walk(v)
                    end
                elseif type(value) == "string" then
                    assert.falsy(string.find(value, "Testchar", 1, true), "a character name was saved")
                    assert.falsy(string.find(value, "Secret Realm", 1, true), "a realm name was saved")
                end
            end
            walk(saved)
        end)

        it("turns an error into the status error", function()
            local _, Lab = boot()
            Lab.Register(spec({
                run = function()
                    error("boom")
                end,
            }))
            assert.is_true((Lab.Run("T1")))
            local record = Lab.Result("T1")
            assert.are.equal("error", record.status)
            assert.matches("boom", record.detail)
        end)

        it("says why it cannot run an unknown probe or one whose needs are not met", function()
            local session, Lab = boot()
            Lab.Register(spec({ needs = { combat = true } }))
            Lab.Register(spec({ id = "T2", needs = { target = "hostile" } }))
            Lab.Register(spec({ id = "T3", needs = { outOfCombat = true } }))
            local ok, why = Lab.Run("NOPE")
            assert.is_false(ok)
            assert.matches("No probe", why)
            ok, why = Lab.Run("T1")
            assert.is_false(ok)
            assert.matches("Enter combat", why)
            ok, why = Lab.Run("T2")
            assert.is_false(ok)
            assert.matches("Target an enemy", why)
            session.world.units.target = { hostile = true }
            assert.is_true((Lab.Run("T2")))
            session:setCombat(true)
            assert.is_true((Lab.Run("T1")))
            ok, why = Lab.Run("T3")
            assert.is_false(ok)
            assert.matches("Leave combat", why)
            assert.is_true((Lab.Run("T3", { force = true })))
        end)

        it("settles the status from checks and asks when the probe gives none", function()
            local _, Lab = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Check("one", true)
                    ctx:Check("two", false, "off by one")
                end,
            }))
            Lab.Register(spec({
                id = "T2",
                run = function(ctx)
                    ctx:Check("one", true)
                end,
            }))
            Lab.Register(spec({
                id = "T3",
                run = function(ctx)
                    ctx:Ask("Are the corners round?")
                end,
            }))
            Lab.Register(spec({ id = "T4" }))
            Lab.Run("T1")
            local record = Lab.Result("T1")
            assert.are.equal("fail", record.status)
            assert.are.same({ passed = 1, failed = 1 }, record.checks)
            assert.matches("PASS one", joined(record))
            assert.matches("FAIL two: off by one", joined(record))
            Lab.Run("T2")
            assert.are.equal("pass", Lab.Result("T2").status)
            Lab.Run("T3")
            assert.are.equal("ask", Lab.Result("T3").status)
            assert.are.equal("Are the corners round?", Lab.Result("T3").ask)
            Lab.Run("T4")
            assert.are.equal("info", Lab.Result("T4").status)
        end)

        it("refuses an unknown result status", function()
            local _, Lab = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Result("great")
                end,
            }))
            Lab.Run("T1")
            assert.are.equal("error", Lab.Result("T1").status)
            assert.matches("status must be", Lab.Result("T1").detail)
        end)
    end)

    describe("ctx", function()
        it("Try logs a failure and returns its result", function()
            local _, Lab = boot()
            local got = {}
            Lab.Register(spec({
                run = function(ctx)
                    got.ok1, got.r1 = ctx:Try("adds", function(a, b)
                        return a + b
                    end, 2, 3)
                    got.ok2 = ctx:Try("breaks", function()
                        error("nope")
                    end)
                end,
            }))
            Lab.Run("T1")
            assert.is_true(got.ok1)
            assert.are.equal(5, got.r1)
            assert.is_false(got.ok2)
            assert.matches("breaks: .*nope", joined(Lab.Result("T1")))
        end)

        it("Measure returns milliseconds and logs them", function()
            local _, Lab = boot()
            local ms, ok
            Lab.Register(spec({
                run = function(ctx)
                    ms, ok = ctx:Measure("loop", function()
                        local n = 0
                        for i = 1, 1000 do
                            n = n + i
                        end
                    end)
                end,
            }))
            Lab.Run("T1")
            assert.are.equal("number", type(ms))
            assert.is_true(ok)
            assert.matches("loop: [%d%.]+ ms", joined(Lab.Result("T1")))
        end)

        it("Log never writes a secret and keeps the last 40 lines", function()
            local _, Lab = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Log("health %s", Harness.secret(50))
                    for i = 1, 45 do
                        ctx:Log("line %d", i)
                    end
                end,
            }))
            Lab.Run("T1")
            local record = Lab.Result("T1")
            assert.are.equal(40, #record.log)
            assert.are.equal("line 45", record.log[40])
            Lab.Register(spec({
                id = "T2",
                run = function(ctx)
                    ctx:Log("health %s", Harness.secret(50))
                    ctx:Check("secret", Harness.secret(true))
                end,
            }))
            Lab.Run("T2")
            local log = joined(Lab.Result("T2"))
            assert.matches("secret value was not logged", log)
            assert.matches("SECRET secret", log)
            assert.are.same({ passed = 0, failed = 0 }, Lab.Result("T2").checks)
        end)

        it("Cleanup runs on the next run and on reset, newest first", function()
            local _, Lab = boot()
            local calls = {}
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Cleanup(function()
                        calls[#calls + 1] = "first"
                    end)
                    ctx:Cleanup(function()
                        calls[#calls + 1] = "second"
                    end)
                end,
            }))
            Lab.Register(spec({ id = "T2" }))
            Lab.Run("T1")
            assert.are.same({}, calls)
            Lab.Run("T2")
            assert.are.same({ "second", "first" }, calls)
            Lab.Run("T1")
            Lab.Reset()
            assert.are.same({ "second", "first", "second", "first" }, calls)
            Lab.Reset()
            assert.are.equal(4, #calls)
            assert.are.equal("info", Lab.Result("T1").status, "results stay after a reset")
        end)

        it("After runs later, settles the status, and is dropped when another probe runs", function()
            local session, Lab = boot()
            local fired = 0
            Lab.Register(spec({
                run = function(ctx)
                    ctx:After(0.1, function()
                        fired = fired + 1
                        ctx:Check("later", true)
                    end)
                end,
            }))
            Lab.Register(spec({ id = "T2" }))
            Lab.Run("T1")
            assert.are.equal("waiting", Lab.Result("T1").status)
            session:flush()
            assert.are.equal(1, fired)
            assert.are.equal("pass", Lab.Result("T1").status)
            assert.is_nil(Lab.Result("T1").detail)
            Lab.Run("T1")
            Lab.Run("T2")
            session:flush()
            assert.are.equal(1, fired)
        end)

        it("After returns a handle whose Cancel settles a waiting run", function()
            local session, Lab = boot()
            local fired = false
            Lab.Register(spec({
                run = function(ctx)
                    local handle = ctx:After(180, function()
                        fired = true
                    end)
                    ctx:Check("done early", true)
                    handle:Cancel()
                    handle:Cancel()
                end,
            }))
            Lab.Run("T1")
            assert.are.equal("pass", Lab.Result("T1").status)
            session:flush()
            assert.is_false(fired)
        end)

        it("Stop settles a waiting run from its checks, and only says stopped with none", function()
            local _, Lab = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:After(180, function() end)
                    ctx:Check("seen", false)
                end,
            }))
            Lab.Register(spec({
                id = "T2",
                run = function(ctx)
                    ctx:After(180, function() end)
                end,
            }))
            Lab.Run("T1")
            assert.are.equal("waiting", Lab.Result("T1").status)
            Lab.Reset()
            assert.are.equal("fail", Lab.Result("T1").status)
            assert.is_nil(Lab.Result("T1").detail)
            Lab.Run("T2")
            Lab.Reset()
            assert.are.equal("info", Lab.Result("T2").status)
            assert.are.equal("Stopped before it finished.", Lab.Result("T2").detail)
        end)

        it("Blocked counts the run's blocked actions", function()
            local _, Lab = boot()
            local seen
            Lab.Register(spec({
                run = function(ctx)
                    seen = ctx:Blocked()
                end,
            }))
            Lab.Run("T1")
            assert.are.equal(0, seen)
        end)

        it("an error in a timer becomes the status error", function()
            local session, Lab = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:After(0, function()
                        error("late boom")
                    end)
                end,
            }))
            Lab.Run("T1")
            session:flush()
            assert.are.equal("error", Lab.Result("T1").status)
            assert.matches("late boom", Lab.Result("T1").detail)
        end)

        it("On listens for this run only", function()
            local session, Lab = boot()
            local seen = {}
            Lab.Register(spec({
                run = function(ctx)
                    assert(ctx:On("UNIT_HEALTH", function(event, unit)
                        seen[#seen + 1] = event .. ":" .. unit
                    end, "target"))
                end,
            }))
            Lab.Register(spec({ id = "T2" }))
            Lab.Run("T1")
            session:fire("UNIT_HEALTH", "target")
            assert.are.same({ "UNIT_HEALTH:target" }, seen)
            Lab.Run("T2")
            session:fire("UNIT_HEALTH", "target")
            assert.are.equal(1, #seen)
        end)

        it("Api and File report what is missing", function()
            local session, Lab = boot()
            local got = {}
            session.world.unknownFiles["Interface\\AddOns\\VaultLab\\Media\\Masks\\nope"] = true
            Lab.Register(spec({
                run = function(ctx)
                    got.after = ctx:Api("C_Timer.After")
                    got.gone = ctx:Api("C_NoSuchThing.Call")
                    got.known = ctx:File("Interface\\AddOns\\VaultLab\\Media\\Masks\\corner-round-32")
                    got.unknown = ctx:File("Interface\\AddOns\\VaultLab\\Media\\Masks\\nope")
                end,
            }))
            Lab.Run("T1")
            assert.are.equal("function", type(got.after))
            assert.is_nil(got.gone)
            assert.is_true(got.known)
            assert.is_false(got.unknown)
            assert.matches("missing: C_NoSuchThing.Call", joined(Lab.Result("T1")))
        end)

        it("logs blocked and forbidden actions against the probe", function()
            local session, Lab = boot()
            Lab.Register(spec())
            session:fire("ADDON_ACTION_BLOCKED", "VaultLab", "TargetFrame:SetParent()")
            assert.are.equal(1, #Lab.taint)
            Lab.Run("T1")
            session:fire("ADDON_ACTION_FORBIDDEN", "VaultLab", "CastSpellByName()")
            session:fire("ADDON_ACTION_BLOCKED", "OtherAddOn", "Foo()")
            local record = Lab.Result("T1")
            assert.are.equal(1, record.blocked)
            assert.matches("ADDON_ACTION_FORBIDDEN %(names VaultLab%): CastSpellByName", joined(record))
            assert.falsy(string.find(joined(record), "Foo", 1, true))
        end)

        it("also counts events whose first argument is not an AddOn name", function()
            local session, Lab = boot()
            Lab.Register(spec())
            Lab.Run("T1")
            session:fire("ADDON_ACTION_BLOCKED", true, "TargetFrame:SetParent()")
            local record = Lab.Result("T1")
            assert.are.equal(1, record.blocked)
            assert.matches("first argument boolean", joined(record))
        end)
    end)

    describe("the stage", function()
        it("clears and pools the objects of the last run", function()
            local _, Lab, Window = boot()
            local made = {}
            Lab.Register(spec({
                run = function(ctx)
                    local frame = ctx:Frame()
                    frame:SetSize(100, 100)
                    frame:SetPoint("CENTER")
                    local texture = ctx:Texture(frame, "ARTWORK")
                    texture:SetTexture("Interface\\Buttons\\WHITE8X8")
                    local mask = ctx:Mask(frame)
                    texture:AddMaskTexture(mask)
                    local text = ctx:Text(frame, 14)
                    text:SetText("hi")
                    made[#made + 1] = { frame = frame, texture = texture, mask = mask, text = text, stage = ctx.stage }
                end,
            }))
            Lab.Run("T1")
            local first = made[1]
            assert.are.equal(Window.Stage(), first.stage)
            assert.are.equal(first.stage, first.frame:GetParent())
            assert.are.equal(560, first.stage:GetWidth())
            assert.are.equal(380, first.stage:GetHeight())
            assert.is_true(first.frame:IsShown())
            assert.are.equal(1, first.texture:GetNumMaskTextures())
            Lab.Run("T1")
            local second = made[2]
            -- The same objects come back from the pool, reset and shown again.
            assert.are.equal(first.frame, second.frame)
            assert.are.equal(first.texture, second.texture)
            assert.are.equal(1, second.texture:GetNumMaskTextures())
            Lab.Reset()
            assert.is_false(second.frame:IsShown())
            assert.not_equal(second.stage, second.frame:GetParent())
            assert.are.equal(0, second.texture:GetNumMaskTextures())
            assert.is_nil(second.texture:GetTexture())
            assert.are.equal("", second.text:GetText())
        end)

        it("puts a template's scripts back, and never reuses a Secure template frame", function()
            local session, Lab = boot()
            local fromTemplate = function() end
            local create = session.env.CreateFrame
            session.env.CreateFrame = function(kind, name, parent, template)
                local frame = create(kind, name, parent, template)
                if template == "SomeTemplate" then
                    frame:SetScript("OnShow", fromTemplate)
                end
                return frame
            end
            local made = {}
            Lab.Register(spec({
                run = function(ctx)
                    local plain = ctx:Frame(nil, "SomeTemplate")
                    local secure = ctx:Frame(nil, "SecureUnitButtonTemplate", "Button")
                    made[#made + 1] = { plain = plain, secure = secure }
                    plain:SetScript("OnShow", function() end)
                    plain:SetScript("OnHide", function() end)
                end,
            }))
            Lab.Run("T1")
            Lab.Run("T1")
            assert.are.equal(made[1].plain, made[2].plain)
            assert.are_not.equal(made[1].secure, made[2].secure)
            assert.is_false(made[1].secure:IsShown())
            Lab.Reset()
            assert.are.equal(fromTemplate, made[2].plain:GetScript("OnShow"))
            assert.is_nil(made[2].plain:GetScript("OnHide"))
            session.env.CreateFrame = create
        end)

        it("keeps a protected frame until combat ends", function()
            local session, Lab = boot()
            local frame
            Lab.Register(spec({
                run = function(ctx)
                    frame = ctx:Frame()
                    frame._protected = true
                end,
            }))
            Lab.Run("T1")
            local isProtected = frame.IsProtected
            frame.IsProtected = function()
                return true
            end
            session:setCombat(true)
            Lab.Reset()
            assert.is_true(frame:IsShown())
            session:setCombat(false)
            assert.is_false(frame:IsShown())
            frame.IsProtected = isProtected
        end)
    end)

    describe("verdicts, notes and the report", function()
        it("stores the owner's verdict and note and reports them in a table", function()
            local _, Lab = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Ask("Round?")
                    ctx:Log("drew it")
                end,
            }))
            Lab.Register(spec({ id = "HD1", group = "HUD", title = "Not run" }))
            assert.is_false(Lab.SetVerdict("T1", "pass"), "no result yet")
            Lab.Run("T1")
            assert.is_true(Lab.SetVerdict("T1", "pass"))
            assert.is_false(Lab.SetVerdict("T1", "maybe"))
            Lab.SetNote("T1", "  corners | look fine \n ")
            local record = Lab.Result("T1")
            assert.are.equal("pass", record.verdict)
            assert.are.equal("corners | look fine", record.note)
            local report = Lab.Report()
            assert.matches("| Probe | Status | Verdict | Checks | Detail | Note |", report, nil)
            assert.truthy(string.find(report, "| T1 | ask | pass | 0 passed, 0 failed |", 1, true))
            assert.truthy(string.find(report, "corners \\| look fine", 1, true))
            assert.truthy(string.find(report, "| HD1 | not run |", 1, true))
            assert.truthy(string.find(report, "### T1: A test probe", 1, true))
            assert.truthy(string.find(report, "drew it", 1, true))
            assert.truthy(string.find(report, "Asked: Round?", 1, true))
        end)

        it("Clear forgets every result", function()
            local _, Lab = boot()
            Lab.Register(spec())
            Lab.Run("T1")
            Lab.Clear()
            assert.is_nil(Lab.Result("T1"))
        end)
    end)

    describe("the slash command", function()
        it("toggles the window, runs, lists, reports, resets and clears", function()
            local session, Lab, Window = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Result("info", "done")
                end,
            }))
            Lab.Register(spec({ id = "HD1", group = "HUD", title = "A HUD probe" }))
            assert.is_false(Window.IsShown())
            slash(session, "")
            assert.is_true(Window.IsShown())
            slash(session, "")
            assert.is_false(Window.IsShown())
            assert.matches("T1: info. done", slash(session, "run t1"))
            assert.is_true(Window.IsShown())
            assert.matches("No probe called X9", slash(session, "run X9"))
            assert.matches("Type /vlab run", slash(session, "run"))
            local list = slash(session, "list")
            assert.matches("Shapes:", list)
            assert.matches("%[I%] T1 A test probe", list)
            assert.matches("%[%-%] HD1 A HUD probe", list)
            slash(session, "report")
            assert.is_true(Window.parts.reportBox:IsShown())
            assert.matches("VaultLab report", Window.parts.reportBox.edit:GetText())
            assert.is_true(Window.parts.reportBox.edit._highlighted)
            assert.matches("undone", slash(session, "reset"))
            assert.matches("gone", slash(session, "clear"))
            assert.is_nil(Lab.Result("T1"))
            assert.matches("/vlab run <id>", slash(session, "what"))
        end)

        it("says when there are no probes", function()
            local session = boot()
            assert.matches("No probes", slash(session, "list"))
        end)
    end)

    describe("the window", function()
        it("lists probes with letters and drives the selected one", function()
            local session, Lab, Window = boot()
            Lab.Register(spec({
                run = function(ctx)
                    ctx:Ask("Looks right?")
                end,
            }))
            Lab.Register(spec({ id = "HD1", group = "HUD", needs = { combat = true } }))
            Window.Show()
            local parts = Window.parts
            assert.are.equal("T1", Window.Selected())
            assert.matches("T1: A test probe", parts.title:GetText())
            assert.matches("1%. Press Run%.", parts.steps:GetText())
            assert.matches("Expected: It works%.", parts.steps:GetText())
            session:script(parts.run, "OnClick", "LeftButton")
            assert.are.equal("ask", Lab.Result("T1").status)
            assert.matches("Needs your eyes: Looks right%?", parts.ask:GetText())
            session:script(parts.pass, "OnClick", "LeftButton")
            assert.are.equal("pass", Lab.Result("T1").verdict)
            session:script(parts.pass, "OnClick", "LeftButton")
            assert.is_nil(Lab.Result("T1").verdict, "a second click clears the verdict")
            session:script(parts.fail, "OnClick", "LeftButton")
            assert.are.equal("fail", Lab.Result("T1").verdict)
            parts.note:SetFocus()
            session:type(parts.note, "too soft")
            session:script(parts.note, "OnEnterPressed")
            assert.are.equal("too soft", Lab.Result("T1").note)
            Window.Select("HD1")
            session:script(parts.run, "OnClick", "LeftButton")
            assert.matches("Enter combat", parts.message:GetText())
            assert.is_nil(Lab.Result("HD1"))
            session:script(parts.report, "OnClick", "LeftButton")
            assert.is_true(parts.reportBox:IsShown())
            session:script(parts.close, "OnClick", "LeftButton")
            assert.is_false(Window.IsShown())
        end)

        it("keeps the report box read-only", function()
            local session, _, Window = boot()
            local text = Window.OpenReport()
            local edit = Window.parts.reportBox.edit
            session:type(edit, "typed over")
            assert.are.equal(text, edit:GetText())
        end)
    end)
end)
