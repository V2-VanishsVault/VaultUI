---@meta
-- The VaultUI plugin API, contract 0.3 (ADR-0012), for editors and plugin authors. Annotations
-- only: never loaded by the game, never packaged. Core/Kernel.lua and Core/Public.lua are the
-- implementation; when they and this file disagree, fix this file. Core/Version.lua holds the
-- number (ns.API_MAJOR, ns.API_MINOR).
--   0.2 adds the named command vaultui.openWindow and the page ids.
--   0.3 adds the Style module's secondary and tertiary color settings, and the slash commands
--       /vui secondary, /vui tertiary and /vui background (/vui surface kept as an alias); and,
--       before release (so no new number), the window's section ids and vaultui.openWindow's
--       "<page>#<section>" and args.section.
--   Also before release (still 0.3, ADR-0088): the Motion page's setting moved to Appearance and
--       its examples to the new developer page animation; old ids keep working through aliases.
-- Deprecation (ADR-0034): an old id keeps working until a dated end of support. Each deprecated
-- id is listed in contracts/Deprecations.lua (the ledger) with its replacement, `since`,
-- `removableAfter` and `removableFromMinor`; the section "Old ids" below summarises them.

---@class VaultUI.PluginSpec
---@field needs? { [1]: integer, [2]: integer }  Plugin API { major, minor } the plugin needs
---@field defaults? table  Settings defaults; handle.db is filled from them
---@field OnInit? fun(handle: VaultUI.Handle)  After SavedVariables load; handle.db is ready
---@field OnEnable? fun(handle: VaultUI.Handle)  At PLAYER_LOGIN, or at once when loaded later
---@field OnDisable? fun(handle: VaultUI.Handle, reason: string)  After its registrations are removed
---@field OnProfileChanged? fun(handle: VaultUI.Handle)  After handle.db points at the new profile

---@alias VaultUI.HookKind "event"|"filter"|"slot"
---@alias VaultUI.State "registered"|"initialized"|"enabled"|"disabled"

---@class VaultUI.PluginInfo
---@field name string
---@field state VaultUI.State
---@field internal boolean  True for VaultUI's own modules
---@field reason? string  Why it is disabled

---@class VaultUI.CommandDef
---@field run fun(...): ...
---@field label? string
---@field description? string

--- What VaultUI.Register returns: the plugin's whole capability surface. Call methods with a
--- colon (handle:RegisterEvent(...)).
---@class VaultUI.Handle
---@field name string  The plugin's AddOn folder name
---@field id string  Its hook point and command prefix: the name lower-cased, punctuation removed
---@field db table  Its settings in the active profile; re-pointed on profile change, never cache it
local Handle = {}

--- Calls fn(event, ...) for a game event. opts.coalesce = true: at most once per frame, as fn(event).
---@param event string
---@param fn fun(event: string, ...)
---@param opts? { coalesce?: boolean }
function Handle:RegisterEvent(event, fn, opts) end

---@param event string
function Handle:UnregisterEvent(event) end

--- Declares a hook point this plugin owns. The name must start with "<id>.".
---@param name string
---@param kind VaultUI.HookKind
function Handle:DefineHook(name, kind) end

--- Listens to an event hook point. It may be declared later.
---@param name string
---@param fn fun(...)
function Handle:Listen(name, fn) end

--- Adds a filter: fn(value, ...) returns the new value; nil or an error keeps the old one.
--- Lower priority runs first (default 10); ties run in registration order.
---@param name string
---@param fn fun(value: any, ...): any
---@param priority? number
function Handle:Filter(name, fn, priority) end

--- Adds a builder to a slot: fn(container, ...) adds UI to the owner's container.
---@param name string
---@param fn fun(container: any, ...)
---@param priority? number
function Handle:AddToSlot(name, fn, priority) end

--- Owner only: tells every listener of an event hook point.
---@param name string
function Handle:Fire(name, ...) end

--- Owner only: passes a value through every filter of a filter hook point.
---@param name string
---@param value any
---@return any
function Handle:ApplyFilters(name, value, ...) end

--- Owner only: calls every builder of a slot with (container, ...).
---@param name string
---@param container any
function Handle:BuildSlot(name, container, ...) end

--- Runs fn(...) after a Blizzard global function runs, with that call's arguments. VaultUI hooks
--- each function once (hooksecurefunc). Returns false when the function does not exist.
---@param functionName string
---@param fn fun(...)
---@return boolean
function Handle:ListenBlizzard(functionName, fn) end

--- Registers the named command "<id>.<name>" (ADR-0008). It does nothing while the plugin is off.
---@param name string
---@param def VaultUI.CommandDef
function Handle:RegisterCommand(name, def) end

--- Runs fn now out of combat, otherwise when combat ends. Calls with the same key replace each other.
---@param fn fun()
---@param key? string
function Handle:AfterCombat(fn, key) end

---@return VaultUI.State
function Handle:GetState() end

--- Turns this plugin off until reload.
---@param reason? string
function Handle:Disable(reason) end

--- The one global VaultUI creates. Sealed: no AddOn can add, replace or remove members.
---@class VaultUI
VaultUI = {}

--- Registers a plugin. Call it once, from your own AddOn's files while they load, with your
--- folder name (the first value of `...`). Your .toc must declare `## X-VaultUI-Plugin: 1`.
---@param addonName string
---@param spec? VaultUI.PluginSpec
---@return VaultUI.Handle
function VaultUI.Register(addonName, spec) end

--- The release version, and the plugin API major and minor.
---@return string version, integer apiMajor, integer apiMinor
function VaultUI.Version() end

--- True when this VaultUI has a feature: "hooks.event", "hooks.filter", "hooks.slot",
--- "hooks.blizzard", "commands", "settings.db", "events.coalesce".
---@param feature string
---@return boolean
function VaultUI.Has(feature) end

--- Every plugin and module, in registration order: name, info (copies, never handles).
---@return fun(): string?, VaultUI.PluginInfo?
function VaultUI.Each() end

-- Named commands VaultUI registers (ADR-0008). Run them with VCL.RunCommand(id, args) or use them
-- as a behaviour prop: { command = "vaultui.setAccent", args = { color = "#ff8800" } }.
-- Until the named commands get a version number of their own (ADR-0034 lists them as their own
-- surface), the plugin API number covers them: an addition is a minor version, a change that
-- breaks them a major one.
--   vaultui.setAccent    args.color: a V2 color family name, a hex color or "default" (ADR-0023)
--   vaultui.setSurface   args.color: the same, for the background color. The id keeps the
--                        setting's saved name, "surface"; players see it as "Background".
--                        An alias of vaultui.setBackground since plugin API 0.3
--   vaultui.setSecondary  args.color: the same, for the secondary color (since plugin API 0.3)
--   vaultui.setTertiary   args.color: the same, for the tertiary color (since plugin API 0.3)
--   vaultui.setBackground args.color: the same, for the background color (since plugin API 0.3)
--   vaultui.openWindow   args.page: a page id (optional); opens the window and never closes it (since plugin API 0.2)
--                        args.page may also be "<pageId>#<sectionId>", or args.section a section
--                        id: the page then scrolls so that section's heading is at the top
--                        (plugin API 0.3)
-- Check for it with VCL.HasCommand("vaultui.openWindow"). It returns nothing: VCL.RunCommand only
-- reports whether a command ran without an error. args.page that is not a string, or names no
-- page, opens the window at the player's last page. A section the page does not have (or a
-- section of a page that does not show, such as a developer page while developer mode is off)
-- only opens the window as args.page alone would.
--
-- Page ids (since plugin API 0.2), part of the same surface: never renamed or removed without
-- ADR-0034's deprecation steps.
--   appearance, fonts, about                         pages for every player (fonts is titled
--                                                    "Font Manager" since ADR-0088)
--   palette, textures, gradients, classcolors,       developer pages (animation since ADR-0088, icons
--   media, components, animation, icons, testing     since ADR-0090)
--
-- Section ids (plugin API 0.3), part of the same surface. A page with two or more sections lists
-- them in the window's navigation under its own item, one level in, while it is the current page;
-- a click scrolls the page to the section. Each id is lower-case letters, digits and hyphens.
--   appearance    colors, motion (since ADR-0088; buttons, sizes, text and surfaces before)
--   fonts         use, fonts
--   animation     effects, bars, presets, bar-textures, glows (since ADR-0088)
--   about         versions, modules, launchers, developer, window
--   palette       families, theme-roles, adjustments
--   textures      library-textures, mask-textures, texture-packs, blend-modes, lighting, masks,
--                 shadows
--   gradients     in-this-group, checks, theme-gradients
--   classcolors   your-class, every-class
--   components    button, icon-button, switch, slider, input, tabs, select,
--                 surface-and-separator, text, scroll-area
--   icons         icons, sets (since ADR-0090)
--   testing       errors, broker-launcher, libsharedmedia, probes, web-look-probes
-- A page declares its sections up front in its page spec, so the navigation knows them before the
-- page is built: sections = { { id = "colors", title = L["Colors"] }, ... }, in the order they
-- show. Its build binds each one to the frame whose top is the section's top (usually its
-- heading). Pages are added through the window's internal page registry today (ns.Window.AddPage,
-- with Kit.Section(stack, title, caption, sectionId) or Kit.BindSection); when plugins can add
-- pages, their page specs take `sections` the same way, and their section ids join this surface.
-- Old ids (ADR-0088; contracts/Deprecations.lua, since 0.3, removable after 2027-06-30 and from
-- plugin API 0.5): they open where they lead now, through vaultui.openWindow and the saved page
-- alike. No new page may take an old page id.
--   motion                                        opens appearance#motion (Reduce motion)
--   motion#bars, motion#presets,                  open animation#<the same section> (a developer
--   motion#bar-textures, motion#glows             page: About while developer mode is off)
--   appearance#buttons, #sizes, #text, #surfaces  removed, no alias: as any unknown section, they
--                                                 open the Appearance page alone (the examples
--                                                 are on the components page)
-- Developer mode: developer pages show only while the account-wide "Show developer pages" switch
-- on the About page is on (off by default). While it is off, a developer page id opens About,
-- which says which page was asked for.
-- An unknown color prints the same "Unknown color" line in chat as /vui accent <name>; a missing
-- color prints "No color given". Neither changes anything, and neither is raised as an error,
-- because errors count toward the Style module's circuit breaker (ADR-0012). Both do nothing while
-- the Style module is off.
--
-- The Style module's color settings (saved per profile in VaultUIDB, slice "Style"). Each is a V2
-- color family name in lower case or "#rrggbb"; a hex color becomes a custom palette family of
-- VaultUI's own. These saved keys are part of the same surface: never renamed. The accent and
-- surface settings, and /vui accent and /vui surface, are older than plugin API 0.3.
--   key         theme slots           default      custom family      slash command
--   accent      primary, highlight    azure        vaultuiaccent      /vui accent      (default amber before 0.3)
--   secondary   secondary             strawberry   vaultuisecondary   /vui secondary   (since plugin API 0.3)
--   tertiary    tertiary              purple       vaultuitertiary    /vui tertiary    (since plugin API 0.3)
--   surface     surface               neutral      vaultuisurface     /vui background  (the command since 0.3)
-- "surface" is shown to players as "Background". /vui background is the documented command
-- (since plugin API 0.3); /vui surface is an alias of it, kept for saved macros and older docs,
-- and /vui help does not list it. Each command takes a color, "default", or nothing (shows the
-- value and the usage). After a hex color each prints the shade the player will really see:
-- "Primary buttons use", "Secondary buttons use", "Tertiary buttons use", "Backgrounds use".
