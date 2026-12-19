# ADR-0005: Replace the core HUD with VaultUI's own frames

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (against the agent's recommendation, recorded below)
- **Related:** ADR-0012, ADR-0013, ADR-0015, ADR-0016, [research 09](../research/09-blizzard-frame-customization.md), [research 03](../research/03-daylightui-study.md), [research 04](../research/04-ellesmereui-and-ui-suites.md)

## Context

There are two ways to change how Blizzard's HUD looks:

- **Restyle (skin) in place:** keep Blizzard's frames and change their art, fonts and colors. Blizzard's code keeps working, but 31 HUD pieces are Edit Mode systems that addon code must not move with `SetPoint` (it taints Edit Mode), and Blizzard's aura buttons refuse addon calls during combat restrictions.
- **Replace:** hide ("park") Blizzard's frame and show VaultUI's own frame, built from VaultComponentsLib, in its place. This gives full styling freedom and no fights with Edit Mode or the panel manager. ElvUI, DaylightUI and EllesmereUI all do this for unit frames, bars, buffs and nameplates.

The agent recommended "restyle first, replace later" because replacement is where most bugs come from. DaylightUI's changelog shows most blocked-action fixes trace back to its own replacement windows and moved game frames, and research 03 calls its park-and-follow technique "the main source of bugs". The owner chose to replace from the start. That is a sound product choice (every major suite makes it); the cost is scope and risk, which this ADR contains.

## Decision

We will replace these HUD pieces with VaultUI frames, each as a separate VaultUI module that the player can turn off (which restores Blizzard's frame on the next reload):

| Piece | How |
| --- | --- |
| Unit frames: player, target, target of target, focus, pet, party, raid, boss, arena | Own frames from `SecureUnitButtonTemplate`, created out of combat; Blizzard's frames parked and their events unregistered out of combat |
| Cast bars | Own StatusBars driven by duration objects and secret-safe setters |
| Action bars (main, multi-bars, stance, pet, extra/zone) | Own buttons from `SecureActionButtonTemplate`, created out of combat; Blizzard's bars parked but kept so key bindings still reach them, as DaylightUI and ElvUI do |
| Buffs and debuffs | `CreateFrame("AuraContainer", ..., "CustomAuraContainerTemplate")` with VaultUI button templates; `BuffFrame` and `DebuffFrame` parked |
| Nameplates | Own pooled frame on each normal plate (`NAME_PLATE_UNIT_ADDED` / `REMOVED`), Blizzard's plate art taken out of view; **forbidden plates are never touched** |

Everything else is **restyled in place** (skinned) in v1: UI panels (Character, Spellbook, Map, and so on), chat, tooltips, objective tracker, minimap, popups, menus and bags. Replacing any of those later needs its own ADR.

Rules every replacement module must follow:

1. Parking happens out of combat: reparent Blizzard's frame to a hidden parent and unregister its events. Never call `Hide()` on a protected frame in combat, never replace Blizzard methods, never write fields onto Blizzard frames.
2. Secure frames are created and configured only out of combat. Layout changes requested in combat are queued until combat ends (ADR-0016).
3. Combat values are displayed only through setters that accept secret values. No arithmetic, comparison or table keys on them (ADR-0016).
4. A module is not enabled by default until its in-game checklist passes (ADR-0017).
5. Turning a module off restores Blizzard's frame after a reload; there is no live un-replacing of protected frames.

## Consequences

- VaultUI owns placement for every replaced piece, so it needs its own unlock mode (ADR-0015). Edit Mode no longer controls those pieces.
- v1 is much larger than a skin-only release. The plan orders modules (unit frames, then cast bars, then action bars, then auras, then nameplates) so each one can ship on its own.
- What is not doable stays not doable: custom aura or cooldown logic in combat, combat-log features, colouring nameplates by the enemy's cast, and anything on forbidden plates (research 01 and 09).
- Each Blizzard patch can change the frames being parked; tracking that is ongoing work.

## Alternatives considered

- **Restyle first, replace later (agent's recommendation):** smaller, safer v1 with replacement modules added one at a time afterwards. Rejected by the owner in favour of full control from the start.
- **Restyle and move only, never replace:** smallest risk, but Edit Mode limits where frames can go and Blizzard's buttons lock during combat restrictions.
