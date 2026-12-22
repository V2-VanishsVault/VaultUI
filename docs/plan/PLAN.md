# Implementation plan

The plan that turns [BRIEF.md](BRIEF.md) into releases. It rests on the [research](../research/) and the [decisions](../decisions/). Progress is logged in [WORKLOG.md](../WORKLOG.md). When a phase finishes, tick it here and log it there.

## What is and is not doable

Read this first; it sets expectations for everything below.

| Goal from the brief | Verdict | Why (details in the linked ADR or note) |
| --- | --- | --- |
| Move any and all windows | **Partly** | Own frames and UI panels yes; Edit Mode systems only through Edit Mode or by replacing them; protected frames only out of combat; nameplates and forbidden frames never ([ADR-0015](../decisions/ADR-0015-moving-frames-one-mover-per-kind-strategies.md)) |
| Style everything: colors, gradients, textures, animations | **Mostly** | Two-stop horizontal or vertical gradients only (multi-stop by segments); no blur, shaders or letter-spacing; data-driven styling only through secret-safe setters ([research 08](../research/08-wow-rendering-capabilities.md)) |
| Replace the HUD | **Doable, high effort** | Secure templates built out of combat, secret-safe display, forbidden nameplates untouched ([ADR-0005](../decisions/ADR-0005-replace-the-core-hud-with-vaultui-frames.md)) |
| Custom aura, cooldown or combat-log logic in combat | **Not doable** | Secret values and a closed combat log ([ADR-0016](../decisions/ADR-0016-combat-taint-and-secret-value-rules.md)) |
| Private APIs closed to plugins | **Partly** | Not exported, yes; enforced against a hostile AddOn, no ([ADR-0012](../decisions/ADR-0012-plugin-architecture-kernel-handles-and-hook-points.md)) |
| Raw Lua as an action | **Rejected** | Functions and named commands instead ([ADR-0008](../decisions/ADR-0008-actions-are-functions-and-named-commands.md)) |
| Every Blizzard component and beyond | **Partly** | Generic components yes; secure game pieces as secure wrappers; forbidden nameplates and private auras never ([research 06](../research/06-blizzard-ui-component-inventory.md)) |
| Catch errors from any AddOn | **Partly** | Uncaught errors only; not errors inside another AddOn's `pcall`; while BugGrabber is enabled no other AddOn can catch errors, so Lightning Bug offers to turn it off ([ADR-0022](../decisions/ADR-0022-lightning-bug-replaces-buggrabber.md)) |
| Divide and Conquer (bisect) | **Risky until tested** | Each step needs a UI reload, which AddOn code may not be allowed to trigger on Forever |

## Phases

Phases run roughly in order; later phases can overlap once their prerequisites are done. Each phase ends with its checks green and, where it touches the game, its in-game checklist passed.

### Phase 0: Foundation (session 1)

- [x] Research notes 01 to 15.
- [x] Fact-check of every note, and the cross-check (note 99).
- [x] ADRs 0001 to 0026, glossary.
- [x] Monorepo scaffold: Bun tooling, Biome, rumdl, luacheck, StyLua, husky hooks, commit scopes, `.gitignore`, `LICENSE`, `CONTRIBUTING.md`, `CODEOWNERS`, issue and PR templates.
- [x] CI: `repo.yml`, per-AddOn workflows, `_check.yml`, `_publish.yml`, `release-please.yml`, release-please config and manifest.
- [x] Claude Code setup: `CLAUDE.md` files, rules, skills, subagents, settings and hooks.
- [x] `scripts/build.ts` (check and package), `scripts/affected.ts`, `scripts/dev-link.ts`, `scripts/wfg-sync.ts`.
- [ ] Skeletons that load in game (written and tested headless; the first in-game load is the "Foundation load" checklist in `docs/agents/in-game-smoke.md`):
  - VaultComponentsLib: version and LibStub registration, `Client`, `Secrets`, combat queue, command registry, token store with OKLCH conversion, recipe resolver, Base style, one `Button`.
  - VaultUI: kernel (`VaultUI` global, `Register`, handles, hook points, xpcall dispatch), profile store, slash command.
  - Lightning Bug: native capture, grouping and caps, glowing movable button, a basic window.
- [x] Headless tests for the kernel, resolver, command registry, combat queue and Lightning Bug grouping.
- [ ] Repository created on GitHub (V2-VanishsVault/VaultUI, public) and pushed, after the owner's go-ahead.

### Phase 1: In-game probes and the Lab

The owner runs these once; results unblock several designs. A probe AddOn writes results to its SavedVariables so agents can read them after `/reload`.

- [ ] Build `tools/VaultLab` (dev-only, never released) from the owner's StandardUI_Lab, plus a probe runner (`/vlab probe`). The probe runner exists since 2026-12-21 (`/vlab`, [ADR-0087](../decisions/ADR-0087-vaultlab-starts-as-a-probe-runner.md)); the StandardUI_Lab port is still to do.
- [ ] Platform probes:
  - `debug` library contents; `newproxy` and `rawset` on it; `string.dump`.
  - Can AddOn code call `C_UI.Reload()` from a slash command, a plain button, or only a secure `/reload` macro button? In combat? (blocks bisect)
  - `## LoadSavedVariablesFirst`, custom `X-` fields through `C_AddOns.GetAddOnMetadata`, `C_AddOns.IsAddOnLoaded` during an AddOn's own load, the `!` folder load order. (`## PrivateSavedVariables` does not exist on Forever: absent from the 71427 binary, note 99.)
  - Secure snippets and state drivers (`SecureHandlerStateTemplate`) on 71427: load-bearing for the replaced HUD.
  - Whether texture regions of a protected frame can be re-placed in combat; taint from each Blizzard pool constructor (secure versus unsecured pools) with `taintLog`.
  - Edit Mode taint, if VaultUI frames are ever to join Edit Mode (LibEditMode or our own way, compared in that change's ADR: ADR-0092).
  - Secret values: comparing a secret with `nil`; `issecretvalue` from AddOn code; `UnitHealth` out of combat; does `SetText(secret)` make `GetStringWidth` secret.
  - `GetScriptBucketThrottleLimits()` and what happens past the limit; `RegisterEventCallback` as an event bridge.
  - Which units get forbidden nameplates on Forever; can AddOn code read `ScriptErrorsFrame.errorData` at load.
- [ ] Drawing probes at UI scale 0.64 and 1.0: sliced one-texture rounded surfaces (fill, outline, shadow, gradient), quarter-disc corners, an AddOn SVG via `SetSVG`, a radial StatusBar, `SetRoundLayoutToNearestPixel`, vertex-color transitions, a 1,000-widget stress run.
- [ ] Texture, gradient and animation probes from [research 16](../research/16-textures-gradients-animation.md) (open questions 1 to 9): `MOD` and `ADD` with alpha, nine-slice on a mask, `SetGradient` orientation, masks on skewed quads, the `VertexColor` animation type, `OnSizeChanged` on an anchored sizer, an AddOn SVG, gradient frame cost, taint from textures on Blizzard parents. Most are in the "Textures, gradients, class colors and libraries" checklist.
- [ ] Record results in `docs/research/17-in-game-probe-results.md`; supersede ADRs where a result changes a decision.

### Phase 2: VaultComponentsLib core

- [ ] Import StandardUI contracts as contract 0.1 under `addons/VaultComponentsLib/contracts/`, renamed and re-scoped (research 15, section 4.2).
- [ ] Tokens: palette (the V2 Color Palette, [ADR-0023](../decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md)), semantic colors, space, radius steps, typography, shadow, motion; dark mode first.
- [ ] Themes from any V2 family or custom color, with the contrast rules (`VCL.Theme`, `VCL.RegisterColorFamily`), and VaultUI's accent and surface settings (ADR-0023, ADR-0025). Built and tested headlessly 2026-12-17; tick after the "Colors from the V2 palette" in-game checklist passes.
- [ ] Non-color tokens generated from V2's primitives: spacing, radius, type scale, line spacing, motion, opacity, shadows ([ADR-0027](../decisions/ADR-0027-non-color-tokens-come-from-v2-primitives.md)). Built and tested headlessly 2026-12-17; tick after the Button label sizes pass the in-game checklist.
- [ ] LibSharedMedia-3.0 and CallbackHandler-1.0 embedded, `VCL.Media` ([ADR-0028](../decisions/ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md)). Built and tested headlessly 2026-12-17; tick after the in-game checklist.
- [ ] Generated white textures, recipe layers, masks, drop shadows and `VCL.Animate` with reduced motion ([ADR-0029](../decisions/ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md)). Built and tested headlessly 2026-12-17; tick after the in-game checklist.
- [ ] `VCL.Paint` and `VCL.Unpaint` for any region ([ADR-0030](../decisions/ADR-0030-vcl-paint-paints-any-region-by-token.md)). Built and tested headlessly 2026-12-17; tick after the in-game checklist.
- [ ] A sampler of the six V2 gradient packs (668 gradients, at most 6 per group) and gradient tokens ([ADR-0031](../decisions/ADR-0031-gradients-from-the-six-v2-gradient-packs.md), [ADR-0033](../decisions/ADR-0033-ship-a-sampler-of-the-v2-gradient-packs.md)). Built and tested headlessly 2026-12-17; tick after the in-game checklist. The full packs stay out of the repository; only the picked gradients are committed ([ADR-0037](../decisions/ADR-0037-keep-the-full-v2-gradient-packs-out-of-the-repository.md)).
- [ ] Class colors and derived class gradients ([ADR-0032](../decisions/ADR-0032-class-colors-from-the-client-at-runtime.md)). Built and tested headlessly 2026-12-17; tick after the in-game checklist. Designed class gradients come later from the owner.
- [ ] Resolver with the 9-step order, compiled recipes, state bitmasks, coalesced restyles; benchmarks.
- [ ] Renderers: Box (sliced surface, fallback pieces), Text, Icon, Image; motion (enter, exit, presets).
- [ ] Components, in this order: Surface, Text, Icon, Button, IconButton, Separator, Stack; Checkbox, Switch, Slider, Input, Select (our own popup, not Blizzard's Menu: [ADR-0054](../decisions/ADR-0054-a-select-component-and-a-palette-swatch-picker.md), [spec](select-and-swatch-picker.md)), Tabs; Tooltip, Popover, Dialog, Toast; ScrollArea, VirtualList, DataTable, TreeView. Built and tested headlessly 2026-12-18 (contract 0.7, [ADR-0040](../decisions/ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md)): Button, Surface, Text, Separator, IconButton, Switch, Slider, Input, Tabs (with TabsTrigger) and ScrollArea, and eight icons drawn as line strokes (`x`, `check`, `minus`, `plus`, four chevrons) instead of an Icon component. Built and tested headlessly 2026-12-19 (contract 0.8, amended in place): Select (with SelectItem, the shared popup, `VCL.IsPopupOpen` and `VCL.ClosePopups`), each option drawn in its own font. Still to build: Stack, Checkbox, Tooltip, Popover, Dialog, Toast, VirtualList, DataTable, TreeView. Tick after the "VaultUI window" and "Dropdowns, swatch pickers and AddOn-list icons" in-game checklists pass.
- [ ] Game kits: SecureButton, ItemSlot, AuraIcon, health and power bars, cast bar.
- [ ] Fonts (and their licences), a Font Manager, bar effects, textures and glows: [vcl-media.md](vcl-media.md) ([ADR-0045](../decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) to [ADR-0051](../decisions/ADR-0051-sources-policy-rows-for-the-media-references.md); font import removed by [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md)). Built and tested headlessly 2026-12-18: three core font families in VaultComponentsLib and ten more font files in the new optional VaultUI Media AddOn, `VCL.Fonts` and the Fonts page, `VCL.BarEffects` (14 effects, 7 presets), `VCL.Glow` (17 glows), 65 media textures, contract 0.8, and a Probes section on the Testing page. Tick after section 12 of the spec (the "Fonts, bar effects, textures and glows" in-game checklist) passes.
- [ ] The web look: the Base style follows the vanishs-vault web components at VCL's own sizes ([ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md), [spec](web-look.md)). Built and tested headlessly 2026-12-19 (contract 0.8, amended in place): the derived theme roles and `Color.MixOKLCH`, rounded `frame`s, `brightness`, textured rings, `hold`, 13 new textures (budget 320 KiB), gradient button faces with the hover fade, press scale and ripple (`Core/ButtonFace.lua`), 15 Button variants, and the new Input, Select, Switch, Slider, Tabs, Surface and Separator looks; in VaultUI, the title bar swatch that opens Appearance (the accent arrows removed) and the web look probes W-P1 to W-P4. Tick after the "Web look" in-game checklist passes.
- [ ] `/vui gallery`: every component in every state, for in-game review. Built 2026-12-18: the gallery is the Components page of the VaultUI window, and `/vui gallery` opens it (it needs the developer pages). `/vcl` was removed: the library registers no slash command ([ADR-0044](../decisions/ADR-0044-one-slash-command-vui-and-none-in-the-library.md)). Tick after the "VaultUI window" in-game checklist passes.
- [ ] Release VaultComponentsLib 0.1.0 (GitHub pre-release).

### Phase 3: Lightning Bug 0.1 (first public release)

Smallest AddOn, useful at once, and it catches errors in everything built after it.

- [ ] Full window: problem list, details, session navigation, search, copy box; VaultComponentsLib look when present.
- [ ] Replace BugGrabber: blocked-mode notice, one-click turn-off, back-fill from Blizzard's error frame; handler-displacement warning ([ADR-0022](../decisions/ADR-0022-lightning-bug-replaces-buggrabber.md)). Built and tested headlessly 2026-12-17; tick after the "Lightning Bug replaces BugGrabber" in-game checklist passes.
- [ ] Settings: button lock, glow, sound, chat print, locals capture, Blizzard popup suppression (opt-in).
- [ ] Release Lightning Bug 0.1.0; owner reserves store names.

### Phase 4: VaultUI shell

- [ ] Settings: an entry in Blizzard's Settings panel that opens VaultUI's own window built with VaultComponentsLib. The window itself exists, built and tested headlessly 2026-12-18 ([ADR-0040](../decisions/ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md), spec in [vaultui-window.md](vaultui-window.md)): `/vui` opens it, with a theme bar, Escape, a saved position, the Appearance, Motion and About pages and seven developer pages. Since [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) (2026-12-21) the settings pages are Appearance (with Reduce motion), Font Manager and About, and the developer pages include Animation (the Motion page's examples) and Icons ([ADR-0090](../decisions/ADR-0090-icon-sets-for-the-game-windows.md)); VaultUI's minimap button is LibDBIcon-1.0, embedded unmodified ([ADR-0091](../decisions/ADR-0091-embed-libdbicon-for-the-minimap-button.md), which supersedes ADR-0089). The Settings panel entry is still to come and needs its own probe.
- [ ] Pause menu: a "VaultUI" button on the game menu (the Escape menu) that opens the settings window, for quick access (owner, 2026-12-18). Not through `GameMenuFrame:AddButton`: at the pin, `MainMenuFrameMixin:AddButton` (Blizzard_SharedXML `MainMenuFrameTemplates.lua`) writes `layoutIndex`, `nextLayoutIndex`, `buttonCount` and `sectionSpacing` onto Blizzard's frame and pooled buttons, and `InitButtons` rebuilds the list on every show. Calling it from AddOn code would taint the menu, whose buttons open Edit Mode, the Settings panel and Logout (ADR-0016). Plan: our own VaultComponentsLib button, parented and anchored to `GameMenuFrame` from a `GameMenuFrame.Shown` callback (`EventRegistry`), outside Blizzard's button pool, hidden in combat if the anchor needs it. It sits on the menu, not inside its list. Before building: an in-game probe in VaultLab (placement, scale, gamepad navigation, no taint after opening Edit Mode from the menu), the `taint-auditor` subagent, and an ADR.
- [ ] Profiles: per-character or shared, copy, reset, import and export strings. Design note first: `C_EncodingUtil` CBOR plus compression plus Base64, a schema version with migrations, size limits, data-only validation on import, plugin slices.
- [ ] Localisation: every player-facing string through a locale table from the first module (enUS first); a missing-key check in CI.
- [ ] LibDataBroker-1.1 launcher and an AddOn compartment entry for VaultUI (ADR-0028). Built and tested headlessly 2026-12-17; tick after the in-game checklist. Since 2026-12-18 a left-click opens or closes the VaultUI window.
- [x] The "VaultUI" global style (VaultUI's look) with the accent and surface colors from the V2 palette (ADR-0023), set with `/vui accent` and `/vui surface`.
- [ ] Theme editor basics in the settings window (palette, radius, fonts).
- [ ] Unlock mode with per-kind placement strategies (ADR-0015).
- [ ] Frames and windows: shaped frames, `VCL.Window`, a theme record and the Theme page, then the first HUD frames, in phases F0 to H2 (spec in [frames-and-windows.md](frames-and-windows.md), approved 2026-12-21). F0 (the part model, the key grammar and the contract 0.9 merges, [ADR-0071](../decisions/ADR-0071-one-part-model-key-grammar-and-contract-0-9-merges.md)): built and tested headlessly 2026-12-21; tick after the in-game check. F1 (shape and HUD probes in VaultLab): built 2026-12-21, waiting for the owner's in-game run. Then F2.
- [ ] Plugin API 0.1 docs generated from hook point definitions, and a sample plugin AddOn.
- [ ] Release VaultUI 0.1.0.

### Phase 5: HUD replacement modules

One module at a time, each behind a toggle and an in-game checklist (ADR-0005):

- [ ] Research note 18 (prerequisite): design VaultUI's own HUD frames from Blizzard's forever-branch unit frame, action bar, AuraContainer and nameplate code; list the secret-safe API per HUD piece with the API tool; DaylightUI's replacement modules as learn-only prior art.
- [ ] Unit frames: player, target, target of target, focus, pet.
- [ ] Cast bars.
- [ ] Party and raid frames.
- [ ] Action bars (main, multi-bars, stance, pet, extra).
- [ ] Buffs and debuffs.
- [ ] Nameplates (normal plates only).
- [ ] Boss and arena frames.

### Phase 6: Skins

- [ ] UI panels (Character, Spellbook, Talents, Map, Collections, ...), with panel movers.
- [ ] Chat, tooltips, objective tracker, minimap, popups, menus, bags.
- [ ] Skins for Blizzard's Cooldown Manager and damage meter (instead of custom combat logic).

### Phase 7: Lightning Bug metrics and bisect

- [ ] Metrics from `C_AddOnProfiler`: per-AddOn recent and peak time, slow-tick counts, memory while the window is open; sparklines; per-session summaries.
- [ ] Bisect, only if Phase 1 shows the reload can be triggered: snapshot and restore AddOn states, halving plus delta debugging for two-AddOn conflicts.

### Phase 8: Toward 1.0

- [ ] Store uploads through the BigWigs packager on a staged copy (ADR-0011, phase 2 of releases).
- [ ] Plugin author guide, component docs, contract 1.0, plugin API 1.0.
- [ ] Before any surface reaches 1.0, the versioning and deprecation tools ([ADR-0034](../decisions/ADR-0034-public-api-versioning-and-deprecation-policy.md)):
  - [ ] Split the VCL contract into per-surface versions (Plugins, Commands (VaultUI), Commands (VCL), Components, Tokens, Paint) and mark internal items `---@private`.
  - [ ] Per-surface version requests (`needs` selects a major; other surfaces through a plugin handle method such as `vault:API("Commands", 1)`, keeping the four-member `VaultUI` global) and the plugin `.toc` field name.
  - [ ] The deprecation helper (`ns.Deprecated` in VaultUI, an internal one in VCL): one warning per session, per plugin and per API, in developer mode only, recorded by Lightning Bug without lighting the bug for players.
  - [ ] A developer-mode setting, off by default. The setting exists since 2026-12-18: `VaultUIDB.global.developerMode`, account-wide, set by the window's "Show developer pages" switch on the About page (`ns.Window.DeveloperMode()`). The deprecation helper should read it. Tick after the "VaultUI window" in-game checklist passes.
  - [ ] A deprecation ledger beside each contract, and a CI check: every `---@deprecated` item has a ledger entry, a replacement and a guide; nothing is removed before both its date (`removableAfter`) and its minor (`removableFromMinor`), except a `forcedBy` entry, which keeps a 30-day floor; contract tests run for every supported major.
  - [ ] The player notice for installed plugins that will stop working.
- [ ] Player and developer docs on vanishsvault.com/learn ([ADR-0036](../decisions/ADR-0036-player-and-developer-documentation-on-vanishsvault-com-learn.md)):
  - [ ] The `learn/player/` and `learn/developer/` folders and a pre-check for the site's Markdown subset, with fixtures from the site's parse tests.
  - [ ] The API reference generator from the contracts, with deprecations, end-of-support dates and guide links.
  - [ ] `bun run learn:build` and `bun run learn:publish --site <checkout>`, publishing each AddOn's part from its own release tag.
  - [ ] In the site repository, with its own ADR: routes under `/learn/docs/vaultui/`, the deprecation calendar and its RSS or Atom feed, and a CI job that parses `content/learn/vaultui/**` in each publish pull request (the real gate).
- [ ] After plugin API 1.0: the plugin SDK, if the owner accepts [ADR-0035](../decisions/ADR-0035-a-vaultui-plugin-sdk-after-the-plugin-api-reaches-1-0.md) (generator, contract types, test harness, API lookup, dev-link, PNG-to-TGA converter).
- [ ] Revisit embedding VaultComponentsLib (ADR-0006).

## Open questions for the owner

Collected from the research and the cross-check ([note 99](../research/99-cross-check.md), section 6). None blocks Phase 0; each is asked before the phase that needs it. Answered so far: the palette and player colors (ADR-0023, ADR-0024), BugGrabber (ADR-0022), our own solutions and LibStub (ADR-0021), the embedded media and broker libraries (ADR-0028), the gradient sampler (ADR-0033), API versioning and deprecation (ADR-0034), where the docs live (ADR-0036), fonts and their licences (ADR-0045 to ADR-0047).

| Needed by | Question |
| --- | --- |
| Phase 2 | A classic Friz Quadrata theme? (Fonts and their licences are answered: ADR-0045 to ADR-0047 and [vcl-media.md](vcl-media.md); the game font stays the library's default and a choice on VaultUI's Fonts page.) |
| Phase 2 | Motion on by default with a "reduce motion" toggle (the switch exists: `VCL.Animate.SetReducedMotion`)? The smallest UI scale that must look pixel-perfect? |
| Before any release | Accept LibDataBroker's missing license (ADR-0028)? (The gradient pack question is settled: the full packs stay out of the repository, ADR-0037.) |
| Before any release | Accept LibDBIcon-1.0's conflicting license statements (project pages "Ace3 Style BSD", release .toc "All Rights Reserved") or ask the author to settle them (ADR-0091)? |
| Phase 2 | Keyboard navigation in v1, or mouse plus edit boxes only? Gamepad support, and when? |
| Phase 2 | May another suite register a global style that replaces VaultUI's look, or is VaultUI the only global styler? |
| Phase 3 | Import the old `!BugVault` data (`BugVaultDB`) into Lightning Bug, or start clean? |
| Phase 3 | If the game blocks `C_UI.Reload()` from Lightning Bug's button or `/lbug replace` (in-game check), may it add a secure `/reload` macro button, created out of combat (research 10, section 9)? |
| Phase 4 | Which languages at launch? |
| Phase 4 | Import DaylightUI settings for players switching over? (Plugin compatibility with DaylightUI: recommended no.) |
| Phase 4 | Profile sharing: text strings only, or also a website later? |
| Phase 6 | Which UI panels, if any, should later be replaced rather than restyled, and in what order? |
| Phase 8 | Accept the plugin SDK plan (ADR-0035)? Publish it on npm under an organization scope or as GitHub releases, in this monorepo or its own repository? |
| Phase 8 | Alpha builds on the stores, or GitHub pre-releases only? How to list the suite given the weak "Vault" search word? |

## Owner actions

| When | Action |
| --- | --- |
| Before the first push | Approve creating the public repository V2-VanishsVault/VaultUI |
| Before the first release | Create a GitHub App in the organization for release-please; add its client id and private key as `RELEASE_APP_CLIENT_ID` and `RELEASE_APP_PRIVATE_KEY` |
| Phase 1 | Run the probes and the Lab in game, then `/reload` so results are saved |
| Phase 3 | Reserve "Lightning Bug" (and later VaultUI, VaultComponentsLib) on CurseForge and Wago |
| Any time | Install `lua-language-server` for the LuaLS checks (optional) |

## Risks

| Risk | Mitigation |
| --- | --- |
| Scope: a full HUD replacement plus a component library for one developer learning Lua | Phases ship separately; Lightning Bug first; each HUD module on its own |
| Blizzard tightens secrets or changes frames in a patch | Secrets and client differences each live in one module; pinned API docs show what changed |
| Rounded-corner technique fails or costs too much in game | Phase 1 Lab decides before components depend on it |
| Resolver too slow with many widgets | Compiled recipes, bitmask state cache and benchmarks from the first version |
| Taint from parking Blizzard frames | Strict rules in ADR-0016, a `taint-auditor` review agent, in-game checklists |
