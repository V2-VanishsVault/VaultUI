-- The Separator component (since contract 0.7): orientation, length, thickness and the mode.
-- Since contract 0.8 the thickness is Paint.FrameWidth's: Base's "DEFAULT" is 1.5 units snapped to
-- whole physical pixels. The stubs have one pixel per unit, so it is 2 here.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env, session.ns.VaultComponentsLib
end

local function color(ns, separator, ref)
    local r, g, b, a = ns.Color.Resolve(ref, ns.Widget.Resolve(separator).tokens)
    return { r, g, b, a }
end

describe("Separator", function()
    it("is a horizontal texture as thick as a frame, in the border color, by default", function()
        local session, VCL, env, ns = boot()
        local separator = VCL.Separator(env.UIParent)
        assert.are.equal("Texture", separator:GetObjectType())
        local root = VCL.ResolveStyle("Base", "Separator", {}).parts.root
        assert.are.same({ "$border", "DEFAULT" }, { root.bg, root.thickness })
        local frame = ns.Paint.FrameWidth(separator, ns.Widget.Resolve(separator).tokens, "DEFAULT")
        assert.are.equal(2, frame)
        assert.are.equal(frame, separator:GetHeight())
        assert.are.equal("BORDER", (separator:GetDrawLayer()))
        assert.are.same(color(ns, separator, "$border"), separator._color)
        assert.are.same({}, session:errors())
    end)

    it("is as wide as a frame when vertical", function()
        local _, VCL, env = boot()
        local separator = VCL.Separator(env.UIParent, { orientation = "vertical", length = 80 })
        assert.are.same({ 2, 80 }, { separator:GetWidth(), separator:GetHeight() })
    end)

    it("takes its length as width when horizontal", function()
        local _, VCL, env = boot()
        local separator = VCL.Separator(env.UIParent, { length = 200 })
        assert.are.same({ 200, 2 }, { separator:GetWidth(), separator:GetHeight() })
        separator:SetProps({ length = 150 })
        assert.are.equal(150, separator:GetWidth())
    end)

    it("measures its thickness with Paint.FrameWidth", function()
        local _, VCL, env = boot()
        -- A number token value is physical pixels; "thin" is one.
        local thin = VCL.Separator(env.UIParent, { parts = { root = { thickness = "thin" } } })
        assert.are.equal(1, thin:GetHeight())
        local px = VCL.Separator(env.UIParent, { parts = { root = { thickness = 3 } } })
        assert.are.equal(3, px:GetHeight())
        -- Half a unit per pixel: DEFAULT (1.5 units) is 3 pixels, thick (2.25 units) 5 pixels,
        -- thin one pixel.
        env.PixelUtil.ConvertPixelsToUIForRegion = function(n)
            return n * 0.5
        end
        local scaled = VCL.Separator(env.UIParent, { orientation = "vertical" })
        assert.are.equal(1.5, scaled:GetWidth())
        local thick = VCL.Separator(env.UIParent, { parts = { root = { thickness = "thick" } } })
        assert.are.equal(2.5, thick:GetHeight())
        local hair = VCL.Separator(env.UIParent, { parts = { root = { thickness = "thin" } } })
        assert.are.equal(0.5, hair:GetHeight())
        -- Two pixels per unit: DEFAULT is 3 pixels, never rounded to 0.
        env.PixelUtil.ConvertPixelsToUIForRegion = function(n)
            return n * 2
        end
        local coarse = VCL.Separator(env.UIParent)
        assert.are.equal(2, coarse:GetHeight())
    end)

    it("hides at thickness none and shows again, keeping a caller's own Hide", function()
        local session, VCL, env = boot()
        local separator = VCL.Separator(env.UIParent, { parts = { root = { thickness = "none" } } })
        assert.is_false(separator:IsShown())
        separator:SetProps({ parts = { root = { thickness = "DEFAULT" } } })
        assert.is_true(separator:IsShown())
        separator:Hide()
        separator:SetProps({ length = 40 })
        assert.is_false(separator:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("uses the layer prop", function()
        local _, VCL, env = boot()
        local separator = VCL.Separator(env.UIParent, { layer = "ARTWORK" })
        assert.are.equal("ARTWORK", (separator:GetDrawLayer()))
    end)

    it("follows VCL.SetMode", function()
        local session, VCL, env, ns = boot()
        local separator = VCL.Separator(env.UIParent)
        local before = color(ns, separator, "$border")
        VCL.SetMode(VCL.GetMode() == "dark" and "light" or "dark")
        session:flush()
        local after = color(ns, separator, "$border")
        assert.are_not.same(before, after)
        assert.are.same(after, separator._color)
    end)

    it("reports an unknown orientation", function()
        local session, VCL, env = boot()
        VCL.Separator(env.UIParent, { orientation = "diagonal" })
        assert.matches("unknown orientation diagonal", session:errors()[1])
    end)
end)
