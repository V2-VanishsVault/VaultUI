# ADR-0032: Class colors come from the client at run time, honor CUSTOM_CLASS_COLORS, and class gradients are derived until designed

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent (reversible, low risk); the owner asked for the standard class colors, with gradient versions later
- **Related:** ADR-0016, ADR-0023, ADR-0030, ADR-0031, [research 16](../research/16-textures-gradients-animation.md)

## Context

The owner wants the standard class colors usable like any other color, and will design gradient versions of them later.

The client already knows the colors:

- `C_ClassColor.GetClassColor(className)` returns a `ColorMixin`, and may return nothing (verified (Blizzard source): `ClassColorDocumentation.lua`, `MayReturnNothing`).
- `RAID_CLASS_COLORS` is Blizzard's table (verified (Blizzard source): `Blizzard_SharedXML/ClassColors.lua`).
- `CUSTOM_CLASS_COLORS` is a community convention: a table that class-color AddOns create so players can change the colors everywhere. It does not appear in Blizzard's source.
- Which classes exist on Forever comes from `GetNumClasses` with `C_CreatureInfo.GetClassInfo` or `GetClassInfo`.

Hard-coding the colors or the class list would drift from the client and ignore players' custom colors.

## Decision

We will read class colors from the client at run time (`Core/ClassColor.lua`).

- **Class list** from `GetNumClasses` and `C_CreatureInfo.GetClassInfo` (or `GetClassInfo`). Nothing is hard-coded.
- **Lookup order:** `CUSTOM_CLASS_COLORS` first (read only; we register its change callback when it has one), then `C_ClassColor.GetClassColor`, then `RAID_CLASS_COLORS`. Every call is guarded with `pcall` and secret checks.
- **A table set later still wins.** Each lookup checks whether `CUSTOM_CLASS_COLORS` appeared since the last one. If so, the cache is dropped and painted regions repaint.
- **References.** `"class:MAGE"`, `"class:player"` and `"$class.MAGE"` work anywhere a color does: recipes, layers and `VCL.Paint`. A style can override one with `tokens.color["class.MAGE"]`.
- **Public API:** `VCL.ClassColor` and `VCL.ClassFiles`.
- **Class gradients are derived until designed.** `"class/<FILE>"` (and `"class/player"`) gradients come from one replaceable OKLCH derive function: lighter at the top, darker at the bottom, angle 180. `VCL.Gradient.SetDerive` swaps it. When the owner designs the class gradients, they replace the derived ones without changing any reference.

## Consequences

- Class colors match the client and the player's class-color AddOn, and follow its changes.
- No class data to maintain when Blizzard adds or renames a class.
- The derived class gradients are placeholders. They may look flat or off for some classes until the designed ones exist.
- `CUSTOM_CLASS_COLORS` is not Blizzard's. If an AddOn fills it with bad values, our guards fall back to the next source.

## Alternatives considered

- **A hard-coded table of class colors:** drifts from the client and ignores custom colors.
- **`RAID_CLASS_COLORS` only:** ignores `CUSTOM_CLASS_COLORS`, which players expect every UI to honor.
- **Write our colors into `CUSTOM_CLASS_COLORS`:** we would become a class-color AddOn and could fight the real one.
- **Ship hand-made class gradients now:** the owner wants to design them; a derive function keeps references stable until then.
