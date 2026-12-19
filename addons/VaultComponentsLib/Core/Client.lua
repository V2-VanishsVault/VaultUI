-- The client seam (ADR-0004). Code that differs between game clients asks this module, never
-- WOW_PROJECT_ID or the interface number directly, so a later retail build is one file to change.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Client = {}

local version, build, _, interface = GetBuildInfo()
Client.version = version
Client.build = tonumber(build)
Client.interface = interface
Client.projectId = WOW_PROJECT_ID

-- WoW: Forever reports the "camelot" project. Never test for WOW_PROJECT_MAINLINE: Forever runs
-- the modern client but is not mainline.
Client.isForever = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT

--- Looks up a dotted global path ("C_AddOns.GetAddOnMetadata") without erroring on missing parts.
--- Returns the value, or nil when any part is missing.
function Client.Get(path)
    local value = _G
    for part in string.gmatch(path, "[^%.]+") do
        if type(value) ~= "table" then
            return nil
        end
        value = value[part]
    end
    return value
end

--- True when the dotted global path names a function this client provides.
function Client.Has(path)
    return type(Client.Get(path)) == "function"
end

--- True when this client has secret values (issecretvalue exists).
Client.hasSecrets = type(issecretvalue) == "function"

--- True when this client reports addon restrictions (C_RestrictedActions).
Client.hasRestrictions = Client.Has("C_RestrictedActions.IsAddOnRestrictionActive")

VCL.Client = Client
ns.Client = Client
