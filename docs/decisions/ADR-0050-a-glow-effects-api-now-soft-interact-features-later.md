# ADR-0050: A glow effects API in the library now; soft-interact (Lueur-like) features later

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** The owner, 2026-12-18, on an agent's proposal (see "Owner's answers")
- **Related:** ADR-0012, ADR-0016, ADR-0029, ADR-0048, ADR-0049, ADR-0051, [research 21](../research/21-glows-alerts-and-lueur.md), [the media spec](../plan/vcl-media.md)

## Context

The owner plans features similar to the Lueur AddOn later, and asked for animations for them now. Research 21 found:

- Lueur glows the **world object** the Interact key would act on (ore, herbs, chests, a fishing bobber, quest objects), through soft targeting and the object's nameplate. It changes nine CVars (saved client settings) and restores them: `SoftTargetInteract` (to 3, `Enum.SoftTargetEnableFlags.Any`), `SoftTargetNameplateInteract`, `SoftTargetInteractRange` (capped at 15), `SoftTargetInteractArc`, `SoftTargetInteractOnlyInRange` (0), `SoftTargetInteractRangeIsHard` (0), `SoftTargetIconInteract`, `SoftTargetIconGameObject` and `nameplateGameObjectMaxDistance` (60 or more), per its CurseForge listing, re-read 2026-12-18.
- The building blocks exist in the pinned client (`PLAYER_SOFT_INTERACT_CHANGED`, the `softinteract` unit token, `UnitIsGameObject`, `C_NamePlate.GetNamePlateForUnit`), but whether our frame can anchor to a game-object nameplate without taint, and whether nameplates are forbidden in instances, is unverified.
- Glows that depend on secret state (cooldowns, auras) can be gated with `SetAlphaFromBoolean`, which accepts secrets (its alpha arguments are typed `SingleColorValue`, as `SetAlpha`'s are, which points to a 0..1 scale; probe G5); `SetShown` and `AnimationGroup:Play` do not, from AddOn code.
- Anchoring our own unprotected frame to a protected button is neither a change to the protected frame (ADR-0016 rule 5) nor a protected frame anchoring to ours (rule 6). Queueing it until combat ends would make proc glows appear only after combat.
- Nearly every proposed effect runs in the engine. One (a dash running round the border) needs per-frame Lua.

## Decision

We will add **`VCL.Glow`** to VCL contract 0.8, in the new "Effects" surface:

- `VCL.Glow.Start(host, effect, opts)` returns a handle, or `nil, "cap"` or `nil, "unknown"`; `VCL.Glow.Stop(host, key)` stops and releases it. Options: `owner` (the caller's name, for caps), `color` (a color reference), `key`, `intensity`, `speed` (a plain multiplier set at start), `size`, and `gate` (a possibly secret boolean).
- **Parenting:** the glow frame is ours, parented to the host frame (or a texture host's parent) so it hides, scales and fades with the host, and anchored around it at once, in or out of combat. We never write fields onto a Blizzard frame. Probe G7 confirms that parenting and anchoring to an action button in combat is not blocked; if it is, glows for protected hosts are built out of combat and only shown in combat.
- **Gating:** the gate's alpha goes on the glow's container frame (`VCL.Secrets.GateAlpha`), the animations on its child textures, so one does not override the other. A plain `false` gate stops the animations; a secret gate keeps them running behind alpha 0.
- **Caps:** 40 glows per `owner` and 120 in all; the refusal is returned, not only reported.
- Frames, textures and animation groups are pooled.
- **Effects in this round, engine only, textures in VCL (13):** `border-glow`, `marching-ants`, `corner-lock`, `shine-sweep`, `pulse-ring`, `double-thump`, `flash`, `star-scatter`, `satellites`, `cinders`, `light-pillar`, `ground-rings` and `firefly`.
- **With the media AddOn (4):** `rune-circle` and `whirl` (textures), `bloom` and `candle` (flipbook sheets, 32 px cells until PNG). `charge-ring` is added when the RadialProgress probe passes. Without the media AddOn, `Start` returns `nil, "needs-media"` and the caller chooses a fallback.
- Names were changed from research 21's working names where they matched Lueur's or other references' names (ADR-0051).
- **Not built:** the border-running dash, until a shared per-frame driver has its own ADR.
- Under reduced motion every glow shows as a still `border-glow`.
- **Previews:** a "Glows" stage on the Motion page showing every effect at once, on an icon tile and on a small "ground" scene for the world effects.

We will **not** build the soft-interact highlight in this round. It comes later as a VaultUI module, after the anchoring probes, with its own ADR covering the CVars it sets and restores (the nine above are the starting list).

## Owner's answers (2026-12-18)

The owner accepted this ADR on 2026-12-18 with ADR-0045 to ADR-0051, as proposed, with no changes.

## Consequences

- Buttons, auras and later the world-object highlight share one effects API and one look.
- The Lueur-like feature waits for in-game probes; the effects are ready when it comes.
- Four effects depend on the optional media AddOn.
- Glows follow their host's visibility and scale with no extra hooks.

## Alternatives considered

- **Parent glows to `UIParent`:** independent of the host, but a glow stays up when its host hides and ignores the host's scale.
- **Queue anchoring to protected hosts until combat ends:** safe on paper, but proc glows would show after the fight.
- **One global cap:** simpler, but one busy AddOn could starve the others.
- **Build the soft-interact module now:** what the owner wants eventually, but it rests on unverified anchoring and CVar changes.
- **Embed LibCustomGlow:** a known API, but ADR-0021 asks for our own work, and its pixel and autocast glows run per-frame Lua.
- **Use Blizzard's proc-glow atlases:** they exist in the client, but ADR-0021 and the white-texture rule (ADR-0029) point to our own art.
