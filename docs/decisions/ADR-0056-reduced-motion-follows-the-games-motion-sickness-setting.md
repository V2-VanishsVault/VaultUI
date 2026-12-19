# ADR-0056: Reduced motion follows the game's Motion Sickness setting until the player sets it

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19, on an agent's proposal
- **Related:** [ADR-0040](ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md) (amends the `reducedMotion` default), [ADR-0023](ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md), [ADR-0029](ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md), [ADR-0049](ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md), [ADR-0050](ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md), [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [research 16](../research/16-textures-gradients-animation.md)

## Context

VaultUI's Style module has a `reducedMotion` setting (ADR-0040), default off. It calls `VCL.Animate.SetReducedMotion`, which makes fades and color changes jump to their end and skips scale, slide and rotate; bar effects and glows go still (ADR-0049, ADR-0050). The Motion page shows it as a "Reduce motion" Switch.

The owner asked on 2026-12-19: "DO we need a Reduce Motion toggle? Doesn't the game have it's own we can read?"

- The game has no reduced-motion setting for its interface, and AddOn code cannot read the operating system's preference ([research 16](../research/16-textures-gradients-animation.md)).
- It has a **Motion Sickness** checkbox in Options, Accessibility. It is not a real setting of its own: Blizzard's settings code shows it as on when the console variable `CameraKeepCharacterCentered` is off and `CameraReduceUnexpectedMovement` is on, and turning it on or off sets both. verified (Blizzard source), `Blizzard_SettingsDefinitions_Frame/Accessibility.lua` at the pin. A **console variable** (CVar) is a named client setting, read with `C_CVar.GetCVar` and `C_CVar.GetCVarBool` (verified (Blizzard source), `bun run api`, build 1.60.1.71427; the global `GetCVar` and `GetCVarBool` are thin Blizzard wrappers over them). `CVAR_UPDATE(name, value)` fires when one changes (verified (Blizzard source)).
- The checkbox is about the camera, not the interface. A player who ticks it is still a fair sign that moving things on screen bother them.
- Gamepad mode sets both CVars for itself while it is on (keep the character centered, no reduced movement), so the checkbox reads as off then. verified (Blizzard source), `Blizzard_Gamepad/Core.lua`.

So the toggle is still needed, but its starting value can come from the game.

## Decision

We will make `reducedMotion` follow the game's Motion Sickness setting until the player sets it on the Motion page.

### The Style module

- `reducedMotion`'s default becomes `"default"`: no choice of the player's. A saved `true` or `false` is the player's choice. Because the module's settings slice drops values equal to the default at logout, an old saved `false` was never written to disk, so existing players start by following the game, and a saved `true` stays theirs.
- While the source is the game, the effective value is the game's Motion Sickness setting: on only when `CameraKeepCharacterCentered` reads false and `CameraReduceUnexpectedMovement` reads true. When `C_CVar.GetCVar` gives nil for either one (unknown to this client), or a read fails, the setting counts as off.
- It reads the game at load and when the module turns on, and again on `CVAR_UPDATE` for either CVar (names compared without regard to case). When the effective value changes and the source is the game, it calls `VCL.Animate.SetReducedMotion` with the new value and refreshes the VaultUI window. It does not call `VCL.SetMode`, so a session-only mode another AddOn set stays.
- `Style.Get("reducedMotion")` keeps returning a boolean, the effective value. A new `Style.ReducedMotionSource()` returns `"game"` or `"player"`. A new `Style.GameReducedMotion()` returns the game's value.
- `Style.Set("reducedMotion", true | false)` saves the player's choice, which wins from then on. `Style.Set("reducedMotion", "default")` clears it and returns to following the game.

### The Motion page

- The Reduce motion Switch shows the effective value.
- While the source is the game, its caption says "Following the game's Motion Sickness setting."
- Once the player has set it, the caption says "Animations end at once instead of playing." and a small "Follow the game" button (VaultComponentsLib's Button, `ghost`, size `sm`) sits after it. A click runs `Style.Set("reducedMotion", "default")`.
- While the Style module is off, the Switch stays disabled with its existing caption, and the button hides.

## Consequences

- A player who already asked the game for less motion gets calmer VaultUI animations without finding a second switch.
- The Switch keeps working as before for players who want a different answer for the interface than for the camera.
- A player in gamepad mode follows "off" while gamepad mode holds those CVars, unless they set the Switch.
- If another AddOn changes those two CVars, VaultUI follows it while the source is the game.
- The headless stubs gain small `C_CVar.GetCVar` and `C_CVar.GetCVarBool` functions, their global wrappers, and a way to change a CVar and fire `CVAR_UPDATE`.
- In-game checks: that the two CVars exist on Forever; that ticking Motion Sickness fires `CVAR_UPDATE` for both, and with which name case; that the Motion page and a running glow follow it at once. Each is unverified until then. The Motion page also reads the game again each time it shows, so it is right even if the event never comes.
- Research 16's line "Reduced motion has no system setting to read" gains a pointer to this ADR.

## Alternatives considered

- **Remove our Switch and use only the game's checkbox.** It is a camera setting; some players want one without the other, and it is off whenever gamepad mode is on. Lost.
- **Keep our Switch only, default off.** Ignores what the player already told the game. Lost: this is what the owner asked to change.
- **Follow the game always, and let our Switch only add motion reduction on top.** Then a player whose camera needs the checkbox could never get full interface animations. Lost.
- **Follow the game once, at first load, then save the result.** Later changes to the checkbox would be missed. Lost.
- **Hook Blizzard's settings code to see the checkbox change.** Hooks on Blizzard's settings panel risk taint (ADR-0016), and `CVAR_UPDATE` already says when the CVars change. Lost.
