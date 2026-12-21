-- VaultUI's release version (written by release-please) and its plugin API version (ADR-0012).
-- The two move separately: the API version changes only when the plugin API does.
local _, ns = ...

local VERSION = "0.0.0" -- x-release-please-version

ns.VERSION = VERSION

-- Plugin API version. 0.x may break in any release; 1.0 arrives with the first public release.
-- Minor: additions. Major: breaking changes.
ns.API_MAJOR = 0
ns.API_MINOR = 3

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
-- be compared yet (an unreleased library reports "0.0.0"), so the check looks for the API itself.
-- ns.VCL_TOO_OLD is nil when the library is new enough, else the version found.
--
-- Contract 0.8 because VaultUI uses its additions: the Select component and VCL.IsPopupOpen and
-- VCL.ClosePopups (the Font Manager and Components pages, Escape over an open list; ADR-0054),
-- VCL.Fonts (the Style module's font settings, the Font Manager page), VCL.Textures.AddPack (the
-- Textures page's packs), VCL.BarEffects and VCL.Glow (the Animation page), the web look
-- (ADR-0057): Color.MixOKLCH (the Textures page's bevels) and the theme roles the window's
-- buttons, swatch button and fields are painted with, and the gradients of ADR-0066:
-- VCL.ReadableGradient stands for the Tabs' selectedGradient (the selected navigation item), the
-- Text divider and the Separator's gradient variant, which came with it. A role or a prop cannot
-- be checked as a function, so a function from the same amendment stands for them. Headings no
-- longer use VCL.GradientText (plain since the owner's request of 2026-12-20), so it is not
-- checked.
--
-- Contract 0.9 (ADR-0071, the part model) does not raise this: VaultUI needs nothing it adds, and
-- its two changed merges (frame field by field, keyed layers) leave every widget the window paints
-- resolving exactly as before (tests/VaultUI/window_snapshot_spec.lua). One page uses a 0.9
-- addition optionally: the Icons developer page reads VCL.IconSets (ADR-0090), feature-detected at
-- each call; with an older library it says the library has no icon-set registry. VaultUI moves to
-- 0.9 when it first needs a 0.9 addition (the VCL.Window phases), with the function that stands
-- for it here.
ns.VCL_CONTRACT = "0.8"
-- Dotted names are a function inside one of the library's tables.
local VCL_NEEDS = {
    -- Contract 0.7.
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
    -- Contract 0.8.
    "Select",
    "IsPopupOpen",
    "ClosePopups",
    "Color.MixOKLCH",
    "Fonts.Status",
    "Textures.AddPack",
    "BarEffects.Attach",
    "Glow.Start",
    "ReadableGradient",
}

local function has(name)
    local owner, member = string.match(name, "^(%a+)%.(%a+)$")
    if owner then
        local t = VCL[owner]
        return type(t) == "table" and type(t[member]) == "function"
    end
    return type(VCL[name]) == "function"
end

local function vclTooOld()
    if type(VCL) ~= "table" then
        return true
    end
    for _, name in ipairs(VCL_NEEDS) do
        if not has(name) then
            return true
        end
    end
    return type(VCL.Client) ~= "table" or type(VCL.Client.hasRestrictions) ~= "boolean"
end

if vclTooOld() then
    ns.VCL_TOO_OLD = type(VCL) == "table" and tostring(VCL.VERSION) or "none"
end
