-- The Surface component (since contract 0.7): variants, the shadow, parts, size and the mode.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env, session.ns.VaultComponentsLib
end

-- The color a reference resolves to with the widget's current tokens.
local function color(ns, frame, ref)
    local r, g, b, a = ns.Color.Resolve(ref, ns.Widget.Resolve(frame).tokens)
    return { r, g, b, a }
end

local function shadowShown(frame)
    local pieces = frame.vcl.box.shadow
    if not pieces then
        return false
    end
    for _, texture in pairs(pieces) do
        if not texture:IsShown() then
            return false
        end
    end
    return true
end

-- The color the fill shows: a framed part's inner fill, else its one fill.
local function fillColor(frame)
    local box = frame.vcl.box
    if box.innerOn then
        return box.inner._color
    end
    return box.fill._color
end

describe("Surface", function()
    it("is a rounded card with a DEFAULT frame in $border by default (contract 0.8)", function()
        local session, VCL, env, ns = boot()
        local surface = VCL.Surface(env.UIParent, { width = 200, height = 100 })
        assert.are.equal("Frame", surface:GetObjectType())
        local root = VCL.ResolveStyle("Base", "Surface", {}).parts.root
        assert.are.same(
            { "$card", "DEFAULT", "$border", "lg", true },
            { root.bg, root.frame.width, root.frame.color, root.radius, root.mask }
        )
        assert.is_nil(root.border)
        local box = surface.vcl.box
        -- Two fills: the frame color outside, the card fill inset by the frame's width.
        assert.are.same(color(ns, surface, "$border"), box.fill._color)
        assert.are.same(color(ns, surface, "$card"), box.inner._color)
        local width = ns.Paint.FrameWidth(surface, ns.Widget.Resolve(surface).tokens, "DEFAULT")
        assert.is_true(width > 0)
        assert.are.equal(width, box.frameWidth)
        local _, _, _, x, y = box.inner:GetPoint(1)
        assert.are.same({ width, -width }, { x, y })
        -- The square edges are hidden while the frame is drawn.
        assert.is_false(box.border.TOP:IsShown())
        assert.is_false(shadowShown(surface))
        assert.are.same({}, session:errors())
    end)

    it("paints each variant's fill", function()
        local _, VCL, env, ns = boot()
        local fills =
            { card = "$card", muted = "$muted", popover = "$popover", inset = "$background", window = "$background" }
        for variant, ref in pairs(fills) do
            local surface = VCL.Surface(env.UIParent, { variant = variant })
            assert.are.equal(ref, VCL.ResolveStyle("Base", "Surface", { variant = variant }).parts.root.bg)
            assert.are.same(color(ns, surface, ref), fillColor(surface), variant)
        end
    end)

    it("gives each variant its frame, radius and shadow (the web look)", function()
        local _, VCL = boot()
        local function root(variant)
            return VCL.ResolveStyle("Base", "Surface", { variant = variant }).parts.root
        end
        local want = {
            card = { "DEFAULT", "$border", "lg" },
            inset = { "DEFAULT", "$border", "lg" },
            popover = { "thin", "$popover-ring", "lg" },
            window = { "DEFAULT", "$border", "xl" },
        }
        for variant, values in pairs(want) do
            local r = root(variant)
            assert.are.same(values, { r.frame.width, r.frame.color, r.radius }, variant)
            assert.is_true(r.mask, variant)
        end
        assert.are.equal(false, root("muted").frame)
        assert.are.same({ preset = "surface" }, root("popover").shadow)
        assert.are.same({ preset = "floating" }, root("window").shadow)
        assert.is_nil(root("card").shadow)
        assert.is_nil(root("inset").shadow)
    end)

    it("draws no frame and no border on muted", function()
        local _, VCL, env, ns = boot()
        local surface = VCL.Surface(env.UIParent, { variant = "muted" })
        local box = surface.vcl.box
        assert.are.equal(0, box.frameWidth)
        assert.are.same(color(ns, surface, "$muted"), box.fill._color)
        for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
            assert.is_false(box.border[side]:IsShown())
        end
    end)

    it("draws the popover's frame one pixel wide", function()
        local _, VCL, env, ns = boot()
        env.PixelUtil.ConvertPixelsToUIForRegion = function(px)
            return px * 0.5
        end
        local popover = VCL.Surface(env.UIParent, { variant = "popover" })
        assert.are.equal(0.5, popover.vcl.box.frameWidth)
        assert.are.same(color(ns, popover, "$popover-ring"), popover.vcl.box.fill._color)
        -- DEFAULT is 1.5 units snapped to whole pixels: 3 pixels of half a unit.
        local card = VCL.Surface(env.UIParent)
        assert.are.equal(1.5, card.vcl.box.frameWidth)
    end)

    it("moves the border host prop onto the frame, and draws edges without a frame", function()
        local session, VCL, env, ns = boot()
        local thin = VCL.Surface(env.UIParent, { border = "thin" })
        assert.are.equal(ns.Paint.FrameWidth(thin, ns.Widget.Resolve(thin).tokens, "thin"), thin.vcl.box.frameWidth)
        assert.are.same(color(ns, thin, "$border"), thin.vcl.box.fill._color)
        assert.is_false(thin.vcl.box.border.TOP:IsShown())
        local colored = VCL.Surface(env.UIParent, { parts = { root = { border = { color = "$primary" } } } })
        assert.are.same(color(ns, colored, "$primary"), colored.vcl.box.fill._color)
        assert.is_true(colored.vcl.box.frameWidth > 0)
        -- The cached recipe is not changed by the move.
        assert.is_nil(VCL.ResolveStyle("Base", "Surface", {}).parts.root.border)
        local muted = VCL.Surface(env.UIParent, { variant = "muted", border = "thin" })
        assert.is_true(muted.vcl.box.border.TOP:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("shows the shadow pieces on popover and window only", function()
        local _, VCL, env = boot()
        for _, variant in ipairs({ "popover", "window" }) do
            local surface = VCL.Surface(env.UIParent, { variant = variant, width = 200, height = 100 })
            assert.is_true(shadowShown(surface), variant)
        end
        for _, variant in ipairs({ "card", "inset" }) do
            local surface = VCL.Surface(env.UIParent, { variant = variant, width = 200, height = 100 })
            assert.is_false(shadowShown(surface), variant)
        end
    end)

    it("takes a fill from parts (a swatch)", function()
        local _, VCL, env = boot()
        local surface = VCL.Surface(env.UIParent, { parts = { root = { bg = "#ff0000" } } })
        assert.are.same({ 1, 0, 0, 1 }, fillColor(surface))
    end)

    it("sizes itself from width and height, and leaves its size alone without them", function()
        local _, VCL, env = boot()
        local sized = VCL.Surface(env.UIParent, { width = 240, height = 120 })
        assert.are.same({ 240, 120 }, { sized:GetWidth(), sized:GetHeight() })
        sized:SetProps({ width = 300 })
        assert.are.same({ 300, 120 }, { sized:GetWidth(), sized:GetHeight() })
        local anchored = VCL.Surface(env.UIParent)
        assert.are.same({ 0, 0 }, { anchored:GetWidth(), anchored:GetHeight() })
    end)

    it("does not take the mouse", function()
        local _, VCL, env = boot()
        local surface = VCL.Surface(env.UIParent)
        assert.is_true(surface:IsMouseEnabled() ~= true)
    end)

    it("follows VCL.SetMode", function()
        local session, VCL, env, ns = boot()
        local surface = VCL.Surface(env.UIParent)
        local before = color(ns, surface, "$card")
        VCL.SetMode(VCL.GetMode() == "dark" and "light" or "dark")
        session:flush()
        local after = color(ns, surface, "$card")
        assert.are_not.same(before, after)
        assert.are.same(after, fillColor(surface))
    end)

    it("reports an unknown variant", function()
        local session, VCL, env = boot()
        VCL.Surface(env.UIParent, { variant = "glass" })
        assert.matches("unknown variant glass", session:errors()[1])
    end)

    it("shows forced states without errors", function()
        local session, VCL, env = boot()
        local surface = VCL.Surface(env.UIParent, { forceStates = { hover = true } })
        assert.is_false(surface:HasState("hover"))
        assert.are.same({}, session:errors())
    end)
end)
