-- The VaultUI style: VaultUI's look, set as VaultComponentsLib's global style while this module is
-- on (ADR-0006), so every VaultComponentsLib widget, other authors' too, takes it.
--
-- The look is VCL.Theme (ADR-0023) with these player settings, saved in this module's settings
-- slice (handle.db) in the active profile. Four colors (Style.COLOR_KEYS, in the order the
-- Appearance page shows them):
--   accent     the primary and highlight slots: primary buttons, focus rings, input borders, and
--              the hover fill of ghost and outline buttons
--   secondary  the secondary slot: secondary buttons and the secondary tint (V2 default strawberry)
--   tertiary   the tertiary slot: tertiary buttons and the tertiary tint (V2 default purple)
--   surface    the surface slot: backgrounds, cards, popovers, text, muted areas and borders.
--              The player sees it as "Background" (the Appearance page, /vui background); the
--              saved key and the setting's name stay "surface", since saved data and other
--              AddOns use them, and /vui surface stays as an alias
--   mode           "dark" or "light", applied with VCL.SetMode
--   reducedMotion  true, false, or "default", applied with VCL.Animate.SetReducedMotion.
--                  "default" (the saved default) follows the game's Motion Sickness setting
--                  (ADR-0056); true or false is the player's own choice and wins
-- and four font settings (build spec vcl-media.md section 5.1), VaultUI's font tokens:
--   fontSans       the body text: the `sans` and `sansBold` tokens, so one choice sets both weights
--   fontDisplay    headings and the window title: the `display` token. A headings-only family
--                  with its own bold file (Fredoka) gives the token that file's path, so headings
--                  draw its bold weight
--   fontMono       the `mono` token
--   fontCondensed  the `condensed` token
-- Each is a family key of VCL.Fonts ("atkinson-next"), "game" (the game's own font), or
-- "lsm:<name>", a font another AddOn registered with LibSharedMedia (the Font Manager offers those
-- under "Show all"). An unknown or disabled family is kept and drawn with the game font (VCL.Fonts
-- falls back); a missing LibSharedMedia name gives the game font.
-- The four colors are each a V2 family name ("amber") or a hex color ("#ff8800"). A hex color
-- becomes a custom family named vaultuiaccent, vaultuisecondary, vaultuitertiary or
-- vaultuisurface: the hex sets the hue, and the palette sets each shade's lightness. The other
-- slots (destructive, success, warning, info) keep V2's families.
-- The style passes these as `theme` options to VCL.RegisterStyle, so the library rebuilds the
-- colors, contrast rules included, whenever a color family changes. It also overrides one
-- component recipe: headings (VCL.Text's heading variant) are plain $foreground, not gradient
-- text (COMPONENTS).
-- VaultUI's settings window changes all four; the slash commands in Core/Slash.lua change the
-- colors and the mode too: /vui accent, /vui secondary, /vui tertiary, /vui background (alias
-- /vui surface), /vui colors, /vui mode (ADR-0044). Another
-- AddOn that calls VCL.SetMode directly changes the mode for the session only and does not change
-- the saved mode. The module applies mode and reduced
-- motion when it turns on and when the profile changes; turning it off leaves them as they are,
-- since the library has no "unset".
--
-- Reduced motion and the game (ADR-0056): WoW has no UI reduced-motion setting. Blizzard's
-- Options > Accessibility "Motion Sickness" checkbox is a proxy over two camera CVars: it reads on
-- when CameraKeepCharacterCentered is off and CameraReduceUnexpectedMovement is on
-- (Blizzard_SettingsDefinitions_Frame/Accessibility.lua). While the player has not set
-- reducedMotion (the saved value is "default"), the effective value is that reading, taken at
-- enable, again on CVAR_UPDATE for either CVar, and at VARIABLES_LOADED and PLAYER_ENTERING_WORLD
-- (server-stored CVars can load after PLAYER_LOGIN without a CVAR_UPDATE); a CVar the client does
-- not know (GetCVar gives nil) counts as off. CVAR_UPDATE only calls VCL.Animate.SetReducedMotion, never VCL.SetMode.
local _, ns = ...

local VCL = ns.VCL
local L = ns.L
local STYLE = "VaultUI"

-- The font defaults are the owner's answer of 2026-12-18: Atkinson Hyperlegible Next is VaultUI's
-- text font (the library's own default stays the game font). Headings are Fredoka, drawn in its
-- SemiBold file (the owner's request of 2026-12-19, "Use Fredoka for Headings"). Fredoka has
-- Latin letters only: on ruRU, koKR, zhCN and zhTW VCL.Fonts does not register it, so headings
-- there draw the game font while the setting keeps its key.
local DEFAULTS = {
    -- Azure, V2's own primary and the library's default, in both modes (the owner's answer of
    -- 2026-12-19, ADR-0062; ADR-0023 had amber, which reads 2.06:1 on the light background).
    accent = "azure",
    secondary = "strawberry",
    tertiary = "purple",
    surface = "neutral",
    mode = "dark",
    reducedMotion = "default",
    fontSans = "atkinson-next",
    fontDisplay = "fredoka",
    fontMono = "atkinson-mono",
    fontCondensed = "plex-condensed",
}
-- Each font setting and the VCL font tokens it sets.
local FONT_TOKENS = {
    fontSans = { "sans", "sansBold" },
    fontDisplay = { "display" },
    fontMono = { "mono" },
    fontCondensed = { "condensed" },
}
local LSM_PREFIX = "lsm:"
-- The two CVars behind the game's Motion Sickness checkbox.
local GAME_CVARS = { "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement" }
-- The custom family each setting registers when it holds a hex color.
local CUSTOM_FAMILY = {
    accent = "vaultuiaccent",
    secondary = "vaultuisecondary",
    tertiary = "vaultuitertiary",
    surface = "vaultuisurface",
}
-- The theme role each color setting's swatch shows: its main fill.
local SWATCH_ROLE = { accent = "primary", secondary = "secondary", tertiary = "tertiary", surface = "background" }

local Style = {}
Style.DEFAULTS = DEFAULTS
Style.KEYS = {
    "accent",
    "secondary",
    "tertiary",
    "surface",
    "mode",
    "reducedMotion",
    "fontSans",
    "fontDisplay",
    "fontMono",
    "fontCondensed",
}
-- The color settings, in the order the Appearance page shows them.
Style.COLOR_KEYS = { "accent", "secondary", "tertiary", "surface" }
Style.FONT_KEYS = { "fontSans", "fontDisplay", "fontMono", "fontCondensed" }

local vault

local function trim(text)
    return string.match(text, "^%s*(.-)%s*$")
end

-- Font families that left the font sets, each read as the family that replaced it. JetBrains Mono
-- left VaultUI Media on 2026-12-19 for Fira Code (the owner's request), so a player who chose it
-- keeps a mono font with Cyrillic and the command glyph rather than the game font.
local RENAMED_FAMILY = { ["jetbrains-mono"] = "fira-code" }

-- A font setting's saved form: a family key in lower case ("atkinson-next"),
-- "game", or "lsm:<name>" with the LibSharedMedia name as written. nil for anything else.
-- A family key may hold ':' and '.' on purpose, so an old saved key reads as an unknown family.
local function parseFont(key, value)
    if type(value) ~= "string" then
        return nil
    end
    local trimmed = trim(value)
    local lower = string.lower(trimmed)
    if lower == "default" then
        return DEFAULTS[key]
    end
    if string.sub(lower, 1, #LSM_PREFIX) == LSM_PREFIX then
        local name = trim(string.sub(trimmed, #LSM_PREFIX + 1))
        if name == "" then
            return nil
        end
        return LSM_PREFIX .. name
    end
    -- A key saved by the removed font import ("mymedia:<file>", ADR-0052) gives the setting's
    -- default, so the role keeps its own font rather than the game font.
    if string.sub(lower, 1, 8) == "mymedia:" then
        return DEFAULTS[key]
    end
    -- Never a slash: Paint reads a value with a slash as a file path.
    if string.match(lower, "^[%w][%w%-_:%.]*$") then
        return RENAMED_FAMILY[lower] or lower
    end
    return nil
end

--- A setting value in its saved form. accent, secondary, tertiary and surface: a V2 family name in lower case, or
--- "#rrggbb". mode: "dark" or "light". reducedMotion: true, false, or "default" (follow the
--- game's Motion Sickness setting). "default" gives the setting's default. Font settings: a
--- family key, "game" or "lsm:<name>" (see the top of this file). Returns nil for anything else.
function Style.Parse(key, value)
    if FONT_TOKENS[key] then
        return parseFont(key, value)
    end
    if key == "reducedMotion" then
        if type(value) == "boolean" then
            return value
        end
        if type(value) == "string" and string.lower(string.match(value, "^%s*(.-)%s*$")) == "default" then
            return "default"
        end
        return nil
    end
    if type(value) ~= "string" then
        return nil
    end
    value = string.lower(string.match(value, "^%s*(.-)%s*$"))
    if value == "default" then
        return DEFAULTS[key]
    end
    if key == "mode" then
        if value == "dark" or value == "light" then
            return value
        end
        return nil
    end
    local r, g, b = string.match(value, "^#(%x)(%x)(%x)$")
    if r then
        return "#" .. r .. r .. g .. g .. b .. b
    end
    if string.match(value, "^#%x%x%x%x%x%x$") then
        return value
    end
    if VCL.Palette.IsV2(value) then
        return value
    end
    return nil
end

-- A setting's saved value in its saved form, or the default when none is saved or it no longer
-- parses (a family V2 removed, or a hand-edited file).
local function savedValue(key)
    local db = vault and vault.db
    local saved = db and db[key]
    if saved ~= nil then
        local parsed = Style.Parse(key, saved)
        if parsed ~= nil then
            return parsed
        end
    end
    return DEFAULTS[key]
end

-- A CVar as a boolean: nil when the client has no C_CVar, does not know the CVar (GetCVar gives
-- nil), raises an error, or gives a secret; else true or false.
local function cvarBool(name)
    if type(C_CVar) ~= "table" or type(C_CVar.GetCVar) ~= "function" or type(C_CVar.GetCVarBool) ~= "function" then
        return nil
    end
    local okRaw, raw = pcall(C_CVar.GetCVar, name)
    if not okRaw or raw == nil then
        return nil
    end
    local ok, value = pcall(C_CVar.GetCVarBool, name)
    if not ok or (issecretvalue and issecretvalue(value)) then
        return nil
    end
    return value == true
end

--- The game's Motion Sickness setting as Blizzard's Accessibility checkbox reads it: true when
--- CameraKeepCharacterCentered is off and CameraReduceUnexpectedMovement is on. A CVar the client
--- does not know counts as off, so this is false then.
function Style.GameReducedMotion()
    local keepCentered = cvarBool(GAME_CVARS[1])
    local reduceUnexpected = cvarBool(GAME_CVARS[2])
    return keepCentered == false and reduceUnexpected == true
end

--- Where the effective reducedMotion comes from: "player" when the player set it (a saved true
--- or false), "game" while it follows the game's Motion Sickness setting.
function Style.ReducedMotionSource()
    if type(savedValue("reducedMotion")) == "boolean" then
        return "player"
    end
    return "game"
end

--- The current value of a setting (one of Style.KEYS). A saved value that is no longer valid
--- (a family V2 removed, or a hand-edited file) reads as the default. reducedMotion is always a
--- boolean: the player's choice, or the game's Motion Sickness setting while it follows the game.
function Style.Get(key)
    local value = savedValue(key)
    if key == "reducedMotion" and type(value) ~= "boolean" then
        return Style.GameReducedMotion()
    end
    return value
end

--- True while the module is on: its handle has its settings and its state is not "disabled".
--- Set refuses changes when this is false.
function Style.IsOn()
    return vault ~= nil and vault.db ~= nil and vault:GetState() ~= "disabled"
end

-- The reduced-motion value this module last gave the library, so a CVar change that does not
-- change the effective value does nothing.
local appliedMotion

local function applyMotion()
    appliedMotion = Style.Get("reducedMotion")
    VCL.Animate.SetReducedMotion(appliedMotion)
end

-- Applies the saved mode and the effective reduced motion to the library.
local function applyMode()
    VCL.SetMode(Style.Get("mode"))
    applyMotion()
end

--- While the module is on and reducedMotion follows the game, reads the game's Motion Sickness
--- setting again and, if the effective value changed, gives it to the library and refreshes the
--- window (not when `quiet` is true: the Appearance page calls it from its own refresh). Returns true
--- when it changed something.
function Style.SyncGame(quiet)
    if not Style.IsOn() or Style.ReducedMotionSource() ~= "game" then
        return false
    end
    if Style.Get("reducedMotion") == appliedMotion then
        return false
    end
    applyMotion()
    if not quiet and ns.Window and ns.Window.Refresh then
        ns.Window.Refresh()
    end
    return true
end

-- CVAR_UPDATE(name, value): true when `name` is one of the Motion Sickness CVars, in any case.
local function isGameMotionCVar(name)
    if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then
        return false
    end
    local lower = string.lower(name)
    for _, cvar in ipairs(GAME_CVARS) do
        if lower == string.lower(cvar) then
            return true
        end
    end
    return false
end

-- The palette family for a setting's value, registering the custom family for a hex color.
local function familyFor(key, value)
    if string.sub(value, 1, 1) == "#" then
        VCL.RegisterColorFamily(CUSTOM_FAMILY[key], value)
        return CUSTOM_FAMILY[key]
    end
    return value
end

-- The palette family a setting uses now, without registering anything.
local function currentFamily(key)
    local value = Style.Get(key)
    if string.sub(value, 1, 1) == "#" then
        return CUSTOM_FAMILY[key]
    end
    return value
end

--- The VCL.Theme options the settings give: { primary, highlight, secondary, tertiary, surface }.
function Style.Options()
    local accent = currentFamily("accent")
    return {
        primary = accent,
        highlight = accent,
        secondary = currentFamily("secondary"),
        tertiary = currentFamily("tertiary"),
        surface = currentFamily("surface"),
    }
end

--- The theme the VaultUI style shows now: VCL.Theme(Style.Options()), built fresh each call.
function Style.Theme()
    return VCL.Theme(Style.Options())
end

--- The hex color of a color setting's main color in the current mode: the primary fill for the
--- accent, the secondary and tertiary fills, the background for the surface.
function Style.Swatch(key)
    local role = SWATCH_ROLE[key] or "background"
    local mode = VCL.GetMode() == "light" and "light" or "dark"
    return VCL.Color.ToHex(VCL.Palette.Get(Style.Theme()[mode][role]))
end

--- The token value a font setting's value gives: "lsm:<name>" becomes the path LibSharedMedia
--- has for that name, or "game" when it has none; anything else is passed on as it is.
function Style.FontValue(value)
    if type(value) == "string" and string.sub(value, 1, #LSM_PREFIX) == LSM_PREFIX then
        local name = string.sub(value, #LSM_PREFIX + 1)
        -- false as the fallback: Fetch gives it back when no AddOn registered the name.
        local path = VCL.Media.Fetch("font", name, false)
        if type(path) == "string" and string.find(path, "[\\/]") then
            return path
        end
        return "game"
    end
    return value
end

-- The `display` token's value for a family key: a headings-only family whose bold file differs
-- from its regular one gives the bold file's path while that file is usable (Fredoka: SemiBold
-- rather than Medium). Any other value is passed on as it is, so a family that is unknown,
-- turned off or not usable in this game language falls back to the game font in VCL.Fonts as
-- before. A path draws at scale 1, not the family's scale (Fredoka's is 0.992).
local function headingValue(value)
    local fonts = VCL.Fonts
    if type(value) ~= "string" or not fonts or value == "game" or string.find(value, "[\\/]") then
        return value
    end
    local family
    for _, info in ipairs(fonts.Families()) do
        if info.key == value then
            family = info
            break
        end
    end
    if not (family and family.headingsOnly and family.regular and family.bold) then
        return value
    end
    local boldPath, _, ok = fonts.Path(value, true)
    local regularPath = fonts.Path(value, false)
    if not ok or boldPath == regularPath then
        return value
    end
    return boldPath
end

--- VaultUI's font tokens, from the four font settings: { sans, sansBold, display, mono, condensed }.
function Style.FontTokens()
    local out = {}
    for _, key in ipairs(Style.FONT_KEYS) do
        local value = Style.FontValue(Style.Get(key))
        if key == "fontDisplay" then
            value = headingValue(value)
        end
        for _, token in ipairs(FONT_TOKENS[key]) do
            out[token] = value
        end
    end
    return out
end

-- The VaultUI style's component recipes, merged over Base's (VaultComponentsLib's Core/Style.lua).
-- Headings are plain (the owner's request of 2026-12-20: "Remove the gradient from the headings.
-- White/Black should do fine. With the gradient dividers the gradient text is just too much."):
-- the Text heading variant drops Base's stops (`stops = false` removes a field) and draws in
-- $foreground, which meets 4.5:1 on $background and $card by the theme's contrast rules. Size xl,
-- the display font and the divider are Base's and stay. Base itself keeps its gradient heading,
-- the library's default for other styles.
local COMPONENTS = {
    Text = {
        variants = {
            variant = {
                heading = { text = { stops = false, color = "$foreground" } },
            },
        },
    },
}

--- Registers the custom families the settings need and registers the VaultUI style again, with
--- the font tokens and COMPONENTS. Every widget restyles on the next frame; call it again after a
--- font family is turned on or off, since the files a family resolves to change.
function Style.Apply()
    for _, key in ipairs(Style.COLOR_KEYS) do
        familyFor(key, Style.Get(key))
    end
    VCL.RegisterStyle(STYLE, {
        label = "VaultUI",
        inherits = "Base",
        theme = Style.Options(),
        tokens = { font = Style.FontTokens() },
        components = COMPONENTS,
    })
end

--- Changes a setting, saves it and applies it: a color restyles, mode calls VCL.SetMode and
--- reducedMotion calls VCL.Animate.SetReducedMotion with the effective value ("default" follows
--- the game again), a font setting restyles. Returns true and the saved value, or false and
--- "off" (the module is turned off) or "invalid" (a value the setting cannot take).
function Style.Set(key, value)
    if DEFAULTS[key] == nil then
        error('VaultUI Style: unknown setting "' .. tostring(key) .. '"', 2)
    end
    if not Style.IsOn() then
        return false, "off"
    end
    local parsed = Style.Parse(key, value)
    if parsed == nil then
        return false, "invalid"
    end
    vault.db[key] = parsed
    if key == "mode" then
        VCL.SetMode(parsed)
    elseif key == "reducedMotion" then
        applyMotion()
    else
        Style.Apply()
    end
    return true, parsed
end

vault = ns.Kernel.RegisterInternal("Style", {
    defaults = {
        accent = DEFAULTS.accent,
        secondary = DEFAULTS.secondary,
        tertiary = DEFAULTS.tertiary,
        surface = DEFAULTS.surface,
        mode = DEFAULTS.mode,
        reducedMotion = DEFAULTS.reducedMotion,
        fontSans = DEFAULTS.fontSans,
        fontDisplay = DEFAULTS.fontDisplay,
        fontMono = DEFAULTS.fontMono,
        fontCondensed = DEFAULTS.fontCondensed,
    },
    OnInit = function()
        Style.Apply()
    end,
    OnEnable = function()
        VCL.SetGlobalStyle(STYLE)
        applyMode()
        -- Removed by the kernel when the module turns off; registered again when it turns on.
        vault:RegisterEvent("CVAR_UPDATE", function(_, name)
            if isGameMotionCVar(name) then
                Style.SyncGame()
            end
        end)
        -- Account and character CVars can arrive from the server after PLAYER_LOGIN, at
        -- VARIABLES_LOADED, without a CVAR_UPDATE (Blizzard_SettingsRegistrar.lua waits for both
        -- events before it reads a setting). SyncGame does nothing when the value is unchanged.
        vault:RegisterEvent("VARIABLES_LOADED", function()
            Style.SyncGame()
        end)
        vault:RegisterEvent("PLAYER_ENTERING_WORLD", function()
            Style.SyncGame()
        end)
    end,
    OnDisable = function()
        if VCL.GetGlobalStyle() == STYLE then
            VCL.SetGlobalStyle(nil)
        end
    end,
    OnProfileChanged = function()
        Style.Apply()
        if vault:GetState() == "enabled" then
            applyMode()
        end
    end,
})
Style.handle = vault

--- The chat line that explains a color the settings cannot use.
function Style.UnknownColorText(value)
    if value == nil or value == "" then
        return L["No color given. Use a color family from /vui colors, or a hex color such as #ff8800."]
    end
    return string.format(
        L['Unknown color "%s". Use a color family from /vui colors, or a hex color such as #ff8800.'],
        tostring(value)
    )
end

-- Named commands (ADR-0008), so a button or another AddOn can change the colors:
--   { command = "vaultui.setAccent", args = { color = "#ff8800" } }
-- An unknown color prints the same "Unknown color" line as /vui accent <name>, a missing one "No
-- color given"; neither changes anything. It does not raise an error: errors count toward this
-- module's circuit breaker (ADR-0012), so a bad button clicked often would turn VaultUI's look
-- off. While the module is off they do nothing.
local function setCommand(key)
    return function(args)
        local color = args and args.color
        local ok, why = Style.Set(key, color)
        if not ok and why == "invalid" then
            ns.Say(Style.UnknownColorText(color))
        end
        return ok
    end
end

vault:RegisterCommand("setAccent", {
    label = L["Set the accent color"],
    description = L["Sets VaultUI's accent color: a V2 color family name or a hex color."],
    run = setCommand("accent"),
})
-- The id keeps the setting's name (surface); the player reads "background".
vault:RegisterCommand("setSurface", {
    label = L["Set the background color"],
    description = L["Sets VaultUI's background color: a V2 color family name or a hex color."],
    run = setCommand("surface"),
})

-- Since plugin API 0.3 (ADR-0062).
vault:RegisterCommand("setSecondary", {
    label = L["Set the secondary color"],
    description = L["Sets VaultUI's secondary color: a V2 color family name or a hex color."],
    run = setCommand("secondary"),
})
vault:RegisterCommand("setTertiary", {
    label = L["Set the tertiary color"],
    description = L["Sets VaultUI's tertiary color: a V2 color family name or a hex color."],
    run = setCommand("tertiary"),
})
-- The documented name for the background color; vaultui.setSurface stays as its alias.
vault:RegisterCommand("setBackground", {
    label = L["Set the background color"],
    description = L["Sets VaultUI's background color: a V2 color family name or a hex color."],
    run = setCommand("surface"),
})

-- The style exists from load, with the default colors, until the saved settings are read.
Style.Apply()

ns.Modules = ns.Modules or {}
ns.Modules.Style = Style
