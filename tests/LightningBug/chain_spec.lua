-- Lightning Bug when an AddOn that loads after it puts its own handler in the slot (ADR-0038):
-- "displaced" until an error comes through, "chained" once one does, naming the wrapper from the
-- stack or from the moment the slot changed, no chat line at login, and /lbug test. The wrappers
-- here are written for the specs; nothing is copied from any AddOn.

local ADDON = "!LightningBug"

--- Loads Lightning Bug, then runs `before(session)` (AddOns that load after it), then logs in.
local function boot(before)
    local session = Harness.new()
    session:load(ADDON)
    if before then
        before(session)
    end
    session:fire("PLAYER_LOGIN")
    session:fire("PLAYER_ENTERING_WORLD", true, false)
    session:flush()
    return session, session.ns[ADDON]
end

--- An AddOn named `name` that sets its handler as its files load. `style`: "message" passes on
--- only the message, "all" passes on every argument, "tail" passes on the message with a tail
--- call, "none" passes nothing on. `title` is its .toc title (default: the name). Returns what
--- the wrapper received.
local function wrapper(session, name, style, title)
    local received = {}
    session:plugin(name, { Title = title or name }, function(env)
        local previous = env.geterrorhandler()
        if style == "tail" then
            env.seterrorhandler(function(message)
                received[#received + 1] = message
                return previous(message)
            end)
        elseif style == "message" then
            env.seterrorhandler(function(message)
                received[#received + 1] = message
                previous(message)
            end)
        elseif style == "all" then
            env.seterrorhandler(function(message, ...)
                received[#received + 1] = message
                previous(message, ...)
            end)
        else
            env.seterrorhandler(function(message)
                received[#received + 1] = message
            end)
        end
    end)
    return received
end

local function raise(session, message, ...)
    session.env.geterrorhandler()(message, ...)
end

local function slash(session, input)
    session.env.SlashCmdList.LIGHTNINGBUG(input)
end

local function chatMatching(session, pattern, from)
    local found = {}
    local chat = session:chat()
    for i = from or 1, #chat do
        if string.find(chat[i], pattern) then
            found[#found + 1] = chat[i]
        end
    end
    return found
end

local function tooltip(session, ns)
    session:script(ns.Button.Frame(), "OnEnter")
    return table.concat(session.env.GameTooltip._lines, "\n")
end

--- A stack as debugstack sees it from inside our handler (levels 1 to 3 are ours), with
--- `tails` "(tail call)" lines right below the handler (wrappers that passed the error on with a
--- tail call), the wrappers' frames, then the client's frame, then the faulting code. Sets the
--- heights so that GetCallstackHeight() - (GetErrorCallstackHeight() - 1) is the faulting code's
--- level minus `tails`: the heights don't count tail calls, debugstack does (Bugsy measured the
--- shift, research 10). debuglocals returns the level it read. Returns the debugstack levels
--- asked for, and the faulting level.
local function fakeStack(session, wrappers, tails)
    local lines = {
        '[string "@Interface/AddOns/!LightningBug/Capture.lua"]:1: in function <Capture.lua:1>',
        "[C]: in function 'pcall'",
        '[string "@Interface/AddOns/!LightningBug/Capture.lua"]:2: in function <Capture.lua:2>',
    }
    for _ = 1, tails or 0 do
        lines[#lines + 1] = "(tail call): ?"
    end
    for _, line in ipairs(wrappers) do
        lines[#lines + 1] = line
    end
    lines[#lines + 1] = "[C]: in function 'error'"
    local faulting = #lines + 1
    lines[#lines + 1] = '[string "@Interface/AddOns/Faulty/Core.lua"]:7: in function <Core.lua:5>'
    lines[#lines + 1] = '[string "@Interface/AddOns/Faulty/Init.lua"]:3: in main chunk'
    session.world.callstackHeight = 20
    session.world.errorCallstackHeight = 20 - (faulting - (tails or 0)) + 1
    local levels = {}
    session.env.debugstack = function(level)
        levels[#levels + 1] = level
        return table.concat(lines, "\n", level) .. "\n"
    end
    session.env.debuglocals = function(level)
        return "level = " .. tostring(level) .. "\n"
    end
    return levels, faulting
end

local function scansAt(levels, level)
    local n = 0
    for _, seen in ipairs(levels) do
        if seen == level then
            n = n + 1
        end
    end
    return n
end

describe("another AddOn takes the slot", function()
    it("prints no chat line at login, and says it quietly in status, tooltip and window", function()
        local session, ns = boot(function(s)
            wrapper(s, "LoggerOne", "message")
        end)
        assert.are.equal("displaced", ns.Capture.mode)
        assert.are.same({ "LoggerOne" }, ns.Capture.takers)
        assert.are.same({}, chatMatching(session, "error handler"))
        assert.are.same({}, chatMatching(session, "may not reach"))
        slash(session, "status")
        local line = chatMatching(session, "took over the error handler")
        assert.are.equal(1, #line)
        assert.matches("first noticed when LoggerOne loaded", line[1])
        assert.matches("Most AddOns that do this pass errors on", line[1])
        assert.matches("/lbug test", line[1])
        assert.matches("Another AddOn took over the error handler", tooltip(session, ns))
        ns.Window.Show()
        local status = ns.Window.Status():GetText()
        assert.matches("waiting for an error to confirm", status)
        assert.is_nil(string.find(status, "|cffff6060", 1, true))
        assert.is_false(ns.Button.IsWarningShown())
        -- Opening the window re-checks the slot; still no chat line.
        assert.are.same({}, chatMatching(session, "^.-Lightning Bug|r another AddOn"))
    end)

    it("turns displaced into chained when an error comes through, and names the wrapper", function()
        local session, ns = boot(function(s)
            wrapper(s, "LoggerOne", "all")
        end)
        local levels = fakeStack(session, {
            '[string "@Interface\\AddOns\\LoggerOne\\Core.lua"]:20: in function <Core.lua:12>',
        })
        raise(session, "oops", "extra", 3)
        assert.are.equal("chained", ns.Capture.mode)
        assert.are.same({ "LoggerOne" }, ns.Capture.wrappers)
        assert.are.equal(0, ns.Capture.internalErrors)
        session:flush()
        -- The stack starts at the faulting code, not at the wrapper, so the wrapper is not blamed.
        local problem = ns.Store.Problems()[1]
        assert.are.equal("Faulty", problem.addon)
        assert.matches('^%[string "@Interface/AddOns/Faulty/Core.lua"%]:7', problem.stack)
        assert.are.same({ 4, 6 }, levels) -- the wrapper scan, then the capture
        -- The texts say so, with no warning colour.
        slash(session, "status")
        assert.are.equal(1, #chatMatching(session, "catching errors%. Errors reach Lightning Bug through LoggerOne"))
        assert.matches("through LoggerOne", tooltip(session, ns))
        ns.Window.Show()
        local status = ns.Window.Status():GetText()
        assert.matches("errors reach Lightning Bug through LoggerOne", status)
        assert.is_nil(string.find(status, "|cffff6060", 1, true))
        -- Still errors reach Blizzard's handler at the end of the chain.
        assert.are.same({ "oops" }, session:errors())
    end)

    it("works with a wrapper that passes on only the message", function()
        local session, ns = boot(function(s)
            wrapper(s, "LoggerTwo", "message")
        end)
        raise(session, "Interface/AddOns/Foo/A.lua:1: one", "dropped")
        assert.are.equal("chained", ns.Capture.mode)
        session:flush()
        assert.are.equal(1, #ns.Store.Problems())
        assert.are.equal("Foo", ns.Store.Problems()[1].addon)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("names nested wrappers innermost first, and none without a stack height", function()
        local session, ns = boot(function(s)
            wrapper(s, "LoggerOne", "message")
            wrapper(s, "LoggerTwo", "all")
        end)
        assert.are.same({ "LoggerOne", "LoggerTwo" }, ns.Capture.takers)
        fakeStack(session, {
            '[string "@Interface/AddOns/LoggerOne/Core.lua"]:20: in function <Core.lua:12>',
            "(tail call): ?",
            '[string "@Interface/AddOns/Blizzard_SharedXMLBase/ErrorUtil.lua"]:4: in function <ErrorUtil.lua:2>',
            '[string "@Interface/AddOns/LoggerTwo/Core.lua"]:9: in function <Core.lua:8>',
        })
        raise(session, "oops")
        assert.are.same({ "LoggerOne", "LoggerTwo" }, ns.Capture.wrappers)

        local plain, plainNs = boot(function(s)
            wrapper(s, "LoggerOne", "message")
        end)
        raise(plain, "oops") -- the stub gives no error stack height
        assert.are.equal("chained", plainNs.Capture.mode)
        assert.are.same({}, plainNs.Capture.wrappers)
        slash(plain, "status")
        assert.are.equal(
            1,
            #chatMatching(plain, "through another AddOn's error handler %(first noticed when LoggerOne loaded%)")
        )
    end)

    it("reads the stack for wrappers once per slot holder, not once per error", function()
        local session, ns = boot(function(s)
            wrapper(s, "LoggerOne", "all")
        end)
        local levels = fakeStack(session, {
            '[string "@Interface/AddOns/LoggerOne/Core.lua"]:20: in function <Core.lua:12>',
        })
        for _ = 1, 50 do
            raise(session, "oops")
        end
        local scans = 0
        for _, level in ipairs(levels) do
            if level == 4 then
                scans = scans + 1
            end
        end
        assert.are.equal(1, scans)
        assert.are.equal(51, #levels) -- 50 captures and one scan
        -- A new holder wrapping the old one: displaced until its first error, then one more scan.
        wrapper(session, "LoggerThree", "message")
        assert.are.equal("displaced", ns.Capture.mode)
        raise(session, "oops")
        raise(session, "oops")
        assert.are.equal("chained", ns.Capture.mode)
        scans = 0
        for _, level in ipairs(levels) do
            if level == 4 then
                scans = scans + 1
            end
        end
        assert.are.equal(2, scans)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("never errors inside the handler when the stack can't be read", function()
        local session, ns = boot(function(s)
            wrapper(s, "LoggerOne", "all")
        end)
        session.world.callstackHeight, session.world.errorCallstackHeight = 20, 10
        local calls = 0
        session.env.debugstack = function(level)
            if level then
                calls = calls + 1 -- Lightning Bug's calls; the stub's Blizzard handler passes no level
            end
            if level == 4 then
                return Harness.secret("secret stack")
            end
            return "x"
        end
        raise(session, "oops")
        assert.are.equal("chained", ns.Capture.mode)
        assert.are.same({}, ns.Capture.wrappers)
        -- Broken for Lightning Bug only (it passes a level); the stub's Blizzard handler passes none.
        session.env.debugstack = function(level)
            if level then
                error("debugstack broke")
            end
            return "x"
        end
        wrapper(session, "LoggerTwo", "all")
        raise(session, "oops")
        assert.are.equal(2, ns.Capture.internalErrors) -- the scan and the capture: counted, never raised
        assert.are.equal(2, calls)
    end)

    it("stays displaced when the new holder passes nothing on", function()
        local session, ns = boot(function(s)
            wrapper(s, "Swallower", "none")
        end)
        raise(session, "oops")
        session:flush()
        assert.are.equal("displaced", ns.Capture.mode)
        assert.are.equal(0, #ns.Store.Problems())
        assert.are.same({}, chatMatching(session, "error handler"))
    end)

    it("goes back to native when its own handler is put back", function()
        local session, ns = boot()
        local ours = session.env.geterrorhandler()
        wrapper(session, "LoggerOne", "message")
        assert.are.equal("displaced", ns.Capture.mode)
        session.env.seterrorhandler(ours)
        session:fire("ADDON_LOADED", "Other")
        assert.are.equal("native", ns.Capture.mode)
        assert.are.same({}, ns.Capture.takers)
    end)

    it("corrects the stack level for one or two wrappers that tail-call the next handler", function()
        for tails = 1, 2 do
            local session, ns = boot(function(s)
                wrapper(s, "LoggerOne", "tail")
                if tails == 2 then
                    wrapper(s, "LoggerTwo", "tail")
                end
            end)
            ns.Store.Set("locals", true)
            local levels, faulting = fakeStack(session, {}, tails)
            raise(session, "oops")
            raise(session, "oops again")
            assert.are.equal("chained", ns.Capture.mode)
            assert.are.equal(0, ns.Capture.internalErrors)
            -- No names from tail calls; the load-time names stay.
            assert.are.same({}, ns.Capture.wrappers)
            -- One scan, then both captures read the faulting code's level, stack and locals.
            assert.are.same({ 4, faulting, faulting }, levels)
            session:flush()
            for _, problem in ipairs(ns.Store.Problems()) do
                assert.are.equal("Faulty", problem.addon)
                assert.matches('^%[string "@Interface/AddOns/Faulty/Core.lua"%]:7', problem.stack)
                assert.are.equal("level = " .. faulting .. "\n", problem.locals)
            end
            assert.are.equal(2, #ns.Store.Problems())
            -- With no stack height the fallback level skips the tail calls too.
            session.world.errorCallstackHeight = nil
            raise(session, "direct")
            assert.are.equal(4 + tails, levels[#levels])
        end
    end)

    it("names a wrapper from a later error when the first one had no stack height", function()
        local session, ns = boot(function(s)
            wrapper(s, "LoggerOne", "all")
        end)
        fakeStack(session, {
            '[string "@Interface/AddOns/LoggerOne/Core.lua"]:20: in function <Core.lua:12>',
        })
        session.world.errorCallstackHeight = nil
        raise(session, "caught by a library")
        assert.are.equal("chained", ns.Capture.mode)
        assert.are.same({}, ns.Capture.wrappers)
        fakeStack(session, {
            '[string "@Interface/AddOns/LoggerOne/Core.lua"]:20: in function <Core.lua:12>',
        })
        raise(session, "oops")
        assert.are.same({ "LoggerOne" }, ns.Capture.wrappers)
        -- Named once; later errors don't scan again.
        local levels = fakeStack(session, {
            '[string "@Interface/AddOns/LoggerOne/Core.lua"]:20: in function <Core.lua:12>',
        })
        raise(session, "oops")
        raise(session, "oops")
        assert.are.equal(0, scansAt(levels, 4))
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("does not name a Blizzard module that loads after a handler set later", function()
        local session, ns = boot()
        session.env.seterrorhandler(function() end) -- set in an event, after login
        session:fire("ADDON_LOADED", "Blizzard_Collections")
        assert.are.equal("displaced", ns.Capture.mode)
        assert.are.same({}, ns.Capture.takers)
        slash(session, "status")
        assert.are.same({}, chatMatching(session, "first noticed when"))
    end)

    it("says in status when the slot was first seen changed, and by what kind of handler", function()
        local session = boot(function(s)
            wrapper(s, "LoggerOne", "message")
        end)
        slash(session, "status")
        local line = chatMatching(session, "first seen changed")
        assert.are.equal(1, #line)
        assert.matches("when LoggerOne loaded", line[1])
        assert.matches("not the one that held it before", line[1])
    end)

    it("names a Blizzard module as the moment, not as the taker, and spots a restored handler", function()
        local session = Harness.new()
        local original = function() end
        session.env.seterrorhandler(original)
        session:load(ADDON)
        local ns = session.ns[ADDON]
        session.env.seterrorhandler(original) -- the handler from before Lightning Bug, put back
        session:fire("ADDON_LOADED", "Blizzard_Collections")
        assert.are.same({}, ns.Capture.takers)
        slash(session, "status")
        local line = chatMatching(session, "first seen changed")
        assert.are.equal(1, #line)
        assert.matches("when Blizzard_Collections loaded", line[1])
        assert.matches("the handler that held the slot before Lightning Bug loaded", line[1])
    end)

    it("says at login when the slot changed after every AddOn loaded", function()
        local session = Harness.new()
        session:load(ADDON)
        session.env.seterrorhandler(function() end)
        session:fire("PLAYER_LOGIN")
        slash(session, "status")
        assert.matches("at login, after every AddOn had loaded", chatMatching(session, "first seen changed")[1])
    end)

    it("shows AddOn titles, not folder names, without colour codes", function()
        local session, ns = boot(function(s)
            wrapper(s, "TalentsBook", "all", "|cff33ff99Talents|r Forever")
        end)
        slash(session, "status")
        assert.are.equal(1, #chatMatching(session, "first noticed when Talents Forever loaded", 1))
        fakeStack(session, {
            '[string "@Interface/AddOns/TalentsBook/Core.lua"]:20: in function <Core.lua:12>',
        })
        raise(session, "oops")
        assert.are.same({ "TalentsBook" }, ns.Capture.wrappers)
        local from = #session:chat() + 1
        slash(session, "status")
        assert.are.equal(1, #chatMatching(session, "through Talents Forever, which passes", from))
        assert.are.equal("Unknown", ns.Replace.Names({ "Unknown" })) -- not installed: the folder name
    end)

    it("keeps the blocked chat line as it was", function()
        local session = Harness.new()
        session:takeHandlerSlot("!BugGrabber", { global = "BugGrabber" })
        session:boot({ ADDON })
        local ns = session.ns[ADDON]
        wrapper(session, "LoggerOne", "all")
        assert.are.equal("blocked", ns.Capture.mode)
        assert.are.equal(1, #chatMatching(session, "BugGrabber is blocking Lightning Bug.*/lbug replace"))
        assert.are.same({}, ns.Capture.takers)
    end)
end)

describe("/lbug test", function()
    local function tested(before)
        local session, ns = boot(before)
        session.world.timerErrors = true
        local from = #session:chat() + 1
        slash(session, "test")
        session:flush()
        return session, ns, from
    end

    it("warns first, raises one labelled error, and confirms the chain", function()
        local session, ns, from = tested(function(s)
            wrapper(s, "LoggerOne", "message")
        end)
        local chat = session:chat()
        assert.matches("raising one harmless test error", chat[from])
        assert.matches("other AddOns that log errors", chat[from])
        assert.are.equal(1, #chatMatching(session, "the test error arrived%. Errors reach Lightning Bug through", from))
        assert.are.equal("chained", ns.Capture.mode)
        local problems = ns.Store.Problems()
        assert.are.equal(1, #problems)
        assert.matches(ns.Capture.TEST_MESSAGE, problems[1].message, nil, true)
        assert.matches("A test error from /lbug test", ns.Text.Meaning(problems[1].message))
        -- Every handler in the chain saw it, Blizzard's included.
        assert.are.equal(1, #session:errors())
    end)

    it("says the error arrived directly in native mode", function()
        local session, _, from = tested()
        assert.are.equal(1, #chatMatching(session, "arrived: Lightning Bug catches errors itself", from))
    end)

    it("says when the error never arrived", function()
        local session, ns, from = tested(function(s)
            wrapper(s, "Swallower", "none")
        end)
        assert.are.equal(1, #chatMatching(session, "did not arrive%. The AddOn that took over", from))
        assert.are.equal("displaced", ns.Capture.mode)
        assert.are.equal(0, #ns.Store.Problems())
    end)

    it("refuses while blocked and while a test is running", function()
        local session = Harness.new()
        session:takeHandlerSlot("SomeCatcher")
        session:boot({ ADDON })
        local from = #session:chat() + 1
        slash(session, "test")
        assert.are.equal(1, #chatMatching(session, "can't reach Lightning Bug while it is blocked", from))
        assert.are.equal(0, #session.world.timers)

        local native = boot()
        slash(native, "test")
        local before = #native:chat()
        slash(native, "test")
        assert.are.equal(1, #chatMatching(native, "already running", before + 1))
    end)
end)
