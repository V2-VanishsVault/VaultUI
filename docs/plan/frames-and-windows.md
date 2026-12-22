# Frames and windows: themeable, shapeable parts (build spec)

- **Status:** approved by the owner 2026-12-21 (section 14), revision 2. This revision applies the critique of revision 1: 3 blockers, 12 major issues and the cheap minor ones. It is a desk design only: nothing here has run in the game. It was built from five read-only studies (paint, shapes, HUD, editor, windows) and [research 25](../research/25-shapes-and-hud-frames-on-forever.md). Every in-game behaviour the spec relies on is a probe in section 12. ADR-0071 to ADR-0086 (section 13) are written as their phases start.
- **The owner's request (2026-12-21):** "Proceed with the frame and windows stylings. Every part of each should be themeable and shapeable." The owner's answers set the scope:
  - New library Window and Panel components. The VaultUI window and Lightning Bug's window move onto them.
  - HUD frames too.
  - Players theme everything now, in /vui, per part, with presets and reset.
  - Shapes: per-corner radius, cut corners, angled edges and points, frame and edge styles, sizes and spacing.
  - Three or four named presets. Colours still come from the accent settings.
- **Delivery is split into two rounds** (section 9):
  - **Round A** makes windows and controls themeable by players. It also runs every probe, HUD probes included.
  - **Round B** builds the HUD on the probe answers.
  - The seam between them is HUD element registration.
- **Research:**
  - [24](../research/24-orbit-ui-edit-mode-and-canvas-mode.md): Orbit, read to learn only.
  - [25](../research/25-shapes-and-hud-frames-on-forever.md): shapes and HUD frames.
  - 08 and 16: masks and vertex offsets.
  - 03: DaylightUI bars, prior art.
- **Checked against:** client 1.60.1 (Interface 16001), the pinned Blizzard UI source in `.cache/wow-ui-source/` and `bun run api` (docs build 1.60.1.71427).
- **Public API changes:** VaultComponentsLib contract 0.8 to **0.9** (section 14, decision 3).
  - Most changes are additions, each marked "since contract 0.9".
  - Two existing behaviours change and are marked "changed in contract 0.9" (section 2.4).
  - One deprecation: `mask = <radius>` becomes an alias of `shape` (section 3.7).
  - VaultUI plugin API goes from 0.3 to 0.4 (section 8.6). All of this follows ADR-0034.

Terms used in this spec:

- **VCL** is VaultComponentsLib.
- A **part** is one named piece of a component, such as a window's header or a button's label.
- A **recipe** is a component's style data: what CSS is for one component, written as Lua tables.
- A **mask** is a WoW MaskTexture. It is a white-and-transparent image that clips the textures attached to it, like CSS `mask-image`.
- A **vertex offset** moves one corner of a texture's rectangle (`TextureBase:SetVertexOffset`). That turns a rectangle into any four-sided shape.

## 1. Scope

### 1.1 What is built

#### Round A

- **One part model** for every component, old and new (section 2). It has:
  - stable part keys in one grammar;
  - a part kind;
  - the same shape, fill, frame, effect and spacing fields on every box part.
- **Shapes in VCL** (section 3): per-corner radius, cut corners, points, notches, slanted sides and parallelograms. Each is drawn by the cheapest correct technique, within a stated mask and texture budget.
- **Frame and edge styles** (section 4):
  - per-side width, double frames, groove and ridge;
  - inset and outset bevels;
  - inner glow;
  - soft or hard drop shadow;
  - textured fills.
- **The theme model** (section 5):
  - named presets plus per-part player overrides, in a versioned record;
  - one explicit "player theme" step in the resolver;
  - a versioned API through which third-party components declare what is editable.
- **Components** (section 6): `VCL.Window` and `VCL.Panel` in the library. The VaultUI window and Lightning Bug's window move onto `VCL.Window`.
- **The theme editor** in /vui (section 8): a Theme page with a live replica, part picking, per-part states, reset, copy and undo, and four presets.
- **All probes** in VaultLab (section 12), the HUD probes included.

#### Round B

- **Unlock mode MVP** for HUD roots (section 7.6; ADR-0070's trigger).
- **The HUD core and the Target module** (section 7). The module covers the target frame, target of target and the target cast bar. It is off by default and labelled experimental until its aura row and checklist pass (ADR-0005).
- **Focus** as a copy of Target.

### 1.2 Not in this round

- **Player, Pet, the player cast bar and class resources.** Hiding Blizzard's PlayerFrame also hides PetFrame, TotemFrame, RuneFrame and the class power bars, because they are its children (research 25, section 5). Rebuilding them is its own extra-large module.
- **Party, raid, boss and arena frames, and nameplates.** Auras are covered only by the minimal target aura row in phase H1b (section 7.5).
- **Editing the real HUD frame in place, Canvas-style.** The editor uses a replica on sample data; ADR-0070 keeps the Canvas-style editor for later.
- **Resizing the VaultUI window.** Its pages use fixed widths (652 and 664 units). `VCL.Window` can resize for other hosts.
- **Exporting and importing theme strings.** The design leaves room (section 8.7); it ships later.
- **Moving Escape handling into the library.** It waits for probe P1, which has no result yet (WORKLOG).
- **Cast bar colour by progress.** It needs repeated sampling, which means an `OnUpdate`. A shared driver would need its own ADR.

### 1.3 Not doable on Forever

The full table is section 11. In short:

- Text and child frames cannot be clipped to a shape.
- There is no blur.
- Shadows follow the box, not a pointed outline.
- Hit areas are always rectangles.
- The shape of a protected frame, or of anything anchored to one, cannot change in combat.
- Blizzard's own frames are not reshaped.

## 2. The part model

### 2.1 Part keys and paths

Every component declares its parts once, next to its Base recipe. VCL exposes them read-only through `VCL.Parts(component)` (since contract 0.9; return shape in section 5.5).

```lua
-- Styles/Base/Window.lua (shape of the declaration, not final code)
parts = {
  root   = { kind = "box",  label = "Window", states = { } },
  header = { kind = "box",  label = "Header", edge = "top" },
  title  = { kind = "text", label = "Title" },
  close  = { kind = "slot", label = "Close button", component = "IconButton" },
}
```

**One grammar, frozen before F0 ships:**

- **A part key** is lower camel case: a lower-case letter, then letters and digits (`^[a-z][a-zA-Z0-9]*$`), unique within its component or element.
  - Sub-parts are spelled out in camel case: `healthBg`, `leaderIcon`, `castFill`.
  - There are no dots and no other separators in a part key.
- **An element key** is dotted lower camel case segments, owner first, at least two segments: `vaultui.window`, `vaultui.hud.target`, `vaultui.hud.targetCast`, `lightningbug.window`, `myaddon.panel`.
- **A component scope** is a component name (`Button`), optionally narrowed to one variant (`Button[ghost]`).
- **A theme path** is `<scope>/<part>`, with exactly one `/`. The scope is a component scope or an element key. Examples: `Button/root`, `vaultui.hud.target/healthBg`.
- **`VCL.Parts` validates the grammar.** A bad key is refused at registration with one developer-mode report.

Keys are public names under ADR-0034:

- A rename needs an alias with an end-of-support date (section 5.5).
- The same keys are the stable part keys that ADR-0070 decision 6 asks for, so the unlock mode stores positions against them.
- `VCL.Parts` never guesses a kind from a key name (research 24 section 7 warns against Orbit's habit of doing so). A part that is not declared cannot be themed, and developer mode reports it once.

### 2.2 Part kinds

| Kind | What it is | Themeable field groups |
| --- | --- | --- |
| `box` | A frame painted by `Paint.Box` | Shape, fill, frame, effects, spacing |
| `text` | A FontString | Font token, size token, colour role, alignment, spacing |
| `icon` | A texture showing an icon or atlas | Size token, tint role, desaturate, shape (masked: round or cut) |
| `bar` | A StatusBar fill and its background (HUD) | The `box` fields for the background; fill colour, texture, shape of the fill ends |
| `slot` | A child VCL widget, such as the close button | The child's props only: variant, size, tone (section 6.3) |
| `line` | A separator or divider | Colour role, thickness, variant (plain, glow, gradient) |

Each declared part also lists:

- `states`: the interaction states it can be themed in, taken from `Style.STATE_ORDER`. The editor's states row is built from this list (section 8.2).
- `fields`: the field kinds it accepts (section 5.5).

### 2.3 The fields of a box part

All fields are optional; a missing field keeps the recipe's value. Colours are always theme role references with an optional alpha, such as `"$card"` or `"$border/60"`. They are never hex (ADR-0023), so the accent settings keep control of colour.

```lua
{
  shape   = "card" | {                              -- section 3
    corners = 8 | "lg" | { tl = ..., tr = ..., br = ..., bl = ... },
              -- a corner: a number or radius token (round), { cut = n } or { round = n, y = m } (elliptical)
    ends    = { left = { kind = "point"|"notch"|"slant", depth = n|token, lean = "in"|"out" }, right = ... },
    exact   = false,                               -- uniform radius: snap to the shipped set (false) or draw exactly
  },
  bg      = "$card",
  gradient = { angle = 180, stops = { ... } },
  texture = { name = "noise-fine", tile = true, alpha = 0.3 },
  frame   = { width = 1.5 | { t, r, b, l }, color = "$border" | { t, r, b, l },
              style = "solid"|"double"|"inset"|"outset"|"groove"|"ridge", gap = n, bands = { ... } },
  shadow  = "floating" | { kind = "soft"|"hard"|"none", x, y, blur, spread, color },
  glow    = { inner = { color, size, alpha }, outer = { color, size, alpha } },
  layers  = { { key = "gloss", ... }, ... } | { replace = true, ... },
  padding = { t, r, b, l } | token, gap = token, height = token, minWidth = n,
}
```

`radius` stays the uniform shorthand for `shape.corners`. `border`, `ring` and `shadow` keep their meanings.

### 2.4 How fields merge (changed in contract 0.9)

Today `Style.lua:45` (`NESTED`) merges only `border`, `ring`, `shadow` and `padding` field by field; every other field replaces (verified (local)). So a player who changed one frame width would wipe the frame colour.

**Additions (since contract 0.9):**

- `shape`, `glow` and `texture` merge field by field.
- `SHAPE_PROPS` (`Style.lua:46`) gains `shape`, and `StyleDef.lock` gains `shape`.
- `ButtonFace` (`Core/ButtonFace.lua:89, 110`) copies `shape` and the frame insets, and so does every helper that copies `radius` or `mask` to a hover face, ripple or indicator.

**Changed behaviour (changed in contract 0.9).** These change what existing fields do. They are not additions, and ADR-0071 and the contract say so:

- **`frame` merges field by field instead of replacing.**
  - Input, Select and Switch write whole frames today (`Input.lua:10`, `Select.lua:14`, `Switch.lua:38`), so they look the same; their specs prove it.
  - A third party that relied on one step replacing the whole frame must now write every field it wants.
- **`layers` lists whose entries all have a `key` merge by key.**
  - The contract text at `contracts/VaultComponentsLib.lua:783-784` promises that a later list replaces the whole list. It is rewritten to say this holds for unkeyed lists only.
  - The escape hatch is `layers = { replace = true, ... }`, which restores replacement for keyed lists.
- **A shape preset string** (`shape = "card"`) replaces the whole shape table, as a shadow preset does today (`Style.lua:79`). This is an addition, listed here because it is the one exception to field-by-field merging.

### 2.5 Content insets

Text and child frames cannot be clipped to a shape (section 11). Every box part therefore exposes `Shape.ContentInsets(part)`: the safe rectangle that remains after cuts, points and frame widths. Components pad their text and child frames by it. For example, a chamfered window moves its title in by the cut, and a pointed cast bar keeps its timer out of the point.

## 3. Shapes

### 3.1 The rule: the cheapest correct technique

A new internal file, `Core/Shape.lua`, compiles a part's `shape` and its frame widths into drawing instructions. It runs only when the style resolves or the part's size changes (the existing sizer's `OnSizeChanged`). There is no `OnUpdate`.

It picks the first technique that fits:

| Shape | Technique | Masks per texture |
| --- | --- | --- |
| All corners square | Plain textures, as today | 0 |
| All corners round, same radius, `exact = false` | One nine-sliced `round-<r>` mask snapped to the nearest shipped radius, as today (ADR-0041) | 1 |
| Radius `full` (pill) | Two cap masks, as today (`Paint.lua:342-398`) | 2 |
| Straight-edged only: cut corners, points, notches, slants, parallelograms, chevrons | **Polygon engine**: the fill is 1 to 3 quads whose corners are moved with `SetVertexOffset` | 0 |
| Round corners with different radii, round mixed with straight, or a uniform radius with `exact = true` | **Corner-mask engine** for the round corners (section 3.3); straight parts drawn by the polygon engine | 1 to 3 |
| A StatusBar fill, which the engine sizes | **End masks** anchored to the bar frame, never to the fill | 1 to 2 |

The polygon engine costs nothing in textures and clips exactly, so it is preferred for every straight edge. Masks are used only where a curve is needed, or where the engine (not our code) sizes the texture.

### 3.2 The polygon engine

**Vertex lists.** Each shape kind is a short vertex list computed in Lua from the part's size:

| Shape | Quads |
| --- | --- |
| Rectangle, parallelogram, trapezoid | 1 |
| One point, two points, tag | 2 |
| Chamfered octagon | 3 |
| Chevron | 2 convex quads, split at the midline |

Any convex polygon with n vertices takes ceil((n - 2) / 2) quads (geometry; drawing behaviour is probe SH5).

**Quads.** Each quad is a texture anchored to the part's rectangle. Its four corners are moved with `TextureBase:SetVertexOffset(index, x, y)`. This is verified (local) with `bun run api`: the values are in UI units, and the method refuses secret arguments from AddOn code. The vertex order is 1 upper left, 2 lower left, 3 upper right, 4 lower right (`Constants.lua:591-594`, verified (Blizzard source)). Offsets are always theme numbers, never values derived from health, power or a cast.

**Insets, miters and convexity.** These rules are written into ADR-0072:

- A frame of width w on an edge moves that edge inward by w along its normal. Adjacent offset edges meet at their line intersection (a miter join).
- **Miter limit 2:** when the miter length is more than twice the larger of the two edge widths, the join becomes a bevel join (two vertices instead of one).
- **Depth and lean are clamped** so the inner polygon stays convex and non-inverted:
  - a point's or notch's depth is at most `0.5 x` the part's length along that axis;
  - a slant's lean is at most `0.5 x` the part's width;
  - the inner polygon is checked before drawing, and if any inner edge has flipped direction, the frame widths on that shape are reduced until it no longer does.
- **The validator applies the same limits** when a value is set (section 5.2), so the editor never offers a depth that would invert. When the clamp bites, a note says so.
- **Ring strips in ring mode (section 4) use the same joins,** so a sharp point never sends a spike across the opposite edge.

**Textured and gradient fills.** A polygon with a texture or gradient draws the same quads, with 8-value texture coordinates set to each corner's place in the bounding box, so the image stays continuous across quads.

- The 8-value form of `SetTexCoord` is **not** in the generated docs: `bun run api SetTexCoord` lists only `left, right, bottom, top` (verified (local)).
- It is verified only by Blizzard's use (`PaperDollFrame.lua:1746`; `EncounterTimelineUtil.lua:132-140`, verified (Blizzard source)). Probe SH5 includes it.
- Tiled polygon fills use `SetTexture(file, "REPEAT", "REPEAT")` (wrap modes verified (local), `TextureBase:SetTexture`) with texture coordinates above 1. `SetHorizTile` is not used, because it ignores custom texture coordinates.
- Multi-stop gradients are evaluated per corner. Two-stop linear gradients are exact; more stops are approximate (probe SH7).

**If probe SH5 shows jagged diagonals** at fractional UI scales, cut corners and slants switch to `corner-cut` masks, whose diagonal is smoothed by texture filtering. That fallback has a cost, and ADR-0072 records it:

- each cut corner then takes one mask per textured layer, within the budget of section 3.4;
- an octagon with four cuts is split into two pieces, like four round corners.

One constant in `Shape.lua` chooses between the two paths.

### 3.3 The corner-mask engine

- **One `corner-round` mask per round corner.** It is a quarter disc, anchored in its corner, sized to that corner's x and y radius, with wrap mode CLAMP on both axes. Its inner row and column are solid white, so everything outside the mask's own rectangle stays visible. This extends the pill-cap idea of ADR-0041 to corners (probe SH3).
- **Orientation by rotation.** `TextureBase:SetRotation(radians, normalizedRotationPoint?)` takes **radians** and accepts secrets from AddOn code (verified (local), `bun run api SetRotation`).
  - Blizzard's `maskTexture:SetRotation(90)` (`EncounterTimelineTrackView.lua:316-319`, verified (Blizzard source)) works only because that asset is square and symmetric, as the comment above it says. 90 radians is about 116.6 degrees, not a quarter turn.
  - A rotation turns the image about the region's centre. On a non-square region, a quarter turn swaps the axes. We therefore use:
    - **Quarter turns** (`math.pi / 2`, `3 * math.pi / 2`) only on **square** mask regions: circular corners (rx == ry) and square cuts.
    - **Half turns** (`math.pi`) on any region, because a half turn keeps the aspect ratio.
    - **Mirrored files** for the orientations a half turn cannot reach on non-square regions: elliptical corners, and unequal cuts and slants on bar fills.
  - Changing a mask's texture coordinates is not supported (`:312-315`, verified (Blizzard source)), so we never mirror with texture coordinates.
  - Probe SH2 checks all of this with radians.
- **Frames on round corners.** The inner fill's corner is `(rx - wLeft)` by `(ry - wTop)` on the rectangle inset per side, the way CSS computes inner radii. The uniform path keeps today's "largest `round-<r>` at or below" rounding (`Paint.lua:28`), so nothing shifts.

### 3.4 The mask and texture budget per box

Blizzard keeps at most three masks on one texture and warns about "four+" (`EncounterTimelineTrackView.lua:279-281, 307`, verified (Blizzard source)). Until probe SH1 says otherwise, `Shape.lua` follows these rules:

- **Never more than three masks on one texture.**
- **Masks per box = textured layers x round corners per piece x pieces.**
  - The textured layers are the outer fill, the inner fill, each band, the inner glow and each `layers` entry.
  - A shape with four round corners (or four cuts on the mask fallback) is split into **two pieces** (top and bottom halves), with two corner masks per piece.
  - So a box with four distinct round corners and L textured layers has 2L textures and 4L masks.
- **Editor cap:** a per-corner round shape allows at most **6 textured layers** (for example outer, inner, two bands, glow and one layer entry). The editor refuses further bands or layers on such a shape and says why. The worst case is then 12 textures and 24 masks per box; probe SH9 measures it.
- **A uniform radius outside the shipped set** (2, 4, 6, 8, 10, 12, 16, full):
  - With `exact = false` (the default), it snaps to the nearest `round-<r>`: one mask.
  - With `exact = true`, it uses the corner-mask path with the two-piece split, at the cost above.
- **Predictable degrade** if a shape would still exceed the cap: the two closest radii merge, and the editor shows a note.

### 3.5 Shaped StatusBars

- **Masks anchored to the bar frame.** The fill texture (`GetStatusBarTexture()`) takes masks that are anchored to the bar frame, not to the fill. As the engine shrinks the fill, the fixed masks keep cutting it to the outline.
  - Blizzard masks StatusBar fills (`PetFrame.lua:27`, verified (Blizzard source)).
  - A mask on one frame clipping a texture on a sibling frame is shown at `Blizzard_ItemUpgradeUI.xml:74-100` (verified (Blizzard source)).
- **`end-point`** gives pointed ends: one file, with a half turn for the opposite end.
- **`corner-cut`** gives slants, with a half turn and a mirrored file for the opposite lean.
- **Probe HD3** checks that the masks survive `SetValue`, `SetTimerDuration` interpolation and `SetStatusBarTexture`. The paint layer re-attaches masks after every texture swap regardless.
- **Vertex offsets on the fill** draw a slanted leading edge only if probe HD4 shows that the engine keeps them as the fill resizes.

### 3.6 Textures

All shape masks are white shapes generated by `scripts/textures.ts` and tinted at run time; none carries colour. TGA cost is 18 + 4 x width x height bytes. VCL uses 320,910 of 327,680 bytes, which leaves **6,770** bytes spare (verified (local), `plan()` in `scripts/textures.ts`).

| Set | Files | Bytes | Fits 6,770? | Needs |
| --- | --- | --- | --- | --- |
| **Minimal** | `corner-round` 32x32 (4,114), `corner-cut` 16x16 (1,042), `end-point` 16x16 (1,042) | **6,198** | Yes (572 left) | SH2 passes: quarter turns exact on square regions, half turns exact on any region. Circular corners and square cuts only on masked paths |
| **Mirrored** | Minimal plus `corner-round-m` (4,114) and `corner-cut-m` (1,042) | **11,354** | No | Elliptical corners, and both slant leans on bar fills, with half turns only |
| **No rotation** | `corner-round` x4 (16,456), `corner-cut` x4 (4,168), `end-point` x2 (2,084) | **22,708** | No | SH2 fails outright |

- **Ship the minimal set in VCL.**
  - The mirrored files go to VCL or VaultUI Media according to the owner's decision 1 (section 14).
  - Without them, an elliptical corner draws as a circular corner with radius min(rx, ry), and a bar slant offers only the leans a half turn reaches. The editor says so.
- **Notch and scoop corners and 64 x 64 large-radius corners go to VaultUI Media.**
  - Media has 343,918 bytes spare in its 2.5 MiB texture budget. The 3 MiB figure is Media's font budget (ADR-0067).
  - VCL falls back to square corners when Media is missing.
- **SVG** (`TextureBase:SetSVG`, verified (local)) takes shipped files only and has no Blizzard use. It is a later option for ornaments, after probe SH8, and is never used for resizable frames.

### 3.7 The shape field in the contract

- **`shape` is a nested field and a token scale.**
  - `tokens.shape` holds named presets per role (`card`, `window`, `button`, `field`, `tab`, `bar`, `castbar`), the way `tokens.shadow` does today.
  - New scales `tokens.cut` and `tokens.depth` hold sizes for cuts and points.
- **`radius` stays the uniform shorthand.**
- **`mask = <radius>` becomes a deprecated alias of `shape`.** Its end-of-support date is set in ADR-0071 under ADR-0034: at least two minor versions or six months, whichever is longer.
- **`shape` never changes the hit area.** Frames stay rectangles for the mouse, and the editor says so.

## 4. Frames and effects

**When ring mode is used.** A stacked opaque fill shows the frame colour through anything translucent on top of it. Ring mode is therefore chosen when **any** of the following is below 1:

- the fill alpha;
- the texture alpha;
- the lowest alpha of any gradient stop or `layers` entry;
- the part's opacity or its state's opacity.

**Whole-widget fades.** VCL applies widget opacity with the frame's `SetAlpha` (`Paint.lua:947`, verified (local)), and that alpha applies to every region of the frame. A short whole-widget fade, such as a window fading in, shows the stack for its duration. That is accepted; ADR-0073 documents it. Persistent opacity (a disabled state) is a state opacity, so ring mode is used.

| Feature | How it is drawn | Exact? |
| --- | --- | --- |
| Per-side frame width | Stacked: the outer shape in the frame colour, then the inner shape inset per side on top. Today's two-fill stack is generalised to four insets in `innerFor`, `innerMaskFor` and `placeCaps` (`Paint.lua:455-495, 788-803`). Polygon: each edge offset by its own width, with the miter rules of section 3.2 | Yes |
| Ring mode (translucent) | Polygon: one mitred strip per edge. Round: today's nine-sliced outline ring (`paintRing`, `Paint.lua:816-883`), uniform width only | Polygon yes; round partly (uniform width, snapped) |
| Double, groove, ridge | `frame.bands`, a list of `{ width, color }`. Each band is one more fill (stacked) or ring (ring mode) with its own inset. `style` is a preset over bands; `gap` leaves a transparent band in ring mode | Yes |
| Inset and outset bevel | Per-side colours. Polygon: each edge strip coloured by the direction its normal faces. Box and round: four edge quads mitred with `SetVertexOffset`, clipped by the outer mask, between the outer and inner fills | Polygon and square yes; round corners split at 45 degrees (close) |
| Inner glow | A keyed layer of the existing `inner-shadow` texture, tinted and clipped by the inner shape. Polygons: gradient strips along each edge (probe SH7) | Box yes; points and cuts approximate |
| Outer glow | A soft shadow with no offset and a colour role | Follows the box |
| Drop shadow, soft | Today's eight-piece `soft-shadow` (`Paint.lua:720-774`) | Follows the box, not a point or cut |
| Drop shadow, hard | A copy of the shape (polygon or masked fill), offset by x and y, in the shadow colour | Yes, any shape |
| Textured fill | `texture = { name, tile }`: `SetTexture` tinted by `bg`, instead of `SetColorTexture`; REPEAT wrap on polygons | Yes |
| Frame gradient | `frame.gradient`: the outer fill takes a gradient through the existing `setFill` | Yes |

Draw order (sublevels) is re-planned inside `Paint.lua`: shadow, outer fill and bands, bevel quads, inner fill, layers, glow, ring. Only the order of our own textures changes; no public field depends on it.

## 5. The theme model

### 5.1 Layers of a theme

From weakest to strongest:

1. **Base** recipes: VCL's neutral look.
2. **The house style**, `VaultUI`: today's look, including the window card look moved out of code (section 6.4).
3. **The preset**: a registered style `vaultui.preset.<id>` that holds tokens and per-part data only. The `vault` preset is empty, because it is the house look.
4. **The host's props and the instance's `parts`** (resolver steps 6 and 9, `Style.lua:7-18`, verified (local)).
5. **The player's overrides**: the new resolver step 10 (section 5.3).

Colours always come from the four accent settings (ADR-0023). No preset sets colour families or fonts.

### 5.2 The record

The record is stored per profile in the Style module's slice of `VaultUIDB`:

```lua
theme = {
  v = 1,
  preset = "vault",
  tokens = { radius = { lg = 10 }, borderWidth = { DEFAULT = 1 } },
  parts = {
    ["Button/root"]                = { shape = { corners = { cut = 4 } }, ["@hover"] = { bg = "$primary/90" } },
    ["vaultui.window/header"]      = { frame = { width = { 0, 0, 2, 0 } } },
    ["vaultui.hud.target/health"]  = { shape = { ends = { right = { kind = "point", depth = "md" } } } },
  },
}
```

- **Default.** The default record is `{ v = 1, preset = "vault" }`, so `DB.Strip` keeps saved files small.
- **Migrations** run in the Style module's `OnInit` and `OnProfileChanged`, before `Apply`; `DB.lua:18, 103-124` already reserves the place.
  - A record with a newer `v` than the code knows is kept untouched, and the default is drawn, so a downgrade never loses data.
  - Part keys renamed through a registered alias (section 5.5) are migrated here.
- **Elements not loaded this session** (a plugin that is off) keep their overrides. The editor lists them as "not loaded", with a manual clear.
- **Switching preset keeps the player's overrides,** and they show on top of the new preset. The preset confirm Dialog offers "Clear my changes" as an option.
- **Validation** runs on every set, on load and, later, on import:
  - Limits per field kind:
    - radius 0 to 32 units or a token;
    - frame width per side 0 to 8;
    - shadow blur 0 to 64;
    - alpha 0 to 1;
    - point depth and lean within the convexity clamp of section 3.2.
  - Colours only as role references; textures only from the manifest; fonts only as tokens.
  - At most 2,000 part entries, and capped string lengths.
  - A bad value is dropped with one report and never raises an error, so it cannot trip the Style module's circuit breaker (ADR-0012).
  - **When a later release tightens a limit,** stored values are clamped with one report. They are never dropped.
- **Readability guard.** For a part that carries text:
  - Its fill must keep alpha 0.85 or more.
  - Its text role is checked for 4.5:1 contrast against the fill **composited over black and over white**, because a translucent fill sits over an unknown game world.
  - If either check fails, the editor warns and offers the matching `-foreground` role, or a higher fill alpha.

### 5.3 How the record compiles: resolver step 10

Revision 1 compiled player overrides into `compoundVariants` at step 5. That put them below the host's props (step 6) and the instance's `parts` (step 9), so any host that passed `radius`, `border`, `shadow` or `parts` silently beat the player. It also made resolution cost grow with widgets times overrides. Since contract 0.9 the resolver has one explicit final step:

**Step 10, the player theme.** Every field the player theme sets for a part wins over steps 1 to 9, unless the recipe's `lock` names that field.

A plain "apply last" would let a player's rest value overwrite the recipe's hover look. Step 10 is therefore implemented as a **mask plus two insertion points**:

1. **Rest values** (no `@state`) merge just after step 5, as step 5c.
2. **Steps 6 and 9 skip every field the player theme sets for that part.** This is the player mask: a field-by-field set built when the theme compiles.
3. **State values** (`@hover`, `@selected`, ...) merge after step 8, as step 8c, in `STATE_ORDER`.

The effect is that a field the player sets always beats the host and the instance, and the recipe's states still apply on top of the player's rest look. This implements decision 2 (section 14) on every element registered with `VCL.RegisterElement`, and on component scopes.

**Indexing.** Overrides are compiled into a lookup table keyed by component, then variant, then element (`compiled[component][variant or "*"][element or "*"][part]`). They are **not** appended to `compoundVariants`. The cost per resolve is a constant number of table lookups. The element is part of the compiled cache key.

**Other compile steps:**

- `theme.tokens` go into the style's `tokens`.
- A recipe's own two-condition states (`checked+hover`) can be themed as `@checked+hover` entries wherever the part declares them.
- **Coalescing:** while a slider is being dragged, only the replica changes (one widget, through `SetProps`). The style is registered once, on drag end (`onValueCommit`, new) or after 0.3 seconds without change (`C_Timer.NewTimer`). Each register clears the style caches and repaints every live widget on the next frame (`Style.lua:138-145`, `Widget.lua:162-176`).

**The F4 benchmark spec** (500 widgets, 300 overrides) also asserts the order. A host `radius` prop, an instance `parts` override and a recipe `hover` state are each combined with a player override, and the spec checks which value wins in each case.

### 5.4 Element scope (VCL, since contract 0.9)

A component scope themes every Button. An element scope themes one thing: the VaultUI window, the target frame, a plugin's panel.

- A common prop `element = "vaultui.window"` on any VCL widget.
- A style field `elements = { [key] = { [Component] = { rest = parts, states = { hover = parts } } } }`, applied through step 10's insertion points.
- `VCL.RegisterElement(key, spec)`, `VCL.Elements()`, and an `ElementsChanged` callback, so an editor can list elements.

### 5.5 The third-party API (ADR-0075)

Third parties declare what is editable; the player's editor does the rest.

```lua
VCL.RegisterElement("myaddon.panel", {
  schema = 1,
  label = "My panel",
  group = "plugins",                      -- windows | controls | hud | plugins
  component = "Panel",
  parts = { "root", "header", "title", "body" },
  aliases = { titleBar = { to = "header", endOfSupport = "2027-09-30" } },
  preview = function(container, api) end,
})
```

Each piece is versioned and written into a contract stub before the code that implements it:

- **`schema`** is the spec's own version.
  - Schema 1 is the only one. A later schema adds fields; it never redefines them.
  - Registering with an older schema keeps working until that schema's end-of-support date, which ADR-0034 sets when the new schema ships.
- **`aliases`** maps an old part key to a new one, with an end-of-support date.
  - Stored overrides are migrated through it on load (section 5.2).
  - Paths that use the old key resolve to the new one, with one developer-mode report.
  - After the end-of-support date the alias is ignored, and the overrides show as "not loaded".
- **`preview(container, api)`** builds a replica on sample data. `api` is a versioned object, `api.version = 1`, with:
  - `api.Sample(kind)`: sample data for `"unit"`, `"cast"`, `"list"` or `"text"`;
  - `api.Mount(widget, partMap)`: tells the editor which frame is which part;
  - `api.ForceState(widget, state)`;
  - `api.Element`: the element key.
  - New members are added "since contract 0.N"; none is removed without a deprecation.
- **`VCL.Parts(component)`** returns `{ [key] = { kind, label, states = { ... }, fields = { ... }, edge? } }`, read-only. The shape is in the contract.
- **`ElementsChanged`** passes `(event, key)`, where `event` is `"added"`, `"removed"` or `"changed"`.
- **`VCL.ThemeFields`** is the catalogue of field kinds: `corners`, `ends`, `frame`, `fill`, `texture`, `shadow`, `glow`, `space`, `size`, `fontSize`, `font`, `color`.
  - Each kind has `validate`, `normalize`, `limits`, a control hint and **`since`** (the contract version that added it).
  - A caller checks for a kind with **`VCL.Has("theme.field.<kind>")`**.
  - An unknown kind or field is skipped with one developer-mode report.
  - A kind is never redefined, only deprecated with an end-of-support date. Tightened limits clamp stored values; they never drop them.
- **VaultUI plugins** use `handle:RegisterThemeElement(name, spec)` (plugin API 0.4).
  - It prefixes `"<plugin id>."` to the name, and removes the element when the plugin is disabled.
  - Feature flag: `VaultUI.Has("theme.elements")`.
- **Lightning Bug** loads before the library (ADR-0020), so its element registers lazily, once `VCL.RegisterElement` exists.

### 5.6 Combat: what may change on protected families

**What makes a frame protected.** A frame anchored to a protected frame is itself restricted in combat. VCL already assumes this:

- `Gradient.CanvasAllowed` (`Core/Gradient.lua:706-716`) and `Region.lua:222-236` defer extra textures and relayout whenever a parent reports `IsProtected` in combat.
- They read `IsProtected` at paint time through `pcall`, and treat a secret or failed answer as "protected" (`Gradient.lua:714-715`; `Animate.lua:349-355`; verified (local)).

**This spec keeps that pattern and adds a fast path:**

- VCL records `secure = true` on every widget it creates from a secure template, and on every HUD art frame anchored to one.
- That flag is authoritative for those widgets. The existing guarded `IsProtected` check stays for everything else, including frames that a third party anchors to protected frames.

**What changes when** on a restricted widget during `VCL.IsRestricted()`:

| Live (applies in combat) | After combat (`Combat.AfterCombat("vcl.restyle.secure")`) |
| --- | --- |
| Colour and vertex colour, texture file on an existing texture, alpha, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`, showing or hiding an existing pooled texture | Creating any region or mask; any `SetPoint`, `SetSize`, `SetVertexOffset` or mask anchor; adding or removing a mask; any change of shape kind, frame width, band count or padding |

- **Pre-allocated pools.** HUD boxes are built out of combat with the worst-case pool already made: 3 quads, up to 3 masks per fill, 2 bands and the bevel quads. A preset switch in combat can therefore recolour and show or hide what exists, and nothing new is created until combat ends.
- **Probe HD11** may widen the "live" column only if it shows that child geometry on an anchored family really does work in combat.
- **The Theme page** says "HUD frames finish updating when combat ends."
- The same rule closes today's gap for `/vui mode` and `/vui accent` once secure HUD frames exist.

## 6. Components

### 6.1 `VCL.Window` (since contract 0.9)

Each box part has its own frame (the library's convention).

| Key | Kind | Notes |
| --- | --- | --- |
| `root` | box | Fill, frame, shape, shadow |
| `header` | box | The title band; height from the `headerHeight` size token |
| `icon` | icon | Optional |
| `title`, `subtitle` | text | `subtitle` holds a version or status |
| `actions` | box (container) | Extra header controls, before `close` |
| `close` | slot (IconButton) | |
| `headerDivider`, `sidebarDivider`, `footerDivider` | line | |
| `sidebar` | box (container) | Hosts the caller's navigation |
| `sidebarScroll`, `bodyScroll` | slot (ScrollArea) | |
| `body` | box (container) | |
| `footer` | box | Status bar |
| `status` | text | |
| `grip` | box | Resize handle, shown only when `resizable` |

- **Props:**
  - Content: `title`, `subtitle`, `icon`, `actions` (a list of IconButton props), `sidebar` (false or a width token), `footer` (boolean).
  - Behaviour: `movable` (drags by the header), `resizable` with `minWidth`, `minHeight`, `maxWidth`, `maxHeight`, `clamped`, `strata`, `toplevel`, `position` (a record).
  - Callbacks: `onClose`, `onPositionChange`, `onResize`. Each is a function or a named command (ADR-0008).
  - Look: `variant` (`default`, `dialog`, `plain`), `density`, `element`.
- **Methods:** `GetHeader`, `GetSidebar`, `GetBody`, `GetContent`, `GetFooter`, `SetTitle`, `SetSubtitle`, `AddAction`, `GetPosition`, `SetPosition`, `ResetPosition`.
- **Shape inheritance:** `header`, `footer`, `sidebar` and `body` take the root's inner corner geometry on the sides they touch (each part declares an `edge`). So a chamfered window gives its header the matching inner cut. Until F2 ships, these parts are drawn as root layers, as today (ADR-0063).
- **Position record:** `{ v = 1, point, relativePoint, x, y, w?, h? }`. The library validates it and hands it to the host in `onPositionChange`; it never writes SavedVariables. Whether x and y are physical pixels or UI units waits for probe O12 (ADR-0070).
- **APIs:** `SetMovable`, `SetClampedToScreen`, `SetFrameStrata`, `SetToplevel`, `SetResizable`, `SetResizeBounds`, `StartSizing`, `SetClipsChildren` (verified (local)).
  - `StartMoving`, `StartSizing` and `SetToplevel` are flagged protected. They already work out of combat on our unprotected window, and probe WN1 checks them in combat.
  - Resizing reruns layout from an `OnSizeChanged` sizer, with no `OnUpdate`.
- **Rule for hosts:** never put a secure frame inside a `VCL.Window`. Hiding the window in combat could then be blocked (probe WN4).

### 6.2 `VCL.Panel` (since contract 0.9)

A card with the parts `root`, `header`, `title`, `description`, `actions`, `headerDivider`, `body`, `footer` and `footerDivider`.

- Variants: `card`, `muted`, `inset`, `outline`, `ghost`. Padding and gap come from tokens.
- It is built on the same box painter as Surface, which stays the one-box primitive.
- VaultUI's `Kit.Section` can move onto it later.

### 6.3 Slots (since contract 0.9)

A new recipe section passes props (variant, size, tone) to a compound component's child widgets, for example `slots = { close = { variant = "ghost" }, headerDivider = { variant = "glow" } }`.

- A player theme can change the close button's variant without the Window knowing about IconButton internals.
- Slots pass props only, never parts, so the child's own recipe stays in charge of its look.

### 6.4 The VaultUI window on `VCL.Window`

- **The card look moves out of the instance** and into the house style's `components.Window`. It covers:
  - the 2-unit `$primary` frame, today a host prop (`Core/Window.lua:94-96`);
  - the dark glow shadow (`:109-112`);
  - the header gradient and body shade (`:142-148`);
  - the heading parts (`:156`);
  - the selected-nav gradient (`:168-174`).
- **The title band becomes tokens.** `Window.TitleBand` (`:905`) becomes token derivation in `Modules/Style.lua`: three header tokens per accent family and mode, in the order ADR-0066 set. The mode Switch reads the same derivation. "Automatic readable band" becomes a fill option in the editor.
- **No page moves.** `GetBody()` returns exactly today's page rectangle (`PAGE_X 204`, `PAGE_WIDTH 664`, `Kit.CONTENT_WIDTH 652`), and `Window.Chrome()` keeps its keys, mapped to the new parts.
- **Position migration.** The flat `VaultUIDB.global.window` fields (`:199-260`) migrate to `global.window.position`, a v1 record. An old record without `v` is read as version 0. `page` stays beside it.
- **Escape stays in VaultUI** (`Core/WindowKeys.lua`). The window passes `closeOnEscape = false` until probe P1 passes.
- **Pixel-identical, in every state.** Moving fields from steps 6 and 9 into the style changes precedence: state steps 7 and 8 (the hover and selected nav gradients) now beat fields they used to lose to. W2 therefore adds specs that snapshot the `Style.Resolve` output of every window part across rest, hover, pressed, selected and disabled, in dark and light mode, before and after the move, and requires them to be equal.
  - Specs that reach into box internals (`tests/VaultUI/window_spec.lua`, 13 uses such as `:1127-1152`; `window_gradients_spec.lua`, 6 uses) are rewritten against part frames.

### 6.5 Lightning Bug

- **Feature detection.** `Window.lua` checks `type(VCL.Window) == "function"`, beside its existing `library()` lookup (the pattern of `VaultUI/Core/Version.lua:46-80`). It builds the chrome with `VCL.Window(UIParent, { element = "lightningbug.window", strata = "DIALOG", ... })` inside one `pcall`. Its list, edit box and notice stay its own frames inside `GetBody()`.
- **Fallback.** On any error it hides the partial chrome and builds today's plain window, so it still opens when the library is broken (ADR-0014, ADR-0022).
- **It passes `element` only, never look props,** so the player theme applies (section 5.3).
- **Colours.** Its fixed text colours (`!LightningBug/Window.lua:59-62`) and dark background constant switch to `VCL.Text` and theme roles under the library. Otherwise light text on a light-mode window would be unreadable.
- **Escape.** It stays without Escape until P1 passes.

## 7. HUD frames (round B)

### 7.1 The HUD core (VaultUI, internal)

- **Unit-button factory** over `SecureUnitButtonTemplate`.
  - Left click targets. Right click opens the unit menu through the `togglemenu` type, which is kept for AddOns (`SecureTemplates.lua:268-269, 828-839`, verified (Blizzard source)).
  - Buttons, attributes and sizes are set only out of combat, through `VCL.AfterCombat`.
- **Unit watch.** `RegisterUnitWatch` (`SecureStateDriver.lua:38-49`, verified (Blizzard source)) shows and hides target, target of target and focus. Our code never calls Show or Hide on those buttons.
- **Art frames.**
  - All shapes, fills and effects live on our own child frames. These are restricted in combat because they are anchored to the secure button (section 5.6), and they carry `secure = true`.
  - They are built out of combat with pre-allocated pools.
  - In combat only the "live" column of section 5.6 applies.
- **Parking Blizzard's frame** (ADR-0005 rule 1):
  - Out of combat: `UnregisterAllEvents`, then reparent to a hidden frame.
  - Restoring Blizzard's frame takes a reload (ADR-0005 rule 5).
  - **A `SetParent` post-hook is used only if probe HD7 shows it is needed.** If it is:
    - It is a frame-method hook under ADR-0016 rule 1, with a written comment and an in-game check. ADR-0070 forbids deep Edit Mode hooks; this hook is not one.
    - Inside the hook, it re-parks only when `not InCombatLockdown()`. Otherwise it queues the re-park with `AfterCombat`, because `SetParent` on the protected TargetFrame from tainted code is blocked in combat.
    - ADR-0081 records this guard.
  - The only Edit Mode reparent found is `EditModeSystemMixin:BreakFromFrameManager` (`Blizzard_EditMode/Shared/EditModeSystemTemplates.lua:335-343`, verified (Blizzard source)). It returns early for frames that have no managed container, and TargetFrame has none, so HD7 checks that path explicitly.
- **The Edit Mode "Target and Focus" option.** When TargetFrame is not shown, this option calls `TargetUnit("player")` (`Blizzard_EditMode/Shared/EditModeManager.lua:2036-2044`, verified (Blizzard source)). While TargetFrame is parked, that silently targets the player. Probe HD7 covers it, and the module's help text warns about it.
- **Element registry.** Each module registers its elements (`vaultui.hud.target`, `vaultui.hud.targetCast`) with their part schemas, so the editor themes them like any window.

### 7.2 Unit frame parts (camel case, section 2.1)

Element `vaultui.hud.target`:

`root`, `bg`, `health`, `healthBg`, `absorb`, `healPrediction`, `power`, `powerBg`, `name`, `level`, `healthText`, `powerText`, `portrait`, `leaderIcon`, `roleIcon`, `raidIcon`, `combatIcon`, `restIcon`, `pvpIcon`, `auras` (the aura row, H1b), `auraIcon`, `auraTimer`.

Element `vaultui.hud.targetCast`: `root`, `fill`, `bg`, `spark`, `icon`, `text`, `timer`, `shield`, `pip`.

- **Every field is `afterCombat`, except the "live" column of section 5.6:** colour, vertex colour, texture file, alpha and boolean-driven alpha or colour.
- **HUD parts declare no interaction states,** so the editor hides the states row for them.

### 7.3 Showing secret values safely

All rows are verified (local) with `bun run api` unless marked otherwise.

| What | How |
| --- | --- |
| Health and power | `StatusBar:SetMinMaxValues` and `SetValue` accept secrets from AddOn code. We never read, compare or measure the value |
| Health colour | `UnitHealthPercent(unit, usePredicted, curve)` with a `C_CurveUtil.CreateColorCurve` curve returns a `LuaCurveEvaluatedResult`, flagged secret on every return. The route under test (probe HD10): unpack it with the colour's `GetRGB` and pass that to `SetStatusBarColor`, or to `GetStatusBarTexture():SetVertexColor`. Both setters take secrets from AddOn code. **The unpacking is the unproven step.** Fallback: a fixed role colour per reaction (reaction is not secret) |
| Health text | `AbbreviateNumbers`, or `UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)` into `FontString:SetFormattedText` (probe HD9). `CreateAbbreviateConfig` is called only at load time |
| Name, level, classification, reaction | Name through `SetText` only. `UnitLevel`, `UnitClassification` and `UnitReaction` carry no secret flag |
| Raid marker | `GetRaidTargetIndex` returns a secret **every time** (`SecretReturns = true`, unconditional). We can never test it, not even for nil. Blizzard's frame tests it for truth (`TargetFrame.lua:680-688`), which only untainted code may do. Plan: `Texture:SetSpriteSheetCell(secretIndex, 4, 4)` on a reserved icon area. Probe HD6 learns whether a secret nil clears the cell. `api:grep RaidTarget` found no boolean "has marker" API. Fallback if HD6 fails: no raid icon this round, listed in section 11 |
| Spark | Anchored to the right edge of `GetStatusBarTexture()`, never computed (probe HD5) |
| Boolean-driven looks | `Region:SetAlphaFromBoolean`, `Region:SetVertexColorFromBoolean` and `C_CurveUtil.EvaluateColorFromBoolean` all accept secrets from AddOn code |

### 7.4 The cast bar (no `OnUpdate`)

- **Fill.** `StatusBar:SetTimerDuration(UnitCastingDuration(unit))`, or the channel and empower variants, lets the engine animate the fill.
  - The docs flag `SetTimerDuration` `AllowedWhenUntainted` (verified (local)), but Orbit calls it from AddOn code (prior art, `UnitCastLifecycle.lua:166-193`).
  - Probe HD1 decides, and gates the whole cast bar. If it fails, restricted units get name and icon only, with no fill.
- **Timer text.** `C_DurationUtil.CreateDurationTextBinding` exists (verified (local)). Blizzard uses it in `Blizzard_CustomAuraButton.lua:399, 607-612` (verified (Blizzard source)); the engine updates the text. Probe HD2.
- **Shield.** `SetAlphaFromBoolean` on the shield texture, with `notInterruptible`.
- **Events** are matched by `castBarID`, which is `NeverSecret` but **nilable** (`UnitDocumentation.lua:849`, verified (local)).
  - When it is nil, events are matched by unit and event order: a start opens the bar, and the next stop, fail or interrupt for that unit closes it.
  - We never match by `castGUID`. ADR-0082 records this.

### 7.5 The Target module and its auras

- **One module, off by default and labelled experimental.** Enabling it parks TargetFrame; target of target and the target spell bar go with it, because they are its children. Our target frame, target of target and target cast bar replace them.
- **Auras.** TargetFrame owns the target's aura container (`Blizzard_UnitFrame/Mainline/TargetFrame.lua:68-71`, verified (Blizzard source)). Parking it removes the target's buffs and debuffs, which is a functional regression. Therefore:
  - **H1 ships experimental.** The toggle text reads: "Experimental: target buffs and debuffs are not shown yet."
  - **H1b adds a minimal aura row:** our debuffs first, then the rest, up to a fixed count.
    - It uses `C_UnitAuras` reads, which are secret under aura restrictions and need aura access (`C_UnitAuras.GetAuraDataByIndex`: `SecretWhenUnitAuraRestricted`, `RequiresUnitAuraAccess`, verified (local)).
    - Icons and durations are passed straight to setters, and a duration text binding gives the timers. Nothing is sorted or filtered on secret fields.
    - Probes HD13 and HD14 test this route.
  - **The module can leave experimental only after H1b's checklist passes** (owner decision 6).
- **Why Target first:**
  - Parking it takes nothing else with it except auras, and H1b handles those.
  - Hostile casts in combat exercise the hardest secret paths first.
  - Focus is a copy (phase H2). Player waits for class resources.

### 7.6 Unlock mode MVP (phase H0, ADR-0085)

TargetFrame is an Edit Mode system (`TargetFrame.xml:549` inherits `EditModeUnitFrameSystemTemplate`, verified (Blizzard source)). Once it is parked, Edit Mode positions nothing visible. ADR-0070 says our own unlock mode is built when the first replaced HUD frame exists, so H0 builds its MVP before H1 ships:

- `/vui unlock` shows a mover over each registered HUD root, labelled with its element key.
- Dragging writes the v1 position record by stable key: `{ v = 1, point, relativePoint, x, y }`, under `vaultui.hud.<element>/root`.
- Positions apply **out of combat only**. Unlock refuses to open in combat, and a drag that ends as combat starts is queued with `AfterCombat`.
- Arrow keys nudge the selected mover; "Reset" restores the default anchor.
- Probe O12 (pixels or UI units) decides the stored unit, as ADR-0070 requires.
- Grid, snapping and the Canvas-style editor stay later (ADR-0070).

## 8. The theme editor in /vui

### 8.1 Where it lives

- **Appearance gains a `presets` section** after the colours block.
  - It shows four preset cards. Each is a small Panel with a Button, a field and a separator drawn in that preset.
  - Clicking a card applies the preset. "Customize…" runs `vaultui.openWindow{ page = "theme" }`.
- **A new page `theme`** ("Theme"): group `settings`, order 15 (ADR-0040's page rules). The content column is 652 units wide, in the fixed 880 by 580 window (`Core/WindowKit.lua:33`, `Core/Window.lua:66-71`).

### 8.2 Layout

1. **Controls band** (about 76 units):
   - a Preset select with "Reset to preset";
   - an Element select grouped as All components, Windows, Controls, HUD and Plugins;
   - "Reset element";
   - a "Copy from" select that lists only elements with the same component and parts.
2. **The stage** (652 by 200, clipped): a replica of the chosen element on sample data, scaled to fit. Real HUD frames are never edited in place, because they may be secure and may show secret values.
3. **Part picking:**
   - Each part gets an overlay frame of our own. Hover draws an outline.
   - The selected part gets `VCL.Glow`'s marching ants, or a plain outline under reduced motion.
   - A second click on overlapping parts cycles through them.
   - A parts row (segmented Tabs) under the stage is the keyboard route, and the route for small parts.
4. **States row**, built from the selected part's declared `states` (section 2.2), so Tabs show Selected, Switch shows Checked and Select shows Open.
   - It always starts with Rest. It also sets `forceStates` on the replica, so editing Hover shows the hover look.
   - It is hidden for parts that declare no states, which includes every HUD part.
5. **Field sections** in two 320-unit columns: `shape`, `frame`, `fill`, `effects`, `spacing` and `text`.
   - Each row has a label, a control, a "changed" dot and a reset icon. Each part has "Reset part".
   - Fields a part does not accept are hidden.
   - Fields the client cannot draw exactly carry a one-line note, for example:
     - "Shadows follow the box, not the point."
     - "Shapes do not change the click area."
     - "Applies to HUD frames after combat."
     - "Elliptical corners need VaultUI Media" (if decision 1 puts them there).
     - "Depth limited so the shape stays convex."
     - "At most 6 layers on rounded shapes."

### 8.3 Reset and copy

- **Reset levels:** Reset field, Reset part, Reset element, Reset to preset and Reset everything.
  - The last three are behind the same confirm Dialog.
  - The preset Dialog offers "Clear my changes" (section 5.2).
- **Copy from** copies one element's overrides onto another element with the same parts.
- **Undo:** a session-only stack of 20 steps.
- **Saving:** edits apply and save live, as Appearance does today. There is no Cancel transaction.

### 8.4 New controls (VCL, each through the new-component skill)

- **`NumberField`:** an Input between minus and plus IconButtons, with wheel and arrow keys, clamping, a step and a unit suffix.
- **`ColorField`:** a role picker (theme roles, not families) with an alpha slider and a preview swatch.
- **`Dialog`** (confirm) and **`Tooltip`**.
- **Slider `onValueCommit`**, fired on drag end.
- **Kit-internal (VaultUI):**
  - `CornerEditor`: four corners, a link toggle, and a kind per corner (square, round or cut).
  - `SideEditor`: four widths, linked.

### 8.5 The four presets

All four are original data. They set tokens and per-part data, and never set colour families or fonts.

| Id | Name | Look |
| --- | --- | --- |
| `vault` | Vault | Today's look: `lg` radius (`xl` for windows), 1.5-unit `$border` frames, the window's 2-unit `$primary` frame and dark glow, gradient button faces, automatic title band, glow separators |
| `flat` | Flat | `sm` radius, one-pixel `thin` frames, no shadows, solid fills, no ripple or glow, plain separators, a solid `$primary` title band |
| `frosted` | Frosted | `xl` radius; translucent fills (`$card/88`, `$background/90`) with ring-mode frames; a thin light top band and an inner glow; a larger soft shadow. It is only glass-like, because Forever has no blur. Text parts keep 0.85 alpha or more (readability guard) |
| `sharp` | Sharp | Square corners with `md` cuts on windows, cards and buttons; double frames on windows; outset bevels on buttons; inset bevels on fields; a pointed end on the title band and the cast bar; hard offset shadows |

Preset ids are public names (ADR-0034). Their values are look, not API, and may change between releases.

### 8.6 New ids (VaultUI plugin API 0.4)

- Page `theme`, and Appearance section `presets`.
- Commands `vaultui.setThemePreset{ preset, clear? }` and `vaultui.resetTheme{ element? }`.
- `vaultui.openWindow` gains `args.element`.
- Slash commands: `/vui theme <preset|reset>`, and (round B) `/vui unlock`.
- Hook point `vaultui.style.changed`, which ADR-0040 anticipated.
- `handle:RegisterThemeElement`, and feature flag `theme.elements`.

### 8.7 Later: export and import

- `C_EncodingUtil` has SerializeCBOR, CompressString and EncodeBase64 (verified (local)).
- A "VUI1:" string would pass the same validators as a load, and would never run code (ADR-0008).
- It needs a multi-line Input, so it is not in this round.

## 9. Phases

Each phase is shippable on its own. Each is tested headlessly (`bun run check` and the busted specs) and ends with an in-game checklist added to [in-game-smoke.md](../agents/in-game-smoke.md). Sizes: S (a session), M (two or three sessions), L (several), XL (a round of its own).

### Round A: windows and controls themeable by players, plus all probes

| Phase | Title | Depends on | Size |
| --- | --- | --- | --- |
| F0 | Part model, key grammar and merge rules | none | M |
| F1 | Shape and HUD probes in VaultLab | none | M |
| F2 | Shape engines in VCL | F0; F1 results SH1 to SH6 | L |
| F3 | Frames and effects | F2 | L |
| F4 | Element scope, field catalogue, step 10, combat rule | F0 | M |
| W1 | `VCL.Window` and `VCL.Panel` (rectangular and uniform-round) | F0, F4 | L |
| W1b | Shaped windows: inheritance, hard shadow, layering | W1, F2, F3 | S |
| W2 | The VaultUI window on `VCL.Window`, pixel-identical | W1 | L |
| W3 | Lightning Bug on `VCL.Window` | W1 | S |
| E1 | Editor controls | F0 | M |
| E2 | Theme record, presets, commands | F3, F4, W1 | M |
| E3 | The Theme page | E1, E2, W2 | L |

### Round B: HUD (starts with F1's HD answers)

| Phase | Title | Depends on | Size |
| --- | --- | --- | --- |
| H0 | Unlock mode MVP for HUD roots | F4; probe O12 | M |
| H1 | HUD core and the Target module (experimental, off by default) | H0, F3, F4, E2; F1 results HD1 to HD12 | XL |
| H1b | Target aura row | H1; probes HD13, HD14 | M |
| H2 | Focus module; HUD elements in the editor | H1b, E3 | M |

### F0: Part model, key grammar and merge rules

- **Status:** built and tested headlessly 2026-12-21 ([ADR-0071](../decisions/ADR-0071-one-part-model-key-grammar-and-contract-0-9-merges.md)); tick after the in-game check ("Part model and contract 0.9" in [in-game-smoke.md](../agents/in-game-smoke.md)).
- `VCL.Parts` and part declarations, with kinds and states, for every existing component: Button, IconButton, Input, Select, SelectItem, Slider, Switch, Tabs, Text, Separator, Surface and ScrollArea. Keys match today's recipe parts.
- The key grammar validator.
- `shape`, `glow` and `texture` added to `NESTED`; the changed `frame` and keyed-`layers` merges, with `layers.replace`.
- `ButtonFace` copies `shape`. `SHAPE_PROPS` and `lock` gain `shape`. Empty token scales `shape`, `cut` and `depth`.
- Contract 0.9 files written first, with the "changed in" notes and the `mask` deprecation. No visual change.
- ADR: 0071.
- In game: the Components page and the VaultUI window look exactly as before; no Lightning Bug errors.

### F1: Shape and HUD probes

- Probe buttons on VaultLab's Testing page for SH1 to SH10 and HD1 to HD14, run in round A.
  - Candidate mask files, mirrored and four-orientation variants included, are generated into VaultLab only, outside the shipped budget.
- ADRs: none. Results are recorded in research 25's Verification section.
- In game: the owner runs each probe and reports.
- Status: the probes are built in `tools/VaultLab` ([ADR-0087](../decisions/ADR-0087-vaultlab-starts-as-a-probe-runner.md)) and wait for the owner's run.

### F2: Shape engines

- `Core/Shape.lua`:
  - the polygon engine, with miter limit, convexity clamp, 8-value texture coordinates and REPEAT tiling;
  - the corner-mask engine, with radian rotation on square regions, half turns elsewhere, mirrored files and the circular fallback;
  - the per-box mask formula and editor cap, the split fallback and predictable degrade;
  - end masks for StatusBar fills;
  - content insets.
- `Paint.ApplyBox` uses it. `maskFor`, `innerMaskFor` and `placeCaps` take four-sided insets.
- The texture set chosen under decision 1, generated by `scripts/textures.ts`.
- A Shapes stage in the Components gallery.
- ADRs: 0072, 0074.
- In game:
  - every shape kind on a 120 by 32 and a 300 by 80 box, at UI scales 0.64, 1.0 and 1.15;
  - diagonals smooth;
  - no seams on translucent fills;
  - a sharp point at maximum depth with a 4-unit frame stays convex;
  - a shaped StatusBar fill at 0, 50 and 100 percent.

### F3: Frames and effects

- Per-side widths, bands, `style` presets, ring mode with the full trigger list, bevels, inner and outer glow, hard shadow, textured fills, frame gradients.
- ADR: 0073.
- In game:
  - each frame style on square, round, cut and pointed boxes;
  - a Frosted-style translucent card shows no frame colour through its fill;
  - a disabled, translucent Sharp-preset button shows no stacking;
  - frame time at the worst case of section 3.4 (probe SH9).

### F4: Element scope, catalogue, step 10 and combat rule

- The `element` prop and `elements` in styles.
- **Step 10:** the player mask plus insertion points 5c and 8c, with the indexed lookup table.
- `VCL.RegisterElement` with schema, aliases and the `preview` api v1; `VCL.Elements`; `ElementsChanged`.
- `VCL.ThemeFields` with `since` and validators (pure functions, fully specced), and `VCL.Has("theme.field.<kind>")`.
- The `secure = true` flag alongside the guarded `IsProtected` check; the live and after-combat split; pre-allocated pools.
- A resolver benchmark and order spec: 500 widgets, 300 overrides, with host-prop, `parts` and state cases.
- ADRs: 0075, 0080.
- In game: probe TE3, a theme change in combat with a secure test root. Expected: no `ADDON_ACTION_BLOCKED`, and the change finishes after combat.

### W1: Window and Panel

- `Components/Window.lua` and `Components/Panel.lua`, with Base recipes, contracts, slots, the position record and gallery entries.
- Rectangular and uniform-round shapes only.
- ADR: 0077.
- In game: a gallery window drags, clamps, resizes with the grip (probe WN1) and closes.

### W1b: Shaped windows

- Shape inheritance for `header`, `footer`, `sidebar` and `body`; hard shadows on cut shapes.
- In game: a chamfered gallery window's header follows the cut; layering of header, sidebar and body against child widgets, and the hard shadow (probe WN3).

### W2: The VaultUI window

- Section 6.4: pixel-identical in every state, `Chrome()` keys kept, position migration, and the window element `vaultui.window` registered.
- ADR: 0078.
- In game:
  - the window looks identical in dark and light mode, with every accent, in rest, hover and selected states;
  - the saved position survives a reload and the migration;
  - every page sits where it did.

### W3: Lightning Bug

- Section 6.5.
- ADR: 0079.
- In game, three cases:
  - with VCL on: themed and readable in both modes;
  - with VCL disabled: the plain window;
  - with a forced build error: the plain window, complete (probe WN2).

### E1: Editor controls

- NumberField, ColorField, Dialog, Tooltip, and Slider `onValueCommit`.
- ADR: 0083.
- In game: each control in the gallery, used with mouse, wheel and keyboard.

### E2: Theme record and presets

- The record, migrations (aliases included), validators and the readability guard.
- Compilation through step 10.
- The four presets, commands and slash commands.
- ADR: 0076 (the record and presets only).
- In game:
  - `/vui theme flat`, `/vui theme sharp`, `/vui theme frosted` and `/vui theme reset`, each tested on the gallery and on the VaultUI window once W2 lands;
  - switching profiles switches themes;
  - a hand-damaged saved record loads with one report and no error;
  - overrides survive a preset switch.

### E3: The Theme page

- Section 8: stage, picking, per-part states, fields, reset, copy, undo, and the presets section on Appearance.
- ADR: 0084.
- In game:
  - probe TE1: restyle under 8 ms at 300 overrides;
  - probe TE2: slider drag stays smooth;
  - probe TE4: the scaled replica stays crisp;
  - every reset level, with confirms;
  - Copy from;
  - the Tabs Selected state and the Switch Checked state can be themed.

### H0: Unlock mode MVP

- Section 7.6.
- ADR: 0085 (an ADR-0070 follow-up).
- In game:
  - movers appear and drag; the position persists across a reload;
  - unlock refuses in combat;
  - a drag ending as combat starts applies after combat.

### H1: HUD core and Target (experimental)

- Section 7, without auras. Off by default, labelled experimental.
- ADRs: 0081, 0082.
- In game, the module's ADR-0005 checklist:
  1. With the module off, Blizzard's frames work unchanged.
  2. Turned on out of combat, it parks TargetFrame with no `ADDON_ACTION_BLOCKED` and no Lightning Bug error. The toggle shows the aura warning.
  3. Click targets, and right click opens the unit menu, both in and out of combat.
  4. Target of target appears and disappears through unit watch, in combat too.
  5. Health and power update in combat, on a dummy and in a dungeon, with no secret errors.
  6. Health colour (or its fallback) and health text (abbreviated and percent) are right.
  7. A hostile cast in combat shows fill, icon, name and timer, and the shield on uninterruptible casts.
  8. Interrupted, failed and channelled casts end cleanly, including a cast whose `castBarID` is nil.
  9. Cut and pointed shapes clip the fill at 0, 50 and 100 percent, at UI scales 0.64, 1.0 and 1.15.
  10. `/vui theme sharp` in combat changes colours at once, and geometry after combat. No new regions are created in combat.
  11. Opening and closing Edit Mode, and toggling its "Target and Focus" option, neither unparks nor errors. The player's target is restored.
  12. Vehicles, mind control and a reload in combat behave.
  13. A Mythic+ keystone and a PvP match.
  14. `C_AddOnProfiler` shows no idle `OnUpdate`.
  15. After disabling and reloading, Blizzard's frame is back.
  16. The position set in unlock mode is applied after a reload.

### H1b: Target auras

- Section 7.5: a minimal aura row that reads and handles no secret fields.
- ADR: 0086.
- In game:
  - the target's debuffs and buffs show in and out of combat, in a dungeon and in PvP;
  - timers run;
  - no secret errors;
  - only after this does the module drop the experimental label.

### H2: Focus and HUD theming

- A Focus module (focus and its cast bar) on the same core; HUD elements and replicas in the Theme page.
- In game:
  - the H1 and H1b checklists for focus;
  - theming the target frame from its replica applies live (colours) and after combat (geometry).

## 10. Rules every phase follows

The rules of [the window spec](vaultui-window.md) section 2 apply unchanged:

- Lua 5.1.
- Every API is checked with `bun run api`.
- Taint rules (ADR-0016).
- Behaviour props take a function or a named command (ADR-0008).
- Secret values only through `ns.Secrets`.
- Our own code only (ADR-0019).
- Contract files first; every addition marked "since contract 0.9", and every behaviour change marked "changed in contract 0.9".
- No `OnUpdate`.
- Headless specs and `bun run check` before reporting.

In addition:

- **Textures are white shapes,** generated by `scripts/textures.ts`, tinted at run time, and inside the budget.
- **Never pass a value derived from health, power, a cast or an aura** to `SetVertexOffset`, a mask anchor or any measurement.
- **Never test a secret.** That includes truth tests: `if GetRaidTargetIndex(unit)` is forbidden in our code.
- **Never create, anchor or reshape anything on a restricted family in combat.** Queue it.
- **Themed elements pass `element`, never look props.** A review rule (and a lint where it can) flags `border`, `shadow` or `parts` on a themed element. Step 10 makes the player win regardless.
- **At most three masks on one texture, and at most 6 textured layers on a per-corner round shape,** until probes SH1 and SH9 say otherwise.
- **`SetRotation` takes radians.** Quarter turns are used only on square regions.

## 11. Not doable or partly doable on Forever

| Wanted | Verdict | Why, and what we do instead |
| --- | --- | --- |
| Clip text, child frames or scroll content to a rounded, cut or pointed shape | No | Masks clip only Textures, and `SetClipsChildren` is rectangular (research 08). Content sits in the shape's safe rectangle (section 2.5) |
| Background blur (real glass) | No | There are no shaders and no run-time blur. Frosted uses translucent fills, a rim and an inner glow |
| A soft shadow or glow that follows a point, notch or cut | No | Shadows are pre-drawn textures around the box. Choose the soft box shadow, or a hard offset copy of the exact shape |
| A non-rectangular hit area | No | Hit areas are always axis-aligned rectangles; insets only shrink the rectangle. On protected frames even the insets are fixed in combat (`SetHitRectInsets` is protected). The empty corners of a pointed frame still click |
| Reshaping a HUD frame in combat | Partly | Its art is anchored to a secure button and is restricted. Colours, texture files, alpha and boolean-driven looks change at once; anything that creates, anchors, sizes or offsets waits for combat to end |
| Reshaping Blizzard's own frames | No | ADR-0016. Our replacements carry the shapes |
| An exact uniform radius outside the shipped set | Partly | By default it snaps to the nearest `round-<r>` (2 to 16 and full), with one mask. "Exact" uses corner masks with the two-piece split (two masks per piece and layer), within the layer cap |
| Elliptical round corners | Partly | A quarter turn on a non-square mask swaps its axes, so these need mirrored files. Without those files they draw as circular corners with radius min(rx, ry) (decision 1) |
| Shapes made at run time from player-drawn curves | No | AddOns cannot create texture files. Curves come only from shipped masks; straight-edged polygons are free-form |
| Four different round corners on one texture | Partly | Pending probe SH1. With a three-mask limit, the fill is split into two pieces |
| Very sharp points with thick frames | Partly | Depth is clamped, and miters become bevel joins beyond a miter limit of 2, so the inner shape stays convex |
| Many layers on per-corner round shapes | Partly | At most 6 textured layers; the editor refuses more and says why |
| Frames of different widths per side on translucent round corners | Partly | Ring mode on round corners uses the nine-sliced outline, so the width is the same all round |
| Bevel colours on round corners | Partly | The corner is split at 45 degrees between the two side colours |
| Stacked fills during whole-widget fades | Partly | Frame alpha applies to every region, so a fade shows the frame colour through the fill while it runs. Persistent opacity uses ring mode |
| Contrast guaranteed on translucent fills | Partly | The game world behind is unknown. We check against the fill over black and over white, and keep text fills at 0.85 alpha or more |
| Cast bar colour by progress, or by enemy spell | No (this round) | Spell identity is secret by design; progress needs repeated sampling, which means an `OnUpdate` |
| Cast progress for other units in combat | Needs probe | `SetTimerDuration` is flagged untainted-only for secrets; prior art says it works (probe HD1). Fallback: name and icon only |
| Hiding the raid marker icon when there is no marker | Needs probe | `GetRaidTargetIndex` is always secret and cannot be tested. It depends on a secret nil clearing the sprite cell (HD6); otherwise there is no raid icon this round |
| Health colour by a curve | Needs probe | The curve result is secret, and unpacking it into colour numbers is unproven (HD10). Fallback: colour by reaction |
| Target auras with the Blizzard frame parked | Partly | Parking removes Blizzard's aura container. Our minimal row comes in H1b; until then the module is experimental and says so |
| Live switch-off of a HUD module | No | Restoring Blizzard's frame takes a reload (ADR-0005 rule 5) |
| Edit Mode positioning our HUD frames | No | Parked systems are not ours to drive; our unlock mode (H0) positions our frames |
| Editing the real HUD frame in place | Not this round | A replica on sample data; a Canvas-style editor later (ADR-0070) |
| Mirroring a mask with texture coordinates | No | Blizzard says changing a mask's texture coordinates is not supported. We use rotation or separate files |

## 12. Probes

The details, expected results and Blizzard references are in [research 25](../research/25-shapes-and-hud-frames-on-forever.md). The new prefixes avoid those already in use (A, F, G, O, P, S, T). All of them run in round A (phase F1).

| Probe | Question | Gates |
| --- | --- | --- |
| SH1 | How many masks one texture takes; hard error or silent; the cost at 200 masked textures | Mask budget, split fallback |
| SH2 | `MaskTexture:SetRotation` with `math.pi / 2`, `math.pi` and `3 * math.pi / 2`, on square and on stretched non-square masks: exact, any shrink, axis swap on quarter turns | Which texture set ships (decision 1) |
| SH3 | `corner-round` with CLAMP: is everything outside the mask solid? Radii 4, 12, 40, and 12 by 24 (mirrored file), at UI scales 0.64, 1.0 and 1.15 | Corner-mask engine |
| SH4 | Do sliced `round-<r>` mask corners keep their texel size? (open since ADR-0041:33) | Today's uniform path |
| SH5 | Vertex-offset quads: diagonal smoothness with snapping on and off; seams between translucent quads; collapsed-vertex triangles; 8-value `SetTexCoord` continuity; REPEAT tiling across quads | Polygon engine |
| SH6 | A mask over a vertex-offset quad; `SetVertexOffset` on a MaskTexture | Mixed shapes |
| SH7 | `SetGradient` vertex colours on offset quads | Polygon gradients, glows |
| SH8 | `SetSVG` with an AddOn file: loads, tints, stays crisp, works on a mask | Optional ornaments |
| SH9 | Frame time and one restyle at the worst case: 40 boxes, each with 4 distinct round corners split in 2 pieces and 6 textured layers (12 textures, 24 masks per box), using `C_AddOnProfiler` | Layer cap, HUD scale |
| SH10 | Mask quality: 16 against 32 texels, at cuts and radii of 24 and 48 | File sizes |
| HD1 | `SetTimerDuration` with cast durations of a hostile target in combat, from AddOn code | Cast bar fill |
| HD2 | `CreateDurationTextBinding` from AddOn code with a secret duration | Timer text |
| HD3 | Masks on a StatusBar fill survive `SetValue`, timer interpolation and `SetStatusBarTexture` | Shaped bars |
| HD4 | Vertex offsets on a StatusBar fill survive value changes | Slanted fills |
| HD5 | A spark anchored to the fill's edge follows a secret value | Spark |
| HD6 | `SetSpriteSheetCell` with `GetRaidTargetIndex`'s secret, with and without a marker: does a secret nil clear the cell? | Raid icon |
| HD7 | Park TargetFrame: Edit Mode open and close; the `BreakFromFrameManager` path; the "Target and Focus" checkbox with the module on (`TargetUnit("player")`); combat; reload. Is the `SetParent` hook needed? | Parking |
| HD8 | `togglemenu` on our unit button, in and out of combat | Right-click menu |
| HD9 | `SetFormattedText` with `UnitHealthPercent(..., ScaleTo100)` in combat | Health text |
| HD10 | A colour curve through `UnitHealthPercent`, unpacked with `GetRGB` into `SetStatusBarColor` or the fill's `SetVertexColor`, in combat | Health colour |
| HD11 | On an unprotected child anchored to a secure button, in combat: change colour and texture (expected to work); then anchor, resize, offset and create a region (expected to be blocked) | The live and after-combat split |
| HD12 | Park PlayerCastingBarFrame (later, for the Player module) | Bottom managed frames |
| HD13 | `C_UnitAuras` reads on a hostile target in combat: icons and durations passed straight to setters, with no secret errors | Aura row |
| HD14 | A duration text binding per aura icon, with 16 icons | Aura timers |
| TE1 | One `RegisterStyle` plus a restyle pass at 300 overrides; target under 8 ms | Editor commit |
| TE2 | Slider drag with replica-only preview | Editor feel |
| TE3 | A theme change in combat with a secure test root | Combat rule |
| TE4 | A scaled replica stage: frame widths, masks and outlines crisp at 1.5x and 2x | Stage |
| WN1 | `StartSizing` and `StartMoving` on our window, in and out of combat | Resizable windows |
| WN2 | Lightning Bug with a `VCL.Window` that raises an error mid-build | Lightning Bug fallback |
| WN3 | Header, sidebar and body frame levels against child widgets; hard shadow on cut shapes | Window layering |
| WN4 | Hiding a `VCL.Window` in combat with a secure child inside | Host rule |

## 13. Decisions to record

| ADR | Title | Phase |
| --- | --- | --- |
| 0071 | One part model: the key grammar, part kinds and states, `VCL.Parts`, contract 0.9 with "changed in" merges (`frame`, keyed `layers`, `layers.replace`), and the `mask` deprecation | F0 |
| 0072 | Shapes: the `shape` field; the polygon engine with miter limit and convexity clamp; the corner-mask engine with radian rotation rules; the per-box mask formula, layer cap and split; content insets | F2 |
| 0073 | Frame and edge styles and effects: per-side widths, bands, ring mode and its triggers, bevels, glows, hard shadows, textured fills | F3 |
| 0074 | Shape mask textures and the texture budget | F2 |
| 0075 | Element scope, step 10 (the player theme) and the third-party API: schema, aliases, the `preview` api v1, `VCL.Parts` shape, the `ElementsChanged` payload, `ThemeFields.since`, `VCL.Has("theme.field.*")`, limit tightening | F4 |
| 0076 | Player themes: the versioned record and the four presets, commands and plugin API 0.4 | E2 |
| 0077 | `VCL.Window` and `VCL.Panel`, slots and the window position record | W1 |
| 0078 | The VaultUI window on `VCL.Window`: the look moves into the style, the title band becomes tokens, position v1, state snapshot specs | W2 |
| 0079 | Lightning Bug uses `VCL.Window` when present (amends ADR-0014's look rule; Escape still waits for P1) | W3 |
| 0080 | Restyling in combat: the `secure` flag beside the guarded `IsProtected` check, the live and after-combat split, pre-allocated pools | F4 |
| 0081 | The HUD core and module order: Target first, experimental until auras; parking with an optional `SetParent` hook that re-parks only out of combat (ADR-0016 rule 1; not an Edit Mode hook under ADR-0070); amends ADR-0005's consequences and PLAN Phase 5 | H1 |
| 0082 | Cast bars without `OnUpdate`: engine timers, duration text bindings, `castBarID` with a nil fallback, never `castGUID` | H1 |
| 0083 | Editor controls: NumberField, ColorField, Dialog, Tooltip, Slider `onValueCommit` | E1 |
| 0084 | The Theme page: stage, part picking, per-part states, reset levels with confirms, copy, undo | E3 |
| 0085 | Unlock mode MVP for HUD roots (follows ADR-0070) | H0 |
| 0086 | Target auras: a minimal aura row that handles no secret fields | H1b |

## 14. Owner decisions (answered 2026-12-21)

1. **Texture set:** (a). VCL's texture budget rises from 320 KiB to 352 KiB by ADR-0074, and VCL ships whatever set the probes require. Owner.
2. **Who wins:** the player's theme, on every element registered with `VCL.RegisterElement` and on component scopes (step 10). An AddOn's unregistered widgets keep their own look. Owner.
3. **Contract 0.9,** with explicit "changed in contract 0.9" notes and the `layers.replace` escape hatch. Agent (reversible; the owner may veto).
4. **First HUD module:** Target, with target of target and the target cast bar. Owner.
5. **Presets:** Vault, Flat, Frosted, Sharp; ids `vault`, `flat`, `frosted`, `sharp`. Owner.
6. **Target auras:** (a). H1 ships experimental with the "target buffs and debuffs are not shown yet" label, until H1b's aura row passes. Owner.
7. **Two rounds,** A then B. Agent (reversible; the owner may veto).

Each ADR in section 13 is written, with these answers, when its phase starts.

## 15. Sources

- Studies of 2026-12-21: paint, shapes, HUD, editor and windows. They were read-only and are summarised in this spec and in research 25. The critique of revision 1 was applied in this revision.
- VCL files (verified (local)):
  - `addons/VaultComponentsLib/Core/Paint.lua`, `Core/Style.lua` (resolver order `:7-18`, `NESTED` `:45`, `STATE_ORDER` `:27-38`);
  - `Core/Gradient.lua:706-716`, `Core/Region.lua:222-236`, `Core/Animate.lua:349-355`;
  - `Core/ButtonFace.lua`, `Core/Textures.lua`, `Core/Widget.lua`, `scripts/textures.ts`.
- VaultUI and Lightning Bug files (verified (local)): `addons/VaultUI/Core/Window.lua`, `Core/WindowKit.lua`, `Core/WindowKeys.lua`, `Core/DB.lua`, `Modules/Style.lua`; `addons/!LightningBug/Window.lua`.
- `bun run api` (verified (local)): `SetRotation`, `SetTexCoord`, `SetTexture`, `SetVertexOffset`, `GetRaidTargetIndex`, `UnitHealthPercent`, `SetStatusBarColor`, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`, `C_CurveUtil.EvaluateColorFromBoolean`, `C_UnitAuras.GetAuraDataByIndex`, `castBarID` in `UnitDocumentation.lua:849`.
- Blizzard source, pin 1.60.1 (verified (Blizzard source)):
  - `EncounterTimelineTrackView.lua:279-319`, `PetFrame.lua:27`, `SecureTemplates.lua`, `SecureStateDriver.lua`;
  - `Blizzard_UnitFrame/Mainline/TargetFrame.lua:68-71, 680-694`, `TargetFrame.xml:549`;
  - `Blizzard_EditMode/Shared/EditModeSystemTemplates.lua:335-343`, `Blizzard_EditMode/Shared/EditModeManager.lua:2036-2044`;
  - `Blizzard_CustomAuraButton.lua`, `Constants.lua:591-594`, `PaperDollFrame.lua:1746`.
- Orbit UI 3.33 (All Rights Reserved; read to learn only): research 24.
