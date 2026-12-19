# EllesmereUI and other UI suites

Research for VaultUI. Status: complete for this pass (2026-12-17). Topic: EllesmereUI, ElvUI, BetterBlizzFrames and Blizzard's Edit Mode, studied for architecture lessons.

## Summary

- **EllesmereUI does not support "all versions of WoW".** It supports Midnight retail (12.x) and WoW: Forever (`16001`), the two clients on Midnight's 12.x engine and API (Classic clients also run a modern engine, but with older API branches; corrected in verification). Its "classic" is an art style, not a client. It is all rights reserved: read it to learn, never copy it.
- **Its two documented public APIs are the best model for VaultUI's plugin goals:** a versioned plugin API that only grows (plugins get their own settings section, run protected, cannot replace internals) and a skinning API that paints other AddOns' frames in the user's theme and keeps them in sync.
- **The three full suites (DaylightUI, EllesmereUI, ElvUI) move frames with an overlay "mover" system**; EllesmereUI adds anchoring between elements, size matching and per-spec layouts. BetterBlizzFrames instead leaves placement to Blizzard. Blizzard's own Edit Mode (present on Forever, extendable with LibEditMode) already owns many frames' positions, so VaultUI must decide, frame by frame, who owns the position.
- **Midnight's rules cut features that read combat data, not features that style or move frames.** ElvUI removed Style Filters and Cutaway bars and lost most aura filtering; layout and skinning survived in every suite.
- **ElvUI now runs on Forever** (initial support in 16.00, 2026-10-13), contrary to an October news article. Its repository forbids AI use of its content, so VaultUI's agents should not use it as a reference.
- **Verdicts:** "move any and all windows", "style everything" and "private APIs closed to plugins" are only partly doable; raw-Lua actions in shareable profiles are risky. Details in [Feasibility verdicts](#feasibility-verdicts).

## Scope and method

- Topic: EllesmereUI (features, flavours, architecture, look, license), then ElvUI and one or two Midnight-era suites for architecture lessons.
- EllesmereUI is not installed locally; public sources only.
- No third-party code is copied here. Paths and URLs are cited; any wording quoted is a short phrase.
- Related research files written in the same pass: [03-daylightui-study.md](03-daylightui-study.md) (DaylightUI in depth), [09-blizzard-frame-customization.md](09-blizzard-frame-customization.md) (moving and skinning Blizzard frames), [12-plugin-architecture-lua.md](12-plugin-architecture-lua.md) (plugin system design in Lua). Where they go deeper on a point, they win.
- Lint: `rumdl check` reports only MD013 (line length over 80) with rumdl's defaults; the repository has no rumdl configuration yet.

## EllesmereUI

All facts in this section come from the public repository [EllesmereGaming/EllesmereUI](https://github.com/EllesmereGaming/EllesmereUI) (default branch `main`, last push 2026-12-17, TOC version 10.1.8) unless another source is named. Files were read on 2026-12-17 to learn the design; none of their code is reproduced here.

### Identity, licence and distribution

| Item | Finding | How I know |
|---|---|---|
| Author | "Ellesmere" (GitHub user `EllesmereGaming`), with a team of support leads, developers and art contributors | CurseForge project page; TOC `## Author` |
| Created | GitHub repo created 2026-03-06; CurseForge project about nine months old | GitHub API; CurseForge page |
| Popularity | About 17.5 million downloads on CurseForge; 304 stars and 425 forks on GitHub | CurseForge page and GitHub API, 2026-12-17 |
| Award | First place (USD 2,500) in CurseForge's "Addon Trials" contest for Midnight | Icy Veins and CurseForge blog, found by web search; Wowhead article dated 2026-07-16 announces the winners but its body did not load, so the placement itself is from search snippets |
| Licence | **Custom, all rights reserved.** `license.txt` is three sentences: contents copyrighted to their authors, all rights reserved, anything not granted is reserved. GitHub reports it as "Other / NOASSERTION". | Read `license.txt` directly |
| Distribution | CurseForge (project 1477613) and Wago (ID in TOC `X-Wago-ID`); source on GitHub; bug tracker and feature voting moved from GitHub Issues to ellesmereui.com | TOC, README |
| Contributions | Accepted by pull request, with a Python "guardrails" checker run in CI and an `AGENTS.md` for AI agents | `AGENTS.md`, `.tools/` |

Takeaway for VaultUI: EllesmereUI is **source-visible, not open source**. Reading it to learn is fine; copying any code, art, texture or text is not. The BRIEF already says this; the licence file confirms it.

### Which WoW versions it supports

The BRIEF says EllesmereUI "supports all versions of WoW". **That is not accurate.**

- The parent TOC's `## Interface:` line lists only Midnight retail builds (`120000` through `120200`) and WoW: Forever (`16001`). There is no Classic Era (`115xx`), Anniversary, or Mists Classic (`505xx`) number. (Read `EllesmereUI.toc`.)
- CurseForge lists the flavours as "Retail" and "Forever". (CurseForge page.)
- `EllesmereUI_ClientGate.lua` states in its comments that the build targets Midnight 12.1 and later only; on an older client it sets a global `EUI_CLIENT_BLOCKED` flag, and line 1 of every other file returns early when that flag is set. The point is to stop the suite from migrating saved settings into a shape an older build cannot read.
- The "classic" EllesmereUI offers is an **art style** (a look), not support for the Classic game client. Four looks exist: modern, retail, forever and classic (CurseForge page; `EllesmereUI_ClassicArt.lua`).

So EllesmereUI supports exactly the two clients on Midnight's 12.x engine and API: Midnight retail and Forever (its client gate describes Forever as the 12.1 engine with vanilla content). (Corrected in verification: an earlier draft said "the two clients that run the modern engine", but Classic clients also run a modern engine; what they lack is the 12.x API.) That is the same pair VaultUI cares about, which makes its approach directly relevant.

### How it handles two clients in one codebase

Verified by reading the TOC files and `AGENTS.md`; the TOC directives were cross-checked on [warcraft.wiki.gg/wiki/TOC_format](https://warcraft.wiki.gg/wiki/TOC_format).

1. **One TOC per AddOn, many interface numbers.** Nearly every module's TOC carries the same comma-separated `## Interface:` list; the Forever-only `EllesmereUIForeverEssentials_Camelot.toc` lists only `16001` (corrected in verification). The wiki confirms comma-separated values have worked since patch 10.2.7.
2. **Load conditions instead of separate builds.**
   - Whole AddOns: `## AllowLoadGameType: standard` (Midnight only, e.g. Friends, Mythic+ Tools) or `camelot` (Forever only).
   - Single files: a trailing `[AllowLoadGameType camelot]` or `[AllowLoadGameType standard]` on a file line, e.g. the Blizzard Skins module loads a different profession-tabs data file per client.
   - Locale files: `[AllowLoadTextLocale deDE]` and similar.
   - The wiki confirms "camelot" is the game type value for Forever, with "forever" as an alias, and that a flavour TOC suffix `_Camelot.toc` or `_Forever.toc` is picked before the plain `.toc`. Blizzard's own API docs in this environment use the same codename (`LootConsts_Camelot`, `PetConsts_Camelot`, `TraitConfigType.CamelotCombat` in `DaylightUI/tests/blizzard/api/`), and Blizzard's Forever UI source keeps its Forever-specific files in `Camelot/` folders (for example `Interface/AddOns/Blizzard_UIPanels_Game/Camelot/CharacterFrame.lua` in Gethe/wow-ui-source, branch `forever`), which supports the claim. **Caution from the wiki:** if none of the listed game types is known to the client, the condition is treated as satisfied, so pair it with `ExcludeLoadGameType`.
   - Two modules use a suffixed TOC (corrected in verification; the first draft said one): `EllesmereUIForeverEssentials/EllesmereUIForeverEssentials_Camelot.toc`, which exists only for Forever, and `EllesmereUISimpleLootCouncil`, which ships both a plain `.toc` and a `_Camelot.toc` whose only difference is `## DefaultState: disabled` on Forever.
3. **A runtime flag.** `EllesmereUI.IS_FOREVER` is set from a flag the client gate stamps after reading the interface number, the fourth value `GetBuildInfo()` returns (Forever reports `16001`, retail `12xxxx`, Classic Era `115xx`). The comments say they deliberately gate on the TOC number, not on `WOW_PROJECT_ID`.
4. **A lint rule for missing globals.** `AGENTS.md` lists old global functions that Forever lacks (for example the global `GetSpecialization`, `GetItemInfo`) and requires the `C_` namespaced form (`C_SpecializationInfo.GetSpecialization`, `C_Item.*`) or an explicit guard. `luajit tools/api.lua GetSpecialization` in the DaylightUI checkout finds only the `C_SpecializationInfo` form, which agrees.
5. **Feature gates for upcoming patches.** `EllesmereUI_Lite.lua` defines an `IS_122` flag for the 12.2 PTR so live 12.1 and Forever keep running old code; each gate carries a tag naming why it exists, so it can be removed at launch.

Web mapping: points 1 and 2 are like one `package.json` with conditional `exports` per runtime; point 3 is like `if (typeof window === "undefined")` feature detection; point 4 is an ESLint `no-restricted-globals` rule.

### Architecture

| Piece | What it is | Evidence |
|---|---|---|
| Parent AddOn `EllesmereUI` | Shared framework: database, profiles, Unlock Mode, widgets, colors, fonts, pixel-perfect helpers, setup wizard, locale engine | `EllesmereUI.toc` file list |
| One AddOn per module | `EllesmereUIActionBars`, `EllesmereUIUnitFrames`, `EllesmereUINameplates`, `EllesmereUIRaidFrames`, `EllesmereUIBlizzardSkin` and so on, each with `## Dependencies: EllesmereUI` and its own SavedVariables | Child TOCs; `.pkgmeta` `move-folders` splits them into sibling folders at packaging time |
| `EllesmereUIOptions` | The settings window, `LoadOnDemand: 1`, loaded the first time the player opens it | Options TOC |
| `EllesmereUILocales` | Translations, load on demand, only for non-English clients | Locales TOC |
| `EllesmereUI_Lite.lua` | Their own small replacement for AceAddon, AceEvent and AceDB, which still reads AceDB's saved format | File header comment |
| Libraries | LibStub, CallbackHandler, LibDataBroker, LibSharedMedia-3.0, LibDeflate, LibKeystone (retail only), LibSpecialization | TOC and `.pkgmeta` externals |
| AddOn list grouping | `## Category:` and `## Group: EllesmereUI` so the modules fold under one header in the in-game AddOn list | Child TOCs; wiki says `Category` arrived in 11.1.0 |
| Combat queue | `EllesmereUI.CombatQueue.Defer(key, fn)`: any change Blizzard blocks during combat is queued until combat ends; raw `PLAYER_REGEN_ENABLED` handlers are banned by lint | `AGENTS.md` |
| Character roster | Per-character data lives in one table keyed by character GUID, not in per-character SavedVariables | `AGENTS.md` |

Web mapping: the parent AddOn is a framework package, each module is a separate package that `peerDepends` on it, and the options AddOn is a lazily imported chunk (`import()` on first open).

### Feature list

From the CurseForge page and README (20 modules, "one profile", free), and the module folders in the repository:

- **Combat UI:** action bars, unit frames, nameplates, party and raid frames (with click casting, "HoverCast"), Cooldown Manager replacement, resource bars, aura and buff reminders, cast bars, kick (interrupt) tracker, Bloodlust tracker.
- **Everyday UI:** minimap, chat, quest tracker, bags, data bars (clock, gold, reputation), damage meter, friends list, group finder, Mythic+ timer, Skyriding HUD, "Party Mode".
- **Extras:** Blizzard window reskins ("Blizzard Skins+"), quality of life tools, cursor effects, "Quickdraw" (hold a key for a radial menu), Simple Loot Council (a ported addon by another author, separately "All Rights Reserved").
- **Forever-only:** "Forever Essentials" module.
- **Framework features:** Unlock Mode (below), first-run setup wizard with layout and "motion theme" steps, per-spec overrides, conditional overrides (dungeon, raid, arena, battleground, solo, key held), global search across all settings, undo for settings, "Click to Edit Anything" (click a frame on screen to jump to its settings), uninstall that restores the game settings it changed, video guides, multi-language support.
- **Standalone editions:** unit frames, raid frames, resource bars and minimap are also published as separate AddOns (CurseForge page).

### Moving frames: Unlock Mode

Unlock Mode is EllesmereUI's main selling point. From the CurseForge page and the plugin API doc (`PLUGINS_API.md`):

- Drag any element; snap to other elements, to screen edges, or to pixel grid lines.
- Anchor an element to another element (it follows when the target moves).
- Match width or height to another element; matched elements follow resizes.
- Per-spec layouts (an element can opt out with `noSpecLayout`).
- A session model: open, edit, then Save or Exit Without Saving; EllesmereUI itself discards the session (reverting unsaved positions) when the layout changes underneath it; combat pauses the session without ending it. (Corrected in verification: "discard" is not a player choice in `PLUGINS_API.md`.)
- Third-party frames join by registering an "unlock element" with callbacks that return the frame, return its size, and load, save, clear and apply a position. Optional callbacks let the mover set width and height.
- Layout export and import attribute elements to the AddOn that owns them.

It is a **mover system**: an overlay "handle" frame sits over each real frame, and the real frame is repositioned from saved data. This is the same idea as ElvUI's movers (below).

### Options UI

- Custom-built settings window, not AceConfig. Pages are built from a widget factory (`EllesmereUI.Widgets`): section headers, toggles, sliders, dropdowns, color pickers, gradient pickers, inputs, buttons, drag-to-reorder lists. Each builder takes a parent and a running y offset and returns its height (imperative layout, unlike CSS flow).
- Every setter is recorded for undo.
- Global search indexes every row by building each page once in a hidden "pre-build" pass with a stub widget factory.

### Profiles and import/export strings

From the header and function names of `EllesmereUI_Profiles.lua`:

- One account-wide profile system that covers every module; profiles can be assigned per spec.
- Export string: the prefix `!EUI_` followed by a Lua table that is serialized with their own serializer, Deflate-compressed (Blizzard's native `C_EncodingUtil.CompressString` when present, otherwise LibDeflate) and made printable. Smaller feature strings use `!EUI<tag>_` so the two kinds cannot be confused.
- Import can decode in the background in slices (a coroutine with a yield hook) so a large string does not freeze the game.
- It can also import Blizzard Edit Mode layout strings through `C_EditMode.ConvertStringToLayoutInfo` (confirmed to exist on Forever with `tools/api.lua`).
- Community presets are shared on ellesmereui.com/presets as strings ("copy the string, import in-game"). The gallery was empty when fetched on 2026-12-17.
- "Profile sync" exists (`EllesmereUI_ProfileSync.lua`); plugin pages are excluded from profiles, sync and overrides (`PLUGINS_API.md`).

### How its look is customized

- Four art styles: modern, retail ("Blizzard"), forever and classic. The style is chosen per module and the suite tracks which look "most" modules use (CurseForge page; `EllesmereUI_Profiles.lua` comments).
- One **accent color** for the whole UI, readable and subscribable by plugins (`GetAccentColor`, `RegAccent`).
- Background style: "EllesmereUI" or "Custom Color" ("modern").
- Gradients on textures (horizontal or vertical, start and end color).
- Fonts: global font plus per-module overrides; outline modes; LibSharedMedia so third-party textures and fonts can be used.
- Pixel-perfect helpers that snap sizes and 1-pixel borders to physical pixels at any UI scale.
- Rounded corners, glows, "relaxed animations" (a motion engine that only activates when the setting is on).

### Plugin and skinning APIs

EllesmereUI has two public, versioned APIs, documented in the repository:

1. **Plugin API** (`PLUGINS_API.md`, `PLUGIN_API_VERSION` 11). A third-party AddOn calls `EllesmereUI.RegisterPlugin(id, spec)` to get **its own sidebar section** in the settings window, with modules and page tabs built from EllesmereUI's widget factory. It can also register Unlock Mode movers, listen for Unlock Mode open and close, read fonts, colors and client flags, and use UI helpers (pixel-perfect borders, styled buttons, tooltips, context menus, confirm popups, Escape-to-close).
2. **Skinning API** (`SKINNING_API.md`, version 4). A third-party AddOn calls `EllesmereUI.RegisterSkin(id, fn)`; the callback receives a set of primitives (`Shell`, `Panel`, `Button`, `EditBox`, `Checkbox`, `Dropdown`, `ScrollBar`, `Tab`, `CloseButton`, `ItemButton`, `Font`, bar fill and more) that paint the AddOn's own frames in the user's theme and keep them in sync when the theme changes. Users can turn skinning off per AddOn.

Rules worth copying, in summary:

- **Plugins only add; they never replace.** A plugin gets one new section; it cannot add rows or tabs to EllesmereUI's own modules. Labels that imitate EllesmereUI's own are refused.
- **Private means private, enforced at runtime.** If a plugin wraps or replaces one of EllesmereUI's own functions (`RegisterModule` is the example given), EllesmereUI puts its own function back before using it, keeps its own pages working, and shows the player a once-per-session popup naming the misbehaving AddOn. Fields starting with `_` are separately declared internal and liable to change without notice; the doc does not say they are restored. (Corrected in verification: the first draft tied the restore behaviour to `_` fields.)
- **Registration is a snapshot.** The spec table is copied; later edits by the plugin do nothing.
- **Every callback runs protected.** An error in a plugin page is reported and the page shows empty; the panel keeps working.
- **The API only grows.** A version number goes up with each addition; existing functions never change, so plugins feature-detect (`if S.ItemButton then`).
- **Skin primitives are idempotent and taint-aware.** They fade art with alpha rather than calling `Hide` or `SetParent` on Blizzard regions, and are safe to call again on refresh.
- **Do not prefix your folder with the suite's name**, because the suite treats such folders as its own modules (for example its uninstall disables them).

These map well to the BRIEF's goals: "plugins get the framework tooling, private APIs closed" is exactly what EllesmereUI does, and its skinning API is close to the BRIEF's idea that other AddOns' components "automatically pick up VaultUI's styling".

### Midnight-era rules in its own code

`AGENTS.md` writes the Midnight restrictions down as contributor rules: never compare, index or do arithmetic on secret values (pass them straight to widget methods that accept them); never write to protected Blizzard frames or call protected functions from insecure code, especially in combat; hook with `hooksecurefunc` and keep the work cosmetic. The plugin API exposes `EllesmereUI.IsSecret(v)`. The 12.2 comments in `EllesmereUI_Lite.lua` show the rules are still moving: on the 12.2 PTR the Cooldown Manager items and spell-alert frames refuse calls from addon code while their data is secret.

## ElvUI

ElvUI (by Elv and Simpy, Tukui team, since 2009) is the oldest and largest full UI replacement. Sources: the public repository [tukui-org/ElvUI](https://github.com/tukui-org/ElvUI) (TOC metadata, folder layout, `CHANGELOG.md`, `LICENSE.md`), [tukui.org/elvui](https://tukui.org/elvui), and news coverage.

**Licence and AI notice.** ElvUI is all rights reserved. tukui.org adds that modifications are for private use only and folder names must not change. The repository's `AGENTS.md` (read 2026-12-17) is not contributor guidance but a licence notice. It says the copyright holder does not permit, without written permission, the use of the repository's original content as AI input, context or reference material, or the generation of works derived from it. Because of that notice I stopped reading ElvUI source files once I found it. This section relies on its TOC metadata, its changelog, tukui.org, and file and function **names** I had already listed; no ElvUI code or text is reproduced. **Recommendation:** VaultUI's agent instructions should list ElvUI's repository as off-limits for agents (owner to confirm).

### Versions and multi-flavour handling

- **Supported clients today:** tukui.org lists Retail, Forever, Classic, Anniversary and "Titan Reforged". The TOC `## Interface:` line is `11509, 16001, 20506, 38002, 50504, 120107` (Classic Era, Forever, TBC Anniversary, Wrath/Titan, Mists, Midnight). (Read the TOC; tukui.org.)
- **Forever support is recent:** the first commit touching `ElvUI/Game/Forever` is dated 2026-09-16, and the 16.00 changelog (2026-10-13) says it "adds initial support" for Forever, with gamepads not yet supported. A French news article from 2026-10-26 ([gamewave.fr](https://gamewave.fr/world-of-warcraft-forever/wow-forever-ellesmere-l-addon-a-adopter-pour-remplacer-elvui/)) still claimed ElvUI could not run on Forever; that claim is **out of date or wrong** given the TOC, the changelog and tukui.org.
- **How:** one TOC per AddOn with the multi-interface line; several `## Title:` lines each with an inline `[AllowLoadGameType ...]` so the AddOn list shows "ElvUI Midnight", "ElvUI Forever" and so on. The Forever title line also carries `[ExcludeLoadGameType standard, classic]`, which follows the wiki's advice to pair Allow with Exclude. Code is split by folder: `Game/Shared`, `Game/Mainline`, `Game/Forever`, `Game/Mists`, `Game/Classic`, `Game/TBC`, `Game/Wrath`. A runtime flag (`E.Forever`, seen in a function name list) handles small differences.

### Architecture (from TOCs and folder names)

| Piece | Finding |
|---|---|
| Three AddOns | `ElvUI` (core and modules), `ElvUI_Options` (`LoadOnDemand: 1`; its TOC notes say it "does not store any profile data"), `ElvUI_Libraries` (third-party libraries) |
| SavedVariables | `ElvDB` and `ElvPrivateDB` (account), `ElvCharacterDB` (per character) |
| Libraries | Ace3 (AceAddon, AceDB, AceConfig and others), **oUF** (the unit frame framework), oUF plugins, LibActionButton-1.0, LibSimpleSticky (snapping), LibAnim, LibElvUIPlugin-1.0, LibAceConfigHelper |
| Options UI | AceConfig option tables, rendered by ElvUI's skinned AceGUI (well known; the folder names match) |
| Modules | Action bars, auras, bags, Blizzard frame tweaks, chat, data bars, **data texts** (more than 60 small info panels), maps, misc, nameplates, tooltip, unit frames, skins |

### Moving frames: movers

From the function names in `Game/Shared/General/Movers.lua` (names only), with the behaviour described from memory: a module calls a "create mover" function with the real frame, a unique name and a label. ElvUI creates an overlay "mover" frame, re-anchors the real frame to it, and saves the mover's anchor point as a string in the profile. Movers can be toggled all at once or by type (the "config mode" filter), nudged with arrow buttons, reset singly or all, and clamped to screen. Snapping uses LibSimpleSticky. The `/moveui` command opens it (from memory; well known). Unlike EllesmereUI, movers do not anchor to each other or match sizes.

### Restyling Blizzard frames: the Skins module

- About 120 skin files under `Game/Shared/Skins`, one per Blizzard window (Achievement, Auction House, Character and so on). (Folder listing.)
- A shared set of skin helpers: handle a button, frame, inset frame, portrait frame, edit box, dropdown, slider, icon, item button, status bar, the widget containers and more. (Function names in `Skins.lua`.)
- Blizzard windows that live in load-on-demand Blizzard AddOns (for example `Blizzard_AuctionHouseUI`) are skinned through a register-a-callback-for-this-AddOn function that fires on `ADDON_LOADED`. Third-party AddOns can use the same function to skin other AddOns; the separate AddOnSkins project grew from this.
- **Toolkit injection.** `Game/Shared/General/Toolkit.lua` adds ElvUI methods (template, backdrop, shadow, strip textures, kill, inside/outside anchoring, font template, pixel-perfect size and point) to the **shared metatable of every widget type**, so every frame in the game gains them. Web analogy: adding methods to `HTMLElement.prototype`. It is convenient for skin authors, but any two suites doing it collide, and it couples third-party code to ElvUI internals. **VaultUI should not do this**; offer functions that take a frame instead.

### Text tags

Unit frame text is built from tag strings such as `[name]` or `[health:percent]` (format from memory; ElvUI and oUF documentation). Tags come from oUF's tag engine; ElvUI adds functions to register a tag with the events that refresh it and to describe it for the options list (`AddTag`, `AddTagInfo`, from the function names in `Game/Shared/Tags/API.lua`). Plugins register their own tags this way; for example "MH Custom Tags" on CurseForge.

Web analogy: tags are a tiny template language, like `{{ user.name }}` in Handlebars, where each placeholder declares which events make it re-render.

### Plugin system: LibElvUIPlugin-1.0

From the library's header comment (read before the AI notice was found):

- `RegisterPlugin(name, callback, isLib, version)`: the callback runs when `ElvUI_Options` loads, so the plugin can add its own AceConfig option tables.
- `HookInitialize(table, function)`: run plugin code right after ElvUI initializes.
- A version check over addon messages (prefix `ElvUIPluginVC`) tells players in a group when someone has a newer version of a plugin.
- A plugin installer framework (`PluginInstaller.lua`) shows multi-step setup wizards; profile packs such as ToxiUI use it.

What ElvUI does **not** have, as far as public material shows: an enforced private API. Plugins get ElvUI's whole engine table and its modules, and routinely hook or override module functions. That is why the ecosystem is huge (WindTools, MerathilisUI, ToxiUI, Shadow & Light and many more on CurseForge) and also why plugins break on ElvUI updates. ToxiUI, for example, raised its minimum ElvUI version to 15.09 (CurseForge file notes, via web search).

### Profiles and sharing

From the constants and function names in `Distributor.lua`:

- Export string: prefix `!E2!` plus Base64 of Deflate-compressed **CBOR**, using Blizzard's native `C_EncodingUtil.SerializeCBOR`, `CompressString` and `EncodeBase64`. A plain "Table" format (Lua table text) is also accepted.
- Profiles can be **sent to another player in-game** over addon messages.
- Profile types: the shareable profile, the "private" per-character settings, and global settings (matches the three SavedVariables in the TOC; the "private" meaning is from memory).
- `luajit tools/api.lua` confirms `C_EncodingUtil.SerializeCBOR`, `DeserializeCBOR`, `CompressString` and `EncodeBase64` exist on Forever.

### What ElvUI cut for Midnight

From `CHANGELOG.md` (primary source, versions 15.00 to 16.04, January to December 2026):

| Change | Version |
|---|---|
| **Style Filters removed entirely** (conditional restyling of nameplates by aura, health, casting and so on): "keeping them alive is not viable" under the new rules | 15.00 |
| Portraits shut off (not specific to Midnight) | 15.00 |
| **Cutaway bars** (the chunk of health that fades after damage) removed on Retail | 15.00 |
| Tags "very limited": some removed; name tags fall back to the plain name when the name is secret | 15.00 |
| **Aura filtering** "severely limited", filter settings did nothing at first; **aura sorting** limited to "player's own first" | 15.00 |
| Private aura settings removed except anchor and scale | 15.x |
| Text to speech blocked during secret restrictions | 15.x |
| Stat data texts (crit, mastery, versatility, speed) reworked; some movement-speed tags removed | 15.x |
| Nameplate alpha fading removed | 16.00 |
| Many fixes listed as "secret error" in chat, tooltips, cast bars, unit frames and quest icons | throughout |
| Some features came back once Blizzard added APIs: aura highlight glow, class-colored tags with secret values | 15.x and 16.00 |

News coverage reports that ElvUI development for Midnight was first put on hold and later confirmed ([Icy Veins](https://www.icy-veins.com/wow/news/elvui-stays-in-midnight-and-your-ui-is-safe/), [PC Games](https://www.pcgames.de/World-of-Warcraft-Spiel-42971/News/WoWElvUI-doch-nicht-tot-Update-fuer-Midnight-kommtaber-mit-einem-grossen-Haken-1488266/)); I only saw search snippets of these, not the articles.

## Other suites

### BetterBlizzFrames (enhance, do not replace)

Sources: [CurseForge](https://www.curseforge.com/wow/addons/betterblizzframes) and [Bodify/BetterBlizzFrames](https://github.com/Bodify/BetterBlizzFrames) (README, LICENSE, TOCs, file list, release notes).

- **Idea:** keep Blizzard's own unit frames and add options to them (aura filtering, party cast bars, dark mode, class colors, combat indicator, hide elements). It promises not to change game settings, so turning it off restores the default UI. About 10.5 million downloads.
- **Licence:** "All Rights Reserved", Copyright Bodify.
- **Clients:** Midnight retail, Forever, Mists, TBC, Wrath, Cata and Vanilla.
- **Multi-version strategy, the opposite of EllesmereUI's:** one TOC file per flavour (`BetterBlizzFrames.toc` for retail, `BetterBlizzFrames_Camelot.toc` for Forever, `_Mists.toc`, `_Vanilla.toc` and so on), each listing different files, with code in `shared/`, `retail/`, `forever/` and `classics/` folders. Release notes are split into "All versions", "Retail & Forever", "Retail", "Forever" and "Classic".
- **How it restyles:** by post-hooking Blizzard functions and frame methods with `hooksecurefunc` (dozens of calls in `forever/BetterBlizzFrames.lua`) and adjusting the frames after Blizzard has drawn them. It reads Edit Mode state (for example whether party frames use the raid style) but leaves frame placement mostly to Blizzard's Edit Mode.
- **Import and export:** has an `ImportExport.lua` with LibSerialize and LibDeflate.
- **Midnight:** its pages say "Ready for Midnight". I found no list of features it cut.

Lesson: the "enhance Blizzard's frames" approach costs far less to maintain than replacing them, survives restriction changes better (Blizzard's own frames are allowed to show secret data), and Blizzard's Edit Mode does the moving.

### Blizzard Edit Mode and LibEditMode (the native mover)

- **Edit Mode exists on Forever.** `C_EditMode` has 12 functions there (layouts, account settings, string conversion), and the `Enum.EditModeSystem` list in `DaylightUI/tests/blizzard/api/EditModeManagerConstantsDocumentation.lua` includes action bars, cast bar, minimap, unit frames, aura frames, chat, loot, tooltip, objective tracker, micro menu, bags, status bars, Cooldown Manager ("CooldownViewer"), personal resource display, damage meter, loss of control and more. (Verified with `tools/api.lua` and the doc file.)
- **LibEditMode** ([p3lim-wow/LibEditMode](https://github.com/p3lim-wow/LibEditMode), by p3lim of the oUF team) lets an AddOn put **its own frames** into Blizzard's Edit Mode with Blizzard-style settings dialogs. Its TOC loads on standard (Midnight), camelot (Forever), Mists and TBC. Its README lists the limits: positions are stored by the AddOn, not in Blizzard's shared layouts; snapping positions but does not anchor; Blizzard frames cannot snap to library frames; it does not work in combat.
- **Licence:** custom (`LICENSE.txt`, "All rights reserved" plus grants). Anyone may read and use it; it may be embedded **unmodified** in an AddOn; it may not be distributed standalone. The licence also grants the right to modify it and distribute modified or derivative versions, provided neither the library's nor its author's name is used in a way that could cause confusion; a later clause restricting distribution "modified or unmodified" reads awkwardly against that grant. So VaultUI can embed it unmodified; a renamed fork appears to be allowed, but ask the author before shipping one. (Corrected in verification: the first draft said it could not be forked at all.)

Lesson for VaultUI: there are two places a frame's position can live. Blizzard's Edit Mode already owns the positions of the systems listed above. A suite that also moves those frames competes with Edit Mode, which can cause frames to jump back on layout changes and, on the secure frames, taint (moving a frame with protected parts from addon code is blocked in combat; see "Secure Execution and Tainting" on [warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting)). VaultUI must decide, per frame, whether Edit Mode or VaultUI owns the position. See the open questions.

### Suites not covered

SUI, NDui, Tukui and Plumber were not researched in depth, to stay within time. Tukui shares ElvUI's authors and approach. Plumber is a collection of quality-of-life features (world, housing), not a UI suite. NDui is a Chinese all-in-one suite; it would be worth a later look for its aura and bag ideas.

## How suites handled Midnight's restrictions

### What Blizzard says the rules are

From Blizzard's article "Combat Philosophy and Addon Disarmament in Midnight" ([news.blizzard.com](https://news.blizzard.com/en-us/article/24246290/combat-philosophy-and-addon-disarmament-in-midnight)) and the patch 12.0.0 API notes on [warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes):

- Combat information is a **secret value**: addon ("tainted") code can pass it to widget methods that accept secrets, such as a status bar's value, a cooldown's duration object, or `SetAlphaFromBoolean`, but cannot read, compare or do arithmetic on it. Doing so raises a Lua error.
- Still allowed, in Blizzard's words, is "aesthetic customization" (the article also speaks of "cosmetic addons"; corrected in verification, the first draft's quote was not the article's wording): moving and resizing buff and debuff frames, changing nameplate and cast bar size, shape and texture, and custom displays of class resources that Blizzard made non-secret.
- Addon communication to other players is blocked during an active Mythic+ run, PvP match or boss encounter (relaxed from "anywhere in an instance" during the alpha).
- **Secret anchors:** when an object has secret anchors, its anchor and position methods are no longer available to tainted code, and this spreads to frames anchored to it. `ScriptRegion:IsAnchoringSecret()` exists on Forever (`tools/api.lua`). This matters for any mover system that anchors one element to another.
- Blizzard adds native replacements: Cooldown Manager, damage meter, boss warnings, combat audio alerts.

The rules still change between patches. EllesmereUI's 12.2 PTR notes say Cooldown Manager items and spell-alert frames will refuse addon calls while their data is secret.

### What each suite did

| Area | ElvUI | EllesmereUI | BetterBlizzFrames | DaylightUI (local checkout) |
|---|---|---|---|---|
| Overall | Kept its replacement frames; cut or limited features that read combat data; long tail of "secret error" fixes | Started in March 2026 (repo created 2026-03-06), after ElvUI's first Midnight changes (January 2026), so designed around the rules from the start; written rules in `AGENTS.md`; `IsSecret` helper for plugins | Keeps Blizzard's own frames, which are allowed to show secrets, and hooks them | Forever-only; contributor rule: secret values never compared, added or tested in an `if`; tests `test_secrets.lua` and `test_guards.lua` |
| Conditional styling by aura or health | Style Filters removed | Not offered as a general system (per-spec and per-content overrides instead) | Limited to what Blizzard exposes | Not checked |
| Aura filtering | Severely limited, then partly restored | Lists aura filtering for nameplates (CurseForge page; how it works under the rules was not checked) | "Buff filtering" still advertised | Has aura filters on party and raid frames (API.md 1.7) |
| Cooldown tracking | Adjusts Blizzard's cooldown text | Replaces Blizzard's Cooldown Manager display but fills it from Blizzard's own CDM data | Not a focus | Cooldown Manager in its action bar module |
| Damage meter | Not a module | Own module (its data source was not checked) | No | Own meter module (API.md "The damage meter") |
| Group communication | Plugin version check and profile sending over addon messages; blocked during encounters | Not checked | Not applicable | Not checked |

Pattern across all of them: **styling, layout and moving survived; anything that decides based on combat data was cut, reduced, or moved onto Blizzard's own systems.** VaultUI's BRIEF goal (style and move everything) falls on the allowed side, with the caveats in the feasibility table below.

## Feature matrix

Legend: **Yes**, **Partly**, **No**, **?** (not verified). The DaylightUI column uses the BRIEF and the local checkout (`README.md`, `API.md`, TOC), because the BRIEF itself only says the owner likes its look and much of its feature set.

| Feature (relevant to VaultUI) | DaylightUI | EllesmereUI | ElvUI |
|---|---|---|---|
| Clients | Forever only (`16001`) | Midnight retail 12.x and Forever | Midnight, Forever, Mists, Wrath/Titan, TBC Anniversary, Classic Era |
| Multi-client technique | Not needed | One TOC, multi-interface line, `AllowLoadGameType` per AddOn and per file, two `_Camelot.toc` files (corrected in verification), runtime `IS_FOREVER` flag | One TOC per AddOn, per-flavour `Title` lines with Allow and Exclude game types, `Game/<Flavour>/` folders |
| Licence | All rights reserved; plugins and profile packs allowed | All rights reserved | All rights reserved; private modifications only; AI-use notice |
| Split into AddOns per module | Yes (15 TOCs in the local checkout: core plus 14 module AddOns; corrected in verification from "12") | Yes (about 20, plus load-on-demand options and locales) | No (core, options, libraries) |
| Options window | Own, `/dui` | Own, load on demand, global search, undo, "Click to Edit Anything" | AceConfig, load on demand |
| First-run setup wizard | Yes | Yes (layout, motion theme, windows) | Yes, plus plugin installer API |
| Move frames (own mover overlay) | Yes, `/dui unlock`, grid snap, magnets | Yes, Unlock Mode: snap, anchor to elements, size matching, per-spec layouts, save or cancel sessions | Yes, movers: snap, nudge, per-type filter, reset |
| Uses Blizzard Edit Mode | Has an `EditMode.lua` and imports layout strings (`tools/api.lua` usage list) | Imports Edit Mode layout strings | ? |
| Restyle Blizzard windows | Yes (`DaylightUI_Skins` and the core) | Yes (Blizzard Skins+) | Yes (about 120 skin files) |
| Skin other AddOns | Yes (`RegisterSkin`) | Yes, by the other AddOn calling EUI's Skinning API | Yes (callback per AddOn; AddOnSkins) |
| Themes or art styles | Yes, themes (cards), frame styles, shell styles | Four art styles: modern, retail, forever, classic | One look plus colors and textures |
| Accent color system | Yes | Yes | Partly (class or value colors; not one accent) |
| Gradients | ? | Yes | Partly (status bar gradients) |
| Animations | Yes: window motions, bar animations, tweens | Yes: "relaxed animations" | Minimal (LibAnim, smooth bars) |
| Sound sets | Yes | No | No |
| Fonts and textures via LibSharedMedia | ? | Yes | Yes |
| Pixel-perfect borders | ? | Yes, `PP` helpers | Yes |
| Text tags | Plugins add texts on unit frames | `EllesmereUI_TextTags.lua` exists (not examined) | Yes, a full tag language |
| Profiles | Yes, in core DB | Yes: one account-wide profile set, per-spec assignment, spec and conditional overrides | Yes: AceDB profile, per-character "private", global |
| Export string | Yes (CBOR, Deflate, Base64 per `tools/api.lua` usage list) | `!EUI_` + Deflate + print-safe encoding of own serializer | `!E2!` + Base64 + Deflate + CBOR |
| Community preset site | No | Yes (ellesmereui.com/presets) | Third-party sites (Wago) |
| Plugin API | Yes, versioned (`API.major`/`minor`, `needs`), per-AddOn handle `API.For(name)`, "stand-ins" to replace whole pieces | Yes, versioned (`PLUGIN_API_VERSION` 11), own sidebar section only | Yes (LibElvUIPlugin), but plugins reach everything |
| Private internals protected | Partly: documented calls are promised, internals usable but may break | Yes, runtime-enforced: restores its own functions if a plugin hooks them, refuses impostor labels, warns the player (wording corrected in verification) | No |
| Plugin errors isolated | Errors carry the plugin's name | Yes, every callback protected | ? (not checked) |
| Combat-deferral helper | ? | Yes, `CombatQueue.Defer` | ? |
| Agent docs and lint guardrails | Yes (`AGENTS.md`, Lua tests) | Yes (`AGENTS.md`, Python guardrails in CI) | AI use forbidden |
| Uninstall restores game settings | ? | Yes | ? |
| Localisation | Yes (8 locales in TOC notes) | Yes (load-on-demand locale AddOn) | Yes |

## Features VaultUI should plan for

Grouped by when VaultUI needs them. Each item names the suite it learns from. "Foundation" items are hard to add later because other code is built on them.

### Must-have (foundation, first release)

1. **Core plus module AddOns, options on demand.** A small core AddOn, one AddOn per feature module, and a `LoadOnDemand` options AddOn. Use `## Category:` and `## Group:` so they fold together in the AddOn list. (EllesmereUI, DaylightUI.)
2. **Combat queue.** One central "defer until combat ends" helper for every change Blizzard blocks in combat, with a lint rule against ad-hoc `PLAYER_REGEN_ENABLED` handlers. (EllesmereUI `CombatQueue.Defer`.) Web analogy: a job queue that waits for a lock to release.
3. **Secret-value discipline.** Written rule plus tests: never compare, index or do arithmetic on secret values; pass them straight to widget methods that accept them; an `IsSecret` helper for plugins. (EllesmereUI, DaylightUI.)
4. **Layout mode (mover system).** Overlay handles over VaultUI frames and any other frame VaultUI decides to own; snap to grid, screen edges and other handles; arrow-key nudge; reset one or all; a session with Save and Cancel; locked during combat. Positions saved as anchor data (point, relative point, x, y) in the profile. A registration call so plugins' frames join. (All three suites; EllesmereUI's session model and plugin registration are the best documented.)
5. **A decision on Blizzard Edit Mode.** For frames that Edit Mode already manages, either leave their position to Edit Mode (and open Edit Mode from VaultUI) or take them over completely. Mixing both causes frames to jump and risks taint. Record the choice as an ADR. (LibEditMode limits; BetterBlizzFrames leaves placement to Edit Mode.)
6. **Taint-safe skinning engine for Blizzard windows.** Idempotent primitives; remove Blizzard art by fading alpha, not by `Hide` or `SetParent`; post-hook with `hooksecurefunc` only; keep per-frame state in your own table keyed by the frame, never as fields written onto Blizzard frames; skin load-on-demand Blizzard AddOns when their `ADDON_LOADED` fires. (EllesmereUI Skinning API guidelines; ElvUI's per-window skin files and `ADDON_LOADED` callbacks.)
7. **Theme tokens with live updates.** Accent color, palette, font, font outline, bar texture, border size, corner radius, shadow, all read through one API and pushed to subscribers when they change. This is the WoW equivalent of CSS custom properties, and the natural home for the Tailwind-style scale the BRIEF wants. Use LibSharedMedia-3.0 so other AddOns' fonts and textures can be picked. (EllesmereUI accent API, DaylightUI themes and accents.)
8. **Profiles with a versioned, data-only export string.** Account-wide profiles, a per-character roster keyed by GUID, a format version inside the payload, and an export string of a short prefix plus Base64 of Deflate-compressed CBOR using Blizzard's native `C_EncodingUtil` (no extra libraries; confirmed on Forever). Imports contain data only, never code. (ElvUI `!E2!`, EllesmereUI `!EUI_`.)
9. **Versioned plugin API with enforced boundaries.** `major.minor` version and a `needs` check; a per-AddOn handle (`API.For("MyAddon")`) so everything a plugin registers is tagged with its name; additive-only changes; every plugin callback run under `xpcall` so errors are reported (to the error catcher) and do not break VaultUI; registration copies the spec; internals kept in local scope, not on the global table. (EllesmereUI rules, DaylightUI `API.For` and `needs`.)
10. **Agent docs and guardrails from day one.** `AGENTS.md` plus a linter that checks the rules above (the first-line client gate, banned globals, combat deferral, secret handling). (EllesmereUI's Python guardrails, DaylightUI's Lua tests.)

### Should-have (second wave)

1. **Settings search and undo.** Index every settings row; record every setter for undo. (EllesmereUI.)
2. **"Click to edit anything".** Click a frame on screen and jump to its settings. (EllesmereUI.) Pairs well with a "settings button on a mover" (DaylightUI 1.22, EllesmereUI `elementOptions`).
3. **First-run setup wizard** with layout presets, and a way for plugins and profile packs to add steps. (All three.)
4. **Anchor-to-element and size matching in Layout mode.** Powerful, but see the secret-anchors caveat in the feasibility table. (EllesmereUI.)
5. **Skinning API for other AddOns** that do not use VaultComponentsLib, as a lighter path than the component library. (EllesmereUI `RegisterSkin`, DaylightUI `RegisterSkin`.)
6. **Import Blizzard Edit Mode layout strings** with `C_EditMode.ConvertStringToLayoutInfo`. (EllesmereUI, DaylightUI.)
7. **Record and restore game settings (CVars)** VaultUI changes, so uninstalling is clean. (EllesmereUI uninstall.)
8. **Plugin settings inside VaultUI profiles**, namespaced per plugin, so a shared profile carries them. (DaylightUI does this; EllesmereUI deliberately does not.)
9. **Conditional overrides** (solo, dungeon, raid, PvP) for visibility and layout. (EllesmereUI.)
10. **Localisation pipeline** with a load-on-demand locale AddOn. (EllesmereUI.)

### Later

1. Multiple art styles or theme packs, with theme cards in the options. (EllesmereUI's four styles, DaylightUI themes.)
2. Motion system (window motions, bar animations) and sound sets. (DaylightUI.)
3. Text tag language for unit frame text. (ElvUI.)
4. Community preset gallery website and one-click import. (EllesmereUI.)
5. Sending a profile to another player in-game (note: blocked during encounters, Mythic+ and PvP). (ElvUI.)
6. "Stand-ins": a plugin declares it draws a whole piece (the player frame, the chat) and VaultUI turns its own off. (DaylightUI.)
7. Per-spec layouts. EllesmereUI's source comments say Forever reports one spec per class, which would make this low value on Forever (not verified in-game).
8. Midnight retail support, if the owner wants it (see open questions).

## Feasibility verdicts

| BRIEF goal or idea | Verdict | Reason |
|---|---|---|
| Move any and all windows | **Partly** | Frames with protected parts cannot be moved, shown, hidden or resized by addon code during combat ([warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting)). Edit Mode already owns the position of many Blizzard systems, and fighting it makes frames jump and can taint. Blizzard's panel manager re-anchors the big windows itself: `FramePositionDelegate:UpdateUIPanelPositions` in `Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua` (Forever branch of Gethe/wow-ui-source) calls `ClearAllPoints` and `SetPoint` on each open panel that sits in one of its left, center, right or double-wide slots, that is, frames registered in `UIPanelWindows` (CharacterFrame, PVEFrame, MerchantFrame and others) while they are shown; a center panel can opt out with the `centerFrameSkipAnchoring` attribute (wording narrowed in verification). So a moved window snaps back when it, or another panel, opens unless the suite takes it out of that system or re-applies its position after Blizzard's. When a frame's anchors are secret, its position methods are closed to addon code, and that spreads to frames anchored to it (12.0.0 API notes; `IsAnchoringSecret` exists on Forever). Out of combat, most non-secure frames can be moved. |
| Style everything on screen (colors, gradients, textures, animations) | **Partly** | Blizzard's own art can be faded, recolored and overlaid, which all three suites do. The 3D world, spell effects and models cannot be restyled, nor can "forbidden" frames that addon code is not allowed to touch (from memory; check which ones exist on Forever). Some widget setters refuse secret arguments from addon code: on Forever the API docs mark `SetPoint` and `SetSize` (and `SetText` on buttons and edit boxes) as refusing them. `SetTexture` is a poor example: Forever's docs mark it as accepting secret arguments from addon code, and the 12.0.0 notes say it refuses secret strings but accepts secret numbers (file IDs). (Corrected in verification.) |
| VaultUI displays everything through VaultComponentsLib | **Partly; risky as stated** | Blizzard's windows stay Blizzard's frames. VaultUI can **skin** them with the component library's tokens, but rendering them through library components means rebuilding each window, which is a large job; for windows with secure parts (action buttons, unit buttons) the rebuild must use Blizzard's secure templates and can only be set up out of combat. Recommend: library components for VaultUI's own windows; a skinning layer that uses the same tokens for Blizzard's. |
| Internal API also used by plugins | **Doable** | Both EllesmereUI and DaylightUI publish versioned plugin APIs. |
| Private APIs closed to plugins | **Partly** | Lua has no access modifiers. Privacy comes only from lexical scope: local variables and closures (upvalues). Anything put on a global or shared table can be read, replaced or hooked by any AddOn. A read-only proxy table (metatable with `__newindex` that errors) stops accidental writes; EllesmereUI also restores replaced internals and names the culprit. Whether WoW exposes the `debug` functions that could reach into closures was **not verified**; the wiki page on Lua functions does not list them. |
| Hooks in all internal code for plugins to inject into | **Doable, costly** | An explicit callback and filter registry (like WordPress actions and filters, or DOM events) works. Every hook becomes a promise to keep, and "every internal function" is too many promises. Recommend a curated, documented set, grown on request as DaylightUI does ("adding the hook is a welcome PR"). |
| Plugin system used internally for features beyond styling | **Doable** | DaylightUI builds big features as plugins on its own API; EllesmereUI splits modules into AddOns. Dog-fooding the API keeps it honest. |
| Action props given as raw Lua (strings) | **Risky; not recommended for shareable data** | `loadstring` exists in WoW's Lua (wiki), so it is technically possible. But a shared profile or preset carrying code runs that code on every importer's machine; none of the three suites put code in export strings. Recommend actions as named functions registered by AddOns; a profile stores only the action's name and arguments. |
| Support all WoW versions like EllesmereUI | **Not as stated; doable for Midnight retail** | EllesmereUI does not support all versions; it supports Midnight retail and Forever, the two clients on the 12.x engine and API (wording corrected in verification). Adding Midnight retail later is cheap if VaultUI uses the multi-interface TOC and a client flag from the start. Classic clients use different APIs and are a different project. |
| Copy EllesmereUI's or ElvUI's features | **Doable as ideas only** | Both are all rights reserved; ElvUI also forbids AI use of its repository. Re-implement from the documented behaviour, never from their code. |

## Terms from BRIEF.md

| Owner's term | Proper Lua or WoW term | Why |
|---|---|---|
| "windows" (move any and all windows) | **frames**; Blizzard's large ones are "UI panels" | Everything on screen is a Region: a Frame (container, like a `div`), Texture (like `img` or a background) or FontString (text). Moving means changing a frame's anchor points with `SetPoint`. |
| "supports all versions of WoW" (EllesmereUI) | **game flavours** or **game types** (`standard` for Midnight retail, `camelot` or `forever` for Forever, `mists`, `vanilla` and so on; families `mainline` and `classic`) | EllesmereUI supports only Midnight retail and Forever. The TOC wiki names the game types. |
| "plugin" | a **separate AddOn** (own folder and TOC) that declares `## Dependencies: VaultUI` or `## OptionalDeps: VaultUI` and calls VaultUI's API | There is no in-process plugin loader as in a web app; the game loads AddOns, and dependency order is set in the TOC. |
| "hooks" (internal code offers hooks) | **callbacks**, **events** or **filters** (a callback registry) | In WoW, "hook" usually means post-hooking a function with `hooksecurefunc` or a script handler with `HookScript`. Using "hook" for VaultUI's own extension points will confuse plugin authors. |
| "private APIs" | **local scope** (locals and closures, also called upvalues) | Lua has no `private` keyword. A leading `_` is only a naming convention. |
| "set styles" | **skinning** (restyling a frame you do not own) | The WoW community calls this a skin; the suites' modules are named after it (ElvUI Skins, EllesmereUI Blizzard Skins+). |
| "move" a Blizzard frame | **mover** (an overlay handle) or **Edit Mode** (Blizzard's built-in layout editor) | Two different systems; see the Edit Mode decision above. |
| "raw Lua" action | **a code string compiled with `loadstring`** | See the feasibility table for why it should not travel in profiles. |

## Open questions

For the owner:

1. **Forever only, or Forever plus Midnight retail?** EllesmereUI's appeal of "supporting all versions" is really "Midnight retail plus Forever". If retail is wanted later, VaultUI should start with the multi-interface TOC and a client flag now; it costs little.
2. **Who owns the position of Edit Mode frames?** Leave Blizzard's Edit Mode in charge of its systems (action bars, unit frames, minimap, chat, Cooldown Manager and so on) and only skin them, or take them over with VaultUI's Layout mode? This decides how much of "move any and all windows" is VaultUI code.
3. **Replace or enhance Blizzard's combat frames?** ElvUI, EllesmereUI and DaylightUI replace unit frames, action bars and nameplates; BetterBlizzFrames enhances Blizzard's. Replacing gives full control of the look but is where Midnight's restrictions hurt most.
4. **Do plugin settings travel inside VaultUI profiles?** DaylightUI: yes. EllesmereUI: no.
5. **"Raw Lua" actions:** accept that code can travel in shared profiles, or restrict actions to named, registered functions (recommended)?
6. **Agent policy for third-party sources.** ElvUI's repository forbids AI use of its content. Should VaultUI's agent docs ban ElvUI as a reference, and set a rule for other all-rights-reserved suites (EllesmereUI, DaylightUI, BetterBlizzFrames): read to learn, never copy? The ElvUI section of this file was written from the repository's TOCs, changelog and file names before the notice was found; if the owner prefers, it can be cut back to tukui.org and news sources only.
7. **Skinning API for other AddOns** (EllesmereUI style), in addition to the component library's automatic styling?
8. **Community preset website** like ellesmereui.com/presets: in scope at some point?

Unverified items worth checking in the game:

- Whether WoW's Lua exposes `debug.getupvalue` or other `debug` functions to addons (affects how private closures really are). A quick `/dump debug` in game answers it.
- EllesmereUI's comment that Forever reports one specialization per class (affects per-spec layouts).
- Which Blizzard frames on Forever have secret anchors in normal play (affects anchor-to-element in Layout mode).

## Sources

EllesmereUI:

- Repository (read 2026-12-17): <https://github.com/EllesmereGaming/EllesmereUI> — `README.md`, `license.txt`, `AGENTS.md`, `PLUGINS_API.md`, `SKINNING_API.md`, `.pkgmeta`, every `.toc`, and the header comments and function names of `EllesmereUI_ClientGate.lua`, `EllesmereUI_Lite.lua`, `EllesmereUI_Profiles.lua`.
- CurseForge: <https://www.curseforge.com/wow/addons/ellesmereui>
- Website: <https://ellesmereui.com>, <https://ellesmereui.com/presets>, <https://ellesmereui.com/patch-notes> (client-rendered; no notes retrieved)
- Award: <https://blog.curseforge.com/world-of-warcraft-addons-contest-concluded/>, <https://www.wowhead.com/news=382190/the-addon-trials-community-contest-winners>, <https://www.icy-veins.com/wow-forever/news/wow-forever-players-can-now-build-their-perfect-ui-with-ellesmereui/> (seen as search results; Icy Veins returned HTTP 403 to direct fetch)

ElvUI:

- Repository: <https://github.com/tukui-org/ElvUI> — TOCs, folder layout, `CHANGELOG.md`, `LICENSE.md`, `AGENTS.md` (licence notice), function names in `Movers.lua`, `Skins.lua`, `Distributor.lua`, `Toolkit.lua`, `Tags/API.lua`, header of `LibElvUIPlugin-1.0.lua`
- Project page and licence summary: <https://tukui.org/elvui>
- News: <https://gamewave.fr/world-of-warcraft-forever/wow-forever-ellesmere-l-addon-a-adopter-pour-remplacer-elvui/> (claim found out of date), <https://www.icy-veins.com/wow/news/elvui-stays-in-midnight-and-your-ui-is-safe/>, <https://www.wowhead.com/news=380096/elvui-now-updated-for-midnight-pre-patch>, <https://www.pcgames.de/World-of-Warcraft-Spiel-42971/News/WoWElvUI-doch-nicht-tot-Update-fuer-Midnight-kommtaber-mit-einem-grossen-Haken-1488266/> (search snippets only)
- Plugins: <https://www.curseforge.com/wow/addons/toxiui>, <https://www.curseforge.com/wow/addons/elvui_windtools>, <https://www.curseforge.com/wow/addons/mh-custom-tags-elvui-plugin>

Other suites and libraries:

- BetterBlizzFrames: <https://www.curseforge.com/wow/addons/betterblizzframes>, <https://github.com/Bodify/BetterBlizzFrames> (`README.md`, `LICENSE`, TOCs, `RELEASE_NOTES.md`, file list, hook call sites in `forever/BetterBlizzFrames.lua`)
- LibEditMode: <https://github.com/p3lim-wow/LibEditMode> (`README.md`, `LICENSE.txt`, TOC)
- DaylightUI (local, read only): `/Users/vanish/Developer/Game Mods/DaylightUI/README.md`, `API.md`, `LICENSE`, `DaylightUI.toc`

Blizzard and game API:

- Blizzard, "Combat Philosophy and Addon Disarmament in Midnight": <https://news.blizzard.com/en-us/article/24246290/combat-philosophy-and-addon-disarmament-in-midnight>
- Forever API docs via `luajit tools/api.lua` in the DaylightUI checkout: `C_EncodingUtil.SerializeCBOR`, `DeserializeCBOR`, `CompressString`, `EncodeBase64`; `C_EditMode.*`; `C_SpecializationInfo.GetSpecialization`; `ScriptRegion:IsAnchoringSecret`; `issecretvalue`; `SetAlphaFromBoolean`; `InCombatLockdown`
- Blizzard API docs: `DaylightUI/tests/blizzard/api/EditModeManagerConstantsDocumentation.lua`, `LootConstants_MainlineDocumentation.lua`, `PetConstantsDocumentation.lua`, `TraitConstantsDocumentation.lua`
- Blizzard UI source, Forever branch: <https://github.com/Gethe/wow-ui-source/tree/forever> — `Interface/AddOns/Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua`, `Mainline/UIPanelWindows.lua`, `Blizzard_UIPanels_Game/Camelot/`

Community wiki:

- TOC format: <https://warcraft.wiki.gg/wiki/TOC_format>
- Patch 12.0.0 API notes: <https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes>
- Secure execution and tainting: <https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting>
- Lua functions: <https://warcraft.wiki.gg/wiki/Lua_functions>

## Verification

Adversarial fact-check, 2026-12-17. I tried to refute the claims that decisions rest on. Forever API checks used `luajit tools/api.lua <Name>` in the DaylightUI checkout (docs from Gethe/wow-ui-source at the commit in `tests/blizzard/SOURCE.txt`). Blizzard UI code was read from the `forever` branch of Gethe/wow-ui-source (head `1.60.1 (71427)`, 2026-12-14). Third-party repositories were read through raw GitHub files and the GitHub API. Nothing third-party is reproduced beyond short phrases.

### Checked and confirmed

1. **EllesmereUI clients.** The `EllesmereUI.toc` `## Interface:` line lists only `120000` to `120200` and `16001`. CurseForge shows only "Retail" and "Forever" (17,475,497 downloads, project 1477613, "Custom License"). `EllesmereUI_ClientGate.lua` reads the fourth return of `GetBuildInfo()`, treats `16000` to `19999` as Forever, lets `120100` and later through, and blocks everything else. `AGENTS.md` requires the gate line at line 1 of every other Lua file.
2. **EllesmereUI licence.** `license.txt` is a short all-rights-reserved notice. The GitHub API reports `Other` / `NOASSERTION`. The repository was created 2026-03-06, last pushed 2026-12-17, and has 304 stars and 425 forks. The TOC version is 10.1.8.
3. **API versions.** `PLUGINS_API.md` states `PLUGIN_API_VERSION` is 11. `SKINNING_API.md` states `S.apiVersion` is 4. Both say the API only grows.
4. **Plugin rules.** `PLUGINS_API.md` confirms: one sidebar section per plugin, impostor labels refused, registration copied, callbacks run protected, a once-per-session popup naming the AddOn, plugin pages excluded from profiles and sync, and the folder-prefix warning. `SKINNING_API.md` confirms idempotent primitives, alpha-only art removal (no `Hide` or `SetParent`) and a per-AddOn toggle.
5. **Multi-client technique.** `## AllowLoadGameType: standard` is used by Friends and MythicTimer, and `camelot` by ForeverEssentials. Per-file `[AllowLoadGameType camelot|standard]` appears in BlizzardSkin, and LibKeystone loads only on `standard`. `EllesmereUI_Lite.lua` sets `IS_FOREVER` from the gate's flag and says it never gates on `WOW_PROJECT_ID`. It is a replacement for AceAddon, AceEvent and AceDB. `.pkgmeta` uses `move-folders` and lists the libraries named.
6. **TOC format** (warcraft.wiki.gg). Comma-separated Interface values arrived in 10.2.7, and `Category` and `Group` in 11.1.0. `camelot` and `forever` are Forever's game type and suffix. An unknown game type counts as satisfied, so the wiki advises pairing it with `ExcludeLoadGameType`. The forever branch has `Blizzard_UIPanels_Game/Camelot/CharacterFrame.lua`. `LootConsts_Camelot`, `PetConsts_Camelot` and `TraitConfigType.CamelotCombat` exist in the local API docs.
7. **Forever APIs.** `C_EditMode` has exactly 12 functions, including `ConvertStringToLayoutInfo`. `C_EncodingUtil.SerializeCBOR`, `DeserializeCBOR`, `CompressString` and `EncodeBase64` exist. `ScriptRegion:IsAnchoringSecret`, `issecretvalue` and `SetAlphaFromBoolean` exist, and `SetAlphaFromBoolean` takes secrets. A global `GetSpecialization` is not documented; only `C_SpecializationInfo.GetSpecialization` is. `GetBuildInfo`'s fourth return is `interfaceVersion`. The `Enum.EditModeSystem` list (30 values) includes CooldownViewer, DamageMeter, PersonalResourceDisplay, LossOfControl and the others named.
8. **Panel manager.** On the forever branch, `FramePositionDelegate:UpdateUIPanelPositions` in `Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua` calls `ClearAllPoints` and `SetPoint` on the panels in its slots. `Mainline/UIPanelWindows.lua` registers `CharacterFrame`, `PVEFrame` and `MerchantFrame` (56 entries). I narrowed the wording (see below).
9. **Midnight rules** (12.0.0 notes). Secret anchors close anchor and position APIs to tainted code and spread to frames anchored to the object. `IsAnchoringSecret` is named. Addon comms are blocked only during an active keystone, PvP match or encounter, relaxed from all instances. The Blizzard article lists the allowed customizations and native replacements as described.
10. **ElvUI on Forever.** The tukui.org API reports version 16.04 (2026-12-02) with patch 1.60.1 (Forever) among its targets. The tukui.org page lists Retail, Forever, Classic, Anniversary and Titan Reforged. Its licence text says modifications are for private use only and folder names must not change. A French guide (playnews.gg, via search) confirms that 16.00, released 13 October, was the first version with Forever support. Search snippets confirm that gamewave.fr claimed on 2026-10-26 that ElvUI does not work on Forever.
11. **ElvUI notice and Midnight cuts.** `AGENTS.md` is a usage notice that forbids using repository content as AI input or reference without written permission. I read only that notice from the repository. The 15.00 cuts (Style Filters removed, Cutaway removed on Retail, aura filtering severely limited) are confirmed by JudgeHype's repost of the changelog and by Wowhead.
12. **LibEditMode.** Its TOC lists `120107, 120200, 16001, 20506, 50504`. Its README's known limitations match the draft (positions stored by the AddOn, no anchoring on snap, Blizzard frames cannot snap to it, inoperable in combat). The licence claim was wrong (see below).
13. **BetterBlizzFrames.** The licence is all rights reserved (Bodify). It has seven TOCs: plain retail (`120107, 120105`), `_Camelot` (`16001`), `_Cata`, `_Mists`, `_TBC`, `_Vanilla` and `_Wrath`. The code folders are `shared/`, `retail/`, `forever/` and `classics/`. There are 48 `hooksecurefunc` occurrences in `forever/BetterBlizzFrames.lua`, and `shared/ImportExport.lua` uses LibSerialize and LibDeflate.
14. **Award.** The CurseForge blog (2026-08-05) names EllesmereUI first place, USD 2,500, in the "WoW Addon Trials".
15. **`loadstring` and DaylightUI.** `loadstring` is listed on the wiki's Lua functions page. For DaylightUI: `## Interface: 16001`, all rights reserved, `EditMode.lua` calls `ConvertStringToLayoutInfo`, and `API.For` and `/dui unlock` appear in `API.md`. That is eight locales (English plus seven translations).

### Corrected

- **Client wording.** "The two clients on the modern engine" became "the 12.x engine and API". Classic clients also run a modern engine.
- **Interface lists.** Not every EllesmereUI TOC carries the same Interface list: ForeverEssentials lists only `16001`.
- **Suffixed TOCs.** There are two `_Camelot.toc` files, not one: ForeverEssentials and SimpleLootCouncil. This applied in the text and in the feature matrix.
- **Unlock Mode "Discard".** It is EllesmereUI closing the session when the layout changes, not a player choice.
- **Restore-and-warn.** It applies to EllesmereUI's own functions (for example `RegisterModule`). `_` fields are only declared internal.
- **LibEditMode licence.** It allows modified or derivative versions under a different name. "Cannot be forked" was too strong; another clause muddies the grant, so ask the author first.
- **Blizzard quote.** The article's wording is "aesthetic customization", not "cosmetic and aesthetic customization".
- **DaylightUI AddOn count.** The checkout has 15 TOCs (core plus 14 modules), not 12.
- **Panel manager.** It re-anchors only shown panels in its left, center, right and double-wide slots, and a center panel can opt out with `centerFrameSkipAnchoring`. It does not re-anchor every registered frame at all times. The verdict is unchanged.
- **Secret-argument example.** `SetTexture` was a poor example: Forever's docs mark it as accepting secret arguments from addon code, and per the 12.0.0 notes only secret strings are refused. I replaced it with `SetPoint` and `SetSize`, which Forever's docs mark as refusing them.

No feasibility verdict changed. The corrections sharpen the reasons for "Move any and all windows" and "Style everything", and they loosen the LibEditMode fork constraint, which feeds the Edit Mode decision in the open questions.

### Still unverified

- **ElvUI repository details.** The TOC Interface line, the first `Game/Forever` commit date, the `Toolkit.lua` metatable injection, the `Distributor.lua` `!E2!` format, the 15.x and 16.00 rows beyond what the news reposts show, and the LibElvUIPlugin details all rest on the first pass. I did not re-read the ElvUI repository because of its AI-use notice. The tukui.org patch list does not show a 3.x (Titan) build, although the page lists "Titan Reforged".
- **The `debug` library.** Whether WoW exposes `debug.getupvalue` or other `debug` functions to addons. Neither the API docs nor the wiki list them, and the only local uses are in DaylightUI's offline tests.
- **Specializations on Forever.** Whether Forever really reports one specialization per class. EllesmereUI's comment exists in `EllesmereUI_Profiles.lua`, but I did not check it in game.
- **Secret anchors in play.** Which Forever frames have secret anchors in normal play.
- **Panel manager escape routes.** Whether taking a frame out of `UIPanelWindows` from addon code taints `ShowUIPanel`.
- **Lower-stakes details.** The Wowhead award article's date, ToxiUI's minimum ElvUI version, the EllesmereUI standalone editions, BetterBlizzFrames' download count, and its reliance on Edit Mode for placement.
