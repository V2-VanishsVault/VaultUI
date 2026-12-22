# ADR-0070: Our own unlock mode first; Edit Mode overlays only after probes

- **Status:** Accepted
- **Date:** 2026-12-21
- **Decided by:** Owner (the approach), agent (the details, reversible)
- **Related:** [ADR-0015](ADR-0015-moving-frames-one-mover-per-kind-strategies.md) (amended), [ADR-0005](ADR-0005-replace-the-core-hud-with-vaultui-frames.md), [ADR-0012](ADR-0012-plugin-architecture-kernel-handles-and-hook-points.md), [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [research 24](../research/24-orbit-ui-edit-mode-and-canvas-mode.md)

## Context

Before styling frames and windows, the owner asked us to study Orbit UI, because everything in it can be moved from Blizzard's **Edit Mode** (the game's built-in screen for moving HUD pieces) and its "Canvas Mode" editor is very good. [Research 24](../research/24-orbit-ui-edit-mode-and-canvas-mode.md) found:

- Orbit never registers its frames with Edit Mode's manager (`EditModeManagerFrame`). It listens for Blizzard's `EditMode.Enter` and `EditMode.Exit` signals on `EventRegistry` (Blizzard's shared callback list) and shows its own selection overlays over its own frames. Positions save in Orbit's profiles, not in Blizzard's layouts.
- To make that feel built in, Orbit also enters and closes Edit Mode from add-on code, adds itself to Blizzard's "cannot enter Edit Mode" list in combat, hides Blizzard's Save and Revert controls, and rewrites the game menu's Edit Mode button. Several of these write onto or drive Blizzard's code, which ADR-0016 forbids because it risks **taint** (Blizzard's secure code getting blocked after add-on code touched it). Closing Edit Mode when combat starts also throws away the player's unsaved Blizzard layout changes.
- Canvas Mode is Orbit's own dialog: a zoomable copy of one frame whose parts (texts, icons, bars) can be dragged, snapped, docked, hidden and styled in one session that can be cancelled. It only touches Orbit's own frames.

ADR-0015 already says VaultUI has one unlock mode, never registers frames with `EditModeManagerFrame`, and leaves joining Edit Mode visually to a later ADR. It also promises a button that opens Edit Mode for the Blizzard pieces we do not replace. Research 24 shows that opening Edit Mode from add-on code raises the same taint question (probe O2).

The owner chose: our own unlock mode first; Edit Mode overlays only after in-game probes.

## Decision

### 1. Our own unlock mode is how players move VaultUI frames

- We will build ADR-0015's unlock mode as the one way to move VaultUI's own frames, when the first replaced HUD frame exists (ADR-0005). Until then there is little to move.
- Its design will be its own ADR. Research 24 lists the ideas worth learning, in our own words: a stand-in overlay that moves while dragging and applies the real move on release; snapping with visible guides and a small dead zone; a staged session that commits once, with Cancel; closing when combat starts, with moves of secure frames waiting in the combat queue.
- Positions save in VaultUI's profile store (`Core/DB.lua`), not in Blizzard's Edit Mode layouts.

### 2. No deep hooks into Blizzard's Edit Mode

We will not:

- open or close Edit Mode from add-on code;
- call `EditModeManagerFrame:BlockEnteringEditMode` or any other manager method that changes its state;
- hide, move or restyle Blizzard's Edit Mode window, its Save and Revert controls, or the game menu's Edit Mode button;
- register frames with `EditModeManagerFrame`, use `EditModeSystemMixin`, or write `C_EditMode` layouts.

### 3. Edit Mode overlays wait for probes O1 to O5

- Showing our overlays while Blizzard's Edit Mode is open (listening to `EditMode.Enter` and `EditMode.Exit` only, touching nothing of Blizzard's) is possible later. It needs probes O1 to O5 from research 24 to pass in game first, then an ADR of its own.
- The probes run in VaultLab (PLAN Phase 0) with the taint log on.

### 4. ADR-0015's "open Edit Mode" button waits for probe O2

- This amends ADR-0015, decision 3. Until probe O2 shows that opening Edit Mode from add-on code is clean, the unlock mode shows Blizzard's Edit Mode systems as "managed by Edit Mode" with a line telling the player how to open it (Game Menu, then Edit Mode), and no button.
- The rest of ADR-0015 stands.

### 5. A part editor later, for our own frames only

- A Canvas-style editor for the parts inside one frame is wanted, but it comes after the unlock mode, starting with unit frames. It only ever edits VaultUI's own frames. Its design will be its own ADR.

### 6. Two preparations while styling frames and windows

While we style frames and windows next, we will:

- give every part of a component's recipe a stable key, so a later editor can address it by name;
- keep any saved position in a small record with a version number, so its format can change without losing players' layouts.

## Consequences

- Moving frames stays clean under ADR-0016: no writes onto Blizzard's Edit Mode, and no chance of discarding the player's Blizzard layout edits.
- Players move VaultUI frames in our unlock mode and Blizzard's pieces in Edit Mode, two places until the probes pass. The unlock mode must say which is which.
- Blizzard's Edit Mode Save and Revert do not affect VaultUI frames. The UI must say so.
- Work to do: the unlock mode ADR; probes O1 to O5 in VaultLab; the part editor ADR later.
- Open, decided in the unlock mode ADR: whether frames can anchor to each other in v1; positions in physical pixels or UI units (probe O12); whether the unlock mode also moves Blizzard's UI panels (ADR-0015 strategy 2).

## Alternatives considered

- **Orbit-style deep integration (research 24's option C):** the most seamless feel, but it writes onto and drives Blizzard's Edit Mode, breaks ADR-0016, closes Edit Mode in combat, and is about 15,000 lines of code that Blizzard's next change can break. Rejected.
- **Overlays in Blizzard's Edit Mode now, without probes (option B now):** probably clean, since `EventRegistry` calls each callback in a protected way, but untested on Forever. Deferred until the probes pass.
- **No part editor at all:** simpler, but the owner wants Canvas-style editing; deferring it costs nothing if parts have stable keys now.
