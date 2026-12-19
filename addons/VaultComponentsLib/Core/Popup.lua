-- The shared popup (internal, since contract 0.8; ADR-0054, spec docs/plan/select-and-swatch-picker.md
-- section 3): one frame for the whole library that a Select's list (and later other popups) opens
-- in. Only one owner holds it at a time; opening for another owner closes the first ("replaced").
--
--   ns.Popup.Open(owner, opts)     shows the frame for owner; returns the frame and its box frame
--       opts.onClose(reason)       runs once when it closes, for any reason
--       opts.isOwnPress()          true when a mouse press belongs to the owner (its trigger)
--   ns.Popup.Close(owner, reason)  closes it when owner holds it; true when it did
--   ns.Popup.Owner()               the holder, or nil
--   ns.Popup.Frame(), ns.Popup.BoxFrame()   the frames (built on first use)
--   VCL.IsPopupOpen(), VCL.ClosePopups()    public (contracts/VaultComponentsLib.lua)
--
-- Closing on a press outside: GLOBAL_MOUSE_DOWN (a documented, synchronous event) is registered
-- only while open. Closing on Escape follows the VaultUI window's keyboard rule: the keyboard is on
-- only while open, unrestricted, and after GetPropagateKeyboardInput read true; every key but
-- Escape goes on to the game. In combat or under a restriction the keyboard goes off and stays off
-- while the popup is open (a click outside still closes it). VCL.IsRestricted reads false inside
-- ADDON_RESTRICTION_STATE_CHANGED, so it is never called there.
--
-- Everything here is our own unprotected frames parented to UIParent: nothing waits for combat,
-- nothing is written onto a Blizzard frame, nothing is hooked.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Popup = {}

local frame, boxFrame
local owner, ownerOpts
local guard

local function call(fn, ...)
    if not guard then
        guard = ns.Safe.NewGuard("popup", 5)
    end
    return guard:Call(fn, ...)
end

local function keyboardOff()
    if frame then
        frame:EnableKeyboard(false)
    end
end

-- Turns the keyboard on when the rule allows it (on open), else off.
local function keyboardOn()
    if ns.Combat.IsRestricted() then
        frame:EnableKeyboard(false)
        return
    end
    frame:SetPropagateKeyboardInput(true)
    if frame:GetPropagateKeyboardInput() == true then
        frame:EnableKeyboard(true)
    else
        frame:EnableKeyboard(false)
    end
end

local function onMouseDown()
    if not owner then
        return
    end
    if frame:IsMouseOver() then
        return
    end
    local opts = ownerOpts
    if opts and opts.isOwnPress and opts.isOwnPress() then
        -- The owner's own OnClick handles a press on its trigger.
        return
    end
    Popup.Close(owner, "outside")
end

local function onRestrictionChanged(kind)
    if Enum and Enum.AddOnRestrictionType and kind == Enum.AddOnRestrictionType.Chat then
        return
    end
    keyboardOff()
end

local function restorePropagation()
    if frame and not ns.Combat.IsRestricted() then
        frame:SetPropagateKeyboardInput(true)
    end
end

local function onEscape(self)
    if ns.Combat.IsRestricted() then
        self:EnableKeyboard(false)
        return
    end
    self:SetPropagateKeyboardInput(false)
    if self:GetPropagateKeyboardInput() then
        -- The client refused: the game gets the key and the list stays.
        self:EnableKeyboard(false)
        return
    end
    if owner then
        Popup.Close(owner, "escape")
    end
    C_Timer.After(0, function()
        call(restorePropagation)
    end)
end

local function build()
    if frame then
        return
    end
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    -- Clicks on the list never reach the world behind it.
    frame:EnableMouse(true)
    -- The wheel over a short list (no ScrollArea) never reaches the frames below, such as the
    -- window body's ScrollArea, which would scroll the trigger away from its open list. A list
    -- that scrolls still gets the wheel first through its own ScrollArea.
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function() end)
    frame:EnableKeyboard(false)
    frame:Hide()
    -- Every box part has its own frame: the popup part paints this child.
    boxFrame = CreateFrame("Frame", nil, frame)
    boxFrame:SetAllPoints(frame)
    frame:SetScript("OnEvent", function(_, event, arg1)
        if event == "GLOBAL_MOUSE_DOWN" then
            call(onMouseDown)
        elseif event == "PLAYER_REGEN_DISABLED" then
            keyboardOff()
        elseif event == "ADDON_RESTRICTION_STATE_CHANGED" then
            onRestrictionChanged(arg1)
        end
    end)
    frame:SetScript("OnKeyDown", function(self, key)
        if key ~= "ESCAPE" then
            return
        end
        local ok = call(onEscape, self)
        if not ok and not ns.Combat.IsRestricted() then
            self:SetPropagateKeyboardInput(true)
        end
    end)
end

--- The shared frame (built on first use).
function Popup.Frame()
    build()
    return frame
end

--- The child frame that takes the popup part's box paint.
function Popup.BoxFrame()
    build()
    return boxFrame
end

--- The owner holding the popup, or nil.
function Popup.Owner()
    return owner
end

--- Closes the popup when `who` holds it. Runs the owner's onClose(reason) after hiding. Returns
--- true when it closed.
function Popup.Close(who, reason)
    if owner == nil or owner ~= who then
        return false
    end
    local opts = ownerOpts
    owner, ownerOpts = nil, nil
    frame:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
    if frame:IsEventRegistered("ADDON_RESTRICTION_STATE_CHANGED") then
        frame:UnregisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
    frame:EnableKeyboard(false)
    frame:Hide()
    if opts and opts.onClose then
        call(opts.onClose, reason)
    end
    return true
end

--- Shows the popup for `who`, closing any other holder first ("replaced"). Returns the frame and
--- its box frame; the owner sizes, places and fills them.
function Popup.Open(who, opts)
    build()
    if owner ~= nil and owner ~= who then
        Popup.Close(owner, "replaced")
    end
    owner, ownerOpts = who, opts or {}
    frame:RegisterEvent("GLOBAL_MOUSE_DOWN")
    frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    if ns.Client.hasRestrictions then
        frame:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
    end
    frame:Show()
    keyboardOn()
    return frame, boxFrame
end

--- True while any owner holds the popup. Since contract 0.8.
function VCL.IsPopupOpen()
    return owner ~= nil
end

--- Closes an open popup with reason "closeAll". True when one was open. Since contract 0.8.
function VCL.ClosePopups()
    if owner == nil then
        return false
    end
    return Popup.Close(owner, "closeAll")
end

ns.Popup = Popup
