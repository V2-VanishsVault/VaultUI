-- The Text component (since contract 0.7): sizes, tones, alignment, wrapping, disabled, secret
-- text and restyles.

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
end)
