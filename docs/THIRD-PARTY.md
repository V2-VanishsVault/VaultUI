# Third-party code, data and assets

We use common community libraries instead of building our own, and everything else players run is our own work ([ADR-0092](decisions/ADR-0092-use-common-community-libraries.md), which superseded [ADR-0021](decisions/ADR-0021-build-our-own-unless-noted.md)); visual elements stay our own unless a common library offers more ([ADR-0093](decisions/ADR-0093-visual-elements-stay-our-own-unless-a-library-offers-more.md)). This page lists every exception and every file under a license other than the repository's MIT license. Add a row in the same change as the ADR that approves it.

## Noted exceptions (third-party code)

Third-party code sits in a `Libs/` folder, unmodified, with its license file beside it. Linters and formatters skip `Libs/`. Where upstream ships no license file, a `NOTICE.md` beside the code says what upstream states. LibSharedMedia ships the full LGPL-2.1 text as `LICENSE.txt` beside its notice; LibDataBroker's notice records that upstream states no license at all; LibDBIcon's notice records two license statements that disagree.

| What | Where | License | Approved by | Source |
| --- | --- | --- | --- | --- |
| LibStub | `addons/VaultComponentsLib/Libs/LibStub/` | Public domain (see `NOTICE.txt` beside it) | [ADR-0021](decisions/ADR-0021-build-our-own-unless-noted.md) | <https://www.wowace.com/projects/libstub> |
| CallbackHandler-1.0, minor 8 (Ace3 Development Team), unmodified | `addons/VaultComponentsLib/Libs/CallbackHandler-1.0/` | BSD-style (`LICENSE.txt` beside it) | [ADR-0028](decisions/ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md) | <https://www.wowace.com/projects/callbackhandler> |
| LibSharedMedia-3.0, 3.0-189, minor 12000005 (Elkano), unmodified | `addons/VaultComponentsLib/Libs/LibSharedMedia-3.0/` | LGPL-2.1, as stated in the file header. The full license text is `LICENSE.txt` beside it; `NOTICE.md` says where it came from | [ADR-0028](decisions/ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md) | <https://www.curseforge.com/wow/addons/libsharedmedia-3-0> |
| LibDataBroker-1.1, minor 4 (tekkub), unmodified | `addons/VaultUI/Libs/LibDataBroker-1.1/` | None stated upstream; embedded by owner decision (`NOTICE.md` beside it) | [ADR-0028](decisions/ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md) | <https://github.com/tekkub/libdatabroker-1-1> |
| LibDBIcon-1.0, v12.1.2, minor 57 (Funkeh; maintainer nebula169), unmodified: `LibDBIcon-1.0.lua` and `lib.xml` only | `addons/VaultUI/Libs/LibDBIcon-1.0/` | Disputed: the CurseForge and WowAce project pages say "Ace3 Style BSD"; the release's `.toc` says "All Rights Reserved"; no license file. The owner treats the BSD statement as the one that applies; a release check (`NOTICE.md` beside it) | [ADR-0091](decisions/ADR-0091-embed-libdbicon-for-the-minimap-button.md) | <https://www.curseforge.com/wow/addons/libdbicon-1-0> (file 9278071) |

## Fonts

Static TTF files from each family's own repository, unmodified, pinned in `tools/fonts/fonts.json`, with the licence and a `NOTICE.md` beside them. `bun run check:fonts` checks the licence files; this table must stay in step with them. One row per family and AddOn.

| What | Where | License | Approved by | Source |
| --- | --- | --- | --- | --- |
| Atkinson Hyperlegible Next (Regular, Bold) | `addons/VaultComponentsLib/Media/Fonts/AtkinsonHyperlegibleNext/` | OFL-1.1 (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/googlefonts/atkinson-hyperlegible-next> |
| Atkinson Hyperlegible Mono (Regular) | `addons/VaultComponentsLib/Media/Fonts/AtkinsonHyperlegibleMono/` | OFL-1.1 (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/googlefonts/atkinson-hyperlegible-next-mono> |
| IBM Plex Sans Condensed (Bold) | `addons/VaultComponentsLib/Media/Fonts/IBMPlexSansCondensed/` | OFL-1.1, Reserved Font Name "Plex" (`LICENSE.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/IBM/plex> |
| Fredoka (Medium, SemiBold) | `addons/VaultComponentsLib/Media/Fonts/Fredoka/` | OFL-1.1 (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md), [ADR-0067](decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) | <https://github.com/hafontia-zz/Fredoka-One> |
| Source Sans 3 (Regular, Bold) | `addons/VaultUI_Media/Fonts/SourceSans3/` | OFL-1.1, Reserved Font Name "Source" (`LICENSE.md` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/adobe-fonts/source-sans> |
| Lexend (Regular) | `addons/VaultUI_Media/Fonts/Lexend/` | OFL-1.1, Reserved Font Name "RevReading Lexend" (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/googlefonts/lexend> |
| Overpass (Regular, Bold) | `addons/VaultUI_Media/Fonts/Overpass/` | OFL-1.1 (`OFL.txt` beside it; upstream also offers LGPL-2.1, we ship under OFL-1.1) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md), [ADR-0067](decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) | <https://github.com/RedHatOfficial/Overpass> |
| Public Sans (Regular, Bold) | `addons/VaultUI_Media/Fonts/PublicSans/` | OFL-1.1 (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md), [ADR-0067](decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) | <https://github.com/uswds/public-sans> |
| IBM Plex Sans Condensed (Regular) | `addons/VaultUI_Media/Fonts/IBMPlexSansCondensed/` | OFL-1.1, Reserved Font Name "Plex" (`LICENSE.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/IBM/plex> |
| Atkinson Hyperlegible Mono (Bold) | `addons/VaultUI_Media/Fonts/AtkinsonHyperlegibleMono/` | OFL-1.1 (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/googlefonts/atkinson-hyperlegible-next-mono> |
| Fira Code (Regular, Bold; from the 6.2 release zip) | `addons/VaultUI_Media/Fonts/FiraCode/` | OFL-1.1 (`LICENSE` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md), [ADR-0067](decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) | <https://github.com/tonsky/FiraCode> |
| Exo 2 (Regular, Bold) | `addons/VaultUI_Media/Fonts/Exo2/` | OFL-1.1 (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/NDISCOVER/Exo-2.0> |
| Oxanium (Bold) | `addons/VaultUI_Media/Fonts/Oxanium/` | OFL-1.1 (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/sevmeyer/oxanium> |
| Cinzel (Bold) | `addons/VaultUI_Media/Fonts/Cinzel/` | OFL-1.1, Reserved Font Name "Cinzel Decorative" (`OFL.txt` beside it) | [ADR-0045](decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md) | <https://github.com/NDISCOVER/Cinzel> |

## Data under its own license

| What | Where | License | Decided by |
| --- | --- | --- | --- |
| V2 Color Palette: 572 colors and V2's light and dark theme roles, © 2026 Vanish's Vault | `addons/VaultComponentsLib/Palettes/V2/` (generated) and `tools/v2-palette/` (source copies and the HEX test fixture) | V2's own license, in `LICENSE.md` beside the data, with a `NOTICE.md`; not MIT | [ADR-0023](decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md), [ADR-0024](decisions/ADR-0024-v2-palette-data-keeps-its-own-license.md) |
| V2 gradient packs sampler: 668 of the 2,183 gradients, © Vanish's Vault | `addons/VaultComponentsLib/Palettes/V2/Gradients/` (generated) and `tools/v2-gradients/` (`picks.json`, `sampler.json` and the license copies) | Each pack's Standard Commercial License, in `LICENSE.<pack>.md` beside the data, with a `NOTICE.md`; not MIT | [ADR-0033](decisions/ADR-0033-ship-a-sampler-of-the-v2-gradient-packs.md), [ADR-0037](decisions/ADR-0037-keep-the-full-v2-gradient-packs-out-of-the-repository.md) |

The V2 palette and gradient packs are the owner's own products, so they are not exceptions to ADR-0021; they are listed here only because of their licenses.

## Assets

| What | Where | Origin |
| --- | --- | --- |
| Bug, glow ring and AddOn-list icon (PNG), buzz sound (OGG) | `addons/!LightningBug/Media/` | The owner's own `!BugVault` prototype, released here under the repository's MIT license |

Blizzard's UI source and API docs, used by `bun run api`, are downloaded into `.cache/` and never committed (ADR-0018).
