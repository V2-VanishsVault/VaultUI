# ADR-0041: Pills are two mask caps, not a sliced circle

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** Agent (reversible, low risk)
- **Related:** ADR-0029 (this ADR amends how it draws the "full" radius), [research 16](../research/16-textures-gradients-animation.md), [research 08](../research/08-wow-rendering-capabilities.md)

## Context

ADR-0029 clips a part with `mask = true` to rounded corners with one mask texture, nine-sliced with `SetTextureSliceMargins`. For the radius `full` it used `round-full`: a 64-texel circle sliced with 32-texel margins, meant to stretch into a pill.

The owner's first look in game: every Switch is an egg, an ellipse, not a pill. The Switch track is 36 x 20 (28 x 16 at size `sm`), so the 32-texel corners are bigger than half of either side. Either the client does not slice a mask texture, or it shrinks corners that do not fit on each axis on its own. Both give an ellipse. How sliced corners map to UI units, and what happens when they do not fit, is not documented (research 16 lists it as unverified), so no choice of margins is provably right.

Blizzard's own source shows what masks can do without slicing. `EncounterTimelineTrackView.lua` puts up to three small masks (`useAtlasSize`, a square with a cutout) on one long line texture, each at its own place. So one texture takes several masks, each clips, and a mask smaller than the texture leaves the rest of the texture alone. The same file notes that a mask's texture coordinates cannot be changed. Masks also take a wrap mode per axis (`SetTexture(file, wrapH, wrapV)`); almost every Blizzard mask asks for `CLAMPTOBLACKADDITIVE`, which only matters if a mask is read beyond its own rectangle.

## Decision

We will draw the radius `full` (9999 or more, `ns.Textures.FULL`) with two masks, the pill's caps, and never slice it:

- Four new mask textures from `scripts/textures.ts`: `pill-left` and `pill-right` (32 x 64), `pill-top` and `pill-bottom` (64 x 32). Each is half of a 64-texel disc. Its flat edge, the one that faces the pill's middle, is solid from end to end.
- On a frame at least as wide as it is tall, the painter anchors `pill-left` to the frame's left edge and `pill-right` to its right edge, each the frame's height tall and half of it wide. The wrap is `CLAMP` along the long side, so a cap clips nothing past its solid edge, and `CLAMPTOBLACKADDITIVE` across. A taller frame gets `pill-top` and `pill-bottom` the same way, half its width deep.
- Every texture the part masks (fill, layers, gradient pieces) takes both caps. Their overlap is a pill: exact for any size, and a circle when the frame is square (both caps meet in the middle). Gradient pieces, which can reach outside the frame, also take the frame's rectangle mask: three masks, as many as Blizzard's line uses.
- The caps follow the frame's size through the box's one sizer frame (`OnSizeChanged`), shared with the drop shadow.
- `ns.Textures.SwapMask` puts a mask or a mask group (a list with `vclGroup`) on a texture and takes the old one off; the box painter and the gradient canvas both use it.
- `round-full` stays as a plain disc with no slice margins. Smaller radii keep their sliced `round-<r>` textures (ADR-0029).

## Consequences

- Switch tracks, Slider tracks and ranges, and ScrollArea thumbs are pills; Switch and Slider thumbs are circles. No recipe changes.
- Four more textures, 32 KB: the set is 224,122 bytes of the 256 KB budget. `scripts/textures.test.ts` now checks the budget.
- Every masked texture of a `full` part carries two masks instead of one, and a part's frame gets a sizer frame (it already had one with a shadow).
- Verified from source: several masks on one texture; a mask smaller than the texture; masks take a wrap mode per axis; mask texture coordinates cannot be changed (so four files, not two mirrored). Needs a look in game: that the overlap is clean at the seam where the caps meet on a square thumb, and that `CLAMP` carries a cap's solid edge across the middle (if the client instead leaves the area outside a mask unclipped, the pill is still right inside the frame). The in-game checklist's pill and round-thumb rows cover both.
- Sliced corners on a mask (`round-2` to `round-16`) are still unverified. If they also misbehave, the same caps idea extends to corners: four quarter-disc masks, one per corner.

## Alternatives considered

- **Slice `round-full` with margins equal to half the frame's height:** depends on the undocumented corner size of sliced textures and on what the client does with corners that do not fit. The egg shows that guess already failed once.
- **One pill texture per aspect ratio:** exact only for the shipped ratios; a Slider track or a ScrollArea thumb can be any length.
- **Cap textures for the fill only (a circle on each end and a bar between):** three textures per fill, and layers and gradients would need the same split.
- **Two cap files turned with texture coordinates:** Blizzard's source notes that a mask's texture coordinates cannot be changed.
