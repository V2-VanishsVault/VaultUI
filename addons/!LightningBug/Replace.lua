-- Replacing BugGrabber (ADR-0022). When BugGrabber is enabled it loads first, takes the game's one
-- error handler slot and turns seterrorhandler off, so Lightning Bug is "blocked" (Capture.lua).
-- This file names the blocker in plain words and, when the blocker is BugGrabber installed as its
-- own AddOn, turns it off (and BugSack, which needs it) for every character and reloads.
--
-- It never reads BugGrabber's data or events: only AddOn names, through C_AddOns. A copy of
-- BugGrabber inside another AddOn, or an unknown blocker, gets an explanation and no fix, because
-- turning off someone else's AddOn is the player's call.
--
-- The APIs, checked at the pin (Blizzard_APIDocumentationGenerated/AddOnsDocumentation.lua,
-- UIManagerDocumentation.lua):
--   C_AddOns.DoesAddOnExist(name) -> exists. Whether BugSack is installed, enabled or not.
--   C_AddOns.GetAddOnInfo(name) -> name, title, notes, loadable, reason, security: the fallback
--     when DoesAddOnExist is missing. For an AddOn that is not installed, reason is "MISSING"
--     (community: warcraft.wiki.gg, API_C_AddOns.GetAddOnInfo). Both run under pcall.
--   !BugGrabber needs no lookup: the blocker is "buggrabber" only when
--     C_AddOns.IsAddOnLoaded("!BugGrabber") said so (Capture.lua).
--   C_AddOns.DisableAddOn(name, character = "0"). Blizzard's own AddOn list expresses "All
--     characters" by passing no character: GetAddonCharacter() returns nil for its "All" choice
--     and AddonList_Enable passes that nil on, and AddonList_DisableOutOfDate calls
--     DisableAddOn(i) with no character at all (Blizzard_AddOnList/AddonList.lua). warcraft.wiki.gg
--     (API_C_AddOns.DisableAddOn) agrees: omitted means every character since patch 10.2.0.
--   C_AddOns.SaveAddOns() writes the AddOn list now, as the AddOn list does when it closes.
--   C_UI.Reload() reloads the UI. Whether AddOn code may call it on Forever is an in-game check
--     (research 10, section 9). A blocked call is not a Lua error (pcall does not see it): the
--     game fires ADDON_ACTION_BLOCKED instead. So Run marks the fix as pending once the AddOn
--     list is saved. From then on every text asks the player to type /reload instead of offering
--     the fix again, and Capture.lua does not record our own blocked Reload() as a new bug; it
--     calls Replace.ReloadBlocked, which says so in chat.
local _, ns = ...

local Replace = {}
ns.Replace = Replace

local BUGGRABBER, BUGSACK = "!BugGrabber", "BugSack"
local SHOWN_AS = { [BUGGRABBER] = "BugGrabber", [BUGSACK] = "BugSack" }

-- Session only: the AddOns Run turned off, while the UI has not reloaded yet.
Replace.pending = nil

--- Whether an AddOn is installed, enabled or not.
local function installed(name)
    if not C_AddOns then
        return false
    end
    if C_AddOns.DoesAddOnExist then
        local ok, exists = pcall(C_AddOns.DoesAddOnExist, name)
        if ok and type(exists) == "boolean" then
            return exists
        end
    end
    if C_AddOns.GetAddOnInfo then
        local ok, _, _, _, _, reason = pcall(C_AddOns.GetAddOnInfo, name)
        return ok and reason ~= "MISSING"
    end
    return false
end

--- The blocker ("buggrabber", "buggrabber-embedded", "unknown", or nil when not blocked) and the
--- installed AddOns a fix would turn off: !BugGrabber, and BugSack when it is installed. The list
--- is empty unless the blocker is BugGrabber installed as its own AddOn.
function Replace.Detect()
    local Capture = ns.Capture
    local blocker = Capture.mode == "blocked" and Capture.blocker or nil
    local list = {}
    if blocker == "buggrabber" then
        list[1] = BUGGRABBER
        if installed(BUGSACK) then
            list[2] = BUGSACK
        end
    end
    return blocker, list
end

--- True only when the blocker is BugGrabber installed as its own AddOn, and the fix has not run
--- yet this session.
function Replace.CanFix()
    return Replace.pending == nil and (Replace.Detect()) == "buggrabber"
end

--- An AddOn's title from its .toc file, as the AddOn list shows it, without colour or texture
--- codes. Falls back to the folder name. A title is metadata, not the AddOn's data.
local function title(name)
    if SHOWN_AS[name] then
        return SHOWN_AS[name]
    end
    if not (C_AddOns and C_AddOns.GetAddOnTitle) then
        return name
    end
    local ok, text = pcall(C_AddOns.GetAddOnTitle, name)
    text = ok and ns.Capture.Readable(text)
    if type(text) ~= "string" then
        return name
    end
    text = string.gsub(text, "|c%x%x%x%x%x%x%x%x", "")
    text = string.gsub(text, "|r", "")
    text = string.gsub(text, "|T.-|t", "")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    if text == "" then
        return name
    end
    return text
end

--- "BugGrabber and BugSack": AddOn folder names turned into the titles players know.
function Replace.Names(list)
    local names = {}
    for i, name in ipairs(list) do
        names[i] = title(name)
    end
    if #names <= 1 then
        return names[1] or ""
    end
    return table.concat(names, ", ", 1, #names - 1) .. " and " .. names[#names]
end

local PROBLEM = {
    buggrabber = "BugGrabber holds the game's only error handler slot, so Lightning Bug can't catch Lua errors.",
    ["buggrabber-embedded"] = "A copy of BugGrabber inside another AddOn holds the game's only error handler slot, "
        .. "so Lightning Bug can't catch Lua errors.",
    unknown = "Another AddOn stopped Lightning Bug from installing its error handler, "
        .. "so it can't catch Lua errors.",
}

--- Two sentences about the current blocker: what is wrong, and what the player can do. Nil when
--- Lightning Bug is not blocked.
function Replace.Explain()
    local blocker, list = Replace.Detect()
    if not blocker then
        return nil
    end
    local problem = PROBLEM[blocker] or PROBLEM.unknown
    local advice
    if Replace.pending then
        advice = "Turned off "
            .. Replace.Names(Replace.pending)
            .. " for every character. Type /reload to finish switching to Lightning Bug."
    elseif Replace.CanFix() then
        advice = "Turn off "
            .. Replace.Names(list)
            .. " for every character and reload: /lbug replace, or the button in the window. "
            .. "Until then only blocked actions and warnings are recorded."
    elseif blocker == "buggrabber-embedded" then
        advice = "Lightning Bug can't tell which AddOn carries the copy, so it turns nothing off. "
            .. "Blocked actions and warnings are still recorded."
    else
        advice = "Lightning Bug can't tell which AddOn it is, so it turns nothing off. "
            .. "Blocked actions and warnings are still recorded."
    end
    return problem, advice
end

--- Another AddOn holding the error handler slot, in plain words (ADR-0038). Returns a full
--- sentence or two for /lbug status and the tooltip, and a short lower-case form for the window's
--- status line. Nil in "native" and "blocked" mode. No warning colour: in "chained" mode errors
--- still arrive, and in "displaced" mode they most likely do.
function Replace.Slot()
    local Capture = ns.Capture
    local seen = ""
    if #Capture.takers > 0 then
        seen = " (first noticed when " .. Replace.Names(Capture.takers) .. " loaded)"
    end
    if Capture.mode == "chained" then
        local through
        if #Capture.wrappers > 0 then
            through = Replace.Names(Capture.wrappers)
        else
            through = "another AddOn's error handler" .. seen
        end
        return "Errors reach Lightning Bug through " .. through .. ", which passes them on.",
            "errors reach Lightning Bug through " .. through
    elseif Capture.mode == "displaced" then
        return "Another AddOn took over the error handler"
            .. seen
            .. ". Most AddOns that do this pass errors on. Lightning Bug will confirm when an error "
            .. "comes through. To check now, type /lbug test.",
            "another AddOn took over the error handler: waiting for an error to confirm it passes errors on"
    end
    return nil
end

--- Why /lbug replace has nothing to do, in one sentence. It is only shown in chat, after the
--- "Lightning Bug" prefix, so it does not start with the name again.
function Replace.WhyNot()
    local Capture = ns.Capture
    if Capture.mode == "native" then
        return "already holds the error handler slot: there is nothing to replace."
    elseif Capture.mode == "chained" then
        return "gets errors through another AddOn's error handler, which passes them on: there is nothing to replace."
    elseif Capture.mode == "displaced" then
        return "another AddOn took over the error handler after Lightning Bug loaded. Most such AddOns pass "
            .. "errors on, so Lightning Bug turns nothing off. /lbug status says more."
    end
    local problem, advice = Replace.Explain()
    return problem .. " " .. advice
end

--- Turns off BugGrabber (and BugSack, when installed) for every character, saves the AddOn list
--- and reloads the UI. Returns true and the list, or false and why when it cannot fix the block.
function Replace.Run()
    if not Replace.CanFix() then
        return false, Replace.WhyNot()
    end
    local _, list = Replace.Detect()
    for _, name in ipairs(list) do
        -- No character argument: every character (see the header comment).
        local ok = pcall(C_AddOns.DisableAddOn, name)
        if not ok then
            return false, "the game refused to turn off " .. (SHOWN_AS[name] or name) .. "."
        end
    end
    pcall(C_AddOns.SaveAddOns)
    Replace.pending = list
    if ns.Say then
        ns.Say(
            "turned off "
                .. Replace.Names(list)
                .. " for every character and saved the AddOn list. Reloading now; if the UI does not "
                .. "reload, type /reload."
        )
    end
    ns.Capture.expectReload = true
    if C_UI and C_UI.Reload then
        pcall(C_UI.Reload)
    end
    -- Still here: the reload has not happened (yet). Show the pending state.
    Replace.Refresh()
    return true, list
end

--- Redraws what shows the blocker: the window, if open, and the button.
function Replace.Refresh()
    if ns.Window then
        ns.Window.Refresh()
    end
    if ns.Button then
        ns.Button.Update(0)
    end
end

--- Called by Capture.lua when the game blocked our own Reload(). Says so once.
function Replace.ReloadBlocked()
    local Capture = ns.Capture
    if Capture.reloadBlocked then
        return
    end
    Capture.reloadBlocked = true
    if ns.Say then
        ns.Say("the game didn't let Lightning Bug reload the UI. Type /reload to finish switching.")
    end
    Replace.Refresh()
end
