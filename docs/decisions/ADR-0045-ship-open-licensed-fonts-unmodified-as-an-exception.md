# ADR-0045: Ship open-licensed fonts, unmodified and from upstream, as an exception

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** The owner, 2026-12-18, on an agent's proposal (see "Owner's answers")
- **Related:** ADR-0021, ADR-0019, ADR-0028, ADR-0046, ADR-0051, [research 17](../research/17-legible-font-set-and-licences.md), [research 18](../research/18-fonts-and-a-font-manager.md), [the media spec](../plan/vcl-media.md)

## Context

The owner asked on 2026-12-18 for a legible font set in VaultComponentsLib (VCL): fonts like Atkinson Hyperlegible, Expressway and Roboto, plus a few easy-to-read futuristic and fantasy faces, chosen from the ForeverForge font pack in `~/Downloads`.

Fonts are third-party work. ADR-0021 says everything players run is our own work unless an ADR notes an exception, and that each exception is listed in `docs/THIRD-PARTY.md`. Drawing our own fonts is not realistic, so shipping any font needs this exception.

Research 17 audited all 296 font files in the pack:

- 158 are under licences that allow redistribution inside software: SIL Open Font License 1.1 (OFL, 150 files), Apache-2.0 (4), the Ubuntu Font Licence (3) and CC0 (1).
- 138 may not ship: 11 are proprietary (Expressway says "Do not distribute"; Calibri, SF Pro and others), 23 are for personal use only, and 104 state no usable licence (counts as corrected in research 17's verification, 2026-12-18).
- Only the 125 files the pack registers come with licence files. The owner noted that the folder does not include every font's licence.
- The pack itself is a third-party AddOn whose `.toc` says "All Rights Reserved (code)". ADR-0019 lets us read it to learn, not take files from it.

## Decision

We will ship fonts as a noted exception to ADR-0021, under these rules:

- **Licences allowed:** OFL 1.1 and Apache-2.0 only. Other licences (Ubuntu Font Licence, CC0, freeware terms) need their own ADR. Proprietary, personal-use and unclear fonts never ship.
- **Source: the foundry only.** Each file comes from the designer's or foundry's own repository or release, never from a font aggregator's copy (Google Fonts' repository, `google/fonts`, included; the owner's answer, 2026-12-18), the ForeverForge pack or another AddOn. A family's own project repository counts as the foundry's even when it is hosted under the `googlefonts` organisation (Atkinson Hyperlegible Next and Mono, Lexend). `tools/fonts/fonts.json` pins every file: family, weight, upstream URL, version, SHA-256 and licence. `bun run fonts:fetch` downloads them; `bun run check:fonts` verifies the hashes.
- **Static files the foundry publishes, nothing else.** Many families exist upstream only as variable fonts. Cutting a static instance out of a variable font is a Modified Version under the OFL, and some of our families have Reserved Font Names (Source Sans 3: "Source"; IBM Plex: "Plex"). So we pin only static TTFs the foundry itself releases. If a family has none, it is dropped and reported, not instanced by us. Checked 2026-12-18 (spec section 4.1.1): every family in the set publishes statics in its own repository. Marcellus (static only in `google/fonts`) and Alegreya (no static file found; `google/fonts` has only the variable font) were dropped for that reason.
- **The licence comes from the file.** `check:fonts` reads each file's own name table (nameID 13 and 14) and fails when it disagrees with the `licence` in `fonts.json`. Example: the Roboto Condensed v3.008 statics name Apache-2.0, not OFL (Roboto is no longer in the set; see Owner's answers). For Apache files we ship `LICENSE.txt` and, when upstream has one, its `NOTICE` file (Apache section 4(d)).
- **Atkinson Hyperlegible Next** (OFL), not the 2020 Atkinson Hyperlegible, which has its own Braille Institute licence.
- **Unmodified:** no renaming, subsetting, conversion or hinting changes. The OFL's Reserved Font Name rule and Apache's notice rule then need nothing more than the licence (and notice) beside the file.
- **Layout:** `Fonts/<Family>/` holds the font files, the upstream licence text (`OFL.txt` or `LICENSE.txt`, plus `NOTICE` for Apache when upstream has one) and a `NOTICE.md` with the upstream URL, version and date fetched. Linters and formatters skip these folders.
- **Listed:** one row per family in `docs/THIRD-PARTY.md`, for the core fonts in VaultComponentsLib and the curated fonts in the media AddOn alike, in the same change that adds the files, naming this ADR. The `.toc` of each AddOn that ships fonts says so in `X-License`: VaultComponentsLib's line gains "Media\Fonts (each font's own licence, see the files beside it)", and the media AddOn's line says its fonts keep their own licences.
- **Expressway:** not shipped. Players who own it can register it themselves (the Font Manager's import, ADR-0047, or any LibSharedMedia pack).

Which fonts ship, and in which AddOn, is ADR-0046.

## Owner's answers (2026-12-18)

The owner accepted this ADR on 2026-12-18 and answered the open questions that touch it:

- **Roboto dropped.** No Roboto family ships, neither Roboto nor Roboto Condensed. With it goes the only Apache-2.0 file in the set; the Apache rules above stay for any later Apache font.
- **The media AddOn** is "VaultUI Media", folder `VaultUI_Media`.
- **Foundry only.** Fonts come from the designer's or foundry's own repository; `google/fonts` is not an allowed source. Marcellus, whose static file is only there, is dropped.
- **Alegreya dropped:** no static file exists upstream.
- **Download approved** for the files in spec section 4.1.1 and their licence texts.

## Consequences

- VCL and the optional media AddOn can offer real, legible fonts, with clean provenance.
- Each AddOn that ships fonts carries files under licences other than MIT. `docs/THIRD-PARTY.md` and the `NOTICE.md` files must stay in step; `check:fonts` fails when a font has no licence beside it.
- Fetching needs network access to the upstream hosts. The owner or an agent with access runs `bun run fonts:fetch` once per pin change; the files are then committed.
- Upstream updates are opt-in: a new version means a new pin and hash.

## Alternatives considered

- **Take the files from the ForeverForge pack:** quicker, but the pack is a third-party AddOn we may only read to learn (ADR-0019), several files there are older or mismatched builds (Roboto v2 and v3 mixed), and provenance would rest on someone else's copy.
- **Ship no fonts; only read LibSharedMedia:** no licence work, but players without a font pack would see only Friz Quadrata, and the owner asked for a legible set.
- **Allow any redistributable licence (Ubuntu, CC0, freeware):** more choice, but each licence has its own terms to track, and none of the recommended fonts needs them.
- **Buy an Expressway licence:** possible, but Typodermic treats games as custom licensing, and an open condensed face (IBM Plex Sans Condensed) fills the same role.
- **Instance static files ourselves from the variable fonts:** gives every family, but the result is a Modified Version, which clashes with Reserved Font Names and with "unmodified".
