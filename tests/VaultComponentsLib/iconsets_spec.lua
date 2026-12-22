-- VCL.IconSets (since contract 0.9, ADR-0090; docs/plan/settings-minimap-icons.md section 3.4):
-- Add with its checks (fields, newer contract, first id wins, reported once), the IsKnownFile gate
-- and restart note, List, Get, Names, Has, Layers (the 32/64 choice, the recipe, the mono
-- fallback, inset scaling) and Apply on a frame and a texture.

local FOLDER = "Interface\\AddOns\\VaultUI_Media\\Icons"

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib
end

local RECIPE = {
    { key = "shadow", texture = "base", color = "black", alpha = 0.32, inset = { 0.5, 2, -1.5, -3.5 } },
    { key = "base", texture = "base", gradient = { orientation = "VERTICAL", from = "azure-45", to = "azure-70" } },
    { key = "shade", texture = "shade", color = "black", alpha = 0.4 },
    { key = "highlight", texture = "highlight", blend = "ADD", alpha = 0.5 },
}

local function mono(overrides)
    local set = {
        id = "vault-mono",
        name = "Vault Mono",
        version = "1.0.0",
        style = "mono",
        contract = "0.9",
        folder = FOLDER,
        sizes = { 32, 64 },
        ext = "tga",
        icons = {
            bags = { layers = { base = "mono\\bags" } },
            help = { layers = { base = "mono\\help" } },
        },
    }
    for k, v in pairs(overrides or {}) do
        set[k] = v
    end
    return set
end

local function color(overrides)
    local set = mono({
        id = "vault-color",
        name = "Vault Color",
        style = "color",
        icons = {
            bags = {
                layers = { base = "mono\\bags", highlight = "color\\bags-highlight", shade = "color\\bags-shade" },
                recipe = RECIPE,
            },
        },
    })
    for k, v in pairs(overrides or {}) do
        set[k] = v
    end
    return set
end

local function restartLines(world)
    local n = 0
    for _, line in ipairs(world.chat) do
        if string.find(line, "Restart the game to load new files", 1, true) then
            n = n + 1
        end
    end
    return n
end

-- A frame whose textures are recorded (the stubs keep no region list): frame, textures.
local function spyFrame(session)
    local frame = session.env.CreateFrame("Frame", nil, session.env.UIParent)
    local made = {}
    local create = frame.CreateTexture
    frame.CreateTexture = function(self, ...)
        local texture = create(self, ...)
        made[#made + 1] = texture
        return texture
    end
    return frame, made
end

local function countErrors(world, needle)
    local n = 0
    for _, message in ipairs(world.errors) do
        if string.find(tostring(message), needle, 1, true) then
            n = n + 1
        end
    end
    return n
end

describe("VCL.IconSets.Add", function()
    it("is public with exactly its seven functions", function()
        local _, VCL = boot()
        local names = {}
        for name, fn in pairs(VCL.IconSets) do
            assert.are.equal("function", type(fn), name)
            names[#names + 1] = name
        end
        table.sort(names)
        assert.are.same({ "Add", "Apply", "Get", "Has", "Layers", "List", "Names" }, names)
    end)

    it("adds a set and lists it with its summary", function()
        local session, VCL = boot()
        assert.is_true(VCL.IconSets.Add(mono()))
        assert.is_true(VCL.IconSets.Add(color()))
        local list = VCL.IconSets.List()
        assert.are.equal(2, #list)
        assert.are.equal("vault-color", list[1].id)
        assert.are.equal("vault-mono", list[2].id)
        assert.are.same({ 32, 64 }, list[2].sizes)
        assert.are.equal(2, list[2].count)
        assert.are.equal("mono", VCL.IconSets.Get("vault-mono").style)
        assert.is_nil(VCL.IconSets.Get("nope"))
        assert.are.same({ "bags", "help" }, VCL.IconSets.Names("vault-mono"))
        assert.are.same({}, VCL.IconSets.Names("nope"))
        assert.are.equal(0, #session:errors())
    end)

    it("returns new tables", function()
        local _, VCL = boot()
        VCL.IconSets.Add(mono())
        local names = VCL.IconSets.Names("vault-mono")
        names[1] = "x"
        assert.are.equal("bags", VCL.IconSets.Names("vault-mono")[1])
        local info = VCL.IconSets.Get("vault-mono")
        info.sizes[1] = 1
        assert.are.equal(32, VCL.IconSets.Get("vault-mono").sizes[1])
    end)

    it("keeps the first set with an id and reports the second once", function()
        local session, VCL = boot()
        assert.is_true(VCL.IconSets.Add(mono()))
        local ok, reason = VCL.IconSets.Add(mono({ name = "Other" }))
        assert.is_false(ok)
        assert.are.equal("taken", reason)
        VCL.IconSets.Add(mono({ name = "Other" }))
        assert.are.equal("Vault Mono", VCL.IconSets.Get("vault-mono").name)
        assert.are.equal(1, countErrors(session.world, "already registered"))
    end)

    it("refuses a set built for a newer contract, and takes an older one", function()
        local _, VCL = boot()
        local ok, reason = VCL.IconSets.Add(mono({ contract = "0.10" }))
        assert.is_false(ok)
        assert.are.equal("contract", reason)
        assert.are.equal("contract", select(2, VCL.IconSets.Add(mono({ contract = "1.0" }))))
        assert.is_true(VCL.IconSets.Add(mono({ contract = "0.8" })))
    end)

    it("refuses a set with a bad field and reports it", function()
        local session, VCL = boot()
        local bad = {
            mono({ id = "Bad Id" }),
            mono({ style = "sepia" }),
            mono({ contract = "nine" }),
            mono({ folder = 3 }),
            mono({ sizes = {} }),
            mono({ sizes = { 32, "64" } }),
            mono({ icons = "x" }),
        }
        for i, set in ipairs(bad) do
            local ok, reason = VCL.IconSets.Add(set)
            assert.is_false(ok, i)
            assert.are.equal("invalid", reason, i)
        end
        assert.are.equal(0, #VCL.IconSets.List())
        -- Each message is reported once: the two sizes cases share one, as do folder and icons.
        assert.are.equal(#bad - 2, #session:errors())
    end)

    it("leaves out a bad icon and keeps the rest", function()
        local session, VCL = boot()
        local icons = {
            bags = { layers = { base = "mono\\bags" } },
            ["Bad Name"] = { layers = { base = "mono\\x" } },
            nobase = { layers = { highlight = "color\\x" } },
        }
        assert.is_true(VCL.IconSets.Add(mono({ icons = icons })))
        assert.are.same({ "bags" }, VCL.IconSets.Names("vault-mono"))
        assert.are.equal(2, #session:errors())
    end)

    it("leaves out a color icon without a recipe, or whose recipe names a layer it lacks", function()
        local _, VCL = boot()
        local icons = {
            plain = { layers = { base = "mono\\plain" } },
            wrong = { layers = { base = "mono\\wrong" }, recipe = { { texture = "shade" } } },
        }
        assert.is_true(VCL.IconSets.Add(color({ icons = icons })))
        assert.are.same({}, VCL.IconSets.Names("vault-color"))
    end)

    it("checks every file with IsKnownFile and prints one restart line for unknown ones", function()
        local session = Harness.new()
        session.world.unknownFiles[FOLDER .. "\\color\\bags-shade-32.tga"] = true
        session.world.unknownFiles[FOLDER .. "\\color\\bags-shade-64.tga"] = true
        session:boot({ "VaultComponentsLib" })
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        assert.is_true(VCL.IconSets.Add(color()))
        assert.are.equal(1, restartLines(session.world))
        assert.is_true(VCL.IconSets.Has("vault-color:bags"))
    end)
end)

describe("VCL.IconSets.Has and Layers", function()
    it("knows icon references of registered sets only", function()
        local _, VCL = boot()
        VCL.IconSets.Add(mono())
        assert.is_true(VCL.IconSets.Has("vault-mono:bags"))
        assert.is_false(VCL.IconSets.Has("vault-mono:nope"))
        assert.is_false(VCL.IconSets.Has("vault-color:bags"))
        assert.is_false(VCL.IconSets.Has("bags"))
        assert.is_false(VCL.IconSets.Has(nil))
        assert.is_nil(VCL.IconSets.Layers("vault-mono:nope", 32))
    end)

    it("picks 32 for 32 physical pixels or less, else 64", function()
        local _, VCL = boot()
        VCL.IconSets.Add(mono())
        local function file(px)
            return VCL.IconSets.Layers("vault-mono:bags", px)[1].texture
        end
        assert.are.equal(FOLDER .. "\\mono\\bags-32.tga", file(16))
        assert.are.equal(FOLDER .. "\\mono\\bags-32.tga", file(32))
        assert.are.equal(FOLDER .. "\\mono\\bags-64.tga", file(33))
        assert.are.equal(FOLDER .. "\\mono\\bags-64.tga", file(128))
        assert.are.equal(FOLDER .. "\\mono\\bags-64.tga", file(nil))
    end)

    it("gives a mono icon one $foreground layer", function()
        local _, VCL = boot()
        VCL.IconSets.Add(mono())
        local layers = VCL.IconSets.Layers("vault-mono:help", 24)
        assert.are.same(
            { { key = "base", source = "base", texture = FOLDER .. "\\mono\\help-32.tga", color = "$foreground" } },
            layers
        )
    end)

    it("gives a color icon its recipe with file paths and insets scaled to the size", function()
        local _, VCL = boot()
        VCL.IconSets.Add(color())
        local layers = VCL.IconSets.Layers("vault-color:bags", 64, 32)
        assert.are.equal(4, #layers)
        assert.are.equal("shadow", layers[1].key)
        assert.are.equal(FOLDER .. "\\mono\\bags-64.tga", layers[1].texture)
        assert.are.same({ 0.25, 1, -0.75, -1.75 }, layers[1].inset)
        assert.are.equal("azure-45", layers[2].gradient.from)
        assert.are.equal(FOLDER .. "\\color\\bags-shade-64.tga", layers[3].texture)
        assert.are.equal("ADD", layers[4].blend)
        assert.are.equal(FOLDER .. "\\color\\bags-highlight-64.tga", layers[4].texture)
        -- The recipe itself is untouched.
        assert.are.equal("base", RECIPE[1].texture)
        assert.are.equal(0.5, RECIPE[1].inset[1])
    end)

    it("falls back to the mono base when a color file is missing, then to nothing", function()
        local session = Harness.new()
        session.world.unknownFiles[FOLDER .. "\\color\\bags-highlight-32.tga"] = true
        session.world.unknownFiles[FOLDER .. "\\mono\\bags-64.tga"] = true
        session:boot({ "VaultComponentsLib" })
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        VCL.IconSets.Add(color())
        local small = VCL.IconSets.Layers("vault-color:bags", 32)
        assert.are.same(
            { { key = "base", source = "base", texture = FOLDER .. "\\mono\\bags-32.tga", color = "$foreground" } },
            small
        )
        assert.is_nil(VCL.IconSets.Layers("vault-color:bags", 64))
    end)
end)

describe("VCL.IconSets.Apply", function()
    it("paints every layer of a color icon onto a frame, recipe colors and blends included", function()
        local session, VCL = boot()
        VCL.IconSets.Add(color())
        local frame, made = spyFrame(session)
        assert.is_true(VCL.IconSets.Apply(frame, "vault-color:bags", { size = 24 }))
        assert.are.equal(24, frame:GetWidth())
        local shown = {}
        for _, region in ipairs(made) do
            if region:IsShown() then
                shown[#shown + 1] = region
            end
        end
        assert.are.equal(4, #shown)
        local blends = {}
        for _, region in ipairs(shown) do
            blends[region:GetBlendMode()] = true
            assert.are.equal(FOLDER, string.sub(region:GetTexture(), 1, #FOLDER))
            -- 24 units at 1 pixel per unit picks the 32-pixel files.
            assert.truthy(string.find(region:GetTexture(), "-32.tga", 1, true))
        end
        assert.is_true(blends.ADD)
        assert.is_true(blends.BLEND)
        assert.are.equal(0, #session:errors())
    end)

    it("tints a mono icon with opts.color and desaturates with opts.desaturate", function()
        local session, VCL = boot()
        VCL.IconSets.Add(mono())
        local frame, made = spyFrame(session)
        assert.is_true(
            VCL.IconSets.Apply(frame, "vault-mono:bags", { size = 48, color = "#ff0000", desaturate = true })
        )
        local region = made[1]
        local r, g, b = region:GetVertexColor()
        assert.are.equal(1, r)
        assert.are.equal(0, g)
        assert.are.equal(0, b)
        assert.are.equal(1, region:GetDesaturation())
        assert.truthy(string.find(region:GetTexture(), "bags-64.tga", 1, true))
    end)

    it("picks the file by physical pixels: 24 units at 1.5 pixels a unit take the 64 file", function()
        local session, VCL = boot()
        session.world.pixelsPerUnit = 1.5
        VCL.IconSets.Add(mono())
        local frame, made = spyFrame(session)
        VCL.IconSets.Apply(frame, "vault-mono:bags", { size = 24 })
        assert.truthy(string.find(made[1]:GetTexture(), "bags-64.tga", 1, true))
    end)

    it("draws the base layer onto a texture, the gradient for a color icon", function()
        local session, VCL = boot()
        VCL.IconSets.Add(color())
        local frame = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        local texture = frame:CreateTexture()
        assert.is_true(VCL.IconSets.Apply(texture, "vault-color:bags", { size = 16 }))
        assert.are.equal(FOLDER .. "\\mono\\bags-32.tga", texture:GetTexture())
        -- The recipe's VERTICAL gradient: `from` is the bottom (min) color, `to` the top (max).
        local gradient = texture._gradient
        assert.is_not_nil(gradient)
        assert.are.equal("VERTICAL", gradient[1])
        assert.are.same({ VCL.Color.Resolve("azure-45") }, gradient[2])
        assert.are.same({ VCL.Color.Resolve("azure-70") }, gradient[3])
        assert.are.equal(0, #session:errors())
    end)

    it("draws a recipe with no keys onto a texture: the first layer that draws the base file", function()
        local session, VCL = boot()
        assert.is_true(VCL.IconSets.Add({
            id = "third",
            style = "color",
            contract = "0.9",
            folder = FOLDER,
            sizes = { 32 },
            icons = {
                bags = {
                    layers = { base = "mono\\bags", hi = "color\\bags-highlight" },
                    recipe = { { texture = "hi", blend = "ADD" }, { texture = "base", color = "black" } },
                },
            },
        }))
        local frame = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        local texture = frame:CreateTexture()
        assert.is_true(VCL.IconSets.Apply(texture, "third:bags", { size = 32 }))
        assert.are.equal(FOLDER .. "\\mono\\bags-32.tga", texture:GetTexture())
        assert.are.equal("BLEND", texture:GetBlendMode())
        local layers = VCL.IconSets.Layers("third:bags", 32)
        assert.are.equal("hi", layers[1].source)
        assert.are.equal("base", layers[2].source)
        assert.are.equal(0, #session:errors())
    end)

    it("keeps no table of the caller's: a later change to the recipe or to a layer changes nothing", function()
        local _, VCL = boot()
        local set = color()
        VCL.IconSets.Add(set)
        -- RECIPE is shared by every test: change it, read, then put it back.
        set.icons.bags.recipe[2].gradient.from = "black"
        set.icons.bags.recipe[1].inset[1] = 99
        local layers = VCL.IconSets.Layers("vault-color:bags", 64)
        RECIPE[2].gradient.from = "azure-45"
        RECIPE[1].inset[1] = 0.5
        assert.are.equal("azure-45", layers[2].gradient.from)
        assert.are.equal(0.5, layers[1].inset[1])
        layers[2].gradient.from = "black"
        assert.are.equal("azure-45", VCL.IconSets.Layers("vault-color:bags", 64)[2].gradient.from)
    end)

    it("empties the target and returns false for an unknown icon", function()
        local session, VCL = boot()
        VCL.IconSets.Add(mono())
        local frame, made = spyFrame(session)
        assert.is_true(VCL.IconSets.Apply(frame, "vault-mono:bags", { size = 16 }))
        assert.is_false(VCL.IconSets.Apply(frame, "vault-mono:nope", { size = 16 }))
        assert.are.equal(1, #made)
        for _, region in ipairs(made) do
            assert.is_false(region:IsShown())
        end
        local texture = frame:CreateTexture()
        assert.is_false(VCL.IconSets.Apply(texture, "nope:bags"))
        assert.is_false(VCL.IconSets.Apply(nil, "vault-mono:bags"))
    end)
end)

describe("VCL.IconSets in the contract and the .toc", function()
    local function read(path)
        local file = assert(io.open(path, "r"))
        local text = file:read("*a")
        file:close()
        return text
    end

    it("loads right after Core/Textures.lua", function()
        local toc = read("addons/VaultComponentsLib/VaultComponentsLib.toc")
        assert.truthy(string.find(toc, "Core\\Textures.lua\nCore\\IconSets.lua\n", 1, true))
    end)

    it("documents every function, since contract 0.9", function()
        local text = read("addons/VaultComponentsLib/contracts/VaultComponentsLib.lua")
        for _, name in ipairs({ "Add", "List", "Get", "Names", "Has", "Layers", "Apply" }) do
            assert.truthy(string.find(text, "function IconSetsApi." .. name .. "(", 1, true), name)
        end
        assert.truthy(string.find(text, "---@field IconSets VCL.IconSetsApi", 1, true))
        assert.truthy(string.find(text, "---@alias VCL.IconRef", 1, true))
    end)
end)
