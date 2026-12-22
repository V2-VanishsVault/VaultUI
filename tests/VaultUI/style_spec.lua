-- The Style module (ADR-0023): the accent, secondary, tertiary, surface (shown to the player as
-- "background"), mode and reducedMotion settings, the /vui accent, /vui secondary, /vui tertiary,
-- /vui background (and its alias /vui surface) and /vui colors slash commands, the named
-- commands, and restyling when a setting or the profile changes.

local function boot(opts)
    local session = Harness.new(opts):boot({ "VaultComponentsLib", "VaultUI" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    return session, VCL, session.ns.VaultUI
end

local function slash(session, input)
    session.env.SlashCmdList.VAULTUI(input)
    return session:chat()[#session:chat()]
end

-- The fill color a default (primary) button paints, after any queued restyle.
-- The accent as a default Button paints it (the web look, ADR-0057): the face's tone stop, the
-- `face-b` layer in `$primary-face-tone`, which is the primary role itself. box.fill is the
-- frame (`$primary-edge`, step 50) and box.inner the face (`$primary-face`, step 25), neither of
-- which changes with the mode.
local function buttonFill(session, button)
    session:flush()
    local c = button.vcl.box.layers[2]._vertex
    return { c[1], c[2], c[3] }
end

local function boxColor(session, button, which)
    session:flush()
    local c = button.vcl.box[which]._color
    return { c[1], c[2], c[3] }
end

local function rgb(VCL, ref)
    return { VCL.Palette.Get(ref) }
end

local function settings(ns)
    return ns.Modules.Style.handle.db
end

-- The Switch's off track, measured in a style and mode with VCL.Color.Contrast (the WCAG ratio
-- the theme's rules use): against each surface it may sit on, and against the on track in each
-- state. Rounded to two decimals, as a string, so a spec can pin them.
local function measureTrack(VCL, style, mode)
    VCL.SetMode(mode)
    local function track(states)
        local resolved = VCL.ResolveStyle(style, "Switch", {}, states)
        return resolved.parts.track.bg, resolved.tokens
    end
    local function resolve(ref, tokens)
        return { VCL.Color.Resolve(ref, tokens) }
    end
    local function contrast(a, b)
        return string.format("%.2f", VCL.Color.Contrast(a[1], a[2], a[3], b[1], b[2], b[3]))
    end
    local out = {}
    local offRef, tokens = track({})
    local off = resolve(offRef, tokens)
    for _, surface in ipairs({ "$background", "$card", "$popover", "$muted" }) do
        out[surface] = contrast(off, resolve(surface, tokens))
    end
    for _, extra in ipairs({ "rest", "hover", "pressed" }) do
        local offStates, onStates = {}, { checked = true }
        if extra ~= "rest" then
            offStates[extra], onStates[extra] = true, true
        end
        local a = resolve((track(offStates)), tokens)
        local b = resolve((track(onStates)), tokens)
        out[extra] = contrast(a, b)
    end
    return out
end

describe("the VaultUI style", function()
    it("defaults to an azure accent on neutral surfaces, through VCL.Theme", function()
        local session, VCL, ns = boot()
        local Style = ns.Modules.Style
        assert.are.equal("azure", Style.Get("accent"))
        assert.are.equal("neutral", Style.Get("surface"))
        assert.are.same({
            surface = "neutral",
            primary = "azure",
            highlight = "azure",
            secondary = "strawberry",
            tertiary = "purple",
            destructive = "crimson",
            success = "forest",
            warning = "amber",
            info = "sky",
        }, Style.Theme().slots)
        local expected = VCL.Theme({ primary = "azure", highlight = "azure", surface = "neutral" })
        assert.are.same(expected.dark, Style.Theme().dark)
        assert.are.same(expected.light, Style.Theme().light)
        -- The style is registered with the options, so the library builds its colors.
        local libNs = session.ns.VaultComponentsLib
        assert.are.equal("azure-65", libNs.Style.Tokens("VaultUI", "dark").color.primary)
        assert.are.equal("azure-50", libNs.Style.Tokens("VaultUI", "light").color.ring)
        local button = VCL.Button(session.env.UIParent, { label = "x" })
        assert.are.same(rgb(VCL, "azure-65"), buttonFill(session, button))
        assert.are.same(rgb(VCL, "azure-50"), boxColor(session, button, "fill"))
        assert.are.same(rgb(VCL, "azure-25"), boxColor(session, button, "inner"))
        -- The light mode comes with it.
        VCL.SetMode("light")
        assert.are.same(rgb(VCL, expected.light.primary), buttonFill(session, button))
        assert.are.equal("azure-45", expected.light.primary)
    end)

    it("changes the accent with /vui accent and restyles every widget", function()
        local session, VCL, ns = boot()
        local button = VCL.Button(session.env.UIParent, { label = "x" })
        assert.are.equal("|cffffc857VaultUI|r accent: forest", slash(session, "accent Forest"))
        assert.are.equal("forest", settings(ns).accent)
        assert.are.same(rgb(VCL, "forest-65"), buttonFill(session, button))
        assert.are.same(rgb(VCL, "forest-50"), boxColor(session, button, "fill"))
        assert.are.same(rgb(VCL, "forest-25"), boxColor(session, button, "inner"))
        assert.are.equal("forest-25", ns.Modules.Style.Theme().dark.accent)
    end)

    it("takes a hex color as a custom family", function()
        local session, VCL, ns = boot()
        local button = VCL.Button(session.env.UIParent, { label = "x" })
        local chat = session:chat()
        slash(session, "accent #FF8800")
        assert.matches("accent: #ff8800$", chat[#chat - 1])
        -- Then the color buttons really use, since the palette sets each shade's lightness.
        local shown = VCL.Color.ToHex(VCL.Palette.Get("vaultuiaccent-65"))
        -- "Primary", like the secondary and tertiary lines: each names the buttons it colors.
        assert.matches("^.*Primary buttons use " .. shown .. " in this mode", chat[#chat])
        assert.are.equal("#ff8800", settings(ns).accent)
        assert.is_true(VCL.Palette.IsCustom("vaultuiaccent"))
        assert.are.equal("vaultuiaccent-65", ns.Modules.Style.Theme().dark.primary)
        assert.are.same(rgb(VCL, "vaultuiaccent-65"), buttonFill(session, button))
        -- Short hex works too and is saved in full.
        slash(session, "accent #08f")
        assert.are.equal("#0088ff", settings(ns).accent)
        assert.are.same(rgb(VCL, "vaultuiaccent-65"), buttonFill(session, button))
    end)

    it("changes the background (the surface setting) with /vui background", function()
        local session, VCL, ns = boot()
        assert.matches("background: slate$", slash(session, "background slate"))
        assert.are.equal("slate", settings(ns).surface)
        assert.are.equal("slate-10", ns.Modules.Style.Theme().dark.background)
        assert.are.equal("slate-95", ns.Modules.Style.Theme().light.background)
        VCL.SetMode("light")
        local shown = slash(session, "surface #123456")
        local background = VCL.Color.ToHex(VCL.Palette.Get("vaultuisurface-95"))
        assert.matches("Backgrounds use " .. background .. " in this mode", shown)
        assert.are.equal("#123456", settings(ns).surface)
        assert.are.equal("vaultuisurface-10", ns.Modules.Style.Theme().dark.background)
        assert.is_true(VCL.Palette.IsCustom("vaultuisurface"))
    end)

    it("keeps /vui surface as an alias of /vui background", function()
        local session, _, ns = boot()
        assert.matches("background: slate$", slash(session, "surface slate"))
        assert.are.equal("slate", settings(ns).surface)
        local chat = session:chat()
        slash(session, "surface")
        assert.matches("background: slate$", chat[#chat - 1])
        assert.matches("usage: /vui background ", chat[#chat])
        assert.matches('Unknown color "nope"', slash(session, "surface nope"))
        assert.are.equal("slate", settings(ns).surface)
        assert.are.same({}, session:errors())
    end)

    it("shows the background with /vui background and its usage line", function()
        local session = boot()
        local chat = session:chat()
        slash(session, "background")
        assert.are.equal("|cffffc857VaultUI|r background: neutral", chat[#chat - 1])
        assert.matches("usage: /vui background <color family, #hex or default>", chat[#chat])
    end)

    it("shows the setting, explains bad input and keeps the old value", function()
        local session, VCL, ns = boot()
        local chat = session:chat()
        slash(session, "accent")
        assert.are.equal("|cffffc857VaultUI|r accent: azure", chat[#chat - 1])
        assert.matches("usage: /vui accent", chat[#chat])
        -- Only V2's own families: not VaultUI's custom ones, nor one another AddOn registered.
        VCL.RegisterColorFamily("otherbrand", "#ff0000")
        slash(session, "surface #123456")
        local bads = { "zinc", "amber-400", "#12", "#gggggg", "white", "ff8800", "vaultuiaccent", "vaultuisurface" }
        bads[#bads + 1] = "otherbrand"
        bads[#bads + 1] = "vaultuisecondary"
        bads[#bads + 1] = "vaultuitertiary"
        for _, bad in ipairs(bads) do
            assert.matches('Unknown color "' .. string.gsub(bad, "%-", "%%-") .. '"', slash(session, "accent " .. bad))
        end
        assert.are.equal("azure", settings(ns).accent)
        slash(session, "surface nope")
        assert.are.equal("#123456", settings(ns).surface)
    end)

    it("ignores upper case in the command and the color", function()
        local session, _, ns = boot()
        slash(session, "ACCENT Forest")
        assert.are.equal("forest", settings(ns).accent)
    end)

    it("restores the default with /vui accent default", function()
        local session, _, ns = boot()
        slash(session, "accent pink")
        assert.matches("accent: azure$", slash(session, "accent default"))
        assert.are.equal("azure", settings(ns).accent)
    end)

    it("lists V2's families with /vui colors", function()
        local session, VCL = boot()
        local chat = session:chat()
        slash(session, "colors")
        local listed = string.match(chat[#chat - 1], "color families: (.+)$")
        local names = {}
        for name in string.gmatch(listed, "[^, ]+") do
            names[#names + 1] = name
        end
        assert.are.equal(30, #names)
        assert.are.equal("crimson", names[1])
        for _, name in ipairs(names) do
            assert.is_true(VCL.Palette.IsV2(name))
        end
        assert.matches("hex color", chat[#chat])
        assert.matches("/vui colors", slash(session, "help"))
    end)

    it("keeps the settings across a reload and reads a stale value as the default", function()
        local session = boot()
        slash(session, "accent #ff8800")
        slash(session, "surface slate")
        local saved = session:logout()
        assert.are.same({ accent = "#ff8800", surface = "slate" }, saved.VaultUIDB.profiles.Default.plugins.Style)
        local again, VCL, ns = boot({ saved = saved })
        assert.are.equal("vaultuiaccent-65", ns.Modules.Style.Theme().dark.primary)
        assert.are.equal("slate-10", ns.Modules.Style.Theme().dark.background)
        local button = VCL.Button(again.env.UIParent, { label = "x" })
        assert.are.same(rgb(VCL, "vaultuiaccent-65"), buttonFill(again, button))

        saved.VaultUIDB.profiles.Default.plugins.Style.accent = "amber-400"
        local stale, _, staleNs = boot({ saved = saved })
        assert.are.equal("azure", staleNs.Modules.Style.Get("accent"))
        assert.are.equal("azure-65", staleNs.Modules.Style.Theme().dark.primary)
        assert.are.same({}, stale:errors())
    end)

    it("restyles when the profile changes", function()
        local session, VCL, ns = boot()
        local button = VCL.Button(session.env.UIParent, { label = "x" })
        slash(session, "accent forest")
        assert.are.same(rgb(VCL, "forest-65"), buttonFill(session, button))
        ns.DB.NewProfile("Raid")
        ns.Kernel.SetProfile("Raid")
        assert.are.equal("azure", ns.Modules.Style.Get("accent"))
        assert.are.same(rgb(VCL, "azure-65"), buttonFill(session, button))
        ns.Kernel.SetProfile("Default")
        assert.are.same(rgb(VCL, "forest-65"), buttonFill(session, button))
    end)

    it("offers named commands for the two settings", function()
        local session, VCL, ns = boot()
        assert.is_true(VCL.RunCommand("vaultui.setAccent", { color = "pink" }))
        assert.are.equal("pink", settings(ns).accent)
        VCL.RunCommand("vaultui.setSurface", { color = "#fedcba" })
        assert.are.equal("#fedcba", settings(ns).surface)
        assert.are.same({}, session:errors())
    end)

    it("offers named commands for secondary, tertiary and background (since plugin API 0.3)", function()
        local session, VCL, ns = boot()
        assert.is_true(VCL.HasCommand("vaultui.setSecondary"))
        assert.is_true(VCL.RunCommand("vaultui.setSecondary", { color = "forest" }))
        assert.are.equal("forest", settings(ns).secondary)
        assert.is_true(VCL.RunCommand("vaultui.setTertiary", { color = "#123456" }))
        assert.are.equal("#123456", settings(ns).tertiary)
        assert.is_true(VCL.RunCommand("vaultui.setBackground", { color = "slate" }))
        assert.are.equal("slate", settings(ns).surface)
        -- vaultui.setSurface stays as the alias.
        assert.is_true(VCL.RunCommand("vaultui.setSurface", { color = "gray" }))
        assert.are.equal("gray", settings(ns).surface)
        local chat = session:chat()
        VCL.RunCommand("vaultui.setTertiary", { color = "zinc" })
        assert.matches('Unknown color "zinc"', chat[#chat])
        assert.are.equal("#123456", settings(ns).tertiary)
        assert.are.same({}, session:errors())
    end)

    it("explains an unknown or missing color from a named command in chat", function()
        local session, VCL, ns = boot()
        local chat = session:chat()
        VCL.RunCommand("vaultui.setAccent", { color = "zinc" })
        assert.matches('Unknown color "zinc"', chat[#chat])
        VCL.RunCommand("vaultui.setSurface", {})
        assert.matches("No color given", chat[#chat])
        VCL.RunCommand("vaultui.setAccent")
        assert.matches("No color given", chat[#chat])
        assert.are.equal("azure", settings(ns).accent)
        assert.are.equal("neutral", settings(ns).surface)
        -- Not errors: many bad clicks must not trip the Style module's circuit breaker.
        for _ = 1, 12 do
            VCL.RunCommand("vaultui.setAccent", { color = "zinc" })
        end
        assert.are.same({}, session:errors())
        assert.are.equal("enabled", ns.Modules.Style.handle:GetState())
        -- While the module is off they do nothing and say nothing.
        ns.Kernel.Disable("Style", "test")
        local lines = #chat
        VCL.RunCommand("vaultui.setAccent", { color = "zinc" })
        assert.are.equal(lines, #chat)
        assert.are.equal("azure", settings(ns).accent)
    end)

    it("keeps its contrast rules when someone else registers its custom family again", function()
        local session, VCL, ns = boot()
        slash(session, "accent #808080")
        -- Another AddOn replaces the family behind VaultUI's back.
        VCL.RegisterColorFamily("vaultuiaccent", "#00ffff")
        assert.are.equal("#808080", ns.Modules.Style.Get("accent"))
        local libNs = session.ns.VaultComponentsLib
        for _, mode in ipairs({ "dark", "light" }) do
            local c = libNs.Style.Tokens("VaultUI", mode).color
            local function ratio(a, b)
                local r1, g1, b1 = VCL.Palette.Get(a)
                local r2, g2, b2 = VCL.Palette.Get(b)
                return VCL.Color.Contrast(r1, g1, b1, r2, g2, b2)
            end
            assert.is_true(ratio(c.background, c.ring) >= 3, mode .. " ring")
            assert.is_true(ratio(c.primary, c["primary-foreground"]) >= 4.5, mode .. " primary text")
            assert.is_true(ratio(c["primary-hover"], c["primary-foreground"]) >= 4.5, mode .. " hover text")
        end
    end)

    it("refuses changes while the module is off", function()
        local session, _, ns = boot()
        ns.Kernel.Disable("Style", "test")
        assert.matches("turned off", slash(session, "accent forest"))
        assert.are.equal("azure", settings(ns).accent)
    end)
end)

describe("the secondary and tertiary colors", function()
    local CASES = {
        { key = "secondary", default = "strawberry", family = "vaultuisecondary", what = "Secondary buttons" },
        { key = "tertiary", default = "purple", family = "vaultuitertiary", what = "Tertiary buttons" },
    }

    it("default to strawberry and purple, V2's own, and are theme options", function()
        local _, VCL, ns = boot()
        local Style = ns.Modules.Style
        assert.are.equal("strawberry", Style.Get("secondary"))
        assert.are.equal("purple", Style.Get("tertiary"))
        assert.are.equal("strawberry", Style.DEFAULTS.secondary)
        assert.are.equal("purple", Style.DEFAULTS.tertiary)
        assert.are.same({
            primary = "azure",
            highlight = "azure",
            secondary = "strawberry",
            tertiary = "purple",
            surface = "neutral",
        }, Style.Options())
        local expected = VCL.Theme({ primary = "azure", highlight = "azure", surface = "neutral" })
        assert.are.same(expected.dark, Style.Theme().dark)
        local keys = {}
        for _, key in ipairs(Style.KEYS) do
            keys[key] = true
        end
        assert.is_true(keys.secondary and keys.tertiary)
        assert.are.same({ "accent", "secondary", "tertiary", "surface" }, Style.COLOR_KEYS)
    end)

    for _, case in ipairs(CASES) do
        it("set " .. case.key .. " to a family with /vui " .. case.key .. " and restyle", function()
            local session, _, ns = boot()
            local libNs = session.ns.VaultComponentsLib
            assert.are.equal(
                "|cffffc857VaultUI|r " .. case.key .. ": forest",
                slash(session, string.upper(case.key) .. " Forest")
            )
            assert.are.equal("forest", settings(ns)[case.key])
            assert.are.equal("forest", ns.Modules.Style.Options()[case.key])
            assert.are.equal("forest", ns.Modules.Style.Theme().slots[case.key])
            local role = libNs.Style.Tokens("VaultUI", "dark").color[case.key]
            assert.matches("^forest%-", role)
            -- The accent is left alone.
            assert.are.equal("azure", settings(ns).accent)
            assert.are.same({}, session:errors())
        end)

        it("take a hex color for " .. case.key .. " as the custom family " .. case.family, function()
            local session, VCL, ns = boot()
            local Style = ns.Modules.Style
            local chat = session:chat()
            slash(session, case.key .. " #FF8800")
            assert.matches(case.key .. ": #ff8800$", chat[#chat - 1])
            assert.matches(case.what .. " use " .. Style.Swatch(case.key) .. " in this mode", chat[#chat])
            assert.are.equal("#ff8800", settings(ns)[case.key])
            assert.is_true(VCL.Palette.IsCustom(case.family))
            assert.are.equal(case.family, Style.Options()[case.key])
            assert.matches("^" .. case.family .. "%-", Style.Theme().dark[case.key])
            assert.are.equal(VCL.Color.ToHex(VCL.Palette.Get(Style.Theme().dark[case.key])), Style.Swatch(case.key))
            slash(session, case.key .. " #08f")
            assert.are.equal("#0088ff", settings(ns)[case.key])
            assert.are.same({}, session:errors())
        end)

        it("show " .. case.key .. ", refuse bad input, keep the old value, and reset with default", function()
            local session, _, ns = boot()
            local chat = session:chat()
            slash(session, case.key)
            assert.are.equal("|cffffc857VaultUI|r " .. case.key .. ": " .. case.default, chat[#chat - 1])
            assert.matches("usage: /vui " .. case.key .. " <color family, #hex or default>", chat[#chat])
            slash(session, case.key .. " teal")
            for _, bad in ipairs({ "zinc", "#12", "ff8800", case.family, "vaultuiaccent" }) do
                assert.matches('Unknown color "' .. bad .. '"', slash(session, case.key .. " " .. bad))
            end
            assert.matches("No color given", (ns.Modules.Style.UnknownColorText("")))
            assert.are.equal("teal", settings(ns)[case.key])
            assert.matches(case.key .. ": " .. case.default .. "$", slash(session, case.key .. " default"))
            assert.are.equal(case.default, ns.Modules.Style.Get(case.key))
            assert.is_nil(ns.Modules.Style.Parse(case.key, "amber-50"))
            assert.are.equal("#aabbcc", ns.Modules.Style.Parse(case.key, " #ABC "))
            assert.are.same({}, session:errors())
        end)

        it("keep " .. case.key .. "'s contrast rules with a mid-grey hex", function()
            local session, VCL, ns = boot()
            slash(session, case.key .. " #808080")
            local libNs = session.ns.VaultComponentsLib
            for _, mode in ipairs({ "dark", "light" }) do
                local c = libNs.Style.Tokens("VaultUI", mode).color
                local r1, g1, b1 = VCL.Palette.Get(c[case.key])
                local r2, g2, b2 = VCL.Palette.Get(c[case.key .. "-foreground"])
                assert.is_true(VCL.Color.Contrast(r1, g1, b1, r2, g2, b2) >= 4.5, mode)
            end
            assert.are.equal("#808080", ns.Modules.Style.Get(case.key))
        end)
    end

    it("are saved, survive a reload, stale values read as the default, and each profile has its own", function()
        local session = boot()
        slash(session, "secondary #ff8800")
        slash(session, "tertiary teal")
        local saved = session:logout()
        assert.are.same({ secondary = "#ff8800", tertiary = "teal" }, saved.VaultUIDB.profiles.Default.plugins.Style)
        local again, _, ns = boot({ saved = saved })
        assert.are.equal("vaultuisecondary", ns.Modules.Style.Options().secondary)
        assert.are.equal("teal", ns.Modules.Style.Get("tertiary"))
        ns.DB.NewProfile("Raid")
        ns.Kernel.SetProfile("Raid")
        assert.are.equal("strawberry", ns.Modules.Style.Get("secondary"))
        ns.Kernel.SetProfile("Default")
        assert.are.equal("#ff8800", ns.Modules.Style.Get("secondary"))
        assert.are.same({}, again:errors())

        saved.VaultUIDB.profiles.Default.plugins.Style.tertiary = "purple-400"
        local stale, _, staleNs = boot({ saved = saved })
        assert.are.equal("purple", staleNs.Modules.Style.Get("tertiary"))
        assert.are.same({}, stale:errors())
    end)

    it("refuse changes while the module is off", function()
        local session, _, ns = boot()
        ns.Kernel.Disable("Style", "test")
        assert.matches("turned off", slash(session, "secondary forest"))
        assert.matches("turned off", slash(session, "tertiary forest"))
        assert.are.equal("strawberry", ns.Modules.Style.Get("secondary"))
        assert.are.equal("purple", ns.Modules.Style.Get("tertiary"))
    end)
end)

describe("the mode and reduced motion settings", function()
    it("default to dark, and to false with no Motion Sickness CVars", function()
        local _, VCL, ns = boot()
        local Style = ns.Modules.Style
        assert.are.equal("dark", Style.Get("mode"))
        assert.is_false(Style.Get("reducedMotion"))
        assert.are.equal("dark", VCL.GetMode())
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.is_true(Style.IsOn())
    end)

    it("set light, which changes the library's mode and is saved", function()
        local _, VCL, ns = boot()
        local Style = ns.Modules.Style
        local ok, value = Style.Set("mode", " Light ")
        assert.is_true(ok)
        assert.are.equal("light", value)
        assert.are.equal("light", VCL.GetMode())
        assert.are.equal("light", settings(ns).mode)
        assert.are.equal("light", Style.Get("mode"))
        assert.same({ true, "dark" }, { Style.Set("mode", "default") })
        assert.are.equal("dark", VCL.GetMode())
    end)

    it("refuse an unknown mode and change nothing", function()
        local _, VCL, ns = boot()
        local Style = ns.Modules.Style
        Style.Set("mode", "light")
        for _, bad in ipairs({ "dim", "", "#ffffff", true, 1 }) do
            assert.same({ false, "invalid" }, { Style.Set("mode", bad) })
        end
        assert.are.equal("light", settings(ns).mode)
        assert.are.equal("light", VCL.GetMode())
    end)

    it("turn reduced motion on with true and off again with false", function()
        local _, VCL, ns = boot()
        local Style = ns.Modules.Style
        assert.same({ true, true }, { Style.Set("reducedMotion", true) })
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.is_true(settings(ns).reducedMotion)
        assert.same({ true, false }, { Style.Set("reducedMotion", false) })
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.is_false(Style.Get("reducedMotion"))
        assert.same({ false, "invalid" }, { Style.Set("reducedMotion", "yes") })
        assert.is_false(VCL.Animate.IsReducedMotion())
    end)

    it("survive a reload", function()
        local session, _, ns = boot()
        ns.Modules.Style.Set("mode", "light")
        ns.Modules.Style.Set("reducedMotion", true)
        local saved = session:logout()
        local slice = saved.VaultUIDB.profiles.Default.plugins.Style
        assert.are.equal("light", slice.mode)
        assert.is_true(slice.reducedMotion)
        local again, VCL, againNs = boot({ saved = saved })
        assert.are.equal("light", againNs.Modules.Style.Get("mode"))
        assert.is_true(againNs.Modules.Style.Get("reducedMotion"))
        assert.are.equal("light", VCL.GetMode())
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.are.same({}, again:errors())
    end)

    it("apply the new profile's values when the profile changes", function()
        local _, VCL, ns = boot()
        local Style = ns.Modules.Style
        Style.Set("mode", "light")
        Style.Set("reducedMotion", true)
        ns.DB.NewProfile("Raid")
        ns.Kernel.SetProfile("Raid")
        assert.are.equal("dark", VCL.GetMode())
        assert.is_false(VCL.Animate.IsReducedMotion())
        ns.Kernel.SetProfile("Default")
        assert.are.equal("light", VCL.GetMode())
        assert.is_true(VCL.Animate.IsReducedMotion())
    end)

    it("refuse changes while the module is off", function()
        local _, VCL, ns = boot()
        local Style = ns.Modules.Style
        Style.Set("mode", "light")
        Style.Set("reducedMotion", true)
        ns.Kernel.Disable("Style", "test")
        assert.is_false(Style.IsOn())
        assert.same({ false, "off" }, { Style.Set("mode", "dark") })
        assert.same({ false, "off" }, { Style.Set("reducedMotion", false) })
        assert.are.equal("light", settings(ns).mode)
        assert.is_true(settings(ns).reducedMotion)
        -- Turning the module off leaves the library as it was.
        assert.are.equal("light", VCL.GetMode())
        assert.is_true(VCL.Animate.IsReducedMotion())
    end)

    -- Another AddOn calling the library directly changes the mode for the session only; /vui mode
    -- (slash_spec.lua) is what saves it.
    it("leave the saved mode alone when VCL.SetMode switches it for the session", function()
        local _, VCL, ns = boot()
        VCL.SetMode("light")
        assert.are.equal("light", VCL.GetMode())
        assert.are.equal("dark", ns.Modules.Style.Get("mode"))
        assert.are.equal("dark", settings(ns).mode)
    end)

    -- The VaultUI style's azure accent (amber until ADR-0062). ADR-0057 (the web look) replaced ADR-0043's 3:1 track:
    -- the Switch is now a recessed well in the primary family (`$switch-well`, `$switch-well-on`)
    -- and the silver thumb's side and the brighter frame show the state, as on the web. The off
    -- well against on is pinned here so a change to the well roles is a deliberate one. In dark mode
    -- the azure well is a dark recess on a dark page (1.00:1 on $muted): its frame shows it.
    it("gives the Switch a well that shows on every surface, with the web's off and on wells", function()
        local _, VCL = boot()
        assert.are.same({
            ["$background"] = "1.35",
            ["$card"] = "1.18",
            ["$popover"] = "1.18",
            ["$muted"] = "1.00",
            rest = "1.33",
            hover = "1.33",
            pressed = "1.33",
        }, measureTrack(VCL, "VaultUI", "dark"))
        assert.are.same({
            ["$background"] = "12.16",
            ["$card"] = "12.92",
            ["$popover"] = "12.92",
            ["$muted"] = "10.74",
            rest = "1.46",
            hover = "1.46",
            pressed = "1.46",
        }, measureTrack(VCL, "VaultUI", "light"))
    end)
end)

-- ADR-0056: while the player has not set reducedMotion, it follows the game's Motion Sickness
-- setting, which reads on when CameraKeepCharacterCentered is off and
-- CameraReduceUnexpectedMovement is on (Blizzard_SettingsDefinitions_Frame/Accessibility.lua).
describe("reduced motion and the game's Motion Sickness setting", function()
    local KEEP, REDUCE = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
    local SICK = { [KEEP] = "0", [REDUCE] = "1" }
    local WELL = { [KEEP] = "1", [REDUCE] = "0" }

    -- boot() with a copy of `cvars`, since setCVar changes the session's table.
    local function bootWith(cvars, opts)
        local copy = {}
        for k, v in pairs(cvars) do
            copy[k] = v
        end
        opts = opts or {}
        opts.cvars = copy
        return boot(opts)
    end

    -- Counts VCL.SetMode calls from here on.
    local function countSetMode(VCL)
        local count = { n = 0 }
        local original = VCL.SetMode
        VCL.SetMode = function(...)
            count.n = count.n + 1
            return original(...)
        end
        return count
    end

    it("follows the game when unset: on", function()
        local session, VCL, ns = bootWith(SICK)
        local Style = ns.Modules.Style
        assert.are.equal("game", Style.ReducedMotionSource())
        assert.is_true(Style.GameReducedMotion())
        assert.is_true(Style.Get("reducedMotion"))
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.are.equal("default", settings(ns).reducedMotion)
        assert.are.same({}, session:errors())
    end)

    it("follows the game when unset: off, and each CVar alone is not enough", function()
        for _, cvars in ipairs({
            WELL,
            { [KEEP] = "0", [REDUCE] = "0" },
            { [KEEP] = "1", [REDUCE] = "1" },
        }) do
            local session, VCL, ns = bootWith(cvars)
            assert.is_false(ns.Modules.Style.Get("reducedMotion"))
            assert.is_false(VCL.Animate.IsReducedMotion())
            assert.are.equal("game", ns.Modules.Style.ReducedMotionSource())
            assert.are.same({}, session:errors())
        end
    end)

    it("counts a CVar the client does not know as off", function()
        for _, cvars in ipairs({ {}, { [KEEP] = "0" }, { [REDUCE] = "1" } }) do
            local session, VCL, ns = bootWith(cvars)
            assert.is_false(ns.Modules.Style.GameReducedMotion())
            assert.is_false(VCL.Animate.IsReducedMotion())
            assert.are.same({}, session:errors())
        end
    end)

    it("counts the game as off when C_CVar is missing or raises an error", function()
        local session, VCL, ns = bootWith(SICK)
        session.env.C_CVar.GetCVarBool = function()
            error("no")
        end
        assert.is_false(ns.Modules.Style.GameReducedMotion())
        session.env.C_CVar = nil
        assert.is_false(ns.Modules.Style.GameReducedMotion())
        assert.is_true(VCL.Animate.IsReducedMotion(), "nothing changes until an update")
        assert.are.same({}, session:errors())
    end)

    it("updates live on CVAR_UPDATE, in any case of the name, without SetMode", function()
        local session, VCL, ns = bootWith(WELL)
        local setMode = countSetMode(VCL)
        session:setCVar(KEEP, "0")
        assert.is_false(VCL.Animate.IsReducedMotion(), "one CVar of two")
        session:setCVar(REDUCE, "1")
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.is_true(ns.Modules.Style.Get("reducedMotion"))
        session.world.cvars[KEEP] = "1"
        session:fire("CVAR_UPDATE", string.lower(KEEP), "1")
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.equal(0, setMode.n)
        assert.are.same({}, session:errors())
    end)

    it("ignores an unrelated CVar and a non-string or secret name", function()
        local session, VCL, ns = bootWith(WELL)
        local calls = 0
        local original = VCL.Animate.SetReducedMotion
        VCL.Animate.SetReducedMotion = function(...)
            calls = calls + 1
            return original(...)
        end
        session.world.cvars[KEEP], session.world.cvars[REDUCE] = "0", "1"
        session:setCVar("cameraDistanceMaxZoomFactor", "2")
        session:fire("CVAR_UPDATE", nil, "1")
        session:fire("CVAR_UPDATE", 5, "1")
        session:fire("CVAR_UPDATE", Harness.secret(KEEP), "0")
        assert.are.equal(0, calls)
        assert.is_false(VCL.Animate.IsReducedMotion())
        -- The Appearance page's refresh (its Motion section calls SyncGame) or the next matching
        -- event picks the change up.
        assert.is_true(ns.Modules.Style.SyncGame(true))
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.is_false(ns.Modules.Style.SyncGame(true), "nothing changed since")
        assert.are.same({}, session:errors())
    end)

    it("lets the player's choice win over later CVar changes", function()
        local session, VCL, ns = bootWith(SICK)
        local Style = ns.Modules.Style
        assert.same({ true, false }, { Style.Set("reducedMotion", false) })
        assert.are.equal("player", Style.ReducedMotionSource())
        assert.is_false(VCL.Animate.IsReducedMotion())
        session:setCVar(KEEP, "0")
        session:setCVar(REDUCE, "1")
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.same({ true, true }, { Style.Set("reducedMotion", true) })
        session:setCVar(REDUCE, "0")
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.is_true(Style.Get("reducedMotion"))
        assert.is_false(Style.SyncGame())
        assert.are.same({}, session:errors())
    end)

    it('follows the game again after Set("default")', function()
        local session, VCL, ns = bootWith(SICK)
        local Style = ns.Modules.Style
        Style.Set("reducedMotion", false)
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.same({ true, "default" }, { Style.Set("reducedMotion", " Default ") })
        assert.are.equal("game", Style.ReducedMotionSource())
        assert.is_true(VCL.Animate.IsReducedMotion())
        session:setCVar(REDUCE, "0")
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.same({}, session:errors())
    end)

    it("reads the CVars again at VARIABLES_LOADED, which loads server CVars without CVAR_UPDATE", function()
        local session, VCL, ns = bootWith({})
        assert.is_false(VCL.Animate.IsReducedMotion())
        -- The server's account CVars arrive after PLAYER_LOGIN; no CVAR_UPDATE fires.
        session.world.cvars[KEEP], session.world.cvars[REDUCE] = "0", "1"
        assert.is_false(VCL.Animate.IsReducedMotion())
        session:fire("VARIABLES_LOADED")
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.is_true(ns.Modules.Style.Get("reducedMotion"))
        -- PLAYER_ENTERING_WORLD (a loading screen) reads them too.
        session.world.cvars[REDUCE] = "0"
        session:fire("PLAYER_ENTERING_WORLD", false, false)
        assert.is_false(VCL.Animate.IsReducedMotion())
        -- The player's own choice still wins.
        ns.Modules.Style.Set("reducedMotion", false)
        session.world.cvars[REDUCE] = "1"
        session:fire("VARIABLES_LOADED")
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.same({}, session:errors())
    end)

    it("stops following while the module is off", function()
        local session, VCL, ns = bootWith(WELL)
        local Style = ns.Modules.Style
        ns.Kernel.Disable("Style", "test")
        session:setCVar(KEEP, "0")
        session:setCVar(REDUCE, "1")
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.is_false(Style.SyncGame())
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.same({}, session:errors())
    end)

    it("keeps a saved choice across a reload and strips the default at logout", function()
        local plugins = bootWith(SICK):logout().VaultUIDB.profiles.Default.plugins
        assert.is_nil(plugins and plugins.Style and plugins.Style.reducedMotion)
        local session, _, ns = bootWith(SICK)
        ns.Modules.Style.Set("reducedMotion", false)
        local saved = session:logout()
        assert.is_false(saved.VaultUIDB.profiles.Default.plugins.Style.reducedMotion)
        local again, VCL, againNs = bootWith(SICK, { saved = saved })
        assert.are.equal("player", againNs.Modules.Style.ReducedMotionSource())
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.same({}, again:errors())
    end)

    it("reads an old saved true as the player's choice", function()
        local session = boot()
        session.ns.VaultUI.Modules.Style.Set("reducedMotion", true)
        local saved = session:logout()
        local again, VCL, ns = bootWith(WELL, { saved = saved })
        assert.are.equal("player", ns.Modules.Style.ReducedMotionSource())
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.are.same({}, again:errors())
    end)

    it("follows each profile's own choice, or the game", function()
        local session, VCL, ns = bootWith(SICK)
        local Style = ns.Modules.Style
        Style.Set("reducedMotion", false)
        ns.DB.NewProfile("Raid")
        ns.Kernel.SetProfile("Raid")
        assert.are.equal("game", Style.ReducedMotionSource())
        assert.is_true(VCL.Animate.IsReducedMotion())
        ns.Kernel.SetProfile("Default")
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.same({}, session:errors())
    end)
end)

-- The font settings (build spec vcl-media.md section 5.1): VaultUI's font tokens.
describe("the font settings", function()
    local CORE = "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\"
    local NEXT = CORE .. "AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Regular.ttf"
    local PLEX = CORE .. "IBMPlexSansCondensed\\IBMPlexSansCondensed-Bold.ttf"
    local FREDOKA_SEMIBOLD = CORE .. "Fredoka\\Fredoka-SemiBold.ttf"

    local function fontTokens(session)
        return session.ns.VaultComponentsLib.Style.Tokens("VaultUI", "dark").font
    end

    -- The file a Text widget draws with, after any queued restyle.
    local function textFont(session, text)
        session:flush()
        return (text:GetFont())
    end

    it("default to Atkinson Hyperlegible Next, Fredoka SemiBold for headings, Atkinson Mono and Plex", function()
        local session, _, ns = boot()
        local Style = ns.Modules.Style
        assert.are.equal("atkinson-next", Style.Get("fontSans"))
        assert.are.equal("fredoka", Style.Get("fontDisplay"))
        assert.are.equal("atkinson-mono", Style.Get("fontMono"))
        assert.are.equal("plex-condensed", Style.Get("fontCondensed"))
        assert.same({
            sans = "atkinson-next",
            sansBold = "atkinson-next",
            display = FREDOKA_SEMIBOLD,
            mono = "atkinson-mono",
            condensed = "plex-condensed",
        }, fontTokens(session))
        -- The library's own default stays the game font.
        assert.are.equal("game", session.ns.VaultComponentsLib.Style.Tokens("Base", "dark").font.sans)
    end)

    it("set both weights from one choice and repaint every widget", function()
        local session, VCL, ns = boot()
        local text = VCL.Text(session.env.UIParent, { text = "x", size = "base" })
        assert.are.equal(NEXT, textFont(session, text))
        assert.same({ true, "plex-condensed" }, { ns.Modules.Style.Set("fontSans", " Plex-Condensed ") })
        local tokens = fontTokens(session)
        assert.are.equal("plex-condensed", tokens.sans)
        assert.are.equal("plex-condensed", tokens.sansBold)
        assert.are.equal(PLEX, textFont(session, text))
        ns.Modules.Style.Set("fontSans", "game")
        assert.are.equal(session.env.STANDARD_TEXT_FONT, textFont(session, text))
        assert.same({ true, "atkinson-next" }, { ns.Modules.Style.Set("fontSans", "default") })
        assert.are.equal(NEXT, textFont(session, text))
    end)

    it("set display, mono and condensed each on their own token", function()
        local session, _, ns = boot()
        local Style = ns.Modules.Style
        Style.Set("fontDisplay", "atkinson-next")
        Style.Set("fontMono", "game")
        Style.Set("fontCondensed", "atkinson-mono")
        local tokens = fontTokens(session)
        assert.are.equal("atkinson-next", tokens.display)
        assert.are.equal("game", tokens.mono)
        assert.are.equal("atkinson-mono", tokens.condensed)
        assert.are.equal("atkinson-next", tokens.sans)
    end)

    it("keep an unknown family and draw it with the game font", function()
        local session, VCL, ns = boot()
        local text = VCL.Text(session.env.UIParent, { text = "x", size = "base" })
        assert.same({ true, "gone-family" }, { ns.Modules.Style.Set("fontSans", "gone-family") })
        assert.are.equal("gone-family", ns.Modules.Style.Get("fontSans"))
        assert.are.equal(session.env.STANDARD_TEXT_FONT, textFont(session, text))
        assert.same({}, session:errors())
    end)

    -- Font import is gone (ADR-0052). A key it saved ("mymedia:<file name>") gives the setting's
    -- default, whatever the file name, and nothing errors.
    it("give the default for a saved key of the removed font import", function()
        local session, _, ns = boot()
        ns.Modules.Style.Set("fontSans", "plex-condensed")
        local saved = session:logout()
        local slice = saved.VaultUIDB.profiles.Default.plugins.Style
        slice.fontSans = "mymedia:mine.ttf"
        slice.fontMono = "mymedia:my font (bold).ttf"
        slice.fontCondensed = "MyMedia:Code.otf"
        local again, VCL, againNs = boot({ saved = saved })
        local Style = againNs.Modules.Style
        assert.are.equal("atkinson-next", Style.Get("fontSans"))
        assert.are.equal("atkinson-mono", Style.Get("fontMono"))
        assert.are.equal("plex-condensed", Style.Get("fontCondensed"))
        local text = VCL.Text(again.env.UIParent, { text = "x", size = "base" })
        assert.are.equal(NEXT, textFont(again, text))
        for _, option in ipairs(againNs.Fonts.Choices("display", true)) do
            assert.is_nil(string.find(option.value, "^mymedia:"), option.value)
        end
        assert.same({}, again:errors())
    end)

    -- JetBrains Mono left VaultUI Media on 2026-12-19, replaced by Fira Code (the owner's
    -- request: "Remove the Jetbrains Mono font and replace it with FiraCode Mono"). A saved
    -- "jetbrains-mono" reads as "fira-code", so a player who chose it keeps a mono with Cyrillic
    -- and the command glyph rather than falling back to the game font.
    it("read the removed jetbrains-mono family as fira-code, its replacement", function()
        local session, _, ns = boot()
        assert.same({ true, "fira-code" }, { ns.Modules.Style.Set("fontMono", "JetBrains-Mono") })
        local saved = session:logout()
        local slice = saved.VaultUIDB.profiles.Default.plugins.Style
        slice.fontMono = "jetbrains-mono"
        slice.fontDisplay = "jetbrains-mono"
        local again = Harness.new({ saved = saved })
        again:boot({ "VaultComponentsLib", "VaultUI_Media", "VaultUI" })
        local Style = again.ns.VaultUI.Modules.Style
        assert.are.equal("fira-code", Style.Get("fontMono"))
        assert.are.equal("fira-code", Style.Get("fontDisplay"))
        local VCL = again.env.LibStub("VaultComponentsLib-1.0")
        assert.are.equal("fira-code", again.ns.VaultComponentsLib.Style.Tokens("VaultUI", "dark").font.mono)
        assert.are.equal(
            "Interface\\AddOns\\VaultUI_Media\\Fonts\\FiraCode\\FiraCode-Regular.ttf",
            (VCL.Fonts.Path("fira-code", false))
        )
        assert.same({}, again:errors())
    end)

    it("refuse values that are not a family key, game or lsm:<name>", function()
        local _, _, ns = boot()
        local Style = ns.Modules.Style
        for _, bad in ipairs({ "", "  ", "Fonts\\FRIZQT__.TTF", "a/b", "lsm:", "lsm:   ", 12, true }) do
            assert.same({ false, "invalid" }, { Style.Set("fontMono", bad) }, tostring(bad))
        end
        assert.are.equal("atkinson-mono", Style.Get("fontMono"))
    end)

    it("draw another AddOn's font by its LibSharedMedia name, and the game font when it is gone", function()
        local session, VCL, ns = boot()
        VCL.Media.Register("font", "Spec Other", "Interface\\AddOns\\Other\\Other.ttf")
        local text = VCL.Text(session.env.UIParent, { text = "x", size = "base" })
        assert.same({ true, "lsm:Spec Other" }, { ns.Modules.Style.Set("fontSans", "LSM:Spec Other") })
        assert.are.equal("Interface\\AddOns\\Other\\Other.ttf", fontTokens(session).sans)
        assert.are.equal("Interface\\AddOns\\Other\\Other.ttf", textFont(session, text))
        ns.Modules.Style.Set("fontSans", "lsm:Nobody Has This")
        assert.are.equal("game", fontTokens(session).sans)
    end)

    it("fall back when the chosen family is turned off, once the style is applied again", function()
        local session, VCL, ns = boot()
        local text = VCL.Text(session.env.UIParent, { text = "x", size = "base" })
        assert.are.equal(NEXT, textFont(session, text))
        VCL.Fonts.Disable("atkinson-next")
        ns.Modules.Style.Apply()
        assert.are.equal(session.env.STANDARD_TEXT_FONT, textFont(session, text))
        VCL.Fonts.Enable("atkinson-next")
        ns.Modules.Style.Apply()
        assert.are.equal(NEXT, textFont(session, text))
    end)

    it("are saved per profile and survive a reload", function()
        local session, _, ns = boot()
        ns.Modules.Style.Set("fontSans", "plex-condensed")
        local saved = session:logout()
        assert.are.equal("plex-condensed", saved.VaultUIDB.profiles.Default.plugins.Style.fontSans)
        local again, VCL, againNs = boot({ saved = saved })
        assert.are.equal("plex-condensed", againNs.Modules.Style.Get("fontSans"))
        local text = VCL.Text(again.env.UIParent, { text = "x", size = "base" })
        assert.are.equal(PLEX, textFont(again, text))
        againNs.DB.NewProfile("Raid")
        againNs.Kernel.SetProfile("Raid")
        assert.are.equal("atkinson-next", fontTokens(again).sans)
        assert.are.equal(NEXT, textFont(again, text))
    end)
end)

-- The headings font (the owner's request of 2026-12-19: "Use Fredoka for Headings"). Fredoka is
-- in the library's core set, headings only; its regular slot is Medium and its bold slot
-- SemiBold. VaultUI's headings draw a headings-only family's bold file, so they are SemiBold.
-- Fredoka has Latin letters only: on ruRU, koKR, zhCN and zhTW VCL.Fonts does not register it and
-- the headings fall back to the game font, while the saved setting keeps its key.
describe("the headings font", function()
    local CORE = "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\"
    local FREDOKA_MEDIUM = CORE .. "Fredoka\\Fredoka-Medium.ttf"
    local FREDOKA_SEMIBOLD = CORE .. "Fredoka\\Fredoka-SemiBold.ttf"
    local NEXT = CORE .. "AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Regular.ttf"

    local function bootIn(locale, saved)
        local session = Harness.new({ saved = saved })
        session.world.locale = locale
        session:boot({ "VaultComponentsLib", "VaultUI" })
        return session, session.env.LibStub("VaultComponentsLib-1.0"), session.ns.VaultUI
    end

    local function headingFont(session, VCL)
        local heading = VCL.Text(session.env.UIParent, { text = "Heading", variant = "heading" })
        session:flush()
        return (heading:GetFont())
    end

    local function displayToken(session)
        return session.ns.VaultComponentsLib.Style.Tokens("VaultUI", "dark").font.display
    end

    it("draws headings in Fredoka SemiBold on Latin-alphabet clients", function()
        for _, locale in ipairs({ "enUS", "enGB", "deDE", "frFR", "esES", "esMX", "itIT", "ptBR" }) do
            local session, VCL, ns = bootIn(locale)
            assert.are.equal("fredoka", ns.Modules.Style.Get("fontDisplay"), locale)
            assert.are.equal(FREDOKA_SEMIBOLD, displayToken(session), locale)
            assert.are.equal(FREDOKA_SEMIBOLD, headingFont(session, VCL), locale)
            assert.same({}, session:errors(), locale)
        end
    end)

    it("falls back to the game font where Fredoka has no letters, and keeps the saved key", function()
        for _, locale in ipairs({ "ruRU", "koKR", "zhCN", "zhTW" }) do
            local session, VCL, ns = bootIn(locale)
            assert.are.equal("fredoka", ns.Modules.Style.Get("fontDisplay"), locale)
            assert.is_false(select(3, VCL.Fonts.Path("fredoka", true)), locale)
            assert.are.equal(session.env.STANDARD_TEXT_FONT, headingFont(session, VCL), locale)
            assert.same({}, session:errors(), locale)
        end
    end)

    it("keeps the body text's own font: only the display token changes", function()
        local session, VCL = bootIn("enUS")
        local body = VCL.Text(session.env.UIParent, { text = "x", size = "base" })
        session:flush()
        assert.are.equal(NEXT, (body:GetFont()))
        assert.are.equal("atkinson-next", session.ns.VaultComponentsLib.Style.Tokens("VaultUI", "dark").font.sans)
    end)

    it("uses the family's regular file when Fredoka is chosen for another role", function()
        local session, VCL, ns = bootIn("enUS")
        assert.same({ true, "fredoka" }, { ns.Modules.Style.Set("fontSans", "fredoka") })
        local tokens = session.ns.VaultComponentsLib.Style.Tokens("VaultUI", "dark").font
        assert.are.equal("fredoka", tokens.sans)
        local body = VCL.Text(session.env.UIParent, { text = "x", size = "base" })
        session:flush()
        assert.are.equal(FREDOKA_MEDIUM, (body:GetFont()))
    end)

    it("falls back to the game font when Fredoka is turned off, once the style is applied again", function()
        local session, VCL, ns = bootIn("enUS")
        VCL.Fonts.Disable("fredoka")
        ns.Modules.Style.Apply()
        assert.are.equal(session.env.STANDARD_TEXT_FONT, headingFont(session, VCL))
        VCL.Fonts.Enable("fredoka")
        ns.Modules.Style.Apply()
        assert.are.equal(FREDOKA_SEMIBOLD, headingFont(session, VCL))
    end)

    it("keeps a family that is not headings-only as its key, drawn in its regular file", function()
        local session, VCL, ns = bootIn("enUS")
        ns.Modules.Style.Set("fontDisplay", "atkinson-next")
        assert.are.equal("atkinson-next", displayToken(session))
        assert.are.equal(NEXT, headingFont(session, VCL))
    end)

    -- A player who saved another headings font keeps it across a reload. (A value equal to the
    -- old default, "game", was never saved: DB strips defaults at logout, so only a player who
    -- picks the game font from now on keeps it.)
    it("keeps a display font the player saved", function()
        for _, choice in ipairs({ "game", "atkinson-next", "plex-condensed", "lsm:Someone's Font" }) do
            local first, _, firstNs = bootIn("enUS")
            assert.is_true((firstNs.Modules.Style.Set("fontDisplay", choice)), choice)
            local saved = first:logout()
            assert.are.equal(choice, saved.VaultUIDB.profiles.Default.plugins.Style.fontDisplay, choice)
            local again, _, ns = bootIn("enUS", saved)
            assert.are.equal(choice, ns.Modules.Style.Get("fontDisplay"), choice)
            assert.are_not.equal(FREDOKA_SEMIBOLD, displayToken(again), choice)
        end
    end)
end)

-- Plain headings (the owner's request of 2026-12-20: "Remove the gradient from the headings.
-- White/Black should do fine. With the gradient dividers the gradient text is just too much.").
-- The VaultUI style overrides the library's Text recipe: its heading variant drops Base's stops
-- (`stops = false`) and draws in $foreground, so every heading under VaultUI's global style, other
-- authors' too, is plain. Base's own heading variant keeps its gradient for other styles.
describe("plain headings", function()
    it("the VaultUI style's heading variant has no stops and is $foreground", function()
        local session, VCL = boot()
        assert.are.equal("VaultUI", VCL.GetGlobalStyle())
        local resolved = VCL.ResolveStyle("VaultUI", "Text", { variant = "heading" })
        assert.is_false(resolved.parts.text.stops)
        assert.are.equal("$foreground", resolved.parts.text.color)
        assert.are.equal("xl", resolved.parts.text.fontSize)
        assert.are.equal("display", resolved.parts.text.font)
        -- Base is unchanged: the library's default for other styles.
        local base = VCL.ResolveStyle("Base", "Text", { variant = "heading" })
        assert.same({ "$primary", "$secondary", "$tertiary" }, base.parts.text.stops)
        assert.same({}, session:errors())
    end)

    it("draws any heading Text plain in $foreground, 4.5:1 on $card and $background, in both modes", function()
        local session, VCL, ns = boot()
        local heading = VCL.Text(session.env.UIParent, { text = "Another AddOn", variant = "heading", divider = true })
        for _, mode in ipairs({ "light", "dark" }) do
            assert.is_true(ns.Modules.Style.Set("mode", mode))
            session:flush()
            assert.are.equal("Another AddOn", heading:GetText(), mode)
            local t = VCL.ResolveStyle("VaultUI", "Text", {}).tokens
            local fr, fg, fb = VCL.Color.Resolve("$foreground", t)
            local r, g, b = heading:GetTextColor()
            assert.is_true(math.abs(r - fr) + math.abs(g - fg) + math.abs(b - fb) < 3 / 255, mode)
            for _, surface in ipairs({ "$card", "$background" }) do
                local sr, sg, sb = VCL.Color.Resolve(surface, t)
                local c = VCL.Color.Contrast(fr, fg, fb, sr, sg, sb)
                assert.is_true(c >= 4.5, mode .. " " .. surface .. " " .. c .. ":1")
            end
            assert.is_true(heading:GetDivider():IsShown(), "the gradient divider stays " .. mode)
        end
        assert.same({}, session:errors())
    end)
end)
