# ADR-0039: Hover and pressed fills that look different on screen, a neutral Button, and no inherited text shadow

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** Agent (reversible, low risk), from the owner's in-game report
- **Related:** ADR-0013, ADR-0023, ADR-0025 (amended)

## Context

The owner's first in-game look at Lightning Bug's window with VaultComponentsLib buttons (2026-12-18) found three problems. Each was reproduced headlessly.

- **Three buttons were near-pure red and did not react to hover.** Close, Full / short and Session / all used Button's `secondary` variant. Button's variants follow V2's roles, and V2's `secondary` role is strawberry, a brand color, not shadcn's neutral gray. Strawberry 50 (the fill) and 55 (ADR-0025's hover, one step on) both lie outside the colors a screen can show. Once drawn in sRGB they are clipped to almost the same red: (0.95, 0, 0) and (1.00, 0.05, 0.05), an OKLab distance of 0.028. A visible hover such as azure 65 to 70 measures 0.052.
- **Every label looked muddy.** Session 9 gave the Button label the game's `GameFontHighlight` template so the client would accept its text. That template inherits `SystemFont_Shadow_Med1`, which draws a black shadow one pixel down and right. `Paint.ApplyText` set the font, size and color but never the shadow, so dark text on a light fill carried a black shadow. The test stubs ignored shadows, so no test saw it.
- **VaultComponentsLib had no neutral filled button.** `outline` and `ghost` have no fill: their text assumes the theme's own background behind them. Lightning Bug draws its own dark background in both modes, so in light mode their dark text would vanish. V2's own site names its gray button `outline-neutral`.

## Decision

- **Hover and pressed fills are picked by how different they look, not by a fixed number of steps.** This amends ADR-0025's "one step" and "two steps".
  - `VCL.Theme` walks away from the role's foreground, step by step. Hover is the nearest step whose OKLab distance from the fill, measured on the colors as drawn in sRGB, is at least 0.05. Pressed is the nearest step after hover at least 0.10 from the fill. If no step gets there, it takes the last one: white or black.
  - 0.05 is about one azure step, which reads clearly as a hover. Pressed is twice that.
  - Everything else in ADR-0025 holds: the fills are opaque, they only move away from the text, and the safety net keeps the fill itself if a step ever reads worse than 4.5:1.
  - `muted` joins the roles that get `-hover` and `-pressed` fills.
- **Button gains a `neutral` variant:** `bg = "$muted"`, `fg = "$foreground"`, with hover and pressed from `$muted-hover` and `$muted-pressed`. It is the filled gray button for everyday actions, next to a colored one. `secondary` keeps following V2's secondary role (strawberry by default), as V2's own components do.
- **`Paint.ApplyText` always sets the drop shadow.** There is none unless a text part asks for one with `textShadow = { color, x, y }` (color defaults to `$shadow`, offset to 1, -1). A font string that started from one of the game's font templates no longer keeps the template's shadow.
- **The test stubs model the client:** a font string made from a `GameFont*` template starts with that black shadow, and shadow color and offset can be read back.
- **Lightning Bug uses `neutral`** for Close, Full / short and Session / all. Copy stays `default` (the accent) and the delete and turn-off buttons stay `destructive`.
- **VaultComponentsLib's contract is 0.6:** the `neutral` variant and the `muted-hover` and `muted-pressed` tokens. Both are additions; nothing is removed or renamed.

## Consequences

- Strawberry's hover is now strawberry 65 instead of 55; light-mode azure's is azure 35 instead of 40. Some roles still take one step, where that already looks different enough.
- When even white or black is not far enough for pressed, pressed equals hover. Light mode's `muted` (neutral 90) reaches white for hover, so its pressed state looks the same as its hover. The text still reads at 4.5:1 or more.
- A style that sets a fill token by hand still needs to set its `-hover` and `-pressed` tokens (ADR-0025).
- The distance measure runs at theme build time, about 40 extra conversions per mode. It is not on any per-frame path.
- Headless specs pin the cases seen in game: strawberry's hover, a visible hover on every Lightning Bug button, and no shadow on any label.

## Alternatives considered

- **Keep one step and darken or lighten by a fixed amount outside the palette.** This was rejected: the state colors would leave V2's palette, and the contrast rules would have to run on colors that no token names.
- **Make `secondary` a neutral gray, as in shadcn.** This was rejected: V2, the owner's design system, defines secondary as a brand color, and V2's own components use it that way. A separate `neutral` name matches V2's `outline-neutral`.
- **Use `outline` in Lightning Bug.** This was rejected: it has no fill, and Lightning Bug's fixed dark background would hide its light-mode text.
- **Measure differences with WCAG luminance ratios.** This was rejected: saturated reds change hue and chroma more than luminance, and a luminance ratio rated strawberry's invisible hover (1.11) above amber's visible one (1.07).
