-- Version, client seam, secrets, color conversion and references, commands and the combat queue.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib
end

describe("Version", function()
    it("registers with LibStub under its major and a minor derived from the version", function()
        local _, VCL, ns = boot()
        assert.are.equal("VaultComponentsLib-1.0", VCL.MAJOR)
        assert.are.equal(ns.LibStubMinor(VCL.VERSION), VCL.MINOR)
        assert.are.equal(1002003, ns.LibStubMinor("1.2.3"))
        assert.is_true(ns.LibStubMinor("0.10.0") > ns.LibStubMinor("0.9.999"))
    end)

    it("compares versions", function()
        local _, VCL, ns = boot()
        assert.are.equal(-1, ns.CompareVersions("0.9.0", "0.10.0"))
        assert.are.equal(0, ns.CompareVersions("1.2.3", "1.2.3"))
        assert.are.equal(1, ns.CompareVersions("2.0.0", "1.99.99"))
        assert.is_true(VCL.AtLeast("0.0.0"))
        assert.is_false(VCL.AtLeast("999.0.0"))
    end)
end)

describe("Client", function()
    it("recognises Forever by its project id, not by mainline", function()
        local _, VCL = boot()
        assert.is_true(VCL.Client.isForever)
        assert.are.equal(16001, VCL.Client.interface)
        assert.is_true(VCL.Client.Has("C_RestrictedActions.IsAddOnRestrictionActive"))
        assert.is_false(VCL.Client.Has("C_Nope.Missing"))
        assert.is_nil(VCL.Client.Get("C_Timer.Nope.Deeper"))
    end)
end)

describe("Secrets", function()
    it("detects secrets and never reads them", function()
        local _, VCL = boot()
        local secret = Harness.secret("Arthas")
        assert.is_true(VCL.Secrets.IsSecret(secret))
        assert.is_nil(VCL.Secrets.Plain(secret))
        assert.are.equal("?", VCL.Secrets.String(secret, "?"))
        assert.are.equal("name", VCL.Secrets.String("name", "?"))
        assert.are.equal(0, VCL.Secrets.Number(secret, 0))
        assert.is_false(VCL.Secrets.CanKey(secret))
        assert.is_false(VCL.Secrets.CanKey(0 / 0))
        assert.is_true(VCL.Secrets.CanKey("key"))
    end)

    it("shows a secret on a FontString but refuses to measure it", function()
        local session, VCL = boot()
        local fs = session.env.UIParent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        VCL.Secrets.ShowText(fs, Harness.secret("12345"))
        assert.is_false(VCL.Secrets.CanMeasure(fs))
        fs:SetText("plain")
        assert.is_true(VCL.Secrets.CanMeasure(fs))
    end)
end)

describe("Color", function()
    it("converts OKLCH to sRGB", function()
        local _, VCL = boot()
        local r, g, b = VCL.Color.FromOKLCH(1, 0, 0)
        assert.near(1, r, 0.001)
        assert.near(1, g, 0.001)
        assert.near(1, b, 0.001)
        r, g, b = VCL.Color.FromOKLCH(0, 0, 0)
        assert.near(0, r + g + b, 0.001)
        -- Pure sRGB red is oklch(0.628 0.2577 29.23).
        assert.are.equal("#ff0000", VCL.Color.ToHex(VCL.Color.FromOKLCH(0.62796, 0.25768, 29.2339)))
    end)

    it("clips each channel on its own, as V2 does, for colors outside sRGB", function()
        local _, VCL = boot()
        local r, g, b = VCL.Color.FromOKLCH(0.7, 0.4, 145)
        -- This green lies outside sRGB: red and blue go below 0 and clip to 0, green fits as it is.
        assert.are.equal(0, r)
        assert.are.equal(0, b)
        assert.near(0.8234, g, 0.0001)
        -- Clipping shifts the hue; fitting by chroma keeps it.
        local _, _, clippedHue = VCL.Color.ToOKLCH(r, g, b)
        local _, _, fittedHue = VCL.Color.ToOKLCH(VCL.Color.FromOKLCHFit(0.7, 0.4, 145))
        assert.is_true(math.abs(clippedHue - 145) > 1)
        assert.near(145, fittedHue, 0.1)
    end)

    it("keeps lightness and hue and lowers chroma when asked to fit", function()
        local _, VCL = boot()
        local C = VCL.Color.FitChroma(0.7, 0.4, 145)
        assert.is_true(C > 0.1 and C < 0.4)
        local r, g, b = VCL.Color.FromOKLCHFit(0.7, 0.4, 145)
        for _, channel in ipairs({ r, g, b }) do
            assert.is_true(channel >= 0 and channel <= 1)
        end
        local L, C2, H = VCL.Color.ToOKLCH(r, g, b)
        assert.near(0.7, L, 0.001)
        assert.near(C, C2, 0.001)
        assert.near(145, H, 0.1)
        -- A color that already fits keeps its chroma.
        assert.are.equal(0.05, VCL.Color.FitChroma(0.5, 0.05, 30))
    end)

    it("converts sRGB back to OKLCH, grays included", function()
        local _, VCL = boot()
        local L, C, H = VCL.Color.ToOKLCH(1, 0, 0)
        assert.near(0.62796, L, 0.0001)
        assert.near(0.25768, C, 0.0001)
        assert.near(29.2339, H, 0.01)
        -- Pure blue has a negative OKLab b, so its hue needs atan2's full circle.
        L, C, H = VCL.Color.ToOKLCH(0, 0, 1)
        assert.near(0.452, L, 0.001)
        assert.near(0.3132, C, 0.001)
        assert.near(264.05, H, 0.1)
        L, C, H = VCL.Color.ToOKLCH(1, 1, 1)
        assert.near(1, L, 0.000001)
        assert.are.same({ 0, 0 }, { C, H })
        L, C, H = VCL.Color.ToOKLCH(0, 0, 0)
        assert.are.same({ 0, 0, 0 }, { L, C, H })
        L, C = VCL.Color.ToOKLCH(0.5, 0.5, 0.5)
        assert.are.equal(0, C)
        assert.is_true(L == L, "lightness is a number, not NaN")
    end)

    it("measures WCAG luminance and contrast", function()
        local _, VCL = boot()
        assert.near(1, VCL.Color.Luminance(1, 1, 1), 0.000001)
        assert.near(0, VCL.Color.Luminance(0, 0, 0), 0.000001)
        assert.near(21, VCL.Color.Contrast(0, 0, 0, 1, 1, 1), 0.000001)
        assert.near(21, VCL.Color.Contrast(1, 1, 1, 0, 0, 0), 0.000001)
        assert.near(1, VCL.Color.Contrast(0.3, 0.6, 0.9, 0.3, 0.6, 0.9), 0.000001)
        -- #777777 on white is the classic just-failing pair: 4.48:1.
        local gray = 0x77 / 255
        assert.near(4.48, VCL.Color.Contrast(gray, gray, gray, 1, 1, 1), 0.005)
    end)

    it("parses hex", function()
        local _, VCL = boot()
        local r, g, b, a = VCL.Color.FromHex("#ff800080")
        assert.near(1, r, 0.001)
        assert.near(0.502, g, 0.001)
        assert.near(0, b, 0.001)
        assert.near(0.502, a, 0.001)
        assert.are.same({ 1, 1, 1, 1 }, { VCL.Color.FromHex("#fff") })
        assert.is_nil(VCL.Color.FromHex("fff"))
        assert.is_nil(VCL.Color.FromHex(42))
    end)

    it("resolves tokens, palette colors, alpha and chains", function()
        local _, VCL, ns = boot()
        local tokens = ns.Style.Tokens("Base")
        local r, g, b, a = VCL.Color.Resolve("$primary/50", tokens)
        local pr, pg, pb = VCL.Color.Resolve(tokens.color.primary, tokens)
        assert.are.same({ pr, pg, pb, 0.5 }, { r, g, b, a })
        local er, eg, eb = VCL.Palette.Get("azure-50")
        assert.are.same({ er, eg, eb, 1 }, { VCL.Color.Resolve("azure-50", tokens) })
        assert.are.same({ er, eg, eb, 0.8 }, { VCL.Color.Resolve("azure-50/80") })
        local nr, ng, nb = VCL.Palette.Get("neutral-05")
        assert.are.same({ nr, ng, nb, 1 }, { VCL.Color.Resolve("neutral-05") })
        local wr, wg, wb, wa = VCL.Color.Resolve("white")
        assert.near(3, wr + wg + wb, 0.000001)
        assert.are.equal(1, wa)
        assert.are.same({ 0, 0, 0, 1 }, { VCL.Color.Resolve("black", tokens) })
        assert.are.same({ 0, 0, 0, 0 }, { VCL.Color.Resolve("transparent", tokens) })
        assert.are.same({ 0.1, 0.2, 0.3, 1 }, { VCL.Color.Resolve({ 0.1, 0.2, 0.3 }) })
        -- A loop of $tokens ends instead of recursing forever.
        assert.is_nil(VCL.Color.Resolve("$a", { color = { a = "$b", b = "$a" } }))
    end)

    it("resolves bad references to nil", function()
        local _, VCL, ns = boot()
        local tokens = ns.Style.Tokens("Base")
        for _, ref in ipairs({
            "azure-5", -- steps are always two digits
            "azure-100",
            "azure-52",
            "azure-00",
            "Azure-50",
            "azure50",
            "nope-50",
            "zinc-950", -- the old Tailwind names are gone
            "amber-400",
            "white-50",
            "azure-50/",
            "azure-50/x",
            "#12345",
            "#ggg",
            "$nope",
            "$",
            "",
        }) do
            assert.is_nil(VCL.Color.Resolve(ref, tokens), ref)
            assert.is_nil(VCL.Color.Resolve(ref), ref .. " without tokens")
        end
        assert.is_nil(VCL.Color.Resolve(42, tokens))
        assert.is_nil(VCL.Color.Resolve(nil, tokens))
        assert.is_nil(VCL.Color.Resolve(true, tokens))
    end)
end)

describe("Commands", function()
    it("registers owner-prefixed commands once and runs them with args", function()
        local session, VCL = boot()
        local got
        assert.is_true(VCL.RegisterCommand("test.open", {
            run = function(args, widget, details)
                got = { args.page, widget, details }
            end,
        }))
        assert.is_false(VCL.RegisterCommand("test.open", { run = function() end }))
        assert.is_true(VCL.HasCommand("test.open"))
        assert.is_true(VCL.RunCommand("test.open", { page = "bags" }, "w", "d"))
        assert.are.same({ "bags", "w", "d" }, got)
        assert.are.equal(1, #session:errors())
    end)

    it("refuses ids without an owner prefix and code strings as behaviour", function()
        local _, VCL, ns = boot()
        assert.has_error(function()
            VCL.RegisterCommand("NoOwner", { run = function() end })
        end, "owner.name")
        assert.has_error(function()
            VCL.RegisterCommand("test.x", { run = "print(1)" })
        end, "def.run")
        local kind, reason = ns.Commands.Kind("ToggleAllBags()")
        assert.is_nil(kind)
        assert.matches("cannot be a string", reason)
        assert.are.equal("function", ns.Commands.Kind(function() end))
        assert.are.equal("command", ns.Commands.Kind({ command = "test.x", args = {} }))
        assert.is_nil((ns.Commands.Kind({ command = "test.x", args = "no" })))
    end)

    it("reports an error in a command instead of raising it", function()
        local session, VCL = boot()
        VCL.RegisterCommand("test.boom", {
            run = function()
                error("boom")
            end,
        })
        assert.is_false(VCL.RunCommand("test.boom"))
        assert.matches("boom", session:errors()[1])
    end)
end)

describe("Combat queue", function()
    it("runs at once out of combat", function()
        local _, VCL = boot()
        local ran = 0
        assert.is_true(VCL.AfterCombat(function()
            ran = ran + 1
        end))
        assert.are.equal(1, ran)
    end)

    it("waits for combat to end, keeps order and lets a key replace an earlier call", function()
        local session, VCL = boot()
        local log = {}
        session:setCombat(true)
        VCL.AfterCombat(function()
            log[#log + 1] = "first"
        end)
        VCL.AfterCombat(function()
            log[#log + 1] = "layout v1"
        end, "layout")
        VCL.AfterCombat(function()
            log[#log + 1] = "layout v2"
        end, "layout")
        assert.are.same({}, log)
        session:setCombat(false)
        assert.are.same({ "first", "layout v2" }, log)
    end)

    it("waits for restrictions to end", function()
        local session, VCL, ns = boot()
        local ran = false
        session.world.restrictions[1] = true -- Encounter
        assert.is_false(VCL.AfterRestrictions(function()
            ran = true
        end))
        assert.are.same({ 0, 1 }, { ns.Combat.Pending() })
        session.world.restrictions[1] = nil
        session:fire("ADDON_RESTRICTION_STATE_CHANGED", 1, 0)
        -- Never inside the event: the call runs one frame later.
        assert.is_false(ran)
        session:flush()
        assert.is_true(ran)
        assert.are.same({ 0, 0 }, { ns.Combat.Pending() })
    end)

    it("runs a call queued under two restrictions only a frame after the second one ends", function()
        local session, VCL = boot()
        local ran, during = 0, nil
        session:setRestriction(1, true) -- Encounter
        session:setRestriction(3, true) -- PvPMatch
        assert.is_false(VCL.AfterRestrictions(function()
            ran = ran + 1
        end))
        -- While the first one's end is dispatched, the client's check reads false: nothing runs.
        local probe = session.env.CreateFrame("Frame")
        probe:RegisterEvent("ADDON_RESTRICTION_STATE_CHANGED")
        probe:SetScript("OnEvent", function()
            during = VCL.IsRestricted()
        end)
        session:setRestriction(1, false)
        assert.is_false(during)
        assert.are.equal(0, ran)
        -- A frame later the second one is still on.
        session:flush()
        assert.are.equal(0, ran)
        assert.is_true(VCL.IsRestricted())
        session:setRestriction(3, false)
        assert.are.equal(0, ran)
        session:flush()
        assert.are.equal(1, ran)
        session:flush()
        assert.are.equal(1, ran)
    end)

    it("runs the restriction queue a frame after combat ends, after the combat queue", function()
        local session, VCL = boot()
        local log = {}
        session:setCombat(true)
        VCL.AfterRestrictions(function()
            log[#log + 1] = "restrictions"
        end)
        VCL.AfterCombat(function()
            log[#log + 1] = "combat"
        end)
        session:setCombat(false)
        assert.are.same({ "combat" }, log)
        session:flush()
        assert.are.same({ "combat", "restrictions" }, log)
    end)

    it("IsRestricted: in combat, under a restriction, not with only Chat", function()
        local session, VCL = boot()
        assert.is_false(VCL.IsRestricted())
        session:setCombat(true)
        assert.is_true(VCL.IsRestricted())
        session:setCombat(false)
        assert.is_false(VCL.IsRestricted())
        session:setRestriction(2, true) -- ChallengeMode
        assert.is_true(VCL.IsRestricted())
        session:setRestriction(2, false)
        session:setRestriction(5, true) -- Chat
        assert.is_false(VCL.IsRestricted())
    end)

    it("ignores the Chat restriction", function()
        local session, _, ns = boot()
        session.world.restrictions[5] = true
        assert.is_false(ns.Combat.Restricted())
    end)

    it("keeps running the queue when one job errors", function()
        local session, VCL = boot()
        local ran = false
        session:setCombat(true)
        VCL.AfterCombat(function()
            error("bad job")
        end)
        VCL.AfterCombat(function()
            ran = true
        end)
        session:setCombat(false)
        assert.is_true(ran)
        assert.matches("bad job", session:errors()[1])
    end)
end)
