-- The Style module (ADR-0023): the accent, surface, mode and reducedMotion settings, the /vui accent, /vui surface
-- and /vui colors slash commands, the named commands, and restyling when a setting or the
-- profile changes.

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
    it("defaults to an amber accent on neutral surfaces, through VCL.Theme", function()
        local session, VCL, ns = boot()
        local Style = ns.Modules.Style
        assert.are.equal("amber", Style.Get("accent"))
        assert.are.equal("neutral", Style.Get("surface"))
        assert.are.same({
            surface = "neutral",
            primary = "amber",
            highlight = "amber",
            secondary = "strawberry",
            tertiary = "purple",
            destructive = "crimson",
            success = "forest",
            warning = "amber",
            info = "sky",
        }, Style.Theme().slots)
        local expected = VCL.Theme({ primary = "amber", highlight = "amber", surface = "neutral" })
        assert.are.same(expected.dark, Style.Theme().dark)
        assert.are.same(expected.light, Style.Theme().light)
        -- The style is registered with the options, so the library builds its colors.
        local libNs = session.ns.VaultComponentsLib
        assert.are.equal("amber-65", libNs.Style.Tokens("VaultUI", "dark").color.primary)
        assert.are.equal("amber-35", libNs.Style.Tokens("VaultUI", "light").color.ring)
        local button = VCL.Button(session.env.UIParent, { label = "x" })
        assert.are.same(rgb(VCL, "amber-65"), buttonFill(session, button))
        assert.are.same(rgb(VCL, "amber-50"), boxColor(session, button, "fill"))
        assert.are.same(rgb(VCL, "amber-25"), boxColor(session, button, "inner"))
        -- The light mode comes with it.
        VCL.SetMode("light")
        assert.are.same(rgb(VCL, expected.light.primary), buttonFill(session, button))
        assert.are.equal("amber-45", expected.light.primary)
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
        assert.matches("Buttons use " .. shown .. " in this mode", chat[#chat])
        assert.are.equal("#ff8800", settings(ns).accent)
        assert.is_true(VCL.Palette.IsCustom("vaultuiaccent"))
        assert.are.equal("vaultuiaccent-65", ns.Modules.Style.Theme().dark.primary)
        assert.are.same(rgb(VCL, "vaultuiaccent-65"), buttonFill(session, button))
        -- Short hex works too and is saved in full.
        slash(session, "accent #08f")
        assert.are.equal("#0088ff", settings(ns).accent)
        assert.are.same(rgb(VCL, "vaultuiaccent-65"), buttonFill(session, button))
    end)

    it("changes the surface with /vui surface", function()
        local session, VCL, ns = boot()
        assert.matches("surface: slate$", slash(session, "surface slate"))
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

    it("shows the setting, explains bad input and keeps the old value", function()
        local session, VCL, ns = boot()
        local chat = session:chat()
        slash(session, "accent")
        assert.are.equal("|cffffc857VaultUI|r accent: amber", chat[#chat - 1])
        assert.matches("usage: /vui accent", chat[#chat])
        -- Only V2's own families: not VaultUI's custom ones, nor one another AddOn registered.
        VCL.RegisterColorFamily("otherbrand", "#ff0000")
        slash(session, "surface #123456")
        local bads = { "zinc", "amber-400", "#12", "#gggggg", "white", "ff8800", "vaultuiaccent", "vaultuisurface" }
        bads[#bads + 1] = "otherbrand"
        for _, bad in ipairs(bads) do
            assert.matches('Unknown color "' .. string.gsub(bad, "%-", "%%-") .. '"', slash(session, "accent " .. bad))
        end
        assert.are.equal("amber", settings(ns).accent)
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
        assert.matches("accent: amber$", slash(session, "accent default"))
        assert.are.equal("amber", settings(ns).accent)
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
        assert.are.equal("amber", staleNs.Modules.Style.Get("accent"))
        assert.are.equal("amber-65", staleNs.Modules.Style.Theme().dark.primary)
        assert.are.same({}, stale:errors())
    end)

    it("restyles when the profile changes", function()
        local session, VCL, ns = boot()
        local button = VCL.Button(session.env.UIParent, { label = "x" })
        slash(session, "accent forest")
        assert.are.same(rgb(VCL, "forest-65"), buttonFill(session, button))
        ns.DB.NewProfile("Raid")
        ns.Kernel.SetProfile("Raid")
        assert.are.equal("amber", ns.Modules.Style.Get("accent"))
        assert.are.same(rgb(VCL, "amber-65"), buttonFill(session, button))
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

    it("explains an unknown or missing color from a named command in chat", function()
        local session, VCL, ns = boot()
        local chat = session:chat()
        VCL.RunCommand("vaultui.setAccent", { color = "zinc" })
        assert.matches('Unknown color "zinc"', chat[#chat])
        VCL.RunCommand("vaultui.setSurface", {})
        assert.matches("No color given", chat[#chat])
        VCL.RunCommand("vaultui.setAccent")
        assert.matches("No color given", chat[#chat])
        assert.are.equal("amber", settings(ns).accent)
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
        assert.are.equal("amber", settings(ns).accent)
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
        assert.are.equal("amber", settings(ns).accent)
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

    -- The VaultUI style's amber accent. ADR-0057 (the web look) replaced ADR-0043's 3:1 track:
    -- the Switch is now a recessed well in the primary family (`$switch-well`, `$switch-well-on`)
    -- and the silver thumb's side and the brighter frame show the state, as on the web. The off
    -- well against on is pinned here so a change to the well roles is a deliberate one.
    it("gives the Switch a well that shows on every surface, with the web's off and on wells", function()
        local _, VCL = boot()
        assert.are.same({
            ["$background"] = "2.50",
            ["$card"] = "2.19",
            ["$popover"] = "2.19",
            ["$muted"] = "1.84",
            rest = "1.67",
            hover = "1.67",
            pressed = "1.67",
        }, measureTrack(VCL, "VaultUI", "dark"))
        assert.are.same({
            ["$background"] = "6.25",
            ["$card"] = "6.64",
            ["$popover"] = "6.64",
            ["$muted"] = "5.51",
            rest = "1.90",
            hover = "1.90",
            pressed = "1.90",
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
        -- The Motion page's refresh (or the next matching event) picks the change up.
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

    local function fontTokens(session)
        return session.ns.VaultComponentsLib.Style.Tokens("VaultUI", "dark").font
    end

    -- The file a Text widget draws with, after any queued restyle.
    local function textFont(session, text)
        session:flush()
        return (text:GetFont())
    end

    it("default to Atkinson Hyperlegible Next, the game font for headings, Atkinson Mono and Plex", function()
        local session, _, ns = boot()
        local Style = ns.Modules.Style
        assert.are.equal("atkinson-next", Style.Get("fontSans"))
        assert.are.equal("game", Style.Get("fontDisplay"))
        assert.are.equal("atkinson-mono", Style.Get("fontMono"))
        assert.are.equal("plex-condensed", Style.Get("fontCondensed"))
        assert.same({
            sans = "atkinson-next",
            sansBold = "atkinson-next",
            display = "game",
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
