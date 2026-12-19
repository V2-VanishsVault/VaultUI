# ADR-0024: MIT for everything, except the V2 palette data, which keeps its own license

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0007 (superseded by this ADR), ADR-0021, ADR-0023

## Context

ADR-0007 licensed the whole repository under MIT, copyright DreamScape Visionery, LLC.

ADR-0023 brings in the V2 Color Palette, © 2026 Vanish's Vault. V2 ships under its own license. Its README calls it the "Free Use License"; the license file itself is titled "Personal License for V2 Color Palette by Vanish's Vault". That license allows using the palette in products and changing it, but it forbids reselling the palette or derivatives of it. MIT would let anyone resell anything in the repository, the palette included.

## Decision

Everything in ADR-0007 stands, with one exception:

- **The V2 palette data keeps V2's license and copyright.** It is not MIT. The data is:
  - the copies of V2's token files and its HEX stylesheet in `tools/v2-palette/`;
  - the generated `addons/VaultComponentsLib/Palettes/V2/Palette.lua`, which holds V2's color values and role map.
- **Each of those two folders holds:**
  - V2's `LICENSE.md`, copied unchanged from the V2 Color Palette product;
  - a short `NOTICE.md`, which says the files in that folder are V2 Color Palette by Vanish's Vault, © 2026 Vanish's Vault, under that license rather than the repository's MIT license.
- **VaultComponentsLib's packaged zip** includes `Palettes/V2/LICENSE.md` and `NOTICE.md`.
- **The code that uses the palette stays MIT.** That covers the color conversion, the theme builder, the contrast rules and custom families.
- **`docs/THIRD-PARTY.md`** lists the palette with its license, next to LibStub.

## Consequences

- The repository has two licenses: MIT for code and docs, V2's license for one folder of data and its source copies. GitHub's license detection still reports MIT for the repository.
- Other authors may use VaultComponentsLib's palette in their AddOns, but may not resell it or derivatives of it.
- The two names for V2's license, "Free Use License" and "Personal License", are the owner's to reconcile. We ship the license file's text as it is.

## Alternatives considered

- **MIT for the palette too:** one license and simpler reuse, but anyone could copy the color values out and sell them.
- **Leave the palette out and ask players to install V2 themselves:** no such WoW AddOn exists, and it would contradict ADR-0021.
