-- Lightning Bug's own small client seam (ADR-0004). It may not use VaultComponentsLib's Client
-- module: the catcher must work when the library is broken (ADR-0014).
local _, ns = ...

local version, build, _, interface = GetBuildInfo()

local Client = {
    version = version,
    build = build,
    interface = interface,
    isForever = WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT,
}

--- "WoW 1.60.1 (71427), interface 16001": the game line of a copied report.
function Client.Summary()
    return string.format("WoW %s (%s), interface %s", tostring(version), tostring(build), tostring(interface))
end

ns.Client = Client
