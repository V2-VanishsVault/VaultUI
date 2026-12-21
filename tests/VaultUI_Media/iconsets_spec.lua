-- VaultUI Media's icon sets (docs/plan/settings-minimap-icons.md section 3.3, ADR-0090): Media.lua
-- hands both generated manifests to VCL.IconSets.Add with contract "0.9", only when the library
-- has it; every listed file exists on disk; the color set's base layer is the mono file.

local ICONS = "Interface\\AddOns\\VaultUI_Media\\Icons"

local function boot(spy)
    local session = Harness.new({ saved = { VaultComponentsLibDB = { fonts = { disabled = {} } } } })
    session:load("VaultComponentsLib")
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    if spy then
        spy(VCL)
    end
    local ns = session:load("VaultUI_Media")
    return session, ns, VCL
end

local function exists(path)
    local file = io.open(path, "rb")
    if file then
        file:close()
        return true
    end
    return false
end

describe("VaultUI Media: icon sets", function()
    it("adds the mono set, then the color set, each with contract 0.9 and the Icons folder", function()
        local calls = {}
        local session, ns = boot(function(VCL)
            local add = VCL.IconSets.Add
            VCL.IconSets.Add = function(set)
                calls[#calls + 1] = set
                return add(set)
            end
        end)
        assert.are.equal(2, #calls)
        assert.are.equal("vault-mono", calls[1].id)
        assert.are.equal("vault-color", calls[2].id)
        for _, set in ipairs(calls) do
            assert.are.equal("0.9", set.contract)
            assert.are.equal(ns.VERSION, set.version)
            assert.are.equal(ICONS, set.folder)
            assert.are.same({ 32, 64 }, set.sizes)
        end
        assert.are.equal(ns.IconSets.mono.icons, calls[1].icons)
        assert.are.equal(0, #session:errors())
    end)

    it("registers twenty icons in each set, under the same names", function()
        local _, _, VCL = boot()
        local mono = VCL.IconSets.Names("vault-mono")
        assert.are.equal(20, #mono)
        assert.are.same(mono, VCL.IconSets.Names("vault-color"))
        assert.is_true(VCL.IconSets.Has("vault-color:quest-log"))
        assert.are.equal("color", VCL.IconSets.Get("vault-color").style)
    end)

    it("lists only files that exist, and the color base is the mono file", function()
        local _, ns = boot()
        for _, key in ipairs({ "mono", "color" }) do
            local set = ns.IconSets[key]
            for name, icon in pairs(set.icons) do
                assert.are.equal("mono\\" .. name, icon.layers.base)
                for _, stem in pairs(icon.layers) do
                    for _, size in ipairs(set.sizes) do
                        local path = "addons/VaultUI_Media/Icons/"
                            .. string.gsub(stem, "\\", "/")
                            .. "-"
                            .. size
                            .. ".tga"
                        assert.is_true(exists(path), path)
                    end
                end
            end
        end
    end)

    it("paints a color icon from the manifest's recipe", function()
        local _, _, VCL = boot()
        local layers = VCL.IconSets.Layers("vault-color:settings", 24, 24)
        assert.are.equal(4, #layers)
        assert.are.equal(ICONS .. "\\color\\settings-highlight-32.tga", layers[4].texture)
    end)

    it("skips the icon sets on a library without VCL.IconSets, without an error", function()
        local session = boot(function(VCL)
            VCL.IconSets = nil
        end)
        assert.are.equal(0, #session:errors())
        assert.is_true(session.world.loaded.VaultUI_Media)
    end)
end)
