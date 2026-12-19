# ADR-0043: Themes add a `track` role for the off state of a Switch

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** Agent (reversible, low risk)
- **Related:** ADR-0023, ADR-0025, ADR-0039

## Context

Base's Switch painted its off track with `$muted`. That is the color of a muted card, so on a muted surface the track measured 1.00:1 and vanished. It was 1.19:1 on a card and 1.36:1 on the background (Base, dark). With VaultUI's amber accent in light mode, `$muted` against `$primary` measured 1.82:1, so on and off looked alike.

No V2 role works for every accent. Measured in all four combinations (Base azure and VaultUI amber, dark and light): `$border` drops Base dark on/off to 2.96:1 and amber light to 1.62:1. `$input` is a primary-family color, so on and off share a hue (1.78:1 to 2.45:1). Nothing reaches 3:1 against primary for both a light-ish accent (amber) and a dark-ish one (azure).

## Decision

- **We will add our own theme role `track`**, with `track-foreground` (the thumb), `track-hover` and `track-pressed`, to every mode of every `VCL.Theme()` result. V2 has no such role.
- **The track is a surface-family step between the background and the text, chosen per mode:**
  1. the step nearest muted where on and off differ by 3:1 (WCAG 2.1 SC 1.4.11, `Theme.NON_TEXT_RATIO`) in every state (track on primary, track-hover on primary-hover, track-pressed on primary-pressed) and that reaches 3:1 on background, card, popover and muted;
  2. else, of the steps where on and off reach 3:1, the one most visible on the surfaces;
  3. else the step that does best on the weaker of the two.
- **The thumb** starts at muted-foreground and moves like contrast rule 1 until it reaches 4.5:1 on the track. Hover and pressed come from the same state-fill rule as every other fill (ADR-0039), so they are opaque (ADR-0025).
- **The choice is not listed in `adjustments`:** V2 has no value for it to adjust.
- **Base's Switch** uses `$track`, `$track-foreground`, `$track-hover` and `$track-pressed` for its off state. Its checked states stay on `$primary*`.
- **The contract lists the four tokens** in `VCL.ThemeResult` and `VCL.Theme`, since contract 0.7.

| Style, mode | Track | On bg | On card / popover | On muted | On/off rest | Hover | Pressed |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Base dark | neutral-25 | 1.65 | 1.44 | 1.21 | 3.63 | 5.27 | 7.49 |
| Base light | neutral-70 | 1.97 | 2.09 | 1.74 | 3.01 | 5.86 | 8.05 |
| VaultUI (amber) dark | neutral-45 | 3.69 | 3.23 | 2.72 | 3.37 | 5.67 | 7.81 |
| VaultUI (amber) light | neutral-35 | 6.98 | 7.42 | 6.17 | 3.38 | 6.40 | 9.15 |

## Consequences

- On and off differ by at least 3:1 in every state for every V2 family as accent or surface.
- Telling on from off goes first. In Base dark, azure-65 against a neutral-10 background leaves little room, so the track is visible but faint there (1.21:1 to 1.65:1 on the surfaces).
- With royal, violet or purple as a dark-mode accent, the track stays at neutral-20: no step reaches 3:1 against those accents and shows more. It is still 1.00:1 on a muted surface there.
- Themes have four more roles. Pages and specs that count roles change with them (the VaultUI Palette page lists 16 roles and does not show `track` yet).
- Base's Slider still uses `$muted` for its track and has the same problem; it can move to `$track` in a later change.
- How the new track and thumb colors look needs an in-game check in both modes.

## Alternatives considered

- **Keep `$muted`:** vanishes on muted surfaces and fails on/off for amber in light mode.
- **`$border` or `$input`:** measured above; neither reaches 3:1 against primary for every accent, and `$input` shares primary's hue.
- **A border or ring around the off track:** the track is round and masked, and the box painter does not mask borders or rings, so they would show square.
- **A fixed step per mode:** works for V2's own families and fails for others; a theme can put any family in any slot (ADR-0023).
