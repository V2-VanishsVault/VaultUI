-- The HUD probes HD1 to HD14 (research 25, "Probes"; frames-and-windows.md section 12). Dev-only.
--
-- Rules every probe here keeps:
-- - Every WoW global outside .luacheckrc's read list is read through `lookup` (a _G walk), so a
--   function missing on Forever becomes a "missing" finding, not an error. Widget methods are read
--   through `method` (pcall), because a missing method must be a finding too.
-- - Secret values are only passed to setters. Before any logic a value goes through `isSecret`.
-- - Combat probes arm on Run: they say what to do, then work on events (ctx:On) and stop on
--   cleanup. Nothing protected is touched in combat except the one call a probe tests (HD11), and
--   the steps say so. TargetUnit and other protected unit functions are never called.
-- - Parking (HD7, HD12) reparents a Blizzard frame to a hidden frame of ours out of combat only,
--   and puts it back on cleanup (/vlab reset, the next Run). In combat the restore waits for
--   PLAYER_REGEN_ENABLED. /reload also restores it. Points are never set on a Blizzard frame.
-- - The secure button for HD8 and HD11 is ours, made once out of combat and never pooled: the
--   core's pool clears scripts on release, which would break a secure template's OnClick.
local _, ns = ...

local Lab = ns.Lab
if not Lab then
    return
end

local BAR_A = "Interface\\TargetingFrame\\UI-StatusBar"
local BAR_B = "Interface\\RAIDFRAME\\Raid-Bar-Hp-Fill"
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local MASK_ROUND = "Interface\\AddOns\\VaultLab\\Media\\Masks\\corner-round-32"
local ARM_SECONDS = 180
local LOCK_POLL_SECONDS, LOCK_POLL_TRIES = 0.1, 50 -- HD11 waits up to 5 s for lockdown

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

--- A loggable word for a value: "secret" for a secret, else tostring.
local function show(value)
    if isSecret(value) then
        return "secret"
    end
    return tostring(value)
end

local function inCombat()
    return InCombatLockdown() == true
end

--- A global or dotted path ("C_UnitAuras.GetAuraDataByIndex") read from _G, or nil. Silent.
local function lookup(path)
    local value = _G
    for part in string.gmatch(path, "[^%.]+") do
        if type(value) ~= "table" then
            return nil
        end
        value = value[part]
    end
    return value
end

local function index(object, name)
    return object[name]
end

--- The method `name` of a widget or object, or nil when it has none.
local function method(object, name)
    if object == nil or isSecret(object) then
        return nil
    end
    local ok, fn = pcall(index, object, name)
    if ok and type(fn) == "function" then
        return fn
    end
    return nil
end

--- object:name(...) through ctx:Try. A missing method logs "missing: label" and returns false.
local function call(ctx, label, object, name, ...)
    local fn = method(object, name)
    if not fn then
        ctx:Log("missing: %s", label)
        return false, "missing"
    end
    return ctx:Try(label, fn, object, ...)
end

--- object:name(...) under pcall, with nothing logged. For cleanups.
local function quiet(object, name, ...)
    local fn = method(object, name)
    if fn then
        return pcall(fn, object, ...)
    end
    return false
end

--- An Enum value, or `fallback` when the client has no such Enum.
local function enum(group, name, fallback)
    local value = lookup("Enum." .. group .. "." .. name)
    if value == nil then
        return fallback
    end
    return value
end

--- A plain line of text on the stage.
local function note(ctx, text, x, y, size)
    local fs = ctx:Text(ctx.stage, size or 12)
    fs:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", x, y)
    fs:SetWidth(Lab.STAGE_WIDTH - x - 10)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

--- Keeps the probe "waiting" while it is armed. onTimeout runs when the time is up. Returns the
--- timer's handle: :Cancel() it once the probe has its answer.
local function arm(ctx, onTimeout)
    return ctx:After(ARM_SECONDS, function()
        if onTimeout then
            onTimeout()
        end
    end)
end

--- How many ADDON_ACTION_BLOCKED or FORBIDDEN events the core has logged against this run.
local function blockedCount(ctx)
    return ctx:Blocked()
end

-- Work that must wait for the end of combat (restoring a parked frame, hiding our secure button).
local afterCombat, queueFrame = {}, nil

local function whenOutOfCombat(fn)
    if not inCombat() then
        fn()
        return
    end
    afterCombat[#afterCombat + 1] = fn
    if not queueFrame then
        queueFrame = CreateFrame("Frame")
        queueFrame:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            local list = afterCombat
            afterCombat = {}
            for _, queued in ipairs(list) do
                local ok, err = pcall(queued)
                if not ok then
                    Lab.Say(
                        "A restore after combat failed: " .. (isSecret(err) and "a secret message" or tostring(err))
                    )
                end
            end
        end)
    end
    queueFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

-- ---------------------------------------------------------------------------------------------
-- Status bars
-- ---------------------------------------------------------------------------------------------

local function zeroDuration()
    local create = lookup("C_DurationUtil.CreateDuration")
    if not create then
        return nil
    end
    local ok, duration = pcall(create)
    return ok and duration or nil
end

--- A plain (not secret) duration that starts now and lasts `seconds`, or nil and why.
local function plainDuration(seconds)
    local duration = zeroDuration()
    if not duration then
        return nil, "C_DurationUtil.CreateDuration is missing"
    end
    if not quiet(duration, "SetTimeFromStart", GetTime(), seconds) then
        return nil, "LuaDurationObject:SetTimeFromStart failed"
    end
    return duration
end

local function removeMasks(texture)
    local ok, count = quiet(texture, "GetNumMaskTextures")
    if not ok or isSecret(count) or type(count) ~= "number" then
        return
    end
    local masks = {}
    for i = 1, count do
        local got, mask = quiet(texture, "GetMaskTexture", i)
        if got and mask then
            masks[#masks + 1] = mask
        end
    end
    for _, mask in ipairs(masks) do
        quiet(texture, "RemoveMaskTexture", mask)
    end
end

--- Puts a pooled StatusBar back to plain: no timer, no masks or offsets on its fill, white.
local function resetBar(bar)
    local zero = zeroDuration()
    if zero then
        quiet(bar, "SetTimerDuration", zero)
    end
    quiet(bar, "SetMinMaxValues", 0, 1)
    quiet(bar, "SetValue", 0)
    quiet(bar, "SetStatusBarColor", 1, 1, 1, 1)
    local ok, fill = quiet(bar, "GetStatusBarTexture")
    if ok and fill then
        removeMasks(fill)
        for i = 1, 4 do
            quiet(fill, "SetVertexOffset", i, 0, 0)
        end
        quiet(fill, "SetVertexColor", 1, 1, 1, 1)
    end
end

--- A StatusBar on the stage at (x, y) with a dark back, value 0 of 1. Reset on cleanup.
local function newBar(ctx, x, y, width, height, file)
    local bar = ctx:Frame(nil, nil, "StatusBar")
    bar:SetSize(width, height)
    bar:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", x, y)
    call(ctx, "StatusBar:SetStatusBarTexture", bar, "SetStatusBarTexture", file or BAR_A)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    local back = ctx:Texture(bar, "BACKGROUND")
    back:SetAllPoints(bar)
    back:SetColorTexture(0, 0, 0, 0.5)
    ctx:Cleanup(function()
        resetBar(bar)
    end)
    return bar
end

local function fillOf(ctx, bar)
    local ok, fill = call(ctx, "StatusBar:GetStatusBarTexture", bar, "GetStatusBarTexture")
    if ok and fill then
        return fill
    end
    return nil
end

--- The number of masks on a texture, or nil when it cannot be read (logged).
local function maskCount(ctx, texture)
    local ok, count = call(ctx, "Texture:GetNumMaskTextures", texture, "GetNumMaskTextures")
    if not ok then
        return nil
    end
    if isSecret(count) then
        ctx:Log("GetNumMaskTextures is secret here.")
        return nil
    end
    return count
end

-- ---------------------------------------------------------------------------------------------
-- Duration text bindings
-- ---------------------------------------------------------------------------------------------

local formatter -- one seconds formatter for every binding, made on first use

local function secondsFormatter(ctx)
    if formatter then
        return formatter
    end
    local create = lookup("C_StringUtil.CreateSecondsFormatter")
    if not create then
        ctx:Log("missing: C_StringUtil.CreateSecondsFormatter")
        return nil
    end
    local ok, made = ctx:Try("C_StringUtil.CreateSecondsFormatter", create)
    if not ok or not made then
        return nil
    end
    call(
        ctx,
        "SecondsFormatter:SetDefaultAbbreviation",
        made,
        "SetDefaultAbbreviation",
        enum("SecondsFormatterAbbreviation", "OneLetter", 2)
    )
    formatter = made
    return formatter
end

--- A duration text binding onto `fontString`, disabled and cleared on cleanup. Returns the binding,
--- or nil and the reason.
local function newBinding(ctx, fontString)
    local create = lookup("C_DurationUtil.CreateDurationTextBinding")
    if not create then
        return nil, "C_DurationUtil.CreateDurationTextBinding is missing."
    end
    local ok, binding = ctx:Try("C_DurationUtil.CreateDurationTextBinding", create)
    if not ok or not binding then
        return nil, "CreateDurationTextBinding gave no binding."
    end
    ctx:Cleanup(function()
        quiet(binding, "Disable")
        quiet(binding, "SetToDefaults")
    end)
    call(ctx, "DurationTextBinding:SetToDefaults", binding, "SetToDefaults")
    local seconds = secondsFormatter(ctx)
    if not seconds then
        return nil, "No seconds formatter, so the binding cannot format text."
    end
    if not call(ctx, "DurationTextBinding:SetFormatter", binding, "SetFormatter", seconds) then
        return nil, "DurationTextBinding:SetFormatter failed."
    end
    if not call(ctx, "DurationTextBinding:SetFontString", binding, "SetFontString", fontString) then
        return nil, "DurationTextBinding:SetFontString failed."
    end
    return binding
end

--- Gives a binding a duration and turns it on. Returns whether both calls worked.
local function bindDuration(ctx, label, binding, duration)
    if not call(ctx, label .. ": SetDuration", binding, "SetDuration", duration) then
        return false
    end
    return (call(ctx, label .. ": Enable", binding, "Enable"))
end

-- ---------------------------------------------------------------------------------------------
-- Parking Blizzard frames (HD7, HD12)
-- ---------------------------------------------------------------------------------------------

local parkHolder
local parked = {} -- key -> { frame, parent, points }
local selfParenting = false -- true while our own SetParent call runs, so HD7's hook ignores it

local function hiddenHolder()
    if not parkHolder then
        parkHolder = CreateFrame("Frame", nil, UIParent)
        parkHolder:Hide()
    end
    return parkHolder
end

local function parentOf(frame)
    local ok, parent = quiet(frame, "GetParent")
    if not ok or isSecret(parent) then
        return nil, false
    end
    return parent, true
end

--- A frame's anchors as a list, or nil when any part is secret or unreadable.
local function pointsOf(frame)
    local ok, count = quiet(frame, "GetNumPoints")
    if not ok or isSecret(count) or type(count) ~= "number" then
        return nil
    end
    local points = {}
    for i = 1, count do
        local got, point, relativeTo, relativePoint, x, y = quiet(frame, "GetPoint", i)
        if not got then
            return nil
        end
        -- Each return on its own: a nil relativeTo must not hide a secret offset.
        if isSecret(point) or isSecret(relativeTo) or isSecret(relativePoint) or isSecret(x) or isSecret(y) then
            return nil
        end
        points[i] = { point, relativeTo, relativePoint, x, y }
    end
    return points
end

local function samePoints(a, b)
    if not a or not b or #a ~= #b then
        return false
    end
    for i = 1, #a do
        for j = 1, 5 do
            if a[i][j] ~= b[i][j] then
                return false
            end
        end
    end
    return true
end

local function isForbidden(frame)
    local ok, forbidden = quiet(frame, "IsForbidden")
    if not ok then
        return false
    end
    if isSecret(forbidden) then
        return true -- cannot tell: the safe side
    end
    return forbidden == true
end

--- Whether the frame's parent is our hidden holder: true, false, or nil when it cannot be read.
local function isParked(frame)
    local parent, known = parentOf(frame)
    if not known then
        return nil
    end
    return parent ~= nil and parent == parkHolder
end

local function unpark(key)
    local record = parked[key]
    if not record then
        return
    end
    whenOutOfCombat(function()
        if parked[key] ~= record then
            return
        end
        parked[key] = nil
        -- Put the old parent back only if the frame is still ours. If Blizzard re-parented it while
        -- it was parked, its newer choice stands.
        local state = isParked(record.frame)
        if state == nil then
            Lab.Say(key .. "'s parent cannot be read, so it was not put back. Type /reload to restore it.")
            return
        elseif state == false then
            Lab.Say(key .. " was re-parented by Blizzard while it was parked, so VaultLab left it alone.")
            return
        end
        selfParenting = true
        local ok = pcall(record.frame.SetParent, record.frame, record.parent)
        selfParenting = false
        if not ok then
            Lab.Say(key .. " could not be put back. Type /reload to restore it.")
        elseif record.points and not samePoints(record.points, pointsOf(record.frame)) then
            Lab.Say(key .. "'s anchors changed while it was parked. Type /reload to restore it exactly.")
        end
    end)
end

--- Reparents a Blizzard frame to our hidden holder, out of combat only. Undone on cleanup.
local function park(ctx, key, frame)
    if inCombat() then
        ctx:Log("%s is not parked: you are in combat.", key)
        return false
    end
    if parked[key] then
        ctx:Log("%s is already parked.", key)
        return true
    end
    local parent, known = parentOf(frame)
    if not known then
        ctx:Log("The parent of %s cannot be read, so it is not parked.", key)
        return false
    end
    local points = pointsOf(frame)
    selfParenting = true
    local ok = ctx:Try("SetParent on " .. key, frame.SetParent, frame, hiddenHolder())
    selfParenting = false
    if not ok then
        return false
    end
    parked[key] = { frame = frame, parent = parent, points = points }
    ctx:Cleanup(function()
        unpark(key)
    end)
    return true
end

-- ---------------------------------------------------------------------------------------------
-- Our secure unit button (HD8, HD11): made once, out of combat, never pooled
-- ---------------------------------------------------------------------------------------------

local kit = {} -- button, child, childTexture, onClick

local function secureButton(ctx)
    if kit.button then
        return kit.button
    end
    if inCombat() then
        ctx:Log("The secure button cannot be made in combat.")
        return nil
    end
    local ok, button = ctx:Try(
        "CreateFrame SecureUnitButtonTemplate",
        CreateFrame,
        "Button",
        nil,
        UIParent,
        "SecureUnitButtonTemplate"
    )
    if not ok or not button then
        return nil
    end
    button:SetFrameStrata("DIALOG")
    button:SetSize(160, 40)
    button:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24, -220)
    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(button)
    back:SetColorTexture(0.1, 0.3, 0.6, 0.9)
    local text = button:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 12, "")
    text:SetPoint("CENTER")
    text:SetText("VaultLab unit button")
    call(ctx, "Button:RegisterForClicks", button, "RegisterForClicks", "AnyUp")
    button:HookScript("OnClick", function(_, mouseButton)
        if kit.onClick then
            kit.onClick(mouseButton)
        end
    end)
    button:Hide()
    kit.button = button
    return button
end

--- Hides our secure button and its child, now or after combat.
local function hideKit()
    whenOutOfCombat(function()
        if kit.child then
            kit.child:Hide()
        end
        if kit.button then
            kit.button:Hide()
        end
    end)
end

-- ---------------------------------------------------------------------------------------------
-- HD1 to HD5: bars
-- ---------------------------------------------------------------------------------------------

Lab.Register({
    id = "HD1",
    group = "HUD",
    title = "Cast bar fill from a timer",
    question = "Does StatusBar:SetTimerDuration take UnitCastingDuration('target') of a hostile caster in combat, "
        .. "from AddOn code?",
    gates = "Cast bar fill",
    steps = {
        "Target an enemy that casts spells, then press Run.",
        "Start a fight with it. Watch the bar on the stage while it casts.",
        "Each cast and channel is tried. The log says whether the call worked.",
        "Press Pass if the bar filled smoothly during a cast, else Fail.",
    },
    expected = "The fill runs, with no error.",
    needs = { target = "hostile" },
    run = function(ctx)
        local castDuration = lookup("UnitCastingDuration")
        local channelDuration = lookup("UnitChannelDuration")
        if not castDuration then
            ctx:Api("UnitCastingDuration")
            ctx:Result("missing", "UnitCastingDuration is missing.")
            return
        end
        local bar = newBar(ctx, 20, -60, 400, 22)
        if not method(bar, "SetTimerDuration") then
            ctx:Result("missing", "StatusBar:SetTimerDuration is missing.")
            return
        end
        if not channelDuration then
            ctx:Api("UnitChannelDuration")
        end
        note(ctx, "Cast bar: it fills while your target casts.", 20, -30)
        local interpolation = enum("StatusBarInterpolation", "Immediate", 0)
        local direction = enum("StatusBarTimerDirection", "ElapsedTime", 0)
        local seen = 0
        local function onCast(kind, getter, getterName)
            return function(event, unit, _, _, castBarID)
                if not isSecret(unit) and unit ~= "target" then
                    return
                end
                seen = seen + 1
                ctx:Log(
                    "%s on %s, castBarID %s, in combat: %s",
                    event,
                    show(unit),
                    show(castBarID),
                    tostring(inCombat())
                )
                local ok, duration = ctx:Try(getterName, getter, "target")
                if not ok then
                    ctx:Check(getterName .. " answered", false)
                    return
                end
                if isSecret(duration) then
                    ctx:Log("The %s duration object itself is secret.", kind)
                elseif duration == nil then
                    ctx:Log("%s gave nothing for this %s.", getterName, kind)
                    return
                else
                    local got, hasSecrets = call(ctx, "LuaDurationObject:HasSecretValues", duration, "HasSecretValues")
                    if got then
                        ctx:Log("The %s duration has secret values: %s", kind, show(hasSecrets))
                    end
                end
                local set =
                    call(ctx, "StatusBar:SetTimerDuration", bar, "SetTimerDuration", duration, interpolation, direction)
                ctx:Check(
                    string.format(
                        "SetTimerDuration with the %s duration, %s",
                        kind,
                        inCombat() and "in combat" or "out of combat"
                    ),
                    set
                )
                if seen == 1 then
                    ctx:Ask("Did the bar fill smoothly while the enemy cast?")
                end
            end
        end
        ctx:On("UNIT_SPELLCAST_START", onCast("cast", castDuration, "UnitCastingDuration"), "target")
        if channelDuration then
            ctx:On("UNIT_SPELLCAST_CHANNEL_START", onCast("channel", channelDuration, "UnitChannelDuration"), "target")
        end
        ctx:Log("Armed for %d seconds: fight your target and let it cast.", ARM_SECONDS)
        arm(ctx, function()
            if seen == 0 then
                ctx:Result("info", "No cast was seen. Press Run and try again.")
            end
        end)
    end,
})

Lab.Register({
    id = "HD2",
    group = "HUD",
    title = "Duration text binding with a secret duration",
    question = "Does C_DurationUtil.CreateDurationTextBinding work from AddOn code, first with a plain duration "
        .. "and then with the secret cast duration of a hostile target?",
    gates = "Timer text",
    steps = {
        "Press Run. The top number counts down from 10 by itself.",
        "Then target an enemy caster and fight it. The lower number shows the time left on its casts.",
        "The log says whether each call worked. No OnUpdate script is used.",
        "Press Pass if both numbers counted down, else Fail.",
    },
    expected = "The text updates with no Lua OnUpdate.",
    run = function(ctx)
        note(ctx, "Plain duration (10 s):", 20, -30)
        local plainText = ctx:Text(ctx.stage, 22)
        plainText:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", 220, -26)
        local binding, why = newBinding(ctx, plainText)
        if not binding then
            ctx:Result("missing", why)
            return
        end
        local duration, reason = plainDuration(10)
        if not duration then
            ctx:Result("missing", reason)
            return
        end
        ctx:Check("Bind a plain 10 s duration", bindDuration(ctx, "plain", binding, duration))
        local ok, can = call(ctx, "DurationTextBinding:CanFormatText", binding, "CanFormatText")
        if ok and not isSecret(can) then
            ctx:Check("CanFormatText", can == true)
        end
        ctx:Ask("Did the top number count down from 10 by itself, and the lower one during enemy casts?")

        note(ctx, "Target's cast (secret):", 20, -80)
        local castText = ctx:Text(ctx.stage, 22)
        castText:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", 220, -76)
        local castBinding = newBinding(ctx, castText)
        local castDuration = lookup("UnitCastingDuration")
        if not castBinding or not castDuration then
            ctx:Log(
                "The secret part cannot run: %s",
                castDuration and "no second binding" or "UnitCastingDuration is missing"
            )
            return
        end
        local seen = 0
        ctx:On("UNIT_SPELLCAST_START", function(event)
            seen = seen + 1
            local got, secretDuration = ctx:Try("UnitCastingDuration", castDuration, "target")
            if not got then
                return
            end
            if not isSecret(secretDuration) and secretDuration == nil then
                ctx:Log("%s: UnitCastingDuration gave nothing.", event)
                return
            end
            ctx:Check(
                string.format("Bind the target's cast duration, %s", inCombat() and "in combat" or "out of combat"),
                bindDuration(ctx, "secret", castBinding, secretDuration)
            )
        end, "target")
        ctx:Log("Armed for %d seconds: fight an enemy caster.", ARM_SECONDS)
        arm(ctx, function()
            if seen == 0 then
                ctx:Log("No enemy cast was seen; only the plain part ran.")
            end
        end)
    end,
})

Lab.Register({
    id = "HD3",
    group = "HUD",
    title = "Masks on a bar fill",
    question = "Does a mask on GetStatusBarTexture() survive SetValue, an interpolated value, a timer and "
        .. "SetStatusBarTexture?",
    gates = "Shaped bars",
    steps = {
        "Press Run and watch the bar for about 7 seconds.",
        "Its left end has a round top-left corner from a mask.",
        "The bar jumps, eases, runs a 3 second timer, then changes texture.",
        "The log counts the masks after each step.",
        "Press Pass if the corner stayed round the whole time, else Fail.",
    },
    expected = "The masks stay.",
    run = function(ctx)
        note(ctx, "Masked fill: the top-left corner should stay round.", 20, -30)
        local bar = newBar(ctx, 20, -60, 400, 40)
        local fill = fillOf(ctx, bar)
        if not fill then
            ctx:Result("missing", "StatusBar:GetStatusBarTexture is missing.")
            return
        end
        local mask = ctx:Mask(bar)
        mask:SetTexture(MASK_ROUND, "CLAMP", "CLAMP")
        mask:SetPoint("TOPLEFT", bar, "TOPLEFT")
        mask:SetSize(40, 40)
        if not call(ctx, "Texture:AddMaskTexture", fill, "AddMaskTexture", mask) then
            ctx:Result("missing", "Texture:AddMaskTexture failed on the fill.")
            return
        end
        ctx:Cleanup(function()
            quiet(fill, "RemoveMaskTexture", mask)
        end)
        local function expectOne(step, texture)
            local count = maskCount(ctx, texture or fill)
            if count ~= nil then
                ctx:Check("One mask after " .. step, count == 1, "count " .. tostring(count))
            end
        end
        expectOne("AddMaskTexture")
        bar:SetValue(0.3)
        expectOne("SetValue(0.3)")
        bar:SetValue(0.9, enum("StatusBarInterpolation", "ExponentialEaseOut", 1))
        ctx:After(1, function()
            expectOne("an eased SetValue(0.9)")
            local duration, reason = plainDuration(3)
            if not duration then
                ctx:Log("No timer step: %s", reason)
                return
            end
            call(ctx, "StatusBar:SetTimerDuration", bar, "SetTimerDuration", duration)
        end)
        ctx:After(2.5, function()
            expectOne("1.5 s into a timer")
        end)
        ctx:After(4.5, function()
            if not call(ctx, "StatusBar:SetStatusBarTexture", bar, "SetStatusBarTexture", BAR_B) then
                return
            end
            local now = fillOf(ctx, bar)
            if not now then
                return
            end
            ctx:Check("The fill is the same texture after SetStatusBarTexture", now == fill)
            expectOne("SetStatusBarTexture", now)
            if now ~= fill then
                ctx:Cleanup(function()
                    removeMasks(now)
                end)
            end
            ctx:Ask("Did the top-left corner stay round through every step?")
        end)
    end,
})

Lab.Register({
    id = "HD4",
    group = "HUD",
    title = "Vertex offsets on a bar fill",
    question = "Do SetVertexOffset slants on a StatusBar fill stay through value changes, an interpolated value "
        .. "and a timer?",
    gates = "Slanted fills",
    steps = {
        "Press Run and watch the bar for about 6 seconds.",
        "Its fill is slanted: the top-left corner moves 12 right and the bottom-right 12 left.",
        "The value jumps, eases, then runs a 3 second timer.",
        "The log reads the offsets back after each step.",
        "Press Pass if the fill stayed slanted the whole time, else Fail.",
    },
    expected = "The offsets stay or reset (decides slanted fills).",
    run = function(ctx)
        note(ctx, "Slanted fill: it should stay a parallelogram.", 20, -30)
        local bar = newBar(ctx, 20, -60, 400, 30)
        local fill = fillOf(ctx, bar)
        if not fill then
            ctx:Result("missing", "StatusBar:GetStatusBarTexture is missing.")
            return
        end
        if not method(fill, "SetVertexOffset") then
            ctx:Result("missing", "Texture:SetVertexOffset is missing.")
            return
        end
        local function slant()
            call(ctx, "SetVertexOffset 1", fill, "SetVertexOffset", 1, 12, 0)
            call(ctx, "SetVertexOffset 4", fill, "SetVertexOffset", 4, -12, 0)
        end
        local function expectSlant(step)
            local ok, x = call(ctx, "Texture:GetVertexOffset", fill, "GetVertexOffset", 1)
            if not ok then
                return
            end
            if isSecret(x) then
                ctx:Log("The offset is secret after %s.", step)
                return
            end
            ctx:Check("The slant stays after " .. step, x == 12, "vertex 1 x is " .. tostring(x))
        end
        bar:SetValue(0.5)
        slant()
        expectSlant("setting it")
        bar:SetValue(0.2)
        expectSlant("SetValue(0.2)")
        bar:SetValue(1)
        expectSlant("SetValue(1)")
        bar:SetValue(0.4, enum("StatusBarInterpolation", "ExponentialEaseOut", 1))
        ctx:After(1, function()
            expectSlant("an eased SetValue(0.4)")
            local duration, reason = plainDuration(3)
            if not duration then
                ctx:Log("No timer step: %s", reason)
                return
            end
            call(ctx, "StatusBar:SetTimerDuration", bar, "SetTimerDuration", duration)
        end)
        ctx:After(2.5, function()
            expectSlant("1.5 s into a timer")
        end)
        ctx:After(4.5, function()
            expectSlant("the timer's end")
            ctx:Ask("Did the fill stay slanted through every step?")
        end)
    end,
})

Lab.Register({
    id = "HD5",
    group = "HUD",
    title = "Spark on the fill edge with a secret value",
    question = "Does a spark anchored to the fill texture's RIGHT edge follow a secret value, and what does "
        .. "IsAnchoringSecret say?",
    gates = "Spark",
    steps = {
        "Press Run. The top bar shows your health (always secret). The lower bar is a plain 50 percent.",
        "Each bar has a white spark anchored to the right edge of its fill.",
        "Take some damage or heal: the top bar and its spark should move.",
        "Press Pass if both sparks sit on the end of their fill, else Fail.",
    },
    expected = "It follows; check IsAnchoringSecret.",
    run = function(ctx)
        local health = lookup("UnitHealth")
        local healthMax = lookup("UnitHealthMax")
        if not health or not healthMax then
            ctx:Api(health and "UnitHealthMax" or "UnitHealth")
            ctx:Result("missing", "UnitHealth or UnitHealthMax is missing.")
            return
        end
        note(ctx, "Your health (secret):", 20, -30)
        local secretBar = newBar(ctx, 20, -50, 400, 22)
        note(ctx, "Plain 50 percent:", 20, -90)
        local plainBar = newBar(ctx, 20, -110, 400, 22)
        plainBar:SetValue(0.5)
        local function update()
            ctx:Try("SetMinMaxValues(0, UnitHealthMax)", function()
                secretBar:SetMinMaxValues(0, healthMax("player"))
            end)
            ctx:Try("SetValue(UnitHealth)", function()
                secretBar:SetValue(health("player"))
            end)
        end
        update()
        local function spark(bar, name)
            local fill = fillOf(ctx, bar)
            if not fill then
                return nil
            end
            local texture = ctx:Texture(bar, "OVERLAY")
            texture:SetColorTexture(1, 1, 1, 1)
            texture:SetSize(4, 30)
            texture:SetPoint("CENTER", fill, "RIGHT")
            local ok, anchoring = call(ctx, name .. " spark IsAnchoringSecret", texture, "IsAnchoringSecret")
            if ok then
                ctx:Log("%s spark: IsAnchoringSecret is %s", name, show(anchoring))
                if not isSecret(anchoring) and anchoring == false then
                    local got, left = call(ctx, name .. " spark GetLeft", texture, "GetLeft")
                    if got then
                        ctx:Log("%s spark: GetLeft is %s", name, show(left))
                    end
                end
            end
            local okFill, fillAnchoring = call(ctx, name .. " fill IsAnchoringSecret", fill, "IsAnchoringSecret")
            if okFill then
                ctx:Log("%s fill: IsAnchoringSecret is %s", name, show(fillAnchoring))
            end
            return texture
        end
        local secretSpark = spark(secretBar, "Secret")
        local plainSpark = spark(plainBar, "Plain")
        if not secretSpark or not plainSpark then
            ctx:Result("missing", "StatusBar:GetStatusBarTexture is missing.")
            return
        end
        ctx:On("UNIT_HEALTH", update, "player")
        ctx:Ask("Does each white spark sit on the end of its fill, and does the top one follow your health?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- HD6: raid marker
-- ---------------------------------------------------------------------------------------------

Lab.Register({
    id = "HD6",
    group = "HUD",
    title = "Raid marker from a secret index",
    question = "Does SetSpriteSheetCell take GetRaidTargetIndex's secret, and does a secret 'no marker' clear "
        .. "the icon?",
    gates = "Raid icon",
    steps = {
        "Target anything, then press Run.",
        "Put a raid marker on your target (right-click its portrait, Raid Target Icon).",
        "The left icon should show that marker. Change it once.",
        "Then clear the marker. Watch whether the left icon clears or keeps the old marker.",
        "The right icon is fed a plain nil after cell 1, for comparison.",
        "Press Pass if the left icon always matched the marker, cleared included, else Fail.",
        "Put what the left icon showed with no marker in the note.",
    },
    expected = "Learn whether a secret nil clears the cell.",
    needs = { target = "any" },
    run = function(ctx)
        local getIndex = lookup("GetRaidTargetIndex")
        if not getIndex then
            ctx:Api("GetRaidTargetIndex")
            ctx:Result("missing", "GetRaidTargetIndex is missing.")
            return
        end
        note(ctx, "Left: your target's marker. Right: plain nil after cell 1.", 20, -30)
        local icon = ctx:Texture(ctx.stage, "ARTWORK")
        icon:SetSize(48, 48)
        icon:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", 40, -60)
        icon:SetTexture(RAID_ICONS)
        if not method(icon, "SetSpriteSheetCell") then
            ctx:Result("missing", "Texture:SetSpriteSheetCell is missing.")
            return
        end
        local compare = ctx:Texture(ctx.stage, "ARTWORK")
        compare:SetSize(48, 48)
        compare:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", 140, -60)
        compare:SetTexture(RAID_ICONS)
        call(ctx, "SetSpriteSheetCell(1, 4, 4)", compare, "SetSpriteSheetCell", 1, 4, 4)
        local okNil = call(ctx, "SetSpriteSheetCell(nil, 4, 4)", compare, "SetSpriteSheetCell", nil, 4, 4)
        ctx:Log("A plain nil was %s.", okNil and "taken" or "refused")
        local updates = 0
        local function apply(event)
            updates = updates + 1
            local ok, markIndex = ctx:Try("GetRaidTargetIndex", getIndex, "target")
            if not ok then
                return
            end
            ctx:Log("%s: the index is %s", event, isSecret(markIndex) and "secret" or ("plain " .. tostring(markIndex)))
            local set = call(ctx, "SetSpriteSheetCell(index, 4, 4)", icon, "SetSpriteSheetCell", markIndex, 4, 4)
            if updates <= 6 then
                ctx:Check("SetSpriteSheetCell took the index (" .. event .. ")", set)
            end
        end
        apply("Run")
        ctx:On("RAID_TARGET_UPDATE", apply)
        ctx:On("PLAYER_TARGET_CHANGED", apply)
        ctx:Ask("Did the left icon match the marker each time, and clear when you cleared it?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- HD7: parking TargetFrame
-- ---------------------------------------------------------------------------------------------

local hd7 = { ctx = nil, hooked = false, owner = {} }
local hd12Owner = {} -- HD12's EventRegistry owner key

local function hd7Log(fmt, ...)
    local ctx = hd7.ctx
    if ctx and ctx:Active() then
        ctx:Log(fmt, ...)
    end
end

Lab.Register({
    id = "HD7",
    group = "HUD",
    title = "Park TargetFrame through Edit Mode, combat and reload",
    question = "Does a parked TargetFrame stay parked through Edit Mode, its Target and Focus option, combat and "
        .. "a reload, and is a SetParent hook needed?",
    gates = "Parking",
    steps = {
        "Leave combat. Target anything, then press Run. Blizzard's target frame disappears (parked).",
        "Open Edit Mode, then close it. The log says if TargetFrame moved back.",
        "Open Edit Mode again, tick Target and Focus, then close Edit Mode.",
        "Open Edit Mode and try to select the target frame. If you can, nudge it with an arrow key,",
        "drag it, then press Reset To Default Position, and close Edit Mode. These are Edit Mode's",
        "re-parent paths (BreakFromFrameManager). The log says if anything re-parented the frame.",
        "If the parked frame cannot be selected, write that in the note: then this path cannot run.",
        "TargetFrame has no managed container, so HD12 tests the managed branch on the cast bar.",
        "Watch your target: the log says if it changed to you.",
        "Start a fight, then leave it. The probe never re-parents in combat; it only watches.",
        "Type /vlab reset: the target frame comes back (after combat if you are in one).",
        "Run it again and /reload instead: the target frame must come back after the reload.",
        "Press Pass if the frame stayed hidden until reset or reload and then came back working, else Fail.",
    },
    expected = "Learn whether the SetParent hook is needed; the player's target is restored.",
    needs = { outOfCombat = true },
    run = function(ctx)
        local frame = lookup("TargetFrame")
        if type(frame) ~= "table" then
            ctx:Api("TargetFrame")
            ctx:Result("missing", "TargetFrame is missing.")
            return
        end
        if isForbidden(frame) then
            ctx:Result("blocked", "TargetFrame is forbidden.")
            return
        end
        local okProtected, protected = call(ctx, "TargetFrame:IsProtected", frame, "IsProtected")
        if okProtected then
            ctx:Log("TargetFrame IsProtected: %s", show(protected))
        end
        hd7.ctx = ctx
        ctx:Cleanup(function()
            hd7.ctx = nil
        end)
        if not hd7.hooked then
            hd7.hooked = true
            -- Observation only: the hook logs and never re-parents, in or out of combat.
            -- hook-reason: HD7 watches whether Blizzard re-parents a parked TargetFrame (in-game check: HD7)
            hooksecurefunc(frame, "SetParent", function(_, newParent)
                if selfParenting or not hd7.ctx then
                    return
                end
                local ours = not isSecret(newParent) and newParent ~= nil and newParent == parkHolder
                hd7Log(
                    "Something called TargetFrame:SetParent (in combat: %s). The new parent is ours: %s",
                    tostring(inCombat()),
                    tostring(ours)
                )
            end)
        end
        ctx:Check("Park TargetFrame", park(ctx, "TargetFrame", frame))
        ctx:Check("TargetFrame's parent is our hidden frame", isParked(frame) == true)

        local registry = lookup("EventRegistry")
        local function report(moment)
            local state = isParked(frame)
            if state == nil then
                hd7Log("%s: TargetFrame's parent cannot be read.", moment)
            elseif ctx:Active() then
                ctx:Check("Still parked: " .. moment, state)
            end
        end
        if method(registry, "RegisterCallback") then
            local owner = hd7.owner
            call(
                ctx,
                "EventRegistry:RegisterCallback EditMode.Enter",
                registry,
                "RegisterCallback",
                "EditMode.Enter",
                function()
                    hd7Log("Edit Mode opened (in combat: %s).", tostring(inCombat()))
                end,
                owner
            )
            call(
                ctx,
                "EventRegistry:RegisterCallback EditMode.Exit",
                registry,
                "RegisterCallback",
                "EditMode.Exit",
                function()
                    report("after Edit Mode closed")
                end,
                owner
            )
            ctx:Cleanup(function()
                quiet(registry, "UnregisterCallback", "EditMode.Enter", owner)
                quiet(registry, "UnregisterCallback", "EditMode.Exit", owner)
            end)
        else
            ctx:Log("missing: EventRegistry:RegisterCallback, so Edit Mode is not watched.")
        end
        local isUnit = lookup("UnitIsUnit")
        ctx:On("PLAYER_TARGET_CHANGED", function()
            if not isUnit then
                ctx:Log("Your target changed (UnitIsUnit is missing).")
                return
            end
            local ok, isPlayer = ctx:Try("UnitIsUnit", isUnit, "target", "player")
            if ok then
                ctx:Log("Your target changed. It is you: %s", show(isPlayer))
            end
        end)
        ctx:On("PLAYER_REGEN_DISABLED", function()
            report("when combat started")
        end)
        ctx:On("PLAYER_REGEN_ENABLED", function()
            report("when combat ended")
        end)
        ctx:Ask("Did TargetFrame stay hidden until /vlab reset or /reload, then come back working?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- HD8: right-click menu on our unit button
-- ---------------------------------------------------------------------------------------------

Lab.Register({
    id = "HD8",
    group = "HUD",
    title = "togglemenu on our secure unit button",
    question = "Does type2 = togglemenu open the unit menu on a SecureUnitButtonTemplate button of ours, in and "
        .. "out of combat?",
    gates = "Right-click menu",
    steps = {
        "Leave combat, then press Run. A blue 'VaultLab unit button' appears at the left of the screen.",
        "Target something. Right-click the blue button: a unit menu should open. Close it.",
        "Start a fight. Right-click the blue button again.",
        "The log lists each click and whether you were in combat.",
        "Press Pass if the menu opened both times, else Fail.",
    },
    expected = "The menu opens.",
    needs = { outOfCombat = true },
    run = function(ctx)
        local button = secureButton(ctx)
        if not button then
            ctx:Result("blocked", "The secure button could not be made.")
            return
        end
        local wanted = { unit = "target", type1 = "target", type2 = "togglemenu" }
        for _, key in ipairs({ "unit", "type1", "type2" }) do
            call(ctx, "SetAttribute " .. key, button, "SetAttribute", key, wanted[key])
            local ok, value = call(ctx, "GetAttribute " .. key, button, "GetAttribute", key)
            if ok and not isSecret(value) then
                ctx:Check("Attribute " .. key .. " reads back", value == wanted[key], tostring(value))
            end
        end
        button:Show()
        local clicks = 0
        kit.onClick = function(mouseButton)
            clicks = clicks + 1
            if ctx:Active() then
                ctx:Log("Click %d: %s, in combat: %s", clicks, show(mouseButton), tostring(inCombat()))
            end
        end
        ctx:Cleanup(function()
            kit.onClick = nil
            hideKit()
        end)
        ctx:Ask("Did right-click open the unit menu both out of combat and in combat?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- HD9, HD10: health text and colour
-- ---------------------------------------------------------------------------------------------

Lab.Register({
    id = "HD9",
    group = "HUD",
    title = "Health percent text in combat",
    question = "Does SetFormattedText('%d%%', UnitHealthPercent('target', true, CurveConstants.ScaleTo100)) work "
        .. "in combat?",
    gates = "Health text",
    steps = {
        "Target an enemy, then press Run. The big number shows its health percent.",
        "Start a fight. The number should go down as it takes damage.",
        "The log records the first call out of combat and in combat, and any error.",
        "Press Pass if the number was right and changed in combat, else Fail.",
    },
    expected = "Correct, with no error.",
    needs = { target = "any" },
    run = function(ctx)
        local percent = lookup("UnitHealthPercent")
        local scale = lookup("CurveConstants.ScaleTo100")
        if not percent or scale == nil then
            ctx:Api(percent and "CurveConstants.ScaleTo100" or "UnitHealthPercent")
            ctx:Result("missing", "UnitHealthPercent or CurveConstants.ScaleTo100 is missing.")
            return
        end
        note(ctx, "Target health:", 20, -30)
        local text = ctx:Text(ctx.stage, 32)
        text:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", 20, -60)
        local judged = {}
        local function update(event)
            local ok = ctx:Try("SetFormattedText", function()
                text:SetFormattedText("%d%%", percent("target", true, scale))
            end)
            local moment = inCombat() and "in combat" or "out of combat"
            if not judged[moment] then
                judged[moment] = true
                ctx:Check(string.format("SetFormattedText %s (%s)", moment, tostring(event)), ok)
            end
        end
        update("Run")
        ctx:On("UNIT_HEALTH", update, "target")
        ctx:On("PLAYER_TARGET_CHANGED", update)
        ctx:On("PLAYER_REGEN_DISABLED", update)
        ctx:Ask("Was the number the target's health percent, and did it change in combat?")
    end,
})

Lab.Register({
    id = "HD10",
    group = "HUD",
    title = "Health colour from a colour curve",
    question = "Can a colour curve through UnitHealthPercent be unpacked with GetRGB into SetStatusBarColor and "
        .. "into the fill's SetVertexColor, in combat?",
    gates = "Health colour",
    steps = {
        "Target an enemy, then press Run.",
        "Two health bars: the top is coloured with SetStatusBarColor, the lower with the fill's SetVertexColor.",
        "Green is full, yellow is half, red is low. Start a fight and watch the colours change.",
        "The log records each step and any error exactly.",
        "Press Pass if both bars had the right colour in combat, else Fail.",
    },
    expected = "The correct colour, or a clear error that sends us to the reaction fallback.",
    needs = { target = "any" },
    run = function(ctx)
        local percent = lookup("UnitHealthPercent")
        local createCurve = lookup("C_CurveUtil.CreateColorCurve")
        local health, healthMax = lookup("UnitHealth"), lookup("UnitHealthMax")
        if not percent or not createCurve then
            ctx:Api(percent and "C_CurveUtil.CreateColorCurve" or "UnitHealthPercent")
            ctx:Result("missing", "UnitHealthPercent or C_CurveUtil.CreateColorCurve is missing.")
            return
        end
        local ok, curve = ctx:Try("C_CurveUtil.CreateColorCurve", createCurve)
        if not ok or not curve then
            ctx:Result("fail", "CreateColorCurve gave no curve.")
            return
        end
        for _, point in ipairs({ { 0, 1, 0.1, 0.1 }, { 0.5, 1, 0.85, 0.1 }, { 1, 0.1, 0.9, 0.2 } }) do
            call(ctx, "ColorCurve:AddPoint", curve, "AddPoint", point[1], CreateColor(point[2], point[3], point[4], 1))
        end
        note(ctx, "SetStatusBarColor:", 20, -30)
        local top = newBar(ctx, 20, -50, 400, 22, BAR_B)
        note(ctx, "Fill SetVertexColor:", 20, -90)
        local lower = newBar(ctx, 20, -110, 400, 22, BAR_B)
        local lowerFill = fillOf(ctx, lower)
        local judged = {}
        local function step(moment, label, ok2)
            local key = moment .. label
            if not judged[key] then
                judged[key] = true
                ctx:Check(label .. ", " .. moment, ok2)
            end
        end
        local function update(event)
            local moment = inCombat() and "in combat" or "out of combat"
            if health and healthMax then
                ctx:Try("health values", function()
                    top:SetMinMaxValues(0, healthMax("target"))
                    top:SetValue(health("target"))
                    lower:SetMinMaxValues(0, healthMax("target"))
                    lower:SetValue(health("target"))
                end)
            end
            local got, result = ctx:Try("UnitHealthPercent with the curve", percent, "target", true, curve)
            step(moment, "UnitHealthPercent with a colour curve", got)
            if not got then
                return
            end
            if not judged["kind" .. moment] then
                judged["kind" .. moment] = true
                ctx:Log(
                    "%s (%s): the curve result is %s",
                    tostring(event),
                    moment,
                    isSecret(result) and "secret" or type(result)
                )
            end
            local r, g, b
            local unpacked = ctx:Try("GetRGB on the curve result", function()
                r, g, b = result:GetRGB()
            end)
            step(moment, "GetRGB on the curve result", unpacked)
            if not unpacked then
                return
            end
            step(
                moment,
                "SetStatusBarColor(r, g, b)",
                (call(ctx, "SetStatusBarColor", top, "SetStatusBarColor", r, g, b))
            )
            if lowerFill then
                step(
                    moment,
                    "Fill SetVertexColor(r, g, b)",
                    (call(ctx, "Fill SetVertexColor", lowerFill, "SetVertexColor", r, g, b))
                )
            end
        end
        update("Run")
        -- The other route, expected to fail: a secret percent into the curve from AddOn code.
        local evaluate = method(curve, "EvaluateUnpacked")
        if evaluate then
            local tried = ctx:Try("ColorCurve:EvaluateUnpacked(UnitHealthPercent)", function()
                evaluate(curve, percent("target", true))
            end)
            ctx:Log("EvaluateUnpacked with a secret percent was %s.", tried and "taken" or "refused")
        end
        ctx:On("UNIT_HEALTH", update, "target")
        ctx:On("PLAYER_TARGET_CHANGED", update)
        ctx:On("PLAYER_REGEN_DISABLED", update)
        ctx:Ask("Were both bars green when full, yellow at half and red when low, in combat too?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- HD11: what a child of a secure button may change in combat
-- ---------------------------------------------------------------------------------------------

local function childKit(ctx, button)
    if not kit.child then
        local child = CreateFrame("Frame", nil, button)
        local texture = child:CreateTexture(nil, "ARTWORK")
        texture:SetAllPoints(child)
        kit.child, kit.childTexture = child, texture
    end
    local child, texture = kit.child, kit.childTexture
    child:ClearAllPoints()
    child:SetPoint("LEFT", button, "RIGHT", 8, 0)
    child:SetSize(60, 30)
    child:SetAlpha(1)
    texture:SetColorTexture(0.9, 0.9, 0.2, 1)
    quiet(texture, "SetVertexOffset", 1, 0, 0)
    child:Show()
    ctx:Log("A plain child frame is anchored to the right of the blue secure button.")
    return child, texture
end

Lab.Register({
    id = "HD11",
    group = "HUD",
    title = "Changes on a child of a secure button in combat",
    question = "On an unprotected child anchored to a secure button, in combat: do colour, texture and alpha "
        .. "work, and are anchor, size, vertex offset and a new region blocked?",
    gates = "The live and after-combat split",
    steps = {
        "Leave combat, then press Run. A yellow box appears right of the blue button at the left of the screen.",
        "Start a fight. Once combat lockdown has begun, the probe changes the box once.",
        "It waits for lockdown, because lockdown starts just after the combat-start event.",
        "First colour, texture file and alpha (expected to work).",
        "Then SetPoint, SetSize, SetVertexOffset and CreateTexture on the box (expected blocked).",
        "These are the only calls made in combat, and they are the test. Blocked ones show in the log.",
        "Leave combat. The log says what took effect. No eyes needed.",
    },
    expected = "The first set works; the second is blocked or must be deferred.",
    needs = { outOfCombat = true },
    run = function(ctx)
        local button = secureButton(ctx)
        if not button then
            ctx:Result("blocked", "The secure button could not be made.")
            return
        end
        call(ctx, "SetAttribute unit", button, "SetAttribute", "unit", "target")
        button:Show()
        local child, texture = childKit(ctx, button)
        ctx:Cleanup(function()
            whenOutOfCombat(function()
                child:ClearAllPoints()
                child:SetPoint("LEFT", button, "RIGHT", 8, 0)
                child:SetSize(60, 30)
                child:SetAlpha(1)
                quiet(texture, "SetVertexOffset", 1, 0, 0)
            end)
            hideKit()
        end)
        local done = false
        local function attempt(label, fn, readBack)
            local before = blockedCount(ctx)
            local lockdown = inCombat()
            local ok = ctx:Try(label, fn)
            local blocked = blockedCount(ctx) - before
            local took = nil
            if readBack then
                took = readBack()
            end
            ctx:Log(
                "%s: lockdown %s, Lua %s, blocked events %d, took effect: %s",
                label,
                tostring(lockdown),
                ok and "ok" or "error",
                blocked,
                took == nil and "unknown" or tostring(took)
            )
            return ok and blocked == 0 and took ~= false
        end
        local function width()
            local ok, w = quiet(child, "GetWidth")
            if ok and not isSecret(w) and type(w) == "number" then
                return w
            end
            return nil
        end
        local timeout
        local function attemptAll()
            done = true
            ctx:Check(
                "Colour works in combat",
                attempt("SetVertexColor", function()
                    texture:SetVertexColor(0.2, 0.9, 0.3, 1)
                end)
            )
            ctx:Check(
                "Texture file works in combat",
                attempt("SetTexture", function()
                    texture:SetTexture(BAR_A)
                end)
            )
            ctx:Check(
                "Alpha works in combat",
                attempt("SetAlpha", function()
                    child:SetAlpha(0.6)
                end)
            )
            ctx:Check("SetPoint is refused in combat", not attempt("SetPoint", function()
                child:SetPoint("LEFT", button, "RIGHT", 40, 0)
            end, function()
                local ok, _, _, _, x = quiet(child, "GetPoint", 1)
                if not ok or isSecret(x) then
                    return nil
                end
                return x == 40
            end))
            ctx:Check("SetSize is refused in combat", not attempt("SetSize", function()
                child:SetSize(90, 40)
            end, function()
                local w = width()
                if w == nil then
                    return nil
                end
                return w == 90
            end))
            ctx:Check("SetVertexOffset is refused in combat", not attempt("SetVertexOffset", function()
                texture:SetVertexOffset(1, 10, 0)
            end, function()
                local ok, x = quiet(texture, "GetVertexOffset", 1)
                if not ok or isSecret(x) then
                    return nil
                end
                return x == 10
            end))
            ctx:Check("CreateTexture is refused in combat", not attempt("CreateTexture", function()
                local made = child:CreateTexture(nil, "OVERLAY")
                made:Hide()
            end))
            if timeout then
                timeout:Cancel()
            end
        end
        -- PLAYER_REGEN_DISABLED fires just before lockdown starts, so the calls wait until
        -- InCombatLockdown() is true. They are made once, and only in lockdown.
        local waiting = false
        local function whenLocked(tries)
            if done or not ctx:Active() then
                waiting = false
                return
            end
            if inCombat() then
                waiting = false
                attemptAll()
                return
            end
            if tries <= 0 then
                waiting = false
                ctx:Log("Combat started, but lockdown never began. Nothing was tried.")
                return
            end
            ctx:After(LOCK_POLL_SECONDS, function()
                whenLocked(tries - 1)
            end)
        end
        ctx:On("PLAYER_REGEN_DISABLED", function()
            if done or waiting then
                return
            end
            waiting = true
            if not inCombat() then
                ctx:Log("Combat started; lockdown has not begun yet, so the calls wait for it.")
            end
            ctx:After(0, function()
                whenLocked(LOCK_POLL_TRIES)
            end)
        end)
        ctx:Log("Armed for %d seconds: start a fight.", ARM_SECONDS)
        timeout = arm(ctx, function()
            if not done then
                ctx:Result("info", "No combat lockdown was seen. Press Run and try again.")
            end
        end)
    end,
})

-- ---------------------------------------------------------------------------------------------
-- HD12: parking PlayerCastingBarFrame
-- ---------------------------------------------------------------------------------------------

local function containerState()
    local container = lookup("BottomManagedFrameContainer")
    if type(container) ~= "table" then
        return "missing"
    end
    local okShown, shown = quiet(container, "IsShown")
    local okHeight, height = quiet(container, "GetHeight")
    local okTop, top = quiet(container, "GetTop")
    local function word(ok, value)
        if not ok then
            return "error"
        end
        return show(value)
    end
    return string.format("shown %s, height %s, top %s", word(okShown, shown), word(okHeight, height), word(okTop, top))
end

Lab.Register({
    id = "HD12",
    group = "HUD",
    title = "Park PlayerCastingBarFrame",
    question = "With PlayerCastingBarFrame parked, do the other bottom managed frames still lay out?",
    gates = "Bottom managed frames",
    steps = {
        "Leave combat, then press Run. Blizzard's player cast bar is parked.",
        "Look at the action bars and other frames at the bottom: they should not jump or leave a gap.",
        "Cast a spell with a cast time: no Blizzard cast bar should show.",
        "Open Edit Mode and try to select the cast bar. If you can, drag it, then press Reset To",
        "Default Position, and close Edit Mode. This is the managed branch of BreakFromFrameManager.",
        "The log says if the bar is still parked. If it cannot be selected, write that in the note.",
        "Type /vlab reset: the cast bar comes back (after combat if you are in one).",
        "Press Pass if the bottom frames kept their places, else Fail.",
    },
    expected = "Other bottom managed frames still lay out.",
    needs = { outOfCombat = true },
    run = function(ctx)
        local frame = lookup("PlayerCastingBarFrame")
        if type(frame) ~= "table" then
            ctx:Api("PlayerCastingBarFrame")
            ctx:Result("missing", "PlayerCastingBarFrame is missing.")
            return
        end
        if isForbidden(frame) then
            ctx:Result("blocked", "PlayerCastingBarFrame is forbidden.")
            return
        end
        local okProtected, protected = call(ctx, "PlayerCastingBarFrame:IsProtected", frame, "IsProtected")
        if okProtected then
            ctx:Log("PlayerCastingBarFrame IsProtected: %s", show(protected))
        end
        ctx:Log("Bottom container before: %s", containerState())
        ctx:Check("Park PlayerCastingBarFrame", park(ctx, "PlayerCastingBarFrame", frame))
        ctx:After(1, function()
            ctx:Log("Bottom container 1 s later: %s", containerState())
            local state = isParked(frame)
            if state ~= nil then
                ctx:Check("Still parked after 1 s", state)
            end
        end)
        ctx:On("UNIT_SPELLCAST_START", function()
            local state = isParked(frame)
            ctx:Log("You started a cast. Cast bar still parked: %s", show(state))
        end, "player")
        local registry = lookup("EventRegistry")
        if method(registry, "RegisterCallback") then
            local owner = hd12Owner
            call(
                ctx,
                "EventRegistry:RegisterCallback EditMode.Exit",
                registry,
                "RegisterCallback",
                "EditMode.Exit",
                function()
                    if not ctx:Active() then
                        return
                    end
                    local state = isParked(frame)
                    if state == nil then
                        ctx:Log("After Edit Mode closed: the cast bar's parent cannot be read.")
                    else
                        ctx:Check("Still parked: after Edit Mode closed", state)
                    end
                end,
                owner
            )
            ctx:Cleanup(function()
                quiet(registry, "UnregisterCallback", "EditMode.Exit", owner)
            end)
        else
            ctx:Log("missing: EventRegistry:RegisterCallback, so Edit Mode is not watched.")
        end
        ctx:Ask("Did the bottom frames keep their places, with no Blizzard cast bar?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- HD13, HD14: target auras
-- ---------------------------------------------------------------------------------------------

local AURA_FIELDS = { "icon", "applications", "auraInstanceID", "duration", "expirationTime", "spellId", "name" }

--- A row of aura slots: icon, stack text, and either a timer bar (HD13) or a duration text (HD14).
local function auraSlots(ctx, count, withBinding)
    local slots = {}
    for i = 1, count do
        local column, row = (i - 1) % 8, math.floor((i - 1) / 8)
        local x, y = 20 + column * 64, -40 - row * 90
        local icon = ctx:Texture(ctx.stage, "ARTWORK")
        icon:SetSize(40, 40)
        icon:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", x, y)
        icon:SetColorTexture(0.2, 0.2, 0.2, 1)
        local stacks = ctx:Text(ctx.stage, 11)
        stacks:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
        local slot = { icon = icon, stacks = stacks }
        if withBinding then
            local timer = ctx:Text(ctx.stage, 12)
            timer:SetPoint("TOP", icon, "BOTTOM", 0, -2)
            slot.timer = timer
            local binding, why = newBinding(ctx, timer)
            if not binding then
                return nil, why
            end
            slot.binding = binding
        else
            slot.bar = newBar(ctx, x, y - 44, 40, 6)
        end
        slots[i] = slot
    end
    return slots
end

--- Puts a slot back to its idle look: grey icon, no stacks, and no aura timer. An HD14 slot gets
--- its demo timer back. Only slots that showed an aura are touched.
local function clearSlot(slot)
    if not slot.used then
        return
    end
    slot.used = false
    quiet(slot.icon, "SetColorTexture", 0.2, 0.2, 0.2, 1)
    quiet(slot.stacks, "SetText", "")
    if slot.bar then
        resetBar(slot.bar)
    end
    if slot.binding then
        if slot.demo and quiet(slot.binding, "SetDuration", slot.demo) then
            quiet(slot.binding, "Enable")
        else
            quiet(slot.binding, "Disable")
            quiet(slot.timer, "SetText", "")
        end
    end
end

--- Reads the target's auras into the slots, passing every value straight to a setter. Slots past
--- the last aura shown are cleared. Returns the number shown, the number of failed calls, and
--- whether the loop stopped on an aura that was wholly secret.
local function readAuras(ctx, slots, why)
    local byIndex = lookup("C_UnitAuras.GetAuraDataByIndex")
    local duration = lookup("C_UnitAuras.GetAuraDuration")
    local shown, failures, secretStop = 0, 0, false
    local described = false
    for _, filter in ipairs({ "HARMFUL", "HELPFUL" }) do
        local i, done = 1, false
        while not done and shown < #slots do
            local ok, aura = ctx:Try("GetAuraDataByIndex " .. filter .. " " .. i, byIndex, "target", i, filter)
            if not ok then
                failures = failures + 1
                done = true
            elseif isSecret(aura) then
                ctx:Log("%s: the whole %s aura %d is secret, so the loop stops.", why, filter, i)
                secretStop = true
                done = true
            elseif aura == nil then
                done = true
            else
                shown = shown + 1
                local slot = slots[shown]
                slot.used = true
                if not described then
                    described = true
                    local kinds = {}
                    for _, field in ipairs(AURA_FIELDS) do
                        local value = aura[field]
                        kinds[#kinds + 1] = field .. " " .. (isSecret(value) and "secret" or type(value))
                    end
                    ctx:Log("%s (in combat: %s): %s", why, tostring(inCombat()), table.concat(kinds, ", "))
                end
                if not ctx:Try("SetTexture(aura.icon)", slot.icon.SetTexture, slot.icon, aura.icon) then
                    failures = failures + 1
                end
                if not ctx:Try("SetText(aura.applications)", slot.stacks.SetText, slot.stacks, aura.applications) then
                    failures = failures + 1
                end
                if duration then
                    local got, value = ctx:Try("GetAuraDuration", duration, "target", aura.auraInstanceID)
                    if not got then
                        failures = failures + 1
                    elseif isSecret(value) or value ~= nil then
                        local set
                        if slot.binding then
                            set = bindDuration(ctx, "aura " .. shown, slot.binding, value)
                        else
                            set = call(ctx, "aura bar SetTimerDuration", slot.bar, "SetTimerDuration", value)
                        end
                        if not set then
                            failures = failures + 1
                        end
                    end
                end
                i = i + 1
            end
        end
    end
    for n = shown + 1, #slots do
        clearSlot(slots[n])
    end
    return shown, failures, secretStop
end

--- Judges a refresh once per moment (in or out of combat), but only once an aura really reached
--- the setters. An empty read or a wholly secret aura is logged and leaves the moment open.
local function judgeAuras(ctx, judged, moment, label, shown, failures, secretStop)
    if judged[moment] then
        return
    end
    if shown > 0 then
        judged[moment] = true
        ctx:Check(string.format(label, shown, moment), failures == 0)
    elseif secretStop then
        if not judged["secret" .. moment] then
            judged["secret" .. moment] = true
            ctx:Log("Not tested yet %s: the first aura was wholly secret, so nothing reached a setter.", moment)
        end
    elseif failures > 0 then
        judged[moment] = true
        ctx:Check(string.format(label, shown, moment), false)
    end
end

--- Runs `fn` once per frame however many UNIT_AURA events arrive (coalesced with ctx:After(0)).
local function coalesced(ctx, fn)
    local queued = false
    return function(event)
        if queued then
            return
        end
        queued = true
        ctx:After(0, function()
            queued = false
            fn(event)
        end)
    end
end

Lab.Register({
    id = "HD13",
    group = "HUD",
    title = "Target auras read in combat",
    question = "Do C_UnitAuras reads on a hostile target in combat work when icons, stacks and durations go "
        .. "straight to setters, and which fields are secret?",
    gates = "Aura row",
    steps = {
        "Target an enemy with buffs or debuffs (put a debuff on it), then press Run.",
        "Up to 8 aura icons appear, each with a small timer bar under it.",
        "Start a fight. The row refreshes when the auras change.",
        "The log lists which aura fields are secret, out of combat and in combat.",
        "Press Pass if the icons and timer bars matched the target's auras in combat, else Fail.",
    },
    expected = "No secret errors.",
    needs = { target = "hostile" },
    run = function(ctx)
        if not lookup("C_UnitAuras.GetAuraDataByIndex") then
            ctx:Api("C_UnitAuras.GetAuraDataByIndex")
            ctx:Result("missing", "C_UnitAuras.GetAuraDataByIndex is missing.")
            return
        end
        if not lookup("C_UnitAuras.GetAuraDuration") then
            ctx:Api("C_UnitAuras.GetAuraDuration")
        end
        local slots = auraSlots(ctx, 8, false)
        local getAll = lookup("C_UnitAuras.GetUnitAuras")
        local getSlots = lookup("C_UnitAuras.GetAuraSlots")
        local judged = {}
        local function refresh(event)
            local moment = inCombat() and "in combat" or "out of combat"
            local shown, failures, secretStop = readAuras(ctx, slots, tostring(event))
            if getAll then
                local ok, list = ctx:Try("GetUnitAuras", getAll, "target", "HARMFUL")
                if ok and not judged["all" .. moment] then
                    judged["all" .. moment] = true
                    ctx:Log(
                        "GetUnitAuras %s: %s",
                        moment,
                        isSecret(list) and "secret" or (type(list) == "table" and (#list .. " auras") or type(list))
                    )
                end
            end
            if getSlots then
                local ok, count = ctx:Try("GetAuraSlots", function()
                    return select("#", getSlots("target", "HARMFUL")) - 1
                end)
                if ok and not judged["slots" .. moment] then
                    judged["slots" .. moment] = true
                    ctx:Log("GetAuraSlots %s: %s slots", moment, tostring(count))
                end
            end
            judgeAuras(ctx, judged, moment, "Read %d auras %s with no failed call", shown, failures, secretStop)
        end
        refresh("Run")
        local onAura = coalesced(ctx, refresh)
        ctx:On("UNIT_AURA", onAura, "target")
        ctx:On("PLAYER_TARGET_CHANGED", onAura)
        ctx:On("PLAYER_REGEN_DISABLED", onAura)
        ctx:Ask("Did the icons and timer bars match the target's auras in combat?")
    end,
})

Lab.Register({
    id = "HD14",
    group = "HUD",
    title = "Sixteen aura icons with duration text",
    question = "Do 16 duration text bindings, one per aura icon, run their timers with no Lua OnUpdate?",
    gates = "Aura timers",
    steps = {
        "Press Run. 16 grey icons appear, each with a timer counting down from 5 to 20 seconds.",
        "Target an enemy with auras: its auras replace the first icons, with their own timers.",
        "Start a fight: the row refreshes when the auras change.",
        "Press Pass if all 16 timers counted down smoothly, in combat too, else Fail.",
    },
    expected = "Timers run with no Lua OnUpdate.",
    run = function(ctx)
        local slots, why
        ctx:Measure("Make 16 icons with bindings", function()
            slots, why = auraSlots(ctx, 16, true)
        end)
        if not slots then
            ctx:Result("missing", why)
            return
        end
        local bound = 0
        for i, slot in ipairs(slots) do
            local duration = plainDuration(4 + i)
            slot.demo = duration
            if duration and bindDuration(ctx, "demo " .. i, slot.binding, duration) then
                bound = bound + 1
            end
        end
        ctx:Check("16 demo timers bound", bound == 16, tostring(bound) .. " of 16")
        if not lookup("C_UnitAuras.GetAuraDataByIndex") then
            ctx:Log("missing: C_UnitAuras.GetAuraDataByIndex, so only the demo timers run.")
        else
            local judged = {}
            local function refresh(event)
                local moment = inCombat() and "in combat" or "out of combat"
                local shown, failures, secretStop = readAuras(ctx, slots, tostring(event))
                judgeAuras(
                    ctx,
                    judged,
                    moment,
                    "Bound %d target auras %s with no failed call",
                    shown,
                    failures,
                    secretStop
                )
            end
            refresh("Run")
            local onAura = coalesced(ctx, refresh)
            ctx:On("UNIT_AURA", onAura, "target")
            ctx:On("PLAYER_TARGET_CHANGED", onAura)
            ctx:On("PLAYER_REGEN_DISABLED", onAura)
        end
        ctx:Ask("Did all 16 timers count down smoothly, in combat too?")
    end,
})
