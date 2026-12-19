# V2 gradient sampler source

The owner sells six **V2 gradient packs**: 2,183 CSS gradients in all. VaultComponentsLib ships a **sampler**: at most 6 gradients from each group of each pack, 668 in all (ADR-0033), and draws them with textures (`Core/Gradient.lua`).

The full packs are **not** in this repository (ADR-0037). They stay in the owner's private catalog. This folder holds only what the AddOn build needs. The gradient data and licenses keep their own commercial licenses, not MIT (see [NOTICE.md](NOTICE.md)).

## What is here

| File | What it is |
| --- | --- |
| `picks.json` | The sampler that ships: gradient ids by pack and group. Editable by hand |
| `sampler.json` | Generated, never edited: per pack, its total count, and each picked gradient's name, CSS value and kind, in `picks.json` order |
| `LICENSE.<pack>.md` | Each pack's license, copied unchanged from the catalog |
| `NOTICE.md`, `README.md` | What the folder is and its licenses |

Nothing else may be here. `bun run check:gradients` fails on any other file, so a pack's JSON or stylesheet cannot be added back by mistake.

| Pack | Gradients | Shipped | Id prefix |
| --- | --- | --- | --- |
| V2 Color Gradients | 580 | 174 | `color/` |
| V2 '80s Synthwave Gradients | 416 | 90 | `synthwave/` |
| V2 Cyberpunk Gradients | 321 | 36 | `cyberpunk/` |
| V2 Pastel Gradients | 248 | 126 | `pastel/` |
| V2 Pop Gradients | 246 | 66 | `pop/` |
| V2 Rare Earth Gradients | 372 | 176 | `rare-earth/` |

## The catalog

The full packs are read only from the owner's built catalog, never copied here. The scripts look for it in this order:

1. `--catalog <dir>`;
2. the `V2_GRADIENTS_CATALOG` environment variable;
3. the default, `~/Developer/vanishs-vault/products/design-products/catalog`.

Each pack is read from `<catalog>/<pack>/dist/<pack>/`: `palettes/json/gradient-design-tokens.json` (the CSS values), `stylesheets/<pack>.css` (the groups) and `LICENSE.md`.

## The sampler

- A **group** is a section of a pack's stylesheet, marked by a comment such as `/* ===== 🔥 FIRE GRADIENTS ===== */` ("Fire"). There are 114.
- `bun run gradients:pick --max 6` runs the owner's DisplayVault picker, ported to `scripts/gradient-picks.ts`, over every group in the catalog. It takes the best-looking gradient first (a clear but gentle lightness change, color, no muddy middle, not too dark or pale, few stops), then each next one most unlike those taken, and never two near-copies. The port picks exactly what DisplayVault stored at its own limit of 8 (`scripts/gradient-picks.test.ts`, run where the catalog is).
- It writes `picks.json` and `sampler.json`, copies the licenses and writes the Lua. `--preview <file.html>` also writes a self-contained page of the picks, drawn with their real CSS, that lists what the limit of 6 cuts compared with 8.
- `picks.json` is `{ max, generatedFrom, packs: { <pack>: [ { group, ids } ] } }`. You may edit it by hand: add, drop or move ids. Then run `bun run gradients:build` with the catalog. Every build rewrites `picks.json` and `sampler.json` in their generated layout, with only their known fields. It fails, naming the id, when a picked gradient does not exist.

## How they are used

- `bun run gradients:build` needs the catalog. It refreshes `sampler.json` from `picks.json` and the catalog, refreshes the license copies, then writes one Lua file per pack to `addons/VaultComponentsLib/Palettes/V2/Gradients/` from `sampler.json`, and copies the licenses there.
- `bun run gradients:build --offline` writes the Lua from the committed `sampler.json` alone. Use it when you do not have the catalog. It cannot add a pick: `sampler.json` has no value for one.
- The parser fails the build on any CSS value it cannot read. Browsers blend `oklch()` gradients in OKLab; the game blends texture corners in sRGB. The build adds stops wherever the two differ by more than 3/255 on any channel.
- Each gradient is one compact string (`L|180|ff0000@0,0000ff@100`), parsed in the game the first time its id is used. `VCL.Gradient.Groups(pack)` and `VCL.Gradient.List(pack, group)` read the groups.
- `bun run check:gradients` needs no catalog. It fails when `sampler.json` and `picks.json` disagree, a group holds more than 6, a sampled value does not parse, the Lua or a license copy is stale, a notice is missing, `sampler.json` or `picks.json` holds a field beyond the known ones, or this folder holds a file outside the list above. With a catalog found, it also checks `sampler.json` against it. `bun run check` runs it.

## How to refresh

After the packs change in the catalog, from this repository's root, in fish:

```fish
bun run gradients:build
bun run gradients:pick --max 6 --preview $TMPDIR/gradient-sampler.html
```

The first refreshes `sampler.json` and names any picked id that no longer exists. Re-run `gradients:pick` (or fix `picks.json` by hand and build again) if the groups changed. If the catalog is not in the default place:

```fish
set -x V2_GRADIENTS_CATALOG ~/path/to/catalog
bun run gradients:build
```
