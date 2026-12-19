# ADR-0059: Link buttons use a readable tint of the primary color

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19 ("Keep readable tint"), choosing between the two options an agent laid out
- **Related:** [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md) (this ADR settles its link color), [the web-look spec](../plan/web-look.md) (section 5.1)

## Context

ADR-0057 makes VaultComponentsLib (VCL) look like the vanishs-vault website. On the site, a link-style button writes its text in the accent color, which is VCL's `$primary`.

Plain `$primary` is often too faint to read. Against the light page it falls below the 4.5:1 contrast rule for 13 of the 30 V2 families (gold 1.64:1, turquoise 1.52:1, amber 2.06:1). Against the dark page it falls just below for royal, violet and purple (about 4.1:1). The rule that every foreground reads 4.5:1 on its fill comes from VaultComponentsLib's `CLAUDE.md`.

The build used `$primary-tint-foreground` instead and left the choice to the owner (web-look spec, section 5.1).

## Decision

We will keep `$primary-tint-foreground` for the `link` variant's text and underline.

- The color is the primary moved toward the mode's foreground until it reads 4.5:1 on the primary's pressed tint.
- It is the same color ghost buttons use on hover, so the two stay alike.
- This applies to every family and both modes.

## Consequences

- Link buttons are readable for every family the player can pick.
- For V2's default azure, the color is close to the website's (dark `#6ca2f8` against `#5292f7`). For pale families such as gold or turquoise, links look darker or lighter than on the site.
- A test that checks the link variant's contrast for every family keeps this from slipping back.

## Alternatives considered

- **The site's exact color (`$primary`).** It matches the website, but players who choose gold, turquoise, amber and several other families would get links they can barely read.
- **The exact color only where it passes 4.5:1.** It matches the site more often, but the link color would follow two rules depending on the family, which is harder to predict and test.
