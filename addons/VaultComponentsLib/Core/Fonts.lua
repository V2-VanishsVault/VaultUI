-- VCL.Fonts (since contract 0.8; ADR-0045, ADR-0046, ADR-0047, ADR-0052): the library's own fonts
-- and packs other AddOns add, registered with LibSharedMedia through VCL.Media.Register. There is
-- no import of the player's own fonts (ADR-0052): a player adds one through any LibSharedMedia
-- AddOn instead.
--
--   VCL.Fonts.AddCatalog(pack)        add a pack; its enabled, usable, known files register at once
--   VCL.Fonts.Families(group?)        every family as new tables, sorted by group then label
--   VCL.Fonts.Enable(family)          mark enabled and register now
--   VCL.Fonts.Disable(family)         mark disabled; "reload" (LSM has no unregister)
--   VCL.Fonts.Path(family, bold?)     path, scale, ok; STANDARD_TEXT_FONT, 1, false when unusable
--   VCL.Fonts.Validate(path)          IsKnownFile, then SetFont under pcall on our own FontString
--   VCL.Fonts.Status(family)          why a family is or is not loaded (since contract 0.8, ADR-0054)
--
-- The saved table, VaultComponentsLibDB (account-wide), holds only
--   fonts = { disabled = { [familyKey] = true } }
-- An `imports` list saved before ADR-0052 is set to nil at load.
--
-- When fonts register: VCL's .toc sets LoadSavedVariablesFirst, so VaultComponentsLibDB is
-- readable when this file runs, and the core catalog (Media/Fonts/Catalog.lua) registers here.
-- When the table is not there yet (the directive did not apply, or the first session ever), it
-- registers at VCL's own ADDON_LOADED instead. ns.Fonts.loadPath records
-- which ran ("file" or "addon-loaded"), for probe F8.
--
-- Usable: this client's alphabet is covered. Every font here is Latin, so Western clients can use
-- all of them, ruRU clients only files with Cyrillic, and koKR, zhCN and zhTW clients none. The
-- language mask handed to LSM is Western (128), plus ruRU (2) for a file with Cyrillic.
-- .luacheckrc lists neither yet (not this unit's file); the build report asks for both entries.
--
-- The warm-up: once the player has logged in (PLAYER_LOGIN, or at once when IsLoggedIn() is already
-- true), every registered file is set on a hidden font string of our own, with some text, so the
-- client loads each file before a widget uses it. On a fresh client start the first SetFont of an
-- Atkinson file failed (ADR-0061) or drew no text. A file registered later (a pack added after
-- login, a family enabled) is warmed when it registers. The warm-up never reports: a failure there
-- is expected at worst, and the painter's retry covers a real one.
-- luacheck: globals VaultComponentsLibDB, read globals GetLocale
local addonName, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Fonts = {}

-- The contract this file implements; a pack built for a newer major is refused.
local CONTRACT_MAJOR = 0
local CORE_FOLDER = "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts"
local WESTERN, RUSSIAN = 128, 2
local CJK = { koKR = true, zhCN = true, zhTW = true }

-- The order the groups are listed in (the Fonts page's order); unknown groups come after.
local GROUP_ORDER = { clean = 1, condensed = 2, mono = 3, futuristic = 4, fantasy = 5 }

local families = {} -- families[key] = { key, label, group, scale, headingsOnly, source, regular, bold }
local files = {} -- files[fileKey] = { key, name, family, path, cyrillic, command, registered }
local pending = {} -- packs added before the saved table was ready
local reported = {} -- reported[message] = true: each report once per session
local db -- VaultComponentsLibDB.fonts once ready
local statusCache = {} -- statusCache[familyKey] = "unknown" | "refused": Status's file checks
local probe -- the hidden FontString Validate uses
local loggedIn = false -- the client can load fonts: PLAYER_LOGIN has fired
local warmHolder -- the hidden frame that holds the warm-up font strings
local warmPool = {} -- warmPool[path] = the font string that path was warmed on, once per session
local WARM_TEXT = "Aa"

Fonts.loadPath = nil

local function report(message)
    if reported[message] then
        return
    end
    reported[message] = true
    ns.Report("VaultComponentsLib: " .. message)
end

local function locale()
    return GetLocale and GetLocale() or "enUS"
end

local function usableFile(cyrillic)
    local loc = locale()
    if CJK[loc] then
        return false
    end
    if loc == "ruRU" then
        return cyrillic == true
    end
    return true
end

local function maskOf(cyrillic)
    return cyrillic and (WESTERN + RUSSIAN) or WESTERN
end

local function isDisabled(key)
    return db ~= nil and db.disabled[key] == true
end

-- Sets one registered, enabled, usable file on a hidden font string of our own, with text, once
-- per session. Under pcall and never reported (see the top of this file).
local function warmFile(file)
    if not loggedIn or not file.registered or isDisabled(file.family) or not usableFile(file.cyrillic) then
        return
    end
    local path = file.path
    if warmPool[path] then
        return
    end
    if not warmHolder then
        local ok, holder = pcall(CreateFrame, "Frame")
        if not ok or not holder then
            return
        end
        holder:Hide()
        warmHolder = holder
    end
    local ok, fontString = pcall(warmHolder.CreateFontString, warmHolder, nil, "ARTWORK")
    if not ok or not fontString then
        return
    end
    warmPool[path] = fontString
    local set, result = pcall(fontString.SetFont, fontString, path, 12, "")
    if set and result ~= false then
        pcall(fontString.SetText, fontString, WARM_TEXT)
    end
end

local function warmAll()
    for _, file in pairs(files) do
        warmFile(file)
    end
end

-- Registers one file when its family is enabled and the file is usable; Media.Register checks
-- IsKnownFile first, so LSM is never called for an unknown file. A file that registers after the
-- login is warmed at once.
local function registerFile(file)
    if file.registered or not db or isDisabled(file.family) or not usableFile(file.cyrillic) then
        return file.registered
    end
    file.registered = ns.Media.Register("font", file.name, file.path, maskOf(file.cyrillic))
    warmFile(file)
    return file.registered
end

local function registerFamily(key)
    local family = families[key]
    if not family then
        return
    end
    for _, weight in ipairs({ "regular", "bold" }) do
        local fileKey = family[weight]
        if fileKey and files[fileKey] then
            registerFile(files[fileKey])
        end
    end
end

local function majorOf(contract)
    if type(contract) ~= "string" then
        return nil
    end
    return tonumber(string.match(contract, "^(%d+)%."))
end

-- Adds a pack's families and files without registering them.
local function addPack(pack, source)
    local folder = pack.folder or CORE_FOLDER
    for _, entry in ipairs(pack.files or {}) do
        if type(entry) == "table" and type(entry.key) == "string" then
            if files[entry.key] then
                report('font file "' .. entry.key .. '" was added twice; the second is skipped')
            else
                files[entry.key] = {
                    key = entry.key,
                    name = entry.name,
                    family = entry.family,
                    weight = entry.weight,
                    path = folder .. "\\" .. entry.file,
                    cyrillic = entry.cyrillic == true,
                    command = entry.command == true,
                    tabular = entry.tabular == true,
                    source = source,
                }
            end
        end
    end
    for key, def in pairs(pack.families or {}) do
        local family = families[key]
        if not family then
            family = {
                key = key,
                label = def.label or key,
                group = def.group or "clean",
                scale = tonumber(def.scale) or 1,
                headingsOnly = def.headingsOnly == true or nil,
                source = source,
            }
            families[key] = family
        end
        -- A family split across two AddOns: each adds the weight it has.
        for _, weight in ipairs({ "regular", "bold" }) do
            local fileKey = def[weight]
            if family[weight] == nil and fileKey and files[fileKey] and files[fileKey].source == source then
                family[weight] = fileKey
            end
        end
    end
end

local function registerPack(pack)
    for key in pairs(pack.families or {}) do
        registerFamily(key)
    end
end

--- Checks a font path: IsKnownFile, then SetFont under pcall on a hidden FontString of our own.
--- Returns true, or false and "unknown" or "refused". Never registers anything.
function Fonts.Validate(path)
    if type(path) ~= "string" or path == "" then
        return false, "unknown"
    end
    if not ns.Media.IsKnown("font", path) then
        return false, "unknown"
    end
    if not probe then
        local holder = CreateFrame("Frame")
        holder:Hide()
        probe = holder:CreateFontString(nil, "ARTWORK")
    end
    local ok, result = pcall(probe.SetFont, probe, path, 12, "")
    if not ok or result == false then
        return false, "refused"
    end
    return true
end

-- The saved table is readable: register the core catalog and the packs added so far.
local function ready(path)
    if db then
        return
    end
    if type(VaultComponentsLibDB) ~= "table" then
        VaultComponentsLibDB = {}
    end
    local saved = VaultComponentsLibDB
    if type(saved.fonts) ~= "table" then
        saved.fonts = {}
    end
    if type(saved.fonts.disabled) ~= "table" then
        saved.fonts.disabled = {}
    end
    -- The import list ADR-0052 removed: drop it so stale entries do not linger.
    saved.fonts.imports = nil
    db = saved.fonts
    Fonts.loadPath = path
    for _, pack in ipairs(pending) do
        registerPack(pack)
    end
    pending = nil
end

--- Adds a font pack. Refused with false and "contract" when built for a newer contract major. A
--- duplicate file key is skipped and reported once. Enabled, usable, known files register at once.
function Fonts.AddCatalog(pack)
    if type(pack) ~= "table" then
        error("VCL.Fonts.AddCatalog(pack): pack must be a table", 2)
    end
    local major = majorOf(pack.contract)
    if major == nil or major > CONTRACT_MAJOR then
        return false, "contract"
    end
    addPack(pack, pack.name or "?")
    for key in pairs(pack.families or {}) do
        statusCache[key] = nil
    end
    if db then
        registerPack(pack)
    else
        pending[#pending + 1] = pack
    end
    return true
end

local function familyInfo(family)
    local info = {
        key = family.key,
        label = family.label,
        group = family.group,
        regular = family.regular,
        bold = family.bold,
        scale = family.scale,
        headingsOnly = family.headingsOnly,
        source = family.source,
        enabled = not isDisabled(family.key),
        registered = false,
        usable = false,
        cyrillic = true,
        command = false,
    }
    local any = false
    for _, weight in ipairs({ "regular", "bold" }) do
        local file = family[weight] and files[family[weight]]
        if file then
            any = true
            info.registered = info.registered or file.registered == true
            info.usable = info.usable or usableFile(file.cyrillic)
            info.cyrillic = info.cyrillic and file.cyrillic
            info.command = info.command or file.command
        end
    end
    info.cyrillic = any and info.cyrillic or false
    return info
end

--- Every family (core and packs), or only `group`'s, as new tables sorted by group (the
--- Fonts page's order) then label.
function Fonts.Families(group)
    local out = {}
    for _, family in pairs(families) do
        if group == nil or family.group == group then
            out[#out + 1] = familyInfo(family)
        end
    end
    table.sort(out, function(a, b)
        local ga, gb = GROUP_ORDER[a.group] or 99, GROUP_ORDER[b.group] or 99
        if ga ~= gb then
            return ga < gb
        end
        if a.group ~= b.group then
            return a.group < b.group
        end
        if a.label ~= b.label then
            return a.label < b.label
        end
        return a.key < b.key
    end)
    return out
end

local function checkKey(fn, family)
    if type(family) ~= "string" then
        error("VCL.Fonts." .. fn .. "(family): family must be a string", 3)
    end
end

--- Marks a family enabled and registers its files now. Returns true.
function Fonts.Enable(family)
    checkKey("Enable", family)
    statusCache[family] = nil
    if db then
        db.disabled[family] = nil
    end
    registerFamily(family)
    return true
end

--- Marks a family disabled. Returns "reload": it leaves LSM at the next load.
function Fonts.Disable(family)
    checkKey("Disable", family)
    if db then
        db.disabled[family] = true
    end
    return "reload"
end

--- The path of a family's file (bold when asked and present, else the weight that is present),
--- its scale, and true when the family is enabled, registered and usable; otherwise
--- STANDARD_TEXT_FONT, 1 and false.
function Fonts.Path(family, bold)
    local fallback = STANDARD_TEXT_FONT
    if type(family) ~= "string" or isDisabled(family) then
        return fallback, 1, false
    end
    local def = families[family]
    if def then
        local first, second = def.regular, def.bold
        if bold then
            first, second = def.bold, def.regular
        end
        for _, fileKey in ipairs({ first or false, second or false }) do
            local file = fileKey and files[fileKey]
            if file and file.registered and usableFile(file.cyrillic) then
                return file.path, def.scale, true
            end
        end
    end
    return fallback, 1, false
end

--- Why a family is or is not loaded (since contract 0.8, ADR-0054): "ok" (registered and usable),
--- "disabled", "unusable" (this client's alphabet is not covered), "unknown" (the game does not
--- know its file), "refused" (the file is known but would not load, or LibSharedMedia did not
--- register it) or "missing" (no family has this key). The file checks for "unknown" and "refused"
--- use the regular file (else the bold one) through Validate, cached per family for the session;
--- Enable and AddCatalog clear the cache for the families they touch.
function Fonts.Status(family)
    if type(family) ~= "string" then
        return "missing"
    end
    local def = families[family]
    if not def then
        return "missing"
    end
    if isDisabled(family) then
        return "disabled"
    end
    local info = familyInfo(def)
    if not info.usable then
        return "unusable"
    end
    local _, _, ok = Fonts.Path(family)
    if ok then
        return "ok"
    end
    local cached = statusCache[family]
    if cached then
        return cached
    end
    local fileKey = def.regular or def.bold
    local file = fileKey and files[fileKey]
    local result = "refused"
    if file then
        local valid, reason = Fonts.Validate(file.path)
        if not valid and reason == "unknown" then
            result = "unknown"
        end
    else
        result = "unknown"
    end
    statusCache[family] = result
    return result
end

--- True when `key` is a family this module knows (Paint uses it to tell a family key from a file
--- path).
function Fonts.Has(key)
    return families[key] ~= nil
end

-- The core catalog joins first, so its families' source is "core".
if ns.FontCatalog then
    addPack(ns.FontCatalog, "core")
    pending[#pending + 1] = ns.FontCatalog
end

if type(VaultComponentsLibDB) == "table" then
    ready("file")
else
    local events = CreateFrame("Frame")
    events:RegisterEvent("ADDON_LOADED")
    events:SetScript("OnEvent", function(self, _, name)
        if name == addonName then
            self:UnregisterEvent("ADDON_LOADED")
            ready("addon-loaded")
        end
    end)
end

-- The warm-up waits for the login: fonts are not reliably loadable before it. When VCL loads after
-- the login (on demand), IsLoggedIn() is already true and the warm-up runs now.
local function login()
    if loggedIn then
        return
    end
    loggedIn = true
    warmAll()
end

if IsLoggedIn and IsLoggedIn() then
    login()
else
    local loginEvents = CreateFrame("Frame")
    loginEvents:RegisterEvent("PLAYER_LOGIN")
    loginEvents:SetScript("OnEvent", function(self)
        self:UnregisterEvent("PLAYER_LOGIN")
        login()
    end)
end

ns.Fonts = Fonts
VCL.Fonts = {
    AddCatalog = Fonts.AddCatalog,
    Families = Fonts.Families,
    Enable = Fonts.Enable,
    Disable = Fonts.Disable,
    Path = Fonts.Path,
    Validate = Fonts.Validate,
    Status = Fonts.Status,
}
