# ADR-0090: Icon sets for the game windows

- **Status:** Accepted
- **Date:** 2026-12-21
- **Decided by:** Owner (two sets: one pure white that can be colored, one full color with a modern 3D look), agent (the details: reversible, and open to the owner's veto)
- **Related:** [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [ADR-0029](ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md), [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0048](ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md) (amended), [ADR-0053](ADR-0053-addon-list-icons-at-32-pixels-with-a-margin-and-new-glyphs.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md), [ADR-0071](ADR-0071-one-part-model-key-grammar-and-contract-0-9-merges.md), [ADR-0088](ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md), [the build spec](../plan/settings-minimap-icons.md), [research 26](../research/26-minimap-game-windows-and-icon-sets.md)

## Context

On 2026-12-21 the owner asked for two icon sets, for now, for the basic game windows: one pure white that can be colored, and one full color with a modern 3D look.

Where things stood (research 26, sections 3 to 6):

- **Which windows.** Forever has its own micro menu: Character, Professions, Spellbook, Talents, Legacy, Quest log, Guild, Group finder, Collections, Help, Shop and the game menu, plus a hidden Housing and Encounter Journal that cannot load there. Bags, the world map, Social, Reputation, Currency, PvP rank, the calendar and Options open from bindings, tabs or the game menu. Achievements live inside the Legacy window on Forever.
- **The white rule.** ADR-0029: every texture is white, strength in alpha, colored at run time; a 3D look is highlight and shade layers over the fill. Baked color needs an exception ADR, as ADR-0048 did for `bar`.
- **Line icons.** VaultComponentsLib's `VCL.Icons` draws 11 line glyphs from line regions, with no files. They suit small controls, not a full-color window icon.
- **Budgets.** VaultComponentsLib has 6,770 bytes of texture budget spare, less than two 32-pixel files. VaultUI Media's texture budget (2.5 MB as TGA) has about 344 KB spare.
- **Format.** Every shipped texture is an uncompressed 32-bit TGA. AddOn PNGs through `SetTexture` wait on probe T1. Nothing in the API or Blizzard's source says the client builds mipmaps (smaller copies for small display sizes) for an AddOn TGA, so one file drawn far below its size aliases.
- **The layer model.** `VCL.Layer` already has a texture, a blend mode, a color, a two-color vertical gradient, alpha and a sub-level. A 3D icon is a list of layers.
- **Contract 0.9** (ADR-0071) is unreleased, so additions can be made to it in place.

## Decision

### 1. The icons

We will draw 20 icons, one per game window that exists on Forever. Each is our own glyph, drawn with signed distance functions (a shape described by its distance from each point) in a 64-unit square, with every stroke at least 4 units wide and a 2.5-unit clear margin.

| Key | Window |
| --- | --- |
| `character` | Character |
| `bags` | Bags |
| `spellbook` | Spellbook |
| `talents` | Talents |
| `professions` | Professions |
| `legacy` | Legacy (challenges, track) |
| `quest-log` | Quest log |
| `world-map` | World map |
| `guild` | Guild and communities |
| `friends` | Social |
| `group-finder` | Group finder |
| `collections` | Collections |
| `reputation` | Reputation |
| `currency` | Currency |
| `pvp` | PvP |
| `calendar` | Calendar |
| `settings` | Options |
| `game-menu` | Game menu |
| `shop` | Shop |
| `help` | Customer support |

The glyph for each is in the build spec, section 3.1. No icon is drawn for a window Forever does not have (Encounter Journal, Housing, achievements as their own window, the retail PvP and dungeon finder windows). No Blizzard atlas or emblem is copied.

### 2. Two sets, both white

- **`vault-mono`** (style `mono`): one white layer per icon, coverage in alpha. Tinted at run time with any color.
- **`vault-color`** (style `color`): the mono base plus two white layers, `highlight` (a lit rim and a top gloss, light from the top left) and `shade` (the rim lit from the bottom right). Each icon carries a recipe, a `VCL.Layer` list:
  - the base with a vertical gradient between two V2 palette colors;
  - the highlight drawn `ADD` at a set alpha;
  - the shade tinted black;
  - a soft drop shadow made from the base layer, so it costs no file.
- Recipe colors are V2 references, so a recipe can follow the theme.
- **Every file is white. There is no exception to ADR-0029.** The "full color" comes from tinting, as the Switch's thumb and the Button faces already do.

### 3. Files and the icons budget

- Both sets ship in VaultUI Media (optional), under `Icons/mono/` and `Icons/color/`, each with a generated `Manifest.lua`. The color set's base layer is the mono file, not a copy.
- Sizes 32 and 64 pixels, uncompressed 32-bit TGA, one file per layer per size, no atlas. Code picks 32 when the icon's physical size (units times effective scale) is 32 pixels or less, else 64.
- Mono: 20 icons by 2 sizes, 410,320 bytes. Color's extra layers: 20 icons by 2 layers by 2 sizes, 820,640 bytes. Together 1,230,960 bytes.
- **VaultUI Media gets a separate icons budget of 1.25 MiB (1,310,720 bytes)**, apart from its texture and font budgets, so the icons cannot squeeze the texture catalogue. **This amends ADR-0048**, which set VaultUI Media's budgets.
- The generator is `scripts/icon-sets.ts` (`bun run iconsets:build`, `bun run check:iconsets`, part of `bun run check`). It is deterministic, reuses `scripts/textures.ts`'s distance-function helpers and TGA writer, checks the budget before drawing, and is tested in `scripts/icon-sets.test.ts` (budget, white-only, margin, minimum stroke, same names in both sets, manifest matches files).

### 4. The registry: `VCL.IconSets` (contract 0.9, since 0.9)

The registry is code only, in VaultComponentsLib, on the Media surface beside `VCL.Textures.AddPack`. Any AddOn can register a set and any component can draw one. It is added to contract 0.9 in place, because 0.9 is unreleased.

- `Add(set)`: `id`, `name`, `style` (`"mono"` or `"color"`), `contract`, `folder`, `sizes`, `icons` (name to `{ layers = {...}, recipe = VCL.Layer[]? }`). It validates, refuses a newer contract, keeps the first set with a given id, and reports each problem once through the error handler. Every file must pass `C_UIFileAsset.IsKnownFile`; an unknown file reuses the texture packs' "restart the game" note.
- `List()`, `Get(id)`, `Names(id)`, `Has(ref)`.
- `Layers(ref, physicalPixels)`: the `VCL.Layer` list that paints the icon, or nil.
- `Apply(texture or frame, ref, opts)`: draws an icon on our own frame, with `opts.size`, `opts.color` (the mono tint, default `$foreground`) and `opts.desaturate`.
- An icon reference is `"<set>:<name>"`, for example `"vault-color:bags"`.
- **Fallback:** a color icon with a missing file falls back to the mono icon, then to nothing.
- Icon files stay out of the texture name space and `VCL.TextureList`, so they do not flood the Textures page.
- Whether `VCL.IconButton`'s `icon` prop and the window `icon` part accept a set reference is decided with the first consumer.

VaultUI Media's `Media.lua` calls `VCL.IconSets.Add` for both sets, with contract `"0.9"`, only when the function exists.

### 5. No player setting yet

- A developer page, **Icons** (`Pages/Icons.lua`, developer, order 168), shows every icon of the chosen set at 16, 24, 32, 48 and 64 units, with a tint swatch for the mono set. With VaultUI Media off, it says the sets come from VaultUI Media.
- There is no player setting until a window or button draws these icons. The first consumer adds it (for example "Icon style: mono or color") on its own settings page (ADR-0088).
- That consumer must also solve how a click opens a Blizzard window. Most are UI panels that refuse AddOn calls in combat and leave taint out of combat (research 26, section 4). The icons do not decide that.

### 6. Later, after probes

- **PNG:** once probe T1 passes (and an icon probe, IC4, on the same layers), both sets move to PNG and the icons budget shrinks.
- **Mipmaps:** if a `TRILINEAR` probe (IC1) shows the client builds mipmaps for AddOn TGAs, the 32-pixel files go.
- 8-bit grayscale and run-length-encoded TGA (IC2) and the look of the three layers at 16 to 64 pixels (IC3) are probed in VaultLab before anything relies on them.

## Consequences

- Any VaultUI frame, plugin or other AddOn can draw a game-window icon in any color, or in the 3D style, from one reference.
- The color style's colors are palette references, not pixels, so a recipe can follow the theme. VaultUI Media's recipes name fixed V2 palette steps (for example `chestnut-45` to `amber-65`), so today a `vault-color` icon looks the same in every mode and with every accent. Switching a recipe to `$` tokens would make it follow the theme, with no new files. Only the mono set's default `$foreground` tint follows the mode now.
- Players who do not install VaultUI Media download no icon files. A future window that uses them must look right without them (mono, then no icon), as ADR-0057 requires of every default.
- VaultUI Media grows by about 1.2 MB as TGA. PNG would cut this to tens of KB, but only after T1.
- A three-layer icon costs three to four texture regions; a mono icon costs one.
- The light direction is fixed in the highlight and shade files, as in the existing bevel textures.
- The icons are only seen on the developer page until a consumer exists, so their in-game look is checked there first.

## Alternatives considered

- **Baked full-color art in one RGBA file per icon.** Fewer bytes and richer detail, but it cannot follow the theme and a tint only darkens it. It would need an exception to ADR-0029. Lost.
- **Ship the files in VaultComponentsLib.** Lost: 6,770 bytes spare.
- **Ship the mono set inside VaultUI.** Icons by default, but every player downloads them, and VaultUI has no texture budget or generator target. Lost for now.
- **A new VaultUI_Icons AddOn.** Its own budget, but a fifth AddOn with its own release, workflow and checks for 1.2 MB of data. Lost.
- **One texture atlas per set.** 20 cells do not fill a power-of-two sheet without waste, need gutters against filter bleed, and change whole on every edit. Lost.
- **A 64-pixel file only.** It aliases at 16 to 24 units without mipmaps. Lost until probe IC1.
- **Four layers (adding a detail layer).** About 400 KB more for a second tint inside some glyphs. Lost for now; a recipe can add one later.
- **Grow `VCL.Icons` to take set references instead of a new table.** Lost: line icons and file icons validate and resolve differently, and `VCL.Icons`' closed name list would have to change.
- **A player setting now.** Lost: nothing on screen uses the icons yet.
