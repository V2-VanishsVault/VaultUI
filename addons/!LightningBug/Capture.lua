-- The capture path (ADR-0014, ADR-0022): the error handler, the back-fill from Blizzard's error
-- frame, blocked-action and warning events, and the queue. It loads second and installs the
-- handler at file scope, so it catches errors from every AddOn that loads after it (nearly all:
-- "!" sorts first). It uses only the WoW API: no library, nothing from VaultUI.
--
-- The handler does as little as it can: read the message, the stack and (when turned on) the
-- locals as plain strings, push one record on the queue, and schedule a drain on the next frame.
-- Grouping, saving and the button happen in the drain, under a time budget.
--
-- Modes (ADR-0022, ADR-0038):
--   "native"    our handler holds the slot and passes each error on to the one it replaced.
--   "blocked"   seterrorhandler had no effect: an AddOn that loaded earlier (BugGrabber, on its
--               own or as a copy inside another AddOn) disabled it. We are not installed, so we
--               chain to nothing. Capture.blocker says who, as far as we can tell.
--   "displaced" another AddOn put its own handler in the slot after we loaded, and no error has
--               reached us through it yet, so we can't tell whether it passes errors on.
--   "chained"   another AddOn holds the slot, and an error reached our handler through it: it
--               passes errors on, so we still catch them, one or more calls deeper.
-- Blocked and forbidden actions and Lua warnings are game events, so they work in every mode.
--
-- Naming the other AddOn (ADR-0038), without reading anything of theirs:
--   Capture.takers   the AddOns whose ADDON_LOADED was the first moment we saw the slot change.
--                    An AddOn that sets its handler as its files load is named exactly; one that
--                    sets it later (in an event, a timer) may be missed or confused with another.
--   Capture.wrappers AddOn folders on the stack between the error and our handler, read once
--                    per new slot holder, from the first of its errors that has a stack height
--                    (watchChain). A wrapper that passes errors on with a tail call
--                    ("return previous(message)") leaves no frame of its own, only a
--                    "(tail call)" line, so it can't be named this way.
-- Tail calls into our handler shift the stack level (watchChain counts them once per holder;
-- capture() adds that count). Both installed wrappers on Forever pass errors on that way.
-- We never take the slot back and never install over another AddOn.
--
-- Lightning Bug never reads BugGrabber's data or events. It only checks whether the AddOn
-- !BugGrabber is loaded and whether a global named BugGrabber exists, to name the blocker.
local addonName, ns = ...

local Capture = {}
ns.Capture = Capture

local QUEUE_MAX = 200
local DRAIN_BUDGET_MS = 4
-- debugstack level of the code that raised the error when the client gives no stack height:
-- 1 capture(), 2 pcall, 3 handler, 4 the faulting code (measured on Forever, research 10).
local FALLBACK_LEVEL = 4
-- The client stops calling error handlers after 100 errors in one frame, until a reload.
local PAUSE_AT = 100
-- The back-fill reads at most READ_MAX entries from Blizzard's error frame at load, and keeps at
-- most BACKFILL_MAX of them once the settings apply. The rest count in Capture.backfillSkipped.
local READ_MAX = 1000
local BACKFILL_MAX = 100
-- At most this many stack lines are read between the error and our handler when naming wrappers.
local WRAPPER_SCAN_MAX = 10
-- The AddOn folder in a stack line: "Interface/AddOns/<Name>/" or "Interface\AddOns\<Name>\"
-- (the same pattern as Text.FolderOf; Capture.lua needs nothing from Text.lua).
local FOLDER = '[Aa][Dd][Dd][Oo][Nn][Ss][/\\]([^/\\"%]:]+)[/\\]'
-- What /lbug test raises (Slash.lua). The text marks the record as the test in the window.
local TEST_MESSAGE = "Lightning Bug test error, raised by /lbug test. Not a bug."
-- Blizzard_ScriptErrorsFrame.lua: messageType 0 is a Lua error, 1 a Lua warning.
local BLIZZARD_WARNING = 1

-- Set from the player's settings by Store.lua; these are the defaults until it loads.
Capture.options = { chain = true, locals = false, blocked = true, warnings = false }

Capture.mode = "native"
Capture.blocker = nil -- in "blocked" mode: "buggrabber", "buggrabber-embedded" or "unknown"
Capture.takers = {} -- "displaced" or "chained": AddOns loading when the slot changed (see the top)
Capture.wrappers = {} -- "chained": AddOn folders seen on the stack between the error and our handler
-- When we first saw the slot taken, for /lbug status: { at = an AddOn's folder (Blizzard's own
-- included) or "login" or "later", restored = true when the new holder is the handler that held
-- the slot before Lightning Bug loaded }. Nil while we hold it.
Capture.firstChange = nil
Capture.testArrived = false -- /lbug test: whether the test error reached the handler
Capture.dropped = 0 -- records lost because the queue was full
Capture.internalErrors = 0 -- failures inside Lightning Bug's own capture or drain
Capture.maybePaused = false
Capture.backfilled = 0 -- records kept from Blizzard's error frame (after the settings apply)
Capture.backfillSkipped = 0 -- entries from Blizzard's error frame left out by READ_MAX or BACKFILL_MAX
Capture.backfillUnreadable = false -- Blizzard's error frame was there but could not be read
-- Set by Replace.Run just before it asks the game to reload. If the game blocks that call, the
-- blocked-action event names Lightning Bug and Reload(). That is not a new bug, so it is not
-- recorded: Capture.reloadBlocked is set and Replace.ReloadBlocked tells the player what to do.
Capture.expectReload = false
Capture.reloadBlocked = false

local queue, first, last = {}, 1, 0
-- Records copied from Blizzard's error frame at load. The drain takes them before the queue, and
-- applies the settings and BACKFILL_MAX to them then (the settings load after this file).
local backlog, backlogFirst, backlogLast = {}, 1, 0
local drainScheduled = false
local previous -- the handler ours replaced; called after ours
local busy = false
local burstTime, burstCount = nil, 0
local confirmed -- the slot holder an error last reached us through ("chained")
local scanned -- the holder whose wrappers were read from a stack with a height (watchChain)
-- "(tail call)" lines right below our handler when errors come through `confirmed`. debugstack
-- counts each as a level, but the two stack heights do not (Bugsy measured the shift, research
-- 10), so capture() adds this many levels. 0 in "native" mode.
local tailCalls = 0
local lastSlot -- the slot holder Capture.Check saw last time
local testWatch = false -- /lbug test is waiting for its error
-- The client's geterrorhandler, kept at load (we load first), so the handler calls the real C
-- function, which cannot fail, outside any pcall.
local getErrorHandler = geterrorhandler
local handler -- the error handler (below); forward-declared for watchChain and capture

-- issecretvalue's docs say it refuses secret arguments from AddOn code, which would make it
-- useless here; whether it really does is an in-game check. So it runs under pcall, and a
-- refusal counts as secret.
local function isSecret(value)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, value)
        if not ok or secret then
            return true
        end
    end
    if type(canaccessvalue) == "function" then
        local ok, readable = pcall(canaccessvalue, value)
        if not ok or not readable then
            return true
        end
    end
    return false
end

--- A value as text we may keep: strings and numbers only, never a secret, never tostring() on a
--- table (its __tostring would run foreign code inside the handler). Returns text, or nil and why.
local function readable(value)
    if isSecret(value) then
        return nil, "secret"
    end
    local kind = type(value)
    if kind == "string" then
        return value
    elseif kind == "number" then
        return tostring(value)
    end
    return nil, kind
end
Capture.Readable = readable
Capture.IsSecret = isSecret

function Capture.Pending()
    return (last - first + 1) + (backlogLast - backlogFirst + 1)
end

local function schedule()
    if not drainScheduled then
        drainScheduled = true
        C_Timer.After(0, Capture.Drain)
    end
end

local function push(record)
    if last - first + 1 >= QUEUE_MAX then
        Capture.dropped = Capture.dropped + 1
        return
    end
    last = last + 1
    queue[last] = record
    schedule()
end

-- `holder` is who held the slot when the handler started (handler, below).
local function capture(message, holder)
    local level = FALLBACK_LEVEL
    local height = GetErrorCallstackHeight and GetErrorCallstackHeight()
    if type(height) == "number" then
        -- 0 for an error in a file's main chunk, where the formula overshoots: clamp to 1.
        if height < 1 then
            height = 1
        end
        level = GetCallstackHeight() - (height - 1)
        if level < 1 then
            level = 1
        end
    end
    if holder == confirmed then
        level = level + tailCalls
    end
    local stack = readable(debugstack(level))
    local locals
    if Capture.options.locals and debuglocals then
        locals = readable(debuglocals(level))
    end
    local text, why = readable(message)
    if testWatch and text and string.find(text, TEST_MESSAGE, 1, true) then
        testWatch, Capture.testArrived = false, true
    end
    push({
        kind = "error",
        message = text,
        hidden = why == "secret" or nil,
        unsupported = (not text and why ~= "secret") and why or nil,
        stack = stack,
        locals = locals,
        time = time(),
    })
    local now = GetTime()
    if now == burstTime then
        burstCount = burstCount + 1
        if burstCount >= PAUSE_AT then
            Capture.maybePaused = true
        end
    else
        burstTime, burstCount = now, 1
    end
end

local function addName(list, name)
    for i = 1, #list do
        if list[i] == name then
            return
        end
    end
    list[#list + 1] = name
end

-- An error reached our handler while another AddOn's handler held the slot: that AddOn passes
-- errors on. Runs inside the handler, under pcall, before capture(), and only while the holder is
-- new (not `confirmed`) or its wrappers are not named yet (not `scanned`). So a flood of repeats
-- never pays for it, except errors with no stack height before the first one with a height: for
-- those it returns after one call. It reads only debugstack text, with the same secret guard as
-- capture().
--
-- Stack levels here are the same as in capture(): 1 this function, 2 pcall, 3 handler, 4
-- whoever called the handler, and so on down to the faulting code. Right below the handler are
-- the "(tail call)" lines of wrappers that passed the error on with a tail call; then the frames
-- of wrappers that used a plain call, the client's [C] frames, and the faulting code at the level
-- capture() computes. Without a stack height we can't tell wrappers from the faulting code, so we
-- name none then, and try again on the holder's next error.
local function watchChain(holder)
    local fresh = holder ~= confirmed
    if fresh then
        confirmed, lastSlot, scanned, tailCalls = holder, holder, nil, 0
        Capture.mode = "chained"
        Capture.wrappers = {}
    end
    local height = GetErrorCallstackHeight and GetErrorCallstackHeight()
    local named = type(height) == "number"
    if not fresh and not named then
        return
    end
    local stack = readable(debugstack(4))
    if not stack then
        if named then
            scanned = holder
        end
        return
    end
    local count = 0
    if named then
        if height < 1 then
            height = 1
        end
        -- Lines from level 4 to just above the faulting code; tail calls are counted below.
        count = GetCallstackHeight() - (height - 1) - 4
    end
    local n, leading, names = 0, true, {}
    for line in string.gmatch(stack, "[^\n]+") do
        n = n + 1
        if n > WRAPPER_SCAN_MAX then
            break
        end
        if leading and string.find(line, "(tail call)", 1, true) == 1 then
            if fresh then
                tailCalls = tailCalls + 1
            end
            count = count + 1
        else
            leading = false
            if n > count then
                break
            end
            local folder = string.match(line, FOLDER)
            if folder and folder ~= addonName and not string.match(folder, "^Blizzard_") then
                addName(names, folder)
            end
        end
    end
    if named then
        scanned = holder
        Capture.wrappers = names
    end
end

-- The error handler. The client calls it with one string; code that calls it directly
-- (CallErrorHandler, libraries) may pass anything, so it takes (message, ...).
function handler(message, ...)
    if not busy then
        busy = true
        -- Who holds the slot. Ours: "native". Another AddOn's: it passed this error on to us.
        -- Up to three comparisons per error; only a new holder, or one not named yet, does more.
        local holder = getErrorHandler()
        if
            holder ~= handler
            and (holder ~= confirmed or holder ~= scanned)
            and Capture.mode ~= "blocked"
            and not pcall(watchChain, holder)
        then
            Capture.internalErrors = Capture.internalErrors + 1
        end
        if not pcall(capture, message, holder) then
            Capture.internalErrors = Capture.internalErrors + 1
        end
        busy = false
    end
    if previous and Capture.options.chain then
        -- Not a tail call: that would shift the stack the next handler reads by one level.
        local result = previous(message, ...)
        return result
    end
end

function Capture.IsOurs(fn)
    return fn == handler
end

-- ---------------------------------------------------------------------------------------------
-- Installing the handler (ADR-0022)
-- ---------------------------------------------------------------------------------------------

--- Who stopped seterrorhandler from working, as far as we can tell without reading anyone's data.
local function findBlocker()
    if C_AddOns and C_AddOns.IsAddOnLoaded then
        local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "!BugGrabber")
        if ok and loaded then
            return "buggrabber"
        end
    end
    if type(BugGrabber) == "table" then
        return "buggrabber-embedded"
    end
    return "unknown"
end

--- Installs the handler. When seterrorhandler has no effect, the mode is "blocked" and nothing
--- is chained: an AddOn that loaded earlier holds the slot and turned seterrorhandler off.
function Capture.Install()
    local current = geterrorhandler()
    pcall(seterrorhandler, handler)
    if geterrorhandler() == handler then
        if current ~= handler then
            previous = current
        end
        Capture.mode, Capture.blocker = "native", nil
        lastSlot, tailCalls = handler, 0
    else
        previous = nil
        Capture.mode, Capture.blocker = "blocked", findBlocker()
    end
end

--- Who holds the slot now. Runs at ADDON_LOADED (with the AddOn's name), PLAYER_LOGIN, when the
--- window opens and for /lbug status. Ours: "native". The holder an error last came through:
--- "chained". Any other: "displaced", until an error comes through it. "blocked" never changes.
--- `moment` names a check that runs outside ADDON_LOADED ("login"); any other check is "later".
--- Returns the mode, and true when it just changed.
function Capture.Check(loading, moment)
    local before = Capture.mode
    if before == "blocked" then
        return before, false
    end
    local holder = geterrorhandler()
    if holder == handler then
        Capture.mode = "native"
        Capture.takers, Capture.wrappers = {}, {}
        Capture.firstChange = nil
        confirmed, scanned, tailCalls = nil, nil, 0
    elseif holder == confirmed then
        Capture.mode = "chained"
    else
        Capture.mode = "displaced"
        if holder ~= lastSlot and not Capture.firstChange then
            Capture.firstChange = {
                at = (type(loading) == "string" and loading) or moment or "later",
                restored = previous ~= nil and holder == previous,
            }
        end
        -- Blizzard's load-on-demand modules and Lightning Bug itself never take the slot here;
        -- one loading when we notice a change set later (in an event, a timer) is not the taker.
        if
            holder ~= lastSlot
            and type(loading) == "string"
            and loading ~= addonName
            and not string.match(loading, "^Blizzard_")
        then
            addName(Capture.takers, loading)
        end
    end
    lastSlot = holder
    return Capture.mode, Capture.mode ~= before
end

--- /lbug test: watch for the test error, and stop watching. Stop returns whether it arrived.
function Capture.WatchForTest()
    testWatch, Capture.testArrived = true, false
end

function Capture.StopWatchingForTest()
    testWatch = false
    return Capture.testArrived
end

-- ---------------------------------------------------------------------------------------------
-- Back-fill from Blizzard's error frame (ADR-0022). Blizzard_ScriptErrorsFrame keeps every error
-- and warning it receives in ScriptErrorsFrame.errorData, popup on or off: entries are
-- { count, message, messageType, time = date(), stack, locals }, already escaped with
-- C_StringUtil.EscapeDecimalNonPrintables, and count goes up on each repeat. Errors raised before
-- that frame registered wait in ScriptErrors.unhandledErrors as { errorMessage, stack, locals }
-- until the next frame. (Blizzard source at the pin: Blizzard_ScriptErrorsFrame.lua,
-- Blizzard_ScriptErrors.lua.)
--
-- We read both once, at load, and never write to them. Each record copies the values as they are
-- now, count included, so errors that reach Blizzard's frame later through our chained handler,
-- or that move from unhandledErrors into errorData on the next frame, are never counted twice.
--
-- Blizzard builds entries from secret messages through a secure delegate, so an entry may be a
-- table we may not index. Each entry is read under its own pcall, after issecretvalue and
-- canaccesstable: one bad entry never stops the rest, and an entry we cannot read becomes one
-- hidden problem, as a secret message does in the handler.
--
-- The settings are not loaded yet, so the drain applies "locals", "warnings" and BACKFILL_MAX
-- (admit below). That way warnings the player does not want never use up the cap.
-- ---------------------------------------------------------------------------------------------

local function snapshot(record)
    if backlogLast - backlogFirst + 1 >= READ_MAX then
        Capture.backfillSkipped = Capture.backfillSkipped + 1
        return
    end
    backlogLast = backlogLast + 1
    backlog[backlogLast] = record
end

local function backfillRecord(kind, message, stack, locals, count)
    local text, why = readable(message)
    if text and kind == "warning" then
        text = "[Lua warning] " .. text
    end
    stack = readable(stack)
    locals = readable(locals)
    return {
        kind = kind,
        source = "blizzard",
        message = text,
        hidden = why == "secret" or nil,
        unsupported = (not text and why ~= "secret") and why or nil,
        -- Blizzard stores "" for no stack and "<none>" for no locals.
        stack = stack ~= "" and stack or nil,
        locals = (locals ~= "" and locals ~= "<none>") and locals or nil,
        time = time(),
        count = count,
    }
end

-- An entry we could not read: one hidden error, so it is still counted.
local function hiddenRecord()
    return { kind = "error", source = "blizzard", hidden = true, time = time(), count = 1 }
end

-- A count we may do arithmetic with: a plain number, 1 or more. Anything else counts once.
local function plainCount(value)
    if isSecret(value) or type(value) ~= "number" or value < 1 then
        return 1
    end
    return math.floor(value)
end

-- A Blizzard table we may index: not secret, a table, and canaccesstable (when the client has it)
-- says taint does not hide its contents.
local function plainTable(value)
    if isSecret(value) or type(value) ~= "table" then
        return false
    end
    if type(canaccesstable) == "function" then
        local ok, allowed = pcall(canaccesstable, value)
        if not ok or not allowed then
            return false
        end
    end
    return true
end

local function copyEntry(entry)
    if not plainTable(entry) then
        return hiddenRecord()
    end
    local messageType = entry.messageType
    local warning = not isSecret(messageType) and messageType == BLIZZARD_WARNING
    return backfillRecord(
        warning and "warning" or "error",
        entry.message,
        entry.stack,
        entry.locals,
        plainCount(entry.count)
    )
end

local function copyPending(entry)
    if not plainTable(entry) then
        return hiddenRecord()
    end
    return backfillRecord("error", entry.errorMessage, entry.stack, entry.locals, 1)
end

-- Copies every entry of a Blizzard list, each under its own pcall. A failure counts as an internal
-- error and the entry as one hidden problem; the next entry is still read.
local function copyAll(list, copy)
    for _, entry in ipairs(list) do
        local ok, record = pcall(copy, entry)
        if not ok then
            Capture.internalErrors = Capture.internalErrors + 1
            record = hiddenRecord()
        end
        snapshot(record)
    end
end

local function readErrorFrame()
    local frame = ScriptErrorsFrame
    if type(frame) == "nil" then
        return
    end
    if not plainTable(frame) or (type(frame.IsForbidden) == "function" and frame:IsForbidden()) then
        Capture.backfillUnreadable = true
        return
    end
    local data = frame.errorData
    if type(data) == "nil" then
        return
    end
    if not plainTable(data) then
        Capture.backfillUnreadable = true
        return
    end
    copyAll(data, copyEntry)
end

local function readUnhandled()
    local errors = ScriptErrors
    if not plainTable(errors) then
        return
    end
    local pending = errors.unhandledErrors
    if not plainTable(pending) then
        return
    end
    copyAll(pending, copyPending)
end

--- Copies the errors Blizzard recorded before Lightning Bug loaded. Runs once, at load.
function Capture.Backfill()
    local ok = pcall(readErrorFrame)
    if not ok then
        Capture.internalErrors = Capture.internalErrors + 1
    end
    ok = pcall(readUnhandled)
    if not ok then
        Capture.internalErrors = Capture.internalErrors + 1
    end
    if backlogLast >= backlogFirst then
        schedule()
    end
end

-- Back-filled records were copied before the settings loaded, so the settings apply here, and
-- only the records kept count towards BACKFILL_MAX and Capture.backfilled.
local function admit(record)
    if record.source ~= "blizzard" then
        return true
    end
    local options = Capture.options
    if record.kind == "warning" and not options.warnings then
        return false
    end
    if Capture.backfilled >= BACKFILL_MAX then
        Capture.backfillSkipped = Capture.backfillSkipped + 1
        return false
    end
    Capture.backfilled = Capture.backfilled + 1
    if not options.locals then
        record.locals = nil
    end
    return true
end

-- ---------------------------------------------------------------------------------------------
-- Blocked and forbidden actions, and the game's Lua warnings. These are events, not errors.
-- ---------------------------------------------------------------------------------------------

local function eventRecord(kind, tag, addon, detail)
    local who = readable(addon)
    local what = readable(detail)
    local message
    if who and what then
        message = "[" .. tag .. "] " .. who .. " tried to call the protected function '" .. what .. "'."
    elseif what then
        message = "[" .. tag .. "] " .. what
    end
    push({
        kind = kind,
        message = message,
        hidden = (not message) or nil,
        addon = who,
        stack = readable(debugstack(3)),
        time = time(),
    })
end

-- Our own Reload(), blocked or forbidden right after Replace.Run asked for it (expectReload).
local function ownReload(addon, detail)
    if not Capture.expectReload then
        return false
    end
    local who, what = readable(addon), readable(detail)
    return who == addonName and what ~= nil and string.find(what, "Reload", 1, true) ~= nil
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event, a, b)
    local options = Capture.options
    if (event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN") and ownReload(a, b) then
        if ns.Replace then
            ns.Replace.ReloadBlocked()
        else
            Capture.reloadBlocked = true
        end
    elseif event == "LUA_WARNING" then
        if options.warnings then
            local text = readable(a)
            push({
                kind = "warning",
                message = text and ("[Lua warning] " .. text),
                hidden = (not text) or nil,
                time = time(),
            })
        end
    elseif options.blocked then
        if event == "ADDON_ACTION_BLOCKED" then
            eventRecord("blocked", event, a, b)
        elseif event == "ADDON_ACTION_FORBIDDEN" then
            eventRecord("forbidden", event, a, b)
        elseif event == "MACRO_ACTION_BLOCKED" then
            eventRecord("blocked", event, nil, a)
        elseif event == "MACRO_ACTION_FORBIDDEN" then
            eventRecord("forbidden", event, nil, a)
        end
    end
end)
events:RegisterEvent("ADDON_ACTION_BLOCKED")
events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
events:RegisterEvent("MACRO_ACTION_BLOCKED")
events:RegisterEvent("MACRO_ACTION_FORBIDDEN")
events:RegisterEvent("LUA_WARNING")

-- ---------------------------------------------------------------------------------------------
-- The drain: the next frame, under a time budget. Store.lua groups and saves; Init.lua's
-- ns.Notify updates the button and the window once per drain.
-- ---------------------------------------------------------------------------------------------

local fresh = {} -- new problems found in this drain, reused

-- The next record: the back-fill first (those errors happened earlier), then the live queue.
local function take()
    if backlogFirst <= backlogLast then
        local record = backlog[backlogFirst]
        backlog[backlogFirst] = nil
        backlogFirst = backlogFirst + 1
        return record
    end
    if first <= last then
        local record = queue[first]
        queue[first] = nil
        first = first + 1
        return record
    end
end

function Capture.Drain()
    drainScheduled = false
    local store = ns.Store
    if not store or not store.IsReady() then
        if Capture.Pending() > 0 then
            schedule()
        end
        return
    end
    local started = debugprofilestop()
    local count = 0
    local record = take()
    while record do
        if admit(record) then
            local ok, problem, isNew = pcall(store.Add, record)
            if not ok then
                Capture.internalErrors = Capture.internalErrors + 1
            elseif isNew then
                count = count + 1
                fresh[count] = problem
            end
        end
        if debugprofilestop() - started > DRAIN_BUDGET_MS then
            break
        end
        record = take()
    end
    if backlogFirst > backlogLast then
        backlogFirst, backlogLast = 1, 0
    end
    if first > last then
        first, last = 1, 0
    end
    if Capture.Pending() > 0 then
        schedule()
    end
    for i = count + 1, #fresh do
        fresh[i] = nil
    end
    if ns.Notify then
        local ok = pcall(ns.Notify, fresh, count)
        if not ok then
            Capture.internalErrors = Capture.internalErrors + 1
        end
    end
end

Capture.QUEUE_MAX = QUEUE_MAX
Capture.PAUSE_AT = PAUSE_AT
Capture.BACKFILL_MAX = BACKFILL_MAX
Capture.READ_MAX = READ_MAX
Capture.TEST_MESSAGE = TEST_MESSAGE

Capture.Install()
Capture.Backfill()
