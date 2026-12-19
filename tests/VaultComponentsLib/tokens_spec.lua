-- The non-color tokens from V2's primitives: Palettes/V2/Primitives.lua against V2's own JSON,
-- every derived scale against its formula (calculated here, independently of Core/Tokens.lua),
-- the rem constant, and every token name the recipes use.
local Json = dofile("tests/lib/json.lua")

local DIR = "tools/v2-palette/"
local primitives = Json.read(DIR .. "primitives.tokens.json")
local layout = Json.read(DIR .. "layout.tokens.json")
local scale = Json.read(DIR .. "scale.tokens.json")
local fonts = Json.read(DIR .. "fonts.tokens.json")

local function boot(names)
    local session = Harness.new():boot(names or { "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib
end

local function round(x)
    return math.floor(x + 0.5)
end

-- A V2 dimension in UI units, at `remUnits` per rem (a px is 1/remRoot rem).
local function units(dim, remUnits)
    if dim.unit == "px" then
        return dim.value * remUnits / scale.fluid.remRoot["$value"].value
    end
    assert(dim.unit == "rem", "unexpected unit " .. tostring(dim.unit))
    return dim.value * remUnits
end

-- The expected scales, straight from the JSON and the formulas in the lead's decisions.
local function expected(remUnits)
    local out = { space = { ["0"] = 0 }, fontSize = {}, lineHeight = {}, duration = { instant = 0 }, opacity = {} }
    for key, token in pairs(primitives.spacing) do
        if string.sub(key, 1, 1) ~= "$" then
            out.space[key] = round(units(token["$value"], remUnits))
        end
    end
    local r = units(layout.layout.radius["$value"], remUnits)
    out.radius = {
        none = 0,
        sm = math.max(0, round(r - 4)),
        md = math.max(0, round(r - 2)),
        lg = round(r),
        xl = round(r + 4),
        full = 9999,
    }
    local base = units(scale.fluid.baseMin["$value"], remUnits)
    local ratio = scale.fluid.scaleMin["$value"]
    for name, token in pairs(scale.tailwind) do
        if string.sub(name, 1, 1) ~= "$" then
            local step = token["$value"]
            local size = base * ratio ^ step
            out.fontSize[name] = round(size)
            out.lineHeight[name] = round(size * (scale.step[tostring(step)].lineHeight["$value"] - 1))
        end
    end
    for name, token in pairs(primitives.motion) do
        if string.sub(name, 1, 1) ~= "$" then
            assert(token["$value"].unit == "ms")
            out.duration[name] = token["$value"].value / 1000
        end
    end
    for name, token in pairs(primitives.opacity) do
        if string.sub(name, 1, 1) ~= "$" then
            out.opacity[name] = token["$value"]
        end
    end
    out.shadow = {}
    for name, token in pairs(primitives.elevation) do
        if string.sub(name, 1, 1) ~= "$" then
            local v = token["$value"]
            out.shadow[name] = {
                oklch = v.color.components,
                alpha = v.color.alpha,
                offsetX = round(units(v.offsetX, remUnits)),
                offsetY = round(units(v.offsetY, remUnits)),
                blur = round(units(v.blur, remUnits)),
                spread = round(units(v.spread, remUnits)),
            }
        end
    end
    return out
end

local function checkScales(tokens, want)
    for _, scaleName in ipairs({ "space", "radius", "fontSize", "lineHeight", "duration", "opacity" }) do
        assert.are.same(want[scaleName], tokens[scaleName], scaleName)
    end
    local count = 0
    for name, w in pairs(want.shadow) do
        count = count + 1
        local s = tokens.shadow[name]
        assert.are.equal("table", type(s), "shadow " .. name)
        for _, key in ipairs({ "offsetX", "offsetY", "blur", "spread" }) do
            assert.are.equal(w[key], s[key], "shadow " .. name .. " " .. key)
        end
        -- The color is the mode's preset color token (ADR-0042); "Shadow colors per mode" checks it.
        assert.are.equal("$shadow-" .. name, s.color, "shadow " .. name .. " color")
    end
    assert.is_true(count >= 2, "V2 has at least the surface and floating shadows")
end

describe("V2 primitives", function()
    it("Primitives.lua holds V2's raw values exactly as the JSON has them", function()
        local _, _, ns = boot()
        local P = ns.V2Primitives
        assert.are.equal(12, P.remUnits)
        for key, token in pairs(primitives.spacing) do
            if string.sub(key, 1, 1) ~= "$" then
                assert.are.equal(token["$value"].value, P.spacing[key], "spacing " .. key)
            end
        end
        assert.are.equal(layout.layout.radius["$value"].value, P.radius)
        assert.are.equal(scale.fluid.baseMin["$value"].value, P.type.baseMin)
        assert.are.equal(scale.fluid.scaleMin["$value"], P.type.scaleMin)
        assert.are.equal(scale.fluid.baseMax["$value"].value, P.type.baseMax)
        assert.are.equal(scale.fluid.scaleMax["$value"], P.type.scaleMax)
        for step, data in pairs(scale.step) do
            assert.are.equal(data.lineHeight["$value"], P.type.steps[step].lineHeight, "lineHeight " .. step)
            if data.letterSpacingEm then
                assert.are.equal(data.letterSpacingEm["$value"], P.type.steps[step].letterSpacingEm)
            end
        end
        for name, token in pairs(scale.tailwind) do
            if string.sub(name, 1, 1) ~= "$" then
                assert.are.equal(token["$value"], P.type.names[name], "name " .. name)
            end
        end
        for name, token in pairs(primitives.motion) do
            if string.sub(name, 1, 1) ~= "$" then
                assert.are.equal(token["$value"].value, P.motion[name])
            end
        end
        for name, token in pairs(fonts.font) do
            assert.are.same(token["$value"], P.fonts.families[name], "font " .. name)
        end
    end)

    it("derives every scale with the formulas, at 12 UI units per rem", function()
        local _, _, ns = boot()
        checkScales(ns.Style.Tokens("Base"), expected(12))
    end)

    it("gives the values the decisions name", function()
        local _, _, ns = boot()
        local t = ns.Style.Tokens("Base")
        assert.are.same({
            ["0"] = 0,
            ["1"] = 3,
            ["2"] = 6,
            ["3"] = 9,
            ["4"] = 12,
            ["6"] = 18,
            ["8"] = 24,
            ["12"] = 36,
            ["16"] = 48,
        }, t.space)
        assert.are.same({ none = 0, sm = 4, md = 6, lg = 8, xl = 12, full = 9999 }, t.radius)
        assert.are.same(
            { xs = 8, sm = 10, base = 12, lg = 14, xl = 17, ["2xl"] = 21, ["3xl"] = 25, ["4xl"] = 30 },
            t.fontSize
        )
        assert.are.same({ instant = 0, fast = 0.12, standard = 0.2, emphasis = 0.32 }, t.duration)
        assert.are.same({ disabled = 0.5, muted = 0.72, overlay = 0.88 }, t.opacity)
        assert.are.same({ offsetX = 0, offsetY = 3, blur = 9, spread = 0 }, {
            offsetX = t.shadow.surface.offsetX,
            offsetY = t.shadow.surface.offsetY,
            blur = t.shadow.surface.blur,
            spread = t.shadow.surface.spread,
        })
        assert.are.equal(-3, t.shadow.floating.spread)
    end)

    it("gives the web look's border widths: physical pixels or snapped UI units (since contract 0.8)", function()
        local _, _, ns = boot()
        for _, mode in ipairs({ "dark", "light" }) do
            assert.are.same({
                none = 0,
                hairline = 1,
                thin = 1,
                DEFAULT = { units = 1.5 },
                thick = { units = 2.25 },
            }, ns.Style.Tokens("Base", mode).borderWidth, mode)
        end
    end)

    it("rescales every derived size when remUnits changes", function()
        local _, _, ns = boot()
        local before = ns.Tokens.Defaults()
        ns.V2Primitives.remUnits = 16
        local after = ns.Tokens.Defaults()
        checkScales(after, expected(16))
        -- Every rem-based value moved (zero stays zero; full and durations do not depend on rem).
        for _, scaleName in ipairs({ "space", "fontSize" }) do
            for name, value in pairs(before[scaleName]) do
                if value ~= 0 then
                    assert.is_true(after[scaleName][name] > value, scaleName .. " " .. name)
                end
            end
        end
        for _, name in ipairs({ "sm", "md", "lg", "xl" }) do
            assert.is_true(after.radius[name] > before.radius[name], "radius " .. name)
        end
        assert.is_true(after.shadow.floating.blur > before.shadow.floating.blur)
        assert.are.same(before.duration, after.duration)
    end)

    it("converts px lengths through remRoot, so they scale with remUnits too", function()
        -- V2's own shadows have only 0 px lengths, so swap in one with non-zero px values.
        local _, _, ns = boot()
        local v2 = ns.V2Primitives
        local surface = v2.elevation.surface
        v2.elevation = {
            test = {
                color = surface.color,
                alpha = surface.alpha,
                offsetX = { value = 4, unit = "px" },
                offsetY = { value = 8, unit = "px" },
                blur = { value = 0.5, unit = "rem" },
                spread = { value = -2, unit = "px" },
            },
        }
        local remRoot = v2.type.remRoot
        assert.are.equal(16, remRoot)
        local at12 = ns.Tokens.Defaults().shadow.test
        -- 4 px = 0.25 rem = 3 units; 8 px = 6; -2 px = -1.5, which rounds up to -1.
        assert.are.same({ 3, 6, 6, -1 }, { at12.offsetX, at12.offsetY, at12.blur, at12.spread })
        v2.remUnits = 16
        local at16 = ns.Tokens.Defaults().shadow.test
        assert.are.same({ 4, 8, 8, -2 }, { at16.offsetX, at16.offsetY, at16.blur, at16.spread })
    end)
end)

-- Fields that name a token, and the token scale each one names.
local FIELD_SCALE = {
    radius = "radius",
    fontSize = "fontSize",
    lineHeight = "lineHeight",
    opacity = "opacity",
    height = "size",
    paddingX = "space",
    duration = "duration",
    -- Since contract 0.7: icon size, Separator thickness, container inset and gap.
    size = "iconSize",
    thickness = "borderWidth",
    inset = "space",
    gap = "space",
}

-- Checks every token name in one part's fields. Numbers pass through Style.Scale unchanged.
local function checkPart(tokens, where, fields)
    if type(fields) ~= "table" then
        return
    end
    for field, value in pairs(fields) do
        local scaleName = FIELD_SCALE[field]
        if scaleName and type(value) == "string" then
            assert.is_not_nil(tokens[scaleName][value], where .. "." .. field .. ' = "' .. value .. '"')
        end
        if (field == "border" or field == "ring") and type(value) == "table" and type(value.width) == "string" then
            assert.is_not_nil(tokens.borderWidth[value.width], where .. "." .. field .. ".width")
        end
        if field == "shadow" and value then
            local preset = type(value) == "table" and value.preset or value
            if type(preset) == "string" then
                assert.is_not_nil(tokens.shadow[preset], where .. ".shadow")
            end
        end
    end
end

local function checkParts(tokens, where, parts)
    for part, fields in pairs(parts or {}) do
        if part ~= "when" then
            checkPart(tokens, where .. "." .. part, fields)
        end
    end
end

local function checkRecipe(tokens, label, recipe)
    checkParts(tokens, label .. ".base", recipe.base)
    for axis, values in pairs(recipe.variants or {}) do
        for value, parts in pairs(values) do
            checkParts(tokens, label .. ".variants." .. axis .. "." .. value, parts)
        end
    end
    for state, parts in pairs(recipe.states or {}) do
        checkParts(tokens, label .. ".states." .. state, parts)
    end
    for i, entry in ipairs(recipe.compoundVariants or {}) do
        checkParts(tokens, label .. ".compoundVariants[" .. i .. "]", entry)
    end
end

describe("recipe tokens", function()
    it("every token name in every recipe of every style resolves, in both modes", function()
        local session = boot({ "VaultComponentsLib", "VaultUI", "!LightningBug" })
        local ns = session.ns.VaultComponentsLib
        -- VaultUI registers its style at load; Lightning Bug registers none but must load beside them.
        assert.is_true(ns.Style.Has("VaultUI"), "VaultUI registered its style")
        local styles = { "Base", "VaultUI" }
        -- Every component Base has a recipe for (Styles/Base/<Name>.lua), Button included.
        local components = {}
        for name in pairs(ns.BaseRecipes) do
            components[#components + 1] = name
        end
        table.sort(components)
        assert.is_true(#components >= 1 and ns.BaseRecipes.Button ~= nil, "Base has the Button recipe")
        for _, styleName in ipairs(styles) do
            for _, mode in ipairs({ "dark", "light" }) do
                local tokens = ns.Style.Tokens(styleName, mode)
                for _, component in ipairs(components) do
                    local recipe = ns.Style.Recipe(styleName, component)
                    assert.are.equal("table", type(recipe), styleName .. " " .. component)
                    checkRecipe(tokens, styleName .. "/" .. mode .. " " .. component, recipe)
                end
            end
        end
    end)

    it("Lightning Bug's buttons (secondary, sm) get their height, padding and label size", function()
        local _, VCL, ns = boot()
        local r = VCL.ResolveStyle("Base", "Button", { variant = "secondary", size = "sm" })
        local tokens = ns.Style.Tokens("Base")
        assert.are.equal(26, ns.Style.Scale(tokens, "size", r.parts.root.height))
        assert.are.equal(9, ns.Style.Scale(tokens, "space", r.parts.root.paddingX))
        assert.are.equal(10, ns.Style.Scale(tokens, "fontSize", r.parts.label.fontSize))
    end)

    -- Pins the label size of each Button size in both shipped styles, so a change to the type
    -- scale or to remUnits cannot shrink button text unnoticed. Change these on purpose only.
    it("pins every Button size's label font size", function()
        local session = boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultComponentsLib
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        local want = { sm = 10, md = 12, lg = 14 }
        for _, styleName in ipairs({ "Base", "VaultUI" }) do
            local tokens = ns.Style.Tokens(styleName)
            for size, px in pairs(want) do
                local r = VCL.ResolveStyle(styleName, "Button", { size = size })
                local got = ns.Style.Scale(tokens, "fontSize", r.parts.label.fontSize)
                assert.are.equal(px, got, styleName .. " Button size " .. size)
            end
        end
    end)
end)

describe("iconSize tokens", function()
    it("are the library's own icon sizes, in every style and mode (since contract 0.7)", function()
        local session = boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultComponentsLib
        local want = { xs = 12, sm = 14, md = 16, lg = 20, xl = 24 }
        assert.are.same(want, ns.Tokens.Defaults().iconSize)
        for _, styleName in ipairs({ "Base", "VaultUI" }) do
            for _, mode in ipairs({ "dark", "light" }) do
                local tokens = ns.Style.Tokens(styleName, mode)
                assert.are.same(want, tokens.iconSize, styleName .. "/" .. mode)
                assert.are.equal(20, ns.Style.Scale(tokens, "iconSize", "lg"))
                assert.are.equal(18, ns.Style.Scale(tokens, "iconSize", 18))
            end
        end
    end)

    it("do not change with remUnits, like size", function()
        local _, _, ns = boot()
        local v2 = ns.V2Primitives
        local saved = v2.remUnits
        v2.remUnits = 16
        local tokens = ns.Tokens.Defaults()
        v2.remUnits = saved
        assert.are.equal(16, tokens.iconSize.md)
        assert.are.equal(32, tokens.size.md)
    end)
end)

-- Relative luminance (WCAG) of an sRGB color, and the color a shadow at full texture strength
-- leaves on a background: the same blend the client does for a BLEND texture.
local function luminance(r, g, b)
    local function lin(c)
        if c <= 0.04045 then
            return c / 12.92
        end
        return ((c + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
end

local function shadowOver(ns, tokens, preset)
    local br, bg, bb = ns.Color.Resolve("$background", tokens)
    local r, g, b, a = ns.Color.Resolve(tokens.shadow[preset].color, tokens)
    return luminance(br, bg, bb), luminance(br + (r - br) * a, bg + (g - bg) * a, bb + (b - bb) * a)
end

describe("Shadow colors per mode (ADR-0042)", function()
    it("keeps V2's own elevation colors in light mode, exactly", function()
        local session = boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultComponentsLib
        for _, styleName in ipairs({ "Base", "VaultUI" }) do
            local tokens = ns.Style.Tokens(styleName, "light")
            for name, def in pairs(ns.V2Primitives.elevation) do
                local r, g, b = ns.Color.FromOKLCH(def.color[1], def.color[2], def.color[3])
                assert.are.same(
                    { r, g, b, def.alpha },
                    { ns.Color.Resolve(tokens.shadow[name].color, tokens) },
                    styleName .. " " .. name
                )
            end
        end
    end)

    it("draws every preset in the mode's $shadow color in dark mode", function()
        local session = boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultComponentsLib
        for _, styleName in ipairs({ "Base", "VaultUI" }) do
            local tokens = ns.Style.Tokens(styleName, "dark")
            local want = { ns.Color.Resolve("$shadow", tokens) }
            assert.are.same({ 0, 0, 0, 0.6 }, want)
            for name in pairs(ns.V2Primitives.elevation) do
                assert.are.same(want, { ns.Color.Resolve(tokens.shadow[name].color, tokens) }, styleName .. " " .. name)
            end
        end
    end)

    it("darkens the dark background visibly: at least a third less luminance under a full shadow", function()
        local _, _, ns = boot()
        local tokens = ns.Style.Tokens("Base", "dark")
        for name in pairs(ns.V2Primitives.elevation) do
            local before, after = shadowOver(ns, tokens, name)
            -- V2's dark blue at 18-24% left the luminance where it was (0.0071 to 0.0071).
            assert.is_true(after < before * 2 / 3, name .. ": " .. before .. " to " .. after)
        end
    end)

    it("follows a style's own $shadow in dark mode and its preset tokens in either mode", function()
        local _, VCL, ns = boot()
        VCL.RegisterStyle("Shade", {
            tokens = { color = { shadow = "black/80" } },
            modes = { light = { color = { ["shadow-floating"] = "black/10" } } },
        })
        local dark = ns.Style.Tokens("Shade", "dark")
        assert.are.same({ 0, 0, 0, 0.8 }, { ns.Color.Resolve(dark.shadow.surface.color, dark) })
        local light = ns.Style.Tokens("Shade", "light")
        assert.are.same({ 0, 0, 0, 0.1 }, { ns.Color.Resolve(light.shadow.floating.color, light) })
    end)
end)

describe("font tokens (since contract 0.8)", function()
    it("default every font token to the game font, with fontNormalize on", function()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        local ns = session.ns.VaultComponentsLib
        local defaults = ns.Tokens.Defaults()
        assert.same(
            { sans = "game", sansBold = "game", mono = "game", condensed = "game", display = "game" },
            defaults.font
        )
        assert.is_true(defaults.fontNormalize)
        local base = ns.Style.Tokens("Base")
        assert.same(defaults.font, base.font)
        assert.is_true(base.fontNormalize)
    end)
end)
