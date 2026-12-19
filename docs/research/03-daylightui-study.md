# DaylightUI study: what it provides and how it is built

Status: complete (2026-12-17).

Subject: the local DaylightUI 3.0.1 checkout at `~/Developer/Game Mods/DaylightUI` (branch `main`, head commit `aff29391`, "Take the 3.0.1 snapshot for the move check"). DaylightUI is **source-available, not open source** (its `LICENSE` reserves all rights and forbids reusing its code, art or layouts in another AddOn or project). This document describes what it does and the principles behind it in my own words; it contains no DaylightUI code, art or color values.

How claims are labelled: "verified in source" means I read the named file in that checkout; "verified with `tools/api.lua`" means DaylightUI's lookup tool reported it from Blizzard's API documentation for the Forever client; "from memory" or "unverified" means exactly that. Counts come from `grep` and `wc` on the checkout and are approximate.

## Summary

- **What it is:** a full UI suite for WoW: Forever, released as one core AddOn plus 14 module AddOns in one zip with one version. The core holds the framework (look engine, motion, fades, movers, Edit Mode layouts, settings, profiles, plugin API) **and** ten replacement windows; the modules cover unit frames, action bars and a Cooldown Manager, nameplates, buffs, chat, bags, tooltips, quests, skins, the Auction House, procs and quality-of-life tweaks (section 1).
- **Why it looks good:** one style layer is the only source of look; text colored by role (warm tones, never neutral gray), one accent, one font, a five-step type scale, physical-pixel borders, soft shadows, gradient bars and three motion speeds with a global off switch. All of this is reproducible as **principles** in VaultComponentsLib's design tokens, with original art (section 2).
- **What it does well technically:** keyed after-combat and after-restriction queues, secret-safe display through the client's own math, failure isolation with named errors, sparse settings with migrations and a "nobody's setup moves" test, profile strings that never run code, a versioned plugin facade with event replay, paint ownership claims and temporary holds, and a fake game client whose API surface and secret values are generated from Blizzard's docs (sections 3 to 5, 8).
- **Where it falls short:** privacy only by convention (at least 19 of 25 ecosystem AddOns use internals; corrected in verification, was 18), an incomplete public widget set (most pieces became public only in API 1.18, and dialogs, tooltips, sliders and color pickers still are not), no plugin families, no support for running without the host (8 of the 25 ecosystem AddOns list DaylightUI only as optional and bring their own fallback; one author re-implemented part of the host; corrected in verification), an API of about 200 calls grown release by release, lockstep releases, and a changelog dominated by blocked-action, Edit Mode and stutter fixes caused mostly by replacing Blizzard windows (sections 6, 7, 9).
- **Main lessons for VaultUI:** independent packaging per AddOn; make VaultComponentsLib the public widget and token set that DaylightUI never published, with a theme-provider model for optional styling; keep internals in unshared namespaces and publish a curated, versioned facade with named extension points and first-class plugin families; restyle and move Blizzard windows before replacing any; build the test harness early (section 10).
- **Term corrections:** "props" is an options table, an "action" that casts or targets must be a secure button attribute (not a function, and never "raw Lua"), "hooks" in WoW means post-hooks on existing functions, and Lua has no "private" keyword, only locals (section 11).

## 1. Feature inventory

How to read this section: "verified in source" means I read the named file in the local checkout (file header comments and, where needed, the code). Feature descriptions are my own paraphrase of those headers and of each `.toc` file's `Notes` line.

### 1.1 Shape of the suite

DaylightUI ships as **one core AddOn plus 14 module AddOns** in one repository and one release zip (verified in source: `DaylightUI.toc`, `.pkgmeta` `move-folders`). Every module `.toc` declares `## Dependencies: DaylightUI`, so the core always loads first. A player can switch any module off in the game's AddOns list and keep the rest.

Web analogy: think of a monorepo where `core` is a framework package and every `DaylightUI_*` folder is a feature package that imports it. Unlike npm, WoW has no bundler: the `.toc` file is the manifest **and** the ordered list of `<script>` tags.

Size, counted with `wc -l` (verified): about 52,000 lines of Lua in the core's root files, 15,400 in `Options/`, 49,000 in the core's window folders (`Windows/`, `Character/`, `Npc/` and the rest), about 188,000 across the 14 module folders, 55,000 in `Locales/` (English plus 7 translations), and 279,000 in the tracked test files (431,000 with Blizzard's own UI code that the tests download). This is a very large codebase for one main author: 142 releases from 0.5.1 (30 September 2026) to 3.0.1 (16 December 2026), about two a day (dates from `PatchNotes.lua`), and 2,535 commits since the public repository was imported on 12 November 2026.

### 1.2 The core AddOn (`DaylightUI`)

The core is not just a library. It holds the shared framework **and** a large set of player-facing features.

| Area | What it does for the player | Where (verified in source) |
|---|---|---|
| Look engine | One look on every frame: shells (shadow, rounded border, warm band, background), gradient bars, fonts, accent color, text colors | `Style.lua`, `ShellGlow.lua`, `Palette.lua`, `Gradients.lua`, `Pixel.lua` |
| Motion | Windows glide in and out, numbers count up, things ease instead of popping; one switch turns all motion off | `Motion.lua`, `Windows/Feel.lua` |
| Living bars | Animated fills on health, power and cast bars (named styles such as Flow, Tide, Comet, Embers, pixel-art styles) | `BarFx*.lua` |
| Fade engine | Any area can fade out of combat, on mouseover, after a delay, in groups, "float" (show only on change) | `Fade.lua`, `FadeUpgrade.lua` |
| Unlock mode (movers) | `/dui unlock`: drag any DaylightUI frame, grid snap, magnets to other frames, wheel to resize one piece, reset per piece, a narrower "play area" on ultrawide screens | `Movers.lua` |
| Game pop-up movers | Handles for the game's own loot rolls, alerts, toasts, capture bars | `GameMovers.lua` |
| Edit Mode integration | Writes a per-profile Edit Mode layout for frames the game positions itself | `EditMode.lua`, `EditModeBase.lua` |
| Test mode | `/dui test`: every frame shows sample units (a 40-player raid on request), with a box to hide sample parts | `Core.lua`, `TestBox.lua` |
| Options window | A searchable, data-driven settings window with a rail of groups, card columns, live sample previews | `Options/` |
| Setup guide, tour, welcome | First-run installer (quick setup or a guided tour), "this or that" look picker, a guided tour that spotlights parts of the UI, a "what's new" page | `Installer*.lua`, `Tour.lua`, `Welcome.lua` |
| Profiles | Profiles per character or per talent spec, import and export as text, ready-made setups ("DPS/Tank", "Daylight Special", controller), profile packs from plugins | `Profiles.lua`, `DB.lua`, `Special.lua` |
| Replacement windows | Its own Character, NPC (gossip, quests, vendor, trainer), Spellbook and talents, Inspect, Professions, Group Finder, Mail, Social, Guild and Legacy windows, each swappable back to the game's | `Character/`, `Npc/`, `Book/`, `Inspect/`, `Craft/`, `Lfg/`, `Mail/`, `Social/`, `Guild/`, `Legacy/`, `Windows/` |
| Scrolling combat text | Its own combat text feed and low health and mana warnings | `CombatText/` |
| Damage numbers | Restyles the game's own floating damage numbers (font, spread) | `DamageText.lua`, `GameFonts.lua` |
| Game fonts | Optionally puts the chosen font on the game's own text | `GameFonts.lua` |
| Soft sounds | Quiet custom UI sounds replace the game's for windows, menus and toggles | `Sound.lua` |
| Controller support | The whole UI, including its own windows, works on a gamepad | `Pad.lua`, `PadInvite.lua` |
| Shared game logic | Health text and colors, threat, interrupt readiness, DoT tracking, weapon enchants, private aura anchors, item stats parsing | `Health.lua`, `Threat.lua`, `Interrupt.lua`, `Dots.lua`, `Weapons.lua`, `PrivateAuras.lua`, `ItemStats.lua` |
| Alts | Gold, bags and bank of other characters on the account | `Alts.lua` |
| Clash detection | At login, lists parts where another addon does the same job (Platynator vs nameplates, Baganator vs bags) and lets the player keep one | `Clashes.lua` |
| Third-party bridges | Steps aside for Questie's tracker, PrettyTooltip, OpenMap; reads Total RP 3 names | `QuestieAside.lua`, `PrettyAside.lua`, `OpenMap.lua`, `Core.lua` |
| Diagnostics | `/dui bug` (copyable report), `/dui taint`, `/dui platecheck` and `/dui platefix`, `/dui worldtest`, a watchdog for other addons undoing its work | `BugReport.lua`, `Taint.lua`, `PlateReport.lua`, `WorldWatch.lua`, `Watchdog.lua` |
| Community | Patch notes page, supporters page, an update notice learned from other players' copies over hidden addon messages | `PatchNotes*.lua`, `Donators.lua`, `Core.lua` |
| Plugin host | The public API, plugin registration, the Plugins page | `API.lua`, `Plugins.lua` |

### 1.3 The module AddOns

| AddOn | What it does for the player (from its `.toc` Notes and file headers) |
|---|---|
| `DaylightUI_UnitFrames` | Player, target, target of target, pet, focus, party, raid (10/20/40), arena and party-pet frames; cast bars, swing timers, combo points, druid form bars, a personal resource display, click-casting with its own binder, aura lists, frame styles ("Daylight", "Ribbon", plugins' own), 2D/3D/icon portraits with class icon galleries |
| `DaylightUI_ActionBars` | Action bars (centred layout with fading side grids), stance, pet, totem bars, keybinding, controller bars and HUD, and a full **Cooldown Manager** with its own layout editor (`/cdm`), groups that attach to frames, glows, import and export |
| `DaylightUI_Nameplates` | Enemy and friendly nameplates: bars, cast bars with interruptible highlights, your debuffs, crowd control, quest marks, combo points, threat colors |
| `DaylightUI_Buffs` | Your buffs sorted into color-coded categories you define, debuffs edged by dispel type, a "missing buffs" reminder row |
| `DaylightUI_InfoPanel` | Top-right panel: XP bar with "XP orbs" that fly from the source into the bar, a damage meter (reads the game's own `C_DamageMeter`), threat meter, death log, square minimap, data texts and a bottom data bar, LibDataBroker support |
| `DaylightUI_Quests` | Quest tracker and journal with item buttons, navigation arrow, routes, gather nodes, quest-giver tips, voice-over hooks (Spoken), Questie bridge |
| `DaylightUI_Chat` | Chat in the DaylightUI look, or a chat window of its own: conversations in a side list, whispers per person, floating mode, history, copy, clickable web links |
| `DaylightUI_Bags` | All bags in one window (profession bag and keyring too), categories, junk, search, sort, bank, alts' bag viewer, currencies |
| `DaylightUI_Tooltip` | Two tooltip looks: "Rich" cards drawn over the game's tooltip, or "Simple" (the game's tooltip restyled) |
| `DaylightUI_Skins` | Restyles the game's other windows and the world map (map reveal, pins, scaling, moving), loot roll cards, and other addons' windows (Ace3, Questie, DBM, BigWigs, Hekili, Bagnon, Baganator and more) |
| `DaylightUI_AuctionHouse` | Search, buy, sell and cancel in one window, prices on item tooltips, disenchant values; its own saved variable `DaylightUIAuctionDB` |
| `DaylightUI_Procs` | "Proc alerts": a painted flare around your character when a proc is ready (12 designs, 6 animations) |
| `DaylightUI_QoL` | Fast loot, auto "DELETE" text, Train All, auto accept and turn in, skip gossip and cinematics, hide tutorials, AFK screen, max camera, quiet error spam, restyled error text, flight timer, loot feed, level-up and reputation banners, zone title, campfire scene, a "last light" death scene, right-click fishing, cursor ring, battleground timers |
| `DaylightUI_Languages` | Load-on-demand: loads all translations when a player picks a language other than the client's |

Observation (my judgement): the feature surface is closer to ElvUI plus a dozen standalone addons than to a "skin". The README's stated vision ("simple, smooth and immersive") is enforced on **looks** much more strictly than on **scope**.

## 2. Visual language

This section describes principles, not values. Numbers quoted here appear in DaylightUI's **public** `API.md` (the text sizes and the three motion speeds) and are design facts rather than code.

### 2.1 Principles (stated by the project itself)

From `README.md` and `CONTRIBUTING.md` (verified in source), summarised:

- **One look across everything.** Modules never choose textures or colors; they ask the style layer for a shell, a bar, a text or a color, so one change repaints everything (`Style.lua` header).
- **Calm text.** Values white, sentences soft white, labels a warm tan, unavailable items a dim warm tone. Color is reserved for the one or two words a glance needs. Plain neutral gray is banned.
- **Things move, softly.** Anything that appears, leaves, resizes or fills eases there. Only three speeds exist in the whole UI (fast, normal, slow: 0.12 s, 0.2 s, 0.4 s per `API.md`), with an ease-out curve. A single switch turns all motion off.
- **Fight information never waits.** Animation is decoration; health, casts, cooldowns and threat show at once.
- **No cost when idle.** The README's rule is that nothing **new** runs every frame while nothing is happening (enforced by a test, see section 5). Some per-frame work does remain while idle: `tests/test_lag.lua` keeps an allow-list of about ten files with idle `OnUpdate` drivers, each with a reason (parked-window polling, range checks, hover), and caps the idle work at a budget of Lua instructions per frame (corrected in verification: the earlier text said nothing runs at all).
- **Good defaults.** Many players never open the options.

### 2.2 Palette and color roles

- **Dark, warm-neutral surfaces.** Backgrounds are a very dark, slightly cool gray at roughly 85% opacity, so the game world shows faintly through. Borders are near-black. The "heavy" border adds an inner warm brown band with a lighter top line, which reads like a bevelled metal or leather rim (verified in `Style.lua`).
- **Text by meaning, not by hue.** A fixed set of roles (title, value, text, label, off, good, warn, bad, damage, money) is the only source of text color (`Style.INK`). All roles are warm-tinted; none is a neutral gray. Web analogy: CSS custom properties named by purpose (`--text-muted`) rather than by color (`--gray-500`).
- **One accent, read at paint time.** Everything that highlights asks for the player's accent: Daylight's warm gray, the Daylight gradient (the logo's blue-purple-pink-orange sweep), the class color, the class gradient, or a custom one- to five-stop gradient. Code never caches the accent, so a change repaints everything.
- **Softened game colors.** Class, reaction and power colors are pulled toward their own luminance gray and dimmed slightly, so they look muted rather than pastel or neon (`Style.Soften`).
- **A palette registry for themes.** Every built-in color table registers under a role id; a theme overwrites the values inside those same tables, so every file holding a reference sees the change without re-reading (`Palette.lua`). This is the equivalent of swapping CSS variables at `:root`.

### 2.3 Gradients

- Bars are gradients by default (since 0.5.2, per `CHANGELOG.md`). Each kind of bar (a class, a reaction, a power type) has a hand-picked pair: a deep shade and a light one (`Gradients.lua`). Players can edit pairs and pick whole palettes of pairs.
- A two-color blend from blue straight to orange passes through gray, so the brand gradient is stored as a multi-stop image and shapes stop their blend at the pink. A thin line or a word takes the gradient's middle color instead of the whole sweep (`Style.lua` comments). Lesson: interpolate gradients through a perceptually sensible path, not plain RGB.
- Text can be colored letter by letter along the gradient (used for the addon's name in chat).

### 2.4 Shells, borders, glows

- A **shell** is a separate child frame one level below the content frame, holding a soft drop shadow (nine-slice style pieces with rounded corners), a rounded outline, the optional warm band and bevel, and the background. It is laid out again after a resize and on every look change (`Style.Shell`, `Style.LayoutShell`).
- **Pixel-perfect borders.** Border, corner and shadow sizes are in physical screen pixels, converted to UI units per frame, so borders stay crisp at any UI scale and on 4K screens (`Pixel.lua`).
- **Angled bar ends.** Each end of a bar can be straight or slanted either way. Slants are done with texture masks picked by drawn size so the cut stays about one pixel soft at any bar size (`Style.lua`).
- **Border glow.** Optional "soft" or "neon" glows light the border and replace the shadow with a halo, per part or globally (`ShellGlow.lua`).
- **Animated glows** around main buttons, target nameplates and Cooldown Manager icons: five styles (circling, comet, breathing, twinkle, shine) built from three primitives (a light, a trail, an edge strip) that plugins can recombine (`API.md` "Glow styles").
- Icons are cropped about 8% on each side to remove Blizzard's baked-in rim.

### 2.5 Typography and spacing

- **One font everywhere**, chosen by the player from bundled free fonts (Expressway by default, also PT Sans Narrow, Barlow Condensed, Inter, Atkinson Hyperlegible and others) or any LibSharedMedia font. Each font declares whether it covers Cyrillic and which font stands in if not (`Style.lua`).
- **A five-step type scale** named by purpose: tiny, small, body, head, title (10, 12, 13, 15 and 18 per `API.md`). Code picks a role, never a number.
- Text has an outline and a small soft drop shadow by default.
- Options cards flow into as many columns as fit, with a minimum and maximum column width so a label and its control stay close enough to read across (`Options/Widgets.lua` header).

### 2.6 Motion vocabulary

- One shared ticker drives every tween and switches itself off when nothing moves (`Motion.lua`).
- Window motion: windows fade and rise in, their contents lift in one after another, and they sink slightly as they fade out; a new move starts from wherever the last one stopped (`Windows/Feel.lua`). Windows are moved by hand with `SetAlpha` and `SetPoint` rather than animation groups, because an alpha animation on a parent left 3D models transparent and translation animations step in whole pixels (as the file explains).
- A new window keeps its place and open windows **slide aside** to make room, then slide back (`Windows/Room.lua`).
- Micro-interactions: hover traces an accent line round a button's edge; tabs get an underline that grows from the middle; a press "bumps"; numbers roll like an odometer; an interrupt "kicks" a cast bar with one of seven break effects (blade, shatter, snap, burn out, rewind, shock, fizzle).
- Living bar fills run on the client's animation groups and flipbooks, so no Lua runs while a bar sits still, and nothing reads the bar's (possibly secret) value (`BarFx.lua`).
- Immersive set pieces: an AFK screen, a campfire scene, a death scene, level-up and reputation banners, XP orbs.

### 2.7 What makes it look good (my synthesis)

1. **Restraint plus consistency**: few colors, all warm, used by role; one font; one radius and border system; one rhythm of three speeds.
2. **Detail at the pixel level**: physical-pixel borders, crisp masks, cropped icons, shadows tuned per corner radius.
3. **Depth without clutter**: translucent dark surfaces, soft shadows, a subtle bevel, light used as accent (glows, traced edges) instead of heavy art.
4. **Motion as feedback**, never as delay.
5. **Everything themable through the same pipes**: because every pixel goes through `Style`, a theme or plugin can restyle the whole UI from one place.

These are all achievable in VaultUI with original art and code. None of them depends on DaylightUI's assets.

## 3. Architecture

### 3.1 Load order

WoW loads AddOns in dependency order, and inside one AddOn it runs files in the order the `.toc` lists them (verified in `DaylightUI.toc`). DaylightUI's core order is deliberate: each layer only uses layers above it.

```text
Libs (LibStub, CallbackHandler-1.0, LibSharedMedia-3.0)
Locales/Locales.lua, then only the client's language file
Core.lua        namespace, events, callbacks, error reporting, combat queues, module registry, settings access
DB.lua          saved variables, defaults, profiles, migrations
Pixel.lua, Style.lua, ShellGlow.lua, Palette.lua     the look
shared game logic (Health, Threat, Interrupt, Dots, Weapons, PrivateAuras...)
Taint.lua, Watchdog.lua, BugReport.lua ...           diagnostics
Gradients.lua, BarFx*.lua                            bars
Movers.lua, Fade.lua, EditMode.lua, GameMovers.lua   placement and visibility
Options/*.lua, Installer*.lua, Profiles.lua          settings UI
Plugins.lua, API.lua                                 plugin host and public API
Windows/*.lua                                        the window kit
Character/, Npc/, Book/, Inspect/, Craft/, Lfg/, Mail/, Social/, Guild/, Legacy/   embedded window modules
```

Then each `DaylightUI_*` AddOn loads after the core (its `.toc` lists `Dependencies: DaylightUI`), each ending in a `Module.lua` that registers it.

Notable details:

- Translations: the core `.toc` loads only the client's own language file, using per-file `.toc` load conditions (`[AllowLoadTextLocale ruRU]` and so on). A separate load-on-demand AddOn loads all of them when a player picks another language. This saves memory on every client (verified in `DaylightUI.toc` and `DaylightUI_Languages.toc`; warcraft.wiki.gg's TOC format page documents `AllowLoadTextLocale` as an inline directive that limits a file to the listed client text locales, the values `GetLocale` returns; checked in verification).
- **Completeness check**: the core keeps a list of the "parts" each file defines (`DUI.CORE_PARTS`), and each module lists its own (`parts = {...}`). At login a missing part (a file lost in a half-finished update) produces one chat line and keeps that module off, instead of hundreds of errors (verified in `Core.lua`). A test keeps the lists in sync.

### 3.2 Namespaces and globals

- Every AddOn file receives two values from the client: the AddOn's folder name and a **private table shared by that AddOn's files** (`local ADDON_NAME, ns = ...`). Web analogy: a module scope shared by one package's files only. DaylightUI publishes its core table as the global `DaylightUI` (verified in `Core.lua`), and each module keeps its own private `ns`, handed to the core at registration so `DaylightUI:GetModule(name).ns` reaches it.
- Consequence: **everything is reachable from the global**. The project says its internal reporter table is "internal by promise, not by being hidden" (`API.lua` header). Lua has no `private` keyword; real privacy only comes from file-local variables (closures) that are never stored on a reachable table.

### 3.3 Modules and lifecycle

A module is a plain table passed to `DaylightUI:RegisterModule(name, def)` (verified in `Core.lua` and every `Module.lua`). Its fields: `ns`, `parts`, `label`, `order`, `defaults`, `options` (pages as data), and lifecycle callbacks `OnEnable(mod, db)`, `OnStyleChanged(mod)`, `OnSettingChanged(mod, path, value)` or the batched `OnSettingsChanged(mod, paths)`.

The lifecycle, in order:

1. `ADDON_LOADED` for the core: build the saved-variables table, apply the theme palette, pick the language and the font.
2. `PLAYER_LOGIN`: pick this character's profile (the talent spec is known only now), run migrations, check missing parts, then **enable each module inside its own protected call** so one failing module cannot stop the rest. Enabling merges defaults into the module's settings, registers its option pages, applies values plugins hold, then calls `OnEnable`.
3. A module (or plugin module) registering after login is enabled at once.
4. `PLAYER_LOGOUT`, registered to run **last**: strip every value equal to its default, so saved files hold only real changes.

Rule enforced by review: never read settings while a file loads; they exist only after login (`CONTRIBUTING.md`).

### 3.4 Events and internal messaging

- One hidden frame receives all client events and fans them out to handlers (`DUI.RegisterEvent`), with an option to run a handler last. Registering an event the client does not have returns `false` instead of erroring (verified in `Core.lua`). Web analogy: a single `addEventListener` dispatcher.
- Unit events use the client's own filtering for one or two units (`RegisterUnitEvent`), so events for 40 raid members never reach Lua unless asked.
- An internal publish-subscribe channel (`DUI.On` / `DUI.Fire`) connects core files and modules: `Login`, `StyleChanged`, `SettingChanged`, `TestModeChanged` and others.
- `DUI.Soon(fn)` coalesces a burst of calls into one run on the next frame (like debouncing to `requestAnimationFrame`).

### 3.5 Saved variables and profiles

- One account-wide saved variable, `DaylightUIDB`, holds everything; the Auction House module has its own (`DaylightUIAuctionDB`) for price data (verified in the `.toc` files).
- Inside it: named **profiles**, each holding `general` settings, every module's settings, and frame positions; plus per-character records saying which profile that character uses, optionally one per talent spec, and a separate profile while the controller UI is on (verified in `DB.lua`).
- Settings are addressed as `scope` plus a **dotted path** (`"UnitFrames"`, `"raid.width"`); paths are split once and cached because the fade engine reads them many times a second.
- Defaults are merged in at load and stripped at logout. A character that never finished setup runs on an unsaved stand-in profile, which becomes real on the first change.
- Characters are keyed "First Last-Realm": on WoW: Forever the second value of `UnitFullName` is a **surname**, not a realm (verified in `DB.lua` and `Core.lua` comments; a Forever-specific detail worth remembering). Blizzard's API docs still name that return `unitServer` (`tools/api.lua UnitFullName`), so the surname reading rests on DaylightUI's in-game observation (added in verification).
- **Migrations accumulate**: `DB.lua` holds a long series of one-shot upgrade functions (gradients by default, bar ends split, buff scales moved, name styles, and many "keep the old value for existing profiles" steps). Modules register their own upgrades too.
- Profiles are exported as text: a prefix, then the profile serialized with the client's own **CBOR** encoder, compressed and Base64-encoded through `C_EncodingUtil`, with size and depth limits on import, so reading a shared string never runs code (verified in `Profiles.lua`; `C_EncodingUtil.SerializeCBOR` verified with `tools/api.lua`). Shared profiles leave out learned data and screen-specific window positions, and positions are refitted to another screen's aspect ratio on import.
- Changing profile takes a reload, which keeps the code simple: everything rebuilds from one state.

### 3.6 Settings changes and repainting

- `DUI:Set(scope, path, value)` writes the value, turns the stand-in profile real, then notifies (verified in `Core.lua`):
  - a `general` change asks for a **full repaint**, coalesced to at most once per frame, delayed while a slider is held, and run after combat;
  - a module change calls that module's `OnSettingChanged` through the after-combat queue, throttled to every 0.1 s while a slider is held;
  - `DUI.Batch(fn)` groups many writes so each module hears once.
- The repaint order is fixed: palette, core pieces, then each module's `OnStyleChanged`, then the public `StyleChanged` event.

Web analogy: a tiny state store with change subscriptions, batched updates and render coalescing, but hand-written.

### 3.7 Options framework

- Pages are **plain data**: `{ id, label, groups = { cards with items } }`, with item types `toggle`, `slider`, `dropdown`, `button`, `text`, `color`, `gradient`, and `custom` (you draw the row) (verified in `Options/Registry.lua`). Items can carry `desc`, `disabled(get)`, `hidden(get)`, `reload`, `restart`, `since` (a NEW tag), search words, and jumps to other settings.
- The window draws whatever is registered: a rail of groups, card columns, tabs, a live **sample strip** above frame pages, search across every setting, per-row reset arrows.
- Every control comes from one widget file (`Options/Widgets.lua`, about 7,500 lines): buttons, tabs, switches, sliders, inputs, menus, scroll bars, color picker, chips, tiles. Using the game's templates or hand-building a control is forbidden by the contribution rules.

Web analogy: a JSON-schema-driven settings form (like `react-jsonschema-form`) with a custom component library.

### 3.8 Window kit

A small framework for full windows (verified in `Windows/*.lua` headers): a base window with shell, header, optional round portrait and pages (`Frame.lua`); content as a pooled, scrolling stack of blocks with a button footer (`Parts.lua`); motion (`Feel.lua`); windows sliding aside for each other (`Room.lua`); a side panel (`Side.lua`); keyboard shortcuts that pass unused keys to the game (`Keys.lua`); a swap button between DaylightUI's window and the game's (`Swap.lua`); and two techniques that matter for taint (next section): `Follow.lua` and `Cast.lua`.

### 3.9 Movers and Edit Mode

- **Movers** (`Movers.lua`): every movable DaylightUI frame registers under a key. Positions are saved per profile as offsets from the screen centre in UI units, so they survive scale changes. Unlock mode shows a labelled handle per frame with grid snap, magnets (snap to other frames' edges and centres), mouse-wheel scaling per piece, reset, and a settings button that opens the options at that frame's row.
- **Play area**: on very wide screens the player can keep the UI inside a narrower centred area; defaults shift inward, saved offsets keep their meaning.
- **Game pop-ups** (`GameMovers.lua`): loot rolls, alerts, toasts and capture bars get proxy handles. The frame is put back on its saved spot after the game places it (on show, after loading screens, on layout changes), **never by hooking its `SetPoint`**: the game lays some of these out from protected code, and a hook there broke it.
- **Edit Mode** (`EditMode.lua`): frames the game positions itself (action bars, quest tracker and other "Edit Mode systems") cannot be moved by addon code without tainting them. DaylightUI instead writes their positions into an **Edit Mode layout** named after the profile (`DaylightUI - <profile>`) through `C_EditMode.SaveLayouts`, and the game applies it. Writing a layout taints Edit Mode until a reload, so every write asks for a reload (verified in source; the APIs verified with `tools/api.lua`).

### 3.10 Taint, secret values and combat

This is where most of the engineering effort goes. Terms first, for a web developer:

- **Protected (secure) frames and functions**: some frames (unit frames you click to target, action buttons) and functions (casting, targeting) only work when called from Blizzard's own code. During combat ("combat lockdown") addon code may not move, show, hide or resize protected frames.
- **Taint**: the client remembers which code wrote each value. If Blizzard code later reads a value written by an addon, it runs "tainted" and loses permission for protected actions, which shows up as "Interface action failed because of an AddOn" or "blocked" errors, often far from the cause. Web analogy: a value that carries an "untrusted origin" flag, like a CSP violation that only fires later.
- **Secret values** (Midnight-era rules, which Forever uses): in combat and in restricted content (boss encounters, keystones, PvP, some maps) many API returns are opaque. Addon code can pass them to display setters but cannot compare them, do math on them, test them in an `if`, or use them as table keys (verified in `CONTRIBUTING.md` and with `tools/api.lua UnitHealth`, which reports its return as "ALWAYS secret, out of combat too"). Which setters take a secret depends on the widget type, not the method name (corrected in verification, checked with `tools/api.lua`): `FontString:SetText`, `StatusBar:SetValue`, `Region:SetAlpha` and `Region:SetVertexColor` take secrets, but `Button:SetText`, `EditBox:SetText` and `Slider:SetValue` refuse them with an error, and `SetPoint` refuses them everywhere.

What DaylightUI does (all verified in source):

| Problem | DaylightUI's technique |
|---|---|
| Protected frames in combat | `DUI.AfterCombat(fn, key)`: a keyed queue; work runs now out of combat, else at `PLAYER_REGEN_ENABLED`; a later call with the same key replaces the queued one but keeps its place |
| Aura buttons locked under restrictions | `DUI.AfterRestrictions(fn, key)`: the same, but waits until every addon restriction lifts (not just combat) |
| Hooks breaking the game's protected calls | Rule: no `hooksecurefunc(gameFrame, "Method")` on game objects; react to events instead. A source-scanning test enforces it (each exception needs a written reason) |
| Hiding a game frame | Reparent it under a hidden frame, never hook or override its methods; protected frames wait for the end of combat |
| Replacing a game window | "Park" the game's window under a hidden parent so every way of opening it still runs the game's code out of sight; the replacement follows its shown state (`Windows/Follow.lua`). Cost: hidden frames get no show/hide events, so a watcher **polls** the parked windows' state every frame while any window is being followed |
| Click-to-cast inside an insecure window | One secure button on `UIParent`, positioned by coordinates over the hovered row out of combat, so the window itself holds nothing secure and can still open in combat (`Windows/Cast.lua`) |
| Game pop-ups and opened chat boxes | Never open or define the game's static pop-ups or chat box from addon code (taints them); use its own confirm dialogs |
| Secret health and percentages | Let the client do the math: `UnitHealthPercent(unit, usePredicted, curve)` computes the percentage from a unit token (or, given a color curve made with `C_CurveUtil.CreateColorCurve`, the color at that percentage) and returns it as a secret; `AbbreviateNumbers` takes secret numbers. Health text and gradient colors still display (`Health.lua`). The curve's own `Evaluate` refuses secret input, so the curve must be handed to `UnitHealthPercent` rather than fed a secret (corrected in verification with `tools/api.lua`; the earlier text said all three accept secrets) |
| Secret values in its own logic | One choke point `DUI.IsSecret(v)`; formatters return empty text for a secret instead of doing math |
| Bar animations on secret values | Animation layers sit over the fill and wear its masks; nothing reads the value (`BarFx.lua`) |
| Finding taint before a fight | `/dui taint` lists game values DaylightUI wrote, reading keys only (`Taint.lua`) |
| Another addon undoing its work | `Watchdog.lua` re-checks invariants at calm moments (never in combat), fixes silently when possible, and names the culprit addon using the client's record of who wrote a value (`issecurevariable`) |
| Being blocked anyway | Listens to `ADDON_ACTION_BLOCKED` / `ADDON_ACTION_FORBIDDEN` for its own folders and prints one line per cause per session |

### 3.11 Errors and resilience

- `DUI.SafeCall` runs a function in a protected call and sends any error, **with its stack**, to the client's error handler, so BugSack/BugGrabber see it; the same error is reported only the 1st, 10th, 100th and 1,000th time per session, and a short log feeds `/dui bug` (verified in `Core.lua`).
- `SafeCallAs(label, ...)` attributes errors to a plugin by name, and can time plugin calls for `/dui plugintime`.
- Bare `pcall` (which swallows errors) is limited by a test to cases where the client refuses on purpose (a secret, a forbidden frame).

### 3.12 Performance

- Idle cost is treated as a feature: one shared animation driver that stops when nothing moves; a fade engine with a 0.1 s ticker plus a per-frame driver that runs only while something is fading; no idle `OnUpdate` scripts beyond an allow-list of ten files, each with a written reason (parked-window polling, range checks, hover), enforced by a test that also counts Lua instructions per idle frame against a budget (corrected in verification: the earlier text said no idle frame has an `OnUpdate`).
- Coalescing everywhere: repaints at most once per frame, settings batches, slider throttling, client-filtered unit events, and "nobody listening costs one table read" for plugin reports.
- Even so, the changelog shows performance regressions were a constant fight (section 6).

### 3.13 Other notable mechanisms

- **Update notice without internet**: copies announce their version over hidden addon messages to guild and group (once a minute at most), and a player who sees a newer version gets one chat line (verified in `Core.lua`; a common pattern also used by DBM and Details!, as the comment says).
- **Clash detection**: other addons doing the same job are detected and the player chooses which to keep (`Clashes.lua`).
- **Stand-ins for other addons**: DaylightUI steps aside for Questie's tracker, PrettyTooltip and OpenMap by changing their saved settings or checking their state, rather than hooking them.

## 4. Plugin API

Source: `API.md` (2,161 lines, the public contract), `API.lua` and `Plugins.lua` (implementation), all verified in the checkout. Counted with `grep`: about 130 `API.*` functions and 77 methods on the per-plugin handle (the `View` table in `API.lua` that `API.For` copies; corrected in verification, was 73), so roughly **200 public calls**, plus about 100 event and kind names.

### 4.1 Entry points

| Entry point | Role | Web analogy |
|---|---|---|
| `DaylightUI.API` | Static calls: find frames, read settings, draw look-alike widgets, subscribe to events | A framework's exported functions |
| `API.For("MyAddon")` | Returns a **handle** (conventionally `me`) whose calls carry your addon's name: errors are attributed to you, keys you register are namespaced (`plugin.MyAddon.<key>`), and holds can be released | A scoped client, like `createClient({ name })` |
| `DaylightUI:RegisterPlugin(name, spec)` | Declares a plugin: `needs = { major, minor }`, color, icon; title, author and version default to the `.toc` | A `package.json` with `peerDependencies` |
| `DaylightUI:RegisterModule(name, { plugin = name, ... })` | The same module object the core uses, owned by a plugin: defaults, option pages, `OnEnable`; settings stored in DaylightUI's profiles | A plugin registering a route plus its state slice |

### 4.2 The versioning promise

- `API.major` and `API.minor` (currently 1 and 32, verified in `Plugins.lua`). Minor rises when something is added and old calls keep working; major rises only when a promised call changes or goes away.
- A plugin states the version it needs. If DaylightUI is older, or of another major, the plugin **stays off with one chat line instead of an error**.
- Only what `API.md` lists is promised. Everything else (`DaylightUI.Style`, `DaylightUI.Widgets`, any module's `ns`) is reachable and explicitly allowed, but "can break with any update" (`API.md`, "Daylight UI's internals").
- Observation (verified in `API.md` and `CHANGELOG.md` 3.0.1): in 1.30 the behaviour of `AddOptionsGroup` changed under a **minor** bump: cards that older plugins placed on DaylightUI's own pages now land in the plugin's own section. Reasonable for players, but it shows that "minor = additive only" was not strictly kept. There is also no deprecation mechanism (no warnings, no sunset dates); the `needs` sentence in `API.md` that lists what each minor added has grown into one paragraph of about 40 clauses.

### 4.3 Extension mechanisms, from least to most invasive

1. **Look-alike widgets.** `API.Skin` (the shell), `API.Text` (a font string in a type-scale role), `API.Bar`, `API.Button`, `API.MainButton`, `API.Switch`, `API.Input`, `API.Menu`, `API.Tab`, `API.Chip`, `API.IconButton`, `API.Money`, `API.Scroll`, `API.Grip` and more, plus design tokens: `API.Accent()`, `API.Colors()`, `API.Font()`, `API.Speed`, and motion helpers (`API.Fade`, `API.Pop`, `API.SlideIn`, `me.Tween`). Read at call time, so a plugin follows the player's look.
2. **Find frames and hear about them.** Lookups (`API.GetUnitFrame(unit)`, `API.GetNameplate`, `API.GetActionButton`, `API.Frames(kind)`), and frame events `FrameMade`, `FrameUnitChanged`, `FrameRemoved`, `FrameStyled`, each with `(kind, frame, unit, isPreview)`. A listener added late is **told about every frame already made**, which removes a whole class of load-order bugs. Pooled frames (nameplates, list rows) get `Removed` for the old unit before `UnitChanged`.
3. **Attach.** `API.Attach(frame)` returns a plain overlay frame over one of DaylightUI's frames; plugins draw their own pieces there instead of on DaylightUI's internals, which may change.
4. **Paint with ownership.** `me.Paint(kind, fn, { owns = { "fill", "name" } })`: your function runs right after DaylightUI paints each frame of that kind, with the frame's named `parts` and an `info` table. `owns` **claims** pieces: DaylightUI stops coloring and texturing them (it still sizes and places them). The first plugin to claim a piece keeps it; a second gets one chat line; releasing passes the piece to the next claimant or back to DaylightUI. Fight-critical visuals (threat borders, the "can't interrupt" warning, dispel colors) are **never** claimable. About 30 paint kinds exist (unit frames, nameplates, cast bars, action buttons, windows, auras, chat, info panel, tooltip cards, bag slots, auction rows...). Web analogy: CSS cascade with an explicit "this property is mine" lock, or a render prop that runs after the default render.
5. **Content registries.** Add your own: unit frame texts (`me.AddText`), data texts and panels (plus any LibDataBroker object), tooltip lines that render in both tooltip looks (`me.AddTooltipLines`), bag groups, buff categories, buff reminders, aura filters, quest menu rows and title slots, proc alerts, Cooldown Manager watchers, setup-guide steps or a whole installer, option cards and pages, slash sub-commands, test-mode parts, movers, fade areas, skins for other addons' windows (`me.RegisterSkin` with a `Kit` of dressers for the game's templates).
6. **Look registries.** Add choices the player picks: frame styles, shell styles (draw every border in the UI your way), window motions, bar animations, accents, sound sets, glow styles, class icon sets, NPC portrait sets, and **themes** (a bundle of look settings applied once, after asking the player).
7. **Settings.** Read any setting (`API.GetSetting`); add keys to a DaylightUI module (`me.AddDefaults`); show and save DaylightUI's settings in your own window through their options rows, with range checks (`API.SettingRows`, `me.SetSetting`); **hold** a setting temporarily without saving it (`me.Override(scope, path, value)`: one plugin per setting, released on `API.Off`, logout or a player change, and crash-safe because the player's value is restored at next login). `SettingChanged` events say who made the change (`player`, `plugin:<name>`, `hold`).
8. **Stand in.** `me.StandIn("player" | "raid" | "chat" | "xpbar" | ...)`: DaylightUI's piece turns off and the game's stays hidden while your plugin draws it. `me.HideGameFrame(frame)` hides a game frame the safe way (reparenting, waiting for combat to end).
9. **Hooks on internals.** `me.Hook(tbl, "Fn", after)` and `me.Wrap(tbl, "Fn", function(original, ...) end)` on DaylightUI's **own** tables only (the core table, a module's `ns`, or up to four levels inside). Hooking a frame or a game table is refused with a chat line. Several plugins can hook one function; a failing wrap falls back to the original so the frame keeps working.

Everything a handle creates returns a handle for `API.Off(handle)`, which undoes it. Web analogy: every subscription returns an unsubscribe function.

### 4.4 Guard rails for plugins

- **Errors are contained**: every plugin callback runs through `SafeCallAs` under the plugin's name; an error is named once in chat and the rest keeps running.
- **Profiles belong to the player**: a plugin can add a profile but every call that would replace or delete one returns `false` with a reason (`API.md`).
- **Plugin settings stay in the plugin's own section** of the options window (since 1.30).
- **Transparency**: the Plugins page lists each plugin with author, version, an on/off switch, and an automatic one-line summary of what it changes ("Paints cast bars. Adds 1 text. Hooks 2 functions.").
- **Profiling**: `/dui plugintime` measures each plugin's cost for a period.
- **Naming rule, enforced in code**: an AddOn that **requires** DaylightUI must have a `.toc` title ending in "(DaylightUI Plugin)" (also a licence condition). Otherwise DaylightUI refuses it: its calls silently become no-ops (an object whose every field is an empty function) plus one chat line. The `DaylightUI_` folder prefix is reserved. To know **which AddOn is calling**, DaylightUI walks the Lua call stack text (`debugstack`) to find the first AddOn folder that is not its own (verified in `Plugins.lua`). Clever, but it depends on the format of stack strings.
- **Help for AI-written plugins**: `API.md` opens with a prompt to paste into an AI chat (rules about Forever, secret values, API-first, no copying), and `examples/StarterPlugin` is a complete small plugin.

### 4.5 Assessment

Strong points: a stable, versioned facade; event replay for late subscribers; claim-based painting that resolves conflicts between plugins deterministically; temporary holds instead of writes; every registration returns a disposable handle; fight-critical information protected from plugins; failure isolation everywhere.

Weak points (details in section 9): the API grew by accretion (to 1.32 during a release history of 142 versions between 30 September and 16 December 2026, per `PatchNotes.lua`), with per-kind special cases ("claims honored are...") that must be learned one by one; no machine-readable types; identity by stack parsing; and, most importantly, the extension points stop at what the author anticipated, so plugin authors reach into internals constantly (section 7).

## 5. Testing and tooling

All verified in the checkout (`CONTRIBUTING.md`, `tests/`, `tools/`, `.github/workflows/`).

### 5.1 A fake game client in plain LuaJIT

WoW has no official test harness: addon code normally only runs inside the game. DaylightUI built its own.

- `tests/stub.lua` (about 6,000 lines) is a **fake client**: frames, textures, font strings, events, timers, saved variables and enough of the `C_*` APIs for the addon to load and run under plain LuaJIT. Tests arrange game state through it and assert on what was drawn. Web analogy: jsdom plus a mocked browser API, written by hand for WoW.
- **Blizzard's own UI code** runs in the tests: `tools/fetch_blizzard.py` downloads a pinned commit of Gethe/wow-ui-source (branch `forever`) into `tests/blizzard/`, which is gitignored because it is Blizzard's code.
- **The real API surface, generated from Blizzard's docs**: `tests/widget_api.lua` reads Blizzard's API documentation files and makes every real widget method exist as a no-op, while any other capitalized method reads `nil`, so calling a method the client lacks fails in tests as it would in game.
- **Secret values simulated from the docs**: `tests/secret_api.lua` reads the same documentation flags and wraps every faked function the docs mark as secret, so its returns become wrapper objects that error on comparison, arithmetic, concatenation or truthiness while the matching condition (combat, restriction, PvP identity, chat lockdown) holds. Plain Lua cannot trap `== nil` on such a wrapper, so `tests/test_secrets.lua` **scans the source text** for nil comparisons on possibly-secret values instead.
- **Fake worlds**: the `tests/*world.lua` files (`abworld`, `ahworld`, `bookworld`, `charworld`, `craftworld`, `guildworld`, `mailworld`, `npcworld`, `questworld`, `rollworld` and others, 25 in all) each build one scenario: the game's action bars and enough Edit Mode to save layouts, an auction house, a guild roster, a mailbox, a vendor. They are reusable fixtures shared by many test files. Web analogy: MSW handlers plus seeded fixtures per page.
- **A hostile sweep**: `tests/hostile.lua` (run by `test_hostile_bg.lua`, `test_hostile_fight.lua` and two more) turns every module on in a fake 40-player battleground and pulls every lever while the client is at its strictest (between fights in the match, in a fight, in a boss fight), firing every event the frames listen to.

There are 293 `test_*.lua` files. `luajit tests/run.lua --par` runs them in parallel processes (about two minutes per `CONTRIBUTING.md`); `tools/affected.py` picks the tests that cover the files you changed.

### 5.2 Rule-enforcing tests (linters written as tests)

| Test | What it enforces |
|---|---|
| `test_guards.lua` | Scans shipped files for patterns that broke the game before, each rule naming its bug: hooking game objects' methods, `SetScript` on game globals, opening the game's pop-ups or chat box, loading the game's own AddOns, structural changes to the quest tracker, bare `pcall` counts (may only go down), Lua 5.1 "ambiguous syntax" lines that LuaJIT accepts but the client rejects, missing media files, missing "parts" entries. Exceptions live in an allow-list with reasons |
| `test_secrets.lua` | No nil comparisons or truthiness tests on values that may be secret |
| `test_hygiene.lua` | No debug code in shipped files; every control from the widget file; fonts picked in one place; no accidental globals; every player-visible string through the locale table; US spelling; **no neutral gray text** and no typed-in text colors (all from the ink roles or the accent); the tests load what the game loads, in its order |
| `test_lag.lua` | With every module on and idle, counts Lua instructions per frame (so the result is the same on every PC) and fails on any new idle `OnUpdate`, on growth past a budget, or on a ticker faster than 0.1 s |
| `test_release_moves.lua` | Each release records what a returning player has (every setting's value, where frames sit) in `tests/release_data.lua`; the test checks today's code gives that player the same, so **nobody's setup moves on update** unless the change is listed with a reason |

### 5.3 Developer tools

| Tool | Purpose |
|---|---|
| `tools/api.lua <name>` | Prints a function's, event's or widget method's arguments and returns from Blizzard's docs, **whether its values can be secret or it refuses secret arguments**, and where the addon already calls it. Used throughout this research |
| `tools/snap.lua` + `tools/snap.py` | Opens a window in the fake game, lets animations finish, dumps every shown region (anchors, sizes, colors, textures, text) to JSON, then lays it out and **draws a screenshot or a GIF without the game**: visual review in CI-like conditions |
| `tools/settings_check.lua` | Checks a player's saved file against the defaults: wrong value types, orphaned settings, unknown modules |
| `tools/unused.lua` | Finds functions, settings and translations nothing uses |
| `tools/locale.lua` | Lists strings for translators, missing lines per language, drafts vs reviewed |
| `tools/changelog.lua` | Writes `CHANGELOG.md` from `PatchNotes.lua` (one data source for the in-game patch notes page and the store pages) |
| `tools/link_dev.ps1` | Links the repo folders into the game's AddOns folder (Windows junctions) |

### 5.4 CI and release

- Tests run on pull requests only (GitHub Actions, Ubuntu, `apt` LuaJIT); the workflow notes that running on every push "flooded email". The release workflow does **not** run tests ("it took too long"); the whole suite is run locally before tagging.
- Release on a `v*` tag: thank merged contributors, trim the changelog to this version, package with `BigWigsMods/packager` (which uploads to CurseForge, Wago and GitHub), and post to Discord.
- One `.pkgmeta` packages the core and all 14 modules into one zip with one version number.

No type annotations (`---@` LuaLS comments) and no `luacheck` or `stylua` configuration exist in the repo (verified with `grep` and `ls`); the source-scanning tests play the linter's role.

## 6. Recurring themes in CHANGELOG.md

`CHANGELOG.md` has 3,403 lines and 142 version sections, written for players. Rough keyword counts (case-insensitive `grep -c`, so a line can count under several themes): "no longer" 434, "error" 94, mentions of fights and combat 64, "controller" 56, "profile" 53, "reload" 49, lag, freeze or stutter 40, other addons 33, blocked or forbidden 26, vanish or disappear 21, boss, dungeon fight or restricted 19, Edit Mode 11. The themes, with representative paraphrased entries:

1. **Blocked actions and taint, again and again.** Opening the world map or a profession window after using a DaylightUI window gave a blocked-action error; guild invites, friend requests, stance bars, the totem bar, bags after a bank visit, leaving a dungeon group, and controller input were all blocked at some point. Each fix is local; the class of bug never goes away. This is the single most expensive theme.
2. **Edit Mode friction.** Reload prompts on every dungeon entry or boat ride; logins switching the player's own layout back; the setup guide stopping when the layout list was full; frames jumping between the unlock-mode spot and the Edit Mode spot.
3. **Performance regressions.** Stutter on looting, crafting, hovering items, Auction House scans, compare tooltips, nameplate crowds, settings search, color picking, slider drags, druid form changes; "less stuttering all over" became a release headline. Many fixes are "redraw only what changed".
4. **Secret values in restricted content.** "Secret boolean" and "secret number" errors from party frames, right-click menus and skins, mostly in dungeons, battlegrounds or with a controller.
5. **Vanishing things.** Nameplates and speech bubbles that stop drawing until a reload, frames that vanish while dragged in unlock mode. The nameplate case is still open: `CONTRIBUTING.md` documents what was ruled out, and three diagnostic commands exist for it.
6. **Other addons.** Conflicts with Questie, TSM, PrettyTooltip, Platynator, Baganator, Prat and others led to the clash picker, the watchdog, "steps aside" bridges and skins for third-party windows.
7. **Not moving returning players' setups.** Many "existing profiles keep the old value" entries and migrations, plus the release-moves test. Changing a default is treated as a breaking change for players.
8. **Controller (gamepad) support** grew into a major area (3.0's headline).
9. **The plugin API keeps growing** (22 "Plugins:" entries across the releases): new paint kinds, new registries, then a rule change (1.30) moving plugin settings into each plugin's own section.

Interpretation (my judgement): the project moves fast (two releases a day on average) and fixes symptoms quickly, but taint, performance and Edit Mode issues recur because the suite **replaces** many Blizzard windows and touches the game's frames in many places. Every replaced window multiplies the surface for taint.

## 7. The DaylightUI plugin ecosystem (installed addons)

Scanned (read-only) in `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns`: 117 AddOn folders. Sixteen folder names start with `DaylightUI`: fifteen (`DaylightUI` and the 14 `DaylightUI_*` modules) are DaylightUI itself, and `DaylightUIBigDebuffs` is the Big Debuffs plugin listed below (corrected in verification, was "the 15 `DaylightUI*` folders"). The table lists every other AddOn whose `.toc` mentions DaylightUI, from its `Title`, `Notes` and dependency lines (verified by reading each `.toc`). "Internals" means I found direct references to DaylightUI's non-promised tables (`Style`, `Widgets`, `Win`, `Motion`, `Pixel`, `DB`, `Profiles`, `Movers`, `Options`/`OptionsPanel`, or a module's `ns` through `GetModule`) with a simple `grep`; "none found" does not prove none are used (an alias could hide them).

| AddOn | Kind | What it adds | Requires DaylightUI? | Internals |
|---|---|---|---|---|
| Addon Skins (DaylightUI Plugin) (`DaylightAddonSkins`) | Skin pack | Restyles about 35 other addons' windows (Details!, Questie, Pawn, Auctionator, AtlasLoot, BugSack, Total RP 3...) and game windows DaylightUI leaves bare | Yes, plus its Skins module | Yes |
| Daylight Autoloot (DaylightUI Plugin) | Feature | Smart autoloot with skinning overrides, Auction House profit filtering, bag auction markers | Yes | Yes (heavy: Style, Widgets, Options, Motion) |
| Glowey's Essentials (`DaylightEssentials`) | Feature suite | Healer mana, combat timer, pet reminder, taunt and dispel cooldowns at the cursor, enemy players nearby, one-click buffs, range cross, world marker keys | Optional: works alone | Yes |
| Glowey's Fishing (`DaylightFishing`) | Feature | Fishing mode from a data text, pole, sound, bait and one-button cast | Optional | Yes |
| Glowey's Gear (`GloweyGear`) | Feature | Gear scoring per spec, upgrade list from the Auction House, verdicts on tooltips and bag slots | Optional | Yes |
| Keymap (DaylightUI Plugin) | Feature | Visual keyboard and mouse map with live rebinding | Yes | None found |
| Polestar (DaylightUI Plugin) | Bridge | Polestar routes in DaylightUI's colors, tracker switching | Yes, plus Polestar | Yes (DB, AfterCombat, options theme) |
| Profile Backups (DaylightUI Plugin) | Feature | History of DaylightUI profiles to undo bad imports | Yes | Yes (DB, Profiles) |
| ThreatPlates (DaylightUI Plugin) | Look | Threat glows, auras and effects on DaylightUI's nameplates, threat lead numbers | Yes | Yes (Nameplates `ns`, Gradients, Style) |
| Big Debuffs (DaylightUI Plugin) | Feature | Crowd control and aura timers on DaylightUI portraits | Yes, plus UnitFrames | None found |
| Little Tweaks QoL (DaylightUI Plugin) | Tweaks | Extra appearance, layout and convenience options across nine modules | Yes | Yes (module `ns`) |
| EZ-CDM (DaylightUI Plugin) | Editor | Set up the Cooldown Manager by clicking words in plain sentences | Yes | Yes (heavy: Style 40 refs, Widgets 33, Win, Motion) |
| Emotes (DaylightUI Plugin) | Feature | Radial emote wheel | Yes | Yes (Movers, OptionsPanel) |
| Gleamstone: Collection Tracker (DaylightUI Plugin) | Feature | Mounts, pets, toys, titles by zone or dungeon | Yes | None found |
| LFG Filters (DaylightUI Plugin) | Extension | Group Finder filters, compact whispers | Yes | Yes (heavy: the Group Finder module's internals) |
| Mage's Table (DaylightUI Plugin) | Class tool | Mage food, water, gems, portals, buff reminders | Yes | Yes |
| MapWise Daylight Skin (DaylightUI Plugin) | Skin | MapWise's map in DaylightUI's look, its settings in DaylightUI's options | Yes, plus MapWise | Yes |
| Manners Daylight Skin | Skin | Styles the Manners buff prompt | Yes, plus Manners | None found |
| Vaedrin's Pocket Notes (DaylightUI Plugin) | Feature | Notes with tabs and a task list | Yes | Yes (Widgets, DB) |
| Yuki Wheel (DaylightUI Plugin) | Feature | A wheel on one key for consumables, spells, mounts | Yes | None found in the listed tables (it does read the unpromised `DaylightUI.LOCALE` string; added in verification) |
| Boss Ledger (DaylightUI Plugin) | Feature | Dungeon objectives | Optional | Yes (Style, Skins and Quests modules) |
| Bag Steward | Feature | Discard advice, AH, vendor and disenchant review | Optional | Yes (Bags module) |
| Channel Bar | Feature | Chat channel quick bar, emote picker | Optional | Yes (Widgets, Style, Pixel, Options) |
| Tessera | Data bar | Mosaic information blocks; integrates with several UI suites | Optional | None found: only the promised `API.Skin`, `API.Font` and `API.Accent`, plus DaylightUI's global frame names (corrected in verification, was "Unclear") |
| Polestar Tracker Dock | Bridge | Polestar in the quest tracker (DaylightUI, EllesmereUI or FlareUI) | Optional | Yes (the Quests module's `ns` through `GetModule`, `Style`; corrected in verification, was "Not checked") |

Also present: `StandardUI_Lab`, a symlink to the owner's own drawing-technique test bench (rounded corners, borders, shadows, masked images); it is prior art for VaultComponentsLib, not part of the DaylightUI ecosystem.

What this shows:

1. **Plugin authors build whole products on the host**: collection trackers, gear advisers, editors, class toolkits, skin packs. Many are larger than a "tweak".
2. **At least 19 of the 25 reach into internals** (corrected in verification, was 18), most often to build UI that matches DaylightUI (Style, Widgets, Win, Motion, Pixel). The internal widgets they reach for (`DUI.Widgets.<name>`, usually through a local alias such as `W`) include fonts and text roles, buttons, the confirm dialog `Ask`, tooltip helpers, tabs, links, chips, menus, money boxes, prompts and inputs (corrected in verification: the earlier per-widget counts, menu opener 44, money 31, `Ask` 26, tooltip helpers 37, could not be reproduced with `grep`, literally or through local aliases, and were removed). Some have public equivalents (`API.Menu`, `API.Money`, `API.Tab`, `API.Input`), so authors either wrote their code before those existed or needed more than the public versions offer; others, such as confirm dialogs, prompts, tooltips, sliders, color pickers, text areas and cards, have **no public equivalent** at all (checked: no `API.Ask`, `API.Prompt`, `API.Tooltip`, `API.Slider`, `API.ColorPicker`, `API.TextArea`, `API.Card` in `API.lua`).
3. **Authors want to run with or without the host.** Glowey's four AddOns embed a shared library, `GloweyLib` (about 13,000 lines across 15 files in `DaylightEssentials/Libs/GloweyLib/`; corrected in verification, was 12,500), whose `Host.lua` **re-implements the subset of DaylightUI's API they use** when DaylightUI is absent (settings, events, commands, movers, widgets, looks), and whose `Hub.lua` folds the author's plugins into one options section. That folding relies on undocumented fields that DaylightUI's `RegisterModule` happens to pass through (`section`, `pageOrder`, a page's `hidden` and `onShow`) and on wrapping the options window's search function, as its header comment admits. GloweyLib's own `LICENSE` also reserves all rights, so the same rule applies: learn from it, copy nothing. This is the "nested plugin families" need the owner also hit: the owner's fork has a branch, `feature/plugin-families`, with one commit adding a proper family feature (about 560 lines including tests).
4. **Skins of third-party addons are a major plugin category.** DaylightUI ships some (`DaylightUI_Skins/Packs/Addons/`), a plugin ships 35 more.
5. **Naming and categories work**: the `(DaylightUI Plugin)` suffix and `## Category: DaylightUI Plugins` make the ecosystem easy to spot in the AddOns list.

For VaultComponentsLib this is direct evidence for the BRIEF's idea: **other authors want the host's components as a library they can use with or without the host**, and they will re-implement the host's API if the library is not offered.

## 8. Strengths to emulate

Ideas, not code. Each row says what DaylightUI does well and what the VaultUI equivalent would be.

| # | Strength (verified in the source named in sections 2 to 5) | VaultUI equivalent |
|---|---|---|
| 1 | **One style layer is the only source of look**; modules ask for shells, bars, text roles and colors | VaultComponentsLib owns **design tokens** (color roles, type scale, spacing, radii, motion) and every component reads them at paint time |
| 2 | **Tokens named by purpose**: text roles, five type sizes by role, three motion speeds, one accent | Tailwind-style token scales, but semantic names first (`text-muted`, `motion-fast`), as shadcn/ui does with CSS variables |
| 3 | **A global "motion off" switch** and "fight information never waits" | Make reduced motion a first-class token and a rule in the component contract |
| 4 | **Physical-pixel borders** that stay crisp at any UI scale | A pixel helper in the library from day one |
| 5 | **Idle cost is a tested feature** (instruction-count budget, no idle `OnUpdate` outside a reasoned allow-list, ticker floor; corrected in verification) | Same test in VaultUI's suite; one shared animation driver that stops when idle |
| 6 | **Keyed after-combat and after-restriction queues** | Core utilities in VaultUI (and exposed to plugins) |
| 7 | **Secret-safe display** by letting the client do the math (percent APIs, color curves, number abbreviation) | Components that accept secret values and pass them only to setters; one `IsSecret` choke point |
| 8 | **Failure isolation with attribution**: every module and plugin call protected, errors named, throttled, forwarded to the client's error handler | The error catcher can rely on this; VaultUI should forward errors the same way so they reach it |
| 9 | **Settings as declarative data** with search, reset, NEW tags, live samples | An options schema rendered by VaultComponentsLib components |
| 10 | **Sparse saved data** (defaults stripped), migrations, and a **"nobody's setup moves on update"** test | Adopt all three early; migrations are cheap at version 1 and expensive later |
| 11 | **Profile strings that never execute code** (CBOR, compressed, Base64, with size limits) | Same approach with `C_EncodingUtil`; never `loadstring` an import |
| 12 | **Versioned plugin facade** with per-feature `needs`, scoped handles, disposable registrations | Semantic versioning, scoped handles, every registration returns a dispose function |
| 13 | **Event replay** for late listeners (`FrameMade`) | Every "something was created" event replays existing items to new subscribers |
| 14 | **Claims on paint**: first plugin owns a piece, conflicts reported, fight-critical visuals unclaimable | A conflict-resolution rule for any shared visual |
| 15 | **Temporary holds** (`Override`) that are never saved and are restored after a crash | Plugins change settings through holds by default, not writes |
| 16 | **Transparency**: Plugins page summarizing what each plugin changes, per-plugin timing | Same, plus the error catcher's performance view later |
| 17 | **Fake client built from Blizzard's own docs**, with secret-value simulation, scenario fixtures and a hostile sweep | Build a smaller version early; generate the API surface and secret flags from `Gethe/wow-ui-source` |
| 18 | **Guard tests that encode past bugs** with reasons for every exception | Start a guard list from DaylightUI's documented failure classes (section 6) |
| 19 | **Headless screenshots** from the fake client (`snap`) | A Bun or Python renderer from a JSON dump would let agents review visuals without the game |
| 20 | **API lookup tool** with secret flags (`tools/api.lua`) | A Bun TS version is a high-value agent tool for an agentic-first repo |
| 21 | **AI-ready docs**: a prompt block, rules, a starter plugin | Ship the same for VaultUI's plugin API |
| 22 | **Missing-parts check** after a half update, **clash picker** for duplicate addons, **version notice** over addon messages | Cheap robustness features worth copying as ideas |
| 23 | **Edit Mode layouts** for frames the game positions | The only safe way to move Edit Mode systems; reuse the approach |

## 9. Weaknesses and limitations

1. **Monolith with lockstep releases.** The core holds the framework **and** ten full replacement windows; all 15 folders ship in one zip with one version (verified: `.pkgmeta`, `DaylightUI.toc`). A fix to the mail window ships a new core. VaultUI's BRIEF requires the opposite: independent releases per AddOn.
2. **Replacing Blizzard windows is the main source of bugs.** Most of the changelog's blocked-action entries come from DaylightUI's own Character, Spellbook, Professions, Group Finder, Guild and Social windows or from moving game-managed frames (section 6). The "park and follow" technique works, but it needs per-frame polling and keeps finding new edge cases.
3. **Privacy by convention only.** All internals hang off the global `DaylightUI` table, and `GetModule(name).ns` hands any AddOn a module's private namespace. `API.md` openly allows using internals "at your own risk". Result: at least 19 of 25 ecosystem AddOns depend on internals (section 7; corrected in verification, was 18), so every DaylightUI release can break them, and the author cannot refactor freely.
4. **The public API is not enough to build in DaylightUI's look.** Most look-alike pieces (tabs, links, chips, icon buttons, money boxes, progress bars, scroll bars) only became public in API 1.18 (of 1.32 so far). Confirm dialogs, prompts, tooltips, sliders, color pickers, text areas, cards and option-style pages are internal only. Plugin authors copy the look by calling internals.
5. **No plugin families.** One author with several plugins gets several entries in the options rail. GloweyLib solves it with undocumented module fields and by wrapping the internal search function; the owner wrote a family feature on a fork branch (`feature/plugin-families`, commit `10d864e5`) that is not upstream (verified with `git log`). No pull request from the owner's fork, and none whose title or branch mentions families, appears among the upstream repository's 306 pull requests (checked with GitHub's API on 2026-12-17; added in verification), so it was most likely never submitted.
6. **No host-optional mode.** DaylightUI offers nothing for an AddOn that wants to run without it: a "plugin" in its licence needs DaylightUI to run, and an AddOn that only uses DaylightUI when present must bring its own fallback. Eight of the 25 ecosystem AddOns do that, and GloweyLib re-implements part of DaylightUI's API to run alone (corrected in verification: the earlier text said plugins cannot run without DaylightUI, which the eight optional AddOns contradict). VaultComponentsLib's "optional dependency" goal answers exactly this gap.
7. **API grown by accretion.** About 200 calls and about 30 paint kinds, each with its own parts, info fields and claim rules; 32 minor versions in about 11 weeks; one minor (1.30) changed behaviour; no deprecation warnings; no machine-readable types (no LuaLS annotations); the contract is one 2,161-line prose file.
8. **Extension points stop where the author stopped.** `me.Hook`/`me.Wrap` reach any function on DaylightUI's own tables, which makes every internal function a de-facto API, yet there are no named, stable extension points inside most modules.
9. **Plugin identity by stack parsing.** The caller is found by reading the text of the Lua call stack for an AddOn folder name. It works, but it depends on the stack format and makes identity implicit. A plugin that registers explicitly with a token would be more robust.
10. **Licence-driven gatekeeping in code.** AddOns requiring DaylightUI without the "(DaylightUI Plugin)" title suffix are silently turned into no-ops. Players see one chat line; authors see their AddOn do nothing.
11. **Reloads as the default fix.** Switching profiles, every Edit Mode write and several settings need a reload. Simpler code, worse experience, and frequent reload prompts are a recurring complaint in the changelog.
12. **Unresolved deep bugs.** Vanishing nameplates are still open with diagnostics only (`CONTRIBUTING.md`).
13. **Release discipline traded for speed.** About two releases a day; CI tests only on pull requests and not on release; the full suite is run by hand before tagging.
14. **Windows-centric dev tooling** (`link_dev.ps1`, `py` launcher), awkward for a macOS developer.
15. **One saved variable for everything** except Auction House prices: profiles, positions, learned data and every module's settings share one file. A corrupt or oversized file affects everything (my judgement; not observed in the changelog).
16. **Licence.** All rights reserved (verified in `LICENSE`). It forbids reusing DaylightUI's code, art **or layouts** in another project, so VaultUI must not copy its default frame arrangement either, only general principles. It also says contributions sent upstream give DaylightUI's author a perpetual licence to them, and that plugins must need DaylightUI installed to run. That clause defines what counts as a plugin rather than banning host-optional AddOns: `Plugins.lua` states that AddOns which only use DaylightUI when it is there are not plugins and are not held to the naming rule, and eight installed AddOns work that way (corrected in verification: the earlier text said the clause rules out host-optional plugins; this is a reading of the licence text, not legal advice). The owner's fork branches change DaylightUI's own files, so their code is derivative and should not be moved into VaultUI; the ideas can be re-implemented from scratch.

## 10. Lessons for VaultUI's architecture

Recommendations for the plan and the first ADRs. Each names the DaylightUI evidence behind it.

### 10.1 Repository and releases

- **One folder, one `.toc`, one packaging config and one tag prefix per AddOn** (for example `vaultcomponentslib-v1.2.0`), with a release workflow per AddOn that runs on its own tag prefix. DaylightUI's single `.pkgmeta` and single version are exactly what the BRIEF rules out. BigWigsMods/packager's README documents `-m pkgmeta.yaml` (use a given pkgmeta file) and `-t topdir` (set the checkout's top-level directory), so a per-AddOn config file is supported; how it derives a version from prefixed tags such as `vaultcomponentslib-v1.2.0` is still unverified (corrected in verification: the earlier text left the config-file question open; DaylightUI only shows the single-config use).
- **Run the tests in the release workflow**, not only on pull requests (DaylightUI skips them on release for speed).
- Keep modules **out of the core**: VaultUI's core should be the framework (settings, profiles, movers, plugin host, combat queues); features such as a bag window or a quest tracker should be plugins or modules that can be switched off and released separately, as the BRIEF's "plugin system used internally" already suggests.

### 10.2 VaultComponentsLib is the missing public widget set

DaylightUI's ecosystem shows what happens when the host's widgets are private: authors call internals or re-implement the host (sections 7 and 9). VaultComponentsLib should be designed as the answer:

- **Tokens are public data** (color roles, type roles, spacing, radii, motion speeds, reduced motion), read at paint time.
- **Theme provider model**: the library ships a plain default theme; VaultUI registers itself as the theme provider when present; components made by any AddOn listen to one "theme changed" callback and repaint. This is the BRIEF's optional-dependency behaviour, and GloweyLib's `Host.lua` is evidence that authors want it.
- **Decide embedding vs standalone in an ADR.** A standalone AddOn listed under `## OptionalDeps` gives one copy and one version; an embeddable LibStub-style library (highest version wins, as GloweyLib does) lets other authors ship it inside their AddOn. The two can be combined, but frames created by an older embedded copy cannot be upgraded in place (my judgement, from how LibStub-versioned libraries behave; verify in the plugin-architecture research).
- Components must be **secret-safe** (take values and pass them to display setters only) and **combat-aware** (queue protected changes).

### 10.3 Public API and privacy

- **Keep internals off the global table.** Each AddOn's files share a private namespace table that the client passes only to that AddOn (`local _, ns = ...`). DaylightUI hands this out through `GetModule(name).ns`; VaultUI should never do so. Publish one curated facade table and keep everything else in `ns` or in file-local variables. Lua has no `private` keyword; closures and an unshared namespace are the only privacy (the namespace behaviour is standard WoW AddOn loading, from memory; WoW's Lua is also said to lack the parts of the `debug` library that could read closures, which is unverified here).
- **Make the public API rich enough to build real plugins with it**, or privacy just pushes authors to hacks. Target: every widget the options window uses is public (through VaultComponentsLib).
- **Explicit registration instead of stack parsing**: `VaultUI.RegisterPlugin(addonName, spec)` returns a handle; all calls go through the handle. Use the AddOn name the client passes to the plugin's files (`local addonName = ...`) rather than parsing `debugstack`.
- **Plugin families as a first-class concept**: a plugin can declare a parent (or a family id) and share one options section, one settings namespace prefix and one entry in the plugin list. Both GloweyLib and the owner's fork branch needed this.
- **Named extension points instead of "hook anything".** Expose events ("something happened") and filters or wrappers ("change this value or this behaviour") at deliberate places, each documented and versioned, similar to WordPress actions and filters or Rollup plugin hooks. DaylightUI's `me.Wrap` on any internal function turns every internal into an unversioned API.
- **Semantic versioning with deprecation**: `needs = { major, minor }` is good; add deprecation warnings (one chat or log line naming the plugin and the replacement) and a stated support window before a major bump.
- **Machine-readable API**: LuaLS annotations (`---@class`, `---@param`) on the public facade, with docs generated from them, plus an AI prompt block and a starter plugin as DaylightUI provides.

### 10.4 Customization model

- Prefer **restyling and repositioning Blizzard's windows** over **replacing** them. Each replaced window in DaylightUI became a long tail of blocked-action fixes. Replacement should be a later, opt-in plugin per window, never the default.
- Use **Edit Mode layouts** for game-positioned frames (expect a reload per write), **own movers** for VaultUI's frames, and **re-placing after the game places** for pop-ups; never hook `SetPoint` on game frames.
- Adopt **ownership claims** for shared visuals (first claimant wins, conflict reported, fight-critical pieces never claimable) and **temporary holds** for plugin-driven setting changes.
- Adopt **event replay** for every "frame created" style event.

### 10.5 Combat, taint and secrets

- Core utilities from the first commit: a keyed after-combat queue, an after-restrictions queue, one `IsSecret` choke point, protected-call wrappers that forward errors with stack to the client's error handler (so the error catcher sees them), and a blocked-action listener.
- Codify DaylightUI's documented rules as VaultUI guard tests: no method hooks on game objects, no `SetScript` on game globals, no use of the game's static pop-ups from addon code, no nil comparisons on possibly-secret values. Each rule needs a test and an allow-list with reasons.

### 10.6 Settings and profiles

- Settings schema as data (types, ranges, defaults, visibility rules, search words) that drives both the options window and validation.
- Store only changes, keep a migration registry from version 1, and add a "returning player's setup does not move" snapshot test before the first public release.
- Separate saved variables for large or volatile data (learned data, caches) from settings, so one bad file cannot take everything with it.
- Profile import and export through `C_EncodingUtil` (CBOR, compression, Base64) with size and depth limits; **never** execute imported text.
- Try to make profile switching work without a reload; if not possible, say so in an ADR.

### 10.7 Testing and tooling (fits the owner's Bun stack)

- Lua tests run in a Lua interpreter, not Bun. Use LuaJIT for speed but add a syntax check against real **Lua 5.1** rules (DaylightUI had to add an "ambiguous syntax" guard because LuaJIT accepts code the client rejects).
- Build the **fake client incrementally**: generate the widget method list and the secret-value flags from Blizzard's API documentation in `Gethe/wow-ui-source` (branch `forever`, pinned commit), as DaylightUI does. Do not commit Blizzard's files.
- Bun TypeScript fits around it: an API lookup command (`bun run api UnitHealth`), affected-test selection, changelog generation, a snapshot renderer, and the husky hooks. This also serves the BRIEF's agentic-first goal: agents need fast, local answers about the API and its secret rules.
- Add the idle-cost test and the hostile sweep as soon as the first frames exist.

### 10.8 Scope discipline

DaylightUI grew from a look into a suite replacing most of the game's UI in 11 weeks, and its changelog is dominated by fixes in that expansion. For VaultUI: ship the framework, the component library and a small set of styled, movable areas first; add feature plugins one at a time, each with its own release.

## 11. Terms to correct in BRIEF.md

### 11.1 Corrections

| Owner's term (BRIEF.md) | Proper term in Lua and WoW | Why it matters |
|---|---|---|
| "props" | **Options table** (the table passed to a constructor function, `Button(parent, { size = "sm" })`); in XML, **templates** and **KeyValues**; shared behaviour via **mixins** | Lua has no JSX or props system. A component is a function that creates frames and returns an object; "props" is fine as a project word if the ADR defines it as "fields of the options table" |
| "action" (a function or raw Lua run when the trigger fires) | **Callback** (a function value) for UI behaviour; **secure action attributes** (`type`, `spell`, `item`, `macrotext` on a `SecureActionButtonTemplate` button) for gameplay actions | Casting, using items and targeting are **protected**: addon Lua cannot do them from a callback, only Blizzard's secure templates can, configured out of combat. DaylightUI's click-cast rows use exactly such a secure button (`Windows/Cast.lua`, verified). The library needs two kinds of action: insecure callbacks and secure attribute sets |
| "raw Lua" as an action | **Lua source string compiled with `loadstring`** | `loadstring` exists in the client (DaylightUI uses it to read QuestieDB's text tables, `DaylightUI_Quests/Spots.lua`, verified), but compiling strings runs arbitrary code with your AddOn's rights, cannot be checked or typed, and is an injection risk if strings ever come from profiles or other players. Use functions, or a registry of **named actions** (`action = "openBags"`) that a profile string can safely reference |
| "trigger" | In WoW: a **script handler** (`OnClick`, `OnEnter`, set with `SetScript`/`HookScript`) for input, or an **event** (`RegisterEvent`) for game state. In Base UI, `Trigger` is also the **name of a component part** (the element that opens a popover or menu) | The BRIEF uses it as "the input that fires the action". Pick one meaning in the ADR; using Base UI's meaning (a part) and calling input sources "handlers" or "events" avoids confusion |
| "hooks" (all internal code offers hooks) | In WoW, a **hook** means `hooksecurefunc` (run after an existing function) or `HookScript` (run after a frame's script). What the BRIEF describes are **extension points**: events plus filters or wrappers at chosen places | Hooks on Blizzard's frames are a taint risk (DaylightUI forbids method hooks on game objects); "every function hookable" makes every internal a public API. Not related to React hooks |
| "private APIs ... closed to them" | **Unexported (local) code**: file-local variables, closures, and the AddOn's private namespace table, never put on a global | Lua has no access modifiers. Anything reachable from a global is readable and writable by every AddOn; DaylightUI's "internal by promise" shows the result |
| "internal API, also used by plugin authors" | A **public API** (stable, versioned facade) on top of **internal modules** | "Internal" and "used by third parties" contradict each other; the ADR should name the two layers |
| "components" | Acceptable as a library term. In WoW, **widgets** are the engine's object types (`Frame`, `Button`, `Texture`, `FontString`, `StatusBar`), **regions** are the drawable ones, and **templates** are reusable frame definitions | Searching docs for "component" finds little; searching "widget API" finds the engine reference |
| "windows" (move any and all windows) | **Frames**; Blizzard's large windows are **UI panels**, many positioned by the game's panel manager or by **Edit Mode** | Different kinds of frames need different moving techniques (section 3.9) |
| "standard Blizzard interface" | The **default UI**, whose source is called **FrameXML** plus the load-on-demand **`Blizzard_*` AddOns** | These are the names used in `wow-ui-source` and on warcraft.wiki.gg |
| "optional dependency" | `## OptionalDeps:` in the `.toc`, which only affects **load order** (it installs nothing); or an **embedded library** (copied into each AddOn, versioned through LibStub) | The ADR must pick which one VaultComponentsLib is, or both (section 10.2) |
| "plugin" | A plugin is itself an **AddOn** (its own folder and `.toc`) that lists VaultUI under `## Dependencies` or `## OptionalDeps` | Plugins load as separate AddOns; the host only sees them when they call its API |

### 11.2 Web concepts mapped to what DaylightUI does

| Web concept | WoW and Lua counterpart seen in DaylightUI |
|---|---|
| `<script>` order in `index.html` | File order in the `.toc`; AddOn order from `## Dependencies` |
| ES module scope shared within a package | The AddOn's private namespace table (`local _, ns = ...`) |
| `window.MyLib` global | A global table (`_G.DaylightUI`), readable and writable by every AddOn |
| CSS custom properties and design tokens | Style tables read at paint time (text roles, type sizes, accent) |
| CSS cascade and `!important` | Paint callbacks after the host's paint, with ownership claims |
| `addEventListener` | `frame:RegisterEvent` plus `SetScript("OnEvent")`, centralised in one dispatcher |
| `requestAnimationFrame` | `OnUpdate` scripts (one shared driver that stops when idle) |
| Debounce to next frame | `DUI.Soon` (coalesce to the next frame) |
| `localStorage` | Saved variables declared in the `.toc`, written at logout |
| JSON-schema forms | Options pages as data (`Options/Registry.lua`) |
| Content Security Policy and trusted origins | Taint and protected (secure) code |
| Values you can render but not read | Secret values |
| jsdom and MSW in tests | The fake client (`tests/stub.lua`) and scenario fixtures (`tests/*world.lua`) |
| Peer dependency with a version range | `RegisterPlugin(name, { needs = { major, minor } })` |
| Unsubscribe function | `API.Off(handle)` |

## Open questions

For the owner:

1. **Replace or restyle?** Should VaultUI replace any Blizzard windows (as DaylightUI does with Character, Spellbook, Professions and others), or only restyle and move them in version 1? Replacement is DaylightUI's largest source of bugs.
2. **Which DaylightUI features are must-haves** for VaultUI's first release? Section 1 is the full list to pick from.
3. **Embedded or standalone library?** Should VaultComponentsLib be a standalone AddOn (one copy, `OptionalDeps`), an embeddable LibStub-style library, or both?
4. **Plugin families**: your fork's `feature/plugin-families` work modifies DaylightUI's own files, so it cannot move into VaultUI as code. Do you want the same concept designed from scratch for VaultUI's plugin host?
5. **Compatibility with DaylightUI plugins**: is any compatibility layer wanted? I recommend no: DaylightUI's licence ties those plugins to DaylightUI, and its API has about 200 calls.
6. **Controller (gamepad) support**: DaylightUI made it a headline feature. In scope, and when?
7. **Versioning promise for plugin authors**: how long should a deprecated public call keep working before a major version removes it?
8. **Testing investment**: are you willing to build a fake client test harness (DaylightUI's is about 6,000 lines) early, and do you prefer LuaJIT or a Lua 5.1 interpreter on macOS?
9. **VaultUI's own licence**: open source (and which licence) or source-available? It decides whether others can fork, contribute, and embed VaultComponentsLib.

For other research files:

- How BigWigsMods/packager versions an AddOn from a prefixed tag in a repository holding several AddOns (release workflow research). Its `-m` and `-t` options already allow one config file per AddOn (checked in verification).
- Which parts of the `debug` library exist in the Forever client, and therefore whether closures are truly private (plugin-architecture research).
- How the error catcher should coexist with BugGrabber-style handlers and with suites like DaylightUI that forward errors through `geterrorhandler()` (error-catcher research).

## Sources

Local primary sources (read-only; paths relative to `~/Developer/Game Mods/DaylightUI` unless absolute):

- `README.md`, `CONTRIBUTING.md`, `AGENTS.md`, `LICENSE`, `API.md`, `CHANGELOG.md`, `PatchNotes.lua`
- `DaylightUI.toc`, `.pkgmeta`, and every `DaylightUI_*/*.toc`
- Core: `Core.lua`, `DB.lua`, `Style.lua`, `Palette.lua`, `Gradients.lua`, `Pixel.lua`, `ShellGlow.lua`, `Motion.lua`, `BarFx.lua`, `Fade.lua`, `Movers.lua`, `EditMode.lua`, `GameMovers.lua`, `Health.lua`, `Taint.lua`, `Watchdog.lua`, `Clashes.lua`, `Profiles.lua`, `Plugins.lua`, `API.lua`
- `Options/Registry.lua`, `Options/Widgets.lua`, `Windows/Feel.lua`, `Windows/Follow.lua`, `Windows/Cast.lua`, `Windows/Room.lua`, and the other `Windows/*.lua` headers
- Module headers in `DaylightUI_*/` (for example `DaylightUI_QoL/*.lua`, `DaylightUI_InfoPanel/Meter.lua`, `DaylightUI_Quests/Spots.lua`)
- `examples/StarterPlugin/`
- `tests/stub.lua`, `tests/secret_api.lua`, `tests/widget_api.lua`, `tests/*world.lua`, `tests/test_guards.lua`, `tests/test_secrets.lua`, `tests/test_hygiene.lua`, `tests/test_lag.lua`, `tests/test_release_moves.lua`, `tests/hostile.lua`, `tests/run.lua`
- `tools/api.lua`, `tools/snap.lua`, `tools/snap.py`, `tools/fetch_blizzard.py`, `tools/affected.py`, `tools/changelog.lua`, `tools/settings_check.lua`, `tools/unused.lua`, `tools/locale.lua`, `tools/link_dev.ps1`
- `.github/workflows/test.yml`, `.github/workflows/release.yml`
- Git history of the checkout (`git log`, `git branch -a`)
- Installed AddOns: `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns/*/*.toc`, and `DaylightEssentials/Libs/GloweyLib/` (`Hub.lua`, `Host.lua` headers)
- `~/Developer/Game Mods/VaultUI/docs/plan/BRIEF.md`

Online sources referenced (not fetched during this study; named in DaylightUI's own files):

- DaylightUI upstream repository: <https://github.com/dayightt/DaylightUI>
- DaylightUI on CurseForge: <https://www.curseforge.com/wow/addons/daylightui>
- Blizzard UI source mirror used by DaylightUI's tests (branch `forever`): <https://github.com/Gethe/wow-ui-source/tree/forever>
- Packager used by DaylightUI's release workflow: <https://github.com/BigWigsMods/packager>
- wago.tools tables used for the Cooldown Manager data: <https://wago.tools>
- Base UI (for the "Trigger" part naming): <https://base-ui.com/>
- shadcn/ui: <https://ui.shadcn.com/>
- Tailwind CSS: <https://tailwindcss.com/>

## Verification

Adversarial check run on 2026-12-17 against the same checkout (head `aff29391`), the installed AddOns folder, DaylightUI's `tools/api.lua` (Blizzard's API docs at the tests' pinned commit `e3ecc27`), the live `forever` branch of Gethe/wow-ui-source (head is build 1.60.1, 71427), GitHub's API, warcraft.wiki.gg and the BigWigsMods/packager README. An earlier, interrupted verification pass had already edited five places (summary counts, the idle-cost rule in 2.1, the `UnitFullName` note, the secret-setter rules and the curve `Evaluate` note in 3.10); each was re-checked here and holds.

### What was checked and how

| # | Claim | Method | Result |
|---|---|---|---|
| 1 | Version 3.0.1, branch `main`, head `aff29391`, 2,535 commits, first commit 12 November 2026 | `git log`, `DaylightUI.toc` | Holds; the upstream repository was also created on 2026-11-12 (GitHub API) |
| 2 | Licence: all rights reserved; no reuse of code, art or layouts; perpetual licence on contributions; plugins need DaylightUI and the "(DaylightUI Plugin)" suffix | Read `LICENSE` | Holds; GitHub reports the licence as "Other", so source-available, not open source |
| 3 | One core plus 14 modules, one zip, every module `## Dependencies: DaylightUI`, Languages load-on-demand | `.pkgmeta`, every module `.toc` | Holds |
| 4 | Locale files loaded with `[AllowLoadTextLocale ...]` | `DaylightUI.toc`; warcraft.wiki.gg TOC format page (raw wiki text) | Holds; directive semantics now confirmed |
| 5 | 142 releases, 0.5.1 (2026-09-30) to 3.0.1 (2026-12-16); `CHANGELOG.md` 3,403 lines | `PatchNotes.lua` entries (143 minus "Unreleased"), `# DaylightUI` headings, `wc -l` | Holds |
| 6 | Line counts (core, Options, windows, modules, Locales, tests), 293 test files, 25 world fixtures, `stub.lua` about 6,000 lines, `Options/Widgets.lua` about 7,500 lines, `API.md` 2,161 lines | `wc -l`, `ls` | Holds |
| 7 | Type scale 10/12/13/15/18 and speeds 0.12/0.2/0.4 s in `API.md` | `grep API.md` | Holds |
| 8 | `API.major`/`minor` = 1/32; window-kit widgets public only from 1.18; no `API.Ask`, `Prompt`, `Tooltip`, `Slider`, `ColorPicker`, `TextArea`, `Card` | `Plugins.lua`, `grep` on `API.lua`, `Plugins.lua`, `API.md` | Holds |
| 9 | API size: about 129 `API.*` functions and 73 handle methods | `grep` for `function API.` and `function View.` in `API.lua`/`Plugins.lua` | Handle methods are 77 (corrected); API functions 129 to 134 depending on indentation |
| 10 | Plugin identity by `debugstack`; refused AddOns get a no-op object; `DaylightUI_` prefix reserved; optional users are "not plugins" | Read `Plugins.lua` and `API.lua` (`Report.deadView`) | Holds; the "not plugins" sentence led to correction 6 below |
| 11 | `me.Hook`/`me.Wrap` reach DaylightUI's own tables up to four levels | `API.lua` (`HOOK_DEPTH = 4`) | Holds |
| 12 | Profile export through CBOR, compression and Base64 with size and depth limits | `tools/api.lua SerializeCBOR`, `CompressString`, `EncodeBase64`; `Profiles.lua` (`MAX_TEXT`, `MAX_DEPTH` and others) | Holds |
| 13 | Edit Mode layouts written with `C_EditMode.SaveLayouts`, named `DaylightUI - <profile>`, reload after each write | `tools/api.lua SaveLayouts`; `EditMode.lua` header | Holds |
| 14 | Secret values: `UnitHealth` always secret; `UnitHealthPercent(unit, usePredicted, curve)`; `C_CurveUtil.CreateColorCurve`; `AbbreviateNumbers` takes secrets; curve `Evaluate` refuses them; setter rules per widget type | `tools/api.lua` for each name; `LuaColorCurveObjectAPIDocumentation.lua` (`SecretArguments = "AllowedWhenUntainted"`) | Holds |
| 15 | `UnitFullName` second return documented as `unitServer`; DaylightUI reads it as a surname | `tools/api.lua UnitFullName`; `Core.lua` and `DB.lua` comments | Holds |
| 16 | `ADDON_ACTION_BLOCKED`/`FORBIDDEN`, `RegisterUnitEvent`, `C_DamageMeter`, `GetAddOnDependencies` exist | `tools/api.lua` | Holds. `issecurevariable`, `hooksecurefunc`, `debugstack` and `loadstring` are Lua globals absent from Blizzard's API docs; their use is verified in DaylightUI's shipped code (`Watchdog.lua`, `Taint.lua`, `Plugins.lua`, `DaylightUI_Quests/Spots.lua`) |
| 17 | Secure action attributes `type`, `spell`, `item`, `macrotext` | `Blizzard_FrameXML/SecureTemplates.lua` on the live `forever` branch | Holds |
| 18 | CI: tests on pull requests only (email flood); release on `v*` tags without tests; packager uploads to CurseForge, Wago and GitHub; Discord post | Read `.github/workflows/test.yml` and `release.yml` | Holds |
| 19 | No LuaLS annotations, no luacheck or stylua config | `grep`, `ls -a` | Holds |
| 20 | `test_lag.lua` allow-list, budget and 0.1 s ticker floor; guard test for method hooks and ambiguous syntax | Read `tests/test_lag.lua` (10 files in `DRIVERS`), `tests/test_guards.lua` | Holds; led to corrections 2 and 3 below |
| 21 | Ecosystem: 117 folders, 25 AddOns mentioning DaylightUI, 8 optional-only, internals use per AddOn | `ls`, `grep` on every `.toc` for required and optional dependencies, `grep` on each AddOn's Lua | 8 optional-only holds; internals count is 19, not 18 (corrections 4 and 5) |
| 22 | GloweyLib size, licence, `Host.lua` stand-in, `Hub.lua` undocumented fields and search wrap | `wc -l`, read `LICENSE`, `Host.lua` and `Hub.lua` headers | Licence and behaviour hold; size is 12,964 lines (corrected) |
| 23 | `feature/plugin-families` is one commit `10d864e5`, about 560 lines | `git log main..feature/plugin-families`, `git diff --shortstat` (557 insertions, 30 deletions) | Holds; also checked upstream pull requests (correction 7) |
| 24 | 1.30 moved plugin cards into the plugin's own section under a minor bump | `API.md` (the "Add a card of settings" section dates the change to 1.30), `CHANGELOG.md` 3.0.1 ("Changed" list) | Holds |
| 25 | Changelog keyword counts | Re-ran several `grep -ci` counts | Reproduced ("blocked or forbidden" gives 25, not 26; left as a rough count) |

### Corrections made in this pass

1. Section 3.1: the `AllowLoadTextLocale` semantics are now confirmed on warcraft.wiki.gg instead of "not re-checked".
2. Section 3.12: "no `OnUpdate` scripts on idle frames" was wrong; `test_lag.lua` allows ten files to keep an idle `OnUpdate`, each with a reason.
3. Section 8, row 5: same fix in the strengths table.
4. Section 7: the ecosystem table's Tessera row ("Unclear") is now "None found" (only promised calls), Polestar Tracker Dock ("Not checked") is now "Yes" (Quests module `ns`, `Style`), and Yuki Wheel notes its read of the unpromised `DaylightUI.LOCALE`. Sixteen folder names start with `DaylightUI`, not fifteen; one is the Big Debuffs plugin.
5. Sections 7 and 9: "at least 18 of 25" AddOns using internals is now 19, matching the summary.
6. Section 9, items 6 and 16: the licence's "needs DaylightUI installed" clause defines a plugin; it does not rule out host-optional AddOns, which `Plugins.lua` explicitly tolerates and eight installed AddOns use.
7. Section 9, item 5: no pull request from the owner's fork, or about plugin families, exists among the upstream repository's 306 pull requests.
8. Section 4: per-plugin handle methods are 77, not 73.
9. Section 7: GloweyLib is about 13,000 lines, not 12,500.
10. Section 7: the per-widget usage counts (44, 31, 26, 37) could not be reproduced and were replaced by a qualitative list.
11. Section 10.1 and the open questions: packager's README documents `-m pkgmeta.yaml` and `-t topdir`, so one config file per AddOn is possible.

### Still unverified

- How BigWigsMods/packager derives `@project-version@` from prefixed tags such as `vaultcomponentslib-v1.2.0` in a repository holding several AddOns.
- "About 30 paint kinds", "about 100 event and kind names" and the "about 40 clauses" in the `needs` sentence: the paint dispatch is indirect and was not recounted.
- Which parts of Lua's `debug` library the Forever client exposes, and so whether closures are truly private (section 10.3).
- Whether frames made by an older embedded copy of a LibStub-style library can be upgraded in place (section 10.2, stated as judgement). GloweyLib uses its own `MINOR` counter where the newest copy serves every plugin, not LibStub itself.
- Behaviour on the live client: everything above comes from source and from Blizzard's docs at build 70205 (the tests' pin); nothing was run in game, and the live client is build 71427.
- The feature descriptions in section 1 rest on file headers and `.toc` notes, not on running the features.
- The CurseForge page and the CurseForge, Wago and Discord uploads were not fetched or checked.
