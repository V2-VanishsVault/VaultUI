# WoW: Forever rendering and styling primitives, mapped to CSS

Research note 08. Status: complete (desk research; no in-game tests yet). Date: 2026-12-17.

Scope: what WoW: Forever can draw, how each CSS styling idea maps onto it, what it costs, and which primitives VaultComponentsLib's renderer should be built on. Goals come from [`../plan/BRIEF.md`](../plan/BRIEF.md).

## Summary

- **WoW does not paint boxes.** Every CSS visual (background, border, shadow, radius) becomes one or more Texture regions or pre-made art. The component library's renderer is a *region factory with pools*, not a style applier.
- **Native and good:** solid fills, two-colour gradients (vertical or horizontal only), one-texture nine-slice (`SetTextureSliceMargins`), texture masks, shader radial progress, 5 blend modes (normal, add, multiply, alpha-key, opaque), greyscale, per-region alpha, rectangular clipping, scroll-edge fades, a declarative engine-run animation system with 11 animation types and 5 easing presets, and StatusBars with built-in smoothing and a radial mode.
- **Little-used engine features worth a spike:** `VectorGraphics` / `Texture:SetSVG` (SVG 1.1 subset, patch 12.1.0, unused by Blizzard so far), `SetOnUpdateMode` (12.1.0), `SetVertexOffset` (skewed quads, since 7.2.0), frame buffers for true group opacity (since 9.1.0). None of these is Forever-only: the 12.1.0 ones are also in retail 12.1.7 (corrected in verification).
- **Impossible at runtime:** blur (`filter`/`backdrop-filter`), custom shaders, letter spacing, variable-font axes, smooth gradient text, masking text or whole groups, rounded clipping of mixed content, static rotation of whole frames (there is no `Frame:SetRotation`; an animated `Rotation` on a frame is unverified, see [Open questions](#open-questions)) (corrected in verification), and *arbitrary values* for radius, shadow and blur (only the sizes you ship art for).
- **Recommendation:** build 10 renderer primitives (Surface, Text, Glyph, Progress, Line, Motion, Layer, Clip/Fade, Pixel, Media), generate radius/shadow/mask/glow textures from tokens at build time with Bun, never give a component its own OnUpdate, and use the native `SetRoundLayoutToNearestPixel` for crisp 1 px borders (Blizzard has deprecated the Lua `PixelUtil` setters).

## How this was verified

Evidence labels used below:

| Label | Meaning |
|---|---|
| **[api]** | Checked with `luajit tools/api.lua <Name>` in the DaylightUI checkout, which reads Blizzard's own generated API documentation for the Forever client (`tests/blizzard/*Documentation.lua`). Proves the method exists on Forever and gives its signature and secret-value rules. It does **not** prove runtime behaviour. That checkout is pinned to beta build 1.60.1.70205; every documentation file cited here is byte-identical in the live 1.60.1.71427 snapshot, except two FrameStrata secret-value lines in `SimpleFrameAPIDocumentation.lua` (corrected in verification). |
| **[xsd]** | Read from `Interface/AddOns/Blizzard_SharedXML/UI.xsd` on the `forever` branch of Gethe/wow-ui-source. This XML schema is Blizzard's own list of valid XML attributes and enum strings. |
| **[src]** | Seen in Blizzard's Forever UI source (Gethe/wow-ui-source, branch `forever`, snapshot fetched 2026-12-17). Shows that Blizzard itself uses the feature this way. |
| **[wiki]** | Community documentation, mostly warcraft.wiki.gg. URL given in Sources. |
| **[daylight]** | Behaviour relied on by DaylightUI code that has shipped and been used in game. Read for learning only; nothing copied. |
| **[unverified]** | From memory or inference. Needs an in-game test before the design depends on it. |

Nothing in this note was tested inside the running game client during this research. Every "verify in client" item is collected under [Open questions](#open-questions).

## Mental model: CSS box vs WoW region tree

A web page is a tree of **elements**; the browser lays them out (flow, flexbox, grid) and paints each one's box (background, border, shadow, text). WoW has no layout engine of that kind and no box painting. Everything you see is a flat list of **regions** (textured quads and text runs) that you position by hand.

| Web idea | WoW / Lua idea | Notes |
|---|---|---|
| Element (`<div>`) | **Frame** (`CreateFrame("Frame", name, parent, template)`) | A frame has no visual of its own. It is a container that owns regions and child frames, receives mouse/keyboard input and runs scripts. |
| Background / border / image painting | **Region** objects owned by a frame: `Texture`, `FontString`, `Line`, `MaskTexture`, `VectorGraphics` | Regions are not frames: they cannot have children or scripts like `OnClick`. Created with `frame:CreateTexture()`, `frame:CreateFontString()` etc. |
| CSS layout (`position`, flex, grid) | **Anchors**: `region:SetPoint("TOPLEFT", other, "BOTTOMLEFT", x, y)` plus `SetSize` | Closest to `position: absolute` with `top/left/right/bottom` relative to *any* other region, not just the parent. Blizzard ships some helpers (`LayoutFrame`, `GridLayoutUtil`) but no flexbox. Covered by other research notes. |
| `z-index` | **Frame strata** + **frame level** (for frames), **draw layer** + **sublevel** (for regions inside one frame) | See [Stacking](#stacking-strata-levels-layers-sublevels). |
| Stylesheet / class | **Template** (XML `virtual="true"` frame or Lua mixin) and **Font objects** (named, reusable font definitions) | There is no cascade. A "style" is code you run against a region. |
| `px` | **UI unit** (`uiUnit` in Blizzard docs) | 768 UI units = the screen height at an effective scale of 1 ([src] `PixelUtil.lua`). Not a device pixel; see [pixel-perfect](#clipping-alpha-scale-and-pixel-perfect-rendering). |
| Colour `rgb(255 128 0 / 50%)` | Floats `0..1`: `r, g, b, a` | `CreateColor(r, g, b, a)` returns a `ColorMixin` object ([src] `Blizzard_SharedXMLBase/Color.lua`). Hex helpers exist (`CreateColorFromHexString`). |

The single most important consequence: **every visual CSS property becomes one or more extra regions or a texture file.** A "card" with background, 1 px border and soft shadow is not one box; it is roughly 1 background texture + 4 border textures (or one nine-slice texture) + a shadow texture. The renderer this library builds is therefore a *region factory and pool*, not a style applier.

## Textures

A **Texture** is a rectangle (a quad: 4 vertices, 2 triangles) drawn with an image, a solid colour, an atlas element, an SVG, or a shader-driven mode (nine-slice, radial progress). Method set verified on Forever [api] from `SimpleTextureBaseAPIDocumentation.lua` and `SimpleTextureAPIDocumentation.lua`. `Line` shares the `TextureBase` methods; only `Texture` adds mask methods.

### Fill: colour, file, atlas

| Method | What it does | CSS analogue | Evidence |
|---|---|---|---|
| `SetColorTexture(r, g, b, a?)` | Solid colour quad, no file needed. | `background-color` | [api] |
| `SetTexture(asset, wrapH?, wrapV?, filterMode?)` | Image from a game file path, a file ID, or a file in your AddOn folder (`Interface\\AddOns\\VaultUI\\Media\\x.tga`). Returns `success`. Wrap modes: `CLAMP`, `REPEAT`, `CLAMPTOBLACK`, `CLAMPTOBLACKADDITIVE`, `CLAMPTOWHITE`, `MIRROR` [xsd]. | `background-image`, `background-repeat` | [api], [xsd] |
| `SetAtlas(name, useAtlasSize, filterMode?, resetTexCoords?, wrapH?, wrapV?)` | A named rectangle inside one of Blizzard's sprite sheets. Atlases can carry their own nine-slice data, which `SetAtlas` loads automatically. | CSS sprite (`background-position`) | [api]; slice note from the doc string of `ClearTextureSlice` |
| `SetHorizTile` / `SetVertTile` | Tile instead of stretch. | `background-repeat` | [api] |
| `SetSpriteSheetCell(cell, rows, cols, w?, h?)` | Pick one cell of a grid sprite sheet without computing tex coords. Blizzard uses it for raid target icons. | sprite sheet | [api], [src] `TargetFrame.lua` |
| `SetBlockingLoadsRequested(bool)` | Load the file synchronously instead of streaming. Avoids a one-frame blank flash; costs a hitch. | `<img decoding="sync">` | [api] |

File formats for AddOn art: `.tga` and `.blp` are the long-standing formats. `.png` was added in retail patch 10.0.7 and the path must include the `.png` extension [wiki: Wowpedia mirror of SetTexture]. On Forever it works in practice: the installed DaylightUI ships 652 PNG files and YukiWheel loads `disc.png` via `SetTexture` and `SetSwipeTexture` [daylight; installed AddOns folder]. Keep dimensions powers of two (64, 128, 256...) to be safe with wrapping and mipmaps. The wiki's SetTexture page says custom images (BLP, JPEG, PNG or TGA) *must* be power-of-two, but DaylightUI loads non-power-of-two PNGs on Forever (for example a 344x275 logo glow in its options home screen) [wiki], [daylight]; treat non-power-of-two as working for static art and avoid it for anything tiled, wrapped or mipmapped (corrected in verification).

Filter modes for `filterMode`: `LINEAR`, `TRILINEAR`, `NEAREST` [wiki]; only `TRILINEAR` appears in Blizzard source [src]. `NEAREST` is the CSS `image-rendering: pixelated` equivalent.

### Colour modulation and gradients

| Method | What it does | CSS analogue | Evidence |
|---|---|---|---|
| `SetVertexColor(r, g, b, a?)` | Multiplies every texel by this colour. A white texture + vertex colour = any solid colour, which is how one white texture file can be recoloured at runtime. | `filter: brightness()` for values below 1; tint | [api] (on `Region`, so also FontStrings) |
| `SetGradient(orientation, minColor, maxColor)` | Per-vertex colour: two vertices get `minColor`, two get `maxColor`, the GPU interpolates between. Colours are `ColorMixin` objects from `CreateColor(r, g, b, a)`; alpha is honoured. | `linear-gradient` | [api] |
| `SetDesaturated(bool)` / `SetDesaturation(0..1)` | Greyscale, full or partial. | `filter: grayscale()` | [api] |
| `SetBlendMode(mode)` | How the quad combines with what is already drawn. | `mix-blend-mode` (a small subset) | [api], modes from [xsd] |

**Gradient orientations: only `HORIZONTAL` and `VERTICAL`** ([xsd] `ORIENTATION` enum has exactly those two). `HORIZONTAL` runs min (left) to max (right); `VERTICAL` runs min (bottom) to max (top) [wiki] — note that "min at the bottom" is the opposite of CSS `to bottom`. There are no colour stops: a gradient has exactly two colours. Ways to go further:

- **Multi-stop gradient:** chain several textures side by side, each with its own two-stop gradient (3 textures = 4 stops).
- **Diagonal or any-angle gradient:** a gradient texture rotated with an animation or `SetRotation`, oversized by about 1.42x (√2) and clipped by a parent frame with `SetClipsChildren(true)`. Or ship a pre-drawn diagonal gradient image (white-to-transparent) and tint it with `SetVertexColor`.
- **Radial / conic gradient:** no runtime API. Use a pre-drawn white radial image tinted with `SetVertexColor`, or an SVG with `<radialGradient>` (two stops only, see [VectorGraphics](#vectorgraphics-svg)). A conic sweep can be faked with the radial progress mode below.

**Blend modes** (`SetBlendMode`, XML `alphaMode`) [xsd]: `DISABLE` (opaque, ignores alpha), `BLEND` (normal alpha, the default), `ALPHAKEY` (1-bit alpha cut-out), `ADD` (additive: brightens, used for glows and highlights; the most common mode in Blizzard XML, 1,815 uses), `MOD` (multiply: darkens, good for grain or shading overlays). There is no screen, overlay, soft-light, difference or hue mode. A `MOD` texture multiplies what is below; `ADD` with a dark colour does almost nothing.

### Geometry: tex coords, rotation, vertex offsets

| Method | What it does | CSS analogue | Evidence |
|---|---|---|---|
| `SetTexCoord(left, right, top, bottom)` or the 8-argument corner form (Blizzard's generated docs label arguments 3-4 `bottom, top`, but Blizzard's own calls pass top then bottom, [src] `NineSlice.lua`) | Choose which part of the image maps onto the quad. Swap left/right to mirror. Cropping 7% off each edge (`0.07, 0.93, 0.07, 0.93`) is the classic way to hide the baked border on spell icons. | `object-fit`, `background-position`, `transform: scaleX(-1)` for mirroring | [api] |
| `SetRotation(radians, normalizedRotationPoint?)` | Rotates the texture. DaylightUI makes a diamond by rotating a plain white square 45° ([daylight] `InstallerChrome.lua`). The wiki describes the maths as an image-space transform with a √2 shrink (so a square rotated 45° fits inside its own rect) and an off-centre pivot quirk. The diamond does not tell the two models apart: both give a diamond, only its size differs (inscribed in the rect vs. √2 larger) (corrected in verification). **Verify the exact behaviour in client before building on it.** | `transform: rotate()` (static) | [api], [wiki], [daylight] |
| `SetVertexOffset(vertexIndex, x, y)` / `ClearVertexOffsets()` | Moves one of the four corners by an offset in UI units. Indices: 1 upper-left, 2 lower-left, 3 upper-right, 4 lower-right (globals `UPPER_LEFT_VERTEX` etc., [src] `Constants.lua`). Lets one quad become a parallelogram or trapezoid. Blizzard uses it to draw angled connector lines in the Artifact UI. | `transform: skew()`, `clip-path: polygon()` with 4 points | [api], [src] `Blizzard_ArtifactPerks.lua` |

### Shader-driven texture modes

These three are newer engine features that replace work addons used to do with many textures. All verified to exist on Forever [api]; all used by Blizzard UI [src] except SVG.

1. **Nine-slice in one texture:** `SetTextureSliceMargins(left, top, right, bottom)` + `SetTextureSliceMode(Enum.UITextureSliceMode.Stretched | Tiled)` ([api]; enum in `UITextureConstantsDocumentation.lua`). Blizzard's own doc string calls this "preferred over legacy nineslice approach that uses 9 separate textures". The corners stay their pixel size while edges and centre stretch or tile. This is the `border-image` equivalent and the best tool for rounded panels: draw one rounded-rectangle image, slice it, and it fits any size with 1 region instead of 9.
2. **Radial progress bar:** `SetRadialProgressBarPercent(0..1)`, `SetRadialProgressBarStartOffset`, `SetRadialProgressBarEndOffset`, `SetRadialProgressBarReverse`, `SetRadialProgressBarFeather` (soft edge), `ClearRadialProgressBar()`. A pie / ring sweep drawn by the shader, start angle "0 is at the bottom" per the doc string. Blizzard uses it in the gamepad reticle and input icons [src]. This is the CSS trick of masking with a `conic-gradient`, done natively. `GetRadialProgressBarPercent` returns a **secret** when fed secret data (secret aspect `RadialProgress`), which is fine for display.
3. **SVG:** `SetSVG(asset)`; see [VectorGraphics](#vectorgraphics-svg).

### Pixel snapping on textures

- `SetSnapToPixelGrid(bool)` and `SetTexelSnappingBias(0..1)` [api]. The XML default for `snapToPixelGrid` is `true` [xsd]. Snapping keeps 1-pixel lines crisp; turning it off is needed for smooth sub-pixel motion (a texture that slides 0.3 px per frame jitters when snapped).
- `NineSliceUtil.DisableSharpening(container)` [src] is Blizzard's helper that sets `SetSnapToPixelGrid(false)` and `SetTexelSnappingBias(0)` on every piece of a nine-slice; layouts opt in with `disableSharpening`. Why a given layout needs it is not documented; smooth scaling is the likely reason [unverified].

## Masks

A **MaskTexture** is a texture whose *alpha channel* decides where other textures are visible. Create it with `frame:CreateMaskTexture()`, give it an image (`SetTexture` / `SetAtlas`), anchor and size it like any region, then call `texture:AddMaskTexture(mask)` on each texture that should be cut. One mask can serve many textures; one texture can take several masks (`GetNumMaskTextures`) [api].

| Fact | Evidence |
|---|---|
| Only `Texture` has `AddMaskTexture`. **FontStrings, Lines, frames and VectorGraphics cannot be masked.** | [api] (the method exists only on `Texture`); VectorGraphics limitation from [wiki] |
| Blizzard sets mask wrap mode to `CLAMPTOBLACKADDITIVE` on 258 of the 264 XML `<MaskTexture>` tags that set a wrap mode at all (291 tags in total; 27 set none, 4 use `CLAMPTOBLACK`, 2 `CLAMP`) (corrected in verification), so the area outside the mask image counts as "hidden" instead of smearing the edge pixel outward. Do the same. | [src] |
| Common shipped mask art: `Interface\CharacterFrame\TempPortraitAlphaMask` (circle, 88 XML mask uses (corrected in verification)), atlases `CircleMask`, `CircleMaskScalable`, `SquareMask`, `UI-Frame-IconMask`. | [src] |
| Masks are regions with anchors and a size, so moving a mask across a texture (a "shine sweep" reveal) should be possible with a Translation animation on the mask. Blizzard's own `AnimatedShine` uses moving `ADD` textures instead, not masks. | [unverified]; `AnimatedShine.xml` [src] |

CSS mapping: `mask-image` and `clip-path: circle()` → native for textures. `border-radius` on an image → mask it with a rounded-rect or circle mask. `clip-path` on text or on a whole component → impossible directly; the only content-wide soft mask is the edge fade described under [Clipping](#clipping-alpha-scale-and-pixel-perfect-rendering).

### VectorGraphics (SVG)

Forever's API documentation includes a `VectorGraphics` region type (`frame:CreateVectorGraphics(name, layer, template, subLevel)`) with `SetSVG(asset)`, `HasSVG`, `ClearSVG`, `GetSVGFileID`, and `TextureBase:SetSVG` on ordinary textures [api]. The wiki lists it as added in retail patch 12.1.0 (2026-08-11) [wiki]. Its presence on Forever comes from the API docs, not the wiki: `SimpleVectorGraphicsAPIDocumentation.lua` is in both the 1.60.1.70205 pin and the live 1.60.1.71427 snapshot, and the installed client is 1.60.1.71427. There is no Forever 1.60.2 (corrected in verification).

What the wiki reports (not tested by me):

- Loads `.svg` files from an AddOn folder (`Interface/AddOns/<AddOn>/file.svg`).
- Supports an SVG 1.1 subset: `rect` (with rounded corners), `circle`, `ellipse`, `line`, `polygon`, `polyline`, `path` (M L H V Q T C S Z; **no elliptical arcs**), `g`, `linearGradient` and `radialGradient` (**first and last stop only**), fill, stroke (caps, joins, dashes), opacity, `transform`.
- No `<use>`, `<defs>`, `<style>`. `VectorGraphics` regions do not support rotation, masks or tex coords; use a Texture with `SetSVG` if you need those. The wiki also names a MaskTexture as a workaround, which suggests an SVG can be a mask shape (untested) (corrected in verification).

Not one Blizzard UI file uses it yet [src: zero hits for `SetSVG`, `CreateVectorGraphics` or `<VectorGraphics`]. Two hard limits for a component library:

- **AddOns cannot write files at runtime**, so every SVG must ship in the AddOn. A user cannot type a new shape in settings and get an SVG; only the shipped set exists. Theme colours must come from tinting (`SetVertexColor`, behaviour on VectorGraphics [unverified]) or from shipping one file per colour.
- An SVG scales as a whole. A rounded rectangle stretched from 100x40 to 300x40 gets squashed corners, so SVG does not replace nine-slice for resizable panels. It is a good fit for **icons, glyphs, chevrons, check marks, spinners and badges**.

Verdict: **promising but new and unproven**. Design the icon system so SVG is one backend, with TGA fallbacks, until it is tested on Forever.

## Backdrops and nine-slice

### BackdropTemplateMixin

The pre-2020 `frame:SetBackdrop()` API became a Lua mixin in patch 9.0. A frame must be created with the template to use it: `CreateFrame("Frame", nil, parent, "BackdropTemplate")` [src] `Blizzard_SharedXML/Backdrop.xml`. Methods: `SetBackdrop(info)`, `SetBackdropColor`, `SetBackdropBorderColor`, `SetBorderBlendMode`, `ClearBackdrop`, `ApplyBackdrop` [src] `Backdrop.lua`.

The `info` table takes `bgFile`, `edgeFile`, `tile`, `tileEdge`, `tileSize`, `edgeSize`, `insets`. Internally `ApplyBackdrop` builds a nine-slice layout and calls `NineSliceUtil.ApplyLayout`, which creates **9 textures** (4 corners, 4 edges, centre) [src]. A flat 1 px border uses `Interface\Buttons\WHITE8X8` as `edgeFile` with `edgeSize = 1` (common community practice, [daylight] uses `WHITE8X8` throughout).

CSS mapping: `background` + `border` in one call, but with border-image semantics (edge art is an image cut into 8 pieces), no radius, and one colour for all four sides. Per-side border colours need separate textures.

Verdict for VaultComponentsLib: **use it only for compatibility**. It allocates 9 textures and re-lays them out on every size change (`OnBackdropSizeChanged`). For a flat design system, 4 thin `SetColorTexture` edge textures + 1 background texture are simpler and let each side have its own colour and width; for art borders, one texture with `SetTextureSliceMargins` does the same job as 9.

### NineSliceUtil and layouts

`NineSliceUtil` ([src] `Blizzard_SharedXML/NineSlice.lua`) builds the nine pieces from a **layout table** keyed `TopLeftCorner`, `TopEdge`, `Center` and so on, each naming an atlas and optional layer, sublevel and offsets. `mirrorLayout` builds the right and bottom pieces by mirroring the top-left ones. API: `ApplyLayout(container, layout, textureKit)`, `ApplyLayoutByName`, `GetLayout`, `AddLayout`, `DisableSharpening`, `SetLayoutShown`. `NineSlicePanelMixin` adds `SetCenterColor`, `SetBorderColor`, `SetVertexColor`, `SetBlendMode`.

Named layouts shipped on Forever ([src] `Mainline/NineSliceLayouts.lua`) include `SimplePanelTemplate`, `PortraitFrameTemplate`, `ButtonFrameTemplateNoPortrait`, `InsetFrameTemplate`, `Dialog`, `GenericMetal`, `TooltipDefaultLayout`, `TooltipDefaultDarkLayout`, `ChatBubble`, `IdenticalCornersLayout`, `UniqueCornersLayout`, `ThreeSliceHorizontalLayout`, `ThreeSliceVerticalLayout` and about 25 more.

Use: reskinning **Blizzard's own frames** means finding their `NineSlice` child and recolouring or hiding it, so the library needs a NineSlice adapter. For new components, prefer `SetTextureSliceMargins` on one texture.

## FontStrings and fonts

A **FontString** is a text region (`frame:CreateFontString(name, layer, fontTemplate)`). It draws one string, optionally wrapped over several lines, inside its own rect. Methods verified on Forever [api] from `SimpleFontStringAPIDocumentation.lua`.

### Font objects: the closest thing to a CSS class

A **Font object** is a named, reusable font definition (`CreateFont("VaultFontBody")` or XML `<Font>`/`<FontFamily>`). A FontString points at one with `SetFontObject(fontObj)`. Blizzard's whole UI uses font objects such as `GameFontNormal`, `SystemFont_Huge1_Outline` [src] `Blizzard_Fonts_Shared`. A `FontFamily` picks a different file per alphabet (roman, korean, simplifiedchinese, traditionalchinese, russian) [xsd] `FONTALPHABET`, which is how one style works in every client language.

Changing a font object's settings is reported to restyle every FontString that uses it [unverified: community knowledge; test]. If true, a theme's typography tokens should be font objects, one per token (for example `Vault_Text_sm`, `Vault_Text_lg_Bold`), so a theme switch is a handful of calls instead of a walk over every FontString.

### Properties

| Method | What it does | CSS analogue | Evidence |
|---|---|---|---|
| `SetFont(file, height, flags)` | Font file, size in UI units, and a comma-separated flag string. `flags` is required (pass `""`) since 10.0 for non-FontString objects. | `font-family`, `font-size` | [api], [wiki] |
| flags `OUTLINE`, `THICKOUTLINE`, `MONOCHROME`, `SLUG` | Black outline (normal / thick), no anti-aliasing, or render through the Slug vector-glyph library. XML spells the outline as `outline="NORMAL"`/`"THICK"` and Slug as `slug="true"` [xsd]; Blizzard ships `*_Slug` font families [src] `GameFonts.xml`. **The outline colour is always black**; there is no outline width or colour control. | `-webkit-text-stroke` (black only) | [wiki], [xsd], [src] |
| `SetTextColor(r, g, b, a)` | Text colour. Inline `\|cAARRGGBB...\|r` escapes colour parts of a string; `ColorMixin:WrapTextInColorCode` builds them. | `color`, `<span style=color>` | [api], [src] `Color.lua` |
| `SetShadowColor(r, g, b, a)`, `SetShadowOffset(x, y)` | One hard drop shadow (a copy of the glyphs, offset). **No blur radius, no spread, no second shadow.** | `text-shadow: x y 0 color` (blur must be 0) | [api] |
| `SetJustifyH("LEFT"\|"CENTER"\|"RIGHT")`, `SetJustifyV("TOP"\|"MIDDLE"\|"BOTTOM")` | Horizontal / vertical alignment inside the FontString's rect. No `justify` (full justification). | `text-align`, `align-content` | [api], [xsd] |
| `SetWordWrap`, `SetNonSpaceWrap`, `SetMaxLines`, `SetIndentedWordWrap`, `IsTruncated`, `SetTextToFit` | Wrapping control. Text that does not fit is cut with an ellipsis. `SetMaxLines(1)` + `SetWordWrap(false)` is single-line truncate. | `white-space`, `overflow-wrap`, `-webkit-line-clamp`, `text-overflow: ellipsis` | [api] |
| `SetSpacing(n)` | **Extra space between lines**, in UI units. Not letter spacing. | `line-height` (additive) | [api] |
| `SetRotation(radians)` | Rotates the text. | `transform: rotate()` on text | [api] |
| `SetTextScale(s)`, `SetSmoothScaling(bool)`, `SetScaleAnimationMode(FontSize\|Vertex)` | Scale text without changing the font height; choose how a Scale animation treats text. Blizzard's enum doc strings: `FontSize` changes the font height, so it steps in small jumps and can re-lay out fixed-size text; `Vertex` scales the drawn glyphs smoothly without re-layout, but can pixelate badly on non-Slug fonts (corrected in verification). | `font-size` animation vs `transform: scale()` | [api] `UISharedDocumentation.lua`, [xsd] |
| `SetAlphaGradient(start, length)` | Fades the string's alpha from character index `start` over a `length` (unit not documented; [unverified]). Blizzard uses it for the typewriter reveal of quest text; ScrollBox uses the frame version for edge fades. | `mask-image: linear-gradient` on text, typewriter effect | [api], [src] `QuestFrame.lua`, `ScrollBox.lua` |
| `GetStringWidth`, `GetUnboundedStringWidth`, `GetStringHeight`, `GetNumLines` | Measure text, for auto-sizing buttons and badges. | `getBoundingClientRect()` on text | [api] |
| Inline `\|T file:h:w\|t` and `\|A atlas:h:w\|a` | Icons inside text. Helpers `CreateTextureMarkup`, `CreateAtlasMarkup` [src] `TextureUtil.lua`. `SetDesaturateEmbeddedTextures` greys them. | inline `<img>` | [api], [src] |

### What text cannot do

- **No letter spacing** (`letter-spacing`): no API. Emulate by splitting text into one FontString per character (expensive, breaks wrapping, kerning and localisation); only for short display text. [api: absence in method list]
- **No font weight or style switch**: bold or italic means a different font file. There is no synthetic bold. Variable fonts: no API to choose an axis value; a variable `.ttf` would render at its default instance at best [unverified].
- **No gradient text**: FontStrings cannot take `SetGradient` (that is `TextureBase` only) and cannot be masked. Emulate with per-character colour codes (a stepped gradient) or by drawing the text as a pre-made texture. `SetAlphaGradient` only fades alpha.
- **No text blur or glow**: emulate a glow with an `ADD`-blended soft texture behind the text, or by stacking several offset shadow FontStrings (costly).
- **No underline / strike-through**: draw a 1 px texture under the text, measured with `GetStringWidth`.

### Fonts available

Bundled with the client [src] (grep of `Fonts\*.TTF` across the Forever UI): `FRIZQT__.TTF` (Friz Quadrata, the classic WoW UI face) and its Cyrillic variant, `ARIALN.TTF` (Arial Narrow), `MORPHEUS.TTF` (decorative quest/book face), `SKURRI.TTF` (damage numbers), `2002.TTF` / `2002B.TTF` (Korean regular/bold), `K_Pagetext.TTF`, `K_Damage.TTF`, `ARKai_T.TTF`, `ARHei.TTF`, `bLEI00D.TTF`, `bHEI00M.TTF` and others for Chinese. Note there is **no general-purpose bold Latin sans** in the set, so a modern design system has to ship its own font files.

AddOns can ship `.ttf` and `.otf` files and point `SetFont` at `Interface\\AddOns\\<AddOn>\\Media\\Fonts\\x.ttf`. Evidence: 89 `.ttf` and 5 `.otf` files in the installed AddOns, including BigWigs' `NotoSans-Medium.otf` [installed AddOns folder]. `C_UIFileAsset.IsKnownFile(path)` reports whether the client knows a file "either as a shipped asset or a locally existing loose file" [api]. Since patch 9.0.1, new files under `Interface/AddOns/` are picked up by a `/reload`; a full client restart is no longer needed [wiki: SetTexture patch notes] (corrected in verification; still confirm on Forever). Check each font's licence before bundling it (SIL OFL fonts such as Inter or Noto are safe choices).

**LibSharedMedia-3.0** (LGPL v2.1, by Elkano; present in DaylightUI, BigWigs, Manners, RareScanner here) is the de-facto registry for sharing media between AddOns. Media types: `font`, `statusbar`, `border`, `background`, `sound`; `LSM:Register(type, key, path)`, `LSM:Fetch(type, key)`, callback `LibSharedMedia_Registered` [read from installed copy, `DaylightUI/Libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua`]. It rejects files the client does not know (uses `C_UIFileAsset.IsKnownFile`), file paths that do not start with `Interface`, and, on Korean, Russian and Chinese clients, any font registered without a matching `langmask` (`LSM.LOCALE_BIT_*`); pass the right mask for each font's glyph coverage (corrected in verification). VaultUI should **register** its fonts and bar textures with LSM so other AddOns can pick them, and **read** from LSM so users can choose media from other packs. Making LSM a hard dependency of VaultComponentsLib is not required; it can be optional.

## Line, StatusBar, Cooldown

### Line

`frame:CreateLine(name, layer, template, subLevel)` makes a region drawn between two anchors: `SetStartPoint(point, region, x, y)`, `SetEndPoint(...)`, `SetThickness(n)`, `SetHitRectThickness(n)` [api]. It shares all `TextureBase` methods, so it can be a solid colour, a texture, or a two-colour gradient. It cannot take masks (`AddMaskTexture` is Texture-only [api]). Lines have their own animation types, `LineTranslation` and `LineScale` [xsd], used by Blizzard for growing connector lines [src].

CSS mapping: a rotated thin `div` or an SVG `<line>`. Use for dividers at angles, graph lines, connectors, sparklines (one Line per segment). Line ends are square; no round caps (an SVG could do caps).

### StatusBar

A frame type (`CreateFrame("StatusBar")`) that draws a fill texture proportional to a value [api] `SimpleStatusBarAPIDocumentation.lua`:

- `SetMinMaxValues`, `SetValue(value, interpolation)`, `SetStatusBarTexture(asset)`, `SetStatusBarColor`, `SetColorFill(r, g, b, a)` (solid colour without a texture), `SetStatusBarDesaturated`.
- `SetOrientation("HORIZONTAL"|"VERTICAL")`, `SetReverseFill`, `SetRotatesTexture`, `SetFillStyle(Enum.StatusBarFillStyle.Standard | StandardNoRangeFill | Center | Reverse)`.
- **Native smoothing:** `SetValue(v, Enum.StatusBarInterpolation.ExponentialEaseOut)`, `IsInterpolating`, `GetInterpolatedValue`, `SetToTargetValue` [api]. This replaces the old Lua `SmoothStatusBarMixin` [src] and the per-frame `OnUpdate` smoothing most UI suites wrote by hand.
- **Native radial bars:** `SetRenderMode(Enum.StatusBarRenderMode.Radial)` [api], [xsd] `renderMode`. Ring health or cast bars without masks or Cooldown hacks. Blizzard's enum doc string says radial mode drives "the managed texture's radial progress fill percent instead of resizing the texture anchors" [api] `SimpleStatusBarConstantsDocumentation.lua`, so start angle, direction and feather most likely come from the fill texture's `SetRadialProgressBar*` settings (corrected in verification). Test.
- **Timers:** `SetTimerDuration(durationObject, interpolation, direction)` drives the bar from a duration object, which is how a cast or aura bar works with **secret** combat values: the addon never reads the number, the client animates it [api].
- `GetStatusBarTexture()` returns the fill `Texture`, so the fill can take a gradient, a mask, a blend mode, or a `TextureCoordTranslation` animation (moving stripes).

CSS mapping: `<progress>` / `<meter>`, a `div` with animated `width`.

### Cooldown

A frame type (`CreateFrame("Cooldown", nil, parent, "CooldownFrameTemplate")`) that draws a clock sweep over an icon from a start time and duration [api] `FrameAPICooldownDocumentation.lua`:

- **Swipe** (the dark pie): `SetDrawSwipe`, `SetSwipeColor`, `SetSwipeTexture(file, r, g, b, a)`, `SetReverse`, `SetRotation`, `SetTexCoordRange`.
- **Edge** (the bright line on the sweep's leading edge): `SetDrawEdge`, `SetEdgeTexture`, `SetEdgeColor`, `SetEdgeScale`, `SetUseCircularEdge`.
- **Bling** (the flash when it finishes): `SetDrawBling`, `SetBlingTexture`.
- Countdown numbers: `SetHideCountdownNumbers`, `SetCountdownFont`, `SetCountdownFormatter`, `SetCountdownAbbrevThreshold`, `SetCountdownMillisecondsThreshold`, `SetMinimumCountdownDuration`.
- Time sources: `SetCooldown(start, duration, modRate)`, `SetCooldownFromDurationObject` (secret-safe), `SetCooldownFromExpirationTime`, `Pause`/`Resume`/`SetPaused`, `Clear`.

A custom `SetSwipeTexture` with a ring-shaped image gives a circular progress ring (YukiWheel does this with its own PNG [installed AddOns]). For non-time progress, prefer the texture radial-progress mode or a radial StatusBar: Cooldown is built around clock time. In combat on Forever, cooldown and aura times are often **secret**; Cooldown and StatusBar accept them for display, which is exactly what VaultUI needs (see the Midnight-era restrictions in the brief).

## Animations

WoW's animation system is declarative and runs in the engine, like CSS animations and the Web Animations API, not like a JavaScript `requestAnimationFrame` loop. All of it is verified on Forever [api] (`SimpleAnim*APIDocumentation.lua`) and [xsd].

### Structure

- Any region or frame is an **animatable object**: `obj:CreateAnimationGroup(name, template)` [api].
- An **AnimationGroup** is like one CSS `@keyframes` timeline: `group:CreateAnimation(type)` adds animations; `Play(reverse, offset)`, `Pause`, `Stop`, `Restart`, `Finish`, `SetLooping("NONE"|"REPEAT"|"BOUNCE")` [api], [xsd] `ANIMLOOPTYPE`; `SetAnimationSpeedMultiplier(n)`; `SetToFinalAlpha(bool)`; scripts `OnPlay`, `OnPause`, `OnStop`, `OnFinished`, `OnLoop`, `OnUpdate` [xsd] `AnimGroupScriptsType`.
- Each **Animation** has `SetDuration`, `SetStartDelay`, `SetEndDelay`, `SetOrder(n)` (animations with the same order run in parallel; higher orders run after the lower ones finish, like a sequence of keyframe segments), `SetSmoothing`, `SetTarget`/`SetChildKey`/`SetTargetKey` (animate a different region than the group's owner) [api].

| CSS / WAAPI | WoW |
|---|---|
| `animation-duration` | `anim:SetDuration(sec)` |
| `animation-delay` | `SetStartDelay`; negative delay ≈ `group:Play(false, offset)` |
| `animation-iteration-count: infinite` | `SetLooping("REPEAT")` |
| `animation-direction: alternate` | `SetLooping("BOUNCE")` |
| `animation-direction: reverse` | `group:Play(true)` |
| `animation-play-state` | `Pause()` / `Play()` |
| `animation-fill-mode: forwards` | **Only for alpha**: `SetToFinalAlpha(true)`. Other transforms snap back when the group stops; apply the end state yourself in `OnFinished` [community knowledge, unverified in client]. |
| `prefers-reduced-motion` | Not a game setting AddOns can read [unverified]; offer a VaultUI option and use `SetAnimationSpeedMultiplier` or skip groups. |
| `animationend` event | `OnFinished` script |

### Animation types

| Type (`CreateAnimation` string / XML tag) | Key methods | CSS analogue | Notes |
|---|---|---|---|
| `Alpha` | `SetFromAlpha`, `SetToAlpha` | `opacity` keyframes | 3,313 uses in Blizzard XML [src]; the workhorse. |
| `Translation` | `SetOffset(x, y)` | `transform: translate()` | Visual offset only: the anchor layout stays in effect [wiki: AddOn Studio XML/Animations]. Whether the mouse hit area follows the visual is [unverified]. |
| `Scale` | `SetScaleFrom`, `SetScaleTo` (or `SetScale` multiplier), `SetOrigin(point, x, y)` | `transform: scale()` + `transform-origin` | |
| `Rotation` | `SetDegrees` / `SetRadians`, `SetOrigin` | `transform: rotate()` | Rotates the drawn region; spinners. |
| `Path` | `CreateControlPoint()` → `SetOffset`, `SetOrder`; `SetCurveType("NONE"\|"SMOOTH")` | `offset-path` / motion path | `NONE` = straight segments, `SMOOTH` = spline through the points [xsd] `ANIMCURVETYPE`. Only 2 uses in Blizzard XML [src]. |
| `FlipBook` | `SetFlipBookRows`, `Columns`, `Frames`, `FrameWidth`, `FrameHeight` | sprite animation with `steps()` | Plays frames of a sprite-sheet texture. 137 uses [src]. |
| `VertexColor` | `SetStartColor(color)`, `SetEndColor(color)` | `color` / `background-color` transition | Tween a tint. Takes secret colours [api]. |
| `TextureCoordTranslation` | `SetOffset(u, v)` | animating `background-position` | Scrolls the image inside the quad (set the texture's wrap mode to `REPEAT`). Moving stripes, shimmer. |
| `RadialProgress` | `SetFromPercent`, `SetToPercent` | animating a `conic-gradient` mask | Drives a texture's radial-progress mode. [xsd], [src] gamepad reticle. |
| `LineTranslation`, `LineScale` | as Translation / Scale | — | For `Line` regions. [xsd] |

### Easing

`SetSmoothing` accepts exactly `NONE`, `IN`, `OUT`, `IN_OUT`, `OUT_IN` [xsd] `ANIMSMOOTHTYPE`. These map to `linear`, `ease-in`, `ease-out`, `ease-in-out` and the rarely useful out-in; the exact curve (quadratic? cubic?) is not documented [unverified]. **There is no `cubic-bezier()`, `steps()` (except via FlipBook), spring, or overshoot easing.**

Ways to get richer easing:

1. **Chain animations:** split one movement into 2-3 ordered segments with different smoothing to approximate a curve, or add a small overshoot segment for a "back" ease. Stays in the engine, no Lua per frame.
2. **Lua tween with `EasingUtil`:** Blizzard ships `EasingUtil.InQuadratic` ... `InOutQuintic`, `InExponential`, `OutExponential`, `InOutExponential`, `InBack`, `OutBack` [src] `Blizzard_SharedXML/EasingUtil.lua`. Drive properties from one shared `OnUpdate` ticker (see [performance](#onupdate-and-performance)). Needed for anything an Animation cannot target: width/height, anchor offsets, colours on non-texture properties, text, `SetValue` on custom widgets.
3. `Animation:SetSmoothProgress(durationSec)` exists [api] but is undocumented and the wiki entry is inconsistent [wiki]; investigate before relying on it.

### What animations cannot do

- **Size and layout:** no width/height/anchor animation (`width: 0 → 200px` accordions). A Scale animation fakes it visually but also scales children and text. Real size changes need Lua per frame.
- **Arbitrary properties:** no animating backdrop colour, font size (except via Scale), gradient colours (except `VertexColor` on the whole texture), mask position (masks are regions, so they *can* be animated with their own group [unverified]).
- **Transitions:** there is no `transition` property that reacts to a state change. The library must create the group, set from/to values from the current and target state, and play it. This is the core of a `transition` emulation layer.
- **Interrupting:** stopping a group mid-way snaps the region back to its un-animated state. A smooth "reverse from where you are" needs `Play(true, offset)` using `GetProgress()`/`GetElapsed()`, or a Lua tween.

## Stacking: strata, levels, layers, sublevels

CSS has one `z-index` per stacking context. WoW has four nested keys, compared in this order:

| Key | Applies to | Values | Set with | Evidence |
|---|---|---|---|---|
| 1. **Frame strata** | Frames | `BACKGROUND` < `LOW` < `MEDIUM` < `HIGH` < `DIALOG` < `FULLSCREEN` < `FULLSCREEN_DIALOG` < `TOOLTIP` (plus `WORLD`, reserved for the 3D world frame, and `BLIZZARD` in the schema) | `SetFrameStrata`, XML `frameStrata`; `SetFixedFrameStrata(true)` stops a child following its parent | [xsd] `FRAMESTRATA`, [wiki] Frame_Strata |
| 2. **Frame level** | Frames, within one strata | integer `0..10000`; a child defaults to parent + 1 | `SetFrameLevel`, `SetFixedFrameLevel`, `SetUsingParentLevel`, `Raise`/`Lower`, `SetToplevel(true)` (raise on click) | [api], [wiki] SetFrameLevel |
| 3. **Draw layer** | Regions, within one frame | `BACKGROUND` < `BORDER` < `ARTWORK` < `OVERLAY` < `HIGHLIGHT` | `CreateTexture(name, layer)`, `SetDrawLayer(layer, sublevel)` | [api], [xsd] `DRAWLAYER` |
| 4. **Sublevel** | Regions, within one draw layer | integer `-8..7` | 4th argument of `CreateTexture`, 2nd of `SetDrawLayer` | [xsd] `textureSubLevel` min/max |

Rules that surprise web developers:

- **Draw layers only sort inside one strata+level.** A frame's textures and text are drawn at that frame's strata+level, so a child frame at a higher level covers *all* of its parent's regions, whatever their draw layer. To put a parent's border above its children, put that border on an extra child frame with a higher level (the common "overlay frame" pattern). Frames that share a strata *and* level are not drawn as separate blocks: their layers can interleave, which is the effect `SetFlattensRenderLayers` exists to prevent [wiki]. Give overlapping siblings distinct levels or flatten them (corrected in verification).
- **`HIGHLIGHT` is special**: regions in that layer are shown only while the mouse is over the frame [community knowledge, unverified for non-Button frames]. Frames have `LockHighlight`/`UnlockHighlight` [api]. This is a native `:hover` style for free, with no script.
- Two regions with the same layer and sublevel have no guaranteed order [unverified]. Give every region an explicit sublevel.
- Since patch 11.1.7, `SetFrameLevel` on protected frames is blocked in combat for AddOn code [wiki]. Set stacking before combat.
- `SetFlattensRenderLayers(true)` draws all descendant regions as one layer, which stops unrelated overlapping frames from interleaving; `SetToplevel` and `SetClipsChildren` turn it on implicitly [wiki].

Recommended token mapping for the library: CSS-like z tokens map to (strata, level) pairs, for example `base` = MEDIUM/auto, `dropdown` = DIALOG, `modal` = FULLSCREEN_DIALOG, `toast` = HIGH (above action bars), `tooltip` = TOOLTIP. Inside one component, use a fixed recipe of draw layers: shadow `BACKGROUND -8`, fill `BACKGROUND 0`, border `BORDER 0`, content `ARTWORK`, state overlays `OVERLAY`, hover `HIGHLIGHT`.

## Clipping, alpha, scale and pixel-perfect rendering

### Clipping (`overflow: hidden`)

- `frame:SetClipsChildren(true)` clips the frame's descendants to its rectangle [api]; it also turns on render-layer flattening [wiki]. It is **rectangular only**: no rounded clip, no clip to a rotated rect. Which descendants are clipped (models in particular) and whether clipped children still take mouse clicks outside the visible area are not documented [unverified].
- `ScrollFrame` (the classic scroll container) clips its scroll child [community knowledge].
- `Frame:SetAlphaGradient(edgeIndex, CreateVector2D(x, y))` fades a frame's content to transparent at its leading or trailing edge, text included [api]. Blizzard's `ScrollBox` uses it for scroll-edge fades [src] `ScrollBox.lua`. That is the CSS `mask-image: linear-gradient(...)` fade on a scroll container, done natively, and the only "mask" that works on FontStrings.
- `clip-path` and rounded `overflow: hidden` on whole components: **impossible**. Workarounds: mask each texture with the same rounded mask, and keep text inside the safe area.

### Alpha (`opacity`)

- `SetAlpha(a)` exists on frames and regions [api]. Effective alpha multiplies down the tree (`GetEffectiveAlpha`). Each region is blended separately, so a half-transparent card shows its own background *through* its child button: that is **not** CSS `opacity` (which flattens the group first). It behaves like setting `opacity` on every leaf element.
- `SetIgnoreParentAlpha(true)` [api] opts a region or frame out of the multiplication (a badge stays opaque while its card fades). No CSS equivalent.
- `SetAlphaFromBoolean(value, alphaIfTrue, alphaIfFalse)` [api] takes a secret boolean: show or hide by a combat condition without reading it.
- **True group opacity:** `SetFlattensRenderLayers(true)` then `SetIsFrameBuffer(true)` [api] renders the frame offscreen and composites it once, which is CSS `opacity` semantics. Flattening first is required or the frame may draw nothing [wiki]. Gotchas: direct children no longer inherit the frame's alpha, overlapping children may stop blending [wiki]; a buffered frame keeps its own opacity when UIParent is faded and can vanish while dragged [daylight] `Fade.lua` comments; `SetIsFrameBuffer` refuses secret arguments and protected frames cannot change it in combat [api]/[daylight]. Each buffer is an extra offscreen render target, so use it for a few large faders (a whole unit frame, a HUD group), never per button [unverified cost; reasoned from how render targets work].

### Scale and effective scale

- `SetScale(s)` on a frame scales it **and everything inside**, including anchor offsets and child sizes. It behaves like the old CSS `zoom` property, not like `transform: scale()`: it changes the coordinate system, but anchors are resolved in screen space so the frame does not reflow siblings. `GetEffectiveScale()` is the product of all ancestor scales; `SetIgnoreParentScale(true)` opts out [api].
- `UIParent`'s scale is the user's UI-scale setting. 768 UI units equal the screen height at effective scale 1 [src] `PixelUtil.GetPixelToUIUnitFactor` returns `768 / physicalHeight`.

### Pixel-perfect techniques

One physical pixel, in a region's own units, is `768 / physicalScreenHeight / region:GetEffectiveScale()` (with `GetPhysicalScreenSize()` [api]). Thin borders turn blurry or vanish when a 1-unit line lands between pixels.

1. **Native rounding (preferred):** `region:SetRoundLayoutToNearestPixel(true)` [api]; XML `roundLayoutToNearestPixel="true"` [xsd]. Blizzard's own comments mark the Lua `PixelUtil.SetWidth/SetHeight/SetSize/SetPoint` helpers as **deprecated** in favour of it ("for native code to automatically apply the same adjustment") [src] `PixelUtil.lua`. `PixelUtil.SetRoundLayoutToNearestPixelRecursively(frame, true)` applies it to a tree. The API docs mark `SetRoundLayoutToNearestPixel` as a protected function that refuses secret arguments (like `SetPoint`, `SetSize` and `SetFrameLevel`), so on protected frames set it before combat [api] (corrected in verification).
2. **Pixel-size maths:** `PixelUtil.GetNearestPixelSize(units, region:GetEffectiveScale(), minPixels)` [src] returns a size that is a whole number of pixels, with a minimum (pass `minPixels = 1` so a 1 px border never rounds to 0). Recompute on `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED` [api] and when a frame's own scale changes.
3. **Texture snapping:** keep `SetSnapToPixelGrid(true)` (the XML default) for static art; for things that move smoothly turn it off with `SetSnapToPixelGrid(false)` plus `SetTexelSnappingBias(0)`, the pair `NineSliceUtil.DisableSharpening` sets [api], [src] (corrected in verification).
4. **Pixel-perfect UIParent:** some suites set UIParent's scale to `768 / physicalHeight` so 1 UI unit = 1 pixel. **Do not do this from the component library**: it changes every other AddOn and Blizzard frame. If VaultUI offers it, make it an explicit user option.

## ModelScene

`ModelScene` is a frame type that renders 3D game models: `CreateActor`, camera position/FOV, lights (ambient, diffuse, direction), fog, `SetDrawLayer` [api] `FrameAPIModelSceneFrameDocumentation.lua`. Actors load models by creature display ID, file ID, item, hyperlink and so on; Blizzard ships `ModelSceneMixin` / `ModelSceneActorMixin` helpers [src]. Older `PlayerModel` / `DressUpModel` frames still exist [api]. `ScriptedAnimations` (`C_ScriptedAnimations`) is a separate system for spell-visual missiles across the UI [api].

CSS mapping: none (this is WebGL/three.js territory). Uses for VaultUI: 3D portraits, spinning item previews, ambient particle effects from existing spell visuals (Blizzard has `GlobalFXModelScenes` [src]). Costs: each scene renders 3D every frame; keep counts low and hide when off-screen. Masks and texture tricks do not apply to models; whether `SetClipsChildren` clips them is [unverified]. Verdict: **optional flourish, not a styling primitive.**

## OnUpdate and performance

### What OnUpdate is

`frame:SetScript("OnUpdate", function(self, elapsed) ... end)` runs a Lua function **every rendered frame** for every visible frame that has one: the WoW equivalent of a `requestAnimationFrame` loop that never stops. At 144 fps, 50 frames with OnUpdate scripts is 7,200 Lua calls a second, before they do any work. Patch 12.1.0 added `SetOnUpdateMode(Enum.OnUpdateMode.X)` (present on Forever and in retail) (corrected in verification) with `Disabled`, `RunWhenVisible` (the default; XML `onUpdateMode` defaults to `visible` [xsd]), `RunWhenVisibleOnce`, `RunOnce`, `RunAlways` [api] `SimpleFrameScriptObjectConstantsDocumentation.lua`. Per the doc strings, the two `Once` modes reset to `Disabled` before running. `RunWhenVisibleOnce` is the equivalent of "schedule one `requestAnimationFrame` callback": Blizzard's aura container uses it to batch layout work to the next frame [src] `Blizzard_ManagedAuraContainer.lua`.

### Cost ranking (cheapest first)

1. **Static regions** (set once, never touched): close to free per frame apart from GPU fill [reasoned].
2. **Engine-driven motion**: AnimationGroups, StatusBar interpolation, Cooldown sweeps, radial progress animations. The per-frame work runs in C, not Lua. It is not free (it is engine CPU), but there is no Lua call per frame [wiki thread: "the CPU usage ... is just transferred to Blizzard code"; reasoned].
3. **Event-driven updates**: change visuals in response to game events or state changes, with `C_Timer.After` [api] for delays and debounces.
4. **One shared ticker**: a single hidden frame whose OnUpdate walks a list of active tweens and turns itself off (`Hide()` or `SetOnUpdateMode(Disabled)`) when the list is empty. One Lua call per frame regardless of tween count [community practice].
5. **Per-frame OnUpdate scripts on many frames**: the classic performance trap. Avoid.

### Rules for the renderer

- **No per-component OnUpdate.** Transitions use AnimationGroups where an animation type exists, and the shared ticker only for properties animations cannot drive (size, anchors, text, custom values).
- **Do not call `SetPoint`/`SetSize` every frame** to fake motion: each call invalidates layout for the region and its dependents [community knowledge, unverified magnitude]. Use Translation/Scale animations, which only move pixels.
- **Do not call `SetText` every frame** for counters; text layout and glyph work is costly. Throttle to the visible change (e.g. 10 Hz for numbers, or only when the displayed string changes).
- **Pool and reuse regions.** Regions and frames can never be destroyed in WoW, only hidden; creating them repeatedly leaks memory. Blizzard's pools exist for this: `CreateUnsecuredTexturePool`, `CreateUnsecuredFontStringPool`, `CreateUnsecuredMaskTexturePool`, `CreateUnsecuredFramePool` and secure variants; the old names `CreateTexturePool`/`CreateFramePool` are aliases of the *secure* versions [src] `Blizzard_SharedXMLBase/Pools.lua`. Which variant AddOn code should use is a question for the secure-code research note.
- **Budget regions per component.** A practical target: a button ≤ 8 regions (fill, 4 border edges or 1 sliced border, icon, label, highlight), a panel ≤ 12 plus content. A raid frame grid of 40 units x 25 regions = 1,000 regions is fine; 40 x 100 is not [reasoned, not measured]. Measure with `C_AddOnProfiler.GetAddOnMetric` / `GetOverallMetric` [api] and `GetFramerate()` [api].
- **Masks and frame buffers are GPU work**; use masks per icon freely (Blizzard masks every action button icon [src]), frame buffers rarely.
- **Hide what is not visible.** Hidden frames skip rendering and (by default) OnUpdate.

## CSS feature to WoW technique table

Fidelity: **native** = a direct engine feature; **emulated** = built from several primitives or pre-made art, close enough for a design system; **impossible** = no runtime path, only a static picture of it. Evidence for each technique is in the sections above.

| CSS feature | WoW technique | Fidelity |
|---|---|---|
| `background-color` | `Texture:SetColorTexture(r,g,b,a)`; or a white texture + `SetVertexColor` | native |
| `background-image`, `background-repeat`, sprites | `SetTexture` (TGA/BLP/PNG), `SetHorizTile`/`SetVertTile`, wrap modes, `SetAtlas`, `SetSpriteSheetCell`, `SetTexCoord` | native |
| `background-size: cover/contain` | compute `SetTexCoord` from aspect ratios in Lua | emulated (cheap) |
| `linear-gradient(to right / to top, a, b)` | `SetGradient("HORIZONTAL"/"VERTICAL", CreateColor(...), CreateColor(...))`. Note VERTICAL is min at bottom. | native (2 stops, 0°/90°/180°/270° only) |
| `linear-gradient` with 3+ stops | chain N textures, each a 2-stop gradient | emulated |
| `linear-gradient(45deg, ...)` / any angle | oversized gradient texture rotated and clipped by `SetClipsChildren`; or pre-rendered diagonal art tinted with `SetVertexColor`; or SVG `linearGradient` (2 stops) | emulated |
| `radial-gradient` | pre-rendered white radial texture tinted; SVG `radialGradient` (first and last stop only) | emulated |
| `conic-gradient` | texture radial-progress mode (`SetRadialProgressBarPercent`, feather) for sweeps; pre-rendered art for colour wheels | emulated |
| `border` (solid, any width, per-side colour) | 4 thin `SetColorTexture` edges anchored to the box; or `BackdropTemplate` (9 textures, one colour) | emulated (cheap, exact) |
| `border-image` | `SetTextureSliceMargins` + `SetTextureSliceMode` on one texture; legacy `NineSliceUtil` | native |
| `border-style: dashed/dotted` | tiled dash texture per edge (`SetHorizTile`) | emulated |
| `border-radius` | nine-sliced rounded-rect art per radius token (tinted), plus a matching `MaskTexture` for images; SVG `rect rx` for fixed-size shapes. DaylightUI already ships this exact technique (a small rounded PNG with `SetTextureSliceMargins`, [daylight] `Options/Widgets.lua`). **Runtime-arbitrary radius values are impossible from one fixed asset**: only radii you ship art for. Untested loophole: textures have their own `SetScale` (since 8.0.1), so scaling a sliced texture and compensating its size might give in-between radii (see open question 3) (corrected in verification). | emulated (token-quantised) |
| `box-shadow` (outer) | nine-sliced pre-blurred shadow art behind the box (layer `BACKGROUND -8`), tinted and offset; blur sizes are fixed per asset | emulated (token-quantised) |
| inset `box-shadow` | 4 inner edge textures with `SetGradient` from shadow colour to transparent; or inner sliced shadow art | emulated |
| `outline` / focus ring / `ring-*` | extra border textures anchored outside the box with negative offsets; offset = anchor offset | emulated (cheap, exact) |
| `opacity` | `SetAlpha` (per-leaf multiplication, overlapping children show through); group opacity via `SetFlattensRenderLayers` + `SetIsFrameBuffer` | native (per region); native with caveats (group) |
| `filter: blur()` | none at runtime; pre-blurred art only | impossible |
| `filter: brightness()` | below 1: `SetVertexColor(v,v,v)`; above 1: an `ADD` copy of the texture on top | emulated |
| `filter: grayscale()` | `SetDesaturated` / `SetDesaturation(0..1)` on textures and StatusBars; FontStrings only for embedded icons | native (textures) |
| `filter: contrast / hue-rotate / invert / saturate(>1) / drop-shadow` | none; `drop-shadow` on an icon = pre-made shadow art | impossible |
| `backdrop-filter` (frosted glass) | no access to pixels behind a frame; fake with a semi-transparent fill + noise texture | impossible |
| `mix-blend-mode` | `SetBlendMode`: `BLEND` (normal), `ADD` (≈ `plus-lighter`), `MOD` (= `multiply`), `ALPHAKEY`, `DISABLE`; no screen/overlay/difference/hue modes | native (subset) |
| `transform: translate()` | static: anchor offsets; animated: `Translation` | native |
| `transform: scale()` | static: `SetScale` (behaves like `zoom`: children scale too); animated: `Scale` with `SetOrigin` (≈ `transform-origin`) | native |
| `transform: rotate()` | textures and FontStrings: `SetRotation`; animated: `Rotation` with `SetOrigin`. Static rotation of a frame: no API. Animated rotation of a frame: Blizzard plays a looping `Rotation` on a plain `Frame` (`GlowSpin`, holding one texture) in the Store, Trading Post and character-select UIs [src], so a frame-level Rotation evidently turns that frame's own regions; whether child frames and text follow is [unverified] (corrected in verification) | native (regions); impossible (static frames); unverified (animated frames) |
| `transform: skew()` | `SetVertexOffset` on a texture's corners; not for text or frames | emulated (textures only) |
| `transition` | library layer: on state change build/reuse an AnimationGroup from current to target value; shared Lua ticker for non-animatable properties | emulated |
| `@keyframes` animations | AnimationGroup + ordered Animations (`Alpha`, `Translation`, `Scale`, `Rotation`, `Path`, `FlipBook`, `VertexColor`, `TextureCoordTranslation`, `RadialProgress`, `LineTranslation`, `LineScale`), looping `REPEAT`/`BOUNCE` | native (limited property set) |
| `animation-timing-function` | `SetSmoothing`: `NONE`, `IN`, `OUT`, `IN_OUT`, `OUT_IN`; `cubic-bezier`/spring via chained segments or Lua tween with `EasingUtil` | native (5 presets); emulated (custom) |
| `overflow: hidden` | `SetClipsChildren(true)` (rectangular); `ScrollFrame` | native (rectangular only) |
| rounded `overflow: hidden` | mask each texture; text cannot be masked | impossible (for mixed content) |
| scroll-edge fade (`mask-image` gradient on a container) | `Frame:SetAlphaGradient(edge, CreateVector2D(x, y))` | native |
| `z-index` | strata + frame level for frames; draw layer + sublevel (-8..7) for regions | native (different model) |
| `:hover` styling | `HIGHLIGHT` draw layer; `OnEnter`/`OnLeave` scripts for everything else | native (one layer) + emulated |
| `text-shadow` | `SetShadowOffset` + `SetShadowColor`: one hard shadow, **no blur** | native (no blur); blur impossible |
| `-webkit-text-stroke` / outline text | `SetFont` flags `OUTLINE` / `THICKOUTLINE`: black only, fixed widths | native (black only) |
| `color` (text) | `SetTextColor`; inline `\|cAARRGGBB...\|r` | native |
| `font-family`, `font-size` | `SetFont(file, size, flags)` / font objects; AddOn-shipped `.ttf`/`.otf` | native |
| `font-weight`, `font-style` | pick a different font file | emulated (file per weight) |
| variable fonts (`font-variation-settings`) | no axis API | impossible |
| `letter-spacing` | none; one FontString per glyph is impractical | impossible (practically) |
| `line-height` | `SetSpacing(n)` adds space between lines | native (additive) |
| `text-align`, vertical align | `SetJustifyH`, `SetJustifyV` | native (no full justify) |
| `text-overflow: ellipsis`, `line-clamp` | `SetMaxLines`, `SetWordWrap(false)`; ellipsis is automatic | native |
| `text-decoration: underline` | 1 px texture under the measured string | emulated |
| gradient text (`background-clip: text`) | stepped per-character colour codes; or text baked into art | emulated (stepped) / impossible (smooth) |
| `mask-image` | `MaskTexture` + `AddMaskTexture` on textures (several masks per texture) | native (textures only) |
| `clip-path` | circle/rounded/polygon: mask art on textures; quad: `SetVertexOffset`; nothing for text or groups | emulated (textures only) |
| SVG / vector shapes | `VectorGraphics` region and `Texture:SetSVG` (SVG 1.1 subset, files shipped in the AddOn, new in 12.1.0, untested on Forever); `Line` for straight segments | native (new, unproven) |
| `<canvas>` / drawing at runtime | none; compose from Lines and textures | impossible |
| custom shaders / WebGL | no shader API for AddOns; only the built-in modes (slice, radial, desaturate, blend) | impossible |
| 3D | `ModelScene` with game models only | native (game assets only) |

## Recommended renderer primitive set

The component library should not let components call `CreateTexture` directly. Build a small renderer layer first; every component (Button, Dialog, Select, Tooltip...) is assembled from these primitives, and every Tailwind-like token resolves to calls on them. This is the WoW counterpart of "Base UI primitives + Tailwind utilities".

| # | Primitive | Built on | Owns these tokens / props | Notes |
|---|---|---|---|---|
| 1 | **Surface** (the "box") | Up to: 1 fill texture (`SetColorTexture` or 2-stop `SetGradient`), 1 border (4 edge textures, or 1 `SetTextureSliceMargins` texture when rounded), 1 shadow texture (sliced, pre-blurred), 1 inset-shadow set, 1 ring set | `bg-*`, `from-*/to-*` (2 stops, vertical/horizontal), `border-*` per side, `rounded-{none,sm,md,lg,xl,full}`, `shadow-{sm,md,lg}`, `shadow-inner`, `ring-*`, `ring-offset-*` | Regions created lazily: a flat Surface with no border is 1 texture. Radius and shadow are **token-quantised**: one shipped asset per token. |
| 2 | **Text** | FontString + font objects | `text-{xs..4xl}`, `font-{normal,medium,bold}` (font files), `text-{color}`, `leading-*` (`SetSpacing`), `truncate`, `line-clamp-*`, `text-left/center/right`, outline/shadow tokens | No `tracking-*` (letter spacing), no gradient text, no blurred shadow. |
| 3 | **Glyph / Icon** | Texture with backends: file, atlas, sprite cell, SVG (when proven); optional `MaskTexture` (circle, rounded) | `size-*`, `rounded-*` (via mask), `grayscale` (`SetDesaturated`), tint (`SetVertexColor`), rotation | Cache masks per shape; Blizzard masks every action-button icon the same way. |
| 4 | **Progress** | StatusBar (linear or radial render mode, native `ExponentialEaseOut` interpolation, timer durations) and Cooldown (clock sweeps, secret-safe durations) | bar texture, colours, gradient fill, stripes (`TextureCoordTranslation`) | Secret combat values flow into these without the AddOn reading them. |
| 5 | **Line** | `Line` region | `divide-*`, connector colour/thickness | Square ends only. |
| 6 | **Motion** | AnimationGroup factory + one shared Lua ticker + `EasingUtil` | `duration-*`, `ease-{linear,in,out,in-out}`, `delay-*`, `animate-{spin,pulse,ping,bounce}`, transitions on opacity/translate/scale/rotate/colour | Global speed multiplier and a reduced-motion setting. No per-component OnUpdate. |
| 7 | **Layer** | strata/level assignment + a fixed draw-layer recipe per Surface | `z-{base,dropdown,sticky,overlay,modal,toast,tooltip}` | Central so components never fight over levels. |
| 8 | **Clip / Fade container** | `SetClipsChildren`, `Frame:SetAlphaGradient`, opt-in frame buffer for group opacity | `overflow-hidden`, scroll-edge fade, `opacity-*` on groups | Frame buffer only on request, never by default. |
| 9 | **Pixel service** | `SetRoundLayoutToNearestPixel`, `PixelUtil.GetNearestPixelSize`, `UI_SCALE_CHANGED` / `DISPLAY_SIZE_CHANGED` | `border` (1 px means one physical pixel), `px-*` spacing rounding | Re-lays out registered Surfaces on scale change. |
| 10 | **Media registry** | LibSharedMedia-3.0 (optional) + the library's own asset table | font, bar texture, border, background choices | Registers VaultUI media for other AddOns; reads third-party media for users. |

Supporting decisions this implies (each needs an ADR):

1. **Build-time asset pipeline.** Rounded-rect, mask, shadow and glow textures for every radius/shadow token should be generated by a Bun script at build time (rasterising SVG to TGA/PNG), not hand-drawn. This keeps the token scale editable while respecting the "no runtime arbitrary values" limit.
2. **Tokens are quantised.** Tailwind's arbitrary values (`rounded-[13px]`, `shadow-[0_8px_30px]`, `blur-[6px]`) cannot work at runtime for radius, shadow or blur. Colours, sizes, spacing, alpha, durations and offsets *can* be arbitrary. Two consequences for [note 07](07-tailwind-design-tokens.md): shadcn's "one `--radius`, every step derived by multiplication" can only be applied **at build time** (a theme that changes the base radius needs its own generated asset set, or picks from presets); and Tailwind's **layered** shadows (several shadows per step) are baked into one shadow image per step.
3. **Region pooling** from day one: components are created and released through pools, because WoW cannot destroy frames or regions.
4. **Restyling Blizzard frames** uses the same primitives through adapters (hide Blizzard art, attach a Surface, recolour `NineSlice` children), subject to the protected-frame rules covered in other notes.

A minimal sketch of the shape (illustrative only, written for this note):

```lua
-- One Surface = a pooled frame plus lazily created regions.
local Surface = {}
Surface.__index = Surface

function Surface:SetFill(color)            -- color = { r, g, b, a }
  self.fill = self.fill or self.frame:CreateTexture(nil, "BACKGROUND", nil, 0)
  self.fill:SetAllPoints()
  self.fill:SetColorTexture(color[1], color[2], color[3], color[4] or 1)
end

function Surface:SetGradient(dir, from, to) -- dir = "VERTICAL" | "HORIZONTAL"
  self:SetFill({ 1, 1, 1, 1 })              -- white base, colours come from vertices
  self.fill:SetGradient(dir, CreateColor(unpack(from)), CreateColor(unpack(to)))
end
```

## Terms to correct

Terms from the brief that are imprecise for WoW/Lua rendering:

| Owner's term | Proper term | Why |
|---|---|---|
| "windows" | **frames** (top-level frames) | WoW has one OS window. Everything on screen is a frame inside `UIParent`. Blizzard's code calls large panels "frames" (`CharacterFrame`) or "panels". |
| "styles" / "set styles of frames" | **regions + their properties**; **templates**, **mixins**, **font objects** | There is no stylesheet or cascade. Styling means creating or changing Texture/FontString regions and calling methods on them. Font objects are the only shared, inheritable style objects. |
| "gradients" (as a general feature) | **two-colour vertex gradients** (`SetGradient`) | Only vertical or horizontal, two colours. Anything else is assembled (see the table). Set expectations in the options UI. |
| "textures" (meaning any image) | **texture file**, **atlas**, or **texture region** | "Texture" means both the image file and the region that draws it. An **atlas** is a named piece of a Blizzard sprite sheet. |
| "animations" | **AnimationGroup** and **Animation** objects | Declarative, engine-driven, limited property set; not arbitrary CSS transitions. |
| "glowing bug icon" | an **ADD-blended glow texture** pulsed by a looping **Alpha animation** | That is exactly how Blizzard's `GlowEmitterTemplate` works [src] `Blizzard_FrameEffects/GlowEmitter.xml`. Fully doable. |
| "props" (for styling) | **options table** (a Lua table argument) or **setter methods** | Lua has no JSX; a component receives a table such as `{ variant = "outline", size = "sm" }`. The concept maps well; just the word differs. |
| "z-index" (implied by layering windows) | **frame strata**, **frame level**, **draw layer**, **sublevel** | Four keys, see [Stacking](#stacking-strata-levels-layers-sublevels). |
| "px" (implied by Tailwind sizes) | **UI units** | 1 UI unit is one pixel only at one specific scale; see [Pixel-perfect](#pixel-perfect-techniques). |

## Open questions

### To verify in the Forever client (a test AddOn, one probe per item)

1. **`Texture:SetRotation`**: does it rotate the drawn quad or transform the image inside the rect with a √2 shrink (wiki maths)? DaylightUI's diamond fits both; measure whether a 45° square stays inside its rect (corrected in verification). Does the result change with `normalizedRotationPoint`?
2. **SVG**: does `CreateVectorGraphics` / `Texture:SetSVG` load an AddOn-shipped `.svg` on Forever 1.60.x? Does `SetVertexColor` tint it? Does `SetTextureSliceMargins` work on an SVG texture (which would make resizable rounded panels possible from one vector file)? Is it crisp at UI scales 0.64 to 1.15? Cost per region?
3. **`SetTextureSliceMargins`**: the doc string says "pixel margins", and DaylightUI already uses it on an AddOn-shipped PNG (corrected in verification). Still open: how big are the drawn corners at different effective scales, and does a texture's own `SetScale` scale the corners (which would allow in-between radii and blur sizes from one asset)?
4. **Radial StatusBar**: confirm that start angle, direction and feather come from the fill texture's `SetRadialProgressBar*` settings in `Enum.StatusBarRenderMode.Radial` (the enum doc string points that way).
5. **Rotation animation on a Frame**: Blizzard's `GlowSpin` frames show it rotates the frame's own regions (corrected in verification). Do child frames and FontStrings rotate with it?
6. **`SetClipsChildren`**: does it clip ModelScenes and FontStrings of grandchildren? Do clipped-away children still receive clicks?
7. **Frame buffers**: GPU/CPU cost of 1, 10 and 50 buffered frames; behaviour while dragging; interaction with UIParent fades (DaylightUI reports surprises).
8. **Font objects**: does changing a font object restyle every FontString using it, live?
9. **Animation end state**: confirm that Translation/Scale/Rotation snap back after `Stop`/finish while Alpha respects `SetToFinalAlpha`.
10. **Easing curves**: the shapes of `IN`, `OUT`, `IN_OUT`, `OUT_IN`; what `Animation:SetSmoothProgress` does.
11. **Draw order ties**: order of two regions with the same layer and sublevel; texture vs FontString in the same layer.
12. **`HIGHLIGHT` layer**: auto-shown on mouse-over for plain `Frame`s with mouse enabled, or only for Buttons?
13. **Fonts**: do variable `.ttf` files load, and at which instance? Confirm on Forever that new media files are picked up by `/reload` (the wiki says so since 9.0.1) (corrected in verification).
14. **Budgets**: frame-time cost of 1,000 / 5,000 visible textures, 200 masked textures and 50 running AnimationGroups on a mid-range machine, measured with `C_AddOnProfiler` and `GetFramerate`.

### For the owner

1. Are you comfortable with **token-quantised radius, shadow and blur** (a fixed scale such as `rounded-sm/md/lg/xl/full`, `shadow-sm/md/lg`), with no arbitrary values for those three? Colours, spacing, sizes and alpha stay free.
2. Should the Bun build generate the rounded-rect, mask, shadow and glow textures from token definitions (recommended), or do you want to hand-author art?
3. Which font(s) should the design system ship (licence must allow redistribution, e.g. SIL OFL)? Do you want Blizzard's Friz Quadrata available as a "classic" theme option?
4. What is the minimum supported UI scale and resolution for "pixel-perfect" claims (for example 1080p at scale 0.64 and up)?
5. Should motion default to on, with a reduced-motion toggle, or the reverse?
6. Is SVG support worth a spike now (it could power the whole icon set), knowing it shipped only in 12.1.0 and no Blizzard UI uses it yet?

## Sources

Primary (Blizzard, via the Forever UI source and API docs):

- Blizzard API documentation for Forever, read with `luajit tools/api.lua` in `~/Developer/Game Mods/DaylightUI` (`tests/blizzard/`): `SimpleTextureBaseAPIDocumentation.lua`, `SimpleTextureAPIDocumentation.lua`, `SimpleMaskTextureAPIDocumentation.lua`, `SimpleVectorGraphicsAPIDocumentation.lua`, `SimpleRegionAPIDocumentation.lua`, `SimpleScriptRegionAPIDocumentation.lua`, `SimpleFrameAPIDocumentation.lua`, `SimpleFrameScriptObjectConstantsDocumentation.lua`, `SimpleFontStringAPIDocumentation.lua`, `SimpleFontAPIDocumentation.lua`, `SimpleLineAPIDocumentation.lua`, `SimpleStatusBarAPIDocumentation.lua`, `SimpleStatusBarConstantsDocumentation.lua`, `FrameAPICooldownDocumentation.lua`, `SimpleAnim*APIDocumentation.lua` (all types), `SimpleAnimGroupAPIDocumentation.lua`, `SimpleAnimatableObjectAPIDocumentation.lua`, `SimpleControlPointAPIDocumentation.lua`, `FrameAPIModelSceneFrameDocumentation.lua`, `api/UITextureConstantsDocumentation.lua`, `api/UIFileAssetAPIDocumentation.lua`.
- Gethe/wow-ui-source, branch `forever` (snapshot 2026-12-17): <https://github.com/Gethe/wow-ui-source/tree/forever>
  - Schema with every enum: `Interface/AddOns/Blizzard_SharedXML/UI.xsd`
  - `Interface/AddOns/Blizzard_SharedXML/Backdrop.lua`, `Backdrop.xml`, `NineSlice.lua`, `Mainline/NineSliceLayouts.lua`, `PixelUtil.lua`, `EasingUtil.lua`, `SmoothStatusBar.lua`, `ColorUtil.lua`, `AnimationTemplates.xml`, `Shared/Scroll/ScrollBox.lua`
  - `Interface/AddOns/Blizzard_SharedXMLBase/Color.lua`, `TextureUtil.lua`, `Pools.lua`
  - `Interface/AddOns/Blizzard_FrameXMLBase/Constants.lua` (vertex index constants)
  - `Interface/AddOns/Blizzard_Fonts_Shared/Shared/GameFonts.xml`, `Fonts.xml`
  - `Interface/AddOns/Blizzard_FrameEffects/GlowEmitter.xml`
  - `Interface/AddOns/Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml` (icon mask)
  - `Interface/AddOns/Blizzard_Gamepad/UI/Reticle/GamepadReticle.xml` (radial progress)
  - `Interface/AddOns/Blizzard_ArtifactUI/Blizzard_ArtifactPerks.lua` (`SetVertexOffset`)
  - `Interface/AddOns/Blizzard_AuraContainer/Blizzard_ManagedAuraContainer.lua` (`SetOnUpdateMode`)
  - `Interface/AddOns/Blizzard_UIPanels_Game/Mainline/QuestFrame.lua` (FontString `SetAlphaGradient`)

Community:

- warcraft.wiki.gg, TextureBase:SetRotation: <https://warcraft.wiki.gg/wiki/API_TextureBase_SetRotation>
- warcraft.wiki.gg, TextureBase:SetGradient: <https://warcraft.wiki.gg/wiki/API_TextureBase_SetGradient>
- warcraft.wiki.gg, FontInstance:SetFont (flags): <https://warcraft.wiki.gg/wiki/API_FontInstance_SetFont>
- warcraft.wiki.gg, VectorGraphics object: <https://warcraft.wiki.gg/wiki/UIOBJECT_VectorGraphics>
- warcraft.wiki.gg, TextureBase:SetSVG: <https://warcraft.wiki.gg/wiki/API:TextureBase_SetSVG>
- warcraft.wiki.gg, Frame strata: <https://warcraft.wiki.gg/wiki/Frame_Strata>
- warcraft.wiki.gg, Frame:SetFrameLevel: <https://warcraft.wiki.gg/wiki/API_Frame_SetFrameLevel>
- warcraft.wiki.gg, Frame:SetIsFrameBuffer: <https://warcraft.wiki.gg/wiki/API_Frame_SetIsFrameBuffer>
- warcraft.wiki.gg, Frame:SetFlattensRenderLayers: <https://warcraft.wiki.gg/wiki/API_Frame_SetFlattensRenderLayers>
- warcraft.wiki.gg, Frame:SetClipsChildren: <https://warcraft.wiki.gg/wiki/API_Frame_SetClipsChildren>
- Wowpedia mirror, Texture:SetTexture (PNG added in 10.0.7): <https://wowpedia.fandom.com/wiki/API_Texture_SetTexture>
- AddOn Studio, XML/Animations (animations are visual offsets only): <https://addonstudio.org/wiki/WoW:XML/Animations>
- WoWInterface thread on rotating textures via child keys: <https://wowinterface.com/forums/showthread.php?p=341744>
- WoWInterface thread on animation API vs OnUpdate CPU cost: <https://wowinterface.com/forums/showthread.php?p=251195>

Read-only local references:

- Installed Forever AddOns: `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns` (PNG/OTF usage counts; `DaylightUI/Libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua`; `YukiWheel/Face.lua`).
- DaylightUI source (read to learn, nothing copied): `Fade.lua` (frame-buffer notes), `InstallerChrome.lua` and `InstallerDuel.lua` (rotated-square diamonds).

## Verification

Adversarial fact-check, 2026-12-17. Goal: try to refute the claims that design decisions rest on. Nothing was tested in the game client.

### What was checked and how

| # | Claim | Method | Result |
|---|---|---|---|
| 1 | API names and signatures (`SetGradient`, `SetTextureSliceMargins`/`Mode`, `SetVertexOffset`, `SetSpriteSheetCell`, `SetSVG`, `CreateVectorGraphics`, `AddMaskTexture`, `SetRadialProgressBar*`, `SetOnUpdateMode`, `SetRoundLayoutToNearestPixel`, `Frame:SetAlphaGradient`, `SetFlattensRenderLayers`, `SetIsFrameBuffer`, `SetBlendMode`, StatusBar, Cooldown, Animation and FontString methods, about 120 names) | `luajit tools/api.lua <Name>` and grep of `tests/blizzard/*Documentation.lua` in DaylightUI | All exist with the stated arguments. |
| 2 | The [api] docs describe the live client | Compared the DaylightUI pin (1.60.1.70205, a beta build) with the `forever` branch head `28a0b34` "1.60.1 (71427)", 2026-12-14 (GitHub API), which matches the installed client's `.build.info` | Every cited doc file is identical except two FrameStrata secret-value lines. Label note added. |
| 3 | Enums: gradient orientation, blend modes, wrap modes, strata, draw layers, sublevel range, loop/smoothing/curve types, slice modes, StatusBar fill/render modes, OnUpdate modes | `UI.xsd` and constants docs at `28a0b34` | All confirmed. |
| 4 | VERTICAL gradient puts min colour at the bottom; gradient multiplies the texture | warcraft.wiki.gg SetGradient page (raw source) | Confirmed. |
| 5 | Usage counts (ADD 1,815; Alpha 3,313; Path 2; FlipBook 137; masks; `TempPortraitAlphaMask`) | Python count over all XML at `28a0b34` | First four exact. Mask counts corrected (rows 10-11 below). |
| 6 | No Blizzard file uses SVG | grep for `SetSVG`, `CreateVectorGraphics`, `<VectorGraphics` | Confirmed: zero hits outside the generated docs. |
| 7 | SVG subset, no arcs, first and last gradient stop only, VectorGraphics limits, added in 12.1.0 | warcraft.wiki.gg `UIOBJECT_VectorGraphics` and `API:TextureBase_SetSVG` (raw) | Confirmed, except the "Forever 1.60.2" version (corrected). |
| 8 | Blizzard source usages cited ([src]) | grep at `28a0b34`: `TargetFrame.lua`, `Blizzard_ArtifactPerks.lua`, `Constants.lua`, `Blizzard_ManagedAuraContainer.lua`, `QuestFrame.lua`, `ScrollBox.lua`, `GamepadReticle.xml`, `GlowEmitter.xml`, `ActionButtonTemplate.xml`, `NineSlice.lua`, `NineSliceLayouts.lua`, `Backdrop.lua`, `Pools.lua`, `EasingUtil.lua`, `SmoothStatusBar.lua`, `PixelUtil.lua`, `GameFonts.xml`, `AnimatedShine.*` | All confirmed as described. |
| 9 | Font flags incl. `SLUG`; flags required on Font objects since 10.0 | Wiki `API:FontInstance_SetFont` and `API_types/TBFFlags`; API docs (FontString flags nilable, Font flags not) | Confirmed. |
| 10 | No letter-spacing, outline-colour or variable-axis API | Full method list of FontString and Font docs | Confirmed absent. |
| 11 | Frame strata, level range 0-10000, 11.1.7 combat restriction, flattening and frame-buffer gotchas | Wiki pages for Frame Strata, SetFrameLevel, SetFlattensRenderLayers, SetClipsChildren, SetIsFrameBuffer; DaylightUI `Fade.lua` comments | Confirmed; stacking wording corrected. |
| 12 | PNG since 10.0.7; 652 PNGs in DaylightUI; YukiWheel loads PNGs; 89 `.ttf`, 5 `.otf` | Wiki SetTexture page; file counts in the installed AddOns folder | Confirmed. |
| 13 | LibSharedMedia-3.0: LGPL v2.1, author Elkano, media types, `IsKnownFile` check, present in 4 AddOns | Header, `LICENSE.txt` and `Register` code of the installed copy; folder search | Confirmed; locale rule added. |
| 14 | Patch history of "new" features | Wiki patch notes: `SetVertexOffset` 7.2.0, `SetIsFrameBuffer` 9.1.0, `SetTextureSliceMargins` 10.2.0, `SetOnUpdateMode` and `StatusBar:SetRenderMode` 12.1.0; retail `live` branch (12.1.7.71423) docs | 12.1.0 features also exist in retail; summary corrected. |
| 15 | Frames cannot be rotated | Parsed all Blizzard XML for `Rotation` animations without a target key | Found 3 looping `Rotation`s on plain Frames (`GlowSpin`). Verdict wording corrected. |

### What was corrected

1. "Present on Forever 1.60.2": no such build. Forever is 1.60.1.71427; presence comes from the API docs, not the wiki.
2. "New on Forever": `SetVertexOffset` (7.2.0) and frame buffers (9.1.0) are old retail features; VectorGraphics and `SetOnUpdateMode` (12.1.0) are also in retail.
3. Mask wrap mode: 258 of the 264 masks that set a wrap mode (291 XML masks in total), not "258 of 264 masks".
4. `TempPortraitAlphaMask`: 88 XML mask uses, not 83.
5. `SetRotation`: DaylightUI's diamond does not show that the quad rotates; both models produce a diamond.
6. Rotating frames: static rotation has no API, but Blizzard animates `Rotation` on frames, so "impossible (frames)" became "unverified (animated frames)".
7. Stacking: frames sharing a strata and level can interleave layers; "one block per frame" was too strong.
8. New AddOn files: the wiki says `/reload` has been enough since 9.0.1, not a client restart.
9. `SetScaleAnimationMode`: replaced the guessed trade-off with Blizzard's own doc-string description.
10. Radial StatusBar: added the enum doc string that ties it to the fill texture's radial-progress settings.
11. `SetRoundLayoutToNearestPixel` is a protected function: set it on protected frames before combat.
12. Smooth-motion snapping needs both `SetSnapToPixelGrid(false)` and `SetTexelSnappingBias(0)`.
13. LibSharedMedia drops fonts without a matching `langmask` on Korean, Russian and Chinese clients.
14. Power-of-two textures: the wiki says required; DaylightUI loads non-power-of-two PNGs. Wording adjusted.
15. Added DaylightUI precedent for sliced rounded PNGs and an untested route to in-between radii via texture `SetScale`.

### Effect on the feasibility verdicts

- "Per-component OnUpdate-driven transitions" was summarised as not doable. It is doable; it is rejected for performance. Treat it as a design rule, not a limit.
- "Rotate a whole frame with its children" stays risky, but there is now evidence for animated rotation of a frame's own regions.
- "Pixel-perfect 1 px borders" stays doable, with the protected-function caveat.
- "border-radius" and "arbitrary values" stay partly doable. The DaylightUI precedent lowers the risk of the nine-slice approach. Texture scaling might loosen the token limit; that is untested.
- All other verdicts stand.

### Still unverified

- Every runtime behaviour in [Open questions](#open-questions): `SetRotation` model, SVG loading and tinting on Forever, slice corner size versus scale, radial StatusBar angle control, rotation of child frames, `SetClipsChildren` details, frame-buffer cost, live font-object restyling, animation end states, easing curve shapes, draw-order ties, `HIGHLIGHT` on plain frames, variable fonts, region budgets.
- That protected frames cannot toggle `SetIsFrameBuffer` in combat: only DaylightUI's comment says so; the API docs do not mark it protected.
- That `Frame:SetAlphaGradient` fades text: inferred from ScrollBox (whose rows contain text), not documented.
- That `SetSpacing` is line spacing: community knowledge; the API docs give only a `uiUnit` argument.
- That non-power-of-two PNGs render without artefacts on Forever (they load; quality not inspected).
- AddOn Studio and WoWInterface sources and the Wowpedia mirror were not re-read.
