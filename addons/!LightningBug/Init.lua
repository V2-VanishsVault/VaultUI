-- Wiring at load and login. Loads last. Capture.lua and Store.lua already run at file scope; this
-- connects the drain to the button and window, re-checks the handler slot, adopts a saved table
-- that arrived late, and tells the player once per session when Lightning Bug is blocked
-- (ADR-0022). Another AddOn taking over the slot ("displaced") gets no chat line: most such
-- AddOns pass errors on, so /lbug status, the window and the tooltip say it quietly (ADR-0038).
local addonName, ns = ...

local Capture, Store = ns.Capture, ns.Store
local announced = false

--- Tells the player once per session that Lightning Bug can't catch errors, and what to do.
function ns.Announce()
    if announced then
        return
    end
    if Capture.mode == "blocked" then
        announced = true
        if ns.Replace.CanFix() then
            local _, list = ns.Replace.Detect()
            ns.Say(
                "BugGrabber is blocking Lightning Bug, so Lua errors aren't caught. Type /lbug replace to turn off "
                    .. ns.Replace.Names(list)
                    .. " for every character and reload, or click the bug."
            )
        else
            ns.Say((ns.Replace.Explain()) .. " Click the bug or type /lbug status for more.")
        end
    end
end

--- Called by the drain with the problems it just added for the first time.
function ns.Notify(fresh, count)
    if Store.Get("chat") then
        for i = 1, count do
            local problem = fresh[i]
            ns.Say(
                ns.Text.Display(
                    string.format("new problem from %s: %s", problem.addon or "?", ns.Text.Words(problem.message))
                )
            )
        end
    end
    ns.Button.Update(count)
    ns.Window.Refresh()
end

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, name)
    if event == "ADDON_LOADED" then
        if name == addonName and LightningBugDB ~= Store.Data() then
            Store.Adopt(LightningBugDB)
        end
        local _, changed = Capture.Check(name)
        if changed then
            ns.Announce()
        end
    elseif event == "PLAYER_LOGIN" then
        -- This character's and realm's names, so copies made later on another character of the
        -- account still replace them with <me> (ADR-0055).
        Store.RememberNames(ns.Report.CurrentNames())
        Capture.Check(nil, "login")
        ns.Announce()
        ns.Button.Update(0)
    elseif event == "SAVED_VARIABLES_TOO_LARGE" and name == addonName then
        ns.Say("the saved errors file was too large to load, so errors won't be saved this session. /lbug clear")
    end
end)
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("SAVED_VARIABLES_TOO_LARGE")
