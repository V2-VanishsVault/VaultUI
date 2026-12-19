# ADR-0015: Moving frames: one mover, a placement strategy per kind of frame

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent, within the owner's brief (reversible)
- **Related:** ADR-0005, ADR-0016, [research 09](../research/09-blizzard-frame-customization.md), [research 03](../research/03-daylightui-study.md)

## Context

The brief asks to "move any and all windows". WoW has no single "window" type, and each kind of frame is positioned by a different mechanism:

| Kind | Who positions it | Can an AddOn move it? |
| --- | --- | --- |
| VaultUI's own frames, including the replaced HUD (ADR-0005) | VaultUI | Yes; secure ones only out of combat |
| UI panels (Character, Spellbook, Map, ...) | Blizzard's panel manager, which re-anchors them every time one shows | Yes, by re-applying the saved spot after Blizzard's layout |
| Edit Mode systems (31 HUD pieces) | Edit Mode layouts | Not with `SetPoint` (it taints Edit Mode); only through Edit Mode itself, or a layout write plus a reload |
| Protected frames | Secure code | Only out of combat |
| Nameplates and forbidden frames | The engine | Never |

So "move any and all windows" is **partly doable**: everything except nameplates and forbidden frames, with protected frames only out of combat.

## Decision

We will build **one unlock mode** with one look and feel, and pick a placement strategy per kind of frame behind it:

1. **Own frames:** VaultUI movers (VaultUI-owned overlay handles) set positions directly; positions are saved in the profile relative to `UIParent`; secure frames apply on the next out-of-combat moment.
2. **UI panels and small non-protected Blizzard frames:** re-apply the saved spot after Blizzard's own layout, from a post-hook or `OnShow`; never fight the panel manager.
3. **Edit Mode systems VaultUI does not replace** (for example the objective tracker and minimap cluster): leave them to Edit Mode. The unlock mode shows them as "managed by Edit Mode" with a button that opens Edit Mode. We never register frames with `EditModeManagerFrame`.
4. **Nameplates and forbidden frames:** refused, with a short explanation.

In combat, the unlock mode closes and pending moves of secure frames wait in the combat queue (ADR-0016). Joining Edit Mode visually with VaultUI's own frames (for example through LibEditMode, whose license allows embedding it unmodified) is deferred to a later ADR.

## Consequences

- Players get one consistent way to move things, and the code respects each kind's rules.
- Some pieces are moved in Edit Mode, not VaultUI. The UI says so instead of failing silently.

## Alternatives considered

- **Move everything with `SetPoint`:** taints Edit Mode and breaks later protected actions.
- **Own movers only for own frames, nothing for Blizzard's:** does not meet "move any window".
- **Register VaultUI frames with Edit Mode's manager:** taints Edit Mode; even LibEditMode's author avoids it.
