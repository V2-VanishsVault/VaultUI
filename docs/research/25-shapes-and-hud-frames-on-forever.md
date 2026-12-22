# Shapes and HUD frames on Forever

Research note 25. Status: desk research, 2026-12-21, revision 2. Nothing in this note was run in the game.

- **Checked against:** client 1.60.1 (Interface 16001), the pinned Blizzard UI source in `.cache/wow-ui-source/`, and `bun run api` (docs build 1.60.1.71427).
- **Built from:** three read-only studies (paint, shapes, HUD), a critique of revision 1, and the spot checks listed under Verification.
- **Orbit UI 3.33** is All Rights Reserved. It was read to learn only, and nothing from it is copied (ADR-0019, ADR-0021).

This note replaces the "research note 18" prerequisite line in PLAN Phase 5. Number 18 is taken by the fonts note.

Tags:

- **verified (Blizzard source)**: the pinned Blizzard UI source, with path and line.
- **verified (local)**: this repository, or `bun run api`.
- **prior art**: another AddOn's code, read to learn. Orbit 3.33 paths are relative to `.cache/orbit/src/Orbit`.
- **unverified**: an inference, kept as a hypothesis for a probe.

## Summary

- **Two drawing tools cover every shape the owner asked for.**
  - `SetVertexOffset` moves a texture's corners, which draws any straight-edged shape (cut corners, points, notches, slants, parallelograms) with no image files.
  - Masks draw curves, and they clip StatusBar fills that the engine sizes.
  - Sources: verified (local); verified (Blizzard source).
- **Masks per texture are limited, probably to three.** Blizzard keeps at most three masks on one texture and comments that four or more must be avoided. verified (Blizzard source), `EncounterTimelineTrackView.lua:279-281, 307`.
- **`SetRotation` takes radians.** A quarter turn swaps the axes of a non-square region.
  - `TextureBase:SetRotation(radians, normalizedRotationPoint?)` accepts secrets from AddOn code. verified (local).
  - Blizzard's `SetRotation(90)` on a mask works only because that asset is square and symmetric; 90 radians is not a quarter turn. verified (Blizzard source), `EncounterTimelineTrackView.lua:312-319`.
  - A mask's texture coordinates cannot be changed, which rules out mirroring with texture coordinates. verified (Blizzard source), same lines.
  - So one corner file serves four corners only for square regions. Elliptical corners need mirrored files.
- **The 8-value `SetTexCoord` form is not in the generated docs.** The docs list four values. The 8-value form is known only from Blizzard's own use. verified (local); verified (Blizzard source).
- **Children anchored to a protected frame are restricted in combat.**
  - VCL already defers new textures and relayout on protected families, reading `IsProtected` through `pcall` and treating a secret answer as protected. verified (local), `Core/Gradient.lua:706-716`, `Core/Region.lua:222-236`, `Core/Animate.lua:349-355`.
  - HUD shapes can therefore change only colour, texture file and alpha in combat.
- **Shaped health and cast bars are possible without reading secret values.** Masks anchored to the bar frame clip the engine-driven fill, and Blizzard masks StatusBar fills itself. verified (Blizzard source), `PetFrame.lua:27`.
- **A cast bar without `OnUpdate` depends on one disputed flag.** `StatusBar:SetTimerDuration` is documented as taking secrets only from untainted code, but prior art calls it from AddOn code. verified (local); prior art.
- **The raid marker index is always secret.**
  - `GetRaidTargetIndex` has `SecretReturns = true`, unconditionally, so even "is there a marker" cannot be tested. verified (local).
  - Blizzard tests the index for truth in untainted code. verified (Blizzard source), `TargetFrame.lua:680-688`.
- **Parking TargetFrame removes target auras.** TargetFrame owns the aura container. verified (Blizzard source), `Blizzard_UnitFrame/Mainline/TargetFrame.lua:68-71`.
- **Parking TargetFrame also leaves Edit Mode with nothing to position.**
  - TargetFrame is an Edit Mode system. verified (Blizzard source), `TargetFrame.xml:549`.
  - Edit Mode's "Target and Focus" option targets the player when TargetFrame is not shown. verified (Blizzard source), `Blizzard_EditMode/Shared/EditModeManager.lua:2036-2044`.
- **Nothing can clip text or child frames to a shape, there is no blur, and hit areas are always rectangles.** verified (local); research 08.
- **Texture budget.**
  - VaultComponentsLib has 6,770 bytes spare. The minimal shape set (6,198 bytes) fits, but it covers circular corners only.
  - VaultUI Media's texture budget is 2.5 MiB, not 3 MiB; 3 MiB is its font budget. verified (local).
- **HUD order: Target first.** Hiding PlayerFrame also hides pet, totems, runes and class power, which are its children. verified (Blizzard source).

## 1. What VCL draws today

| Fact | Source |
| --- | --- |
| `Paint.Box` makes one fill at BACKGROUND -7 and four square border edges; other regions are made on first use | verified (local), `Core/Paint.lua:778-785` |
| `Paint.ApplyBox` draws the shadow (eight `soft-shadow` pieces at -8), then an outer fill in the frame colour under the outer mask, then an inner fill inset by the frame width with its own mask, then layers, then the ring | verified (local), `Paint.lua:890-948, 720-774, 788-803, 616-637, 816-883` |
| Rounding is one nine-sliced `round-<r>` mask (2, 4, 6, 8, 10, 12, 16), or for `full`, two pill cap masks with CLAMP wrap | verified (local), `Paint.lua:342-398, 500-526`; `Textures.lua:227-241` |
| The inner radius is the largest `round-<r>` at or below `radius - frame width` | verified (local), `Paint.lua:28, 455-495` |
| Every helper downstream takes "a mask or a mask group" | verified (local), `Textures.lua:287-294, 334-340`; `Paint.lua:955-964` |
| The resolver runs steps 1 to 9; host shape props are step 6 and instance `parts` are step 9, so both beat anything compiled at step 5 | verified (local), `Core/Style.lua:7-18` |
| `STATE_ORDER` has ten states: highlighted, hover, focused, pressed, open, selected, checked, readonly, invalid, disabled | verified (local), `Core/Style.lua:27-38` |
| Only `border`, `ring`, `shadow` and `padding` merge field by field; `frame`, `layers` and `gradient` replace | verified (local), `Core/Style.lua:45, 60-66, 79`; `VaultComponentsLib.lua:783-784` |
| Widget opacity is applied with the frame's alpha, which affects every region of the frame | verified (local), `Paint.lua:947` |
| A translucent fill, texture, gradient stop or state opacity shows the outer fill (frame colour) through the inner fill | verified (local), by construction of `Paint.lua:923-925, 947` |
| VCL reads `IsProtected` at paint time through `pcall`, treats a secret or failed answer as protected, and then defers extra textures and relayout until combat ends | verified (local), `Gradient.lua:706-716`, `Region.lua:222-236`, `Animate.lua:349-355` |
| Gradients that one texture cannot draw are drawn by a canvas of strips moved with `SetVertexOffset` | verified (local), `Core/Gradient.lua:32-34, 750-802` |

## 2. Shape primitives on Forever

| Claim | Source |
| --- | --- |
| `Frame:CreateMaskTexture` and `Texture:AddMaskTexture` exist, and so does `GetNumMaskTextures` | verified (local), `bun run api` |
| The generated docs list no functions of `SimpleMaskTextureAPI` itself | verified (Blizzard source), `SimpleMaskTextureAPIDocumentation.lua:1-24` |
| Blizzard keeps a texture below three masks before adding another, and comments that four or more must not be attached | verified (Blizzard source), `Blizzard_EncounterTimeline/EncounterTimelineTrackView.lua:279-281, 307` |
| Changing the texture coordinates of a mask is "not supported"; Blizzard rotates the mask instead | verified (Blizzard source), same file `:312-319` |
| `TextureBase:SetRotation(radians, normalizedRotationPoint?)` takes radians, and accepts secrets from AddOn code | verified (local), `bun run api SetRotation` |
| Blizzard's call passes `90` (radians, about 116.6 degrees) on a square, symmetric mask, which is why it looks right | verified (Blizzard source), `:316-319` |
| A rotation turns the image about the region's centre, so a quarter turn on a non-square region swaps its axes; a half turn keeps the aspect ratio | unverified (geometry; probe SH2) |
| A mask on one frame can clip textures on a sibling frame | verified (Blizzard source), `Blizzard_ItemUpgradeUI.xml:74-100` |
| Blizzard masks StatusBar fills | verified (Blizzard source), `PetFrame.lua:27`; `Blizzard_Journeys.lua:500` |
| The XML schema lets `<MaskTexture>` take slice-margin children; no Blizzard file slices a mask; our slicing is unverified in the client (ADR-0041:33) | verified (Blizzard source), `UI.xsd:677-689, 717-742`; prior art, Orbit `Core/Skinning/SurfaceMasks.lua:192-199` |
| `TextureBase:SetVertexOffset(vertexIndex, x, y)` takes UI units and refuses secret arguments from AddOn code | verified (local), `bun run api SetVertexOffset` |
| Vertex indices: 1 upper left, 2 lower left, 3 upper right, 4 lower right | verified (Blizzard source), `Constants.lua:591-594` |
| Blizzard draws thick angled lines with vertex offsets; prior art draws whole map polygons with them on Forever | verified (Blizzard source), `Blizzard_ArtifactPerks.lua:568-582`; prior art, `Core/MapDisplay/Render/QuestAreas/MapQuestAreaRender.lua:58-70` |
| The generated docs give `SetTexCoord` only four values (left, right, bottom, top); the 8-value form is used by Blizzard | verified (local), `bun run api SetTexCoord`; verified (Blizzard source), `PaperDollFrame.lua:1746`, `EncounterTimelineUtil.lua:132-140` |
| `SetTexture(asset, wrapModeHorizontal, wrapModeVertical, filterMode)` sets wrap modes; tiling with custom texture coordinates needs REPEAT, not `SetHorizTile` | verified (local), `bun run api TextureBase:SetTexture`; unverified on offset quads (probe SH5) |
| `CreateLine`, `SetThickness` and `SetStartPoint` exist; lines cannot be masked | verified (local); research 08 |
| `TextureBase:SetSVG` and `CreateVectorGraphics` exist and take shipped files only; no Blizzard file uses them | verified (local); verified (Blizzard source), by search |
| Native nine-slice (`SetTextureSliceMargins`, `SetTextureSliceMode`) exists and refuses secret arguments from AddOn code | verified (local) |
| Only Textures can be masked; FontStrings and frames cannot; `SetClipsChildren` is rectangular | verified (local), research 08 |
| A convex polygon with n corners needs ceil((n - 2) / 2) quads | unverified (geometry; probe SH5) |
| Offsetting the edges of a sharp point by a frame width gives miters that can cross the opposite edge; a miter limit and a depth clamp keep the inner polygon convex | unverified (geometry; spec section 3.2) |

## 3. A shape system that fits

The design in [frames-and-windows.md](../plan/frames-and-windows.md) section 3 follows from section 2.

**Polygon engine** for straight edges.

- It is free in textures and gives exact edges, with no masks.
- It needs a miter limit and a convexity clamp.
- Its open risks are edge smoothness and seams (probe SH5).
- If diagonals are jagged, cuts become masks, and those count against the three-mask budget.

**Corner-mask engine** for curves.

- A `corner-round` quarter disc is anchored at each corner, with CLAMP wrap.
- Quarter turns in radians are used on square regions only; half turns are used elsewhere.
- Elliptical corners need mirrored files.
- At most three masks go on one texture. A shape that needs four is split into two pieces.
- Mask count per box = textured layers x corners per piece x pieces.
- This generalises the pill caps of ADR-0041. unverified (probes SH1 to SH3).

**End masks** for StatusBar fills.

- `end-point` (a half turn gives the other end) and `corner-cut` (with a mirrored file for the opposite lean).
- They are anchored to the bar frame, never to the fill. unverified (probe HD3).

TGA cost is 18 + 4 x width x height bytes.

| Set | Files | Bytes | Fits 6,770 spare? |
| --- | --- | --- | --- |
| Minimal (quarter turns on square regions, half turns anywhere) | `corner-round` 32x32, `corner-cut` 16x16, `end-point` 16x16 | 6,198 | Yes, 572 left; circular corners and square cuts only |
| Mirrored (elliptical corners, both slant leans) | Minimal plus `corner-round-m`, `corner-cut-m` | 11,354 | No |
| No rotation at all | `corner-round` x4, `corner-cut` x4, `end-point` x2 | 22,708 | No |

Budget sources (verified (local), `scripts/textures.ts:55-64, 2285` and `textures.test.ts:256-258`):

- VCL uses 320,910 of 327,680 bytes, in 47 files.
- VaultUI Media uses 2,277,522 of 2,621,440 bytes, in 65 files.

Frame styles on these shapes:

| Feature | How | Exact? |
| --- | --- | --- |
| Per-side widths | Inset per side (stack), or offset per edge with miter and bevel joins (polygon) | Yes. unverified in client |
| Translucent anything (fill, texture, gradient stop, layer, state opacity) | Ring mode: strips (polygon) or the nine-sliced outline ring (round) | Polygon yes; round one width only |
| Double, groove, ridge | Bands, one fill or ring each | Yes |
| Bevels | Edge colour by edge normal (polygon); mitred edge quads under the outer mask (box) | Round corners split at 45 degrees |
| Inner glow | `inner-shadow` layer (box); gradient strips (polygon, probe SH7) | Approximate on points |
| Drop shadow | Soft eight-piece (box only), or a hard offset copy (any shape) | Soft follows the box |

## 4. Secret values on unit frames and cast bars

All rows are verified (local) with `bun run api` unless marked.

| Need | Safe route | Notes |
| --- | --- | --- |
| Health bar | `StatusBar:SetMinMaxValues` and `SetValue` accept secrets from AddOn code | `UnitHealth` is always secret; `UnitHealthMax` is secret when the unit is not player-controlled |
| Health colour | `UnitHealthPercent(unit, usePredicted, curve)` with `C_CurveUtil.CreateColorCurve` returns a `LuaCurveEvaluatedResult`. `SecretReturns = true`, unconditional | `SetStatusBarColor` takes r, g, b numbers and accepts secrets from AddOn code. Unpacking the secret colour result (for example with `GetRGB`) is the unproven step. prior art: Orbit `UnitButtonHealth.lua:135-143`. Probe HD10 |
| Boolean looks | `Region:SetAlphaFromBoolean`, `Region:SetVertexColorFromBoolean`, `C_CurveUtil.EvaluateColorFromBoolean` | All accept secrets from AddOn code. Blizzard notes that tainted callers must use `SetAlphaFromBoolean`, because `SetShown` refuses secrets (`UnitFrameUtil.lua:487`, verified (Blizzard source)) |
| Health text | `AbbreviateNumbers`; or `UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)` into `FontString:SetFormattedText` | `CurveConstants.lua:9-12` verified (Blizzard source). `CreateAbbreviateConfig` refuses secrets, so it is built at load. Probe HD9 |
| Power | As health; power is secret when unit power is restricted | |
| Name, leader, role, PvP, phase | `SetText` or atlases only, never as table keys | Secret under identity restriction |
| Level, classification, reaction, dead, connected, combat, resting | Plain values | No secret flag in the docs |
| Raid marker | `GetRaidTargetIndex` has `SecretReturns = true`, unconditional: it cannot be tested, not even for nil. `Texture:SetSpriteSheetCell(index, 4, 4)` takes the secret | Blizzard tests the value for truth and calls Show or Hide (`TargetFrame.lua:680-694`, verified (Blizzard source)); tainted code cannot. `api:grep RaidTarget` found no boolean "has marker" API. Probe HD6 |
| Absorbs, incoming heals, missing health | A StatusBar anchored to the health fill | Always secret. `UnitGetDetailedHealPrediction` is untainted-only |
| Cast information | `UnitCastingInfo` and `UnitChannelInfo` are secret when the unit is not the player or pet | `castBarID` is `NeverSecret` but **nilable** (`UnitDocumentation.lua:849, 892`). When it is nil, match by unit and event order; never by `castGUID` |
| Cast fill | `StatusBar:SetTimerDuration(UnitCastingDuration(unit))` | Docs: secret arguments are `AllowedWhenUntainted`. prior art: Orbit `UnitCastLifecycle.lua:166-193` calls it from AddOn code. Probe HD1 |
| Cast timer text | `C_DurationUtil.CreateDurationTextBinding` with `SetFontString`, `SetDuration`, `Enable` | Exists. Blizzard uses it, `Blizzard_CustomAuraButton.lua:399, 607-612` verified (Blizzard source). Probe HD2 |
| Not-interruptible shield | `SetAlphaFromBoolean` (on Frame and Region) | Accepts secrets |
| Spark | Anchored to the right edge of `GetStatusBarTexture()` | Never computed. Probe HD5 |
| Target auras | `C_UnitAuras.GetAuraDataByIndex`: `SecretWhenUnitAuraRestricted`, `RequiresUnitAuraAccess` | Values are passed straight to setters, with no sort or filter on secret fields. Probes HD13, HD14 |
| Blizzard's own cast bar arithmetic | Not usable | It computes in `OnUpdate` (`Shared/CastingBarFrame.lua:159-200, 360-401`, verified (Blizzard source)); tainted code cannot |

## 5. Secure frames, parking, Edit Mode and combat

| Claim | Source |
| --- | --- |
| `SecureUnitButton_OnLoad` sets left click to target and right click to a menu; the `togglemenu` type remains for AddOns | verified (Blizzard source), `SecureTemplates.lua:268-269, 828-839` |
| `RegisterUnitWatch` lets the secure driver show and hide unit buttons | verified (Blizzard source), `SecureStateDriver.lua:38-49` |
| Vehicle swapping uses `toggleForVehicle` and `allowVehicleTarget` | verified (Blizzard source), `SecureTemplates.lua:160-169` |
| PlayerFrame inherits `SecureUnitButtonTemplate`; PetFrame, TotemFrame, RuneFrame and the class power bars are its children | verified (Blizzard source), `PlayerFrame.xml:13`; `PetFrame.xml:11`; `TotemFrame.xml:56`; `RuneFrame.xml:232`; `ClassPowerBar.xml:4` |
| TargetFrame is a secure unit button and an Edit Mode system (it inherits `EditModeUnitFrameSystemTemplate`); target of target and the target spell bar are its children | verified (Blizzard source), `TargetFrame.xml:52, 549` |
| TargetFrame owns the target's aura container, and parking it removes target auras | verified (Blizzard source), `Blizzard_UnitFrame/Mainline/TargetFrame.lua:68-71` |
| Edit Mode's reparent path, `BreakFromFrameManager`, returns early for frames without a managed container, and otherwise reparents to UIParent | verified (Blizzard source), `Blizzard_EditMode/Shared/EditModeSystemTemplates.lua:335-343` |
| Edit Mode's "Target and Focus" option calls `TargetUnit("player")` when TargetFrame is not shown | verified (Blizzard source), `Blizzard_EditMode/Shared/EditModeManager.lua:2036-2044` |
| PlayerCastingBarFrame is both an Edit Mode system and a bottom managed frame | verified (Blizzard source), `CastingBarFrame.xml:468, 482` |
| Parking (unregister events, reparent to a hidden frame, out of combat) is ADR-0005 rule 1. Prior art also post-hooks `SetParent` and `Show`. Any such hook of ours must re-park only out of combat, because `SetParent` on a protected frame from tainted code is blocked in combat | verified (local), ADR-0005; prior art, Orbit `NativeFrame.lua:34-98`; unverified for the in-combat path (probe HD7) |
| Frames anchored to a protected frame are restricted in combat, so creating, anchoring, sizing and offsetting our HUD art must wait. Colour, texture file and alpha changes on existing regions are expected to work | verified (local), research 09 and VCL's existing deferral; unverified for the exact split (probe HD11) |
| `IsProtected` returns can be secret (ObjectSecurity aspect) | verified (local) |

## 6. Not doable or partly doable

| Wanted | Verdict |
| --- | --- |
| Clip text or child frames to a shape | No: masks clip textures only; content uses the shape's safe rectangle |
| Blur behind a translucent window | No |
| Soft shadow following a point or cut | No; a hard offset copy instead |
| Non-rectangular hit area | No: hit areas are always rectangles; insets only shrink them, and on protected frames are fixed in combat |
| Geometry changes on HUD art in combat | Queued until combat ends; colours, texture files and alpha change at once |
| More than three masks on one texture | Pending probe SH1 |
| One corner file for four elliptical corners | No: a quarter turn swaps a non-square mask's axes. Mirrored files are needed |
| Cast progress for other units in combat | Pending probe HD1 |
| Cast colour by enemy spell | No: spell identity is secret by design |
| Hiding the raid icon when there is no marker | Pending probe HD6; the index is always secret |
| Health colour from a curve | Pending probe HD10 |
| Target auras with TargetFrame parked | Only through our own aura row (probes HD13, HD14) |
| Run-time shape files | No: shipped files only |

## Probes

| Probe | Steps | Expected |
| --- | --- | --- |
| SH1 | Add 1 to 6 masks to one texture; read `GetNumMaskTextures`; look for clipping or errors; time 200 masked textures | A hard limit, likely 3; learn whether going over fails silently |
| SH2 | `MaskTexture:SetRotation(math.pi / 2)`, `(math.pi)` and `(3 * math.pi / 2)` on a 32 x 32 and a 120 x 32 `corner-round` and `corner-cut` | Square: exact orientation. Non-square: the axes swap on quarter turns and the aspect is kept on a half turn |
| SH3 | `corner-round` anchored per corner with CLAMP on both axes; radii 4, 12, 40, and 12 x 24 (mirrored file); UI scales 0.64, 1.0, 1.15 | Outside the mask stays solid |
| SH4 | A `round-8` mask on 300 x 200 and 30 x 20 frames, with margins set before and after `SetTexture` | Corners keep their size (closes ADR-0041:33) |
| SH5 | Octagon, tag and parallelogram from offset quads; snapping on and off; translucent fill; a collapsed-vertex triangle; 8-value `SetTexCoord` continuity; REPEAT tiling across quads | Smooth diagonals, no seams, a continuous image |
| SH6 | A mask over an offset quad; `SetVertexOffset` on a MaskTexture | The mask clips in its own rectangle; learn whether masks skew |
| SH7 | `SetGradient` on offset quads | Colours stay at the moved corners |
| SH8 | `SetSVG` with an AddOn file: load, tint, scale, slice, use as a mask | Unknown |
| SH9 | 40 boxes, each with 4 distinct round corners split in 2 pieces and 6 textured layers (12 textures, 24 masks per box): frame time and one restyle, with `C_AddOnProfiler` | Within budget, or a lower layer cap |
| SH10 | 16 against 32 texel masks at 24 and 48 units | Pick file sizes |
| HD1 | `SetTimerDuration(UnitCastingDuration("target"))` on a hostile caster in combat | The fill runs, with no error |
| HD2 | A duration text binding with a secret duration | The text updates with no Lua `OnUpdate` |
| HD3 | Masks on `GetStatusBarTexture()` through `SetValue`, timer interpolation and `SetStatusBarTexture` | The masks stay |
| HD4 | Vertex offsets on a fill while the value changes | The offsets stay or reset (decides slanted fills) |
| HD5 | A spark anchored to the fill edge with a secret value | It follows; check `IsAnchoringSecret` |
| HD6 | `SetSpriteSheetCell(GetRaidTargetIndex(unit), 4, 4)` with and without a marker | Learn whether a secret nil clears the cell |
| HD7 | Park TargetFrame; open and close Edit Mode; exercise the `BreakFromFrameManager` path; tick "Target and Focus" with the module on; enter combat; reload | Learn whether the `SetParent` hook is needed; the player's target is restored |
| HD8 | `togglemenu` on our unit button, in and out of combat | The menu opens |
| HD9 | `SetFormattedText("%d%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100))` in combat | Correct, with no error |
| HD10 | A three-point colour curve through `UnitHealthPercent`, unpacked with `GetRGB`, into `SetStatusBarColor` and into the fill's `SetVertexColor`, in combat | The correct colour, or a clear error that sends us to the reaction fallback |
| HD11 | On an unprotected child anchored to a secure button, in combat: change colour, texture file and alpha; then anchor, resize, offset and create a region | The first set works; the second is blocked or must be deferred |
| HD12 | Park PlayerCastingBarFrame (later, for the Player module) | Other bottom managed frames still lay out |
| HD13 | `C_UnitAuras` reads on a hostile target in combat, with icons and durations passed straight to setters | No secret errors |
| HD14 | 16 aura icons, each with a duration text binding | Timers run with no Lua `OnUpdate` |

## Verification

Re-checked on 2026-12-21 for revision 2.

**Confirmed:**

- `TextureBase:SetRotation(radians, normalizedRotationPoint?)` takes radians, and accepts secrets from AddOn code (`bun run api SetRotation`).
- `TextureBase:SetTexCoord` is documented with four values only (`bun run api SetTexCoord`).
- `TextureBase:SetTexture` takes horizontal and vertical wrap modes.
- `GetRaidTargetIndex` has `SecretReturns = true`, unconditional.
- `UnitHealthPercent` returns a `LuaCurveEvaluatedResult`, with `SecretReturns = true` and `SecretWhenCurveSecret`.
- `SetStatusBarColor` takes numbers and accepts secrets.
- `Region:SetVertexColorFromBoolean` and `C_CurveUtil.EvaluateColorFromBoolean` exist and accept secrets.
- `castBarID` is `Nilable = true, NeverSecret = true` (`UnitDocumentation.lua:849`).
- `C_UnitAuras.GetAuraDataByIndex` is `SecretWhenUnitAuraRestricted` and `RequiresUnitAuraAccess`.
- TargetFrame owns the aura container (`TargetFrame.lua:68-71`), and is an Edit Mode system (`TargetFrame.xml:549`).
- `BreakFromFrameManager` returns early without a managed container (`EditModeSystemTemplates.lua:335-343`, in `Blizzard_EditMode/Shared/`).
- Edit Mode's Target and Focus option calls `TargetUnit("player")` when TargetFrame is hidden (`EditModeManager.lua:2036-2044`).
- VCL reads `IsProtected` through `pcall` and treats a secret answer as protected (`Gradient.lua:711-715`, `Animate.lua:349-355`).

**Confirmed again from revision 1:**

- The `SetTimerDuration` flag.
- The `SetVertexOffset` units and secret refusal.
- That `CreateDurationTextBinding` exists.
- `SetAlphaFromBoolean` on Frame and Region.
- Blizzard's three-mask guard and its comment that mask texture coordinates cannot be changed.

**Corrected:**

- Revision 1 treated `SetRotation`'s unit as unknown and planned turns in degrees. It is radians, and quarter turns are valid only on square regions.
- Revision 1 said VCL never reads `IsProtected` at paint time. It does, guarded.
- Revision 1 framed HD6 as "secret nil or plain nil". The return is always secret.
- Revision 1 assumed child geometry could change in combat. Children anchored to a protected frame are restricted.
- The brief's 3 MiB for VaultUI Media is its font budget; its texture budget is 2.5 MiB.

**Still unverified:** everything in the Probes table.

**F1 probe runner:** every probe in the table is built in VaultLab ([ADR-0087](../decisions/ADR-0087-vaultlab-starts-as-a-probe-runner.md); commit pending). The results are pending the owner's in-game run. They will be recorded here with the verified (client) tag, from the report `/vlab report` produces.

**Found while building the probes** (all verified (local), `bun run api` at docs build 1.60.1.71427, unless tagged otherwise):

- There is no `SetWrap` method. Wrap modes are only `TextureBase:SetTexture`'s arguments (`bun run api SetWrap`: nothing found).
- `TextureBase:GetTexCoord` returns eight values (all four corners), although `SetTexCoord` is documented with four. Its returns are secret under the `TexCoords` aspect (`bun run api GetTexCoord`).
- `TextureBase:GetRotation` returns radians and a normalized rotation point (`bun run api GetRotation`).
- `GetNumMaskTextures` is documented on `Texture` only, and its count is secret under the `Hierarchy` aspect, so a probe must check it with `issecretvalue` before comparing (`bun run api GetNumMaskTextures`).
- `TextureBase:SetSVG(svgAsset)` returns a success flag and accepts secrets from AddOn code; `VectorGraphics:SetSVG` accepts secrets only from untainted code (`bun run api SetSVG`).
- `C_DurationUtil.CreateDurationTextBinding()` takes no arguments. A binding formats text only once it has a formatter: `CanFormatText` says so (`bun run api CreateDurationTextBinding`, `bun run api CanFormatText`).
- `C_StringUtil.CreateNumericFormatter` is not in the docs; `C_StringUtil.CreateSecondsFormatter` is (`bun run api CreateNumericFormatter`, `bun run api CreateSecondsFormatter`).
- `LuaColorCurveObject:EvaluateUnpacked` takes secret arguments only from untainted code, so unpacking a curve with a secret percent from AddOn code should fail (`bun run api EvaluateUnpacked`). The `LuaCurveEvaluatedResult` type that `UnitHealthPercent` returns is not documented (`bun run api LuaCurveEvaluatedResult`: nothing found); HD10 finds out whether `GetRGB` works on it.
- `ScriptRegion:IsAnchoringSecret` is itself secret under the `ObjectSecrets` aspect (`bun run api IsAnchoringSecret`).
- `ADDON_ACTION_BLOCKED` is documented as `(isTainted, function)` (`bun run api ADDON_ACTION_BLOCKED`), but Blizzard's handler passes the first argument to its AddOn tooltip as the AddOn name (verified (Blizzard source): `Blizzard_Game/Mainline/EventImplementation.lua:375-378`). VaultLab reads it as the AddOn name; the in-game run confirms which is right.
- No API the probes need is missing from the Forever docs.

## Open questions

- Is the mask limit three per texture, and does going over fail hard or silently?
- Does a half turn keep a non-square mask's aspect exactly? Does a quarter turn swap the axes as predicted?
- Are vertex-offset diagonals smooth at fractional UI scales, and is the 8-value texture coordinate form continuous across quads?
- Does the engine keep vertex offsets and masks on a StatusBar fill?
- Will `SetTimerDuration` and duration text bindings accept secret durations from AddOn code on Forever 1.60.1?
- Can a secret colour curve result be unpacked into colour setters from AddOn code?
- Does a secret nil passed to `SetSpriteSheetCell` clear the icon?
- Is a `SetParent` post-hook needed to keep TargetFrame parked through Edit Mode? Does the Target and Focus option misbehave while it is parked?
- Which changes on children anchored to a secure button are allowed in combat?

## Sources

- [frames-and-windows.md](../plan/frames-and-windows.md), the build spec this note supports.
- Related research: [08](08-wow-rendering-capabilities.md) and [16](16-textures-gradients-animation.md) (masks, vertex offsets); [03](03-daylightui-study.md) (prior-art bars); [09](09-blizzard-frame-customization.md) (protected methods); [24](24-orbit-ui-edit-mode-and-canvas-mode.md) (Orbit, learn only).
- ADRs: 0005, 0016, 0041, 0048, 0067, 0070.
- Blizzard UI source at the 1.60.1 pin:
  - `Blizzard_EncounterTimeline/EncounterTimelineTrackView.lua`, `PetFrame.lua`, `PlayerFrame.xml`;
  - `Blizzard_UnitFrame/Mainline/TargetFrame.lua`, `TargetFrame.xml`, `Blizzard_UnitFrame/Shared/UnitFrameUtil.lua`;
  - `Blizzard_EditMode/Shared/EditModeSystemTemplates.lua`, `Blizzard_EditMode/Shared/EditModeManager.lua`;
  - `SecureTemplates.lua`, `SecureStateDriver.lua`, `CastingBarFrame.xml`, `Shared/CastingBarFrame.lua`;
  - `Blizzard_CustomAuraButton.lua`, `Constants.lua`, `PaperDollFrame.lua`, `UI.xsd`;
  - `Blizzard_APIDocumentationGenerated/UnitDocumentation.lua`, `RaidMarkersDocumentation.lua`, `CurveUtilDocumentation.lua`.
- VCL source: `addons/VaultComponentsLib/Core/Paint.lua`, `Core/Style.lua`, `Core/Gradient.lua`, `Core/Region.lua`, `Core/Animate.lua`, `Core/Textures.lua`, `scripts/textures.ts`.
- Orbit UI 3.33 (All Rights Reserved; read to learn only), at the paths cited above.
