-- VCL.Media: a thin wrapper over LibSharedMedia-3.0 (LSM), embedded unmodified in Libs/ (ADR-0028).
-- LSM is the shared list of named fonts, textures and sounds that many AddOns read and add to.
--
--   VCL.Media.Register(type, key, path, langmask?)  add media to LSM (and to our own list, used
--                                         when LSM is absent); the mask since contract 0.8
--   VCL.Media.Fetch(type, key, fallback)  the path for a key; never nil for the types with a default
--   VCL.Media.List(type)                  the sorted keys of a type
--   ns.Media.RegisterOwn()                register the library's own media (Media.OWN); internal
--   ns.Media.Has(type, key)               true when LSM (or our own list) has the key; internal
--   ns.Media.IsKnown(type, path)          C_UIFileAsset.IsKnownFile for the types LSM checks; internal
--
-- Since contract 0.8, Register checks C_UIFileAsset.IsKnownFile before calling LSM, so LSM never
-- reports an unknown file to the error handler because of us: the file is skipped, and one chat
-- line per session says to restart the game (a file copied in while the game runs is not known
-- until then). A key LSM refuses is not kept in our own list either (the 0.8 fix).
--
-- Fetch remembers each type and key it was asked for. When LSM later registers one of those keys
-- (LibSharedMedia_Registered) or a player sets a global override for that type
-- (LibSharedMedia_SetGlobal), the library drops its style caches and repaints every widget on the
-- next frame, the same token invalidation a palette change causes.
--
-- Fetch honours LSM's global override on purpose: that is LSM's contract with players.
-- .luacheckrc does not list these reads yet (not this unit's file); the build report asks for them.
-- luacheck: read globals GetLocale C_UIFileAsset
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Media = {}

--- LSM's media types.
Media.TYPES = {
    BACKGROUND = "background",
    BORDER = "border",
    FONT = "font",
    STATUSBAR = "statusbar",
    SOUND = "sound",
}

-- What Fetch returns when neither LSM, our own list nor the caller has a path. Border and sound
-- have none: a missing border draws nothing and a missing sound plays nothing.
local WHITE = "Interface\\Buttons\\WHITE8X8"
local DEFAULTS = {
    background = WHITE,
    statusbar = WHITE,
    font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",
}

--- The library's own media, registered with LSM by RegisterOwn: { type, key, path } entries with
--- paths under Interface\AddOns\VaultComponentsLib\Media\ (ADR-0006). Empty until the art lands.
Media.OWN = {}

local lsm -- the LibSharedMedia-3.0 instance, or nil
local own = {} -- own[type][key] = path: everything LSM (or, without LSM, our own list) took
local masks = {} -- masks[type][key] = the langmask Register was given, replayed on Attach
local used = {} -- used[type][key] = true: every key Fetch was asked for
local ownDone = 0 -- how many Media.OWN entries RegisterOwn has handled
local toldRestart = false -- the "Restart the game" line was printed this session

-- LibSharedMedia's language bits, and this client's (LSM's own table, for when LSM is absent).
local LOCALE_BITS = { koKR = 1, ruRU = 2, zhCN = 4, zhTW = 8 }
local WESTERN = 128
local function localeBit()
    local locale = GetLocale and GetLocale()
    return LOCALE_BITS[locale] or WESTERN
end

local function invalidate()
    if ns.Style and ns.Style.Invalidate then
        ns.Style.Invalidate()
    end
end

local function onRegistered(_, mediatype, key)
    local keys = used[mediatype]
    if keys and keys[key] then
        invalidate()
    end
end

local function onSetGlobal(_, mediatype)
    if used[mediatype] then
        invalidate()
    end
end

-- A table that stands for this module in LSM's callback registry (CallbackHandler keys by it).
local listener = {}

--- Uses `instance` as LSM, or works without LSM when it is nil. Called at load with the embedded
--- copy; specs call it with a stub.
function Media.Attach(instance)
    if lsm and lsm.UnregisterAllCallbacks then
        lsm.UnregisterAllCallbacks(listener)
    end
    lsm = instance
    if lsm and lsm.RegisterCallback then
        lsm.RegisterCallback(listener, "LibSharedMedia_Registered", onRegistered)
        lsm.RegisterCallback(listener, "LibSharedMedia_SetGlobal", onSetGlobal)
    end
    -- Our own media must reach a newly attached LSM too, with the mask it was registered with.
    if lsm and lsm.Register then
        for mediatype, keys in pairs(own) do
            for key, path in pairs(keys) do
                lsm:Register(mediatype, key, path, masks[mediatype] and masks[mediatype][key])
            end
        end
    end
end

-- The types LSM checks with IsKnownFile by path (fonts it checks by path or file id).
local CHECKED_BY_PATH = { background = true, border = true, statusbar = true, sound = true }

--- True when C_UIFileAsset knows `path`, for the types LSM checks (a font by path or file id, and
--- background, border, statusbar and sound by path). Other types and values, and clients without
--- the API, count as known: a custom type's data need not be a file.
function Media.IsKnown(mediatype, path)
    local api = C_UIFileAsset
    if not (api and api.IsKnownFile) then
        return true
    end
    if mediatype == "font" or (CHECKED_BY_PATH[mediatype] and type(path) == "string") then
        return api.IsKnownFile(path) and true or false
    end
    return true
end

local function tellRestart()
    if toldRestart then
        return
    end
    toldRestart = true
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("VaultComponentsLib: Restart the game to load new files.")
    end
end

--- Registers media under a type and key, with LSM's language mask for fonts (`langmask`, since
--- contract 0.8). Returns true when LSM took it (or, without LSM, our own list). A file the client
--- does not know is refused before LSM is called (one chat line per session says to restart). LSM
--- refuses a key that is already registered and a font whose mask lacks this client's language; a
--- refused key is not kept in our own list. Without LSM, our own list applies the same mask rule
--- and keeps the first path for a key.
function Media.Register(mediatype, key, path, langmask)
    if type(mediatype) ~= "string" or type(key) ~= "string" or path == nil then
        error("VCL.Media.Register(type, key, path): type and key must be strings and path set", 2)
    end
    if langmask ~= nil and type(langmask) ~= "number" then
        error("VCL.Media.Register(type, key, path, langmask): langmask must be a number", 2)
    end
    mediatype = string.lower(mediatype)
    if not Media.IsKnown(mediatype, path) then
        tellRestart()
        return false
    end
    own[mediatype] = own[mediatype] or {}
    local took
    if lsm and lsm.Register then
        took = lsm:Register(mediatype, key, path, langmask) and true or false
    elseif own[mediatype][key] ~= nil then
        took = own[mediatype][key] == path
    elseif mediatype == "font" then
        -- LSM's rule: a mask must include this client's bit; no mask means Western only.
        local bit = localeBit()
        if langmask ~= nil then
            took = math.floor(langmask / bit) % 2 == 1
        else
            took = bit == WESTERN
        end
    else
        took = true
    end
    if took and own[mediatype][key] == nil then
        own[mediatype][key] = path
        masks[mediatype] = masks[mediatype] or {}
        masks[mediatype][key] = langmask
    end
    return took
end

--- True when LSM (or, without LSM, our own list) has `key` under `mediatype`.
function Media.Has(mediatype, key)
    if type(mediatype) ~= "string" or type(key) ~= "string" then
        return false
    end
    mediatype = string.lower(mediatype)
    if lsm and lsm.IsValid then
        if lsm:IsValid(mediatype, key) then
            return true
        end
    elseif lsm and lsm.Fetch then
        if lsm:Fetch(mediatype, key, true) ~= nil then
            return true
        end
    end
    return own[mediatype] ~= nil and own[mediatype][key] ~= nil
end

--- The path for a type and key: LSM's (with its global override), else our own list's, else
--- `fallback`, else the type's built-in default. Nil only for border and sound with no match.
function Media.Fetch(mediatype, key, fallback)
    if type(mediatype) ~= "string" then
        return fallback
    end
    mediatype = string.lower(mediatype)
    used[mediatype] = used[mediatype] or {}
    if key ~= nil then
        used[mediatype][key] = true
    end
    if lsm and lsm.Fetch and key ~= nil then
        local path = lsm:Fetch(mediatype, key, true)
        if path ~= nil then
            return path
        end
    end
    local keys = own[mediatype]
    if keys and key ~= nil and keys[key] ~= nil then
        return keys[key]
    end
    if fallback ~= nil then
        return fallback
    end
    return DEFAULTS[mediatype]
end

--- The sorted keys of a type: LSM's list when LSM is there, else our own list's.
function Media.List(mediatype)
    if type(mediatype) ~= "string" then
        return {}
    end
    mediatype = string.lower(mediatype)
    local out = {}
    if lsm and lsm.List then
        local list = lsm:List(mediatype)
        if list then
            for i, key in ipairs(list) do
                out[i] = key
            end
            return out
        end
    end
    for key in pairs(own[mediatype] or {}) do
        out[#out + 1] = key
    end
    table.sort(out)
    return out
end

--- True when LSM is attached.
function Media.HasShared()
    return lsm ~= nil
end

--- Registers the entries of Media.OWN not registered yet, so files loaded later can add entries
--- and call it again. Returns the number LSM (or our own list) took.
function Media.RegisterOwn()
    local count = 0
    for i = ownDone + 1, #Media.OWN do
        local entry = Media.OWN[i]
        if Media.Register(entry[1], entry[2], entry[3]) then
            count = count + 1
        end
        ownDone = i
    end
    return count
end

Media.Attach(LibStub and LibStub("LibSharedMedia-3.0", true) or nil)
Media.RegisterOwn()

ns.Media = Media
VCL.Media = {
    TYPES = Media.TYPES,
    Register = Media.Register,
    Fetch = Media.Fetch,
    List = Media.List,
    HasShared = Media.HasShared,
}
