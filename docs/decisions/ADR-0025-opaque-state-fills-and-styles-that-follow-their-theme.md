# ADR-0025: Themes add opaque hover and pressed fills, and styles can follow their theme

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent (reversible, low risk)
- **Related:** ADR-0013, ADR-0023

## Context

The review of ADR-0023's build found two ways the contrast rules could still be broken after `VCL.Theme` had checked them.

- **See-through state fills.** The Base Button recipe drew its hover and pressed states as the fill at partial alpha (`$primary/90`, `$secondary/80`). A see-through fill blends with whatever is behind it: the window, or the game world. In V2's own dark theme, `secondary/80` over the background measured 3.26:1 with its text, below the 4.5:1 that rule 1 promises.
- **Stale stored themes.** A style that stored a `VCL.Theme` result kept the colors it was built with. Re-registering a custom family under the same name (a player choosing a new accent hex) restyled widgets with colors whose contrast was never checked. One measured case fell to 4.40:1.

The review also showed that ADR-0023 names `bun run palette:sync --from <path>`. The built command takes two paths, because the token files and V2's built HEX stylesheet live in different folders.

## Decision

- **We will build hover and pressed fills into every theme, opaque.**
  - For each fill role (primary, secondary, tertiary, accent, destructive, error, success, warning, info), `VCL.Theme` adds `<role>-hover` one step further from the role's foreground, and `<role>-pressed` two steps further, ending at white or black.
  - Moving away from the text only raises the contrast, so every state keeps rule 1. If a step ever measured worse, the theme keeps the fill itself.
  - The Base Button recipe uses these tokens for its states. Recipes should not draw states as a fill at partial alpha.
- **We will let a style follow its theme.**
  - `VCL.RegisterStyle` accepts `theme = { <slot> = <family> }`. The style's colors, in both modes, are rebuilt with `VCL.Theme` whenever styles are invalidated, so the contrast rules always run against the live palette.
  - Registration checks the options; an unknown slot or family is an error there, not later.
  - A `VCL.Theme` result kept by the caller is a snapshot, and the contract says so.
  - VaultUI's style uses `theme` options for its accent and surface settings.
- **When rule 2 cannot be met,** `VCL.Theme` keeps the closest of the starting color and the candidates, so it never makes a color worse. The adjustment is listed with `passed = false` rather than raising an error. V2's own role map never reaches this case. The specs would catch it after a palette sync.
- **The sync command is** `bun run palette:sync --tokens <@v2/tokens folder> --product <built V2 product folder>`, not `--from` as ADR-0023 says. `--from` still works as another name for `--tokens`.
- VaultComponentsLib's contract is 0.2: `VCL.Palette`, `VCL.Theme`, `VCL.ThemeSlots`, `VCL.RegisterColorFamily`, the `theme` style option and the new color helpers.

## Consequences

- Button text stays at 4.5:1 or more in every state, mode and family, whatever is behind the button. A check over all 30 families in all 9 slots, both modes, passed 19,980 checks.
- A style that sets a fill token by hand should set its `-hover` and `-pressed` tokens too, or its states keep the old colors.
- If V2 ever adds roles named `*-hover` or `*-pressed`, they would collide with ours. A palette sync would show it in the generated role list.
- Themes are rebuilt on each style invalidation. `VCL.Theme` measured 0.14 ms per call in LuaJIT on the development machine. The game runs plain Lua 5.1, which is slower, so expect around a millisecond. A full reload calls it about three times.

## Alternatives considered

- **Keep alpha fills and check contrast at draw time:** the backdrop is unknown, often the game world, so there is nothing reliable to check against.
- **Raise an error when a family is re-registered under a style that uses it:** blocks the normal case, a player changing their accent.
- **Raise an error when rule 2 cannot be met:** turns a cosmetic shortfall into a broken style for the player. Listing it keeps the theme usable and visible to tests.
