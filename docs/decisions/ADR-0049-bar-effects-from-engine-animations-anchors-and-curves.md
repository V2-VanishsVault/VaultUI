# ADR-0049: Bar effects from engine animations, anchors and curves, with no per-frame Lua

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** The owner, 2026-12-18, on an agent's proposal (see "Owner's answers")
- **Related:** ADR-0012, ADR-0016, ADR-0034, ADR-0048, ADR-0050, ADR-0051, [research 19](../research/19-animated-bar-effects.md), [the media spec](../plan/vcl-media.md)

## Context

The owner asked for a variety of our own bar animations, with Smooth Animated Bars (SAB) as inspiration and without copying it. Research 19 found:

- SAB's liquid look (a wave front driven by spring physics, scrolling layers, particle pools, lightning) is Lua that runs every frame, with much throttling. Our rules forbid per-widget `OnUpdate` scripts, and no shared ticker exists.
- Health is always a **secret value** on Forever, and power nearly always: an AddOn may show it but not read, compare or do arithmetic on it. SAB itself cannot tell a gain from a loss.
- Much of the look can still be built safely: StatusBars accept secrets, our frames can anchor to a bar's fill edge, the client can evaluate a curve on a secret share (`UnitHealthPercent(unit, true, curve)`) and the result can go to `SetAlpha`, and engine AnimationGroups run without Lua.
- A secret passed to `SetAlpha` gives the object a secret alpha aspect (`Enum.SecretAspect.Alpha`), so its later alpha reads are secret. Whether a playing Alpha animation then replaces or multiplies the region's alpha is unverified (spec probe A9). Either way the two would fight, so curve alpha and alpha animations need separate regions.
- Not doable: anything driven by the size, speed or direction of a change (wave height, slosh, particles only on loss), and animation speed or scroll distance that follows the value (`SetAnimationSpeedMultiplier` and `SetOffset` refuse secrets from AddOn code).

## Decision

We will build bar effects in VCL, contract 0.8, without per-frame Lua.

- **`VCL.Animate` additions:** a `scroll` kind (`TextureCoordTranslation`), compound groups (several animations in one group), an `ambient` flag (reduced motion stops the loop and leaves the layer still), a cancellable per-instance start delay for pools, and a `speed` multiplier set at start.
- **`VCL.BarEffects`** (named to match `VCL.Glow` and `VCL.Animate`): attaches effects, by kebab-case id, to a StatusBar the caller owns. Each effect is built from our own textures, anchors to the fill edge, clip frames, curve-driven alpha on a container frame VCL never reads, and AnimationGroups on child textures.
- **Feeding the value.** `VCL.BarEffects.SetValue(bar, value, min, max, smooth)` passes the value (secret or not) to the caller's bar and to the effects' own bars; `smooth` uses the client's eased interpolation (the old "Glide"). A `{ unit }` source instead feeds itself with `UnitHealth` and `UnitHealthMax` or the power equivalents, straight into setters that accept secrets. Nothing reads, compares or stores the value. Hooking the caller's `SetValue` is not used.
- **First round, 14 effects**, with new names (research 19's working names clashed with the references): `wake`, `current`, `undertow`, `updraft`, `edge-lamp`, `wavefront`, `sheen`, `ping`, `redline`, `throb`, `brim`, `spectrum`, `barber`, `breathe`. Each has a localised label and a documented default period that errs on the slow side.
- **Presets:** data-only combinations of effects, a `bar` texture and a tint (Molten, Frost, Arcane, Verdant, Void, Holy, Class color), listed by `VCL.BarEffects.Presets()`. Presets that use media textures say so.
- **Caps:** at most 3 effects per bar and 200 running AnimationGroups across all bars until probe A6 measures the real cost; ambient groups stop when their bar hides.
- **Only built effects are listed.** Aegis and Mend (heal prediction), Embers (crossed clip frames), Reel (flipbook) and Finale (cast bars) get ids when they are built, as minor additions. Ids are public surface once released.
- **Not built:** spring-physics fronts, value-driven particles, value-driven speed. A shared per-frame driver would need its own ADR, and even then could not react to secret values.
- **Previews:** a "Bars" stage on the Motion page that shows every effect at once on small bars, plus the `bar` textures with their LibSharedMedia names.

## Owner's answers (2026-12-18)

The owner accepted this ADR on 2026-12-18 with ADR-0045 to ADR-0051, as proposed, with no changes.

## Consequences

- Bars look alive at engine cost: no Lua runs per frame, whatever the number of bars.
- The look reacts to thresholds (low health), not to the size of each hit. That is an honest limit of secret values, stated in the docs.
- Callers must feed values through `SetValue` or use a unit source; an effect cannot follow a bar it is not told about.
- The contract grows (ADR-0034: additions only, marked "since contract 0.8"), in a new "Effects" surface.

## Alternatives considered

- **Copy SAB's approach with a shared ticker:** the richest look, but per-frame Lua at measured cost, against our rules, and still blind to secret values.
- **Reuse SAB's code under MIT:** ADR-0019's MIT row would allow it, but ADR-0021 asks for our own work.
- **Hook the caller's `StatusBar:SetValue`:** no extra call for callers, but a method hook needs ADR-0016 rule 1's comment and in-game check for every bar, and fails on bars we do not know about.
- **Advertise future effects now with a `needs = "probe"` flag:** callers see the plan, but a failed probe would force removing a released name, which is breaking.
- **Build effects into a future Bar component only:** cleaner later, but there is no Bar component yet.
