# ADR-0046: A small core font set in the library, the curated set in an optional media AddOn

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** The owner, 2026-12-18, on an agent's proposal (see "Owner's answers")
- **Related:** ADR-0006, ADR-0011, ADR-0013, ADR-0034, ADR-0045, ADR-0047, ADR-0048, [research 17](../research/17-legible-font-set-and-licences.md), [research 18](../research/18-fonts-and-a-font-manager.md), [the media spec](../plan/vcl-media.md)

## Context

Research 17 measured the redistributable fonts for legibility: whether I, l and 1 can be told apart, whether 0 differs from O, x-height, width, tabular digits, and which alphabets each covers.

VaultComponentsLib (VCL) is a standalone library other AddOns depend on (ADR-0006). Every byte in it is downloaded by every player of every AddOn that needs it. Its textures already have a 256 KB budget.

Today VCL ships no font. Its tokens have no `font` scale, so every widget draws with the game's `STANDARD_TEXT_FONT` (Friz Quadrata on Western clients). No candidate covers Korean or Chinese; several have no Cyrillic.

The owner asked for fonts "like Atkinson Hyperlegible and Expressway and Roboto", plus a few easy-to-read futuristic and fantasy faces. Expressway cannot ship (ADR-0045).

## Decision

We will split fonts into two sets.

**Core set, in VCL: 3 families, 4 files** (391,944 bytes at upstream sizes, budget 400 KiB = 409,600 bytes, checked by `check:fonts`; spec section 4.1.1):

| Token | Font | Files | Why |
| --- | --- | --- | --- |
| `sans`, `sansBold` | Atkinson Hyperlegible Next | Regular, Bold | The most legible body face measured, and small (65 and 67 KB upstream) |
| `mono` | Atkinson Hyperlegible Mono | Regular | Slashed zero, distinct I/l/1, tabular digits; same family |
| `condensed` | IBM Plex Sans Condensed | Bold | Numbers on bars; the legal stand-in for Expressway and Arial Narrow; strong I/l, tabular digits. No Cyrillic |

**Curated set, in a new optional media AddOn: 10 files from 8 families, two of which (IBM Plex Sans Condensed, Atkinson Mono) add a weight to a core family** (1,937,988 bytes measured upstream, under the 2 MiB font budget of 2,097,152 bytes with 159,164 to spare; spec section 4.1.1):

| Group | Fonts |
| --- | --- |
| Clean | Source Sans 3 Regular and Bold, Lexend Regular (a static release exists) |
| Condensed | IBM Plex Sans Condensed Regular (the core family's second weight) |
| Mono | Atkinson Hyperlegible Mono Bold, JetBrains Mono Regular (the only mono with Cyrillic and ⌘) |
| Futuristic | Exo 2 Regular and Bold, Oxanium Bold |
| Fantasy | Cinzel Bold (headings only: capitals) |

A family with no static release from its foundry is dropped, not instanced (ADR-0045). Marcellus (static file only in Google Fonts' repository) and Alegreya (no static file found) were dropped this way, so the set has no fantasy face for body text and no Cyrillic fantasy face.

**Tokens.** VCL gains five font tokens: `sans`, `sansBold`, `mono`, `condensed` and `display` (headings). A token value is a font family key, `"game"` (`STANDARD_TEXT_FONT`), or a path. Players choose by family, so one choice sets both weights.

**Default text font** (the owner's answer, 2026-12-18). **VCL's own default stays `"game"` for every token**, so AddOns built on VCL keep their look until their authors opt in. **VaultUI's style** sets `sans` to Atkinson Hyperlegible Next, `mono` to Atkinson Hyperlegible Mono, `condensed` to IBM Plex Sans Condensed and `display` to `"game"`. It goes in the changelog.

**Names in LibSharedMedia are public.** Fonts register as "Vault " plus the family and weight, short enough for other AddOns' menus (for example "Vault Atkinson Next Bold"). Other AddOns save these names in their own settings, so they are part of a new "Media" surface (ADR-0034's list can grow): renaming one is breaking and goes through the deprecation ledger.

**Language masks.** Each font registers with a mask measured from its character map, so LibSharedMedia never refuses it on a non-Western client.

**Other alphabets.** A token whose font lacks the client's alphabet resolves to `STANDARD_TEXT_FONT`, which Blizzard sets per locale. All three core families are Latin-only, so on ruRU every core token falls back until the player picks a Cyrillic family from the media AddOn (Source Sans 3, JetBrains Mono, Exo 2). No condensed face in the set has Cyrillic. Font families built with `CreateFontFamily` come later, after a probe (F6 in research 18).

**The media AddOn** depends on VCL, loads normally (not on demand) so other AddOns see its fonts, and is released on its own (ADR-0011). It also holds the decorative textures and flipbook sheets (ADR-0048). It hands its catalog to VCL with a name, a version and the contract it was built for, so a mismatch can be reported. It is called **VaultUI Media**, in the folder `VaultUI_Media` (the owner's choice).

## Owner's answers (2026-12-18)

The owner accepted this ADR on 2026-12-18. The Decision above already includes these answers:

1. **The media AddOn's name** is "VaultUI Media" in the AddOn list; its folder and `.toc` are `VaultUI_Media`.
2. **Default text font:** Atkinson Hyperlegible Next for VaultUI only. VCL's library default stays `"game"` for every token.
3. **Roboto is dropped entirely:** neither Roboto nor Roboto Condensed ships. IBM Plex Sans Condensed becomes the core `condensed` font (Bold in VCL, Regular in the media AddOn). It has no Cyrillic, so on ruRU clients LibSharedMedia refuses it (Western mask only) and `condensed` falls back to `STANDARD_TEXT_FONT`.
4. **Fonts come from the foundry's own repository only;** Google Fonts' repository is not a source (ADR-0045). Marcellus, static only there, is dropped.
5. **Alegreya is dropped:** no static file was found upstream.
6. **Download approved** for the 14 font files in spec section 4.1.1 (4 core, 10 media) and their licence texts.

With Marcellus and Alegreya gone, the media set (1,937,988 bytes) fits the 2 MiB font budget, so the budget stays 2 MiB (spec section 13.4).

## Consequences

- Every VCL user gets three legible font families for 391,944 bytes, which leaves 17,656 bytes of the core font budget; players who want more install the media AddOn.
- With the recommended default, VaultUI changes look from Friz Quadrata to Atkinson Hyperlegible Next; third-party AddOns on VCL do not change until they choose a font token. Lightning Bug, which loads before VCL, keeps Friz.
- One more AddOn to wire into `scripts/addons.ts`, a workflow, release-please and tests.
- Korean and Chinese clients see no change: their text stays in Blizzard's fonts. Russian clients see the game font for VaultUI's text until they choose a Cyrillic family from the media AddOn.
- LibSharedMedia font names are frozen once released.

## Alternatives considered

- **All files in VCL:** one AddOn, but about 2 MB added to a library every dependent AddOn pulls in.
- **No fonts in VCL, everything in the media AddOn:** the smallest library, but VCL's tokens would have no legible font without a second install.
- **Roboto as VaultUI's default `sans`:** the owner named it and it has Cyrillic, but its I and l are near-identical bars; Atkinson was designed for low vision. The owner then dropped Roboto altogether (2026-12-18).
- **Roboto Condensed as the core `condensed` font:** it has Cyrillic, but its statics are Apache-2.0 and were found only inside a 29 MB release zip, and the owner dropped every Roboto family. IBM Plex Sans Condensed replaces it, at the cost of Cyrillic.
- **Atkinson as VCL's library default:** one look everywhere, but it changes every dependent AddOn without its author's choice.
- **Three tokens only (no `display`):** simpler, but then the futuristic and fantasy faces could only become the body font, and Cinzel has no lower case.
