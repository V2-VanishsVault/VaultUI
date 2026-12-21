-- VaultUI's launcher: one entry that opens VaultUI, shown in two places. Loads after Core/Slash.lua.
--
--   * A LibDataBroker-1.1 (LDB) "launcher" data object called "VaultUI". LDB is embedded unmodified
--     in Libs/ (ADR-0028). Display AddOns (broker bars, minimap button AddOns) draw it. VaultUI
--     does not embed LibDBIcon: its own minimap button is Core/MinimapButton.lua (ADR-0089),
--     which uses Launcher.Open, Launcher.FillTooltip and Launcher.Icon from here.
--   * Blizzard's AddOn compartment, the AddOns button by the minimap (Blizzard_Minimap). We call
--     AddonCompartmentFrame:RegisterAddon, its documented entry point for AddOns, so no global
--     function and no AddonCompartmentFunc .toc field is needed.
--
-- Both run ns.RunSlash, so a click does what /vui does: left-click opens or closes the VaultUI
-- window (Core/Window.lua), right-click lists modules and plugins in chat.
local addonName, ns = ...
local L = ns.L

local Launcher = {}

local FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"

--- The icon from our own .toc (## IconTexture), so the art is changed in one place.
function Launcher.Icon()
    local ok, value = pcall(C_AddOns.GetAddOnMetadata, addonName, "IconTexture")
    if ok and type(value) == "string" and value ~= "" then
        return value
    end
    return FALLBACK_ICON
end

--- What a click on either entry does. `button` is "LeftButton", "RightButton" or nil.
function Launcher.Open(button)
    if button == "RightButton" then
        ns.RunSlash("plugins")
    else
        ns.RunSlash("")
    end
end

--- Fills a tooltip (GameTooltip or a display AddOn's own) with the launcher's lines.
function Launcher.FillTooltip(tooltip)
    tooltip:AddLine("VaultUI")
    tooltip:AddLine(L["Left-click: open or close the window"])
    tooltip:AddLine(L["Right-click: modules and plugins"])
end

--- Creates the LDB data object. Returns it, or nil when LDB is missing or the name is taken.
function Launcher.RegisterBroker()
    local LDB = LibStub and LibStub("LibDataBroker-1.1", true)
    if not LDB then
        return nil
    end
    local object = LDB:NewDataObject("VaultUI", {
        type = "launcher",
        label = "VaultUI",
        icon = Launcher.Icon(),
        OnClick = function(_, button)
            Launcher.Open(button)
        end,
        OnTooltipShow = function(tooltip)
            if tooltip and tooltip.AddLine then
                Launcher.FillTooltip(tooltip)
            end
        end,
    })
    Launcher.broker = object
    return object
end

--- Adds the entry to Blizzard's AddOn compartment. Returns true when it did.
function Launcher.RegisterCompartment()
    local compartment = AddonCompartmentFrame
    if Launcher.compartment or type(compartment) ~= "table" or type(compartment.RegisterAddon) ~= "function" then
        return false
    end
    if compartment.IsForbidden and compartment:IsForbidden() then
        return false
    end
    local entry = {
        text = "VaultUI",
        icon = Launcher.Icon(),
        -- Blizzard calls func(data, menuInputData, menu); menuInputData.buttonName is the button.
        func = function(_, menuInputData)
            Launcher.Open(type(menuInputData) == "table" and menuInputData.buttonName or nil)
        end,
        funcOnEnter = function(owner)
            GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
            Launcher.FillTooltip(GameTooltip)
            GameTooltip:Show()
        end,
        funcOnLeave = function()
            GameTooltip:Hide()
        end,
    }
    local ok = pcall(compartment.RegisterAddon, compartment, entry)
    if ok then
        Launcher.compartment = entry
    end
    return ok
end

Launcher.RegisterBroker()
Launcher.RegisterCompartment()

ns.Launcher = Launcher
