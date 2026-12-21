# VaultUI Media

The optional media AddOn: the curated fonts, the decorative textures, the `bar` strips, the flipbook sheets that do not fit Vault Components Lib's budgets, and the two icon sets for the game windows (ADR-0090). "VaultUI Media" in the AddOn list, folder `VaultUI_Media` (the owner's choice, 2026-12-18). It is data only.

The build spec is [docs/plan/vcl-media.md](../../docs/plan/vcl-media.md), section 3; the icon sets are in [docs/plan/settings-minimap-icons.md](../../docs/plan/settings-minimap-icons.md), section 3.

## ADRs that govern it

| ADR | What it fixes for this AddOn |
| --- | --- |
| [0045](../../docs/decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | Fonts are an exception to building our own: unmodified, from the foundry's own repository or release (never `google/fonts`), with their licence and a `NOTICE.md` |
| [0046](../../docs/decisions/ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md) | Which fonts live here and which in the library (amended by ADR-0067: now 15 files, 10 families) |
| [0048](../../docs/decisions/ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md) | The texture budget and the `bar` kind |
| [0067](../../docs/decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) | Overpass (OFL-1.1 only), Public Sans and Fira Code 6.2 (Regular and Bold each) join the set; JetBrains Mono leaves; Fira Code comes from the 6.2 release zip, pinned by `zipSha256` and `zipMember` in `tools/fonts/fonts.json`; the font budget is 3 MiB |
| [0090](../../docs/decisions/ADR-0090-icon-sets-for-the-game-windows.md) | The icon sets `vault-mono` and `vault-color`: 20 of our own glyphs at 32 and 64 pixels, white layers only, a separate 1.25 MiB icons budget (amends ADR-0048), registered with `VCL.IconSets` |
| [0051](../../docs/decisions/ADR-0051-sources-policy-rows-for-the-media-references.md) | No file, name or line of code from the reference AddOns |
| [0016](../../docs/decisions/ADR-0016-combat-taint-and-secret-value-rules.md) | Taint and secret rules (it registers media at file load and touches no frame) |

## Layout

| File | Holds | Written by |
| --- | --- | --- |
| `VaultUI_Media.toc` | Metadata, `## Dependencies: VaultComponentsLib`, and the load order: `Core\Version.lua`, `Fonts\Catalog.lua`, `Textures\Manifest.lua`, `Icons\mono\Manifest.lua`, `Icons\color\Manifest.lua`, `Media.lua` | hand |
| `Core/Version.lua` | `ns.VERSION`, bumped by release-please | hand, release-please |
| `Fonts/<Family>/` | Font files, the upstream licence text as published (`OFL.txt`, `LICENSE.txt`, Source Sans 3's `LICENSE.md`, or Fira Code's `LICENSE`), `NOTICE.md` | `bun run fonts:fetch` |
| `Fonts/Catalog.lua` | The font catalog | `bun run fonts:build` |
| `Textures/*.tga`, `Textures/Manifest.lua` | The textures and their manifest; `probe-png.png` exists only for probe T1 and is never registered | `bun run textures:build` |
| `Icons/mono/*.tga`, `Icons/mono/Manifest.lua` | `vault-mono`: one white layer per icon (`<name>-32.tga`, `<name>-64.tga`), 20 icons | `bun run iconsets:build` (`scripts/icon-sets.ts`) |
| `Icons/color/*.tga`, `Icons/color/Manifest.lua` | `vault-color`: the `highlight` and `shade` layers per icon and size (the base layer is the mono file), and each icon's `VCL.Layer` recipe | `bun run iconsets:build` |
| `Media.lua` | At file load: `VCL.Fonts.AddCatalog(pack)` and `VCL.Textures.AddPack(pack)`, each `pack = { name, version, contract = "0.8", folder, ... }`, then `VCL.IconSets.Add(set)` for both icon sets with contract `"0.9"`, only when `VCL.IconSets.Add` exists. Nothing else | hand |
| `Media/icon.png` | The AddOn-list icon | `bun scripts/icons.ts build` |

Never edit the generated files by hand, and never copy a font, texture or line of code from `~/Downloads` or another AddOn. Licence texts are copied unchanged, so rumdl skips `Fonts/*/`.

## Rules

- **Data only.** No frames, no events, no SavedVariables, no slash commands, no globals. `Media.lua` hands its tables (the font catalog, the texture pack and the two icon sets) to Vault Components Lib and stops.
- **Loads normally**, not on demand, so other AddOns see its LibSharedMedia entries at login.
- **Budgets:** fonts 3 MiB (3,145,728 bytes; 2,872,248 used, 273,480 spare; raised from 2 MiB by ADR-0067), textures 2.5 MB while they are TGA (512 KB after probe T1 moves them to PNG). Icons 1.25 MiB (1,310,720 bytes; 1,230,960 used: mono 410,320, color 820,640; ADR-0090), apart from the other two. `bun run check:fonts`, the texture test and `scripts/icon-sets.ts` (which checks its plan against the budget before drawing; `bun run check:iconsets` fails when the files are stale) enforce them.
- **Contract:** the font and texture packs name contract `0.8`, the icon sets `0.9`; Vault Components Lib refuses a pack or set that asks for a newer contract.

## Checks

- `bun run check:addons VaultUI_Media` (the `.toc` and the files it lists), `luajit tests/run.lua VaultUI_Media` (`load_spec.lua` and `iconsets_spec.lua`), `bun run check:iconsets` and `bun test scripts/icon-sets.test.ts`, and `bun run check:repo` (the AddOn lists agree).
- Commit scope `media`; release tag `VaultUIMedia/v<version>` (release-please component `VaultUIMedia`: `_publish.yml` accepts letters and digits only); CI check `VaultUI_Media CI` in `.github/workflows/vault-media.yml`.
