# ADR-0042: Shadow colors follow the mode: V2's own in light mode, the mode's `$shadow` in dark mode

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** Agent (reversible, low risk)
- **Related:** ADR-0013, ADR-0023, ADR-0025, ADR-0027 (amends its shadow color), ADR-0029

## Context

ADR-0027 took the shadow tokens from V2's elevations, color included: `surface` and `floating` are a dark blue (OKLCH 0.2 0.04 280) at 18% and 24%. `Paint.ShadowGeometry` drew a preset in that color in both modes and never read the mode's `$shadow` token (ADR-0023 keeps our own `shadow` token: black at 60% in dark mode, 20% in light mode).

That blue is close to the dark mode's background (neutral, about 0.079 in each sRGB channel), and bluer. Measured headlessly against that background, a shadow at full strength moves the blue channel by 3 to 4.5 of 255. It moves red and green by less than one, and it leaves the background's relative luminance where it was: 0.0071 before and after. In the game, shadows did not show in dark mode anywhere. The VaultUI window's Textures page put its shadow examples on a light backdrop in both modes to work around it.

## Decision

- **We will give every shadow preset a color token per mode.** `Core/Tokens.lua` adds one color token per V2 elevation, `shadow-<preset>` (`shadow-surface`, `shadow-floating`), to each mode's colors.
  - In **light mode**, it is V2's own color as `{ r, g, b, a }`, exactly as before (V2's OKLCH through `Color.FromOKLCH`, each channel clipped, V2's alpha).
  - In **dark mode**, it is `"$shadow"`, the mode's shadow color (black at 60% by default).
- **A shadow token's `color` is the reference `"$shadow-<preset>"`**, not a color. V2's geometry (offset, blur, spread) stays as ADR-0027 derives it.
- **Shadows follow `VCL.SetMode` live.** Mode colors are tokens, so the mode change's new token set repaints every shadow on the next frame, with nothing special in the painter.
- **Styles can tune either mode.** A style's `color.shadow` changes every dark preset. A style's `color["shadow-surface"]` changes one preset: set in `tokens`, in both modes; set in `modes.light` or `modes.dark`, in that mode only. A shadow spec's own `color` still wins over both.
- **The contract says so** (since contract 0.7): `VCL.ShadowToken.color` is a `VCL.ColorRef`, and `VCL.Tokens.color` lists the `shadow-<preset>` tokens.
- **The Textures page drops its light backdrop.** Its shadow examples stand on a stage painted with the mode's own `$background`, so they look as they do anywhere else in that mode.

Measured headlessly against each mode's background, at the box's bottom edge (where a shadow is strongest outside the box) and at full texture strength:

| Mode, preset | Before | After |
| --- | --- | --- |
| Dark, surface | 2.8 of 255 at the edge, 3.4 at full; luminance 0.0071 to 0.0071 | 10.6 at the edge, 12.6 at full; luminance 0.0071 to 0.0030 |
| Dark, floating | 3.1 at the edge, 4.5 at full; luminance unchanged | 8.7 at the edge, 12.6 at full; luminance 0.0071 to 0.0036 |
| Light, surface | 34.7 at the edge, 41.3 at full | the same |
| Light, floating | 38.1 at the edge, 55.0 at full | the same |

## Consequences

- Shadows show in dark mode: a full shadow takes more than half of the dark background's luminance. Light mode does not change.
- In dark mode both presets use one color. They still differ by V2's geometry (floating reaches 18 units and sits 6 down; surface 9 and 3).
- Code that read a shadow token's `color` as `{ r, g, b, a }` must resolve it with `VCL.Color.Resolve(color, tokens)` instead. The contract is still 0.x, and nothing outside the library reads it.
- `shadow-<preset>` tokens are made for the elevations V2 has when the library loads. A preset added later has no color token, so it draws nothing until a style sets `shadow-<name>` or the spec gives a `color`.
- Black at 60% is a guess at what reads well in the game. The in-game look should confirm it on the window, popovers and the Textures page in dark mode.

## Alternatives considered

- **Use `$shadow` in both modes:** changes light mode, where V2's blue already reads well and is V2's design.
- **Keep V2's blue and raise its alpha in dark mode:** a blue that is lighter in blue than the background tints it blue before it darkens it; black darkens without a tint.
- **Keep V2's ratio between the presets in dark mode (surface lighter than floating):** two more numbers to tune for a difference the geometry already shows; a style can still set `shadow-surface` on its own.
- **Choose the color in `Paint.ShadowGeometry` from the current mode:** a token set does not record its mode, so the painter cannot know which mode it paints for, and styles could not tune it.
- **Keep the light backdrop on the Textures page:** it showed shadows on a surface that dark mode never has, and hid how they look in real use.
