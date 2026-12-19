# ADR-0016: Combat, taint and secret-value rules for all code

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent, within the owner's brief (reversible)
- **Related:** ADR-0005, ADR-0013, ADR-0014, ADR-0015, [research 01](../research/01-wow-forever-platform.md), [research 08](../research/08-wow-rendering-capabilities.md), [research 09](../research/09-blizzard-frame-customization.md)

## Context

Two separate restriction systems apply on Forever:

- **Taint and combat lockdown** (old): code from AddOns is "tainted"; protected frames and 74 protected widget methods cannot be used by tainted code in combat. Writing into Blizzard's tables or replacing Blizzard functions spreads taint into Blizzard's own code, which then gets blocked.
- **Secret values** (Midnight-era, the "black box" in the brief): combat data such as health, auras and cooldowns arrives as values an AddOn can display but not read. Comparing, doing arithmetic on, or using a secret as a table key raises an error. Health is always secret, and so is `UnitPower` for every unit (the player included) unless that power type is flagged never-secret; auras and cooldowns, and the `UNIT_AURA` event's payload, are secret under combat, encounter, Mythic+ and PvP restrictions; the combat log is closed to AddOns. Secrets also spread: secret text makes a FontString's measurements secret.

The brief's summary understates this: it is not only "during encounters".

## Decision

These rules apply to every line of code in the repository. Reviews and the `taint-auditor` agent check them.

### Taint

1. Post-hook Blizzard code only with `hooksecurefunc` and `HookScript`. Never replace a Blizzard function or method. Post-hooks on **global functions** are allowed. Post-hooks on a **frame's methods** (`hooksecurefunc(frame, "SetPoint", ...)`) are allowed only with a comment giving the reason and a passed in-game check; a source scan lists them for review.
2. Never write fields onto Blizzard frames or into Blizzard's shared tables (`UIPanelWindows`, `StaticPopupDialogs`, global font objects). Keep per-frame state in weak-keyed tables of our own.
3. Check `frame:IsForbidden()` before touching any frame we do not own.
4. Hide Blizzard art with `SetAlpha(0)` rather than `Hide()`; park whole frames out of combat only (ADR-0005).

### Combat

5. Every layout, attribute or visibility change on a protected frame goes through a shared queue: `AfterCombat(fn)` runs at `PLAYER_REGEN_ENABLED`, and `AfterRestrictions(fn)` runs when `ADDON_RESTRICTION_STATE_CHANGED` reports the restriction has ended.
6. Never let a protected frame anchor to one of our non-protected frames.

### Secret values

7. All secret handling lives in one module, `VaultComponentsLib/Core/Secrets.lua`: `issecretvalue` checks, curves, duration objects and formatters. When Blizzard tightens secrets again, the fix is in one file.
8. Never compare, do arithmetic on, concatenate or use as a table key any value returned by a combat API. Display it only through setters that accept secrets (`StatusBar:SetValue`, `FontString:SetText`, `Cooldown:SetCooldownFromDurationObject`, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`).
9. Never measure a part that may show a secret (string width, text height); check `IsAnchoringSecret` and `issecretvalue` first.

## Consequences

- Features that need logic on combat data (custom aura timers, "colour by cast", damage meters from the combat log) are not doable. VaultUI offers skins for Blizzard's Cooldown Manager and damage meter instead.
- A small set of shared helpers (combat queue, secrets module, weak state tables) is built before any feature.

## Alternatives considered

- **Per-module handling:** every module re-learns the rules and the next secret-value tightening means edits everywhere.
