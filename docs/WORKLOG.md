# Work log

A running record of where the work stands, newest first, so a paused session (human or agent) can pick up without losing anything. Decisions are not recorded here: they live in [`decisions/`](decisions/). Findings live in [`research/`](research/).

## 2026-12-21

### Session 30: settings pages, the minimap button and icon sets

- The owner asked for six things (spec [settings-minimap-icons.md](plan/settings-minimap-icons.md)). Decisions: [ADR-0088](decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) (pages), [ADR-0089](decisions/ADR-0089-our-own-minimap-button.md) (minimap button), [ADR-0090](decisions/ADR-0090-icon-sets-for-the-game-windows.md) (icon sets). Findings: [research 26](research/26-minimap-game-windows-and-icon-sets.md).
- Pages (ADR-0088): Appearance holds the colors and a Motion section (Reduce motion moved from the Motion page) and lost its Buttons, Sizes, Text and Surfaces examples; Fonts is titled Font Manager; `Pages/Motion.lua` became the Animation developer page (`animation`, order 165, sections effects, bars, presets, bar-textures, glows); Components gained the Focused row, the size numbers and the line-spacing paragraph. Old ids resolve through `Window.Resolve` in `Core/Window.lua` (`motion` to `appearance#motion`, `motion#<stage>` to `animation#<stage>`), `AddPage` refuses alias ids, and the new `addons/VaultUI/contracts/Deprecations.lua` lists five aliases and four removed sections (floors 2027-06-30 and 0.5). Plugin API stays 0.3.
- Minimap button (ADR-0089): `addons/VaultUI/Core/MinimapButton.lua`, our own code, no LibDBIcon. Drag with an `OnUpdate` only while dragging, lock, hide, reset; `GetMinimapShape` read in `pcall`; saved in `VaultUIDB.global.minimap`. About's Launchers section has its line and two switches; `/vui minimap show, hide, lock, unlock, reset`. `Launcher.Icon()` is public inside VaultUI now.
- Icon sets (ADR-0090): `scripts/icon-sets.ts` draws 20 glyphs into `addons/VaultUI_Media/Icons/mono/` and `Icons/color/` (32 and 64 px TGAs, 1,230,960 of a 1,310,720-byte icons budget); `bun run iconsets:build` and `bun run check:iconsets` (in `bun run check`). `VCL.IconSets` in VaultComponentsLib contract 0.9 (`Core/IconSets.lua`: Add, List, Get, Names, Has, Layers, Apply); VaultUI Media's `Media.lua` adds both sets. The Icons developer page (`icons`, order 168) shows every icon at 16 to 64 with a set Select and a mono tint.
- The resolver snapshot fixture was written again for the window keys only (`window|dark` and `window|light`, 511 widgets to 452 each, from the page changes); every library key is unchanged. Its header now says which keys come from contract 0.8's resolver. The sidebar with every page's links measures 1778 units (was 1714); Components' own links 734 (was 699).
- Docs: ADR-0088 to 0090 and their index rows, research 26; the three AddOns' CLAUDE.md and README files; root `CLAUDE.md` commands; [vaultui-window.md](plan/vaultui-window.md)'s page table, 4.0, 4.1, 4.2 and 4.9 notes; PLAN; the glossary's minimap button row; in [in-game-smoke.md](agents/in-game-smoke.md) every step that named the Motion page, Reduce motion or Appearance's examples now names Animation, Appearance's Motion section or Components, and a new "Settings pages, minimap button and icon sets" checklist.
- Tests: VaultUI 526, VaultComponentsLib 832, VaultUI Media 18, all passing; `scripts/icon-sets.test.ts` 16. Nothing checked in game. Nothing committed.
- Open: ADR-0063's line "the Appearance colors scroll with the examples" is out of date (ADR-0088 lists it as related, not amended). The Locale table has no new keys (the new strings fall back to English). Two comments in `addons/VaultComponentsLib/Core/Fonts.lua` still say "Fonts page". The minimap button does not move again on an Edit Mode minimap size change. Glyphs to review: `quest-log` and `bags` at 16 px, `pvp`, the `shop` tag's centring.
- Minimap button switched to LibDBIcon ([ADR-0091](decisions/ADR-0091-embed-libdbicon-for-the-minimap-button.md), supersedes ADR-0089, amends ADR-0028): the owner's choice, after asking why the button was not LibDBIcon. The official v12.1.2 release was downloaded with the owner's approval; `LibDBIcon-1.0.lua` and `lib.xml` are in `addons/VaultUI/Libs/LibDBIcon-1.0/` byte for byte (SHA-256 checked) with a `NOTICE.md`. Its project pages say "Ace3 Style BSD", its `.toc` says "All Rights Reserved": embedded by owner decision, recorded in the NOTICE, [THIRD-PARTY.md](THIRD-PARTY.md) and [research 26](research/26-minimap-game-windows-and-icon-sets.md)'s addendum; a release check. `Core/MinimapButton.lua` is now a thin layer (register at login with `db = VaultUIDB.global.minimap`, `minimapPos` default 150); our own drawing, drag and shape code and the public `Launcher.Icon()` are gone. The specs load the real library; the stubs gained a default `Minimap`, GameTooltip frames, `LockHighlight` and a `SetPoint` that replaces a point already set. Plan section 2, the glossary row, both CLAUDE.md files, the README and the in-game checklist (a button collector step, 8a) follow.
- Next: the owner decides whether LibDBIcon's license conflict is acceptable before a release; the owner restarts the game and works through the "Settings pages, minimap button and icon sets" checklist (and research 26's probes MB1 to MB4 and IC1 to IC4); the agent records the results and fixes what fails. Commit the LibDBIcon switch (uncommitted) when the owner asks.

### Session 29: VaultLab and the F1 probes

- Built VaultLab at `tools/VaultLab/`, dev-only and never released. Decision: [ADR-0087](decisions/ADR-0087-vaultlab-starts-as-a-probe-runner.md) (number after the block 0072 to 0086 the spec reserves).
- Core: the probe registry and run context (`Core/Lab.lua`), the window (`Core/Window.lua`), `/vlab` (`Core/Slash.lua`), results in `VaultLabDB`, and a Markdown report the owner copies with `/vlab report`.
- Probes: SH1 to SH10 in `Probes/Shapes.lua`, HD1 to HD14 in `Probes/Hud.lua`, phase F1 of [frames-and-windows.md](plan/frames-and-windows.md).
- Masks: 11 candidate mask files in `tools/VaultLab/Media/Masks/`, generated by `scripts/lab-masks.ts` (`bun run lab:masks`), outside every shipped budget; plus `Media/probe.svg` for SH8.
- A review round fixed 9 findings, among them: HD11 now waits for combat lockdown before its calls; HD13 and HD14 no longer pass on zero auras; un-parking leaves a frame alone if Blizzard re-parented it; templated frames get their template scripts back from the pool, and Secure templates are never reused.
- Tooling: lint, format, parse and forbidden-API scripts cover `tools/VaultLab`; `.luacheckrc` has a VaultLab block; the test harness finds AddOns under `tools/`; specs in `tests/VaultLab/`; one CI step in `repo.yml` (the owner may revert it).
- Docs: ADR-0087 and its index row; `tools/VaultLab/CLAUDE.md`; root `CLAUDE.md` map and the `lab:masks` command; a "VaultLab: F1 shape and HUD probes" checklist in [in-game-smoke.md](agents/in-game-smoke.md); API facts found while building in [research 25](research/25-shapes-and-hud-frames-on-forever.md)'s Verification; F1 status in the spec and PLAN.
- Open: the StandardUI_Lab port (PLAN Phase 1 box stays unticked). HD7's `SetParent` post-hook stays until `/reload`. Nothing committed.
- Next: the owner runs `bun run dev:link`, restarts the game, works through the "VaultLab: F1 shape and HUD probes" checklist and pastes `/vlab report` into chat; the agent records the results in research 25 as verified (client). Then phase F2 (the shape engines).

### Session 28: frames and windows design and phase F0

- Design workflow: five read-only studies (paint, shapes, HUD, editor, windows) and [research 25](research/25-shapes-and-hud-frames-on-forever.md) fed a spec, [frames-and-windows.md](plan/frames-and-windows.md). A critique of revision 1 found 3 blockers and 12 major issues; revision 2 fixes them. It is a desk design: every in-game claim is a probe in its section 12.
- The owner approved the spec on 2026-12-21 (its section 14):
  - Texture set (a): the library texture budget rises to 352 KiB (ADR-0074, at F2).
  - The player's theme wins on registered elements and component scopes; unregistered widgets keep their look.
  - Contract 0.9 with "changed in" notes and `layers.replace` (agent, reversible).
  - First HUD module: Target, with target of target and the target cast bar.
  - Presets: Vault, Flat, Frosted, Sharp.
  - Target auras (a): H1 ships experimental and says target auras are not shown yet, until H1b.
  - Two rounds: A (windows, controls, probes), then B (HUD) (agent, reversible).
- Built phase F0 of [frames-and-windows.md](plan/frames-and-windows.md), test first. Decision: [ADR-0071](decisions/ADR-0071-one-part-model-key-grammar-and-contract-0-9-merges.md). Nothing from later phases (no shape drawing, no `VCL.Window`, no theme record).
- Snapshot first: `tests/lib/resolve_snapshot.lua` resolves every component, variant combination, state set and host prop under Base and the VaultUI style in both modes, and every widget of the VaultUI window (511 per mode). The fixture `tests/lib/resolve_snapshot_fixture.lua` was written from the 0.8 resolver before any code changed; a deliberate mutation made 26 library specs and both window digests fail, so it is sensitive.
- VaultComponentsLib:
  - Contracts first: `contracts/VaultComponentsLib.lua` and every `contracts/Components/*.lua` at contract 0.9, with "since" and "changed in contract 0.9" notes; the alias `VCL.Parts` renamed `VCL.PartMap`; `mask` deprecated; the new ledger `contracts/Deprecations.lua`.
  - `Core/Parts.lua` (`VCL.Parts`, `ns.Parts.Declare`, the key grammar); every `Styles/Base/<Name>.lua` declares its parts (13 components).
  - `Core/Style.lua`: `frame`, `shape`, `glow` and a table `texture` merge field by field; keyed `layers` merge by key, with `replace`; host prop and lock `shape`.
  - `Core/Tokens.lua`: empty scales `shape`, `cut`, `depth`. `Core/ButtonFace.lua`: hover face and ripple copy `shape`.
- VaultUI: `ns.VCL_CONTRACT` stays "0.8", with a comment saying why.
- Tests: new `snapshot_spec.lua`, `parts_spec.lua`, `style09_spec.lua` (library) and `window_snapshot_spec.lua` (VaultUI); `contract08_spec.lua` now expects the 0.9 header.
- Docs: ADR-0071 and its index row; both AddOns' CLAUDE.md; a "Part model and contract 0.9" checklist in [in-game-smoke.md](agents/in-game-smoke.md).
- Not done: the run-time `mask` alias (F2), the developer-mode deprecation notice (PLAN Phase 8), a CI check of the ledger (ADR-0034). Nothing committed.
- F0 status: built and tested headlessly 2026-12-21; tick it in PLAN Phase 4 and the spec after the in-game check. Research 25 has its index row; PLAN Phase 4 has a frames-and-windows line.
- Next: the owner runs the "Part model and contract 0.9" in-game checklist. Then phase F1 (the shape and HUD probes in VaultLab), then F2 (the shape engines), which needs F1's results.

### Session 27: Orbit UI study (research 24)

- The owner's request of 2026-12-21: before styling frames and windows, study Orbit UI and its plugins, because everything in it moves through Blizzard's Edit Mode and its canvas system is very good.
- Source: Orbit's GitHub repository is private; the owner approved downloading the CurseForge release 3.33 (84.4 MB, SHA-256 `cd6f126c…c5db`) into the gitignored `.cache/orbit/`. All Rights Reserved: read to learn only, nothing copied.
- Wrote [research 24](research/24-orbit-ui-edit-mode-and-canvas-mode.md) (five studies, each checked by a second reader) and its index row.
- Findings in short: Orbit draws its own overlays when Blizzard's Edit Mode opens and never registers a system frame, but it enters and closes Edit Mode from add-on code, blocks entry in combat, hides Blizzard's Save and Revert, and rewrites the game menu button. Canvas Mode is a separate dialog with a zoomable replica of one frame, snapping, a dock and one cancellable session (about 17,000 lines).
- The owner chose our own unlock mode first, Edit Mode overlays only after probes: [ADR-0070](decisions/ADR-0070-our-own-unlock-mode-first-edit-mode-overlays-after-probes.md) (amends ADR-0015: its "open Edit Mode" button waits for probe O2).
- Next: frame and window styling, giving every recipe part a stable key and keeping any saved position in a versioned record (ADR-0070, decision 6); the unlock mode ADR when the first replaced HUD frame exists; probes O1 to O5 in VaultLab.

## 2026-12-20

### Session 26: plain headings and a Fredoka window title

- The owner's request of 2026-12-20: the window title in Fredoka; headings without the gradient, in white or black, since the gradient dividers are enough. Built test first (11 new assertions failed before the code) and reviewed. Decision: [ADR-0069](decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md) (amends ADR-0062, ADR-0064, ADR-0066, ADR-0067).
- Built (VaultUI only; VaultComponentsLib unchanged, its Base heading keeps the gradient for third-party styles):
  - `Modules/Style.lua`: the VaultUI style passes `components = COMPONENTS`, overriding the Text heading variant's text part with `stops = false` and `color = "$foreground"`.
  - `Core/WindowKit.lua`: `Kit.Heading` passes the same text part, so headings stay plain with the Style module off.
  - `Core/Window.lua`: `titleParts(color)` puts the title in `font = "display"` on build and on every band repaint; `versionParts(color)` keeps the version in the body font; the nav heading is the plain `L["Developer"]` with `HEADING_PARTS` color `$foreground`; `HEADING_STOPS`, `HEADING_ON`, `headingText` and the `plain` field removed.
  - `Core/Version.lua`: `GradientText` left `VCL_NEEDS`; `ReadableGradient` stays (Tabs `selectedGradient`).
  - The gradient dividers, the nav heading's Separator and `NAV_SELECTED_STOPS` are unchanged.
- Docs: ADR-0069 and its index row (notes on the 0062, 0064, 0066 and 0067 rows); VaultUI's CLAUDE.md and README; [vaultui-window.md](plan/vaultui-window.md) (text sizes, the title, group headings); a new "Plain headings and the Fredoka title" checklist in [in-game-smoke.md](agents/in-game-smoke.md), with the older heading steps marked as changed.
- Tests: VaultUI 467 passed, VaultComponentsLib 735 passed, 0 failed; luacheck, `stylua --check`, the Lua parse (LuaJIT plus the syntax scan), Biome and rumdl clean; `bun run check` exit 0.
- Follow-ups (not done):
  - About 92 files under `addons/VaultUI_Media/` show only a file-mode change (100644 to 100755), not part of this work: leave them out of the commit or check `core.fileMode`.
  - The CI run on PR #1 timed out once in "manifests and check" (`scripts/textures.test.ts`, 5 s limit); it passes locally.
  - A CHANGELOG entry for VaultUI (headings plain, title in Fredoka).
- Only the game can show: plain white and near-black headings in Fredoka with the gradient divider under them; "VaultUI" in Fredoka on every band color after a repaint; the game font on ruRU, koKR, zhCN and zhTW.
- Next: the owner runs the "Plain headings and the Fredoka title" checklist in [in-game-smoke.md](agents/in-game-smoke.md) (a `/reload` is enough), then commits only the changed VaultUI, test and docs files when asked.

## 2026-12-19

### Session 25: Overpass, Public Sans, Fira Code and Fredoka; the sidebar scroll bar on hover

- The owner's requests of 2026-12-19 (third round): add Overpass; replace JetBrains Mono with Fira Code; add the vanishs-vault fonts and use Fredoka for headings; hide the sidebar scroll bar unless hovering. The owner chose Public Sans over Open Sans (vanishs-vault uses Public Sans), Fredoka in the core set, raised budgets, and Fira Code 6.2 from its release zip. Decisions: [ADR-0067](decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) (amends ADR-0045, ADR-0046, ADR-0048; research: [23](research/23-overpass-public-sans-fira-code-and-fredoka.md)) and [ADR-0068](decisions/ADR-0068-a-scroll-bar-that-shows-on-hover.md) (amends ADR-0065).
- Built:
  - Fonts: Fredoka Medium (regular slot) and SemiBold (bold slot) in VaultComponentsLib's `Media/Fonts/Fredoka/`; Overpass, Public Sans and Fira Code 6.2 (Regular and Bold each) in VaultUI Media; JetBrains Mono removed. `scripts/fonts.ts` pins zip members (`zipSha256`, `zipMember`) and extracts them with its own reader. Budgets: core 496 KiB (507,904 bytes; 484,416 used), media 3 MiB (3,145,728 bytes; 2,872,248 used).
  - VaultUI: `fontDisplay` defaults to `fredoka`; `headingValue` in `Style.FontTokens()` draws it in SemiBold by path; the game font on ruRU, koKR, zhCN and zhTW, where Fredoka is not registered; a saved `jetbrains-mono` reads as `fira-code` (`RENAMED_FAMILY`).
  - VaultComponentsLib (contract 0.8, amended in place): ScrollArea `scrollbar = "hover"`: the `"auto"` gutter, the bar at alpha 0 and not taking the mouse until the pointer is over the area or the wheel scrolls; fades in `fast`, out `standard` 0.6 s after the pointer leaves; a C_Timer poll every 0.1 s only while shown, no OnUpdate; reduced motion shows and hides without fading. VaultUI's navigation ScrollArea passes it (`Core/Window.lua`).
  - VaultUI `Core/Version.lua`: `VCL_NEEDS` now lists `GradientText` and `ReadableGradient` (Session 24's follow-up).
- Docs: ADR-0068; index rows for 0067 and 0068 (notes on the 0045, 0046, 0048 and 0065 rows); the CLAUDE.md and README of VaultComponentsLib, VaultUI and VaultUI Media; a new "Fonts and the hover scroll bar" checklist in [in-game-smoke.md](agents/in-game-smoke.md); a note in [select-and-swatch-picker.md](plan/select-and-swatch-picker.md) section 6.1 that ADR-0066 removed the Mode row.
- Tests: VaultUI 467 passed, VaultComponentsLib 735 passed, VaultUI_Media 13 passed, `bun test ./scripts` 227 passed, 0 failed.
- Follow-ups (not done):
  - `docs/THIRD-PARTY.md`'s four new font rows cite ADR-0045 only; ADR-0067 asks them to cite it too.
  - CHANGELOG entries: Fredoka in the core set, ScrollArea `"hover"` (VaultComponentsLib); headings in Fredoka (VaultUI, a visible change); the three new families and JetBrains Mono's removal (VaultUI Media).
  - Fira Code's licence commit `eee6db99…` is not yet confirmed against the 6.2 tag.
  - A `displayBold` token in VCL would keep Fredoka's 0.992 scale; it needs its own decision.
- Only the game can show: Fredoka SemiBold in every heading; the new families loading and drawing (⌘ in Overpass and Fira Code); Fira Code's ligatures (expected: plain separate characters); headings in the game font on ruRU; the sidebar bar hidden at rest, shown on hover and on the wheel, fading out after the pointer leaves, and with no fade under reduced motion; an invisible bar not catching clicks.
- Next: the owner quits the game fully, restarts it (new font files), and runs the in-game checklists of rounds 23 to 25 in [in-game-smoke.md](agents/in-game-smoke.md): "Section links and glows" steps 1 to 26, then "Fonts and the hover scroll bar"; then commit when the owner asks.

### Session 24: a title band per hue, the selected page on a gradient, dividers under headings, no Mode row

- The owner's requests of 2026-12-19 (second round): links only under the current page; the heading gradient behind the selected page, fading to black; no muddy dark yellows on the title band (dark text on 45 to 25 never reaches 4.5:1, best 3.95, so the owner chose the 65 to 45 band for bright hues); Corner Lock missing on the Secondary and Background pickers; no Mode row on Appearance; a black, accent, secondary, tertiary, black divider under headings. Built test first (each new spec failed before its code, except those that pin existing behaviour) and reviewed. Decision: [ADR-0066](decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md) (amends ADR-0040, ADR-0063, ADR-0064, ADR-0065).
- Built:
  - VaultComponentsLib (contract 0.8, amended in place): the Separator `gradient` variant (`stops`, `on`, `lightEnds`), the Text `divider` (opt-in, `dividerWidth`, `GetDivider`, `GetStringHeight` including it), the Tabs `selectedGradient` and `selectedForeground`, `VCL.ReadableGradient` and `VCL.GradientStop`; the contracts; the Components page shows each.
  - VaultUI: `Window.TitleBand`'s three tries (45 to 25 light, 65 to 45 and 70 to 50 dark; coral falls back to 40 to 20) and the mode Switch's frame on dark-text bands; `NAV_SELECTED_STOPS` on the navigation; `Kit.Heading`'s divider and `width`, page titles at 664, the nav heading's own gradient Separator (`Window.NavigationDivider()`); Corner Lock's color against the surface under the picker (`opts.on`) and a restart when the resolved color changes; the Appearance Mode row removed (colors frame 232, status line at y 216). Section links needed no change: ADR-0065 already showed them only under the current page; a new spec checks it on every real page.
  - Review fixes (library): gradient segments drawn by a later layout follow the line's visibility and opacity; the Text's measured height reads the divider's thickness live.
- Measured: the band table in ADR-0066 (dark text on 45 to 25 under 4.5:1 for all 30 families; wheat 4.32 on 65 to 45, so 70 to 50; azure 3.24 on 65 to 45, so it keeps 45 to 25 at 5.66). The selected item's label is white in all 180 combinations; the stops are drawn as given in only 11 (all "secondary X, light mode") and darkened in OKLCH in 169. Corner Lock's old cause: `$background` on `$card`, 1.14:1.
- Docs: ADR-0066 and its index row (notes on the 0040, 0063, 0064 and 0065 rows), both AddOns' CLAUDE.md and README, [vaultui-window.md](plan/vaultui-window.md) (sections 3.2 to 3.4, 3.12, 4.1, 8), and steps 15 to 26 added to the "Section links and glows" checklist in [in-game-smoke.md](agents/in-game-smoke.md).
- Tests: VaultComponentsLib 735 passed, VaultUI 465 passed, 0 failed. luacheck, `stylua --check` and the Lua parse clean on the touched files (LuaJIT plus the syntax scan; no Lua 5.1 compiler here).
- Follow-ups (not done):
  - `Core/Version.lua`'s `VCL_NEEDS` should add `"ReadableGradient"` (and `"GradientText"`, still missing from Session 22).
  - The CHANGELOG entries for the library additions; [select-and-swatch-picker.md](plan/select-and-swatch-picker.md) section 6.1 still shows the Mode row; the new Appearance description has no locale entry (English fallback).
  - The nav divider reads the library's internal `nav.vcl.headings`; a Tabs heading divider or a public heading offset would remove that. The Text divider does not follow the Text's disabled opacity.
  - Every hex accent tested gets the bright 65 to 45 band, dark ones too (`#3060c0`); ask the owner whether that looks right.
- Only the game can show: the bright bands with dark text (gold, lime, turquoise, wheat, a dark hex) and the Switch's text-colored frame; coral's 40 to 20 band; the selected row's gradient under its rounded mask and white text on the darkened colors; seams in the 2-unit divider at fractional UI scales and the 6% fade on the short nav line; Corner Lock on every swatch in both modes; a two-line status message on Appearance.
- Next: the owner runs steps 15 to 26 of the "Section links and glows" checklist in [in-game-smoke.md](agents/in-game-smoke.md) (a `/reload` is enough), with steps 1 to 14 if they have not been run.

### Session 23: section links in the sidebar, Corner Lock on the selected swatch, no title bar swatch, glow fixes

- The owner's requests of 2026-12-19: list a page's section headings under its name in the sidebar and jump to them; mark the selected Appearance colors with Corner Lock instead of a white border; drop the title bar's color swatch. Earlier the same day the owner reported glows that stood still, a Light Pillar that clipped to white and a Flash seen only once. Built test first (except the first draft of the section-link code in `Core/Window.lua`, written before its specs) and reviewed. Decision: [ADR-0065](decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md) (amends ADR-0049, ADR-0057, ADR-0063, ADR-0064).
- Built:
  - VaultComponentsLib (contract 0.8, amended in place): Tabs sub-items (`indent`) and the mark (`marked`, `SetMarked`, `GetMarked`) in `Components/Tabs.lua`, `Styles/Base/Tabs.lua` and the Tabs contract; `ns.Animate.PlayScroll` and the one shared ticker for refused texture scrolls (`Core/Animate.lua`); Marching Ants and the Light Pillar's noise on it, the Light Pillar's blend and alphas, `opts.replay` for Flash and `$primary` as the default glow color (`Core/Glow.lua`, the Glow contract).
  - VaultUI: `spec.sections` on every page but Media, `Kit.Section`'s `sectionId`, `Kit.SectionHost`, `BindSection` and `SectionFrame` (`Core/WindowKit.lua`); links under the current page only, a scrolling navigation, `Window.ShowSection`, the mark following `OnVerticalScroll`, `vaultui.openWindow` with a section (`Core/Window.lua`, `contracts/VaultUI.lua`); Corner Lock on each picker's selected swatch with the outline as fallback and on a disabled picker; `Kit.SwatchButton` and the title bar swatch removed; the Motion page's `replay = 1.5`; a Tabs nav example with sub-items on the Components page.
  - Review fixes: a sm list's sub-items are no taller than its items; headings take their padding from the first top-level trigger; a disabled picker runs no glow.
- Measured (`tests/VaultUI/sections_spec.lua`, developer pages on, limit 512): every page's links at once 1714 units; the current page's only, Components 699, Testing and Textures 612, About 554, Appearance 525. Hence links under the current page only, in a scrolling navigation.
- Docs: ADR-0065 and its index row (notes on the 0049, 0057, 0063 and 0064 rows), both AddOns' CLAUDE.md and README, [vaultui-window.md](plan/vaultui-window.md) (sections 3.2 to 3.4, 3.6, 3.11, 3.12, 4.1, 4.2, 8), and a new "Section links and glows" checklist in [in-game-smoke.md](agents/in-game-smoke.md).
- Tests: all AddOns 1307 passed, 0 failed (62 spec files): VaultUI 444, VaultComponentsLib 693. luacheck, `stylua --check` and the Lua parse clean (LuaJIT plus the syntax scan; no Lua 5.1 compiler here).
- Follow-ups (not done):
  - VaultComponentsLib: a public ScrollArea scroll callback, to replace the hook on its internal ScrollFrame; optionally a way to read a Tabs item's offset; the CHANGELOG notes for sub-items, the mark, `replay` and the ticker.
  - VaultUI: `refreshNav` should always set the navigation's content height (a style change can leave it stale); `Window.Toggle("page#section")` never closes; `onWindowShow` does not move the mark; `Core/Version.lua`'s comment still names the swatch button, and `VCL_NEEDS` cannot check the Tabs methods (the code guards `nav.SetMarked`); new locale keys `Theme roles`, `Introduction` and `Details` use the English fallback.
- Only the game can show: whether `OnVerticalScroll` fires for the wheel and the thumb (the specs fire it by hand); how the links and the 1-pixel mark read; the scrolling navigation; Corner Lock at 0.75 on 20-unit swatches, its color on every swatch and its still halo under reduced motion; the title bar without the swatch; Marching Ants clockwise, the Light Pillar in both modes, Flash every 1.5 s.
- Next: the owner runs the "Section links and glows" checklist in [in-game-smoke.md](agents/in-game-smoke.md) (a `/reload` is enough), then the "Headings, header and mode switch" checklist if it has not been run.

### Session 22: gradient headings, a darker title band, an icon mode switch, nav labels per font size

- The owner's feedback of 2026-12-19 after testing in game: every heading should carry the gradient at the "Developer" size; the title bar gradient should run top to bottom, light to dark, darker overall, like vanishs-vault's azure header; the Dark and Light buttons were unreadable and should become vanishs-vault's mode toggle; most sidebar tabs were empty until clicked. Built test first and reviewed. Decision: [ADR-0064](decisions/ADR-0064-headings-header-gradient-and-mode-switch.md) (amends ADR-0057, ADR-0062 and ADR-0063).
- Built:
  - VaultComponentsLib (contract 0.8, amended in place): the first-use repaint keyed per (path, size, flags), with hidden font strings repainted once they show (`Core/Paint.lua`); `VCL.Text`'s `heading` variant, `gradient`, `on`, `GetPlainText` and `VCL.GradientText` (`Components/Text.lua`, `Styles/Base/Text.lua`); the Switch's `onIcon`, `offIcon`, `tone` and size `lg` (`Components/Switch.lua`, `Styles/Base/Switch.lua`), the `sun` and `moon` icons (`Core/Icons.lua`) and eleven icon-switch roles (`Core/Theme.lua`); the contracts.
  - VaultUI: `Kit.Heading` and `SwatchButton:SetFrames` (`Core/WindowKit.lua`; `Kit.GradientText` removed); page titles, every section heading and the Fonts list's group headings as gradient headings; the nav heading through `VCL.GradientText`; the title band top to bottom in the accent's family, step 45 to 25, text step 90, with `Window.TitleBand`'s per-family fallback; the mode as an icon `VCL.Switch` (`Core/Window.lua`); an "Icon switch" row on the Components page.
  - Review fixes: gradient text now reads escapes already in the text and never drops a byte; the Fonts list's group headings were still plain.
- Docs: ADR-0064 and its index row (notes on the 0057, 0062 and 0063 rows), both AddOns' CLAUDE.md and README, [vaultui-window.md](plan/vaultui-window.md) (sections 2, 3.2 to 3.4, 3.11, 3.12), [web-look.md](plan/web-look.md) (sections 3.4, 5.4, 5.9, 5.10: the icon switch and its roles), [research 22](research/22-select-dropdowns.md) (Open questions: glyphs per size, what we now believe and what the game must confirm), and a new "Headings, header and mode switch" checklist in [in-game-smoke.md](agents/in-game-smoke.md).
- Tests: VaultComponentsLib 688 passed, VaultUI 420 passed, 0 failed; luacheck, `stylua --check` and the Lua parse clean (LuaJIT plus the syntax scan; no Lua 5.1 compiler here).
- Follow-ups (not done):
  - `Core/Version.lua`'s `VCL_NEEDS` should add `"GradientText"`, so an older 0.8 library does not open a window with plain headings and a Switch without icons.
  - `Modules/Style.lua`'s `OnDisable` and the `vaultui.set*` named commands should call `ns.Window.Refresh()`, so the band, the switch and the nav heading do not go stale after a change made outside the window.
  - Ask the owner whether the Appearance page's own Dark and Light Tabs should become the icon switch too.
  - `contract08_spec.lua` does not check the new role names; the Text part's `stops` field is documented only in the Text contract.
- Only the game can show: whether every nav label shows on a fresh start with no click; whether glyphs are kept per size or per pixel size; how the darker bands look (gold and turquoise 25 to 10, the greens 30 to 10); the icon switch on the band, the dome's overhang and the sun and moon at 12 units; xl gradient headings and their spacing.
- Next: the owner quits the game fully, starts it again and runs the "Headings, header and mode switch" checklist in [in-game-smoke.md](agents/in-game-smoke.md) before opening the window; then the "Window as a card" checklist, whose step 2 this changes.

### Session 21: the window as a card

- The owner's request of 2026-12-19: the Appearance colors should scroll with the examples, and the window should look like a card (a 2px accent frame, an accent gradient title bar, glowing accent dividers, no sidebar divider, a lighter body, a dark glow). Built test first and reviewed. Decision: [ADR-0063](decisions/ADR-0063-the-vaultui-window-as-a-card.md) (amends ADR-0040 and ADR-0057). The owner's question about a second background setting is answered there: not now, reversible later as a `surfaceAlt` setting.
- Built:
  - VaultComponentsLib: the Separator's `glow` variant, a `$primary` core line with a `halo` part drawn from the existing `edge-glow` texture (ADD in dark mode, BLEND in light mode, overridable), in `Components/Separator.lua`, `Styles/Base/Separator.lua` and the contracts (`VCL.SeparatorVariant`, the halo fields in `VCL.PartFields`). Contract 0.8 amended in place; no new texture.
  - VaultUI: the window card in `Core/Window.lua` (2-unit `$primary` frame; title band `$primary` to `$primary-pressed` and body shade `$card` as layers of the window Surface; title and version in `$primary-foreground`; `outline-neutral` close icon; glow separators; no navigation separator; the dark-glow shadow `{ 0, 10, 36, 4, black/60 }`; `Window.Chrome()`), `Kit.SwatchButton`'s `restFrame` and `hoverFrame` in `Core/WindowKit.lua`; the Appearance page without a controls band, its colors at the top of the scrolling body with a glow break (`Pages/Appearance.lua`); both Separator variants on the Components page.
- Docs: ADR-0063 and its index row (notes on the 0040 and 0057 rows), both AddOns' CLAUDE.md and README, [vaultui-window.md](plan/vaultui-window.md) (sections 3.2 to 3.4, 4.1, 4.9), [select-and-swatch-picker.md](plan/select-and-swatch-picker.md) section 6.1, and a new "Window as a card" checklist in [in-game-smoke.md](agents/in-game-smoke.md) (notes added to the older window steps it changes).
- Tests: VaultComponentsLib 632 passed, VaultUI 413 passed, 0 failed; luacheck, `stylua --check` and the Lua parse clean (LuaJIT plus the syntax scan; no Lua 5.1 compiler here).
- Follow-ups:
  - The owner's separate request that every heading take the selected gradient at the "Developer" heading's size is not part of this round; page titles are still plain `xl` Text.
  - Small edges a reviewer noted, each with a one-line fix if seen in game: the title separator runs across the frame at both ends; the gradient's `$primary-pressed` end meets the `$primary` frame at the top right.
  - `Window.Chrome()` reads the window Surface's layer textures (library internals), for specs only.
- Only the game can show: the dark glow over bright and dark scenes (and whether 60% is too heavy in light mode); how the glow lines read in both modes and at their faded ends; whether the body's `$card` step (1.03 to 1.31:1) is visible, above all in light mode; the title gradient's strength; the Appearance Input at 104 wide and the mouse wheel over the color controls.
- Next: the owner runs the "Window as a card" checklist in [in-game-smoke.md](agents/in-game-smoke.md) (a `/reload` is enough), then the "Window and style round" checklist after a full client restart.

### Session 20: window and style feedback round

- The owner's feedback of 2026-12-19 on the window (a missing tab label on the first `/vui`, a plain "Developer" heading, only two color settings, white bevels, the switch thumb) was built test first and reviewed. Decision: [ADR-0062](decisions/ADR-0062-window-and-style-feedback-round.md) (amends ADR-0023, ADR-0057 and ADR-0061).
- Built:
  - VaultComponentsLib: font warm-up at login (`Core/Fonts.lua`) and a first-use repaint 0.5 s after a path's first use (`Core/Paint.lua`); a spun-aluminium switch thumb (`scripts/textures.ts`, `Styles/Base/Switch.lua`, `Core/Theme.lua`): textures `thumb-brushed`, `thumb-sheen`, `thumb-bevel-light`, `thumb-bevel-shade` replace `thumb-body-inner`, `thumb-body-outer`, `thumb-dome`; roles `switch-thumb-sheen`, `-bevel-light`, `-bevel-shade`; every thumb role a V2 neutral step. 47 textures, 320,910 bytes (6,770 under budget). Contract 0.8 amended in place.
  - VaultUI: Secondary and Tertiary color settings, Surface shown as Background (`Modules/Style.lua`, `Core/Slash.lua` with `/vui secondary`, `/vui tertiary`, `/vui background` and `/vui surface` as an alias, `Pages/Appearance.lua` with four rows and a 248-unit band, `Pages/Palette.lua` with four "Use as" buttons); the "Developer" heading in `display` at `xl`, graded `$primary` to `$secondary` to `$tertiary` (`Core/Window.lua`, `Kit.GradientText` in `Core/WindowKit.lua`), darkened to 3:1 in light mode; bevels tinted from the box's own fill on the Textures page; plugin API 0.3 and VaultComponentsLib contract 0.8 required (`Core/Version.lua`, `contracts/VaultUI.lua`).
- Docs: both AddOns' CLAUDE.md and README, [web-look.md](plan/web-look.md) (thumb roles and textures), [select-and-swatch-picker.md](plan/select-and-swatch-picker.md) section 6.1, [vaultui-window.md](plan/vaultui-window.md) (group headings, Palette, Lighting, locale), the glossary (gradient text), [research 22](research/22-select-dropdowns.md) (Open questions: the glyph cache per size), and a new "Window and style round" checklist in [in-game-smoke.md](agents/in-game-smoke.md); older rows now use `/vui background`, with one row that checks the `/vui surface` alias.
- Tests: VaultComponentsLib 621 passed, VaultUI 399 passed, Lightning Bug 157 passed, 0 failed; `scripts/textures.test.ts` 45 passed; `check:textures`, `check:provenance`, luacheck, `stylua --check` and the Lua parse clean.
- The owner's answer on the faint light-mode heading (2026-12-19): darken each stop to 3:1 in light mode, and make azure VaultUI's default accent. Done: `DEFAULTS.accent = "azure"` in `Modules/Style.lua` (a saved amber stays), with the specs, contract table, READMEs and checklists updated; the Switch well numbers with azure are re-pinned in `style_spec.lua` (dark 1.00 to 1.35:1 against the surfaces; its frame shows it).
- Also added: named commands `vaultui.setSecondary`, `vaultui.setTertiary` and `vaultui.setBackground` (`vaultui.setSurface` kept as the alias), in plugin API 0.3, with a spec and contract lines; the stale "still accepts 0.7" comment in `Core/WindowKit.lua` is fixed. VaultUI 401 specs pass.
- Follow-ups:
  - The Palette page's "Use as" buttons use `neutral`; ADR-0057 prefers `outline-neutral` for neutral actions.
  - `GetLocale`, `C_UIFileAsset` and `VaultComponentsLibDB` are still declared inline in code, not in `.luacheckrc`.
- Only the game can show: whether the first `/vui` after a restart draws every label; how the graded heading reads in both modes; the tinted bevels; whether the thumb's rings show or shimmer at 14 and 17 px.
- Next: after a full client restart, the owner runs the "Window and style round" checklist in [in-game-smoke.md](agents/in-game-smoke.md) (step 1 first), then fonts step 22 and the "Web look" checklist.

### Session 19: first commit and a font that fails at login

- The repository's first commit, `10f8876` (`chore(repo): import the vaultui monorepo`), signed, on `main`, not pushed. Two fixes found on the way: `.luacheckrc` excludes `types/**` (LuaLS stubs that redefine the game's read-only globals on purpose; the pre-commit hook lints every staged Lua file, `bun run check` only `addons` and `tests`), and `.gitattributes` stores `addons/**/Fonts/**` byte for byte (`-text`), because Git turned the IBM Plex licences' CRLF into LF and a fresh clone failed `check:fonts`.
- A stuck background command from the icon work (Session 16) was stopped; its two tests were added to `scripts/icons.test.ts` (the transparent margin; every AddOn has a drawn icon).
- The owner's in-game report: after a full restart, Lightning Bug showed "could not load font" for Atkinson Hyperlegible Next Regular, once, from the first button painted at login. The file, the dev link and the call's arguments were fine, and the owner's probe after login printed `true true`. Finding in [research 22](research/22-select-dropdowns.md) (Verification); decision [ADR-0061](decisions/ADR-0061-a-font-that-fails-to-load-is-tried-again-before-it-is-reported.md): the painter retries a failed font after 1, 2, 4 and 8 seconds and reports only if every try fails (`Core/Paint.lua`, three new specs in `paint_spec.lua`). In-game step 22 of the fonts checklist checks it.
- Not checked in game yet: the retry. VaultUI Media is still not dev-linked.
- Next: after a full restart and login, the owner opens `/lbug` (fonts checklist step 22) to confirm the font report is gone; then the "Web look" and "Report link, Clear all and Motion Sickness" checklists.

### Session 18: the web look

- The owner asked (2026-12-19) for the vanishs-vault web components' look as the default style of these AddOns, and answered four questions: web look at our sizes, keep Atkinson, the full button effect, replace the default. Recorded as [ADR-0057](decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md) (Accepted; amends ADR-0039, 0040, 0042, 0043 and 0048). Build spec: [plan/web-look.md](plan/web-look.md). The owner's dislike of `< >` color choosers also removed the title bar's accent arrows.
- Built headlessly by units W1 to W8 of the spec (contract 0.8 amended in place, every addition marked "since contract 0.8"):
  - **Textures (W1):** 13 new core textures (six button face ramps, three switch thumb textures, `well-shade`, `focus-ring`, `field-ring`, `round-10`) and the manifest's `stroke` field. The VaultComponentsLib budget is 320 KiB: today 46 files, 304,508 of 327,680 bytes.
  - **Theme (W2):** `Color.MixSRGB`, `Color.MixOKLCH`, `Theme.DERIVED` and `Theme.Derive` (71 roles per mode: tone faces and edges, tints, fields, washes, switch and `ripple`; all opaque colors except `ripple`), and `borderWidth` in UI units (`DEFAULT` 1.5, `thick` 2.25, snapped to pixels).
  - **Painter (W3):** `Paint.FrameWidth`, the `frame` part field (two masked fills), layer `area`, `brightness`, textured rings, `Paint.ClipTo`, Animate's `hold`, and a restyle on UI scale changes.
  - **Buttons (W4):** new `Core/ButtonFace.lua` (hover face fade, held press scale, ripple); 15 variants and sizes xs to xl; IconButton follows.
  - **Fields (W5), Switch and Slider (W6), Surfaces and lists (W7):** the field look for Input and the Select trigger, the popover list; the well and dome Switch with a sliding thumb; the 15-unit Slider thumb; framed Surfaces, segmented and nav Tabs with the primary tint and the nav `indicator`; Separator thickness from `FrameWidth`.
  - **VaultUI (W8):** the title bar's swatch is `Kit.SwatchButton` ("Change colors", opens Appearance); `Kit.StepFamily` removed; neutral actions use `outline-neutral`; the gallery and the Appearance matrix show all 15 variants; the Testing page's "Web look probes" W-P1 to W-P4.
- Docs updated (W9): both AddOns' `CLAUDE.md` and README (ADR rows, layout rows, the default-look table, the texture budget, the title bar), [agents/in-game-smoke.md](agents/in-game-smoke.md) (a new "Web look" checklist, 17 steps; the window checklist's steps 15 and 33 no longer use the arrows), [plan/vaultui-window.md](plan/vaultui-window.md) (title bar, `ThemeBar()`, WindowKit rows, page notes, locale keys), [plan/select-and-swatch-picker.md](plan/select-and-swatch-picker.md) (section 10's status, two section 14 entries), [plan/PLAN.md](plan/PLAN.md) (a web look item, not ticked), [glossary.md](glossary.md) (web "accent", `color-mix`, `brightness()`, inset `box-shadow`, a rounded `border`).
- Tests at the end of the build had 14 failures (old expectations in specs the build units did not own, and the dark `field-pressed` contrast). All fixed in the review below.
- **Review fixes (2026-12-19), each with a failing-first spec:**
  - Warning gradient: the web draws it from `amber-40` in both modes, not the warning role (amber-55 dark, amber-45 light). New derived role `T-face-tone` (the role, or the family's step 40 for warning) feeds `face-b`, `face-hover-c`, the glows and the tone shadow (`$T-face-tone/15`). Dark warning glow is now `#cca54b`, not `#f8cc5c` (`theme_spec`, `button_spec`).
  - Input: an invalid field shows the `field-ring` in `$destructive-ring` focused or not, as the web's `fieldBox.invalid` does (`input_spec`).
  - Segmented Tabs: selected fill `$primary-muted` (new roles `primary-muted`, `-hover`, `-pressed`: the primary at 18%, 24%, 30%, the web's accent-muted) and `$foreground` text at rest and selected; nav keeps `$muted-foreground` at rest (`tabs_spec`, `theme_spec`).
  - The hover face takes the root's radius and mask (`Core/ButtonFace.lua`), so `radius = "full"` or `"sm"` reshapes it; the Testing page's W-P4 workaround (`hoverFace = { radius = "full" }`) is gone (`buttonface_spec`, `testing_spec`).
  - A shadow preset string (`shadow = "floating"`, host or parts) now replaces a recipe's whole shadow table in `Core/Style.lua` (a table still merges); this also fixed the Textures page's shadow demo (`paint_spec`).
  - `Paint.ApplyBox` maps a framed part's `border` onto its frame, so the `border` host prop works on Button, IconButton, Input and Select, not only Surface (Surface's own mapping removed) (`button_spec`, `input_spec`).
  - Select: the popup takes its scale before its box is painted and its separators measured, so `Paint.FrameWidth` snaps them at the final scale. The test stubs' `GetEffectiveScale` now multiplies the parents' scales and `PixelUtil.ConvertPixelsToUIForRegion` divides by the region's effective scale (`select_spec`).
  - `field-pressed`: dark is stepped back from 60% toward 30% until `$foreground` reads 4.5:1 (gold, turquoise); light is one step darker than `muted` (`neutral-85`, `#ddddde`), no longer white (`theme_spec`, `button_spec`).
  - Stale specs rewritten: `paint_spec` (window variant for the floating shadow, ghost for a style's base layers), `palette_spec` (ghost), VaultUI `kernel_spec` and `style_spec` (the face's tone stop `box.layers[2]`, frame step 50 and face step 25), `style_spec`'s Switch test re-pinned to the well (ADR-0057 note), Lightning Bug's `window_spec` (face on `box.inner`, gradient buttons fade in their hover face).
  - Not changed: `link` keeps `$primary-tint-foreground`. Plain `$primary` falls below 4.5:1 on the light page for 13 of 30 families (gold 1.64, turquoise 1.52) and on the dark page for royal, violet and purple. [plan/web-look.md](plan/web-look.md) section 5.1 records it; the owner kept it ([ADR-0059](decisions/ADR-0059-link-buttons-use-a-readable-tint-of-the-primary.md)).
- Docs: [plan/web-look.md](plan/web-look.md) sections 3.2, 3.3, 5.1, 5.3, 5.6, 5.7 and 9.1 amended; VaultComponentsLib's `CLAUDE.md`, README and contracts (`VCL.ThemeResult`, `Components/Tabs.lua`); [agents/in-game-smoke.md](agents/in-game-smoke.md) "Web look" checklist now 23 steps (warning face, invalid ring, segmented tabs, pill hover face, pressed `outline-neutral` with gold, Select frame at UI scale 0.64).
- Previews (2x, rendered from the AddOn's own theme roles and textures): `/private/tmp/claude-501/s/896555644484/scratchpad/restyle/buttons-dark.png`, `buttons-light.png`, `controls-dark.png`, `controls-light.png` (a temporary folder; the repository has no previews folder).
- Tests: `VaultComponentsLib` 603 passed, `VaultUI` 358, `LightningBug` 157, `VaultUI_Media` 13, none failed; `bun run check` exits 0.
- Open for the owner:
  - The Switch's on and off wells differ by about 1.67:1 (dark) and 1.90:1 (light) with VaultUI's amber, not ADR-0043's 3:1; the thumb's side and the brighter frame show the state, as on the web.
  - Segmented Tabs are now 26 + 2w (md) and 22 + 2w (sm) tall, not 32 and 28; rows that line them up with md Buttons may need a look.
  - `Core/Style.lua`'s `NESTED` does not merge `frame` (recipes write the whole table); adding `frame = "width"` is recommended.
  - VaultUI's accent stays amber (ADR-0057's open item).
- Not yet checked in game: probes W-P1 to W-P4 (nine-slice corners, even snapped frames at UI scale 0.64 and 1.0, the held scale, the ripple clipped to a pill), the hover crossfade, frame levels when a parent's level changes, the thumb slide's last frame, the swatch button's tooltip and frame, frame rate on the gallery, and steps 18 to 23.
- Next: the owner fully quits and restarts the client and runs the "Web look" checklist in [agents/in-game-smoke.md](agents/in-game-smoke.md) (23 steps), copying the W-P1 to W-P4 lines at both UI scales into this log.

### Session 17: Motion page scroll fix, Clear all, Report link, Motion Sickness default

- **Motion page scroll fix:** on Forever 1.60.1 (build 71542), `CreateAnimation("TextureCoordTranslation")` returns an animation without `SetOffset`. `VCL.Animate` (`Core/Animate.lua`) now treats that as refused and returns nil without reporting an error, so the Motion page no longer raises Lightning Bug errors; the bar effects that scroll use their tiled fallback, and probe A1 on the Testing page shows the client's answer. Contract 0.8's doc comment, VaultComponentsLib's README, [research 19](research/19-animated-bar-effects.md) (Revision 2026-12-19) and [plan/vcl-media.md](plan/vcl-media.md) say so.
- **Clear all:** the owner reported on 2026-12-19 that the bug button stayed after Clear all. `Store.ErrorsSinceClear()` now counts this session's errors since the last clear, and the button's `errors` mode uses it, so Clear all (and `/lbug clear`) hides the button until the next error. Session counts stay for `/lbug status`. New `tests/LightningBug/clear_spec.lua`.
- **Report link:** [ADR-0055](decisions/ADR-0055-a-report-link-in-lightning-bug-for-a-prefilled-github-issue.md) (Accepted). AddOn code cannot copy to the clipboard or open a browser, so `Report.lua` builds a prefilled GitHub bug-form URL for problems blamed on our four AddOns, and the window's Report button, left of Copy, puts it in the copy box. Review fixes: names are scrubbed for the normalized realm, every character that logged in on the account (`LightningBugDB.names`, at most 60) and 2-letter names (whole words only); a missing message that is not secret reads "(No message.)"; an embedded copy of VaultComponentsLib stays out, as the ADR decided.
- **Motion Sickness default:** [ADR-0056](decisions/ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md) (Accepted). `reducedMotion` defaults to "default", which follows the game's Motion Sickness setting (two camera CVars) on `CVAR_UPDATE`, `VARIABLES_LOADED` and `PLAYER_ENTERING_WORLD` until the player sets it (`Style.ReducedMotionSource`, `GameReducedMotion`, `SyncGame`). The Motion page says when it follows the game and shows a "Follow the game" button once the player has set it; while the Style module is off it shows the library's own value. The test stubs gained `C_CVar` and `session:setCVar`.
- Tests: `luajit tests/run.lua LightningBug` 157 passed (9 spec files), `VaultUI` 348 passed (18), `VaultComponentsLib` 519 passed (32), none failed.
- Docs updated: the ADR index; Lightning Bug's and VaultUI's `CLAUDE.md` and README; [glossary.md](glossary.md) (`prefers-reduced-motion`); [research 16](research/16-textures-gradients-animation.md) (the Motion Sickness proxy); [plan/vaultui-window.md](plan/vaultui-window.md) (the Motion page's caption and button); [agents/in-game-smoke.md](agents/in-game-smoke.md): a new "Report link, Clear all and Motion Sickness" checklist (15 steps).
- Not yet checked in game: how GitHub fills the form from the URL (the AddOn dropdown, the Lightning Bug output textarea, a sign-in redirect), whether both CVars exist on Forever and whether `CVAR_UPDATE` passes the CVar's name. The review fixes (the name list, "(No message.)", `VARIABLES_LOADED` and `PLAYER_ENTERING_WORLD`, the page while the module is off) are recorded in [ADR-0060](decisions/ADR-0060-review-fixes-to-the-report-link-and-the-motion-sickness-default.md), which amends ADR-0055 and ADR-0056.
- Next: the owner `/reload`s and runs the "Report link, Clear all and Motion Sickness" checklist in [agents/in-game-smoke.md](agents/in-game-smoke.md), reporting the three GitHub answers from step 5, the A1 line and the two `/dump` lines; then the session 16 checklist below.

### Session 16: icons, Select and swatch picker

- The owner's feedback on 2026-12-19:
  - The AddOn-list icons look pixelated, VaultComponentsLib's ring is cut off at the top, Lightning Bug's icon does not glow, and VaultUI's shield "doesn't say Vault or UI".
  - "I don't like the < > for selecting colors and fonts. I think dropdown make more sense." For colors, a palette of each family's step 50 to click.
  - The Fonts page's "Could not load" rows confused the owner, who asked whether they were there to show the fonts. They were not: those fonts' files were unknown to the game. The owner asked for the fonts to be drawn in the dropdown.
- **Icons:** [ADR-0053](decisions/ADR-0053-addon-list-icons-at-32-pixels-with-a-margin-and-new-glyphs.md) (Accepted). `scripts/icons.ts` now draws all four icons, Lightning Bug's included, as 32 x 32 PNGs with a transparent margin and 8 x 8 supersampling. Lightning Bug's bug (from `Media/bug.png`) sits on a green halo with a warm tail light; VaultUI's shield is now a three-spoke vault door handle; VaultComponentsLib's stack has two layers. `bun run check:icons` passes.
- **Select and swatch picker:** [ADR-0054](decisions/ADR-0054-a-select-component-and-a-palette-swatch-picker.md) (Accepted), [research 22](research/22-select-dropdowns.md), build spec [plan/select-and-swatch-picker.md](plan/select-and-swatch-picker.md). Our own popup, not Blizzard's Menu: per-item fonts and theming would need writes onto Blizzard's pooled frames.
- Built, by the spec's units:
  - **P1, VaultComponentsLib:** `Components/Select.lua` (with SelectItem), the shared popup `Core/Popup.lua` (`VCL.IsPopupOpen`, `VCL.ClosePopups`), `VCL.Fonts.Status`, added to contract 0.8 in place. `select_spec.lua` and the `Fonts.Status` cases pass (518 VaultComponentsLib specs).
  - **P2 to P4, VaultUI:** the swatch picker and Appearance page, the Fonts page's Selects and status lines, the gallery's Select section, and (after review) Escape closing an open list first in `Core/WindowKeys.lua` (spec section 8), with three `windowkeys_spec.lua` cases.
- Docs updated:
  - [agents/in-game-smoke.md](agents/in-game-smoke.md): a new "Dropdowns, swatch pickers and AddOn-list icons" checklist (now 21 steps, probes S1 to S4); the window checklist's steps 17 and 18 and the fonts checklist's steps 2 and 6 now describe the swatches and dropdowns.
  - [plan/PLAN.md](plan/PLAN.md): Select is listed as built headlessly; nothing ticked.
  - [glossary.md](glossary.md): a swatch picker row (the dropdown row was added with ADR-0054).
  - VaultUI's `CLAUDE.md` and `README.md` (page descriptions, ADR rows, Escape), Lightning Bug's `CLAUDE.md` (its Media row: `icon.png` is generated).
- Open for the owner: the title bar's `< >` accent arrows are outside ADR-0054. The spec's section 10 proposes removing them and making the swatch a button that opens Appearance.
- Review fixes: the Fonts page keeps a current font that the role's own list leaves out but "Show all" has (another AddOn's `lsm:` font, or a family picked for another role) enabled and in its real font, instead of "Not available" or "(not loaded)"; the shared popup takes the mouse wheel, so a short list no longer lets the page scroll under it; the smoke step for Light and Dark uses `/vui mode` (a click on the theme bar closes the list first) and a wheel step was added (21 steps); the spec records where the build differs (section 14); the window spec's locale keys and step 18; `.claude/rules/forever-lua.md` and the `new-component` skill now send selects to `VCL.Select`; VaultComponentsLib's `CLAUDE.md` has its ADR-0053 and `Media/icon.png` rows.
- Next: the owner fully quits and restarts the client and runs the "Dropdowns, swatch pickers and AddOn-list icons" checklist in [agents/in-game-smoke.md](agents/in-game-smoke.md), reporting probes S1 to S4, and answers the title bar question (spec section 10).

### Session 15: font import removed

- The owner asked whether VaultUI could scan `VaultUI_MyMedia` and add new fonts by itself. AddOn Lua cannot list a folder, so it cannot. The owner then said: "Let's remove the import function all together." Recorded as [ADR-0052](decisions/ADR-0052-remove-font-import-from-the-font-manager.md) (Accepted, decided by the owner). ADR-0047 keeps its body and status; its index row says the import part is superseded.
- What goes: `VCL.Fonts.Import` and `RemoveImport`, the `import` group and source, `VCL.FontImport`, the `missing` field, the saved `imports` list (set to nil on load), VaultUI's import path and `mymedia:` keys, the Fonts page's Import section, "Imported" filter and Remove buttons, and probe F3 with its `VaultUI_ProbeF3` setup. Probe F9 is dropped too: it only fed the import text.
- What stays: enable and disable per font, "From other AddOns" through LibSharedMedia, the core and VaultUI Media fonts, and probe F2 (reworded without import).
- Contract 0.8 was never released, so it is amended in place, not bumped.
- Docs updated:
  - Both AddOn READMEs and the three AddOn `CLAUDE.md` files (owner's request).
  - [glossary.md](glossary.md): the web font row.
  - [plan/vcl-media.md](plan/vcl-media.md): removed text is struck through, and a new section 14.6 lists the change.
  - [research 18](research/18-fonts-and-a-font-manager.md): a "Revision 2026-12-19" section; the drop folder is marked not pursued; F3 and F9 are dropped.
  - [agents/in-game-smoke.md](agents/in-game-smoke.md): the import and F3 setup and the two import steps are gone. The fonts checklist now has 22 steps.
  - [plan/PLAN.md](plan/PLAN.md): the fonts item links ADR-0052.
  - Session 14's open choices about import are marked moot below.
- Next: the owner fully quits and restarts the client, enables VaultUI Media, and runs the "Fonts, bar effects, textures and glows" checklist in [agents/in-game-smoke.md](agents/in-game-smoke.md) (22 steps, no `VaultUI_MyMedia` or `VaultUI_ProbeF3` folders needed), copying the Probes output into this log; then re-checks the session 12 and 13 items below, pastes `/run print("\226\140\152 C")` to see whether the game font draws ⌘, and decides session 14's open items.

## 2026-12-18

### Session 14: fonts, textures, bar effects and glows

- The owner's request: a legible font set and a Font Manager, our own bar animations, many generated textures, and animations for later features such as a Lueur-like highlight. Spec: [plan/vcl-media.md](plan/vcl-media.md). Research: notes [17](research/17-legible-font-set-and-licences.md) to [21](research/21-glows-alerts-and-lueur.md), fact-checked the same day.
- The owner's answers (2026-12-18), recorded in the ADRs and in section 13.4 of the spec. All seven ADRs are Accepted, decided by the owner on an agent's proposal:
  - The media AddOn is "VaultUI Media", folder `VaultUI_Media`.
  - Atkinson Hyperlegible Next is VaultUI's text font. The library's default stays the game font.
  - Roboto is dropped. IBM Plex Sans Condensed is the core `condensed` font.
  - Fonts come only from the designer's or foundry's own repository, never `google/fonts`. Marcellus is dropped.
  - Alegreya is dropped (no static file upstream).
  - The media font budget stays 2 MiB: the 10 files fit with 159,164 bytes spare. This was settled by the two answers above; the owner never answered it on its own, so if 2.5 MiB is wanted, change section 13.4 item 6 and ADR-0046's closing note.
  - The download of the 14 font files and 11 licence texts is approved.
- The ADRs:
  - [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md): fonts ship unmodified as an exception.
  - [ADR-0046](decisions/ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md): the core and curated sets.
  - [ADR-0047](decisions/ADR-0047-a-font-manager-page-with-reload-based-disable-and-typed-import.md): the Font Manager.
  - [ADR-0048](decisions/ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md): texture budgets.
  - [ADR-0049](decisions/ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md): bar effects.
  - [ADR-0050](decisions/ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md): glows.
  - [ADR-0051](decisions/ADR-0051-sources-policy-rows-for-the-media-references.md): our own names and the provenance check.
- Built, in units M0 to M13, each reviewed afterwards:
  - **M0, the new AddOn `addons/VaultUI_Media/`:** wired into `scripts/addons.ts` (scope `media`, release-please component `VaultUIMedia`), with its workflow, release-please entries, `.rumdl.toml` and a test folder.
  - **M1, font tooling:** `tools/fonts/fonts.json`, `scripts/fonts.ts` (`fonts:fetch`, `fonts:build`, `check:fonts`) and `scripts/check-provenance.ts` (`check:provenance`). Fourteen font files were fetched from their pinned upstream commits, with sizes and hashes matching section 4.1.1. VaultComponentsLib uses 391,944 of 409,600 bytes and the media AddOn 1,937,988 of 2,097,152.
  - **M2, contract 0.8:** two new surfaces, Media and Effects, and `contracts/Fonts.lua`, `BarEffects.lua` and `Glow.lua`. VaultComponentsLib gets its first SavedVariables, `VaultComponentsLibDB`, with `LoadSavedVariablesFirst`, plus new stubs.
  - **M3, `VCL.Fonts`:** catalogs, packs, language masks, enable, disable, path and scale, validate and import. Also the `Media.Register` fix, the five font tokens with `fontNormalize`, the `SetFont` fallback in Paint, and the `command` (⌘) icon.
  - **M4, Animate additions:** the `scroll` kind, `Group`, `ambient`, `rest`, `startDelay` and `speed`.
  - **M5, textures:** 33 VaultComponentsLib textures (253,074 bytes against a 256 KB budget) and 65 media textures (2,277,522 bytes against 2.5 MB), 18 of them `bar` strips. Also `VCL.Textures.AddPack`.
  - **M6, `VCL.BarEffects`:** 14 effects and 7 presets, plus `VCL.Secrets.GateAlpha` and `HasSecretAlpha`.
  - **M7, `VCL.Glow`:** 13 glows that use only the library's own textures, and 4 that need the media AddOn.
  - **M8, the media AddOn's `Media.lua`:** it hands both catalogs to VaultComponentsLib.
  - **M9, VaultUI's Fonts page:** with `Modules/Fonts.lua` and four font settings in the Style module.
  - **M10, the Motion page:** Bars and Glows stages.
  - **M11, the Textures page:** each texture pack listed under its own name.
  - **M13, the Testing page:** a Probes section.
  - **M12, docs:**
    - [THIRD-PARTY.md](THIRD-PARTY.md) has a Fonts table, written during the repair pass.
    - Both AddOn READMEs are updated.
    - A new checklist is in [agents/in-game-smoke.md](agents/in-game-smoke.md).
    - [plan/PLAN.md](plan/PLAN.md) has a new Phase 2 item, unticked.
    - [glossary.md](glossary.md) has three new rows: web font, CSS animation and `requestAnimationFrame`.
    - Section 4.5 and the locale keys in [plan/vaultui-window.md](plan/vaultui-window.md) are updated.
    - The issue templates list VaultUI Media.
    - The spec's facts are corrected in section 14.5 (below).
- Review fixes, each with a spec that fails without it:
  - **M0:** the CLAUDE.md layout row now names all three licence file names.
  - **M2:** the stub records the interpolation passed to `SetMinMaxValues`.
  - **M3:** `Media.IsKnown` checks only the types LibSharedMedia itself checks.
  - **M4:** a delayed one-shot jumps to its end when reduced motion turns on during its wait.
  - **M5:** pack textures with no LibSharedMedia type now also fall back to `white`.
  - **M6:**
    - The fallback scroll texture grows on the side it slides from, inside a clipping parent.
    - The flush no longer builds a table each time.
  - **M7:**
    - Sprites stay hidden during their pauses.
    - Secret keys are ignored in `Stop` and `SetGate`.
    - Dead code removed.
  - **M9:**
    - An import whose file name has spaces or brackets can be chosen.
    - The Headings chooser lists every group.
  - **M10:**
    - A preset that a cap cut short says why.
    - Two specs that could pass without testing anything now count their calls.
  - **M11:** a comment fix.
  - **M13:**
    - T1 and A4 use their own textures, so G3 and G4 test the ring texture.
    - G5 says "not run" when the API is missing.
  - **Final check:**
    - The VaultUI Media icon was generated (`scripts/icons.ts`, teal bars). The design is an agent's choice: change it if you like.
    - `paint_spec.lua` expects `ext` and `lsmName`.
  - **Repair pass, 13 findings fixed:**
    - `Fonts.Import` refuses catalog names and empty names, returns `"unusable"`, and allows re-importing a removed font.
    - Only valid saved imports are adopted.
    - `CheckFileName` refuses ".ttf".
    - `Others()` reads LibSharedMedia's hash table.
    - Ambient fades wait at their dimmer end.
    - Reduced motion turning off resumes paused loops.
    - `speed` divides delays too.
    - Unit sources follow token changes (target, focus, mouseover, group, nameplate, arena, boss, pet, `<x>target`).
    - A pooled shine-sweep mask clips again.
    - Glows return `"needs-media"` when the media files are unknown.
    - THIRD-PARTY.md has a Fonts table.
- Spec corrections (section 14.5 of the spec):
  - **IBM Plex Sans Condensed has Cyrillic.** It covers all 64 Russian letters, measured twice, so it registers with mask 130 and `condensed` keeps it on ruRU.
  - **The scale reference.** Atkinson Hyperlegible Next's x-height is 0.496 em, not 0.743.
  - ADR-0046 still says Plex has "no Cyrillic". It is accepted, so it was not rewritten.
- Changelog notes for VaultComponentsLib: release-please writes `CHANGELOG.md` from commit messages, so the notes belong in the commits, not in the file. When the owner commits:
  - `fix(components): media register no longer keeps a path libsharedmedia refused`.
  - `feat(components): fonts, font tokens and contract 0.8`. Its body should say that the library's default look does not change: every font token defaults to the game font.
- Checks: `bun run check` passes (exit 0).
  - Biome (72 files), rumdl (128 files), luacheck (172 files, 0 warnings), StyLua, the Lua parse check (172 files, LuaJIT plus a scan; CI runs Lua 5.1), forbidden APIs.
  - 237 Bun tests in 16 files.
  - 948 Lua specs in 57 files: VaultComponentsLib 495, VaultUI 314, Lightning Bug 126, VaultUI Media 13.
  - `check:addons`, `check:palette`, `check:textures`, `check:fonts`, `check:provenance` (119 fonts and textures; `white.tga` noted as a flat colour, not a copy), `check:icons`, `check:gradients`, `check:repo`.
  - `bun run build` packs all four AddOns. VaultUIMedia's zip is 1.3 MB.
- Decisions still open for the owner (from the unit reviews):
  - **Contract wording:**
    - ~~The family info an import gets, and what happens when its key equals a catalog family key.~~ Moot: import removed (session 15).
    - `Fonts.Enable` on an unknown family.
    - The default thresholds (`low` 0.35, `high` 0.95) in the contract text.
    - Whether a 0.x pack must match the minor too.
    - A note that a nil glow gate means "shown".
    - AnimSpec `smoothing` for scroll is `NONE`, not the stated "default OUT".
    - `cell` and `frames` on `VCL.TextureManifestEntry`.
  - **F8 needs a public read:** `VCL.Fonts.LoadPath()` or similar, and a channel for the media AddOn's half. Until then the probe says "not run".
  - **BarEffects in combat:** `Attach`, `Detach` and `ApplyPreset` have no combat guard on a protected bar. Also, a unit source writes to the caller's own bar (opt-in?).
  - **A delayed fade refused in combat** can leave a protected frame at its `from` alpha (Animate decision 1).
  - **Glows:**
    - Running glows freeze, and do not restart, when reduced motion turns on.
    - No group cap for glows.
    - No fallback when the scroll animation is refused.
    - The Motion page's owner name ("VaultUI") shares the 40-glow cap with future HUD glows.
  - **Fonts page:**
    - Accept `lsm:<name>` as a font value.
    - Approve the page's new strings (labels~~, the bad-name text~~; the import strings are gone, session 15).
    - Steppers stand in for a dropdown.
    - "From other AddOns" lists LibSharedMedia's own defaults.
    - `"THICKOUTLINE"` versus `"OUTLINE, THICK"` (checklist step 3 decides).
  - **Textures page:** the first tile line is now the texture name, not its "Vault …" label (window spec section 4.5 updated to match; confirm).
  - **Probes:**
    - F7 measures Lua memory only.
    - A4 tints outside `Secrets.lua` (a probe-only exception?).
    - No copyable text box for the results.
  - **ADR-0051's check rule:** the provenance check now treats a flat-colour TGA as a note. That needs the owner's sign-off, as a new ADR or a recorded amendment.
  - **`.luacheckrc`:** it could declare `VaultComponentsLibDB`, `GetLocale`, `C_UIFileAsset`, `C_CurveUtil`, `UnitHealthPercent` and the memory calls, replacing the inline `-- luacheck:` lines.
  - **ADR-0046:** a short superseding note on Plex's Cyrillic, if wanted.
- Needs an in-game look: the new checklist "Fonts, bar effects, textures and glows" in [agents/in-game-smoke.md](agents/in-game-smoke.md) (24 steps), and the probes in section 11 of the spec.
  - **Auto (Testing → Probes):** F1, ~~F3 (copy a font to `Interface\AddOns\VaultUI_ProbeF3\probe.ttf` first, with no `.toc`)~~ (dropped, session 15), F7, F8 (says "not run" for now), T1, A1, A4, A9, G3, G4, G5.
  - **Hand:**
    - F2, F4 to F6, ~~F9~~ (dropped, session 15).
    - A2, A3, A5 to A8.
    - G1, G2, G6, G7: G7 decides glow parenting in combat.
  - **From the reviews:**
    - Thick outline.
    - Glow sprites hidden in their pauses.
    - The delayed fade under reduced motion.
    - The G3 line is about the ring texture, and A4 in combat leaves G3 and G4 alone.
    - The four text lines fit on Textures tiles.
    - No hitch while dragging Intensity or Speed.
    - Glows readable on accent-coloured tiles.
    - ⌘ icon sizes.
    - The apparent size with `fontNormalize`.
    - `/reload` and a first session with no `VaultComponentsLibDB`.
- Not changed by agents (the owner applies them; proposed text for each is in the M12 report):
  - The root `CLAUDE.md`: "Three" AddOns, the `media` scope, the font commands, fonts as a noted exception.
  - `addons/VaultComponentsLib/CLAUDE.md`: the ADRs 0045 to 0051, the new files, contract 0.8, the budgets.
  - `addons/VaultUI/CLAUDE.md`: the Fonts module and page, the stages, the Probes section.
  - `.claude/skills/release-addon/SKILL.md`: add VaultUI Media (`VaultUIMedia`) and release the library first.
  - `.claude/skills/in-game-smoke-test/SKILL.md`: its description lists the AddOns.
- Left as they were:
  - [research 16](research/16-textures-gradients-animation.md)'s PNG row. The spec says to correct it when note 16 is fact-checked, which has not happened.
  - `addons/VaultUI_Media/README.md` says new files need a restart, not `/reload`. Probe F2 decides.
- Next: the owner fully quits and restarts the client (new font, texture and Lua files and a new AddOn need it), enables VaultUI Media, and runs the "Fonts, bar effects, textures and glows" checklist in [agents/in-game-smoke.md](agents/in-game-smoke.md) with the setup's `VaultUI_MyMedia` and `VaultUI_ProbeF3` folders, copying the Probes output into this log; then re-checks the session 12 and 13 items below, pastes `/run print("\226\140\152 C")` to see whether the game font draws ⌘, and decides the open items above.

### Session 13: one slash command

- The owner's decision: "Move all to /vui." Recorded as [ADR-0044](decisions/ADR-0044-one-slash-command-vui-and-none-in-the-library.md) (Accepted, decided by the owner on an agent's recommendation). It amends ADR-0040's `/vcl gallery` and `/vcl mode`; ADR-0040's body is unchanged, its index row notes the amendment and it stays Accepted. ADR-0013, already superseded by ADR-0023, is left alone.
- What moved:
  - VaultComponentsLib registers no slash command. `addons/VaultComponentsLib/Core/Slash.lua` is deleted, with its `.toc` line and the `SLASH_VAULTCOMPONENTSLIB1` global in `.luacheckrc`. The contract says `/vcl` was removed in contract 0.7. `ns.Widget.Count()`, which only `/vcl style` used, is left in place unused.
  - Everything `/vcl` did is now in `addons/VaultUI/Core/Slash.lua`, using only VaultComponentsLib's public calls.
  - Checklists, READMEs (VaultUI's slash-command table gained the new rows), both CLAUDE.md files, [plan/vaultui-window.md](plan/vaultui-window.md) (sections 1.1, 3.2, 3.6, 4.x, 6, 8, 9, 10, 11 and checklist step 34), [plan/PLAN.md](plan/PLAN.md) and [agents/in-game-smoke.md](agents/in-game-smoke.md) (Foundation 8, steps 7, 8, 19 and 34) now say `/vui`. History (earlier entries, research, ADR bodies) still says `/vcl`.
- The new `/vui` words:
  - `/vui gallery` opens the window at the Components page. With developer pages off it opens at About and names the refused page, as for any developer page.
  - `/vui mode [dark|light|default]` sets the mode through the Style module, so it is saved per profile and survives a reload; `default` resets it. With no word it shows the mode and a usage line; an unknown word, or the Style module turned off, each get their own message.
  - `/vui version` (and `/vui help`) adds a line: VaultComponentsLib's version, global style and mode.
  - Six new locale keys, listed in section 8 of the window spec.
- Specs: the library's slash spec now checks it registers none; VaultUI's slash spec gained six cases (version line, saved mode and `default`, bare and unknown mode, Style off, gallery with developer pages off and on, help). Each fails without its code.
- Skill: `.claude/skills/new-component/SKILL.md` now says `/vui gallery` opens the gallery (done at the owner's request). No other skill mentions `/vcl`.
- The owner also asked whether the copy hint can show the ⌘ symbol instead of the word "Command". Not changed yet: it depends on whether the game's font draws ⌘, which the next step checks.
- Checks: `bun run check` passes: biome (66 files), rumdl (111 files), luacheck (150 files, 0 warnings), StyLua, the Lua parse check (LuaJIT plus a syntax scan; CI runs Lua 5.1), forbidden APIs; 184 Bun tests in 14 files; 718 Lua specs in 48 files (VaultComponentsLib 347, VaultUI 245, Lightning Bug 126); `check:addons`, `check:palette`, `check:textures`, `check:icons`, `check:gradients`, `check:repo`. `bun run build <AddOn>` packs each of the three AddOns.
- Next: the owner fully restarts the client (the deleted library file and `.toc` change need it), runs `/run print("\226\140\152 C")` to see whether the game's font draws the Command symbol (that tells us whether Lightning Bug's hint can show ⌘), then re-checks the session 12 items below (where they say `/vcl` mode, use `/vui mode`) and tries `/vui gallery`, `/vui mode light` and `/vui mode dark`.

### Session 12: first in-game look at the window

- The owner's findings from the first in-game pass:
  - The checklist's Testing step sent `error("lightning bug test") (window: Testing)` to chat and got a syntax error: the "(window: <page>)" marks sat in the "Do" column next to the command.
  - Lightning Bug's copy hint said Ctrl+C on a Mac, where it is Command+C.
  - VaultComponentsLib and VaultUI showed Blizzard's red question mark in the AddOn list.
  - Every Switch (the "Show developer pages" one first) was an egg, not a pill.
  - Rotate on the Motion page spun far too fast.
  - The three shadow modes looked the same.
  - The owner also asked why the gallery command is `/vcl` and not `/vui`; not answered yet.
- Fixed, each with a headless spec that fails without the fix (except the docs):
  - Checklist ([agents/in-game-smoke.md](agents/in-game-smoke.md)): the marks moved to a new "Window page" column, so the "Do" column holds only commands that paste as they stand. The setup line now defines `V`; Foundation 5 says Command+C on a Mac; Textures 10, 18, 19, 24, 27 and 28 and snippets A to I became full commands. [plan/vaultui-window.md](plan/vaultui-window.md) now gives the column rule.
  - Lightning Bug: `Window.CopyHint()` says "Press Command+C to copy, then Escape." when `IsMacClient()` is true and the Ctrl text otherwise; the hint clears when the box loses focus. `IsMacClient` added to the test stubs and `.luacheckrc`.
  - AddOn list icons: new `scripts/icons.ts` draws both icons (our own work, in Lightning Bug's 64x64 format) into `addons/VaultComponentsLib/Media/icon.png` and `addons/VaultUI/Media/icon.png`; both `.toc` files point at them, and `scripts/icons.test.ts` checks every AddOn's `## IconTexture` is its own file. The launcher specs now expect the new path.
  - Switches: [ADR-0041](decisions/ADR-0041-pills-are-two-mask-caps-not-a-sliced-circle.md) (decided by an agent): a "full" radius is now two half-disc cap masks (`pill-left`/`pill-right` or `pill-top`/`pill-bottom`) instead of a sliced circle, laid out again on every size change. Switch tracks, Slider tracks and ScrollArea thumbs are pills, thumbs circles.
  - Rotate: played once it turns a quarter turn in the chosen duration; looped, one turn takes 8 times the duration (1.6 s at Standard).
  - Shadows: on the Textures page the boxes stand on a light `neutral-85` backdrop in both modes; on the dark background V2's shadow changed the pixels by 0.005, which is why the modes looked the same. (The backdrop was later replaced; see the next bullet.)
  - Dark-mode shadows: [ADR-0042](decisions/ADR-0042-shadow-colors-follow-the-mode.md) (decided by an agent; amends ADR-0027's shadow colour). Each mode gets `shadow-surface` and `shadow-floating` colour tokens and each preset's colour is `"$shadow-<preset>"`: light mode keeps V2's exact colours, dark mode uses `$shadow` (black at 60%), and `/vcl` mode changes recolour shadows live. On the dark background a full shadow now changes the pixels by about 12.6 steps (was 3.4, blue only). The Textures page's light backdrop is gone; the stage is the mode's own `$background`. Contract 0.7: `VCL.ShadowToken.color` is a `VCL.ColorRef`.
  - Switch off track: [ADR-0043](decisions/ADR-0043-an-off-track-role-for-switches.md) (decided by an agent). New theme roles `track`, `track-foreground`, `track-hover` and `track-pressed`, a surface-family step picked per mode so off and on differ by 3:1 in every state. The Base Switch recipe uses them in place of `$muted*`. On/off at rest: Base dark 3.63, Base light 3.01, VaultUI amber dark 3.37, amber light 3.38 (was 1.82). Listed in the contract since 0.7.
  - One slash command: [ADR-0044](decisions/ADR-0044-one-slash-command-vui-and-none-in-the-library.md) (decided by the owner: "Move all to /vui"). VaultComponentsLib's `/vcl` and its `Core/Slash.lua` are gone; `/vui gallery`, `/vui mode dark|light|default` (saved per profile) and a VaultComponentsLib line in `/vui version` replace it. Checklists, READMEs, CLAUDE.md files and the window spec now say `/vui`. `.claude/skills/new-component/SKILL.md` still says `/vcl gallery` (agents cannot write skills; the owner updates it).
  - `check:icons`: now a `package.json` script (`bun scripts/icons.ts check`), run by `bun run check` between `check:textures` and `check:gradients`.
- Checks: `bun run check` passes: biome (66 files), rumdl (110 files), luacheck (151 files, 0 warnings), StyLua, the Lua parse check, forbidden APIs; 184 Bun tests in 14 files; 716 Lua specs in 48 files (VaultComponentsLib 351, VaultUI 239, Lightning Bug 126); `check:addons`, `check:palette`, `check:textures`, `check:icons`, `check:gradients`, `check:repo`. `bun run build` packs all three AddOns; the zips hold both new icons and the four pill masks.
- Still needs an in-game look:
  - Lightning Bug on the Mac: the hint reads Command+C, Command+C copies, it fits beside the buttons, and Escape clears it with the window still open.
  - Both new icons show in the AddOn list and read well at that size.
  - Switches (md and sm) are pills with round thumbs and no seam where the caps meet; Slider and ScrollArea pills; the Masks page's Full stays a pill while Width and Height are dragged.
  - Rotate once and looped (with "Out" smoothing a loop may pulse; say if it should be linear).
  - Shadows in dark and light mode: None, Surface and Floating clearly differ on the Textures page's `$background` stage.
  - Dark-mode shadows (ADR-0042): black at 60% reads well and is not too heavy on the window, popovers and the Textures page; Surface and Floating, which share one colour, still tell apart by reach and offset; `/vcl` mode changes recolour shadows on the next frame; light mode looks exactly as before.
  - Switch off track (ADR-0043): visible on the window background and on cards in Base and VaultUI dark mode; VaultUI amber light mode, where off is now dark grey (neutral-35) with a neutral-80 thumb and reads darker than on; the new thumb colours; hover darkens the track in dark mode and lightens it in light mode. Check on the Components, Motion and About pages in both modes.
  - The checklist commands that were expanded (Textures 10, 18, 19, 24, 27, 28) have not been run in the client.
- Open, not taken up:
  - `Styles/Base/Slider.lua` still uses `$muted` for its track (1.00:1 on a muted surface); it could move to `$track` (ADR-0043).
  - With a royal, violet or purple accent in dark mode the off track stays 1.00:1 on a muted surface, a palette limit recorded in ADR-0043.
  - The Palette page does not list the track roles yet; its spec pins 16 roles.
  - `placePill` re-anchors masks from `OnSizeChanged`, which could run on a protected frame in combat: worth one probe.
  - The `/vcl` against `/vui` question.
- Next: the owner fully quits and restarts the client (a `/reload` does not load new icon or texture files), then re-checks the items above.

### Session 11: the VaultUI window, contract 0.7 and Lightning Bug's close icon

- Decision: [ADR-0040](decisions/ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md), accepted by the owner, with the build spec [plan/vaultui-window.md](plan/vaultui-window.md). The owner's answers: developer pages hidden by default (a switch on the About page, saved per account); build everything; Escape-to-close ships on, behind the one switch `Keys.ENABLED` in `Core/WindowKeys.lua`; icons drawn as lines.
- Built in 15 units (U0 to U14, spec section 10.1), each reviewed for Lua and taint after it was built:
  - U0: test stubs and harness (missing `.toc` files skipped as the game does, restrictions dispatched as the client does, keyboard, lines, Slider, EditBox, ScrollFrame, the Escape-check globals).
  - U1: Lightning Bug's close icon at the top right (VaultComponentsLib's IconButton, or its own X drawn with two lines); no Close button at the bottom.
  - U2: the Style module's `mode` and `reducedMotion` settings and `Style.IsOn()`.
  - U3: VaultComponentsLib foundation: `forceStates`, `iconSize` tokens, eight line icons (`Core/Icons.lua`), `VCL.IsRestricted`, `VCL.TextureList`, the restriction queue now runs a frame after a restriction ends (never inside `ADDON_RESTRICTION_STATE_CHANGED`), Base recipes split into `Styles/Base/<Name>.lua`, contracts into `contracts/Components/<Name>.lua`, `/vcl gallery`. Contract 0.7.
  - U4 to U7: Surface, Text, Separator, IconButton, Switch, Slider, Input, Tabs (with TabsTrigger) and ScrollArea.
  - U8: the window (`Core/Window.lua`, `Core/WindowKit.lua`, `Core/WindowKeys.lua`), `/vui` opens and closes it, `/vui help`, the launcher's left-click, developer mode (`VaultUIDB.global.developerMode`), the named command `vaultui.openWindow`. Plugin API 0.2.
  - U9 to U13: the ten pages: Appearance, Motion, About; developer pages Palette, Textures, Gradients, Class colors, Media, Components, Testing.
  - U14: these docs.
- Review fixes, each with a spec that fails without it:
  - Text: a boolean or table `text` now shows through `tostring` instead of erroring in `SetText`. IconButton: an open tooltip follows a label change and hides when the label goes away.
  - Input: `GetValue()` and `onSubmit` now report the text the field really holds after `maxLetters` cuts it.
  - Tabs: labels are measured before the right anchor is set (a two-sided anchor gave a cut width in game); a secret `value`, label or heading is refused before any comparison (ADR-0016).
  - ScrollArea: `SetContentHeight` reports a value that is not a finite number instead of passing infinity to the slider.
  - Window: `ShowPage` while the window is closed waits for it to open before `build` or `refresh`, so every `refresh` gets its `hide`.
  - About: the developer switch refreshes the page, so the refused-page line goes at once. Palette and Class colors: secret cursor, scale, position and class values are tested before they are compared. Gradients: a group with no name no longer breaks the page.
  - Specs that passed without checking anything were tightened in style, input, appearance, textures and components; `kernel_spec.lua` now expects plugin API 0.2.
- Checks: `bun run check` passes: biome, rumdl, luacheck (150 files), StyLua, the Lua parse check, forbidden APIs; 174 Bun tests; 669 Lua specs in 47 files; `check:addons`, `check:palette`, `check:textures`, `check:gradients`, `check:repo`. `bun run build` packs all three AddOns, each zip holding every file its `.toc` lists.
- Docs: the three AddOns' `CLAUDE.md` and `README.md`; the window checklist in [agents/in-game-smoke.md](agents/in-game-smoke.md), with the older steps the pages now cover marked "(window: <page>)"; notes under PLAN Phases 2, 4 and 8 (nothing ticked before the checklist passes); five glossary rows.
- For the owner:
  - Done at the owner's request: `.claude/skills/new-component/SKILL.md` now follows the contract 0.7 layout (`contracts/Components/<Name>.lua`, `Styles/Base/<Name>.lua` before `Styles\Base.lua` in the `.toc`, the gallery as the window's Components page) and the rules the build and reviews settled (widgets own their values, hover and pressed cleared on hide, secret-safe nil checks).
  - Open choices from the reviews, none blocking:
    - `Core/Window.lua`: `Window.Open("<developer page>")` with developer pages off shows About without the "Turn on developer pages" line until the next refresh (`refused` is set after `ShowPage` runs About's refresh). Suggested fix: refresh again after setting it.
    - `Button.lua` and possibly `Switch.lua` compare a possibly secret `label` with nil, the pattern fixed in Tabs.
    - A disabled Tabs list does not give its triggers the `disabled` state, and `forceStates` is not passed to the triggers.
    - The Slider relies on its scripts to turn the mouse on, where ScrollArea calls `EnableMouse(true)`; check in game with probe P4.
    - A ScrollArea takes every wheel notch even when it cannot scroll, so a nested one stops its page from scrolling (probe P11).
    - Appearance: Enter clears the accent field's focus, so the next refresh replaces a refused value and its red outline.
    - `Icons.Apply` falls back silently for a size or color it cannot resolve; it could report through `ns.Report`.
    - Test stub gaps (U0): `Show` and `Hide` do not run `HookScript` hooks, `SetToplevel` and `EnableMouseWheel` record nothing; specs work around them.
  - All files are still untracked; no commits were made.
- Hardening after the reviews, each fix with a spec case that fails when it is reverted:
  - Window: `Window.Open("<developer page>")` with developer pages off now sets the refused id before About builds and refreshes, so the "Turn on developer pages" line shows on that same open (closes the first open choice above). The extra refreshes in `about_spec.lua` that worked around it are gone.
  - Secret labels: Button, Switch, Input (placeholder) and IconButton guard their nil checks with `ns.Secrets.IsSecret(x) or x ~= nil`, as Text and Tabs do (closes the second open choice). `tests/VaultComponentsLib/secretnil_spec.lua` loads the components through a loader that turns a nil comparison on a test secret into an error.
  - Test stubs: `Show` and `Hide` run `OnShow` and `OnHide` with their `HookScript` hooks only when visibility really changes, and pass down to shown children; `SetToplevel`/`IsToplevel`, `GameTooltip:IsOwned` and a `GameTooltip` hide that clears the owner (closes the stub gap above). The windowkeys workaround is gone. The two leftover workarounds (the `SetToplevel` wrapper in `window_spec.lua` and the `IsOwned` stand-in in `iconbutton_spec.lua`) are removed.
  - Testing page: leaving a broker button hides GameTooltip only if the button still owns it (or the client has no `IsOwned`).
  - WindowKeys: a shown popup blocks Escape only when its `hideOnEscape` is set (or secret), so the death popup no longer keeps the window open; the three `HousingBlueprint` Export, Import and Rename frames join `Keys.FRAMES`, and spec section 3.7 lists them.
  - Input's placeholder is left-aligned; Switch, Slider, Input and Tabs triggers clear hover and pressed on `OnHide`, so a reopened or pooled control is not stuck.
  - Window: when UIParent hides and shows again, the current page is turned on and refreshed again, so its `hide` still runs; an `opening` flag stops a double refresh on open.
  - Media: the font sample is translated and held to the content width on one line.
  - Version check: `Core/Version.lua` checks for the contract 0.7 API rather than comparing `VCL.VERSION` (still "0.0.0" before the first release); with an older library, `Window.Open` says once that VaultComponentsLib must be updated and stays shut. ADR-0006 asks for a `lib.VERSION` check, so a follow-up should move to a version gate after the first release. The new locale line is listed in spec section 8.
  - Kernel: a plugin whose id is `vaultui` or another plugin's id (for example "Vault.UI", or "My.Plugin" after "MyPlugin") is refused with an error telling the author to rename the folder.
  - Confirmed review findings with no spec: a secret `hideOnEscape` (the stubs treat a secret as truthy) and whether `GameTooltip:SetText` accepts a secret IconButton label (needs an in-game check).
- Checks after the hardening: `bun run check` passes: biome (64 files), rumdl, luacheck (151 files, 0 warnings), StyLua, the Lua parse check (LuaJIT plus scan), forbidden APIs; 174 Bun tests; 693 Lua specs in 48 files (VaultComponentsLib 336, VaultUI 235, Lightning Bug 122); `check:addons`, `check:palette`, `check:textures`, `check:gradients`, `check:repo`.
- Next: owner fully quits and restarts the client, then runs "The VaultUI window" checklist in [agents/in-game-smoke.md](agents/in-game-smoke.md) (spec section 12), reporting probes P1 to P14 from spec section 13 (P1, Escape without opening the game menu, decides whether `Keys.ENABLED` stays on); then commits.

### Session 10: button colors, hover and text from the colors checklist

- Owner's colors checklist, steps 4 to 10: three window buttons were near-pure red and did not react to hover; every label looked muddy; `/vui accent #ffff00`, `zinc` and `/reload` behaved as expected.
- Red: Lightning Bug used Button's `secondary` variant, which follows V2's secondary role (strawberry). Strawberry 50 and its one-step hover, 55, are both clipped to almost the same red on screen (OKLab distance 0.028; azure's visible hover is 0.052).
- Muddy: session 9's `GameFontHighlight` template gave every label the game's black drop shadow, and `Paint.ApplyText` never cleared it.
- Fixes (ADR-0039, amends ADR-0025):
  - Hover and pressed fills are now the nearest step that looks different on screen: an OKLab distance of 0.05 and 0.10 from the fill as drawn.
  - New `neutral` Button variant (gray, filled, `$muted` with `$foreground`), with `muted-hover` and `muted-pressed`. Lightning Bug uses it for Close, Full / short and Session / all.
  - `Paint.ApplyText` always sets the shadow: none unless a part sets `textShadow`.
  - VaultComponentsLib contract 0.6.
- Test stubs: font strings made from `GameFont*` templates start with the black shadow, and shadow color and offset can be read back. New specs check that every Lightning Bug button visibly changes on hover and has no label shadow; removing the fix makes them fail.
- The "another AddOn took over the error handler" line was Talents Forever, which the owner had deleted but which is back in the AddOns folder (changed 12:08 today). `/lbug status` now also says when the handler was first seen changed (while an AddOn loaded, Blizzard's included, at login, or later) and whether the new holder is the handler from before Lightning Bug.
- In-game checklist: the colors checklist expects the gray buttons and crisp labels. Steps 21 to 23 of the textures checklist now have tested one-line snippets.
- Next: owner `/reload`s and repeats colors steps 3, 4 and 7, then runs "Another AddOn holds the error handler" (Talents Forever is enabled; step 5 also needs Macro Vault Pro) and the textures checklist.

### Session 9: first in-game look

- Owner's first in-game look: `/lbug` opens the window, but its buttons are the game's plain buttons, so `VCL.Button` fails in the client (it works in the headless tests). Lightning Bug used to swallow the reason; `Window.libraryError` now keeps the first one and `/lbug status` prints it.
- No AddOn has an entry in the game's options yet: that is PLAN's unticked "Settings" item, not a bug.
- `/vui` is now VaultUI's only slash command (the owner asked to drop `/vaultui`). Bare `/vui` prints the version and the command list; the launcher no longer prints the list twice. New `tests/VaultUI/slash_spec.lua`.
- PLAN Phase 4: a "VaultUI" button on the pause menu (owner's request), built as our own button on `GameMenuFrame`, not with Blizzard's `AddButton`, which would taint the menu. Needs a probe and an ADR first.
- The reason, from the game: `FontString:SetText(): Font not set`. `VCL.Button` created its label with no font and set the text before Paint applied the recipe's font. The label now starts from `GameFontHighlight`. The test stubs now refuse `SetText` on a font string with no font, as the client does, so this can't pass headlessly again (it failed 16 specs before the fix).
- `/vui accent` had nothing visible to change: the only VaultComponentsLib UI so far is Lightning Bug's window buttons, which were falling back to plain ones.
- Confirmed in game (owner, 2026-12-18): Lightning Bug's window uses VaultComponentsLib buttons, and `/vui accent` recolours them at once.
- Next: owner runs the rest of the "Colors from the V2 palette" checklist (hover and press, hex colors, light mode), then the session 8 next step.

### Session 8: review fixes for Lightning Bug's chained mode

- Tail calls: both installed wrappers pass errors on with a tail call, two in a row when both are enabled. `Capture.lua` now counts the `(tail call)` lines right below the handler once per new holder, before the first capture, and adds them to the stack level, for the stack, the locals and the fallback level. Native mode is unchanged. Recorded in ADR-0038 (same change, not yet committed) and research 10, section 13.
- The wrapper scan is no longer used up by a first error with no stack height; it runs on that holder's first error with a height.
- `Capture.takers` skips `Blizzard_` modules and Lightning Bug itself.
- The texts show AddOn titles (`C_AddOns.GetAddOnTitle`, colour codes removed), so "Talents Forever", not "TalentsForeverBook". "first seen as X loaded" is now "first noticed when X loaded".
- `/lbug help` says that other AddOns' logs and the game's error window see the test error.
- Tests: five new or extended specs in `chain_spec.lua`; the stub has `C_AddOns.GetAddOnTitle`.
- Next: owner runs the "Another AddOn holds the error handler" checklist with both Talents Forever and Macro Vault Pro enabled and locals on (step 5 settles whether the tail-call correction is right), then commits as in session 7.

### Session 7: Lightning Bug stops warning about wrappers that pass errors on

- Problem seen in game: every session, chat said another AddOn replaced the error handler. Cause: Talents Forever and Macro Vault Pro load after Lightning Bug and wrap the handler, but both pass every error on ([research 10](research/10-error-catcher-technical.md), section 13).
- Decision: [ADR-0038](decisions/ADR-0038-lightning-bug-trusts-wrappers-that-pass-errors-on.md), amending ADR-0022's "displaced" mode. New mode `chained`; no chat line for `displaced`; the other AddOn named from `ADDON_LOADED` and from the stack, without reading its data; `/lbug test`.
- Lightning Bug: `Capture.lua` (confirm and name wrappers, one stack scan per new slot holder, the test watch), `Replace.Slot` (the words), `/lbug status`, the window's status line and the tooltip in plain colour, `/lbug test` in `Slash.lua`, a plain-words line for the test record in `Text.lua`, `Window.Status()` for specs, no displaced chat line in `Init.lua`.
- Tests: new `tests/LightningBug/chain_spec.lua` (13 specs); two specs that pinned the old chat line updated. The harness can route a timer's error to the error handler (`world.timerErrors`).
- Not verified yet (needs the game): whether a tail-calling wrapper shifts the stack Lightning Bug reads by one level, and the real names shown. Checklist: "Another AddOn holds the error handler" in [`agents/in-game-smoke.md`](agents/in-game-smoke.md).
- Next: owner runs the "Another AddOn holds the error handler" checklist with Talents Forever enabled (step 5 settles the tail-call question), reviews ADR-0038, then commits as `fix(lbug): confirm wrappers that pass errors on instead of warning at login`. The session 6 next steps still stand after that.

## 2026-12-17

### Session 6: the full gradient packs leave the repository

- Decision: the full V2 gradient packs stay in the owner's catalog; the repository commits only the picked gradients ([ADR-0037](decisions/ADR-0037-keep-the-full-v2-gradient-packs-out-of-the-repository.md), amending ADR-0033's source copies). This settles the release blocker session 5 recorded for `tools/v2-gradients/`.
- Removed: the six packs' JSON and stylesheets (12 files) from `tools/v2-gradients/`, each first confirmed byte-identical to the catalog's copy with `cmp`. The repository has no commits yet, so they were never published.
- Added: `tools/v2-gradients/sampler.json` (generated: the 668 picked gradients' names, CSS values and kinds, and each pack's count). `picks.json` keeps its shape; only its `generatedFrom` text changed.
- Tooling: `scripts/gradients.ts` reads the full packs only from the catalog (`--catalog`, else `V2_GRADIENTS_CATALOG`, else the default under the home folder). `gradients:pick` writes `picks.json` and `sampler.json` and builds; `gradients:build` refreshes `sampler.json` from the catalog, or with `--offline` builds from `sampler.json` alone; `check:gradients` needs no catalog and refuses any file outside the folder's allow-list, and any extra field in `sampler.json` or `picks.json`. `gradients:sync` is gone. `.gitignore` ignores pack files there as a second guard.
- Tests: tests over the full packs (all 2,183 parse, the error bound over every gradient, the exact 838-pick match, the preview) skip without the catalog. New CI-runnable tests on a synthetic catalog cover sampler and picks mismatches, the allow-list, extra JSON fields, offline builds, stale Lua and the 6-per-group limit.
- Regenerated: `gradients:pick --max 6` reproduced the same picks exactly, and the Lua in `Palettes/V2/Gradients/` came out byte-identical.
- Next: owner reviews ADR-0037 and the sampler preview, and reviews ADR-0035 (accept or change); then commits (the sampler commit is breaking for VaultComponentsLib, as session 5 says); then the in-game checklists (Foundation load, Colors, then Textures, gradients, class colors and libraries). Before a release, run `bun run check` on the owner's machine so the catalog-only tests run.

### Session 5: a curated gradient sampler; API, SDK and docs decisions

- Decisions: the AddOn ships a curated sampler, at most 6 gradients per group, picked by the owner's DisplayVault method and likely cut further before go-live ([ADR-0033](decisions/ADR-0033-ship-a-sampler-of-the-v2-gradient-packs.md), superseding ADR-0031); public API versioning and deprecation, from each surface's 1.0 ([ADR-0034](decisions/ADR-0034-public-api-versioning-and-deprecation-policy.md)); a plugin SDK after plugin API 1.0, proposed ([ADR-0035](decisions/ADR-0035-a-vaultui-plugin-sdk-after-the-plugin-api-reaches-1-0.md)); player and developer docs on vanishsvault.com/learn, written in a new `learn/` folder ([ADR-0036](decisions/ADR-0036-player-and-developer-documentation-on-vanishsvault-com-learn.md)).
- Tooling: `scripts/gradient-picks.ts`, a port of DisplayVault's picker. At 8 per group it reproduces DisplayVault's stored 838 picks exactly, pack by pack and group by group (fixture `scripts/fixtures/displayvault-picks-8.json`, extracted by `scripts/fixtures/extract-displayvault-picks.ts`). `bun run gradients:pick --max 6 [--preview <file>]` writes `tools/v2-gradients/picks.json`; `gradients:build` ships only the picks and names any picked id that does not exist; `gradients:sync` also copies each pack's stylesheet (the groups live there).
- VaultComponentsLib: 668 of 2,183 gradients in 114 groups (Color 174, '80s Synthwave 90, Cyberpunk 36, Pastel 126, Pop 66, Rare Earth 176). `Palettes/V2/Gradients/*.lua` went from 226,960 to 75,303 bytes (the folder from 291,916 to 140,397 bytes with licenses and notice). `VCL.Gradient.Groups(pack)` and `VCL.Gradient.List(pack, group)`; contract 0.5. Specs and the in-game checklist now use ids in the sampler. `bun run check` passes: 158 Bun tests, 315 Lua specs.
- Review round: the build and `gradients:pick` now refuse more than 6 per group (a group over the limit, `max` above 6 in `picks.json`, or `--max` above 6), so the ADR-0033 ceiling is enforced. ADR-0034 now names its two changes to ADR-0012 (1.0 at go-live; `needs` selects a major) and keeps the four-member `VaultUI` global, splits Commands into one surface per AddOn, gives the ledger a date and a minor that must both pass, bounds the Blizzard exception, and puts migration notes in `BREAKING CHANGE:` footers. ADR-0036 makes the site's own parser the gate (the local check is a pre-check) and publishes each AddOn's part from its own tag. ADR-0033 no longer says a gradient token always resolves.
- Docs: links to ADR-0028 in `THIRD-PARTY.md` and the library notices; the root `CLAUDE.md` Sources table now allows LGPL or unlicensed libraries when the owner approves them in an ADR. Plan items for ADR-0034 and ADR-0036 are in PLAN Phase 8.
- Outside the repository: a Discord plan for the API-change channels (ADR-0034) was drafted for the owner; it is not in this repository.
- Blocked before any release: whether the public repository may keep the full pack JSON and stylesheets in `tools/v2-gradients/` (owner, ADR-0033), and LibDataBroker's missing license (ADR-0028).
- Next: owner reviews the sampler preview (`bun run gradients:pick --max 6 --preview $TMPDIR/gradient-sampler.html`) and edits `picks.json` if wanted, and reviews ADR-0035 (accept or change); decides on the repository copies of the full packs; then commits (the sampler commit is breaking for VaultComponentsLib: use `feat(vcl)!:` with a `BREAKING CHANGE:` footer saying that 1,515 pack gradient ids were removed, contract 0.4 to 0.5, and that plugins should check `VCL.Gradient.Has(id)` or use gradient tokens); then the in-game checklists (Foundation load, Colors, then Textures, gradients, class colors and libraries).

### Session 4: V2 primitives, shared libraries, textures, VCL.Paint, gradients and class colors

- Decisions: non-color tokens from V2's primitives ([ADR-0027](decisions/ADR-0027-non-color-tokens-come-from-v2-primitives.md), which also records the ADR-0025 contrast-figure correction); LibSharedMedia-3.0, CallbackHandler-1.0 and LibDataBroker-1.1 embedded unmodified, the AddOn compartment instead of LibDBIcon ([ADR-0028](decisions/ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md)); white textures tinted at run time with shading layers ([ADR-0029](decisions/ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md)); `VCL.Paint` ([ADR-0030](decisions/ADR-0030-vcl-paint-paints-any-region-by-token.md)); the six V2 gradient packs ([ADR-0031](decisions/ADR-0031-gradients-from-the-six-v2-gradient-packs.md)); class colors ([ADR-0032](decisions/ADR-0032-class-colors-from-the-client-at-runtime.md)). Findings: [research 16](research/16-textures-gradients-animation.md).
- VaultComponentsLib: `Palettes/V2/Primitives.lua` and tokens from it; `Libs/` with CallbackHandler and LibSharedMedia, `VCL.Media`; 17 generated TGA textures (`bun run textures:build`, `check:textures`); recipe `layers`, `gradient`, `mask` and `shadow`; `VCL.Animate`; `VCL.Paint`/`Unpaint`; `VCL.Gradient` with 2,183 pack gradients (`gradients:build`, `gradients:sync`, `check:gradients`); `VCL.ClassColor`. Contract 0.4.
- VaultUI: `Libs/LibDataBroker-1.1`, a "VaultUI" launcher and compartment entry (`Core/Launcher.lua`), `ns.RunSlash`.
- Test infrastructure (shared): the harness expands `.xml` files from a `.toc`; the stubs gained textures, masks, animations, class APIs, `CreateColor`, `securecallfunction` and `getfenv(0)`. All three AddOns' CI re-runs.
- Review round: twelve findings fixed, among them hard stops, refinement depth 6 (worst 6.7/255), the sublevel fallback, combat handling of canvases, `CUSTOM_CLASS_COLORS` set late, secret `IsProtected` in `VCL.Animate`, small-frame shadows. The LGPL-2.1 text for LibSharedMedia (`LICENSE.txt`) is the official text downloaded from <https://www.gnu.org/licenses/old-licenses/lgpl-2.1.txt> (26,419 bytes, SHA-256 `20e50fe7aae3e56378ebf0417d9de904f55a0e61e4df315333e632a4d3555d95`), as `NOTICE.md` records; ADR-0028 has an erratum for its earlier wording. `bun run check` passes: 142 Bun tests, 314 Lua specs.
- Plan: the probe-results note is now research 17 and the HUD design note research 18, because 16 is taken.
- Blocked before any release: the owner's license decision on shipping the paid gradient packs publicly (ADR-0031), and acceptance of LibDataBroker's missing license (ADR-0028).
- Not verified yet (needs the game): everything visual and every fact research 16 lists as open. Checklist: "Textures, gradients, class colors and libraries" in [`agents/in-game-smoke.md`](agents/in-game-smoke.md).
- Next: superseded by session 5 below. Owner reviews whether to ship all six gradient packs; then commits; then the in-game checklists (Foundation load, Colors, then Textures, gradients, class colors and libraries).

### Session 3: Lightning Bug replaces BugGrabber; the V2 palette and themes

- Owner's decisions: build our own unless noted, LibStub the one exception ([ADR-0021](decisions/ADR-0021-build-our-own-unless-noted.md)); Lightning Bug replaces BugGrabber and offers to turn it off ([ADR-0022](decisions/ADR-0022-lightning-bug-replaces-buggrabber.md)); colors from the V2 Color Palette with accent and surface from any family, plus custom hex ([ADR-0023](decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md)); the palette data keeps V2's license ([ADR-0024](decisions/ADR-0024-v2-palette-data-keeps-its-own-license.md)). Agent decisions: opaque hover and pressed fills, styles that follow their theme ([ADR-0025](decisions/ADR-0025-opaque-state-fills-and-styles-that-follow-their-theme.md)); AddOn CI re-runs on code its specs load, and CI checks the palette ([ADR-0026](decisions/ADR-0026-addon-ci-also-runs-when-code-its-specs-load-changes.md)).
- Lightning Bug: native, blocked and displaced modes; `Replace.lua` (`/lbug replace`, the two-click window button) turns off `!BugGrabber` and `BugSack` for every character, saves and reloads; back-fill from Blizzard's error list at load. No BugGrabber data or events are read. No `OptionalDeps`.
- VaultComponentsLib: V2's 572 colors (clip conversion, matching V2's HEX file), `VCL.Palette`, `VCL.Theme` with the three contrast rules, `VCL.RegisterColorFamily`, contract 0.2. The Tailwind-named palette is gone. VaultUI: `/vui accent`, `/vui surface`, `/vui colors` (defaults amber and neutral).
- Tooling: `bun run palette:build`, `palette:sync --tokens <dir> --product <dir>`, `check:palette` in `bun run check`, CI and the pre-push hook (which now runs `bun run check`); packaged LICENSE files point to folders with their own license.
- Two adversarial review rounds, all findings verified and fixed or deferred. `bun run check` passes: 98 Bun tests, 207 Lua specs (VaultComponentsLib 75, VaultUI 40, Lightning Bug 92), 32 hook tests.
- Correction for the next theming ADR: ADR-0025's 3.26:1 figure is for `VCL.Theme()`'s adjusted dark theme (strawberry-10 text on `secondary/80`), not V2's own; V2's own measures 6.15:1. The decision stands.
- Not verified yet (needs the game): whether `C_UI.Reload()` may be called from AddOn code (PLAN open question), `DisableAddOn` for every character, reading `ScriptErrorsFrame.errorData`, how the colors look. Lightning Bug's Close button is now `secondary`, because the window's own dark background made ghost labels unreadable in light mode. Checklists: "Lightning Bug replaces BugGrabber" and "Colors from the V2 palette" in [`agents/in-game-smoke.md`](agents/in-game-smoke.md).
- Owner: the V2 palette is the owner's own, so its use here needs no further license review (ADR-0024 stands as written). Upstream note for `@v2/tokens`: V2's own themes miss WCAG AA in five pairs (fixed in game by `VCL.Theme`).
- Next: owner runs `bun install`, reviews and approves the first commit and creating V2-VanishsVault/VaultUI (public); then the three in-game checklists; then Phase 1 probes.

### Session 2: Phase 0 foundation built

- Scaffold, CI, Claude Code setup and scripts are done (PLAN Phase 0 ticked). `bun run check` passes: Biome, rumdl, luacheck, StyLua, the Lua 5.1 scan, the forbidden-API scan, 79 Bun tests, 99 Lua specs, the AddOn checks and the repository checks. `bun test ./.claude/hooks` passes (32). `bun run build` packages all three AddOns; no dev files in the zips.
- VaultComponentsLib: Core (Version, Client, Safe, Secrets, Combat, Commands, Color, Tokens, Style, Widget, Paint, Slash), the Base style and `Button`. 42 specs.
- VaultUI: the plugin kernel (sealed `VaultUI` global, capability handles, hook points, per-plugin error guards with a circuit breaker, coalesced events, the profile store), the Style module (the "VaultUI" amber style), `/vui`, and the plugin API contract `contracts/VaultUI.lua`. 26 specs. `AfterCombat` keys are now scoped per plugin so two plugins never replace each other's queued work.
- Lightning Bug: capture with handler chaining and BugGrabber display mode, grouping into problems with caps, the glowing bug button, the window with copyable reports, `/lbug`. 31 specs. VaultComponentsLib removed from its `OptionalDeps` ([ADR-0020](decisions/ADR-0020-lightning-bug-loads-before-the-library.md), superseding ADR-0014).
- Tools: `tools/forever-api/` (`bun run api`, pinned Blizzard source), `scripts/wfg-sync.ts`, release-please per AddOn, GitHub workflows with pinned actions, Dependabot.
- Other: root `README.md`, `docs/THIRD-PARTY.md`, `.luarc.json` and `types/forever.lua`; `tests/run.lua` accepts `tests/<AddOn>` as CI passes it; release-please's unreachable "deps" changelog section dropped.
- Not verified yet (needs the game): everything visual, the sound (`PlaySoundFile` is not in Forever's docs; the code falls back to the raid-warning sound), BugGrabber mode with BugGrabber installed, combat behaviour. Checklist: "Foundation load" in [`agents/in-game-smoke.md`](agents/in-game-smoke.md).
- Known gaps, by design for now: no back-fill of errors raised before Lightning Bug loaded in native mode; no Lua syntax colouring in the report; no Escape-to-close (`SetPropagateKeyboardInput` is restricted in combat); VaultComponentsLib paints square corners and no shadows until the Phase 1 drawing probes.
- Blocked: the Git hooks are not active, because the sandbox cannot write `.git/config`; the owner runs `bun install` once. Nothing is committed and the GitHub repository does not exist yet. The Release workflow needs a GitHub App (contents, pull-requests and issues: write) before it can run. `bun run api:fetch` needs access to codeload.github.com.
- Next: owner runs `bun install`, then approves the first commit and creating V2-VanishsVault/VaultUI (public); then the "Foundation load" in-game checklist, then Phase 1 probes.

### Session 1, continued: research done, owner interview

- Research: all 15 notes are written in [`research/`](research/). A first workflow hit the usage limit; a second one (run `wf_4abf2b2d-a7f`) is fact-checking notes 01, 03, 06, 09, 10, 12, 13, 14, 15 in place and writing the cross-check `research/99-cross-check.md`. Notes 02, 04, 05, 07, 08, 11 are already verified.
- Owner interview, answers (each becomes an ADR):
  - Error catcher name: **Lightning Bug** (folder `!LightningBug`).
  - HUD: **replace from the start** (own unit frames, bars, buffs, nameplates), against the agent's "restyle first" recommendation.
  - VaultComponentsLib delivery: **standalone AddOn** (embedding later).
  - Clients: **Forever only, with a seam** for Midnight retail later.
  - License: **MIT for everything** (copyright DreamScape Visionery, LLC).
  - Actions: **functions plus named commands**, no Lua code strings.
  - wowforeverguides prompts: **original adaptations with links, plus a gitignored local sync** of the pages.
  - Agent tools: **Claude Code only**.
- Wrote ADR-0003 to ADR-0018, the ADR index (`decisions/README.md`), the research index (`research/README.md`), [`glossary.md`](glossary.md) and [`plan/PLAN.md`](plan/PLAN.md).
- Verification run finished: all notes fact-checked; `research/99-cross-check.md` written. Folded in: `PrivateSavedVariables` is absent on Forever; `UnitPower` is secret for every unit; frame-method hooks need a reason and an in-game check (ADR-0016); ElvUI is off-limits to agents (new ADR-0019; ElvUI passages in notes 09 and 12 marked for re-sourcing); plan gained research note 16 (HUD design), localisation, the profile format, more probes, and an owner-questions table.
- Next: Phase 0 scaffold (tooling, CI, Claude Code setup, scripts), then AddOn skeletons and tests.

## 2026-12-16

### Session 1: research, plan, foundation

- Created the local repository at `~/Developer/Game Mods/VaultUI` (`git init -b main`).
- Wrote [`plan/BRIEF.md`](plan/BRIEF.md): the owner's goals restated.
- Prior art found on this machine (all read-only inputs):
  - `~/Developer/Game Mods/DaylightVault`: the owner's DaylightUI plugin monorepo. Reusable tooling: `tools/build.py` (check, package, version, release notes per addon), per-addon GitHub workflows calling shared `_check.yml` / `_release.yml`, Bun husky hooks, Conventional Commits validator, `dev-link` script that symlinks addons into the game.
  - `~/Developer/Game Mods/StandardUI`: the owner's draft spec and LuaLS contracts for a suite-agnostic component library with a style contract (tokens, parts, states, recipes, renderers). Direct ancestor of VaultComponentsLib.
  - `~/Developer/Game Mods/StandardUI_Lab`: a lab addon rendering StandardUI ideas in game.
  - `/Volumes/FTL/Claude/DreamArrowsClassic/sweet-zhukovsky-e1d6b7/app/!BugVault`: the owner's experimental error catcher (catcher, window, bug button, data text).
  - `~/Developer/Game Mods/DaylightUI`: fork of DaylightUI 3.0.1 (source-available; learn from it, never copy). Its `tools/api.lua` answers "does this game function exist on Forever, and does it return secret values?" from Blizzard's API docs in `tests/blizzard/api/` (pinned to Gethe/wow-ui-source, branch `forever`).
  - WoW: Forever client: `/Volumes/FTL/Gaming/World of Warcraft/_forever_` (Interface `16001`).
- `gh` could not reach GitHub from the sandbox; creating the GitHub repository is pending.
- Next: parallel research sweep into `docs/research/`.
