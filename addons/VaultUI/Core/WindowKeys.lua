-- ns.WindowKeys: Escape closes the VaultUI window (internal; ADR-0040, window spec section 3.7).
--
-- No named frame, no Blizzard table (never UISpecialFrames or the game menu's Escape handlers) and
-- no WoW hook: the window takes keyboard input on our own frame and lets every key but Escape go on
-- to the game's key bindings ("propagate"). For Escape it turns propagation off for that one
-- press, closes the window, and turns propagation back on a frame later. While a VaultComponentsLib
-- popup (an open Select list) is open, Escape closes the popup instead and the window stays
-- (VCL.IsPopupOpen, VCL.ClosePopups; ADR-0054, select-and-swatch-picker.md section 8).
--
-- The invariant: the window's keyboard is on only while the window is shown, VCL.IsRestricted()
-- is false, and GetPropagateKeyboardInput() has just read true. The client ignores
-- SetPropagateKeyboardInput during combat and AddOn restrictions, so the flag is always read back.
-- VCL.IsRestricted() reads false while ADDON_RESTRICTION_STATE_CHANGED is dispatched, so nothing
-- here updates inside that event: it only turns the keyboard off, or waits a frame.
--
-- Keys.ENABLED is the one switch. Set it to false if in-game probe P1 fails; the window then closes
-- only with its close icon and /vui.
local _, ns = ...
local VCL = ns.VCL

local Keys = {}

Keys.ENABLED = true

-- Blizzard windows whose Escape handlers run before the AddOn slot (Blizzard_GameMenuEsc at the
-- pin). Read through _G only, never written.
Keys.FRAMES = {
    "GameMenuFrame",
    "SettingsPanel",
    "EditModeManagerFrame",
    "HelpFrame",
    "OpacityFrame",
    "SpellFlyout",
    "DropDownList1",
    "DropDownList2",
    "ReportFrame",
    "TimeManagerFrame",
    "HouseEditorFrame",
    "HousingBlueprintExportFrame",
    "HousingBlueprintImportFrame",
    "HousingBlueprintRenameFrame",
}

local frame
local owner

local function isSecret(value)
    return VCL.Secrets.IsSecret(value)
end

local function keyboardOff()
    if frame then
        frame:EnableKeyboard(false)
    end
end

--- Turns the keyboard on when the invariant allows it, else off. When restricted, it tries again
--- once the restrictions end.
function Keys.Update()
    if not frame then
        return
    end
    if not Keys.ENABLED or not frame:IsShown() then
        frame:EnableKeyboard(false)
        return
    end
    if VCL.IsRestricted() then
        frame:EnableKeyboard(false)
        VCL.AfterRestrictions(Keys.Update, "vaultui.window.keys")
        return
    end
    frame:SetPropagateKeyboardInput(true)
    if frame:GetPropagateKeyboardInput() == true then
        frame:EnableKeyboard(true)
    else
        -- The client refused; a later event tries again.
        frame:EnableKeyboard(false)
    end
end

local function guarded(fn, ...)
    if owner then
        return owner.guard:Call(fn, ...)
    end
    return pcall(fn, ...)
end

local function updateNextFrame()
    C_Timer.After(0, function()
        guarded(Keys.Update)
    end)
end

-- ---------------------------------------------------------------------------------------------
-- Does the game want this Escape? Each check runs in pcall; one that errors counts as true.
-- ---------------------------------------------------------------------------------------------

local function castingOrChannelling()
    if type(UnitCastingInfo) == "function" then
        local name = UnitCastingInfo("player")
        if isSecret(name) or name ~= nil then
            return true
        end
    end
    if type(UnitChannelInfo) == "function" then
        local name = UnitChannelInfo("player")
        if isSecret(name) or name ~= nil then
            return true
        end
    end
    return false
end

local function targeting()
    if type(SpellIsTargeting) ~= "function" then
        return false
    end
    local on = SpellIsTargeting()
    return isSecret(on) or on == true
end

local function menuOpen()
    if type(Menu) ~= "table" or type(Menu.GetManager) ~= "function" then
        return false
    end
    local manager = Menu.GetManager()
    if manager == nil then
        return false
    end
    return manager:IsAnyMenuOpen() == true
end

local function popupShown()
    if type(StaticPopup_ForEachShownDialog) ~= "function" then
        return false
    end
    -- Blizzard's Dialog Escape handler closes only dialogs with hideOnEscape set; any other
    -- dialog (the death popup, say) lets Escape go on to the game menu.
    local any = false
    StaticPopup_ForEachShownDialog(function(dialog)
        local hide = dialog.hideOnEscape
        if isSecret(hide) or hide then
            any = true
        end
    end)
    return any
end

local function frameShown(name)
    local blizzard = _G[name]
    if type(blizzard) ~= "table" then
        return false
    end
    local forbidden = blizzard:IsForbidden()
    if isSecret(forbidden) or forbidden == true then
        return true
    end
    local shown = blizzard:IsShown()
    return isSecret(shown) or shown == true
end

local function chatOverflowShown()
    local dock = _G.GENERAL_CHAT_DOCK
    if type(dock) ~= "table" or type(dock.overflowButton) ~= "table" then
        return false
    end
    local list = dock.overflowButton.list
    if type(list) ~= "table" then
        return false
    end
    return list:IsShown() == true
end

local function check(fn, ...)
    local ok, result = pcall(fn, ...)
    return not ok or result == true
end

--- True when the game should get this Escape: a cast or channel, a spell waiting for a target, an
--- open menu, a popup, a Blizzard window from Keys.FRAMES, or the chat dock's overflow list.
function Keys.GameWantsEscape()
    if check(castingOrChannelling) or check(targeting) or check(menuOpen) or check(popupShown) then
        return true
    end
    for _, name in ipairs(Keys.FRAMES) do
        if check(frameShown, name) then
            return true
        end
    end
    return check(chatOverflowShown)
end

-- ---------------------------------------------------------------------------------------------
-- The key handler and the events
-- ---------------------------------------------------------------------------------------------

local function restOn()
    if frame and not frame:IsShown() and not VCL.IsRestricted() then
        frame:SetPropagateKeyboardInput(true)
    end
end

local function restOnShown()
    if frame and frame:IsShown() and not VCL.IsRestricted() then
        frame:SetPropagateKeyboardInput(true)
    end
end

-- An open VaultComponentsLib popup (a Select's list) takes Escape before the window: close it,
-- consume the key and keep the window (select-and-swatch-picker.md section 8). True when handled.
local function closePopup(self)
    if type(VCL.IsPopupOpen) ~= "function" or VCL.IsPopupOpen() ~= true then
        return false
    end
    self:SetPropagateKeyboardInput(false)
    if self:GetPropagateKeyboardInput() then
        -- The client refused: the game gets the key.
        self:EnableKeyboard(false)
        return true
    end
    VCL.ClosePopups()
    C_Timer.After(0, function()
        guarded(restOnShown)
    end)
    return true
end

local function onEscape(self)
    if VCL.IsRestricted() then
        self:EnableKeyboard(false)
        return
    end
    if closePopup(self) then
        return
    end
    if Keys.GameWantsEscape() then
        return
    end
    self:SetPropagateKeyboardInput(false)
    if self:GetPropagateKeyboardInput() then
        -- The client refused: the game gets the key and the window stays.
        self:EnableKeyboard(false)
        return
    end
    ns.Window.Close()
    if self:IsShown() then
        -- Closing raised an error: let keys reach the game again at once.
        self:SetPropagateKeyboardInput(true)
        return
    end
    C_Timer.After(0, function()
        guarded(restOn)
    end)
end

local function onKeyDown(self, key)
    if key ~= "ESCAPE" then
        return
    end
    local ok = guarded(onEscape, self)
    if not ok and not VCL.IsRestricted() then
        self:SetPropagateKeyboardInput(true)
    end
end

local function onRestrictionChanged(_, kind, state)
    if not Enum or not Enum.AddOnRestrictionType or not Enum.AddOnRestrictionState then
        keyboardOff()
        return
    end
    if kind == Enum.AddOnRestrictionType.Chat then
        return
    end
    if state ~= Enum.AddOnRestrictionState.Inactive then
        keyboardOff()
    else
        -- Never update inside this event: the restriction check reads false while it is dispatched.
        updateNextFrame()
    end
end

--- Gives the window Escape. Called once, when the window is built, with the window's event owner.
function Keys.Attach(window, eventOwner)
    if frame then
        return
    end
    frame = window
    owner = eventOwner
    window:SetScript("OnKeyDown", onKeyDown)
    window:HookScript("OnShow", function()
        guarded(Keys.Update)
    end)
    window:HookScript("OnHide", function(self)
        self:EnableKeyboard(false)
    end)
    ns.Events.Register(owner, "PLAYER_REGEN_DISABLED", keyboardOff)
    ns.Events.Register(owner, "PLAYER_REGEN_ENABLED", updateNextFrame)
    if VCL.Client.hasRestrictions then
        ns.Events.Register(owner, "ADDON_RESTRICTION_STATE_CHANGED", onRestrictionChanged)
    end
    Keys.Update()
end

--- The frame Escape is attached to (for specs), or nil.
function Keys.Frame()
    return frame
end

ns.WindowKeys = Keys
