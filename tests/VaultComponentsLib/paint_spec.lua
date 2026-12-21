-- Textures, layers, masks, gradients and shadows: Core/Textures.lua and the box painter in
-- Core/Paint.lua, against the stubs (which record every texture call).

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local ns = session.ns.VaultComponentsLib
    return session, session.env.LibStub("VaultComponentsLib-1.0"), ns, session.env
end

local function newBox(env, ns)
    local frame = env.CreateFrame("Frame", nil, env.UIParent)
    frame:SetSize(100, 40)
    return ns.Paint.Box(frame), frame
end

-- Counts calls of one method on one texture, still calling the stub.
local function countCalls(texture, method)
    local counter = { n = 0 }
    local original = texture[method]
    texture[method] = function(...)
        counter.n = counter.n + 1
        return original(...)
    end
    return counter
end

describe("the library's textures", function()
    it("lists every generated texture with a path under Media/Textures", function()
        local _, _, ns = boot()
        for _, name in ipairs({ "white", "gloss", "bevel-highlight", "bevel-shade", "inner-shadow" }) do
            assert.is_true(ns.Textures.Info(name) ~= nil, name)
            assert.are.equal(
                "Interface\\AddOns\\VaultComponentsLib\\Media\\Textures\\" .. name .. ".tga",
                ns.Textures.Path(name)
            )
        end
        for _, name in ipairs({ "soft-radial", "soft-shadow", "noise", "stripes", "round-6", "round-full" }) do
            assert.is_true(ns.Textures.Info(name) ~= nil, name)
        end
        assert.is_nil(ns.Textures.Path("nope"))
    end)

    it("registers non-mask textures with LibSharedMedia as Vault <Title>", function()
        local session, VCL = boot()
        local lsm = session.env.LibStub("LibSharedMedia-3.0")
        local path = "Interface\\AddOns\\VaultComponentsLib\\Media\\Textures\\gloss.tga"
        assert.are.equal(path, lsm:Fetch("statusbar", "Vault Gloss", true))
        assert.are.equal(path, VCL.Media.Fetch("background", "Vault Gloss"))
        assert.is_true(lsm:Fetch("background", "Vault Bevel Highlight", true) ~= nil)
        assert.is_nil(lsm:Fetch("statusbar", "Vault Bevel Highlight", true))
        assert.is_nil(lsm:Fetch("background", "Vault Round 6", true))
    end)

    it("resolves recipe texture names: ours, an LSM key, a path, or nothing", function()
        local session, _, ns = boot()
        local lsm = session.env.LibStub("LibSharedMedia-3.0")
        lsm:Register("statusbar", "Other Smooth", "Interface\\AddOns\\Other\\smooth.tga")
        assert.are.equal(ns.Textures.Path("noise"), ns.Textures.Resolve("noise"))
        assert.are.equal("Interface\\AddOns\\Other\\smooth.tga", ns.Textures.Resolve("Other Smooth"))
        assert.are.equal("Interface\\Buttons\\X", ns.Textures.Resolve("Interface\\Buttons\\X"))
        assert.is_nil(ns.Textures.Resolve("Nothing By This Name"))
    end)

    it("picks the nearest rounded texture for a radius", function()
        local _, _, ns = boot()
        assert.are.equal("round-6", ns.Textures.Round(6))
        assert.are.equal("round-8", ns.Textures.Round(8))
        assert.are.equal("round-10", ns.Textures.Round(10))
        assert.are.equal("round-12", ns.Textures.Round(12))
        -- Halfway between two textures takes the smaller one.
        assert.are.equal("round-10", ns.Textures.Round(11))
        assert.are.equal("round-12", ns.Textures.Round(11.5))
        assert.are.equal("round-full", ns.Textures.Round(9999))
        assert.is_nil(ns.Textures.Round(0))
        assert.is_nil(ns.Textures.Round(nil))
    end)
end)

describe("Paint: layers", function()
    it("draws layers above the fill, tinted and blended, in sublevel order", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, {
            bg = "$primary",
            layers = {
                { texture = "gloss", blend = "ADD", alpha = 0.25 },
                { texture = "bevel-shade" },
                { texture = "noise", tile = true, alpha = "disabled", color = "azure-65" },
            },
        }, tokens)
        local gloss, shade, noise = box.layers[1], box.layers[2], box.layers[3]
        assert.are.equal(ns.Textures.Path("gloss"), gloss._texture)
        assert.are.equal("ADD", gloss._blend)
        assert.are.equal(0.25, gloss:GetAlpha())
        assert.are.same({ "BACKGROUND", 1 }, { gloss._layer, gloss._subLevel })
        assert.are.same({ 1, 1, 1, 1 }, gloss._vertex)
        -- A shade texture defaults to BLEND tinted black, with its nine-slice margins.
        assert.are.equal("BLEND", shade._blend)
        assert.are.same({ 0, 0, 0, 1 }, shade._vertex)
        assert.are.same({ 8, 8, 8, 8 }, shade._slice)
        assert.are.equal(2, shade._subLevel)
        -- Tiling sets REPEAT wrap and both tile flags; alpha accepts an opacity token.
        assert.are.same({ "REPEAT", "REPEAT" }, noise._wrap)
        assert.is_true(noise._tileH and noise._tileV)
        assert.are.equal(tokens.opacity.disabled, noise:GetAlpha())
        local r, g, b =
            ns.Palette.colors["azure-65"][1], ns.Palette.colors["azure-65"][2], ns.Palette.colors["azure-65"][3]
        assert.are.same({ r, g, b, 1 }, noise._vertex)
    end)

    it("keeps a shade texture's own gray for MOD (white tint)", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        ns.Paint.ApplyBox(box, { layers = { { texture = "bevel-shade", blend = "MOD" } } }, ns.Style.Tokens("Base"))
        assert.are.same({ 1, 1, 1, 1 }, box.layers[1]._vertex)
        assert.are.equal("MOD", box.layers[1]._blend)
    end)

    it("insets a layer by a space token or per side", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { layers = { { texture = "white", inset = "1" }, { inset = { 1, 2, 3, -4 } } } }, tokens)
        local s = tokens.space["1"]
        assert.are.same({ "TOPLEFT", frame, "TOPLEFT", s, -s }, box.layers[1]._points[1])
        assert.are.same({ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -s, s }, box.layers[1]._points[2])
        assert.are.same({ "TOPLEFT", frame, "TOPLEFT", 1, -2 }, box.layers[2]._points[1])
        assert.are.same({ "BOTTOMRIGHT", frame, "BOTTOMRIGHT", -3, -4 }, box.layers[2]._points[2])
        -- No texture: plain white, ready for a tint or a gradient.
        assert.are.equal("Interface\\Buttons\\WHITE8X8", box.layers[2]._texture)
    end)

    it("skips unchanged layers, hides extra ones and reuses textures", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local layers = { { texture = "gloss" }, { texture = "noise" } }
        ns.Paint.ApplyBox(box, { layers = layers }, tokens)
        local first = box.layers[1]
        local calls = countCalls(first, "SetTexture")
        ns.Paint.ApplyBox(box, { layers = layers }, tokens)
        assert.are.equal(0, calls.n)
        ns.Paint.ApplyBox(box, { layers = { layers[2] } }, tokens)
        assert.are.equal(1, calls.n)
        assert.are.equal(first, box.layers[1])
        assert.is_false(box.layers[2]:IsShown())
        assert.are.equal(2, #box.layers)
    end)

    it("resets slice, rotation and desaturation when a layer's next spec drops them", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { layers = { { texture = "gloss", slice = 4, rotation = 1, desaturate = 1 } } }, tokens)
        local layer = box.layers[1]
        assert.are.same({ 4, 4, 4, 4 }, layer._slice)
        assert.are.same({ 1, 1 }, { layer._rotation, layer._desaturation })
        ns.Paint.ApplyBox(box, { layers = { { texture = "gloss" } } }, tokens)
        assert.are.same({ 0, 0, 0, 0 }, layer._slice)
        assert.are.same({ 0, 0 }, { layer._rotation, layer._desaturation })
    end)

    it("sets a fill's color once for the same reference and tokens", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local calls = countCalls(box.fill, "SetColorTexture")
        ns.Paint.ApplyBox(box, { bg = "$card" }, tokens)
        ns.Paint.ApplyBox(box, { bg = "$card" }, tokens)
        assert.are.equal(1, calls.n)
        ns.Paint.ApplyBox(box, { bg = "$primary" }, tokens)
        assert.are.equal(2, calls.n)
    end)

    it("hides a layer whose texture name resolves to nothing", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        ns.Paint.ApplyBox(box, { layers = { { texture = "No Such Texture" } } }, ns.Style.Tokens("Base"))
        assert.is_false(box.layers[1]:IsShown())
    end)
end)

describe("Paint: gradients", function()
    it("fills with a two-color gradient and goes back to a color", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local gradient = { orientation = "HORIZONTAL", from = "azure-40", to = "violet-60/50" }
        ns.Paint.ApplyBox(box, { bg = "$primary", gradient = gradient }, tokens)
        local fill = box.fill
        assert.are.equal("Interface\\Buttons\\WHITE8X8", fill._texture)
        local a = ns.Palette.colors["azure-40"]
        local v = ns.Palette.colors["violet-60"]
        assert.are.same({ "HORIZONTAL", { a[1], a[2], a[3], 1 }, { v[1], v[2], v[3], 0.5 } }, fill._gradient)
        local calls = countCalls(fill, "SetGradient")
        ns.Paint.ApplyBox(box, { bg = "$primary", gradient = gradient }, tokens)
        assert.are.equal(0, calls.n)
        ns.Paint.ApplyBox(box, { bg = "$primary" }, tokens)
        assert.is_nil(fill._gradient)
        assert.are.same({ 1, 1, 1, 1 }, fill._vertex)
        assert.is_true(fill._color ~= nil)
    end)

    it("draws a gradient on a layer", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { layers = { { gradient = { from = "black/0", to = "black/60" } } } }, tokens)
        assert.are.equal("VERTICAL", box.layers[1]._gradient[1])
        assert.are.equal(0.6, box.layers[1]._gradient[3][4])
    end)
end)

describe("Paint: masks", function()
    it("masks the fill and layers with the radius's rounded texture, sliced", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, {
            bg = "$card",
            radius = "md",
            mask = true,
            layers = { { texture = "gloss" }, { texture = "noise", masked = false } },
        }, tokens)
        local mask = box.mask
        assert.are.equal("MaskTexture", mask:GetObjectType())
        local name = ns.Textures.Round(tokens.radius.md)
        assert.are.equal(ns.Textures.Path(name), mask._texture)
        local m = ns.Textures.Info(name).slice
        assert.are.same({ m, m, m, m }, mask._slice)
        assert.are.same({ "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE" }, mask._wrap)
        assert.are.equal(1, box.fill:GetNumMaskTextures())
        assert.are.equal(1, box.layers[1]:GetNumMaskTextures())
        assert.are.equal(0, box.layers[2]:GetNumMaskTextures())
        -- Turning the mask off removes it; the border edges are never masked.
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "md", layers = { { texture = "gloss" } } }, tokens)
        assert.are.equal(0, box.fill:GetNumMaskTextures())
        assert.are.equal(0, box.layers[1]:GetNumMaskTextures())
        assert.is_nil(box.border.TOP._masks)
    end)

    it("takes a radius token or number of its own", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        ns.Paint.ApplyBox(box, { mask = 12 }, ns.Style.Tokens("Base"))
        assert.are.equal(ns.Textures.Path("round-12"), box.mask._texture)
        ns.Paint.ApplyBox(box, { mask = "none" }, ns.Style.Tokens("Base"))
        assert.are.equal(0, box.fill:GetNumMaskTextures())
    end)
end)

-- A cap's texture, wraps, anchors and size, for comparing with what a pill should get.
local function cap(mask)
    local points = {}
    for i, p in ipairs(mask._points or {}) do
        points[i] = p[1]
    end
    return {
        texture = mask._texture,
        wrap = mask._wrap,
        slice = mask._slice,
        points = points,
        width = mask._width,
        height = mask._height,
    }
end

local function pathOf(ns, name)
    return ns.Textures.Path(name)
end

describe("Paint: pills (radius full, ADR-0041)", function()
    it("clips a wide box with two caps half its height deep, never a stretched circle", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        frame:SetSize(36, 20)
        ns.Paint.ApplyBox(box, {
            bg = "$muted",
            radius = "full",
            mask = true,
            layers = { { texture = "gloss" }, { texture = "noise", masked = false } },
        }, ns.Style.Tokens("Base"))
        assert.is_nil(box.mask, "no sliced round-full mask")
        local a, b = box.pill[1], box.pill[2]
        assert.are.same({
            texture = pathOf(ns, "pill-left"),
            wrap = { "CLAMP", "CLAMPTOBLACKADDITIVE" },
            points = { "TOPLEFT", "BOTTOMLEFT" },
            width = 10,
        }, cap(a))
        assert.are.same({
            texture = pathOf(ns, "pill-right"),
            wrap = { "CLAMP", "CLAMPTOBLACKADDITIVE" },
            points = { "TOPRIGHT", "BOTTOMRIGHT" },
            width = 10,
        }, cap(b))
        -- Both caps clip the fill and the masked layer; the unmasked layer and the border stay out.
        assert.are.same({ a, b }, box.fill._masks)
        assert.are.same({ a, b }, box.layers[1]._masks)
        assert.are.equal(0, box.layers[2]:GetNumMaskTextures())
        assert.is_nil(box.border.TOP._masks)
    end)

    it("gives a square box two caps that meet in the middle: a circle", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        frame:SetSize(16, 16)
        ns.Paint.ApplyBox(box, { bg = "$muted", mask = "full" }, ns.Style.Tokens("Base"))
        assert.are.same({ 8, 8 }, { box.pill[1]._width, box.pill[2]._width })
        assert.are.equal(2, box.fill:GetNumMaskTextures())
    end)

    it("uses the top and bottom caps on a tall box, half its width deep", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        frame:SetSize(6, 120)
        ns.Paint.ApplyBox(box, { bg = "$border", radius = "full", mask = true }, ns.Style.Tokens("Base"))
        assert.are.same({
            texture = pathOf(ns, "pill-top"),
            wrap = { "CLAMPTOBLACKADDITIVE", "CLAMP" },
            points = { "TOPLEFT", "TOPRIGHT" },
            height = 3,
        }, cap(box.pill[1]))
        assert.are.same({
            texture = pathOf(ns, "pill-bottom"),
            wrap = { "CLAMPTOBLACKADDITIVE", "CLAMP" },
            points = { "BOTTOMLEFT", "BOTTOMRIGHT" },
            height = 3,
        }, cap(box.pill[2]))
    end)

    it("follows the frame's size, and turns from wide to tall", function()
        local session, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        frame:SetSize(36, 20)
        ns.Paint.ApplyBox(box, { bg = "$muted", mask = "full" }, ns.Style.Tokens("Base"))
        frame:SetSize(200, 4)
        session:script(box.sizer, "OnSizeChanged", 200, 4)
        assert.are.same({ 2, 2 }, { box.pill[1]._width, box.pill[2]._width })
        frame:SetSize(8, 90)
        session:script(box.sizer, "OnSizeChanged", 8, 90)
        assert.are.equal(pathOf(ns, "pill-top"), box.pill[1]._texture)
        assert.are.same({ 4, 4 }, { box.pill[1]._height, box.pill[2]._height })
    end)

    it("lays the caps out once the size is known, when painted before layout", function()
        local session, _, ns, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        local box = ns.Paint.Box(frame)
        ns.Paint.ApplyBox(box, { bg = "$muted", mask = "full" }, ns.Style.Tokens("Base"))
        assert.are.equal(2, box.fill:GetNumMaskTextures())
        frame:SetSize(28, 16)
        session:script(box.sizer, "OnSizeChanged", 28, 16)
        assert.are.equal(pathOf(ns, "pill-left"), box.pill[1]._texture)
        assert.are.same({ 8, 8 }, { box.pill[1]._width, box.pill[2]._width })
    end)

    it("swaps between the caps and a sliced mask, leaving no mask behind", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { bg = "$muted", mask = "full", layers = { { texture = "gloss" } } }, tokens)
        ns.Paint.ApplyBox(box, { bg = "$muted", mask = "md", layers = { { texture = "gloss" } } }, tokens)
        assert.are.same({ box.mask }, box.fill._masks)
        assert.are.same({ box.mask }, box.layers[1]._masks)
        ns.Paint.ApplyBox(box, { bg = "$muted", mask = "full", layers = { { texture = "gloss" } } }, tokens)
        assert.are.same({ box.pill[1], box.pill[2] }, box.fill._masks)
        ns.Paint.ApplyBox(box, { bg = "$muted", layers = { { texture = "gloss" } } }, tokens)
        assert.are.equal(0, box.fill:GetNumMaskTextures())
        assert.are.equal(0, box.layers[1]:GetNumMaskTextures())
    end)

    it("clips gradient pieces with both caps and the frame's rectangle", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        ns.Paint.ApplyBox(
            box,
            { bg = "$muted", mask = "full", gradient = "synthwave/black-hole" },
            ns.Style.Tokens("Base")
        )
        local canvas = box.gradientCanvas
        assert.is_true(ns.Gradient.PieceCount(canvas) > 0)
        local piece = canvas.pieces[1]
        assert.are.equal(3, piece:GetNumMaskTextures())
        assert.are.equal(box.pill[1], piece._masks[1])
        assert.are.equal(box.pill[2], piece._masks[2])
        assert.are.equal(canvas.rect, piece._masks[3])
    end)
end)

describe("Paint: shadows", function()
    it("draws a token shadow as eight soft-shadow pieces around the frame", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { bg = "$card", shadow = { preset = "surface" } }, tokens)
        local token = tokens.shadow.surface
        local pieces = box.shadow
        local count = 0
        for _, texture in pairs(pieces) do
            count = count + 1
            assert.are.equal(ns.Textures.Path("soft-shadow"), texture._texture)
            assert.are.same({ "BACKGROUND", -8 }, { texture._layer, texture._subLevel })
            assert.are.same({ ns.Color.Resolve(token.color, tokens) }, texture._vertex)
            assert.is_true(texture:IsShown())
        end
        assert.are.equal(8, count)
        local tl = pieces.TOPLEFT
        assert.are.same({ 2 * token.blur, 2 * token.blur }, { tl:GetSize() })
        -- CSS offsetY is down; WoW's y is up.
        local s = token.spread
        local reach = s + token.blur
        assert.are.same({ "TOPLEFT", frame, "TOPLEFT", -reach + token.offsetX, reach - token.offsetY }, tl._points[1])
        assert.are.same({ 0, 0.5, 0, 0.5 }, tl._texCoord)
        assert.are.same({ 0.5, 0.5, 0, 0.5 }, pieces.TOP._texCoord)
    end)

    it("overrides token fields, skips unchanged paints and hides when removed", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local spec = { preset = "floating", blur = 4, spread = 2, offsetY = 0, color = "black/50" }
        ns.Paint.ApplyBox(box, { shadow = spec }, tokens)
        local tl = box.shadow.TOPLEFT
        assert.are.same({ 8, 8 }, { tl:GetSize() })
        assert.are.same({ "TOPLEFT", frame, "TOPLEFT", -6 + tokens.shadow.floating.offsetX, 6 }, tl._points[1])
        assert.are.same({ 0, 0, 0, 0.5 }, tl._vertex)
        local calls = countCalls(tl, "SetSize")
        ns.Paint.ApplyBox(box, { shadow = spec }, tokens)
        assert.are.equal(0, calls.n)
        ns.Paint.ApplyBox(box, { shadow = false }, tokens)
        assert.is_false(tl:IsShown())
    end)

    it("shrinks the corners on a frame smaller than 2 * blur, so they meet and never overlap", function()
        local session, _, ns, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        frame:SetSize(100, 10)
        local box = ns.Paint.Box(frame)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { shadow = { blur = 8, spread = 0, offsetY = 0 } }, tokens)
        local tl, bl = box.shadow.TOPLEFT, box.shadow.BOTTOMLEFT
        -- Wide enough: 8 outside and 8 inside. Too short: 8 outside, 5 (half of 10) inside.
        assert.are.same({ 16, 13 }, { tl:GetSize() })
        assert.are.same({ 0, 0.5, 0, 0.25 + 0.25 * 5 / 8 }, tl._texCoord)
        assert.are.same({ 0, 0.5, 1 - (0.25 + 0.25 * 5 / 8), 1 }, bl._texCoord)
        -- The top corner's inner edge (y = 8 - 13 = -5 below the top) meets the bottom one's
        -- (y = -10 - 8 + 13 = -5): the side edges between them have no height.
        local top = tl._points[1][5] - 13
        local bottom = -10 + bl._points[1][5] + 13
        assert.are.equal(top, bottom)
        assert.are.same({ 0.5, 0.5, 0, 0.25 + 0.25 * 5 / 8 }, box.shadow.TOP._texCoord)
        assert.are.same({ 0, 0.5, 0.5, 0.5 }, box.shadow.LEFT._texCoord)
        -- Growing the frame lays the pieces out again at full size.
        frame:SetSize(100, 40)
        session:script(box.shadowSizer, "OnSizeChanged", 100, 40)
        assert.are.same({ 16, 16 }, { tl:GetSize() })
        assert.are.same({ 0, 0.5, 0, 0.5 }, tl._texCoord)
    end)

    it("repaints a widget's shadow in the new mode's color after VCL.SetMode (ADR-0042)", function()
        local session, VCL, ns, env = boot()
        VCL.SetMode("dark")
        session:flush()
        -- The window variant keeps the floating shadow (the popover uses surface since ADR-0057).
        local surface = VCL.Surface(env.UIParent, { variant = "window" })
        local pieces = surface.vcl.box.shadow
        assert.is_true(pieces.TOPLEFT:IsShown())
        assert.are.same({ 0, 0, 0, 0.6 }, pieces.TOPLEFT._vertex)
        VCL.SetMode("light")
        session:flush()
        local def = ns.V2Primitives.elevation.floating
        local r, g, b = ns.Color.FromOKLCH(def.color[1], def.color[2], def.color[3])
        for _, texture in pairs(pieces) do
            assert.are.same({ r, g, b, def.alpha }, texture._vertex)
        end
        VCL.SetMode("dark")
        session:flush()
        for _, texture in pairs(pieces) do
            assert.are.same({ 0, 0, 0, 0.6 }, texture._vertex)
        end
    end)

    it("lets a host or parts shadow preset replace a gradient Button's tone shadow", function()
        local _, VCL, ns, env = boot()
        for _, props in ipairs({
            { label = "a", shadow = "floating" },
            { label = "b", parts = { root = { shadow = "floating" } } },
        }) do
            local button = VCL.Button(env.UIParent, props)
            local resolved = ns.Widget.Resolve(button)
            assert.are.same({ preset = "floating" }, resolved.parts.root.shadow, props.label)
            local token = resolved.tokens.shadow.floating
            local g = button.vcl.box.shadowGeometry
            assert.are.same({ token.offsetX, token.offsetY, token.blur }, { g[1], g[2], g[3] }, props.label)
            local want = { ns.Color.Resolve(token.color or "$shadow", resolved.tokens) }
            assert.are.same(want, button.vcl.box.shadow.TOPLEFT._vertex, props.label)
        end
        -- A table still merges field by field.
        local merged = VCL.ResolveStyle("Base", "Button", { parts = { root = { shadow = { blur = 6 } } } })
        assert.are.same({ 1, 6, "$primary-face-tone/15" }, {
            merged.parts.root.shadow.offsetY,
            merged.parts.root.shadow.blur,
            merged.parts.root.shadow.color,
        })
    end)

    it("resolves a recipe's shadow shorthand through the style system", function()
        local _, VCL, ns = boot()
        local resolved = VCL.ResolveStyle("Base", "Button", { shadow = "floating" })
        assert.are.same({ preset = "floating" }, resolved.parts.root.shadow)
        local ox, oy, blur = ns.Paint.ShadowGeometry(resolved.parts.root.shadow, resolved.tokens)
        local token = resolved.tokens.shadow.floating
        assert.are.same({ token.offsetX, token.offsetY, token.blur }, { ox, oy, blur })
    end)
end)

describe("Paint through a style", function()
    it("paints recipe layers, mask and shadow on a Button, and state changes swap layers", function()
        local session, VCL, _, env = boot()
        VCL.RegisterStyle("Glossy", {
            components = {
                Button = {
                    base = {
                        root = {
                            mask = true,
                            shadow = "surface",
                            layers = { { texture = "gloss", blend = "ADD", alpha = 0.25 } },
                        },
                    },
                    states = {
                        pressed = { root = { layers = { { texture = "inner-shadow", alpha = 0.5 } } } },
                    },
                },
            },
        })
        VCL.SetGlobalStyle("Glossy")
        session:flush()
        -- Ghost: Base's gradient variants carry their own face layers (step 4 beats a style's
        -- base), so the style's base layers show on a variant without layers.
        local button = VCL.Button(env.UIParent, { label = "Bags", variant = "ghost" })
        local box = button.vcl.box
        assert.are.equal("ADD", box.layers[1]._blend)
        assert.is_true(box.mask ~= nil)
        assert.is_true(box.shadow.TOPLEFT:IsShown())
        session:script(button, "OnEnter")
        session:script(button, "OnMouseDown")
        assert.are.equal(session.ns.VaultComponentsLib.Textures.Path("inner-shadow"), box.layers[1]._texture)
        session:script(button, "OnMouseUp")
        assert.are.equal(session.ns.VaultComponentsLib.Textures.Path("gloss"), box.layers[1]._texture)
    end)
end)

describe("Paint: text", function()
    it("resolves an opacity token on a text part", function()
        local _, _, ns, env = boot()
        local fs = env.CreateFrame("Frame", nil, env.UIParent):CreateFontString(nil, "OVERLAY")
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyText(fs, { opacity = "disabled" }, tokens)
        assert.are.equal(tokens.opacity.disabled, fs._alpha)
        assert.is_true(fs._alpha < 1)
        ns.Paint.ApplyText(fs, { opacity = 0.3 }, tokens)
        assert.are.equal(0.3, fs._alpha)
    end)

    it("resets a font string's alpha to 1 when the part has no opacity", function()
        local _, _, ns, env = boot()
        local fs = env.CreateFrame("Frame", nil, env.UIParent):CreateFontString(nil, "OVERLAY")
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyText(fs, { opacity = "disabled" }, tokens)
        assert.is_true(fs._alpha < 1)
        ns.Paint.ApplyText(fs, {}, tokens)
        assert.are.equal(1, fs._alpha)
    end)

    it("leaves an EditBox's alpha alone: its root box sets it", function()
        local _, _, ns, env = boot()
        local edit = env.CreateFrame("EditBox", nil, env.UIParent)
        edit:SetAlpha(0.4)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyText(edit, {}, tokens)
        assert.are.equal(0.4, edit._alpha)
        ns.Paint.ApplyText(edit, { opacity = "disabled" }, tokens)
        assert.are.equal(0.4, edit._alpha)
        assert.is_not_nil(edit._textColor)
    end)
end)

describe("VCL.TextureList", function()
    it("lists every texture as a new table, sorted by name, with its label, path and blend", function()
        local _, VCL, ns = boot()
        local list = VCL.TextureList()
        local count = 0
        for _ in pairs(ns.TextureManifest) do
            count = count + 1
        end
        assert.are.equal(count, #list)
        for i = 2, #list do
            assert.is_true(list[i - 1].name < list[i].name, "sorted at " .. i)
        end
        local gloss
        for _, entry in ipairs(list) do
            if entry.name == "gloss" then
                gloss = entry
            end
        end
        assert.are.same({
            name = "gloss",
            label = "Vault Gloss",
            path = ns.Textures.Path("gloss"),
            width = 8,
            height = 128,
            kind = "highlight",
            blend = "ADD",
            -- Since contract 0.8: the file extension, and the name LibSharedMedia knows it by.
            ext = "tga",
            lsmName = "Vault Gloss",
        }, gloss)
        local noise = VCL.TextureList("fill")
        for _, entry in ipairs(noise) do
            if entry.name == "noise" then
                assert.is_true(entry.tile)
                assert.are.equal("BLEND", entry.blend)
            end
        end
    end)

    it("filters by kind, and gives copies the caller may change", function()
        local _, VCL, ns = boot()
        for _, kind in ipairs({ "fill", "highlight", "shade", "mask" }) do
            local list = VCL.TextureList(kind)
            assert.is_true(#list > 0, kind)
            for _, entry in ipairs(list) do
                assert.are.equal(kind, entry.kind)
            end
        end
        local masks = VCL.TextureList("mask")
        local function find(list, name)
            for i, entry in ipairs(list) do
                if entry.name == name then
                    return i, entry
                end
            end
        end
        local i, entry = find(masks, "round-12")
        assert.are.equal(12, entry.slice)
        entry.slice = 99
        masks[i] = nil
        local _, again = find(VCL.TextureList("mask"), "round-12")
        assert.are.equal(12, again.slice)
        assert.are.equal(12, ns.Textures.Info("round-12").slice)
        assert.are.equal(0, #VCL.TextureList("nope"))
    end)
end)

describe("ApplyText fonts (since contract 0.8)", function()
    local NEXT =
        "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Regular.ttf"
    local NEXT_BOLD =
        "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Bold.ttf"
    local PLEX_BOLD =
        "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\IBMPlexSansCondensed\\IBMPlexSansCondensed-Bold.ttf"

    -- The Base tokens with `font` and `fontNormalize` replaced.
    local function withFonts(ns, font, normalize)
        local tokens = {}
        for k, v in pairs(ns.Style.Tokens("Base")) do
            tokens[k] = v
        end
        tokens.font = font
        if normalize ~= nil then
            tokens.fontNormalize = normalize
        end
        return tokens
    end

    local function fontString(env)
        return env.CreateFrame("Frame", nil, env.UIParent):CreateFontString(nil, "OVERLAY")
    end

    it("uses the game font for the default tokens", function()
        local _, _, ns, env = boot()
        local fs = fontString(env)
        ns.Paint.ApplyText(fs, {}, ns.Style.Tokens("Base"))
        assert.same({ "Fonts\\FRIZQT__.TTF", 12, "" }, { fs:GetFont() })
    end)

    it("resolves a family key through VCL.Fonts.Path, bold for sansBold, and scales the size", function()
        local _, _, ns, env = boot()
        local tokens =
            withFonts(ns, { sans = "atkinson-next", sansBold = "atkinson-next", condensed = "plex-condensed" })
        local fs = fontString(env)
        ns.Paint.ApplyText(fs, {}, tokens)
        assert.same({ NEXT, 12, "" }, { fs:GetFont() })
        ns.Paint.ApplyText(fs, { font = "sansBold" }, tokens)
        assert.same({ NEXT_BOLD, 12, "" }, { fs:GetFont() })
        ns.Paint.ApplyText(fs, { font = "condensed", fontSize = "lg", flags = "OUTLINE" }, tokens)
        local font, size, flags = fs:GetFont()
        assert.are.equal(PLEX_BOLD, font)
        assert.is_true(math.abs(size - tokens.fontSize.lg * 0.961) < 1e-9)
        assert.are.equal("OUTLINE", flags)
    end)

    it("leaves the size alone when fontNormalize is off", function()
        local _, _, ns, env = boot()
        local tokens = withFonts(ns, { condensed = "plex-condensed" }, false)
        local fs = fontString(env)
        ns.Paint.ApplyText(fs, { font = "condensed" }, tokens)
        assert.same({ PLEX_BOLD, 12, "" }, { fs:GetFont() })
    end)

    it("falls back to the game font for an unknown or disabled family, and passes a path through", function()
        local _, VCL, ns, env = boot()
        local fs = fontString(env)
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "no-such-family" }))
        assert.are.equal("Fonts\\FRIZQT__.TTF", (fs:GetFont()))
        VCL.Fonts.Disable("atkinson-next")
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "atkinson-next" }))
        assert.same({ "Fonts\\FRIZQT__.TTF", 12, "" }, { fs:GetFont() })
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "Interface\\AddOns\\X\\x.ttf" }))
        assert.are.equal("Interface\\AddOns\\X\\x.ttf", (fs:GetFont()))
        ns.Paint.ApplyText(fs, { font = "Fonts\\ARIALN.TTF" }, ns.Style.Tokens("Base"))
        assert.are.equal("Fonts\\ARIALN.TTF", (fs:GetFont()))
    end)

    -- A font string whose SetFont fails for `failing` paths: "error" raises, false returns false.
    -- `failing` can change during the test (a font that loads later).
    local function flaky(env, failing)
        local fs = fontString(env)
        local original = fs.SetFont
        fs.calls = {}
        fs.SetFont = function(self, font, size, flags)
            self.calls[#self.calls + 1] = font
            if failing[font] == "error" then
                error("cannot load")
            elseif failing[font] == false then
                return false
            end
            return original(self, font, size, flags)
        end
        return fs
    end

    local BROKEN = "Interface\\AddOns\\X\\broken.ttf"
    local REFUSED = "Interface\\AddOns\\X\\false.ttf"

    it("sets the game font when SetFont throws or returns false, and reports only after every retry fails", function()
        local session, _, ns, env = boot()
        local failing = { [BROKEN] = "error", [REFUSED] = false }
        local a, b = flaky(env, failing), flaky(env, failing)
        ns.Paint.ApplyText(a, {}, withFonts(ns, { sans = BROKEN }))
        ns.Paint.ApplyText(b, {}, withFonts(ns, { sans = REFUSED }))
        assert.same({ "Fonts\\FRIZQT__.TTF", 12, "" }, { a:GetFont() })
        assert.are.equal("Fonts\\FRIZQT__.TTF", (b:GetFont()))
        -- Not yet: the font may load a moment later (ADR-0061).
        assert.are.same({}, session:errors())
        session:flush()
        local errors = session:errors()
        assert.are.equal(2, #errors)
        local text = table.concat(errors, "\n")
        assert.is_not_nil(string.find(text, BROKEN, 1, true))
        assert.is_not_nil(string.find(text, REFUSED, 1, true))
        -- The first try plus one per retry delay, then the game font after each failed try.
        local tries = 0
        for _, font in ipairs(a.calls) do
            if font == BROKEN then
                tries = tries + 1
            end
        end
        assert.are.equal(5, tries)
        assert.are.equal("Fonts\\FRIZQT__.TTF", (a:GetFont()))
        -- A font already reported is not tried again later, nor reported twice.
        local c = flaky(env, failing)
        ns.Paint.ApplyText(c, {}, withFonts(ns, { sans = BROKEN }))
        session:flush()
        assert.are.equal(1, #c.calls - 1) -- one try, then the game font
        assert.are.equal(2, #session:errors())
    end)

    it("sets the font on a retry when it loads a moment later, and reports nothing", function()
        local session, _, ns, env = boot()
        local failing = { [NEXT] = false }
        local fs = flaky(env, failing)
        ns.Paint.ApplyText(fs, { fontSize = "lg" }, withFonts(ns, { sans = "atkinson-next" }, false))
        assert.are.equal("Fonts\\FRIZQT__.TTF", (fs:GetFont()))
        failing[NEXT] = nil -- the login has finished
        session:flush()
        local font, size = fs:GetFont()
        assert.are.equal(NEXT, font)
        assert.are.equal(ns.Style.Tokens("Base").fontSize.lg, size)
        assert.are.same({}, session:errors())
    end)

    it("drops a waiting retry when the font string is painted again", function()
        local session, _, ns, env = boot()
        local failing = { [BROKEN] = false }
        local fs = flaky(env, failing)
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = BROKEN }))
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "Fonts\\ARIALN.TTF" }))
        failing[BROKEN] = nil
        session:flush()
        -- The retry would have set BROKEN over the newer paint.
        assert.are.equal("Fonts\\ARIALN.TTF", (fs:GetFont()))
        assert.are.same({}, session:errors())
    end)

    -- First use: the first time a font path is set in a session its glyphs may not be ready, and
    -- the text draws empty until painted again (Forever 1.60.1, a fresh client start). So every
    -- font string that took the path before a short timer fires gets the font, and its text, again.
    local function counted(env)
        local fs = fontString(env)
        fs.fonts, fs.texts = {}, {}
        local setFont, setText = fs.SetFont, fs.SetText
        fs.SetFont = function(self, font, ...)
            self.fonts[#self.fonts + 1] = font
            return setFont(self, font, ...)
        end
        fs.SetText = function(self, text)
            self.texts[#self.texts + 1] = text
            return setText(self, text)
        end
        return fs
    end

    local function count(list, value)
        local n = 0
        for _, v in ipairs(list) do
            if v == value then
                n = n + 1
            end
        end
        return n
    end

    it("sets a font again, with its text, on every font string of the path's first use", function()
        local session, _, ns, env = boot()
        local tokens = withFonts(ns, { sans = "atkinson-next" })
        local a, b = counted(env), counted(env)
        ns.Paint.ApplyText(a, { fontSize = "lg" }, tokens)
        a:SetText("Appearance")
        ns.Paint.ApplyText(b, {}, tokens)
        b:SetText("Developer")
        assert.are.equal(1, count(a.fonts, NEXT))
        session:flush()
        assert.are.equal(2, count(a.fonts, NEXT))
        assert.are.equal(2, count(b.fonts, NEXT))
        assert.same({ NEXT, ns.Style.Tokens("Base").fontSize.lg, "" }, { a:GetFont() })
        assert.are.equal("Appearance", a:GetText())
        assert.are.equal(2, count(a.texts, "Appearance"))
        assert.are.equal(2, count(b.texts, "Developer"))
        -- Only the first use: later paints of the path, on new or old font strings, are left alone.
        local c = counted(env)
        ns.Paint.ApplyText(c, {}, tokens)
        ns.Paint.ApplyText(a, {}, tokens)
        session:flush()
        assert.are.equal(1, count(c.fonts, NEXT))
        assert.are.equal(3, count(a.fonts, NEXT))
        assert.are.same({}, session:errors())
    end)

    it("does not set a first-use font over a newer font", function()
        local session, _, ns, env = boot()
        local fs = counted(env)
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "atkinson-next" }))
        ns.Paint.ApplyText(fs, { font = "Fonts\\ARIALN.TTF" }, ns.Style.Tokens("Base"))
        session:flush()
        assert.are.equal(1, count(fs.fonts, NEXT))
        assert.are.equal("Fonts\\ARIALN.TTF", (fs:GetFont()))
    end)

    it("sets only the font again, not the text, on a font string that shows a secret", function()
        local session, _, ns, env = boot()
        local fs = counted(env)
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "atkinson-next" }))
        local secret = Harness.secret("Arthas")
        fs:SetText(secret)
        session:flush()
        assert.are.equal(2, count(fs.fonts, NEXT))
        assert.are.equal(1, #fs.texts)
        assert.are.equal(secret, fs:GetText())
        assert.are.same({}, session:errors())
    end)

    it("sets the game font and retries when the first-use repaint's SetFont fails", function()
        local session, _, ns, env = boot()
        local failing = {}
        local fs = flaky(env, failing)
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "atkinson-next" }))
        fs:SetText("Appearance")
        failing[NEXT] = false -- the repaint's SetFont is refused
        session:flush(1) -- only the first-use timer
        assert.are.equal("Fonts\\FRIZQT__.TTF", (fs:GetFont()))
        failing[NEXT] = nil -- it loads a moment later
        session:flush()
        assert.are.equal(NEXT, (fs:GetFont()))
        assert.are.equal("Appearance", fs:GetText())
        assert.are.same({}, session:errors())
    end)

    it("leaves a font string with no text without text", function()
        local session, _, ns, env = boot()
        local fs = counted(env)
        ns.Paint.ApplyText(fs, {}, withFonts(ns, { sans = "atkinson-next" }))
        session:flush()
        assert.are.equal(2, count(fs.fonts, NEXT))
        assert.are.equal(0, #fs.texts)
    end)

    -- The first-use batch is keyed on (path, size, flags), not the path alone (2026-12-19): the
    -- client may load glyphs per size, so the nav labels drew empty when their path had already
    -- been used at another size.
    it("repaints the first use of a new size or new flags of a path already used", function()
        local session, _, ns, env = boot()
        local tokens = withFonts(ns, { sans = "atkinson-next" })
        local title = counted(env)
        ns.Paint.ApplyText(title, { fontSize = "xl" }, tokens)
        title:SetText("VaultUI")
        session:flush()
        assert.are.equal(2, count(title.fonts, NEXT))
        -- The same path at another size: a new key, so a new batch.
        local a, b = counted(env), counted(env)
        ns.Paint.ApplyText(a, {}, tokens)
        a:SetText("Appearance")
        ns.Paint.ApplyText(b, {}, tokens)
        b:SetText("Developer")
        assert.are.equal(1, count(a.fonts, NEXT))
        session:flush()
        assert.are.equal(2, count(a.fonts, NEXT))
        assert.are.equal(2, count(b.fonts, NEXT))
        assert.are.equal(2, count(a.texts, "Appearance"))
        assert.same({ NEXT, ns.Style.Tokens("Base").fontSize.base, "" }, { a:GetFont() })
        -- The same path and size with other flags: a new key too.
        local outlined = counted(env)
        ns.Paint.ApplyText(outlined, { flags = "OUTLINE" }, tokens)
        session:flush()
        assert.are.equal(2, count(outlined.fonts, NEXT))
        assert.same({ NEXT, ns.Style.Tokens("Base").fontSize.base, "OUTLINE" }, { outlined:GetFont() })
        -- Each key batches once per session: the title's size and the labels' size are done.
        local c, d = counted(env), counted(env)
        ns.Paint.ApplyText(c, { fontSize = "xl" }, tokens)
        ns.Paint.ApplyText(d, {}, tokens)
        session:flush()
        assert.are.equal(1, count(c.fonts, NEXT))
        assert.are.equal(1, count(d.fonts, NEXT))
        assert.are.same({}, session:errors())
    end)

    it("does not repaint a batched size over a newer paint of the same path at another size", function()
        local session, _, ns, env = boot()
        local tokens = withFonts(ns, { sans = "atkinson-next" })
        local base = ns.Style.Tokens("Base").fontSize
        ns.Paint.ApplyText(counted(env), {}, tokens) -- the base size's first use
        session:flush()
        local fs = counted(env)
        ns.Paint.ApplyText(fs, { fontSize = "lg" }, tokens) -- lg joins a batch
        ns.Paint.ApplyText(fs, {}, tokens) -- then base, already done
        session:flush()
        assert.same({ NEXT, base.base, "" }, { fs:GetFont() })
        assert.are.equal(2, count(fs.fonts, NEXT))
    end)

    -- A font string in a hidden frame (the window builds its navigation before it shows) waits:
    -- it is repainted on the first poll after it shows, so the repaint comes after a first draw.
    it("repaints a font string that was hidden when the batch ran once it shows", function()
        local session, _, ns, env = boot()
        local tokens = withFonts(ns, { sans = "atkinson-next" })
        local holder = env.CreateFrame("Frame", nil, env.UIParent)
        holder:Hide()
        local hidden = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        hidden.fonts = {}
        local setFont = hidden.SetFont
        hidden.SetFont = function(self, font, ...)
            self.fonts[#self.fonts + 1] = font
            return setFont(self, font, ...)
        end
        local shown = counted(env)
        ns.Paint.ApplyText(hidden, {}, tokens)
        hidden:SetText("Appearance")
        ns.Paint.ApplyText(shown, {}, tokens)
        session:flush(1) -- the batch only
        assert.are.equal(2, count(shown.fonts, NEXT))
        assert.are.equal(1, count(hidden.fonts, NEXT)) -- still hidden: waits
        session:flush(3) -- a few polls while hidden
        assert.are.equal(1, count(hidden.fonts, NEXT))
        holder:Show()
        session:flush(1) -- the next poll
        assert.are.equal(2, count(hidden.fonts, NEXT))
        assert.are.equal("Appearance", hidden:GetText())
        -- Nothing left waiting: no more polls.
        assert.are.equal(0, #session.world.timers)
        assert.are.same({}, session:errors())
    end)

    it("gives up on a font string that stays hidden, and never on one painted with another font", function()
        local session, _, ns, env = boot()
        local tokens = withFonts(ns, { sans = "atkinson-next" })
        local holder = env.CreateFrame("Frame", nil, env.UIParent)
        holder:Hide()
        local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        fs.fonts = {}
        local setFont = fs.SetFont
        fs.SetFont = function(self, font, ...)
            self.fonts[#self.fonts + 1] = font
            return setFont(self, font, ...)
        end
        ns.Paint.ApplyText(fs, {}, tokens)
        session:flush(1000)
        -- The polls stop: a bounded wait, then the font string is dropped.
        assert.are.equal(0, #session.world.timers)
        holder:Show()
        session:flush()
        assert.are.equal(1, count(fs.fonts, NEXT))
        -- A waiting font string painted with another font since is dropped at the next poll.
        local other = withFonts(ns, { sans = "atkinson-next" })
        local holder2 = env.CreateFrame("Frame", nil, env.UIParent)
        holder2:Hide()
        local fs2 = holder2:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        ns.Paint.ApplyText(fs2, { flags = "OUTLINE" }, other)
        session:flush(1)
        ns.Paint.ApplyText(fs2, { font = "Fonts\\ARIALN.TTF" }, other)
        holder2:Show()
        session:flush()
        assert.are.equal("Fonts\\ARIALN.TTF", (fs2:GetFont()))
        assert.are.equal(0, #session.world.timers)
    end)
end)

-- The web look (since contract 0.8, ADR-0057, docs/plan/web-look.md section 4).
local function color(ns, tokens, ref)
    local r, g, b, a = ns.Color.Resolve(ref, tokens)
    return { r, g, b, a }
end

local function scaled(c, k)
    return { c[1] * k, c[2] * k, c[3] * k, c[4] }
end

local function offsets(region)
    local out = {}
    for i, p in ipairs(region._points or {}) do
        out[i] = { p[1], p[4] or 0, p[5] or 0 }
    end
    return out
end

describe("Paint.FrameWidth (since contract 0.8)", function()
    it("snaps UI units to whole physical pixels, at least one, at any UI scale", function()
        local session, _, ns, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        local tokens = ns.Style.Tokens("Base")
        -- One pixel per unit: 1.5 units round to 2 pixels.
        assert.are.equal(2, ns.Paint.FrameWidth(frame, tokens, "DEFAULT"))
        -- 0.64 pixels per unit: 0.96 pixels round to 1, which is 1.5625 units.
        session.world.pixelsPerUnit = 0.64
        assert.are.near(1 / 0.64, ns.Paint.FrameWidth(frame, tokens, "DEFAULT"), 1e-9)
        -- 1.5 pixels per unit: 2.25 pixels round to 2.
        session.world.pixelsPerUnit = 1.5
        assert.are.near(2 / 1.5, ns.Paint.FrameWidth(frame, tokens, "DEFAULT"), 1e-9)
        -- thick (2.25 units) at 1.5: 3.375 pixels round to 3.
        assert.are.near(2, ns.Paint.FrameWidth(frame, tokens, "thick"), 1e-9)
        -- Never 0 pixels: a tiny width is one pixel.
        session.world.pixelsPerUnit = 1
        assert.are.equal(1, ns.Paint.FrameWidth(frame, tokens, { units = 0.1 }))
    end)

    it("keeps numbers and number tokens as physical pixels, and gives 0 for none or unknown", function()
        local session, _, ns, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        local tokens = ns.Style.Tokens("Base")
        session.world.pixelsPerUnit = 2
        assert.are.equal(0.5, ns.Paint.FrameWidth(frame, tokens, "thin"))
        assert.are.equal(0.5, ns.Paint.FrameWidth(frame, tokens, "hairline"))
        assert.are.equal(1.5, ns.Paint.FrameWidth(frame, tokens, 3))
        assert.are.equal(0, ns.Paint.FrameWidth(frame, tokens, "none"))
        assert.are.equal(0, ns.Paint.FrameWidth(frame, tokens, "nope"))
        assert.are.equal(0, ns.Paint.FrameWidth(frame, tokens, nil))
        assert.are.equal(0, ns.Paint.FrameWidth(frame, tokens, { units = 0 }))
    end)
end)

describe("Paint: frame (since contract 0.8)", function()
    it("draws the frame color under the outer mask and the bg inset by the width under an inner mask", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, {
            bg = "$card",
            radius = "lg",
            mask = true,
            border = "DEFAULT",
            frame = { width = "DEFAULT", color = "$primary" },
        }, tokens)
        assert.are.same(color(ns, tokens, "$primary"), box.fill._color)
        assert.are.same(color(ns, tokens, "$card"), box.inner._color)
        assert.is_true(box.fill:IsShown())
        assert.is_true(box.inner:IsShown())
        -- Draw order: the frame (outer fill) at -7, the inner fill at -6.
        assert.are.same({ "BACKGROUND", -7 }, { box.fill:GetDrawLayer() })
        assert.are.same({ "BACKGROUND", -6 }, { box.inner:GetDrawLayer() })
        -- Width 2 (1.5 units at one pixel per unit).
        assert.are.equal(2, box.frameWidth)
        assert.are.same({ { "TOPLEFT", 2, -2 }, { "BOTTOMRIGHT", -2, 2 } }, offsets(box.inner))
        -- Two masks: round-8 on the frame, round-6 (8 - 2) on the inset rectangle.
        assert.are.equal(ns.Textures.Path("round-8"), box.mask._texture)
        assert.are.equal(ns.Textures.Path("round-6"), box.innerMask._texture)
        assert.are.same({ 6, 6, 6, 6 }, box.innerMask._slice)
        assert.are.same({ { "TOPLEFT", 2, -2 }, { "BOTTOMRIGHT", -2, 2 } }, offsets(box.innerMask))
        assert.are.same({ box.mask }, box.fill._masks)
        assert.are.same({ box.innerMask }, box.inner._masks)
        -- The square border is hidden while the frame is set.
        assert.is_false(box.border.TOP:IsShown() == true)
    end)

    it("picks the largest round texture at or below radius - width", function()
        local session, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        session.world.pixelsPerUnit = 0.64 -- width 1.5625
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "xl", mask = true, frame = {} }, tokens)
        assert.are.equal(ns.Textures.Path("round-12"), box.mask._texture)
        assert.are.equal(ns.Textures.Path("round-10"), box.innerMask._texture)
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "md", mask = true, frame = {} }, tokens)
        assert.are.equal(ns.Textures.Path("round-4"), box.innerMask._texture)
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "sm", mask = true, frame = {} }, tokens)
        assert.are.equal(ns.Textures.Path("round-2"), box.innerMask._texture)
    end)

    it("gives a pill two cap pairs: one on the frame, one on the inset rectangle", function()
        local session, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        frame:SetSize(36, 20)
        ns.Paint.ApplyBox(box, {
            bg = "$muted",
            radius = "full",
            mask = true,
            frame = { width = "DEFAULT", color = "$border" },
            layers = { { texture = "well-shade", area = "inner" } },
        }, ns.Style.Tokens("Base"))
        local outer, inner = box.pill, box.innerPill
        assert.are.equal(10, outer[1]._width)
        assert.are.same({ { "TOPLEFT", 0, 0 }, { "BOTTOMLEFT", 0, 0 } }, offsets(outer[1]))
        -- The inner rectangle is 32 x 16: caps 8 deep, inset 2.
        assert.are.equal(8, inner[1]._width)
        assert.are.equal(8, inner[2]._width)
        assert.are.same({ { "TOPLEFT", 2, -2 }, { "BOTTOMLEFT", 2, 2 } }, offsets(inner[1]))
        assert.are.same({ { "TOPRIGHT", -2, -2 }, { "BOTTOMRIGHT", -2, 2 } }, offsets(inner[2]))
        assert.are.same({ outer[1], outer[2] }, box.fill._masks)
        assert.are.same({ inner[1], inner[2] }, box.inner._masks)
        assert.are.same({ inner[1], inner[2] }, box.layers[1]._masks)
        -- The inner caps follow the frame's size.
        frame:SetSize(20, 40)
        session:script(box.sizer, "OnSizeChanged", 20, 40)
        assert.are.equal(8, inner[1]._height)
        assert.are.same({ { "TOPLEFT", 2, -2 }, { "TOPRIGHT", -2, -2 } }, offsets(inner[1]))
    end)

    it("hides the outer fill for color = false and keeps the inner geometry", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { bg = "$primary", radius = "lg", mask = true, frame = { color = false } }, tokens)
        assert.is_false(box.fill:IsShown())
        assert.is_true(box.inner:IsShown())
        assert.are.same(color(ns, tokens, "$primary"), box.inner._color)
        -- A frame with no color takes $border.
        ns.Paint.ApplyBox(box, { bg = "$primary", radius = "lg", mask = true, frame = { width = "DEFAULT" } }, tokens)
        assert.is_true(box.fill:IsShown())
        assert.are.same(color(ns, tokens, "$border"), box.fill._color)
    end)

    it("anchors area = inner layers to the inset rectangle and outer ones to the frame", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        ns.Paint.ApplyBox(box, {
            bg = "$card",
            radius = "lg",
            mask = true,
            frame = {},
            layers = { { texture = "face-a" }, { texture = "face-a", area = "inner", inset = "1" } },
        }, ns.Style.Tokens("Base"))
        assert.are.same({ { "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", 0, 0 } }, offsets(box.layers[1]))
        local i = 2 + ns.Style.Tokens("Base").space["1"]
        assert.are.same({ { "TOPLEFT", i, -i }, { "BOTTOMRIGHT", -i, i } }, offsets(box.layers[2]))
        -- Every layer takes the inner mask.
        assert.are.same({ box.innerMask }, box.layers[1]._masks)
        assert.are.same({ box.innerMask }, box.layers[2]._masks)
        assert.are.equal(frame, box.layers[1]._points[1][2])
    end)

    it("moves the inner fill, mask and inner layers when the width changes (a UI scale change)", function()
        local session, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local part = {
            bg = "$card",
            radius = "lg",
            mask = true,
            frame = {},
            layers = { { texture = "well-shade", area = "inner" } },
        }
        ns.Paint.ApplyBox(box, part, tokens)
        session.world.pixelsPerUnit = 0.5 -- 0.75 pixels round to 1: width 2 again
        session.world.pixelsPerUnit = 4 -- 6 pixels: width 1.5
        ns.Paint.ApplyBox(box, part, tokens)
        assert.are.equal(1.5, box.frameWidth)
        assert.are.same({ { "TOPLEFT", 1.5, -1.5 }, { "BOTTOMRIGHT", -1.5, 1.5 } }, offsets(box.inner))
        assert.are.same({ { "TOPLEFT", 1.5, -1.5 }, { "BOTTOMRIGHT", -1.5, 1.5 } }, offsets(box.innerMask))
        assert.are.same({ { "TOPLEFT", 1.5, -1.5 }, { "BOTTOMRIGHT", -1.5, 1.5 } }, offsets(box.layers[1]))
    end)

    it("paints as before when the frame is removed: one fill, the border, no inner texture", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "lg", mask = true, frame = {} }, tokens)
        ns.Paint.ApplyBox(box, { bg = "$muted", radius = "lg", mask = true, border = "thin" }, tokens)
        assert.are.same(color(ns, tokens, "$muted"), box.fill._color)
        assert.is_false(box.inner:IsShown())
        assert.are.equal(0, box.inner:GetNumMaskTextures())
        assert.is_true(box.border.TOP:IsShown())
        -- Back to framed: the inner fill shows again (its skip-unchanged state was cleared).
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "lg", mask = true, frame = {} }, tokens)
        assert.is_true(box.inner:IsShown())
        assert.are.same(color(ns, tokens, "$card"), box.inner._color)
    end)

    it("draws a framed part's gradient on the inner fill", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, {
            bg = "$card",
            frame = { color = "$border" },
            gradient = { orientation = "VERTICAL", from = "azure-40", to = "azure-60" },
        }, tokens)
        assert.are.equal("VERTICAL", box.inner._gradient[1])
        assert.is_nil(box.fill._gradient)
        assert.are.same(color(ns, tokens, "$border"), box.fill._color)
    end)
end)

describe("Paint: brightness (since contract 0.8)", function()
    it("multiplies the frame, inner fill, layer tints and gradient stops, and repaints when it changes", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local function part(k)
            return {
                bg = "$primary",
                brightness = k,
                frame = { color = "$primary-edge" },
                layers = {
                    { texture = "face-a", color = "$primary-face-glow" },
                    { texture = "white", gradient = { orientation = "VERTICAL", from = "white", to = "black" } },
                },
            }
        end
        ns.Paint.ApplyBox(box, part(0.9), tokens)
        assert.are.same(scaled(color(ns, tokens, "$primary-edge"), 0.9), box.fill._color)
        assert.are.same(scaled(color(ns, tokens, "$primary"), 0.9), box.inner._color)
        assert.are.same(scaled(color(ns, tokens, "$primary-face-glow"), 0.9), box.layers[1]._vertex)
        -- VERTICAL: the min color (from, white) at the bottom, the max (to, black) at the top.
        local g = box.layers[2]._gradient
        assert.are.near(0.9, g[2][1], 1e-9)
        assert.are.near(0, g[3][1], 1e-9)
        ns.Paint.ApplyBox(box, part(nil), tokens)
        assert.are.same(color(ns, tokens, "$primary"), box.inner._color)
        assert.are.same(color(ns, tokens, "$primary-face-glow"), box.layers[1]._vertex)
        assert.are.near(1, box.layers[2]._gradient[2][1], 1e-9)
    end)

    it("brightens a fill gradient without touching the shared model", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local gradient = { orientation = "HORIZONTAL", from = "white", to = "white" }
        ns.Paint.ApplyBox(box, { gradient = gradient, brightness = 0.5 }, tokens)
        assert.are.near(0.5, box.fill._gradient[2][1], 1e-9)
        local model = ns.Gradient.Resolve(gradient, tokens)
        assert.are.near(1, model.stops[1][1], 1e-6)
        ns.Paint.ApplyBox(box, { gradient = gradient }, tokens)
        assert.are.near(1, box.fill._gradient[2][1], 1e-9)
    end)

    it("dims a text part's color", function()
        local _, _, ns, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        local fs = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyText(fs, { color = "white", brightness = 0.9 }, tokens)
        local r, g, b, a = fs:GetTextColor()
        assert.are.near(0.9, r, 1e-9)
        assert.are.near(0.9, g, 1e-9)
        assert.are.near(0.9, b, 1e-9)
        assert.are.equal(1, a)
    end)
end)

describe("Paint: textured rings (since contract 0.8)", function()
    it("draws one nine-sliced outline texture offset + stroke outside the part, unmasked", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, {
            bg = "$card",
            radius = "lg",
            mask = true,
            ring = { texture = "focus-ring", color = "$ring", offset = 2.25 },
        }, tokens)
        local t = box.ringTexture
        assert.are.equal(ns.Textures.Path("focus-ring"), t._texture)
        assert.are.same({ 12, 12, 12, 12 }, t._slice)
        assert.are.equal("OVERLAY", t._layer)
        assert.are.same({ { "TOPLEFT", -3.75, 3.75 }, { "BOTTOMRIGHT", 3.75, -3.75 } }, offsets(t))
        assert.are.equal(frame, t._points[1][2])
        assert.are.same(color(ns, tokens, "$ring"), t._vertex)
        assert.are.equal(0, t:GetNumMaskTextures())
        assert.is_true(t:IsShown())
        assert.is_nil(box.ring)
        -- field-ring: stroke 2.25, offset 0.
        ns.Paint.ApplyBox(box, { bg = "$card", ring = { texture = "field-ring", color = "$primary" } }, tokens)
        assert.are.equal(ns.Textures.Path("field-ring"), t._texture)
        assert.are.same({ 10, 10, 10, 10 }, t._slice)
        assert.are.same({ { "TOPLEFT", -2.25, 2.25 }, { "BOTTOMRIGHT", 2.25, -2.25 } }, offsets(t))
        assert.are.same(color(ns, tokens, "$primary"), t._vertex)
    end)

    it("goes back to edge rings without a texture, and hides both without a ring", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { ring = { texture = "focus-ring" } }, tokens)
        ns.Paint.ApplyBox(box, { ring = { width = 2, offset = 1 } }, tokens)
        assert.is_false(box.ringTexture:IsShown())
        assert.is_true(box.ring.TOP:IsShown())
        assert.are.same({ { "TOPLEFT", -3, 3 }, { "TOPRIGHT", 3, 3 } }, offsets(box.ring.TOP))
        ns.Paint.ApplyBox(box, { ring = { texture = "field-ring" } }, tokens)
        assert.is_true(box.ringTexture:IsShown())
        assert.is_false(box.ring.TOP:IsShown())
        ns.Paint.ApplyBox(box, {}, tokens)
        assert.is_false(box.ringTexture:IsShown())
        assert.is_false(box.ring.TOP:IsShown())
    end)
end)

describe("Paint.ClipTo (since contract 0.8)", function()
    it("clips a caller's texture to the box's inner or outer mask", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns)
        local ripple = frame:CreateTexture(nil, "ARTWORK")
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "lg", mask = true, frame = {} }, ns.Style.Tokens("Base"))
        assert.are.equal(box.innerMask, ns.Paint.ClipTo(box, ripple))
        assert.are.same({ box.innerMask }, ripple._masks)
        assert.are.equal(box.mask, ns.Paint.ClipTo(box, ripple, "outer"))
        assert.are.same({ box.mask }, ripple._masks)
        -- A pill's group: both caps.
        frame:SetSize(60, 20)
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "full", mask = true, frame = {} }, ns.Style.Tokens("Base"))
        ns.Paint.ClipTo(box, ripple)
        assert.are.same({ box.innerPill[1], box.innerPill[2] }, ripple._masks)
        -- Without a frame the inner mask is the mask.
        ns.Paint.ApplyBox(box, { bg = "$card", radius = "lg", mask = true }, ns.Style.Tokens("Base"))
        ns.Paint.ClipTo(box, ripple)
        assert.are.same({ box.mask }, ripple._masks)
        -- No mask at all: nothing attached.
        ns.Paint.ApplyBox(box, { bg = "$card" }, ns.Style.Tokens("Base"))
        assert.is_nil(ns.Paint.ClipTo(box, ripple))
        assert.are.equal(0, ripple:GetNumMaskTextures())
    end)
end)
