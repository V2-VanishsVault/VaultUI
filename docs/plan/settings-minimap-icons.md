# Settings pages, the minimap button and the window icon sets

Status: build spec, 2026-12-21. Branch `feat/settings-pages-minimap-icons`, stacked on `feat/frames-f0-f1` (contract 0.9, unreleased). Decisions: [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md), [ADR-0089](../decisions/ADR-0089-our-own-minimap-button.md), [ADR-0090](../decisions/ADR-0090-icon-sets-for-the-game-windows.md). Findings: [research 26](../research/26-minimap-game-windows-and-icon-sets.md).

The owner asked for six things on 2026-12-21:

1. A minimap button for VaultUI.
2. Two icon sets (for now) for the basic game windows: one pure white that can be colored, one full color with a modern 3D look.
3. Appearance and Motion combined into one page, without the Buttons, Sizes, Text and Surfaces examples.
4. Fonts renamed Font Manager.
5. The animation examples removed. Animation and Duration become choices later, as dropdowns where a setting needs them.
6. Settings pages hold settings only. Examples are for developers and live only on developer pages. A future unit-frame and window settings page shows a live example at its top.

## 1. Pages (ADR-0088)

### 1.1 Appearance (settings, id `appearance`, order 10)

- Title "Appearance". Sections, in order: `colors` ("Colors"), `motion` ("Motion").
- `colors`: a `Kit.Section` heading, then today's colors block unchanged (Accent, Secondary, Tertiary, Background, status line).
- `motion`: a `Kit.Section` heading, then one 32-unit body row: label "Reduce motion", the Switch (bound to Style `reducedMotion`), its caption, and the "Follow the game" button right of the caption. This is today's Motion controls row 1, moved into the body. `refresh` calls `Style.SyncGame(true)` as the Motion page did.
- Removed: the glow break (`colorsBreak`), the Buttons, Sizes, Text and Surfaces examples, and every helper only they used.
- Description: "Your colors, and whether VaultUI animates. Every change shows at once in every VaultUI window. The switch in the title bar sets light or dark mode."

### 1.2 Font Manager (settings, id `fonts`, order 15)

- Title "Font Manager". The id, order and sections (`use`, `fonts`) stay.
- The Preview band (sample text, size, outline) stays: it is how a player judges the fonts in the list before turning one off, so it is part of managing fonts, not a component example. ADR-0088 records this reading.

### 1.3 About (settings, id `about`, order 30)

- Unchanged apart from section 2's launcher rows and the developer caption, which now names the Animation and Icons pages.

### 1.4 Animation (developer, id `animation`, order 165)

- Everything the Motion page showed except Reduce motion: Duration, Smoothing and Loop (controls band, 2 rows, `controlsHeight` 74), the effect stage, Bars, Presets, Bar textures and Glows.
- Sections: `effects` ("Effects", new heading above the stage), `bars`, `presets`, `bar-textures`, `glows`.
- The reduced-motion line stays as read-only state, with "Reduce motion is set on the Appearance page."
- File `Pages/Animation.lua` replaces `Pages/Motion.lua`.

### 1.5 Components (developer)

Gets what only Appearance showed, so nothing is lost:

- A Button row with `forceStates = { focused = true }` at md, labelled "Focused".
- In the Text section, each size as "%s: %d units. The quick brown fox jumps over the lazy dog." with the resolved size, and the 420-wide line-spacing paragraph.

### 1.6 Icons (developer, id `icons`, order 168)

See section 3.5.

### 1.7 Old ids keep working (plugin API 0.3)

VaultUI is unreleased, so the plugin API stays 0.3 (the contract's precedent). Old ids resolve through one alias table in `Core/Window.lua`, used by `Open`, `ShowPage`, `ShowSection`, `Toggle`, the `openWindow` command and the saved page:

| Old | Now |
| --- | --- |
| `motion` | `appearance#motion` |
| `motion#bars`, `motion#presets`, `motion#bar-textures`, `motion#glows` | `animation#<same>` |
| `appearance#buttons`, `#sizes`, `#text`, `#surfaces` | Removed, no alias: the contract already says an unknown section opens the page alone |

`AddPage` refuses an id that is an alias key. A new ledger, `addons/VaultUI/contracts/Deprecations.lua`, in the shape of VaultComponentsLib's, lists the aliases and removed sections with `since = "0.3"`, `removableAfter = "2027-06-30"`, `removableFromMinor = "0.5"`. `contracts/VaultUI.lua` lists the new page and section ids.

## 2. Minimap button (ADR-0089)

- Our own code, no LibDBIcon. File `Core/MinimapButton.lua`, after `Core/Launcher.lua` in the `.toc`.
- An unnamed Button parented to `Minimap`, strata MEDIUM, fixed level 8, 31 by 31 at 1 UI scale. Art: a round dark disc, a ring and VaultUI's `.toc` icon (exposed as `Launcher.Icon()`), drawn with our own textures from VaultComponentsLib (no Blizzard border art). Hover brightens it.
- Clicks call `Launcher.Open` (left opens or closes the window, right lists modules and plugins). The tooltip is `Launcher.FillTooltip` plus "Drag: move around the minimap" when unlocked.
- Position: an angle in degrees around `Minimap`'s centre, at radius `Minimap:GetWidth() / 2 + 10` (read each time, never a constant). Default 150 degrees (top left), away from the group finder eye (225), the zoom buttons (about 315) and the day and night frame (about 57).
- Shape: read the community `GetMinimapShape` global only if it is a function, in `pcall`; a non-string, secret or unknown result means "ROUND". Square, corner, side and tricorner shapes clamp the button to the square's edge in the right quadrants. We define no global.
- Drag: `RegisterForDrag("LeftButton")`. An `OnUpdate` is set on drag start and cleared on drag stop, the only time it runs (ADR-0089 notes the exception to "no OnUpdate per widget"). Each step reads `GetCursorPosition`, the minimap's centre and effective scale; if any value is secret or nil the step is skipped.
- Saved account-wide in `VaultUIDB.global.minimap = { hide, angle, lock }`, each key absent while it has its default (shown, 150, unlocked). No schema change.
- Settings: About's Launchers section gets the row "Minimap button: shown at 150 degrees" (or hidden, or locked) and two Switches, "Show minimap button" and "Lock its position".
- Commands: `/vui minimap` (state and usage), `/vui minimap show`, `hide`, `lock`, `unlock`, `reset` (back to 150 degrees). Help text updated.
- Created at `PLAYER_LOGIN`, after any `GetMinimapShape` definer loads. Show, Hide and SetPoint on our own unprotected button are allowed in combat; nothing protected is anchored to it.
- The AddOn compartment and the LibDataBroker launcher stay.

## 3. Icon sets (ADR-0090)

### 3.1 The icons

Twenty game windows that exist on Forever (research 26), each our own glyph drawn with signed distance functions in a 64-unit square, at least 4 units per stroke, a 2.5-unit margin:

| Key | Window | Glyph |
| --- | --- | --- |
| `character` | Character | Head and shoulders |
| `bags` | Bags | Drawstring pouch |
| `spellbook` | Spellbook | Open book with a small four-point spark |
| `talents` | Talents | Three nodes joined as a small tree |
| `professions` | Professions | Hammer on a diagonal |
| `legacy` | Legacy (challenges, track) | Two laurel branches with a star |
| `quest-log` | Quest log | Scroll with three lines and a check |
| `world-map` | World map | Folded three-panel map |
| `guild` | Guild and communities | Swallowtail banner on a pole |
| `friends` | Social | Two busts |
| `group-finder` | Group finder | Magnifying glass with a bust |
| `collections` | Collections | 2 by 2 rounded squares, one filled |
| `reputation` | Reputation | Shield with an upward chevron |
| `currency` | Currency | Two stacked coins |
| `pvp` | PvP | Two crossed swords |
| `calendar` | Calendar | Page with two rings and a dot grid |
| `settings` | Options | Six-tooth gear |
| `game-menu` | Game menu | Three lines |
| `shop` | Shop | Price tag |
| `help` | Customer support | Question mark in a circle |

### 3.2 Two sets

- `vault-mono` (style `mono`): one white layer per icon, the glyph's coverage in alpha. Tinted at run time with any color.
- `vault-color` (style `color`): the mono base plus two white layers, `highlight` (a lit rim and top gloss, light from the top left) and `shade` (the rim lit from the bottom right). Each icon has a recipe of `VCL.Layer` entries: the base with a vertical gradient between two V2 palette colors, the highlight drawn ADD at a set alpha, the shade tinted black, and a soft drop shadow made from the base (no extra file). Colors are V2 references, so a recipe can follow the theme. Every texture stays white: no exception to ADR-0029.

### 3.3 Files and budget

- Both sets ship in VaultUI Media (optional), under `Icons/mono/` and `Icons/color/`, each with a generated `Manifest.lua`. The color set's base layer is the mono file.
- Sizes 32 and 64 pixels, uncompressed 32-bit TGA, one file per layer per size. Code picks 32 when the icon's physical size is 32 pixels or less, else 64.
- Mono: 20 icons by 2 sizes, 410,320 bytes. Color extra layers: 20 by 2 layers by 2 sizes, 820,640 bytes. VaultUI Media gets a separate icons budget of 1.25 MiB (1,310,720 bytes), apart from its texture and font budgets.
- Generator `scripts/icon-sets.ts` (`bun run iconsets:build`, `bun run check:iconsets`, in `bun run check`), deterministic, reusing `scripts/textures.ts`'s SDF helpers and TGA writer. Tests in `scripts/icon-sets.test.ts`.

### 3.4 Registry in VaultComponentsLib (contract 0.9, since 0.9, amended in place)

Code only, no files. `VCL.IconSets`:

- `Add(set)`: `id`, `name`, `style` (`"mono"` or `"color"`), `contract`, `folder`, `sizes`, `icons` (name to `{ layers = {...}, recipe = VCL.Layer[]? }`). Validates, refuses a newer contract, first id wins, reports problems once through the error handler. Every file passes `C_UIFileAsset.IsKnownFile`; an unknown file reuses the texture packs' restart note.
- `List()`, `Get(id)`, `Names(id)`, `Has(ref)`.
- `Layers(ref, physicalPixels)`: the `VCL.Layer` list to paint the icon (`"<set>:<name>"`), or nil.
- `Apply(texture or frame, ref, opts)`: a helper that draws an icon onto our own frame with its layers, `opts.size`, `opts.color` (mono tint, default `$foreground`), `opts.desaturate`.
- An icon reference is `"<set>:<name>"`. Fallback: a color icon missing a file falls back to the mono icon, then to nothing.

VaultUI Media's `Media.lua` calls `VCL.IconSets.Add` for both sets when it exists, with contract "0.9".

### 3.5 The Icons developer page

`Pages/Icons.lua` (developer, order 168): a set Select, a size Tabs (16, 24, 32, 48, 64) and a mono tint swatch; a grid of every icon in the chosen set with its key. With VaultUI Media off it says the sets come from VaultUI Media. No player setting yet: a setting arrives with the first window that draws these icons.

## 4. Docs and checks

- ADR-0088, ADR-0089 and ADR-0090; index rows; research 26 with its index row.
- `addons/VaultUI/CLAUDE.md`, `README.md`, `addons/VaultComponentsLib/CLAUDE.md`, `addons/VaultUI_Media/CLAUDE.md` and `README.md`, `docs/plan/vaultui-window.md` (page table), root `CLAUDE.md` (the new commands).
- A new in-game checklist in `docs/agents/in-game-smoke.md`, and old steps that name the Motion page or the Appearance examples pointed at their new pages.
- `docs/WORKLOG.md` session entry.
- `bun run check` passes. The resolver snapshot fixture is written again only for the window keys, with the reason.
