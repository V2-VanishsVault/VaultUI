# Fonts

`fonts.json` pins every font file VaultComponentsLib and VaultUI Media ship: 14 static TTFs from 8 families, all under the SIL Open Font License 1.1 (ADR-0045, ADR-0046, [the media spec](../../docs/plan/vcl-media.md) section 4).

## Rules

- **Foundry only.** Each file comes from the designer's or foundry's own repository, pinned to a commit on `raw.githubusercontent.com`. Google Fonts' repository (`google/fonts`) is not a source; a family's own repository under the `googlefonts` organisation is. `check:fonts` refuses a `google/fonts` URL or one not pinned to the entry's commit.
- **Static files only.** A variable font (one with an `fvar` table) is refused. We never cut a static instance out of a variable font: that would be a Modified Version under the OFL.
- **Unmodified.** No renaming, subsetting, conversion or hinting changes.
- **The licence comes from the file.** `check:fonts` reads nameID 13 and 14 of each file and fails when they disagree with `licence`.
- **Never from `~/Downloads`** or another AddOn (ADR-0051). `check:provenance` fails on a byte-identical copy of a file in the owner's reference folders.

## Commands

| Command | Does |
| --- | --- |
| `bun run fonts:fetch` | Downloads every file and its licence text, checks each SHA-256, and writes `Fonts/<Folder>/` with the font, the licence and a `NOTICE.md`. On any mismatch it writes nothing |
| `bun run fonts:build` | Reads the fetched files (`name`, `OS/2`, `cmap`, `hmtx`) and writes each target's `Catalog.lua` |
| `bun run check:fonts` | Hashes, versions, licences, licence and `NOTICE.md` files, no unlisted or variable fonts, the budgets (VCL 400 KiB, media 2 MiB, font files only), catalogs current |
| `bun run check:provenance` | No shipped font or texture is a copy of a file in `~/Downloads/ForeverForge_Fonts`, `SmoothAnimatedBars` or `TrueTextures`; missing folders are skipped |
| `bun scripts/fonts.ts pin` | After changing a pin (`commit` and the URLs): downloads, and writes `sha256`, `licenceSha256`, `version` and `fetched`. Nothing is written to `addons/` |

To move a family to a newer upstream version: change `commit` and the URLs, run `bun scripts/fonts.ts pin`, `bun run fonts:fetch`, `bun run fonts:build`, then `bun run check:fonts`, and update `docs/THIRD-PARTY.md` if anything but the version changed.

## Fields

`key` (stable, for example `atkinson-next-regular`), `family` (the family key VCL uses), `familyName`, `folder` (the folder under `Fonts/`), `name` (the LibSharedMedia name), `weight` (400 or 700), `group` (`clean`, `condensed`, `mono`, `futuristic`, `fantasy`), `target` (`core` is VaultComponentsLib's `Media/Fonts/`, `media` is VaultUI Media's `Fonts/`), `repository`, `commit`, `url`, `version` (the file's own nameID 5), `fetched`, `sha256`, `licence` (`OFL-1.1` or `Apache-2.0`), `licenceUrl`, `licenceFile`, `licenceSha256`, and optionally `noticeUrl` and `noticeSha256` (Apache, when upstream has a `NOTICE`), `licenceNote` (a line for `NOTICE.md`) and `headingsOnly`.

## The catalog's `scale`

`scale` is Atkinson Hyperlegible Next's x-height divided by the family's, both from the `OS/2` table's `sxHeight` of the regular weight (or the only weight), clamped to 0.9 to 1.1 and rounded to three places. VCL multiplies text sizes by it, so swapping fonts keeps text about the same apparent size.
