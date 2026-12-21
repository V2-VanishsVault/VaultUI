-- The Text component (since contract 0.7): sizes, tones, alignment, wrapping, disabled, secret
-- text and restyles. Since contract 0.8: gradient text (the `gradient` and `on` props), the
-- `heading` variant, GetPlainText and VCL.GradientText.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env, session.ns.VaultComponentsLib
end

local function color(ns, text, ref)
    local r, g, b, a = ns.Color.Resolve(ref, ns.Widget.Resolve(text).tokens)
    return { r, g, b, a }
end

-- A parent whose font strings record SetWordWrap and SetMaxLines (no-ops in the stub). The
-- methods are instance fields on that one font string, as section 2 of the build spec allows.
local function recordingParent(env)
    local parent = env.CreateFrame("Frame", nil, env.UIParent)
    local create = parent.CreateFontString
    parent.CreateFontString = function(self, ...)
        local fs = create(self, ...)
        fs.SetWordWrap = function(s, on)
            s._wordWrap = on
        end
        fs.SetMaxLines = function(s, n)
            s._maxLines = n
        end
        return fs
    end
    return parent
end

describe("Text", function()
    it("paints the defaults: base size, foreground, left, ARTWORK, one line", function()
        local session, VCL, env, ns = boot()
        local parent = recordingParent(env)
        local text = VCL.Text(parent, { text = "Accent" })
        assert.are.equal("FontString", text:GetObjectType())
        assert.are.equal("Accent", text:GetText())
        assert.are.equal(ns.Style.Tokens("Base").fontSize.base, select(2, text:GetFont()))
        assert.are.same(color(ns, text, "$foreground"), text._textColor)
        assert.are.equal("LEFT", text._justifyH)
        assert.are.equal("ARTWORK", (text:GetDrawLayer()))
        assert.is_false(text._wordWrap)
        assert.are.equal(1, text:GetAlpha())
        assert.are.same({}, session:errors())
    end)

    it("shows an empty string when text is nil", function()
        local _, VCL, env = boot()
        local text = VCL.Text(env.UIParent)
        assert.are.equal("", text:GetText())
    end)

    it("shows a value that is not a string or number through tostring", function()
        local session, VCL, env = boot()
        local text = VCL.Text(env.UIParent, { text = true })
        assert.are.equal("true", text:GetText())
        text:SetProps({ text = 42 })
        assert.are.equal(42, text:GetText())
        text:SetProps({ text = false })
        assert.are.equal("false", text:GetText())
        assert.are.same({}, session:errors())
    end)

    it("gives each size its token's font size", function()
        local _, VCL, env, ns = boot()
        local sizes = ns.Style.Tokens("Base").fontSize
        for _, name in ipairs({ "xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl" }) do
            local text = VCL.Text(env.UIParent, { text = "a", size = name })
            assert.are.equal(sizes[name], select(2, text:GetFont()), name)
        end
    end)

    it("colors each tone", function()
        local _, VCL, env, ns = boot()
        local tones = { default = "$foreground", muted = "$muted-foreground", destructive = "$destructive" }
        for tone, ref in pairs(tones) do
            local text = VCL.Text(env.UIParent, { text = "a", tone = tone })
            assert.are.same(color(ns, text, ref), text._textColor, tone)
        end
    end)

    it("aligns", function()
        local _, VCL, env = boot()
        assert.are.equal("CENTER", VCL.Text(env.UIParent, { align = "center" })._justifyH)
        assert.are.equal("RIGHT", VCL.Text(env.UIParent, { align = "right" })._justifyH)
        assert.are.equal("LEFT", VCL.Text(env.UIParent, { align = "left" })._justifyH)
    end)

    it("wraps at a width, and limits lines with maxLines", function()
        local _, VCL, env = boot()
        local parent = recordingParent(env)
        local wrapped = VCL.Text(parent, { text = "a long line", width = 120 })
        assert.are.equal(120, wrapped:GetWidth())
        assert.is_true(wrapped._wordWrap)
        assert.are.equal(0, wrapped._maxLines)
        local limited = VCL.Text(parent, { text = "a long line", width = 120, maxLines = 1 })
        assert.is_true(limited._wordWrap)
        assert.are.equal(1, limited._maxLines)
        limited:SetProps({ maxLines = 3 })
        assert.are.equal(3, limited._maxLines)
    end)

    it("dims while disabled and is opaque again when it ends", function()
        local _, VCL, env, ns = boot()
        local text = VCL.Text(env.UIParent, { text = "a", disabled = true })
        assert.is_true(text:HasState("disabled"))
        assert.are.equal(ns.Style.Tokens("Base").opacity.disabled, text:GetAlpha())
        text:SetProps({ disabled = false })
        assert.is_false(text:HasState("disabled"))
        assert.are.equal(1, text:GetAlpha())
    end)

    it("changes its text through SetProps", function()
        local _, VCL, env = boot()
        local text = VCL.Text(env.UIParent, { text = "one" })
        text:SetProps({ text = "two" })
        assert.are.equal("two", text:GetText())
        assert.are.equal("two", text:GetProp("text"))
    end)

    it("shows secret text without measuring it", function()
        local session, VCL, env = boot()
        local secret = Harness.secret("Arthas")
        local text = VCL.Text(env.UIParent, { text = secret, width = 100 })
        assert.are.equal(secret, text:GetText())
        text:SetProps({ size = "lg" })
        local other = Harness.secret("Jaina")
        text:SetProps({ text = other })
        assert.are.equal(other, text:GetText())
        assert.are.same({}, session:errors())
    end)

    it("keeps its text on a restyle and repaints after VCL.SetMode", function()
        local session, VCL, env, ns = boot()
        local text = VCL.Text(env.UIParent, { text = "keep" })
        text:SetText("set directly")
        VCL.SetMode(VCL.GetMode() == "dark" and "light" or "dark")
        session:flush()
        assert.are.equal("set directly", text:GetText())
        assert.are.same(color(ns, text, "$foreground"), text._textColor)
        VCL.RegisterStyle("Big", { components = { Text = { base = { text = { fontSize = "xl" } } } } })
        VCL.SetGlobalStyle("Big")
        session:flush()
        assert.are.equal("set directly", text:GetText())
    end)

    it("clears the template's shadow", function()
        local _, VCL, env = boot()
        local text = VCL.Text(env.UIParent, { text = "a" })
        assert.are.same({ 0, 0 }, { text:GetShadowOffset() })
        assert.are.equal(0, select(4, text:GetShadowColor()))
    end)

    it("uses the layer prop", function()
        local _, VCL, env = boot()
        local text = VCL.Text(env.UIParent, { layer = "OVERLAY" })
        assert.are.equal("OVERLAY", (text:GetDrawLayer()))
    end)

    it("reports wrong values", function()
        local session, VCL, env = boot()
        VCL.Text(env.UIParent, { size = "huge", tone = "loud" })
        local errors = table.concat(session:errors(), "\n")
        assert.matches("unknown size huge", errors)
        assert.matches("unknown tone loud", errors)
    end)

    it("shows a forced disabled without the state", function()
        local _, VCL, env, ns = boot()
        local text = VCL.Text(env.UIParent, { text = "a", forceStates = { disabled = true } })
        assert.is_false(text:HasState("disabled"))
        assert.are.equal(ns.Style.Tokens("Base").opacity.disabled, text:GetAlpha())
    end)
    describe("gradient", function()
        -- The escapes of a colored string, in order: { hex = "rrggbb", char = "a" }. Plain runs
        -- between escapes (spaces) are returned as { plain = " " }.
        local function escapes(text)
            local out, pos = {}, 1
            while pos <= #text do
                local s, e, hex, char = string.find(text, "^|cff(%x%x%x%x%x%x)(.-)|r", pos)
                if s then
                    out[#out + 1] = { hex = hex, char = char }
                    pos = e + 1
                else
                    out[#out + 1] = { plain = string.sub(text, pos, pos) }
                    pos = pos + 1
                end
            end
            return out
        end

        local function hexOf(ns, r, g, b)
            return string.sub(ns.Color.ToHex(r, g, b), 2)
        end

        local function hexFromRef(ns, ref, tokens)
            local r, g, b = ns.Color.Resolve(ref, tokens)
            return hexOf(ns, r, g, b)
        end

        local function rgbOf(hex)
            return tonumber(string.sub(hex, 1, 2), 16) / 255,
                tonumber(string.sub(hex, 3, 4), 16) / 255,
                tonumber(string.sub(hex, 5, 6), 16) / 255
        end

        local function darkBoot()
            local session, VCL, env, ns = boot()
            VCL.SetMode("dark")
            session:flush()
            return session, VCL, env, ns
        end

        it("colors each visible character with its own escape, first stop to last", function()
            local session, VCL, env, ns = darkBoot()
            local stops = { { 1, 0, 0 }, { 0, 0, 1 } }
            local text = VCL.Text(env.UIParent, { text = "abc", gradient = stops })
            local list = escapes(text:GetText())
            assert.are.equal(3, #list)
            assert.are.equal("a", list[1].char)
            assert.are.equal("c", list[3].char)
            assert.are.equal("ff0000", list[1].hex)
            assert.are.equal("0000ff", list[3].hex)
            local r, g, b = ns.Color.MixOKLCH(1, 0, 0, 0, 0, 1, 0.5)
            assert.are.equal(hexOf(ns, r, g, b), list[2].hex)
            assert.are.same({}, session:errors())
        end)

        it("spaces the stops evenly: with three stops, the middle character takes the middle one", function()
            local _, VCL, env = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "xyz", gradient = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } } })
            local list = escapes(text:GetText())
            assert.are.equal("ff0000", list[1].hex)
            assert.are.equal("00ff00", list[2].hex)
            assert.are.equal("0000ff", list[3].hex)
        end)

        it("leaves spaces plain and does not count them as steps", function()
            local _, VCL, env = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "a b", gradient = { { 1, 0, 0 }, { 0, 0, 1 } } })
            local list = escapes(text:GetText())
            assert.are.equal(3, #list)
            assert.are.equal("ff0000", list[1].hex)
            assert.are.same({ plain = " " }, list[2])
            assert.are.equal("0000ff", list[3].hex)
        end)

        it("never splits a multi-byte character and doubles a literal pipe", function()
            local _, VCL, env = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "\195\169|", gradient = { { 1, 0, 0 }, { 0, 0, 1 } } })
            local list = escapes(text:GetText())
            assert.are.equal(2, #list)
            assert.are.equal("\195\169", list[1].char)
            assert.are.equal("||", list[2].char)
        end)

        it("takes one color for every character from a single stop", function()
            local _, VCL, env = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "ab", gradient = { { 0, 1, 0 } } })
            local list = escapes(text:GetText())
            assert.are.equal("00ff00", list[1].hex)
            assert.are.equal("00ff00", list[2].hex)
        end)

        it("resolves color references against the widget's tokens", function()
            local _, VCL, env, ns = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "ab", gradient = { "$primary", "$secondary" } })
            local tokens = ns.Widget.Resolve(text).tokens
            local list = escapes(text:GetText())
            assert.are.equal(hexFromRef(ns, "$primary", tokens), list[1].hex)
            assert.are.equal(hexFromRef(ns, "$secondary", tokens), list[2].hex)
        end)

        it("keeps the stops on a dark background", function()
            local _, VCL, env, ns = darkBoot()
            local tokens = ns.Style.Tokens("Base")
            assert.is_true(ns.Color.Luminance(ns.Color.Resolve("$background", tokens)) < 0.5)
            -- Near-black on a dark background: low contrast, but the stop is kept.
            local text = VCL.Text(env.UIParent, { text = "ab", gradient = { { 0.1, 0.1, 0.1 }, { 0.1, 0.1, 0.1 } } })
            assert.are.equal("1a1a1a", escapes(text:GetText())[1].hex)
        end)

        it("darkens each stop under 3:1 on a light background until it reaches 3:1", function()
            local session, VCL, env, ns = boot()
            VCL.SetMode("light")
            session:flush()
            local tokens = ns.Style.Tokens("Base")
            local br, bg, bb = ns.Color.Resolve("$background", tokens)
            assert.is_true(ns.Color.Luminance(br, bg, bb) >= 0.5)
            -- Yellow is far under 3:1 on a light background; navy is far over it.
            local text = VCL.Text(env.UIParent, { text = "ab", gradient = { { 1, 1, 0 }, { 0, 0, 0.5 } } })
            local list = escapes(text:GetText())
            assert.are_not.equal("ffff00", list[1].hex)
            local r, g, b = rgbOf(list[1].hex)
            assert.is_true(ns.Color.Contrast(r, g, b, br, bg, bb) >= 3)
            -- Darkened in OKLCH lightness only: the hue stays yellow-ish.
            local _, _, hue = ns.Color.ToOKLCH(r, g, b)
            local _, _, yellowHue = ns.Color.ToOKLCH(1, 1, 0)
            assert.is_true(math.abs(hue - yellowHue) < 12)
            -- Not darker than it needs to be: one step (0.02 lightness) lighter is under 3:1.
            local L, C, H = ns.Color.ToOKLCH(r, g, b)
            local lr, lg, lb = ns.Color.FromOKLCHFit(L + 0.025, C, H)
            assert.is_true(ns.Color.Contrast(lr, lg, lb, br, bg, bb) < 3)
            assert.are.equal("000080", list[2].hex)
            assert.are.same({}, session:errors())
        end)

        it("measures contrast against the `on` background", function()
            local _, VCL, env, ns = darkBoot()
            -- Dark mode, but the text sits on white: the yellow stop is darkened.
            local text = VCL.Text(env.UIParent, { text = "a", gradient = { { 1, 1, 0 } }, on = { 1, 1, 1 } })
            local r, g, b = rgbOf(escapes(text:GetText())[1].hex)
            assert.is_true(ns.Color.Contrast(r, g, b, 1, 1, 1) >= 3)
            -- On a black background it is kept.
            text:SetProps({ on = { 0, 0, 0 } })
            assert.are.equal("ffff00", escapes(text:GetText())[1].hex)
        end)

        it("is rebuilt from the plain text on a mode change", function()
            local session, VCL, env, ns = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "Heading", gradient = { "$primary", "$tertiary" } })
            local darkFirst = escapes(text:GetText())[1].hex
            VCL.SetMode("light")
            session:flush()
            local tokens = ns.Widget.Resolve(text).tokens
            local list = escapes(text:GetText())
            assert.are.equal(7, #list)
            assert.are.equal("H", list[1].char)
            local r, g, b = rgbOf(list[1].hex)
            local br, bg, bb = ns.Color.Resolve("$background", tokens)
            assert.is_true(ns.Color.Contrast(r, g, b, br, bg, bb) >= 3)
            assert.are_not.equal(darkFirst, list[1].hex)
            VCL.SetMode("dark")
            session:flush()
            assert.are.equal(darkFirst, escapes(text:GetText())[1].hex)
            assert.are.same({}, session:errors())
        end)

        it("recolors new text from SetProps and keeps the plain text readable", function()
            local _, VCL, env = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "one", gradient = { { 1, 0, 0 }, { 0, 0, 1 } } })
            assert.are.equal("one", text:GetPlainText())
            assert.are.equal("one", text:GetProp("text"))
            text:SetProps({ text = "two words" })
            assert.are.equal("two words", text:GetPlainText())
            local list = escapes(text:GetText())
            assert.are.equal("t", list[1].char)
            assert.are.equal("ff0000", list[1].hex)
            assert.are.equal("0000ff", list[#list].hex)
            -- A number is colored as its digits; GetPlainText gives the string.
            text:SetProps({ text = 42 })
            assert.are.equal("42", text:GetPlainText())
            assert.are.equal(2, #escapes(text:GetText()))
        end)

        it("turns off with gradient = false and shows the plain text in the tone's color", function()
            local _, VCL, env, ns = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "abc", gradient = { { 1, 0, 0 }, { 0, 0, 1 } } })
            text:SetProps({ gradient = false })
            assert.are.equal("abc", text:GetText())
            assert.are.same(color(ns, text, "$foreground"), text._textColor)
        end)

        it("shows secret text plain, never colored or read", function()
            local session, VCL, env = darkBoot()
            local secret = Harness.secret("Arthas")
            local text = VCL.Text(env.UIParent, { text = secret, gradient = { "$primary", "$secondary" } })
            assert.are.equal(secret, text:GetText())
            assert.are.equal(secret, text:GetPlainText())
            VCL.SetMode("light")
            session:flush()
            assert.are.equal(secret, text:GetText())
            text:SetProps({ variant = "heading" })
            assert.are.equal(secret, text:GetText())
            assert.are.same({}, session:errors())
        end)

        it("shows the plain text when a stop does not resolve", function()
            local session, VCL, env = darkBoot()
            local text = VCL.Text(env.UIParent, { text = "abc", gradient = { "$primary", "$no-such-role" } })
            assert.are.equal("abc", text:GetText())
            assert.are.same({}, session:errors())
        end)

        it("reports a gradient that is not a list of color references", function()
            local session, VCL, env = darkBoot()
            VCL.Text(env.UIParent, { text = "a", gradient = "$primary" })
            VCL.Text(env.UIParent, { text = "a", gradient = {} })
            VCL.Text(env.UIParent, { text = "a", gradient = { 42 } })
            local errors = table.concat(session:errors(), "\n")
            local _, count = string.gsub(errors, "gradient must be", "")
            assert.are.equal(3, count)
        end)
    end)

    describe("heading variant", function()
        it("is size xl in the display font with the primary, secondary, tertiary gradient", function()
            local session, VCL, env, ns = boot()
            VCL.SetMode("dark")
            session:flush()
            local text = VCL.Text(env.UIParent, { text = "Buttons", variant = "heading", on = "$card" })
            local tokens = ns.Widget.Resolve(text).tokens
            local font, size = text:GetFont()
            local displayPath, scale = ns.Paint.ResolveFont("display", tokens)
            assert.are.equal(displayPath, font)
            assert.are.equal(ns.Style.Scale(tokens, "fontSize", "xl") * scale, size)
            local plain = text:GetPlainText()
            assert.are.equal("Buttons", plain)
            local first = string.match(text:GetText(), "^|cff(%x%x%x%x%x%x)B|r")
            local last = string.match(text:GetText(), "|cff(%x%x%x%x%x%x)s|r$")
            local function hex(ref)
                local r, g, b = ns.Color.Resolve(ref, tokens)
                return string.sub(ns.Color.ToHex(r, g, b), 2)
            end
            assert.are.equal(hex("$primary"), first)
            assert.are.equal(hex("$tertiary"), last)
            assert.are.same({}, session:errors())
        end)

        it("lets size, gradient and false override the variant's", function()
            local session, VCL, env, ns = boot()
            VCL.SetMode("dark")
            session:flush()
            local text = VCL.Text(env.UIParent, { text = "ab", variant = "heading", size = "2xl" })
            local tokens = ns.Widget.Resolve(text).tokens
            local _, scale = ns.Paint.ResolveFont("display", tokens)
            assert.are.equal(ns.Style.Scale(tokens, "fontSize", "2xl") * scale, select(2, text:GetFont()))
            text:SetProps({ gradient = { { 0, 1, 0 } } })
            assert.are.equal("00ff00", string.match(text:GetText(), "^|cff(%x+)a|r"))
            text:SetProps({ gradient = false })
            assert.are.equal("ab", text:GetText())
            assert.are.same({}, session:errors())
        end)

        it("keeps the default size base without a variant", function()
            local _, VCL, env, ns = boot()
            local text = VCL.Text(env.UIParent, { text = "a", variant = "default" })
            assert.are.equal(ns.Style.Tokens("Base").fontSize.base, select(2, text:GetFont()))
            assert.are.equal("a", text:GetText())
        end)

        it("reports an unknown variant", function()
            local session, VCL, env = boot()
            VCL.Text(env.UIParent, { variant = "banner" })
            assert.matches("unknown variant banner", table.concat(session:errors(), "\n"))
        end)
    end)

    describe("VCL.GradientText", function()
        it("returns the text colored along the stops, readable on the `on` background", function()
            local session, VCL, _, ns = boot()
            VCL.SetMode("dark")
            session:flush()
            local out = VCL.GradientText("ab", { { 1, 0, 0 }, { 0, 0, 1 } })
            assert.are.equal("|cffff0000a|r|cff0000ffb|r", out)
            local onWhite = VCL.GradientText("a", { { 1, 1, 0 } }, { on = { 1, 1, 1 } })
            local hex = string.match(onWhite, "^|cff(%x+)a|r$")
            local r = tonumber(string.sub(hex, 1, 2), 16) / 255
            local g = tonumber(string.sub(hex, 3, 4), 16) / 255
            local b = tonumber(string.sub(hex, 5, 6), 16) / 255
            assert.is_true(ns.Color.Contrast(r, g, b, 1, 1, 1) >= 3)
            assert.are.same({}, session:errors())
        end)

        it("reads escapes already in the text: one pipe stays one, colors give way, the rest pass", function()
            local session, VCL = boot()
            VCL.SetMode("dark")
            session:flush()
            local stops = { { 1, 0, 0 }, { 0, 0, 1 } }
            local red, blue = "|cffff0000", "|cff0000ff"
            -- An escaped pipe is one visible character, not two.
            local piped = VCL.GradientText("a||b", stops)
            assert.is_nil(string.find(piped, "||||", 1, true))
            local _, count = string.gsub(piped, "|c", "")
            assert.are.equal(3, count)
            assert.are.equal(red .. "a|r", string.sub(piped, 1, 13))
            -- An old color escape and its reset give way to the gradient.
            assert.are.equal(red .. "a|r" .. blue .. "b|r", VCL.GradientText("|cffffffffab|r", stops))
            assert.are.equal(red .. "a|r" .. blue .. "b|r", VCL.GradientText("|cnGREEN_FONT_COLOR:ab|r", stops))
            -- A line break, a texture, an atlas and a link pass through whole and do not count.
            assert.are.equal(red .. "a|r|n" .. blue .. "b|r", VCL.GradientText("a|nb", stops))
            local texture = "|TInterface\\Icons\\INV_Misc_QuestionMark:0|t"
            assert.are.equal(red .. "a|r" .. texture .. blue .. "b|r", VCL.GradientText("a" .. texture .. "b", stops))
            local atlas = "|A:raceicon-human-male:16:16|a"
            assert.are.equal(red .. "a|r" .. atlas .. blue .. "b|r", VCL.GradientText("a" .. atlas .. "b", stops))
            local link = "|Hitem:6948|h[Hearthstone]|h"
            assert.are.equal(red .. "a|r" .. link .. blue .. "b|r", VCL.GradientText("a" .. link .. "b", stops))
            assert.are.same({}, session:errors())
        end)

        it("never drops a byte that is not valid UTF-8", function()
            local session, VCL = boot()
            VCL.SetMode("dark")
            session:flush()
            local red = "|cffff0000"
            assert.are.equal(
                red .. "a|r" .. red .. "\200|r" .. red .. "b|r",
                VCL.GradientText("a\200b", { { 1, 0, 0 } })
            )
            assert.are.equal(red .. "\255|r", VCL.GradientText("\255", { { 1, 0, 0 } }))
            assert.are.equal(red .. "\192|r" .. red .. "x|r", VCL.GradientText("\192x", { { 1, 0, 0 } }))
            assert.are.same({}, session:errors())
        end)

        it("returns secret, empty and uncolorable text unchanged", function()
            local session, VCL = boot()
            local secret = Harness.secret("Jaina")
            assert.are.equal(secret, VCL.GradientText(secret, { "$primary" }))
            assert.are.equal("", VCL.GradientText("", { "$primary" }))
            assert.are.equal("abc", VCL.GradientText("abc", { "$no-such-role" }))
            assert.are.equal("abc", VCL.GradientText("abc", {}))
            assert.are.same({}, session:errors())
        end)
    end)
    -- The divider (since contract 0.8, the heading divider of 2026-12-19): a gradient Separator
    -- under the text, opt-in with `divider = true`, counted in the Text's measured height.
    describe("divider", function()
        local function gap(ns)
            return ns.Style.Tokens("Base").space["1"]
        end

        it("is off by default, also for headings, and Base names its gap", function()
            local session, VCL, env = boot()
            local heading = VCL.Text(env.UIParent, { text = "Colors", variant = "heading" })
            assert.is_nil(heading:GetDivider())
            assert.are.equal(12, heading:GetStringHeight())
            assert.are.same({ gap = "1" }, VCL.ResolveStyle("Base", "Text", {}).parts.divider)
            assert.are.same({}, session:errors())
        end)

        it("draws a gradient Separator under the text, as wide as the text's width", function()
            local session, VCL, env, ns = boot()
            local parent = env.CreateFrame("Frame", nil, env.UIParent)
            local heading = VCL.Text(parent, {
                text = "Colors",
                variant = "heading",
                width = 300,
                divider = true,
                on = "$card",
            })
            local divider = heading:GetDivider()
            assert.are.equal("Separator", divider.vcl.component)
            assert.are.equal(parent, divider.vcl.parent)
            assert.are.equal("gradient", divider:GetProp("variant"))
            assert.are.equal("horizontal", divider:GetProp("orientation"))
            assert.are.equal("$card", divider:GetProp("on"))
            assert.are.same({ 300, 2 }, { divider:GetWidth(), divider:GetHeight() })
            assert.are.same({ "TOPLEFT", heading, "BOTTOMLEFT", 0, -gap(ns) }, { divider:GetPoint(1) })
            assert.are.equal(1, divider:GetNumPoints())
            -- Stacks measure the text with GetStringHeight: the divider and its gap count.
            assert.are.equal(12 + gap(ns) + 2, heading:GetStringHeight())
            assert.is_true(divider:IsShown())
            assert.are.same({}, session:errors())
        end)

        it("takes dividerWidth first, then width, then the text's own width", function()
            local session, VCL, env = boot()
            local a = VCL.Text(env.UIParent, { text = "Colors", width = 300, dividerWidth = 652, divider = true })
            assert.are.equal(652, a:GetDivider():GetWidth())
            -- No width: the measured words (6 units a character in the stubs), again on a change.
            local b = VCL.Text(env.UIParent, { text = "Colors", divider = true })
            assert.are.equal(36, b:GetDivider():GetWidth())
            b:SetProps({ text = "Fonts and colors" })
            assert.are.equal(96, b:GetDivider():GetWidth())
            b:SetProps({ dividerWidth = 200 })
            assert.are.equal(200, b:GetDivider():GetWidth())
            -- Its surface defaults to the Text's: "$background".
            assert.are.equal("$background", b:GetDivider():GetProp("on"))
            assert.are.same({}, session:errors())
        end)

        it("shows and hides with the text, and turns off with divider = false", function()
            local session, VCL, env, ns = boot()
            local heading = VCL.Text(env.UIParent, { text = "Colors", variant = "heading", divider = true })
            local divider = heading:GetDivider()
            heading:Hide()
            assert.is_false(divider:IsShown())
            heading:Show()
            assert.is_true(divider:IsShown())
            heading:SetShown(false)
            assert.is_false(divider:IsShown())
            heading:SetShown(true)
            assert.is_true(divider:IsShown())
            heading:SetProps({ divider = false })
            assert.is_false(divider:IsShown())
            assert.are.equal(12, heading:GetStringHeight())
            heading:Show()
            assert.is_false(divider:IsShown())
            heading:SetProps({ divider = true, on = "$card" })
            assert.are.equal(divider, heading:GetDivider())
            assert.is_true(divider:IsShown())
            assert.are.equal("$card", divider:GetProp("on"))
            assert.are.equal(12 + gap(ns) + 2, heading:GetStringHeight())
            assert.are.same({}, session:errors())
        end)

        -- A restyle (UI scale, mode) paints every widget in no set order: the Text's height must
        -- count the divider's thickness as it is now, not as it was at the Text's last paint.
        it("measures the divider as it is now, even when it repaints after the text", function()
            local session, VCL, env, ns = boot()
            local heading = VCL.Text(env.UIParent, { text = "Colors", divider = true })
            heading:GetDivider():SetProps({ parts = { root = { thickness = { units = 4 } } } })
            assert.are.equal(12 + gap(ns) + 4, heading:GetStringHeight())
            assert.are.same({}, session:errors())
        end)

        it("passes its host to the divider and follows the mode", function()
            local session, VCL, env = boot()
            local heading = VCL.Text(env.UIParent, { text = "Colors", divider = true, host = "Test" })
            assert.are.equal("Test", heading:GetDivider():GetProp("host"))
            local before = heading:GetDivider().vcl.paint.gradientCanvas.model
            VCL.SetMode(VCL.GetMode() == "dark" and "light" or "dark")
            session:flush()
            assert.are_not.equal(before, heading:GetDivider().vcl.paint.gradientCanvas.model)
            assert.are.same({}, session:errors())
        end)

        it("reports a divider that is not a boolean and a dividerWidth that is not a number", function()
            local session, VCL, env = boot()
            VCL.Text(env.UIParent, { text = "a", divider = "yes" })
            assert.matches("divider must be true or false", session:errors()[1])
            VCL.Text(env.UIParent, { text = "a", divider = true, dividerWidth = "wide" })
            assert.matches("dividerWidth must be a number", session:errors()[2])
        end)

        it("never measures secret text for the divider", function()
            local session, VCL, env = boot()
            local text = VCL.Text(env.UIParent, { text = Harness.secret("Jaina"), divider = true })
            assert.are.equal(0, text:GetDivider():GetWidth())
            assert.are.same({}, session:errors())
        end)
    end)
end)
