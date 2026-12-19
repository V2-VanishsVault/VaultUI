# ADR-0030: VCL.Paint paints any region by token, repaints itself, and keeps its state in a weak side table

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent (reversible, low risk); the owner asked for "our own version of VCL.Paint"
- **Related:** ADR-0013, ADR-0016, ADR-0023, ADR-0029, ADR-0031, ADR-0032, [research 16](../research/16-textures-gradients-animation.md)

## Context

`Core/Paint.lua` paints the parts of our own widgets from resolved recipes. Other code (VaultUI skins, plugins, other authors) needs to color a single texture or font string that is not one of our widgets, often one of Blizzard's, by token: `"$primary"`, a palette color, a class color or a gradient. When the theme, mode or accent changes, that region should follow, like our widgets do.

Blizzard's regions bring rules (ADR-0016): never write fields onto Blizzard frames or tables, check `IsForbidden()` first, treat values as possibly secret, and do not create or move things on protected frames in combat.

## Decision

We will provide `VCL.Paint(region, spec)`, `VCL.Unpaint(region)` and `VCL.IsPainted(region)` in `Core/Region.lua`.

- **Any Texture or FontString**, ours or Blizzard's.
- **Spec forms:** `"$token"`, `"azure-50/80"`, `"class:MAGE"`, a gradient pack id, or a table with `color`, `class`, `gradient`, `angle`, `texture`, `blend`, `desaturate` or `alpha`.
- **State in a weak side table.** Per-region state lives in a weak-keyed table inside VaultComponentsLib. Nothing is written onto the region or its frame. When a region is garbage-collected, its entry goes too.
- **Remember and restore.** The first Paint records each property's original value. If a later spec drops a property, it goes back to its original. `Unpaint` restores only what Paint set, then drops the entry. A secret original is not remembered; Unpaint restores white or the default instead.
- **Automatic repaint.** Repainting runs inside `Widget.ScheduleRestyleAll`'s existing timer pass. A region whose spec and token table have not changed is skipped. So painted regions follow theme, mode, accent, class color and media changes within one frame.
- **Safety.**
  - A region with `IsForbidden()` true, or a secret answer, is skipped.
  - Simple colors and two-stop gradients only call setters on the region itself.
  - A complex gradient needs extra textures and a sizer frame (ADR-0031). If the parent frame is protected and the player is in combat, those wait for the combat queue. The region shows a two-color stand-in meanwhile, and any canvas drawn before combat is hidden.
  - A canvas that would need draw sublevels above 7 is not drawn; the region shows the two-color stand-in.
- **One primitive.** Our widgets and VCL.Paint share `Paint.Gradient`, which keeps its state in the caller's table.
- **Text takes one color.** A FontString given a gradient shows its first stop's color. The contract says so.

## Consequences

- Skins and plugins can recolor Blizzard art by token and get theme changes for free, without hooks of their own.
- A painted Blizzard region gains textures we own only for complex gradients. Whether that taints anything is an open in-game question.
- A Blizzard function that sets a painted region's color later wins until our next repaint pass. We do not hook Blizzard setters to fight it.
- The contract went to 0.4 (additive): `VCL.Paint`, `Unpaint`, `IsPainted`.

## Alternatives considered

- **Store state on the region (`region.vclColor`):** writes onto Blizzard objects, which ADR-0016 forbids and which can taint.
- **Hook Blizzard's setters to keep our color:** taint risk and fights Blizzard's own state changes (a red health bar, a disabled button).
- **A separate timer for painted regions:** a second repaint path; one pass is cheaper and keeps widgets and regions in step.
- **No restore:** a plugin turned off would leave Blizzard art recolored until a reload.
