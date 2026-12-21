# ADR-0067: Overpass, Public Sans, Fira Code and Fredoka join the font sets; JetBrains Mono leaves; Fredoka SemiBold for VaultUI's headings

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Owner (the families, Public Sans over Open Sans, Fredoka in the core set, the budget raise, Fira Code 6.2 from the release zip), agent (the details; reversible)
- **Related:** [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0045](ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) (amended), [ADR-0046](ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md) (amended), [ADR-0047](ADR-0047-a-font-manager-page-with-reload-based-disable-and-typed-import.md), [ADR-0048](ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md) (amended), [ADR-0051](ADR-0051-sources-policy-rows-for-the-media-references.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md), [research 17](../research/17-legible-font-set-and-licences.md), [research 23](../research/23-overpass-public-sans-fira-code-and-fredoka.md), [the media spec](../plan/vcl-media.md) (sections 4.1, 4.1.1, 4.6, 4.7, 5.1 and 14.7)

## Context

On 2026-12-19 the owner wrote:

> Add this font to our library. It is OFL. <https://github.com/RedHatOfficial/Overpass>. Remove the Jetbrains Mono font and replace it with FiraCode Mono. Let's also add the fonts I use on vanishs-vault. Open Sans and Fredoka. Use Fredoka for Headings

Where things stood (ADR-0046, spec section 4.1.1):

- **Core set, in VaultComponentsLib (VCL):** 4 files from 3 families, 391,944 bytes against a 400 KiB budget (409,600 bytes), 17,656 bytes spare. ADR-0046's closing answers and spec section 13.4 item 6 said that any further core font needs a new budget decision.
- **Curated set, in VaultUI Media:** 10 files from 8 families, 1,937,988 bytes against a 2 MiB budget (2,097,152 bytes), 159,164 bytes spare. JetBrains Mono Regular was the set's only mono with Cyrillic and ⌘.
- **VaultUI's headings** drew in the game font: `fontDisplay` defaulted to `"game"` (ADR-0046, "Default text font").

The agent checked the request against the sources and found:

- **vanishs-vault uses Public Sans, not Open Sans.** Research 17 had already passed over Open Sans for UI text, because its I and l are plain bars. The owner chose Public Sans.
- **None of the four families fits the old budgets with Regular and Bold.** The core set had 17,656 bytes left, and Fredoka's two files are 92,472 bytes. Overpass (425,912 bytes) and Fira Code (608,992 bytes) together pass the media budget's spare room many times over.
- **Fira Code's static TTFs are not committed in its repository.** They ship only inside the 6.2 release zip. Every pin so far was a raw file URL at a commit.
- **Fredoka's repository was renamed** from `hafontia/Fredoka-One` to `hafontia-zz/Fredoka-One`. Its licence still names the old address.

Research 23 has the details and the measurements.

## Decision

### 1. The four families and their sources

Every file is unmodified, static, OFL-1.1, and taken from the family's own repository (ADR-0045). Each was fetched once on 2026-12-19 from the URL the owner approved, then checked for its size and for the TrueType header before it was moved in. `tools/fonts/fonts.json` pins each one.

| Family (key) | Target | Files | Source and pin | Version | Bytes | Licence file |
| --- | --- | --- | --- | --- | --- | --- |
| Fredoka (`fredoka`) | Core (VCL) | `Fredoka-Medium.ttf` in the regular slot, `Fredoka-SemiBold.ttf` in the bold slot | `hafontia-zz/Fredoka-One`, commit `35c584ff23450c9bcdf8819706e12fcdeefe1712`, `fonts/ttf/` | Version 2.001 | 45,364 and 47,108 | `OFL.txt`, 4,388 |
| Overpass (`overpass`) | Media | Regular, Bold | `RedHatOfficial/Overpass`, commit `c580d28bfab7f39013568e684a65eeb23eff588d`, `fonts/ttf/` | Version 4.000 | 210,416 and 215,496 | `OFL.txt`, 4,392 |
| Public Sans (`public-sans`) | Media | Regular, Bold | `uswds/public-sans`, commit `e40fcf567e44b4f5f08a658247663275fa1ad741`, `fonts/ttf/` | Version 2.001 | 84,836 and 84,744 | `OFL.txt`, 4,390 |
| Fira Code (`fira-code`) | Media | Regular, Bold | `tonsky/FiraCode` release 6.2, `Fira_Code_v6.2.zip`, members `ttf/FiraCode-Regular.ttf` and `ttf/FiraCode-Bold.ttf`; licence at commit `eee6db993696aba61ff4eef03698e2987d79910c` | Version 6.002 | 289,624 and 319,368 | `LICENSE`, 4,389 |

- **The SHA-256 values:**
  - Fredoka Medium `024bec99…6916`, SemiBold `95839d50…12f9`.
  - Overpass Regular `bf107d7a…23aa`, Bold `623f1f42…d4af`.
  - Public Sans Regular `b577e9bc…8379`, Bold `bddd96a0…63a6`.
  - Fira Code Regular `5992ab96…6117`, Bold `41f6554e…01be`. The zip itself is `0949915ba8eb24d89fd93d10a7ff623f42830d7c5ffc3ecbf960e4ecad3e3e79`.
  - `fonts.json` holds the full values; `bun run check:fonts` checks them.
- **LibSharedMedia names:** "Vault Fredoka", "Vault Fredoka SemiBold", "Vault Overpass", "Vault Overpass Bold", "Vault Public Sans", "Vault Public Sans Bold", "Vault Fira Code" and "Vault Fira Code Bold". They are public names (ADR-0046), frozen once released.
- **Groups:**
  - Fredoka is `clean` with `headingsOnly`. The Headings chooser offers it, and Body offers it only under "Show all".
  - Overpass and Public Sans are `clean`.
  - Fira Code is `mono`.
- **Fredoka's weights are slots.** The validator allows only 400 and 700. Medium (500) fills the regular slot and SemiBold (600) the bold slot: those are the two files the owner approved.
- **Overpass ships under OFL-1.1 only.** Upstream offers OFL-1.1 or LGPL-2.1, and we take the OFL, as ADR-0045 allows. Its `NOTICE.md` and `licenceNote` say so.
- **Fredoka's rename** is recorded in its `NOTICE.md` and `licenceNote`. The licence text is kept as upstream wrote it.
- **No Reserved Font Names.** None of the four licences names one, so ADR-0045's Reserved Font Name concern does not arise.
- **Fira Code's licence commit.** The pin records `eee6db99…` as the 6.2 tag's commit. Nobody has confirmed that against the tag, because confirming it needs another fetch. The `LICENSE` text is the standard Fira Code OFL text, 4,389 bytes.

### 2. JetBrains Mono leaves VaultUI Media

Its font file, licence, `NOTICE.md`, pin and catalog entry are removed, and its `docs/THIRD-PARTY.md` row is replaced by Fira Code's.

- **Its LSM name is not a breaking change.** "Vault JetBrains Mono" was never released: every AddOn is still at 0.0.0, and contract 0.8 is unreleased (ADR-0052). So removing the name does not go through the deprecation ledger (ADR-0034).
- **A saved choice carries over.** VaultUI's Style module reads a saved `jetbrains-mono` as `fira-code`, its replacement (`RENAMED_FAMILY` in `Modules/Style.lua`). A player who chose JetBrains Mono for Monospace keeps a mono with Cyrillic and ⌘.
- **A stale entry is harmless.** A `VaultComponentsLibDB.fonts.disabled["jetbrains-mono"]` entry names no family any more, and nothing reads it.

### 3. Budgets

This amends ADR-0046's core set and budget and the media font budget that ADR-0046 and ADR-0048 set.

| Target | Files | Families | Font bytes | Budget (font files only) | Spare |
| --- | --- | --- | --- | --- | --- |
| VCL (core) | 6 | 4 | 484,416 | **496 KiB = 507,904 bytes** (was 400 KiB) | 23,488 (95 % used) |
| VaultUI Media | 15 | 10 | 2,872,248 | **3 MiB = 3,145,728 bytes** (was 2 MiB) | 273,480 (91 % used) |
| Both | 21 | 12 (2 families span both) | 3,356,664 | | |

- **Where the budgets live.** `BUDGETS` in `scripts/fonts.ts` is the one place they are set. `bun run check:fonts` fails when a target is over.
- **Why 496 KiB.** The owner raised it to about 496 KiB to hold Fredoka's two files. Any further core font still needs its own budget decision.
- **Why 3 MiB.** It lets every new media family keep Regular and Bold. Without Bold, Overpass and Fira Code would fit 2 MiB only as Regular-only families.
- **The texture budgets do not change** (ADR-0048).

### 4. Release-zip pins in the font tooling

This amends ADR-0045's source and layout rules.

- **What counts as a source.** A file may come from a release archive that the family's own repository publishes, when no static TTF is committed in the repository. ADR-0045 already allowed "repository or release"; this says how such a file is pinned.
- **How a zip pin is written.** It has `url` set to the release asset (it must start with `<repository>/releases/download/` and end in `.zip`), `zipSha256` set to the archive's hash, and `zipMember` set to the font's relative `.ttf` path inside it. `sha256` stays the font file's own hash.
- **How it is fetched.** `fonts:fetch` checks the zip's hash, extracts the one member with our own reader (`unzipMember`: stored and deflated members only; zip64 and encrypted members are refused), then checks the member's hash and that it is not a variable font. On any mismatch it writes nothing.
- **What ships.** Nothing from the archive ships except the named members. No `.zip` is committed. Fira Code's variable font (`variable_ttf/FiraCode-VF.ttf`) is not taken.
- **What `pin` writes.** `pin` fills `zipSha256` and the member's `sha256`. `NOTICE.md` gains a "Release archive" line with the zip's URL, its SHA-256 and the member paths.
- **The licence file name.** `licenceFile` may also be `LICENSE`, with no extension, as Fira Code names it. Extracting a member byte for byte is not a modification under ADR-0045.

### 5. Fredoka SemiBold is VaultUI's default headings font

This amends ADR-0046's "`display` to `"game"`".

- **The default.** VaultUI's `fontDisplay` defaults to `"fredoka"`. VCL's own library default stays `"game"` for every token (ADR-0046 is unchanged there).
- **SemiBold, not Medium.** The `display` token resolves a family to its regular file, and Fredoka's regular slot is Medium. So `Style.FontTokens()` gives the `display` token the bold file's path when four things hold:
  - the family is `headingsOnly`;
  - it has both a regular and a bold file;
  - the two files differ;
  - the bold file is usable on this client.
- **What the path is.** It is `Interface\AddOns\VaultComponentsLib\Media\Fonts\Fredoka\Fredoka-SemiBold.ttf`. Cinzel has only a bold file, so it is unchanged. Every other value (`game`, `lsm:` names, other families) passes through as it was.
- **Only public functions.** It uses `VCL.Fonts.Families` and `VCL.Fonts.Path` only. No library contract changes.
- **The size trade-off.** A path draws at scale 1, not Fredoka's catalog scale of 0.992, so headings are about 0.8 % larger. A bold `display` resolution or a `displayBold` token in VCL would keep the scale. That would change the library contract, so it waits for its own decision.
- **"Game default" for headings.** A player who wants the game font for headings picks "Game default" on the Fonts page, and that choice is now saved. Before this change `"game"` was the default and so was never saved: a player who had chosen it on purpose now gets Fredoka.

### 6. Language masks and locale fallbacks

The masks are measured from each file's character map (spec section 4.3): Western (128), plus ruRU (2) when every Russian letter is present.

| Family | Cyrillic | Mask | ⌘ (U+2318) | Tabular digits | Scale |
| --- | --- | --- | --- | --- | --- |
| Fredoka | no | 128 | no | no | 0.992 |
| Overpass | yes (64 of 64) | 130 | yes | no | 0.971 |
| Public Sans | no (Latin only) | 128 | no | no | 0.959 |
| Fira Code | yes (64 of 64) | 130 | yes | yes | 0.919 (JetBrains Mono was 0.902) |

| Client | VaultUI headings | Body and mono choices from these families |
| --- | --- | --- |
| enUS, enGB, deDE, frFR, esES, esMX, itIT, ptBR | Fredoka SemiBold | All four (Fredoka only under "Show all" for Body) |
| ruRU | The game font: Fredoka has no Cyrillic, so LibSharedMedia refuses it. The Headings chooser shows Fredoka under "Not available" | Overpass and Fira Code |
| koKR, zhCN, zhTW | The game font | None: no font we ship has these alphabets |

- **Fredoka covers the Western clients.** It has all of Latin-1 plus Œ, œ, Ÿ, the curly quotes, the ellipsis and €, which is every letter the Western clients need. It has only 10 of the 128 Latin Extended-A letters, and no WoW: Forever locale needs more than that.
- **The Cyrillic mono.** Fira Code keeps what JetBrains Mono gave: a mono with Cyrillic and ⌘. Overpass is a second Cyrillic body face beside Source Sans 3 and Exo 2.

### 7. What only the game can show

- Fredoka SemiBold in every heading (page titles, sections, the navigation's group heading through GradientText), and how it looks at `xl` beside Atkinson body text.
- The four families loading and warming up, including a heading font given as a path.
- ⌘ drawing in Overpass and Fira Code.
- **Fira Code's ligatures are not expected to render.** The files carry a `GSUB` table, but WoW's text engine is not known to apply OpenType ligatures. Expect `=>` and `!=` as plain separate characters. This is unverified until seen in game.
- On a ruRU client: headings in the game font, and Overpass and Fira Code offered.
- A saved `jetbrains-mono` drawing Fira Code once VaultUI Media is installed.

## Consequences

- **What players get.** The core set gains a friendly headings face that every VCL user receives (92,472 bytes). VaultUI Media gains two clean faces and a mono with Cyrillic, ⌘ and tabular digits.
- **The download grows.** Every AddOn that depends on VCL now downloads 484,416 bytes of fonts (was 391,944). VaultUI Media grows from 1,937,988 to 2,872,248 bytes.
- **The core budget is nearly full again,** with 23,488 bytes spare.
- **Fetching costs more.** `bun run fonts:fetch` and `pin` now download a 2.4 MB zip for Fira Code. A release asset is not pinned to a commit; only `zipSha256` pins it. If upstream re-uploads the asset, fetch fails rather than accepting it.
- **VaultUI's look changes.** Headings change from Friz Quadrata to Fredoka for every player who had not saved a headings choice. This goes in the changelog.
- **Docs to update to match this ADR:** `tools/fonts/README.md`; the `CLAUDE.md` and `README.md` files of VaultComponentsLib, VaultUI and VaultUI Media; `docs/THIRD-PARTY.md` (cite this ADR in the four new rows); `docs/decisions/README.md` and `docs/WORKLOG.md`. The media spec and research 23 are updated in the same change as this ADR.

## Alternatives considered

- **Open Sans, as the owner first named it.** vanishs-vault does not use it. Research 17 found its I and l to be plain bars, so it is weak for UI text.
- **Fredoka in VaultUI Media.** This keeps the core budget at 400 KiB, but then VaultUI's default headings font would need an optional AddOn, and without it headings would fall back to the game font. The owner put it in the core set.
- **Regular-only Overpass and Fira Code, keeping 2 MiB.** This fits with no budget change, but there would be no bold for buttons and headings in those families. The owner raised the budget instead.
- **Fredoka Regular (400) and Bold (700).** These match the slots the validator expects, but the owner approved Medium and SemiBold, the heavier pair for headings. Taking them as slots needs no validator change. How they read at UI sizes is for the game to show.
- **Fira Code from another copy** (Google Fonts' repository, a package registry). This breaks the foundry-only rule (ADR-0045). The release zip is the foundry's own.
- **Keeping JetBrains Mono beside Fira Code.** The owner asked for Fira Code to replace it, and two Cyrillic monos would cost about 270 KB for little gain.
- **A `displayBold` token in VCL instead of a path in VaultUI.** This keeps the family scale, but it is a library contract change. The path works with today's public functions.
