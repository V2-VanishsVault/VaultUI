# Animated bar effects: a study of Smooth Animated Bars and a secret-safe catalogue for VCL

Research note 19. Status: desk research only; nothing here has run in the game yet. Date: 2026-12-18. Checked against WoW: Forever build 1.60.1.71427 with `bun run api` and `bun run api:grep` (pinned Blizzard source `28a0b34`).

The reference AddOn, Smooth Animated Bars (SAB), was **read to learn only**: none of its code, text or art is copied here or anywhere in the repository, and its techniques are described in our own words, with file references.

Tags: **verified (local)** means read in a file on this machine. **verified (Blizzard source)** means checked in the pinned API docs or UI source. **prior art** means the reference AddOn's own comments say they saw it in game; we have not checked it. **unverified** means our own inference.

## Summary

- **Licence:** Smooth Animated Bars 1.17.0 is under the **MIT License** (2026). Its `Dots.lua` carries code ported from another MIT AddOn (DoesItDie), with that notice kept in the file. Blizzard's art and icons are excluded from the licence. verified (local: `~/Downloads/SmoothAnimatedBars/LICENSE`, `Dots.lua` header). `Liquid.lua` and `Themes.lua` also say they were ported from Smooth Experience Bar, which the LICENSE's third-party notices do not name; probably the same author's earlier AddOn, but unverified. It does not matter to us: we take ideas only. ADR-0019's MIT row would allow reuse with the notice; [ADR-0021](../decisions/ADR-0021-build-our-own-unless-noted.md) (our own work unless an exception ADR) is what rules it out. We take ideas only. ADR-0051 adds a row for it to the sources table.
- **Its core trick is the one to learn:** it never reads health or power. A hidden StatusBar of its own takes the game bar's **secret** value. The effect is drawn on a frame one bar wide, whose right edge is anchored to that hidden bar's fill texture. The client lays out the frame, so the effect always ends where the fill ends. verified (local: `Bars.lua` header and the "mover" setup near line 1386)
- **Everything moving in it is Lua on `OnUpdate`:** a spring simulation of the wavy front, texture coordinates moved every frame, and particle pools. It has **no AnimationGroups at all** (none found in any file). verified (local: grep of all `.lua` files). It spends much of its code on throttling: frame-rate caps, idle rates, staggered updates and change-only widget calls.
- **Our rules rule out that engine** (no per-widget `OnUpdate`; AnimationGroups first). VCL's `CLAUDE.md` also mentions "the one shared ticker", but no such ticker exists in the code yet. verified (local). Most of the *look* can still be built secret-safe with anchors, StatusBars, curves and engine-run AnimationGroups. What cannot be built is **physics driven by the value**: wave height, slosh by fill speed, particles only on a loss, or speed tied to how full the bar is.
- **Our `VCL.Animate` lacks three things for bars:** texture scrolling (the `TextureCoordTranslation` animation type), groups that run several animations together, and a "stop ambient loops" meaning for reduced motion (plus a once-only start delay for pools, section 3). VCL has no Bar or StatusBar component yet; PLAN lists health, power and cast bars as later game kits. verified (local: `contracts/Components/`, `docs/plan/PLAN.md`)
- **The proposal:** 20 original bar effects (section 4). None runs per-frame Lua. Several depend on facts not yet checked in game.

## 1. What Smooth Animated Bars offers, in our words

| Effect | What the player sees | How it is built | Files |
| --- | --- | --- | --- |
| Liquid fill | The bar's fill becomes a glowing liquid: a dark-to-bright body, a wobbling front with a bright edge, drifting veins and clouds inside, and light from the middle | Hides the game's fill (alpha 0). Draws a body texture with a horizontal two-color `SetGradient`. The front is 6 to 15 horizontal slices, each a solid strip whose length a spring-mass model sets every step (stiffness, damping, coupling between neighbouring slices, idle wobble, a fixed 1/120 s step). A bright additive edge sprite sits on each slice's end. Inside are seven layers: five from tileable 256×64 strips (dark and light clouds, a core glow, two swirls) and two shading layers from a 4×64 ramp. Their texture coordinates are moved in Lua each update. Only three layers (the dark clouds and the two shading layers) get a "cap" texture per slice so they follow the wavy front; the four additive layers stop at the rearmost point of the front | `Liquid.lua` |
| Waves and stirring | Any change to the bar ripples the front and stirs up bubbles and motes | Health and power events call a "stir": a splash of set strength at the front. It **cannot tell a gain from a loss** (its header says so), so every change looks the same | `Bars.lua` |
| Swirls | Veins of light flow through the liquid | Two copies of a swirl texture, `ADD` blended, at different offsets and flow directions, scrolled per frame | `Liquid.lua` |
| Bubbles, motes, ambient particles | Bubbles rise, motes fly off the front, and per-theme embers, snow, leaves or stars drift | Fixed pools (36 bubbles, 64 motes) of small sprites (the bubble texture is 64×64, the mote 32×32), drawn a few pixels to about 14 px wide. Each update moves them with buoyancy, drag, sideways wander, spin and twinkle | `Liquid.lua` |
| Lightning | Arcs flash inside the liquid, more often after changes | Eight arc shapes in one 256×256 sprite, plus a glow sprite. Changes build a "charge" that raises the flash rate | `Liquid.lua` |
| Rage fury | A warrior's rage liquid gets hotter and wilder as rage fills | A second liquid follows the first one's front. **Its alpha comes from the client:** `UnitPowerPercent(unit, nil, false, curve)` with a `C_CurveUtil` linear curve returns a secret 0–1 value, which goes straight to `SetAlpha`. Polled every 0.05 s | `Bars.lua` |
| Themes | 29 registered themes, Class Color and Faction among them | Data tables: colors, physics, swirl, clouds, flicker, lightning, bubbles, particles. Class themes read the class only when it is not secret | `Themes.lua` |
| Shield | An absorb shield shows as a band of golden glass at the health's front; hits flare it; at the end it shatters | Absorb amount from the client's heal-prediction calculator (`CreateUnitHealPredictionCalculator`, `UnitGetDetailedHealPrediction`, `GetDamageAbsorbs`: secret). That feeds a hidden **reverse-fill** bar anchored at the health front. Hits are `UNIT_COMBAT` "ABSORB" actions (the amount is secret, the action is not) | `Shield.lua` |
| Soul | After Power Word: Shield, the front turns to ash, warms to gold, and flashes when the debuff ends | Timed by the AddOn (auras are secret in combat); the aura is read only out of combat | `Soul.lua` |
| DoT marker | Damage your DoTs will still deal "eats" into the target's health; a skull slides in if they will kill it | DoT damage tracked from the player's own casts and `UNIT_COMBAT` amounts (its header says those amounts are readable; Blizzard's docs flag `UNIT_COMBAT`'s `amount` as a secret value, so that is prior art only, unverified by us). **The client does the comparison:** a running total feeds reverse-fill bars on the bar's secret range. The kill icon rides the fill edge of a very long StatusBar (range = secret health, value = damage) behind a window the icon's size | `Dots.lua`, `Marker.lua` |
| Heal prediction | Your own incoming heals, HoTs, bandages and food show as liquid ahead of the health | Totals from the player's own casts, drawn with forward-fill bars anchored at the health front. The game's own prediction bar is set to alpha 0 | `Heals.lua`, `HealMarker.lua` |
| Cast bar | Liquid inside cast bars: gold for a cast, green for a channel, red when interrupted | The hidden bar copies the cast bar's value every frame. The look is chosen from **event names**, not arguments (which can be secret) | `CastBar.lua` |
| Preview | A setup wizard with rebuilt frames that loop fake hits and heals | Plain values the AddOn owns, so nothing is secret. One `OnUpdate` per preview | `Preview.lua` |

All rows: prior art, verified (local) by reading the files.

### Secret values: how it copes (verified (local) unless tagged)

- A hidden proxy StatusBar takes `GetMinMaxValues` and `GetValue` from the game bar, secret or not, with `Enum.StatusBarInterpolation.ExponentialEaseOut` for smoothing. The enum has two values, `Immediate` and `ExponentialEaseOut`. verified (Blizzard source)
- `StatusBar:SetValue` accepts secrets from AddOn code, and so do `Frame/Region:SetAlpha`, `Region:SetVertexColor` and `StatusBar:SetStatusBarColor`. verified (Blizzard source)
- Battleground plates and raid frames can give a **secret bar color**. The AddOn then draws the liquid white and lays a texture tinted with the secret color over it, so the client does the coloring.
- `GetAlpha`, `IsVisible`, `GetEffectiveAlpha` and frame sizes can answer with secrets. Every such answer is checked with `issecretvalue`, often under `pcall`.
- Raid and cast bars get a mask instead of a clip frame: its comments say a clipping frame is drawn outside the bar's own texture layers, so its children cannot sort among them. prior art (`Bars.lua`, the mover setup). This matters for our rider and window overlays (section 3).
- Anchoring its own frames to the proxy's fill texture works in game. prior art (their comments say they saw it). Our ADR-0016 rule 9 still applies: such frames can have secret anchoring, so we never measure them.

### Cost notes from the reference (prior art: their own measurements)

They give about 1.9 µs per widget call in game, and about 1,300 calls a frame for player and target in combat, counted with their own benchmark harness, before they optimised. This led to setting a size, texture coordinate or color only when it changed, a 60 fps animation cap, a 20 fps idle rate, raid rates by count, staggered updates, and sleeping hidden bars. That engineering is the price of doing liquid physics in Lua.

### Media (verified (local), file list and sizes only)

37 TGA files, all uncompressed 32-bit (type 2), 1,373,082 bytes in all (about 1.3 MiB): eleven 256×64 pattern strips (65,554 bytes each, which is 256 × 64 × 4 plus the 18-byte header), 32×32 and 64×64 sprites, a 4×64 ramp, a 32×48 front-edge sprite, a 256×256 sheet of eight arcs, 512-wide shield strips and 256×32 plate masks. **We do not use these files.** `scripts/textures.ts` already makes seeded noise and stripes; new patterns belong there ([ADR-0029](../decisions/ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md): white textures, tinted at run time; catalogue in [research 20](20-procedural-texture-catalogue.md)).

## 2. Our side: what we have and what the rules allow

- `Core/Animate.lua` covers fade, scale, slide, rotate, color (vertex color), flipbook and path. It uses **one animation per AnimationGroup**, keyed per region and key, kept in a weak table. Durations come from motion tokens or seconds. Under reduced motion, fades and colors jump to their end and the other kinds are skipped. It refuses forbidden regions, and protected frames in combat. verified (local)
- `Core/Secrets.lua` offers `IsSecret`, `Plain`, `Number`, `ShowValue(statusBar, v)`, `ShowText`, `CanMeasure`. ADR-0016 rules 7–9: all secret handling lives there; secrets go only to setters that accept them; never measure a region that may be secret. verified (local)
- Rules on frame updates: no `OnUpdate` script per widget; use events, `C_Timer`, AnimationGroups, or "the one shared ticker" (`.claude/rules/forever-lua.md`). ADR-0012 also bans `OnUpdate` hook points. **The shared ticker is named but not built.** verified (local)
- `Pages/Motion.lua` (VaultUI) plays six effects on one tile with duration, smoothing and loop choices. verified (local)
- `TextureCoordTranslation` is a real animation type. Blizzard's XML uses it (for example `Blizzard_AnimaDiversionUI/AnimaDiversionDataProvider.xml`), and `AnimTextureCoordTranslation:SetOffset(u, v)` is documented. verified (Blizzard source). No Blizzard code creates it from Lua with `CreateAnimation("TextureCoordTranslation")`, so that is unverified, the same open question as `VertexColor` in research 16.

### Secret-safety of the levers (verified (Blizzard source) through `bun run api`)

| Lever | Takes a secret from AddOn code? | Meaning for bars |
| --- | --- | --- |
| `StatusBar:SetValue(v, interpolation)` | Yes | The bar can be driven by health or power; the interpolation argument is never secret |
| `Frame/Region:SetAlpha` | Yes | A layer's strength can follow a curve evaluated on secret health |
| `Region:SetVertexColor`, `StatusBar:SetStatusBarColor` | Yes | A secret color can tint |
| `SetAlphaFromBoolean`, `C_CurveUtil.EvaluateColorValueFromBoolean` | Yes | Show or hide by a secret yes/no |
| `UnitHealthPercent(unit, usePredicted, curve)`, `UnitPowerPercent(unit, type, unmodified, curve)` | Return secrets (health always) | Evaluate a curve on the share, then hand the result to `SetAlpha` |
| `AnimGroup:SetAnimationSpeedMultiplier` | **No** (untainted only) | Animation speed **cannot** follow health or power |
| `AnimTextureCoordTranslation:SetOffset` | **No** | Scroll distance **cannot** follow the value |
| `StatusBar:SetTimerDuration` | **No** (untainted only) | A secret duration cannot drive a bar |
| `Frame:SetClipsChildren(bool)` | Takes a plain boolean | Fine: we pass `true` |
| `UNIT_HEALTH(unitTarget)`, `UNIT_ABSORB_AMOUNT_CHANGED(unitTarget)` | The payload is the unit token | We learn *that* it changed, never by how much or which way |
| `CreateUnitHealPredictionCalculator`, `GetDamageAbsorbs`, `GetIncomingHeals` | Amounts are numbers not flagged never-secret, and the calculator has `HasSecretValues` (treat them as secret). `UnitGetDetailedHealPrediction` takes `UnitTokenPvPRestrictedForAddOns` | Absorb and incoming-heal bars, through StatusBars; call under `pcall` |
| `LuaColorCurveObject:Evaluate(x)` | **No** (untainted only) | A color curve cannot be evaluated on a secret share in our code; only `UnitHealthPercent` with a curve argument could, and whether it takes a color curve is open (probe 4) |

### Doable versus not doable

| Want | Doable? | Why |
| --- | --- | --- |
| Effect that ends exactly at the fill edge | Yes | Anchor to `GetStatusBarTexture()` of a bar fed the secret value; the client lays it out (prior art: SAB does it in game) |
| Smooth fill motion | Yes | `ExponentialEaseOut` interpolation, built in |
| Showing a lost chunk and a gained chunk | Yes | Stacked bars with and without easing, plus a clip frame (#2). Partly unverified: clipping to a secret-anchored rectangle |
| Glow or pulse that appears below a threshold | Yes | Curve → `SetAlpha` (#10) |
| Calmer or more frantic look by value | Yes, by crossfade | Two looping layers at fixed speeds, their alphas from two curves (#11). Changing the speed directly is not allowed |
| Color by value | Yes, by crossfade | Stacked tinted layers with curve alphas (#13). A color curve fed straight into a tint is unverified |
| Wave height or slosh from the value or its speed | **No** | It would mean reading or differencing a secret |
| Particles only on loss, or only on gain | **No** in Lua | Direction cannot be known. #2 shows direction visually; #18 limits particles to the chunk (unverified) |
| Spring-physics front, flying particles with drag, travelling lightning | Not without per-frame Lua | Needs a frame-by-frame simulation: a shared ticker with its own ADR, at measured cost. Values stay secret, so even the ticker could only animate the look, not react to the amount |
| Animating the fill texture's own texture coordinates | Unverified, avoid | The StatusBar sets its fill's texture coordinates itself. Put animated layers on textures of our own instead |

## 3. Shared building blocks for the catalogue

- **Front-anchored overlay** (the "rider"): our own frame, one bar wide, right edge on the fill texture's right edge, clipped by a frame from the bar's left edge (`SetClipsChildren(true)`), or cut by the bar's mask. Its textures keep their pixel size as the bar moves, so patterns travel with the front.
- **Fill-clipped overlay** (the "window"): textures span the whole bar and a clip frame runs from the bar's left edge to the fill's right edge, so patterns stay still while the fill reveals more or less of them.
- **Curve strengths:** one `C_CurveUtil.CreateCurve()` per effect at load. Then on `UNIT_HEALTH` or `UNIT_POWER_UPDATE` (coalesced with `C_Timer.After(0)`), `SetAlpha(UnitHealthPercent(unit, true, curve))`. Event-driven Lua, nothing per frame.
- **AnimationGroups** on our own textures for all motion. Random start delays are set once at build time, so pooled sprites look unsynchronised.
- **Animate additions this needs** (a contract change first; additions only):
  1. a `scroll` kind (`TextureCoordTranslation`, offsets `u`, `v`; seamless with `loop = "REPEAT"` and a one-tile offset; under `pcall`, like color);
  2. compound groups (for example alpha and translation in one group) so a bubble rises and fades together;
  3. an `ambient = true` flag: reduced motion *stops* the loop and leaves the layer still, instead of jumping;
  4. a way to set a start delay once for pools.
- **New textures** in `scripts/textures.ts`, white with strength in alpha: tileable flow noise, caustic cells, diagonal hatch, a soft front glow, a wave-edge strip, a dot and a spark sprite ([research 20](20-procedural-texture-catalogue.md)).

## 4. Proposed catalogue (original designs; working names)

Cost key: **Free** = native StatusBar or anchors only. **Low** = 1–2 textures, 1–2 animations. **Medium** = a pool of 6–12 sprites or 3+ bars. **Event** = Lua only on game events. None of these runs Lua every frame.

| # | Name | What it looks like | Technique | Cost | Secret-safe? |
| --- | --- | --- | --- | --- | --- |
| 1 | **Glide** | The fill eases to each new value instead of jumping | `SetValue(v, ExponentialEaseOut)` | Free | Yes. verified (Blizzard source) |
| 2 | **Wake** | Damage leaves a fading chunk in a loss color that drains away; heals show a bright chunk that the fill grows into | Bottom: eased bar in the loss color. Middle: instant bar in the gain color. Top: the main fill, which is the eased bar clipped to the instant bar's fill edge | Medium (3 bars, 1 clip) | Yes by design. Clipping to a secret-anchored edge: unverified |
| 3 | **Drift** | A soft pattern flows slowly along the fill, like a current | Tileable white noise, `REPEAT` wrap, `scroll` kind looping horizontally, `ADD` at low alpha, in a fill-clipped overlay | Low | Yes. Lua `TextureCoordTranslation`: unverified |
| 4 | **Undertow** | Two layers move at different speeds and angles, giving depth | Two Drift layers, one darkened and one `ADD`, opposite directions and different periods | Low | Yes (same caveat) |
| 5 | **Fizz** | A few small bubbles rise through the filled part and fade | Pool of 6–8 dot sprites in a front-anchored overlay, each with a looping group (translate up, fade out), random delays and x positions set at build | Medium | Yes: placement is by anchors only |
| 6 | **Beacon** | A soft glow sits on the leading edge and breathes | Glow sprite anchored to the fill's right edge, looping alpha with `BOUNCE` | Low | Yes |
| 7 | **Ripple Edge** | The leading edge undulates like a liquid surface | A narrow wave-silhouette strip on the fill edge, scrolled vertically, or an 8-frame flipbook | Low | Yes. It cannot react to the size of a change |
| 8 | **Gleam** | A diagonal shine sweeps across the bar every few seconds | Highlight band in a fill-clipped overlay; looping translation across a fixed bar width with a start delay as the pause | Low | Yes: the distance is the bar's width, not the value |
| 9 | **Ping** | Any change makes the leading edge flash and swell briefly | On `UNIT_HEALTH` or `UNIT_POWER_UPDATE` (coalesced), play a one-shot scale plus alpha on an edge sprite. Same look for gain and loss | Low + Event | Yes: the event payload is just the unit |
| 10 | **Redline** | Below a set share, a warning glow pulses over the bar; it fades out as the value recovers | Looping pulse layer whose `SetAlpha` comes from `UnitHealthPercent(unit, true, curve)`, set on each health event | Low + Event | Yes: the client compares |
| 11 | **Heartbeat** | Calm breathing at high values, a fast throb when low | Two looping layers at fixed speeds with complementary curve alphas | Low + Event | Yes |
| 12 | **Brim** | When the bar is full or nearly full, sparkles run along it | A sparkle Drift and Gleam layer whose alpha comes from a step curve | Low + Event | Yes |
| 13 | **Spectrum** | The fill color slides from healthy to warning to danger as it drops | Three stacked fill layers tinted from tokens; each alpha from its own curve, so they crossfade | Low + Event | Yes |
| 14 | **Barber** | Diagonal stripes march along the fill: busy, channeling, pending | `stripes.tga` (already ours) scrolled diagonally, fill-clipped | Low | Yes |
| 15 | **Aegis** | An absorb shield shows as a glassy band with a lit rim at the front | Calculator absorbs → reverse-fill StatusBar anchored at the health edge; Drift strands plus a rim glow; one-shot flash on `UNIT_ABSORB_AMOUNT_CHANGED` | Medium + Event | Yes in design. Calculator use from our code: unverified |
| 16 | **Mend** | Incoming heals show as a soft, pulsing segment ahead of the health | Calculator incoming heals → forward-fill bar anchored at the health edge, slow alpha pulse and Drift | Medium + Event | Same as #15 |
| 17 | **Lantern** | A gentle breathing of the fill's brightness while idle | Additive highlight copy of the fill shape (fill-clipped), looping alpha 0 ↔ 0.15 | Low | Yes |
| 18 | **Embers** | During a loss, a few sparks fly up out of the chunk being lost | Spark pool placed in a clip frame between the instant bar's edge and the eased bar's edge from #2. Shown for a second after each health event | Medium + Event | Yes in design. A clip frame with crossed anchors: unverified |
| 19 | **Reel** | A hand-made animated texture plays inside the fill | 4×4 sprite sheet with the flipbook kind in a front-anchored overlay | Medium (texture memory) | Yes. Flipbook inside a clipped child frame: unverified |
| 20 | **Finale** (cast bars) | Completing a cast flashes the bar; an interrupt cracks it red and fades it | Event names only (`UNIT_SPELLCAST_SUCCEEDED`, `_INTERRUPTED`, `_FAILED`), never arguments. One-shot groups on overlay sprites | Low + Event | Yes: event names are not secret |

**Suggested first set:** #1, #2, #3, #6, #8, #9, #10 and #14. Together they give most of the "alive" look for a few textures each, and they exercise every new lever: scroll, front anchoring, clipping, curves and events.

**Reduced motion:** Glide, Wake and Spectrum stay (they carry information). Every ambient loop (#3–8, #11, #12, #14, #17, #19) stops and its layer stays still. One-shots (#9, #20) become a short alpha change, or are skipped.

**Where to try them:** a "Bars" stage on the Motion page, driven by plain values first (a slider), then by real health.

## Revision after review (2026-12-18)

- **Names.** Several working names above repeat names used by the references: Fizz (SAB's rising bubbles), Drift (TrueTextures' motion), Ripple (SAB and Lueur), Beacon (Lueur). Heartbeat was also used twice, here and in research 21. The spec ([vcl-media.md](../plan/vcl-media.md) section 6.3) gives every effect a kebab-case id and new names; the designs are unchanged.
- **Feeding the value.** Wake needs its own eased and instant bars fed the same value as the caller's bar. The spec adds `VCL.BarEffects.SetValue` and lets unit sources feed themselves with `UnitHealth` and `UnitHealthMax` (both go straight to setters that accept secrets). Glide becomes the `smooth` option of that call, not an effect.
- **Curve alpha and alpha animations do not mix on one region.** A secret passed to `SetAlpha` gives the object `Enum.SecretAspect.Alpha`: verified (Blizzard source), `bun run api SetAlpha`. That a playing Alpha animation overrides the region's alpha is not in the API docs: unverified (see Verification). The separate-region rule is safe either way. The spec puts the curve alpha on a container frame VCL never reads and the animation on a child texture (Redline, Throb, Brim, Breathe).
- **PvP units.** `UnitHealthPercent` and `UnitPowerPercent` take `UnitTokenPvPRestrictedForAddOns`. verified (Blizzard source). Unit sources call them under `pcall` and fall back to a still look.

## Revision 2026-12-19

- **Lua-created `TextureCoordTranslation` on build 1.60.1.71542.** `CreateAnimation("TextureCoordTranslation")` returns an animation, but it has no `SetOffset`, so it can never move. This answers open question 1 for that build: VCL treats it as refused. Source: the game build 71542, as recorded in `VaultComponentsLib/Core/Animate.lua`; the Probes section's A1 line is still to be copied into the work log (in-game smoke, "Report link, Clear all and Motion Sickness", step 2). verified (client)
- **Refusal is silent now.** `VCL.Animate.Play` and `Group` return nil for a refused scroll without reporting an error, and every later scroll returns nil too. Probe A1 on VaultUI's Testing page shows the client's answer instead. The bar effects that scroll (`current`, `undertow`, `wavefront`, `barber`) use their tiled `Translation` fallback ([vcl-media.md](../plan/vcl-media.md), section 6.3). verified (local)

## Open questions (probes)

1. Does `CreateAnimation("TextureCoordTranslation")` work from AddOn code, and does it loop seamlessly with `REPEAT` wrap? (Answered for build 1.60.1.71542, see Revision 2026-12-19: it is created without `SetOffset`, so no.)
2. Can our frame anchor to the fill texture of a StatusBar fed a secret value, and does it render correctly? Is its anchoring then secret?
3. Does `SetClipsChildren` clip correctly when the clip frame's edges are anchored to secret-sized regions, including crossed anchors (#18)?
4. Does `UnitHealthPercent` accept a color curve (`CreateColorCurve`), and can its result go to `SetVertexColor`? The docs type its `curve` argument as `LuaCurveObjectBase` and do not say whether a color curve is one.
5. Do `CreateUnitHealPredictionCalculator` and `UnitGetDetailedHealPrediction` work from our code for the player, party and target?
6. What does an idle bar with 3–4 looping AnimationGroups cost with 40 raid frames, compared with nothing? Measure it before deciding whether a shared ticker is ever needed.
7. Do `UNIT_HEALTH` and `UNIT_POWER_UPDATE` fire often enough in combat to keep curve-driven layers (#10–13) current, or do they need `UNIT_POWER_FREQUENT`?
8. Should a shared ticker (named in `addons/VaultComponentsLib/CLAUDE.md` but not built) exist at all? It needs an ADR.
9. Does a playing Alpha animation replace the region's own alpha, or multiply with it? Either answer keeps the separate-region rule; the answer only changes how a container's curve alpha and a child's pulse combine.

## Sources

- prior art, read only: `~/Downloads/SmoothAnimatedBars/` — `LICENSE`, `SmoothAnimatedBars.toc`, `Liquid.lua`, `Bars.lua`, `Themes.lua`, `Shield.lua`, `Soul.lua`, `Dots.lua`, `Marker.lua`, `Heals.lua`, `HealMarker.lua`, `CastBar.lua`, `Preview.lua`, `Media/` (names and sizes only).
- verified (local): `addons/VaultComponentsLib/Core/Animate.lua`, `Core/Secrets.lua`, `contracts/VaultComponentsLib.lua` (AnimSpec and AnimateApi), `addons/VaultComponentsLib/CLAUDE.md`, `addons/VaultUI/Pages/Motion.lua`, `scripts/textures.ts`, `.claude/rules/forever-lua.md`; ADR-0012, ADR-0016, ADR-0019, ADR-0021, ADR-0029; [research 16](16-textures-gradients-animation.md).
- verified (Blizzard source), `bun run api` (build 1.60.1.71427): `StatusBar:SetValue`, `Enum.StatusBarInterpolation`, `Frame:SetAlpha`, `Region:SetVertexColor`, `StatusBar:SetStatusBarColor`, `SetAlphaFromBoolean`, `C_CurveUtil.CreateCurve`, `CreateColorCurve`, `EvaluateColorValueFromBoolean`, `LuaColorCurveObject:Evaluate`, `UnitHealthPercent`, `UnitPowerPercent`, `UnitHealthMissing`, `AnimTextureCoordTranslation:SetOffset`, `AnimGroup:SetAnimationSpeedMultiplier`, `StatusBar:SetTimerDuration`, `Frame:SetClipsChildren`, `UNIT_HEALTH`, `UNIT_ABSORB_AMOUNT_CHANGED`, `CreateUnitHealPredictionCalculator`, `UnitHealPredictionCalculator:GetDamageAbsorbs`, `UnitGetDetailedHealPrediction`.
- verified (Blizzard source), `bun run api:grep`: `TextureCoordTranslation` (`Blizzard_AnimaDiversionUI/AnimaDiversionDataProvider.xml`), `AnimatedLossBar` (`Blizzard_UnitFrame/Mainline/UnitFrame.lua`).

## Verification

Adversarial fact-check, 2026-12-18. Goal: try to refute each tagged claim. Nothing was run in the game client. API facts were re-checked with `bun run api` and `bun run api:grep` against the pinned source (`28a0b34`, build 1.60.1.71427). The reference AddOn was re-read in `~/Downloads/SmoothAnimatedBars/` (read only; nothing copied). Texture sizes were read from the TGA headers and recomputed from width × height × 4 + 18. The note has no `official` or `community` claims, so no web check was needed.

### Confirmed

- Licence: MIT, 2026, version 1.17.0 (`.toc`); DoesItDie notice in `Dots.lua`; Blizzard art and icons excluded (LICENSE third-party notices).
- No AnimationGroups anywhere in SAB (no `CreateAnimationGroup` or `CreateAnimation` in any `.lua` file); the mover frame is one bar wide and anchored to the proxy's `GetStatusBarTexture()` (`Bars.lua` near line 1386).
- Liquid numbers: 6 to 15 slices, fixed 1/120 s step, pools of 36 bubbles and 64 motes, an 8-arc bolt sheet; the stir cannot tell a gain from a loss (`Bars.lua` header); Rage fury uses a linear `C_CurveUtil` curve through `UnitPowerPercent` into `SetAlpha`, polled every 0.05 s.
- Cast bar look chosen from `UNIT_SPELLCAST_*` event names; the cast bar's hidden bar copies the value every frame.
- Every API row in the secret-safety table: `StatusBar:SetValue` and `SetMinMaxValues` (secrets allowed from AddOn code, interpolation never secret), `Enum.StatusBarInterpolation` (`Immediate` = 0, `ExponentialEaseOut` = 1), `Frame/Region:SetAlpha` (adds `SecretAspect.Alpha`), `SetVertexColor` and `SetStatusBarColor`, `SetAlphaFromBoolean`, `EvaluateColorValueFromBoolean`; `SetAnimationSpeedMultiplier`, `AnimTextureCoordTranslation:SetOffset`, `SetTimerDuration` and `SetClipsChildren` are untainted-only; `UnitHealthPercent` always returns secrets, `UnitPowerPercent` when power is restricted, and both take `UnitTokenPvPRestrictedForAddOns`; `UNIT_HEALTH` and `UNIT_ABSORB_AMOUNT_CHANGED` carry only the unit.
- `TextureCoordTranslation` is used in Blizzard XML (`AnimaDiversionDataProvider.xml`, `MarchingAnts.xml`, `Blizzard_NamePlates.xml` and others) and is in `UI.xsd`; Blizzard Lua calls `CreateAnimation` only with `"Alpha"` and `"Translation"`, so creating it from Lua stays unverified. `AnimatedLossBar` is in `Blizzard_UnitFrame/Mainline/UnitFrame.lua`.
- Our side: `Core/Animate.lua` kinds, one group per region and key in a weak-keyed table, reduced motion jumping fades and colors and skipping the rest; `Core/Secrets.lua` functions (it also has `String` and `CanKey`); the shared ticker is named in `.claude/rules/forever-lua.md` and `addons/VaultComponentsLib/CLAUDE.md` but exists nowhere in the code; no Bar component; PLAN's game kits; the Motion page's six effects; `stripes.tga` and the seeded noise in `scripts/textures.ts`; ADR-0012's ban on `OnUpdate` hook points; ADR-0016 rules 7 to 9.

### Corrected

- Liquid layers: not "seven layers of 256×64 textures, each with a cap per slice". Five use 256×64 strips and two use the 4×64 ramp; only three layers have caps.
- Particle sprites: the bubble texture is 64×64, not 32×32.
- Themes: 29 registered, Class Color and Faction included, not "about 30 plus" those two.
- Cost notes: the 1,300 calls a frame were counted with SAB's own benchmark harness; only the 1.9 µs figure is given as in game.
- Media: added the byte sizes (1,373,082 bytes, all uncompressed 32-bit) and the missing shapes (64×64 sprites, 512-wide shield strips, 256×32 plate masks); eleven 256×64 strips.
- "A playing Alpha animation overrides the region's alpha" was tagged verified (Blizzard source); the API docs do not say it. Retagged unverified and added as probe 9. The secret-alpha half is confirmed.
- Added: `LuaColorCurveObject:Evaluate` takes secrets only from untainted code; `GetIncomingHeals` and the PvP restriction on `UnitGetDetailedHealPrediction`; `UNIT_COMBAT`'s `amount` is flagged secret in the docs, against SAB's claim that its amounts are readable; SAB uses masks, not clip frames, on raid and cast bars because a clip frame's children cannot sort among the bar's textures; `Liquid.lua` and `Themes.lua` say they were ported from Smooth Experience Bar, which the LICENSE does not name.

### Still unverified

- Everything in the Open questions: Lua-created `TextureCoordTranslation`, anchoring to a secret-fed fill texture, clipping to secret-anchored edges, a color curve in `UnitHealthPercent`, the heal-prediction calculator from our code, the cost of looping groups on 40 frames, event frequency in combat, and how Alpha animations combine with a region's alpha.
- SAB's in-game claims (anchoring works, 1.9 µs per call) remain prior art.
