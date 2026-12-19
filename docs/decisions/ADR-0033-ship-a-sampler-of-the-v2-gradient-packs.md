# ADR-0033: Ship a curated sampler of the V2 gradient packs

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (a curated sampler, not the full packs; at most 6 per group; start from the DisplayVault method; `picks.json` may be edited by hand). Agent, within that decision: the port, the file layout, the API addition
- **Related:** ADR-0021, ADR-0024, ADR-0029, ADR-0030, ADR-0031 (superseded by this ADR), ADR-0034, [research 08](../research/08-wow-rendering-capabilities.md), [research 16](../research/16-textures-gradients-animation.md)

## Context

The owner sells six V2 gradient packs: Color, '80s Synthwave, Cyberpunk, Pastel, Pop and Rare Earth. Together they hold 2,183 CSS gradients: linear, radial, conic and mesh, with `oklch()`, `rgb()` and `rgba()` colors. The packs are under a Standard Commercial License, which forbids redistributing them in a way that lets end users extract them. The owner is the licensor.

ADR-0031 shipped all 2,183 gradients in VaultComponentsLib (226,960 bytes of Lua). It named the risk: anyone could extract every gradient from the public repository or the packaged AddOn, so the paid packs would become free. Release was blocked on the owner's decision.

The owner decided: ship a curated sampler, not the full packs. The paid packs stay mostly paid. Start from the selection method the owner built earlier for DisplayVault, the owner's own project, and ship at most 6 gradients per group (DisplayVault shipped 8).

DisplayVault's picker (`tools/DisplayVault/import_palette.py`) works per **group**, a section of a pack's stylesheet marked by a comment such as `/* ===== FIRE GRADIENTS ===== */`. It reads each gradient's colors as hex from the stylesheet, samples the gradient at 9 points as a two-color texture chain would draw it, and scores it in OKLab: lightness change near 0.3, color, no muddy middle, not too dark or pale, few stops. It takes the best-scoring gradient first, then each next one most unlike those taken (weighted by score), and never two near-copies.

This ADR replaces ADR-0031 as the one current gradient decision, so it restates the parts of ADR-0031 that still hold.

## Decision

We will ship only a curated sampler of each pack: at most 6 gradients per group, chosen by a faithful TypeScript port of DisplayVault's picker, and editable by hand.

### The sampler

- **The port.** `scripts/gradient-picks.ts` holds the grouping and the picker as pure functions, separate from the gradient parser. It feeds the picker what DisplayVault fed it: hex stops from the stylesheet, with `var(--crimson-50)` resolved through V2's own hex file, not our richer parsed model. It copies Python's behaviour where it changes the result (round half to even, stable sort). A test checks that at 8 per group it picks exactly the 838 gradients DisplayVault stored, pack by pack, group by group, in order. It does, with no differences.
- **The selection file.** `bun run gradients:pick --max 6` writes `tools/v2-gradients/picks.json`: `{ max, generatedFrom, packs: { <pack>: [ { group, ids } ] } }`. `--preview <file>` also writes a self-contained HTML page of the picks.
- **Hand edits.** The owner may edit `picks.json` by hand: drop gradients, swap one for another, or shrink a group. `bun run gradients:build` checks it and names each bad id: unknown, wrong pack prefix, duplicate, or an empty or duplicate group name. `bun run check:gradients` fails when the Lua is stale against `picks.json`.
- **Likely smaller at go-live.** 6 per group is a ceiling, not a target. The owner expects to cut the sampler further before release. A cut is a `picks.json` edit and a rebuild; no code changes.
- **Source copies.** `tools/v2-gradients/` holds each pack's JSON, its main stylesheet and its license, copied from the owner's catalog by `bun run gradients:sync --catalog <dir>`. The stylesheet is needed because the groups exist only there. The full JSON stays because the build encodes each picked gradient from its CSS value there, the parser test covers all 2,183, and the preview draws the real CSS. None of these files ship in the AddOn.
- **The AddOn data.** `scripts/gradients.ts` writes one Lua file per pack to `Palettes/V2/Gradients/`, holding only the picked gradients, group by group, with `groups = { { name, count }, ... }`. Each pack keeps its own license and a `NOTICE.md` beside the data, as ADR-0024 does for the palette.

At 6 per group the AddOn ships 668 of 2,183 gradients (about 31%) from 114 groups:

| Pack | Shipped | Of | Groups |
| --- | --- | --- | --- |
| Color | 174 | 580 | 29 |
| '80s Synthwave | 90 | 416 | 15 |
| Cyberpunk | 36 | 321 | 6 |
| Pastel | 126 | 248 | 22 |
| Pop | 66 | 246 | 11 |
| Rare Earth | 176 | 372 | 31 |
| **Total** | **668** | **2,183** | **114** |

The Lua drops from 226,960 to 75,303 bytes. The whole folder, with licenses and notice, drops from 291,916 to 140,397 bytes. At 8 per group it would ship 170 more.

### What carries over from ADR-0031

- **Parsing at build time.** The parser accepts only the CSS the packs use and fails the build on anything else, naming the gradient. Each gradient is one compact string, parsed in the game the first time its id is used.
- **Color fidelity.** Browsers blend `oklch()` gradients in OKLab; the game blends texture corners in sRGB. The build adds stops wherever straight sRGB pieces would differ from the browser's blend, up to depth 6. A test holds every gradient to 8/255 of the browser; the measured worst case is 6.7/255, next to a color that clips.
- **Ids and API.** Ids are `"<pack>/<name>"` (`"pop/carnival"`). Class gradients (`class/<CLASS>`, ADR-0032) are unchanged. `VCL.Gradient` keeps `Get`, `Has`, `List`, `Packs`, `Resolve`, `Simple`, `Approximate`, `Technique`, `Derive`, `DefaultDerive` and `SetDerive`, and gains `Groups(pack)`, which returns `{ { name, count } }`, and `List(pack, group)`, which lists one group. `Packs()` now counts shipped gradients. Contract 0.5.
- **Gradient tokens.** `tokens.gradient` has `primary`, `secondary`, `tertiary`, `accent`, `destructive`, `success`, `warning` and `info`. Each is `{ derive = "$<role>" }`: a two-stop gradient made from the role's own color in OKLCH, so it follows the theme. A style can swap any of them for a pack id.
- **A technique per kind.** WoW has no gradient shader; `SetGradient` draws two colors along one axis ([research 08](../research/08-wow-rendering-capabilities.md)). The renderer builds everything else from textures:

| Technique | Used for | Fidelity |
| --- | --- | --- |
| single | two stops at 0, 90, 180 or 270 degrees: one `SetGradient` | exact |
| strip | multi-stop linear at those angles: one texture per segment | exact at stops, sRGB between |
| rotated | linear at any other angle: skewed quads clipped by a mask | close; mask clipping unverified |
| sectors | radial: an N-sided polygon in rings | exact along each sector; polygon edges may show |
| wedges | conic: wedges of at most 10 degrees | a seam near the center is possible |
| mesh | mesh: tinted radial blobs, one per layer | approximate |

- **Drawing rules.** Hard stops are honored. A small sizer frame lays the pieces out again when the area changes size; if the size is secret, the region shows the two-color stand-in. Pieces use sublevels -6 to 0; a layer, or a region with too few sublevels left, shows the nearest two-color version.
- **SVG stays a probe.** `Texture:SetSVG` is in the API docs, but Blizzard's code never uses it and no one has shown it working on Forever. We do not depend on it. If an in-game probe shows it draws gradients, a new ADR can add it as a technique.

## Consequences

- Players get a varied cross-section of every pack. About 69% of the gradients, and every pack in its CSS form, stay available only to buyers.
- Ids outside the sampler (`color/crimson-medium`, `synthwave/antimatter-core`) now return nil. Nothing outside the tests used them.
- **For third-party plugin authors:** until the gradient surface reaches 1.0, the sampler can shrink and ids can disappear. Check `VCL.Gradient.Has(id)` before relying on a pack id, or use a gradient token (`"$primary"`). The default tokens are derived from the theme's colors, so they always resolve. A style that swaps a token for a pack id resolves only while that id ships: if the id is cut, the token returns nil like the id. No style we ship swaps one today. Once the surface reaches 1.0, a shipped id is part of the public surface and removing it follows ADR-0034.
- The full JSON and the stylesheets are still in the public repository under `tools/v2-gradients/`. That part of the licensing risk remains until the owner decides whether the repository may carry them (an ADR like ADR-0024). Release stays blocked on that decision, not on the AddOn data.
- The sampler is reproducible: running `gradients:pick --max 6` on the same files gives the same picks. A pack update can change them; the build names any hand-picked id that disappears.
- Several renderer facts are still unverified until the in-game checklist runs: `SetGradient`'s orientation, mask clipping of skewed quads, and `OnSizeChanged` on an anchored sizer. Complex gradients cost many textures (up to about 129 for a radial one); frame-time cost is not measured yet.

## Alternatives considered

- **Ship all six packs (ADR-0031):** gives the paid packs away.
- **Ship no pack gradients, only tokens:** protects the packs fully, but loses what makes them worth showing, and gives buyers no reason to look.
- **A new picker tuned for this library:** the owner asked to start from the DisplayVault method, and an exact port lets the result be checked against DisplayVault's stored picks.
- **Feed the picker our parsed model (OKLab-refined stops with positions):** gives different picks from DisplayVault's, so the port could not be verified.
- **Trim the JSON in `tools/` to the picks only:** the build would need the catalog to re-pick, and the parser test would no longer cover every gradient. Keeping the full source in `tools/` is a repository question for the owner, separate from what the AddOn ships.
- **Store groups in a derived index instead of copying the stylesheets:** smaller, but the port could not read exactly what DisplayVault read.
