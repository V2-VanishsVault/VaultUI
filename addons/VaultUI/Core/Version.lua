-- VaultUI's release version (written by release-please) and its plugin API version (ADR-0012).
-- The two move separately: the API version changes only when the plugin API does.
local _, ns = ...

local VERSION = "0.0.0" -- x-release-please-version

ns.VERSION = VERSION

-- Plugin API version. 0.x may break in any release; 1.0 arrives with the first public release.
-- Minor: additions. Major: breaking changes.
ns.API_MAJOR = 0
ns.API_MINOR = 2

-- What VaultUI.Has(feature) reports. Add a feature here when it ships; never remove one in a minor.
ns.FEATURES = {
    ["hooks.event"] = true,
    ["hooks.filter"] = true,
    ["hooks.slot"] = true,
    ["hooks.blizzard"] = true,
    ["commands"] = true,
    ["settings.db"] = true,
    ["events.coalesce"] = true,
}

-- VaultUI draws everything through VaultComponentsLib (ADR-0006).
local VCL = LibStub("VaultComponentsLib-1.0", true)
ns.VCL = VCL

-- The library contract the window needs, and the parts of it that are checked at load. The .toc
-- names no version, so an older VaultComponentsLib folder still loads. A release version cannot
-- be compared yet (an unreleased library reports "0.0.0"), so the check looks for the contract
-- 0.7 API itself. ns.VCL_TOO_OLD is nil when the library is new enough, else the version found.
ns.VCL_CONTRACT = "0.7"
local VCL_NEEDS = {
    "Surface",
    "Text",
    "Separator",
    "Tabs",
    "IconButton",
    "ScrollArea",
    "Switch",
    "Slider",
    "Input",
    "IsRestricted",
    "AfterRestrictions",
}

local function vclTooOld()
    if type(VCL) ~= "table" then
        return true
    end
    for _, name in ipairs(VCL_NEEDS) do
        if type(VCL[name]) ~= "function" then
            return true
        end
    end
    return type(VCL.Client) ~= "table" or type(VCL.Client.hasRestrictions) ~= "boolean"
end

if vclTooOld() then
    ns.VCL_TOO_OLD = type(VCL) == "table" and tostring(VCL.VERSION) or "none"
end
