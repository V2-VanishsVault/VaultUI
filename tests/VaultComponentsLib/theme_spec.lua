-- VCL.Theme (ADR-0023): V2's role map with any family in any slot, the three contrast rules, the
-- list of adjustments, our hover and pressed fills, styles built from theme options, and the
-- library's default tokens. The expected role map is read straight from V2's theme files in
-- tools/v2-palette, not from the generated Palettes/V2/Palette.lua.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultComponentsLib
end

-- ADR-0023's slot table.
local SLOTS = {
    surface = {
        "background",
        "foreground",
        "card",
        "card-foreground",
        "popover",
        "popover-foreground",
        "muted",
        "muted-foreground",
        "border",
    },
    primary = { "primary", "primary-foreground", "input", "ring" },
    highlight = { "accent", "accent-foreground" },
    secondary = { "secondary", "secondary-foreground" },
    tertiary = { "tertiary", "tertiary-foreground" },
    destructive = { "destructive", "destructive-foreground" },
    success = { "success", "success-foreground" },
    warning = { "warning", "warning-foreground" },
    info = { "info", "info-foreground" },
}
local V2_DEFAULTS = {
    surface = "neutral",
    primary = "azure",
    highlight = "purple",
    secondary = "strawberry",
    tertiary = "purple",
    destructive = "crimson",
    success = "forest",
    warning = "amber",
    info = "sky",
}
local SLOT_OF = {}
for slot, roles in pairs(SLOTS) do
    for _, role in ipairs(roles) do
        SLOT_OF[role] = slot
    end
end

-- role -> "color.azure.45" / "color.white" / "semantic.destructive", from V2's theme file.
local function readTheme(mode)
    local path = "tools/v2-palette/theme-" .. mode .. ".tokens.json"
    local file = assert(io.open(path, "r"), "missing " .. path)
    local json = file:read("*a")
    file:close()
    -- Each "$value", wherever it sits inside its token's braces (DTCG lets "$type" or
    -- "$description" come first), belongs to the nearest key opened before it with no brace in
    -- between.
    local roles, count, values = {}, 0, 0
    local from = 1
    while true do
        local at, stop, value = string.find(json, '"%$value"%s*:%s*"{([^}]+)}"', from)
        if not at then
            break
        end
        values = values + 1
        local before = string.sub(json, 1, at - 1)
        local role
        for key, open in string.gmatch(before, '"([%l%d%-]+)"%s*:%s*{()') do
            if not string.find(before, "[{}]", open) then
                role = key
            end
        end
        if role then
            roles[role] = value
            count = count + 1
        end
        from = stop + 1
    end
    -- A token this reader missed would show up later as a puzzling role count: fail here instead.
    assert(count == values, path .. ": read " .. count .. " roles but found " .. values .. ' "$value" entries')
    return roles, count
end

local V2_THEMES = {}
for _, mode in ipairs({ "dark", "light" }) do
    V2_THEMES[mode] = { readTheme(mode) }
end

-- The color a role starts from, before the contrast rules: V2's step with the slot's family.
local function startValue(mode, role, slots)
    local raw = V2_THEMES[mode][1][role]
    local family, step = string.match(raw, "^color%.(%l+)%.(%d%d)$")
    if family then
        local slot = SLOT_OF[role]
        if slot then
            assert(family == V2_DEFAULTS[slot], role .. " is not in its slot's V2 family")
            return slots[slot] .. "-" .. step
        end
        return family .. "-" .. step
    end
    local fixed = string.match(raw, "^color%.(%l+)$")
    if fixed then
        return fixed
    end
    return nil, string.match(raw, "^semantic%.(.+)$")
end

local function ratio(VCL, a, b)
    local r1, g1, b1 = VCL.Palette.Get(a)
    local r2, g2, b2 = VCL.Palette.Get(b)
    assert(r1 and r2, "not a palette color: " .. tostring(a) .. " or " .. tostring(b))
    return VCL.Color.Contrast(r1, g1, b1, r2, g2, b2)
end

local function luminance(VCL, ref)
    return VCL.Color.Luminance(VCL.Palette.Get(ref))
end

-- The fills that get hover and pressed colors, the slot each one's family comes from, and how
-- many steps each state moves away from the fill's text.
local STATE_FILLS = {
    primary = "primary",
    secondary = "secondary",
    tertiary = "tertiary",
    accent = "highlight",
    destructive = "destructive",
    error = "destructive",
    success = "success",
    warning = "warning",
    info = "info",
    muted = "surface",
}
-- How different each state must look from the resting fill (OKLab distance, ADR-0039).
local STATE_DISTANCE = { hover = 0.05, pressed = 0.10 }
local STEP_LIST = { "05", "10", "15", "20", "25", "30", "35", "40", "45", "50" }
for step = 55, 95, 5 do
    STEP_LIST[#STEP_LIST + 1] = tostring(step)
end
local STEP_POSITION = {}
for i, step in ipairs(STEP_LIST) do
    STEP_POSITION[step] = i
end

-- What a state fill should be, worked out on its own: `n` steps from the fill, away from the
-- text, on a scale of black (0), the 19 steps (1 to 19) and white (20).
-- OKLab distance between two palette colors as drawn (sRGB), worked out here on its own.
local function distance(VCL, a, b)
    local function lab(ref)
        local L, C, H = VCL.Color.ToOKLCH(VCL.Palette.Get(ref))
        return L, C * math.cos(math.rad(H)), C * math.sin(math.rad(H))
    end
    local L1, a1, b1 = lab(a)
    local L2, a2, b2 = lab(b)
    return math.sqrt((L1 - L2) ^ 2 + (a1 - a2) ^ 2 + (b1 - b2) ^ 2)
end

--- The hover and pressed fills the rule should pick: walking away from the text one step at a
--- time, the nearest that looks STATE_DISTANCE away from the fill (pressed: beyond hover), else
--- white or black.
local function expectedStateFills(VCL, family, fill, fg)
    local position
    if fill == "black" then
        position = 0
    elseif fill == "white" then
        position = 20
    else
        local step
        family, step = string.match(fill, "^(.-)%-(%d%d)$")
        position = STEP_POSITION[step]
    end
    local lf, lg = luminance(VCL, fill), luminance(VCL, fg)
    local dir = (lg < lf or (lg == lf and lf >= 0.179)) and 1 or -1
    local function at(p)
        if p <= 0 then
            return "black"
        elseif p >= 20 then
            return "white"
        end
        return family .. "-" .. STEP_LIST[p]
    end
    local last = dir == 1 and 20 or 0
    local result, p = {}, position
    for _, state in ipairs({ "hover", "pressed" }) do
        local pick = at(last)
        while p ~= last do
            p = p + dir
            if distance(VCL, fill, at(p)) >= STATE_DISTANCE[state] then
                pick = at(p)
                break
            end
        end
        if p == last and pick ~= at(last) then
            pick = at(last)
        end
        result[state] = pick
    end
    return result
end

-- The derived role names, written out here on their own (docs/plan/web-look.md section 3), in
-- the order Theme.DERIVED lists them.
local DERIVED = {}
for _, tone in ipairs({ "primary", "secondary", "tertiary", "success", "info", "warning", "destructive" }) do
    for _, suffix in ipairs({
        "-edge",
        "-face",
        "-face-shade",
        "-face-glow",
        "-face-hover-glow",
        "-face-hover-mid",
        "-face-foreground",
        "-face-tone",
    }) do
        DERIVED[#DERIVED + 1] = tone .. suffix
    end
end
for _, tint in ipairs({ "primary", "secondary", "tertiary" }) do
    for _, suffix in ipairs({ "-tint", "-tint-hover", "-tint-pressed", "-tint-border", "-tint-foreground" }) do
        DERIVED[#DERIVED + 1] = tint .. suffix
    end
end
for _, role in ipairs({ "primary-muted", "primary-muted-hover", "primary-muted-pressed" }) do
    DERIVED[#DERIVED + 1] = role
end
for _, role in ipairs({
    "ghost-hover",
    "ghost-pressed",
    "field",
    "field-hover",
    "field-pressed",
    "field-disabled",
    "field-ring",
    "outline-border",
    "destructive-field-border",
    "destructive-ring",
    "popover-ring",
    "hover-wash",
    "press-wash",
    "ripple",
    "switch-well",
    "switch-well-border",
    "switch-well-on",
    "switch-well-on-border",
    "switch-thumb-border",
    "switch-thumb-dark",
    "switch-thumb",
    "switch-thumb-light",
    "switch-thumb-sheen",
    "switch-thumb-bevel-light",
    "switch-thumb-bevel-shade",
    -- The icon switch (since contract 0.8): the secondary tone's well, the icon in the well for
    -- each tone, and the dome thumb with its icon.
    "switch-well-secondary",
    "switch-well-secondary-border",
    "switch-well-secondary-on",
    "switch-well-secondary-on-border",
    "switch-well-icon",
    "switch-well-icon-on",
    "switch-well-icon-secondary",
    "switch-well-icon-secondary-on",
    "switch-icon-thumb",
    "switch-icon-thumb-border",
    "switch-thumb-icon",
}) do
    DERIVED[#DERIVED + 1] = role
end
local IS_DERIVED = {}
for _, role in ipairs(DERIVED) do
    IS_DERIVED[role] = true
end

local function withDefaults(options)
    local slots = {}
    for slot, family in pairs(V2_DEFAULTS) do
        slots[slot] = (options and options[slot]) or family
    end
    return slots
end

-- Checks one theme: V2's map except the listed adjustments, and all three contrast rules.
local function checkTheme(VCL, theme, options, label)
    local slots = withDefaults(options)
    assert.are.same(slots, theme.slots, label .. " slots")
    for _, mode in ipairs({ "dark", "light" }) do
        local values = theme[mode]
        local where = label .. " (" .. mode .. ")"
        -- Adjustments of this mode, per role, in order.
        local chains = {}
        for _, a in ipairs(theme.adjustments) do
            if a.mode == mode then
                chains[a.role] = chains[a.role] or {}
                table.insert(chains[a.role], a)
                local need = a.rule == 3 and 3 or 4.5
                assert.is_true(a.before < need, where .. " " .. a.role .. " was adjusted but passed")
                assert.is_true(a.after >= need, where .. " " .. a.role .. " still fails")
                assert.is_true(a.passed, where .. " " .. a.role .. " is marked as failed")
            end
        end
        local count = 0
        for role in pairs(V2_THEMES[mode][1]) do
            count = count + 1
            local start, mirror = startValue(mode, role, slots)
            if mirror then
                assert.are.equal(values[mirror], values[role], where .. " " .. role .. " mirrors " .. mirror)
            else
                local chain = chains[role]
                if chain then
                    assert.are.equal(start, chain[1].from, where .. " " .. role .. " adjusted from")
                    for i = 2, #chain do
                        assert.are.equal(chain[i - 1].to, chain[i].from, where .. " " .. role)
                    end
                    assert.are.equal(chain[#chain].to, values[role], where .. " " .. role)
                else
                    assert.are.equal(start, values[role], where .. " " .. role)
                end
            end
        end
        -- Hover and pressed fills: our own roles on top of V2's.
        for fill, slot in pairs(STATE_FILLS) do
            local fg = values[fill .. "-foreground"]
            local wants = expectedStateFills(VCL, slots[slot], values[fill], fg)
            for state in pairs(STATE_DISTANCE) do
                local role = fill .. "-" .. state
                assert.are.equal(wants[state], values[role], where .. " " .. role)
                local r = ratio(VCL, values[role], fg)
                assert.is_true(r >= 4.5, where .. " " .. role .. " text is " .. r)
                assert.is_true(r >= ratio(VCL, values[fill], fg) - 1e-9, where .. " " .. role .. " lowers the contrast")
            end
            count = count + 2
        end
        -- The track (our own role): a surface step, its thumb, and hover and pressed like any fill.
        -- On against off reaches 3:1 in every state (WCAG 1.4.11), for every family tried here.
        local track = values.track
        assert.is_true(string.match(track, "^(.-)%-%d%d$") == slots.surface, where .. " track " .. track)
        local trackStates = expectedStateFills(VCL, slots.surface, track, values["track-foreground"])
        local pairs3 = { { "track", "primary" } }
        for state in pairs(STATE_DISTANCE) do
            assert.are.equal(trackStates[state], values["track-" .. state], where .. " track-" .. state)
            pairs3[#pairs3 + 1] = { "track-" .. state, "primary-" .. state }
        end
        for _, pair in ipairs(pairs3) do
            local r = ratio(VCL, values[pair[1]], values[pair[2]])
            assert.is_true(r >= 3, where .. " " .. pair[1] .. " on " .. pair[2] .. " is " .. r)
        end
        count = count + 4
        -- The web look's roles (ADR-0057): each one present, opaque, in both modes.
        for _, role in ipairs(DERIVED) do
            local value = values[role]
            if role == "ripple" then
                assert.are.equal(mode == "dark" and "white/36" or "white/50", value, where .. " ripple")
            else
                assert.are.equal("table", type(value), where .. " " .. role)
                assert.are.equal(1, value[4], where .. " " .. role .. " is opaque")
                for i = 1, 3 do
                    assert.is_true(value[i] >= 0 and value[i] <= 1, where .. " " .. role .. " channel " .. i)
                end
            end
        end
        count = count + #DERIVED
        local themeCount = 0
        for _ in pairs(values) do
            themeCount = themeCount + 1
        end
        assert.are.equal(count, themeCount, where .. " role count")

        -- Rule 1: every role and its foreground.
        for role, ref in pairs(values) do
            local fg = values[role .. "-foreground"]
            if fg and not IS_DERIVED[role .. "-foreground"] then
                assert.is_true(ratio(VCL, ref, fg) >= 4.5, where .. " rule 1: " .. role)
            end
        end
        -- Rule 2: text on the page's surfaces.
        for _, fg in ipairs({ "foreground", "muted-foreground" }) do
            for _, surface in ipairs({ "background", "card", "popover" }) do
                local r = ratio(VCL, values[surface], values[fg])
                assert.is_true(r >= 4.5, where .. " rule 2: " .. fg .. " on " .. surface .. " is " .. r)
            end
        end
        -- Rule 3: the ring on the background.
        assert.is_true(ratio(VCL, values.background, values.ring) >= 3, where .. " rule 3")
    end
end

-- What VCL.Theme() changes in V2's own themes. Cross-checked by a separate script that applies
-- the same rules to V2's HEX colors; the ratios match ADR-0023's table.
local V2_ADJUSTMENTS = {
    {
        mode = "dark",
        rule = 1,
        role = "secondary-foreground",
        against = "secondary",
        from = "white",
        to = "strawberry-10",
        before = 4.39,
        after = 4.56,
    },
    {
        mode = "dark",
        rule = 1,
        role = "destructive-foreground",
        against = "destructive",
        from = "crimson-95",
        to = "crimson-10",
        before = 3.15,
        after = 4.75,
    },
    {
        mode = "light",
        rule = 1,
        role = "secondary-foreground",
        against = "secondary",
        from = "white",
        to = "strawberry-10",
        before = 4.39,
        after = 4.56,
    },
    {
        mode = "light",
        rule = 1,
        role = "destructive-foreground",
        against = "destructive",
        from = "white",
        to = "black",
        before = 4.24,
        after = 4.95,
    },
    {
        mode = "light",
        rule = 1,
        role = "info-foreground",
        against = "info",
        from = "white",
        to = "sky-10",
        before = 3.26,
        after = 5.42,
    },
}

-- VaultUI's default accent (amber in the primary and highlight slots) adds two light-mode changes
-- to V2's five. Same cross-check as above.
local AMBER_ADJUSTMENTS = {
    V2_ADJUSTMENTS[1],
    V2_ADJUSTMENTS[2],
    {
        mode = "light",
        rule = 1,
        role = "primary-foreground",
        against = "primary",
        from = "white",
        to = "amber-10",
        before = 2.19,
        after = 7.52,
    },
    V2_ADJUSTMENTS[3],
    V2_ADJUSTMENTS[4],
    V2_ADJUSTMENTS[5],
    {
        mode = "light",
        rule = 3,
        role = "ring",
        against = "background",
        from = "amber-50",
        to = "amber-35",
        before = 1.64,
        after = 3.43,
    },
}

-- Compares an adjustment list field by field, ratios to two decimals. A missing `passed` in
-- `want` means true.
local function assertAdjustments(want, got, label)
    assert.are.equal(#want, #got, label .. " adjustment count")
    for i, w in ipairs(want) do
        local g = got[i]
        for _, field in ipairs({ "mode", "rule", "role", "against", "from", "to" }) do
            assert.are.equal(w[field], g[field], label .. " adjustment " .. i .. " " .. field)
        end
        assert.near(w.before, g.before, 0.005, label .. " adjustment " .. i .. " before")
        assert.near(w.after, g.after, 0.005, label .. " adjustment " .. i .. " after")
        assert.are.equal(w.passed ~= false, g.passed, label .. " adjustment " .. i .. " passed")
    end
end

-- Only the adjustments of one rule.
local function ofRule(adjustments, rule)
    local out = {}
    for _, a in ipairs(adjustments) do
        if a.rule == rule then
            out[#out + 1] = a
        end
    end
    return out
end

local CUSTOM_SEEDS =
    { "#ff0000", "#ffff00", "#00ff00", "#0000ff", "#ffffff", "#000000", "#808080", "#123456", "#fedcba" }

describe("VCL.Theme", function()
    it("returns V2's own themes, changed only where its contrast rules say", function()
        local _, VCL = boot()
        local theme = VCL.Theme()
        checkTheme(VCL, theme, nil, "V2")
        assertAdjustments(V2_ADJUSTMENTS, theme.adjustments, "V2")
        assert.are.equal(theme.dark.destructive, theme.dark.error)
        assert.are.equal("crimson-10", theme.dark["error-foreground"])
        assert.are.equal("black", theme.light["error-foreground"])
    end)

    it("puts any V2 family in any slot and satisfies the contrast rules, in both modes", function()
        local _, VCL = boot()
        local slotNames = VCL.ThemeSlots()
        local expected = {}
        for slot in pairs(SLOTS) do
            expected[#expected + 1] = slot
        end
        table.sort(expected)
        local sorted = { unpack(slotNames) }
        table.sort(sorted)
        assert.are.same(expected, sorted)
        for _, family in ipairs(VCL.Palette.Families()) do
            for _, slot in ipairs(slotNames) do
                local options = { [slot] = family.name }
                local theme = VCL.Theme(options)
                assert.are.equal(family.name, theme.slots[slot], slot .. " " .. family.name)
                checkTheme(VCL, theme, options, slot .. " " .. family.name)
            end
            local accent = { primary = family.name, highlight = family.name }
            checkTheme(VCL, VCL.Theme(accent), accent, "accent " .. family.name)
        end
    end)

    it("puts custom families in any slot and satisfies the contrast rules", function()
        local _, VCL = boot()
        for i, hex in ipairs(CUSTOM_SEEDS) do
            local name = "seed" .. i
            VCL.RegisterColorFamily(name, hex)
            for _, slot in ipairs(VCL.ThemeSlots()) do
                local options = { [slot] = name }
                checkTheme(VCL, VCL.Theme(options), options, slot .. " " .. hex)
            end
            local accent = { primary = name, highlight = name }
            checkTheme(VCL, VCL.Theme(accent), accent, "accent " .. hex)
            local surface = { surface = name }
            checkTheme(VCL, VCL.Theme(surface), surface, "surface " .. hex)
            local both = { surface = name, primary = name, highlight = name }
            checkTheme(VCL, VCL.Theme(both), both, "both " .. hex)
        end
    end)

    it("pins the adjustments for VaultUI's default amber accent", function()
        local _, VCL = boot()
        local options = { primary = "amber", highlight = "amber" }
        local theme = VCL.Theme(options)
        checkTheme(VCL, theme, options, "amber")
        assertAdjustments(AMBER_ADJUSTMENTS, theme.adjustments, "amber")
    end)

    it("runs rule 2 on text that fails on the surfaces, moving away from the background", function()
        -- V2's map never needs rule 2, so these cases change the map in memory first. Each boot
        -- loads a fresh copy of the map.
        local _, VCL, ns = boot()
        local map = ns.V2Palette.themes
        map.dark.foreground = { slot = "surface", step = "25" }
        map.light.foreground = { slot = "surface", step = "75" }
        local against = "background, card, popover"
        assertAdjustments({
            -- Dark: lighter, away from the dark background, to the first step that passes.
            {
                mode = "dark",
                rule = 2,
                role = "foreground",
                against = against,
                from = "neutral-25",
                to = "neutral-55",
                before = 1.44,
                after = 4.68,
            },
            -- Light: darker, away from the light background.
            {
                mode = "light",
                rule = 2,
                role = "foreground",
                against = against,
                from = "neutral-75",
                to = "neutral-45",
                before = 1.69,
                after = 4.69,
            },
        }, ofRule(VCL.Theme().adjustments, 2), "foreground")

        -- Text darker than a dark background finds nothing further down (black fails too), so it
        -- tries the other side: 95 passes.
        _, VCL, ns = boot()
        ns.V2Palette.themes.dark.foreground = { slot = "surface", step = "05" }
        local theme = VCL.Theme()
        assertAdjustments({
            {
                mode = "dark",
                rule = 2,
                role = "foreground",
                against = against,
                from = "neutral-05",
                to = "neutral-95",
                before = 1.09,
                after = 15.15,
            },
        }, ofRule(theme.adjustments, 2), "other side")
        assert.are.equal("neutral-95", theme.dark.foreground)

        -- muted-foreground too, here on a muted darker than the background, so rule 1 passes.
        _, VCL, ns = boot()
        ns.V2Palette.themes.dark.muted = { slot = "surface", step = "05" }
        ns.V2Palette.themes.dark["muted-foreground"] = { slot = "surface", step = "50" }
        theme = VCL.Theme()
        assertAdjustments({
            {
                mode = "dark",
                rule = 2,
                role = "muted-foreground",
                against = against,
                from = "neutral-50",
                to = "neutral-55",
                before = 3.89,
                after = 4.68,
            },
        }, ofRule(theme.adjustments, 2), "muted")
        for _, a in ipairs(theme.adjustments) do
            assert.is_false(a.rule == 1 and a.role == "muted-foreground", "rule 1 should not fire")
        end
    end)

    it("keeps the starting color and marks the adjustment failed when rule 2 cannot pass", function()
        -- A white card on a dark background: no text color reaches 4.5:1 on both.
        local _, VCL, ns = boot()
        ns.V2Palette.themes.dark.card = { color = "white" }
        local theme = VCL.Theme()
        local against = "background, card, popover"
        assertAdjustments({
            {
                mode = "dark",
                rule = 2,
                role = "foreground",
                against = against,
                from = "neutral-90",
                to = "neutral-90",
                before = 1.20,
                after = 1.20,
                passed = false,
            },
            {
                mode = "dark",
                rule = 2,
                role = "muted-foreground",
                against = against,
                from = "neutral-65",
                to = "neutral-65",
                before = 2.46,
                after = 2.46,
                passed = false,
            },
        }, ofRule(theme.adjustments, 2), "no pass")
        assert.are.equal("neutral-90", theme.dark.foreground)
        assert.are.equal("neutral-65", theme.dark["muted-foreground"])
    end)

    it("moves to the closest candidate, still marked failed, when one beats the start", function()
        local _, VCL, ns = boot()
        ns.V2Palette.themes.dark.card = { color = "white" }
        ns.V2Palette.themes.dark.foreground = { slot = "surface", step = "15" }
        local theme = VCL.Theme()
        local chosen
        for _, a in ipairs(ofRule(theme.adjustments, 2)) do
            if a.role == "foreground" then
                chosen = a
            end
        end
        assert.is_not_nil(chosen)
        assert.are.equal("neutral-15", chosen.from)
        assert.are.equal("neutral-50", chosen.to)
        assert.is_true(chosen.after > chosen.before)
        assert.is_true(chosen.after < 4.5)
        assert.is_false(chosen.passed)
        assert.are.equal("neutral-50", theme.dark.foreground)
    end)

    it("adds opaque hover and pressed fills that look different from the fill, away from the text", function()
        local _, VCL = boot()
        local theme = VCL.Theme()
        -- Dark text on azure-65: lighter, one step is enough. White text on azure-45: darker, and
        -- azure-40 looks too close (0.048), so hover skips to azure-35.
        assert.are.equal("azure-70", theme.dark["primary-hover"])
        assert.are.equal("azure-75", theme.dark["primary-pressed"])
        assert.are.equal("azure-35", theme.light["primary-hover"])
        assert.are.equal("azure-30", theme.light["primary-pressed"])
        -- Strawberry 50 and 55 draw as nearly the same red (both are clipped to the screen's
        -- colors), so hover moves on to strawberry-65 (seen in game, 2026-12-18).
        assert.are.equal("strawberry-65", theme.dark["secondary-hover"])
        assert.are.equal("strawberry-70", theme.dark["secondary-pressed"])
        -- The neutral button's gray: darker under light text.
        assert.are.equal("neutral-15", theme.dark["muted-hover"])
        assert.are.equal("neutral-10", theme.dark["muted-pressed"])
        -- Light text on purple-25: darker.
        assert.are.equal("purple-20", theme.dark["accent-hover"])
        assert.are.equal("purple-15", theme.dark["accent-pressed"])
        -- Dark text on purple-90: lighter, ending at white.
        assert.are.equal("purple-95", theme.light["accent-hover"])
        assert.are.equal("white", theme.light["accent-pressed"])
        -- error mirrors destructive in its states too.
        assert.are.equal(theme.light["destructive-hover"], theme.light["error-hover"])
        assert.are.equal(theme.light["destructive-pressed"], theme.light["error-pressed"])
    end)

    it("keeps V2's families for tint, syntax and chart roles", function()
        local _, VCL = boot()
        local theme = VCL.Theme({ surface = "amber", primary = "forest", highlight = "forest" })
        assert.are.equal("azure-30", theme.dark["tint-blue-background"])
        assert.are.equal("coral-30", theme.light["syntax-tag"])
        assert.are.equal("white", theme.light["syntax-background"])
        assert.are.equal("gold-25", theme.dark["chart-yellow-5"])
        assert.are.equal("forest-65", theme.dark.primary)
        assert.are.equal("amber-95", theme.light.background)
        assert.are.equal("white", theme.light.card)
    end)

    it("refuses unknown slots and families", function()
        local _, VCL = boot()
        assert.has_error(function()
            VCL.Theme({ accent = "amber" })
        end, 'unknown slot "accent"')
        assert.has_error(function()
            VCL.Theme({ primary = "zinc" })
        end, 'no color family named "zinc"')
        assert.has_error(function()
            VCL.Theme({ primary = 3 })
        end, "no color family named")
        assert.has_error(function()
            VCL.Theme("amber")
        end, "options must be a table")
        assert.are.same(
            { "surface", "primary", "highlight", "secondary", "tertiary", "destructive", "success", "warning", "info" },
            VCL.ThemeSlots()
        )
    end)
end)

-- docs/plan/web-look.md sections 3.2 to 3.4: the default families' derived colors, per mode.
-- Hexes computed by scripts/color.ts for the spec; matched here to within 1/255 per channel.
local WEB_TONES = {
    -- role: dark R, light R, then edge, face, face-shade (both modes), then per mode glow,
    -- hover-glow, hover-mid.
    primary = {
        edge = "#0b62ee",
        face = "#052e6d",
        shade = "#0742a1",
        dark = { "#72a7fa", "#a5c8fe", "#7cadfb" },
        light = { "#3e78df", "#84abee", "#4d83e3" },
    },
    secondary = {
        edge = "#f20000",
        face = "#6c0000",
        shade = "#a20000",
        dark = { "#fa5140", "#ff9787", "#fc6150" },
        light = { "#fa5140", "#ff9787", "#fc6150" },
    },
    tertiary = {
        edge = "#681ce3",
        face = "#310d6c",
        shade = "#47139b",
        dark = { "#a982f2", "#c7b1f9", "#af8cf3" },
        light = { "#7453d8", "#a294ea", "#7c61dc" },
    },
    success = {
        edge = "#28d668",
        face = "#136531",
        shade = "#1c9247",
        dark = { "#71e291", "#abedba", "#7ee499" },
        light = { "#60cb7b", "#a0dfac", "#6ecf85" },
    },
    info = {
        edge = "#0ea9f1",
        face = "#065072",
        shade = "#0874a5",
        dark = { "#60c1f5", "#a0d8fa", "#6ec5f6" },
        light = { "#52aae0", "#96caed", "#61b1e3" },
    },
    warning = {
        edge = "#f6bb0c",
        face = "#755903",
        shade = "#a88006",
        -- From amber-40 in both modes (v2Colors.warning), not the warning role.
        dark = { "#cca54b", "#dec690", "#d0ac5a" },
        light = { "#cca54b", "#dec690", "#d0ac5a" },
    },
    destructive = {
        edge = "#e83240",
        face = "#761921",
        shade = "#a2222d",
        dark = { "#f37176", "#fca2a3", "#f5787c" },
        light = { "#f15e5f", "#fc9893", "#f36766" },
    },
}
local WEB_ROLES = {
    dark = {
        ["primary-tint"] = "#1a212c",
        ["primary-tint-hover"] = "#202d42",
        ["primary-tint-pressed"] = "#24344e",
        ["primary-tint-border"] = "#304d7b",
        ["secondary-tint"] = "#2a1213",
        ["secondary-tint-hover"] = "#401011",
        ["secondary-tint-pressed"] = "#4c0f10",
        ["secondary-tint-border"] = "#780b0c",
        ["tertiary-tint"] = "#211c2b",
        ["tertiary-tint-hover"] = "#2e2440",
        ["tertiary-tint-pressed"] = "#35284b",
        ["tertiary-tint-border"] = "#4f3876",
        ["ghost-hover"] = "#1d2737",
        ["ghost-pressed"] = "#202d42",
        field = "#102547",
        ["field-hover"] = "#0e3168",
        ["field-pressed"] = "#0c3679",
        ["primary-muted"] = "#1f2b3e",
        ["primary-muted-hover"] = "#23324b",
        ["primary-muted-pressed"] = "#273a59",
        ["field-disabled"] = "#0a429a",
        ["field-ring"] = "#335386",
        ["outline-border"] = "#074dbb",
        ["destructive-field-border"] = "#803239",
        ["destructive-ring"] = "#6a2c32",
        ["popover-ring"] = "#353536",
        ["hover-wash"] = "#1f1f20",
        ["press-wash"] = "#29292a",
        ["switch-well"] = "#032b65",
        ["switch-well-border"] = "#063f97",
        ["switch-well-on"] = "#043c90",
        ["switch-well-on-border"] = "#084fc0",
        -- The aluminium thumb (neutral-55, -65, -80, -85): mid-light metal, not the web's white.
        ["switch-thumb-border"] = "#8a8a90",
        ["switch-thumb-dark"] = "#a5a5aa",
        ["switch-thumb"] = "#cfcfd1",
        ["switch-thumb-light"] = "#ddddde",
    },
    light = {
        ["primary-tint"] = "#e0e8f5",
        ["primary-tint-hover"] = "#d4e0f3",
        ["primary-tint-pressed"] = "#c8d8f1",
        ["primary-tint-border"] = "#8cb0e8",
        ["secondary-tint"] = "#f7dfdf",
        ["secondary-tint-hover"] = "#f7d3d3",
        ["secondary-tint-pressed"] = "#f7c6c6",
        ["secondary-tint-border"] = "#f58888",
        ["tertiary-tint"] = "#e9e2f3",
        ["tertiary-tint-hover"] = "#e1d7f1",
        ["tertiary-tint-pressed"] = "#d9cbef",
        ["tertiary-tint-border"] = "#b294e4",
        ["ghost-hover"] = "#e0e8f5",
        ["ghost-pressed"] = "#d4e0f3",
        field = "#f8f8f8",
        ["field-hover"] = "#eaeaeb",
        ["field-pressed"] = "#ddddde",
        ["primary-muted"] = "#cddbf2",
        ["primary-muted-hover"] = "#bfd1f0",
        ["primary-muted-pressed"] = "#b0c8ee",
        ["field-disabled"] = "#ccddfa",
        ["field-ring"] = "#82adf3",
        ["outline-border"] = "#ddddde",
        ["destructive-field-border"] = "#e83240",
        ["destructive-ring"] = "#f5d0d3",
        ["popover-ring"] = "#e8e8e8",
        ["hover-wash"] = "#ededed",
        ["press-wash"] = "#e1e1e1",
        ["switch-well"] = "#022f6d",
        ["switch-well-border"] = "#0747ac",
        ["switch-well-on"] = "#0644a5",
        ["switch-well-on-border"] = "#0958d7",
        -- A step lighter on a light page (neutral-60, -70, -80, -90).
        ["switch-thumb-border"] = "#98989d",
        ["switch-thumb-dark"] = "#b3b3b7",
        ["switch-thumb"] = "#cfcfd1",
        ["switch-thumb-light"] = "#eaeaeb",
    },
}

-- A derived color against a spec hex, each channel within 1/255.
local function assertHex(VCL, hex, value, label)
    local r, g, b = VCL.Color.FromHex(hex)
    local want = { r, g, b }
    assert.are.equal("table", type(value), label)
    for i = 1, 3 do
        assert.near(
            want[i],
            value[i],
            1 / 255 + 1e-9,
            label .. " channel " .. i .. ": got " .. VCL.Color.ToHex(value[1], value[2], value[3]) .. ", want " .. hex
        )
    end
end

local function rgbOf(VCL, value)
    if type(value) == "table" then
        return value[1], value[2], value[3]
    end
    return VCL.Palette.Get(value)
end

describe("the web look's derived roles (ADR-0057, since contract 0.8)", function()
    it("lists every derived role in Theme.DERIVED, in build order", function()
        local _, _, ns = boot()
        assert.are.same(DERIVED, ns.Theme.DERIVED)
    end)

    it("gives the spec's colors for V2's default families, in both modes", function()
        local _, VCL = boot()
        local theme = VCL.Theme()
        for _, mode in ipairs({ "dark", "light" }) do
            local values = theme[mode]
            for tone, want in pairs(WEB_TONES) do
                local where = mode .. " " .. tone
                assertHex(VCL, want.edge, values[tone .. "-edge"], where .. "-edge")
                assertHex(VCL, want.face, values[tone .. "-face"], where .. "-face")
                assertHex(VCL, want.shade, values[tone .. "-face-shade"], where .. "-face-shade")
                assertHex(VCL, want[mode][1], values[tone .. "-face-glow"], where .. "-face-glow")
                assertHex(VCL, want[mode][2], values[tone .. "-face-hover-glow"], where .. "-face-hover-glow")
                assertHex(VCL, want[mode][3], values[tone .. "-face-hover-mid"], where .. "-face-hover-mid")
                -- White labels on every default face (section 3.2).
                assert.are.same({ 1, 1, 1, 1 }, values[tone .. "-face-foreground"], where .. "-face-foreground")
            end
            for role, hex in pairs(WEB_ROLES[mode]) do
                assertHex(VCL, hex, values[role], mode .. " " .. role)
            end
            -- Pressed fields are one step past hover, away from the page: darker in light mode.
            if mode == "light" then
                local lh = VCL.Color.Luminance(rgbOf(VCL, values["field-hover"]))
                local lp = VCL.Color.Luminance(rgbOf(VCL, values["field-pressed"]))
                assert.is_true(lp < lh, "light field-pressed must be darker than field-hover")
            end
        end
    end)

    it("builds the aluminium thumb from V2 neutral steps in both modes: a mid-light face, two rims", function()
        local _, VCL = boot()
        local C = VCL.Color
        local function lum(value)
            return C.Luminance(value[1], value[2], value[3])
        end
        local function step(n)
            return { VCL.Palette.Get("neutral-" .. n) }
        end
        -- Every thumb role is a step of V2's neutral family: the lit rim a light tone of the metal
        -- (neutral-90), never white; the shaded rim a darker tone (neutral-45, -50), never black.
        local want = {
            dark = {
                ["switch-thumb-border"] = step(55),
                ["switch-thumb-dark"] = step(65),
                ["switch-thumb"] = step(80),
                ["switch-thumb-light"] = step(85),
                ["switch-thumb-sheen"] = step(85),
                ["switch-thumb-bevel-light"] = step(90),
                ["switch-thumb-bevel-shade"] = step(45),
            },
            light = {
                ["switch-thumb-border"] = step(60),
                ["switch-thumb-dark"] = step(70),
                ["switch-thumb"] = step(80),
                ["switch-thumb-light"] = step(90),
                ["switch-thumb-sheen"] = step(85),
                ["switch-thumb-bevel-light"] = step(90),
                ["switch-thumb-bevel-shade"] = step(50),
            },
        }
        local function L(value)
            return (C.ToOKLCH(value[1], value[2], value[3]))
        end
        VCL.RegisterColorFamily("brand", "#ff0000")
        for _, theme in ipairs({ VCL.Theme(), VCL.Theme({ primary = "brand", surface = "brand" }) }) do
            for _, mode in ipairs({ "dark", "light" }) do
                local values = theme[mode]
                for role, rgb in pairs(want[mode]) do
                    local got = values[role]
                    assert.are.equal(1, got[4], mode .. " " .. role .. " is opaque")
                    for i = 1, 3 do
                        assert.near(rgb[i], got[i], 1e-9, mode .. " " .. role)
                    end
                end
                -- Metal, lit from the top left: the shaded rim is darker than the base, the
                -- brushed rings lighter, and the lit rim lighter still, but never pure white.
                local shade, base = values["switch-thumb-bevel-shade"], values["switch-thumb-dark"]
                local rings, rim = values["switch-thumb"], values["switch-thumb-bevel-light"]
                assert.is_true(lum(shade) < lum(base), mode)
                assert.is_true(lum(base) < lum(rings), mode)
                assert.is_true(lum(rings) < lum(rim), mode)
                assert.is_true(lum(rim) < 1, mode .. " lit rim is not white")
                assert.is_true(lum(values["switch-thumb-sheen"]) < 1, mode .. " sheen is not white")
                -- Brushed aluminium, a mid-light gray: the face (base and rings) between OKLCH
                -- lightness 0.70 and 0.86, not the near-white of the web's thumb.
                for _, role in ipairs({ "switch-thumb-dark", "switch-thumb" }) do
                    local l = L(values[role])
                    assert.is_true(l >= 0.70 and l <= 0.86, mode .. " " .. role .. " L " .. l)
                end
                -- The lit rim is clearly lighter than the rings and the sheen, but not near white.
                assert.is_true(L(rim) - L(rings) >= 0.075, mode .. " lit rim reads against the rings")
                assert.is_true(L(rim) > L(values["switch-thumb-sheen"]), mode .. " lit rim above the sheen")
                assert.is_true(L(rim) <= 0.94, mode .. " lit rim is not near white")
                -- The shaded rim is a darker tone of the metal, not black.
                assert.is_true(L(shade) >= 0.5 and L(shade) <= 0.65, mode .. " shaded rim L " .. L(shade))
                -- The frame is darker than the rings, so the lit rim inside it shows.
                assert.is_true(L(values["switch-thumb-border"]) < L(rings), mode .. " frame below the rings")
            end
        end
    end)

    it("builds the icon switch's roles from the secondary and primary families, in both modes", function()
        local _, VCL = boot()
        local C = VCL.Color
        local function rgbOfRef(ref)
            if type(ref) == "table" then
                return ref[1], ref[2], ref[3]
            end
            return VCL.Palette.Get(ref)
        end
        local function oklch(a, b, p)
            local r1, g1, b1 = rgbOfRef(a)
            local r2, g2, b2 = rgbOfRef(b)
            return { C.MixOKLCH(r1, g1, b1, r2, g2, b2, p) }
        end
        local function srgb(a, b, p)
            local r1, g1, b1 = rgbOfRef(a)
            local r2, g2, b2 = rgbOfRef(b)
            return { C.MixSRGB(r1, g1, b1, r2, g2, b2, p) }
        end
        local function same(want, got, label)
            assert.are.equal(1, got[4], label .. " is opaque")
            for i = 1, 3 do
                assert.near(want[i], got[i], 1e-9, label .. " channel " .. i)
            end
        end
        VCL.RegisterColorFamily("brand", "#ff0000")
        local cases = {
            { VCL.Theme(), "strawberry", "azure" },
            { VCL.Theme({ secondary = "forest", primary = "brand" }), "forest", "brand" },
        }
        for _, case in ipairs(cases) do
            local theme, S, P = case[1], case[2], case[3]
            for _, mode in ipairs({ "dark", "light" }) do
                local values = theme[mode]
                local where = S .. " " .. mode
                -- The vanishs-vault icon switch's well, the same in both modes.
                local wells = {
                    ["switch-well-secondary"] = oklch(S .. "-45", S .. "-25", 0.55),
                    ["switch-well-secondary-on"] = oklch(S .. "-40", S .. "-20", 0.60),
                    ["switch-well-secondary-border"] = oklch(S .. "-50", S .. "-40", 0.55),
                    ["switch-well-secondary-on-border"] = oklch(S .. "-45", S .. "-35", 0.60),
                }
                for role, want in pairs(wells) do
                    same(want, values[role], where .. " " .. role)
                end
                -- The well's icon: neutral-95 at 58% over the well it sits on.
                same(
                    srgb("neutral-95", values["switch-well-secondary"], 0.58),
                    values["switch-well-icon-secondary"],
                    where
                )
                same(
                    srgb("neutral-95", values["switch-well-secondary-on"], 0.58),
                    values["switch-well-icon-secondary-on"],
                    where
                )
                same(srgb("neutral-95", values["switch-well"], 0.58), values["switch-well-icon"], P .. " " .. mode)
                same(
                    srgb("neutral-95", values["switch-well-on"], 0.58),
                    values["switch-well-icon-on"],
                    P .. " " .. mode
                )
                -- The dome: neutral-90, its border white 72% over the dome darkened 8%, its icon
                -- neutral-35.
                same({ VCL.Palette.Get("neutral-90") }, values["switch-icon-thumb"], where)
                same(
                    oklch("white", oklch("neutral-90", "black", 0.92), 0.72),
                    values["switch-icon-thumb-border"],
                    where
                )
                same({ VCL.Palette.Get("neutral-35") }, values["switch-thumb-icon"], where)
                -- The thumb's icon reads on the dome (3:1, a non-text graphic).
                local r1, g1, b1 = rgbOfRef(values["switch-thumb-icon"])
                local r2, g2, b2 = rgbOfRef(values["switch-icon-thumb"])
                assert.is_true(C.Contrast(r1, g1, b1, r2, g2, b2) >= 3, where .. " thumb icon")
            end
        end
    end)

    it("draws the warning gradient from the warning family's step 40 in both modes, as the web does", function()
        local _, VCL = boot()
        for _, family in ipairs({ "amber", "forest", "gold" }) do
            local theme = VCL.Theme({ warning = family })
            for _, mode in ipairs({ "dark", "light" }) do
                local values = theme[mode]
                local where = family .. " " .. mode
                local r, g, b = VCL.Palette.Get(family .. "-40")
                assert.are.same({ r, g, b, 1 }, values["warning-face-tone"], where)
                local C = VCL.Color
                local glow = { C.MixOKLCH(r, g, b, 1, 1, 1, 0.84) }
                local hoverGlow = { C.MixOKLCH(r, g, b, 1, 1, 1, 0.54) }
                local mid = { C.MixOKLCH(r, g, b, 1, 1, 1, 0.78) }
                for i = 1, 3 do
                    assert.near(glow[i], values["warning-face-glow"][i], 1e-9, where .. " glow")
                    assert.near(hoverGlow[i], values["warning-face-hover-glow"][i], 1e-9, where .. " hover glow")
                    assert.near(mid[i], values["warning-face-hover-mid"][i], 1e-9, where .. " hover mid")
                end
            end
        end
        -- The other tones' gradient color is the role itself.
        local theme = VCL.Theme()
        for _, mode in ipairs({ "dark", "light" }) do
            for _, tone in ipairs({ "primary", "secondary", "tertiary", "success", "info", "destructive" }) do
                assert.are.same({ rgbOf(VCL, theme[mode][tone]) }, {
                    theme[mode][tone .. "-face-tone"][1],
                    theme[mode][tone .. "-face-tone"][2],
                    theme[mode][tone .. "-face-tone"][3],
                }, mode .. " " .. tone)
            end
        end
    end)

    it("builds primary-muted as the primary at 18% over the page, with foreground text at 4.5:1", function()
        local _, VCL = boot()
        local theme = VCL.Theme()
        for _, mode in ipairs({ "dark", "light" }) do
            local values = theme[mode]
            local r1, g1, b1 = rgbOf(VCL, values.primary)
            local r2, g2, b2 = rgbOf(VCL, values.background)
            local want = { VCL.Color.MixSRGB(r1, g1, b1, r2, g2, b2, 0.18) }
            for i = 1, 3 do
                assert.near(want[i], values["primary-muted"][i], 1e-9, mode)
            end
        end
        for _, family in ipairs(VCL.Palette.Families()) do
            local t = VCL.Theme({ primary = family.name })
            for _, mode in ipairs({ "dark", "light" }) do
                local fr, fg, fb = rgbOf(VCL, t[mode].foreground)
                for _, role in ipairs({ "primary-muted", "primary-muted-hover", "primary-muted-pressed" }) do
                    local v = t[mode][role]
                    local got = VCL.Color.Contrast(fr, fg, fb, v[1], v[2], v[3])
                    assert.is_true(got >= 4.5, family.name .. " " .. mode .. " " .. role .. " is " .. got)
                end
            end
        end
    end)

    -- ADR-0059: a link button has no fill, so its text sits on the page or a card.
    it("reads the link color at 4.5:1 on the page and on a card for every family, in both modes", function()
        local _, VCL = boot()
        for _, family in ipairs(VCL.Palette.Families()) do
            local t = VCL.Theme({ primary = family.name, surface = family.name })
            for _, mode in ipairs({ "dark", "light" }) do
                local lr, lg, lb = rgbOf(VCL, t[mode]["primary-tint-foreground"])
                for _, role in ipairs({ "background", "card" }) do
                    local br, bg, bb = rgbOf(VCL, t[mode][role])
                    local got = VCL.Color.Contrast(lr, lg, lb, br, bg, bb)
                    assert.is_true(got >= 4.5, family.name .. " " .. mode .. " link on " .. role .. " is " .. got)
                end
            end
        end
    end)

    it("keeps $foreground at 4.5:1 on field-pressed for every family, in both modes", function()
        local _, VCL = boot()
        for _, family in ipairs(VCL.Palette.Families()) do
            local t = VCL.Theme({ primary = family.name, surface = family.name })
            for _, mode in ipairs({ "dark", "light" }) do
                local fr, fg, fb = rgbOf(VCL, t[mode].foreground)
                for _, role in ipairs({ "field", "field-hover", "field-pressed" }) do
                    local v = t[mode][role]
                    local got = VCL.Color.Contrast(fr, fg, fb, v[1], v[2], v[3])
                    assert.is_true(got >= 4.5, family.name .. " " .. mode .. " " .. role .. " is " .. got)
                end
            end
        end
    end)

    it("reads every tint's text at 4.5:1 on the tint in every state", function()
        local _, VCL = boot()
        local function check(theme, label)
            for _, mode in ipairs({ "dark", "light" }) do
                local values = theme[mode]
                for _, tint in ipairs({ "primary", "secondary", "tertiary" }) do
                    local r1, g1, b1 = rgbOf(VCL, values[tint .. "-tint-foreground"])
                    for _, state in ipairs({ "-tint", "-tint-hover", "-tint-pressed" }) do
                        local r2, g2, b2 = rgbOf(VCL, values[tint .. state])
                        local r = VCL.Color.Contrast(r1, g1, b1, r2, g2, b2)
                        assert.is_true(r >= 4.5, label .. " " .. mode .. " " .. tint .. state .. " is " .. r)
                    end
                end
            end
        end
        check(VCL.Theme(), "V2")
        for _, family in ipairs(VCL.Palette.Families()) do
            check(VCL.Theme({ primary = family.name, secondary = family.name, tertiary = family.name }), family.name)
        end
    end)

    it("picks a face label that reaches 4.5:1 on the face behind it, for every family", function()
        local _, VCL = boot()
        for i, hex in ipairs(CUSTOM_SEEDS) do
            VCL.RegisterColorFamily("seed" .. i, hex)
        end
        for _, family in ipairs(VCL.Palette.Families()) do
            local name = family.name
            local theme = VCL.Theme({ primary = name, warning = name })
            for _, mode in ipairs({ "dark", "light" }) do
                for _, tone in ipairs({ "primary", "warning" }) do
                    -- The label's backdrop, worked out here: 0.538 of the way from F-35 to F-25.
                    local r35, g35, b35 = VCL.Palette.Get(name .. "-35")
                    local r25, g25, b25 = VCL.Palette.Get(name .. "-25")
                    local p = 0.538
                    local br, bg, bb = r25 * p + r35 * (1 - p), g25 * p + g35 * (1 - p), b25 * p + b35 * (1 - p)
                    local fg = theme[mode][tone .. "-face-foreground"]
                    local r = VCL.Color.Contrast(fg[1], fg[2], fg[3], br, bg, bb)
                    local white = VCL.Color.Contrast(1, 1, 1, br, bg, bb)
                    local where = name .. " " .. mode .. " " .. tone
                    if white >= 4.5 then
                        assert.are.same({ 1, 1, 1, 1 }, fg, where)
                    else
                        assert.are.same({ 0, 0, 0, 1 }, fg, where)
                        assert.is_true(r >= 4.5, where .. " black is " .. r)
                    end
                end
            end
        end
    end)

    it("follows a custom family in the primary slot", function()
        local _, VCL = boot()
        VCL.RegisterColorFamily("brand", "#ff0000")
        local base, brand = VCL.Theme(), VCL.Theme({ primary = "brand" })
        for _, mode in ipairs({ "dark", "light" }) do
            local edge = brand[mode]["primary-edge"]
            assert.are.same({ VCL.Palette.Get("brand-50") }, { edge[1], edge[2], edge[3] }, mode)
            for _, role in ipairs({ "primary-edge", "switch-well", "switch-well-on", "primary-tint", "field-ring" }) do
                assert.are_not.same(base[mode][role], brand[mode][role], mode .. " " .. role)
            end
            -- The thumb keeps V2's neutral whatever the slots hold.
            assert.are.same(base[mode]["switch-thumb"], brand[mode]["switch-thumb"], mode)
            -- The secondary tone does not move.
            assert.are.same(base[mode]["secondary-face"], brand[mode]["secondary-face"], mode)
        end
        -- Re-registering the family rebuilds a style's derived roles too.
        local _, VCL2, ns2 = boot()
        VCL2.RegisterColorFamily("brand", "#ff0000")
        VCL2.RegisterStyle("Live", { theme = { primary = "brand" } })
        local before = ns2.Style.Tokens("Live", "dark").color["primary-edge"]
        VCL2.RegisterColorFamily("brand", "#0000ff")
        local after = ns2.Style.Tokens("Live", "dark").color["primary-edge"]
        assert.are_not.same(before, after)
        assert.are.same({ VCL2.Palette.Get("brand-50") }, { after[1], after[2], after[3] })
    end)
end)

describe("Color.MixOKLCH and Color.MixSRGB (since contract 0.8)", function()
    it("keeps the chromatic color's hue when mixing with white or black", function()
        local _, VCL = boot()
        local C = VCL.Color
        local r, g, b = VCL.Palette.Get("azure-50")
        local _, _, H = C.ToOKLCH(r, g, b)
        for _, p in ipairs({ 0.2, 0.5, 0.82 }) do
            local _, _, Hw = C.ToOKLCH(C.MixOKLCH(r, g, b, 1, 1, 1, p))
            local _, _, Hb = C.ToOKLCH(C.MixOKLCH(0, 0, 0, r, g, b, p))
            assert.near(H, Hw, 1, "white " .. p)
            assert.near(H, Hb, 1, "black " .. p)
        end
    end)

    it("weights the first color by p and returns the ends at 1 and 0", function()
        local _, VCL = boot()
        local C = VCL.Color
        local a = { VCL.Palette.Get("crimson-50") }
        local b = { VCL.Palette.Get("sky-40") }
        local function near(want, got, label)
            for i = 1, 3 do
                assert.near(want[i], got[i], 1e-6, label .. " " .. i)
            end
        end
        near(a, { C.MixOKLCH(a[1], a[2], a[3], b[1], b[2], b[3], 1) }, "p = 1")
        near(b, { C.MixOKLCH(a[1], a[2], a[3], b[1], b[2], b[3], 0) }, "p = 0")
        near({ 0.25, 0.5, 0.75 }, { C.MixSRGB(0, 0.5, 1, 1, 0.5, 0, 0.75) }, "sRGB")
        -- Two grays mix as a gray.
        local _, chroma = C.ToOKLCH(C.MixOKLCH(1, 1, 1, 0, 0, 0, 0.5))
        assert.is_true(chroma < 0.001)
    end)

    it("mixes hue along the shorter arc", function()
        local _, VCL = boot()
        local C = VCL.Color
        -- Hues 350 and 30 meet at 10, not at 190.
        local r1, g1, b1 = C.FromOKLCH(0.6, 0.1, 350)
        local r2, g2, b2 = C.FromOKLCH(0.6, 0.1, 30)
        local _, _, H = C.ToOKLCH(C.MixOKLCH(r1, g1, b1, r2, g2, b2, 0.5))
        assert.near(10, H, 1.5)
    end)
end)

describe("styles with theme options", function()
    local function checkTokens(VCL, ns, name, label)
        for _, mode in ipairs({ "dark", "light" }) do
            local c = ns.Style.Tokens(name, mode).color
            local where = label .. " (" .. mode .. ")"
            for role, ref in pairs(c) do
                local fg = c[role .. "-foreground"]
                if fg and VCL.Palette.Get(ref) then
                    assert.is_true(ratio(VCL, ref, fg) >= 4.5, where .. " rule 1: " .. role)
                end
            end
            for _, fg in ipairs({ "foreground", "muted-foreground" }) do
                for _, surface in ipairs({ "background", "card", "popover" }) do
                    assert.is_true(
                        ratio(VCL, c[surface], c[fg]) >= 4.5,
                        where .. " rule 2: " .. fg .. " on " .. surface
                    )
                end
            end
            assert.is_true(ratio(VCL, c.background, c.ring) >= 3, where .. " rule 3")
        end
    end

    it("take their colors from VCL.Theme, plus the shadow token", function()
        local _, VCL, ns = boot()
        local options = { primary = "forest", highlight = "forest", surface = "slate" }
        VCL.RegisterStyle("Themed", { theme = options })
        local theme = VCL.Theme(options)
        for _, mode in ipairs({ "dark", "light" }) do
            local c = ns.Style.Tokens("Themed", mode).color
            for role, ref in pairs(theme[mode]) do
                assert.are.same(ref, c[role], mode .. " " .. role)
            end
        end
        assert.are.equal("black/60", ns.Style.Tokens("Themed", "dark").color.shadow)
        -- The caller's table is copied: changing it later changes nothing, even when the style's
        -- colors are rebuilt from the options it stored.
        options.primary = "crimson"
        VCL.SetMode("light")
        VCL.SetMode("dark")
        assert.are.equal("forest-65", ns.Style.Tokens("Themed", "dark").color.primary)
    end)

    it("let a style's own color tokens win over its theme's colors", function()
        local _, VCL, ns = boot()
        VCL.RegisterStyle("Mixed", { theme = { primary = "forest" }, tokens = { color = { primary = "crimson-50" } } })
        for _, mode in ipairs({ "dark", "light" }) do
            local c = ns.Style.Tokens("Mixed", mode).color
            assert.are.equal("crimson-50", c.primary, mode)
            assert.are.equal(VCL.Theme({ primary = "forest" })[mode].ring, c.ring, mode)
        end
    end)

    it("rebuild with the contrast rules when a custom family they use is registered again", function()
        local _, VCL, ns = boot()
        VCL.RegisterColorFamily("brand", { 0.6, 0, 0 })
        local options = { primary = "brand", highlight = "brand" }
        VCL.RegisterStyle("Live", { theme = options })
        local before = VCL.Theme(options)
        assert.are.equal("brand-05", ns.Style.Tokens("Live", "light").color["primary-foreground"])
        VCL.RegisterColorFamily("brand", { 0.6, 0.37, 0 })
        -- The theme built before is stale: its light primary text no longer reaches 4.5:1.
        assert.is_true(ratio(VCL, before.light.primary, before.light["primary-foreground"]) < 4.5)
        -- The style's colors were rebuilt for the new family.
        local light = ns.Style.Tokens("Live", "light").color
        assert.are.equal("white", light["primary-foreground"])
        checkTokens(VCL, ns, "Live", "brand again")
        -- Every V2 family and custom seed in turn, as accent and as surface.
        VCL.RegisterStyle("LiveSurface", { theme = { surface = "brand" } })
        for _, seed in ipairs(CUSTOM_SEEDS) do
            VCL.RegisterColorFamily("brand", seed)
            checkTokens(VCL, ns, "Live", "accent " .. seed)
            checkTokens(VCL, ns, "LiveSurface", "surface " .. seed)
        end
    end)

    it("refuse bad theme options when the style is registered", function()
        local _, VCL = boot()
        assert.has_error(function()
            VCL.RegisterStyle("Bad", { theme = { primary = "zinc" } })
        end, 'VCL.RegisterStyle: no color family named "zinc"')
        assert.has_error(function()
            VCL.RegisterStyle("Bad", { theme = { accent = "amber" } })
        end, 'VCL.RegisterStyle: unknown slot "accent"')
        assert.has_error(function()
            VCL.RegisterStyle("Bad", { theme = "amber" })
        end, "VCL.RegisterStyle: theme must be a table")
        assert.is_false(VCL.HasStyle("Bad"))
    end)
end)

describe("default tokens", function()
    it("are VCL.Theme() in both modes, plus our own shadow token", function()
        local _, VCL, ns = boot()
        local theme = VCL.Theme()
        local dark = ns.Style.Tokens("Base", "dark").color
        local light = ns.Style.Tokens("Base", "light").color
        for role, ref in pairs(theme.dark) do
            assert.are.same(ref, dark[role], "dark " .. role)
        end
        for role, ref in pairs(theme.light) do
            assert.are.same(ref, light[role], "light " .. role)
        end
        assert.are.equal("black/60", dark.shadow)
        assert.are.equal("black/20", light.shadow)
        assert.are.same(theme.adjustments, ns.Tokens.adjustments)
    end)
end)
