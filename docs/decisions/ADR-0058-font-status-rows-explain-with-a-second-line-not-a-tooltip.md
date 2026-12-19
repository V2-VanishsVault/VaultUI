# ADR-0058: Font status rows explain themselves with a second line, not a tooltip

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19 ("Keep the muted second line, not a tooltip"), after an agent pointed out that the build differs from ADR-0054
- **Related:** [ADR-0054](ADR-0054-a-select-component-and-a-palette-swatch-picker.md) (this ADR amends its font-status sentence), ADR-0047, ADR-0052, [the build spec](../plan/select-and-swatch-picker.md) (sections 7.3 and 14)

## Context

ADR-0054 says that a row in the Fonts page's font list, when its font is not available, gives the reason in plain words, "each with a tooltip that explains". The build did something else. Each such row has a second, muted line under the reason, for example "Not loaded yet: quit and restart the game" over "The game finds new font files only when it starts." There is no tooltip. The build spec records the difference in section 14.

An accepted ADR is never rewritten, so the difference needed a decision.

## Decision

We will keep the second, muted line and add no tooltip.

- A font row that is not available shows the reason on its first line and the explanation on a second line, in the muted text color.
- The reasons come from `VCL.Fonts.Status(family)`, as ADR-0054 says.
- The rest of ADR-0054 stands.

## Consequences

- The explanation is always visible. The player doesn't have to find it by hovering, and it works the same with a mouse or a gamepad.
- Each status row is taller, so the list shows fewer rows at a time.
- No `GameTooltip` calls are needed for these rows.

## Alternatives considered

- **A tooltip, as ADR-0054 says.** It keeps rows short, but the player must hover each row to learn why a font is missing. The owner chose the visible line.
- **Both.** It says the same thing twice.
