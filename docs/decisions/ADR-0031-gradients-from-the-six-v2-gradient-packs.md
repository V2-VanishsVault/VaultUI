# ADR-0031: Gradients come from the six V2 gradient packs, drawn with textures by a technique per kind

- **Status:** Superseded by ADR-0033
- **Date:** 2026-12-17
- **Decided by:** Agent (reversible, low risk); the owner asked for gradients, "particularly those from the V2 gradient packs"
- **Related:** ADR-0021, ADR-0023, ADR-0024, ADR-0027, ADR-0029, ADR-0030, [research 08](../research/08-wow-rendering-capabilities.md), [research 16](../research/16-textures-gradients-animation.md)

## Context

The owner sells six V2 gradient packs: Color, '80s Synthwave, Cyberpunk, Pastel, Pop and Rare Earth. Together they hold 2,183 CSS gradients: 1,624 linear, 160 radial, 354 conic and 45 mesh (several radial layers). Colors are `oklch()`, `rgb()` and `rgba()`. The owner wants them usable everywhere a color is, and to "prepare everything" for them.

WoW has no gradient shader. `SetGradient` draws two colors along one axis, horizontal or vertical ([research 08](../research/08-wow-rendering-capabilities.md)). Anything else has to be built from several textures. Browsers also blend `oklch()` gradients in OKLab, while the game blends texture corners in sRGB, so a straight copy of the stops looks different.

The packs are under a Standard Commercial License. It forbids redistributing a pack with its source files and letting end users extract it. The owner is the licensor.

## Decision

We will ship the six packs as generated data and draw them with textures.

- **Source copies.** `tools/v2-gradients/` holds each pack's JSON and license, copied from the owner's local catalog by `bun run gradients:sync --catalog <dir>`. Each pack keeps its own license and a `NOTICE.md`, as ADR-0024 does for the palette.
- **Generated compact data.** `scripts/gradients.ts` parses every CSS gradient and writes one Lua file per pack to `Palettes/V2/Gradients/`. Each gradient is one compact string. The parser accepts only the CSS the packs use and fails the build on anything else, naming the gradient. `bun run check:gradients` fails when the Lua is stale.
- **OKLab to sRGB refinement.** The build adds stops wherever the game's straight sRGB pieces would differ from the browser's OKLab blend, up to depth 6. The measured worst case is about 3/255 for in-gamut colors and under 8/255 next to a color that clips (6.7/255, `cyberpunk/strawberry-turquoise-fresh`). A test holds every gradient to 8/255.
- **Lazy parse.** A string is parsed the first time its id is used. The six files are 226,960 bytes of Lua.
- **Ids and API.** Ids are `"<pack>/<name>"` (`"synthwave/antimatter-core"`). `VCL.Gradient` offers `Get`, `Has`, `List`, `Packs`, `Resolve`, `Simple`, `Approximate`, `Technique`, `Derive`, `DefaultDerive` and `SetDerive`. `Resolve` accepts an id, a `"$token"`, `{ id, angle }`, `{ derive = ... }`, a stops table and the old two-color table.
- **Gradient tokens.** `tokens.gradient` has `primary`, `secondary`, `tertiary`, `accent`, `destructive`, `success`, `warning` and `info`, each `{ derive = "$<role>" }`: a two-stop gradient made from the role's own color in OKLCH, so it follows the theme. A style can swap any of them for a pack id.

### Rendering

The renderer picks a technique per gradient:

| Technique | Used for | How | Fidelity |
| --- | --- | --- | --- |
| single | two stops at 0, 90, 180 or 270 degrees | one `SetGradient` | exact |
| strip | multi-stop linear at those angles | one texture per segment | exact at stops, sRGB between |
| rotated | linear at any other angle | segment quads skewed with `SetVertexOffset`, clipped by a mask | close; depends on mask clipping, unverified |
| sectors | radial | an N-sided polygon (8 to 24 sides) in rings | exact along each sector; polygon edges may show |
| wedges | conic | wedges of at most 10 degrees | a seam near the center is possible |
| mesh | mesh | tinted radial-cone blobs, one per layer, sectors as fallback | approximate |

- **Hard stops** (two stops at one position) are honored.
- **Resize.** A small sizer frame of ours lays the pieces out again when the area changes size. If the size is secret, the region shows the two-color approximation.
- **Draw order.** Shadow at sublevel -8, fill -7, gradient pieces -6 to 0, layers 1 and up. A layer can show only two colors, so it uses the nearest two-color version.
- **SVG is left as a probe.** `Texture:SetSVG` exists in the API docs, but Blizzard's code never uses it and no one has shown it working on Forever. We do not depend on it. If an in-game probe shows it draws gradients, a new ADR can add it as a technique.

## Consequences

- Every gradient id, token and derived gradient works anywhere a color does: recipes, layers and `VCL.Paint`.
- Complex gradients cost many textures: up to about 129 for a radial one, 36 or more for a conic one. Frame-time cost in game is not measured yet.
- Several renderer facts are unverified until the in-game checklist runs: `SetGradient`'s orientation, mask clipping of skewed quads, the triangle split of skewed quads, and `OnSizeChanged` on an anchored sizer.
- **Licensing risk.** Shipping the packs in a public repository and in the packaged AddOn makes the owner's paid gradient data freely available. Anyone can read the JSON or the Lua and extract every gradient, which the packs' own license forbids for other licensees. Only the owner can accept that, and should record it in an ADR like ADR-0024 before any release. Release is blocked until then.
- `tools/v2-gradients/` can limit what ships. The game data comes only from that folder, and the pack list is one constant (`PACKS` in `scripts/gradients.ts`). Dropping a pack from that list, or copying in a trimmed JSON with only chosen gradients, ships less. Neither exists yet: today the build expects all six packs in full.

## Alternatives considered

- **Two-color gradients only:** loses most of the packs' character.
- **Pre-rendered gradient textures:** 2,183 image files, fixed sizes and fixed angles, and a full client restart for each new one.
- **Parse the CSS in the game:** slower at load, and a parse error would show up for players instead of at build time.
- **Copy the stops with no refinement:** visible color shifts against the browser, up to 30/255 at depth 3 in the worst measured case.
- **Depend on SVG gradients:** unproven on Forever.
- **Keep the packs out of the repository:** protects the paid data, but contradicts the owner's request. It stays available through the folder-based selection above.
