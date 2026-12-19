# A legible font set for VaultComponentsLib: licence audit and shortlist

Research note 17. Status: complete as desk research. Every number below was measured from the font files; nothing has been tried in the game yet. Date: 2026-12-18. Checked against the pinned Blizzard UI source `.cache/wow-ui-source` (Gethe/wow-ui-source, commit `28a0b34`, build 1.60.1.71427).

Scope: which fonts in the ForeverForge font pack (`~/Downloads/ForeverForge_Fonts`, a third-party AddOn the owner downloaded) VaultComponentsLib (VCL) may legally ship, and which of those are legible enough for a UI. The owner asked for fonts like Atkinson Hyperlegible, Expressway and Roboto, plus a few easy-to-read futuristic and fantasy faces. Method: a small TrueType reader written in Bun (scratch scripts, not kept in the repository; fontTools is not installed). It reads each file's `name` table (nameID 0 copyright, 13 licence, 14 licence URL), `OS/2` (x-height, cap height, weight, `fsType`), `cmap` (which characters the font has), `hmtx` (widths) and `glyf` (bounding boxes and point counts of I, l, 1, |, O, 0). It then matches each file to `licenses/*.txt` and to the `.txt` files next to the fonts. How the fonts would be used is in [research 18](18-fonts-and-a-font-manager.md).

## Summary

- **The pack is two collections in one folder.** `Fonts/Fonts.lua` registers 125 Google Fonts files, and every one of them has a matching file in `licenses/`. The other 171 font files are a loose mix of freeware, personal-use, demo and commercial fonts with no licence file. The README's claim of "125 free fonts" covers only the first group. verified (local)
- **Licence audit of all 296 font files** (the folder's other 15 files are text, Lua and the `.toc`): 150 are OFL (SIL Open Font License 1.1), 4 Apache-2.0, 3 Ubuntu Font Licence and 1 CC0. These **158 may ship**. The other 138 may not: 11 are proprietary, 23 are personal or non-commercial use only, and 104 state no licence or only "All Rights Reserved" or freeware terms without embedding rights. verified (local; the 23/104 split corrected in verification, was 25/102)
- **Expressway cannot ship.** Its own name table says "(c) 2005 Typodermic. Do not distribute." verified (local). Typodermic's free desktop licence does not cover embedding in software, apps or games, and it does not allow giving the font file to others; PC games "need custom handling": the page says to ask Monotype first and not to assume an agreement is available (official: <https://typodermicfonts.com/license/>). DaylightUI bundles Expressway as its default font ([research 03](03-daylightui-study.md) §2.5). We should not follow it.
- **Recommended set: 16 files, about 2.0 MiB as found here** (about 1.6 MiB if Roboto Regular is replaced with the current upstream version). Clean: Atkinson Hyperlegible Next, Roboto, Source Sans 3. Condensed: Roboto Condensed. Mono: Atkinson Hyperlegible Mono. Futuristic: Exo 2, Oxanium. Fantasy: Marcellus, Cinzel, Alegreya. Caveat found in verification: the pack's Atkinson Hyperlegible Next and Mono files hold only 392 and 379 glyphs, while Braille Institute says Next has 4,464 characters per font (community: press coverage). The pack's files are cut-down builds, so the upstream files will be larger than the 46, 45 and 32 KB measured here. The upstream sizes are unverified.
- **Take the files from upstream, not from this pack.** We may read third-party AddOns only to learn ([ADR-0019](../decisions/ADR-0019-sources-policy-for-agents-and-contributors.md)), and the pack's `.toc` says "All Rights Reserved (code)". The fonts are OFL or Apache, but taking them from their official repositories gives clean provenance and newer versions. Shipping them is still an exception to [ADR-0021](../decisions/ADR-0021-build-our-own-unless-noted.md), with each licence file beside its font and a row in `docs/THIRD-PARTY.md`.
- **No candidate covers Korean or Chinese, and few have ⌘ (U+2318).** Only Source Sans 3 and JetBrains Mono have ⌘. verified (local). For koKR, zhCN and zhTW, and for ruRU wherever the chosen font has no Cyrillic, use `CreateFontFamily`, a global API that maps each alphabet to its own font file, the way Blizzard's `Fonts.xml` does in XML. Its docs carry no AddOn restriction; it only refuses secret arguments from tainted code. verified (Blizzard source), `bun run api CreateFontFamily`. No Blizzard Lua code calls it, so how it behaves from an AddOn is unverified.

## 1. Licence audit

### How the pack is built

| Fact | Source |
| --- | --- |
| `Fonts/Fonts.lua` lists 125 files in 8 categories (Clean, Serif, Sci-fi, Fantasy, Headers, Numbers, Retro & fun, Handwriting). All 125 exist, and all 125 match a file in `licenses/` | verified (local) |
| `licenses/` has 75 files, all named `<Family>-OFL.txt`. Two of them hold the Ubuntu Font Licence 1.0, not OFL (`Ubuntu-OFL.txt`, `UbuntuCondensed-OFL.txt`) | verified (local) |
| `RobotoCondensed-400/700.ttf` (v3.008) name tables point to Apache-2.0, but `licenses/RobotoCondensed-OFL.txt` is OFL. Upstream Roboto moved to OFL in v3; these particular files still say Apache | verified (local) |
| 12 `.txt` files sit beside the fonts. Six are OFL texts for families also in `licenses/` (Anton, Audiowide, Bebas Neue, Chakra Petch, Cinzel, Uncial Antiqua), one is the MedievalSharp OFL, and one is `Bangers_OFL.txt`, whose family has no file in `licenses/` (added in verification). `homespun.txt` and `visitor.txt` are readmes with no licence terms. `Prototype.txt` says "free for personal use". `diereadme.txt` is a shareware licence: personal use only, commercial use needs permission | verified (local) |
| `ForeverForge_Fonts.toc` says `X-License: All Rights Reserved (code); fonts SIL Open Font License` | verified (local) |

The owner noted on 2026-12-18 that the folder does not include every font's licence. That matches the audit: only the 125 registered files have licence files. It does not change the shortlist, because every shortlisted font is taken from upstream with its licence.

### Classification of every font file

Rule used: OFL or Apache when the name table says so, or the pack has an OFL text for the family (one case, `Bangers.ttf`, an old build whose name table is silent; its OFL text is `Fonts/Bangers_OFL.txt`, not a file in `licenses/`). Proprietary when the name table names a commercial foundry or EULA or says "do not distribute". Personal-only when the name table or readme says personal, demo or non-commercial use. Everything else is "unclear", and unclear does not ship.

| Class | Files | May ship? |
| --- | --- | --- |
| OFL 1.1 | 150: every `Fonts.lua` file except the five below, plus AlfaSlabOne-Regular, Almendra-Regular/Bold, Andika-Bold, Anton, Audiowide(-Regular), Bangers(-Regular), Barriecito, BebasNeue-Regular, Caesar, ChakraPetch-Bold, Cinzel-Bold, Comfortaa-Bold, GermaniaOne, GrenzeGotisch (variable), HelpMe and ZeroCool (GGBotNet), MedievalSharp-Bold, MetalMania, NewRocker-Regular, NotoSans_Condensed-Bold, Orbitron, PTSansNarrow-Bold, PirataOne-Regular, Righteous, Roboto-Bold (v3.009), UncialAntiqua-Regular, UnifrakturMaguntia | Yes, unmodified, with the OFL text |
| Apache-2.0 | 4: Roboto-Regular (v2.001, 2015), Roboto Condensed Bold (v1.100, 2013), RobotoCondensed-400/700 | Yes, with the Apache licence |
| Ubuntu Font Licence 1.0 | 3: Ubuntu-400/700, UbuntuCondensed-400 | Yes. It allows redistribution, with naming rules for modified versions |
| CC0 | 1: Green Fuz (Ray Larabie, 2024) | Yes (public domain), but it is a grunge display face |
| Proprietary | 11: Expressway (Typodermic, "Do not distribute"), Price/Pricedown (Typodermic), CalibriBold and font2 (Comic Sans MS, Microsoft), SF-Pro (Apple), Proxima Nova Condensed Bold (Mark Simonson), Exocet (Emigre, licensed to Blizzard), Skratchpunk (Monotype), Terminator (Norfok), Bauhaus ("Duplication prohibited"), Takeaway ("DO NOT DISTRIBUTE") | No |
| Personal or non-commercial only | 23: 914Solid, Acadian, Deltarune, DieDieDie, ELEGANT, Good Brush (two copies), Love Craft, Melted, Oups (three), Prototype, Ruritania, Sectar (two), The Centurion, TheOrientalSilence, WaltographUI (CC BY-NC-SA), WhoAsksSatan, Wickedmouse, digital-7, edgyh. Corrected in verification: 914Solid and Love Craft added (their name tables say non-commercial and personal use); Midorima, ParryHotter, Runy and baskethammer moved to unclear (their name tables say no such thing; Runy and baskethammer even allow commercial use of the output) | No |
| Unclear | 104: the rest, for example Midorima, ParryHotter ("Donation Ware"), Runy (1001Fonts free-for-commercial-use), baskethammer, 04b, BigNoodleTitling (three), Kingthings, Iconian fonts (Elven, Odinson, Galaxyone, Runic, airstrikebold), Blambot (animeace, BADABBOOM), Larabie freeware (Junegull, Stentiga), dalek (K-Type freebie), space age ("Distribute freely"), Ginko (Monotype vendor ID). Most say "All Rights Reserved" and nothing more | No. Freeware wording such as "distribute freely" does not grant embedding in software |

Unless a row says otherwise, everything in it is verified (local): name table nameID 0/13/14, or the readme beside the font.

### Expressway specifically

- File: `Expressway.ttf`, "Expressway Rg Bold", Version 2.100, vendor `TYPO`, `fsType` 0. nameID 0 says the font is Typodermic's and must not be distributed. No nameID 13 or 14. verified (local)
- Typodermic's licence page: the free desktop EULA covers one person installing the font and making finished work that contains no font software. It does not permit embedding in websites, software, apps, games or devices. Giving the font to others, and converting or subsetting it, are excluded. Authoring apps and PC or console games need custom handling. official: <https://typodermicfonts.com/license/>
- Older Typodermic EULAs (2010, 2014) also forbid embedding in software without written consent. community (copies of the PDFs found through search; not fetched)
- **Conclusion:** bundling Expressway in a free AddOn is not allowed without a negotiated licence from Typodermic. Each player can still use it from their own copy through LibSharedMedia (a shared registry of named fonts and textures that AddOns read); VCL's `Core/Media.lua` already reads it.

## 2. Legibility review of the redistributable fonts

### What was measured

| Measure | Why it matters | How |
| --- | --- | --- |
| x-height / cap height | A taller x-height reads better at small sizes. Most UI fonts are 0.70 to 0.77 | `OS/2` sxHeight and sCapHeight, or the bounding boxes of x and H |
| Lower-case average advance (em) | Width: condensed fonts are under about 0.45 | `hmtx` mean over a to z |
| I vs l vs 1 vs \| | Telling them apart is the main test of a hyperlegible face | `glyf` bounding box and point count. Two 4-point bars of the same width can only be told apart by height |
| O vs 0 | 0 should be narrower, slashed or dotted | width ratio, and contour count (3 or more means a slash or dot) |
| Tabular digits | Numbers on bars and timers that do not jitter | all digits the same advance width |
| Coverage | Latin-1 plus ŒœŸ for deDE, frFR, esES, esMX, ptBR, itIT; Cyrillic А-я Ёё for ruRU; Hangul and CJK | `cmap` |

Open apertures (c, e, a) were not measured numerically. They come from looking at specimens and are tagged unverified.

### WoW's own fonts, for comparison

| Role | File | Source |
| --- | --- | --- |
| `STANDARD_TEXT_FONT`, `UNIT_NAME_FONT`, `DAMAGE_TEXT_FONT` (Western locales) | `Fonts\FRIZQT__.TTF` (Friz Quadrata); `FRIZQT___CYR.TTF` for ruRU | verified (Blizzard source), `Blizzard_Fonts_Shared/Shared/GameFonts.xml` lines 3 to 26 |
| koKR, zhCN, zhTW | `2002.TTF`/`2002B.TTF`/`K_Damage.TTF`, `ARKai_T.ttf`/`ARKai_C.ttf`, `blei00d.TTF`/`bKAI00M.TTF` | verified (Blizzard source), same file |
| Numbers (`Number11Font`, `Number12Font`, `Number13Font`, `Number15Font`, `Number16Font`, `Number18Font`, `NumberFont_Normal_Med` and the other `NumberFont_*`), glue-screen edit boxes (`EditBoxFont_*`) | `Fonts\ARIALN.TTF` (Arial Narrow) | verified (Blizzard source): `Number12Font` in `Shared/GameFonts.xml`; the other `NumberNNFont` in `Mainline/GameFonts.xml`; `NumberFont_*` in `Mainline/Fonts.xml`; `EditBoxFont_*` in `Shared/GlueFonts.xml`. There is no `Number14Font` or `Number17Font` (corrected in verification) |
| Fancy headings (`Fancy12Font` to `Fancy48Font`) | `MORPHEUS.TTF` / `MORPHEUS_CYR.TTF` | verified (Blizzard source) |
| `NumberFont_Outline_Huge` | `skurri.ttf` / `SKURRI_CYR.TTF` | verified (Blizzard source), `GameFonts.xml` line 506 |
| Every font family has five members: roman, korean, simplifiedchinese, traditionalchinese, russian (200 families: 58 in `Shared/Fonts.xml`, 66 in `Shared/GameFonts.xml`, 15 in `Shared/GlueFonts.xml`, 30 in `Mainline/Fonts.xml`, 20 in `Mainline/GameFonts.xml`, 11 in `Blizzard_ObjectiveTrackerFonts.xml`; corrected in verification, was 189) | | verified (Blizzard source) |
| Friz Quadrata's metrics | Not measured: the client's fonts are inside its CASC archive, not loose files | unverified |

The pattern to copy: Blizzard pairs a body face (Friz), a narrow number face (Arial Narrow), a fancy face (Morpheus) and a per-alphabet fallback. Our set mirrors that: Clean, Condensed, Fantasy, plus `CreateFontFamily` for the alphabets we do not cover.

### Measurements (selected; all verified (local))

| File | x/cap | lc width | I/l/1 distinct? | 0 vs O | Tabular | Latin-1 | Lat Ext-A | Cyrillic | ⌘ | KB |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Expressway (reference, cannot ship) | 0.782 | 0.465 | weak: I and l are both 4-point bars, l 37 units taller | 0.90, plain | no | 93/96 | 81/128 | yes | no | 97 |
| AtkinsonHyperlegibleNext 400/700 | 0.743 | 0.487/0.526 | strong: serifed I (12 pts), l with tail, flagged 1 | 0.84, slashed | no | 94/96 | 93/128 | **no** | no | 46/45 |
| AtkinsonHyperlegibleMono 400/700 | 0.743 | 0.632 | strong | 0.95, slashed | yes | 94/96 | 93/128 | **no** | no | 32/32 |
| Roboto-Regular (v2) / Roboto-Bold (v3) | 0.743 | 0.499/0.507 | weak: I and l both bars, l 80 units taller | 0.78, plain | yes | 96/96 | 128/128 | yes | no | 503/143 |
| RobotoCondensed 400/700 | 0.743 | 0.441/0.450 | weak (as Roboto) | 0.80, plain | yes | 96/96 | 128/128 | yes | no | 110/110 |
| SourceSans3 400/700 | 0.736/0.752 | 0.475/0.508 | good: l with tail (17 pts) | 0.73, plain | yes | 96/96 | 128/128 | yes | **yes** | 229/229 |
| Lexend 400/700 | 0.750 | 0.549/0.582 | strong: serifed I | 0.75 | no | 96/96 | 127/128 | no | no | 69/69 |
| NotoSans 400/700 | 0.751 | 0.530 | strong: serifed I | 0.72 | yes | 96/96 | 128/128 | yes | no | 543/545 |
| IBMPlexSansCondensed 400/600 | 0.739 | 0.457 | strong: serifed I, tailed l | 0.82 | yes | 96/96 | 128/128 | no | no | 100/100 |
| PTSansNarrow 400/700 | 0.714 | 0.387/0.399 | good: tailed l | 0.81 | yes | 96/96 | 100/128 | yes | no | 217/296 |
| FiraSansCondensed 400/600 | 0.765 | 0.458 | good: tailed l | 0.78 | no | 96/96 | 128/128 | yes | no | 300/326 |
| JetBrainsMono 400/700 | 0.753 | 0.600 | strong | 1.04, slashed | yes | 96/96 | 126/128 | yes | yes | 110/109 |
| Exo2 400/700 | 0.706/0.716 | 0.519/0.545 | good: tailed l | 0.87 | no | 95/96 | 126/128 | yes | no | 140/141 |
| Oxanium 400/700 | 0.746 | 0.521/0.542 | good: tailed l | 0.83 | yes | 96/96 | 85/128 | no | no | 28/28 |
| Marcellus 400 | 0.714 | 0.502 | good: flared, serifed I | 1.00 | no | 96/96 | 127/128 | no | no | 42 |
| Cinzel 700 | caps only | 0.647 | small caps: no real lower case | 0.71 | no | 96/96 | 103/128 | no | no | 45 |
| Alegreya 400 | 0.710 | 0.467 | good: serif | 0.75 | no | 96/96 | 127/128 | yes | no | 158 |

Fonts where I and l are the same plain bar (ambiguous). Same height: Oswald, Barlow Condensed and Barlow Semi Condensed (within each family, I and l have identical outlines), Big Shoulders, League Gothic; Bebas Neue has no real lower case. Plain bars with l taller by only a little (units per 1000 em): Chakra Petch 14, Aldrich 20, Titillium 26, Varela Round 32, Archivo Narrow 37, Teko 43, Saira 55, Rajdhani 60, Encode Sans Condensed 68. verified (local; the split by height corrected in verification, as Rajdhani, Teko, Archivo, Encode, Aldrich and Varela were listed as same-height). That is why none of them is a body pick.

Missing Latin-1 characters that matter: Orbitron lacks 26 or 27 of the 96, among them Ð Ø Þ ð ø þ, ± © ® ² ³ ¼ to ¾, § « » and µ, and has only 8 Latin Extended-A letters; Quantico lacks ¤ ¬ ² ³ ¹ ¼ to ¾ and the soft hyphen; Electrolize has all of Latin-1 but lacks Ÿ and 125 of 128 Latin Extended-A letters (it has ı Œ œ). Corrected in verification: the Orbitron and Quantico lists were incomplete, and Electrolize was said to lack all of Latin Extended-A. Atkinson Next lacks only U+00AD and U+00B5 (soft hyphen, micro), and has ŒœŸ. verified (local). Whether EU player names ever use Latin Extended-A letters (for example Polish ł on a Western realm) is unverified; the game's name rules would decide it.

Atkinson Hyperlegible Next upstream claims more than 150 languages and 4,464 characters per font (community: press coverage of the Braille Institute launch; the upstream repository README does not list scripts). Google Fonts lists its subsets as `latin`, `latin-ext` and `menu` only (official: <https://github.com/google/fonts/blob/main/ofl/atkinsonhyperlegiblenext/METADATA.pb>), so the Google build has no Cyrillic. Whether the foundry's own build has Cyrillic is unverified. The v2.001 files in this pack have only 392 glyphs (Mono: 379), so their missing Latin Extended-A letters may be an artefact of the cut-down build. verified (local) for the glyph counts.

## 3. Recommended shortlist (16 files)

All are OFL except where marked. Sizes are the files as found in the pack; fetch from upstream before shipping.

| Group | File | Weights | KB | Licence | Why legible | Gaps |
| --- | --- | --- | --- | --- | --- | --- |
| Clean (body), default | Atkinson Hyperlegible Next | 400, 700 | 46 + 45 | OFL | Designed for low vision. Distinct I/l/1, slashed 0, open apertures (unverified by measurement). Smallest good body face | No Cyrillic, no ⌘, 35 Latin Ext-A letters missing in the pack's build (corrected in verification, was 37) |
| Clean (body) | Roboto | 400, 700 | 503 + 143 | 400 here is Apache-2.0 v2.001; 700 is OFL v3.009 | Owner's request. Tall x-height, tabular digits, full Cyrillic, very familiar | Weak I/l. The two files are different versions: take both from upstream v3 (OFL, about 146 KB each) |
| Clean (body), Cyrillic and ⌘ | Source Sans 3 | 400, 700 | 229 + 229 | OFL | Tailed l, tabular digits, Cyrillic, and the only body font with ⌘ (U+2318), for the Mac copy hint | Larger files |
| Condensed (numbers on bars) | Roboto Condensed | 400, 700 | 110 + 110 | Apache-2.0 in these v3.008 files (their nameID 14 names only Apache); ship whatever licence the fetched file's own name table names | The closest legal stand-in for Expressway and Arial Narrow: x/cap 0.743, width 0.441, tabular digits, Cyrillic | Weak I/l, which matters less for numbers |
| Mono (timers, gold, IDs) | Atkinson Hyperlegible Mono | 400, 700 | 32 + 32 | OFL | Slashed 0, distinct I/l/1, tiny files, same family as the body default | No Cyrillic |
| Futuristic | Exo 2 | 400, 700 | 140 + 141 | OFL | Geometric sci-fi face with a normal x-height and tailed l; reads as body text | Proportional digits |
| Futuristic (headings, numbers) | Oxanium | 700 | 28 | OFL | Squared sci-fi look, tabular digits, tailed l, tiny | No Cyrillic, 43 Latin Ext-A letters missing |
| Fantasy (titles, short body) | Marcellus | 400 | 42 | OFL | Flared, Trajan-like serif with a real lower case; legible at 12 to 14 px (unverified in game) | No Cyrillic, one weight |
| Fantasy (headers only) | Cinzel | 700 | 45 | OFL | Carved Roman capitals, close in feel to Morpheus; very clear in capitals | Small caps only, so headers only. No Cyrillic |
| Fantasy (book text) | Alegreya | 400 | 158 | OFL | Calligraphic book serif with full Cyrillic. The one fantasy-flavoured face fit for long text (quest text, tooltips) | Busier at 10 px (unverified) |

**Total: 2,082,964 bytes (1.99 MiB).** measured. If Roboto Regular is replaced with the upstream v3 build, the total is about 1.6 MiB (estimate from the v3 Bold file's 143 KB). Both totals use the pack's cut-down Atkinson files (about 155 KB for the four), so the upstream total will be higher by an unverified amount.

Optional alternates, if the owner wants more choice:

| File | When | KB | Licence |
| --- | --- | --- | --- |
| JetBrains Mono 400 | A mono with Cyrillic and ⌘ | 110 | OFL |
| IBM Plex Sans Condensed 400/600 | A condensed face with strong I/l | 100 + 100 | OFL |
| PT Sans Narrow 700 | A narrower condensed face with Cyrillic | 296 | OFL |
| Lexend 400 | A reading-ease alternative to Atkinson | 69 | OFL |
| Noto Sans 400 | Cyrillic and Greek with strong I/l | 543 | OFL |

### Coverage plan

- Register each VCL font with `CreateFontFamily(name, members)`. Use our font for `roman`; for `russian`, use our font if it has Cyrillic, otherwise a Cyrillic face from the set (Source Sans 3) or `FRIZQT___CYR.TTF` (Roboto was the first suggestion here; the owner dropped it, see below); for `korean`, `simplifiedchinese` and `traditionalchinese`, use Blizzard's files (`2002.TTF`, `ARKai_T.ttf`, `blei00d.TTF`). The API exists. It takes a name and a list of members, each with `alphabet` (a `FontAlphabet` value), `file`, `height` and `flags`. verified (Blizzard source), `FontDocumentation.lua` via `bun run api CreateFontFamily` and `bun run api CreateFontFamilyMemberInfo`. How it behaves when called from AddOn code, and whether it falls back per glyph or per locale, is unverified: this needs a probe.
- ⌘: only Source Sans 3 and JetBrains Mono have it. Whether Friz Quadrata has it is unverified (the owner's `/run print` test in the work log will tell). For the "Press ⌘ + C" hint, either use Source Sans 3 for that string or draw ⌘ as an inline texture (`|T...|t`). Glyph rendering in game is unverified.

## Rejected (redistributable, but not chosen)

| Font(s) | Reason |
| --- | --- |
| Oswald, Barlow Condensed and Semi Condensed, Rajdhani, Teko, Bebas Neue, Big Shoulders, League Gothic, Anton, Antonio, Fjalla One, Staatliches | I and l identical or near-identical bars; display faces. Many are capitals-only or very narrow (Teko 0.33, League Gothic 0.29) |
| Saira Semi Condensed, Titillium Web, Chakra Petch, Archivo Narrow, Encode Sans Condensed, Aldrich | l only 14 to 68 units per 1000 em taller than I: ambiguous at 10 to 12 px (corrected in verification, was 14 to 55; Encode is 68 and Aldrich 20 once scaled to 1000 units) |
| Open Sans, Lato | Plain-bar I and l. Lato misses most of Latin Extended-A. Roboto covers the same role |
| Orbitron, Audiowide, Russo One, Electrolize, Quantico, Share Tech | Very wide (Orbitron and Audiowide about 0.63), or gaps in Latin-1 or Latin Extended-A. Better kept as headings than offered as UI fonts |
| Nunito, Quicksand, Comfortaa, Varela Round | Rounded and friendly but weaker at small sizes. Comfortaa's 0 is 0.59 of O, close to o |
| Fira Sans (and Condensed), Noto Sans, Ubuntu | Good but large (250 to 560 KB each). Source Sans 3 already covers the Cyrillic body role. Ubuntu uses its own licence |
| EB Garamond, Cormorant Garamond, Crimson Text, Spectral, IM Fell English | Book serifs with small x-heights (0.62 to 0.68); thin at UI sizes |
| Almendra, MedievalSharp, Metamorphous, Uncial Antiqua, New Rocker, Pirata One, Grenze (and Gotisch), Germania One, UnifrakturMaguntia, Metal Mania, Caesar | Decorative fantasy faces. Several have unusual metrics (MedievalSharp-400's OS/2 x-height reads 0.109 em, a broken table) or blackletter forms that hurt reading |
| Kalam, Patrick Hand, Bangers, Barriecito, Righteous, Alfa Slab One, Signika | Handwriting or display faces |
| Press Start 2P, VT323, Silkscreen | Pixel fonts. They only look right at exact multiples of their grid, which WoW's UI scale rarely gives (unverified in game) |
| HelpMe, ZeroCool (GGBotNet), Green Fuz | Decorative or grunge display faces. HelpMe covers only 21 of 96 Latin-1 characters |
| Andika Bold, Noto Sans Condensed Bold | Single weights, 643 and 617 KB |
| Duplicates in the pack: Audiowide (three files), Anton, Bebas, Almendra, Cinzel-Bold vs Cinzel-700, Comfortaa-Bold, NewRocker, PirataOne, UncialAntiqua, PTSansNarrow-Bold, Roboto Condensed Bold (2013, only 3 of 128 Latin Ext-A) | Older or duplicate builds of the same family |

## Revision after review (2026-12-18)

A licensing and platform review of this note and the media spec found three things to correct or tighten. verified (local) unless tagged.

- **Roboto Condensed's licence comes from the file, not the pack.** The v3.008 static files here name only Apache-2.0 (nameID 14), while the pack's `RobotoCondensed-OFL.txt` is OFL. The spec now takes each file's licence from its own name table and ships `LICENSE.txt` (plus any upstream `NOTICE`) when it says Apache.
- **Static files only, from the foundry.** Google Fonts' repository ships many of these families only as variable fonts. Cutting a static instance out of a variable font makes a Modified Version under the OFL, and Source Sans 3 ("Source") and Marcellus have Reserved Font Names. Pin only static TTFs that the foundry itself publishes; if a family has none, drop it and report. unverified (which families publish statics is checked when pinning)
- **Atkinson Hyperlegible Next, not the 2020 Atkinson Hyperlegible.** The older family uses a different Braille Institute licence. The Next v2.001 files here say OFL.
- **Two alternates move into the curated set:** IBM Plex Sans Condensed (strong I/l, tabular digits) for clear numbers, and JetBrains Mono (the only mono with Cyrillic and ⌘). Lexend joins as a reading-ease option if a static release exists.

## The owner's answers (2026-12-18)

The owner dropped every Roboto family: neither Roboto nor Roboto Condensed ships. IBM Plex Sans Condensed (measured above: strong I/l, tabular digits, no Cyrillic) replaces Roboto Condensed as the core condensed face, Bold in VaultComponentsLib and Regular in the media AddOn, which is named VaultUI Media (folder `VaultUI_Media`). The shortlist in section 3 is kept as the record of what was measured; the set that ships, its upstream sizes and its totals are in [the media spec](../plan/vcl-media.md), section 4.1.1. Upstream sizes there: IBM Plex Sans Condensed Bold 208,064 bytes and Regular 207,792 bytes. measured (HTTP `HEAD` on raw.githubusercontent.com, no download)

Later the same day the owner accepted ADR-0045 to ADR-0051 and answered the rest:

- **Fonts come only from the designer's or foundry's own repository.** Google Fonts' repository, `google/fonts`, is not an allowed source. So **Marcellus is dropped**: its static file exists only there (the foundry repository `googlefonts/marcellus` has sources only).
- **Alegreya is dropped:** no static file was found upstream; `google/fonts` has only the variable font, which ADR-0045 forbids us to instance.
- The fantasy faces left are **Cinzel Bold** alone, for headings. No fantasy face in the set suits body text or has Cyrillic.
- **Download approved** for the final 14 font files and their licence texts: in VaultComponentsLib, Atkinson Hyperlegible Next Regular and Bold, Atkinson Hyperlegible Mono Regular and IBM Plex Sans Condensed Bold (391,944 bytes); in VaultUI Media, Source Sans 3 Regular and Bold, Lexend Regular, IBM Plex Sans Condensed Regular, Atkinson Hyperlegible Mono Bold, JetBrains Mono Regular, Exo 2 Regular and Bold, Oxanium Bold and Cinzel Bold (1,937,988 bytes, under the 2 MiB budget by 159,164 bytes). Details in the spec, section 4.1.1.

## Open questions

- Does `CreateFontFamily` work from AddOn code, and does a missing glyph in the `roman` member fall back to another member? (Probe F6 in [research 18](18-fonts-and-a-font-manager.md).)
- How does each shortlisted font render at 10, 12 and 14 px with `OUTLINE` and with a shadow, compared with Friz Quadrata? (In-game smoke test.)
- How does WoW draw a missing glyph, such as ⌘ in Friz: a box, a blank, or nothing? (In-game test.)
- Does upstream Atkinson Hyperlegible Next now include Cyrillic? If it does, Source Sans 3 may not be needed as the Cyrillic fallback.
- Answered 2026-12-18: Roboto does not stay; Marcellus and Alegreya are dropped; fonts come only from the foundry's own repository (see "The owner's answers" above).
- Shipping third-party fonts needs an exception ADR under ADR-0021, with licence files beside the fonts and rows in `docs/THIRD-PARTY.md` (accepted by the owner on 2026-12-18 as [ADR-0045](../decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md)).

## Sources

- verified (local): `~/Downloads/ForeverForge_Fonts/Fonts/*` (name, OS/2, cmap, hmtx and glyf tables read by scratch scripts); `Fonts/Fonts.lua`, `Fonts/README.md`, `Fonts/ForeverForge_Fonts.toc`, `Changelog/*.md`, `licenses/*.txt`, `Fonts/*.txt`. Read to learn only; nothing copied.
- verified (local): [research 03](03-daylightui-study.md) §2.5 (DaylightUI bundles Expressway by default); `addons/VaultComponentsLib/Core/Media.lua` (VCL already reads LibSharedMedia).
- verified (Blizzard source): `.cache/wow-ui-source/Interface/AddOns/Blizzard_Fonts_Shared/Shared/GameFonts.xml` (default font globals per locale, ARIALN, MORPHEUS, skurri); `Shared/Fonts.xml` (five-alphabet font families); `bun run api CreateFontFamily` (`FontDocumentation.lua`).
- official: <https://typodermicfonts.com/license/> (Typodermic licence guide: free desktop EULA, no embedding in software or games, no sharing of the font file).
- community: <https://www.fontsquirrel.com/fonts/expressway> and <https://befonts.com/expressway-font.html> (Expressway desktop-only terms, from search results; the licence page returned 403); <https://www.fonthaus.com/fonts/Typodermic/Expressway/TPD50101> (paid app licence tiers, from search results).
- official: <https://github.com/googlefonts/atkinson-hyperlegible-next> (upstream, OFL; its `fonts/` folder has `otf`, `ttf`, `variable` and `webfonts`, and `fonts/ttf` holds 14 static styles including Regular and Bold; the README lists no scripts).
- official: <https://github.com/google/fonts/blob/main/ofl/atkinsonhyperlegiblenext/METADATA.pb> (Google Fonts subsets: latin, latin-ext, menu).
- community: press coverage of the Braille Institute launch, for example <https://lbbonline.com/news/applied-design-launches-atkinson-hyperlegible-next-typeface> (150+ languages, 4,464 characters per font).

## Verification

Fact-checked adversarially on 2026-12-18 against the pack in `~/Downloads/ForeverForge_Fonts` (read only), the Blizzard pin `28a0b34` (build 1.60.1.71427) and the web. Font tables were re-read with a fresh scratch TrueType reader, not the original scripts.

Confirmed:

- 296 font files (293 `.ttf`, 3 `.otf`) and 15 other files in `Fonts/`; `Fonts.lua` registers 125 files in the 8 categories named, all present, all with a `licenses/` file; 75 licence files, two of them the Ubuntu Font Licence. The `.toc` licence line. verified (local)
- The 150 / 4 / 3 / 1 split of the 158 shippable files, file by file, and the 11 proprietary files. Expressway's name table (Version 2.100, vendor `TYPO`, `fsType` 0, "Do not distribute"). verified (local)
- Every number in the measurements table for the shortlisted fonts and the alternates: x/cap, lower-case width, the I/l/1 point counts and height gaps, 0/O ratios, tabular digits, Latin-1, Latin Extended-A, Cyrillic, ⌘ and file sizes. The 16-file total of 2,082,964 bytes (1.99 MiB) and the 1.6 MiB estimate. Teko 0.33, League Gothic 0.29, Orbitron and Audiowide about 0.63, Comfortaa's 0 at 0.59 of O, MedievalSharp-400's 0.109 em x-height, HelpMe's 21 of 96, Andika Bold 643 KB, Noto Sans Condensed Bold 617 KB, the 2013 Roboto Condensed Bold's 3 of 128, Lato's 24 of 128, the book serifs' x/cap 0.62 to 0.68. measured
- `STANDARD_TEXT_FONT` and the other globals per locale (`Shared/GameFonts.xml` lines 4 to 23), `skurri.ttf` at line 506, Morpheus for `Fancy12Font` to `Fancy48Font`, `CreateFontFamily` in `FontDocumentation.lua`. verified (Blizzard source)
- Typodermic's licence page: no embedding in software, apps or games; no giving the file to others; no converting or subsetting; games need custom handling. official
- DaylightUI bundles Expressway by default (research 03 §2.5); `Core/Media.lua` wraps LibSharedMedia. verified (local)

Corrected:

- Personal-only and unclear counts: 23 and 104, not 25 and 102 (914Solid and Love Craft added; Midorima, ParryHotter, Runy and baskethammer moved to unclear). The 138 that may not ship is unchanged.
- The `.txt` files beside the fonts include `Bangers_OFL.txt`, and Bangers' OFL text is there, not in `licenses/`.
- Atkinson Hyperlegible Next misses 35 Latin Extended-A letters, not 37.
- Blizzard: 200 font families, not 189; the number fonts live mostly in `Mainline/` files; there is no `Number14Font` or `Number17Font`; Arial Narrow edit boxes are the glue screens' `EditBoxFont_*`.
- `CreateFontFamily` members are typed (`alphabet`, `file`, `height`, `flags`), not plain strings.
- Which I/l pairs are the same height, the "14 to 55 units" range (now 14 to 68 per 1000 em), and the missing-character lists for Orbitron, Quantico and Electrolize.
- Typodermic: "means a paid licence" overstated it; the page says to ask first and not to assume a deal is available.
- New finding: the pack's Atkinson Next and Mono files are cut-down builds (392 and 379 glyphs, against 4,464 characters claimed upstream). Sizes and gaps measured on them may not hold for the upstream files.

Still unverified:

- Upstream file sizes of Atkinson Hyperlegible Next and Mono, and whether the foundry build has Cyrillic or full Latin Extended-A (the Google Fonts build has no Cyrillic). This needs the pinned upstream file, which was not downloaded.
- Which other families publish static TTFs upstream. Atkinson Hyperlegible Next does (`fonts/ttf`); the rest are not checked.
- Everything in game: `CreateFontFamily` from AddOn code, fallback per glyph, missing-glyph drawing, rendering at 10 to 14 px, Friz Quadrata's metrics and ⌘.
- The older Typodermic EULA PDFs (not fetched).
