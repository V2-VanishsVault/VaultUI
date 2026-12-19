-- Lightning Bug: the handler, the queue and drain, problems and their caps, secret-safe capture,
-- blocked actions, persistence, and the button, window and slash command. Blocked mode and
-- replacing BugGrabber are in blocked_spec.lua; the back-fill from Blizzard's error frame is in
-- backfill_spec.lua.

local ADDON = "!LightningBug"

local function boot(opts, extra)
    local session = Harness.new(opts)
    local names = { ADDON }
    for _, name in ipairs(extra or {}) do
        names[#names + 1] = name
    end
    session:boot(names)
    return session, session.ns[ADDON]
end

local function raise(session, message, ...)
    session.env.geterrorhandler()(message, ...)
end

local function problems(ns, filter)
    return ns.Store.Problems(filter)
end

describe("the error handler", function()
    it("is installed at load and passes each error on to the one it replaced", function()
        local session, ns = boot()
        assert.are.equal("native", ns.Capture.mode)
        assert.is_true(ns.Capture.IsOurs(session.env.geterrorhandler()))
        raise(session, "Interface/AddOns/Foo/Core.lua:12: attempt to index a nil value")
        assert.are.same({ "Interface/AddOns/Foo/Core.lua:12: attempt to index a nil value" }, session:errors())
        assert.are.equal(0, #problems(ns))
        session:flush()
        local list = problems(ns)
        assert.are.equal(1, #list)
        assert.are.equal("Foo", list[1].addon)
        assert.is_true(list[1].sure)
        assert.are.equal(1, list[1].count)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("groups repeats whose numbers and addresses differ, and splits different places", function()
        local session, ns = boot()
        raise(session, "Interface/AddOns/Foo/Core.lua:12: bad value table: 0000020F8A3C1B40 at 3")
        raise(session, "Interface/AddOns/Foo/Core.lua:12: bad value table: 0000020F8A3C9999 at 7")
        raise(session, "Interface/AddOns/Foo/Core.lua:40: bad value table: 0000020F8A3C9999 at 7")
        session:flush()
        local list = problems(ns)
        assert.are.equal(2, #list)
        assert.are.equal(1, list[1].count) -- line 40, newest
        assert.are.equal(2, list[2].count)
    end)

    it("never reads a secret message, only marks it hidden", function()
        local session, ns = boot()
        raise(session, Harness.secret("Interface/AddOns/Foo/Core.lua:1: secret"))
        session:flush()
        local list = problems(ns)
        assert.are.equal(1, #list)
        assert.is_true(list[1].hidden)
        assert.is_nil(list[1].message)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("never calls tostring on a table, so foreign __tostring code never runs", function()
        local session, ns = boot()
        local ran = false
        raise(
            session,
            setmetatable({}, {
                __tostring = function()
                    ran = true
                    return "x"
                end,
            })
        )
        session:flush()
        assert.is_false(ran)
        assert.are.equal(1, #problems(ns))
        assert.is_nil(problems(ns)[1].message)
    end)

    it("keeps locals only when the player turns them on", function()
        local session, ns = boot()
        raise(session, "Interface/AddOns/Foo/A.lua:1: one")
        ns.Store.Set("locals", true)
        raise(session, "Interface/AddOns/Foo/B.lua:1: two")
        session:flush()
        local list = problems(ns)
        assert.are.equal("self = <table>\n", list[1].locals)
        assert.is_nil(list[2].locals)
    end)

    it("stops passing errors on when the player opts out", function()
        local session, ns = boot()
        ns.Store.Set("chain", false)
        raise(session, "Interface/AddOns/Foo/A.lua:1: one")
        assert.are.equal(0, #session:errors())
        session:flush()
        assert.are.equal(1, #problems(ns))
    end)

    it("uses Blizzard's stack-level formula, clamping a main-chunk height of 0", function()
        local session, ns = boot()
        local levels = {}
        session.env.debugstack = function(level)
            levels[#levels + 1] = level
            return "x"
        end
        raise(session, "a") -- no height: the fallback level
        session.world.callstackHeight, session.world.errorCallstackHeight = 10, 6
        raise(session, "b")
        session.world.errorCallstackHeight = 0
        raise(session, "c")
        assert.are.same({ 4, 5, 10 }, levels)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("notices when another AddOn takes the slot, without a chat line (ADR-0038)", function()
        local session, ns = boot()
        local before = #session:chat()
        session.env.seterrorhandler(function() end)
        session:fire("ADDON_LOADED", "Other")
        assert.are.equal("displaced", ns.Capture.mode)
        assert.are.same({ "Other" }, ns.Capture.takers)
        session:fire("ADDON_LOADED", "Another")
        session:fire("PLAYER_LOGIN")
        assert.are.equal(before, #session:chat())
    end)
end)

describe("the queue and caps", function()
    it("drops records past the queue limit and counts them", function()
        local session, ns = boot()
        for i = 1, ns.Capture.QUEUE_MAX + 10 do
            session.world.now = i -- different frames, so no pause warning
            raise(session, "Interface/AddOns/Foo/A.lua:1: flood")
        end
        assert.are.equal(10, ns.Capture.dropped)
        session:flush()
        assert.are.equal(ns.Capture.QUEUE_MAX, problems(ns)[1].count)
        assert.is_false(ns.Capture.maybePaused)
    end)

    it("warns that the game may have paused after 100 errors in one frame", function()
        local session, ns = boot()
        for _ = 1, ns.Capture.PAUSE_AT do
            raise(session, "Interface/AddOns/Foo/A.lua:1: burst")
        end
        assert.is_true(ns.Capture.maybePaused)
    end)

    it("keeps at most 150 new problems a session, counting the rest", function()
        local session, ns = boot()
        for i = 1, ns.Store.NEW_PER_SESSION + 10 do
            raise(session, "Interface/AddOns/Foo/File" .. i .. ".lua:1: new")
            session:flush()
        end
        assert.are.equal(ns.Store.NEW_PER_SESSION, #problems(ns))
        assert.are.equal(10, ns.Store.Stats().dropped)
    end)

    it("keeps at most 250 problems, forgetting the least recently seen", function()
        local old = {}
        for i = 1, 245 do
            old[i] = { id = i, kind = "error", signature = "old" .. i, message = "old " .. i, count = 1, session = 1 }
        end
        local session, ns =
            boot({ saved = { LightningBugDB = { schema = 1, session = 1, nextId = 246, problems = old } } })
        for i = 1, 10 do
            raise(session, "Interface/AddOns/Foo/New" .. i .. ".lua:1: new")
        end
        session:flush()
        local list = problems(ns)
        assert.are.equal(ns.Store.MAX_PROBLEMS, #list)
        assert.are.equal("old 6", list[#list].message)
    end)
end)

describe("blocked actions and warnings", function()
    it("records blocked actions against the AddOn the game names", function()
        local session, ns = boot()
        session:fire("ADDON_ACTION_BLOCKED", "Foo", "CastSpellByName()")
        session:flush()
        local p = problems(ns)[1]
        assert.are.equal("blocked", p.kind)
        assert.are.equal("Foo", p.addon)
        assert.matches("^%[ADDON_ACTION_BLOCKED%] Foo tried to call", p.message)
        assert.matches("only it may take during a fight", ns.Text.Meaning(p.message))
    end)

    it("ignores Lua warnings unless turned on", function()
        local session, ns = boot()
        session:fire("LUA_WARNING", "careful")
        session:flush()
        assert.are.equal(0, #problems(ns))
        ns.Store.Set("warnings", true)
        session:fire("LUA_WARNING", "careful")
        session:flush()
        assert.are.equal("warning", problems(ns)[1].kind)
    end)
end)

describe("saved problems", function()
    it("survive a reload as a new session, counting this session apart", function()
        local session, ns = boot()
        raise(session, "Interface/AddOns/Foo/A.lua:1: again")
        session:flush()
        local saved = session:logout()
        assert.are.equal(1, saved.LightningBugDB.session)

        local again, ns2 = boot({ saved = saved })
        assert.are.equal(2, ns2.Store.Session())
        assert.are.equal(0, #problems(ns2, "session"))
        raise(again, "Interface/AddOns/Foo/A.lua:1: again")
        again:flush()
        local p = problems(ns2)[1]
        assert.are.same({ 2, 1, 2 }, { p.count, p.sessionCount, p.session })
        assert.are.equal(1, #problems(ns2, "session"))
        assert.is_not_nil(ns)
    end)

    it("adopts a saved table that arrives after the files ran", function()
        local session, ns = boot()
        raise(session, "Interface/AddOns/Foo/A.lua:1: early")
        session:flush()
        ns.Store.Adopt({ schema = 1, session = 4, nextId = 9, settings = { chat = true }, problems = {} })
        assert.are.equal(5, ns.Store.Session())
        assert.are.equal(1, #problems(ns, "session"))
        assert.is_true(ns.Store.Get("chat"))
    end)
end)

describe("the button, window and slash command", function()
    it("appear on the first error, glow while unread, and calm when the window opens", function()
        local session, ns = boot()
        local button = ns.Button.Frame()
        assert.is_false(button:IsShown())
        raise(session, "Interface/AddOns/Foo/A.lua:1: oops")
        session:flush()
        assert.is_true(button:IsShown())
        assert.are.equal(1, ns.Store.UnreadCount())
        session:script(button, "OnClick", "LeftButton")
        assert.is_true(ns.Window.IsShown())
        assert.are.equal(0, ns.Store.UnreadCount())
        ns.Window.Copy()
        assert.is_true(session:chat() ~= nil)
    end)

    it("locks and unlocks with a right-click", function()
        local session, ns = boot()
        raise(session, "Interface/AddOns/Foo/A.lua:1: oops")
        session:flush()
        session:script(ns.Button.Frame(), "OnClick", "RightButton")
        assert.is_true(ns.Store.Get("locked"))
    end)

    it("uses VaultComponentsLib's buttons in the window when the library is loaded", function()
        local session, ns = boot(nil, { "VaultComponentsLib" })
        raise(session, "Interface/AddOns/Foo/A.lua:1: oops")
        session:flush()
        ns.Window.Show()
        assert.is_true(ns.Window.IsShown())
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("reports its status in chat", function()
        local session = boot()
        session.env.SlashCmdList.LIGHTNINGBUG("status")
        assert.matches("catching errors itself", session:chat()[1])
        session.env.SlashCmdList.LIGHTNINGBUG("locals on")
        assert.matches("locals .*: on", session:chat()[#session:chat()])
    end)
end)
