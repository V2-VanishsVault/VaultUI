-- How an error reads: which AddOn to blame, where it happened, what it means in plain words, the
-- signature that groups repeats into one problem, and the text a copy gives. Pure functions: no
-- frames, no saved data, so the specs test all of it.
--
-- Carried over from the owner's !BugVault prototype (ADR-0014): the path handling, the blame
-- heuristic, the plain-language meanings and the copy layout. New: signatures and secret checks
-- through Capture.Readable.
local addonName, ns = ...

local Text = {}
ns.Text = Text

local readable = ns.Capture.Readable

local FOLDER = '[Aa][Dd][Dd][Oo][Nn][Ss][/\\]([^/\\"%]:]+)[/\\]'
local LIB = '[/\\][Ll][Ii][Bb][Ss]?[/\\]([^/\\"%]:]+)'

--- Control bytes as decimal escapes (byte 1 becomes the two characters \1), as Blizzard's own
--- error frame stores them. Printable text, backslashes included, is unchanged, so escaping twice
--- changes nothing. Only plain strings come here (callers run readable() first).
function Text.Escape(s)
    if C_StringUtil and C_StringUtil.EscapeDecimalNonPrintables then
        local ok, escaped = pcall(C_StringUtil.EscapeDecimalNonPrintables, s)
        if ok and type(escaped) == "string" then
            return escaped
        end
    end
    return s
end

--- A "|" starts an escape code in game text; doubled, it shows (and copies) as itself. Control
--- bytes that would blank an EditBox are escaped first, as Blizzard's own error frame does.
function Text.Display(s)
    s = readable(s)
    if not s then
        return ""
    end
    return (string.gsub(Text.Escape(s), "|", "||"))
end

--- Cuts text to `max` bytes, saying so.
function Text.Clip(s, max)
    if type(s) ~= "string" then
        return nil
    end
    if #s > max then
        return string.sub(s, 1, max) .. "\n... (cut)"
    end
    return s
end

-- ---------------------------------------------------------------------------------------------
-- Paths and places
-- ---------------------------------------------------------------------------------------------

--- The AddOn folder named in a path, an error's first line or a stack line.
function Text.FolderOf(line)
    line = readable(line)
    return line and string.match(line, FOLDER) or nil
end

--- A library an AddOn carries, named in a path ("Foo/Libs/LibBar/...").
function Text.LibOf(line)
    line = readable(line)
    return line and string.match(line, LIB) or nil
end

--- A path as shown: without the [string "@..."] wrapper, and in short form without
--- "Interface/AddOns/".
function Text.Path(path, short)
    path = string.gsub(path, '^%[string "@?(.-)"%]$', "%1")
    if short then
        path = string.gsub(path, "^.-[Ii]nterface[/\\][Aa][Dd][Dd][Oo][Nn][Ss][/\\]", "")
        path = string.gsub(path, "^%.%.%.[^/\\]*[Aa][Dd][Dd][Oo][Nn][Ss][/\\]", "")
    end
    return path
end

--- Splits "Interface/AddOns/Foo/Bar.lua:12: rest" into path, line number and rest.
function Text.Where(line)
    if type(line) ~= "string" then
        return nil
    end
    local path, num, rest = string.match(line, '^(.-%.[Ll][Uu][Aa]"?%]?):(%d+):%s?(.*)$')
    if not path then
        path, num, rest = string.match(line, "^(%[string .-%]):(%d+):%s?(.*)$")
    end
    return path, num, rest
end

-- Blizzard's own code, and Lightning Bug, are never blamed while another AddOn is on the stack.
local function bystander(folder)
    return folder == addonName or string.match(folder, "^Blizzard_") ~= nil
end

--- Which AddOn an error most likely comes from: the one named where it was raised ("sure"),
--- else the first AddOn down the stack that called into the game's code.
--- Returns folder, sure, library.
function Text.Blame(message, stack)
    message, stack = readable(message), readable(stack)
    local firstLine = message and string.match(message, "^[^\n]*") or ""
    local where = Text.FolderOf(firstLine)
    if where and not bystander(where) then
        return where, true, Text.LibOf(firstLine)
    end
    if stack then
        for line in string.gmatch(stack, "[^\n]+") do
            local folder = Text.FolderOf(line)
            if folder and not bystander(folder) then
                return folder, false, Text.LibOf(line)
            end
        end
    end
    if where then
        return where, true, nil
    end
    return nil, false, nil
end

--- The error's words without the place in the code.
function Text.Words(message)
    message = readable(message)
    if not message then
        return ""
    end
    local firstLine = string.match(message, "^[^\n]*")
    local _, _, rest = Text.Where(firstLine)
    return rest or firstLine
end

--- Where it happened, short: "Foo/Bar.lua", 12.
function Text.Place(message, stack)
    message, stack = readable(message), readable(stack)
    local path, num = Text.Where(message and string.match(message, "^[^\n]*") or "")
    if not path and stack then
        for line in string.gmatch(stack, "[^\n]+") do
            path, num = Text.Where(line)
            if path then
                break
            end
        end
    end
    if not path then
        return nil
    end
    return Text.Path(path, true), tonumber(num)
end

-- ---------------------------------------------------------------------------------------------
-- Plain words, for players who don't read Lua. First match wins.
-- ---------------------------------------------------------------------------------------------

Text.MEANINGS = {
    -- Capture.TEST_MESSAGE, raised by /lbug test (ADR-0038).
    {
        "Lightning Bug test error",
        "A test error from /lbug test. It shows that errors reach Lightning Bug. It is not a bug: "
            .. "clear it whenever you like.",
    },
    {
        "secret",
        "The AddOn tried to read a value the game keeps secret during a fight or under its AddOn rules. "
            .. "Only the AddOn's author can fix this.",
    },
    {
        "attempt to index a nil value",
        "The AddOn looked inside something that wasn't there (nil): often a frame, a setting or another "
            .. "AddOn it expected.",
    },
    { "attempt to index", "The AddOn looked inside something that can't be looked into." },
    {
        "attempt to call a nil value",
        "The AddOn called a function that doesn't exist. Often a game function that changed or was removed, "
            .. "so the AddOn may be out of date.",
    },
    { "attempt to call", "The AddOn called something that isn't a function." },
    { "attempt to perform arithmetic", "The AddOn did math with something that isn't a number." },
    { "attempt to compare", "The AddOn compared two things that can't be compared." },
    { "attempt to concatenate", "The AddOn joined text with something that isn't text." },
    { "stack overflow", "Something called itself again and again until the game stopped it." },
    { "script ran too long", "The AddOn took too long and the game stopped it." },
    { "bad argument", "The AddOn gave a function the wrong kind of value." },
    { "^Usage:", "The AddOn called a game function the wrong way. It may be out of date." },
    { "^%[ADDON_ACTION_FORBIDDEN%]", "The game refused an action the AddOn isn't allowed to take at all." },
    {
        "^%[ADDON_ACTION_BLOCKED%]",
        "The game blocked an action only it may take during a fight. Often harmless, but a button or frame "
            .. "may not work until the fight ends.",
    },
    { "^%[MACRO_ACTION", "The game blocked a macro's action." },
    { "^%[Lua warning%]", "A warning from the game, not an error: the AddOn still ran." },
    { "out of memory", "The game ran out of memory for AddOns." },
}

function Text.Meaning(message)
    message = readable(message)
    if not message then
        return nil
    end
    local words = Text.Words(message)
    for _, m in ipairs(Text.MEANINGS) do
        if string.find(words, m[1]) or string.find(message, m[1]) then
            return m[2]
        end
    end
    return nil
end

--- The stack lines worth a look: the blamed AddOn's own (up to max), else the first lines that
--- aren't the game's C functions.
function Text.KeyLines(stack, culprit, max)
    max = max or 3
    stack = readable(stack)
    if not stack then
        return {}
    end
    local mine, others = {}, {}
    for line in string.gmatch(stack, "[^\n]+") do
        if not string.find(line, "^%[C%]") and not string.find(line, "^%.%.%.") then
            if culprit and Text.FolderOf(line) == culprit then
                if #mine < max then
                    mine[#mine + 1] = line
                end
            elseif #others < max then
                others[#others + 1] = line
            end
        end
    end
    return #mine > 0 and mine or others
end

-- ---------------------------------------------------------------------------------------------
-- Signatures: what makes two errors the same problem
-- ---------------------------------------------------------------------------------------------

local SIGNATURE_FRAMES = 3
local SIGNATURE_WORDS = 300

--- The error's words with the parts that change between repeats replaced: hex addresses,
--- "table: 0000020F8A3C1B40", quoted values and numbers.
function Text.Normalise(words)
    words = string.gsub(words, "0x%x+", "<addr>")
    words = string.gsub(words, "(%a+): %x%x%x%x%x%x%x%x+", "%1: <addr>")
    words = string.gsub(words, "'[^']*'", "'?'")
    words = string.gsub(words, '"[^"]*"', '"?"')
    words = string.gsub(words, "%d+%.?%d*", "#")
    return words
end

--- The top stack frames that are Lua code: "path:line", most recent first.
local function topFrames(stack)
    local out = {}
    if not stack then
        return out
    end
    for line in string.gmatch(stack, "[^\n]+") do
        local path, num = Text.Where(line)
        if path and Text.FolderOf(line) ~= addonName then
            out[#out + 1] = path .. ":" .. num
            if #out >= SIGNATURE_FRAMES then
                break
            end
        end
    end
    return out
end

--- One record's signature: kind, the place it was raised, its normalised words and the top
--- frames of its stack. Records with the same signature are one problem. The words are escaped
--- first, so an error copied from Blizzard's frame (stored escaped) and the same error caught live
--- (raw) share a signature.
function Text.Signature(record)
    local message = readable(record.message)
    local place = ""
    local words
    if message then
        message = Text.Escape(message)
        local firstLine = string.match(message, "^[^\n]*")
        local path, num, rest = Text.Where(firstLine)
        if path then
            place = path .. ":" .. num
        end
        words = string.sub(Text.Normalise(rest or firstLine), 1, SIGNATURE_WORDS)
    elseif record.hidden then
        words = "(hidden)"
    else
        words = "(" .. tostring(record.unsupported or "nil") .. ")"
    end
    local frames = table.concat(topFrames(readable(record.stack)), " < ")
    return table.concat({ record.kind or "error", place, words, frames }, "|")
end

-- ---------------------------------------------------------------------------------------------
-- Copies
-- ---------------------------------------------------------------------------------------------

--- Replaces each name (characters, realms) with <me> in a copy. Longer names go first, so
--- "Name-Area52" loses both parts. A 2-byte name (WoW allows 2-letter character names) is
--- replaced only as a whole word, so it does not eat into other words; a 1-byte one is skipped.
function Text.Scrub(s, names)
    if type(s) ~= "string" then
        return s
    end
    local list, seen = {}, {}
    for _, name in ipairs(names or {}) do
        name = readable(name)
        if type(name) == "string" and #name >= 2 and not seen[name] then
            seen[name] = true
            list[#list + 1] = name
        end
    end
    table.sort(list, function(a, b)
        if #a ~= #b then
            return #a > #b
        end
        return a < b
    end)
    for _, name in ipairs(list) do
        local pattern = string.gsub(name, "%p", "%%%0")
        if #name == 2 then
            pattern = "%f[%w]" .. pattern .. "%f[%W]"
        end
        s = string.gsub(s, pattern, "<me>")
    end
    return s
end

--- A date and time for display: stored times are time() integers.
function Text.Date(t)
    if type(t) ~= "number" then
        return "?"
    end
    return date("%Y-%m-%d %H:%M:%S", t)
end

local KIND_TITLE =
    { error = "Lua error", blocked = "Blocked action", forbidden = "Forbidden action", warning = "Lua warning" }

-- The line for a problem first seen in Blizzard's error frame, before Lightning Bug loaded.
Text.FROM_BLIZZARD = "First caught by the game's own error list, before Lightning Bug loaded."

--- A problem as plain text. full: the whole stack and the locals, fenced for Discord and GitHub;
--- else the message and the key lines. info: { game = string, names = { ... } }.
function Text.Report(problem, full, info)
    info = info or {}
    local lines = {}
    local function add(s)
        lines[#lines + 1] = s
    end
    if full then
        add("```text")
    end
    if problem.message then
        add(problem.message)
    elseif problem.hidden then
        add("(The game kept this message secret, so it can't be shown.)")
    else
        add("(No message.)")
    end
    local who = problem.addon and (problem.addon .. (problem.sure and "" or " (likely)")) or "unknown"
    if problem.lib then
        who = who .. ", in its copy of " .. problem.lib
    end
    local count = problem.count or 1
    add(
        string.format(
            "%s from %s. Seen %d time%s, first %s, last %s.",
            KIND_TITLE[problem.kind] or "Problem",
            who,
            count,
            count == 1 and "" or "s",
            Text.Date(problem.first),
            Text.Date(problem.last)
        )
    )
    if problem.source == "blizzard" then
        add(Text.FROM_BLIZZARD)
    end
    if info.game then
        add(info.game)
    end
    if full then
        if problem.stack then
            add("")
            add("Stack:")
            add(problem.stack)
        end
        if problem.locals then
            add("")
            add("Locals:")
            add(problem.locals)
        end
        add("```")
    else
        for _, line in ipairs(Text.KeyLines(problem.stack, problem.addon, 4)) do
            add("  " .. line)
        end
    end
    return Text.Scrub(table.concat(lines, "\n"), info.names)
end
