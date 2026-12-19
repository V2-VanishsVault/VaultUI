# Lueur, glows and alerts: what WoW: Forever can do, and an effects catalogue for VCL

Research note 21. Status: desk research only; nothing has been run in the game. Date: 2026-12-18; fact-checked the same day (see Verification). Checked against the pinned Blizzard UI source in `.cache/wow-ui-source/` (branch `forever`, build 1.60.1.71427).

Lueur and LibCustomGlow were studied **to learn only**. No code, text or art from them, from `~/Downloads`, or from Blizzard was copied. Techniques are described in our own words, with file references (ADR-0019, ADR-0021).

## Summary

- **Lueur is not a proc-glow AddOn.** It puts a glow on the **world object** you are about to interact with: an ore vein, herb, chest, fishing bobber or quest object. It uses the game's soft targeting (the Interact key), so only one object glows at a time. It is made for WoW: Forever 1.60.1 and Classic 1.15.9. It is MIT-licensed, at version 2.2.1 (2026-12-06). official: <https://www.curseforge.com/wow/addons/lueur>
- So "features like Lueur" means a **soft-interact highlight**: a 2D effect anchored to the object's nameplate (the floating frame the game draws above a unit or object), tinted by object kind, with a state for each case: out of range, usable, refused. It is not a button glow.
- **Some of this is doable from AddOn code.** `PLAYER_SOFT_INTERACT_CHANGED`, the `softinteract` unit token, `UnitIsGameObject` and `C_NamePlate.GetNamePlateForUnit` all exist in the pinned docs. verified (Blizzard source). Not proven: whether a game-object nameplate exists for our own frame to anchor to, whether it is forbidden in instances, and how Lueur draws "behind the character" or its 3D preview. unverified
- **Blizzard's modern proc glow** is two FlipBook atlases (a 0.7 s birth, then a 1 s loop), each a sheet of 6 × 5 = 30 frames. verified (Blizzard source). Our version needs our own generated flipbook sheets; we do not reuse Blizzard's atlases as our art.
- **Animation types available:** Alpha, Scale, LineScale, Translation, LineTranslation, Rotation, Path, FlipBook, VertexColor, TextureCoordTranslation and RadialProgress. verified (Blizzard source: `UI.xsd`). Blizzard's own code never uses VertexColor or LineTranslation, so they are unproven in practice.
- **Secrets (ADR-0016):** cooldowns and auras can be secret under restrictions. A glow that depends on them must not branch on the value. Use `Region:SetAlphaFromBoolean(secretBool, aTrue, aFalse)`, which accepts secrets from tainted code. `SetShown` and `AnimationGroup:Play` accept secret arguments only from untainted code. verified (Blizzard source)
- **Proposed:** an original catalogue of 18 effects for VCL (section 6), in Edge, Pulse, Particle and World groups. 8 use only existing VCL textures. 10 need new generated textures or flipbook sheets.

## 1. What Lueur is

| Fact | Source |
| --- | --- |
| Highlights the object your Interact key would act on, within 15 yards: ore, herbs, fishing bobber, treasure chests, quest objects; "other" is off by default | official (CurseForge listing) |
| One object at a time, because it relies on soft targeting | official |
| 15 effects, chosen per object kind: Aura, Subtle, Sigil, Brackets, Vortex, Rift, Flame, Storm, Beam, Geyser, Beacon, Orbit, Spirit, Ripple, Sparkles | official |
| Default colors per kind (ore orange, herbs green, quest gold, chests blue, bobber red, other white); every color can be changed, and each kind can have a second color | official |
| States: dim when out of reach, a flash when usable, gray when the game refuses the interaction | official |
| Options: size, brightness, height, range (5 to 15 yards), direction; can render behind the character; 3D preview in its settings | official. How it draws behind the character, and the 3D preview, are unverified (perhaps a ModelScene) |
| Hide in combat, in instances, or on unusable objects; ignore objects by name; bind the Interact key; profiles | official |
| Sets CVars (client settings) while active and restores them on logout or when turned off. The listing names nine: `SoftTargetInteract` (to 3), `SoftTargetNameplateInteract`, `SoftTargetInteractRange` (capped at 15), `SoftTargetInteractArc`, `SoftTargetInteractOnlyInRange` (0), `SoftTargetInteractRangeIsHard` (0), `SoftTargetIconInteract`, `SoftTargetIconGameObject` and `nameplateGameObjectMaxDistance` (60, or the player's larger value). Its page says that without `SoftTargetInteract` there is no nameplate and no glow | official (listing re-read 2026-12-18). The value 3 is `Enum.SoftTargetEnableFlags.Any` (gamepad and keyboard-and-mouse): verified (Blizzard source: `SoftTargetConstantsDocumentation.lua`, `Blizzard_SettingsDefinitions_Frame/Controls.lua`) |
| No local copy in `~/Downloads` (searched by name to depth 4) | verified (local) |
| Similar AddOns exist: Interactglow, Forever Interact (MIT), Soft Interact HUD, Advanced Soft Target (Interact) | community (CurseForge search) |

Takeaway: Lueur's effect names show what players expect: **world-anchored, vertical, ambient effects** (beam, geyser, beacon, spirit, flame, vortex, orbit, ripple, sigil, brackets), not button borders. Our catalogue covers both kinds, with original designs and names.

## 2. Soft-interact building blocks in the pinned client

| Fact | Source |
| --- | --- |
| Event `PLAYER_SOFT_INTERACT_CHANGED` (payload `oldTarget`, `newTarget` GUIDs), marked `SecretWhenUnitIdentityRestricted` | verified (Blizzard source: `UnitDocumentation.lua`) |
| Event `PLAYER_SOFT_TARGET_INTERACTION` | verified (Blizzard source) |
| Unit token type `SoftInteract` (enum value 9) | verified (Blizzard source: `UnitSharedDocumentation.lua`) |
| `UnitIsGameObject(unit)` exists; Blizzard's nameplate health bar uses it to treat game objects differently | verified (Blizzard source: `Blizzard_NamePlates/Blizzard_NamePlateHealthBar.lua`) |
| Blizzard nameplates show an interact icon when the plate's unit is `softinteract` | verified (Blizzard source: `Blizzard_NamePlates.lua` line ~197) |
| `C_NamePlate.GetNamePlateForUnit(unit, includeForbidden)` (secret arguments allowed only when untainted) | verified (Blizzard source: `NamePlateDocumentation.lua`) |
| Blizzard's gamepad code sets `SoftTargetInteract` (to 1, Gamepad), `SoftTargetInteractRange` (20), `SoftTargetIconInteract` and `SoftTargetNameplateInteract` as temporary CVars. It turns soft interact off only while the player is in combat **and** has an attackable target | verified (Blizzard source: `Blizzard_Gamepad/Core.lua`, `Blizzard_GamepadTargeting/TargetLogic.lua`) |
| `SoftTargetInteract` values: `Enum.SoftTargetEnableFlags` None 0, Gamepad 1, Kbm 2, Any 3. Blizzard's "Enable Interact Key" setting switches between Any and Gamepad | verified (Blizzard source: `SoftTargetConstantsDocumentation.lua`, `Blizzard_SettingsDefinitions_Frame/Controls.lua`) |
| A game object gets a nameplate an AddOn frame can anchor to, without taint, in the open world | unverified (probe) |
| Nameplates are forbidden in instances (so the glow cannot attach there) | unverified |
| Changing CVars needs an ADR: it is persistent client configuration that we would have to restore | repository rule (every decision is an ADR) |

Design note: draw on **our own frame** anchored to the nameplate (pooled, parented to `UIParent`). Never put textures or fields on the Blizzard nameplate frame (ADR-0016).

## 3. Blizzard's action-button and screen alerts (learned, not copied)

### ActionButtonSpellAlertManager

`Blizzard_ActionBar/Shared/ActionButtonSpellAlerts.lua`, `.xml`. verified (Blizzard source)

- The first time a button needs an alert, it creates an alert frame 1.4 times the button's size, centered on the button, from a shared template. (The assisted-rotation variant instead fills its frame with `SetAllPoints` and swaps in other atlases.)
- **Birth:** a FlipBook over the atlas `UI-HUD-ActionBar-Proc-Start-Flipbook`: 6 rows × 5 columns = 30 frames over 0.7 s, with `setToFinalAlpha`, then an alpha step to 0. When the birth ends, the loop starts.
- **Loop:** a FlipBook over `UI-HUD-ActionBar-Proc-Loop-Flipbook`, 30 frames over 1 s, repeating. Tiny Alpha steps (0.001 s) at the start swap which texture is visible: a cheap cross-fade inside one group.
- It is driven by `SPELL_ACTIVATION_OVERLAY_GLOW_SHOW` / `_HIDE` (payload `spellID`) and by `C_SpellActivationOverlay.IsSpellOverlayed(spellID)`, which accepts secret arguments only when untainted.
- Two quirks in the pinned source: the template binds `OnShow` as a second `OnHide` script, and the mixin checks `animationPlaying` while the manager sets `playingAnimation`. Do not take this file as proof that the loop restarts on show.

### SpellActivationOverlay (the large screen-edge art)

`Blizzard_FrameXML/SpellActivationOverlay.lua`, `.xml`. verified (Blizzard source)

- `SPELL_ACTIVATION_OVERLAY_SHOW` carries a file ID, a screen location type, a scale and an RGB color.
- Each overlay is a frame from a frame pool (`CreateFramePool`); its texture is mirrored with `SetTexCoord` for the right and bottom positions and tinted with `SetVertexColor` (the event's RGB divided by 255).
- It fades in over 0.2 s and out over 0.1 s. A pulse repeats a Scale of 1.08 then 0.9259 (back to 1), 0.5 s each, with `IN_OUT` smoothing.

### LibCustomGlow (learned only; MIT; not to be bundled)

community: <https://github.com/Stanzilla/LibCustomGlow>, `LibCustomGlow-1.0.lua`

- **Pixel glow:** N thin lines travel round the frame's perimeter. An OnUpdate handler (a function the game calls every frame) turns elapsed time into a position along the perimeter. Cost: one OnUpdate per glowing frame, plus N textures.
- **AutoCast glow:** 4 rings of small sparkles, each ring at its own speed, placed with the same perimeter math in OnUpdate.
- **Button glow:** the older Blizzard look: inner and outer glow layers with Scale+Alpha intro and Alpha outro AnimationGroups, plus a "marching ants" border that steps through texture coordinates on a sprite sheet. The ants are stepped in an OnUpdate handler, so this glow also runs per-frame Lua.
- **Proc glow:** the same two Blizzard flipbook atlases as above, with the FlipBook and Alpha animations created from Lua (`CreateAnimation("FlipBook")`).
- Everything is pooled: frames, textures and masks are reused, never re-created.

Lesson for VCL: the perimeter-walking effects need per-frame Lua. Everything else can run in the engine through AnimationGroups (marching ants included, with TextureCoordTranslation instead of LibCustomGlow's OnUpdate). We leave the perimeter effects out until a shared driver is decided by its own ADR.

## 4. Animation types on the pinned client

All verified (Blizzard source: `Blizzard_SharedXML/UI.xsd`, `Blizzard_APIDocumentationGenerated/SimpleAnim*APIDocumentation.lua`). The counts are files in the pinned source that use each element.

| Type | What it does | Use in Blizzard's source | Glow use |
| --- | --- | --- | --- |
| Alpha | Fades opacity; only alpha can persist after the group ends (`setToFinalAlpha`) | Very common | Breathing, flashes, cross-fades |
| Scale | Scales from an origin; snaps back when the group ends | Common | Pulse, pop, ring expand |
| LineScale / LineTranslation | Line-region variants | 2 files / 0 files | Not needed |
| Translation | Moves by an offset | Common | Ember rise, slide-in |
| Rotation | Rotates around an origin | Common | Rune circle, halo spin |
| Path | Moves through control points, `SMOOTH` or `NONE` curve | 2 files | Orbiting motes |
| FlipBook | Steps through the cells of a sheet: rows, columns, frames, frame width and height | 44 files | Proc bursts, flames |
| TextureCoordTranslation | Scrolls texture coordinates (`offsetU`, `offsetV`) | 9 files | Marching ants, energy scroll |
| VertexColor | Animates tint between two colors | 0 files in XML, not created from Lua anywhere | Color shift. **unverified in practice** (research 16) |
| RadialProgress | Animates a radial-progress texture's fill percent (`fromPercent`/`toPercent`, 0 to 1) | 2 files | Charge-up ring |

- Smoothing is `NONE`, `IN`, `OUT` or `IN_OUT`. Looping is `NONE`, `REPEAT` or `BOUNCE`. verified (Blizzard source)
- Width, height and anchors cannot be animated. verified (Blizzard source; research 16)
- `CreateAnimation("...")` from Lua appears in Blizzard's code only for Alpha, Translation and Rotation (Rotation through a variable type in `Blizzard_PlayerChoiceCypherOptionTemplate.lua`); the other types are created in XML. verified (Blizzard source). LibCustomGlow creates Scale and FlipBook from AddOn Lua on retail. community (read to learn). On Forever, FlipBook, VertexColor, TextureCoordTranslation and RadialProgress from Lua remain unverified.
- VCL already wraps Fade, Scale, Slide, Rotate, Color, Flipbook and Path, with a reduced-motion switch (`addons/VaultComponentsLib/Core/Animate.lua`). verified (local)

### FlipBooks with our own frames

- A sheet is one TGA with power-of-two sides (our generator enforces this). verified (local)
- Because frame width and height can be set, Blizzard's grid of 6 rows × 5 columns of 64 px cells (320 px wide × 384 px tall) can sit in a 512 × 512 sheet, which is 1,048,594 bytes as 32-bit TGA. The attributes are verified (Blizzard source); how the engine treats leftover space is unverified. A grid of 4 rows × 8 columns fits 30 frames with no padding beyond two spare cells.
- Budget: 32 cells of 64 px = 512 × 256 px × 4 bytes + 18-byte header = 524,306 bytes (512 KiB) uncompressed TGA per effect. measured (arithmetic; matches the sizes of the existing TGA files, width × height × 4 + 18). Keep flipbooks few, small (64 px cells, white art tinted at run time under ADR-0029), shared, and in the optional media AddOn ([research 20](20-procedural-texture-catalogue.md)).

## 5. Secret values and combat (ADR-0016)

| API | Restriction | Status |
| --- | --- | --- |
| `C_Spell.GetSpellCooldown`, `GetSpellCharges` | `SecretWhenCooldownsRestricted` | verified (Blizzard source: `SpellDocumentation.lua`) |
| `C_UnitAuras.GetAuraDataByIndex`, `GetAuraDataBySpellName`, `GetPlayerAuraBySpellID` | `SecretWhenUnitAuraRestricted`; some also `RequiresNonSecretAura` | verified (Blizzard source: `UnitAuraDocumentation.lua`) |
| `C_SpellActivationOverlay.IsSpellOverlayed` | Secret arguments allowed only when untainted | verified (Blizzard source) |
| `PLAYER_SOFT_INTERACT_CHANGED` | `SecretWhenUnitIdentityRestricted` | verified (Blizzard source) |
| `Region:SetAlphaFromBoolean(value, alphaIfTrue, alphaIfFalse)` and the Frame version | Accept secrets from tainted code (`AllowedWhenTainted`) | verified (Blizzard source: `SimpleRegionAPIDocumentation.lua`, `SimpleFrameAPIDocumentation.lua`) |
| `Region:SetVertexColorFromBoolean`, `C_CurveUtil.EvaluateColorFromBoolean` | Exist; choose a color from a secret boolean | verified (Blizzard source) |
| `SetShown(secret)` and `AnimationGroup:Play` | Secret arguments allowed only when untainted | verified (Blizzard source). Blizzard's `UnitFrameUtil.lua` comments that tainted callers must use `SetAlphaFromBoolean` |
| Whether `alphaIfTrue` is 0..1 or 0..255 (its default is 255) | Its type, `SingleColorValue`, is the same type `Region:SetAlpha` takes, which points to 0..1 (a default of 255 would then clamp to fully opaque) | unverified (Blizzard source gives the type only) |

**Pattern for glows that depend on secret state:**

1. Keep the glow's AnimationGroup **always playing** while the host frame is visible. Starting it does not depend on the secret.
2. Gate the glow's **container frame** with `SetAlphaFromBoolean(secretBool)`. When the value is false, the glow is invisible but still running.
3. Never `if` on the value, and never use it as a table key.

Cost: hidden glows still animate, so cap how many can be armed at once. This belongs in `Core/Secrets.lua` as one helper, for example `Secrets.GateAlpha(region, value)`.

Combat lockdown: glows are our own unprotected frames, so showing, hiding and anchoring them in combat is allowed, even when the host is a protected Blizzard button. ADR-0016 rule 5 covers changes *to* a protected frame, and rule 6 forbids only a protected frame anchoring to ours; anchoring our frame to a button is neither. Queueing it would make proc glows appear only after combat. unverified in game (probe G7). Never write fields onto the Blizzard button.

## 6. Proposed VCL effects catalogue (original designs)

Legend: **Engine** = AnimationGroup only, no Lua per frame. **Cost** per instance: L = 1–3 textures, engine only; M = 4–8 textures or a flipbook; H = per-frame Lua or more than 8 textures. **Textures:** "existing" means in `addons/VaultComponentsLib/Media/Textures/` today; "new" means added to `scripts/textures.ts` (see [research 20](20-procedural-texture-catalogue.md)). All new art is generated white and tinted at run time (ADR-0029).

| # | Name | Group | Look | Technique | Cost | Textures |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Edge Glow | Edge | Soft colored halo around a frame's border | Nine-slice `soft-shadow` with `ADD` blend; Alpha `BOUNCE` loop 0.6 → 1 | L | existing (`soft-shadow`) |
| 2 | Pixel Runner | Edge | 4–12 thin bright dashes circling the border | Per-frame perimeter walk on a shared driver; 1 px lines from `white` | H | existing (`white`) |
| 3 | Marching Ants | Edge | Dashed border that crawls | 4 edge strips; TextureCoordTranslation on a tiled dash texture, `REPEAT` | L | new: `dash` |
| 4 | Corner Brackets | Edge | Four L-shaped corners that close in, then breathe | 4 textures; Translation inward once, then Alpha `BOUNCE` | L | new: `bracket-corner` |
| 5 | Shine Sweep | Edge | A diagonal glint crossing the frame every few seconds | Gloss band masked to the frame; Translation left to right, then a pause, `REPEAT` | L | existing (`gloss`) plus a `round-*` mask |
| 6 | Proc Burst | Pulse | Bright starburst when an alert begins, settling into a loop | FlipBook birth (about 24 frames, 0.6 s), then FlipBook loop (about 16 frames, 1 s) | M | new: `fx-burst-sheet`, `fx-loop-sheet` |
| 7 | Pulse Ring | Pulse | A ring expands and fades out from the center | Ring texture: Scale 0.6 → 1.6 plus Alpha 1 → 0, `REPEAT`; two staggered copies | L | new: `ring-soft` |
| 8 | Heartbeat | Pulse | Double-thump scale on an icon | Scale 1 → 1.08 → 1 twice, then a pause; Alpha on an `ADD` overlay | L | existing (`soft-radial`) |
| 9 | Proc Flash | Pulse | A single flash over an icon (state change, usable) | `ADD` overlay Alpha 0 → 1 → 0 over 0.25 s, once | L | existing (`white` or `soft-radial`) |
| 10 | Charge Ring | Pulse | A ring that fills clockwise, then pops | RadialProgress 0 → 100%, then Scale pop and Alpha out. RadialProgress from an AddOn is unverified | M | new: `ring-thin` |
| 11 | Sparkle Burst | Particle | 6–10 four-point sparkles fly out and twinkle | Pooled textures; Translation outward plus Scale 0 → 1 → 0 plus Rotation, random delays set when created | M | new: `spark-4pt` |
| 12 | Orbit Motes | Particle | 3–5 small lights circling an icon or a point | Path animation (circle from 8 control points, `SMOOTH`), `REPEAT`, with phase offsets | M | existing (`soft-radial`) |
| 13 | Ember Rise | Particle | Warm motes drifting upward and fading | Pooled motes: Translation up 20–40 px plus Alpha in and out, random delays, `REPEAT` | M | existing (`soft-radial`); new `ember` |
| 14 | Rune Circle | World | A slowly turning ring of runes under or behind an object | 2 layers turning opposite ways (Rotation 360° over 12 s and 18 s) plus an Alpha breath | L | new: `rune-ring-a`, `rune-ring-b` (our own generated glyphs) |
| 15 | Light Pillar | World | A vertical beam above a world object | Vertical gradient quad plus a TextureCoordTranslation noise scroll upward; Alpha breath | L | existing (`white`, `noise`) |
| 16 | Ripple | World | Flat concentric ripples spreading | Pulse Ring with an X/Y scale ratio of about 3:1 to suggest a ground plane; 3 staggered | L | new: `ring-soft` |
| 17 | Wisp | World | A drifting spirit light that bobs and leaves a short trail | Path on a figure-8 plus 2 trailing copies with delay and lower alpha | M | existing (`soft-radial`) |
| 18 | Flame Lick | World | A small flickering flame | FlipBook loop (about 16 frames of generated flame) plus a slight Scale flicker | M | new: `fx-flame-sheet` |

Uses:

- **Soft-interact highlight (Lueur-like):** #1, #7, #14, #15, #16, #17, #18. States: dim (Alpha 0.35, no loop) when out of range; #9 when it becomes usable; a desaturated gray tint when refused.
- **Button and aura glows:** #1–#13.
- Under reduced motion, every effect falls back to a static #1 at a fixed alpha (`Animate.IsReducedMotion()`).

New textures in total: 8 small static textures (`dash`, `bracket-corner`, `ring-soft`, `ring-thin`, `spark-4pt`, `ember`, `rune-ring-a`, `rune-ring-b`) and 3 flipbook sheets.

## 7. Recommended API shape (for an ADR)

- `VCL.Glow.Start(host, effect, opts)` and `VCL.Glow.Stop(host, key)`. Options: `color` (palette token), `key` (several glows per frame), `intensity`, `speed`, `gate` (secret boolean, through `SetAlphaFromBoolean`).
- Pooled frames, textures and masks.
- World anchoring (`Attach(unitToken)`) lives in VaultUI, not VCL, because it needs events and CVars.

## Revision after review (2026-12-18)

- **Parenting.** A glow parented to `UIParent` stays visible when its host hides and ignores the host's scale and alpha. The spec parents the glow frame to the host (or a texture host's parent).
- **Textures in the right AddOn.** The small sprites several engine-only effects need (`ring-soft`, the four-point sparkle, the bracket corner, the teardrop) move into VCL; the rune rings, the thin ring and the flipbook sheets stay in the media AddOn, and the effects that use them say "needs the media AddOn".
- **Names.** Several working names in section 6 match Lueur's effect list (Brackets, Orbit, Sparkles, Ripple, Flame) or SAB's media (Wisp). The spec renames them and adds a swirl effect (`whirl`), which Lueur's Vortex suggested was missing.
- **Fair caps.** A single global cap lets one AddOn starve the others. The spec caps glows per caller and returns `nil, "cap"`.

## Open questions (probes)

1. Does a soft-interact game object have a nameplate an AddOn can anchor to, and is it forbidden in instances?
2. Must we change CVars at all, and which of the nine Lueur sets? (If yes, write an ADR for setting and restoring them.) The value 3 is answered: `Enum.SoftTargetEnableFlags.Any`.
3. Does `CreateAnimation("FlipBook")` from Lua work on Forever (LibCustomGlow does it on retail), and does it accept a sheet with unused space?
4. Does a `RadialProgress` animation work on an AddOn texture?
5. Does `CreateAnimation("VertexColor")` work from AddOn code? (Already research 16.)
6. Is `SetAlphaFromBoolean`'s alpha 0..1 or 0..255?
7. How many always-running gated glows can we keep before frame time suffers?
8. How does Lueur draw "behind the character"? Only matters if we promise the same.

## Verification

Adversarial fact-check, 2026-12-18, against the pin (build 1.60.1.71427) with `bun run api` and searches of `.cache/wow-ui-source/`, the local files, the Lueur CurseForge listing and LibCustomGlow's source (read to learn only, outside the repository).

Confirmed:

- Lueur listing: Forever 1.60.1 and Classic 1.15.9, MIT, version 2.2.1 of 2026-12-06, project 1732324, range 5 to 15 yards, the 15 effect names, default colors, second color, the three states, behind-the-character and 3D preview options, hide options, Interact key binding, profiles, one object at a time. No Lueur copy in `~/Downloads` (depth 4).
- The four similar AddOns exist on CurseForge; Forever Interact is MIT.
- `PLAYER_SOFT_INTERACT_CHANGED` (payload and `SecretWhenUnitIdentityRestricted`), `PLAYER_SOFT_TARGET_INTERACTION`, `SoftInteract` = 9, `UnitIsGameObject` in the nameplate health bar, the `softinteract` interact icon at `Blizzard_NamePlates.lua` line 197, `C_NamePlate.GetNamePlateForUnit` (`AllowedWhenUntainted`).
- Proc alert: 1.4 × size, centered; birth 30 frames (6 rows × 5 columns) over 0.7 s with `setToFinalAlpha`; loop 30 frames over 1 s, `REPEAT`; 0.001 s alpha swaps; the `OnShow`-bound-as-`OnHide` and `animationPlaying`/`playingAnimation` quirks; `IsSpellOverlayed` `AllowedWhenUntainted`; the `GLOW_SHOW`/`_HIDE` payload.
- SpellActivationOverlay event payload, 0.2 s / 0.1 s fades, 1.08 pulse at 0.5 s `IN_OUT`.
- The 11 animation types in `UI.xsd`; XML usage counts for LineScale (2), LineTranslation (0), Path (2), FlipBook (44), TextureCoordTranslation (9), VertexColor (0); smoothing and looping enums.
- Secret flags on `GetSpellCooldown`, `GetSpellCharges`, the three aura functions (`RequiresNonSecretAura` on the last two), `SetAlphaFromBoolean` (Region and Frame, `AllowedWhenTainted`), `SetVertexColorFromBoolean`, `EvaluateColorFromBoolean`, `SetShown` and `AnimationGroup:Play` (`AllowedWhenUntainted`), and the `UnitFrameUtil.lua` comment.
- Local: `Animate.lua` wraps Fade, Scale, Slide, Rotate, Color, Flipbook and Path with `IsReducedMotion`; `scripts/textures.ts` rejects non-power-of-two sizes; `soft-shadow`, `white`, `gloss`, `round-*`, `soft-radial` and `noise` exist; ADR-0016 rules 5 and 6 say what section 5 says.
- LibCustomGlow: Pixel and AutoCast glows walk the perimeter in OnUpdate; AutoCast has 4 rings at different speeds; frames, textures and masks are pooled.

Corrected:

- Section 6 split: 8 effects use only existing textures and 10 need new ones (was 11 and 7). New static textures: 8 (was 10).
- RadialProgress is used in 2 XML files (was 7).
- Blizzard creates Rotation from Lua too, not only Alpha and Translation. LibCustomGlow creates FlipBook and Scale from AddOn Lua on retail.
- SpellActivationOverlay pools frames, not textures; the pulse's second step is 0.9259.
- LibCustomGlow's button glow steps its ants in OnUpdate; it is not engine-only.
- Lueur sets nine CVars, not three. `SoftTargetInteract = 3` means `Any`.
- Blizzard's gamepad code sets `SoftTargetInteract` to 1 and turns it off in combat only when the player has an attackable target.
- Flipbook sheet sizes: a 6-row × 5-column grid of 64 px cells is 320 × 384 px; the byte figures now include the TGA header.

Still unverified: everything marked unverified above, including nameplate anchoring for game objects and in instances, how Lueur draws behind the character, the `SetAlphaFromBoolean` scale (the type points to 0..1), FlipBook and the other XML-only types from Lua on Forever, RadialProgress on an AddOn texture, and combat anchoring (probe G7).

## Sources

- official: Lueur on CurseForge, <https://www.curseforge.com/wow/addons/lueur> (project 1732324).
- community: CurseForge search results (Interactglow, <https://www.curseforge.com/wow/addons/interactglow>; Forever Interact, <https://www.curseforge.com/wow/addons/forever-interact>; Soft Interact HUD, <https://www.curseforge.com/wow/addons/soft-interact-hud>; Advanced Soft Target, <https://www.curseforge.com/wow/addons/advanced-soft-target-interact>); LibCustomGlow, <https://github.com/Stanzilla/LibCustomGlow> (MIT; read to learn only).
- verified (Blizzard source), `.cache/wow-ui-source/Interface/AddOns/`: `Blizzard_ActionBar/Shared/ActionButtonSpellAlerts.lua` and `.xml`, `ActionButton.lua`; `Blizzard_FrameXML/SpellActivationOverlay.lua` and `.xml`; `Blizzard_SharedXML/UI.xsd`; `Blizzard_APIDocumentationGenerated/` (`SimpleAnim*`, `SpellActivationOverlay`, `Spell`, `UnitAura`, `Unit`, `UnitShared`, `NamePlate`, `SimpleRegionAPI`, `SimpleFrameAPI`, `CurveUtil`, `FrameAPICooldown` documentation); `Blizzard_NamePlates/Blizzard_NamePlates.lua`, `Blizzard_NamePlateHealthBar.lua`; `Blizzard_Gamepad/Core.lua`; `Blizzard_GamepadTargeting/TargetLogic.lua`; `Blizzard_UnitFrame/Shared/UnitFrameUtil.lua`; `Blizzard_Gamepad/UI/Reticle/GamepadReticle.xml`; `Blizzard_SharedXML/Shared/InputIcons/InputIconTexture.xml`; `SoftTargetConstantsDocumentation.lua`; `Blizzard_SettingsDefinitions_Frame/Controls.lua`; `Blizzard_PlayerChoice/Blizzard_PlayerChoiceCypherOptionTemplate.lua`.
- verified (local): [research 16](16-textures-gradients-animation.md), `addons/VaultComponentsLib/Core/Animate.lua`, `addons/VaultComponentsLib/Media/Textures/`, ADR-0016, ADR-0019, ADR-0021, ADR-0029; no Lueur copy in `~/Downloads`.
