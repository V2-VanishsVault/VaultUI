-- Lightning Bug's slash commands: settings on and off, a bare setting name, upper case, bad values
-- for "button" and "sound", unknown commands, "clear" (which refreshes the button), and the status
-- lines for the back-fill and a paused game. /lbug replace and the blocked status line are in
-- blocked_spec.lua.

local ADDON = "!LightningBug"

local function boot()
    local session = Harness.new()
    session:boot({ ADDON })
    return session, session.ns[ADDON]
end

local function slash(session, input)
    session.env.SlashCmdList.LIGHTNINGBUG(input)
end

--- The chat lines printed by `input`, joined.
local function said(session, input)
    local from = #session:chat() + 1
    slash(session, input)
    return table.concat(session:chat(), "\n", from)
end

describe("the slash command", function()
    it("turns a setting on and off", function()
        local session, ns = boot()
        assert.matches("locals .*: on", said(session, "locals on"))
        assert.is_true(ns.Store.Get("locals"))
        assert.matches("locals .*: off", said(session, "locals off"))
        assert.is_false(ns.Store.Get("locals"))
    end)

    it("shows a setting without changing it when given no value or a bad one", function()
        local session, ns = boot()
        slash(session, "chat on")
        assert.matches("chat .*: on", said(session, "chat"))
        assert.is_true(ns.Store.Get("chat"))
        assert.matches("chat .*: on", said(session, "chat maybe"))
        assert.is_true(ns.Store.Get("chat"))
    end)

    it("ignores upper case in commands and values", function()
        local session, ns = boot()
        assert.matches("catching errors itself", said(session, "STATUS"))
        slash(session, "Locals ON")
        assert.is_true(ns.Store.Get("locals"))
    end)

    it("keeps the button and sound settings when given a value they do not know", function()
        local session, ns = boot()
        assert.matches("/lbug sound buzz | game | none", said(session, "sound foo"))
        assert.are.equal("buzz", ns.Store.Get("sound"))
        assert.matches("/lbug button always | errors | never", said(session, "button foo"))
        assert.are.equal("errors", ns.Store.Get("button"))
        slash(session, "sound none")
        assert.are.equal("none", ns.Store.Get("sound"))
    end)

    it("prints the help for an unknown command instead of opening the window", function()
        local session, ns = boot()
        assert.matches("/lbug: open or close the window", said(session, "nonsense"))
        assert.is_false(ns.Window.IsShown())
        slash(session, "")
        assert.is_true(ns.Window.IsShown())
    end)

    it("clears every problem and the button's unread count", function()
        local session, ns = boot()
        session.env.geterrorhandler()("Interface/AddOns/Foo/A.lua:1: oops")
        session:flush()
        assert.are.equal("1", ns.Button.BadgeText())
        assert.matches("all problems cleared", said(session, "clear"))
        assert.are.equal(0, #ns.Store.Problems())
        assert.are.equal("", ns.Button.BadgeText())
    end)

    it("reports entries left out of the back-fill and a paused game in /lbug status", function()
        local session, ns = boot()
        local quiet = said(session, "status")
        assert.is_nil(string.find(quiet, "left out", 1, true))
        assert.is_nil(string.find(quiet, "paused", 1, true))
        ns.Capture.backfillSkipped = 7
        ns.Capture.maybePaused = true
        local text = said(session, "status")
        assert.matches("7 more in the game's own error list were left out", text)
        assert.matches("paused error reporting", text)
    end)
end)
