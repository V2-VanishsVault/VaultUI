-- The one global VaultUI creates (ADR-0012): `VaultUI`, sealed, with four members.
--   VaultUI.Register(addonName, spec)  -> handle     (plugins only; see Core/Kernel.lua)
--   VaultUI.Version()                  -> release version, API major, API minor
--   VaultUI.Has(feature)               -> true when a feature exists ("hooks.filter", ...)
--   VaultUI.Each()                     -> iterator of name, info (copies, never handles)
-- Sealed means no AddOn can add, replace or remove members. It is a userdata proxy when the client
-- provides newproxy (rawset cannot touch userdata), otherwise a table that refuses writes.
local _, ns = ...

local api = {}

function api.Register(name, spec)
    return ns.Kernel.Register(name, spec)
end

function api.Version()
    return ns.VERSION, ns.API_MAJOR, ns.API_MINOR
end

function api.Has(feature)
    return ns.FEATURES[feature] == true
end

function api.Each()
    local list = ns.Kernel.List()
    local i = 0
    return function()
        i = i + 1
        local info = list[i]
        if info then
            return info.name, info
        end
    end
end

local function refuse()
    error("VaultUI is read-only", 2)
end

local function seal(target)
    local proxy
    if type(newproxy) == "function" then
        proxy = newproxy(true)
    else
        proxy = {}
    end
    local mt = getmetatable(proxy) or {}
    mt.__index = target
    mt.__newindex = refuse
    mt.__metatable = false
    mt.__tostring = function()
        return "VaultUI " .. ns.VERSION
    end
    if type(proxy) == "table" then
        setmetatable(proxy, mt)
    end
    return proxy
end

VaultUI = seal(api)
ns.Seal = seal
