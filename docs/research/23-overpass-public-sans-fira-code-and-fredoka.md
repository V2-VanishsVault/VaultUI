# Overpass, Public Sans, Fira Code and Fredoka: sources, binaries and coverage

Research note 23. Status: complete as desk research. Date: 2026-12-19. File facts were measured on this machine from the fetched files in `addons/` (pinned in `tools/fonts/fonts.json`). Upstream facts come from the one fetch the font tooling unit made on 2026-12-19 from the URLs the owner approved; no other page was fetched for this note. Nothing has been tried in the game yet (WoW: Forever build 1.60.1.71427).

Scope: the four families the owner asked for on 2026-12-19, where each one's files come from, and what the files cover. The decision is [ADR-0067](../decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md); the earlier font set is in [research 17](17-legible-font-set-and-licences.md) and [research 18](18-fonts-and-a-font-manager.md). Method: a small cmap and `OS/2` reader in a scratch script (not kept), cross-checked against the generated catalogs that `scripts/fonts.ts` writes.

## Summary

- **vanishs-vault uses Public Sans, not Open Sans.** The owner first named Open Sans, then chose Public Sans. Research 17 had already passed over Open Sans for UI text because its I and l are plain bars. verified (local: research 17's table; the owner's answer, 2026-12-19)
- **Each family has its own upstream repository with static TTFs, except Fira Code.** Fredoka, Overpass and Public Sans commit static TTFs under `fonts/ttf/`, so each is pinned as a raw URL at a commit. Fira Code's static TTFs ship only inside its release zip, so it needed a new pin type (`zipSha256`, `zipMember`). reported by the font tooling unit, 2026-12-19, not re-checked here
- **Fredoka's repository was renamed** from `hafontia/Fredoka-One` to `hafontia-zz/Fredoka-One`. The licence's copyright line still names the old address. verified (local: `OFL.txt` line 1)
- **Public Sans is Latin-only;** so is Fredoka. Overpass and Fira Code have every Russian letter. measured
- **All four are OFL-1.1 with no Reserved Font Name,** and every file has `fsType` 0 (installable embedding). Overpass is dual-licensed upstream (OFL-1.1 or LGPL-2.1); we take the OFL. measured; dual licence per the upstream README as reported by the tooling unit
- **Fira Code's ligatures probably will not show in game.** The files carry a `GSUB` table, but WoW's text engine is not known to apply OpenType ligatures. unverified

## 1. Sources

| Family | Repository | Pin | Files taken | Licence file |
| --- | --- | --- | --- | --- |
| Fredoka | `github.com/hafontia-zz/Fredoka-One` | commit `35c584ff23450c9bcdf8819706e12fcdeefe1712` | `fonts/ttf/Fredoka-Medium.ttf`, `Fredoka-SemiBold.ttf` | `OFL.txt` |
| Overpass | `github.com/RedHatOfficial/Overpass` | commit `c580d28bfab7f39013568e684a65eeb23eff588d` | `fonts/ttf/Overpass-Regular.ttf`, `Overpass-Bold.ttf` | `OFL.txt` |
| Public Sans | `github.com/uswds/public-sans` | commit `e40fcf567e44b4f5f08a658247663275fa1ad741` | `fonts/ttf/PublicSans-Regular.ttf`, `PublicSans-Bold.ttf` | `OFL.txt` |
| Fira Code | `github.com/tonsky/FiraCode` | release 6.2, `Fira_Code_v6.2.zip` (SHA-256 `0949915b…3e79`); licence at commit `eee6db993696aba61ff4eef03698e2987d79910c` | members `ttf/FiraCode-Regular.ttf`, `ttf/FiraCode-Bold.ttf` | `LICENSE` (no extension) |

Notes:

- **Fira Code's binaries.** The built fonts are published as release assets, not committed (reported by the tooling unit). The 6.2 zip holds static TTFs under `ttf/` and a variable font, `variable_ttf/FiraCode-VF.ttf`, which we do not take (ADR-0045 forbids variable fonts). The two members, extracted by our own reader and by the system `unzip`, give the same SHA-256 values as the pins. verified (local, by the review unit); the layout of the zip beyond those paths was not examined
- **Fira Code's licence commit.** `eee6db99…` is recorded as the commit the 6.2 tag points at. That was not confirmed against the tag, because confirming it needs another fetch. Its `LICENSE` is the standard Fira Code OFL text, 4,389 bytes. unverified (the tag link)
- **A release asset is not pinned to a commit.** Only `zipSha256` pins it: if upstream re-uploads the asset, `fonts:fetch` fails rather than accepting a different file. verified (local: `scripts/fonts.ts`, its tests)
- **Fredoka's weights.** The owner approved Medium (`usWeightClass` 500) and SemiBold (600). They fill VCL's 400 and 700 slots. measured
- **Not Google Fonts.** Every file comes from the family's own repository or release, never `google/fonts` (ADR-0045). verified (local: `fonts.json`)

## 2. What the files cover (measured)

| File | Glyphs | Code points | Latin Ext-A (of 128) | Cyrillic А–я (of 64) | Greek | Hebrew (of 27) | ⌘ | `OS/2` weight | x-height (em) | Bytes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Fredoka-Medium | 335 | 320 | 10 | 0 | 0 | 27 | no | 500 | 0.500 | 45,364 |
| Fredoka-SemiBold | 335 | 320 | 10 | 0 | 0 | 27 | no | 600 | 0.500 | 47,108 |
| Overpass-Regular | 1,351 | 1,182 | 128 | 64 | 4 | 0 | yes | 400 | 0.511 | 210,416 |
| Overpass-Bold | 1,351 | 1,182 | 128 | 64 | 4 | 0 | yes | 700 | 0.511 | 215,496 |
| PublicSans-Regular | 648 | 565 | 124 | 0 | 1 | 0 | no | 400 | 0.517 | 84,836 |
| PublicSans-Bold | 648 | 565 | 124 | 0 | 1 | 0 | no | 700 | 0.517 | 84,744 |
| FiraCode-Regular | 2,030 | 1,586 | 127 | 64 | 56 | 0 | yes | 400 | 0.540 | 289,624 |
| FiraCode-Bold | 2,030 | 1,586 | 127 | 64 | 56 | 0 | yes | 700 | 0.545 | 319,368 |

- **Western clients are covered by all four.** Fredoka and Public Sans have all of U+00C0 to U+00FF plus Œ, œ, Ÿ, the curly quotes, the ellipsis and €. Fredoka's thin Latin Extended-A (10 letters) does not matter for WoW: Forever's Western locales. measured
- **Language masks follow:** Fredoka and Public Sans 128 (Western), Overpass and Fira Code 130 (Western + ruRU). measured; matches the catalogs
- **Scale** (Atkinson Hyperlegible Next's x-height 0.496 over the family's, clamped to 0.9 to 1.1): Fredoka 0.992, Overpass 0.971, Public Sans 0.959, Fira Code 0.919. measured; matches the catalogs
- **Tabular digits:** Fira Code only. measured (catalog)
- **No variable fonts:** none of the eight files has an `fvar` table. measured
- **Fredoka has Hebrew;** no WoW: Forever client uses it, so it does not change the mask. measured

## 3. Consequences for the set

- Fira Code keeps what JetBrains Mono gave: the media set's mono with Cyrillic and ⌘. It also adds tabular digits and a Bold.
- Overpass is a fourth Cyrillic body face in the media set, beside Source Sans 3 and Exo 2 (and IBM Plex Sans Condensed for numbers).
- Fredoka and Public Sans fall back to the game font on ruRU; no font we ship covers koKR, zhCN or zhTW.

## Open questions

- Is `eee6db99…` the 6.2 tag's commit? One `git ls-remote` of the tag would settle it.
- Do Fira Code's ligatures draw in game? Expected not (probe by showing `=> != ===` in a Fira Code FontString).
- How does Fredoka SemiBold look at heading sizes next to Atkinson body text, and does Public Sans tell I, l and 1 apart as well as Atkinson? Research 17's glyph measurements were not repeated for these families.
- Do the four families load through the normal warm-up path (ADR-0061) on first use? In-game only.

## Sources

- Fredoka: <https://github.com/hafontia-zz/Fredoka-One> (formerly `hafontia/Fredoka-One`)
- Overpass: <https://github.com/RedHatOfficial/Overpass>
- Public Sans: <https://github.com/uswds/public-sans>
- Fira Code: <https://github.com/tonsky/FiraCode>, release 6.2 <https://github.com/tonsky/FiraCode/releases/tag/6.2>
- Local: `tools/fonts/fonts.json`, both `Fonts/Catalog.lua` files, the `NOTICE.md` and licence files beside each font, [research 17](17-legible-font-set-and-licences.md)
