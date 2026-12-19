-- Gradients (Core/Gradient.lua): the V2 packs' sampler as data, references, and the texture renderer
-- that picks a technique per kind, against the stubs (which record SetGradient and SetVertexOffset).
-- The ids used here must be in the sampler (tools/v2-gradients/picks.json).

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local ns = session.ns.VaultComponentsLib
    return session, session.env.LibStub("VaultComponentsLib-1.0"), ns, session.env
end

-- Gradients and groups shipped per pack: at most 6 per group (tools/v2-gradients/picks.json).
local PACKS = {
    color = { 174, 29 },
    synthwave = { 90, 15 },
    cyberpunk = { 36, 6 },
    pastel = { 126, 22 },
    pop = { 66, 11 },
    ["rare-earth"] = { 176, 31 },
}

-- Encodes a decoded model the way scripts/gradients.ts does, to check the round trip.
local function num(n)
    local s = string.format("%.2f", math.floor(n * 100 + 0.5) / 100)
    s = string.gsub(s, "0+$", "")
    s = string.gsub(s, "%.$", "")
    if s == "-0" then
        s = "0"
    end
    return s
end

local function byte(x)
    return string.format("%02x", math.floor(x * 255 + 0.5))
end

local function encodeLayer(m)
    local stops = {}
    for i, s in ipairs(m.stops) do
        local alpha = math.floor(s[4] * 255 + 0.5)
        stops[i] = byte(s[1])
            .. byte(s[2])
            .. byte(s[3])
            .. (alpha < 255 and byte(s[4]) or "")
            .. "@"
            .. num(s[5] * 100)
    end
    local list = table.concat(stops, ",")
    if m.kind == "linear" then
        return "L|" .. (m.corner or num(m.angle)) .. "|" .. list
    elseif m.kind == "radial" then
        return "R|"
            .. (m.shape == "circle" and "c" or "e")
            .. ","
            .. num(m.x * 100)
            .. ","
            .. num(m.y * 100)
            .. "|"
            .. list
    end
    return "C|" .. num(m.from) .. "," .. num(m.x * 100) .. "," .. num(m.y * 100) .. "|" .. list
end

local function encode(m)
    if m.kind == "mesh" then
        local parts = {}
        for i, layer in ipairs(m.layers) do
            parts[i] = encodeLayer(layer)
        end
        return "M|" .. table.concat(parts, ";")
    end
    return encodeLayer(m)
end

local function newBox(env, ns, w, h)
    local frame = env.CreateFrame("Frame", nil, env.UIParent)
    frame:SetSize(w or 100, h or 40)
    return ns.Paint.Box(frame), frame
end

local function shown(canvas)
    local n = 0
    for _, t in ipairs(canvas.pieces) do
        if t:IsShown() then
            n = n + 1
        end
    end
    return n
end

describe("the V2 gradient packs", function()
    it("load the sampler of all six packs", function()
        local _, VCL = boot()
        local total = 0
        for pack, counts in pairs(PACKS) do
            local count = counts[1]
            assert.are.equal(count, #VCL.Gradient.List(pack), pack)
            total = total + count
        end
        assert.are.equal(668, total)
        assert.are.equal(668, #VCL.Gradients.List())
        local packs = VCL.Gradient.Packs()
        assert.are.equal("color", packs[1].id)
        assert.are.equal("V2 Color Gradients", packs[1].label)
        assert.are.equal("class", packs[#packs].id)
    end)

    it("keeps each gradient's group: Groups and List(pack, group)", function()
        local _, VCL = boot()
        for pack, counts in pairs(PACKS) do
            local groups = VCL.Gradient.Groups(pack)
            assert.are.equal(counts[2], #groups, pack)
            local ids = {}
            for _, g in ipairs(groups) do
                assert.is_true(g.count >= 1 and g.count <= 6, pack .. "/" .. g.name)
                local list = VCL.Gradient.List(pack, g.name)
                assert.are.equal(g.count, #list, pack .. "/" .. g.name)
                for _, id in ipairs(list) do
                    ids[#ids + 1] = id
                end
            end
            -- The groups, in order, are the whole pack in order.
            assert.are.same(VCL.Gradient.List(pack), ids)
        end
        local pop = VCL.Gradient.Groups("pop")
        assert.are.same({ name = "Colorful", count = 6 }, pop[1])
        assert.are.equal("pop/carnival", VCL.Gradient.List("pop", "Colorful")[1])
        assert.are.same({}, VCL.Gradient.List("pop", "Nope"))
        assert.are.same({}, VCL.Gradient.Groups("class"))
        assert.are.same({}, VCL.Gradient.Groups("nope"))
        assert.are.same({}, VCL.Gradient.List("class", "Colorful"))
    end)

    it("decodes every gradient and encodes it back to the same string", function()
        local _, _, ns = boot()
        local kinds = {}
        for pack in pairs(PACKS) do
            local data = ns.V2Gradients[pack]
            local covered = 0
            for _, g in ipairs(data.groups) do
                covered = covered + g[2]
            end
            assert.are.equal(#data, covered, pack .. " groups cover every gradient")
            for i = 1, #data do
                local name, text = string.match(data[i], "^([^=]+)=(.*)$")
                local model = ns.Gradient.Get(pack .. "/" .. name)
                assert.is_true(model ~= nil, pack .. "/" .. name)
                kinds[model.kind] = (kinds[model.kind] or 0) + 1
                assert.are.equal(text, encode(model), pack .. "/" .. name)
                local layers = model.kind == "mesh" and model.layers or { model }
                for _, layer in ipairs(layers) do
                    assert.is_true(#layer.stops >= 2)
                    for k = 2, #layer.stops do
                        assert.is_true(layer.stops[k][5] >= layer.stops[k - 1][5], pack .. "/" .. name)
                    end
                end
            end
        end
        assert.are.same({ linear = 416, radial = 48, conic = 196, mesh = 8 }, kinds)
    end)

    it("parses lazily and caches: the same id gives the same table", function()
        local _, VCL = boot()
        local a = VCL.Gradient.Get("color/crimson-light")
        assert.are.equal(a, VCL.Gradient.Get("color/crimson-light"))
        assert.are.equal("linear", a.kind)
        assert.are.equal(180, a.angle)
        assert.is_nil(VCL.Gradient.Get("color/nope"))
        assert.is_nil(VCL.Gradient.Get("nope/crimson-light"))
        assert.is_nil(VCL.Gradient.Get("color/crimson-medium")) -- in the full pack, not in the sampler
        assert.is_true(VCL.Gradient.Has("synthwave/galactic-core"))
        assert.is_false(VCL.Gradient.Has("synthwave/nope"))
    end)

    it("keeps the kinds' parameters: radial centre and shape, conic start, mesh layers", function()
        local _, VCL = boot()
        local radial = VCL.Gradient.Get("synthwave/bloom-effect") -- ellipse at top
        assert.are.equal("radial", radial.kind)
        assert.are.equal("ellipse", radial.shape)
        assert.are.same({ 0.5, 0 }, { radial.x, radial.y })
        local conic = VCL.Gradient.Get("cyberpunk/offset-deep") -- from 270deg at 25% 75%
        assert.are.equal("conic", conic.kind)
        assert.are.same({ 270, 0.25, 0.75 }, { conic.from, conic.x, conic.y })
        local mesh = VCL.Gradient.Get("pop/aurora-dance")
        assert.are.equal("mesh", mesh.kind)
        assert.are.equal(7, #mesh.layers)
        assert.are.equal(0, mesh.layers[1].stops[2][4])
    end)
end)

describe("gradient references", function()
    it("resolves tokens, angle overrides, derived, user and two-color forms", function()
        local _, VCL, ns = boot()
        local tokens = ns.Style.Tokens("Base")
        local model = ns.Gradient.Resolve("$primary", tokens)
        assert.are.equal("linear", model.kind)
        assert.are.equal(180, model.angle)
        -- Derived: lighter at the top than at the bottom.
        local top, bottom = model.stops[1], model.stops[2]
        assert.is_true(ns.Color.Luminance(top[1], top[2], top[3]) > ns.Color.Luminance(bottom[1], bottom[2], bottom[3]))
        assert.are.equal(model, ns.Gradient.Resolve("$primary", tokens))

        local turned = ns.Gradient.Resolve({ id = "color/crimson-light", angle = 45 }, tokens)
        assert.are.equal(45, turned.angle)
        assert.are.equal(180, VCL.Gradient.Get("color/crimson-light").angle)

        local user = ns.Gradient.Resolve(
            { kind = "linear", angle = 90, stops = { "white", { "black", 0.25 }, { color = "azure-50" } } },
            tokens
        )
        assert.are.same({ 0, 0.25, 1 }, { user.stops[1][5], user.stops[2][5], user.stops[3][5] })

        local two = ns.Gradient.Resolve({ orientation = "HORIZONTAL", from = "white", to = "black/50" }, tokens)
        assert.are.equal(90, two.angle)
        assert.are.equal(0.5, two.stops[2][4])
        assert.is_nil(ns.Gradient.Resolve("$nope", tokens))
        assert.is_nil(ns.Gradient.Resolve({ from = "nope-50", to = "white" }, tokens))
    end)

    it("lets a style swap a gradient token for a pack gradient", function()
        local _, VCL, ns = boot()
        VCL.RegisterStyle("Synth", { tokens = { gradient = { primary = "synthwave/galactic-core" } } })
        local tokens = ns.Style.Tokens("Synth")
        assert.are.equal(VCL.Gradient.Get("synthwave/galactic-core"), ns.Gradient.Resolve("$primary", tokens))
    end)

    it("derives class gradients through one replaceable function", function()
        local _, VCL, ns = boot()
        local mage = VCL.Gradient.Get("class/MAGE")
        assert.are.equal("linear", mage.kind)
        assert.are.equal(2, #mage.stops)
        assert.are.equal(VCL.Gradient.Get("class/WARRIOR"), VCL.Gradient.Get("class/player"))
        assert.is_nil(VCL.Gradient.Get("class/NOPE"))
        assert.are.same(
            { "class/WARRIOR", "class/PALADIN" },
            { VCL.Gradient.List("class")[1], VCL.Gradient.List("class")[2] }
        )
        VCL.Gradient.SetDerive(function(r, g, b)
            return { kind = "linear", angle = 90, stops = { { { r, g, b }, 0 }, { "black", 1 } } }
        end)
        local custom = VCL.Gradient.Get("class/MAGE")
        assert.are.equal(90, custom.angle)
        assert.are.same({ 0, 0, 0, 1, 1 }, custom.stops[2])
        VCL.Gradient.SetDerive(nil)
        assert.are.equal(180, VCL.Gradient.Get("class/MAGE").angle)
        assert.has_error(function()
            VCL.Gradient.SetDerive("nope")
        end)
        assert.is_true(ns ~= nil)
    end)
end)

describe("the gradient renderer", function()
    it("picks a technique per kind", function()
        local _, VCL = boot()
        local T = VCL.Gradient.Technique
        assert.are.equal(
            "single",
            T(VCL.Gradient.Resolve({ kind = "linear", angle = 270, stops = { "white", "black" } }))
        )
        assert.are.equal("strip", T(VCL.Gradient.Get("pop/carnival")))
        assert.are.equal("rotated", T(VCL.Gradient.Get("rare-earth/weathered-dirt")))
        assert.are.equal("sectors", T(VCL.Gradient.Get("synthwave/black-hole")))
        assert.are.equal("wedges", T(VCL.Gradient.Get("rare-earth/circular-brushed-aluminum")))
        assert.are.equal("mesh", T(VCL.Gradient.Get("cyberpunk/digital-cluster")))
    end)

    it("draws a two-stop gradient on the fill itself, top color first for 180 degrees", function()
        local _, VCL, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        local ref = { kind = "linear", stops = { "azure-80", "azure-20" } }
        ns.Paint.ApplyBox(box, { bg = "$card", gradient = ref }, tokens)
        local model = VCL.Gradient.Resolve(ref, tokens)
        local g = box.fill._gradient
        assert.are.equal("VERTICAL", g[1])
        -- minColor is the bottom: the last stop of a "to bottom" gradient.
        assert.near(model.stops[2][1], g[2][1], 1e-9)
        assert.near(model.stops[1][1], g[3][1], 1e-9)
        assert.is_nil(box.gradientCanvas)
    end)

    it("draws multi-stop linear gradients as one quad per segment, with no mask at axis angles", function()
        local _, VCL, ns, env = boot()
        local box = newBox(env, ns, 200, 50)
        local tokens = ns.Style.Tokens("Base")
        local model = VCL.Gradient.Get("pop/carnival") -- 90 degrees, 8 stops
        ns.Paint.ApplyBox(box, { bg = "$card", gradient = "pop/carnival" }, tokens)
        local canvas = box.gradientCanvas
        assert.are.equal(#model.stops - 1, shown(canvas))
        local first = canvas.pieces[1]
        assert.are.equal("HORIZONTAL", first._gradient[1])
        assert.are.equal(0, first:GetNumMaskTextures())
        -- The first segment runs from x = 0 to x = 200 * 12.5%; its corners are offsets from the box's.
        local off = first._vertexOffset
        assert.near(0, off[1][1], 1e-9)
        assert.near(25 - 200, off[3][1], 1e-9)
        assert.near(0, off[1][2], 1e-9)
        assert.are.same({ "BACKGROUND", -6 }, { first._layer, first._subLevel })
        assert.are.same({ "BACKGROUND", -7 }, { box.fill._layer, box.fill._subLevel })
        -- The fill shows the part's bg under the gradient.
        assert.is_true(box.fill._color ~= nil)
    end)

    it("turns angled linear gradients with vertex offsets and clips them with a mask", function()
        local _, VCL, ns, env = boot()
        local box = newBox(env, ns, 100, 100)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { gradient = { kind = "linear", angle = 45, stops = { "white", "black" } } }, tokens)
        local piece = box.gradientCanvas.pieces[1]
        assert.are.equal(1, piece:GetNumMaskTextures())
        -- 45 degrees on a square: the gradient line is the diagonal, 100 * sqrt 2 long.
        local off = piece._vertexOffset
        local ulx, uly = off[1][1], off[1][2] + 100
        local lrx, lry = off[4][1] + 100, off[4][2]
        local length = math.sqrt((lrx - ulx) ^ 2 + (lry - uly) ^ 2)
        assert.near(200, length, 1e-6) -- the quad's diagonal: line length and extent are both 100 * sqrt 2
        assert.is_true(VCL ~= nil)
    end)

    it("draws radial gradients as sectors over a fill of the last color, masked", function()
        local _, VCL, ns, env = boot()
        local box = newBox(env, ns, 100, 100)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { gradient = "synthwave/black-hole" }, tokens)
        local rings = #VCL.Gradient.Get("synthwave/black-hole").stops - 1
        local canvas = box.gradientCanvas
        assert.are.equal(1 + rings * math.max(8, math.min(24, math.floor(128 / rings))), shown(canvas))
        assert.are.equal(-6, canvas.pieces[1]._subLevel)
        assert.are.equal(-5, canvas.pieces[2]._subLevel)
        assert.are.equal(1, canvas.pieces[2]:GetNumMaskTextures())
        -- The first ring starts at the centre: both inner corners sit on it.
        local off = canvas.pieces[2]._vertexOffset
        assert.near(50, off[1][1], 1e-9)
        assert.near(50, off[2][1], 1e-9)
        assert.is_true(VCL ~= nil)
    end)

    it("draws conic gradients as wedges of at most 10 degrees from the centre", function()
        local _, VCL, ns, env = boot()
        local box = newBox(env, ns, 100, 100)
        local tokens = ns.Style.Tokens("Base")
        -- 5 stops at 0, 25, 50, 75, 100%, centred: 4 quarter turns of 9 wedges each.
        ns.Paint.ApplyBox(box, { gradient = "rare-earth/circular-brushed-aluminum" }, tokens)
        local canvas = box.gradientCanvas
        assert.are.equal(36, shown(canvas))
        local off = canvas.pieces[1]._vertexOffset
        -- UL and UR both at the centre (50, 50).
        assert.near(50, off[1][1], 1e-9)
        assert.near(50, off[3][1] + 100, 1e-9)
        assert.is_true(VCL ~= nil)
    end)

    it("draws mesh layers as tinted radial-cone blobs, the first layer on top", function()
        local _, VCL, ns, env = boot()
        local box = newBox(env, ns, 200, 100)
        local tokens = ns.Style.Tokens("Base")
        local model = VCL.Gradient.Get("cyberpunk/digital-cluster")
        ns.Paint.ApplyBox(box, { bg = "$card", gradient = "cyberpunk/digital-cluster" }, tokens)
        local canvas = box.gradientCanvas
        assert.are.equal(3, shown(canvas))
        local path = ns.Textures.Path("radial-cone")
        local bottom, top = canvas.pieces[1], canvas.pieces[3]
        assert.are.equal(path, top._texture)
        assert.are.equal(-6, bottom._subLevel)
        assert.are.equal(-4, top._subLevel)
        -- Top piece is layer 1: circle at 65% 65%, fading to transparent at 50% of farthest-corner
        -- (the top-left one). Its centre is 130 from the left and 35 from the bottom.
        local stop = model.layers[1].stops[1]
        assert.are.same({ stop[1], stop[2], stop[3], stop[4] }, top._vertex)
        local r = math.sqrt(130 ^ 2 + 65 ^ 2)
        assert.near(r, top._width, 1e-9)
        local point = top._points[1]
        assert.are.same({ "CENTER", "BOTTOMLEFT" }, { point[1], point[3] })
        assert.near(130, point[4], 1e-9)
        assert.near(35, point[5], 1e-9)
    end)

    it("lays out again when the area changes size, and clears when the gradient goes", function()
        local session, _, ns, env = boot()
        local box, frame = newBox(env, ns, 200, 50)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { gradient = "pop/carnival" }, tokens)
        local canvas = box.gradientCanvas
        frame:SetSize(400, 50)
        session:script(canvas.sizer, "OnSizeChanged", 400, 50)
        assert.near(50 - 400, canvas.pieces[1]._vertexOffset[3][1], 1e-9)
        ns.Paint.ApplyBox(box, { bg = "$card" }, tokens)
        assert.are.equal(0, shown(canvas))
    end)

    it("uses the rounded mask when the part has one", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns, 100, 40)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { gradient = "synthwave/black-hole", mask = true, radius = "md" }, tokens)
        assert.are.equal(box.mask, box.gradientCanvas.pieces[2]._masks[1])
    end)

    it("falls back to two colors on the region when the area's size is secret", function()
        local _, _, ns, env = boot()
        local box, frame = newBox(env, ns, 100, 40)
        frame.IsAnchoringSecret = function()
            return true
        end
        local canvas = ns.Gradient.Canvas(box.fill)
        canvas.sizer = env.CreateFrame("Frame", nil, frame)
        canvas.sizer.IsAnchoringSecret = function()
            return true
        end
        box.gradientCanvas = canvas
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { gradient = "pop/carnival" }, tokens)
        assert.are.equal(0, shown(canvas))
        assert.are.equal("HORIZONTAL", box.fill._gradient[1])
    end)

    it("approximates a many-stop gradient on a layer", function()
        local _, _, ns, env = boot()
        local box = newBox(env, ns)
        local tokens = ns.Style.Tokens("Base")
        ns.Paint.ApplyBox(box, { layers = { { gradient = "pop/carnival", alpha = 0.5 } } }, tokens)
        assert.are.equal("HORIZONTAL", box.layers[1]._gradient[1])
    end)

    it("keeps hard stops sharp: a segment starts with the last stop at its position", function()
        local _, VCL, ns, env = boot()
        local tokens = ns.Style.Tokens("Base")
        -- Both ends of a piece's SetGradient are `v` (white 1 or black 0), within rounding.
        local function flat(g, v)
            for _, c in ipairs({ g[2], g[3] }) do
                for k = 1, 3 do
                    assert.near(v, c[k], 1e-6)
                end
            end
        end
        local stops = { { "white", 0 }, { "white", 0.5 }, { "black", 0.5 }, { "black", 1 } }
        local box = newBox(env, ns, 200, 50)
        ns.Paint.ApplyBox(box, { gradient = { kind = "linear", angle = 90, stops = stops } }, tokens)
        local canvas = box.gradientCanvas
        assert.are.equal(
            "strip",
            VCL.Gradient.Technique(VCL.Gradient.Resolve({ kind = "linear", angle = 90, stops = stops }))
        )
        assert.are.equal(2, shown(canvas))
        local first, second = canvas.pieces[1]._gradient, canvas.pieces[2]._gradient
        flat(first, 1)
        flat(second, 0)

        -- Radial: the outer ring is black to black.
        local radial = newBox(env, ns, 100, 100)
        ns.Paint.ApplyBox(radial, { gradient = { kind = "radial", stops = stops } }, tokens)
        local rc = radial.gradientCanvas
        local last = rc.pieces[rc.used]._gradient
        flat(last, 0)

        -- Conic: every wedge after the half turn is black to black.
        local conic = newBox(env, ns, 100, 100)
        ns.Paint.ApplyBox(conic, { gradient = { kind = "conic", stops = stops } }, tokens)
        local cc = conic.gradientCanvas
        local wedge = cc.pieces[cc.used / 2 + 1]._gradient
        flat(wedge, 0)
        assert.are.same({ 1, 1, 1, 1 }, { ns.Gradient.ColorAt({ { 1, 1, 1, 1, 0.5 }, { 0, 0, 0, 1, 0.5 } }, 0.5) })
        assert.are.same({ 0, 0, 0, 1 }, { ns.Gradient.ColorAfter({ { 1, 1, 1, 1, 0.5 }, { 0, 0, 0, 1, 0.5 } }, 0.5) })
    end)
end)
