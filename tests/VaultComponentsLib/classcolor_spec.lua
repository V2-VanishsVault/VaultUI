-- Class colors (Core/ClassColor.lua) and the color references that use them.

local function boot(opts)
    local session = Harness.new(opts):boot({ "VaultComponentsLib" })
    local ns = session.ns.VaultComponentsLib
    return session, session.env.LibStub("VaultComponentsLib-1.0"), ns, session.env
end

describe("class colors", function()
    it("lists the classes the client reports, in its order, skipping missing ids", function()
        local _, VCL = boot()
        local files = VCL.ClassFiles()
        assert.are.same(
            { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" },
            files
        )
        files[1] = "CHANGED"
        assert.are.equal("WARRIOR", VCL.ClassFiles()[1])
    end)

    it("follows whatever classes the client has, naming none itself", function()
        local session, VCL, ns = boot()
        session.world.classInfo[6] = { "Death Knight", "DEATHKNIGHT", { 0.77, 0.12, 0.23 } }
        session.world.classInfo[2] = nil
        ns.ClassColor.Refresh()
        local files = VCL.ClassFiles()
        assert.are.equal("DEATHKNIGHT", files[5])
        assert.are.equal("HUNTER", files[2])
        assert.are.same({ 0.77, 0.12, 0.23, 1 }, { VCL.ClassColor("DEATHKNIGHT") })
    end)

    it("reads colors from C_ClassColor, and the player's class", function()
        local _, VCL, ns = boot()
        local r, g, b, a = VCL.ClassColor("MAGE")
        assert.are.same({ 0.25, 0.78, 0.92, 1 }, { r, g, b, a })
        assert.are.same({ VCL.ClassColor("WARRIOR") }, { VCL.ClassColor("player") })
        assert.is_nil(VCL.ClassColor("NOPE"))
        assert.is_nil(VCL.ClassColor(nil))
        assert.is_true(ns ~= nil)
    end)

    it("falls back to RAID_CLASS_COLORS when C_ClassColor is missing", function()
        local _, VCL, ns, env = boot()
        env.C_ClassColor = nil
        env.RAID_CLASS_COLORS = { MAGE = { r = 0.1, g = 0.2, b = 0.3 } }
        ns.ClassColor.Refresh()
        assert.are.same({ 0.1, 0.2, 0.3, 1 }, { VCL.ClassColor("MAGE") })
    end)

    it("prefers CUSTOM_CLASS_COLORS, read only, and repaints when its callback fires", function()
        local session, VCL, ns, env = boot()
        local callbacks = {}
        local custom = {
            MAGE = { r = 0.5, g = 0.5, b = 0.5 },
            RegisterCallback = function(self, fn)
                assert.are.equal(env.CUSTOM_CLASS_COLORS, self)
                callbacks[#callbacks + 1] = fn
            end,
        }
        env.CUSTOM_CLASS_COLORS = custom
        session:fire("ADDON_LOADED", "ClassColors")
        assert.are.equal(1, #callbacks)
        assert.are.same({ 0.5, 0.5, 0.5, 1 }, { VCL.ClassColor("MAGE") })
        local before = ns.Style.Generation()
        custom.MAGE = { r = 0.9, g = 0.1, b = 0.1 }
        callbacks[1]()
        assert.are.same({ 0.9, 0.1, 0.1, 1 }, { VCL.ClassColor("MAGE") })
        assert.is_true(ns.Style.Generation() > before)
        -- It never writes into the other AddOn's table.
        local keys = {}
        for k in pairs(custom) do
            keys[#keys + 1] = k
        end
        table.sort(keys)
        assert.are.same({ "MAGE", "RegisterCallback" }, keys)
    end)

    it("drops stale colors when a cache miss is the first to see CUSTOM_CLASS_COLORS", function()
        local session, VCL, _, env = boot()
        local texture = env.CreateFrame("Frame", nil, env.UIParent):CreateTexture(nil, "ARTWORK")
        VCL.Paint(texture, "class:MAGE")
        assert.are.same({ 0.25, 0.78, 0.92, 1 }, texture._vertex)
        env.CUSTOM_CLASS_COLORS = { MAGE = { r = 0.1, g = 0.2, b = 0.3 }, WARRIOR = { r = 0.9, g = 0.9, b = 0.9 } }
        assert.are.same({ 0.9, 0.9, 0.9, 1 }, { VCL.ClassColor("WARRIOR") })
        session:fire("ADDON_LOADED", "Late")
        session:fire("PLAYER_LOGIN")
        session:flush()
        assert.are.same({ 0.1, 0.2, 0.3, 1 }, { VCL.ClassColor("MAGE") })
        assert.are.same({ 0.1, 0.2, 0.3, 1 }, texture._vertex)
    end)

    it("ignores secret numbers in a custom color", function()
        local _, VCL, ns, env = boot()
        env.CUSTOM_CLASS_COLORS = { MAGE = { r = Harness.secret(0.5), g = 0.5, b = 0.5 } }
        ns.ClassColor.Refresh()
        assert.are.same({ 0.25, 0.78, 0.92, 1 }, { VCL.ClassColor("MAGE") })
    end)
end)

describe("class color references", function()
    it("resolve class:FILE, class:player and $class.FILE anywhere a color does", function()
        local _, VCL, ns = boot()
        local tokens = ns.Style.Tokens("Base")
        assert.are.same({ 0.25, 0.78, 0.92, 1 }, { ns.Color.Resolve("class:MAGE", tokens) })
        assert.are.same({ 0.25, 0.78, 0.92, 1 }, { ns.Color.Resolve("$class.MAGE", tokens) })
        assert.are.same({ 0.25, 0.78, 0.92, 0.5 }, { ns.Color.Resolve("$class.MAGE/50", tokens) })
        assert.are.same({ VCL.ClassColor("WARRIOR") }, { ns.Color.Resolve("class:player", tokens) })
        assert.is_nil(ns.Color.Resolve("class:NOPE", tokens))
    end)

    it("lets a style override a class token", function()
        local _, VCL, ns = boot()
        VCL.RegisterStyle("Mine", { tokens = { color = { ["class.MAGE"] = "azure-50" } } })
        local tokens = ns.Style.Tokens("Mine")
        assert.are.same({ ns.Color.Resolve("azure-50") }, { ns.Color.Resolve("$class.MAGE", tokens) })
    end)
end)
