-- The Testing page (window spec section 4.10): tools that make the game do what a bug or another
-- AddOn would, so we can check how VaultUI, VaultComponentsLib and Lightning Bug handle it without
-- installing anything.
--
--   * "Send a test error" raises a Lua error on the next frame (C_Timer.After), outside every
--     VaultUI guard, so the error handler (Lightning Bug) catches it as it would any AddOn's.
--   * The broker buttons call our LibDataBroker launcher as a display AddOn would, and show its
--     tooltip on GameTooltip (only called, never written).
--   * "Register a test entry" registers "VaultUI Test Stripes" straight with LibSharedMedia-3.0,
--     not through VCL.Media, the way another AddOn would. It stays until /reload.
--   * "Run probes" runs the Auto probes of the media spec (docs/plan/vcl-media.md, section 11),
--     each under pcall, and prints pass, fail or "not run" with one line of detail, on the page and
--     in chat. Every probe works on hidden frames, textures and font strings of this page's own;
--     none changes a setting or a CVar, and none registers anything. A9 waits A9_WAIT seconds for
--     its animation on a cancellable timer, which hiding the page cancels.
--   * "Run web look probes" runs W-P1 to W-P4 (web-look.md section 10.1) on four samples shown on
--     the page: a focused 120 x 32 button, a card, a button W-P3 presses for 3 seconds (a
--     cancellable timer, which hiding the page cancels and releases) and a pill button W-P4
--     presses once for a ripple. They read the library's widget state (widget.vcl), which is
--     internal; the looks are checked by eye.
--
-- Launcher.lua loads after the pages, so ns.Launcher is read when the page builds and refreshes.
-- luacheck: read globals C_UIFileAsset C_CurveUtil UnitHealthPercent
-- luacheck: read globals UpdateAddOnMemoryUsage GetAddOnMemoryUsage
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

-- A shared media name, like "Vault Gloss": not translated.
local TEST_ENTRY = "VaultUI Test Stripes"

-- Two locale keys, split only to fit the line length (as Core/Slash.lua does).
local DESCRIPTION_KEY = "Tools that do what a bug or another AddOn would, so you can check how VaultUI and "
    .. "Lightning Bug handle it without installing anything."
local REGISTER_CAPTION_KEY = "Registers a status bar texture straight with LibSharedMedia, as another AddOn would; "
    .. "the Media page then lists it. It stays until /reload, and other AddOns' texture pickers list it too."
local WEB_CAPTION_KEY = "The web look's in-game probes. Each has a sample here to check by eye; W-P3 presses "
    .. "the middle button for 3 seconds. Run them at UI scale 0.64 and 1.0 for W-P2."
local PROBES_CAPTION_KEY = "Runs the probes a script can answer and prints each result here and in chat. None "
    .. "changes a setting. The probes not listed here are steps in the in-game checklist."

local guard -- the page's own guard for its tooltip hooks, made on first build

local function broker()
    return ns.Launcher and ns.Launcher.broker or nil
end

local function sharedMedia()
    if type(LibStub) ~= "table" and type(LibStub) ~= "function" then
        return nil
    end
    local ok, lsm = pcall(LibStub, "LibSharedMedia-3.0", true)
    if ok and type(lsm) == "table" then
        return lsm
    end
    return nil
end

-- The stripes texture's path from VCL.TextureList("fill"), or nil.
local function stripesPath()
    local ok, list = pcall(VCL.TextureList, "fill")
    if ok and type(list) == "table" then
        for _, info in ipairs(list) do
            if info.name == "stripes" then
                return info.path
            end
        end
    end
    return nil
end

local function brokerClick(button, mouseButton)
    local object = broker()
    if object and type(object.OnClick) == "function" then
        object.OnClick(button, mouseButton)
    end
end

local function showTooltip(button)
    local object = broker()
    if not object or type(object.OnTooltipShow) ~= "function" then
        return
    end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    object.OnTooltipShow(GameTooltip)
    GameTooltip:Show()
end

-- Hide the tooltip only while this button owns it: another frame may have taken it since.
-- Without IsOwned, hide it as before.
local function hideTooltip(button)
    if GameTooltip.IsOwned and not GameTooltip:IsOwned(button) then
        return
    end
    GameTooltip:Hide()
end

-- Our own Button: HookScript keeps the Button's own OnEnter and OnLeave.
local function hookTooltip(button)
    button:HookScript("OnEnter", function(self)
        guard:Call(showTooltip, self)
    end)
    button:HookScript("OnLeave", function(self)
        guard:Call(hideTooltip, self)
    end)
end

local function registerTestEntry(page)
    local lsm = sharedMedia()
    local path = stripesPath()
    if not lsm or not path then
        return
    end
    local ok = pcall(lsm.Register, lsm, "statusbar", TEST_ENTRY, path)
    if ok then
        local found, fetched = pcall(lsm.Fetch, lsm, "statusbar", TEST_ENTRY, true)
        if found and fetched ~= nil then
            page.state.registered = true
        end
    end
    ns.Window.Refresh()
end

-- ---------------------------------------------------------------------------------------------
-- Probes (media spec section 11). Each probe returns a status and one line of detail, or
-- RUNNING when it finishes later through ctx.finish. Paths are data, never translated.
-- ---------------------------------------------------------------------------------------------

local PASS, FAIL, NOT_RUN, RUNNING = "pass", "fail", "not run", "running"

-- F1: a font file that does not exist, so SetFont refuses it.
local MISSING_FONT = "Interface\\AddOns\\VaultUI\\Media\\probe-missing-font.ttf"
-- T1: the PNG the texture generator writes for this probe only; it is never registered.
local T1_PATH = "Interface\\AddOns\\VaultUI_Media\\Textures\\probe-png.png"
local MEDIA_ADDON = "VaultUI_Media"
-- A9: how long the Alpha animation plays before its alpha is read, and the two alphas.
local A9_WAIT = 0.3
local A9_SET, A9_ANIMATED = 0.5, 0.8

local STATUS_TEXT = {
    [PASS] = "pass",
    [FAIL] = "fail",
    [NOT_RUN] = "not run",
    [RUNNING] = "running",
}

-- The first line of an error message, at most 80 characters.
local function shortError(err)
    local text = tostring(err)
    text = string.match(text, "^[^\n]*") or text
    if #text > 80 then
        text = string.sub(text, 1, 77) .. "..."
    end
    return text
end

local function near(value, target)
    return math.abs(value - target) < 0.01
end

local function twoDecimals(value)
    return string.format("%.2f", value)
end

local function isKnown(path)
    if type(C_UIFileAsset) ~= "table" or type(C_UIFileAsset.IsKnownFile) ~= "function" then
        return nil, L["C_UIFileAsset.IsKnownFile is missing."]
    end
    local ok, known = pcall(C_UIFileAsset.IsKnownFile, path)
    if not ok then
        return nil, string.format(L["IsKnownFile stopped with an error: %s"], shortError(known))
    end
    return known == true
end

local function mediaLoaded()
    if type(C_AddOns) ~= "table" or type(C_AddOns.IsAddOnLoaded) ~= "function" then
        return false
    end
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, MEDIA_ADDON)
    return ok and loaded == true
end

-- A texture's path from VCL.TextureList, or nil.
local function texturePath(name)
    local ok, list = pcall(VCL.TextureList)
    if ok and type(list) == "table" then
        for _, info in ipairs(list) do
            if info.name == name then
                return info.path
            end
        end
    end
    return nil
end

-- F1: after a refused FontString:SetFont, which font is kept?
local function probeF1(ctx)
    local fs = ctx.fontString
    local base = STANDARD_TEXT_FONT
    if not pcall(fs.SetFont, fs, base, 12, "") then
        return NOT_RUN, L["Could not give the test font string the game font."]
    end
    local before = fs:GetFont()
    local ok, result = pcall(fs.SetFont, fs, MISSING_FONT, 12, "")
    local after = fs:GetFont()
    if ok and result ~= false then
        return FAIL, string.format(L["SetFont accepted a file that does not exist (%s)."], MISSING_FONT)
    end
    if after == nil then
        return FAIL, L["After a refused SetFont the font string has no font."]
    end
    if after == before then
        return PASS, string.format(L["After a refused SetFont the font string keeps %s."], tostring(after))
    end
    return FAIL, string.format(L["After a refused SetFont the font string changed to %s."], tostring(after))
end

-- F7: Lua memory of the AddOns that hold registered fonts (GetAddOnMemoryUsage counts Lua memory
-- only, not the engine's font memory).
local function probeF7()
    if type(UpdateAddOnMemoryUsage) ~= "function" or type(GetAddOnMemoryUsage) ~= "function" then
        return NOT_RUN, L["GetAddOnMemoryUsage is missing."]
    end
    UpdateAddOnMemoryUsage()
    local vcl = GetAddOnMemoryUsage("VaultComponentsLib")
    local media = mediaLoaded() and GetAddOnMemoryUsage(MEDIA_ADDON) or 0
    local count = 0
    local ok, families = pcall(function()
        return VCL.Fonts.Families()
    end)
    if ok and type(families) == "table" then
        for _, family in ipairs(families) do
            if family.registered then
                count = count + 1
            end
        end
    end
    if type(vcl) ~= "number" or type(media) ~= "number" then
        return FAIL, L["GetAddOnMemoryUsage did not return a number."]
    end
    return PASS,
        string.format(
            L["Lua memory: VaultComponentsLib %s KB, VaultUI Media %s KB, %d font families registered."],
            string.format("%.0f", vcl),
            string.format("%.0f", media),
            count
        )
end

-- F8: did VCL register its fonts at file load? VCL reports it through VCL.Fonts.LoadPath(), which
-- returns "file" or "addon-loaded" (nil before either ran).
local function probeF8()
    local fonts = VCL.Fonts
    local reader = type(fonts) == "table" and rawget(fonts, "LoadPath") or nil
    if type(reader) ~= "function" then
        return NOT_RUN, L["VaultComponentsLib does not report which path registered its fonts."]
    end
    local path = reader()
    if path == "file" then
        return PASS, L["VaultComponentsLib registered its fonts at file load: LoadSavedVariablesFirst was honoured."]
    elseif path == "addon-loaded" then
        return FAIL, L["VaultComponentsLib registered its fonts at ADDON_LOADED, not at file load."]
    end
    return FAIL, L["VaultComponentsLib has not registered its fonts."]
end

-- T1: is our RGBA PNG known, and does a texture load it? (Its look is a Hand step.)
local function probeT1(ctx)
    if not mediaLoaded() then
        return NOT_RUN, L["VaultUI Media is not loaded."]
    end
    local known, why = isKnown(T1_PATH)
    if known == nil then
        return NOT_RUN, why
    end
    if not known then
        return FAIL, string.format(L["The game does not know %s. Restart the game fully."], T1_PATH)
    end
    local tex = ctx.pngTexture
    local ok, loaded = pcall(tex.SetTexture, tex, T1_PATH)
    if ok and loaded ~= false then
        return PASS, L["The PNG is known and loads. Check its look by hand."]
    end
    return FAIL, L["The PNG is known, but SetTexture refused it."]
end

-- A1, G3, G4: can AddOn code create this animation type and set its fields? Each type is created
-- once per session, in its own AnimationGroup on our hidden ring texture; a second run reuses the
-- answer.
local function creationProbe(kind, setup)
    return function(ctx)
        local answer = ctx.created[kind]
        if not answer then
            local tex = ctx.texture
            local group = tex:CreateAnimationGroup()
            local ok, anim = pcall(group.CreateAnimation, group, kind)
            if not ok or anim == nil then
                answer = { FAIL, string.format(L['CreateAnimation("%s") was refused: %s'], kind, shortError(anim)) }
            else
                local set, err = pcall(setup, anim)
                if set then
                    answer = { PASS, string.format(L['CreateAnimation("%s") works from AddOn code.'], kind) }
                else
                    answer = {
                        FAIL,
                        string.format(
                            L['CreateAnimation("%s") made one, but setting it up failed: %s'],
                            kind,
                            shortError(err)
                        ),
                    }
                end
            end
            ctx.created[kind] = answer
        end
        return answer[1], answer[2]
    end
end

local probeA1 = creationProbe("TextureCoordTranslation", function(anim)
    anim:SetOffset(1, 0)
    anim:SetDuration(1)
end)

local probeG3 = creationProbe("RadialProgress", function(anim)
    anim:SetFromPercent(0)
    anim:SetToPercent(1)
    anim:SetDuration(1)
end)

local probeG4 = creationProbe("VertexColor", function(anim)
    anim:SetStartColor(CreateColor(1, 1, 1, 1))
    anim:SetEndColor(CreateColor(1, 0, 0, 1))
    anim:SetDuration(1)
end)

-- A4: does UnitHealthPercent take a color curve, and can its result tint a texture? The result is
-- secret: it is only handed to SetVertexColor, never read.
local function tint(texture, color)
    texture:SetVertexColor(color:GetRGBA())
end

local function probeA4(ctx)
    if type(C_CurveUtil) ~= "table" or type(C_CurveUtil.CreateColorCurve) ~= "function" then
        return NOT_RUN, L["C_CurveUtil.CreateColorCurve is missing."]
    end
    if type(UnitHealthPercent) ~= "function" or type(CreateColor) ~= "function" then
        return NOT_RUN, L["UnitHealthPercent is missing."]
    end
    local made, curve = pcall(function()
        local c = C_CurveUtil.CreateColorCurve()
        c:AddPoint(0, CreateColor(1, 0, 0, 1))
        c:AddPoint(1, CreateColor(0, 1, 0, 1))
        return c
    end)
    if not made then
        return FAIL, string.format(L["Could not build a color curve: %s"], shortError(curve))
    end
    local ok, result = pcall(UnitHealthPercent, "player", true, curve)
    if not ok then
        return FAIL, string.format(L["UnitHealthPercent refused a color curve: %s"], shortError(result))
    end
    local tinted, err = pcall(tint, ctx.tintTexture, result)
    if not tinted then
        return FAIL,
            string.format(L["UnitHealthPercent took the curve, but its result could not tint: %s"], shortError(err))
    end
    return PASS, L["UnitHealthPercent takes a color curve, and its result tints a texture."]
end

-- G5: does SetAlphaFromBoolean read 0..1 or 0..255? A plain boolean, so the alpha stays readable.
local function probeG5(ctx)
    local tex = ctx.alphaTexture
    if type(tex.SetAlphaFromBoolean) ~= "function" then
        return NOT_RUN, L["SetAlphaFromBoolean is missing."]
    end
    tex:SetAlpha(1)
    local ok, err = pcall(tex.SetAlphaFromBoolean, tex, true, 0.5, 0)
    if not ok then
        return FAIL, string.format(L["SetAlphaFromBoolean stopped with an error: %s"], shortError(err))
    end
    local alpha = VCL.Secrets.Number(tex:GetAlpha(), nil)
    tex:SetAlpha(1)
    if alpha == nil then
        return FAIL, L["The alpha could not be read back."]
    end
    if near(alpha, 0.5) then
        return PASS, L["0..1: SetAlphaFromBoolean(true, 0.5, 0) gives alpha 0.50."]
    end
    if math.abs(alpha - 0.5 / 255) < 0.001 then
        return FAIL, L["0..255: SetAlphaFromBoolean(true, 0.5, 0) gives alpha 0.002."]
    end
    return FAIL, string.format(L["SetAlphaFromBoolean(true, 0.5, 0) gives alpha %s."], twoDecimals(alpha))
end

-- A9: does a playing Alpha animation replace a region's alpha or multiply with it? The texture
-- sits on a 1 x 1 frame shown only while the probe runs, and draws nothing (color alpha 0).
local function readA9(ctx)
    local alpha = VCL.Secrets.Number(ctx.animTexture:GetAlpha(), nil)
    if alpha == nil then
        return FAIL, L["The alpha could not be read back."]
    end
    local shown = twoDecimals(alpha)
    if near(alpha, A9_ANIMATED) then
        return PASS, string.format(L["It replaces: GetAlpha reads %s while it plays."], shown)
    end
    if near(alpha, A9_SET * A9_ANIMATED) then
        return PASS, string.format(L["It multiplies: GetAlpha reads %s while it plays."], shown)
    end
    if near(alpha, A9_SET) then
        return FAIL, L["GetAlpha still reads 0.50 while it plays. Check by eye."]
    end
    return FAIL, string.format(L["GetAlpha reads %s while it plays."], shown)
end

local function stopA9(ctx)
    if ctx.a9Timer then
        ctx.a9Timer:Cancel()
        ctx.a9Timer = nil
    end
    ctx.animGroup:Stop()
    ctx.animTexture:SetAlpha(1)
    ctx.animFrame:Hide()
end

local function probeA9(ctx)
    if not ctx.animGroup then
        local group = ctx.animTexture:CreateAnimationGroup()
        local anim = group:CreateAnimation("Alpha")
        anim:SetFromAlpha(A9_ANIMATED)
        anim:SetToAlpha(A9_ANIMATED)
        anim:SetDuration(2)
        ctx.animGroup = group
    end
    ctx.animTexture:SetAlpha(A9_SET)
    ctx.animFrame:Show()
    ctx.animGroup:Play()
    ctx.a9Timer = C_Timer.NewTimer(A9_WAIT, function()
        ctx.a9Timer = nil
        local ok, status, detail = pcall(readA9, ctx)
        stopA9(ctx)
        if not ok then
            status, detail = NOT_RUN, string.format(L["The probe stopped with an error: %s"], shortError(status))
        end
        ctx.finish("A9", status, detail)
    end)
    return RUNNING
end

-- The Auto probes, in the spec's order. `question` is shown until the probe runs.
local PROBES = {
    { id = "F1", question = L["After a failed SetFont, which font is kept?"], run = probeF1 },
    { id = "F7", question = L["Memory of registered but unused fonts."], run = probeF7 },
    { id = "F8", question = L["Did VaultComponentsLib register its fonts at file load?"], run = probeF8 },
    { id = "T1", question = L["Is our PNG known, and does it load?"], run = probeT1 },
    { id = "A1", question = L['CreateAnimation("TextureCoordTranslation") from AddOn code.'], run = probeA1 },
    { id = "A4", question = L["Does UnitHealthPercent take a color curve that can tint?"], run = probeA4 },
    { id = "A9", question = L["Does an Alpha animation replace or multiply a region's alpha?"], run = probeA9 },
    { id = "G3", question = L['CreateAnimation("RadialProgress") on our texture.'], run = probeG3 },
    { id = "G4", question = L['CreateAnimation("VertexColor") from AddOn code.'], run = probeG4 },
    { id = "G5", question = L["Does SetAlphaFromBoolean read 0..1 or 0..255?"], run = probeG5 },
}

local function probeLine(page, id, status, detail)
    local s = page.state
    local text = string.format(L["%s: %s. %s"], id, L[STATUS_TEXT[status]], detail or "")
    s.probeResults[id] = { status = status, detail = detail }
    s.probeLines[id]:SetProps({ text = text })
    if status ~= RUNNING then
        ns.Say(text)
    end
end

local function updateRunButton(page)
    local s = page.state
    s.probeButton:SetDisabled(s.probeContext.a9Timer ~= nil)
end

local function runProbes(page)
    local s = page.state
    local ctx = s.probeContext
    if ctx.a9Timer then
        return
    end
    for _, probe in ipairs(PROBES) do
        local ok, status, detail = pcall(probe.run, ctx)
        if not ok then
            status, detail = NOT_RUN, string.format(L["The probe stopped with an error: %s"], shortError(status))
        elseif status == RUNNING then
            detail = L["Waiting for the animation."]
        end
        probeLine(page, probe.id, status, detail)
    end
    updateRunButton(page)
end

-- The hidden regions the probes work on: made once, at build.
local function probeContext(page)
    local frame = CreateFrame("Frame", nil, page.content)
    frame:SetSize(1, 1)
    frame:Hide()
    local animFrame = CreateFrame("Frame", nil, page.content)
    animFrame:SetSize(1, 1)
    animFrame:SetPoint("TOPLEFT", page.content, "TOPLEFT", 0, 0)
    animFrame:Hide()
    local animTexture = animFrame:CreateTexture(nil, "ARTWORK")
    animTexture:SetAllPoints(animFrame)
    animTexture:SetColorTexture(0, 0, 0, 0)
    local texture = frame:CreateTexture(nil, "ARTWORK")
    local path = texturePath("ring-soft")
    if path then
        texture:SetTexture(path)
    end
    local ctx = {
        frame = frame,
        texture = texture,
        -- T1 and A4 get textures of their own, so G3 runs on the ring texture and the creation
        -- probes never meet A4's secret vertex color.
        pngTexture = frame:CreateTexture(nil, "ARTWORK"),
        tintTexture = frame:CreateTexture(nil, "ARTWORK"),
        alphaTexture = frame:CreateTexture(nil, "ARTWORK"),
        fontString = frame:CreateFontString(nil, "ARTWORK"),
        animFrame = animFrame,
        animTexture = animTexture,
        created = {},
    }
    ctx.finish = function(id, status, detail)
        probeLine(page, id, status, detail)
        updateRunButton(page)
    end
    return ctx
end

-- ---------------------------------------------------------------------------------------------
-- Web look probes (web-look.md section 10.1). Each has a sample on the page to check by eye; the
-- script reads what it can. Results print as the media probes do. They read the library's
-- widget state (widget.vcl), which is internal: a developer page may, a module may not.
-- ---------------------------------------------------------------------------------------------

local WEB_HOLD = 3 -- W-P3: seconds the press scale must hold
local FOCUS_WIDTH = 120 -- W-P1: a 120 x 32 (md) button
local CARD_WIDTH, CARD_HEIGHT = 120, 64
local PILL_WIDTH = 140

local function number(value)
    return VCL.Secrets.Number(value, nil)
end

local function reducedMotion()
    return VCL.Animate and VCL.Animate.IsReducedMotion and VCL.Animate.IsReducedMotion() == true
end

-- W-P1: the focus ring texture, nine-sliced, outside a 120 x 32 button.
local function probeWP1(ctx)
    local box = ctx.focusButton.vcl and ctx.focusButton.vcl.box
    local ring = box and box.ringTexture
    if not ring or not ring:IsShown() then
        return FAIL, L["The focused button shows no focus-ring texture."]
    end
    local read, left = pcall(function()
        return ring:GetTextureSliceMargins()
    end)
    if not read then
        return NOT_RUN, L["The ring's slice margins could not be read."]
    end
    local width = number(ring:GetWidth())
    local inside = number(ctx.focusButton:GetWidth())
    local margin = number(left)
    if not width or not inside or width <= inside then
        return NOT_RUN, L["The ring's width could not be read."]
    end
    local outset = (width - inside) / 2
    if not margin or margin <= 0 then
        return FAIL, L["The ring texture is not nine-sliced."]
    end
    return PASS,
        string.format(
            L["The ring sits %s units outside, slice %s. Check by eye: 12-unit corners, no stretched corners."],
            ns.WindowKit.Format(outset, 2),
            ns.WindowKit.Format(margin, 2)
        )
end

-- W-P2: a framed lg card's frame in whole physical pixels at the current UI scale.
local function probeWP2(ctx)
    local box = ctx.card.vcl and ctx.card.vcl.box
    local units = box and number(box.frameWidth)
    if not units or units <= 0 then
        return FAIL, L["The card has no frame."]
    end
    if type(PixelUtil) ~= "table" or type(PixelUtil.ConvertPixelsToUIForRegion) ~= "function" then
        return NOT_RUN, L["PixelUtil is missing."]
    end
    local perPixel = number(PixelUtil.ConvertPixelsToUIForRegion(1, ctx.card))
    if not perPixel or perPixel <= 0 then
        return NOT_RUN, L["The pixel size could not be read."]
    end
    local pixels = units / perPixel
    local scale = number(UIParent:GetScale()) or 1
    local detail = string.format(
        L["The frame is %s units, %s physical pixels, at UI scale %s. Check every side by eye at 0.64 and 1.0."],
        ns.WindowKit.Format(units, 2),
        ns.WindowKit.Format(pixels, 2),
        ns.WindowKit.Format(scale, 2)
    )
    if pixels >= 1 and math.abs(pixels - math.floor(pixels + 0.5)) < 0.01 then
        return PASS, detail
    end
    return FAIL, detail
end

local function release(button)
    local up = button:GetScript("OnMouseUp")
    if up then
        up(button, "LeftButton")
    end
end

local function press(button)
    local down = button:GetScript("OnMouseDown")
    if down then
        down(button, "LeftButton")
    end
end

local function stopWP3(ctx)
    if ctx.holdTimer then
        ctx.holdTimer:Cancel()
        ctx.holdTimer = nil
    end
    release(ctx.holdButton)
end

-- W-P3: a held press scale (SetEndDelay) still plays WEB_HOLD seconds later.
local function probeWP3(ctx)
    if reducedMotion() then
        return NOT_RUN, L["Reduced motion is on: there is no press scale to hold."]
    end
    local button = ctx.holdButton
    press(button)
    local face = button.vcl and button.vcl.face
    local group = face and face.pressGroup
    if not group or not group:IsPlaying() then
        release(button)
        return FAIL, L["The press did not start a scale animation."]
    end
    ctx.holdTimer = C_Timer.NewTimer(WEB_HOLD, function()
        ctx.holdTimer = nil
        local held = group:IsPlaying() == true
        release(button)
        if held then
            ctx.finish("W-P3", PASS, L["The scale still held after 3 seconds; the button was small until released."])
        else
            ctx.finish("W-P3", FAIL, L["The scale stopped before 3 seconds."])
        end
    end)
    return RUNNING
end

-- W-P4: a ripple on a pill button, clipped by the button's mask.
local function probeWP4(ctx)
    if reducedMotion() then
        return NOT_RUN, L["Reduced motion is on: no ripple is drawn."]
    end
    local button = ctx.pillButton
    local face = button.vcl and button.vcl.face
    local before = face and face.ripples or 0
    press(button)
    release(button)
    if not face or (face.ripples or 0) <= before then
        return FAIL, L["The press drew no ripple."]
    end
    local wave = face.waves and face.waves[face.nextWave]
    local masks = wave and number(wave:GetNumMaskTextures())
    if not masks or masks < 1 then
        return FAIL, L["The ripple has no mask: it is not clipped."]
    end
    return PASS, L["A ripple played under a mask. Check by eye that it is cut to the pill."]
end

local WEB_PROBES = {
    { id = "W-P1", question = L["Is the focus ring nine-sliced around a 120 x 32 button?"], run = probeWP1 },
    { id = "W-P2", question = L["Is a card's frame a whole number of pixels?"], run = probeWP2 },
    { id = "W-P3", question = L["Does a held press keep the button small for 3 seconds?"], run = probeWP3 },
    { id = "W-P4", question = L["Is a ripple on a pill button clipped to the pill?"], run = probeWP4 },
}

local function updateWebButton(page)
    local s = page.state
    s.webButton:SetDisabled(s.webContext.holdTimer ~= nil)
end

local function runWebProbes(page)
    local s = page.state
    local ctx = s.webContext
    if ctx.holdTimer then
        return
    end
    for _, probe in ipairs(WEB_PROBES) do
        local ok, status, detail = pcall(probe.run, ctx)
        if not ok then
            status, detail = NOT_RUN, string.format(L["The probe stopped with an error: %s"], shortError(status))
        elseif status == RUNNING then
            detail = L["Hold on: the button is pressed for 3 seconds."]
        end
        probeLine(page, probe.id, status, detail)
    end
    updateWebButton(page)
end

-- The samples the web look probes read, in a row the player can see.
local function webSamples(page, stack)
    local holder = CreateFrame("Frame", nil, page.content)
    holder:SetSize(page.kit.CONTENT_WIDTH, CARD_HEIGHT)
    local row = page.kit.Stack(holder, { direction = "horizontal", height = CARD_HEIGHT, gap = 16 })
    local ctx = {}
    ctx.focusButton = VCL.Button(holder, {
        label = L["Focus ring"],
        width = FOCUS_WIDTH,
        size = "md",
        forceStates = { focused = true },
    })
    row:Add(ctx.focusButton, FOCUS_WIDTH)
    ctx.card = VCL.Surface(holder, { variant = "card", width = CARD_WIDTH, height = CARD_HEIGHT })
    row:Add(ctx.card, CARD_WIDTH)
    ctx.holdButton = VCL.Button(holder, { label = L["Press and hold"], size = "md" })
    row:Add(ctx.holdButton)
    ctx.pillButton = VCL.Button(holder, {
        label = L["Ripple"],
        size = "md",
        width = PILL_WIDTH,
        radius = "full",
    })
    row:Add(ctx.pillButton, PILL_WIDTH)
    stack:Add(holder, CARD_HEIGHT)
    ctx.finish = function(id, status, detail)
        probeLine(page, id, status, detail)
        updateWebButton(page)
    end
    return ctx
end

local function refresh(page)
    local s = page.state
    local noBroker = broker() == nil
    s.brokerLine:SetProps({
        text = noBroker and L["Broker launcher: not available"] or L["Broker launcher: registered"],
    })
    s.brokerLeft:SetDisabled(noBroker)
    s.brokerRight:SetDisabled(noBroker)

    if not sharedMedia() then
        s.registerButton:SetDisabled(true)
        s.registerStatus:SetProps({ text = L["LibSharedMedia-3.0 is not loaded."] })
    elseif s.registered then
        s.registerButton:SetDisabled(true)
        s.registerStatus:SetProps({ text = L["Registered: see Media, Status bars."] })
    else
        s.registerButton:SetDisabled(stripesPath() == nil)
        s.registerStatus:SetProps({ text = "" })
    end
end

-- A row of buttons in the column: a holder frame the column places, with a row stack inside.
local function buttonRow(page, stack, buttons)
    local holder = CreateFrame("Frame", nil, page.content)
    local height = 0
    for _, button in ipairs(buttons) do
        height = math.max(height, button:GetHeight() or 0)
    end
    holder:SetSize(page.kit.CONTENT_WIDTH, height)
    local row = page.kit.Stack(holder, { direction = "horizontal", height = height })
    for _, button in ipairs(buttons) do
        button:SetParent(holder)
        row:Add(button)
    end
    stack:Add(holder, height)
    return holder
end

local function build(page)
    guard = guard or ns.Errors.NewGuard("VaultUI page testing tooltip")
    local s = page.state
    local kit = page.kit
    local content = page.content
    local width = kit.CONTENT_WIDTH
    local stack = kit.Stack(content, { width = width })
    -- A status line keeps one line of room even while it is empty.
    local lineHeight = 16

    kit.Section(stack, L["Errors"], nil, "errors")
    s.errorButton = VCL.Button(content, {
        label = L["Send a test error"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            C_Timer.After(0, function()
                error(L["VaultUI test error from the Testing page"])
            end)
        end,
    })
    stack:Add(s.errorButton)
    stack:Add(
        kit.Caption(
            content,
            L["Raises a Lua error on the next frame, outside VaultUI's error guards, so Lightning Bug catches it."],
            width
        )
    )

    kit.Section(stack, L["Broker launcher"], nil, "broker-launcher")
    s.brokerLine = kit.Label(content, "")
    stack:Add(s.brokerLine, lineHeight)
    s.brokerLeft = VCL.Button(content, {
        label = L["Broker left-click"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function(button)
            brokerClick(button, "LeftButton")
        end,
    })
    s.brokerRight = VCL.Button(content, {
        label = L["Broker right-click"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function(button)
            brokerClick(button, "RightButton")
        end,
    })
    hookTooltip(s.brokerLeft)
    hookTooltip(s.brokerRight)
    buttonRow(page, stack, { s.brokerLeft, s.brokerRight })
    stack:Add(
        kit.Caption(
            content,
            L["These buttons call the launcher as a broker display AddOn would. A left-click closes this window."],
            width
        )
    )

    kit.Section(stack, L["LibSharedMedia"], nil, "libsharedmedia")
    s.registerButton = VCL.Button(content, {
        label = L["Register a test entry"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            registerTestEntry(page)
        end,
    })
    stack:Add(s.registerButton)
    s.registerStatus = kit.Label(content, "")
    stack:Add(s.registerStatus, lineHeight)
    s.registerCaption = kit.Caption(content, L[REGISTER_CAPTION_KEY], width)
    stack:Add(s.registerCaption)

    kit.Section(stack, L["Probes"], nil, "probes")
    s.probeContext = probeContext(page)
    s.probeResults = {}
    s.probeLines = {}
    s.probeButton = VCL.Button(content, {
        label = L["Run probes"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            runProbes(page)
        end,
    })
    stack:Add(s.probeButton)
    s.probeCaption = kit.Caption(content, L[PROBES_CAPTION_KEY], width)
    stack:Add(s.probeCaption)
    for _, probe in ipairs(PROBES) do
        local line = kit.Label(content, string.format(L["%s: %s"], probe.id, probe.question), width)
        s.probeLines[probe.id] = line
        -- Room for two lines: a detail can wrap.
        stack:Add(line, lineHeight * 2)
    end

    kit.Section(stack, L["Web look probes"], L[WEB_CAPTION_KEY], "web-look-probes")
    s.webContext = webSamples(page, stack)
    s.webButton = VCL.Button(content, {
        label = L["Run web look probes"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            runWebProbes(page)
        end,
    })
    stack:Add(s.webButton)
    for _, probe in ipairs(WEB_PROBES) do
        local line = kit.Label(content, string.format(L["%s: %s"], probe.id, probe.question), width)
        s.probeLines[probe.id] = line
        stack:Add(line, lineHeight * 2)
    end

    page.body:SetContentHeight(stack:Extent())
    refresh(page)
end

-- Leaving the page stops A9 and cancels its timer; the probe then reads "not run".
local function hide(page)
    local s = page.state
    local ctx = s.probeContext
    if ctx and ctx.a9Timer then
        stopA9(ctx)
        probeLine(page, "A9", NOT_RUN, L["The page closed before the probe finished."])
        updateRunButton(page)
    end
    local web = s.webContext
    if web and web.holdTimer then
        stopWP3(web)
        probeLine(page, "W-P3", NOT_RUN, L["The page closed before the probe finished."])
        updateWebButton(page)
    end
end

ns.Window.AddPage({
    id = "testing",
    title = L["Testing"],
    description = L[DESCRIPTION_KEY],
    group = "developer",
    order = 170,
    controlsHeight = 0,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "errors", title = L["Errors"] },
        { id = "broker-launcher", title = L["Broker launcher"] },
        { id = "libsharedmedia", title = L["LibSharedMedia"] },
        { id = "probes", title = L["Probes"] },
        { id = "web-look-probes", title = L["Web look probes"] },
    },
    build = build,
    refresh = refresh,
    hide = hide,
})
