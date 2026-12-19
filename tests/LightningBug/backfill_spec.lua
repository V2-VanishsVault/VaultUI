-- Lightning Bug's back-fill from Blizzard's error frame (ADR-0022): errors the game recorded in
-- ScriptErrorsFrame.errorData (and ScriptErrors.unhandledErrors) before Lightning Bug loaded are
-- copied once, with their counts, read-only, secret-safe, and filtered by the settings.

local ADDON = "!LightningBug"
-- What the stub's debugstack returns, so a back-filled error and a live repeat share a signature.
local STACK = '[string "@Interface/AddOns/Test/Test.lua"]:1: in function <Test.lua:1>\n[C]: in ?\n'

--- Adds an entry to Blizzard's error frame the way Blizzard_ScriptErrorsFrame stores one, and
--- registers it so the stub's Blizzard handler counts later repeats on the same entry.
local function blizzardError(session, entry)
    local data = session.env.ScriptErrorsFrame.errorData
    local stored = {
        count = entry.count or 1,
        message = entry.message,
        messageType = entry.messageType or 0,
        time = "Thu Jan  1 00:00:00 2026",
        stack = entry.stack or STACK,
        locals = entry.locals or "<none>",
    }
    table.insert(data, stored)
    if type(stored.message) == "string" then
        session.world.scriptErrorsSeen[stored.message .. "\n" .. stored.stack] = #data
    end
    return stored
end

local function boot(session, extra)
    local names = { ADDON }
    for _, name in ipairs(extra or {}) do
        names[#names + 1] = name
    end
    session:boot(names)
    return session.ns[ADDON]
end

local function saved(settings)
    return { saved = { LightningBugDB = { schema = 1, session = 1, settings = settings } } }
end

describe("the back-fill from Blizzard's error frame", function()
    it("imports errors recorded before load once, with their counts, and marks them", function()
        local session = Harness.new()
        blizzardError(session, { message = "Interface/AddOns/Early/A.lua:4: early", count = 3 })
        local ns = boot(session)
        local list = ns.Store.Problems()
        assert.are.equal(1, #list)
        assert.are.equal(3, list[1].count)
        assert.are.equal("Early", list[1].addon)
        assert.are.equal("blizzard", list[1].source)
        assert.is_nil(list[1].locals)
        assert.are.equal(3, ns.Store.Stats().errors)
        assert.are.equal(1, ns.Capture.backfilled)
        assert.matches("before Lightning Bug loaded", ns.Text.Report(list[1]))
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("never writes to Blizzard's tables", function()
        local session = Harness.new()
        blizzardError(session, { message = "Interface/AddOns/Early/A.lua:4: early", count = 2, locals = "x = 1" })
        session.env.ScriptErrors.unhandledErrors[1] = { errorMessage = "Interface/AddOns/Early/B.lua:1: waiting" }
        local before = session.env.CopyTable(session.env.ScriptErrorsFrame.errorData)
        local pending = session.env.CopyTable(session.env.ScriptErrors.unhandledErrors)
        boot(session)
        assert.are.same(before, session.env.ScriptErrorsFrame.errorData)
        assert.are.same(pending, session.env.ScriptErrors.unhandledErrors)
    end)

    it("never counts an error twice when it repeats later through the chained handler", function()
        local session = Harness.new()
        local message = "Interface/AddOns/Early/A.lua:4: early"
        local entry = blizzardError(session, { message = message, count = 2 })
        local ns = boot(session)
        session.env.geterrorhandler()(message)
        assert.are.equal(3, entry.count) -- Blizzard's frame counted the repeat, through our chain
        session:flush()
        -- Moments that re-check the handler slot must not read Blizzard's frame again.
        session:fire("ADDON_LOADED", "Other")
        session:fire("PLAYER_LOGIN")
        ns.Window.Show()
        session:flush()
        local list = ns.Store.Problems()
        assert.are.equal(1, #list)
        assert.are.equal(3, list[1].count) -- 2 copied at load, 1 caught live
        assert.are.equal(3, ns.Store.Stats().errors)
        assert.are.equal(1, ns.Capture.backfilled)
    end)

    it("hides secret entries and never reads them", function()
        -- secretTypes: type() on a secret says "number" or "string", as in game, so only the
        -- issecretvalue checks keep the back-fill from comparing or concatenating one.
        for _, locals in ipairs({ false, true }) do
            local session = Harness.new({
                secretTypes = true,
                saved = { LightningBugDB = { schema = 1, session = 1, settings = { locals = locals } } },
            })
            blizzardError(session, {
                message = Harness.secret("Interface/AddOns/Early/A.lua:4: secret"),
                stack = Harness.secret("stack"),
                locals = Harness.secret("locals"),
                count = Harness.secret(5),
                messageType = Harness.secret(0),
            })
            local ns = boot(session)
            local list = ns.Store.Problems()
            assert.are.equal(1, #list)
            assert.is_true(list[1].hidden)
            assert.is_nil(list[1].message)
            assert.is_nil(list[1].stack)
            assert.is_nil(list[1].locals)
            assert.are.equal(1, list[1].count)
            assert.are.equal(0, ns.Capture.internalErrors)
        end
    end)

    it("keeps going after an entry it cannot read, and counts that entry as hidden", function()
        local session = Harness.new()
        blizzardError(session, { message = "Interface/AddOns/Early/A.lua:4: first" })
        table.insert(
            session.env.ScriptErrorsFrame.errorData,
            setmetatable({}, {
                __index = function()
                    error("no access")
                end,
            })
        )
        blizzardError(session, { message = "Interface/AddOns/Early/C.lua:4: last" })
        local ns = boot(session)
        local words, hidden = {}, 0
        for _, problem in ipairs(ns.Store.Problems()) do
            if problem.hidden then
                hidden = hidden + problem.count
            else
                words[#words + 1] = problem.message
            end
        end
        table.sort(words)
        assert.are.same({ "Interface/AddOns/Early/A.lua:4: first", "Interface/AddOns/Early/C.lua:4: last" }, words)
        assert.are.equal(1, hidden)
        assert.are.equal(1, ns.Capture.internalErrors)
    end)

    it("counts entries it may not index as hidden problems, without touching them", function()
        local session = Harness.new()
        blizzardError(session, { message = "Interface/AddOns/Early/A.lua:4: first" })
        local locked = { message = "should never be read" }
        session.world.lockedTables[locked] = true
        table.insert(session.env.ScriptErrorsFrame.errorData, locked)
        table.insert(session.env.ScriptErrorsFrame.errorData, Harness.secret({ message = "secret entry" }))
        blizzardError(session, { message = "Interface/AddOns/Early/C.lua:4: last" })
        local ns = boot(session)
        local hidden, plain = 0, 0
        for _, problem in ipairs(ns.Store.Problems()) do
            if problem.hidden then
                hidden = hidden + problem.count
                assert.are.equal("blizzard", problem.source)
            else
                plain = plain + 1
            end
        end
        assert.are.equal(2, hidden)
        assert.are.equal(2, plain)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("keeps locals only when the locals setting is on", function()
        local off = Harness.new()
        blizzardError(off, { message = "Interface/AddOns/Early/A.lua:4: early", locals = "x = 1" })
        assert.is_nil(boot(off).Store.Problems()[1].locals)

        local on = Harness.new(saved({ locals = true }))
        blizzardError(on, { message = "Interface/AddOns/Early/A.lua:4: early", locals = "x = 1" })
        assert.are.equal("x = 1", boot(on).Store.Problems()[1].locals)

        local none = Harness.new(saved({ locals = true }))
        blizzardError(none, { message = "Interface/AddOns/Early/A.lua:4: early" })
        assert.is_nil(boot(none).Store.Problems()[1].locals) -- Blizzard's "<none>" is not kept
    end)

    it("imports warnings only when the warnings setting is on", function()
        local off = Harness.new()
        blizzardError(off, { message = "Deprecated call", messageType = 1, stack = "" })
        assert.are.equal(0, #boot(off).Store.Problems())

        local on = Harness.new(saved({ warnings = true }))
        blizzardError(on, { message = "Deprecated call", messageType = 1, stack = "" })
        local problem = boot(on).Store.Problems()[1]
        assert.are.equal("warning", problem.kind)
        assert.are.equal("[Lua warning] Deprecated call", problem.message)
        assert.is_nil(problem.stack)
    end)

    it("imports errors still waiting for Blizzard's frame", function()
        local session = Harness.new(saved({ locals = true }))
        session.env.ScriptErrors.unhandledErrors[1] = {
            errorMessage = "Interface/AddOns/Early/B.lua:1: waiting",
            stack = STACK,
            locals = "y = 2",
        }
        local list = boot(session).Store.Problems()
        assert.are.equal(1, #list)
        assert.are.equal("Early", list[1].addon)
        assert.are.equal("y = 2", list[1].locals)
        assert.are.equal("blizzard", list[1].source)
    end)

    it("works while blocked too", function()
        local session = Harness.new()
        blizzardError(session, { message = "Interface/AddOns/Early/A.lua:4: early" })
        session:takeHandlerSlot("!BugGrabber", { global = "BugGrabber" })
        local ns = boot(session)
        assert.are.equal("blocked", ns.Capture.mode)
        assert.are.equal(1, #ns.Store.Problems())
    end)

    it("keeps at most BACKFILL_MAX problems and counts the rest as left out, not as a flood", function()
        local session = Harness.new()
        local extra = 5
        for i = 1, 100 + extra do
            blizzardError(session, { message = "Interface/AddOns/Early/F" .. i .. ".lua:1: many" })
        end
        local ns = boot(session)
        assert.are.equal(ns.Capture.BACKFILL_MAX, ns.Capture.backfilled)
        assert.are.equal(100 + extra - ns.Capture.BACKFILL_MAX, ns.Capture.backfillSkipped)
        assert.are.equal(0, ns.Capture.dropped)
    end)

    it("does not let warnings the settings throw away use up the cap or the count", function()
        local session = Harness.new()
        for i = 1, 100 do
            blizzardError(session, { message = "Deprecated call " .. i, messageType = 1, stack = "" })
        end
        blizzardError(session, { message = "Interface/AddOns/Early/A.lua:4: the real one" })
        local ns = boot(session)
        local list = ns.Store.Problems()
        assert.are.equal(1, #list)
        assert.are.equal("Interface/AddOns/Early/A.lua:4: the real one", list[1].message)
        assert.are.equal(1, ns.Capture.backfilled)
        assert.are.equal(0, ns.Capture.backfillSkipped)
        assert.are.equal(0, ns.Capture.dropped)
        local from = #session:chat() + 1
        session.env.SlashCmdList.LIGHTNINGBUG("status")
        local chat = table.concat(session:chat(), "\n", from)
        assert.matches("1 read from the game's own error list at load", chat)
        assert.is_nil(string.find(chat, "flood", 1, true))
    end)

    it("groups a back-filled error with its live repeat when the message has control bytes", function()
        local session = Harness.new()
        local message = "Interface/AddOns/Early/A.lua:4: bad \1 byte"
        -- Before Lightning Bug loads, the error reaches Blizzard's frame, which stores it escaped.
        session.env.geterrorhandler()(message)
        assert.are.equal(
            "Interface/AddOns/Early/A.lua:4: bad \\1 byte",
            session.env.ScriptErrorsFrame.errorData[1].message
        )
        local ns = boot(session)
        session.env.geterrorhandler()(message)
        session:flush()
        local list = ns.Store.Problems()
        assert.are.equal(1, #list)
        assert.are.equal(2, list[1].count)
    end)

    it("groups a back-filled error with its live repeat when the stack has control bytes", function()
        local session = Harness.new()
        session.world.stack = '[string "@Interface/AddOns/Early/A.lua"]:4: in function <A.lua:4> \2\n[C]: in ?\n'
        local message = "Interface/AddOns/Early/A.lua:4: early"
        session.env.geterrorhandler()(message)
        assert.matches("\\2", session.env.ScriptErrorsFrame.errorData[1].stack)
        local ns = boot(session)
        session.env.geterrorhandler()(message)
        session:flush()
        local list = ns.Store.Problems()
        assert.are.equal(1, #list)
        assert.are.equal(2, list[1].count)
    end)

    it("leaves a forbidden error frame alone, and says in /lbug status it could not read it", function()
        local session = Harness.new()
        blizzardError(session, { message = "Interface/AddOns/Early/A.lua:4: early" })
        session.env.ScriptErrorsFrame._forbidden = true
        local ns = boot(session)
        assert.are.equal(0, #ns.Store.Problems())
        assert.are.equal(0, ns.Capture.backfilled)
        assert.are.equal(0, ns.Capture.internalErrors)
        assert.is_true(ns.Capture.backfillUnreadable)
        session.env.SlashCmdList.LIGHTNINGBUG("status")
        assert.matches("could not be read", table.concat(session:chat(), "\n"))
    end)

    it("reads at most READ_MAX entries at load and counts the rest as left out", function()
        local session = Harness.new()
        local extra = 5
        for i = 1, 1000 + extra do
            blizzardError(session, { message = "Deprecated call " .. i, messageType = 1, stack = "" })
        end
        local ns = boot(session)
        assert.are.equal(1000, ns.Capture.READ_MAX)
        assert.are.equal(extra, ns.Capture.backfillSkipped)
        assert.are.equal(0, ns.Capture.backfilled) -- warnings are off by default
        assert.are.equal(0, ns.Capture.dropped)
    end)

    it("counts an entry once when its count is not a whole number of 1 or more", function()
        local session = Harness.new()
        local counts = { zero = 0, negative = -3, fraction = 2.5 }
        for name, count in pairs(counts) do
            blizzardError(session, { message = "Interface/AddOns/Early/" .. name .. ".lua:1: odd", count = count })
        end
        local ns = boot(session)
        local found = {}
        for _, problem in ipairs(ns.Store.Problems()) do
            found[string.match(problem.message, "Early/(%a+)%.lua")] = problem.count
        end
        assert.are.same({ zero = 1, negative = 1, fraction = 2 }, found)
    end)

    it("counts a broken error frame as an internal error and still installs", function()
        local session = Harness.new()
        session.env.ScriptErrorsFrame = setmetatable({}, {
            __index = function()
                error("boom")
            end,
        })
        local ns = boot(session)
        assert.are.equal("native", ns.Capture.mode)
        assert.are.equal(1, ns.Capture.internalErrors)
        assert.are.equal(0, #ns.Store.Problems())
    end)

    it("does nothing when Blizzard's frame is missing", function()
        local session = Harness.new()
        session.env.ScriptErrorsFrame = nil
        session.env.ScriptErrors = nil
        local ns = boot(session)
        assert.are.equal(0, ns.Capture.backfilled)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)
end)
