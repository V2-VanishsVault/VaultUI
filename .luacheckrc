-- luacheck configuration for the AddOns and their tests.
-- The game runs Lua 5.1. luacheck accepts some newer syntax, so `bun run lint:parse` checks that too.

std = "lua51"
max_line_length = 120
codes = true

exclude_files = {
    "addons/*/Libs/**",
    ".cache/**",
    "node_modules/**",
    "dist/**",
    "reference/**",
    -- tools/ is Bun tooling and its fixtures, except tools/VaultLab, the dev-only lab AddOn, which
    -- is checked like the AddOns.
    "tools/forever-api/**",
    "tools/fonts/**",
    "tools/v2-palette/**",
    "tools/v2-gradients/**",
    -- LuaLS annotation stubs (`---@meta`): never loaded by the game or the tests, and they declare
    -- the game's own read-only globals on purpose.
    "types/**",
}

-- The only globals our AddOns may create (forever-lua.md, ADR-0012, ADR-0003). Anything else needs
-- an ADR and an entry here.
globals = {
    "VaultUI",
    "VaultUIDB",
    "LightningBugDB",
    "SLASH_VAULTUI1",
    "SLASH_VAULTUI2",
    "SLASH_LIGHTNINGBUG1",
    "SLASH_LIGHTNINGBUG2",
    SlashCmdList = { other_fields = true },
}

-- WoW globals we read. Check each with `bun run api <name>` before adding it.
read_globals = {
    -- Lua extensions the client adds
    "strsplit",
    "strjoin",
    "strtrim",
    "strmatch",
    "tinsert",
    "tremove",
    "wipe",
    "date",
    "time",
    "debugstack",
    "debuglocals",
    "debugprofilestop",
    "newproxy",
    "issecretvalue",
    "canaccessvalue",
    "canaccesstable",
    "geterrorhandler",
    "seterrorhandler",
    "CallErrorHandler",
    "GetCallstackHeight",
    "GetErrorCallstackHeight",
    "hooksecurefunc",
    "CopyTable",

    -- Client, units, time
    "GetBuildInfo",
    "IsMacClient",
    "WOW_PROJECT_ID",
    "WOW_PROJECT_CAMELOT",
    "GetTime",
    "UnitName",
    "GetRealmName",
    "GetNormalizedRealmName",
    "InCombatLockdown",
    -- True once PLAYER_LOGIN has fired: VaultComponentsLib's font warm-up runs at once when it is
    "IsLoggedIn",
    "Enum",
    "C_AddOns",
    "C_CVar",
    "C_RestrictedActions",
    "C_StringUtil",
    "C_Timer",
    "C_Secrets",
    "C_UI",

    -- UI
    "CreateFrame",
    "UIParent",
    "GameTooltip",
    -- Blizzard_Minimap's AddOns button: VaultUI's launcher calls its RegisterAddon (ADR-0028)
    "AddonCompartmentFrame",
    -- VaultUI's own minimap button (ADR-0089) is parented to Minimap; GetMinimapShape is the
    -- community global a minimap-reshaping AddOn may define, only read (type-checked, in pcall)
    "Minimap",
    "GetMinimapShape",
    "DEFAULT_CHAT_FRAME",
    "STANDARD_TEXT_FONT",
    "PixelUtil",
    -- Blizzard_SharedXMLBase/Color.lua: ColorMixin objects for Texture:SetGradient and color animations
    "CreateColor",
    -- Class info and colors (Core/ClassColor.lua). GetNumClasses and GetClassInfo are undocumented
    -- but used by Blizzard's own Classic UI; C_CreatureInfo, C_ClassColor and UnitClass are in the
    -- API docs. RAID_CLASS_COLORS is Blizzard_SharedXML's table; CUSTOM_CLASS_COLORS is the
    -- community convention, read only.
    "GetNumClasses",
    "GetClassInfo",
    "C_CreatureInfo",
    "C_ClassColor",
    "UnitClass",
    "RAID_CLASS_COLORS",
    "CUSTOM_CLASS_COLORS",
    -- No EventRegistry: no AddOn reads it, and Lightning Bug must never listen to BugGrabber's
    -- events (ADR-0022). Add it back, for the AddOn that needs it, with a reason.
    -- The VaultUI window's Escape checks (Core/WindowKeys.lua): the player's cast and channel
    -- (documented), and two undocumented FrameXML functions, always type-checked and pcall'd:
    -- SpellIsTargeting (a spell waiting for a target) and StaticPopup_ForEachShownDialog (popups).
    -- Menu is Blizzard_Menu's table: only Menu.GetManager():IsAnyMenuOpen() is called. The frames in
    -- Keys.FRAMES and GENERAL_CHAT_DOCK are read through _G, so they need no entry.
    "UnitCastingInfo",
    "UnitChannelInfo",
    "SpellIsTargeting",
    "Menu",
    "StaticPopup_ForEachShownDialog",
    -- The window's Palette page: the cursor position for a click on its grid
    "GetCursorPosition",
    -- The window's Class colors page: localized class names, read only (through VCL.ClassFiles)
    "LOCALIZED_CLASS_NAMES_MALE",
    "PlaySound",
    "PlaySoundFile",
    "SOUNDKIT",
    -- Blizzard's error frame and its queue, read once by Lightning Bug's back-fill (ADR-0022)
    "ScriptErrorsFrame",
    "ScriptErrors",

    -- Libraries and other AddOns we only read
    "LibStub",
    "BugGrabber", -- detection only (ADR-0022): Lightning Bug checks that it exists, never reads it
}

-- Generated gradient data: one string per gradient, so lines are as long as the gradient.
files["addons/VaultComponentsLib/Palettes/V2/Gradients/**"] = { max_line_length = false }

-- Contracts are documentation (---@meta): their stubs have unused arguments by design.
files["addons/*/contracts/**"] = {
    unused_args = false,
    unused = false,
    max_line_length = false, -- ---@alias lines cannot wrap
    globals = { "VaultUI", "VCL" },
}

-- VaultLab (tools/VaultLab): the dev-only probe lab, never released (ADR-0011, ADR-0017). Its own
-- globals are its SavedVariables and its slash command; it reads the unit checks its probes' needs
-- use, and C_UIFileAsset to tell whether a probe's file is known.
files["tools/VaultLab/**"] = {
    globals = { "VaultLabDB", "SLASH_VAULTLAB1", SlashCmdList = { other_fields = true } },
    read_globals = { "UnitExists", "UnitCanAttack", "C_UIFileAsset" },
}

-- Tests run in plain LuaJIT and drive the stubs, so they may use the debug and file libraries and
-- define the spec helpers.
files["tests/**"] = {
    std = "luajit",
    globals = { "describe", "it", "pending", "before_each", "after_each", "assert", "Harness", "setfenv" },
    allow_defined_top = true,
    self = false,
    max_line_length = 140,
}
