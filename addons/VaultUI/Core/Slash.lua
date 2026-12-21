-- /vui. Loads last.
--
--   /vui                          open or close the VaultUI window (Core/Window.lua)
--   /vui help                     version, plugin API version and the list of commands
--   /vui version                  version and plugin API version, then VaultComponentsLib's
--                                 version, active style and mode
--   /vui plugins                  modules and plugins with their state
--   /vui profile [name]           show or switch the profile
--   /vui accent [color]           show or set the accent color (a V2 family, a hex color or "default")
--   /vui secondary [color]        show or set the secondary color
--   /vui tertiary [color]         show or set the tertiary color
--   /vui background [color]       show or set the background color (the Style module's surface
--                                 setting)
--   /vui surface [color]          an alias of /vui background, kept for saved macros and older
--                                 docs; not listed in /vui help
--   /vui colors                   list the V2 color families
--   /vui mode [dark|light|default] show or set the color mode, saved in the profile
--   /vui gallery                  open the window at the Components page (a developer page)
--   /vui minimap                  the minimap button's state and the usage line
--   /vui minimap show|hide        show or hide the minimap button (Core/MinimapButton.lua)
--   /vui minimap lock|unlock      lock or unlock its position
--   /vui minimap reset            put it back at 150 degrees (top left)
--
-- VaultComponentsLib has no slash command of its own (ADR-0044): /vui is the one command.
-- An unknown word prints what /vui help prints. After a successful color, mode or profile change,
-- the window (when it exists) reads its values again.
local _, ns = ...
local L = ns.L
local say = ns.Say

local handlers = {}

-- The window and its current page read their values again.
local function refreshWindow()
    if ns.Window then
        ns.Window.Refresh()
    end
end

function handlers.version()
    say(string.format(L["version %s, plugin API %d.%d"], ns.VERSION, ns.API_MAJOR, ns.API_MINOR))
    local VCL = ns.VCL
    say(
        string.format(
            L["VaultComponentsLib %s, style: %s, mode: %s"],
            tostring(VCL.VERSION),
            VCL.GetGlobalStyle() or "Base",
            tostring(VCL.GetMode())
        )
    )
end

function handlers.plugins()
    for _, info in ipairs(ns.Kernel.List()) do
        local kind = info.internal and L["module"] or L["plugin"]
        local line = string.format("%s (%s): %s", info.name, kind, info.state)
        if info.reason then
            line = line .. " - " .. info.reason
        end
        say(line)
    end
end

function handlers.profile(arg)
    if arg == "" then
        say(string.format(L["profile: %s (all: %s)"], ns.DB.current, table.concat(ns.DB.Profiles(), ", ")))
        return
    end
    local ok, err = pcall(ns.Kernel.SetProfile, arg)
    if not ok then
        say(tostring(err))
    else
        say(string.format(L["profile: %s"], arg))
        refreshWindow()
    end
end

-- The line that shows a color setting's value. The surface setting is "background" to the player.
local SHOW = {
    accent = function(value)
        return string.format(L["accent: %s"], value)
    end,
    secondary = function(value)
        return string.format(L["secondary: %s"], value)
    end,
    tertiary = function(value)
        return string.format(L["tertiary: %s"], value)
    end,
    surface = function(value)
        return string.format(L["background: %s"], value)
    end,
}

-- The command the usage line names for each setting.
local COMMAND = { accent = "accent", secondary = "secondary", tertiary = "tertiary", surface = "background" }

-- Locale keys too long for one line.
local HUE_NOTE = " in this mode. A hex color sets the hue; the palette sets each shade's lightness."
local PRIMARY_SWATCH = "Primary buttons use %s" .. HUE_NOTE
local SECONDARY_SWATCH = "Secondary buttons use %s" .. HUE_NOTE
local TERTIARY_SWATCH = "Tertiary buttons use %s" .. HUE_NOTE

-- After a hex color: the color the player will really see. The hex sets the hue only, so a
-- very light or dark hex looks different on buttons.
local SWATCH = {
    accent = function(hex)
        return string.format(L[PRIMARY_SWATCH], hex)
    end,
    secondary = function(hex)
        return string.format(L[SECONDARY_SWATCH], hex)
    end,
    tertiary = function(hex)
        return string.format(L[TERTIARY_SWATCH], hex)
    end,
    surface = function(hex)
        return string.format(
            L["Backgrounds use %s in this mode. A hex color sets the hue; the palette sets each shade's lightness."],
            hex
        )
    end,
}

local function colorSetting(key, arg)
    local Style = ns.Modules and ns.Modules.Style
    if not Style then
        say(L["The Style module is not loaded."])
        return
    end
    if arg == "" then
        say(SHOW[key](Style.Get(key)))
        say(
            string.format(
                L["usage: /vui %s <color family, #hex or default>; /vui colors lists the families"],
                COMMAND[key]
            )
        )
        return
    end
    local ok, result = Style.Set(key, arg)
    if ok then
        say(SHOW[key](result))
        if string.sub(result, 1, 1) == "#" then
            say(SWATCH[key](Style.Swatch(key)))
        end
        refreshWindow()
    elseif result == "off" then
        say(L["The Style module is turned off, so its colors cannot change."])
    else
        say(Style.UnknownColorText(arg))
    end
end

function handlers.accent(arg)
    colorSetting("accent", arg)
end

function handlers.secondary(arg)
    colorSetting("secondary", arg)
end

function handlers.tertiary(arg)
    colorSetting("tertiary", arg)
end

function handlers.background(arg)
    colorSetting("surface", arg)
end

-- The old name of /vui background, kept as an alias.
handlers.surface = handlers.background

function handlers.colors()
    local names = {}
    for i, family in ipairs(ns.VCL.Palette.Families()) do
        names[i] = family.name
    end
    say(string.format(L["color families: %s"], table.concat(names, ", ")))
    say(L["Or use any hex color, such as #ff8800."])
end

-- The color mode, saved in the active profile through the Style module (unlike the old,
-- session-only /vcl mode).
function handlers.mode(arg)
    local Style = ns.Modules and ns.Modules.Style
    if not Style then
        say(L["The Style module is not loaded."])
        return
    end
    if arg == "" then
        say(string.format(L["mode: %s"], Style.Get("mode")))
        say(L["usage: /vui mode dark, light or default"])
        return
    end
    local ok, result = Style.Set("mode", arg)
    if ok then
        say(string.format(L["mode: %s"], result))
        refreshWindow()
    elseif result == "off" then
        say(L["The Style module is turned off, so the mode cannot change."])
    else
        say(string.format(L['Unknown mode "%s". Use dark, light or default.'], arg))
    end
end

-- The gallery is the window's Components page. While developer pages are off, Window.Open shows
-- About instead, which says how to turn them on (section 3.6 of the window spec).
function handlers.gallery()
    local Window = ns.Window
    if Window then
        Window.Open("components")
    end
    if not (Window ~= nil and Window.IsShown()) and not ns.VCL_TOO_OLD then
        say(L["The VaultUI window could not open. /vui help lists the commands."])
    end
end

-- The minimap button (Core/MinimapButton.lua, ADR-0089). The settings are saved even when the
-- client has no Minimap and the button was never made.
local MINIMAP_ACTIONS = {
    show = function(button)
        button.SetShown(true)
    end,
    hide = function(button)
        button.SetShown(false)
    end,
    lock = function(button)
        button.SetLocked(true)
    end,
    unlock = function(button)
        button.SetLocked(false)
    end,
    reset = function(button)
        button.Reset()
    end,
}

function handlers.minimap(arg)
    local button = ns.MinimapButton
    if not button then
        say(L["Minimap button: not available"])
        return
    end
    local action = MINIMAP_ACTIONS[string.lower(arg)]
    if action then
        action(button)
        refreshWindow()
    end
    say(button.Describe())
    if not action then
        say(L["usage: /vui minimap show, hide, lock, unlock or reset"])
    end
end

-- The help line's locale key, split only to fit the line length.
local HELP = "/vui opens the window. Commands: /vui help, /vui version, /vui plugins, /vui profile [name], "
    .. "/vui accent [color], /vui secondary [color], /vui tertiary [color], /vui background [color], "
    .. "/vui colors, /vui mode [dark|light|default], /vui gallery, "
    .. "/vui minimap [show|hide|lock|unlock|reset]"

function handlers.help()
    handlers.version()
    say(L[HELP])
end

--- Runs a /vui command line ("", "plugins", "accent azure"). The launcher (Core/Launcher.lua) uses
--- it too, so the minimap and broker entries do exactly what the slash command does: "" opens or
--- closes the window.
function ns.RunSlash(input)
    local command, arg = string.match(input or "", "^%s*(%S*)%s*(.-)%s*$")
    command = string.lower(command or "")
    if command == "" then
        local Window = ns.Window
        local wasShown = Window ~= nil and Window.IsShown()
        if Window then
            Window.Toggle()
        end
        if not wasShown and not (Window ~= nil and Window.IsShown()) and not ns.VCL_TOO_OLD then
            say(L["The VaultUI window could not open. /vui help lists the commands."])
        end
        return
    end
    local handler = handlers[command] or handlers.help
    handler(arg or "")
end

SLASH_VAULTUI1 = "/vui"
SlashCmdList.VAULTUI = ns.RunSlash
