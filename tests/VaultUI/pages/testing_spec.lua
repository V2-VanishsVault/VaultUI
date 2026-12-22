-- The Testing page (Pages/Testing.lua; window spec section 4.10): the test error, the broker
-- launcher buttons and the LibSharedMedia test entry.

local function boot(opts)
    opts = opts or {}
    local session = Harness.new()
    if opts.timerErrors then
        session.world.timerErrors = true
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    if opts.noBroker then
        ns.Launcher.broker = nil
    end
    if opts.noSharedMedia then
        local libStub = session.env.LibStub
        session.env.LibStub = setmetatable({}, {
            __call = function(_, name, silent)
                if name == "LibSharedMedia-3.0" then
                    return nil
                end
                return libStub(name, silent)
            end,
        })
    end
    return session, ns, session.env.LibStub("VaultComponentsLib-1.0")
end

local function openTesting(ns)
    ns.Window.SetDeveloperMode(true)
    ns.Window.Open("testing")
    return ns.Window.Page("testing")
end

local function click(session, widget, button)
    session:script(widget, "OnClick", button or "LeftButton")
end

local function contains(list, value)
    for _, v in ipairs(list) do
        if v == value then
            return true
        end
    end
    return false
end

describe("the Testing page", function()
    it("registers as testing, a developer page with order 170 and no controls", function()
        local _, ns = boot()
        local found
        for _, spec in ipairs(ns.Window.Pages()) do
            if spec.id == "testing" then
                found = spec
            end
        end
        assert.is_not_nil(found)
        assert.are.equal("developer", found.group)
        assert.are.equal(170, found.order)
        assert.are.equal(0, found.controlsHeight)
        assert.are.equal(
            "Tools that do what a bug or another AddOn would, so you can check how VaultUI and Lightning Bug "
                .. "handle it without installing anything.",
            found.description
        )
    end)

    it("builds and refreshes with no error, with developer mode on", function()
        local session, ns = boot()
        local page = openTesting(ns)
        assert.are.equal("testing", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        assert.same({}, session:errors())
    end)

    it("sends a test error that reaches the error handler on the next frame", function()
        local session, ns = boot({ timerErrors = true })
        local s = openTesting(ns).state
        click(session, s.errorButton)
        assert.same({}, session:errors(), "nothing before the next frame")
        session:flush()
        local errors = session:errors()
        assert.are.equal(1, #errors)
        assert.matches("VaultUI test error from the Testing page", tostring(errors[1]))
    end)

    it("the broker buttons call OnClick with each mouse button", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        local calls = {}
        ns.Launcher.broker.OnClick = function(frame, button)
            calls[#calls + 1] = { frame, button }
        end
        assert.is_false(s.brokerLeft:IsDisabled())
        assert.is_false(s.brokerRight:IsDisabled())
        click(session, s.brokerLeft)
        click(session, s.brokerRight)
        assert.are.equal(2, #calls)
        assert.are.equal(s.brokerLeft, calls[1][1])
        assert.are.equal("LeftButton", calls[1][2])
        assert.are.equal(s.brokerRight, calls[2][1])
        assert.are.equal("RightButton", calls[2][2])
        assert.are.equal("Broker launcher: registered", s.brokerLine:GetText())
        assert.same({}, session:errors())
    end)

    it("a broker left-click closes the window, as the launcher does", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        click(session, s.brokerLeft)
        assert.is_false(ns.Window.IsShown())
        assert.same({}, session:errors())
    end)

    it("hovering a broker button fills GameTooltip; leaving hides it", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        local tip = session.env.GameTooltip
        tip:Hide()
        session:script(s.brokerLeft, "OnEnter")
        assert.are.equal(s.brokerLeft, tip._owner)
        assert.are.equal("VaultUI", tip._lines[1])
        assert.are.equal("Left-click: open or close the window", tip._lines[2])
        assert.is_true(tip:IsShown())
        session:script(s.brokerLeft, "OnLeave")
        assert.is_false(tip:IsShown())
        session:script(s.brokerRight, "OnEnter")
        assert.are.equal(s.brokerRight, tip._owner)
        assert.same({}, session:errors())
    end)

    it("leaving a broker button keeps a tooltip another frame owns now", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        local tip = session.env.GameTooltip
        local other = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        session:script(s.brokerLeft, "OnEnter")
        tip:SetOwner(other, "ANCHOR_TOP")
        tip:SetText("another tooltip")
        tip:Show()
        session:script(s.brokerLeft, "OnLeave")
        assert.is_true(tip:IsShown())
        assert.are.equal(other, tip._owner)
        assert.same({}, session:errors())
    end)

    it("leaving a broker button hides GameTooltip when the client has no IsOwned", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        local tip = session.env.GameTooltip
        -- The stub errors on a missing method, so false stands in for a client without IsOwned.
        tip.IsOwned = false
        session:script(s.brokerLeft, "OnEnter")
        assert.is_true(tip:IsShown())
        session:script(s.brokerLeft, "OnLeave")
        assert.is_false(tip:IsShown())
        assert.same({}, session:errors())
    end)

    it("disables the broker buttons when there is no broker object", function()
        local session, ns = boot({ noBroker = true })
        local s = openTesting(ns).state
        assert.is_true(s.brokerLeft:IsDisabled())
        assert.is_true(s.brokerRight:IsDisabled())
        assert.are.equal("Broker launcher: not available", s.brokerLine:GetText())
        click(session, s.brokerLeft)
        session:script(s.brokerLeft, "OnEnter")
        assert.is_true(ns.Window.IsShown())
        assert.same({}, session:errors())
    end)

    it("registers VaultUI Test Stripes with LibSharedMedia, which VCL.Media then lists", function()
        local session, ns, VCL = boot()
        local s = openTesting(ns).state
        assert.is_false(contains(VCL.Media.List("statusbar"), "VaultUI Test Stripes"))
        assert.is_false(s.registerButton:IsDisabled())
        assert.are.equal(
            "Registers a status bar texture straight with LibSharedMedia, as another AddOn would; the Media page "
                .. "then lists it. It stays until /reload, and other AddOns' texture pickers list it too.",
            s.registerCaption:GetText()
        )
        click(session, s.registerButton)
        assert.is_true(contains(VCL.Media.List("statusbar"), "VaultUI Test Stripes"))
        local stripes
        for _, info in ipairs(VCL.TextureList("fill")) do
            if info.name == "stripes" then
                stripes = info.path
            end
        end
        local lsm = session.env.LibStub("LibSharedMedia-3.0")
        assert.are.equal(stripes, lsm:Fetch("statusbar", "VaultUI Test Stripes"))
        assert.are.equal("Registered: see Media, Status bars.", s.registerStatus:GetText())
        assert.is_true(s.registerButton:IsDisabled())
        assert.same({}, session:errors())
    end)

    it("disables the register button without LibSharedMedia", function()
        local session, ns = boot({ noSharedMedia = true })
        local s = openTesting(ns).state
        assert.is_true(s.registerButton:IsDisabled())
        assert.are.equal("LibSharedMedia-3.0 is not loaded.", s.registerStatus:GetText())
        assert.same({}, session:errors())
    end)
end)

-- The Probes section (media spec section 11, unit M13): the Auto probes, each under pcall, each
-- printing pass, fail or "not run" with one line of detail. The stubs answer what a script can
-- ask; each probe's other outcomes come from small per-spec overrides on the probe's own regions.

local PROBE_IDS = { "F1", "F7", "F8", "T1", "A1", "A4", "A9", "G3", "G4", "G5" }
local T1_PATH = "Interface\\AddOns\\VaultUI_Media\\Textures\\probe-png.png"
local MISSING_FONT = "Interface\\AddOns\\VaultUI\\Media\\probe-missing-font.ttf"

local function line(s, id)
    return s.probeLines[id]:GetText()
end

local function status(s, id)
    return s.probeResults[id] and s.probeResults[id].status
end

-- Runs the probes and lets A9's timer finish, so the next run is not refused.
local function run(session, s)
    click(session, s.probeButton)
    session:flush()
end

-- Memory and color-curve APIs the shared stubs do not have.
local function addMemory(session, kb)
    session.env.UpdateAddOnMemoryUsage = function()
        session.world.memoryUpdates = (session.world.memoryUpdates or 0) + 1
    end
    session.env.GetAddOnMemoryUsage = function(name)
        return kb[name] or 0
    end
end

local function addColorCurve(session)
    session.env.C_CurveUtil.CreateColorCurve = function()
        local curve = { points = {} }
        function curve:AddPoint(x, color)
            table.insert(self.points, { x, color })
        end
        return curve
    end
end

describe("the Testing page's Probes section", function()
    it("lists every Auto probe with its question before a run", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        for _, id in ipairs(PROBE_IDS) do
            assert.is_not_nil(s.probeLines[id], id)
            assert.matches("^" .. id .. ": ", line(s, id))
            assert.is_nil(status(s, id))
        end
        -- F3 (a font folder with no .toc) went with font import (ADR-0052); the IDs are not renumbered.
        assert.is_nil(s.probeLines.F3)
        assert.are.equal("After a failed SetFont, which font is kept?", line(s, "F1"):sub(5))
        assert.is_false(s.probeButton:IsDisabled())
        assert.same({}, session:errors())
    end)

    it("runs every probe with the APIs stubbed and prints pass, fail or not run, with no error", function()
        local session, ns, VCL = boot()
        local s = openTesting(ns).state
        local fontsBefore = #VCL.Media.List("font")
        local chatBefore = #session:chat()
        click(session, s.probeButton)
        assert.are.equal("running", status(s, "A9"))
        assert.is_true(s.probeButton:IsDisabled())
        session:flush()
        assert.is_false(s.probeButton:IsDisabled())
        local printed = {}
        for i = chatBefore + 1, #session:chat() do
            printed[#printed + 1] = tostring(session:chat()[i])
        end
        assert.are.equal(#PROBE_IDS, #printed)
        for _, id in ipairs(PROBE_IDS) do
            local st = status(s, id)
            assert.is_true(st == "pass" or st == "fail" or st == "not run", id .. " " .. tostring(st))
            assert.matches("^" .. id .. ": " .. st:gsub(" ", "%%s") .. "%. .+", line(s, id))
            local found = false
            for _, text in ipairs(printed) do
                if string.find(text, line(s, id), 1, true) then
                    found = true
                end
            end
            assert.is_true(found, id .. " in chat")
        end
        -- No probe registers anything with LibSharedMedia.
        assert.are.equal(fontsBefore, #VCL.Media.List("font"))
        assert.same({}, session:errors())
    end)

    it("F1 passes when a refused SetFont keeps the previous font, refused by false or by an error", function()
        for _, how in ipairs({ "false", "error" }) do
            local session, ns = boot()
            local s = openTesting(ns).state
            local fs = s.probeContext.fontString
            local set = fs.SetFont
            fs.SetFont = function(self, path, size, flags)
                if path == MISSING_FONT then
                    if how == "error" then
                        error("Invalid font file")
                    end
                    return false
                end
                return set(self, path, size, flags)
            end
            run(session, s)
            assert.are.equal("pass", status(s, "F1"))
            assert.are.equal(
                "F1: pass. After a refused SetFont the font string keeps Fonts\\FRIZQT__.TTF.",
                line(s, "F1")
            )
            assert.same({}, session:errors())
        end
    end)

    it("F1 fails when SetFont accepts the missing file, or when the font is lost", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        run(session, s)
        assert.are.equal("fail", status(s, "F1"))
        assert.matches("SetFont accepted a file that does not exist", line(s, "F1"))

        local fs = s.probeContext.fontString
        local set = fs.SetFont
        fs.SetFont = function(self, path, size, flags)
            if path == MISSING_FONT then
                self._font = nil
                return false
            end
            return set(self, path, size, flags)
        end
        run(session, s)
        assert.are.equal("F1: fail. After a refused SetFont the font string has no font.", line(s, "F1"))
    end)

    it("F7 reports Lua memory and the registered families, or not run without the memory API", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        run(session, s)
        assert.are.equal("F7: not run. GetAddOnMemoryUsage is missing.", line(s, "F7"))
        addMemory(session, { VaultComponentsLib = 812.4 })
        run(session, s)
        assert.are.equal("pass", status(s, "F7"))
        assert.matches("^F7: pass%. Lua memory: VaultComponentsLib 812 KB, VaultUI Media 0 KB, %d+ font", line(s, "F7"))
        assert.are.equal(1, session.world.memoryUpdates)
    end)

    it("F8 reads VCL.Fonts.LoadPath when VCL has it, and is not run otherwise", function()
        local session, ns, VCL = boot()
        local s = openTesting(ns).state
        run(session, s)
        assert.are.equal(
            "F8: not run. VaultComponentsLib does not report which path registered its fonts.",
            line(s, "F8")
        )
        local path = "file"
        VCL.Fonts.LoadPath = function()
            return path
        end
        run(session, s)
        assert.are.equal("pass", status(s, "F8"))
        path = "addon-loaded"
        run(session, s)
        assert.are.equal(
            "F8: fail. VaultComponentsLib registered its fonts at ADDON_LOADED, not at file load.",
            line(s, "F8")
        )
        VCL.Fonts.LoadPath = nil
    end)

    it("T1 is not run without the media AddOn, then checks IsKnownFile and SetTexture", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        run(session, s)
        assert.are.equal("T1: not run. VaultUI Media is not loaded.", line(s, "T1"))
        session.world.loaded.VaultUI_Media = true
        run(session, s)
        assert.are.equal("pass", status(s, "T1"))
        assert.are.equal(T1_PATH, s.probeContext.pngTexture:GetTexture())
        assert.are_not.equal(T1_PATH, s.probeContext.texture:GetTexture(), "G3's ring texture is left alone")
        local tex = s.probeContext.pngTexture
        tex.SetTexture = function()
            return false
        end
        run(session, s)
        assert.are.equal("T1: fail. The PNG is known, but SetTexture refused it.", line(s, "T1"))
        session.world.unknownFiles[T1_PATH] = true
        run(session, s)
        assert.matches("^T1: fail%. The game does not know", line(s, "T1"))
    end)

    it("A1, G3 and G4 create their animation types once and report a refusal", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        run(session, s)
        assert.are.equal('A1: pass. CreateAnimation("TextureCoordTranslation") works from AddOn code.', line(s, "A1"))
        assert.are.equal('G4: pass. CreateAnimation("VertexColor") works from AddOn code.', line(s, "G4"))
        -- The shared stub has no RadialProgress type, as a client that refused it would.
        assert.are.equal("fail", status(s, "G3"))
        assert.matches('^G3: fail%. CreateAnimation%("RadialProgress"%) was refused: ', line(s, "G3"))
        local created = s.probeContext.created
        local answer = created.TextureCoordTranslation
        run(session, s)
        assert.are.equal(answer, created.TextureCoordTranslation, "reused, not created again")
        assert.same({}, session:errors())
    end)

    it("A4 tints with UnitHealthPercent's color result, and reports a result it cannot use", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        run(session, s)
        assert.are.equal("A4: not run. C_CurveUtil.CreateColorCurve is missing.", line(s, "A4"))
        addColorCurve(session)
        local calls = {}
        session.env.UnitHealthPercent = function(unit, usePredicted, curve)
            calls[#calls + 1] = { unit, usePredicted, curve }
            return Harness.secret(session.env.CreateColor(0, 1, 0, 1))
        end
        run(session, s)
        -- A secret table cannot be indexed: the stub refuses result:GetRGBA().
        assert.are.equal("fail", status(s, "A4"))
        assert.matches("its result could not tint", line(s, "A4"))
        assert.are.equal("player", calls[1][1])
        assert.is_true(calls[1][2])
        assert.are.equal(2, #calls[1][3].points)
        session.env.UnitHealthPercent = function()
            return session.env.CreateColor(0, 1, 0, 1)
        end
        run(session, s)
        assert.are.equal(
            "A4: pass. UnitHealthPercent takes a color curve, and its result tints a texture.",
            line(s, "A4")
        )
        assert.same({ 0, 1, 0, 1 }, s.probeContext.tintTexture._vertex)
        assert.is_nil(s.probeContext.texture._vertex, "the creation probes' texture is never tinted")
        session.env.UnitHealthPercent = function()
            error("curve: bad argument")
        end
        run(session, s)
        assert.matches("^A4: fail%. UnitHealthPercent refused a color curve: ", line(s, "A4"))
    end)

    it("G5 tells 0..1 from 0..255 by reading the alpha back", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        run(session, s)
        assert.are.equal("G5: pass. 0..1: SetAlphaFromBoolean(true, 0.5, 0) gives alpha 0.50.", line(s, "G5"))
        local tex = s.probeContext.alphaTexture
        assert.same({ value = true, ifTrue = 0.5, ifFalse = 0 }, tex._alphaFromBoolean)
        assert.are.equal(1, tex:GetAlpha(), "put back")
        tex.SetAlphaFromBoolean = function(self, value, ifTrue, ifFalse)
            self._alpha = (value and ifTrue or ifFalse) / 255
        end
        run(session, s)
        assert.are.equal("G5: fail. 0..255: SetAlphaFromBoolean(true, 0.5, 0) gives alpha 0.002.", line(s, "G5"))
        tex.SetAlphaFromBoolean = false -- shadows the stub's method, as a client without it
        run(session, s)
        assert.are.equal("G5: not run. SetAlphaFromBoolean is missing.", line(s, "G5"))
    end)

    it("A9 plays an Alpha animation, reads the alpha after the wait, and classifies it", function()
        local cases = {
            { nil, "A9: fail. GetAlpha still reads 0.50 while it plays. Check by eye." },
            { 0.8, "A9: pass. It replaces: GetAlpha reads 0.80 while it plays." },
            { 0.4, "A9: pass. It multiplies: GetAlpha reads 0.40 while it plays." },
            { 0.1, "A9: fail. GetAlpha reads 0.10 while it plays." },
        }
        for _, case in ipairs(cases) do
            local session, ns = boot()
            local s = openTesting(ns).state
            local ctx = s.probeContext
            click(session, s.probeButton)
            assert.are.equal("A9: running. Waiting for the animation.", line(s, "A9"))
            assert.is_true(ctx.animFrame:IsShown())
            assert.is_true(ctx.animGroup:IsPlaying())
            local anim = ctx.animGroup:GetAnimations()
            assert.are.equal("Alpha", anim._kind)
            assert.are.equal(0.8, anim._from)
            assert.are.equal(0.8, anim._to)
            assert.are.equal(0.5, ctx.animTexture:GetAlpha())
            if case[1] then
                ctx.animTexture:SetAlpha(case[1]) -- what the playing animation shows
            end
            session:flush()
            assert.are.equal(case[2], line(s, "A9"))
            assert.is_false(ctx.animGroup:IsPlaying())
            assert.is_false(ctx.animFrame:IsShown())
            assert.are.equal(1, ctx.animTexture:GetAlpha())
            assert.same({}, session:errors())
        end
    end)

    it("leaving the page cancels A9's timer and marks it not run", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        local ctx = s.probeContext
        click(session, s.probeButton)
        local timer = ctx.a9Timer
        assert.is_not_nil(timer)
        ns.Window.Open("about")
        assert.is_true(timer:IsCancelled())
        assert.is_nil(ctx.a9Timer)
        assert.are.equal("A9: not run. The page closed before the probe finished.", line(s, "A9"))
        assert.is_false(ctx.animFrame:IsShown())
        assert.is_false(s.probeButton:IsDisabled())
        local before = line(s, "A9")
        session:flush()
        assert.are.equal(before, line(s, "A9"), "the cancelled timer never finishes")
        assert.same({}, session:errors())
    end)

    it("a second click while A9 waits starts nothing", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        click(session, s.probeButton)
        local timer = s.probeContext.a9Timer
        local group = s.probeContext.animGroup
        local plays = group._plays
        local chat = #session:chat()
        assert.is_true(s.probeButton:IsDisabled())
        -- Even with the button enabled again, a run while A9 waits is refused.
        s.probeButton:SetDisabled(false)
        click(session, s.probeButton)
        assert.are.equal(timer, s.probeContext.a9Timer)
        assert.are.equal(plays, group._plays)
        assert.are.equal(chat, #session:chat(), "nothing printed again")
        session:flush()
        assert.are.equal("fail", status(s, "A9"))
        assert.same({}, session:errors())
    end)

    it("a probe that throws prints not run with the error, and the others still run", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        s.probeContext.fontString.GetFont = function()
            error("boom")
        end
        run(session, s)
        assert.matches("^F1: not run%. The probe stopped with an error: .*boom", line(s, "F1"))
        assert.are.equal("pass", status(s, "A1"))
        assert.same({}, session:errors())
    end)
end)

-- The web look probes (web-look.md section 10.1, unit W8): W-P1 to W-P4 on samples shown on the
-- page. The stubs have no GetTextureSliceMargins, so specs give the ring texture one that reads
-- what SetTextureSliceMargins stored.

local WEB_IDS = { "W-P1", "W-P2", "W-P3", "W-P4" }

local function addSliceGetter(ctx)
    local ring = ctx.focusButton.vcl.box.ringTexture
    ring.GetTextureSliceMargins = function(self)
        local m = self._slice or { 0, 0, 0, 0 }
        return m[1], m[2], m[3], m[4]
    end
    -- The stubs do not size a texture from two anchor points: give it the size the game would.
    ring.GetWidth = function()
        return 120 + 2 * 3.75
    end
    return ring
end

describe("the Testing page's web look probes", function()
    it("lists W-P1 to W-P4 with their samples before a run", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        for _, id in ipairs(WEB_IDS) do
            assert.are.equal(1, (string.find(line(s, id), id .. ": ", 1, true)))
            assert.is_nil(status(s, id))
        end
        local ctx = s.webContext
        assert.same({ focused = true }, ctx.focusButton:GetProp("forceStates"))
        assert.are.equal(120, ctx.focusButton:GetWidth())
        assert.are.equal(32, ctx.focusButton:GetHeight())
        assert.are.equal("card", ctx.card:GetProp("variant"))
        -- The host radius prop reshapes the hover face too (Core/ButtonFace.lua), so no parts.
        assert.are.equal("full", ctx.pillButton:GetProp("radius"))
        assert.truthy(ctx.pillButton.vcl.face.hoverBox.pill)
        assert.is_false(s.webButton:IsDisabled())
        assert.are.equal("outline-neutral", s.webButton:GetProp("variant"))
        assert.same({}, session:errors())
    end)

    it("runs all four: W-P3 holds the press for 3 seconds, then releases it", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        local ctx = s.webContext
        addSliceGetter(ctx)
        local chat = #session:chat()
        click(session, s.webButton)
        assert.are.equal("pass", status(s, "W-P1"), line(s, "W-P1"))
        assert.matches("The ring sits 3%.75 units outside, slice 12%.", line(s, "W-P1"))
        assert.are.equal("pass", status(s, "W-P2"), line(s, "W-P2"))
        assert.matches("physical pixels", line(s, "W-P2"))
        assert.are.equal("running", status(s, "W-P3"))
        assert.are.equal("pass", status(s, "W-P4"), line(s, "W-P4"))
        -- W-P3 holds: the press scale plays with a long end delay, and the run button waits.
        local group = ctx.holdButton.vcl.face.pressGroup
        assert.is_true(group:IsPlaying())
        assert.is_true(s.webButton:IsDisabled())
        assert.is_not_nil(ctx.holdTimer)
        session:flush()
        assert.are.equal("pass", status(s, "W-P3"), line(s, "W-P3"))
        assert.is_false(group:IsPlaying(), "released")
        assert.is_false(s.webButton:IsDisabled())
        assert.are.equal(chat + 4, #session:chat())
        assert.same({}, session:errors())
    end)

    it("W-P2 passes at UI scale 0.64 (one pixel) and W-P3 fails when the hold ends early", function()
        local session, ns = boot()
        session.world.pixelsPerUnit = 0.64
        local s = openTesting(ns).state
        local ctx = s.webContext
        addSliceGetter(ctx)
        ctx.card:SetProps({ parts = { root = { bg = "$muted" } } }) -- repaint at the new scale
        click(session, s.webButton)
        assert.are.equal("pass", status(s, "W-P2"), line(s, "W-P2"))
        assert.matches(", 1 physical pixels,", line(s, "W-P2"))
        ctx.holdButton.vcl.face.pressGroup:Stop()
        session:flush()
        assert.are.equal("W-P3: fail. The scale stopped before 3 seconds.", line(s, "W-P3"))
        assert.same({}, session:errors())
    end)

    it("W-P1 is not run without GetTextureSliceMargins and fails without a ring", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        click(session, s.webButton)
        assert.are.equal("W-P1: not run. The ring's slice margins could not be read.", line(s, "W-P1"))
        session:flush()
        s.webContext.focusButton.vcl.box.ringTexture:Hide()
        click(session, s.webButton)
        assert.are.equal("fail", status(s, "W-P1"))
        session:flush()
        assert.same({}, session:errors())
    end)

    it("under reduced motion W-P3 and W-P4 are not run and nothing is pressed", function()
        local session, ns, VCL = boot()
        VCL.Animate.SetReducedMotion(true)
        local s = openTesting(ns).state
        click(session, s.webButton)
        assert.are.equal("not run", status(s, "W-P3"))
        assert.are.equal("not run", status(s, "W-P4"))
        assert.is_nil(s.webContext.holdTimer)
        assert.is_false(s.webButton:IsDisabled())
        assert.same({}, session:errors())
    end)

    it("leaving the page cancels W-P3, releases the button and marks it not run", function()
        local session, ns = boot()
        local s = openTesting(ns).state
        local ctx = s.webContext
        click(session, s.webButton)
        local timer = ctx.holdTimer
        local group = ctx.holdButton.vcl.face.pressGroup
        ns.Window.Open("about")
        assert.is_true(timer:IsCancelled())
        assert.is_nil(ctx.holdTimer)
        assert.is_false(group:IsPlaying())
        assert.are.equal("W-P3: not run. The page closed before the probe finished.", line(s, "W-P3"))
        assert.is_false(s.webButton:IsDisabled())
        assert.same({}, session:errors())
    end)
end)

describe("neutral actions on the developer pages", function()
    it("use outline-neutral on the Testing, Gradients and Animation pages", function()
        local session, ns, VCL = boot()
        local seen = {}
        local button = VCL.Button
        VCL.Button = function(parent, props)
            seen[#seen + 1] = props and props.variant
            return button(parent, props)
        end
        ns.Window.SetDeveloperMode(true)
        for _, id in ipairs({ "testing", "gradients", "animation" }) do
            ns.Window.Open(id)
        end
        session:flush()
        VCL.Button = button
        assert.is_true(#seen > 5)
        for _, variant in ipairs(seen) do
            assert.is_true(variant ~= "outline" and variant ~= "neutral", "a page still uses " .. tostring(variant))
        end
        assert.same({}, session:errors())
    end)
end)
