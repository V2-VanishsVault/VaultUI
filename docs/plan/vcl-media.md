# Fonts, a Font Manager, bar effects, textures and glows: build spec

- **Status:** proposed, 2026-12-18, revised the same day after two reviews (section 14) and again after the fact-check of research 17 to 21 (section 14.3), and after the owner's answers of 2026-12-18 (sections 13.4 and 14.4). ADR-0045 to ADR-0051 were accepted by the owner on 2026-12-18, and the font download in section 4.1.1 is approved. Built and tested headlessly on 2026-12-18 (units M0 to M13; section 14.5 lists what the build corrected here); the in-game checklist (section 12, also in [in-game-smoke.md](../agents/in-game-smoke.md)) has not been run. Amended 2026-12-19 by [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md): font import is removed. Section 14.6 lists what changed; removed text below is struck through, not deleted.
- **Decisions:** [ADR-0045](../decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) (fonts as an exception), [ADR-0046](../decisions/ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md) (which fonts, where), [ADR-0047](../decisions/ADR-0047-a-font-manager-page-with-reload-based-disable-and-typed-import.md) (Font Manager), [ADR-0048](../decisions/ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md) (textures and budgets), [ADR-0049](../decisions/ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md) (bar effects), [ADR-0050](../decisions/ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md) (glows), [ADR-0051](../decisions/ADR-0051-sources-policy-rows-for-the-media-references.md) (the references and our own names), [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md) (font import removed, 2026-12-19), [ADR-0067](../decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) (Fredoka, Overpass, Public Sans and Fira Code in; JetBrains Mono out; new budgets; 2026-12-19).
- **Research:** [17](../research/17-legible-font-set-and-licences.md) (font licences and legibility), [18](../research/18-fonts-and-a-font-manager.md) (fonts and the Font Manager), [19](../research/19-animated-bar-effects.md) (bar effects), [20](../research/20-procedural-texture-catalogue.md) (textures), [21](../research/21-glows-alerts-and-lueur.md) (glows and Lueur). Each note ends with a "Revision after review" section and a "Verification" section (fact-checked 2026-12-18).
- **Checked against:** client 1.60.1 (Interface 16001), the pinned Blizzard UI source and `bun run api` (docs build 1.60.1.71427). Desk research only: every in-game behaviour this spec relies on is a probe in section 11.
- **Public API changes:** VaultComponentsLib contract 0.7 to 0.8, additions only (ADR-0034), in two new surfaces, "Media" and "Effects" (section 9). VaultUI's plugin API does not change.

> Changed 2026-12-21 by [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) ([settings-minimap-icons.md](settings-minimap-icons.md) section 1.4): the Motion page is now the Animation developer page (`Pages/Animation.lua`, id `animation`), shown only in developer mode. The Bars, Presets, Bar textures and Glows stages this spec puts on the Motion page are on the Animation page; the old ids `motion#<stage>` open `animation#<stage>`, and Reduce motion moved to the Appearance page's Motion section. The choice that the bar texture gallery is player-visible on the Motion page (sections 14.1 and 14.2) is reversed: the gallery is on the Animation developer page. Where this spec says the Motion page below, read the Animation page.

The owner asked on 2026-12-18 for four things: a legible font set and a Font Manager; a variety of our own bar animations (Smooth Animated Bars as inspiration); lots of generated textures (TrueTextures as inspiration); and animations for later features like the Lueur AddOn. This spec turns the research and ADRs into build units. "VCL" is VaultComponentsLib. "LSM" is LibSharedMedia-3.0, the shared list of named fonts and textures that AddOns read.

## 1. Scope

### 1.1 What is built

- **A new optional AddOn**, **VaultUI Media** (`## Title` in the AddOn list), folder `VaultUI_Media` (the owner's choice, 2026-12-18). ~~It is not the player's own import folder, `VaultUI_MyMedia` (section 5).~~ (Import removed, section 14.6.) It holds the curated fonts, the decorative textures, the bar strips and the flipbook sheets, and depends on VCL (section 3).
- **Fonts:** 4 families (6 files) in VCL and 15 files from 10 families in the media AddOn (two of them add a weight to a core family; ADR-0067, section 14.7), fetched from upstream with their licences; a generated catalog; five font tokens; language masks; `VCL.Fonts`; VCL's first SavedVariables, for the font lists only (section 4).
- **The Fonts page** (Font Manager) in the VaultUI window (section 5).
- **Animate additions** and **`VCL.BarEffects`**: 14 bar effects, 7 presets, and a Bars stage on the Motion page (section 6).
- **Texture generator building blocks**, 12 new structural textures in VCL and 65 in the media AddOn (18 of them `bar` strips), per-AddOn budgets (section 7).
- **`VCL.Glow`**: 13 engine-only glows, 4 more with the media AddOn, and a Glows stage on the Motion page (section 8).
- **Probes on the Testing page** that run the in-game checks a script can run (section 11).

### 1.2 Not in this round

- Replacing the whole game UI's font (chat, nameplates, damage numbers, Blizzard windows). It needs probes F4 to F6 and its own ADR, which must amend ADR-0016 rule 2 ("never write fields onto … global font objects") explicitly.
- Font families through `CreateFontFamily` (probe F6). This round resolves a token per client locale instead (section 4.7).
- The soft-interact (Lueur-like) highlight. It needs probes G1 and G2 and an ADR for the CVars it would change (ADR-0050); Lueur itself sets nine (research 21). The effects it will use are built now.
- Bar effects for absorbs, incoming heals, loss sparks, flipbook fills and cast-bar finishes (probes A3, A5; the cast-bar kit). They get ids when they are built.
- A glow that runs a dash round the border (needs a shared per-frame driver and its own ADR); `charge-ring` until probe G3 passes.
- A Bar or StatusBar component. `VCL.BarEffects` works on any StatusBar the caller owns.
- PNG textures. Everything stays TGA until probe T1 passes (ADR-0048); the flipbook sheets use 32 px cells until then.
- ~~A ready-made import folder to download. It belongs on the player docs site (ADR-0036) once that exists.~~ Moot: import is removed (section 14.6).
- Lightning Bug's ⌘ copy hint. Lightning Bug loads before VCL and keeps its own font; that is in the work log. VaultUI's own text uses the `command` icon (section 4.6).

### 1.3 Not doable (say so in the docs and on the pages)

| Wanted | Why not |
| --- | --- |
| A file picker or drag-and-drop to import a font | AddOn code cannot read the disk, list folders or copy files |
| Removing a font from other AddOns' menus without a `/reload` | LSM has no unregister; the first registration wins until the next load |
| Shipping Expressway | Its own file says "Do not distribute"; Typodermic's free licence forbids embedding in games (research 17). ~~Players who own it can import it~~ Players who own it can add it through any AddOn that registers fonts with LSM (section 14.6) |
| Fonts for Korean or Chinese clients | None of the candidates has Hangul or CJK; those clients keep Blizzard's fonts |
| Bar effects that react to the size, speed or direction of a change (wave height, slosh, particles only on loss) | Health and power are secret: we may show them, not read or compare them (ADR-0016) |
| Animation speed or scroll distance that follows health or power | `SetAnimationSpeedMultiplier` and `AnimTextureCoordTranslation:SetOffset` refuse secrets from AddOn code |
| A spring-physics liquid front like Smooth Animated Bars | Needs Lua every frame; our rules forbid per-widget `OnUpdate`, and even a shared driver could not react to secret values |
| A curve alpha and an alpha animation on the same region | A secret passed to `SetAlpha` gives the region a secret alpha aspect (`Enum.SecretAspect.Alpha`), so its later alpha reads are secret. Whether a playing Alpha animation then replaces or multiplies that alpha is unverified (probe A9); either way the two fight, so they go on separate regions |

## 2. Rules every unit follows

The rules in section 2 of [the window spec](vaultui-window.md) apply unchanged: Lua 5.1, Interface 16001, every API checked with `bun run api`; taint rules (ADR-0016); behaviour props take a function or a named command (ADR-0008); secret values only through `ns.Secrets`; localisation through `L` in VaultUI; our own code only (ADR-0019, ADR-0021, ADR-0051); contract files are the source of truth, every addition marked "since contract 0.8"; no new globals except `VaultComponentsLibDB`; no `OnUpdate` scripts; headless specs and `bun run check` before reporting; no git write commands. In addition:

- **Contract first.** Unit M2 writes all contract 0.8 changes (section 9) before the code units start. Code units implement exactly what M2 wrote; a needed change goes back through the report, not into the contract file directly.
- **Never measure or compare a bar's value.** BarEffects and Glow take secrets only to pass them to `SetValue`, `SetMinMaxValues`, `SetAlpha`, `SetVertexColor` or `SetAlphaFromBoolean`, through `ns.Secrets`.
- **A region gets curve or gate alpha, or an alpha animation, never both.** Curve and gate alpha go on a container frame VCL never reads; animations go on its child textures.
- **Fonts and textures are files we fetch or generate.** No unit copies a font, texture or line of code from `~/Downloads`, from another AddOn or from Blizzard. Nobody looks at renders of reference art while drawing; the generator works from section 7's descriptions.
- **Our own names** (ADR-0051): no effect id, texture key or LSM name repeats a reference's name.
- **Every LSM registration checks `C_UIFileAsset.IsKnownFile` first.** An unknown file is skipped, and one line per session says "Restart the game to load new files". LSM never reports to the error handler because of us.
- **Every `SetFont` runs under `pcall`.**
- **Timers are cancellable.** Use `C_Timer.NewTimer` or a per-handle generation counter, so a released handle never plays later.
- **Reduced motion** (`VCL.Animate.IsReducedMotion()`): ambient loops stop and leave their layer still; one-shots become a short fade or are skipped; information-carrying effects (`wake`, `spectrum`, `redline`) stay.

## 3. The media AddOn

### 3.1 Files

| File | Holds |
| --- | --- |
| `addons/VaultUI_Media/VaultUI_Media.toc` | `## Interface: 16001`, `## Title: VaultUI Media`, `## Dependencies: VaultComponentsLib`, `## X-License: MIT (code); Fonts keep their own licences (see Fonts\*\)`, `## Version`, then `Core\Version.lua`, `Fonts\Catalog.lua`, `Textures\Manifest.lua`, `Media.lua` |
| `Core/Version.lua` | The version, bumped by release-please |
| `Fonts/<Family>/` | Font files, `OFL.txt` or `LICENSE.txt` (plus upstream `NOTICE` for Apache when there is one), `NOTICE.md` (ADR-0045). Fetched by `bun run fonts:fetch` |
| `Fonts/Catalog.lua` | Generated by `scripts/fonts.ts` (section 4.3) |
| `Textures/*.tga`, `Textures/probe-png.png`, `Textures/Manifest.lua` | Generated by `scripts/textures.ts` (section 7). The PNG exists only for probe T1 and is not registered |
| `Media.lua` | At file load: `VCL.Fonts.AddCatalog(pack)` and `VCL.Textures.AddPack(pack)`, each `pack = { name, version, contract = "0.8", folder, ... }`. Nothing else |
| `README.md`, `CLAUDE.md` | What the AddOn is; that it is data only; the budgets |

It loads normally, not on demand, so other AddOns see its LSM entries at login (research 20).

### 3.2 Repository wiring

`bun run check:repo` requires, for every folder under `addons/` with a `.toc` (verified (local), `scripts/check-repo.ts`): an entry in `scripts/addons.ts` (scope `media`, workflow `vault-media.yml`, check `VaultUI_Media CI`, `extraPaths` with `scripts/fonts.ts`, `tools/fonts/` and `scripts/textures.ts`, plus `addons/VaultComponentsLib/` because its specs boot the library); a workflow calling `_check.yml`; a release-please package bumping the `.toc` and `Core/Version.lua`; a manifest entry; and a `tests/VaultUI_Media/` folder. `scripts/commit-scopes.ts` reads scopes from `scripts/addons.ts`. `.rumdl.toml` excludes `addons/*/Fonts/*/` and `addons/*/Media/Fonts/*/` (licence texts are copied unchanged); Biome and StyLua already ignore non-code files.

## 4. Fonts

### 4.1 Which files

Static TTF files the designer or foundry itself publishes, in its own repository or release, pinned in `tools/fonts/fonts.json`. Google Fonts' repository (`google/fonts`) is not a source (the owner's answer, 2026-12-18; ADR-0045); a family's own repository under the `googlefonts` organisation is. We never cut a static file out of a variable font (ADR-0045). If a family has no static release, unit M1 drops it and reports; it does not substitute.

| Where | Family key | Family | Weights | LSM name(s) | Group | Cyrillic | Licence (from the file) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| VCL `Media/Fonts/` | `atkinson-next` | Atkinson Hyperlegible Next | Regular, Bold | Vault Atkinson Next, Vault Atkinson Next Bold | clean | no (Google Fonts build; the foundry file is measured when fetched) | OFL |
| VCL | `atkinson-mono` | Atkinson Hyperlegible Mono | Regular | Vault Atkinson Mono | mono | no | OFL |
| VCL | `plex-condensed` | IBM Plex Sans Condensed | Bold | Vault Plex Condensed Bold | condensed | yes (measured in the fetched file, section 14.5) | OFL (Reserved Font Name "Plex") |
| VCL | `fredoka` | Fredoka | Medium (regular slot), SemiBold (bold slot) | Vault Fredoka, Vault Fredoka SemiBold | clean (headings only) | no | OFL (ADR-0067) |
| Media `Fonts/` | `source-sans-3` | Source Sans 3 | Regular, Bold | Vault Source Sans 3, … Bold | clean | yes | OFL |
| Media | `lexend` | Lexend | Regular | Vault Lexend | clean | no | OFL (static TTFs exist upstream) |
| Media | `overpass` | Overpass | Regular, Bold | Vault Overpass, … Bold | clean | yes | OFL (upstream also offers LGPL-2.1; we ship under OFL; ADR-0067) |
| Media | `public-sans` | Public Sans | Regular, Bold | Vault Public Sans, … Bold | clean | no (Latin only) | OFL (ADR-0067) |
| Media | `plex-condensed` | IBM Plex Sans Condensed | Regular | Vault Plex Condensed | condensed | yes (measured) | OFL |
| Media | `atkinson-mono` | Atkinson Hyperlegible Mono | Bold | Vault Atkinson Mono Bold | mono | no | OFL |
| ~~Media~~ | ~~`jetbrains-mono`~~ | ~~JetBrains Mono~~ | ~~Regular~~ | ~~Vault JetBrains Mono~~ | ~~mono~~ | ~~yes~~ | ~~OFL~~ (removed, ADR-0067) |
| Media | `fira-code` | Fira Code | Regular, Bold | Vault Fira Code, … Bold | mono | yes | OFL (from the 6.2 release zip; ADR-0067) |
| Media | `exo-2` | Exo 2 | Regular, Bold | Vault Exo 2, … Bold | futuristic | yes | OFL |
| Media | `oxanium` | Oxanium | Bold | Vault Oxanium Bold | futuristic | no | OFL |
| Media | `cinzel` | Cinzel | Bold | Vault Cinzel Bold | fantasy (headings only) | no | OFL |

No Roboto family ships: not Roboto, not Roboto Condensed (the owner's answer, 2026-12-18). IBM Plex Sans Condensed takes the core `condensed` role: Bold in VCL for numbers on bars, Regular in the media AddOn. It has strong I/l and tabular digits. This spec first said it had no Cyrillic; the fetched files (version 3.001, "complete") cover every Russian letter, so it registers with the Western and ruRU bits (130) and stays usable on ruRU (section 14.5). With Roboto gone, the other Cyrillic-capable choices are Source Sans 3, Overpass, Fira Code and Exo 2, all in the media AddOn (JetBrains Mono was one until ADR-0067 replaced it with Fira Code).

Marcellus and Alegreya are dropped (the owner's answer, 2026-12-18): Marcellus's static file is only in `google/fonts`, which is not an allowed source, and Alegreya has no static file upstream. The only fantasy face left is Cinzel Bold, for headings; there is no fantasy face for body text and no Cyrillic fantasy face.

Totals at upstream sizes (section 4.1.1, since ADR-0067): VCL 6 font files, 484,416 bytes; media 15 font files, 2,872,248 bytes; in all, 21 font files from 12 families, 3,356,664 bytes. Budgets, checked by `check:fonts` and set in `BUDGETS` in `scripts/fonts.ts`, count font files only and use binary units like the texture test (`256 * 1024`): **VCL fonts 496 KiB (507,904 bytes), which holds with 23,488 bytes to spare** (95 % used; IBM Plex Sans Condensed Bold alone is 208,064 bytes); **media fonts 3 MiB (3,145,728 bytes), which holds with 273,480 bytes to spare** (91 % used). Until ADR-0067 the budgets were 400 KiB (409,600 bytes) and 2 MiB (2,097,152 bytes). The Cyrillic, ⌘ and licence columns are measured from each fetched file, not taken from this table. A family split across both AddOns (IBM Plex Sans Condensed, Atkinson Mono) is one family: without the media AddOn, its missing weight resolves to the weight that is present.

#### 4.1.1 The download list (measured 2026-12-18)

Every file unit M1 fetches, from its upstream repository's default branch (`main`, `master`, or Source Sans 3's `release`). Sizes were measured on 2026-12-18 as the `Content-Length` of an HTTP `HEAD` request to `raw.githubusercontent.com` (no file body was downloaded; the GitHub contents API was rate-limited that day). They match the GitHub API sizes recorded earlier the same day for every file listed both ways. Unit M1 still pins version, URL and SHA-256, and re-measures. The owner approved downloading these files and their licence texts on 2026-12-18.

Font files:

| # | File | Target | Host and path | Bytes |
| --- | --- | --- | --- | --- |
| 1 | `AtkinsonHyperlegibleNext-Regular.ttf` | VCL | github.com `googlefonts/atkinson-hyperlegible-next`, `main`, `fonts/ttf/` | 65,068 |
| 2 | `AtkinsonHyperlegibleNext-Bold.ttf` | VCL | same | 66,792 |
| 3 | `AtkinsonHyperlegibleMono-Regular.ttf` | VCL | github.com `googlefonts/atkinson-hyperlegible-next-mono`, `main`, `fonts/ttf/` | 52,020 |
| 4 | `IBMPlexSansCondensed-Bold.ttf` | VCL | github.com `IBM/plex`, `master`, `packages/plex-sans-condensed/fonts/complete/ttf/` | 208,064 |
| 15 | `Fredoka-Medium.ttf` | VCL | github.com `hafontia-zz/Fredoka-One`, commit `35c584ff`, `fonts/ttf/` (ADR-0067) | 45,364 |
| 16 | `Fredoka-SemiBold.ttf` | VCL | same | 47,108 |
| 5 | `SourceSans3-Regular.ttf` | media | github.com `adobe-fonts/source-sans`, `release`, `TTF/` | 431,196 |
| 6 | `SourceSans3-Bold.ttf` | media | same | 428,176 |
| 7 | `Lexend-Regular.ttf` | media | github.com `googlefonts/lexend`, `main`, `fonts/lexend/ttf/` | 100,264 |
| 8 | `IBMPlexSansCondensed-Regular.ttf` | media | as file 4 | 207,792 |
| 9 | `AtkinsonHyperlegibleMono-Bold.ttf` | media | as file 3 | 53,544 |
| ~~10~~ | ~~`JetBrainsMono-Regular.ttf`~~ | ~~media~~ | ~~github.com `JetBrains/JetBrainsMono`, `master`, `fonts/ttf/`~~ | ~~270,224~~ (removed, ADR-0067) |
| 17 | `Overpass-Regular.ttf` | media | github.com `RedHatOfficial/Overpass`, commit `c580d28b`, `fonts/ttf/` (ADR-0067) | 210,416 |
| 18 | `Overpass-Bold.ttf` | media | same | 215,496 |
| 19 | `PublicSans-Regular.ttf` | media | github.com `uswds/public-sans`, commit `e40fcf56`, `fonts/ttf/` (ADR-0067) | 84,836 |
| 20 | `PublicSans-Bold.ttf` | media | same | 84,744 |
| 21 | `FiraCode-Regular.ttf` | media | github.com `tonsky/FiraCode`, release 6.2, member `ttf/FiraCode-Regular.ttf` of `Fira_Code_v6.2.zip` (ADR-0067) | 289,624 |
| 22 | `FiraCode-Bold.ttf` | media | same zip, member `ttf/FiraCode-Bold.ttf` | 319,368 |
| 11 | `Exo2-Regular.ttf` | media | github.com `NDISCOVER/Exo-2.0`, `master`, `fonts/ttf/` | 170,112 |
| 12 | `Exo2-Bold.ttf` | media | same | 179,104 |
| 13 | `Oxanium-Bold.ttf` | media | github.com `sevmeyer/oxanium`, `master`, `fonts/ttf/` | 28,808 |
| 14 | `Cinzel-Bold.ttf` | media | github.com `NDISCOVER/Cinzel`, `master`, `fonts/ttf/` | 68,768 |

Licence files, one per family per AddOn (all are OFL 1.1 texts):

| # | File | Goes to | Host and path | Bytes |
| --- | --- | --- | --- | --- |
| L1 | `OFL.txt` | VCL `Media/Fonts/AtkinsonHyperlegibleNext/` | `googlefonts/atkinson-hyperlegible-next`, `main`, root | 4,431 |
| L2 | `OFL.txt` | VCL `Media/Fonts/AtkinsonHyperlegibleMono/` | `googlefonts/atkinson-hyperlegible-next-mono`, `main`, root | 4,436 |
| L3 | `LICENSE.txt` | VCL `Media/Fonts/IBMPlexSansCondensed/` | `IBM/plex`, `master`, root | 4,456 |
| L12 | `OFL.txt` | VCL `Media/Fonts/Fredoka/` | `hafontia-zz/Fredoka-One`, commit `35c584ff`, root | 4,388 |
| L4 | `LICENSE.md` | media `Fonts/SourceSans3/` | `adobe-fonts/source-sans`, root | 4,486 |
| L5 | `OFL.txt` | media `Fonts/Lexend/` | `googlefonts/lexend`, `main`, root | 4,436 |
| L6 | `LICENSE.txt` | media `Fonts/IBMPlexSansCondensed/` | as L3 | 4,456 |
| L7 | `OFL.txt` | media `Fonts/AtkinsonHyperlegibleMono/` | as L2 | 4,436 |
| ~~L8~~ | ~~`OFL.txt`~~ | ~~media `Fonts/JetBrainsMono/`~~ | ~~`JetBrains/JetBrainsMono`, `master`, root~~ | ~~4,399~~ (removed, ADR-0067) |
| L13 | `OFL.txt` | media `Fonts/Overpass/` | `RedHatOfficial/Overpass`, commit `c580d28b`, root | 4,392 |
| L14 | `OFL.txt` | media `Fonts/PublicSans/` | `uswds/public-sans`, commit `e40fcf56`, root | 4,390 |
| L15 | `LICENSE` | media `Fonts/FiraCode/` | `tonsky/FiraCode`, commit `eee6db99` (recorded as the 6.2 tag's), root | 4,389 |
| L9 | `OFL.txt` | media `Fonts/Exo2/` | `NDISCOVER/Exo-2.0`, `master`, root | 4,383 |
| L10 | `OFL.txt` | media `Fonts/Oxanium/` | `sevmeyer/oxanium`, `master`, root | 4,384 |
| L11 | `OFL.txt` | media `Fonts/Cinzel/` | `NDISCOVER/Cinzel`, `master`, root | 4,486 |

No Apache file is in the set any more, so no `NOTICE` file is fetched. IBM Plex also has a `license.txt` (4,360 bytes) beside the TTFs; M1 takes the repository's root `LICENSE.txt` and records which one in `NOTICE.md`.

Totals:

| Target | Font files | Font bytes | Licence files | Licence bytes | All bytes | Budget (font files) |
| --- | --- | --- | --- | --- | --- | --- |
| VCL | 6 | 484,416 | 4 | 17,711 | 502,127 | 507,904 (496 KiB): fits, 23,488 spare |
| Media | 15 | 2,872,248 | 10 | 44,238 | 2,916,486 | 3,145,728 (3 MiB): fits, 273,480 spare |
| Both | 21 | 3,356,664 | 14 | 61,949 | 3,418,613 | |

These totals are since ADR-0067 (2026-12-19). Before it: VCL 4 files, 391,944 bytes, budget 400 KiB; media 10 files, 1,937,988 bytes, budget 2 MiB. Files 15 to 22 and L12 to L15 were added by ADR-0067, fetched once on 2026-12-19 from the URLs the owner approved; sizes are of the fetched files.

Dropped on 2026-12-18 (the owner's answers, section 13.4) and not fetched: `Marcellus-Regular.ttf` (46,004 bytes, static only in `google/fonts`, `ofl/marcellus/`; the foundry repository `googlefonts/marcellus` has sources only) with its `OFL.txt` (4,430), and `Alegreya-Regular.ttf` (no static upstream: `huertatipografica/Alegreya` lists no font files, and `google/fonts` has only the variable `Alegreya[wght].ttf`, which ADR-0045 forbids us to instance).

If M1 finds that any family listed here has no static release in its own repository, it drops that family and reports, as section 4.1 says. Losing IBM Plex Sans Condensed would leave the core `condensed` token without a font: M1 then stops and asks the owner instead of dropping it.

### 4.2 Fetching and licences (`tools/fonts/fonts.json`, `scripts/fonts.ts`)

- `fonts.json`: one entry per file: `key` (stable, for example `atkinson-next-regular`), `family` (the family key), `familyName`, `weight`, `group`, `target` (`core` or `media`), `url` (a static TTF in the foundry's own release or repository), `version`, `sha256`, `licence` (`OFL-1.1` or `Apache-2.0`), `licenceUrl`, `noticeUrl` (Apache only, when upstream has a `NOTICE`).
- `bun run fonts:fetch`: downloads each file, its licence text and any `NOTICE`, checks the hash, writes `Fonts/<Family>/` with `NOTICE.md` (upstream URL, version, date fetched). A hash mismatch stops with an error and writes nothing. It needs network access to the upstream hosts; the owner runs it when an agent's sandbox blocks them.
- `bun run fonts:build`: reads every fetched file's `name`, `OS/2`, `cmap` and `hmtx` tables with our own small TrueType reader and writes `Fonts/Catalog.lua` for each target.
- `bun run check:fonts` (added to `bun run check`): hashes match `fonts.json`; **each file's own nameID 13 and 14 agree with its `licence`**; every font folder has a licence file and a `NOTICE.md`, and Apache folders have `LICENSE.txt`; no font file exists that `fonts.json` does not list; the catalogs match what `fonts:build` would write; budgets; no variable font (`fvar` table present) is listed.

### 4.3 The catalog (generated Lua)

One table per target, returned by the file (the media AddOn hands its table to VCL):

```lua
{
  files = {
    { key = "atkinson-next-regular", name = "Vault Atkinson Next", family = "atkinson-next",
      weight = 400, file = "AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Regular.ttf",
      cyrillic = false, command = false, tabular = false, bytes = 65068, licence = "OFL-1.1" },
  },
  families = {
    ["atkinson-next"] = { label = "Atkinson Hyperlegible Next", group = "clean",
      regular = "atkinson-next-regular", bold = "atkinson-next-bold", scale = 1.0 },
  },
}
```

`command` says whether the font has ⌘ (U+2318). `scale` is Atkinson Hyperlegible Next's x-height (0.496 em, its `OS/2` `sxHeight`; this spec first said 0.743, which is that x-height over the cap height) divided by the family's x-height, clamped to 0.9 to 1.1, so swapping fonts keeps text about the same apparent size. The language mask is derived in Lua: Western (128) always, plus ruRU (2) when `cyrillic` is true.

### 4.4 `VCL.Fonts` (new `Core/Fonts.lua`)

VCL gains `## SavedVariables: VaultComponentsLibDB`, holding only `fonts = { disabled = { [familyKey] = true } }`, account-wide (ADR-0047). ~~`imports = { { key, name, path, cyrillic } }`~~ was removed by ADR-0052: a saved `imports` field is set to nil on load (section 14.6).

| Function | Does |
| --- | --- |
| `VCL.Fonts.AddCatalog(pack)` | Adds a pack (`name`, `version`, `contract`, `folder`, `files`, `families`). A pack built for a newer contract major is refused with `false, "contract"`; a duplicate file key is skipped and reported once. Enabled, usable, known files register at once |
| `VCL.Fonts.Families(group?)` | New tables, sorted by group then label: each family plus `source` (`core` or the pack name~~, or `import`~~), `enabled`, `registered`, `usable` (this client's alphabet is covered)~~, `missing` (an import the game no longer knows)~~ |
| `VCL.Fonts.Enable(family)` | Marks it enabled and registers its files now. Returns true |
| `VCL.Fonts.Disable(family)` | Marks it disabled. Returns `"reload"`: it leaves LSM at the next load |
| `VCL.Fonts.Path(family, bold?)` | The full path, the family's `scale`, and true when registered and usable; otherwise `STANDARD_TEXT_FONT`, 1, false |
| `VCL.Fonts.Validate(path)` | `IsKnownFile(path)`, then `pcall(SetFont)` on a hidden FontString owned by this module. Returns true, or false and `"unknown"` or `"refused"`. Never registers anything |
| ~~`VCL.Fonts.Import(entry)`~~ (removed, ADR-0052) | ~~`entry = { key, name, path, cyrillic }`; a full path chosen by the caller. Refuses an empty `name` (`"name-empty"`), and a `name` LSM or a catalog file already has (`"name-taken"`; an import removed this session may be added again with the same name and path), validates, saves, registers. Returns true (and `"unusable"` when saved but not registered on this client), or false and the reason~~ |
| ~~`VCL.Fonts.RemoveImport(key)`~~ (removed, ADR-0052) | ~~Forgets an import; it leaves other AddOns' menus at the next load~~ |

**When fonts register.** At VCL's file load: VCL's `.toc` has `## LoadSavedVariablesFirst: 1`, so `VaultComponentsLibDB` is readable when `Core/Fonts.lua` runs (the directive exists since 11.1.5, research 10 measured it honoured on Forever, and Lightning Bug uses it; research 18, Verification). `Core/Fonts.lua` registers the core catalog~~ and the saved imports~~, each enabled, usable and known file, with `VCL.Media.Register("font", name, path, langmask)`. A `## Dependencies:` AddOn's files run before the dependent's, so this comes before any AddOn that depends on VCL loads. If the saved table arrives later anyway (the directive did not apply), VCL registers at its own `ADDON_LOADED` instead, as Lightning Bug's `Store.lua` does; probe F8 records which path ran. A pack's files register inside `AddCatalog`, at the media AddOn's file load. ~~Imports are re-validated at each load; a failing one stays saved, is marked `missing`, and is not registered.~~ (Removed, ADR-0052.)

### 4.5 Changes to existing VCL files

- `VaultComponentsLib.toc`: `## SavedVariables: VaultComponentsLibDB` and `## LoadSavedVariablesFirst: 1`; `X-License` gains "Media\Fonts (each font's own licence, see the files beside it)".
- `Core/Media.lua`: `Register(type, key, path, langmask?)` passes the mask to LSM (since contract 0.8), checks `IsKnownFile` first for fonts and statusbar textures, and when LSM refuses, does **not** keep the path in VCL's own list and returns false. This brings behaviour in line with the contract text (a patch-level fix, in the changelog).
- `Core/Tokens.lua`: `Tokens.Defaults()` gains `font = { sans = "game", sansBold = "game", mono = "game", condensed = "game", display = "game" }` and `fontNormalize = true` (the recommended library default, ADR-0046). A token value is a family key, `"game"` (`STANDARD_TEXT_FONT`), or a path.
- `Core/Paint.lua`: `ApplyText` resolves the token through `VCL.Fonts.Path` (bold parts use `sansBold`), multiplies the size by `scale` when `fontNormalize` is on, calls `SetFont` under `pcall`, and when that fails or returns false, sets `STANDARD_TEXT_FONT` and reports the failing path once per session.

### 4.6 The ⌘ key

Atkinson has no ⌘ glyph, and Friz Quadrata's coverage is unknown. VCL's line-stroke icon set (`Core/Icons.lua`) gains a `command` icon, so VaultUI can show "⌘ + C" as an icon plus text on macOS clients, whatever the font. Only Source Sans 3, Overpass and Fira Code have the glyph itself (measured; JetBrains Mono had it until ADR-0067 removed it).

### 4.7 Other client languages

| Client | VaultUI `sans` | `mono` | `condensed` |
| --- | --- | --- | --- |
| Western (enUS, deDE, frFR, esES, esMX, ptBR, itIT) | Atkinson Hyperlegible Next | Atkinson Hyperlegible Mono | IBM Plex Sans Condensed Bold |
| ruRU | `STANDARD_TEXT_FONT` (Atkinson has no Cyrillic), or the player's Cyrillic choice | `STANDARD_TEXT_FONT`, or Fira Code | IBM Plex Sans Condensed Bold (it has Cyrillic, section 14.5) |
| koKR, zhCN, zhTW | `STANDARD_TEXT_FONT` | `STANDARD_TEXT_FONT` | `STANDARD_TEXT_FONT` |

The language masks follow section 4.3. The two Atkinson families are Latin-only and register with the Western bit (128) alone; IBM Plex Sans Condensed has Cyrillic and registers with 128 + 2. On ruRU, LibSharedMedia refuses the Atkinson families, so `sans` and `mono` resolve to `STANDARD_TEXT_FONT` (Friz Quadrata's Cyrillic build) until the player picks a Cyrillic family from the media AddOn: Source Sans 3, Overpass, Fira Code or Exo 2 (masks 128 + 2). `condensed` keeps IBM Plex Sans Condensed. (This paragraph first said all three core families were Latin-only; section 14.5.)

Headings (`display`, since ADR-0067): Fredoka SemiBold on Western clients. Fredoka and Public Sans are Latin-only (mask 128); Overpass and Fira Code have every Russian letter (mask 130). On ruRU, LibSharedMedia refuses Fredoka, so headings use `STANDARD_TEXT_FONT` and the Headings chooser lists Fredoka under "Not available"; on koKR, zhCN and zhTW headings use `STANDARD_TEXT_FONT` as every other token does.

## 5. The Fonts page and VaultUI's settings

### 5.1 Files

| File | Holds |
| --- | --- |
| `addons/VaultUI/Modules/Fonts.lua` | `ns.Fonts`: wraps `VCL.Fonts` for the page; stores only `VaultUIDB.global.fonts.hidden` (other AddOns' fonts hidden from our choosers)~~; builds import paths under `Interface\AddOns\VaultUI_MyMedia\Fonts\` (the folder name is VaultUI's, not the library's)~~ |
| `addons/VaultUI/Modules/Style.lua` | Four new per-profile settings: `fontSans`, `fontDisplay`, `fontMono`, `fontCondensed` (a family key or `"game"`). They become VaultUI's font tokens: `sans` and `sansBold` from `fontSans`, and so on. Defaults: `atkinson-next`, `fredoka` (was `game` until ADR-0067), `atkinson-mono`, `plex-condensed` (the owner's answer, 2026-12-18: Atkinson Hyperlegible Next is VaultUI's text font; the library default stays the game font). The `display` token takes the bold file's path of a headings-only family with two different, usable files, so Fredoka draws SemiBold at scale 1 (ADR-0067). A saved `jetbrains-mono` reads as `fira-code`. An unknown or disabled key is kept and drawn with the fallback. Since ADR-0052, a saved `mymedia:` key is just an unknown key |
| `addons/VaultUI/Pages/Fonts.lua` | The page |

### 5.2 The page

Group `settings`, order right after Appearance, title "Fonts". Top to bottom:

1. **Preview row:** an Input with the sample text (default "The quick brown fox jumps over the lazy dog"), a fixed numbers line "12,345  0:59  1lI|0O", a size Slider (10 to 24, default 14), outline Tabs (None, Outline, Thick). Shared by every row; not saved.
2. **Use for VaultUI** (since 2026-12-19, four Selects that draw each font in its own typeface; see [select-and-swatch-picker.md](select-and-swatch-picker.md) section 7 and ADR-0054): four choosers, Body, Headings, Monospace and Condensed, each listing enabled, usable families from the groups that suit it (Body: clean, futuristic and fantasy except headings-only; Headings: all; Monospace: mono; Condensed: condensed and mono), plus "Game default", with a "Show all" Switch. Changing one calls `Style.Set` and every VCL widget repaints.
3. **Font list,** one row per family, grouped (Clean, Condensed, Mono, Futuristic, Fantasy, ~~Imported,~~ From other AddOns). Each row: the sample and numbers line in that font; its name; its source; tags ("No Russian letters", "Headings only", "Has ⌘"); a Switch. For our fonts the Switch enables or disables; for other AddOns' fonts it hides or shows them in our choosers. ~~A row whose font failed `SetFont` shows "Could not load".~~ Since ADR-0054 a row whose font is not available says why in two lines (select-and-swatch-picker.md section 7.3).
4. **Reload line:** after any change, "VaultUI uses this at once. Other AddOns see the change after /reload." and a Reload button (`C_UI.Reload`).
5. **Korean and Chinese clients:** one line instead of the list's tags: "Your game language uses the game's own fonts. The fonts here cover Latin letters only."
6. ~~**Import section**~~ removed by [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md). The struck text is kept as history:
   - ~~The plain steps: "Copy a .ttf or .otf file into Interface\AddOns\VaultUI_MyMedia\Fonts\. In the same folder, create VaultUI_MyMedia.toc with these two lines: ## Interface: 16001 and ## Title: VaultUI My Media. Then fully quit and restart the game." (A `/reload` may be enough: warcraft.wiki.gg says new files under `Interface/AddOns/` need only a `/reload` since 9.0.1. Probe F2 decides; until then the text asks for the restart, which always works.)~~
   - ~~"There is no file picker: the game does not let AddOns read your disk."~~
   - ~~"After a game patch the game may list VaultUI My Media as out of date. Turn on 'Load out of date AddOns' or update the number in its .toc."~~
   - ~~Inputs for the file name and a display name, a "Has Russian letters?" Switch (off by default; "Turn on only if the font includes Cyrillic, so Russian clients can use it"), and an Import button. File names must end in `.ttf` or `.otf`, contain no `\`, `/` or `..`, and be at most 64 characters.~~
   - ~~Results: "Imported." / "The game does not know this file. Check the name and restart the game fully." / "The game found the file but could not load it as a font." / "Another font already uses this name. Choose a different display name."~~
   - ~~Each imported row gets a Remove button, and shows "Not found" when the game no longer knows the file.~~

The page is built on demand like the other pages and holds no `OnUpdate`. Strings go through `L` as written here.

## 6. Bar effects

### 6.1 Animate additions (`Core/Animate.lua`, contract 0.8)

- **`kind = "scroll"`**: a `TextureCoordTranslation` animation. Fields `u` and `v` (offset per cycle, default `u = 1, v = 0`), `duration`, `loop` (default `REPEAT`). The caller's texture must use wrap mode `REPEAT`. Created under `pcall`; if the client refuses it (probe A1), ~~`Play` reports once and returns nil~~ `Play` returns nil without an error (changed 2026-12-19: build 1.60.1.71542 creates one without `SetOffset`, which counts as refused; see [research 19](../research/19-animated-bar-effects.md), Revision 2026-12-19), and the effect uses its fallback (section 6.3).
- **`VCL.Animate.Group(region, specs, opts)`**: several animations in one AnimationGroup (for example translate and fade). `specs` is a list of AnimSpec without `key` or `loop`; `opts` carries `key`, `loop`, `ambient`, `rest`, `startDelay`, `speed` and `onFinished`. Flipbook is allowed once per group.
- **`ambient = true`** (Play and Group): under reduced motion the group stops and the region is left still, at `rest` alpha when given.
- **`startDelay`** (seconds): waits once before the first cycle, with a cancellable `C_Timer.NewTimer`; `Stop` and releasing the region cancel it. Unlike `delay`, it does not repeat each cycle.
- **`speed`** (plain number, default 1): divides every duration at build time. Never a secret.

### 6.2 `VCL.BarEffects` (new `Core/BarEffects.lua`)

| Function | Does |
| --- | --- |
| `VCL.BarEffects.Attach(statusBar, id, opts)` | Builds an effect on a StatusBar the caller owns and returns a handle, or `nil, "cap"`, `nil, "needs-media"` or `nil, "unknown"`. `opts`: `key`, `color` (color reference), `lossColor`, `gainColor`, `intensity` (0–1, plain), `speed` (plain), `source` (`{ unit = "player", power = nil }` or `{ level = 0.5 }`), `thresholds` |
| `VCL.BarEffects.Detach(statusBar, key?)` | Stops and releases one effect or all |
| `VCL.BarEffects.SetValue(statusBar, value, min, max, smooth)` | Passes the value (secret or not) and range to the caller's bar and to every effect bar of ours; `smooth` uses `Enum.StatusBarInterpolation.ExponentialEaseOut`. For callers that feed their own bars |
| `VCL.BarEffects.SetLevel(statusBar, level)` | For `{ level }` sources (previews): a plain 0–1 value; curves are evaluated in Lua because the value is plain |
| `VCL.BarEffects.Ping(statusBar)` | Plays the one-shot effects now |
| `VCL.BarEffects.ApplyPreset(statusBar, presetId, opts)` | Sets the bar texture and tint and attaches the preset's effects |
| `VCL.BarEffects.Effects()` | Built effects only: `{ id, label, needs? }`, `needs = "media"` when the media AddOn is missing |
| `VCL.BarEffects.Presets()` | `{ id, label, texture, effects, color, needs? }` |

**Unit sources.** One frame per unit uses `RegisterUnitEvent` for `UNIT_HEALTH` and `UNIT_MAXHEALTH` (or `UNIT_POWER_UPDATE` and `UNIT_MAXPOWER`). Events mark the unit dirty in one set; one shared `C_Timer.After(0)` flushes the set, so 40 frames create no closure per event. The flush feeds our effect bars with `UnitHealth` and `UnitHealthMax` (or the power calls) straight into `SetValue` and `SetMinMaxValues`, and evaluates each curve with `UnitHealthPercent(unit, true, curve)` or `UnitPowerPercent(unit, power, false, curve)`, passing the result to the effect's container frame with `SetAlpha`. All of it runs under `pcall`: these take `UnitTokenPvPRestrictedForAddOns`, so on a refused enemy unit the effect shows its still look. Nothing reads the value.

**Secret alpha.** `ns.Secrets.HasSecretAlpha(region)` wraps `region:HasSecretAspect(Enum.SecretAspect.Alpha)` under `pcall`. VCL never reads the alpha of a container it fed a secret.

**Caps.** At most 3 effects per bar and 200 running AnimationGroups across all bars, until probe A6. Ambient groups stop on the bar's `OnHide` (`HookScript` on our own container) and restart on `OnShow`.

### 6.3 The 14 effects and 7 presets

Techniques are in research 19, section 4 (working names in brackets). Default periods are slow on purpose (the owner found Rotate too fast); every looping effect takes `speed`.

| Id | Label | Builds | Default period | Fallback if probe fails |
| --- | --- | --- | --- | --- |
| `wake` (Wake) | Wake | Eased bar (loss color) under an instant bar (gain color), main fill clipped to the instant fill edge | — | A3 fails: loss chunk only, no clip |
| `current` (Drift) | Current | `flow-noise` (or `flow-noise-wide` with the media AddOn) scrolled along the fill, `ADD`, fill-clipped | 8 s | A1 fails: an oversized tiled texture moved by `Translation` one tile per cycle in a clip frame |
| `undertow` | Undertow | Two `current` layers, opposite directions | 9 s, 13 s | as `current` |
| `updraft` (Fizz) | Updraft | 6 `dot-glow` sprites in the front-anchored overlay, Group (translate up, fade), `startDelay` | 2.5 s | none |
| `edge-lamp` (Beacon) | Edge lamp | `glow-core` on the fill edge, alpha `BOUNCE` | 2 s | none |
| `wavefront` (Ripple Edge) | Wavefront | `wave-edge` strip on the fill edge, scrolled vertically | 3 s | as `current` |
| `sheen` (Gleam) | Sheen | `sheen-band` translated across the bar, pause as `startDelay` plus `delay` | 5 s | none |
| `ping` | Ping | `glow-core` one-shot scale and fade | 0.4 s | none |
| `redline` | Redline | Pulse texture inside a container whose alpha comes from a threshold curve | 1.2 s | none |
| `throb` (Heartbeat) | Throb | Slow and fast pulse textures in two containers with complementary curves | 2 s, 0.8 s | none |
| `brim` | Brim | `twinkle` sprites in a container with a step curve (near full) | 3 s | none |
| `spectrum` | Spectrum | Three tinted fill layers, each in a container crossfaded by curves | — | none |
| `barber` | Barber | `stripes` scrolled diagonally, fill-clipped | 4 s | as `current` |
| `breathe` (Lantern) | Breathe | Additive copy of the fill, alpha 0 to 0.15 `BOUNCE` | 4 s | none |

| Preset | Bar texture | Effects | Tint |
| --- | --- | --- | --- |
| `molten` | `bar-fire` | `current`, `edge-lamp` | warning |
| `frost` | `bar-frost` | `sheen`, `wavefront` | info |
| `arcane` | `bar-arcane` | `undertow`, `updraft` | primary |
| `verdant` | `bar-nature` | `breathe`, `updraft` | success |
| `void` | `bar-shadow` | `current`, `throb` | tertiary |
| `holy` | `bar-holy` | `sheen`, `brim` | highlight |
| `class` | `bar-soft` | `sheen` | the player's class color |

Presets use media textures; without the media AddOn they report `needs = "media"` and, if applied, use VCL's `white` texture with the same effects.

### 6.4 The Motion page's Bars stage (`Pages/Motion.lua`)

> Changed 2026-12-21 by [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md): this stage is on the Animation developer page (`Pages/Animation.lua`), section `bars`.

- **All effects at once:** one 200 × 14 StatusBar per effect, in a grid, each labelled, all driven by one "Level" Slider (0–100) through `SetLevel` and `SetValue`, so the owner can compare them side by side. A Ping button and "Use my health" (switches every bar to `{ unit = "player" }`).
- **Presets row:** one bar per preset, labelled.
- **Bar textures:** every `bar` texture as a strip with its LSM name ("Vault Marble"), tinted with the accent, and an "Animate" Switch that applies `current` to all strips. This is the player-visible gallery of bar textures (the Textures page is a developer page).
- Unavailable effects show why ("Needs the media AddOn"). Hiding the page detaches everything.

## 7. Textures

### 7.1 Generator (`scripts/textures.ts`)

- New building blocks, all our own code and deterministic: `valueNoise(period, seed)` (a lattice that wraps), `fbm(octaves, period)`, `ridged`, `voronoi(period, seed)` returning F1 and F2 with points copied to neighbouring tiles, `warp(fn, amount)`, `polarWarp`, and SDF shapes (circle, ring, rounded box, hexagon, segment, star).
- A texture entry gains `target` (`core` or `media`) and may use kind `bar` (ADR-0048).
- `build` writes each target to its own folder and manifest: VCL `Media/Textures/` and the media AddOn's `Textures/`. It also writes `probe-png.png` (16 × 16 RGBA, our own writer over Bun's zlib) for probe T1.
- Every `tile` texture is checked for seams: the edge columns (and rows when it tiles vertically) differ by no more than neighbouring columns do.
- **Planning check first:** the test sums `18 + 4 × w × h` over the texture list per target and fails before drawing when a plan exceeds its budget.

### 7.2 Which textures go where

Sizes are TGA bytes (`18 + 4 × w × h`). Approaches are research 20's catalogue; names are new where research 20's followed the references.

| Target | Textures (w × h) | Bytes |
| --- | --- | --- |
| VCL (structural, used by bar effects and glows) | `dot-glow` 16², `glow-core` 32², `sheen-band` 64×8, `edge-glow` 8×64, `fade-h` 64×8, `wave-edge` 8×64, `flow-noise` 128×16 (tiles), `dash` 8×2 (tiles), `ring-soft` 32², `twinkle` 16² (four-point sparkle), `bracket-corner` 16², `teardrop` 16² | 28,952 of the 38,022 left; VCL total about 253 KB of 256 KB |
| Media: bar strips, kind `bar` (18) | `bar-flat`, `bar-soft`, `bar-gloss`, `bar-matte` 8×64; `bar-carbon` 16²; `bar-stripes` 32²; `bar-hex` 64×32; `bar-brushed`, `bar-liquid`, `bar-marble`, `bar-wood`, `bar-plate` (riveted), `bar-fire`, `bar-frost`, `bar-arcane`, `bar-nature` (vines), `bar-shadow` (void smoke), `bar-holy` (light rays) 256×32 | 382,276 |
| Media: overlays (20) | `frosted-glass`, `light-net` (was caustics), `circuit`, `spiral-noise` (was arcane-swirl) 128²; `flow-noise-wide`, `runes`, `rime` 256×32; `spark-field` (was embers), `ice-veins` (was frost-cracks), `smoke`, `forked-arc` (was lightning-arc) 256×64; `hex-grid` 64×128; `scales`, `stripes-wide`, `pillow-highlight`, `pillow-shade` 64²; `stripes-thin`, `chevrons` 32²; `gloss-glass` 8×128; `gloss-round` 8×64 | 735,592 |
| Media: backgrounds (10) | `cloud-noise`, `ridged-noise`, `cell-noise`, `fibers`, `pebble`, `vignette` 128²; `noise-soft`, `linen` 64²; `dots`, `grid-lines` 32² | 434,356 |
| Media: effect sprites (9) | `ring-glow`, `shockwave`, `starburst`, `rune-ring-a`, `rune-ring-b` 128²; `halo`, `flare-4`, `ring-thin` 64²; `streak` 64×16 | 381,090 |
| Media: masks (5) | `mask-hex`, `mask-diamond`, `mask-octagon`, `mask-squircle`, `mask-ring` 64² | 82,010 |
| Media: flipbook sheets (3, 32 px cells) | `fx-bloom-sheet` 256×128 (24 frames), `fx-loop-sheet` 128² (16), `fx-candle-sheet` 128² (16) | 262,198 |

Media total: 65 textures, 2,277,522 bytes, against a 2.5 MB budget (ADR-0048). After probe T1 passes, the media AddOn moves to PNG (budget 512 KB) and the sheets are redrawn with 64 px cells.

### 7.3 Lua side (`Core/Textures.lua`)

- `VCL.Textures.AddPack(pack)` (since contract 0.8): `pack = { name, version, contract, folder, manifest }`; refused with `false, "contract"` for a newer contract major. LSM entries register as for our own, after `IsKnownFile`. `VCL.TextureList(kind)` entries gain `pack` (nil for VCL's own) and `lsmName`.
- Paths take the extension from the manifest entry (`ext`, default `"tga"`).
- Kind `bar`: blend `BLEND`, registered as `statusbar`.
- A missing pack texture resolves to `white` and is reported once.

The Textures page lists pack textures under their pack name and shows each texture's LSM name (`Pages/Textures.lua`).

## 8. Glows (`VCL.Glow`, new `Core/Glow.lua`)

| Function | Does |
| --- | --- |
| `VCL.Glow.Start(host, id, opts)` | Starts an effect on a frame or region and returns a handle, or `nil, "cap"`, `nil, "needs-media"` or `nil, "unknown"`. `opts`: `owner` (caller name), `key`, `color`, `intensity`, `speed` (plain, at start), `size` (relative to the host), `gate` (a boolean that may be secret) |
| `VCL.Glow.Stop(host, key?)` | Stops, cancels timers, and returns the pieces to the pool |
| `VCL.Glow.SetGate(host, key, value)` | Re-applies the gate |
| `VCL.Glow.Effects()` | Built effects only: `{ id, label, group, needs? }` |

- **Effects, engine only, VCL textures (13):** `border-glow` (soft-shadow, `ADD`, alpha `BOUNCE`), `marching-ants` (`dash` scrolled), `corner-lock` (`bracket-corner`, slide in then breathe), `shine-sweep` (`sheen-band` across a round mask), `pulse-ring` (`ring-soft` scale and fade, two staggered), `double-thump` (scale twice, then pause), `flash` (one `ADD` flash), `star-scatter` (`twinkle` sprites fly out), `satellites` (`soft-radial` on a circular Path), `cinders` (`teardrop` motes rise), `light-pillar` (white quad with a vertical gradient plus `noise` scrolled up), `ground-rings` (`ring-soft` squashed 3:1), `firefly` (`soft-radial` on a figure-8 Path with two trailing copies).
- **With the media AddOn (4):** `rune-circle` (`rune-ring-a` and `-b` turning opposite ways), `whirl` (`spiral-noise` with Rotation), `bloom` (birth sheet then loop sheet), `candle` (`fx-candle-sheet`). `charge-ring` is added after probe G3.
- **Parenting:** the glow frame is ours, parented to the host frame (a texture host's parent), anchored around it at once, in or out of combat, one frame level above it. It hides, scales and fades with the host. If probe G7 shows that parenting or anchoring to an action button is blocked in combat, glows for protected hosts are built out of combat and only gated in combat.
- **Gating:** `ns.Secrets.GateAlpha(container, value)` (`Core/Secrets.lua`, since contract 0.8): `container:SetAlphaFromBoolean(value, 1, 0)` when the value may be secret, otherwise `SetAlpha`. The 0..1 versus 0..255 question is probe G5; the helper hides the answer. Evidence so far points to 0..1: the alpha arguments are typed `SingleColorValue`, the type `Region:SetAlpha` takes (verified (Blizzard source), research 21). A plain `false` gate also stops the animations; a secret gate keeps them running behind alpha 0.
- **Caps:** 40 glows per `owner` (default owner `"?"`) and 120 in all; `Start` returns `nil, "cap"` (probe G6 may change the numbers).
- Reduced motion: every glow shows as a still `border-glow`.
- **Glows stage on the Motion page:** every effect at once, in two rows: icon effects on 40 px icon tiles, and world effects (`light-pillar`, `ground-rings`, `rune-circle`, `firefly`, `whirl`, `candle`) on a 160 × 90 "ground" scene (a dark gradient panel with the effect anchored to a point near its bottom). Color from the accent, Intensity and Speed sliders, and a "Gate" Switch that drives `SetGate` with a plain boolean.

## 9. Contract 0.8 summary (unit M2 writes it)

- **Surfaces** (ADR-0034's list can grow): a new "Media" surface (`VCL.Fonts`, `VCL.Textures.AddPack`, font family keys, texture keys, and their LSM names, which other AddOns save) and a new "Effects" surface (`VCL.BarEffects`, `VCL.Glow`, effect and preset ids). Animate's additions stay in the surface Animate already belongs to. Each surface's first version is noted in the contract header.
- `contracts/VaultComponentsLib.lua`: header to contract 0.8; `VCL.Media.Register` gains `langmask?`; `VCL.TextureKind` gains `"bar"`; `VCL.TextureInfo` gains `pack?`, `ext?`, `lsmName?`; `VCL.Textures.AddPack`; `VCL.AnimKind` gains `"scroll"`; `VCL.AnimSpec` gains `u?`, `v?`, `ambient?`, `rest?`, `startDelay?`, `speed?`; `AnimateApi.Group`; the `font` token table (`sans`, `sansBold`, `mono`, `condensed`, `display`) and `fontNormalize`; `VCL.Secrets.GateAlpha`, `VCL.Secrets.HasSecretAlpha`; the `command` icon name.
- New `contracts/Fonts.lua`, `contracts/BarEffects.lua`, `contracts/Glow.lua`: the functions in sections 4.4, 6.2 and 8, with their option and pack classes.
- `VaultComponentsLib.toc`: `## SavedVariables: VaultComponentsLibDB` and `## LoadSavedVariablesFirst: 1`; the `X-License` change (section 4.5); `Media\Fonts\Catalog.lua` and `Core\Fonts.lua` after `Core\Media.lua`; `Core\BarEffects.lua` and `Core\Glow.lua` after `Core\Animate.lua`. The harness skips files later units create (window spec section 10.1).
- Changelog notes for M12: the `Media.Register` fix and the new font tokens (no default look change in the library).

## 10. Tests

### 10.1 Bun (scripts)

- `scripts/fonts.test.ts`: the TrueType reader on a tiny fixture font generated in the test (no third-party file); catalog generation with families and `scale`; licence-file, `NOTICE.md` and Apache `LICENSE.txt` checks; a name table that disagrees with `fonts.json` fails; a variable font fails; budget; unlisted-file detection; a hash mismatch stops `fetch`.
- `scripts/textures.test.ts`: the planning check per target (VCL 256 KB, media 2.5 MB); seams for `tile` textures; the white-fill test exempts only kind `bar`; `bar` textures are opaque; determinism per target; manifests carry `ext`.
- `scripts/check-provenance.test.ts`: a file matching a fixture "reference" folder fails; missing reference folders are skipped.
- `scripts/check-repo.test.ts`: unchanged; the real repository passes with the new AddOn.

### 10.2 Headless Lua specs

| Unit | Spec | Covers |
| --- | --- | --- |
| M3 | `tests/VaultComponentsLib/fonts_spec.lua`, `media_spec.lua`, `tokens_spec.lua`, `paint_spec.lua`, `icons_spec.lua` | Registration at file load from `VaultComponentsLibDB`, and at `ADDON_LOADED` when the table arrives late, with masks (Western, ruRU with and without Cyrillic, koKR none); `AddCatalog` registers at once and refuses a newer contract; unknown files are skipped with one message and LSM is never called for them; Enable registers at once; Disable returns `"reload"`; Path falls back for disabled, unusable and unknown families and returns `scale`; Validate's three outcomes, including a `SetFont` that throws; ~~Import refuses a taken name and never calls LSM with an unchecked path; missing imports stay saved;~~ a saved `imports` field is cleared (ADR-0052); refused paths are not kept by `Media.Register`; `ApplyText` scales sizes, falls back when `SetFont` fails or throws, and reports once; the `command` icon draws |
| M4 | `animate_spec.lua` | `scroll` creates a `TextureCoordTranslation` with the offsets; a refused creation ~~reports once and~~ returns nil without an error (2026-12-19), and so does one without `SetOffset`; `Group` builds one group with several animations; `ambient` stops and leaves `rest` alpha under reduced motion; `startDelay` delays the first play only and is cancelled by `Stop`; `speed` divides durations |
| M5 | `textures_spec.lua` | `AddPack` with the contract check; `TextureList` with `pack` and `lsmName`; extension from the manifest; `bar` registered as statusbar after `IsKnownFile`; a missing pack texture resolves to `white` |
| M6 | `bareffects_spec.lua`, `secrets_spec.lua` | Each effect attaches and detaches with no error; `SetValue` feeds every effect bar with a secret stub value without comparing it; unit sources use `RegisterUnitEvent`, coalesce through one dirty set, feed `UnitHealth` and `UnitHealthMax` into the bars, and pass curve results to a container's `SetAlpha`, never to a region with an alpha animation; a refused `UnitHealthPercent` falls back; caps; hidden bars stop ambient groups; presets with and without the media pack; reduced motion; `GateAlpha` and `HasSecretAlpha` with plain and secret values |
| M7 | `glow_spec.lua` | Each effect starts and stops; parented to the host; anchoring a protected host in combat is not queued; pooling reuses frames and cancels timers; per-owner and total caps return `nil, "cap"`; media effects return `nil, "needs-media"` without the pack; a plain false gate stops animations, a secret gate does not |
| M8 | `tests/VaultUI_Media/load_spec.lua` | The AddOn loads after VCL, adds its catalog and pack with name, version and contract, and adds nothing else |
| M9 | `tests/VaultUI/fonts_spec.lua`, `style_spec.lua`, `pages/fonts_spec.lua` | The page lists every group by family; a Switch disables and shows the reload line; hiding another AddOn's font removes it from the choosers; each chooser lists only its groups unless "Show all"; choosing a family sets both weights; ~~import validation for each bad name, each result text, a taken name, "Not found" and Remove;~~ a saved `mymedia:` key falls back (ADR-0052); the Korean and Chinese line |
| M10 | `pages/motion_spec.lua` | The Bars and Glows stages build every effect at once; Level drives `SetValue` and `SetLevel`; the bar texture strips show LSM names; unavailable effects show their reason; `hide` detaches and stops everything |
| M11 | `pages/textures_spec.lua` | Pack textures listed under the pack name, with LSM names |
| M13 | `pages/testing_spec.lua` | The Probes section lists each automatic probe and prints pass, fail or "not run" without errors when the APIs are stubbed |

New stub needs: `CreateAnimation("TextureCoordTranslation")` with `SetOffset`; `UnitHealthPercent`, `UnitPowerPercent`, `UnitHealth`, `UnitHealthMax`; `RegisterUnitEvent`; `C_CurveUtil.CreateCurve` with `AddPoint` and `Evaluate`; `SetAlphaFromBoolean`; `HasSecretAspect` and `Enum.SecretAspect`; `SetClipsChildren`; `C_UIFileAsset.IsKnownFile`; `C_Timer.NewTimer` with `Cancel`; `GetLocale`. M2 owns the stub file for this round and adds all of them.

## 11. Probes

The **Testing page gains a Probes section** (unit M13) that runs every probe a script can answer and prints the result, so the owner only does the visual and combat ones by hand. "Auto" probes run from a button; "Hand" probes are checklist steps (section 12).

| Id | Question | How | Decides |
| --- | --- | --- | --- |
| F1 | After a failed `FontString:SetFont`, which font is kept? | Auto | `ApplyText`'s fallback |
| F2 | Is a newly copied `.ttf` known after `/reload`, or only after a full restart? | Hand (needs a file copy) | ~~The import text~~ Whether a font file added while the game runs needs a restart (ADR-0052) |
| ~~F3~~ | ~~Are files in an `AddOns` folder with no `.toc` known?~~ | ~~Auto (checks a documented test path)~~ | Dropped by ADR-0052: it only placed the import folder |
| F4 | When does the engine read `STANDARD_TEXT_FONT` and `UNIT_NAME_FONT`? | Hand | The game-wide font ADR |
| F5 | Does `SetFont` on Blizzard font objects in combat or before login taint anything? | Hand | Same |
| F6 | Font families: member chosen per locale or per glyph? | Hand | `CreateFontFamily` tokens |
| F7 | Memory of a registered but unused font | Auto (`GetAddOnMemoryUsage` before and after) | Whether to register lazily |
| F8 | Did VCL register its fonts at file load (`LoadSavedVariablesFirst` honoured for a library) and before the media AddOn's file ran? | Auto (VCL records which path ran; the media AddOn records whether VCL's fonts were registered when its file loaded) | Whether the `ADDON_LOADED` fallback can be removed |
| ~~F9~~ | ~~Are files in an import folder whose `.toc` is out of date still known?~~ | ~~Hand (after a patch)~~ | Dropped by ADR-0052: it only fed the import text |
| T1 | Our RGBA PNG as StatusBar texture, mask, tiled, through LSM | Auto for load and `IsKnownFile`; Hand for the look | Moving the media AddOn to PNG |
| A1 | `CreateAnimation("TextureCoordTranslation")` from Lua; seamless with `REPEAT` | Auto for creation; Hand for the seam | `current`, `undertow`, `wavefront`, `barber`, `marching-ants`, `light-pillar` |
| A2 | Our frame anchored to the fill texture of a StatusBar fed a secret value | Hand | The front-anchored overlay |
| A3 | Clip frames whose edges anchor to secret-sized regions, also crossed. A clip frame draws outside the bar's own layers, so its children cannot sort among the bar's textures (Smooth Animated Bars' comments; it uses masks instead) | Hand | `wake`'s clip, `current` and `barber` fill clipping, or masks instead; later loss sparks |
| A4 | Does `UnitHealthPercent` accept a color curve, and can its result go to `SetVertexColor`? (`LuaColorCurveObject:Evaluate` takes secrets only from untainted code, and the docs type the curve argument as `LuaCurveObjectBase`) | Auto | A one-layer `spectrum` |
| A5 | The heal-prediction calculator from our code | Hand | Later absorb and heal effects |
| A6 | Cost of 40 bars with 3 looping groups each | Hand | The caps |
| A7 | Do `UNIT_HEALTH` and `UNIT_POWER_UPDATE` fire often enough in combat? | Hand | Whether to use `UNIT_POWER_FREQUENT` |
| A8 | `UnitHealthPercent` on arena and battleground enemy units | Hand | The PvP fallback |
| A9 | Does a playing Alpha animation replace a region's alpha or multiply with it? | Auto | Only the wording of section 1.3; the rule in section 2 stays |
| G1 | Can our frame anchor to a soft-interact game object's nameplate, and in instances? | Hand | The Lueur-like module |
| G2 | Must CVars change, and which of the nine Lueur sets are needed? (`SoftTargetInteract = 3` is `Enum.SoftTargetEnableFlags.Any`: None 0, Gamepad 1, Kbm 2, Any 3; verified (Blizzard source), research 21) | Hand | Its CVar ADR |
| G3 | `RadialProgress` animation on our texture | Auto | `charge-ring` |
| G4 | `CreateAnimation("VertexColor")` from Lua | Auto | Color pulses |
| G5 | `SetAlphaFromBoolean`: 0..1 or 0..255? (typed `SingleColorValue`, which points to 0..1) | Auto | `GateAlpha` |
| G6 | How many gated glows before frame time suffers? | Hand | The glow caps |
| G7 | Parenting and anchoring our frame to an action button in combat: blocked or not? | Hand | Glow parenting |

## 12. In-game checklist (draft for `docs/agents/in-game-smoke.md`)

Setup: fully quit and restart the client (new font and texture files). Enable VaultComponentsLib, VaultUI, Lightning Bug and the media AddOn. ~~For the import steps, create `Interface\AddOns\VaultUI_MyMedia\Fonts\`, its `.toc`, and copy one font you own into it before starting the game.~~ (Removed by ADR-0052; the live checklist in in-game-smoke.md has no import steps.)

| # | Do | Pass when | Result |
| --- | --- | --- | --- |
| 1 | `/vui`, open Fonts | Groups Clean to Fantasy; every sample drawn in its own font; no "Could not load"; Cinzel tagged "Headings only" | |
| 2 | Type in the preview box; move Size; pick Outline | Every sample and numbers line follows within the same frame | |
| 3 | Body → Source Sans 3 | The window's body text and its bold text both change at once | |
| 4 | Body → Game default | Friz Quadrata again | |
| 5 | Monospace chooser | Lists only mono families until "Show all" is on | |
| 6 | Turn Exo 2 off | The reload line and a Reload button | |
| 7 | Reload; open the Media page | Vault Exo 2 is gone from the font list | |
| 8 | Turn it back on | Listed again on the Fonts page without a reload | |
| ~~9~~ | ~~Import your file with its exact name~~ | Removed by ADR-0052 | |
| ~~10~~ | ~~Import `nothere.ttf`; import again with a name already used~~ | Removed by ADR-0052 | |
| 11 | Disable the media AddOn, restart | Fonts shows the three core families (Atkinson Next, Atkinson Mono, IBM Plex Sans Condensed Bold only); media-only effects say "Needs the media AddOn" | |
| 12 | Motion → Bars, Level at 100, 50, 30 and 10 | `redline` invisible at 50 and visible at 30 and 10; `brim` visible only at 100; `spectrum` changes color between 50 and 10; every looping effect visibly moves and none loops faster than once a second | |
| 13 | Bars: bar textures at 1x and with the UI scale at its largest | No visible seam in any strip; each shows its LSM name | |
| 14 | Bars: "Use my health", fight a dummy | `wake` shows a draining loss chunk after each hit; no Lightning Bug errors | |
| 15 | Motion → Glows | Every glow plays; world effects sit on the ground scene; Gate off hides all, on shows all | |
| 16 | Turn Reduced motion on | Loops stop and stay still; glows become a still border glow | |
| 17 | Textures page | Pack textures under the pack name, with LSM names | |
| 18 | Testing → Probes → Run | Every Auto probe prints pass or fail; copy the list into the work log | |
| 19 | The Hand probes (F2, F4 to F6, ~~F9,~~ A2, A3, A5 to A8, G1, G2, G6, G7) when their feature is next | Write each result in the work log | |

## 13. Build units

### 13.1 Units and order

Each unit owns only the files listed for it. A unit starts when the units it depends on are done.

| Unit | Depends on | What |
| --- | --- | --- |
| M0 Media AddOn wiring | none (named VaultUI Media, `VaultUI_Media`) | Section 3 |
| M1 Font tooling and provenance check | none | Sections 4.1 to 4.3; ADR-0051's check |
| M2 Contract 0.8, load order and stubs | none | Section 9 and section 10.2's stubs |
| M3 VCL fonts and the ⌘ icon | M1, M2 | Sections 4.4 to 4.7 |
| M4 Animate additions | M2 | Section 6.1 |
| M5 Textures | M0, M2 | Section 7 |
| M6 BarEffects, GateAlpha, HasSecretAlpha | M4, M5 | Sections 6.2, 6.3 and section 8's Secrets helpers |
| M7 Glow | M6 | Section 8 |
| M8 Media AddOn Lua | M0, M1, M3, M5 | Section 3.1's `Media.lua` |
| M9 Fonts module, Style and Fonts page | M3 | Section 5 |
| M10 Motion page stages | M6, M7 | Sections 6.4 and 8's stage |
| M11 Textures page | M5 | Section 7.3's page change |
| M13 Probes on the Testing page | M3, M4, M5 | Section 11 |
| M12 Docs | all | Section 13.3 |

M1, M2 and M4 can run in parallel. The owner can stop after M3 and M9 for fonts alone.

### 13.2 Briefs

- **M0, Media AddOn wiring.** Owns `addons/VaultUI_Media/` (`.toc`, `Core/Version.lua`, `README.md`, `CLAUDE.md`; not `Media.lua`, `Fonts/`, `Textures/`), `scripts/addons.ts`, `.github/workflows/vault-media.yml`, `release-please-config.json`, `.release-please-manifest.json`, `.rumdl.toml`, `tests/VaultUI_Media/` (a placeholder spec that loads the AddOn). Use `VaultUI_Media` as the folder and `.toc` name and "VaultUI Media" as its `## Title`. Done when `bun run check:repo` passes; `check:addons` fails only on files later units create.
- **M1, Font tooling and provenance.** Owns `tools/fonts/` (`fonts.json`, README), `scripts/fonts.ts`, `scripts/fonts.test.ts`, `scripts/check-provenance.ts`, `scripts/check-provenance.test.ts`, `package.json` (`fonts:fetch`, `fonts:build`, `check:fonts`, `check:provenance`, both checks in `check`), and the fetched files under `addons/VaultComponentsLib/Media/Fonts/` and `addons/VaultUI_Media/Fonts/`. Find each upstream static TTF, hash and licence yourself from the designer's or foundry's own release or repository, never `google/fonts`; record version and date. Never instance a variable font; if a family has no static release, drop it from `fonts.json` and report. Pin Atkinson Hyperlegible **Next**. Read each file's licence from its name table. If the sandbox blocks the hosts, finish everything else, leave `sha256` empty, and report the exact `bun run fonts:fetch` command for the owner. Never take a file from `~/Downloads`.
- **M2, Contract 0.8.** Owns `addons/VaultComponentsLib/contracts/VaultComponentsLib.lua`, new `contracts/Fonts.lua`, `contracts/BarEffects.lua`, `contracts/Glow.lua`, `VaultComponentsLib.toc`, and `tests/stubs/wow.lua` (section 10.2's stubs, which change no old result). Write exactly section 9, each addition marked "since contract 0.8".
- **M3, VCL fonts.** Owns `Core/Fonts.lua`, `Core/Media.lua`, `Core/Tokens.lua`, `Core/Paint.lua`, `Core/Icons.lua` and their specs (section 10.2). Sections 4.4 to 4.7. Do not edit the contract; report any mismatch.
- **M4, Animate additions.** Owns `Core/Animate.lua` and `tests/VaultComponentsLib/animate_spec.lua`. Section 6.1.
- **M5, Textures.** Owns `scripts/textures.ts`, `scripts/textures.test.ts`, `addons/VaultComponentsLib/Media/Textures/`, `addons/VaultUI_Media/Textures/`, `Core/Textures.lua`, `tests/VaultComponentsLib/textures_spec.lua`. Section 7. Draw every texture from our own generators and the descriptions in research 20 and section 7.2; never sample, trace or look at renders of TrueTextures or any other art. Keep both budgets; the planning check runs first.
- **M6, BarEffects.** Owns `Core/BarEffects.lua`, `Core/Secrets.lua`, `bareffects_spec.lua`, `secrets_spec.lua`. Sections 6.2 and 6.3, `GateAlpha` and `HasSecretAlpha`. Secrets only through `ns.Secrets`; never compare a value; curve alpha only on containers.
- **M7, Glow.** Owns `Core/Glow.lua`, `glow_spec.lua`. Section 8.
- **M8, Media AddOn Lua.** Owns `addons/VaultUI_Media/Media.lua` and `tests/VaultUI_Media/load_spec.lua` (replaces M0's placeholder). It also records, for probe F8, whether VCL's core fonts were already registered when its file loaded.
- **M9, Fonts page.** Owns `addons/VaultUI/Modules/Fonts.lua`, `Modules/Style.lua`, `Pages/Fonts.lua`, `VaultUI.toc` (adds `Modules\Fonts.lua` and `Pages\Fonts.lua`), and the specs in section 10.2. Section 5. Strings exactly as written.
- **M10, Motion stages.** Owns `Pages/Motion.lua`, `tests/VaultUI/pages/motion_spec.lua`. Sections 6.4 and 8's stage.
- **M11, Textures page.** Owns `Pages/Textures.lua`, `tests/VaultUI/pages/textures_spec.lua`.
- **M13, Probes.** Owns `Pages/Testing.lua` and `tests/VaultUI/pages/testing_spec.lua`. Adds a Probes section running the Auto probes in section 11 under `pcall`, each printing pass, fail or "not run" with one line of detail. No probe changes a setting or a CVar.
- **M12, Docs.** See below.

### 13.3 The docs unit (M12)

- `docs/THIRD-PARTY.md`: a "Fonts" table, one row per family, for both VCL's core fonts and the media AddOn's (where, licence as read from the file, ADR-0045, upstream URL).
- `addons/VaultComponentsLib/CLAUDE.md` and `README.md`: fonts, tokens and `VaultComponentsLibDB`, `VCL.Fonts`, `VCL.BarEffects`, `VCL.Glow`, the media AddOn, contract 0.8 and its two new surfaces, the budgets.
- `addons/VaultUI/CLAUDE.md` and `README.md`: the Fonts page; the Bars and Glows stages; ~~the import folder;~~ the Probes section.
- The VCL changelog: the `Media.Register` fix and the new tokens.
- `docs/agents/in-game-smoke.md`: section 12.
- `docs/plan/PLAN.md`: under Phase 2, "Fonts (and their licenses)" points here; nothing ticked before the checklist passes.
- `docs/glossary.md`: "web font / @font-face" (a font file the AddOn ships~~ or the player imports~~; no download at run time), "CSS animation / keyframes" (AnimationGroup and its animations), "requestAnimationFrame" (`OnUpdate`, which we avoid).
- [research 16](../research/16-textures-gradients-animation.md): note the PNG correction from research 20 when note 16 is fact-checked.
- `docs/WORKLOG.md`: the session and a `- Next:` line pointing at section 12.

### 13.4 For the owner

Notes 17 to 21 were fact-checked on 2026-12-18; section 14.3 lists what changed here.

**Answered by the owner on 2026-12-18** (recorded in ADR-0045 to ADR-0051, which the owner accepted the same day):

1. **Name of the optional media AddOn:** "VaultUI Media" in the AddOn list, folder `VaultUI_Media` (sections 1.1, 3, 13.2).
2. **Default text font:** Atkinson Hyperlegible Next for VaultUI only; VCL's library default stays the game font (sections 4.5, 5.1).
3. **Roboto:** dropped entirely. No Roboto family ships, neither Roboto nor Roboto Condensed. IBM Plex Sans Condensed becomes the core `condensed` font: Bold in VCL, Regular in the media AddOn. It has no Cyrillic, so ruRU clients fall back to the game font for `condensed` (sections 4.1, 4.7). *Corrected after the build: the fetched files do have Cyrillic, so ruRU keeps it (section 14.5).*
4. **Where a font may come from:** only the designer's or foundry's own repository or release. Google Fonts' repository, `google/fonts`, is not an allowed source (ADR-0045). Marcellus, whose static file is only there, is dropped.
5. **Alegreya:** dropped, because no static file was found upstream. The fantasy group keeps only Cinzel Bold (headings); Source Sans 3, JetBrains Mono and Exo 2 are the Cyrillic body choices, and no fantasy face has Cyrillic.
6. **The media font budget:** settled by answers 4 and 5. The media set is now 10 files, 1,937,988 bytes, under the 2 MiB budget (2,097,152 bytes) by 159,164 bytes, so the budget stays 2 MiB as proposed. The VCL core set, 391,944 of 409,600 bytes, leaves 17,656 bytes: any further core font needs a new budget decision.
7. **ADR-0045 to ADR-0051:** accepted, on an agent's proposal.
8. **Download:** approved for the 14 font files in section 4.1.1 (4 core, 10 media) and their 11 licence texts.

Nothing is left open for the owner in this spec.

Also for the owner, not decisions: run `bun run fonts:fetch` if unit M1 reports a blocked sandbox, and run section 12 after a full client restart.

## 14. Review: what changed and what was not taken

Two reviews (licensing and platform; design and usability) were checked against the files, the font name tables and `bun run api`. This section records the outcome.

### 14.1 Accepted (now in the spec, the ADRs and the notes)

- Licence taken from each file's name table; Apache `NOTICE` files carried; `check:fonts` fails on a mismatch (ADR-0045, section 4.2). The review's example, Roboto Condensed v3.008 naming Apache, no longer applies: Roboto was dropped (section 14.4), so no Apache file is in the set, but the rule stays for any later one.
- Static files from the foundry only; no instancing of variable fonts; Atkinson Hyperlegible Next, not the 2020 family (ADR-0045, M1).
- Small glow sprites moved into VCL; the rest of the glows that need media say so (sections 7.2, 8).
- Media texture budget fixed: 2.5 MB against a planned 2,277,522 bytes, flipbooks with 32 px cells, a planning check before drawing (ADR-0048, section 7).
- Glows anchor at once in combat and are parented to the host (ADR-0050, section 8, probe G7); research 21's contradiction fixed.
- Curve and gate alpha on containers, animations on children; `HasSecretAlpha` (sections 2, 6.2, 8).
- `BarEffects.SetValue` and self-feeding unit sources; Glide became the `smooth` option (ADR-0049, section 6.2).
- Fonts register in VCL, earlier than VaultUI could; since the fact-check, at VCL's file load through `LoadSavedVariablesFirst` (ADR-0047, section 4.4, probe F8).
- `pcall` around `SetFont`; `IsKnownFile` before every LSM registration (section 2).
- Cancellable timers, one dirty set, `RegisterUnitEvent` (sections 2, 6.2).
- Caps: 3 effects per bar, 200 groups; glows 40 per owner, 120 in all; ambient groups stop on hide (sections 6.2, 8).
- Renamed effects and textures that repeated the references' names; deleted the scratch renders of TrueTextures' art; a provenance check; rows for the references (ADR-0051).
- Research 19's wording on ADR-0019 versus ADR-0021 corrected.
- VCL's `.toc` licence line and THIRD-PARTY rows for the core fonts (ADR-0045, section 4.5, M12).
- File counts corrected (3 families, 4 files in VCL; the media count is now 10 files, section 14.4).
- ~~Import folder: out-of-date `.toc` explained on the page; imports re-checked and shown as "Not found" (section 5.2, probe F9).~~ Removed by ADR-0052 (section 14.6).
- Research 18's argument around ADR-0016 rule 2 replaced: the future ADR must amend rule 2.
- PvP restriction on `UnitHealthPercent` handled with `pcall` and a still look (section 6.2, probe A8).
- A `display` token and Headings chooser; choosers filtered by group with "Show all" (ADR-0046, section 5.2).
- Choosing by family, so bold follows (sections 4.3, 5.1).
- IBM Plex Sans Condensed, JetBrains Mono and Lexend added to the media set (ADR-0046).
- Per-family `scale` from x-height (sections 4.3, 4.5).
- A `command` icon for ⌘ (section 4.6).
- The library default stays the game font; put to the owner (ADR-0046, section 13.4).
- ~~Import takes a full path in VCL; the folder name is VaultUI's (section 5.1).~~ Removed by ADR-0052 (section 14.6). `Configure` removed.
- ~~Taken display names refused; "Has Russian letters?" wording;~~ (removed with import, ADR-0052) the enable text; the Korean and Chinese line; the numbers sample (section 5.2).
- Speed options and slow default periods; presets; kebab-case ids with labels; `VCL.BarEffects` as the name; only built effects listed (ADR-0049, section 6).
- 18 `bar` strips with the missing themes, and a player-visible bar gallery on the Motion page (ADR-0048, sections 6.4, 7.2).
- VCL's nearly full budget stated (ADR-0048).
- A ground scene for world effects; a swirl effect (`whirl`) (section 8).
- All effects shown at once; concrete pass criteria (sections 6.4, 8, 12).
- Two new surfaces, "Media" and "Effects"; LSM names are public and shorter; packs carry name, version and contract (ADR-0046, section 9).
- Changelog notes; fact-check before acceptance; four owner questions; automatic probes on the Testing page (sections 9, 11, 13.4).

### 14.2 Not taken, or taken differently

| Point | What we did instead | Why |
| --- | --- | --- |
| Register fonts inside a `Configure` call from VaultUI's `ADDON_LOADED` | VCL keeps the font lists in its own SavedVariables and registers at its own file load (`LoadSavedVariablesFirst`) | AddOns that load between VCL and VaultUI would still miss our fonts, and without VaultUI a disable could never apply. The library that registers should own the list |
| A hash check of reference files in `check:repo` | A local `check:provenance` that skips missing folders | `~/Downloads` does not exist in CI; committing hashes of third-party files adds little |
| Run probe T1 before building the textures unit | 32 px flipbooks and a TGA budget now; T1 automated and first in line | Blocking all texture work on an in-game run delays the owner's main request; the budget already fits |
| Hook the host's `OnShow`/`OnHide` and match its scale | Parent the glow frame to the host | Parenting gives visibility, scale and alpha for free, with no hook on Blizzard frames; probe G7 covers the combat case |
| Extend ADR-0016 rule 8's setter list with `SetAlpha` and `SetMinMaxValues` | Left as is; this spec and section 2 list the setters | Rule 8's list is examples, and ADR-0016 is accepted; `bun run api` is the authority on which setters take secrets |
| Rename the themed textures away from fire, frost, arcane and steel | Kept the themes, renamed the textures and changed the process | Spell schools are the game's own concepts, not TrueTextures'; the names and the way we draw are what must be ours |
| Ship a one-time `VaultUI_MyMedia` template zip | Deferred to the player docs site (ADR-0036) | Our release tooling updates every AddOn it ships; a folder that must never update does not fit it, and the site does not exist yet. Moot since ADR-0052 removed import |
| A separate player page for textures | The bar texture gallery lives on the Motion page's Bars stage | Motion is already a player page and is where bars are previewed; one more page adds little |
| `ring-soft` at 64 × 64 in VCL | 32 × 32 | 64 × 64 does not fit VCL's remaining budget beside the other sprites; a soft ring scales up cleanly |

### 14.3 After the fact-check of research 17 to 21 (2026-12-18)

- **Font sizes.** The pack's Atkinson files are cut-down builds. Upstream sizes, listed in section 4.1.1, put VCL at about 297 KB (budget 400 KB, fine) and the media set at about 2.55 MB (budget 2 MB, over). Superseded by section 14.4: the final set fits 2 MiB.
- **Static sources.** Atkinson Next and Mono, Source Sans 3, Lexend, IBM Plex Sans Condensed, JetBrains Mono, Exo 2, Oxanium and Cinzel publish static TTFs upstream. Roboto v3 only in a release zip; Marcellus only in Google Fonts' repository; Roboto Condensed and Alegreya not found. Roboto, Marcellus and Alegreya were then dropped (section 14.4).
- **Atkinson coverage.** "No Cyrillic" holds for the Google Fonts build (subsets latin, latin-ext, menu); the foundry file is measured when fetched, as section 4.1 already requires.
- **Registration timing.** VCL uses `## LoadSavedVariablesFirst: 1` and registers fonts at file load, with an `ADDON_LOADED` fallback; probe F8 now checks which path ran (section 4.4).
- **Import text.** The restart stays as advice, but the claim "/reload is not enough" is removed: the wiki says `/reload` is enough for new files since 9.0.1, and probe F2 decides (section 5.2, ADR-0047). The import text itself was removed by ADR-0052 (section 14.6).
- **Alpha animations.** That an Alpha animation overrides a region's alpha is unverified (new probe A9). The rule of separate regions stays, because a secret alpha still makes the region's alpha reads secret (sections 1.3, 2).
- **Color curves and clip frames.** Probe A4 now asks whether `UnitHealthPercent` takes a color curve; probe A3 notes that clip frames draw outside the bar's layers.
- **Soft interact.** Lueur sets nine CVars, not three (ADR-0050); `SoftTargetInteract = 3` means `Any` (probe G2's first half answered); `SetAlphaFromBoolean` likely takes 0..1 (probe G5).
- **Licence audit.** 23 personal-use-only and 104 unclear files, not 25 and 102 (ADR-0045).
- **PNG.** Blizzard's four PNG talent masks ship in the pinned tree, but no code there loads them by path, so they do not show that an AddOn's PNG draws; the PNG size estimates come from prototypes that were not kept. Probe T1 stays the gate (ADR-0048).
- Unchanged by the fact-check: the texture table in section 7.2 (recomputed: 65 textures, 2,277,522 bytes; VCL sprites 28,952 bytes), the flipbook figures, the bar effects and presets, and the glow list.

### 14.4 After the owner's answers (2026-12-18)

- **Name.** The media AddOn is "VaultUI Media", folder `VaultUI_Media`, replacing the working name `VaultComponentsLib_Media` throughout (sections 1.1, 3, 10.2, 13.2).
- **Default font.** Atkinson Hyperlegible Next for VaultUI; the library default stays `"game"` (sections 4.5, 5.1).
- **Roboto dropped.** Roboto (Regular, Bold) and Roboto Condensed (core Bold, media Regular) are gone. IBM Plex Sans Condensed Bold (208,064 bytes) is the new core `condensed` font and its Regular (207,792 bytes) stays in the media AddOn. No Apache-licensed file is left, so no `NOTICE` file is fetched (section 4.1.1).
- **Foundry only.** Fonts come only from the designer's or foundry's own repository; `google/fonts` is not a source (ADR-0045, section 4.1). Marcellus (static only in `google/fonts`) is dropped with its licence file.
- **Alegreya dropped:** no static file upstream (section 4.1.1).
- **Recomputed sizes** (section 4.1.1): VCL 391,944 bytes in 4 font files (budget 409,600, 17,656 spare); media 1,937,988 bytes in 10 font files (budget 2,097,152, 159,164 spare); 14 font files and 11 licence files, 2,378,721 bytes in all. Checklist step 3 now uses Source Sans 3.
- **Accepted.** The owner accepted ADR-0045 to ADR-0051 and approved the download in section 4.1.1 (section 13.4).
- **Language masks.** All three core families are Latin-only; on ruRU, `condensed` now falls back to the game font as `sans` and `mono` already did (section 4.7). Corrected after the build: IBM Plex Sans Condensed has Cyrillic (section 14.5).

### 14.5 After the build (2026-12-18)

Units M0 to M13 were built and reviewed on 2026-12-18; the work log's session 14 has the details. Measurements made while building corrected two facts here:

- **IBM Plex Sans Condensed has Cyrillic.** The fetched files (version 3.001, `complete`) cover all 64 letters U+0410 to U+044F; fontconfig and our own reader agree (unit M1's review, confirmed by M3's). The catalogs say `cyrillic = true`, so it registers with mask 130 and the core `condensed` token keeps it on ruRU. Sections 4.1 and 4.7 now say so; the owner's answer 3 in section 13.4 is kept as given, with a note. [ADR-0046](../decisions/ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md) still says "no Cyrillic"; as an accepted ADR it is not rewritten here (the owner decides whether a short superseding note is wanted).
- **The scale reference.** Atkinson Hyperlegible Next's `sxHeight` is 0.496 em, not 0.743 em (0.743 is the x-height over the cap height). The catalog's `scale` values use the measured 0.496; section 4.3 now says so.

Other changes the build made to what this spec says are recorded in the contract files (contract 0.8) and the work log, not here: ~~`Fonts.Import`'s extra reasons (`"name-empty"`, `"unusable"`) and its re-import rule~~ (removed with import, section 14.6), `speed` also dividing `delay` and `startDelay`, the default thresholds (`low` 0.35, `high` 0.95), and the media AddOn's icon.

### 14.6 After the build: font import removed (2026-12-19)

The owner asked whether VaultUI could scan `VaultUI_MyMedia` and add new fonts by itself. AddOn Lua cannot list a folder (research 18), so it cannot. The owner then chose to remove import completely: [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md). Contract 0.8 was never released, so it is amended in place, not bumped. The text above is struck through where import was, not deleted.

What was removed:

- From VCL: `VCL.Fonts.Import`, `VCL.Fonts.RemoveImport` and the file name check; the `import` group and source; the `VCL.FontImport` contract class; the `missing` field, which only imports used; the session list of removed imports.
- From `VaultComponentsLibDB.fonts`: the `imports` list. On load, a saved `imports` field is set to nil, so the table holds only `disabled`.
- From VaultUI: the import path, folder and key prefix in `Modules/Fonts.lua`; the `mymedia:` key handling in `Modules/Style.lua` (a saved `mymedia:` key now falls back like any unknown key); the Import section, the "Imported" filter, the Remove buttons and their strings on `Pages/Fonts.lua`.
- Probe F3 and its `VaultUI_ProbeF3` setup from the Testing page. It only decided where the import folder went.
- Probe F9 from the Hand list. It only fed the import text.
- Checklist steps 9 and 10 in section 12, and the import setup. The live checklist in [in-game-smoke.md](../agents/in-game-smoke.md) is renumbered.

What stays:

- Enable and disable for each of our fonts, the "From other AddOns" list read from LSM, and hiding those fonts from our choosers.
- The core fonts in VCL and the curated fonts in VaultUI Media.
- Probe F2, now worded about any font file added while the game runs, such as an AddOn update.

A player who wants their own font installs any AddOn that registers it with LSM, such as a SharedMedia pack. It then shows under "From other AddOns".

### 14.7 Overpass, Public Sans, Fira Code and Fredoka (2026-12-19)

The owner asked for Overpass, for Fira Code in place of JetBrains Mono, and for the fonts of vanishs-vault, with Fredoka for headings: [ADR-0067](../decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md). Research [23](../research/23-overpass-public-sans-fira-code-and-fredoka.md) has the sources and measurements. Sections 4.1, 4.1.1, 4.6, 4.7 and 5.1 are updated in place; JetBrains Mono's rows are struck through, not deleted. Section 13.4 and the review notes above are kept as given.

- **Public Sans, not Open Sans.** vanishs-vault uses Public Sans. Research 17 had passed over Open Sans for its plain-bar I and l.
- **Core set:** Fredoka (Medium in the regular slot, SemiBold in the bold slot), `clean`, headings only. VCL: 6 files, 484,416 bytes; budget raised from 400 KiB to **496 KiB (507,904 bytes)**, 23,488 spare.
- **Media set:** Overpass and Public Sans (`clean`) and Fira Code (`mono`), each Regular and Bold; JetBrains Mono removed. Media: 15 files from 10 families, 2,872,248 bytes; font budget raised from 2 MiB to **3 MiB (3,145,728 bytes)**, 273,480 spare. This also changes the media font budget ADR-0048 referred to; its texture budgets are unchanged.
- **Release-zip pins.** Fira Code's TTFs come from its 6.2 release zip. `fonts.json` gains `zipSha256` and `zipMember`; `fonts:fetch` checks the zip's hash, extracts the member with our own reader and checks the member's hash (section 4.2 is otherwise unchanged). `licenceFile` may be `LICENSE`.
- **Masks (measured):** Fredoka 128, Public Sans 128, Overpass 130, Fira Code 130. ⌘ in Overpass and Fira Code; tabular digits in Fira Code only. Scales: Fredoka 0.992, Overpass 0.971, Public Sans 0.959, Fira Code 0.919.
- **VaultUI:** `fontDisplay` defaults to `fredoka`, drawn in SemiBold by path (scale 1, about 0.8 % larger than the catalog scale); a saved `jetbrains-mono` reads as `fira-code` (section 5.1).
- **Only the game can show:** the four families loading; Fredoka SemiBold in headings; ⌘ in Overpass and Fira Code; that Fira Code's ligatures do not render (expected, unverified).
