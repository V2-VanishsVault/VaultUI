-- The glowing bug button (ADR-0014). Plain WoW frames only: it must work when VaultComponentsLib
-- is broken. It shows when there are errors since login or the last Clear all (or always, by
-- setting), glows and pulses while there are unread problems, fades in and buzzes once per burst
-- of new ones, opens the window on a left click, and moves by dragging while unlocked (right-click
-- locks and unlocks it). Its place is saved in LightningBugDB.button.
--
-- While another AddOn blocks the error handler (Capture.mode "blocked", ADR-0022) it shows even
-- with no errors, unless the player set it to "never", with a red "!" and a tooltip that explains.
--
-- The art and the buzz come from the owner's !BugVault prototype (Media/). PNG loads on Forever
-- (research 08). The buzz needs the global PlaySoundFile, which Forever's API docs do not list;
-- without it the button plays the game's warning sound (an in-game check).
local addonName, ns = ...

local Button = {}
ns.Button = Button

local MEDIA = "Interface\\AddOns\\" .. addonName .. "\\Media\\"
local SIZE = 36
local SOUND_GAP = 3 -- seconds: a burst of new problems plays one sound

local frame, glow, pulse, fade, badge, warn
local lastSound = -math.huge

local function store()
    return ns.Store
end

local function savePosition()
    local point, _, relativePoint, x, y = frame:GetPoint(1)
    store().Data().button = { point = point, relativePoint = relativePoint, x = x, y = y }
end

local function restorePosition()
    frame:ClearAllPoints()
    local saved = store().Data().button
    if saved and type(saved.point) == "string" then
        frame:SetPoint(
            saved.point,
            UIParent,
            saved.relativePoint or saved.point,
            tonumber(saved.x) or 0,
            tonumber(saved.y) or 0
        )
    else
        frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -220, -12)
    end
end

local function showTooltip(self)
    local Store, Capture = store(), ns.Capture
    local stats = Store.Stats()
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Lightning Bug")
    GameTooltip:AddLine(string.format("%d errors this session, %d new kinds", stats.errors, stats.newProblems))
    if Store.UnreadCount() > 0 then
        GameTooltip:AddLine(string.format("%d unread", Store.UnreadCount()))
    end
    if Capture.mode == "blocked" then
        local problem, advice = ns.Replace.Explain()
        GameTooltip:AddLine(problem, 1, 0.38, 0.38, true)
        GameTooltip:AddLine(advice, 1, 1, 1, true)
    else
        -- "displaced" and "chained" (ADR-0038): white, wrapped, no warning colour.
        local text = ns.Replace.Slot()
        if text then
            GameTooltip:AddLine(text, 1, 1, 1, true)
        end
    end
    if Capture.maybePaused then
        GameTooltip:AddLine("The game may have paused error reporting until you reload")
    end
    GameTooltip:AddLine(
        Store.Get("locked") and "Left-click: open. Right-click: unlock."
            or "Left-click: open. Drag: move. Right-click: lock."
    )
    GameTooltip:Show()
end

local function create()
    frame = CreateFrame("Button", nil, UIParent)
    frame:SetSize(SIZE, SIZE)
    frame:SetFrameStrata("MEDIUM")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    frame:RegisterForDrag("LeftButton")

    glow = frame:CreateTexture(nil, "BACKGROUND")
    glow:SetTexture(MEDIA .. "ring.png")
    glow:SetPoint("CENTER")
    glow:SetSize(SIZE * 1.9, SIZE * 1.9)
    glow:SetBlendMode("ADD")
    glow:SetVertexColor(1, 0.86, 0.35, 1)
    glow:SetAlpha(0)

    local icon = frame:CreateTexture(nil, "ARTWORK")
    if icon:SetTexture(MEDIA .. "bug.png") == false then
        icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    icon:SetAllPoints()
    icon:SetVertexColor(1, 0.92, 0.6, 1)

    badge = frame:CreateFontString(nil, "OVERLAY")
    badge:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    badge:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 2, -2)

    -- The warning mark for blocked mode.
    warn = frame:CreateFontString(nil, "OVERLAY")
    warn:SetFont(STANDARD_TEXT_FONT, 18, "OUTLINE")
    warn:SetTextColor(1, 0.25, 0.2, 1)
    warn:SetPoint("TOPLEFT", frame, "TOPLEFT", -2, 4)
    warn:SetText("!")
    warn:Hide()

    -- The glow breathes while there are unread problems.
    pulse = glow:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local breathe = pulse:CreateAnimation("Alpha")
    breathe:SetFromAlpha(0.2)
    breathe:SetToAlpha(0.95)
    breathe:SetDuration(0.9)
    breathe:SetSmoothing("IN_OUT")

    fade = frame:CreateAnimationGroup()
    local fadeIn = fade:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0)
    fadeIn:SetToAlpha(1)
    fadeIn:SetDuration(0.3)

    frame:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            Button.SetLocked(not store().Get("locked"))
        elseif ns.Window then
            ns.Window.Toggle()
        end
    end)
    frame:SetScript("OnDragStart", function(self)
        if not store().Get("locked") then
            self:StartMoving()
        end
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        savePosition()
    end)
    frame:SetScript("OnEnter", showTooltip)
    frame:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    restorePosition()
    frame:Hide()
end

local function playSound()
    local now = GetTime()
    if now - lastSound < SOUND_GAP then
        return
    end
    lastSound = now
    local sound = store().Get("sound")
    if sound == "buzz" and type(PlaySoundFile) == "function" then
        if pcall(PlaySoundFile, MEDIA .. "buzz.ogg", "Master") then
            return
        end
    end
    if sound ~= "none" and SOUNDKIT then
        pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master")
    end
end

--- Shows, hides and lights the button. `fresh` is the number of new problems just caught.
function Button.Update(fresh)
    if not frame then
        create()
    end
    local Store = store()
    local mode = Store.Get("button")
    local blocked = ns.Capture.mode == "blocked"
    local shown = mode == "always" or (mode == "errors" and (Store.ErrorsSinceClear() > 0 or blocked))
    local wasShown = frame:IsShown()
    frame:SetShown(shown)
    warn:SetShown(blocked)
    local unread = Store.UnreadCount()
    badge:SetText(unread > 0 and tostring(unread) or "")
    if unread > 0 and shown then
        if not pulse:IsPlaying() then
            pulse:Play()
        end
    elseif pulse:IsPlaying() then
        pulse:Stop()
    end
    if shown and (fresh or 0) > 0 then
        if not wasShown then
            fade:Play()
        end
        playSound()
    end
end

function Button.SetLocked(locked)
    store().Set("locked", locked and true or false)
    DEFAULT_CHAT_FRAME:AddMessage(
        "|cffffd35aLightning Bug|r " .. (locked and "button locked." or "button unlocked: drag it to move it.")
    )
end

--- Puts the button back in its first place.
function Button.ResetPosition()
    store().Data().button = nil
    if frame then
        restorePosition()
    end
end

function Button.Frame()
    return frame
end

--- Whether the blocked-mode warning mark shows, for the specs.
function Button.IsWarningShown()
    return warn ~= nil and warn:IsShown()
end

--- The unread count the badge shows ("" for none), for the specs.
function Button.BadgeText()
    return badge and badge:GetText() or ""
end
