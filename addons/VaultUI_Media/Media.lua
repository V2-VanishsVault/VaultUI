-- Hands VaultUI Media's font catalog, texture manifest and icon sets to Vault Components Lib at file
-- load (docs/plan/vcl-media.md, section 3.1; docs/plan/settings-minimap-icons.md, section 3.3).
-- Nothing else: no frames, no events, no globals.
--
-- The packs name contract 0.8; VCL refuses a pack built for a newer contract major, and an older
-- VCL without VCL.Fonts or VCL.Textures.AddPack is skipped without an error.
--
-- For probe F8 (section 11) it records, in ns.F8, what it found when this file ran:
--   vclLoaded       C_AddOns.IsAddOnLoaded's second return for VCL (whether VCL had finished loading)
--   coreFamilies    how many of VCL's own font families are enabled and usable on this client
--   coreRegistered  how many of those were already registered with LibSharedMedia
--   coreFontsReady  true when every one of them was (VCL registered at file load, or its
--                   ADDON_LOADED fallback had already run)
local _, ns = ...

local NAME = "VaultUI Media"
local CONTRACT = "0.8"
local ROOT = "Interface\\AddOns\\VaultUI_Media\\"

local VCL = LibStub and LibStub("VaultComponentsLib-1.0", true)

-- Probe F8: counts only VCL's own ("core") families. Read before the packs are added.
local function recordF8()
    local _, loaded = C_AddOns.IsAddOnLoaded("VaultComponentsLib")
    local record = { vclLoaded = loaded == true, coreFamilies = 0, coreRegistered = 0 }
    if VCL and VCL.Fonts and VCL.Fonts.Families then
        for _, family in ipairs(VCL.Fonts.Families()) do
            if family.source == "core" and family.enabled and family.usable then
                record.coreFamilies = record.coreFamilies + 1
                if family.registered then
                    record.coreRegistered = record.coreRegistered + 1
                end
            end
        end
    end
    record.coreFontsReady = record.coreRegistered == record.coreFamilies
    ns.F8 = record
end

recordF8()

if VCL and VCL.Fonts and VCL.Fonts.AddCatalog and ns.FontCatalog then
    VCL.Fonts.AddCatalog({
        name = NAME,
        version = ns.VERSION,
        contract = CONTRACT,
        folder = ROOT .. "Fonts",
        files = ns.FontCatalog.files,
        families = ns.FontCatalog.families,
    })
end

if VCL and VCL.Textures and VCL.Textures.AddPack and ns.TextureManifest then
    VCL.Textures.AddPack({
        name = NAME,
        version = ns.VERSION,
        contract = CONTRACT,
        folder = ROOT .. "Textures",
        manifest = ns.TextureManifest,
    })
end

-- The window icon sets (ADR-0090): VCL.IconSets is since contract 0.9, so they name 0.9 and are
-- skipped on an older library without it.
local ICON_CONTRACT = "0.9"
if VCL and VCL.IconSets and VCL.IconSets.Add and ns.IconSets then
    for _, key in ipairs({ "mono", "color" }) do
        local set = ns.IconSets[key]
        if set then
            VCL.IconSets.Add({
                id = set.id,
                name = set.name,
                version = ns.VERSION,
                style = set.style,
                contract = ICON_CONTRACT,
                folder = ROOT .. "Icons",
                sizes = set.sizes,
                ext = set.ext,
                icons = set.icons,
            })
        end
    end
end
