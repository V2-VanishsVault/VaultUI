-- The V2 Color Palette (ADR-0023): every color against V2's own HEX file, the family list and
-- lookups, and custom families from VCL.RegisterColorFamily.

local HEX_FIXTURE = "tools/v2-palette/v2-color-palette-hex.css"

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib
end

-- name -> { r, g, b } in 0..255, in the file's order, from V2's HEX stylesheet.
local function readFixture()
    local file = assert(io.open(HEX_FIXTURE, "r"), "missing " .. HEX_FIXTURE)
    local css = file:read("*a")
    file:close()
    local colors, order = {}, {}
    for name, hex in string.gmatch(css, "%-%-([%l%d%-]+):%s*#(%x+);") do
        if #hex == 3 then
            hex = string.gsub(hex, "%x", "%0%0")
        end
        colors[name] = {
            tonumber(string.sub(hex, 1, 2), 16),
            tonumber(string.sub(hex, 3, 4), 16),
            tonumber(string.sub(hex, 5, 6), 16),
        }
        order[#order + 1] = name
    end
    return colors, order
end

local STEPS = { "05", "10", "15", "20", "25", "30", "35", "40", "45", "50" }
for step = 55, 95, 5 do
    STEPS[#STEPS + 1] = tostring(step)
end

describe("the V2 palette", function()
    it("matches all 572 colors of V2's HEX file within 1/255 per channel", function()
        local _, VCL = boot()
        local fixture, order = readFixture()
        assert.are.equal(572, #order)
        for _, name in ipairs(order) do
            local r, g, b = VCL.Palette.Get(name)
            assert.is_not_nil(r, name)
            local want = fixture[name]
            for i, channel in ipairs({ r, g, b }) do
                assert.near(want[i], channel * 255, 1, name .. " channel " .. i)
            end
        end
    end)

    it("lists V2's 30 families in the HEX file's display order, with display names", function()
        local _, VCL = boot()
        local _, order = readFixture()
        local expected = {}
        for _, name in ipairs(order) do
            local family = string.match(name, "^(%l+)%-%d%d$")
            if family and expected[#expected] ~= family then
                expected[#expected + 1] = family
            end
        end
        local families = VCL.Palette.Families()
        assert.are.equal(30, #families)
        for i, family in ipairs(families) do
            assert.are.equal(expected[i], family.name)
            assert.are.equal(string.upper(string.sub(family.name, 1, 1)) .. string.sub(family.name, 2), family.label)
            assert.is_true(VCL.Palette.Has(family.name))
            assert.is_true(VCL.Palette.IsV2(family.name))
            assert.is_false(VCL.Palette.IsCustom(family.name))
            assert.are.equal(family.label, VCL.Palette.Label(family.name))
        end
        assert.are.equal("crimson", families[1].name)
        assert.are.equal("neutral", families[30].name)
        -- Callers get copies.
        families[1].name = "changed"
        assert.are.equal("crimson", VCL.Palette.Families()[1].name)
    end)

    it("has 19 two-digit steps, darkest first, plus white and black", function()
        local _, VCL = boot()
        assert.are.same(STEPS, VCL.Palette.Steps())
        local L05 = VCL.Palette.OKLCH("azure-05")
        local L95 = VCL.Palette.OKLCH("azure-95")
        assert.is_true(L05 < L95)
        assert.are.same({ 0.144, 0.03, 99.5 }, { VCL.Palette.OKLCH("amber-05") })
        assert.are.same({ 0, 0, 0 }, { VCL.Palette.Get("black") })
        assert.is_not_nil(VCL.Palette.Get("white"))
        assert.is_false(VCL.Palette.Has("white"))
        for _, bad in ipairs({ "azure-5", "azure-100", "nope-50", "zinc-950", "", 42 }) do
            assert.is_nil(VCL.Palette.Get(bad), tostring(bad))
            assert.is_nil(VCL.Palette.OKLCH(bad), tostring(bad))
        end
        assert.is_false(VCL.Palette.Has("zinc"))
        assert.is_nil(VCL.Palette.Label("zinc"))
    end)
end)

describe("custom color families", function()
    it("build 19 steps with V2's average lightness, at the seed's hue, inside sRGB", function()
        local _, VCL, ns = boot()
        assert.is_true(VCL.RegisterColorFamily("mine", "#ff8800"))
        assert.is_true(VCL.Palette.Has("mine"))
        assert.is_true(VCL.Palette.IsCustom("mine"))
        assert.is_false(VCL.Palette.IsV2("mine"))
        assert.are.equal("mine", VCL.Palette.Label("mine"))
        local _, seedC, seedH = VCL.Color.ToOKLCH(VCL.Color.FromHex("#ff8800"))
        local V2 = ns.V2Palette
        for _, step in ipairs(STEPS) do
            local name = "mine-" .. step
            local L, C, H = VCL.Palette.OKLCH(name)
            assert.are.equal(V2.custom.lightness[step], L, name)
            assert.near(seedH, H, 0.000001, name)
            -- Chroma follows V2's curve scaled to the seed, lowered only to fit sRGB.
            assert.is_true(C <= seedC * V2.custom.chroma[step] + 0.000001, name)
            local r, g, b = VCL.Palette.Get(name)
            for _, channel in ipairs({ r, g, b }) do
                assert.is_true(channel >= 0 and channel <= 1, name)
            end
            -- The stored color really has that lightness and hue: fitting kept them.
            local cL, _, cH = VCL.Color.ToOKLCH(r, g, b)
            assert.near(L, cL, 0.001, name)
            if C > 0.01 then
                assert.near(H, cH, 0.5, name)
            end
        end
        local previous = VCL.Palette.OKLCH("mine-05")
        for i = 2, #STEPS do
            local L = VCL.Palette.OKLCH("mine-" .. STEPS[i])
            assert.is_true(L > previous)
            previous = L
        end
        -- Custom families are not listed among V2's families.
        assert.are.equal(30, #VCL.Palette.Families())
    end)

    it("peak at the seed's chroma where it fits", function()
        local _, VCL, ns = boot()
        VCL.RegisterColorFamily("soft", { 0.6, 0.05, 250 })
        local peak
        for step, value in pairs(ns.V2Palette.custom.chroma) do
            if value == 1 then
                peak = step
            end
        end
        local L, C, H = VCL.Palette.OKLCH("soft-" .. peak)
        assert.are.equal(ns.V2Palette.custom.lightness[peak], L)
        assert.near(0.05, C, 0.000001)
        assert.are.equal(250, H)
    end)

    it("make grays from white, black and gray seeds", function()
        local _, VCL = boot()
        for _, hex in ipairs({ "#ffffff", "#000000", "#808080", "#FFF" }) do
            VCL.RegisterColorFamily("g", hex)
            for _, step in ipairs(STEPS) do
                local _, C = VCL.Palette.OKLCH("g-" .. step)
                assert.are.equal(0, C, hex .. " " .. step)
            end
        end
    end)

    it("accept OKLCH values and wrap the hue", function()
        local _, VCL = boot()
        VCL.RegisterColorFamily("teal2", { 0.6, 0.1, -30 })
        local _, _, H = VCL.Palette.OKLCH("teal2-50")
        assert.are.equal(330, H)
    end)

    it("refuse bad names, V2's names and reserved names", function()
        local _, VCL = boot()
        for _, name in ipairs({ "Mine", "my-family", "my family", "9lives", "", "mine!" }) do
            assert.has_error(function()
                VCL.RegisterColorFamily(name, "#ff0000")
            end, "lower-case letters and digits")
        end
        assert.has_error(function()
            VCL.RegisterColorFamily(nil, "#ff0000")
        end, "lower-case letters and digits")
        assert.has_error(function()
            VCL.RegisterColorFamily("azure", "#ff0000")
        end, "is a V2 family")
        for _, name in ipairs({ "white", "black", "transparent" }) do
            assert.has_error(function()
                VCL.RegisterColorFamily(name, "#ff0000")
            end, "is reserved")
        end
        assert.is_true(VCL.RegisterColorFamily("brand2", "#ff0000"))
    end)

    it("refuse bad colors", function()
        local _, VCL = boot()
        for _, color in ipairs({ "#12", "#12345", "#ff000080", "ff0000", "red", "#gggggg" }) do
            assert.has_error(function()
                VCL.RegisterColorFamily("bad", color)
            end, "hex color")
        end
        for _, color in ipairs({ { 0.5, 0.1 }, { "0.5", 0.1, 30 }, { 0 / 0, 0.1, 30 } }) do
            assert.has_error(function()
                VCL.RegisterColorFamily("bad", color)
            end, "three numbers")
        end
        for _, color in ipairs({ { 1.5, 0.1, 30 }, { 0.5, -0.1, 30 } }) do
            assert.has_error(function()
                VCL.RegisterColorFamily("bad", color)
            end, "lightness must be 0 to 1")
        end
        assert.has_error(function()
            VCL.RegisterColorFamily("bad", 42)
        end, "hex string or { L, C, H }")
        assert.is_false(VCL.Palette.Has("bad"))
    end)

    it("work as color references, and re-registering replaces the family and restyles", function()
        local session, VCL = boot()
        VCL.RegisterColorFamily("brand", "#ff0000")
        -- Ghost has no frame, so the part's bg is the outer fill (a framed variant paints it on
        -- box.inner).
        local button =
            VCL.Button(session.env.UIParent, { label = "x", variant = "ghost", parts = { root = { bg = "brand-50" } } })
        local red = { VCL.Palette.Get("brand-50") }
        assert.are.same({ red[1], red[2], red[3], 1 }, button.vcl.box.fill._color)
        assert.are.same({ red[1], red[2], red[3], 0.5 }, { VCL.Color.Resolve("brand-50/50") })
        VCL.RegisterColorFamily("brand", "#0000ff")
        local blue = { VCL.Palette.Get("brand-50") }
        assert.is_true(blue[3] > blue[1])
        session:flush()
        assert.are.same({ blue[1], blue[2], blue[3], 1 }, button.vcl.box.fill._color)
    end)
end)
