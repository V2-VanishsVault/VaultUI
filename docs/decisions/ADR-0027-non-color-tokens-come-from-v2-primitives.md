# ADR-0027: Non-color tokens come from V2's primitives

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent (reversible, low risk), at the owner's request to "generate them"
- **Related:** ADR-0013, ADR-0023, ADR-0024, ADR-0025, [research 07](../research/07-tailwind-design-tokens.md), [research 08](../research/08-wow-rendering-capabilities.md)

## Context

ADR-0023 took VaultComponentsLib's colors from the V2 Color Palette. The other tokens (spacing, radius, type sizes, line spacing, durations, opacity, shadows) were still hand-picked numbers from the first scaffold. V2 ships primitives for all of these in its token files. The owner asked for the tokens to be generated from them.

V2's primitives are written for the web. They use `rem`, `px` and milliseconds, a fluid type scale that grows with the viewport width, CSS line heights and letter spacing. WoW has no rem, no root font size, no viewport and no letter spacing ([research 08](../research/08-wow-rendering-capabilities.md)). So each primitive needs a fixed rule to turn it into UI units (WoW's size unit).

## Decision

We will generate every non-color token from V2's primitives, with these rules.

- **Where the data lives.** `scripts/palette.ts` writes `addons/VaultComponentsLib/Palettes/V2/Primitives.lua` from `tools/v2-palette/`, next to `Palette.lua`. `Core/Tokens.lua` turns those values into UI units when `Tokens.Defaults()` runs.
- **One rem is 12 UI units.** `V2.remUnits = 12`, WoW's standard body text size, in place of the browser's 16 px. It is one constant: changing it rescales every derived size. A CSS `px` is 1/16 rem, so it scales too. Results round to whole UI units, half a unit up.
- **Type scale.** V2's scale is fluid. We use its minimum end, because there is no viewport to grow with: `size(step) = remUnits * baseMin * scaleMin ^ step`, with base 1 rem and ratio 1.2. The steps keep V2's Tailwind names: xs 8, sm 10, base 12, lg 14, xl 17, 2xl 21, 3xl 25, 4xl 30.
- **Line height.** `FontString:SetSpacing` takes the extra UI units between lines, not a line height. So `lineHeight[name] = round(size * (lineHeight - 1))` from V2's line height for that step. `Paint.ApplyText` always sets the spacing, with 0 as the fallback.
- **Letter spacing** has no WoW equivalent. V2's values stay in `Primitives.lua`, unused.
- **Radius** follows shadcn/ui's rule from one base radius `r`. Ours is V2's `layout.radius` (0.625 rem, 7.5 units): `sm = r - 4`, `md = r - 2`, `lg = r`, `xl = r + 4`, rounded, plus `none = 0` and `full = 9999`. That gives none 0, sm 4, md 6, lg 8, xl 12. The names stay fixed, so each step can have its own rounded-corner texture (ADR-0029).
- **Spacing** uses V2's step keys (Tailwind's names) plus `"0"`: keys 0, 1, 2, 3, 4, 6, 8, 12, 16 give 0, 3, 6, 9, 12, 18, 24, 36, 48 units.
- **Motion.** V2's motion names replace our old `fast`, `normal` and `slow`: `instant` 0 (ours), `fast` 0.12 s, `standard` 0.2 s, `emphasis` 0.32 s.
- **Opacity.** `disabled` 0.5, `muted` 0.72, `overlay` 0.88.
- **Shadows.** V2's elevations: `surface` (offset Y 3, blur 9, alpha 0.18) and `floating` (offset Y 6, blur 18, spread -3, alpha 0.24). The color is V2's OKLCH value through `Color.FromOKLCH`. ADR-0029 says how they are drawn.
- **Ours, not V2's:** `size` (control heights) and `borderWidth`. V2 has nothing like them.
- **Button labels sit one type step above shadcn/ui's.** WoW's text at 10 or 12 units reads smaller than the same CSS size in a browser. So the Base Button uses `base` (12) for its default size, `sm` (10) for small and `lg` (14) for large. Padding: default `4` (12 units), small `3` (9), large `6` (18). This needs an in-game look before it is final.
- **`palette.ts` validates the input.** Lua keywords are quoted as keys. Tailwind's fractional and `px` spacing names are accepted. `remRoot`, the base and the scale must be positive. Spacing and motion values must not be negative.
- **License.** `Primitives.lua` holds V2's data, so it keeps V2's license and copyright, like `Palette.lua`. This extends ADR-0024 to that file. The code in `Tokens.lua` that converts the values stays MIT.

### A correction to ADR-0025's context

ADR-0025's context says `secondary/80` over the background measured 3.26:1 in "V2's own dark theme". That figure belongs to the dark theme as adjusted by `VCL.Theme()` (strawberry-10 text on `secondary/80`). V2's own dark theme measures 6.15:1 for that pair. ADR-0025's decision does not change: see-through state fills are still unsafe over an unknown backdrop. ADR-0025 is not rewritten; this note is the correction.

## Consequences

- Tokens follow V2. A V2 update reaches the game through `bun run palette:sync` and `palette:build`, and `check:palette` fails when the generated file is stale.
- One constant, `remUnits`, scales the whole library. A later "UI size" setting could change it.
- The type scale is fixed at V2's smallest end. Large headings are smaller than on V2's widest web layouts.
- The Button label size is a guess until the owner sees it in game. The in-game checklist "Textures, gradients, class colors and libraries" asks for it.
- The old motion names `normal` and `slow` are gone. A style or plugin that names them must use `standard` or `emphasis`. The contract is still 0.x and no plugin uses them yet.

## Alternatives considered

- **Keep the hand-picked numbers:** they drift from V2 and the owner asked for generated tokens.
- **1 rem = 16 UI units, as in the browser:** WoW text at 16 units is large. Body text in Blizzard's UI is about 12.
- **The type scale's maximum end, or the middle:** there is no viewport width to pick a point on. The smallest end matches WoW's dense UI best.
- **Emulate letter spacing by placing each character:** costs one FontString per glyph and breaks text wrapping and secret text.
- **shadcn/ui's label sizes unchanged:** reads too small at WoW's text rendering, judged from the existing Lightning Bug window.
