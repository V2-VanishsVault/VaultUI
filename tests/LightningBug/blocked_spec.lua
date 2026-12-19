-- Lightning Bug when another AddOn holds the error handler slot (ADR-0022): the modes, naming the
-- blocker, turning BugGrabber off (Replace.lua), and what the button, window, chat and slash
-- commands say. BugGrabber is simulated by Session:takeHandlerSlot; nothing is copied from it.

local ADDON = "!LightningBug"

--- A session where `blocker` ("standalone", "embedded", "unknown" or nil) loads before Lightning
--- Bug. `installed` lists AddOns that exist but are not loaded (BugSack). `setup(session)` runs
--- before anything loads.
local function boot(blocker, installed, setup)
    local session = Harness.new()
    for _, name in ipairs(installed or {}) do
        session.world.installed[name] = { Title = name }
    end
    if setup then
        setup(session)
    end
    local thief
    if blocker == "standalone" then
        thief = session:takeHandlerSlot("!BugGrabber", { global = "BugGrabber" })
    elseif blocker == "embedded" then
        thief = session:takeHandlerSlot("SomeSuite", { global = "BugGrabber" })
    elseif blocker == "unknown" then
        thief = session:takeHandlerSlot("SomeCatcher")
    end
    session:boot({ ADDON })
    return session, session.ns[ADDON], thief
end

local function slash(session, input)
    session.env.SlashCmdList.LIGHTNINGBUG(input)
end

--- Chat lines matching `pattern`, from line `from` on (default: all).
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

local function noCalls(session)
    assert.are.equal(0, #session.world.addonCalls)
    assert.is_nil(session.world.reloadRequested)
end

describe("installing the handler", function()
    it("holds the slot and chains to the handler it replaced", function()
        local session, ns = boot()
        assert.are.equal("native", ns.Capture.mode)
        assert.is_nil(ns.Capture.blocker)
        assert.is_true(ns.Capture.IsOurs(session.env.geterrorhandler()))
        session.env.geterrorhandler()("Interface/AddOns/Foo/A.lua:1: oops")
        assert.are.same({ "Interface/AddOns/Foo/A.lua:1: oops" }, session:errors())
        session:flush()
        assert.are.equal(1, #ns.Store.Problems())
    end)

    it("is blocked by a standalone BugGrabber, chains to nothing and never reads its data", function()
        local session, ns, thief = boot("standalone")
        assert.are.equal("blocked", ns.Capture.mode)
        assert.are.equal("buggrabber", ns.Capture.blocker)
        assert.are.equal(thief.handler, session.env.geterrorhandler())
        session.env.geterrorhandler()("Interface/AddOns/Foo/A.lua:1: oops")
        session:flush()
        assert.are.same({ "Interface/AddOns/Foo/A.lua:1: oops" }, thief.received)
        assert.are.equal(0, #session:errors())
        assert.are.equal(0, #ns.Store.Problems())
        -- Everything that might be tempted to look at BugGrabber: still no reads, no callbacks.
        ns.Window.Show()
        session:script(ns.Button.Frame(), "OnEnter")
        slash(session, "status")
        ns.Replace.Detect()
        session:fire("ADDON_LOADED", "Other")
        session:flush()
        assert.are.same({}, thief.reads)
        assert.is_nil(next(session.world.callbacks))
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("names a copy of BugGrabber inside another AddOn, and never reads that copy", function()
        local session, ns, thief = boot("embedded", { "BugSack" })
        assert.are.equal("blocked", ns.Capture.mode)
        assert.are.equal("buggrabber-embedded", ns.Capture.blocker)
        assert.is_false(ns.Replace.CanFix())
        -- This is the path that looks at the BugGrabber global: still no reads, no callbacks.
        ns.Window.Show()
        session:script(ns.Button.Frame(), "OnEnter")
        slash(session, "status")
        slash(session, "replace")
        ns.Replace.Detect()
        session:fire("ADDON_LOADED", "Other")
        session:flush()
        assert.are.same({}, thief.reads)
        assert.is_nil(next(session.world.callbacks))
        noCalls(session)
    end)

    it("names an unknown blocker when there is no BugGrabber at all", function()
        local _, ns = boot("unknown")
        assert.are.equal("blocked", ns.Capture.mode)
        assert.are.equal("unknown", ns.Capture.blocker)
        assert.is_false(ns.Replace.CanFix())
    end)

    it("still records blocked and forbidden actions and Lua warnings while blocked", function()
        local session, ns = boot("standalone")
        ns.Store.Set("warnings", true)
        session:fire("ADDON_ACTION_BLOCKED", "Foo", "CastSpellByName()")
        session:fire("ADDON_ACTION_FORBIDDEN", "Bar", "PickupAction()")
        session:fire("LUA_WARNING", "careful")
        session:flush()
        local kinds = {}
        for _, problem in ipairs(ns.Store.Problems()) do
            kinds[problem.kind] = true
        end
        assert.are.same({ blocked = true, forbidden = true, warning = true }, kinds)
    end)

    it("stays blocked rather than calling itself displaced", function()
        local session, ns = boot("standalone")
        session:fire("ADDON_LOADED", "Other")
        assert.are.same({ "blocked", false }, { ns.Capture.Check() })
    end)

    it("calls itself displaced when another AddOn replaces it later", function()
        local session, ns = boot()
        session.env.seterrorhandler(function() end)
        assert.are.same({ "displaced", true }, { ns.Capture.Check() })
        assert.is_nil(ns.Capture.blocker)
        assert.is_false(ns.Replace.CanFix())
    end)
end)

describe("turning BugGrabber off", function()
    it("turns off BugGrabber and BugSack for every character, saves the list, then reloads", function()
        local session, ns = boot("standalone", { "BugSack" })
        local blocker, list = ns.Replace.Detect()
        assert.are.equal("buggrabber", blocker)
        assert.are.same({ "!BugGrabber", "BugSack" }, list)
        assert.is_true(ns.Replace.CanFix())
        local ok, turnedOff = ns.Replace.Run()
        assert.is_true(ok)
        assert.are.same({ "!BugGrabber", "BugSack" }, turnedOff)
        -- One argument each: no character, so every character (Blizzard's AddOn list does the same).
        assert.are.same({
            { "DisableAddOn", "!BugGrabber", 1 },
            { "DisableAddOn", "BugSack", 1 },
            { "SaveAddOns" },
            { "Reload" },
        }, session.world.addonCalls)
        assert.are.equal(1, #chatMatching(session, "turned off BugGrabber and BugSack for every character"))
    end)

    it("turns off only BugGrabber when BugSack is not installed", function()
        local session, ns = boot("standalone")
        assert.is_true((ns.Replace.Run()))
        assert.are.same({
            { "DisableAddOn", "!BugGrabber", 1 },
            { "SaveAddOns" },
            { "Reload" },
        }, session.world.addonCalls)
    end)

    it("refuses when it cannot fix the block, and turns nothing off", function()
        for _, blocker in ipairs({ false, "embedded", "unknown" }) do
            local session, ns = boot(blocker or nil, { "BugSack" })
            local ok, why = ns.Replace.Run()
            assert.is_false(ok)
            assert.is_not_nil(why)
            noCalls(session)
            local _, list = ns.Replace.Detect()
            assert.are.same({}, list)
        end
    end)

    it("keeps an installed but disabled BugSack in the list", function()
        for _, lookup in ipairs({ "DoesAddOnExist", "GetAddOnInfo" }) do
            local session, ns = boot("standalone", nil, function(session)
                session.world.installed.BugSack = { Title = "BugSack", reason = "DISABLED" }
                if lookup == "GetAddOnInfo" then
                    session.env.C_AddOns.DoesAddOnExist = nil
                end
            end)
            assert.are.same({ "!BugGrabber", "BugSack" }, select(2, ns.Replace.Detect()))
            assert.is_not_nil(session)
        end
    end)

    it("falls back to GetAddOnInfo's MISSING when DoesAddOnExist is not there", function()
        local _, ns = boot("standalone", nil, function(session)
            session.env.C_AddOns.DoesAddOnExist = nil
        end)
        assert.are.same({ "!BugGrabber" }, select(2, ns.Replace.Detect()))
    end)

    it("still offers the fix, in plain words, when the AddOn lookups fail", function()
        local session, ns = boot("standalone", { "BugSack" }, function(session)
            local function broken()
                error("lookup failed")
            end
            session.env.C_AddOns.DoesAddOnExist = broken
            session.env.C_AddOns.GetAddOnInfo = broken
        end)
        -- !BugGrabber is loaded (that is how the blocker was named), so it needs no lookup.
        assert.are.same({ "!BugGrabber" }, select(2, ns.Replace.Detect()))
        assert.is_true(ns.Replace.CanFix())
        local problem, advice = ns.Replace.Explain()
        assert.matches("BugGrabber holds", problem)
        assert.matches("/lbug replace", advice)
        assert.is_nil(string.find(advice, "can't tell", 1, true))
        assert.are.equal(0, #chatMatching(session, "can't tell"))
    end)

    it("asks for /reload, rather than offering the fix again, when the UI did not reload", function()
        local session, ns = boot("standalone", { "BugSack" })
        ns.Window.Show()
        assert.is_true((ns.Replace.Run()))
        local calls = #session.world.addonCalls
        assert.is_false(ns.Replace.CanFix())
        local _, advice = ns.Replace.Explain()
        assert.matches("Turned off BugGrabber and BugSack for every character", advice)
        assert.matches("/reload", advice)
        -- The window shows the same, without the button.
        local _, text, fix = ns.Window.Notice()
        assert.is_false(fix:IsShown())
        assert.matches("/reload", text:GetText())
        -- Neither a second run nor /lbug replace turns anything off again.
        assert.is_false((ns.Replace.Run()))
        local from = #session:chat() + 1
        slash(session, "replace")
        assert.are.equal(calls, #session.world.addonCalls)
        assert.are.equal(1, #chatMatching(session, "/reload", from))
        from = #session:chat() + 1
        slash(session, "status")
        assert.are.equal(1, #chatMatching(session, "Turned off BugGrabber and BugSack.*/reload", from))
    end)

    it("does not record its own blocked reload as a new bug, and says to type /reload", function()
        for _, how in ipairs({ "blocked", "forbidden" }) do
            local session, ns = boot("standalone")
            session.world.reloadBlocked = how
            session.world.reloadCaller = ADDON
            assert.is_true((ns.Replace.Run()))
            session:flush()
            assert.is_true(ns.Capture.reloadBlocked)
            assert.are.equal(0, #ns.Store.Problems())
            assert.are.equal(0, ns.Store.Stats().errors)
            assert.are.equal(1, #chatMatching(session, "didn't let Lightning Bug reload.*/reload"))
            local from = #session:chat() + 1
            slash(session, "status")
            assert.are.equal(1, #chatMatching(session, "game blocked Lightning Bug's reload", from))
        end
    end)

    it("still records a blocked reload from another AddOn", function()
        local session, ns = boot("standalone")
        session.world.reloadBlocked = "blocked"
        session.world.reloadCaller = "Other"
        ns.Replace.Run()
        session:flush()
        assert.is_false(ns.Capture.reloadBlocked)
        assert.are.equal(1, #ns.Store.Problems())
        assert.are.equal("Other", ns.Store.Problems()[1].addon)
    end)

    it("records its own blocked actions other than the reload, and a reload it did not ask for", function()
        -- Before Replace.Run: nothing is expected, so even a blocked Reload() is a real problem.
        local session, ns = boot("standalone")
        session:fire("ADDON_ACTION_BLOCKED", ADDON, "Reload()")
        session:flush()
        assert.is_false(ns.Capture.reloadBlocked)
        assert.are.equal(1, #ns.Store.Problems())
        -- Another protected call, before and after Replace.Run: always recorded.
        for _, run in ipairs({ false, true }) do
            local s, n = boot("standalone")
            if run then
                assert.is_true((n.Replace.Run()))
            end
            s:fire("ADDON_ACTION_BLOCKED", ADDON, "CastSpellByName()")
            s:fire("ADDON_ACTION_FORBIDDEN", ADDON, "CastSpellByName()")
            s:flush()
            assert.is_false(n.Capture.reloadBlocked)
            local kinds = {}
            for _, problem in ipairs(n.Store.Problems()) do
                kinds[problem.kind] = (kinds[problem.kind] or 0) + 1
            end
            assert.are.same({ blocked = 1, forbidden = 1 }, kinds)
        end
    end)

    it("stops, saves nothing and does not reload when the game refuses to turn an AddOn off", function()
        local session, ns = boot("standalone", { "BugSack" }, function(session)
            session.env.C_AddOns.DisableAddOn = function()
                error("refused")
            end
        end)
        local ok, why = ns.Replace.Run()
        assert.is_false(ok)
        assert.matches("refused", why)
        noCalls(session)
        assert.is_nil(ns.Replace.pending)
        assert.is_true(ns.Replace.CanFix())
    end)

    it("runs at once from /lbug replace", function()
        local session = boot("standalone", { "BugSack" })
        slash(session, "replace")
        assert.is_true(session.world.reloadRequested)
        assert.are.equal(4, #session.world.addonCalls)
    end)

    it("explains from /lbug replace when it cannot fix the block", function()
        local session = boot("embedded")
        slash(session, "replace")
        noCalls(session)
        assert.are.equal(1, #chatMatching(session, "can't tell which AddOn carries the copy"))
        local native = boot()
        slash(native, "replace")
        noCalls(native)
        assert.are.equal(1, #chatMatching(native, "nothing to replace"))
    end)
end)

describe("what the player sees while blocked", function()
    it("/lbug status says the mode and the blocker in words", function()
        local session = boot("standalone")
        local from = #session:chat() + 1
        slash(session, "status")
        assert.are.equal(
            1,
            #chatMatching(session, "blocked: BugGrabber holds the game's only error handler slot", from)
        )
        assert.are.equal(1, #chatMatching(session, "/lbug replace", from))

        local embedded = boot("embedded")
        slash(embedded, "status")
        assert.are.equal(1, #chatMatching(embedded, "blocked: A copy of BugGrabber inside another AddOn"))

        local unknown = boot("unknown")
        slash(unknown, "status")
        assert.are.equal(1, #chatMatching(unknown, "blocked: Another AddOn stopped Lightning Bug"))

        local displaced = boot()
        displaced.env.seterrorhandler(function() end)
        slash(displaced, "status")
        assert.are.equal(1, #chatMatching(displaced, "Another AddOn took over the error handler"))
    end)

    it("/lbug help lists replace", function()
        local session = boot()
        slash(session, "help")
        assert.are.equal(1, #chatMatching(session, "^.-/lbug replace"))
    end)

    it("never repeats its own name right after the chat prefix", function()
        for _, blocker in ipairs({ "none", "standalone", "embedded", "unknown", "displaced" }) do
            local session = boot((blocker ~= "none" and blocker ~= "displaced") and blocker or nil, { "BugSack" })
            if blocker == "displaced" then
                session.env.seterrorhandler(function() end)
            end
            session:fire("PLAYER_LOGIN")
            for _, command in ipairs({ "status", "replace", "status", "help" }) do
                slash(session, command)
            end
            assert.is_true(#session:chat() > 0)
            assert.are.same({}, chatMatching(session, "Lightning Bug|r Lightning Bug"))
        end
    end)

    it("prints one chat line per session, pointing to /lbug replace", function()
        local session, ns = boot("standalone")
        session:fire("ADDON_LOADED", "Other")
        session:fire("PLAYER_LOGIN")
        ns.Window.Show()
        assert.are.equal(1, #chatMatching(session, "BugGrabber is blocking Lightning Bug.*/lbug replace"))
        assert.are.equal(0, #chatMatching(session, "BugSack"))
    end)

    it("names BugSack in the chat line when the fix would turn it off too", function()
        local session = boot("standalone", { "BugSack" })
        assert.are.equal(
            1,
            #chatMatching(session, "/lbug replace to turn off BugGrabber and BugSack for every character")
        )
    end)

    it("prints one chat line for a blocker it can't fix, without offering the fix", function()
        local session = boot("unknown")
        session:fire("PLAYER_LOGIN")
        assert.are.equal(1, #chatMatching(session, "Another AddOn stopped Lightning Bug"))
        assert.are.equal(0, #chatMatching(session, "/lbug replace"))
    end)

    it("shows the bug with a warning mark even with no errors, unless set to never", function()
        local session, ns = boot("standalone")
        local button = ns.Button.Frame()
        assert.are.equal(0, ns.Store.Stats().errors)
        assert.is_true(button:IsShown())
        assert.is_true(ns.Button.IsWarningShown())
        session:script(button, "OnEnter")
        local tooltip = table.concat(session.env.GameTooltip._lines, "\n")
        assert.matches("BugGrabber holds the game's only error handler slot", tooltip)
        assert.matches("/lbug replace", tooltip)
        slash(session, "button never")
        assert.is_false(button:IsShown())
    end)

    it("shows no warning mark and no idle button in native mode", function()
        local _, ns = boot()
        assert.is_false(ns.Button.Frame():IsShown())
        assert.is_false(ns.Button.IsWarningShown())
    end)

    it("shows a notice and a fix button that needs two clicks", function()
        local session, ns = boot("standalone", { "BugSack" })
        ns.Window.Show()
        local notice, text, fix = ns.Window.Notice()
        assert.is_true(notice:IsShown())
        assert.matches("BugGrabber holds the game's only error handler slot", text:GetText())
        assert.matches("Turn off BugGrabber and BugSack", text:GetText())
        assert.is_true(fix:IsShown())
        assert.are.equal("Turn off BugGrabber and reload", fix:GetText())
        session:script(fix, "OnClick", "LeftButton")
        assert.matches("again", fix:GetText())
        noCalls(session)
        session:script(fix, "OnClick", "LeftButton")
        assert.is_true(session.world.reloadRequested)
        assert.are.equal(4, #session.world.addonCalls)
        -- Still here (the reload did not happen): the notice asks for /reload, with no button.
        assert.is_false(fix:IsShown())
        assert.matches("/reload", text:GetText())
    end)

    it("forgets the first click when the window closes", function()
        local session, ns = boot("standalone")
        ns.Window.Show()
        local _, _, fix = ns.Window.Notice()
        session:script(fix, "OnClick", "LeftButton")
        assert.matches("again", fix:GetText())
        ns.Window.Hide()
        ns.Window.Show()
        assert.are.equal("Turn off BugGrabber and reload", fix:GetText())
        session:script(fix, "OnClick", "LeftButton")
        noCalls(session)
        assert.matches("again", fix:GetText())
    end)

    it("forgets the first click after a few seconds", function()
        local session, ns = boot("standalone")
        ns.Window.Show()
        local _, _, fix = ns.Window.Notice()
        session:script(fix, "OnClick", "LeftButton")
        session:flush() -- the confirmation timer runs out
        assert.are.equal("Turn off BugGrabber and reload", fix:GetText())
        session:script(fix, "OnClick", "LeftButton")
        noCalls(session)
        assert.matches("again", fix:GetText())
    end)

    it("explains a copy of BugGrabber or an unknown blocker without a fix button", function()
        for blocker, pattern in pairs({
            embedded = "can't tell which AddOn carries",
            unknown = "can't tell which AddOn",
        }) do
            local session, ns = boot(blocker)
            ns.Window.Show()
            local notice, text, fix = ns.Window.Notice()
            assert.is_true(notice:IsShown())
            assert.matches(pattern, text:GetText())
            assert.is_false(fix:IsShown())
            noCalls(session)
        end
    end)

    it("shows no notice in native mode", function()
        local _, ns = boot()
        ns.Window.Show()
        local notice = ns.Window.Notice()
        assert.is_false(notice:IsShown())
    end)
end)
