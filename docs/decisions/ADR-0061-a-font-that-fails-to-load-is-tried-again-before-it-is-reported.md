# ADR-0061: A font that fails to load is tried again before it is reported

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Agent (reversible, low risk), after the owner's in-game report and probe on 2026-12-19
- **Related:** ADR-0046, ADR-0054, ADR-0057, [research 22](../research/22-select-dropdowns.md) (Verification), [research 18](../research/18-fonts-and-a-font-manager.md)

## Context

VaultComponentsLib's painter sets every font with `SetFont` under `pcall` (contract 0.8). Until now, when the call raised an error or returned false, the painter set the game font, reported the path once per session through the error handler, and never tried the font again.

On 2026-12-19 the owner restarted the game and logged in. Lightning Bug then showed one report from VaultComponentsLib: Atkinson Hyperlegible Next Regular "could not load", from the first button painted during login. The file was valid and matched its pin, the dev link reached it, and the call's size and flags were valid. After login, the owner ran the same `SetFont` by hand and it returned `true true`. So the font is fine. Only the first load during login failed. Research 22's Verification section has the details.

The report was a false alarm, and the label it named kept the game font for the rest of the session.

## Decision

We will try a failed font again before we report it:

- When `SetFont` raises or returns false, the painter sets the game font, as before, and remembers the font string with the font, size and flags it wanted. The table has weak keys, so a font string that is thrown away is not kept.
- One timer chain tries every waiting font string again after 1, 2, 4 and 8 seconds (`RETRY_DELAYS` in `Core/Paint.lua`). A try that succeeds sets the font and forgets the font string. A try that fails sets the game font again.
- Only a font string whose fourth retry also fails is reported, once per path per session, with the same message as before.
- Painting the font string again replaces its waiting retry or, when the new font loads, forgets it, so a retry never overwrites a newer paint.
- A path that was already reported is not retried for other font strings: they get the game font at once, as before.
- Without `C_Timer`, the painter reports at once, as before.

Nothing in the contract changes: the rule is still "`SetFont` under `pcall`, the game font on failure, reported once".

## Consequences

- The false alarm at login goes away, and the label gets its font within seconds.
- A font that really fails is reported up to 15 seconds later than before, and its labels show the game font in the meantime, as before.
- The retry covers the painter only (`Paint.ApplyText`, which every component uses). The Select's per-option fonts already fall back without a report and are not retried. `VCL.Fonts.Validate` (the Fonts page's status) still tries once; research 22 lists that as an open question.
- We do not know why the client refuses a known font at login. If a slow login outlasts the retries, the report returns; then the delays can grow, or the retry can wait for `PLAYER_ENTERING_WORLD`.
- `tests/VaultComponentsLib/paint_spec.lua` covers the report after the last retry, a font that loads on a retry, a repaint while a retry waits, and a path already reported.

## Alternatives considered

- **Report at once, as before.** Lost: it raised a false alarm on every login where the first font load failed, and the label kept the game font all session.
- **Never report a failed font.** Lost: a missing or broken font file would fail quietly, and ADR-0045's fonts are pinned so a broken one should be noticed.
- **Retry once, on the next frame.** Lost: the failure happened during login, and the next frame may still be inside it. Four retries over 15 seconds cover a login without retrying forever.
- **Paint nothing until `PLAYER_ENTERING_WORLD`.** Lost: a large change to every component for one symptom, and it would not help a font that fails later for the same unknown reason.
