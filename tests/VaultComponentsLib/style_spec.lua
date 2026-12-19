-- The recipe resolver: the nine steps of ADR-0013, inheritance, locks and caching.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib
end

-- A test component whose recipe exercises every step.
local CARD = {
    variantOrder = { "variant", "size" },
    base = { root = { bg = "base", border = { width = 1, color = "base-border" }, radius = "md" } },
    variants = {
        variant = { solid = { root = { bg = "solid" } }, outline = { root = { bg = "transparent" } } },
        size = { sm = { root = { height = 20 } }, lg = { root = { height = 40, bg = "size-lg" } } },
    },
    defaultVariants = { variant = "solid", size = "sm" },
    compoundVariants = {
        { when = { variant = "outline", size = "lg" }, root = { bg = "compound-props" } },
        { when = { variant = "outline", hover = true }, root = { bg = "compound-hover" } },
        { when = { size = { "sm", "lg" }, disabled = true, hover = true }, root = { fg = "three-conditions" } },
    },
    states = {
        hover = { root = { bg = "hover" } },
        disabled = { root = { bg = "disabled", opacity = 0.5 } },
        ["checked+hover"] = { root = { bg = "checked-hover" } },
    },
}

describe("Style resolution", function()
    it("applies base, then variants in variantOrder (size after variant)", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        local r = VCL.ResolveStyle("Test", "Card", {})
        assert.are.equal("solid", r.parts.root.bg)
        assert.are.equal(20, r.parts.root.height)
        r = VCL.ResolveStyle("Test", "Card", { size = "lg" })
        assert.are.equal("size-lg", r.parts.root.bg)
    end)

    it("merges nested fields one by one and normalises shorthands", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        local r = VCL.ResolveStyle("Test", "Card", { border = 3 })
        assert.are.same({ width = 3, color = "base-border" }, r.parts.root.border)
    end)

    it("applies compound variants on props after the variants", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        local r = VCL.ResolveStyle("Test", "Card", { variant = "outline", size = "lg" })
        assert.are.equal("compound-props", r.parts.root.bg)
    end)

    it("applies single states in fixed order, so disabled beats hover", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true, disabled = true })
        assert.are.equal("disabled", r.parts.root.bg)
        assert.are.equal("three-conditions", r.parts.root.fg)
    end)

    it("applies state combinations and state compounds after single states", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        local r = VCL.ResolveStyle("Test", "Card", {}, { hover = true, checked = true })
        assert.are.equal("checked-hover", r.parts.root.bg)
        r = VCL.ResolveStyle("Test", "Card", { variant = "outline" }, { hover = true })
        assert.are.equal("compound-hover", r.parts.root.bg)
    end)

    it("applies instance parts last", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        local r = VCL.ResolveStyle("Test", "Card", { parts = { root = { bg = "mine" } } }, { hover = true })
        assert.are.equal("mine", r.parts.root.bg)
    end)

    it("inherits: Base first, then each style along the chain", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Parent", { components = { Card = CARD }, tokens = { radius = { md = 7 } } })
        VCL.RegisterStyle("Child", {
            inherits = "Parent",
            components = { Card = { base = { root = { bg = "child" } } } },
        })
        local r = VCL.ResolveStyle("Child", "Card", {})
        -- The child's base is a base: variants still apply after it.
        assert.are.equal("solid", r.parts.root.bg)
        assert.are.equal(7, r.tokens.radius.md)
        assert.are.equal(6, VCL.ResolveStyle("Base", "Button", {}).tokens.radius.md)
        -- Base's Button recipe reaches every style.
        assert.is_not_nil(VCL.ResolveStyle("Child", "Button", {}))
    end)

    it("honours locks on host shape props and instance parts", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Locked", {
            components = { Card = CARD },
            lock = { radius = "fixed", border = "scale", parts = "scale" },
        })
        local r = VCL.ResolveStyle("Locked", "Card", {
            radius = "full",
            border = 5,
            parts = { root = { bg = "$accent", height = 99 } },
        })
        assert.are.equal("md", r.parts.root.radius)
        assert.are.equal(1, r.parts.root.border.width)
        assert.are.equal("$accent", r.parts.root.bg)
        assert.are.equal(20, r.parts.root.height)
        r = VCL.ResolveStyle("Locked", "Card", { border = "thick" })
        assert.are.equal("thick", r.parts.root.border.width)
    end)

    it("does not modify the registered recipe", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        VCL.ResolveStyle("Test", "Card", { border = 9, parts = { root = { bg = "x" } } }, { hover = true })
        assert.are.equal(1, CARD.base.root.border.width)
        assert.are.equal("base", CARD.base.root.bg)
    end)

    it("removes a part set to false", function()
        local _, VCL = boot()
        VCL.RegisterStyle("Test", { components = { Card = CARD } })
        local r = VCL.ResolveStyle("Test", "Card", { parts = { root = false } })
        assert.is_false(r.parts.root)
    end)

    it("refuses an inheritance loop", function()
        local _, VCL = boot()
        VCL.RegisterStyle("A", { inherits = "B" })
        VCL.RegisterStyle("B", { inherits = "A" })
        assert.has_error(function()
            VCL.ResolveStyle("A", "Button", {})
        end, "inherits from itself")
    end)

    it("uses the global style, else the host's fallback, else Base", function()
        local _, VCL, ns = boot()
        VCL.RegisterStyle("Host", {})
        VCL.RegisterStyle("Global", {})
        VCL.SetFallbackStyle("MyAddOn", "Host")
        assert.are.equal("Host", ns.Style.Active("MyAddOn"))
        assert.are.equal("Base", ns.Style.Active("Other"))
        VCL.SetGlobalStyle("Global")
        assert.are.equal("Global", ns.Style.Active("MyAddOn"))
        assert.has_error(function()
            VCL.SetGlobalStyle("Missing")
        end, "no style named")
    end)

    it("switches semantic colors with the mode", function()
        local _, VCL = boot()
        local dark = VCL.ResolveStyle("Base", "Button", {}).tokens.color
        VCL.SetMode("light")
        local light = VCL.ResolveStyle("Base", "Button", {}).tokens.color
        -- V2's themes: neutral surfaces, azure primary.
        assert.are.equal("neutral-10", dark.background)
        assert.are.equal("neutral-95", light.background)
        assert.are.equal("white", light.card)
        assert.are.equal("azure-65", dark.primary)
        assert.are.equal("azure-45", light.primary)
        -- Our own shadow token, which V2 lacks.
        assert.are.equal("black/60", dark.shadow)
        assert.are.equal("black/20", light.shadow)
    end)

    it("caches compiled recipes until a style changes", function()
        local _, VCL, ns = boot()
        local a = ns.Style.Compile("Base", "Button", { variant = "outline" })
        local b = ns.Style.Compile("Base", "Button", { variant = "outline" })
        assert.are.equal(a, b)
        VCL.RegisterStyle("Other", {})
        assert.is_true(a ~= ns.Style.Compile("Base", "Button", { variant = "outline" }))
    end)
end)
