# V2 Color Palette source files

Copies of the owner's **V2 Color Palette** files and V2's primitive tokens. VaultComponentsLib's colors and themes come from them (ADR-0023), and so do its spacing, radius, type scale, opacity, durations and shadows. They keep V2's own license, not MIT (ADR-0024; see [NOTICE.md](NOTICE.md)).

## What is here

| File | What it is | Copied from |
| --- | --- | --- |
| `palette.tokens.json` | 30 color families with 19 steps each (`05` darkest to `95` lightest), plus `white` and `black`, as OKLCH. OKLCH is the definitive value | `@v2/tokens`: `src/color/palette.tokens.json` |
| `theme-dark.tokens.json`, `theme-light.tokens.json` | V2's two themes: each role (`primary`, `muted-foreground`, `chart-blue-1`, ...) points at a palette color, at `white` or `black`, or at another role | `@v2/tokens`: `src/semantic/` |
| `primitives.tokens.json` | V2's semantic primitives: spacing steps `1` to `16` in rem, elevation (two shadows: OKLCH color with alpha, offsets, blur and spread), motion durations in ms, opacities | `@v2/tokens`: `src/semantic/` |
| `layout.tokens.json` | V2's layout tokens: the base corner radius in rem | `@v2/tokens`: `src/semantic/` |
| `scale.tokens.json` | V2's fluid modular type scale (base size and ratio at the smallest and largest viewport, steps `-2` to `5`), each step's line height and letter spacing, and the Tailwind names of the steps | `@v2/tokens`: `src/typography/` |
| `fonts.tokens.json` | V2's font families (Fredoka, Public Sans, Fira Code) and weights. Recorded in `Primitives.lua`, not used yet | `@v2/tokens`: `src/typography/` |
| `v2-color-palette-hex.css` | V2's own sRGB conversion of all 572 colors, in V2's family display order | The built V2 Color Palette product: `stylesheets/` |
| `LICENSE.md` | V2's license, unchanged | The built V2 Color Palette product |
| `NOTICE.md`, `README.md` | Ours: what the folder is and its license | Not copied |

All files are copied unchanged. Biome and rumdl skip the copied files, so they are never reformatted.

## How they are used

- `bun run palette:build` (`scripts/palette.ts build`) reads the JSON files and writes `addons/VaultComponentsLib/Palettes/V2/Palette.lua` (colors and themes) and `Primitives.lua` (the other primitives, in V2's own units, plus `remUnits`: 12 UI units per rem, our constant). It also copies `LICENSE.md` there.
- VaultComponentsLib's `Core/Tokens.lua` turns the primitives into UI units at load. The type scale uses the fluid scale's smallest end (1 rem, ratio 1.2), since WoW has no viewport.
- The family display order comes from the HEX stylesheet, which V2 writes in that order. Display names are the family names with a capital first letter.
- The Lua tests compare all 572 colors that VaultComponentsLib converts at load with the HEX stylesheet, within 1/255 per channel.
- `bun run check:palette` fails when `Palette.lua`, `Primitives.lua` or the license copy no longer matches these files. `bun run check` runs it.

## How to refresh

The owner keeps the V2 sources in the `vanishs-vault` repository. Build the V2 Color Palette product there first, so its `dist` folder is current. Then, from this repository's root, in fish:

```fish
set v2 ~/Developer/vanishs-vault
bun run palette:sync --tokens $v2/packages/tokens --product $v2/products/design-products/catalog/v2-color-palette/dist/v2-color-palette
```

`palette:sync` copies the nine V2 files into this folder and rebuilds `Palette.lua` and `Primitives.lua`. It checks the new files build before it copies any of them. It takes both paths as arguments; nothing in this repository hard-codes where the V2 repository lives. Either option may be given alone (`--tokens` refreshes the seven JSON files, `--product` the license and stylesheet). `--from` is another name for `--tokens`.

After a refresh, run `luajit tests/run.lua VaultComponentsLib`. A new family, a renamed role or a changed step can change which theme colors the contrast rules adjust; the tests list them.
