-- VaultUI's own profile store (ADR-0012; no Ace3). SavedVariables: VaultUIDB.
--
--   VaultUIDB = {
--       schema = 1,
--       profiles = { Default = { plugins = { [pluginName] = { ...that plugin's settings... } } } },
--       chars = { ["Name - Realm"] = "Default" },   -- which profile each character uses
--       global = { disabledPlugins = { [pluginName] = true } },
--   }
--
-- A plugin's settings slice (handle.db) is its table in the active profile, with its defaults
-- copied in for missing keys. On logout, values equal to their defaults are removed again, so
-- the file stays small and a changed default reaches players who never changed that setting.
-- handle.db changes when the profile changes: never keep your own reference to it.
local _, ns = ...

local DB = {}

local SCHEMA = 1
local DEFAULT_PROFILE = "Default"

local data
local charKey
local defaultsByPlugin = {}

local function deepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local out = {}
    for k, v in pairs(value) do
        out[k] = deepCopy(v)
    end
    return out
end

local function deepEqual(a, b)
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    for k, v in pairs(a) do
        if not deepEqual(v, b[k]) then
            return false
        end
    end
    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end
    return true
end

local function fillDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if target[key] == nil then
            target[key] = deepCopy(value)
        elseif type(value) == "table" and type(target[key]) == "table" then
            fillDefaults(target[key], value)
        end
    end
end

local function stripDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" and type(target[key]) == "table" then
            stripDefaults(target[key], value)
            if next(target[key]) == nil then
                target[key] = nil
            end
        elseif deepEqual(target[key], value) then
            target[key] = nil
        end
    end
end

local function ensureProfile(name)
    local profile = data.profiles[name]
    if type(profile) ~= "table" then
        profile = {}
        data.profiles[name] = profile
    end
    profile.plugins = type(profile.plugins) == "table" and profile.plugins or {}
    return profile
end

local function characterKey()
    local Secrets = ns.VCL and ns.VCL.Secrets
    local name = UnitName("player")
    local realm = GetRealmName()
    if Secrets then
        name, realm = Secrets.String(name, nil), Secrets.String(realm, nil)
    end
    if type(name) ~= "string" or type(realm) ~= "string" then
        return nil
    end
    return name .. " - " .. realm
end

--- Loads (or creates) VaultUIDB. Call at VaultUI's ADDON_LOADED, never at file scope.
function DB.Load()
    data = VaultUIDB
    if type(data) ~= "table" or data.schema ~= SCHEMA then
        -- No earlier schema exists yet; a future schema change adds a migration here.
        data = { schema = SCHEMA }
    end
    data.profiles = type(data.profiles) == "table" and data.profiles or {}
    data.chars = type(data.chars) == "table" and data.chars or {}
    data.global = type(data.global) == "table" and data.global or {}
    data.global.disabledPlugins = type(data.global.disabledPlugins) == "table" and data.global.disabledPlugins or {}
    charKey = characterKey()
    local current = charKey and data.chars[charKey] or DEFAULT_PROFILE
    if type(current) ~= "string" then
        current = DEFAULT_PROFILE
    end
    ensureProfile(current)
    if charKey then
        data.chars[charKey] = current
    end
    DB.current = current
    VaultUIDB = data
end

function DB.IsLoaded()
    return data ~= nil
end

--- The settings slice of one plugin in the active profile, with its defaults filled in.
function DB.Slice(pluginName, defaults)
    defaultsByPlugin[pluginName] = defaults
    local plugins = ensureProfile(DB.current).plugins
    local slice = plugins[pluginName]
    if type(slice) ~= "table" then
        slice = {}
        plugins[pluginName] = slice
    end
    if defaults then
        fillDefaults(slice, defaults)
    end
    return slice
end

--- Account-wide data that is not part of a profile.
function DB.Global()
    return data.global
end

--- Sorted profile names.
function DB.Profiles()
    local names = {}
    for name in pairs(data.profiles) do
        names[#names + 1] = name
    end
    table.sort(names)
    return names
end

--- Creates a profile, empty or copied from another. Errors when it exists: plugins may add
--- profiles but never replace one (ADR-0012).
function DB.NewProfile(name, copyFrom)
    if type(name) ~= "string" or name == "" then
        error("NewProfile: name must be a non-empty string", 2)
    end
    if data.profiles[name] then
        error('NewProfile: a profile named "' .. name .. '" already exists', 2)
    end
    if copyFrom then
        if not data.profiles[copyFrom] then
            error('NewProfile: no profile named "' .. copyFrom .. '"', 2)
        end
        data.profiles[name] = deepCopy(data.profiles[copyFrom])
    end
    ensureProfile(name)
end

--- Switches this character to another profile. Returns true when it changed; the kernel then
--- re-points every handle.db and calls OnProfileChanged.
function DB.SetProfile(name)
    if not data.profiles[name] then
        error('SetProfile: no profile named "' .. tostring(name) .. '"', 2)
    end
    if name == DB.current then
        return false
    end
    DB.current = name
    if charKey then
        data.chars[charKey] = name
    end
    return true
end

--- Removes values equal to their defaults from every profile. Runs at PLAYER_LOGOUT.
function DB.Strip()
    if not data then
        return
    end
    for _, profile in pairs(data.profiles) do
        if type(profile) == "table" and type(profile.plugins) == "table" then
            for pluginName, slice in pairs(profile.plugins) do
                local defaults = defaultsByPlugin[pluginName]
                if defaults and type(slice) == "table" then
                    stripDefaults(slice, defaults)
                end
                if type(slice) == "table" and next(slice) == nil then
                    profile.plugins[pluginName] = nil
                end
            end
        end
    end
end

DB.DEFAULT_PROFILE = DEFAULT_PROFILE
ns.DB = DB
