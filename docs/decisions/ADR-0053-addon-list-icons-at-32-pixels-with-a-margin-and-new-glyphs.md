# ADR-0053: AddOn-list icons at 32 pixels, with a margin, and new glyphs

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19, for the look (keep the circle on each icon, make it less pixelated, make Lightning Bug's icon glow, replace VaultUI's shield with a vault door handle); an agent, on its own proposal, for the technical choices (size, margin, stroke widths, supersampling, the two-layer stack)
- **Related:** ADR-0003, ADR-0021, ADR-0022, ADR-0023, ADR-0029, ADR-0046, `scripts/icons.ts`, [research 01](../research/01-wow-forever-platform.md) (`## IconTexture`)

## Context

Each AddOn's `.toc` file names an icon with `## IconTexture`; the game shows it in the AddOn list. `scripts/icons.ts` draws all four icons by code (our own work, ADR-0021) into `addons/<AddOn>/Media/icon.png`, and `bun run check:icons` fails when one is missing or stale. No ADR covered them; the work log of 2026-12-18 recorded the first version: 64 x 64 PNGs in Lightning Bug's prototype format.

The owner's feedback on 2026-12-19, after seeing them in the game:

- The circles "look bad" at that size, on all three generated icons: pixelated. Keep the circle, but make it less pixelated.
- VaultComponentsLib's circle is cut off at the top.
- Lightning Bug's icon is good but does not appear to glow.
- VaultUI's shield with a V "doesn't say Vault or UI". "Replace the shield with a vault door handle."

The causes, found by the agent:

- The AddOn list draws the icon at about 16 pixels. The game shrinks a texture with bilinear filtering, which reads only a 2 x 2 block of texels per screen pixel. A 64-pixel texture shown at 16 skips three texels in four, so a thin ring breaks into jagged steps.
- The old disc touched the texture's edge. Filtering at the edge clamps, which cut the ring where it met the border (most visible at the top of VaultComponentsLib's icon).

## Decision

We will draw every AddOn-list icon by code in `scripts/icons.ts`, to these rules:

- **Size:** a 32 x 32 RGBA PNG, 8-bit, not interlaced. At about 16 pixels on screen, each screen pixel averages one whole 2 x 2 block, so nothing is skipped.
- **Design space:** shapes are drawn in a 64-unit square (one unit is half an output pixel, about a quarter of a screen pixel). Every stroke is at least 4 units wide, so it stays about one screen pixel wide.
- **The circle:** a dark disc of radius 29.5 units with a colored ring 4.5 units wide. The disc leaves a 2.5-unit transparent margin, so filtering never reaches the texture's edge.
- **Anti-aliasing:** each output pixel is supersampled on an 8 x 8 grid. The output is deterministic: the same script writes the same bytes on every machine, so `check:icons` can compare bytes.
- **Colors** from the V2 palette (ADR-0023): the disc is neutral-10; VaultUI's ring and glyph azure-65, VaultComponentsLib's purple-65, VaultUI Media's teal-65. Lightning Bug keeps its prototype's green and green-black disc.
- **Glyphs:**
  - **Lightning Bug:** the owner's own bug shape (`Media/bug.png`, from the `!BugVault` prototype), drawn from its alpha, on a soft green halo that fades from the center to the ring, with a warm tail light on the bug's lower body. This is how the icon "glows" without animation (the AddOn list shows a still image).
  - **VaultUI:** a vault door's spoke handle seen from the front: a solid hub and three spokes 120 degrees apart (one pointing up), each ending in a round knob, clear of the ring. It replaces the shield.
  - **VaultComponentsLib:** a stack of components seen from above, now two layers (a filled diamond over one chevron) instead of three, so the gap between layers stays a full screen pixel.
  - **VaultUI Media:** three bar strips of different lengths, unchanged in idea.
- `bun run check:icons` stays in `bun run check`; every `.toc` keeps pointing at its own `Media\icon.png`.

## Consequences

- The icons are sharper at the AddOn list's size and no ring is cut off.
- A future icon change is a code change in `scripts/icons.ts`, then `bun scripts/icons.ts build`; the check catches a forgotten build.
- Lightning Bug's icon depends on `Media/bug.png`. Replacing that file changes the icon, and the check will report it stale until it is rebuilt.
- If the game ever shows these icons much larger (for example in the minimap's AddOn compartment), 32 pixels will look soft there. That is accepted: the AddOn list is where players see them.
- How the icons look in the game still needs the owner's eye (the in-game checklist).

## Alternatives considered

- **Keep 64 pixels and thicken the strokes.** Thicker strokes survive the skipped texels better, but the ring still aliases at 16 pixels and the glyphs get crude. Lost: 32 pixels fixes the cause.
- **16-pixel icons.** Exactly the display size, but the list's size is not guaranteed and any scaling would blur or alias. Lost: 32 gives one clean halving.
- **Mipmapped or pre-blurred textures.** AddOn textures have no mipmap control here, and pre-blurring is guesswork. Lost.
- **Drop the circle.** The owner asked to keep it.
- **Hand-drawn art.** Not reproducible or checkable by script, and slower to change. Lost.
- **Animate Lightning Bug's glow.** The AddOn list shows a still texture. Lost: the glow is drawn into the image.
