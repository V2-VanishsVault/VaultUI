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

    -- The glow variant (since contract 0.8): a crisp core line in $primary plus a soft halo drawn
    -- with the 'edge-glow' texture on both sides. The halo is decoration only.
    describe("glow variant", function()
        local function points(region)
            local out = {}
            for i = 1, region:GetNumPoints() do
                out[i] = { region:GetPoint(i) }
            end
            return out
        end

        it("keeps the default variant as it was, with no halo", function()
            local _, VCL, env = boot()
            local separator = VCL.Separator(env.UIParent, { length = 100 })
            assert.is_nil(separator.vcl.halo)
            local recipe = VCL.ResolveStyle("Base", "Separator", { variant = "default" }).parts
            assert.are.same({ bg = "$border", thickness = "DEFAULT" }, recipe.root)
            assert.is_nil(recipe.halo)
        end)

        it("draws a $primary core as thick as the default and a halo spread 6 units each side", function()
            local session, VCL, env, ns = boot()
            local plain = VCL.Separator(env.UIParent, { length = 200 })
            local separator = VCL.Separator(env.UIParent, { variant = "glow", length = 200 })
            separator:SetPoint("TOP", env.UIParent, "TOP", 0, -40)
            local parts = VCL.ResolveStyle("Base", "Separator", { variant = "glow" }).parts
            assert.are.same({ "$primary", "DEFAULT" }, { parts.root.bg, parts.root.thickness })
            assert.are.same({ "edge-glow", "2" }, { parts.halo.texture, parts.halo.spread })
            -- The core keeps the default's size and the caller's one anchor.
            assert.are.same({ plain:GetWidth(), plain:GetHeight() }, { separator:GetWidth(), separator:GetHeight() })
            assert.are.equal(1, separator:GetNumPoints())
            assert.are.same(color(ns, separator, "$primary"), separator._color)
            local halo = separator.vcl.halo
            assert.are.equal("Texture", halo:GetObjectType())
            assert.are.equal(ns.Textures.Path("edge-glow"), halo:GetTexture())
            local r, g, b = ns.Color.Resolve("$primary", ns.Widget.Resolve(separator).tokens)
            local hr, hg, hb = halo:GetVertexColor()
            assert.are.same({ r, g, b }, { hr, hg, hb })
            -- Horizontal: the texture's glowing x axis turned to run across the line.
            assert.are.same({ 0, 0, 1, 0, 0, 1, 1, 1 }, halo._texCoord)
            assert.are.same({
                { "TOPLEFT", separator, "TOPLEFT", 0, 6 },
                { "BOTTOMRIGHT", separator, "BOTTOMRIGHT", 0, -6 },
            }, points(halo))
            -- Under the core, on its layer.
            assert.are.same({ "BORDER", -1 }, { halo:GetDrawLayer() })
            assert.is_true(halo:IsShown())
            assert.are.same({}, session:errors())
        end)

        it("turns the halo along a vertical line", function()
            local _, VCL, env = boot()
            local separator = VCL.Separator(env.UIParent, { variant = "glow", orientation = "vertical", length = 80 })
            assert.are.same({ 2, 80 }, { separator:GetWidth(), separator:GetHeight() })
            local halo = separator.vcl.halo
            assert.are.same({ 0, 1, 0, 1 }, halo._texCoord)
            assert.are.same({
                { "TOPLEFT", separator, "TOPLEFT", -6, 0 },
                { "BOTTOMRIGHT", separator, "BOTTOMRIGHT", 6, 0 },
            }, points(halo))
        end)

        it("adds light in dark mode and blends in light mode, unless the recipe names a blend", function()
            local session, VCL, env = boot()
            VCL.SetMode("dark")
            session:flush()
            local separator = VCL.Separator(env.UIParent, { variant = "glow", length = 50 })
            assert.are.equal("ADD", separator.vcl.halo:GetBlendMode())
            VCL.SetMode("light")
            session:flush()
            assert.are.equal("BLEND", separator.vcl.halo:GetBlendMode())
            local named = VCL.Separator(env.UIParent, { variant = "glow", parts = { halo = { blend = "ADD" } } })
            assert.are.equal("ADD", named.vcl.halo:GetBlendMode())
        end)

        it("takes the halo's color, spread and alpha from the recipe, and the root's opacity", function()
            local _, VCL, env, ns = boot()
            local separator = VCL.Separator(env.UIParent, {
                variant = "glow",
                length = 50,
                parts = { root = { opacity = 0.5 }, halo = { color = "$destructive", spread = 3, alpha = 0.4 } },
            })
            local halo = separator.vcl.halo
            local r, g, b = ns.Color.Resolve("$destructive", ns.Widget.Resolve(separator).tokens)
            local hr, hg, hb = halo:GetVertexColor()
            assert.are.same({ r, g, b }, { hr, hg, hb })
            assert.are.same({ "TOPLEFT", separator, "TOPLEFT", 0, 3 }, { halo:GetPoint(1) })
            assert.are.equal(0.5, separator:GetAlpha())
            assert.are.equal(0.2, halo:GetAlpha())
        end)

        it("shows and hides with the line, and goes when the variant does", function()
            local session, VCL, env = boot()
            local separator = VCL.Separator(env.UIParent, { variant = "glow", length = 50 })
            local halo = separator.vcl.halo
            separator:Hide()
            assert.is_false(halo:IsShown())
            separator:Show()
            assert.is_true(halo:IsShown())
            separator:SetShown(false)
            assert.is_false(halo:IsShown())
            separator:SetShown(true)
            separator:SetProps({ parts = { root = { thickness = "none" } } })
            assert.is_false(separator:IsShown())
            assert.is_false(halo:IsShown())
            separator:SetProps({ parts = { root = { thickness = "DEFAULT" } } })
            assert.is_true(halo:IsShown())
            separator:SetProps({ layer = "ARTWORK" })
            assert.are.same({ "ARTWORK", -1 }, { halo:GetDrawLayer() })
            separator:SetProps({ variant = "default" })
            assert.is_true(separator:IsShown())
            assert.is_false(halo:IsShown())
            separator:Show()
            assert.is_false(halo:IsShown())
            assert.are.same({}, session:errors())
        end)

        it("makes one halo, however often it is restyled", function()
            local session, VCL, env = boot()
            local parent = env.CreateFrame("Frame", nil, env.UIParent)
            local create, made = parent.CreateTexture, 0
            parent.CreateTexture = function(self, ...)
                made = made + 1
                return create(self, ...)
            end
            local separator = VCL.Separator(parent, { variant = "glow", length = 50 })
            local halo = separator.vcl.halo
            assert.are.equal(2, made)
            for _ = 1, 3 do
                VCL.SetMode(VCL.GetMode() == "dark" and "light" or "dark")
                session:flush()
                separator:SetProps({ length = 60 })
                separator:SetProps({ parts = { root = { thickness = "none" } } })
                separator:SetProps({ parts = { root = { thickness = "DEFAULT" } } })
                separator:SetProps({ variant = "default" })
                separator:SetProps({ variant = "glow" })
            end
            assert.are.equal(2, made)
            assert.are.equal(halo, separator.vcl.halo)
            assert.is_true(halo:IsShown())
            assert.are.same({}, session:errors())
        end)

        it("grows a halo when a default line becomes a glow line, and keeps a caller's Hide", function()
            local session, VCL, env = boot()
            local separator = VCL.Separator(env.UIParent, { length = 50 })
            separator:Hide()
            separator:SetProps({ variant = "glow" })
            local halo = separator.vcl.halo
            assert.is_false(halo:IsShown())
            separator:Show()
            assert.is_true(halo:IsShown())
            separator:SetShown(false)
            assert.is_false(halo:IsShown())
            assert.are.same({}, session:errors())
        end)

        it("turns the halo when the orientation changes", function()
            local _, VCL, env = boot()
            local separator = VCL.Separator(env.UIParent, { variant = "glow", length = 50 })
            separator:SetProps({ orientation = "vertical" })
            local halo = separator.vcl.halo
            assert.are.same({ 0, 1, 0, 1 }, halo._texCoord)
            assert.are.same({ "TOPLEFT", separator, "TOPLEFT", -6, 0 }, { halo:GetPoint(1) })
            separator:SetProps({ orientation = "horizontal" })
            assert.are.same({ 0, 0, 1, 0, 0, 1, 1, 1 }, halo._texCoord)
            assert.are.same({ "TOPLEFT", separator, "TOPLEFT", 0, 6 }, { halo:GetPoint(1) })
        end)

        it("keeps a halo color's own alpha", function()
            local _, VCL, env = boot()
            local separator = VCL.Separator(env.UIParent, {
                variant = "glow",
                length = 50,
                parts = { halo = { color = "$primary/50" } },
            })
            local _, _, _, a = separator.vcl.halo:GetVertexColor()
            assert.are.equal(0.5, a)
        end)

        it("reports an unknown variant", function()
            local session, VCL, env = boot()
            VCL.Separator(env.UIParent, { variant = "neon" })
            assert.matches("unknown variant neon", session:errors()[1])
        end)
    end)

    it("reports an unknown orientation", function()
        local session, VCL, env = boot()
        VCL.Separator(env.UIParent, { orientation = "diagonal" })
        assert.matches("unknown orientation diagonal", session:errors()[1])
    end)
    -- The gradient variant (since contract 0.8, the heading divider of 2026-12-19): the line drawn
    -- with a multi-stop gradient along its length, from the recipe's root `stops` or the `stops`
    -- prop, through the gradient canvas (Core/Gradient.lua). No halo. In light mode the end stops
    -- take the color of the surface under the line (the `on` prop, default "$background").
    describe("gradient variant", function()
        local function rgb(ns, separator, ref)
            local r, g, b = ns.Color.Resolve(ref, ns.Widget.Resolve(separator).tokens)
            return { r, g, b }
        end

        -- Each canvas piece's two colors as { { r, g, b }, { r, g, b } }.
        local function pieces(separator)
            local canvas = separator.vcl.paint.gradientCanvas
            local out = {}
            for i = 1, canvas.used do
                local g = canvas.pieces[i]._gradient
                out[i] = { { g[2][1], g[2][2], g[2][3] }, { g[3][1], g[3][2], g[3][3] } }
            end
            return out
        end

        local function near(expected, actual)
            for i = 1, #expected do
                for c = 1, 3 do
                    if math.abs(expected[i][c] - actual[i][c]) > 1e-9 then
                        return false
                    end
                end
            end
            return true
        end

        it("names the heading divider's stops, 2 units thick and no halo, in Base", function()
            local _, VCL = boot()
            local parts = VCL.ResolveStyle("Base", "Separator", { variant = "gradient" }).parts
            assert.are.same({
                { "#000000", 0 },
                { "$primary", 0.06 },
                { "$secondary", 0.5 },
                { "$tertiary", 0.94 },
                { "#000000", 1 },
            }, parts.root.stops)
            assert.are.same({ units = 2 }, parts.root.thickness)
            assert.are.equal("on", parts.root.lightEnds)
            assert.is_nil(parts.halo)
        end)

        it("draws black, $primary, $secondary, $tertiary, black along a horizontal line in dark mode", function()
            local session, VCL, env, ns = boot()
            VCL.SetMode("dark")
            session:flush()
            local separator = VCL.Separator(env.UIParent, { variant = "gradient", length = 200 })
            assert.are.same({ 200, 2 }, { separator:GetWidth(), separator:GetHeight() })
            assert.is_nil(separator.vcl.halo)
            local canvas = separator.vcl.paint.gradientCanvas
            assert.are.equal(90, canvas.model.angle)
            assert.are.same({ 0, 0.06, 0.5, 0.94, 1 }, {
                canvas.model.stops[1][5],
                canvas.model.stops[2][5],
                canvas.model.stops[3][5],
                canvas.model.stops[4][5],
                canvas.model.stops[5][5],
            })
            local black = { 0, 0, 0 }
            local p, s, t =
                rgb(ns, separator, "$primary"), rgb(ns, separator, "$secondary"), rgb(ns, separator, "$tertiary")
            local got = pieces(separator)
            assert.are.equal(4, #got)
            assert.is_true(near({ black, p }, got[1]))
            assert.is_true(near({ p, s }, got[2]))
            assert.is_true(near({ s, t }, got[3]))
            assert.is_true(near({ t, black }, got[4]))
            -- The pieces sit on the parent above the line, which shows nothing of its own.
            assert.are.equal(env.UIParent, canvas.frame)
            assert.are.equal(0, separator._vertex[4])
            assert.are.same({}, session:errors())
        end)

        it("runs top to bottom along a vertical line", function()
            local session, VCL, env = boot()
            local separator =
                VCL.Separator(env.UIParent, { variant = "gradient", orientation = "vertical", length = 80 })
            assert.are.same({ 2, 80 }, { separator:GetWidth(), separator:GetHeight() })
            assert.are.equal(180, separator.vcl.paint.gradientCanvas.model.angle)
            assert.are.equal(4, separator.vcl.paint.gradientCanvas.used)
            assert.are.same({}, session:errors())
        end)

        it("fades to the surface under it in light mode: $background, or the `on` color", function()
            local session, VCL, env, ns = boot()
            VCL.SetMode("light")
            session:flush()
            local plain = VCL.Separator(env.UIParent, { variant = "gradient", length = 100 })
            local onCard = VCL.Separator(env.UIParent, { variant = "gradient", length = 100, on = "$card" })
            local bg, card = rgb(ns, plain, "$background"), rgb(ns, onCard, "$card")
            local a, b = pieces(plain), pieces(onCard)
            assert.is_true(near({ bg }, a[1]))
            assert.is_true(near({ bg }, { a[4][2] }))
            assert.is_true(near({ card }, b[1]))
            assert.is_true(near({ card }, { b[4][2] }))
            assert.is_true(near({ rgb(ns, plain, "$primary") }, { a[1][2] }))
            -- Back in dark mode the ends are black again, on any surface.
            VCL.SetMode("dark")
            session:flush()
            assert.is_true(near({ { 0, 0, 0 } }, pieces(onCard)[1]))
            assert.are.same({}, session:errors())
        end)

        it("takes a caller's stops, { color, position } or { color =, position = }", function()
            local session, VCL, env, ns = boot()
            VCL.SetMode("dark")
            session:flush()
            local separator = VCL.Separator(env.UIParent, {
                variant = "gradient",
                length = 120,
                stops = { { "$destructive", 0 }, { color = "$primary", position = 0.25 }, { "#ffffff", 1 } },
            })
            local got = pieces(separator)
            assert.are.equal(2, #got)
            local d, p = rgb(ns, separator, "$destructive"), rgb(ns, separator, "$primary")
            -- The ends are a caller's colors in dark mode.
            assert.is_true(near({ d, p }, got[1]))
            assert.is_true(near({ p, { 1, 1, 1 } }, got[2]))
            assert.are.equal(0.25, separator.vcl.paint.gradientCanvas.model.stops[2][5])
            -- Two stops at 0 and 1 are one SetGradient on the line itself: no canvas pieces.
            separator:SetProps({ stops = { { "#000000", 0 }, { "#ffffff", 1 } } })
            assert.are.equal(0, separator.vcl.paint.gradientCanvas.used)
            assert.are.same({ "HORIZONTAL", { 0, 0, 0, 1 }, { 1, 1, 1, 1 } }, separator._gradient)
            assert.are.same({}, session:errors())
        end)

        it("shows and hides its pieces with the line, and drops them when the variant changes", function()
            local session, VCL, env, ns = boot()
            local separator = VCL.Separator(env.UIParent, { variant = "gradient", length = 100 })
            local canvas = separator.vcl.paint.gradientCanvas
            local function shown()
                local out = {}
                for i = 1, canvas.used do
                    out[i] = canvas.pieces[i]:IsShown()
                end
                return out
            end
            assert.are.same({ true, true, true, true }, shown())
            separator:Hide()
            assert.are.same({ false, false, false, false }, shown())
            separator:Show()
            assert.are.same({ true, true, true, true }, shown())
            separator:SetShown(false)
            assert.are.same({ false, false, false, false }, shown())
            separator:SetShown(true)
            separator:SetProps({ parts = { root = { thickness = "none" } } })
            assert.are.same({ false, false, false, false }, shown())
            separator:SetProps({ parts = { root = { thickness = { units = 2 } } } })
            assert.are.same({ true, true, true, true }, shown())
            -- A resize lays the pieces out again; a hidden line keeps them hidden.
            separator:Hide()
            separator:SetProps({ length = 150 })
            session:script(canvas.sizer, "OnSizeChanged", 150, 2)
            for i = 1, #canvas.pieces do
                assert.is_false(canvas.pieces[i]:IsShown())
            end
            separator:Show()
            separator:SetProps({ variant = "default" })
            assert.are.equal(0, canvas.used)
            for i = 1, #canvas.pieces do
                assert.is_false(canvas.pieces[i]:IsShown())
            end
            local r, g, b, a = ns.Color.Resolve("$border", ns.Widget.Resolve(separator).tokens)
            assert.are.same({ r, g, b, a }, separator._color)
            assert.is_nil(separator._gradient)
            assert.are.same({}, session:errors())
        end)

        -- A line anchored at both ends has no size at its first paint (the game lays it out later):
        -- the canvas draws only when its OnSizeChanged runs. Those pieces must still hide with
        -- the line, take its opacity, and the stand-in under them must not show through.
        it("keeps pieces drawn by a later layout in step with the line", function()
            local session, VCL, env = boot()
            local separator = VCL.Separator(env.UIParent, {
                variant = "gradient",
                parts = { root = { opacity = 0.5 } },
            })
            separator:SetPoint("LEFT", env.UIParent, "LEFT")
            separator:SetPoint("RIGHT", env.UIParent, "RIGHT")
            local canvas = separator.vcl.paint.gradientCanvas
            assert.are.equal(0, canvas.used)
            -- The game lays the line out: it gets its width and the canvas draws.
            separator:SetWidth(300)
            session:script(canvas.sizer, "OnSizeChanged", 300, 2)
            assert.are.equal(4, canvas.used)
            for i = 1, canvas.used do
                assert.are.equal(0.5, canvas.pieces[i]:GetAlpha())
            end
            -- The two-color stand-in under the pieces shows nothing once they draw.
            assert.are.equal(0, separator._vertex[4])
            separator:Hide()
            for i = 1, canvas.used do
                assert.is_false(canvas.pieces[i]:IsShown())
            end
            separator:Show()
            for i = 1, canvas.used do
                assert.is_true(canvas.pieces[i]:IsShown())
            end
            assert.are.same({}, session:errors())
        end)

        it("reports stops that are not a list of { color, position }", function()
            local session, VCL, env = boot()
            VCL.Separator(env.UIParent, { variant = "gradient", stops = "red" })
            assert.matches("stops must be a list", session:errors()[1])
            VCL.Separator(env.UIParent, { variant = "gradient", stops = { { "$primary", "half" } } })
            assert.matches("stops must be a list", session:errors()[2])
        end)

        it("is a known variant", function()
            local session, VCL, env = boot()
            VCL.Separator(env.UIParent, { variant = "gradient" })
            assert.are.same({}, session:errors())
        end)
    end)
end)
