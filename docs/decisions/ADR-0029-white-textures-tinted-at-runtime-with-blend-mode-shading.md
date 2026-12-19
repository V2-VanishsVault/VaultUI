# ADR-0029: Textures are white sources tinted at run time, with shading layered by blend mode

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent (reversible, low risk)
- **Related:** ADR-0013, ADR-0016, ADR-0021, ADR-0027, ADR-0030, ADR-0031, [research 03](../research/03-daylightui-study.md), [research 08](../research/08-wow-rendering-capabilities.md), [research 16](../research/16-textures-gradients-animation.md)

## Context

The owner said textures and animations are key, and asked how versatile textures can be. In DaylightUI they were restricted: to get a 3D look in a new color, the textures had to be redrawn with the shading baked in. Overlaying a shading texture at some opacity did not give the look.

WoW has no shaders and no CSS-style blend modes such as `overlay` or `screen` ([research 08](../research/08-wow-rendering-capabilities.md)). What it has ([research 16](../research/16-textures-gradients-animation.md)):

- `SetVertexColor` multiplies a texture's pixels by a color. A white texture becomes any color; a colored one can only get darker.
- `SetBlendMode` with `BLEND`, `ADD` and `MOD` in Blizzard's own code (`ALPHAKEY` and `DISABLE` exist in the schema too). `ADD` only lightens. `MOD` only darkens and probably ignores alpha.
- Mask textures, nine-slice margins, tiling, texture coordinates, rotation, desaturation and two-color `SetGradient`.
- Texture files must be TGA or BLP with power-of-two sides. A new file is only known to the game after a full client restart.

A baked 3D texture fixes one color and one light direction. Shading kept separate from color avoids that.

## Decision

We will draw every surface from white or grayscale source textures, tinted at run time, with shading added as separate layers.

- **White sources, strength in alpha.** Every texture is white. Its shape and strength are in the alpha channel. `SetVertexColor` (or `SetGradient`) gives it any color from the tokens. One set of files serves every theme, family and class color.
- **Shading is layers, not baked art.**
  - Light comes from highlight textures (gloss, bevel-highlight, soft-radial) drawn with `ADD` or with `BLEND` tinted white.
  - Shade comes from shade textures (bevel-shade, inner-shadow) drawn with `BLEND` tinted black, or with `MOD`. Their gray is `1 - 0.5 * alpha`, so they darken under `MOD` too, where alpha may be ignored.
  - There is no `overlay` blend. A 3D look is a highlight layer plus a shade layer over the fill.
- **Recipes declare the layers.** A part's `layers` list names each texture with its blend, tint, gradient, alpha (a number or an opacity token), slice margins, tiling, inset, texture coordinates, rotation, desaturation and draw layer. A later state's list replaces the whole list.
- **Masks round the corners.** `mask = true` (or a radius token or number) clips the fill and layers with a nine-sliced rounded mask. The rounded textures exist for each radius step (round-2 to round-16 and round-full); the painter picks the nearest one. Borders and rings are not masked yet, so a masked part with a border keeps square border corners.
- **Nine-slice** (`SetTextureSliceMargins`) keeps corners at their size on any frame size. Each sliced texture's margin is part of the generated manifest.
- **Our own generator.** `scripts/textures.ts` (Bun, no dependencies) writes the textures as uncompressed 32-bit TGA, power-of-two, with 4x4 supersampled edges, plus `Media/Textures/Manifest.lua`. The output is deterministic. `bun run check:textures` fails when the files are stale. The textures register with LSM through `VCL.Media` as "Vault ..." (ADR-0028).
- **Shadows from tokens.** A `shadow` field names a shadow token (ADR-0027), with any value overridden. It is drawn as four corners and four edges cut from the soft-shadow texture with `SetTexCoord`, sized from the blur and the offset, below the fill. On a small frame the corners shrink so they never overlap. A sizer frame of ours lays them out again on resize.
- **Animation helpers.** `VCL.Animate` plays Blizzard animation groups: Fade, Scale, Slide, Rotate, Color, Flipbook and Path.
  - Durations are the motion tokens; smoothing defaults to `OUT`.
  - Each region and key reuses one group, kept in a weak-keyed table of ours, never on the region.
  - **Reduced motion** jumps to the end state: a running group stops, a fade sets the alpha, a color sets the vertex color, passing effects are skipped. It is a run-time switch, `VCL.Animate.SetReducedMotion`; VaultUI will save the player's choice.
  - Play does nothing on a forbidden region, and nothing in combat on a protected frame or a texture whose frame is protected (ADR-0016).

## Consequences

- Any color, family, gradient or class color gets the same lit, bevelled look without new art. This answers the DaylightUI pain directly.
- 17 small TGA files plus the manifest (193,292 bytes in all) cover fills, gloss, bevels, inner shadow, glow, shadow, noise, stripes, the radial cone and the rounded corners.
- New shapes need a generator change and a full client restart before the game sees the files.
- A colored texture (a photo, an icon) can only be darkened by a tint, not recolored. That is a platform limit.
- Several facts are still unverified in game: whether `MOD` ignores alpha, whether nine-slice works on a mask texture, the on-screen size of sliced corners and the `VertexColor` animation type from Lua. Research 16 lists them; the in-game checklist tests them.

## Alternatives considered

- **Baked art per color and look (DaylightUI's way):** the problem the owner described. Every new color or light direction is new art.
- **Colored source textures:** a tint can only darken them, so they cannot follow the theme.
- **Hand-made art in an image editor:** not reproducible from tokens, and harder to keep in step with the radius and shadow scales.
- **One nine-sliced texture for the whole shadow:** the on-screen corner size of sliced textures is unverified, and it cannot shrink corners on small frames. The eight pieces are explicit.
- **BLP files:** need a converter we do not have. TGA loads directly.
