# ADR-0023: Colors come from the V2 Color Palette, and themes can be built from any family

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (V2 palette; accent and surface family plus custom colors for players); agent (the theme rules)
- **Related:** ADR-0013 (superseded by this ADR), ADR-0016, ADR-0021, ADR-0024, [research 07](../research/07-tailwind-design-tokens.md)

## Context

ADR-0013 gave VaultComponentsLib a palette with Tailwind's names and steps (`zinc-950`, `amber-400`), generated from our own lightness curve. VaultUI's style then hard-coded amber as its accent.

The owner wants styling for every color family ("color tree") in the **V2 Color Palette**, the owner's own design product, and our own solutions everywhere (ADR-0021).

About the V2 palette:

- **Source:** `@v2/tokens` (`packages/tokens/src/color/palette.tokens.json` in the owner's `vanishs-vault` monorepo).
- **Contents:** 30 families with 19 steps each, `05` (darkest) to `95` (lightest) in fives, plus `white` and `black`: 572 colors.
- **Format:** OKLCH is the definitive value. V2's own sRGB files clip each channel to the sRGB range (`toGamut({ method: "clip" })` in its `palette-formats.ts`).
- **Themes:** the same package defines light and dark themes (`semantic/theme-light.tokens.json` and `semantic/theme-dark.tokens.json`). They use shadcn's role names plus `tertiary`, `success`, `warning`, `info`, `error`, and `tint-*`, `syntax-*` and `chart-*` roles.

Measured at the time of writing, four text pairs in V2's own themes fall below WCAG AA's 4.5:1 for text:

| Pair | Light | Dark |
| --- | --- | --- |
| `secondary` / `secondary-foreground` | 4.39 | 4.39 |
| `destructive` / `destructive-foreground` (and `error`) | 4.24 | 3.15 |
| `info` / `info-foreground` | 3.26 | passes |

## Decision

Everything in ADR-0013 stands except its palette and semantic color tokens, which this ADR replaces.

**The palette is V2's, as data.**

- `tools/v2-palette/` holds copies of V2's palette and theme token files, and V2's HEX stylesheet as a test fixture.
- `bun run palette:build` generates `addons/VaultComponentsLib/Palettes/V2/Palette.lua` from them. `bun run check` fails when that file is stale.
- `bun run palette:sync --from <path to @v2/tokens>` refreshes the copies. It takes the path as an argument and hard-codes no path into the other repository.
- Lua converts OKLCH to sRGB at load the way V2 does, clipping each channel. Tests compare all 572 colors with V2's HEX file.
- A color reference is `<family>-<step>`: `azure-50`, `neutral-05`. Steps are always two digits, and the alpha suffix still works: `azure-50/80`.
- The Tailwind-named palette is removed.

**Semantic color tokens are V2's roles.**

- Every role in V2's themes becomes a token: `background`, `foreground`, `card`, `popover`, `primary`, `secondary`, `tertiary`, `muted`, `accent`, `destructive`, `error`, `success`, `warning`, `info`, each with its `-foreground`, plus `border`, `input`, `ring`, and the `tint-*`, `syntax-*` and `chart-*` roles.
- We keep our own `shadow` token.

**Themes are built from families.**

- `VCL.Theme(options)` returns the color tokens for both modes. The roles are grouped into slots:

  | Slot | Roles | V2 default |
  | --- | --- | --- |
  | `surface` | background, foreground, card, popover, muted, border, and their foregrounds | neutral |
  | `primary` | primary, primary-foreground, input, ring | azure |
  | `highlight` | accent, accent-foreground (hover and selection backgrounds) | purple |
  | `secondary`, `tertiary` | their role and its foreground | strawberry, purple |
  | `destructive` (and `error`), `success`, `warning`, `info` | their role and its foreground | crimson, forest, amber, sky |

- Each role keeps V2's step for its mode, and only the family changes. The `tint-*`, `syntax-*` and `chart-*` roles keep V2's families.

- Called with no options, `VCL.Theme()` returns V2's themes, after the contrast rules below. The Base style uses it.

**Contrast rules, enforced by `VCL.Theme` for every family:**

1. Every role and its `-foreground` reach 4.5:1. If V2's step fails, the foreground moves further from the fill within the same family: lighter text ends at `white`, darker text at `black`. If nothing on that side passes, it switches to the other side: steps `10`, then `05`, then `black`, or step `95`, then `white`. Either white or black always passes, so this always ends.
2. `foreground` and `muted-foreground` reach 4.5:1 on `background`, `card` and `popover`. The step moves away from the background until it does.
3. `ring` reaches 3:1 on `background`. It moves the same way.
4. The theme lists every adjustment it made, so tests and the owner can see where V2's own themes were changed.

**Custom colors.**

- `VCL.RegisterColorFamily(name, color)` takes a hex color or OKLCH values and builds a 19-step family shaped like V2's. Each step's lightness is V2's average for that step. Chroma follows V2's average chroma curve, scaled to the seed's chroma. The hue is the seed's.
- Steps outside sRGB lose chroma until they fit, keeping lightness and hue. A custom family works anywhere a V2 family does, the contrast rules included.

**What players get (VaultUI).**

- The VaultUI style is `VCL.Theme` with two player settings. **Accent** sets the `primary` and `highlight` slots. **Surface** sets the `surface` slot.
- Each takes any V2 family name or a hex color, which becomes a custom family.
- The defaults are amber and neutral. Until VaultUI's settings window exists (PLAN Phase 4), the settings are slash commands.

## Consequences

- All 30 families work as accent or surface, in both modes, and the tests prove the contrast rules for each one.
- The colors in game match V2's files exactly, within rounding.
- Color names change for anyone who learned Tailwind's. Step order is reversed too: V2's `05` is the darkest, while Tailwind's `50` is the lightest. The glossary records this.
- In game, some of V2's defaults differ from V2's own themes, wherever they fall below AA. The four failing pairs above are worth fixing upstream in `@v2/tokens`.
- The palette data carries V2's own license, not MIT (ADR-0024).

## Alternatives considered

- **Keep our Tailwind-shaped palette and add V2 beside it:** two palettes to learn and keep in step. The owner's system is V2.
- **Copy V2's themes exactly, with no contrast rules:** true to the source, but some button labels would be hard to read with WoW's small fonts, and other families would fare worse.
- **A family for every role, for players:** more control, many more settings. The library's API still allows it, for other authors.
