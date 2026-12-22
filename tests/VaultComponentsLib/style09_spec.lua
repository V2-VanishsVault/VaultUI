-- The resolver's contract 0.9 merges (Core/Style.lua, ADR-0071; frames-and-windows.md section 2.4):
-- `frame` field by field (changed in 0.9), keyed `layers` by key with `layers.replace` (changed in
-- 0.9), `shape`, `glow` and a table `texture` field by field, the `shape` preset, the host `shape`
-- prop and its lock, the empty token scales, and ButtonFace copying `shape`.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib, session.env
end

local function register(VCL, recipe, def)
    def = def or {}
    def.components = { Card = recipe }
    VCL.RegisterStyle("Test", def)
end

describe("frame merges field by field (changed in contract 0.9)", function()
    it("keeps the earlier width when a state sets only the color", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { frame = { width = "thin", color = "$border" } } },
            states = { hover = { root = { frame = { color = "$ring" } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ width = "thin", color = "$ring" }, r.parts.root.frame)
    end)

    it("keeps the earlier color when an instance sets only the width", function()
        local _, VCL = boot()
        register(VCL, { base = { root = { frame = { width = "DEFAULT", color = "$input" } } } })
        local r = VCL.ResolveStyle("Test", "Card", { parts = { root = { frame = { width = "thick" } } } })
        assert.are.same({ width = "thick", color = "$input" }, r.parts.root.frame)
    end)

    it("still removes a frame with false and builds one again over false", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { frame = { width = "DEFAULT", color = "$border" } } },
            variants = { variant = { flat = { root = { frame = false } } } },
            states = { hover = { root = { frame = { color = "$ring" } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", { variant = "flat" })
        assert.is_false(r.parts.root.frame)
        r = VCL.ResolveStyle("Test", "Card", { variant = "flat" }, { hover = true })
        assert.are.same({ color = "$ring" }, r.parts.root.frame)
    end)

    it("keeps a whole frame written by a state as it was (the Base pattern)", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { frame = { width = "DEFAULT", color = "$input" } } },
            states = { focused = { root = { frame = { width = "DEFAULT", color = "$ring" } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { focused = true })
        assert.are.same({ width = "DEFAULT", color = "$ring" }, r.parts.root.frame)
    end)

    it("does not change the earlier step's table", function()
        local _, VCL = boot()
        local base = { width = "thin", color = "$border" }
        register(
            VCL,
            { base = { root = { frame = base } }, states = { hover = { root = { frame = { color = "x" } } } } }
        )
        VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ width = "thin", color = "$border" }, base)
    end)
end)

describe("layers merge by key (changed in contract 0.9)", function()
    local KEYED = {
        { key = "gloss", texture = "gloss", alpha = 0.5 },
        { key = "shade", texture = "shade", color = "black" },
    }

    it("merges a keyed list into a keyed list: same key field by field in place, new keys at the end", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { layers = KEYED } },
            states = {
                hover = {
                    root = {
                        layers = {
                            { key = "rim", texture = "rim" },
                            { key = "gloss", alpha = 0.9 },
                        },
                    },
                },
            },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({
            { key = "gloss", texture = "gloss", alpha = 0.9 },
            { key = "shade", texture = "shade", color = "black" },
            { key = "rim", texture = "rim" },
        }, r.parts.root.layers)
        -- The recipe's own entries are untouched.
        assert.are.equal(0.5, KEYED[1].alpha)
    end)

    it("replaces when either list has an entry without a key (as in contract 0.8)", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { layers = KEYED } },
            states = {
                hover = { root = { layers = { { texture = "plain" } } } },
                pressed = { root = { layers = { { key = "gloss", alpha = 1 }, { texture = "unkeyed" } } } },
            },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ { texture = "plain" } }, r.parts.root.layers)
        r = VCL.ResolveStyle("Test", "Card", {}, { pressed = true })
        assert.are.same({ { key = "gloss", alpha = 1 }, { texture = "unkeyed" } }, r.parts.root.layers)
    end)

    it("replaces a keyed list with layers.replace = true, in a state and an instance", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { layers = KEYED } },
            states = { hover = { root = { layers = { replace = true, { key = "gloss", alpha = 0.2 } } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ replace = true, { key = "gloss", alpha = 0.2 } }, r.parts.root.layers)
        assert.are.equal(1, #r.parts.root.layers)
        -- An instance's list with the flag replaces too.
        r = VCL.ResolveStyle("Test", "Card", { parts = { root = { layers = { replace = true, { key = "x" } } } } })
        assert.are.same({ replace = true, { key = "x" } }, r.parts.root.layers)
    end)

    it("merges by key when the later list says replace = false", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { layers = KEYED } },
            states = { hover = { root = { layers = { replace = false, { key = "gloss", alpha = 0.9 } } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.equal(2, #r.parts.root.layers)
        assert.are.same({ key = "gloss", texture = "gloss", alpha = 0.9 }, r.parts.root.layers[1])
        assert.is_nil(r.parts.root.layers.replace)
    end)

    it("keeps a parent's replace = true when a child style merges a keyed tweak into it", function()
        local _, VCL = boot()
        VCL.RegisterStyle("P", {
            components = {
                Card = {
                    base = { root = { layers = KEYED } },
                    states = { hover = { root = { layers = { replace = true, { key = "rim", texture = "rim" } } } } },
                },
            },
        })
        VCL.RegisterStyle("C", {
            inherits = "P",
            components = { Card = { states = { hover = { root = { layers = { { key = "rim", alpha = 0.5 } } } } } } },
        })
        local r = VCL.ResolveStyle("P", "Card", {}, { hover = true })
        assert.are.same({ replace = true, { key = "rim", texture = "rim" } }, r.parts.root.layers)
        r = VCL.ResolveStyle("C", "Card", {}, { hover = true })
        assert.are.same({ replace = true, { key = "rim", texture = "rim", alpha = 0.5 } }, r.parts.root.layers)
    end)

    it("lets a child style's replace = true base list replace the parent's keyed base", function()
        local _, VCL = boot()
        VCL.RegisterStyle("P", { components = { Card = { base = { root = { layers = KEYED } } } } })
        VCL.RegisterStyle("C", {
            inherits = "P",
            components = { Card = { base = { root = { layers = { replace = true, { key = "rim" } } } } } },
        })
        local r = VCL.ResolveStyle("C", "Card", {})
        assert.are.same({ replace = true, { key = "rim" } }, r.parts.root.layers)
    end)

    it("merges an instance's keyed list into a state's replacement, not into base", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { layers = KEYED } },
            states = { hover = { root = { layers = { replace = true, { key = "rim", texture = "rim" } } } } },
        })
        local r = VCL.ResolveStyle(
            "Test",
            "Card",
            { parts = { root = { layers = { { key = "rim", alpha = 0.4 } } } } },
            { hover = true }
        )
        assert.are.same({ replace = true, { key = "rim", texture = "rim", alpha = 0.4 } }, r.parts.root.layers)
    end)

    it("gives the same merged entry table on every resolve (the painter compares by identity)", function()
        local _, VCL = boot()
        register(VCL, { base = { root = { layers = KEYED } } })
        local props = { parts = { root = { layers = { { key = "shade", alpha = 0.3 } } } } }
        local a = VCL.ResolveStyle("Test", "Card", props)
        local b = VCL.ResolveStyle("Test", "Card", props)
        assert.are.equal(a.parts.root.layers[2], b.parts.root.layers[2])
        assert.are.equal(a.parts.root.layers[1], b.parts.root.layers[1])
    end)

    it("clears with an empty list or false", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { layers = KEYED } },
            states = { hover = { root = { layers = {} } }, pressed = { root = { layers = false } } },
        })
        assert.are.same({}, VCL.ResolveStyle("Test", "Card", {}, { hover = true }).parts.root.layers)
        assert.is_false(VCL.ResolveStyle("Test", "Card", {}, { pressed = true }).parts.root.layers)
    end)

    it("merges an instance's keyed layers over a keyed recipe", function()
        local _, VCL = boot()
        register(VCL, { base = { root = { layers = KEYED } } })
        local r =
            VCL.ResolveStyle("Test", "Card", { parts = { root = { layers = { { key = "shade", alpha = 0.3 } } } } })
        assert.are.equal(2, #r.parts.root.layers)
        assert.are.same({ key = "shade", texture = "shade", color = "black", alpha = 0.3 }, r.parts.root.layers[2])
    end)
end)

describe("shape, glow and texture (since contract 0.9)", function()
    it("merges a shape table field by field, and a preset name replaces it", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { shape = { corners = "lg", exact = true } } },
            states = {
                hover = { root = { shape = { ends = { left = { kind = "point" } } } } },
                pressed = { root = { shape = "card" } },
            },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ corners = "lg", exact = true, ends = { left = { kind = "point" } } }, r.parts.root.shape)
        r = VCL.ResolveStyle("Test", "Card", {}, { pressed = true })
        assert.are.same({ preset = "card" }, r.parts.root.shape)
        r = VCL.ResolveStyle("Test", "Card", {}, { pressed = true, hover = true })
        assert.are.same({ preset = "card" }, r.parts.root.shape)
        -- A table that names a preset starts from it too; a later table merges into it.
        r = VCL.ResolveStyle("Test", "Card", { parts = { root = { shape = { preset = "window", exact = true } } } })
        assert.are.same({ preset = "window", exact = true }, r.parts.root.shape)
    end)

    it("ignores a shape that is not a preset name, a table or false", function()
        local _, VCL = boot()
        register(VCL, { base = { root = { shape = { corners = "md" } } } })
        for _, bad in ipairs({ 8, true }) do
            local r = VCL.ResolveStyle("Test", "Card", { parts = { root = { shape = bad } } })
            assert.are.same({ corners = "md" }, r.parts.root.shape)
            r = VCL.ResolveStyle("Test", "Card", { shape = bad })
            assert.are.same({ corners = "md" }, r.parts.root.shape)
        end
        assert.is_false(VCL.ResolveStyle("Test", "Card", { parts = { root = { shape = false } } }).parts.root.shape)
    end)

    it("merges shape corners and ends one more level deep", function()
        local _, VCL = boot()
        register(VCL, {
            base = {
                root = {
                    shape = {
                        corners = { tl = 4, tr = 4, br = 4, bl = 4 },
                        ends = { left = { kind = "point", depth = "md" }, right = { kind = "slant" } },
                    },
                },
                other = { shape = { corners = "lg" } },
            },
            states = {
                hover = {
                    root = { shape = { corners = { tl = { cut = 3 } }, ends = { left = { lean = "out" } } } },
                    other = { shape = { corners = { tl = 2 } } },
                },
                pressed = { root = { shape = { corners = "sm" } } },
            },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({
            corners = { tl = { cut = 3 }, tr = 4, br = 4, bl = 4 },
            ends = { left = { kind = "point", depth = "md", lean = "out" }, right = { kind = "slant" } },
        }, r.parts.root.shape)
        -- One earlier value stands for all four corners.
        assert.are.same({ corners = { tl = 2, tr = "lg", br = "lg", bl = "lg" } }, r.parts.other.shape)
        -- A later single value replaces the corners.
        r = VCL.ResolveStyle("Test", "Card", {}, { pressed = true })
        assert.are.equal("sm", r.parts.root.shape.corners)
    end)

    it("merges glow inner and outer field by field", function()
        local _, VCL = boot()
        register(VCL, {
            base = {
                root = {
                    glow = { inner = { color = "$primary", size = "2" }, outer = { color = "$ring", size = "4" } },
                },
            },
            states = { hover = { root = { glow = { inner = { alpha = 0.5 }, outer = false } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ inner = { color = "$primary", size = "2", alpha = 0.5 }, outer = false }, r.parts.root.glow)
    end)

    it('drops a parts shape with raw numbers under lock.parts = "scale", as the host prop', function()
        local _, VCL = boot()
        register(VCL, { base = { root = { shape = { corners = "md" } } } }, { lock = { parts = "scale" } })
        local r = VCL.ResolveStyle("Test", "Card", { parts = { root = { shape = { corners = 7 } } } })
        assert.are.same({ corners = "md" }, r.parts.root.shape)
        r = VCL.ResolveStyle("Test", "Card", { parts = { root = { glow = { inner = { size = 3 } } } } })
        assert.is_nil(r.parts.root.glow)
        r = VCL.ResolveStyle("Test", "Card", { parts = { root = { shape = { corners = "lg" } } } })
        assert.are.same({ corners = "lg" }, r.parts.root.shape)
    end)

    it("merges glow field by field", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { glow = { inner = { color = "$primary", size = "2" } } } },
            states = { hover = { root = { glow = { outer = { color = "$ring" } } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ inner = { color = "$primary", size = "2" }, outer = { color = "$ring" } }, r.parts.root.glow)
    end)

    it("merges a texture table field by field and keeps a string texture a string", function()
        local _, VCL = boot()
        register(VCL, {
            base = { root = { texture = { name = "noise", tile = true } }, halo = { texture = "edge-glow" } },
            states = { hover = { root = { texture = { alpha = 0.3 } } } },
        })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true })
        assert.are.same({ name = "noise", tile = true, alpha = 0.3 }, r.parts.root.texture)
        assert.are.equal("edge-glow", r.parts.halo.texture)
    end)

    it("takes the host shape prop on the surface part, under the lock", function()
        local _, VCL = boot()
        register(VCL, { base = { root = { shape = { corners = "md" } } } })
        local r = VCL.ResolveStyle("Test", "Card", { shape = { exact = true } })
        assert.are.same({ corners = "md", exact = true }, r.parts.root.shape)

        register(VCL, { base = { root = { shape = { corners = "md" } } } }, { lock = { shape = "fixed" } })
        r = VCL.ResolveStyle("Test", "Card", { shape = "card" })
        assert.are.same({ corners = "md" }, r.parts.root.shape)

        register(VCL, { base = { root = { shape = { corners = "md" } } } }, { lock = { shape = "scale" } })
        r = VCL.ResolveStyle("Test", "Card", { shape = { corners = 7 } })
        assert.are.same({ corners = "md" }, r.parts.root.shape)
        r = VCL.ResolveStyle("Test", "Card", { shape = { corners = { tl = { cut = 3 } } } })
        assert.are.same({ corners = "md" }, r.parts.root.shape)
        r = VCL.ResolveStyle("Test", "Card", { shape = { corners = "lg" } })
        assert.are.same({ corners = "lg" }, r.parts.root.shape)
        r = VCL.ResolveStyle("Test", "Card", { shape = "card" })
        assert.are.same({ preset = "card" }, r.parts.root.shape)
    end)

    it("adds the empty token scales shape, cut and depth, which a style may fill", function()
        local _, VCL, ns = boot()
        local tokens = ns.Style.Tokens("Base")
        assert.are.same({}, tokens.shape)
        assert.are.same({}, tokens.cut)
        assert.are.same({}, tokens.depth)
        VCL.RegisterStyle("Test", { tokens = { cut = { sm = 4 }, shape = { card = { corners = "lg" } } } })
        tokens = ns.Style.Tokens("Test")
        assert.are.equal(4, ns.Style.Scale(tokens, "cut", "sm"))
        assert.are.same({ corners = "lg" }, tokens.shape.card)
    end)
end)

describe("ButtonFace copies shape (since contract 0.9)", function()
    it("gives the hover face and the ripple the root's shape", function()
        local _, VCL, ns, env = boot()
        local painted = {}
        local apply = ns.Paint.ApplyBox
        ns.Paint.ApplyBox = function(box, part, tokens)
            painted[box] = part
            return apply(box, part, tokens)
        end
        local shape = { corners = { tl = { cut = 4 } } }
        local button = VCL.Button(env.UIParent, { label = "Go", parts = { root = { shape = shape } } })
        local face = button.vcl.face
        assert.are.same(shape, painted[face.hoverBox].shape)
        assert.are.same(shape, painted[face.rippleBox].shape)
        assert.are.equal(painted[button.vcl.box].radius, painted[face.hoverBox].radius)
        ns.Paint.ApplyBox = apply
    end)

    it("gives the hover face the root frame's width and keeps its own frame color", function()
        local _, VCL, ns, env = boot()
        local painted = {}
        local apply = ns.Paint.ApplyBox
        ns.Paint.ApplyBox = function(box, part, tokens)
            painted[box] = part
            return apply(box, part, tokens)
        end
        local button = VCL.Button(env.UIParent, { label = "Go" })
        local face = button.vcl.face
        assert.are.same({ width = "DEFAULT", color = false }, painted[face.hoverBox].frame)
        button = VCL.Button(env.UIParent, { label = "Go", parts = { root = { frame = { width = "thick" } } } })
        face = button.vcl.face
        assert.are.same({ width = "thick", color = false }, painted[face.hoverBox].frame)
        ns.Paint.ApplyBox = apply
    end)
end)
