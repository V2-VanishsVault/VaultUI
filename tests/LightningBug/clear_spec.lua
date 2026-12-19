-- Lightning Bug: "Clear all" (the window's button and /lbug clear) hides the bug button in its
-- default "errors" mode, and the next error shows it again (owner, 2026-12-19: the button stayed
-- on screen after Clear all).

local ADDON = "!LightningBug"

local function boot(opts)
    local session = Harness.new(opts)
    session:boot({ ADDON })
    return session, session.ns[ADDON]
end

local function raise(session, message)
    session.env.geterrorhandler()(message)
    session:flush()
end

describe("Clear all", function()
    it("hides the button in errors mode until the next error", function()
        local session, ns = boot()
        raise(session, "Interface/AddOns/Foo/Core.lua:12: attempt to index a nil value")
        local button = ns.Button.Frame()
        assert.is_true(button:IsShown())
        ns.Window.Toggle()
        ns.Store.Clear()
        ns.Button.Update(0)
        assert.is_false(button:IsShown())
        assert.are.equal(0, ns.Store.ErrorsSinceClear())
        -- The session's count is kept for /lbug status.
        assert.are.equal(1, ns.Store.Stats().errors)
        raise(session, "Interface/AddOns/Foo/Core.lua:13: attempt to call a nil value")
        assert.is_true(button:IsShown())
        assert.are.equal(1, ns.Store.ErrorsSinceClear())
    end)

    it("hides it through /lbug clear too", function()
        local session, ns = boot()
        raise(session, "Interface/AddOns/Foo/Core.lua:12: boom")
        assert.is_true(ns.Button.Frame():IsShown())
        session.env.SlashCmdList.LIGHTNINGBUG("clear")
        assert.is_false(ns.Button.Frame():IsShown())
    end)

    it("keeps the button in always mode", function()
        local session, ns = boot()
        ns.Store.Set("button", "always")
        raise(session, "Interface/AddOns/Foo/Core.lua:12: boom")
        ns.Store.Clear()
        ns.Button.Update(0)
        assert.is_true(ns.Button.Frame():IsShown())
    end)
end)
