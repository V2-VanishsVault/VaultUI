# Textures, gradients and animation: what WoW: Forever can do

Research note 16. Status: complete (desk research and headless tests; nothing run in the game yet). Date: 2026-12-17. Checked against WoW: Forever build 1.60.1.71427 through `bun run api` and the pinned Blizzard UI source (Gethe/wow-ui-source, branch `forever`, commit `28a0b34`).

Scope: how versatile textures can be, how the V2 gradient packs can be drawn, and what animation offers, as built in VaultComponentsLib on 2026-12-17. It extends [research 08](08-wow-rendering-capabilities.md), which mapped CSS to WoW in general. Decisions drawn from it: [ADR-0029](../decisions/ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md), [ADR-0030](../decisions/ADR-0030-vcl-paint-paints-any-region-by-token.md), [ADR-0031](../decisions/ADR-0031-gradients-from-the-six-v2-gradient-packs.md), [ADR-0032](../decisions/ADR-0032-class-colors-from-the-client-at-runtime.md).

## Summary

- **Textures can be far more versatile than in DaylightUI,** if they are white and the shading is a separate layer. A tint (`SetVertexColor`) multiplies a texture's pixels by a color, so one white texture becomes any color. Highlights go on top with `ADD`; shade goes on top with `BLEND` tinted black or with `MOD`. The same files give a lit, bevelled look in every color.
- **There is no overlay or screen blend.** `ADD` only lightens and `MOD` only darkens. A 3D look is two layers (light and shade), not one overlay at an opacity. That is the likely reason a single overlay did not work in DaylightUI.
- **Gradients are two colors per texture,** horizontal or vertical. Multi-stop, angled, radial, conic and mesh gradients are built from many textures, with known limits per kind.
- **Animations** cover alpha, scale, translation, rotation, paths, flipbooks, texture-coordinate scrolling and vertex color. They run in the engine. Width, height and anchors cannot be animated, and scale, translation and rotation snap back when a group ends.
- **The facts that matter most are unverified in game:** whether `MOD` ignores alpha, nine-slice on a mask texture, `SetGradient`'s orientation, mask clipping of skewed quads, and the `VertexColor` animation type from Lua.

## Textures: what they can and cannot do

| Capability | Status | Notes |
| --- | --- | --- |
| Tint any texture with `Region:SetVertexColor` | verified (Blizzard source) | Multiplies RGB. Takes secret values from AddOn code (`AllowedWhenTainted`). A white texture becomes any color; a colored one can only darken |
| Blend modes `BLEND`, `ADD`, `MOD` | verified (Blizzard source) | Used throughout Blizzard's XML (`alphaMode`) and Lua |
| Blend modes `ALPHAKEY`, `DISABLE` | verified (Blizzard source) | In the `ALPHAMODE` enum of `Blizzard_SharedXML/UI.xsd`, with the other three. No Blizzard UI code uses them, so how they draw is unverified |
| No `overlay`, `screen`, `multiply`-with-alpha or other CSS blend modes | verified (Blizzard source) | The enum has only the five above |
| `ADD` uses source alpha (`src * alpha + dst`) | unverified | Lab check |
| `MOD` ignores alpha | unverified | If true, a `MOD` layer's strength must be baked into its gray. Our shade textures do that: gray = 1 - 0.5 x alpha |
| Two-color `TextureBase:SetGradient(orientation, minColor, maxColor)` | verified (Blizzard source) | `HORIZONTAL` or `VERTICAL`, two `ColorMixin` colors only |
| `minColor` is the bottom (vertical) or left (horizontal) | unverified | If wrong, every 0/180 and 90/270 gradient is flipped |
| Nine-slice: `SetTextureSliceMargins(l, t, r, b)` and `SetTextureSliceMode` | verified (Blizzard source) | Margins in texels; `Enum.UITextureSliceMode` Stretched 0, Tiled 1 |
| On-screen size of sliced corners | unverified | Why our drop shadow uses eight explicit pieces instead of one sliced texture |
| Masks: `Frame:CreateMaskTexture`, `Texture:AddMaskTexture`, `RemoveMaskTexture` | verified (Blizzard source) | A mask clips by alpha and only the textures it is added to. Blizzard uses `CLAMPTOBLACKADDITIVE` wrap on masks |
| Nine-slice on a mask texture (rounded corners that keep their size) | unverified | The key Lab probe for rounded surfaces |
| A mask still clips a quad whose corners were moved outside it | unverified | The angled-gradient renderer depends on it |
| `SetVertexOffset(1..4, x, y)` moves a quad's corners and keeps their colors | verified (Blizzard source) | Blizzard uses it for thick lines (`Blizzard_ArtifactPerks.lua`). Which diagonal splits the quad is unverified |
| `SetRotation(radians, pivot)` | verified (Blizzard source) | Turns texture coordinates. Whether it turns a vertex-color gradient too is unverified (inferred: no) |
| `SetTexCoord`, `SetHorizTile`/`SetVertTile`, `SetDesaturation`, `SetSpriteSheetCell` | verified (Blizzard source) | Cropping, tiling, grayscale, sprite cells |
| `SetRadialProgressBar*` | verified (Blizzard source) | Documented; no use anywhere in Blizzard's source |
| Files are TGA or BLP with power-of-two sides | verified (local) | Our generator writes only power-of-two TGA and its tests enforce it |
| A file added while the client runs stays unknown until a full restart | unverified | LibSharedMedia checks files with `C_UIFileAsset.IsKnownFile` |
| No shaders, no blur at run time | verified (Blizzard source) | Nothing in the API docs; research 08 agrees |

### What VaultComponentsLib built on these facts

- 17 generated white TGA textures (`scripts/textures.ts`): white, gloss, bevel-highlight, bevel-shade, inner-shadow, soft-radial, soft-shadow, noise, stripes, radial-cone and rounded rectangles for radius 2, 4, 6, 8, 12, 16 and full. 193,292 bytes with the manifest. verified (local)
- Recipe `layers`, `gradient`, `mask` and `shadow` fields in `Core/Paint.lua`; `VCL.Paint` for any region; `VCL.Animate`. See the ADRs above.

## The DaylightUI comparison

The owner reports that DaylightUI's textures were restrictive. A 3D look in another color meant regenerating the textures with the shading built in. Laying a shading texture over the color at some opacity did not give the look.

From [research 03](03-daylightui-study.md): DaylightUI's style layer drew shells with a separate shadow, an outline, an optional warm band with a lighter top line for a bevelled rim, and the background. prior art

Our reading, in our own words (no DaylightUI code was read for this note; the checkout is no longer on this machine):

- A single overlay at partial opacity cannot both lighten the top and darken the bottom. With `BLEND` it washes the color toward the overlay's color. With `MOD` it can only darken. With `ADD` it can only lighten. unverified (inference from the blend modes)
- When shading and color live in one texture, every new color needs new art.
- Separating them fixes both: a white fill tinted to the color, a highlight layer with `ADD` (or `BLEND` tinted white), and a shade layer with `BLEND` tinted black (or `MOD`). Each layer has its own alpha. The in-game checklist compares the look in two colors with no colored art.

## Gradients: fidelity per kind

The six V2 gradient packs hold 2,183 gradients: 1,624 linear, 160 radial, 354 conic, 45 mesh. verified (local), by `scripts/gradients.test.ts`

| Kind | Technique | What is exact | What may differ |
| --- | --- | --- | --- |
| Linear, two stops, 0/90/180/270 degrees | one `SetGradient` | everything, if the orientation is as assumed | orientation unverified |
| Linear, multi-stop, 0/90/180/270 | one strip texture per segment | colors at every stop | sRGB blending between stops (refined at build time) |
| Linear, other angles | skewed segment quads, clipped by a mask | stop colors | mask clipping and the triangle split are unverified |
| Radial | sector polygon in rings, 8 to 24 sides | colors along each sector line | polygon edges may be visible; elliptical shape is approximate |
| Conic | wedges of at most 10 degrees | colors at each wedge edge | a seam or pinch near the center is possible |
| Mesh | tinted radial-cone blobs, one per layer | blob positions and colors | soft falloff is a straight fade, not the CSS shape |

- **Color space.** Browsers blend `oklch()` stops in OKLab; texture corners blend in sRGB. The build adds stops where the two differ. measured: worst case 30.49/255 at depth 3 and 6.67/255 at depth 6 (`cyberpunk/strawberry-turquoise-fresh`), about 3/255 for in-gamut colors. A test holds every pack gradient within 8/255.
- **Cost.** measured (headless counts): a radial gradient can use about 129 textures, a conic one 36 or more. Frame time in game is not measured.
- **Text.** A FontString takes one color. A gradient on text shows its first stop. verified (Blizzard source): `FontString` has no color-gradient method; its only gradient is `SetAlphaGradient` (a fade of alpha across characters).
- **Draw sublevels** run from -8 to 7 in one draw layer. verified (Blizzard source): `textureSubLevel` is limited to -8..7 in `UI.xsd`. A gradient that needs more sublevels than are left falls back to two colors.

## SVG and other probes

| Probe | What we know | Why it matters |
| --- | --- | --- |
| `TextureBase:SetSVG(svgAsset)` | Documented, returns success. No use in Blizzard's source. verified (Blizzard source). Whether an AddOn SVG file loads, and whether its gradients draw, is unverified | If it works, linear and radial gradients could become one texture |
| `VertexColor` animation | `<VertexColor>` is an animation element in `UI.xsd`. verified (Blizzard source). `CreateAnimation("VertexColor")` from Lua is unverified; VCL wraps it in `pcall` and falls back to the end state | Color transitions on hover |
| `OnSizeChanged` on a frame anchored with `SetAllPoints` | unverified | The gradient and shadow sizers depend on it |
| Textures and a sizer frame created on a Blizzard parent | unverified (taint) | `VCL.Paint` with a complex gradient on Blizzard art |
| `FontString:SetSpacing(spacing)` | verified (Blizzard source): takes extra UI units between lines. How it looks at our line heights is unverified | ADR-0027's line-height rule |
| AddOn compartment | `AddonCompartmentFrame` exists on Forever (`Blizzard_Minimap/Camelot/AddonCompartment.xml`). verified (Blizzard source). Our entry is unverified in game | ADR-0028 |

## Animation

- **Types** used in Blizzard XML: Alpha, Scale, Translation, Rotation, Path (control points, curve `SMOOTH` or `NONE`), FlipBook and TextureCoordTranslation. verified (Blizzard source)
- **Smoothing** `NONE`, `IN`, `OUT`, `IN_OUT`; **looping** `NONE`, `REPEAT`, `BOUNCE`. verified (Blizzard source)
- After a group ends, scale, translation and rotation revert. Only alpha can stay, with `SetToFinalAlpha(true)`. verified (Blizzard source)
- Width, height and anchors cannot be animated. verified (Blizzard source): no animation type for them.
- **Reduced motion** has no system setting to read; it is our own switch (`VCL.Animate.SetReducedMotion`). unverified: no Forever API found for an OS-level preference.
  - Revision 2026-12-19: the game's own Options > Accessibility "Motion Sickness" checkbox is a proxy over two camera CVars (it reads on when CameraKeepCharacterCentered is off and CameraReduceUnexpectedMovement is on). VaultUI now uses it as the default for `reducedMotion` ([ADR-0056](../decisions/ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md)). verified (Blizzard source: `Blizzard_SettingsDefinitions_Frame/Accessibility.lua`); whether both CVars exist on Forever is unverified until the in-game check.
- `IsProtected` can return a secret (`SecretReturnsForAspect ObjectSecurity`). verified (Blizzard source). VCL treats a secret or failed answer as protected.

## Class colors

- `C_ClassColor.GetClassColor(className)` returns a `ColorMixin` and may return nothing. verified (Blizzard source)
- `RAID_CLASS_COLORS` is defined in `Blizzard_SharedXML/ClassColors.lua`. verified (Blizzard source)
- `GetNumClasses` and `GetClassInfo` are not in the API docs but Blizzard's Classic code calls them (`Blizzard_HeirloomCollection.lua`). verified (Blizzard source)
- `CUSTOM_CLASS_COLORS` does not appear in Blizzard's source; it is a community convention. verified (Blizzard source)

## Open questions

1. Does `MOD` ignore alpha, and does `ADD` use it? (Lab: bevel-shade with `MOD` against `BLEND` tinted black.)
2. Does nine-slice work on a mask texture, so rounded corners keep their size on any frame?
3. Is `SetGradient`'s `minColor` the bottom for `VERTICAL` and the left for `HORIZONTAL`?
4. Does a mask clip a quad moved with `SetVertexOffset`, and which diagonal splits it?
5. Does `CreateAnimation("VertexColor")` work from AddOn code?
6. Does `OnSizeChanged` fire on a sizer anchored with `SetAllPoints`, at first layout and on resize?
7. Does `SetSVG` load an AddOn SVG, and does it draw gradients?
8. What do complex gradients cost per frame with many on screen?
9. Do our textures and sizer frames on a Blizzard parent cause taint?
10. Should all six gradient packs ship publicly (ADR-0031's licensing risk)? Owner's call. Answered in part: the AddOn ships a sampler, at most 6 per group (ADR-0033); whether the repository keeps the full sources is still open.

## Sources

- Pinned Blizzard UI source, `.cache/wow-ui-source/` (Gethe/wow-ui-source, branch `forever`, commit `28a0b34`, build 1.60.1.71427):
  - `Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleTextureBaseAPIDocumentation.lua`, `SimpleTextureAPIDocumentation.lua`, `SimpleFontAPIDocumentation.lua`, `ClassColorDocumentation.lua`
  - `Interface/AddOns/Blizzard_SharedXML/UI.xsd` (`ALPHAMODE`, animation elements)
  - `Interface/AddOns/Blizzard_SharedXML/ClassColors.lua`
  - `Interface/AddOns/Blizzard_Minimap/Camelot/AddonCompartment.xml`, `Blizzard_Minimap.toc`
  - `Interface/AddOns/Blizzard_ArtifactUI/Blizzard_ArtifactPerks.lua` (`SetVertexOffset`)
  - `Interface/AddOns/Blizzard_Collections/Classic/Blizzard_HeirloomCollection.lua` (`GetNumClasses`)
- `bun run api` on SetBlendMode, SetGradient, SetVertexOffset, SetSVG, SetSpacing, GetClassColor, IsProtected (build 1.60.1.71427).
- Our code and tests: `scripts/textures.ts`, `scripts/textures.test.ts`, `scripts/gradients.ts`, `scripts/gradients.test.ts`, `addons/VaultComponentsLib/Core/` (Paint, Region, Gradient, Animate, ClassColor, Textures, Media), `tests/VaultComponentsLib/`.
- [Research 03](03-daylightui-study.md) (DaylightUI study) and [research 08](08-wow-rendering-capabilities.md) (rendering capabilities).
- The owner's account of DaylightUI's textures, 2026-12-17.
