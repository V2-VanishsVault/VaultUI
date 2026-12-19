-- LightningBugDB: problems, sessions, settings and the button's place (ADR-0014, ADR-0022).
--
-- A problem is one kind of error (one signature, see Text.Signature) with a count, first and
-- last time, the latest stack, and the AddOn blamed. Storing problems instead of occurrences
-- keeps the file small: it is parsed at every login and /reload.
--
-- The .toc sets `## LoadSavedVariablesFirst: 1`, so LightningBugDB exists when this file runs and
-- the store loads at file scope (a catcher must be ready before other AddOns load). Should the
-- saved table still arrive later, at our ADDON_LOADED, Store.Adopt merges this session into it.
--
--   LightningBugDB = {
--       schema = 1,
--       session = 12,            -- this session's number: +1 per login or /reload
--       nextId = 40,             -- the next problem's id
--       settings = {},           -- only values that differ from Store.DEFAULTS
--       button = { point = "CENTER", relativePoint = "CENTER", x = 0, y = 0 },
--       sessions = { { id, started, errors, newProblems, dropped }, ... },  -- the last 5
--       names = { "Name", "Realm Name", "RealmName", ... },  -- see Store.RememberNames
--       problems = { { id, kind, signature, message, hidden, stack, locals, addon, sure, lib,
--                      source, count, first, last, session, sessionCount }, ... }  -- most recent last
--   }
--
-- A problem's source is "blizzard" when Lightning Bug first saw it in Blizzard's error frame,
-- copied at load (Capture.Backfill, ADR-0022), and nil when Lightning Bug caught it itself.
--
-- Keys are stable so agents can read the file after a /reload (ADR-0017). It never holds account
-- names. `names` holds the names and realms of the characters that logged in on this account (the
-- file is account-wide, so a problem caught on one character can name it), only so that copies and
-- the Report link (ADR-0055) can swap every one of them for <me>; nothing else reads it.
local _, ns = ...

local Store = {}
ns.Store = Store

local SCHEMA = 1
local MAX_PROBLEMS = 250
local NEW_PER_SESSION = 150
local MAX_SESSIONS = 5
local MAX_MESSAGE, MAX_STACK, MAX_LOCALS = 2048, 6144, 2048
local MAX_NAMES, MAX_NAME_BYTES = 60, 64

Store.DEFAULTS = {
    button = "errors", -- show the bug button: "always", "errors" (errors since the last clear this session), "never"
    locked = false, -- the button can't be dragged
    sound = "buzz", -- "buzz", "game" or "none": once per burst of new problems
    chat = false, -- a chat line for each new problem
    chain = true, -- pass errors on to the game's own handler (its Lua error window, if turned on)
    locals = false, -- keep each error's local variables (can hold names and chat text)
    blocked = true, -- record blocked and forbidden actions
    warnings = false, -- record the game's Lua warnings
}

local data
local stats -- this session's entry in data.sessions
-- stats.errors when the player last cleared the list (not saved): the button's "errors" mode
-- counts only errors caught since then.
local clearedAt = 0
local bySignature = {}
local unread = {} -- problem -> true: activity since the window was last opened (not saved)
local unreadCount = 0

local function list(value)
    return type(value) == "table" and value or {}
end

local function index()
    bySignature = {}
    local kept = {}
    for _, problem in ipairs(data.problems) do
        if type(problem) == "table" and type(problem.signature) == "string" and not bySignature[problem.signature] then
            bySignature[problem.signature] = problem
            kept[#kept + 1] = problem
        end
    end
    data.problems = kept
end

--- Copies the player's settings to the capture path.
function Store.Apply()
    local options = ns.Capture.options
    options.chain = Store.Get("chain")
    options.locals = Store.Get("locals")
    options.blocked = Store.Get("blocked")
    options.warnings = Store.Get("warnings")
end

--- Loads a saved table (or starts one) and begins a new session.
function Store.Load(saved)
    if type(saved) ~= "table" or saved.schema ~= SCHEMA then
        -- No earlier schema exists; a future change adds a migration here.
        saved = { schema = SCHEMA }
    end
    data = saved
    data.session = (tonumber(data.session) or 0) + 1
    data.nextId = tonumber(data.nextId) or 1
    data.settings = list(data.settings)
    data.problems = list(data.problems)
    data.sessions = list(data.sessions)
    local names = {}
    for _, name in ipairs(list(data.names)) do
        if type(name) == "string" and #name >= 2 and #name <= MAX_NAME_BYTES and #names < MAX_NAMES then
            names[#names + 1] = name
        end
    end
    data.names = names
    if type(data.button) ~= "table" then
        data.button = nil
    end
    index()
    stats = { id = data.session, started = time(), errors = 0, newProblems = 0, dropped = 0 }
    clearedAt = 0
    table.insert(data.sessions, stats)
    while #data.sessions > MAX_SESSIONS do
        table.remove(data.sessions, 1)
    end
    unread, unreadCount = {}, 0
    LightningBugDB = data
    Store.Apply()
end

function Store.IsReady()
    return data ~= nil
end

function Store.Data()
    return data
end

function Store.Session()
    return data.session
end

function Store.Stats()
    return stats
end

--- Errors caught this session since the list was last cleared (all of this session's when it was
--- not). The button's "errors" mode shows while this is above 0.
function Store.ErrorsSinceClear()
    return math.max(0, stats.errors - clearedAt)
end

-- ---------------------------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------------------------

function Store.Get(key)
    local value = data and data.settings[key]
    if value == nil then
        return Store.DEFAULTS[key]
    end
    return value
end

--- Changes a setting. Values equal to the default are not saved.
function Store.Set(key, value)
    if Store.DEFAULTS[key] == nil then
        error("Lightning Bug: no setting named " .. tostring(key), 2)
    end
    if value == Store.DEFAULTS[key] then
        value = nil
    end
    data.settings[key] = value
    Store.Apply()
end

-- ---------------------------------------------------------------------------------------------
-- Names to scrub
-- ---------------------------------------------------------------------------------------------

--- Remembers names (a character's, its realm's) so later copies replace them with <me>. Only
--- readable strings of 2 to 64 bytes; the oldest are forgotten past 60.
function Store.RememberNames(names)
    if not data or type(names) ~= "table" then
        return
    end
    for _, name in ipairs(names) do
        name = ns.Capture.Readable(name)
        if type(name) == "string" and #name >= 2 and #name <= MAX_NAME_BYTES then
            local known = false
            for _, old in ipairs(data.names) do
                if old == name then
                    known = true
                    break
                end
            end
            if not known then
                data.names[#data.names + 1] = name
                while #data.names > MAX_NAMES do
                    table.remove(data.names, 1)
                end
            end
        end
    end
end

--- The remembered names, as a new list.
function Store.Names()
    local out = {}
    for i, name in ipairs(data and data.names or {}) do
        out[i] = name
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- Problems
-- ---------------------------------------------------------------------------------------------

local function markUnread(problem)
    if not unread[problem] then
        unread[problem] = true
        unreadCount = unreadCount + 1
    end
end

local function moveToEnd(problem)
    local problems = data.problems
    if problems[#problems] == problem then
        return
    end
    for i = #problems - 1, 1, -1 do
        if problems[i] == problem then
            table.remove(problems, i)
            break
        end
    end
    problems[#problems + 1] = problem
end

local function forget(problem)
    bySignature[problem.signature] = nil
    if unread[problem] then
        unread[problem] = nil
        unreadCount = unreadCount - 1
    end
end

--- Adds one captured record. Returns the problem and whether it is new, or nil when this
--- session's cap of new problems is reached (the record is then only counted).
function Store.Add(record)
    local Text = ns.Text
    local count = record.count or 1
    local signature = Text.Signature(record)
    local problem = bySignature[signature]
    stats.errors = stats.errors + count
    if problem then
        problem.count = (problem.count or 0) + count
        problem.last = record.time
        if problem.session == data.session then
            problem.sessionCount = (problem.sessionCount or 0) + count
        else
            problem.session, problem.sessionCount = data.session, count
        end
        if record.stack then
            problem.stack = Text.Clip(record.stack, MAX_STACK)
        end
        if record.locals then
            problem.locals = Text.Clip(record.locals, MAX_LOCALS)
        end
        moveToEnd(problem)
        markUnread(problem)
        return problem, false
    end
    if stats.newProblems >= NEW_PER_SESSION then
        stats.dropped = stats.dropped + count
        return nil, false
    end
    local addon, sure, lib = Text.Blame(record.message, record.stack)
    problem = {
        id = data.nextId,
        kind = record.kind or "error",
        signature = signature,
        message = Text.Clip(record.message, MAX_MESSAGE),
        hidden = record.hidden,
        stack = Text.Clip(record.stack, MAX_STACK),
        locals = Text.Clip(record.locals, MAX_LOCALS),
        addon = record.addon or addon,
        sure = record.addon ~= nil or sure,
        lib = lib,
        source = record.source,
        count = count,
        first = record.time,
        last = record.time,
        session = data.session,
        sessionCount = count,
    }
    data.nextId = data.nextId + 1
    stats.newProblems = stats.newProblems + 1
    data.problems[#data.problems + 1] = problem
    bySignature[signature] = problem
    while #data.problems > MAX_PROBLEMS do
        forget(table.remove(data.problems, 1))
    end
    markUnread(problem)
    return problem, true
end

--- Problems, newest first: all of them, or only this session's ("session").
function Store.Problems(filter)
    local out = {}
    local problems = data.problems
    for i = #problems, 1, -1 do
        local problem = problems[i]
        if filter ~= "session" or problem.session == data.session then
            out[#out + 1] = problem
        end
    end
    return out
end

function Store.UnreadCount()
    return unreadCount
end

function Store.IsUnread(problem)
    return unread[problem] == true
end

function Store.MarkRead()
    unread, unreadCount = {}, 0
end

--- Forgets every problem. Settings, the button's place and session counts stay; the button's
--- "errors" mode hides until the next error (Store.ErrorsSinceClear).
function Store.Clear()
    data.problems = {}
    bySignature = {}
    Store.MarkRead()
    clearedAt = stats.errors
end

--- The saved table arrived after our files ran (LoadSavedVariablesFirst did not apply): load it
--- and add this session's problems to it.
function Store.Adopt(saved)
    local current, session = data, data.session
    Store.Load(saved)
    for _, problem in ipairs(current.problems) do
        if problem.session == session then
            Store.Add({
                kind = problem.kind,
                message = problem.message,
                hidden = problem.hidden,
                stack = problem.stack,
                locals = problem.locals,
                addon = problem.sure and problem.addon or nil,
                source = problem.source,
                time = problem.last,
                count = problem.sessionCount,
            })
        end
    end
    for key, value in pairs(current.settings) do
        if data.settings[key] == nil then
            data.settings[key] = value
        end
    end
    Store.RememberNames(current.names)
    Store.Apply()
end

Store.MAX_PROBLEMS = MAX_PROBLEMS
Store.NEW_PER_SESSION = NEW_PER_SESSION

Store.Load(LightningBugDB)
