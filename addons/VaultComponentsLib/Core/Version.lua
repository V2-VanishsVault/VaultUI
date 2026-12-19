-- The library's version and its LibStub registration. Every other file starts with
--   local VCL = ns.VCL
--   if not VCL then return end
-- so nothing runs when a same-or-newer copy of the library is already loaded.
local _, ns = ...

local VERSION = "0.0.0" -- x-release-please-version
local MAJOR = "VaultComponentsLib-1.0"

local function parse(version)
    local major, minor, patch = string.match(version, "^(%d+)%.(%d+)%.(%d+)")
    return tonumber(major) or 0, tonumber(minor) or 0, tonumber(patch) or 0
end

--- Compares two "x.y.z" versions: -1 when a < b, 0 when equal, 1 when a > b.
local function compare(a, b)
    local a1, a2, a3 = parse(a)
    local b1, b2, b3 = parse(b)
    if a1 ~= b1 then
        return a1 < b1 and -1 or 1
    end
    if a2 ~= b2 then
        return a2 < b2 and -1 or 1
    end
    if a3 ~= b3 then
        return a3 < b3 and -1 or 1
    end
    return 0
end

-- LibStub keeps the copy with the highest integer minor for a major string. Derive it from
-- the release version so every release outranks the one before (research 13, section 10.5).
-- Minor and patch stay below 1000 (scripts/build.ts checks).
local function libStubMinor(version)
    local major, minor, patch = parse(version)
    return major * 1000000 + minor * 1000 + patch
end

local VCL = LibStub:NewLibrary(MAJOR, libStubMinor(VERSION))
if not VCL then
    return
end

VCL.VERSION = VERSION
VCL.MAJOR = MAJOR
VCL.MINOR = libStubMinor(VERSION)

--- True when the loaded library is at least `version` ("x.y.z"). Consumers call this at load and
--- show one clear message when the library is too old (ADR-0006).
function VCL.AtLeast(version)
    return compare(VERSION, version) >= 0
end

ns.VCL = VCL
ns.CompareVersions = compare
ns.LibStubMinor = libStubMinor
