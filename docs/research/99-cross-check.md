# Research cross-check: coverage, contradictions and open decisions

Research note 99. Status: complete (first pass). Date: 2026-12-17.

This note checks notes 01 to 15 against [`../plan/BRIEF.md`](../plan/BRIEF.md) and against each other. It adds no new feature research. It lists what the brief asks for and where it is answered, where notes disagree, which load-bearing claims are still weak, the owner's term corrections in one table, the decisions the plan needs, and the questions only the owner can answer. Where the owner already answered a question in the interview recorded in [`../WORKLOG.md`](../WORKLOG.md) (2026-12-17), this note says so and treats the answer as a decision waiting for its ADR.

## Summary

- **Coverage is good.** Every deliverable in the brief is covered by at least one note, most by three or more. Two process items have no output yet: the plan in `docs/plan/` (only `BRIEF.md` exists) and ADRs beyond 0001 and 0002.
- **Nine gaps need research before or during planning.** The most urgent follows from an owner decision: VaultUI replaces the HUD (unit frames, bars, buffs, nameplates) from the start, but no note designs VaultUI's own HUD frames under secret values and secure templates. Also missing: localisation, what "standalone VaultComponentsLib" means for store listings and installs, secure versus unsecured region pools, profile import and export, gamepad support and accessibility, one in-game probe plan, a licence audit under MIT, and migration from DaylightUI and `!BugVault` (section 1.2).
- **Fourteen contradictions found; most are resolved here or by the owner.** Ground-truth checks settled two: the Edit Mode system count is 30 at the DaylightUI pin (build 70205) and 31 on the live client (71427), so both notes were right for their build and the pin is stale; and `PrivateSavedVariables` does not appear in the Forever 71427 client binary while the other TOC directives do. Still open: menus (own versus `Blizzard_Menu`), where the named-command registry lives, recipe key names, runtime radius, and whether ElvUI source may be used as reference at all (note 04 says no; notes 09 and 12 read it anyway).
- **The riskiest unverified claims are in-game behaviours:** secure snippets and state drivers on 71427 (now load-bearing for the replaced HUD), whether AddOn code can reload the UI (bisect), whether texture regions of protected frames can be re-placed in combat (renderers), one-texture slice corner scaling and SVG (drawing), `secret == nil` (lint rules), and whether download clients install a declared dependency (standalone library). Nothing visual has been tested in the client; the StandardUI Lab has never run.
- **Eight decisions are already made by the owner** (name, HUD, library delivery, clients, licence, actions, wowforeverguides, agent tools). About 25 more ADR candidates remain; section 5 lists them with the option the research favours.

## How this was checked

- Read `BRIEF.md`, `WORKLOG.md`, ADR-0001 and ADR-0002, and every note 01 to 15: summaries, feasibility tables, recommendations, terms, open questions and verification sections, plus the body sections a conflict depended on.
- Ground-truth checks run for this note:
  - `Enum.EditModeSystem` in the DaylightUI pin (`tests/blizzard/api/EditModeManagerConstantsDocumentation.lua`, source commit `e3ecc27`, build 70205) versus the same file at the head of Gethe/wow-ui-source branch `forever` (fetched 2026-12-17). Pin: `NumValues = 30`, values 0 to 29 ending at `SwingTimer`. Live: `NumValues = 31`, adding `GamepadMainActionBar` (30).
  - String counts in the installed Forever client binary (`World of Warcraft.app/Contents/MacOS/World of Warcraft`, build 71427): `PrivateSavedVariables` 0; `LoadSavedVariablesFirst`, `SavedVariablesPerCharacter` and `AllowAddOnTableAccess` 2 each.
  - warcraft.wiki.gg "Secret Values" page (raw wiki text, fetched 2026-12-17): its restriction list says tainted code may not compare secret values or test them as booleans, with one exception (boolean tests on secrets whose type is not boolean). It names no exception for comparing with `nil`.
  - `rumdl check docs/research/*.md` (no project config yet): 2,624 findings, all MD013 (line length 80).
- Nothing was run in the game client.

## 1. Coverage of the brief

### 1.1 Requirement by requirement

| Brief requirement | Answered in | Verdict |
|---|---|---|
| One public monorepo under `V2-VanishsVault`, three AddOns, each built, tagged and released on its own | [13](13-monorepo-and-release-tooling.md) sections 4, 7, 10; [03](03-daylightui-study.md) section 10.1 (lockstep releases as a lesson); [14](14-agentic-development-setup.md) section 8 | Covered. Repository not yet created on GitHub (`gh` blocked in the sandbox, per WORKLOG). |
| VCL: every component in the standard Blizzard interface | [06](06-blizzard-ui-component-inventory.md) (inventory); [15](15-standardui-prior-art-review.md) sections 1.13, 3 | Covered. StandardUI has 38 kinds; note 06 implies roughly double. |
| VCL: components beyond Blizzard | [06](06-blizzard-ui-component-inventory.md) "New components beyond Blizzard" (37); [05](05-shadcn-base-ui.md) section 2.3; [15](15-standardui-prior-art-review.md) sections 5.5, 5.6 | Covered, including what cannot be built (clipboard, files, iframes, network). |
| VCL: shadcn/ui on Base UI as the model | [05](05-shadcn-base-ui.md); [15](15-standardui-prior-art-review.md) section 1 | Covered. |
| VCL: styling props | [05](05-shadcn-base-ui.md) section 10.1; [07](07-tailwind-design-tokens.md); [15](15-standardui-prior-art-review.md) sections 1.8, 4 | Covered. |
| VCL: behaviour props, an "action" (function or raw Lua) fired by a "trigger" passed in the prop | [01](01-wow-forever-platform.md) section 3 "Lua-as-data"; [05](05-shadcn-base-ui.md) section 11; [07](07-tailwind-design-tokens.md) section 15; [12](12-plugin-architecture-lua.md) section 11; [15](15-standardui-prior-art-review.md) section 5.1 | Covered. Owner decided: functions plus named commands, no code strings. The prop shape is still inconsistent between notes (section 2, row 6). |
| VCL: optional dependency for other authors; VaultUI's look when installed, the author's own otherwise | [03](03-daylightui-study.md) section 10.2; [05](05-shadcn-base-ui.md) terms and open question 6; [12](12-plugin-architecture-lua.md) section 3.1; [13](13-monorepo-and-release-tooling.md) section 10.4; [15](15-standardui-prior-art-review.md) sections 3, 4.2 (fallback style), 6.5 | Covered. Owner decided: standalone AddOn. Gap: what this means for store listings and installs (section 1.2). |
| VCL: Tailwind principles for color, component and "action" systems | [07](07-tailwind-design-tokens.md); [15](15-standardui-prior-art-review.md) section 4.1 | Covered. "Action system" is not a Tailwind idea (section 4). |
| VaultUI: completely customize the Forever UI | [01](01-wow-forever-platform.md) section 9; [04](04-ellesmereui-and-ui-suites.md) feature matrix; [08](08-wow-rendering-capabilities.md); [09](09-blizzard-frame-customization.md) | Covered; partly doable (taint, secrets, forbidden frames). |
| VaultUI: move any and all windows | [01](01-wow-forever-platform.md) section 6; [03](03-daylightui-study.md) section 3.9; [04](04-ellesmereui-and-ui-suites.md) Unlock Mode and LibEditMode; [09](09-blizzard-frame-customization.md) sections 3 to 6 and 10 | Covered. Partly doable: Edit Mode systems only through Edit Mode, nothing protected in combat, nameplates and forbidden frames never. |
| VaultUI: colors, gradients, textures, animations | [07](07-tailwind-design-tokens.md) section 14; [08](08-wow-rendering-capabilities.md); [09](09-blizzard-frame-customization.md) section 7; [15](15-standardui-prior-art-review.md) sections 5.2, 5.3 | Covered, with hard limits (two-colour gradients, no blur, quantised radius and shadow). |
| VaultUI: inspiration DaylightUI and EllesmereUI ("supports all versions") | [03](03-daylightui-study.md); [04](04-ellesmereui-and-ui-suites.md) | Covered. EllesmereUI supports Midnight 12.x and Forever only. Both are all rights reserved. |
| VaultUI: internal API also used by plugin authors | [12](12-plugin-architecture-lua.md) sections 2, 8, 12.2; [03](03-daylightui-study.md) section 4 | Covered: a versioned public plugin API, separate from internals. |
| VaultUI: plugin system, used internally too | [12](12-plugin-architecture-lua.md) sections 9, 12.1 | Covered. Whether first-party features are separate AddOns is open. |
| VaultUI: hooks in all internal code | [12](12-plugin-architecture-lua.md) section 5; [03](03-daylightui-study.md) section 4.3; [04](04-ellesmereui-and-ui-suites.md) terms; [09](09-blizzard-frame-customization.md) section 11 | Covered and reframed: declared hook points, not "hook any function" (the literal reading is not best practice). |
| VaultUI: private APIs closed to plugins | [12](12-plugin-architecture-lua.md) sections 1, 2 | Covered: hygiene, not security. Upvalue privacy depends on an in-game check (section 3). |
| VaultUI: displays everything through VCL | [04](04-ellesmereui-and-ui-suites.md) feasibility verdicts; [09](09-blizzard-frame-customization.md) section 7.3; [15](15-standardui-prior-art-review.md) sections 3, 5.7 | Covered: VCL for VaultUI's own frames plus a skin layer for Blizzard frames using the same tokens. The catcher is exempt (notes 10, 13, 15). |
| Catcher: catches an error from any AddOn | [10](10-error-catcher-technical.md) sections 1 to 6 | Covered. Partly doable: uncaught errors only; AddOns loading earlier only by back-fill. |
| Catcher: movable, lockable, glowing bug button | [10](10-error-catcher-technical.md) section 11; [08](08-wow-rendering-capabilities.md) (glow technique); [11](11-error-catcher-naming.md) (icon follows name) | Covered. |
| Catcher: error window | [10](10-error-catcher-technical.md) sections 10, 11 | Covered. |
| Catcher, later: performance metrics and trends | [10](10-error-catcher-technical.md) section 8; [01](01-wow-forever-platform.md) section 7 | Covered (`C_AddOnProfiler`). |
| Catcher, later: Divide and Conquer | [10](10-error-catcher-technical.md) section 9 | Covered; the reload step is risky (section 3). |
| Catcher: clever name | [11](11-error-catcher-naming.md) | Covered. Owner chose Lightning Bug. |
| Research first, in `docs/research/` | Notes 01 to 15 and this note | Done. |
| A plan in `docs/plan/` | None | **Not covered yet** (next step per WORKLOG). |
| Numbered ADRs in `docs/decisions/` | ADR-0001, ADR-0002; [14](14-agentic-development-setup.md) section 6.4 (`record-decision` skill) | Partly: the eight owner answers have no ADRs yet. |
| Interview the owner | WORKLOG interview; open questions in every note; section 6 here | Partly. |
| Established monorepo patterns; build, deploy and tag workflows per AddOn | [13](13-monorepo-and-release-tooling.md) sections 4, 7, 10.3 | Covered. |
| Agentic-first, wowforeverguides prompts brought in for agent discovery | [02](02-wowforeverguides-and-ai-prompts.md); [14](14-agentic-development-setup.md) section 9 | Covered. Owner chose own adaptations with links plus a gitignored local sync. |
| Tooling: Bun, husky hooks in Bun TS, lint-staged, rumdl, Biome, Conventional Commits | [13](13-monorepo-and-release-tooling.md) sections 6, 10.7; [14](14-agentic-development-setup.md) sections 7.4, 8.4 | Covered. No rumdl config exists yet; all 15 notes fail only MD013 (line length). |
| Document as you go | `WORKLOG.md`; [14](14-agentic-development-setup.md) section 6.1 | Covered. |
| Correct the owner's terms | Terms sections in 01, 02, 04 to 15; [14](14-agentic-development-setup.md) section 6.5 (glossary); section 4 here | Covered. |
| Say when something is not doable or not best practice | Feasibility tables in 01, 04, 05, 06, 07, 09, 10, 12, 14, 15 | Covered. |
| Platform facts: Forever, Lua 5.1, Interface 16001 | [01](01-wow-forever-platform.md) sections 1 to 3 | Covered and verified. |
| The Midnight restriction summary the owner supplied | [01](01-wow-forever-platform.md) section 4 | Covered; the summary understates the restrictions (section 4). |
| Reuse of the owner's prior art (DaylightVault tooling, StandardUI, `!BugVault`) | [13](13-monorepo-and-release-tooling.md) section 6; [15](15-standardui-prior-art-review.md); [10](10-error-catcher-technical.md) section 10 | Covered. |

### 1.2 Gaps

| Gap | Why it matters | Where it is touched today |
|---|---|---|
| **VaultUI's own HUD frames** (unit frames, action bars, cast bars, buffs, nameplates) | The owner chose to replace the HUD from the start. That means secure templates built out of combat, hidden "twin" Blizzard bars for keybinds, state drivers or secure snippets, secret-accepting setters (`StatusBar:SetValue`, color curves, `...FromBoolean`), `AuraContainer` for buffs, and the nameplate driver. No note designs this. | [09](09-blizzard-frame-customization.md) sections 7.3, 8, 9 and the verdict table; [01](01-wow-forever-platform.md) section 4; [03](03-daylightui-study.md) section 3.10 (prior art) |
| **Standalone VCL in stores and launchers** | With VCL standalone, VaultUI (and third-party users) need it installed. Whether CurseForge, Wago and WoWInterface list a dependency relation for the Forever flavour, and whether their apps install it, is unverified; note 13 puts store uploads after 1.0. | [15](15-standardui-prior-art-review.md) section 6.5 (unverified); [13](13-monorepo-and-release-tooling.md) sections 3, 10.6 |
| **Localisation** | Three player-facing AddOns. No note decides string tables, load-on-demand locale files, extraction tooling or v1 languages. | Prior art only: [03](03-daylightui-study.md) sections 3.1, 5.3; [04](04-ellesmereui-and-ui-suites.md) feature matrix |
| **Secure versus unsecured region pools** | VCL pools every region. Which Blizzard pool constructors AddOns should use on Forever is left open by both notes that raise it. | [06](06-blizzard-ui-component-inventory.md) "Object pools and factories"; [08](08-wow-rendering-capabilities.md) recommended primitive set |
| **Profiles: import, export, sharing** | A suite that "completely customizes" needs a versioned, data-only profile string, migrations and maybe bundled Edit Mode layouts. Notes only describe how others do it. | [03](03-daylightui-study.md) section 3.5; [04](04-ellesmereui-and-ui-suites.md) "Profiles and import/export strings"; [12](12-plugin-architecture-lua.md) section 10 |
| **Gamepad support and accessibility** | DaylightUI made gamepad support a headline feature; Forever ships `Blizzard_Gamepad` and a `GamepadMainActionBar` Edit Mode system. Contrast, font scaling and colour-blind palettes are not discussed. | [03](03-daylightui-study.md) open question 6; [05](05-shadcn-base-ui.md) section 8 (keyboard only); [01](01-wow-forever-platform.md) section 7 |
| **One in-game verification plan** | About 40 probes are spread over notes 01, 08, 10, 12, 14 and 15, and the StandardUI Lab has never run. Several block design choices (section 3). | Open questions and verification sections of those notes |
| **Licence audit under MIT** | Owner chose MIT for everything. Embedded or referenced third-party pieces carry their own terms: LibEditMode (custom licence), CallbackHandler (BSD), LibStub, AceDB, Tailwind's palette (MIT notice), fonts (OFL or other), CheckThat (MIT), wowlua-ls (GPL-3.0, dev tool only). Superseded 2026-12-17: MIT for everything except the V2 palette data, which keeps its own license ([ADR-0024](../decisions/ADR-0024-v2-palette-data-keeps-its-own-license.md)) | [04](04-ellesmereui-and-ui-suites.md), [07](07-tailwind-design-tokens.md), [08](08-wow-rendering-capabilities.md), [12](12-plugin-architecture-lua.md), [14](14-agentic-development-setup.md), each in passing |
| **Migration from DaylightUI and `!BugVault`** | ADR-0002 asks the plan to consider importing comparable DaylightUI settings. Lightning Bug cannot read `BugVaultDB` unless it lists it. | ADR-0002 consequences; [11](11-error-catcher-naming.md) open questions; [10](10-error-catcher-technical.md) section 10 |

## 2. Contradictions between notes

| # | Topic | Conflict | Verdict and why |
|---|---|---|---|
| 1 | Number of Edit Mode systems | [04](04-ellesmereui-and-ui-suites.md) Verification item 7: 30 values. [01](01-wow-forever-platform.md) section 6 and [09](09-blizzard-frame-customization.md) section 4.1: 31. | **Both right for their build.** Checked: the DaylightUI pin (70205) has 30; the live `forever` branch (71427) has 31, adding `GamepadMainActionBar`. Use 31. The pin is stale: [08](08-wow-rendering-capabilities.md)'s "byte-identical except two FrameStrata lines" holds only for the files note 08 cites, not for the whole pin. This supports note 14's own API lookup CLI pinned to the live commit `28a0b34`. |
| 2 | `hooksecurefunc` on Blizzard frames | [04](04-ellesmereui-and-ui-suites.md) "Features VaultUI should plan for" item 6: skin with `hooksecurefunc` post-hooks only (EllesmereUI, BetterBlizzFrames). [03](03-daylightui-study.md) section 3.10: DaylightUI bans method hooks on game objects. | **[09](09-blizzard-frame-customization.md) sections 1.5 and 7 reconcile them, and are right:** post-hooks on Blizzard *global functions* are safe; hooks on *frame methods* (`SetPoint` on a frame) are risky per frame (DaylightUI saw the loot-roll column break; BlizzMove ships such hooks on panels). Rule for the plan: global post-hooks allowed; method hooks only with a written reason and an in-game test, enforced by a source scan as DaylightUI does. |
| 3 | Replace or restyle first | [03](03-daylightui-study.md) Summary: restyle and move Blizzard windows before replacing any. [09](09-blizzard-frame-customization.md) Summary and section 7.3: replace-first for hot HUD pieces. | **Not a real conflict:** note 03 speaks of windows (Character, Spellbook, Professions: replacement was DaylightUI's main bug source); note 09 of HUD pieces. The owner chose to replace the HUD from the start. Still open: which UI panels VaultUI replaces in v1. |
| 4 | How VCL is distributed | [05](05-shadcn-base-ui.md) terms table and open question 6 lean to an embedded LibStub copy; [12](12-plugin-architecture-lua.md) section 3.1 says LibStub fits VCL; [13](13-monorepo-and-release-tooling.md) sections 10.4 and 10.5 design an embed pipeline (consumer pin, embed-bump PRs, minor derived from `VERSION`). [15](15-standardui-prior-art-review.md) section 6.5 recommends standalone for v1. | **Note 15 is right, and the owner chose standalone.** A library that holds live widgets and ships textures upgrades badly in place, and embedded copies cannot find their own media without parsing `debugstack()`. Keep the LibStub registration for detection. Note 13's embed pipeline becomes phase 2; its store timing must change (section 1.2). |
| 5 | Menus | [06](06-blizzard-ui-component-inventory.md) Summary and "Forms" row: build on `Blizzard_Menu`, do not re-implement it. [01](01-wow-forever-platform.md) section 9: `MenuUtil` for VaultUI's options dropdowns. [15](15-standardui-prior-art-review.md) section 7 row 2: draw VCL's own `Menu`, `Select`, `DropdownMenu`; extend Blizzard's menus with `Menu.ModifyMenu`. [05](05-shadcn-base-ui.md) leaves it to a spike. | **Unresolved; needs the spike.** Note 15's verification shows there is no global menu-style setter, so tokens cannot restyle Blizzard menus wholesale, which favours own menus for VCL widgets. Note 06's evidence (Blizzard's guide says AddOns can insert into tagged menus without taint) favours `Menu.ModifyMenu` for unit and context menus that already exist. Likely answer: both, split by purpose. |
| 6 | Shape of behaviour props | [12](12-plugin-architecture-lua.md) section 11.2 example keeps the brief's `trigger = "click", action = function`. [05](05-shadcn-base-ui.md) section 11.3, [07](07-tailwind-design-tokens.md) section 15.3 and [15](15-standardui-prior-art-review.md) section 5.1: one callback prop per trigger (`onClick(widget, details)`). Declarative form differs three ways: 07 `action = { on = "Click", command = ... }`; 12 section 11.3 `action = { command = ..., args = ... }`; 15 `bindings = { ["shift-LeftButton"] = "vault.sortBags" }` plus `secureAction`. | **05 and 15 are right for code; note 12 says its own example is illustrative.** Owner decided functions plus named commands. Recommended single shape: `on<Event>` props with a `details` table; `bindings` mapping input to a command reference; a command reference as `{ command, args }` (note 12); `secureAction` for protected actions. Avoid "action" as a key except in `secureAction`. |
| 7 | Where the named-command registry lives | [15](15-standardui-prior-art-review.md) section 5.1: named actions are a VCL feature. [12](12-plugin-architecture-lua.md) section 12.1: a Commands service in VaultUI, plugins register through their handle. [07](07-tailwind-design-tokens.md) open questions: either. | **Open; needs an ADR.** A workable split: VCL defines the binding format and a small lookup interface (so third-party widgets work without VaultUI); VaultUI owns the registry, permissions and plugin registration, and plugs into VCL's interface. |
| 8 | Recipe key names | [05](05-shadcn-base-ui.md) sections 4.2, 10.5: cva's `variants`, `defaultVariants`, `compoundVariants`. [07](07-tailwind-design-tokens.md) section 12.5: keep StandardUI's `defaults`, `compound`. [15](15-standardui-prior-art-review.md) section 4.2: `compoundVariants` but keep `defaults`. | **Note 15's mix is best argued:** `defaults` also holds non-variant props (`radius`, `border`, `shadow`, `tone`), which cva's `defaultVariants` does not. Owner's call (it is naming). |
| 9 | Runtime radius | [07](07-tailwind-design-tokens.md) recommendations: a `radius.base` one-knob token. [08](08-wow-rendering-capabilities.md) Summary and ADR candidates: radius, shadow and blur are token-quantised; derive only at build time. [15](15-standardui-prior-art-review.md) section 6.3: sliced textures per scale step by default, quarter-disc pieces as a costly fallback for raw radii. | **08 and 15 are right about runtime limits.** One texture per radius step is cheap (3 regions per card); arbitrary radius costs about 28 regions per card. `radius.base` can exist as a build-time input, not a live slider, unless the owner accepts the pieces cost (section 6). |
| 10 | `PrivateSavedVariables` on Forever | [12](12-plugin-architecture-lua.md) section 10: unverified, worth a test. [10](10-error-catcher-technical.md): probably absent. [11](11-error-catcher-naming.md) Verification: string absent from the client binary. | **Absent.** Re-checked: 0 occurrences in the 71427 binary while three other directives appear twice each. Plan must not rely on private saved variables. |
| 11 | Whether ElvUI may be used as a reference | [04](04-ellesmereui-and-ui-suites.md) ElvUI "Licence and AI notice": ElvUI's `AGENTS.md` forbids use of the repository as AI input or reference without written permission; note 04 stopped reading and recommends listing ElvUI as off-limits for agents. [09](09-blizzard-frame-customization.md) sections 6.4, 7.1, 8 and the verdict table, and [12](12-plugin-architecture-lua.md) section 4.1, cite ElvUI source files with line ranges. | **Note 04's policy should win** (it respects the rights holder's stated terms). Notes 09 and 12 summarise behaviour and copy no code, but they used ElvUI as reference material. Owner to confirm the policy; then either mark the ElvUI-derived passages as such or replace them with other evidence (BlizzMove, MoveAny, DaylightUI, Blizzard source), and add ElvUI to the agents' off-limits list. |
| 12 | Agent instruction files | [14](14-agentic-development-setup.md) section 2: `AGENTS.md` as the tool-neutral source with `CLAUDE.md` importing it, reversing the owner's Claude-only rule from vanishs-vault. Owner (WORKLOG): Claude Code only. | **Owner's answer governs.** With one agent, `CLAUDE.md` alone suffices; keeping `AGENTS.md` costs little but adds a second file. Record either way in an ADR, since note 14 framed it as a reversal. |
| 13 | `secret == nil` | [14](14-agentic-development-setup.md) section 7.2: DaylightUI's stub comment says it errors; wowlua-ls's docs say it is allowed. | **Unresolved; lean to "errors".** The wiki's restriction list bans comparisons on secrets and gives no `nil` exception. Until a probe settles it, the lint rule should be: never compare a possibly secret value; check `issecretvalue` first (itself flagged by notes 02 and 10 as needing a `pcall` until tested). |
| 14 | Naming of extension points | [01](01-wow-forever-platform.md) section 8: "callbacks" or "VaultUI events". [03](03-daylightui-study.md): "extension points". [04](04-ellesmereui-and-ui-suites.md): callbacks, events or filters. [12](12-plugin-architecture-lua.md): "hook points" (events, filters, slots, style claims). [15](15-standardui-prior-art-review.md): callbacks, events or filters. | **Pick one umbrella word for the glossary.** All agree that bare "hook" must mean `hooksecurefunc`/`HookScript`. Note 12's taxonomy is the most complete; its umbrella "hook points" reuses the word the others avoid. Suggest "extension points" as the umbrella, with note 12's four kinds under it. |

Smaller points that read as conflicts but are not: note 10 says a `!` folder loads first "in practice", note 11 says "partly" because `!!TOGT` uses `!!`; note 10 already notes that `!!` names sort earlier. Note 10 calls the name "Bug Vault" free without a store check; note 11 checked the stores, and the owner chose Lightning Bug. Note 01 recommends a Settings canvas category opening VaultUI's own window; note 02 reports the site's vertical-layout template; these serve different purposes.

## 3. Load-bearing claims still weak or unverified

| Claim | Relied on by | Status | How to settle |
|---|---|---|---|
| Secure snippets, state drivers and the restricted environment work for AddOns on 71427 | Replaced HUD (owner decision): action bars, unit frames, paging; note 02's site bans snippets | Unverified ([01](01-wow-forever-platform.md) open questions; [02](02-wowforeverguides-and-ai-prompts.md)) | In-game probe: a `SecureHandlerStateTemplate` with a state driver and a snippet, in and out of combat |
| `UnitHealth` and similar are secret always, not only in combat | Own unit frames | Docs flag it; [14](14-agentic-development-setup.md) open question 4 asks | Probe out of combat with `issecretvalue` |
| AddOn code cannot reload the UI from a button (`ADDON_ACTION_BLOCKED` on reload) | Bisect design (secure macro button) | One recorded comment in an installed library ([10](10-error-catcher-technical.md) section 9) | Probe `ReloadUI()` and `C_UI.Reload()` from a click, a slash command and a timer |
| The `debug` library is absent, so upvalues are private | Plugin privacy model | Reported ([12](12-plugin-architecture-lua.md) in-game check 1); Blizzard code makes no `debug.*` calls ([01](01-wow-forever-platform.md) Verification) | Probe `type(debug)` |
| Texture regions of a protected frame can be re-anchored and resized in combat | VCL renderers on secure widgets | Unverified ([15](15-standardui-prior-art-review.md) sections 2.4, 6.6) | Lab tile: re-place regions on a secure button in combat |
| One-texture slice corners scale predictably with margins and UI scale; `SetGradient` spans a sliced texture | Default Box renderer; build-time asset pipeline | Unverified ([15](15-standardui-prior-art-review.md) section 2.4; [08](08-wow-rendering-capabilities.md)) | Lab tiles at UI scales 0.64 and 1.0 |
| `SetSVG` and `VectorGraphics` load and render on Forever | Glyphs, icons | In the API docs; no Blizzard file uses SVG ([08](08-wow-rendering-capabilities.md) Verification) | One SVG Lab tile |
| `secret == nil` errors; `issecretvalue` accepts secrets from tainted callers | Lint rules, catcher's secret handling | Disputed (section 2, row 13); doc flag oddity ([02](02-wowforeverguides-and-ai-prompts.md), [10](10-error-catcher-technical.md) section 6) | Probe both under a restriction |
| LibEditMode does not taint Edit Mode on Forever | Movers for VaultUI's own frames inside Edit Mode | Ships for Forever; taint unmeasured ([01](01-wow-forever-platform.md), [09](09-blizzard-frame-customization.md)) | Probe with `taintLog` on, then use protected actions |
| Writing Edit Mode layouts taints until reload | Edit Mode policy | From DaylightUI and community reports ([03](03-daylightui-study.md) section 3.9, [09](09-blizzard-frame-customization.md) section 4.2) | Probe `C_EditMode.SaveLayouts` then a protected action |
| Download sites and launchers install a declared dependency for Forever | Standalone VCL (owner decision) | Unverified ([15](15-standardui-prior-art-review.md) section 6.5) | Check CurseForge, Wago and WoWInterface project settings and their apps |
| `ScriptErrorsFrame.errorData` is readable for back-fill | Catcher seeing errors from earlier-loading AddOns | Unverified ([10](10-error-catcher-technical.md) section 2) | Probe after a forced early error |
| `!` sorting: byte order, case handling, `!!` before `!` | Catcher loading early | Community evidence; Bugsy probe on 71309 ([10](10-error-catcher-technical.md) section 5, [11](11-error-catcher-naming.md)) | Probe with three dummy `!` AddOns |
| Custom `X-` TOC fields are returned by `C_AddOns.GetAddOnMetadata` for own AddOns | Plugin manifest ([12](12-plugin-architecture-lua.md) section 9), library pin display ([13](13-monorepo-and-release-tooling.md) section 10.4) | Strong indirect evidence (BigWigs loader on Forever) | Probe once |
| Restricted-state CVars can force secret behaviour outside raids | Testing secrets without a raid | Unverified ([01](01-wow-forever-platform.md) section 4) | Probe |
| `GameTooltip:Set*` go through secure delegates | Tooltip skinning | No source ([09](09-blizzard-frame-customization.md) Verification) | Read `forever` tooltip source; probe |
| Frame-method `SetPoint` hooks break specific Blizzard frames | Hooking policy (row 2) | Behavioural, from DaylightUI's changelog ([09](09-blizzard-frame-customization.md) section 1.5) | Taint log during a loot roll with and without the hook |
| Packager staging recipe; `luac5.1` on the runner; `!` in a release-please path and tag | Release pipeline for `!LightningBug` | Unverified ([13](13-monorepo-and-release-tooling.md) open question 10) | Dry run on a scratch repository |
| CurseForge's Forever game type ID 88568 | Store uploads | From source code only ([13](13-monorepo-and-release-tooling.md) section 3) | Check the CurseForge API with a token |
| Ketho's annotations cover Forever-only APIs | LuaLS type check in CI | Predate Forever ([13](13-monorepo-and-release-tooling.md) section 8.2) | Diff annotations against the live API docs |
| Performance figures (OKLCH conversion, hook dispatch, region counts) | Token pipeline, plugin dispatch, renderer budgets | Measured in LuaJIT or PUC Lua, or arithmetic, not in the client ([07](07-tailwind-design-tokens.md) section 13.4, [12](12-plugin-architecture-lua.md) section 7, [15](15-standardui-prior-art-review.md) section 6.3) | Re-measure in the Lab with `debugprofilestop` and `C_AddOnProfiler` |
| A reduced-motion setting AddOns can read | Motion default | Unknown ([08](08-wow-rendering-capabilities.md), [15](15-standardui-prior-art-review.md)) | Search CVars; otherwise own toggle |
| `EnableKeyboard`, `SetPropagateKeyboardInput`, `SetRoundLayoutToNearestPixel` are restricted only in combat on protected frames | Keyboard support, pixel snapping | Reasoned from doc flags ([15](15-standardui-prior-art-review.md) Verification) | Probe |
| Tailwind v4 palette values; animation curves and `Play(reverse)` | Palette, motion tokens | Unverified ([07](07-tailwind-design-tokens.md)) | Matters only if the palette or reverse animations are adopted |

## 4. The owner's terms, corrected

One table for all notes. "Notes" lists where each correction is made or used.

| Owner's term | Proper Lua or WoW term | Why | Notes |
|---|---|---|---|
| "FrameXML API" | The **WoW API** (global functions, `C_*` namespaces) and the **widget API** (frame, texture, font string methods); **FrameXML** is Blizzard's own UI code in the `Blizzard_*` AddOns | You call the APIs and hook FrameXML; replacing FrameXML functions taints | 01, 12 |
| "components" | **Widgets** built from widget types (`Frame`, `Button`, `EditBox`, `StatusBar`), **regions** (`Texture`, `FontString`, `MaskTexture`) and **templates** | A component is a Lua constructor; there is no DOM | 06, 15 |
| "props" | An **options table** passed to a constructor, then **setter methods**; never "attributes" | No re-render; "attributes" are secure-frame `SetAttribute` values with combat rules | 01, 05, 08, 12, 15 |
| "action" (a function the styler passes) | A **callback** (function value) or **script handler**; **secure action** only for casting, using items and targeting | "Action" means action-bar slots and secure `type` attributes; behaviour comes from the host AddOn, not the styler | 01, 05, 07, 15 |
| "trigger" (for example a click) | A **script handler** (`OnClick`, `OnEnter`); a **game event** (`RegisterEvent`) for state changes | The web calls both "events"; WoW splits them. In Base UI, "Trigger" is also a part name | 01, 05, 07, 12, 15 |
| "raw Lua" | A **Lua source string** compiled with `loadstring`, versus a **function value** (closure) | Strings lose locals, tooling and attribution, gain no power; only serialisation favours them | 01, 05, 07, 12, 15 |
| "optional dependency" | `## OptionalDeps` (load order only), `## Dependencies` (required), an **embedded** LibStub copy, or a **store relation** | Four mechanisms; "optional" means the other AddOn must work without it | 01, 05, 13, 15 |
| Tailwind's "action system" and "component system" | Not Tailwind ideas. Nearest: **state variants** (`hover:`, `data-[state=open]:`), **recipes** (cva), a **command registry**, **secure attributes** | Tailwind has utilities, theme variables and variants | 06, 07, 15 |
| "color system" | **Design tokens**: a palette plus semantic tokens with `-foreground` pairs and an opacity modifier | Names a concrete structure | 07 |
| "classes" (utility strings) | **Utility strings**, compiled to tables, optional | In WoW "class" means character class | 07 |
| "responsive", "dark mode" | **UI scale** and effective scale; **token modes** (themes) | No viewport breakpoints or media queries | 07, 08 |
| "gradients" | **Two-colour vertex gradients** (`SetGradient`); more stops need several textures or baked art | No CSS gradients, no conic, refuses secrets | 07, 08 |
| "textures" | A texture **file**, an **atlas** entry, or a `Texture` **region** | Three different things | 08 |
| "animations" | **AnimationGroup** and **Animation** objects | Layout properties cannot be animated | 08, 15 |
| "glowing bug icon" | ADD-blend glow texture with a looping **Alpha** animation (Blizzard's glow-emitter pattern) | Names the technique | 08, 10, 11 |
| "z-index" | Frame **strata**, frame **level**, draw **layer**, **sublevel** | Four levels of stacking | 08 |
| "px" | **UI units**; physical pixels only through pixel-scale maths | UI scale changes the mapping | 07, 08 |
| "windows" | **Frames**; Blizzard windows are **UI panels** placed by UIParent's panel manager; HUD pieces are **Edit Mode systems** | Each kind moves by a different mechanism | 01, 08, 09, 12 |
| "styles" (of windows and frames) | A **style** (tokens, recipes, renderers) for VCL widgets; **skinning** (editing regions) or **replacing** for frames others own | Skinning others' frames is taint-sensitive | 01, 08, 09, 15 |
| "move any and all windows" | Reposition with `SetPoint`/`StartMoving` (own and insecure frames), Edit Mode layouts (Edit Mode systems); never protected frames in combat, never forbidden frames | "Allowed" does not mean "any time" | 01, 09 |
| "internal API, also used by plugin authors" | A versioned **public plugin API** (a facade), separate from **internals** | One stable surface; internals stay unreachable | 03, 12 |
| "hooks" in all internal code | **Extension points** (events, filters, slots, style claims); a WoW **hook** is a post-hook with `hooksecurefunc` or `HookScript` | Not React hooks; not "hook any function" | 01, 03, 04, 09, 12, 15 |
| "inject their own code and calls" | **Register callbacks** through a plugin handle | No code injection | 12 |
| "plugin" | A separate **AddOn** declaring `## Dependencies: VaultUI`, versus a **module** inside VaultUI; not a Claude Code plugin | The AddOn list, not VaultUI, loads plugins | 01, 12, 14 |
| "private APIs closed" | **File-local** variables, **upvalues**, the private namespace (`local addonName, ns = ...`): "not exported" | Lua has no access modifiers; hygiene, not security | 01, 12, 14 |
| "black box" (secret values) | **Secret values**: tainted code may store, pass and display them, not compare, do arithmetic, index or truth-test booleans | Names the API (`issecretvalue`, `C_Secrets`) | 01 |
| "locked during encounters" | Secret during any combat, encounters, keystone runs and PvP; some values always; combat log always closed | The brief's summary understates it | 01 |
| "repositioning Blizzard UI is allowed" | Allowed by policy, but protected frames cannot move in combat | Taint and combat lockdown still apply | 01, 09 |
| "thrown" (an error) | **Raised** (by `error()` or the engine) and routed to the **global error handler** | Lua vocabulary | 10, 11 |
| "catches" | An **error handler** (`seterrorhandler`); `pcall`/`xpcall` inside own code | Errors inside another AddOn's `pcall` never reach the handler | 01, 10 |
| "any AddOn" | Every **uncaught** error, from the catcher's load onward (earlier ones by back-fill); blocked actions are **events**, not errors | Sets the right expectation | 01, 10 |
| "button on screen", "window" | A `Button` frame; a `Frame` | WoW object names | 10, 11 |
| "movable, lockable" | `SetMovable` plus `RegisterForDrag`, with a saved lock flag that turns dragging off | Names the API | 10, 11 |
| "performance metrics" | `C_AddOnProfiler` metrics and `debugprofilestop` timings | Always-on engine data | 01, 10 |
| "Divide and Conquer" | **Bisecting** AddOns (delta debugging) | Standard term | 06, 10 |
| "enables and disables AddOns" | Changes the enabled state **for the next load** (`C_AddOns`, `SaveAddOns`), per character; every step needs a reload | Lua cannot unload code | 01, 10, 12 |
| the catcher's "name" | The **folder name** is identity (SavedVariables file, enable state); `## Title` is display | Renaming after release loses data | 10, 11 |
| "build", "deployment" | **Package** (zip), **release** (tag), **publish** (upload to stores) | Distinct steps | 13 |
| "TOC token substitution" | The packager's **keyword substitution** (`@project-version@`) | Tool term | 13 |
| "versions of WoW" | **Game flavour** or game type (`camelot`, alias `forever`), **Interface** number (16001), **game version** (1.60.1) | Each system uses its own | 01, 13 |
| "library version" | Release version versus LibStub **major** (in the name, `-1.0`) and **minor** (integer) | Different numbers | 13, 15 |
| "package.json" | The `.toc` file | Manifest equivalent | 13 |
| "AI prompts" | Project instructions (`CLAUDE.md`, `AGENTS.md`), **rules**, **skills** | Claude Code vocabulary | 02, 14 |
| "slash commands" (for agents) | **Skills** | In WoW, slash commands are chat commands | 14 |
| "workflows" | GitHub Actions workflows versus Claude Code workflows | Same word, two tools | 14 |
| "spec" | Prose spec plus LuaLS `---@meta` contract files | The Lua `.d.ts` | 14, 15 |
| "slot" (StandardUI) | A child container in VCL; in WoW usually an equipment, bag or action slot | Define once; VCL has an `ItemSlot` | 15 |
| EllesmereUI "supports all versions" | Supports Midnight retail 12.x and Forever only | Factual correction | 04 |

## 5. Decisions the plan needs (candidate ADRs)

### 5.1 Answered by the owner, waiting for an ADR

| Decision | Owner's answer (WORKLOG) | Research support | Consequences the ADR should record |
|---|---|---|---|
| Error catcher name | Lightning Bug, folder `!LightningBug` | [11](11-error-catcher-naming.md) top pick | `LightningBugDB`, `/lightningbug` and `/lbug`; `## Category: Development Tools`; what happens to `!BugVault` data; release-please component name for a `!` folder (section 3) |
| HUD strategy | Replace from the start | [09](09-blizzard-frame-customization.md) section 7.3 (replace-first); [03](03-daylightui-study.md) warns replacement is the main bug source | Secure templates built out of combat; park Blizzard frames; secret-safe setters; `AuraContainer` for buffs; Edit Mode no longer places replaced pieces. Needs the HUD research gap (section 1.2) |
| VCL delivery | Standalone AddOn, embedding later | [15](15-standardui-prior-art-review.md) section 6.5 | Still registered with LibStub as `VaultComponentsLib-1.0`; VaultUI declares `## Dependencies: VaultComponentsLib`; note 13's embed pipeline moves to phase 2; VCL must be on stores when VaultUI is |
| Target clients | Forever only, with a seam for Midnight retail | [01](01-wow-forever-platform.md); [04](04-ellesmereui-and-ui-suites.md); [15](15-standardui-prior-art-review.md) section 4.2 | Plain `Name.toc` with `16001` (not `_Forever.toc`, [13](13-monorepo-and-release-tooling.md) section 2); one capability module for client checks |
| Licence | MIT for everything | [03](03-daylightui-study.md) open question 9 | Third-party embeds keep their own licences in `libs/`; licence audit gap (section 1.2) |
| Behaviour props | Functions plus named commands; no code strings | [05](05-shadcn-base-ui.md) section 11; [07](07-tailwind-design-tokens.md) section 15; [12](12-plugin-architecture-lua.md) section 11; [15](15-standardui-prior-art-review.md) section 5.1 | Prop shape and registry home still open (section 2, rows 6 and 7) |
| wowforeverguides material | Original adaptations with links, plus a gitignored local sync | [02](02-wowforeverguides-and-ai-prompts.md) options B and C | No verbatim text in the repository; `scripts/wfg-sync.ts` writes to a gitignored cache |
| Agent tools | Claude Code only | [14](14-agentic-development-setup.md) section 4 (other agents) becomes moot | Whether `AGENTS.md` exists at all (section 2, row 12) |

### 5.2 Still open

| ADR topic | Options in the research | Research favours |
|---|---|---|
| Edit Mode policy for systems VaultUI does not replace | Cooperate (share strings, open Edit Mode); write layouts out of combat plus reload; `SetPointBase` overrides; take over | Never `SetPoint` Edit Mode systems; offer an Edit Mode share string; optionally one layout write out of combat per session with a reload prompt ([09](09-blizzard-frame-customization.md) section 12) |
| Movers for VaultUI's own frames | Own proxy-handle movers; embed LibEditMode; both | One mover UI with per-kind placement strategies and proxy handles; LibEditMode only if its taint probe passes ([09](09-blizzard-frame-customization.md)). Superseded 2026-12-17: we build our own movers, no LibEditMode ([ADR-0021](../decisions/ADR-0021-build-our-own-unless-noted.md)) |
| Combat queues | Per-feature handling; shared `AfterCombat`/`AfterRestrictions` queues | Shared queues, built first ([03](03-daylightui-study.md), [09](09-blizzard-frame-customization.md)) |
| Skinning rules and hooking policy for frames not replaced | Free hooking; global post-hooks only; method hooks with reasons | Global post-hooks; alpha not `Hide`; own overlay frames; no field writes; method hooks only with a written reason, enforced by a source scan ([09](09-blizzard-frame-customization.md) section 7.2; section 2, row 2 here) |
| Which UI panels to replace versus restyle in v1 | Restyle all; replace some (Character, Spellbook, bags) | Restyle and move first; replace case by case ([03](03-daylightui-study.md)) |
| Menus | Own menus in VCL; wrap `Blizzard_Menu`; both | Both, split by purpose, after the spike (section 2, row 5) |
| VCL adopts StandardUI contracts | Adopt as contract 0.1 with renames; rewrite | Adopt: `VaultComponentsLib-1.0`, `VCL.*`, `/vcl`, Base style only, per-host fallback style, error forwarding to `geterrorhandler()` ([15](15-standardui-prior-art-review.md) sections 4.2, 8) |
| Recipe naming and resolution order | cva names; StandardUI names; mix | Mix (`defaults`, `compoundVariants`) and note 15's corrected nine-step order fixing two hover bugs ([15](15-standardui-prior-art-review.md) section 4.3) |
| Token model | Tables only; utility strings only; tables canonical with optional strings | Tables canonical; strings optional sugar compiled by Bun at build time ([07](07-tailwind-design-tokens.md) section 12.5) |
| Palette | Tailwind's (MIT notice); own; semantic tokens only | Owner's choice; OKLCH maths at build time ([07](07-tailwind-design-tokens.md)). Superseded 2026-12-17: the owner's V2 Color Palette, with themes from any family ([ADR-0023](../decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md)) |
| Surface drawing and asset pipeline | Quarter-disc pieces; one texture plus masks; one-texture slicing; SVG | Sliced textures per scale step generated by Bun at build time, pieces as fallback; final after the Lab run ([08](08-wow-rendering-capabilities.md), [15](15-standardui-prior-art-review.md) section 6.3) |
| Layout engine scope | Flexbox subset; stacks only; build on Blizzard's `LayoutFrame` | Row and column stacks with gap, padding, align, justify; never measure parts that can show secrets ([15](15-standardui-prior-art-review.md) section 6.4) |
| Motion system | Transitions only; tokens plus AnimationGroup presets | Duration and easing tokens, enter and exit presets, no per-component `OnUpdate`, reduce-motion toggle ([07](07-tailwind-design-tokens.md) section 14.3, [08](08-wow-rendering-capabilities.md), [15](15-standardui-prior-art-review.md) section 5.2) |
| Region pooling | Per-widget regions; pools from day one | Pools from day one, resolved recipes shared, setters skipped when unchanged ([08](08-wow-rendering-capabilities.md), [15](15-standardui-prior-art-review.md) section 6.1); which pool constructor is a gap |
| Plugin architecture | Open namespace (ElvUI, DaylightUI); capability handles | Per-plugin handles via `VaultUI.Register`, declared extension points, `xpcall` per callback with a circuit breaker, `X-VaultUI-*` TOC manifest ([12](12-plugin-architecture-lua.md)) |
| Plugin API versioning | Start at 1.0; start at 0.x | 0.x until the first plugin set ships; major and minor levels with adapters and a deprecation table ([12](12-plugin-architecture-lua.md) section 8) |
| First-party features inside VaultUI or separate AddOns | All inside; all separate; mixed | Services and small features inside; options and large features as load-on-demand AddOns ([12](12-plugin-architecture-lua.md) section 12.1) |
| Plugin settings and profiles | Shared `VaultUIDB`; own SavedVariables; hybrid | Hybrid: look settings in a per-plugin slice of the profile, bulk data in the plugin's own SavedVariables ([12](12-plugin-architecture-lua.md) section 10) |
| Plugins touching Blizzard frames | Allowed; only through VaultUI events | Only the kernel touches Blizzard functions and republishes as VaultUI events ([09](09-blizzard-frame-customization.md) section 11, [12](12-plugin-architecture-lua.md) section 5.1) |
| Catcher and BugGrabber | Replace BugGrabber; display mode; shim | Display mode when BugGrabber is present, capture mode with chaining otherwise; no shim in v1 ([10](10-error-catcher-technical.md) section 4). Superseded 2026-12-17: Lightning Bug replaces BugGrabber and offers to turn it off ([ADR-0022](../decisions/ADR-0022-lightning-bug-replaces-buggrabber.md)) |
| Catcher defaults | Hide Blizzard's error popups; capture locals | Hiding opt-in; locals off; caps of 250 problems, 150 new per session, 5 samples ([10](10-error-catcher-technical.md) section 7) |
| Catcher dependencies | Uses VCL; independent | Capture core with no dependencies; window may use VCL lazily with a fallback ([10](10-error-catcher-technical.md), [13](13-monorepo-and-release-tooling.md) section 10.8, [15](15-standardui-prior-art-review.md) section 6.7) |
| Bisect reload | Reload from AddOn code; secure macro button | Secure button running `/reload` ([10](10-error-catcher-technical.md) section 9), pending the probe |
| Release tooling | Packager only; DaylightVault scripts; hybrid | release-please manifest mode, Bun TS build (port of `build.py`), packager as uploader on a staged folder ([13](13-monorepo-and-release-tooling.md) option c) |
| Release token | `GITHUB_TOKEN`; PAT; GitHub App | GitHub App ([13](13-monorepo-and-release-tooling.md); needs the organization owner) |
| Store strategy and timing | Stores after 1.0; with the first release | Note 13 says after 1.0; the standalone-VCL decision argues for VCL and VaultUI together (section 1.2) |
| Agent setup | Rules, skills, subagents, hooks as in note 14 | Facts in rules, procedures in skills at the root, five subagents, luacheck hook, own API lookup CLI pinned to `28a0b34` replacing DaylightUI's 70205 pin ([14](14-agentic-development-setup.md); section 2, row 1 here) |
| Headless test harness | busted; own stub like DaylightUI's; CheckThat | One-day CheckThat spike, then decide; keep the StandardUI Lab's stub harness for renderers ([14](14-agentic-development-setup.md) section 7.2, [15](15-standardui-prior-art-review.md) section 2.2) |
| Agent sources policy | Any public source; restricted list | DaylightUI and EllesmereUI read-only to learn; ElvUI off-limits; no verbatim wowforeverguides text ([02](02-wowforeverguides-and-ai-prompts.md), [04](04-ellesmereui-and-ui-suites.md), [14](14-agentic-development-setup.md)) |
| Suite listing name | "VaultUI" alone; a distinct listing word | "Vault" is a weak search word on stores (Great Vault); decide how the family is listed ([11](11-error-catcher-naming.md)) |
| Glossary umbrella terms | "hooks"; "hook points"; "extension points"; "callbacks" | "Extension points" (section 2, row 14) |
| Markdown lint config | rumdl defaults; project config | A `.rumdl.toml` that relaxes or drops MD013, since every note breaks it and tables cannot wrap |
| Localisation | None in v1; English plus string tables; load-on-demand locale AddOn | Not researched (section 1.2) |

## 6. Questions only the owner can answer

Answered already (WORKLOG, 2026-12-17): catcher name, HUD replacement, VCL delivery, clients, licence, behaviour props, wowforeverguides, agent tools. Still open:

### Scope and product

1. Which Blizzard windows (Character, Spellbook, Professions, bags, chat) does v1 replace, and which only restyle and move? Which come first? ([03](03-daylightui-study.md), [09](09-blizzard-frame-customization.md))
2. Must anything be movable during combat? ([01](01-wow-forever-platform.md), [09](09-blizzard-frame-customization.md))
3. For Edit Mode systems VaultUI does not replace: cooperate (share strings, open Edit Mode), write layouts with a reload prompt, or take over? ([09](09-blizzard-frame-customization.md) open questions)
4. Is gamepad support in scope, and when? Keyboard navigation in v1 (menus, tabs, forms out of combat) or mouse plus edit boxes only? ([03](03-daylightui-study.md), [05](05-shadcn-base-ui.md), [15](15-standardui-prior-art-review.md))
5. Which languages at launch?
6. Should VaultUI import DaylightUI settings for switching players, and support DaylightUI plugins at all? (ADR-0002; [03](03-daylightui-study.md) recommends no plugin compatibility)
7. Profile sharing: text strings only, or also a preset website? Should plugin settings travel in profiles? ([04](04-ellesmereui-and-ui-suites.md))

### Look and feel

1. May players pick any radius (a slider), or are scale steps enough? Is token-quantised radius, shadow and glow acceptable? ([08](08-wow-rendering-capabilities.md), [15](15-standardui-prior-art-review.md))
2. Palette: Tailwind's (with its MIT notice), an own palette, or semantic tokens only? Utility strings at all? An OKLCH color picker for players? ([07](07-tailwind-design-tokens.md)) Answered 2026-12-17: the owner's V2 Color Palette; players pick a family or a hex color for the accent and surface ([ADR-0023](../decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md)).
3. Which fonts (and their licences), and a classic Friz Quadrata theme? ([08](08-wow-rendering-capabilities.md))
4. Motion on by default with a reduce toggle? Minimum UI scale and resolution for pixel-perfect output? ([08](08-wow-rendering-capabilities.md))
5. Is a Blizzard-look built-in VCL style wanted, or is neutral Base enough until VaultUI's style exists? ([15](15-standardui-prior-art-review.md))
6. Bun-generated textures, or hand-made art? ([08](08-wow-rendering-capabilities.md))
7. Recipe key names: cva, StandardUI or the mix? ([15](15-standardui-prior-art-review.md))

### Library and plugins

1. "Optional dependency": must other authors' AddOns also work with VCL absent, or only with VaultUI absent? ([15](15-standardui-prior-art-review.md) open question 3)
2. May another suite register a global VCL style that replaces VaultUI's look, or is VaultUI the only global styler? ([15](15-standardui-prior-art-review.md))
3. Plugin threat model: accident-proofing only, or defence against hostile plugins? ([12](12-plugin-architecture-lua.md))
4. May plugins touch Blizzard frames directly, or only through VaultUI events? Which extension-point kinds ship in v1 (including "around" hooks and stand-ins)? ([12](12-plugin-architecture-lua.md))
5. First-party features: inside VaultUI or separate AddOns? Plugin API starting at 0.x? Plugin naming rule enforced? Version exchange over addon messages? Deprecation window? ([03](03-daylightui-study.md), [12](12-plugin-architecture-lua.md))

### Error catcher

1. With BugGrabber and BugSack installed: display mode only, or offer to retire them? ([10](10-error-catcher-technical.md)) Answered 2026-12-17: offer to turn them off ([ADR-0022](../decisions/ADR-0022-lightning-bug-replaces-buggrabber.md)).
2. Hide Blizzard's Lua error window and blocked-action popup by default, or only on request? Capture local variables by default? ([10](10-error-catcher-technical.md))
3. Migrate the old `!BugVault` data (`BugVaultDB`), or start clean? ([10](10-error-catcher-technical.md), [11](11-error-catcher-naming.md))
4. Show the family by name or by tag line, and in which AddOn-list category? ([11](11-error-catcher-naming.md))

### Repository, stores and process

1. Reserve the names on CurseForge, Wago and WoWInterface now (owner accounts), and run a trademark search? How should the suite be listed given the "Vault" search problem? ([11](11-error-catcher-naming.md))
2. GitHub App or personal token in `V2-VanishsVault` (needs the organization owner)? Alpha builds on stores? Publish VCL and VaultUI to stores together at first release? ([13](13-monorepo-and-release-tooling.md))
3. Confirm ElvUI as off-limits for agents, and decide what happens to the ElvUI-derived passages in notes 09 and 12. ([04](04-ellesmereui-and-ui-suites.md))
4. Keep an `AGENTS.md`, or `CLAUDE.md` only? Who bumps the Blizzard API pin after each client patch? ([14](14-agentic-development-setup.md))
5. When can you run the StandardUI Lab and an in-game probe session? Only you can run the client; most open drawing and taint questions wait on it. ([15](15-standardui-prior-art-review.md) open question 1; section 3 here)

## Sources

Project files:

- [`../plan/BRIEF.md`](../plan/BRIEF.md)
- [`../WORKLOG.md`](../WORKLOG.md) (owner interview, 2026-12-17)
- [`../decisions/ADR-0001-record-architecture-decisions.md`](../decisions/ADR-0001-record-architecture-decisions.md), [`../decisions/ADR-0002-build-our-own-suite-instead-of-daylightui.md`](../decisions/ADR-0002-build-our-own-suite-instead-of-daylightui.md)

Research notes checked:

- [01 WoW: Forever platform](01-wow-forever-platform.md)
- [02 wowforeverguides and AI prompts](02-wowforeverguides-and-ai-prompts.md)
- [03 DaylightUI study](03-daylightui-study.md)
- [04 EllesmereUI and other UI suites](04-ellesmereui-and-ui-suites.md)
- [05 shadcn/ui and Base UI](05-shadcn-base-ui.md)
- [06 Blizzard UI component inventory](06-blizzard-ui-component-inventory.md)
- [07 Tailwind design tokens](07-tailwind-design-tokens.md)
- [08 WoW rendering capabilities](08-wow-rendering-capabilities.md)
- [09 Blizzard frame customization](09-blizzard-frame-customization.md)
- [10 Error catcher, technical](10-error-catcher-technical.md)
- [11 Error catcher naming](11-error-catcher-naming.md)
- [12 Plugin architecture in Lua](12-plugin-architecture-lua.md)
- [13 Monorepo and release tooling](13-monorepo-and-release-tooling.md)
- [14 Agentic development setup](14-agentic-development-setup.md)
- [15 StandardUI prior-art review](15-standardui-prior-art-review.md)

Written after this cross-check and not covered by it: [16 Textures, gradients and animation](16-textures-gradients-animation.md) (2026-12-17), and notes [17](17-legible-font-set-and-licences.md) to [21](21-glows-alerts-and-lueur.md) (2026-12-18). Notes 17 to 21 were each fact-checked on 2026-12-18 (their Verification sections), and the corrections were carried into [the media spec](../plan/vcl-media.md) (section 14.3) and ADR-0045 to ADR-0051.

Ground truth used for this note:

- DaylightUI pin: `~/Developer/Game Mods/DaylightUI/tests/blizzard/api/EditModeManagerConstantsDocumentation.lua` (Gethe/wow-ui-source `e3ecc27`, build 70205)
- Gethe/wow-ui-source, branch `forever`: <https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/EditModeManagerConstantsDocumentation.lua> (fetched 2026-12-17; build 71427)
- Installed Forever client binary, build 71427 (`/Volumes/FTL/Gaming/World of Warcraft/_forever_/World of Warcraft.app`), string counts only
- warcraft.wiki.gg, Secret Values: <https://warcraft.wiki.gg/wiki/Secret_Values> (fetched 2026-12-17)
- `rumdl check` on `docs/research/*.md` (no project configuration)
