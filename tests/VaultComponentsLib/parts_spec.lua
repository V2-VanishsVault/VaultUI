-- The part model (Core/Parts.lua, since contract 0.9, ADR-0071; frames-and-windows.md section 2):
-- the frozen key grammar, VCL.Parts and every library component's declaration, the deprecation
-- ledger and the contract text.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib
end

local function readFile(path)
    local file = assert(io.open(path, "r"))
    local text = file:read("*a")
    file:close()
    return text
end

local COMPONENTS = {
    "Button",
    "IconButton",
    "Input",
    "Select",
    "SelectItem",
    "Slider",
    "Switch",
    "Tabs",
    "TabsTrigger",
    "Text",
    "Separator",
    "Surface",
    "ScrollArea",
}

-- Declared parts a Base recipe does not style: documented in the component's contract.
local DECLARED_ONLY = { Slider = { thumbCenter = true } }

-- Every part a Base recipe names, with the single states it styles that part in.
local function recipeParts(ns, component)
    local recipe = ns.Style.Recipe("Base", component)
    local per = {}
    local function mark(parts, states)
        for part in pairs(parts or {}) do
            if part ~= "when" then
                per[part] = per[part] or {}
                for _, s in ipairs(states) do
                    per[part][s] = true
                end
            end
        end
    end
    mark(recipe.base, {})
    for _, values in pairs(recipe.variants) do
        for _, parts in pairs(values) do
            mark(parts, {})
        end
    end
    for key, parts in pairs(recipe.states) do
        local list = {}
        for s in string.gmatch(key, "[^+]+") do
            list[#list + 1] = s
        end
        mark(parts, list)
    end
    for _, entry in ipairs(recipe.compoundVariants) do
        local list = {}
        for k in pairs(entry.when or {}) do
            if ns.Style.STATE_BIT[k] then
                list[#list + 1] = k
            end
        end
        mark(entry, list)
    end
    return per
end

describe("The key grammar (contract 0.9)", function()
    it("takes lower camel case part keys only", function()
        local _, _, ns = boot()
        for _, key in ipairs({ "root", "hoverFace", "healthBg", "castFill", "a", "thumb2" }) do
            assert.is_true(ns.Parts.IsPartKey(key), key)
        end
        for _, key in ipairs({ "Root", "hover-face", "hover_face", "health.bg", "2nd", "", "a b", "root/x" }) do
            assert.is_false(ns.Parts.IsPartKey(key), key)
        end
        assert.is_false(ns.Parts.IsPartKey(nil))
        assert.is_false(ns.Parts.IsPartKey(3))
    end)

    it("takes element keys of two or more dotted camelCase segments", function()
        local _, _, ns = boot()
        for _, key in ipairs({
            "vaultui.window",
            "vaultui.hud.target",
            "vaultui.hud.targetCast",
            "lightningbug.window",
            "myaddon.panel",
        }) do
            assert.is_true(ns.Parts.IsElementKey(key), key)
        end
        for _, key in ipairs({
            "vaultui",
            "vaultui.",
            ".window",
            "vaultui..window",
            "VaultUI.window",
            "vaultui.hud-target",
            "vaultui/window",
        }) do
            assert.is_false(ns.Parts.IsElementKey(key), key)
        end
    end)

    it("parses scopes: a component, a component narrowed to a variant, an element key", function()
        local _, _, ns = boot()
        assert.are.same({ "component", "Button" }, { ns.Parts.ParseScope("Button") })
        assert.are.same({ "component", "Button", "ghost" }, { ns.Parts.ParseScope("Button[ghost]") })
        assert.are.same(
            { "component", "Button", "outline-neutral" },
            { ns.Parts.ParseScope("Button[outline-neutral]") }
        )
        assert.are.same({ "component", "Text", "2xl" }, { ns.Parts.ParseScope("Text[2xl]") })
        assert.are.same({ "element", "vaultui.hud.target" }, { ns.Parts.ParseScope("vaultui.hud.target") })
        for _, bad in ipairs({ "button", "Button[]", "Button[ghost", "Button[ghost]x", "Button[a b]", "x" }) do
            assert.is_nil(ns.Parts.ParseScope(bad), bad)
        end
    end)

    it("parses paths with exactly one slash", function()
        local _, _, ns = boot()
        assert.are.same({ "Button", "root" }, { ns.Parts.ParsePath("Button/root") })
        assert.are.same({ "Button[ghost]", "label" }, { ns.Parts.ParsePath("Button[ghost]/label") })
        assert.are.same({ "vaultui.hud.target", "healthBg" }, { ns.Parts.ParsePath("vaultui.hud.target/healthBg") })
        for _, bad in ipairs({ "Button", "Button/root/x", "/root", "Button/", "Button/Root", "button/root" }) do
            local scope, reason = ns.Parts.ParsePath(bad)
            assert.is_nil(scope, bad)
            assert.are.equal("string", type(reason), bad)
        end
    end)
end)

describe("VCL.Parts (contract 0.9)", function()
    it("declares every library component", function()
        local _, VCL, ns = boot()
        assert.are.equal("function", type(VCL.Parts))
        for _, component in ipairs(COMPONENTS) do
            assert.are.equal("table", type(VCL.Parts(component)), component)
        end
        assert.are.equal(#COMPONENTS, #ns.Parts.Components())
    end)

    it("declares exactly the parts each Base recipe names", function()
        local _, VCL, ns = boot()
        for _, component in ipairs(COMPONENTS) do
            local declared = VCL.Parts(component)
            local used = recipeParts(ns, component)
            for key in pairs(used) do
                assert.is_not_nil(declared[key], component .. "/" .. key .. " is not declared")
            end
            for key in pairs(declared) do
                local extra = DECLARED_ONLY[component] and DECLARED_ONLY[component][key]
                assert.truthy(used[key] or extra, component .. "/" .. key .. " is not in the recipe")
            end
        end
    end)

    it("declares every state a Base recipe styles a part in", function()
        local _, VCL, ns = boot()
        for _, component in ipairs(COMPONENTS) do
            local declared = VCL.Parts(component)
            for key, states in pairs(recipeParts(ns, component)) do
                local have = {}
                for _, s in ipairs(declared[key].states) do
                    have[s] = true
                end
                for s in pairs(states) do
                    assert.is_true(have[s] == true, component .. "/" .. key .. " lacks state " .. s)
                end
            end
        end
    end)

    it("gives each part a kind, a label, ordered states, known field kinds and a valid key", function()
        local _, VCL, ns = boot()
        local rank = {}
        for i, s in ipairs(ns.Style.STATE_ORDER) do
            rank[s] = i
        end
        for _, component in ipairs(COMPONENTS) do
            for key, decl in pairs(VCL.Parts(component)) do
                local where = component .. "/" .. key
                assert.is_true(ns.Parts.IsPartKey(key), where)
                assert.is_true(ns.Parts.KINDS[decl.kind] == true, where)
                assert.are.equal("string", type(decl.label), where)
                for i = 2, #decl.states do
                    assert.is_true(rank[decl.states[i - 1]] < rank[decl.states[i]], where .. " states out of order")
                end
                for _, field in ipairs(decl.fields) do
                    assert.is_true(ns.Parts.FIELD_KINDS[field] == true, where .. " field " .. field)
                end
                if decl.edge ~= nil then
                    assert.is_true(ns.Parts.EDGES[decl.edge] == true, where)
                end
            end
        end
    end)

    it("pins a few declarations", function()
        local _, VCL = boot()
        local button = VCL.Parts("Button")
        assert.are.equal("box", button.root.kind)
        assert.are.same({ "hover", "focused", "pressed", "disabled" }, button.root.states)
        assert.are.same(
            { "corners", "ends", "frame", "fill", "texture", "shadow", "glow", "space", "size" },
            button.root.fields
        )
        assert.are.equal("text", button.label.kind)
        assert.are.equal("line", button.underline.kind)
        assert.are.equal("bottom", button.underline.edge)
        assert.are.same({ "color" }, button.ripple.fields)
        assert.are.equal("icon", VCL.Parts("IconButton").icon.kind)
        assert.are.equal("line", VCL.Parts("Separator").halo.kind)
        assert.are.same({ "highlighted", "pressed" }, VCL.Parts("ScrollArea").thumb.states)
        assert.are.equal("text", VCL.Parts("Text").text.kind)
    end)

    it("is read-only: each call returns a new copy", function()
        local _, VCL = boot()
        local a = VCL.Parts("Button")
        a.root.kind = "slot"
        a.root.states[1] = "checked"
        a.extra = { kind = "box" }
        local b = VCL.Parts("Button")
        assert.are.equal("box", b.root.kind)
        assert.are.equal("hover", b.root.states[1])
        assert.is_nil(b.extra)
        assert.are_not.equal(a, b)
    end)

    it("accepts a scope narrowed to a variant and gives nil for anything else", function()
        local _, VCL = boot()
        assert.are.same(VCL.Parts("Button"), VCL.Parts("Button[ghost]"))
        assert.is_nil(VCL.Parts("Nothing"))
        assert.is_nil(VCL.Parts("button"))
        assert.is_nil(VCL.Parts("vaultui.window"))
        assert.is_nil(VCL.Parts(nil))
    end)

    it("gives nil for a scope narrowed to a value that is not one of the variant axis", function()
        local _, VCL = boot()
        assert.is_nil(VCL.Parts("Button[bogus]"))
        assert.is_nil(VCL.Parts("Separator[ghost]"))
        -- `2xl` is a value of Text's `size` axis, not of its `variant` axis.
        assert.is_nil(VCL.Parts("Text[2xl]"))
        assert.are.same(VCL.Parts("Text"), VCL.Parts("Text[heading]"))
        assert.are.same(VCL.Parts("Separator"), VCL.Parts("Separator[glow]"))
        assert.are.same(VCL.Parts("Button"), VCL.Parts("Button[outline-neutral]"))
    end)

    it("reports nothing for the library's own declarations", function()
        local session = boot()
        assert.are.equal(0, #session:errors())
    end)
end)

describe("Declaring parts (internal, contract 0.9)", function()
    it("refuses a bad key with one report and keeps the rest", function()
        local session, VCL, ns = boot()
        local before = #session:errors()
        local spec = {
            root = { kind = "box", label = "Root" },
            ["hover-face"] = { kind = "box", label = "Bad" },
            Title = { kind = "text", label = "Bad too" },
        }
        assert.are.equal(1, ns.Parts.Declare("Widgetish", spec))
        local parts = VCL.Parts("Widgetish")
        assert.is_not_nil(parts.root)
        assert.is_nil(parts["hover-face"])
        assert.is_nil(parts.Title)
        local errors = session:errors()
        assert.are.equal(before + 2, #errors)
        assert.truthy(string.find(tostring(errors[#errors]) .. tostring(errors[#errors - 1]), "hover-face", 1, true))
        -- The same bad key declared again is not reported again.
        ns.Parts.Declare("Widgetish", spec)
        assert.are.equal(before + 2, #session:errors())
    end)

    it("refuses an unknown kind, and leaves out unknown states, field kinds and edges", function()
        local session, VCL, ns = boot()
        local before = #session:errors()
        ns.Parts.Declare("Probe", {
            root = { kind = "box", states = { "pressed", "wobbly", "hover" }, fields = { "fill", "sparkle" } },
            odd = { kind = "blob" },
            line = { kind = "line", edge = "middle" },
            close = { kind = "slot", component = "IconButton" },
            nameless = { kind = "slot" },
        })
        local parts = VCL.Parts("Probe")
        assert.are.same({ "hover", "pressed" }, parts.root.states)
        assert.are.same({ "fill" }, parts.root.fields)
        assert.are.equal("root", parts.root.label)
        assert.is_nil(parts.odd)
        assert.is_nil(parts.line.edge)
        assert.are.equal("IconButton", parts.close.component)
        assert.are.same({}, parts.close.fields)
        assert.is_nil(parts.nameless)
        assert.are.equal(before + 5, #session:errors())
    end)

    it("refuses a declaration for a name that is not a component name", function()
        local session, VCL, ns = boot()
        local before = #session:errors()
        assert.are.equal(0, ns.Parts.Declare("vaultui.window", { root = { kind = "box" } }))
        assert.is_nil(VCL.Parts("vaultui.window"))
        assert.are.equal(before + 1, #session:errors())
    end)
end)

describe("Contract 0.9 text and the deprecation ledger", function()
    it("documents VCL.Parts, the grammar and the changed merges", function()
        local text = readFile("addons/VaultComponentsLib/contracts/VaultComponentsLib.lua")
        assert.truthy(string.find(text, "function VCL.Parts(scope) end", 1, true))
        assert.truthy(string.find(text, "---@class VCL.PartDecl", 1, true))
        assert.truthy(string.find(text, "---@alias VCL.PartKey", 1, true))
        assert.truthy(string.find(text, "---@alias VCL.ThemePath", 1, true))
        assert.truthy(string.find(text, "---@alias VCL.PartMap", 1, true))
        assert.is_nil(string.find(text, "---@alias VCL.Parts ", 1, true))
        local _, changed = string.gsub(text, "[Cc]hanged in contract 0%.9", "")
        assert.is_true(changed >= 3)
        assert.truthy(string.find(text, "DEPRECATED since contract 0.9", 1, true))
        assert.truthy(string.find(text, "2027-12-31", 1, true))
        assert.truthy(string.find(text, "-- @deprecated VCL.PartFields.mask", 1, true))
    end)

    it("lists the mask deprecation with an end of support at least six months and two minors on", function()
        local ledger = dofile("addons/VaultComponentsLib/contracts/Deprecations.lua")
        assert.are.equal(1, #ledger)
        local fields = { "item", "surface", "since", "replacement", "guide", "removableAfter", "removableFromMinor" }
        for _, entry in ipairs(ledger) do
            for _, field in ipairs(fields) do
                assert.are.equal("string", type(entry[field]), field)
            end
        end
        local mask = ledger[1]
        assert.are.equal("VCL.PartFields.mask", mask.item)
        assert.are.equal("0.9", mask.since)
        -- ADR-0034, measured from a working replacement (ADR-0071): provisional floors past F2.
        assert.is_true(mask.removableAfter >= "2027-12-31")
        assert.are.equal("string", type(mask.windowFrom))
        local since = tonumber(string.match(mask.since, "^0%.(%d+)$"))
        local from = tonumber(string.match(mask.removableFromMinor, "^0%.(%d+)$"))
        assert.is_true(from >= since + 3)
    end)

    it("notes contract 0.9 and VCL.Parts in every component contract", function()
        for _, name in ipairs({
            "Button",
            "IconButton",
            "Input",
            "ScrollArea",
            "Select",
            "Separator",
            "Slider",
            "Surface",
            "Switch",
            "Tabs",
            "Text",
        }) do
            local text = readFile("addons/VaultComponentsLib/contracts/Components/" .. name .. ".lua")
            assert.truthy(string.find(string.lower(text), "since contract 0.9", 1, true), name)
            assert.truthy(string.find(text, "public API, contract 0.9:", 1, true), name)
            assert.truthy(string.find(text, "VCL.Parts", 1, true), name)
        end
    end)
end)
