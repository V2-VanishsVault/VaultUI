# The web look: build spec

VaultComponentsLib's (VCL's) Base style takes the look of the vanishs-vault web components at VCL's own sizes ([ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md)). This spec says exactly what to build, in which files, and how to check it.

- **Status:** ready to build, 2026-12-19. Contract 0.8 is amended in place: mark every addition "since contract 0.8".
- **Web sources** (read to learn; never copy code, ADR-0019): in `~/Developer/vanishs-vault/packages/`, `design-system/src/astryx/button.tsx`, `surface-gradient.ts`, `field-look.ts`, `select.tsx`, `card.tsx`, `toggle-group.tsx`, `v2-shape.stylex.ts`, `v2-shadow.stylex.ts`, `design-system/src/lib/button-ripple.ts`, `themes/src/astryx.ts` (switch), `tokens/src/semantic/*.json`.
- **Naming trap:** the web's (Astryx's) "accent" is azure, which is VCL's `$primary` and `$ring`. VCL's `$accent` is the purple shadcn highlight for menu and option hover. Nothing here renames either.

## 1. Scope

| In | Out (until built) |
| --- | --- |
| Button (all variants), IconButton, Input, Switch, Slider, Tabs and TabsTrigger, Select and SelectItem with the shared popup, Surface, Separator, ScrollArea, Text, the VaultUI window's chrome and title bar | Tooltip, Popover, Dialog, Toast, Checkbox, Badge (not in VCL yet); Lightning Bug's window (it does not use VCL); fonts (the owner kept Atkinson, ADR-0046's tokens unchanged); letter spacing (no WoW equivalent) |

## 2. Units and sizes

- One rem is 12 UI units (`V2.remUnits`), so **1 CSS px = 0.75 UI units**. Physical pixels are screen pixels; `PixelUtil.ConvertPixelsToUIForRegion` turns them into UI units for a region.
- **Heights stay VCL's** (the owner's answer): size tokens xs 22, sm 26, md 32, lg 38, xl 44. Button labels keep today's sizes (md `base`, 12 units; sm `sm`; lg `lg`), pinned by `tokens_spec.lua`.
- **Radii stay VCL's tokens**, which already match the web: sm 4, md 6, lg 8, xl 12 (the web's 6, 8, 10 and 14 px are 4.5, 6, 7.5 and 10.5 units). Buttons, fields, cards and the select list use `lg`; select rows and segmented tabs `md`; the window `xl`.
- **Frames** (the web's 2 px borders) are `borderWidth.DEFAULT = { units = 1.5 }`, snapped to whole physical pixels (section 4.2). The web's 1 px rings are `thin` (1 physical pixel). The web's 3 px field ring is the `field-ring` texture (2.25 units).
- **Inner radius** of a framed part: the largest `round-<r>` texture at or below `outer radius - frame width`. lg 8 gives `round-6`; xl 12 gives `round-10` (new); md 6 gives `round-4`; sm 4 gives `round-2`. A `full` radius gives a second pair of pill caps on the inner rectangle.

## 3. Tokens

### 3.1 How the new roles are made

All new colors are theme roles, built in `Core/Theme.lua` after the three contrast rules and the hover and pressed fills, for each mode. They are opaque `{ r, g, b, 1 }` tables (like the light-mode shadow presets), except `ripple` and the tone shadows. Each role is listed in a new `Theme.DERIVED` table in the order it is built, so specs can walk it. Two mixes:

- **`over(X, p)`**, the web's `color-mix(in oklch, X p%, transparent)` drawn on the page: the mode's `background` and `X` mixed in gamma-encoded sRGB, channel by channel, `bg + (X - bg) * p`. That is how a browser composites.
- **`oklch(A, B, p)`**, the web's `color-mix(in oklch, A p%, B)`: both colors to OKLCH, L and C mixed linearly with weight `p` on A, hue along the shorter arc; a color with chroma below 0.0001 (white, black, near-grays) takes the other color's hue. Back to sRGB with each channel clipped to 0..1 (as `Color.FromOKLCH` already clips). New helper `Color.MixOKLCH(r1, g1, b1, r2, g2, b2, p)` in `Core/Color.lua`, and `Color.MixSRGB` for `over`.

`F` below is the family in the role's slot (`primary` slot for primary, `secondary` for secondary, and so on); `F-25` is its step 25. `R` is the role's final color in this mode. `neutral` in the switch thumb is the fixed V2 family `neutral`, not the surface slot (the web hard-codes it).

### 3.2 Gradient tones

For each tone `T` in `primary`, `secondary`, `tertiary`, `success`, `info`, `warning`, `destructive`, with white amounts `(a, b, c)`: primary, tertiary, success, info (18, 48, 24); secondary, warning (16, 46, 22); destructive (16, 44, 20).

| Role | Value | Used for |
| --- | --- | --- |
| `T-edge` | `F-50` | the 2 px frame |
| `T-face` | `F-25` | the resting face's base (its 100% stop) |
| `T-face-shade` | `F-35` | the resting face's 58% stop; the hover face's base (100% stop) |
| `T-face-tone` | `R`: the role `T`, except warning, whose `R` is `F-40` in both modes (the web's `v2Colors.warning` is `var(--amber-40)`, not the warning role) | the resting face's 22% stop, the hover face's 48% stop, the tone shadow |
| `T-face-glow` | `oklch(R, white, 1 - a/100)` | the resting face's 0% stop |
| `T-face-hover-glow` | `oklch(R, white, 1 - b/100)` | the hover face's 0% stop |
| `T-face-hover-mid` | `oklch(R, white, 1 - c/100)` | the hover face's 20% stop |
| `T-face-foreground` | white when white reaches 4.5:1 on the label's backdrop, else black. Backdrop: `F-35` and `F-25` mixed in sRGB at 0.538 (the face at the label's centre, r = 0.806) | the label |

`T-face-tone` (`R`) is the resting face's 22% stop and the hover face's 48% stop. The tone shadow is the reference `"$T-face-tone/15"` (not a role). Default families, computed with `scripts/color.ts` (role `R` differs by mode, except warning's; the steps do not). Amended 2026-12-19 (session 18 review): the warning rows used the warning role (amber-55 dark, amber-45 light) and were too bright; they now use amber-40, as the web does:

| Tone (family) | Mode | `R` | edge | face | face-shade | face-glow | hover-glow | hover-mid |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| primary (azure) | dark | `#5292f7` | `#0b62ee` | `#052e6d` | `#0742a1` | `#72a7fa` | `#a5c8fe` | `#7cadfb` |
| primary (azure) | light | `#0957d5` | same | same | same | `#3e78df` | `#84abee` | `#4d83e3` |
| secondary (strawberry) | both | `#f20000` | `#f20000` | `#6c0000` | `#a20000` | `#fa5140` | `#ff9787` | `#fc6150` |
| tertiary (purple) | dark | `#9864ec` | `#681ce3` | `#310d6c` | `#47139b` | `#a982f2` | `#c7b1f9` | `#af8cf3` |
| tertiary (purple) | light | `#5d19cb` | same | same | same | `#7453d8` | `#a294ea` | `#7c61dc` |
| success (forest) | dark | `#41da78` | `#28d668` | `#136531` | `#1c9247` | `#71e291` | `#abedba` | `#7ee499` |
| success (forest) | light | `#25bf5d` | same | same | same | `#60cb7b` | `#a0dfac` | `#6ecf85` |
| info (sky) | dark | `#27b2f2` | `#0ea9f1` | `#065072` | `#0874a5` | `#60c1f5` | `#a0d8fa` | `#6ec5f6` |
| info (sky) | light | `#0d97d8` | same | same | same | `#52aae0` | `#96caed` | `#61b1e3` |
| warning (amber) | both | `#c29408` (amber-40) | `#f6bb0c` | `#755903` | `#a88006` | `#cca54b` | `#dec690` | `#d0ac5a` |
| destructive (crimson) | dark | `#ec505d` | `#e83240` | `#761921` | `#a2222d` | `#f37176` | `#fca2a3` | `#f5787c` |
| destructive (crimson) | light | `#e83240` | same | same | same | `#f15e5f` | `#fc9893` | `#f36766` |

`T-face-foreground` is white for every default family in both modes. On the bright hover faces of success, info and warning in dark mode, white falls below 4.5:1, as it does on the web; that is accepted (ADR-0057).

### 3.3 Tints, fields and washes

`bg` is the mode's `background`. Dark and light are the default families' values.

| Role | Dark | Light | Dark value | Light value |
| --- | --- | --- | --- | --- |
| `primary-tint` | `over(primary, .10)` | `over(primary, .10)` | `#1a212c` | `#e0e8f5` |
| `primary-tint-hover` | `over(primary, .20)` | `over(primary, .15)` | `#202d42` | `#d4e0f3` |
| `primary-tint-pressed` (ours) | `over(primary, .25)` | `over(primary, .20)` | `#24344e` | `#c8d8f1` |
| `primary-tint-border` | `over(primary, .45)` | `over(primary, .45)` | `#304d7b` | `#8cb0e8` |
| `primary-tint-foreground` | `primary`, moved by rule 1 until 4.5:1 on `primary-tint-pressed` | same | | |
| `secondary-tint`, `-hover`, `-pressed`, `-border`, `-foreground` | as primary, with `secondary` | | `#2a1213`, `#401011`, `#4c0f10`, `#780b0c` | `#f7dfdf`, `#f7d3d3`, `#f7c6c6`, `#f58888` |
| `tertiary-tint`, `-hover`, `-pressed`, `-border`, `-foreground` | as primary, with `tertiary` | | `#211c2b`, `#2e2440`, `#35284b`, `#4f3876` | `#e9e2f3`, `#e1d7f1`, `#d9cbef`, `#b294e4` |
| `ghost-hover` | `over(primary, .15)` | `over(primary, .10)` | `#1d2737` | `#e0e8f5` |
| `ghost-pressed` (ours) | `over(primary, .20)` | `over(primary, .15)` | `#202d42` | `#d4e0f3` |
| `field` | `over(input, .30)` | `bg` | `#102547` | `#f8f8f8` |
| `field-hover` | `over(input, .50)` | `muted` | `#0e3168` | `#eaeaeb` |
| `field-pressed` (ours) | `over(input, .60)`, stepped back by .02 toward `.30` until `foreground` reads 4.5:1 on it (gold and turquoise need it) | one step darker than `muted` in its family (`neutral-85`), or `foreground` at .06 over `muted` when that step is missing or fails 4.5:1 | `#0c3679` | `#ddddde` |
| `primary-muted`, `-hover`, `-pressed` | `over(primary, .18)`, `.24`, `.30` (the web's `--color-accent-muted` is the accent at 18%) | same | `#1f2b3e`, `#23324b`, `#273a59` | `#cddbf2`, `#bfd1f0`, `#b0c8ee` |
| `field-disabled` | `over(input, .80)` | `over(input, .50)` | `#0a429a` | `#ccddfa` |
| `field-ring` | `over(ring, .50)` | `over(ring, .50)` | `#335386` | `#82adf3` |
| `outline-border` | `input` | `border` | `#074dbb` | `#ddddde` |
| `destructive-field-border` | `over(destructive, .50)` | `destructive` | `#803239` | `#e83240` |
| `destructive-ring` | `over(destructive, .40)` | `over(destructive, .20)` | `#6a2c32` | `#f5d0d3` |
| `popover-ring` | `popover` and `foreground` mixed in sRGB at .10 | same | `#353536` | `#e8e8e8` |
| `hover-wash` | `over(foreground, .05)` | same | `#1f1f20` | `#ededed` |
| `press-wash` | `over(foreground, .10)` | same | `#29292a` | `#e1e1e1` |
| `ripple` | `"white/36"` | `"white/50"` | | |

Every `*-foreground` above pairs with its fill in every state (the CLAUDE.md rule). Tinted buttons use `R-tint-foreground`; outline-neutral and fields use `foreground`; ghost uses `foreground` at rest and `primary-tint-foreground` on hover and pressed.

### 3.4 Switch

`F` is the primary slot's family.

| Role | Dark | Light | Dark value | Light value |
| --- | --- | --- | --- | --- |
| `switch-well` | `oklch(F-30, F-15, .58)` | `oklch(F-35, F-15, .52)` | `#032b65` | `#022f6d` |
| `switch-well-border` | `oklch(F-40, F-25, .55)` | `oklch(F-45, F-30, .48)` | `#063f97` | `#0747ac` |
| `switch-well-on` | `oklch(F-40, F-20, .60)` | `oklch(F-45, F-25, .55)` | `#043c90` | `#0644a5` |
| `switch-well-on-border` | `oklch(F-45, F-35, .60)` | `oklch(F-50, F-40, .55)` | `#084fc0` | `#0958d7` |
| `switch-thumb-border` | `neutral-55` | `neutral-60` | `#8a8a90` | `#98989d` |
| `switch-thumb-dark` | `neutral-65` | `neutral-70` | `#a5a5aa` | `#b3b3b7` |
| `switch-thumb` | `neutral-80` | same | `#cfcfd1` | same |
| `switch-thumb-light` | `neutral-85` | `neutral-90` | `#ddddde` | `#eaeaeb` |
| `switch-thumb-sheen` | `neutral-85` | same | `#ddddde` | same |
| `switch-thumb-bevel-light` | `neutral-90` | same | `#eaeaeb` | same |
| `switch-thumb-bevel-shade` | `neutral-45` | `neutral-50` | `#6f6f75` | `#7c7c83` |

The well roles match the survey's measured web colors, which checks the mix formulas. The thumb roles do not: changed 2026-12-19 by [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md), we leave the web's white thumb here. The thumb is spun aluminium, every role a plain V2 neutral step with no mix toward white: a mid-light face (base 65 or 70, rings 80, reading as about step 70 to 75), a lit rim at 90 (OKLCH L 0.937, clearly above the rings but not white), a sheen at 85 below the rim, a shaded rim at 45 or 50 (a darker tone of the metal, not black) and a frame darker than the face so the lit rim inside it shows. Light mode is a step lighter. The web values were `#f1f1f2` (frame, `oklch(white, neutral-80, .72)`), `#cfcfd1` (base), `#eaeaeb` (body) and `#f8f8f8` (light) in both modes.

Added 2026-12-19 by [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md), for the icon switch (vanishs-vault's mode toggle, whose well is strawberry, V2's secondary). `S` is the secondary slot's family. The wells are OKLCH mixes like the table above, the same in both modes; the well icons are sRGB mixes (alpha over the well). All are opaque.

| Role | Value |
| --- | --- |
| `switch-well-secondary` | `oklch(S-45, S-25, .55)` |
| `switch-well-secondary-border` | `oklch(S-50, S-40, .55)` |
| `switch-well-secondary-on` | `oklch(S-40, S-20, .60)` |
| `switch-well-secondary-on-border` | `oklch(S-45, S-35, .60)` |
| `switch-well-icon`, `switch-well-icon-on` | `neutral-95` at 58% premixed over `switch-well`, `switch-well-on` |
| `switch-well-icon-secondary`, `-on` | `neutral-95` at 58% premixed over the secondary wells |
| `switch-icon-thumb` | `neutral-90` (the dome) |
| `switch-icon-thumb-border` | `oklch(white, oklch(neutral-90, black, .92), .72)` |
| `switch-thumb-icon` | `neutral-35`, 3:1 or more on the dome |

The web draws the well icon at 58% opacity; we premix it so crossing strokes do not show darker spots.

### 3.5 Non-color tokens (`Core/Tokens.lua`)

- `borderWidth = { none = 0, hairline = 1, thin = 1, DEFAULT = { units = 1.5 }, thick = { units = 2.25 } }`. A number is physical pixels (as today); a table is UI units snapped by the painter (section 4.2). `hairline` is new and equals `thin`; `thick` changes meaning (it was 2 px).
- No new radius, space, size or duration tokens. Durations used: `fast` (0.12 s), `emphasis` (0.32 s).
- `tokens_spec.lua` keeps pinning label sizes and gains the borderWidth table.

## 4. Painter and motion (`Core/Paint.lua`, `Core/Animate.lua`)

### 4.1 Draw order

Bottom to top within a box: shadow `BACKGROUND -8`; frame (outer fill) `-7`; fill (inner fill) `-6`; gradient canvas `-5` up to `0` (was `-6`); layers `BACKGROUND 1+`; square border `BORDER`; ring `OVERLAY`.

### 4.2 `Paint.FrameWidth(region, tokens, token)`

Returns the width in UI units. A number token value: `PixelUtil.ConvertPixelsToUIForRegion(px, region)` as today. A `{ units = n }` value: `ppu = 1 / ConvertPixelsToUIForRegion(1, region)`; `px = max(1, floor(n * ppu + 0.5))`; return `ConvertPixelsToUIForRegion(px, region)`. Without PixelUtil (stubs), return `n`. Used by frames, square borders, rings and Separator. `Core/Widget.lua` registers `UI_SCALE_CHANGED` and `DISPLAY_SIZE_CHANGED` once and calls `Widget.ScheduleRestyleAll()`, so snapped widths follow a scale change.

### 4.3 `frame` part field

`frame = { width = <borderWidth token>, color = <color ref | false> }`.

- The box's `fill` texture (all points) shows `frame.color` under the outer mask. `color = false` hides it (used by the hover face and ripple frames, which need only the inner geometry).
- A new `inner` texture, inset by `w = FrameWidth(...)` on every side, shows the part's `bg` (or its gradient, section 4.1) under the **inner mask**: a second MaskTexture anchored to the same inset rectangle with the inner radius texture (section 2), or a second pill-cap pair placed by the sizer on the inset rectangle.
- Layers take the inner mask. Each layer may set `area = "outer"` (default: anchored to the frame, as the web's faces at `inset: -border-width`) or `"inner"` (anchored to the inset rectangle: the switch thumb and well).
- The square `border` edges are hidden while `frame` is set. A part with `frame` and no radius gets the same two fills without masks.
- Without `frame`, painting is exactly as today.

### 4.4 `brightness` part field

A number, default 1. The painter multiplies the RGB of every color it sets for the part (frame, inner fill, gradient stops, layer vertex colors) by it; `Paint.ApplyText` does the same for a text part's color. Skip-unchanged checks include it.

### 4.5 Textured rings

`ring = { texture = "focus-ring" | "field-ring", color, offset = <UI units> }`. One texture at `OVERLAY`, nine-sliced with the manifest's `slice`, anchored outside the part by `offset + stroke` (the manifest's new `stroke` field), not masked. Without `texture`, rings are the four square edges as today.

### 4.6 `Paint.ClipTo(box, texture, which)` (internal)

Adds the box's inner (default) or outer mask to a texture the caller owns, through `ns.Textures.SwapMask`. Used by the ripple.

### 4.7 `VCL.Animate` `hold` field

`hold = <seconds | true>` (true means 3600): the group's last animation gets `SetEndDelay(hold)`, so its end state stays until `Stop`. Under reduced motion the hold has nothing to hold (scale is skipped). Contract text in the `VCL.AnimateSpec` class.

## 5. Components

Recipes are written as part tables. `w` is the frame width; `$T` a tone. Every part not named keeps today's recipe.

### 5.1 Button

**Frames** (all our own, levels relative to the button): root (box: shadow, frame, face, ring) at `n`; `hoverFace` container at `n+1` with its box frame inside it; `ripple` frame at `n+2`; `content` frame at `n+3`, which now holds the label (and IconButton's icon). Shared code lives in a new internal `Core/ButtonFace.lua` (`ns.ButtonFace.Attach(button, state)`, `ns.ButtonFace.Apply(button, resolved)`, `ns.ButtonFace.SetHover(button, on, instant)`, `ns.ButtonFace.Press(button, down)`), listed in the `.toc` after `Core/Popup.lua`.

**Base:** `root = { radius = "lg", mask = true, height = "md", paddingX = "4", pressScale = 0.98, focusRing }`, where `focused = { root = { ring = { texture = "focus-ring", color = "$ring", offset = 2.25 } } }`; `disabled = { root = { opacity = "disabled" } }`; label sizes as today. Sizes: `xs` (new: height xs, paddingX "2", label sm), `sm`, `md`, `lg`, `xl` (new: height xl, paddingX "6", label base).

**Gradient variants** (`default` = primary, `secondary`, `tertiary`, `success`, `info`, `warning`, `destructive`):

```lua
root = {
    frame = { width = "DEFAULT", color = "$T-edge" },
    bg = "$T-face",
    fg = "$T-face-foreground",
    shadow = { offsetY = 1, blur = 2, color = "$T-face-tone/15" },
    layers = {
        { texture = "face-c", color = "$T-face-shade" },
        { texture = "face-b", color = "$T-face-tone" },
        { texture = "face-a", color = "$T-face-glow" },
    },
},
hoverFace = {
    -- no radius or mask: Core/ButtonFace.lua paints it with the root's (the web's
    -- `border-radius: inherit`), so a host `radius` prop reshapes it too
    frame = { width = "DEFAULT", color = false },
    bg = "$T-face-shade",
    layers = {
        { texture = "face-hover-c", color = "$T-face-tone" },
        { texture = "face-hover-b", color = "$T-face-hover-mid" },
        { texture = "face-hover-a", color = "$T-face-hover-glow" },
    },
},
ripple = { color = "$ripple" },
-- pressed state for these variants:
pressed = { root = { brightness = 0.9 }, hoverFace = { brightness = 0.9 }, label = { brightness = 0.9 } },
```

Hover changes no fill: the hover face fades in (section 6). Layers blend BLEND (kind `fill`). A host or parts shadow preset (`shadow = "floating"`) replaces the tone shadow whole (`Core/Style.lua`: a shadow preset string replaces the table, since the 2026-12-19 review). A `border` host prop sets the frame's width and color (`Paint.ApplyBox` maps a framed part's `border` onto its frame).

**Other variants:**

| VCL variant | Web variant | Rest | Hover | Pressed |
| --- | --- | --- | --- | --- |
| `outline` (changed) and `outline-primary` | outline, outline-primary | frame `$primary-tint-border`, bg `$primary-tint`, fg `$primary-tint-foreground` | bg `$primary-tint-hover` | bg `$primary-tint-pressed` |
| `outline-secondary`, `outline-tertiary` | same | as above with `secondary` or `tertiary` | | |
| `outline-neutral`, and `neutral` (alias, ADR-0039) | outline-neutral | frame `$outline-border`, bg `$field`, fg `$foreground` | bg `$field-hover` | bg `$field-pressed` |
| `ghost` | ghost | no frame, bg transparent (no fill textures shown), fg `$foreground` | bg `$ghost-hover`, fg `$primary-tint-foreground` | bg `$ghost-pressed`, same fg |
| `link` | link | no frame, transparent, fg `$primary-tint-foreground`; `underline = { color = "$primary-tint-foreground", thickness = "thin", offset = 3 }` shown on hover and pressed | underline shows | as hover |

**Where the link differs from the web (the owner kept it, 2026-12-19, [ADR-0059](../decisions/ADR-0059-link-buttons-use-a-readable-tint-of-the-primary.md)):** the web writes links in its accent (our `$primary`). Plain `$primary` falls below 4.5:1 on the light page for 13 of the 30 families (gold 1.64, turquoise 1.52, amber 2.06) and on the dark page for royal, violet and purple (about 4.1), so the build uses `$primary-tint-foreground` (the primary moved by rule 1 until 4.5:1 on its pressed tint). For V2's default azure the two are close (dark `#6ca2f8` against `#5292f7`). `theme_spec` checks that it reads 4.5:1 on `$background` and `$card` for every family in both modes.

None of these has a hover face, ripple or brightness; all keep `pressScale`. Tinted, neutral and ghost fills are opaque (section 3.3). The link underline is a texture on the content frame, the label's string width long, `offset` units below the label's baseline box; with a secret label it is not drawn.

**Scale:** on press (not disabled) `ButtonFace.Press(button, true)` plays `VCL.Animate.Scale(button, 1, 0.98, { duration = "fast", smoothing = "OUT", hold = true, key = "press" })`; on release or leave, `Stop(button, "press")` then `Scale(button, 0.98, 1, { duration = "fast", key = "release" })`. Origin: centre.

### 5.2 IconButton

Builds from Button's recipe as today (copied variants, states and compounds), so it gets every new variant, the faces, ripple and scale through `Core/ButtonFace.lua`. Square, radius `lg`, icon sizes as today. Its icon sits on the content frame and takes the label's `brightness`.

### 5.3 Input

```lua
root = { frame = { width = "DEFAULT", color = "$input" }, bg = "$field", radius = "lg", mask = true, height = "md", paddingX = "3" },
-- no hover change
focused = { root = { frame = { color = "$ring" }, ring = { texture = "field-ring", color = "$field-ring", offset = 0 } } },
-- the web's fieldBox.invalid always sets its 3 px destructive ring, focused or not
invalid = { root = { frame = { color = "$destructive-field-border" }, ring = { texture = "field-ring", color = "$destructive-ring", offset = 0 } } },
["focused+invalid"] = { root = { frame = { color = "$destructive-field-border" }, ring = { texture = "field-ring", color = "$destructive-ring", offset = 0 } } },
disabled = { root = { bg = "$field-disabled", opacity = "disabled" } },
```

Text `$foreground`, placeholder `$muted-foreground`, sizes as today. The EditBox's text insets move in by `w`.

### 5.4 Switch

- Geometry: track width `floor(height * 1.8)` (md 36 x 20, sm 28 x 16, as today). Thumb diameter `floor(height * 0.87 + 0.5)` (md 17, sm 14), centred vertically; off at `x = (height - d) / 2`, on at `width - d - (height - d) / 2`.
- Track: `{ radius = "full", mask = true, frame = { width = "DEFAULT", color = "$switch-well-border" }, bg = "$switch-well", layers = { { texture = "well-shade", area = "inner" } } }`; `checked`: frame `$switch-well-on-border`, bg `$switch-well-on`. No hover or pressed fill changes (the web has none).
- Thumb (changed 2026-12-19 by [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md): spun aluminium instead of the web's silver dome): `{ radius = "full", mask = true, frame = { width = "DEFAULT", color = "$switch-thumb-border" }, bg = "$switch-thumb-dark", shadow = { offsetY = 1, blur = 2, color = "black/32" }, layers = { { texture = "thumb-brushed", color = "$switch-thumb", area = "inner" }, { texture = "thumb-sheen", color = "$switch-thumb-sheen", area = "inner" }, { texture = "thumb-bevel-light", color = "$switch-thumb-bevel-light", blend = "BLEND", area = "inner" }, { texture = "thumb-bevel-shade", color = "$switch-thumb-bevel-shade", area = "inner" } } }`: the machined rings, the sheen's two wedges on the light's diagonal (top left to bottom right), a lit rim at the top left and a shaded rim at the bottom right. The thumb does not change color when checked.
- Focused: ring `focus-ring` on the track, offset 2.25. Disabled: root opacity.
- Motion: on a player's toggle the thumb slides between its two points over `fast` with `IN_OUT` (a Translation via `VCL.Animate.Slide`, then the final `SetPoint` in `onFinished`); `SetChecked` and reduced motion jump.
- **Icon switch** (added 2026-12-19 by [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md), after vanishs-vault's mode toggle; read to learn the design, no code copied):
  - Props: `onIcon`, `offIcon` (icon names, `false` or nil for none), `tone = "primary" | "secondary"` (the secondary tone uses the `switch-well-secondary` roles, with or without icons), size `lg` (a 21-unit well, the web's 1.75 rem at 12 units a rem; without icons 37 x 21 with an 18-unit thumb).
  - With an icon set: the well is `2 * height` wide (lg 42 x 21); the thumb is the `iconThumb` part, a dome `height + 2` across (lg 23), flush with the left end when off (x 0) and the right end when on (x 19 at lg), overhanging the well by 1 unit above and below. The dome: `$switch-icon-thumb` inside a `$switch-icon-thumb-border` rim, a soft centre glow and a top gloss in white (BLEND, about 35% and 60%), and the existing drop shadow. The web's radial gradients are approximated by these layers.
  - Icons: `thumbIcon` (in `$switch-thumb-icon`) carries the icon of the current state (checked: `onIcon`) as a child of the thumb, centred, so it rides the Translation; `wellIcon` (in the well-icon role for the tone and state) shows the other icon at the empty end, `height * 3/14` in from the edge. Icon size 9 at `sm`, 11 at `md`, 12 at `lg`. Frame levels: well icon +1, thumb +2, thumb icon +3. An unknown icon name is reported once and not drawn. The icon frames are created only when icons are first used.
  - The icons `sun` (two rings and a centre line that read as a filled disc, plus 8 rays; 29 lines) and `moon` (one closed crescent; 19 lines) are line strokes on the 24-unit grid (`Core/Icons.lua`).
  - A host's `parts.thumb` does not reach the dome; override `iconThumb`.

### 5.5 Slider

`track = { bg = "$track", radius = "full", mask = true, height = 4 }` (ADR-0043's role stays here); `range = { bg = "$primary" }`; `thumb = { bg = "$primary", radius = "full", mask = true, height = 15 }`, hover `$primary-hover`, pressed `$primary-pressed`, focused ring `focus-ring` offset 2.25. The `thumbCenter` part is removed from Base (a style that sets it still gets it drawn).

### 5.6 Tabs and TabsTrigger

- **Segmented** (the web's ToggleGroup): Tabs root `{ frame = { width = "DEFAULT", color = "$border" }, bg = "$background", radius = "md", mask = true, inset = "0", gap = "0" }`; triggers sit inside the inner rectangle. TabsTrigger `{ radius = "sm", mask = true, bg = "transparent", fg = "$foreground" }` (the toggle group writes its items in text-primary at rest and when pressed), hover bg `$hover-wash`, pressed bg `$press-wash`, selected bg `$primary-muted` fg `$foreground` (the web's `accent-muted`: the accent at 18%, not the 10% tint), selected+hover `$primary-muted-hover`, selected+pressed `$primary-muted-pressed`. Amended 2026-12-19 (session 18 review): this read `$primary-tint` with `$primary-tint-foreground` text and `$muted-foreground` at rest.
- **Nav** (the web's underline TabList, turned on its side for vertical lists): trigger rest transparent, fg `$muted-foreground`; hover bg `$hover-wash`, fg `$foreground`; pressed `$press-wash`; selected fg `$foreground`, label `font = "sansBold"`, and a new `indicator` part `{ color = "$primary", thickness = "DEFAULT" }`: a bar on the leading edge (vertical: left edge, inset 6 units top and bottom; horizontal: bottom edge, inset by `paddingX`). The `$accent` fills on nav triggers are removed.

### 5.7 Select, SelectItem and the popup

- **Trigger:** the field look: `root = { frame = { width = "DEFAULT", color = "$input" }, bg = "$field", fg = "$foreground", radius = "lg", mask = true, height = "md", paddingX = "3" }`; no hover change; `open` = Input's focused look (frame `$ring`, `field-ring` in `$field-ring`); `disabled` bg `$field-disabled` and opacity. Icon `$muted-foreground`, `$foreground` while open.
- **Popup** (part `popup`): `{ bg = "$popover", frame = { width = "thin", color = "$popover-ring" }, radius = "lg", mask = true, shadow = "surface", inset = "1" }`. The popup takes the Select's effective scale before its box is painted and its separators measured, so `Paint.FrameWidth` snaps them at the final scale (amended 2026-12-19).
- **SelectItem:** `{ radius = "md", mask = true, bg = "transparent", fg = "$popover-foreground", height = "sm", paddingX = "2" }`; hover bg `$accent` fg `$accent-foreground` (purple, unchanged); pressed `$accent-pressed`; the check indicator `$muted-foreground`. Row labels use `sans` (the web's weight 400).

### 5.8 Surface

| Variant | Recipe |
| --- | --- |
| `card` | bg `$card`, frame DEFAULT `$border`, radius `lg`, mask |
| `muted` | bg `$muted`, no frame |
| `popover` | bg `$popover`, frame `thin` `$popover-ring`, shadow `surface` |
| `inset` | bg `$background`, frame DEFAULT `$border` |
| `window` | bg `$background`, frame DEFAULT `$border`, radius `xl`, shadow `floating` |

`Kit.Swatch` (a card) gains the frame; that is intended.

### 5.9 Separator, ScrollArea, Text

- Separator: `thickness = "DEFAULT"` (1.5 units, snapped), color `$border`. `Components/Separator.lua` measures thickness with `Paint.FrameWidth`.
- ScrollArea: unchanged. Text: unchanged by the web look; since [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md) it has a `heading` variant and gradient text (not a web feature: the owner's heading look).

### 5.10 The VaultUI window

- The window is a `window` Surface: rounded `xl` corners with a 1.5-unit `$border` frame. Its title separator and nav separator take the new Separator thickness.
- **Title bar** (ADR-0057, replacing ADR-0040's arrows): remove "Previous accent" and "Next accent". The accent swatch becomes `Kit.SwatchButton(titleBar, "$primary", 20)`: our own Button frame holding a `Kit.Swatch` that fills it; `OnEnter` shows `GameTooltip` "Change colors" (anchored `ANCHOR_BOTTOM`), `OnLeave` hides it; a click runs `Window.ShowPage("appearance")` through the window guard; the swatch's frame color is `$ring` while hovered. It sits `12` units left of the mode Tabs, two levels above the title bar. `Window.ThemeBar()` returns `{ swatch, mode }`. `readThemeBar` no longer disables arrows. Since [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md) the mode Tabs are the icon Switch (section 5.4) and the swatch sits 12 units left of it; the title band and its text are in the accent's family (ADR-0064, section 4).
- `Kit.StepFamily` is removed (no callers). Locale: remove "Previous accent" and "Next accent"; add "Change colors".
- Pages that used `variant = "outline"` for a neutral action (`Pages/Gradients.lua`, `Pages/Motion.lua`, the Components page's samples) move to `"outline-neutral"`. The Components page's Button section lists every variant in the order of the table in section 5.1 plus the gradient tones, in both sizes, with `forceStates` rows for hover and pressed. The Appearance page's sample variant list gains the new variants.

## 6. Animation specs

| Effect | Kind | Duration | Smoothing | Reduced motion |
| --- | --- | --- | --- | --- |
| Hover face in and out | `Fade` on the `hoverFace` container, from its current alpha to 1 or 0 | `emphasis` (0.32 s) | `IN_OUT` (CSS `ease`) | alpha set at once |
| Press dim | `brightness` 0.9 in the `pressed` state | instant (CSS 120 ms filter transition dropped) | | same |
| Press scale | `Scale` 1 to 0.98, `hold = true`; release 0.98 to 1 | `fast` (0.12 s) each | `OUT` | skipped |
| Ripple | one Group on a ripple texture: `scale` 0.001 to 1 and `fade` 0.58 to 0 together | 0.62 s | `OUT` | none drawn |
| Switch thumb | `Slide` between the two points | `fast` | `IN_OUT` | jump |

**Ripple details:** two textures per button (`round-full`, vertex color `$ripple`, `BLEND`), used in turn, on the ripple frame at `ARTWORK`, clipped with `Paint.ClipTo` to that frame's inner mask. Size `2.45 * max(width, height)`. Centre: `GetCursorPosition()` divided by `button:GetEffectiveScale()`, minus the button's left and bottom; if any of these is secret, unknown or outside the button, the centre. Only gradient variants, only a left-button press on an enabled button. `forceStates` never plays a ripple.

**Hover face and `forceStates`:** a forced hover sets the container's alpha to 1 with no animation; a disabled button fades it out.

## 7. Textures

All TGA, 32-bit BGRA, as `scripts/textures.ts` writes them; white RGB with the shape in alpha; supersampled 4 x 4; `lsm = {}`; target `core` (VaultComponentsLib). Coordinates: `u, v` in 0..1 over the texture, `v` down. Bytes = 18 + 4 x w x h.

| Name | Size | Kind | Slice | Alpha | Bytes |
| --- | --- | --- | --- | --- | --- |
| `face-a` | 64 x 32 | fill | | `r = hypot((u - .5) / .90, (v - 1.08) / .72)`; `clamp(1 - r / .22)` | 8,210 |
| `face-b` | 32 x 16 | fill | | same `r`; `clamp((.58 - r) / .36)` | 2,066 |
| `face-c` | 32 x 16 | fill | | same `r`; `clamp((1 - r) / .42)` | 2,066 |
| `face-hover-a` | 64 x 32 | fill | | `r = hypot((u - .5) / .94, (v - 1.08) / .78)`; `clamp(1 - r / .20)` | 8,210 |
| `face-hover-b` | 32 x 16 | fill | | same `r`; `clamp((.48 - r) / .28)` | 2,066 |
| `face-hover-c` | 32 x 16 | fill | | same `r`; `clamp((1 - r) / .52)` | 2,066 |
| `thumb-brushed` | 64 x 64 | fill | | `r = hypot(u - .5, v - .5) / .5`, `off` the angle off the top-left to bottom-right diagonal; `rings(r) = clamp(.5 x fine(r) + .5 x broad(r))`, 1D value noise with 11 and 4 cells along the radius; `(.25 + .6 x rings(r)) x (.6 + .4 x cos(off)^2)` | 16,402 |
| `thumb-sheen` | 32 x 32 | fill | | same `r` and `off`; `.85 x abs(cos(off))^8 x (.4 + .6 x smoothstep(.05, .7, r)) x (.8 + .2 x rings(r))` | 4,114 |
| `thumb-bevel-light` | 32 x 32 | highlight | | a rim 2.75 texels deep inside the inscribed circle (solid past it): `.85 x t^1.3 x smoothstep(0, .85, facing)`, `facing` toward the top left | 4,114 |
| `thumb-bevel-shade` | 32 x 32 | shade | | the same rim facing the bottom right, peak .9 | 4,114 |
| `well-shade` | 32 x 16 | shade | | inside a pill of 28 x 14.4 (the web track's padding box, mapped onto the texture): `1 - (1 - .42 * s(2, 2.5)) * (1 - .28 * s(1, 1))`, where `s(dy, sigma)` is 1 minus the pill's coverage shifted down `dy` px and Gaussian-blurred by `sigma` px, sampled at the point; 0 outside the pill | 2,066 |
| `focus-ring` | 32 x 32 | fill | 12 | coverage of a rounded rectangle of radius 12 minus the one inset 1.5 with radius 10.5; manifest `stroke = 1.5` | 4,114 |
| `field-ring` | 32 x 32 | fill | 10 | radius 10 minus inset 2.25 with radius 7.75; manifest `stroke = 2.25` | 4,114 |
| `round-10` | 32 x 32 | mask | 10 | add 10 to `ROUND_RADII` | 4,114 |
| Ripple | | | | reuses `round-full` | 0 |

`clamp` is to 0..1. The face ramps stretch over the whole button: the web's ellipse is sized in percent of the box, so stretching is exact. Faces get the larger size only for the `-a` glows, which sit in the bottom 8% of the face.

**Budget math** (as built for ADR-0057; since [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md) the three old thumb textures, 12,342 bytes, are replaced by the four above, 28,744 bytes: 47 files, 320,910 bytes, 6,770 spare. `scripts/textures.test.ts` is the one place the exact total and count are pinned): today 33 files, 253,074 bytes. New: 2 x 8,210 + 4 x 2,066 + 3 x 4,114 + 2,066 + 3 x 4,114 = 51,434. Total 304,508. New budget `TARGETS.core.budget = 320 * 1024` (327,680; ADR-0057 amends ADR-0048), leaving 23,172. `textures.test.ts` expects 327,680 and the new names. The manifest gains an optional `stroke` field; its header comment says so. VaultUI Media is unchanged.

## 8. What is approximated, and how

| Web | Here |
| --- | --- |
| Translucent fills and borders (`color-mix(..., transparent)`) | Opaque roles mixed over `background` (section 3.1); slightly off on cards |
| `brightness(0.9)` with a 120 ms transition | `brightness` 0.9, instant |
| Box-shadow blur and spread, two shadows per element | One soft-shadow per part (the existing painter) |
| Switch well's three inset shadows | `well-shade`: the two dark ones; the 6% white bottom line is dropped |
| Thumb's inset top highlight and second drop shadow | Dropped. Since ADR-0062 the thumb is not the web's: spun aluminium with its own lit and shaded rims |
| Focus outline following any radius | Two nine-sliced outline textures; segmented tabs (radius 6) and switches use `focus-ring` (radius 12) |
| Ripple's hard circle | `round-full` stretched: a soft edge at large sizes |
| Text underline | A 1-pixel texture under the label |
| Segmented items' square inner edges | Each item rounds all four corners (`sm`); only the selected item shows it |
| Font weight 500 or 600 | `sans`; nav selection uses `sansBold` |
| Hover only on devices with hover, `cursor` styles | Always hover; no cursor change |
| Backdrop blur (hero buttons, dialogs) | Not possible; hero emphasis not built |

## 9. Build units

Units own disjoint files. A unit that needs a file another owns asks the lead. Each unit runs `bun run check` (or at least its AddOn's Lua tests and lint) before it reports. Paths are under `addons/VaultComponentsLib/` unless they say otherwise.

| Unit | Owns | Does | Needs |
| --- | --- | --- | --- |
| W1 Textures | `scripts/textures.ts`, `scripts/textures.test.ts`, `Media/Textures/**` (generated) | Section 7: the 12 new textures, `round-10`, the `stroke` manifest field, the 320 KiB budget; `bun run textures:build` | none |
| W2 Theme | `Core/Theme.lua`, `Core/Tokens.lua`, `Core/Color.lua`, `tests/VaultComponentsLib/theme_spec.lua`, `tokens_spec.lua` | Section 3: `Color.MixOKLCH`, `Color.MixSRGB`, `Theme.DERIVED` and every role in both modes and for custom families, the borderWidth table | none |
| W3 Painter | `Core/Paint.lua`, `Core/Animate.lua`, `Core/Widget.lua`, `Core/Textures.lua`, `contracts/VaultComponentsLib.lua`, `tests/VaultComponentsLib/paint_spec.lua`, `animate_spec.lua`, `widget_spec.lua`, `textures_spec.lua`, `contract08_spec.lua`, `tests/stubs/**` | Sections 4 and the shared contract text: `FrameWidth`, `frame`, `area`, inner masks, `brightness`, textured rings, `ClipTo`, draw order, `hold`, scale-change restyle, `Textures` helpers for "largest round at or below" and `stroke`; the contract's token, part-field, texture and Animate entries for the whole spec | W1, W2 (can start on stubs) |
| W4 Buttons | `Core/ButtonFace.lua` (new), `VaultComponentsLib.toc`, `Components/Button.lua`, `Components/IconButton.lua`, `Styles/Base/Button.lua`, `Styles/Base/IconButton.lua`, `contracts/Components/Button.lua`, `contracts/Components/IconButton.lua`, `tests/VaultComponentsLib/button_spec.lua`, `iconbutton_spec.lua`, `buttonface_spec.lua` (new) | Sections 5.1, 5.2 and 6 for buttons | W1 to W3 |
| W5 Fields | `Components/Input.lua`, `Components/Select.lua`, `Core/Popup.lua`, `Styles/Base/Input.lua`, `Styles/Base/Select.lua`, `contracts/Components/Input.lua`, `contracts/Components/Select.lua`, `tests/VaultComponentsLib/input_spec.lua`, `select_spec.lua` | Sections 5.3 and 5.7 | W2, W3 |
| W6 Switch and Slider | `Components/Switch.lua`, `Components/Slider.lua`, `Styles/Base/Switch.lua`, `Styles/Base/Slider.lua`, `contracts/Components/Switch.lua`, `contracts/Components/Slider.lua`, `tests/VaultComponentsLib/switch_spec.lua`, `slider_spec.lua` | Sections 5.4, 5.5 and the thumb slide | W1 to W3 |
| W7 Surfaces and lists | `Components/Surface.lua`, `Components/Tabs.lua`, `Components/Separator.lua`, `Styles/Base/Surface.lua`, `Tabs.lua`, `Separator.lua`, `ScrollArea.lua`, `Text.lua`, `contracts/Components/Surface.lua`, `Tabs.lua`, `Separator.lua`, `tests/VaultComponentsLib/surface_spec.lua`, `tabs_spec.lua`, `separator_spec.lua` | Sections 5.6, 5.8, 5.9 | W2, W3 |
| W8 VaultUI | `addons/VaultUI/Core/Window.lua`, `Core/WindowKit.lua`, `Core/Locale.lua`, `Pages/Components.lua`, `Pages/Appearance.lua`, `Pages/Gradients.lua`, `Pages/Motion.lua`, `Pages/Testing.lua`, `tests/VaultUI/window_spec.lua`, `tests/VaultUI/pages/components_spec.lua`, `appearance_spec.lua`, `testing_spec.lua` | Section 5.10 and the probes in section 10.1 | W4 for variant names (the title bar can start at once); the probes need W3 and W4 |
| W9 Docs | `docs/agents/in-game-smoke.md`, `docs/WORKLOG.md`, `docs/plan/PLAN.md`, `docs/plan/vaultui-window.md`, `docs/plan/select-and-swatch-picker.md` (a status line under section 10 and a section 14 entry), `docs/glossary.md`, `addons/VaultComponentsLib/CLAUDE.md`, `addons/VaultComponentsLib/README.md`, `addons/VaultUI/CLAUDE.md`, `addons/VaultUI/README.md` | Section 10's checklist; the texture budget line (now 46 files, 304,508 of 327,680 bytes), the Paint header and component rows; the `Kit.StepFamily` row; glossary rows for `color-mix`, `brightness()` and `box-shadow inset` | W1 to W8 |
| W10 Previews | `/private/tmp/claude-501/s/896555644484/scratchpad/restyle/` only (the repository has no previews folder) | Section 11 | W1, W2 |

Stubs: W3 adds what the others need (`SetEndDelay`, `GetCursorPosition`, `UI_SCALE_CHANGED`, a second mask per frame); others report gaps to the lead.

### 9.1 Specs each unit writes

- **W1:** each new name exists with the size, kind and slice above; alpha checks at sample points (`face-a` about .49 at `u .5, v 1` (r = .111), 0 at the top centre; `face-c` 1 where r ≤ .58; `thumb-dome` .95 near `(.5, .28)`, replaced since ADR-0062 by ring, sheen and rim checks in `scripts/textures.test.ts`: the rings' mean second difference along the radius at most 9 and their range above 40); `focus-ring` alpha 0 at its centre and 1 on its stroke; the budget test (327,680); `stroke` in the manifest.
- **W2:** every `Theme.DERIVED` role exists in both modes as an opaque table; the default values in sections 3.2 to 3.4 to within 1/255; a custom family in `primary` changes `primary-edge` and `switch-well`; `T-face-foreground` reaches 4.5:1 on its backdrop; `MixOKLCH` with white keeps the other color's hue; borderWidth values.
- **W3:** `FrameWidth` rounds 1.5 units to whole pixels at scales 0.64 and 1.0 and never returns 0 pixels; a framed part has two fills and two masks, the inner one inset by the width; pills get two cap pairs; `color = false` hides the frame; `area = "inner"` anchors to the inset; `brightness` scales fill, layer and text colors; a textured ring sits `offset + stroke` outside; `hold` calls `SetEndDelay`; `UI_SCALE_CHANGED` schedules a restyle; parts without `frame` paint as before (existing specs pass unchanged).
- **W4:** every variant name resolves (old and new); gradient variants have the three face layers and a hover face, others none; hover fades the container (alpha 1 at the end; instant under reduced motion and with `forceStates`); press sets brightness 0.9 and plays the held scale; release stops it; ripple plays once per press, only on gradient variants, centred when the cursor is secret; disabled draws no ripple and no scale; the label lives on the content frame; IconButton matches Button's variants.
- **W5:** Input's frame `$input`, focused frame `$ring` with the `field-ring` ring, invalid colors; Select trigger has no hover change and the open look; popup frame `thin` `$popover-ring`; item hover is `$accent`.
- **W6:** track well colors off and on, thumb layers, thumb size 17 at md and position at both ends; slide played on a click, not on `SetChecked`; Slider thumb 15, no `thumbCenter`.
- **W7:** Surface variants; segmented tabs selected `$primary-muted` with `$foreground` text (amended 2026-12-19); nav selected shows the indicator and no `$accent`; Separator thickness from `FrameWidth`.
- **W8:** the title bar has no previous or next buttons; the swatch button opens Appearance and shows "Change colors"; `ThemeBar()` has `swatch` and `mode`; `Kit.StepFamily` is gone; pages use `outline-neutral`.

## 10. In-game checks

### 10.1 Probes (Testing page, built by unit W8; results go in the work log)

| Probe | Checks | Pass |
| --- | --- | --- |
| W-P1 | `focus-ring` nine-sliced on a 120 x 32 frame | The corner arcs are 12 units, the stroke about 1.5 units, no stretched corners |
| W-P2 | A framed `lg` card at UI scale 0.64 and 1.0 (`/console uiscale`) | The frame is the same width on all four sides and on the corners, crisp, at both scales |
| W-P3 | `SetEndDelay` holding a 0.98 scale for 3 s | The button stays small until released |
| W-P4 | A ripple on a pill (`full`) button | The ripple is cut to the pill |

### 10.2 Checklist (draft for `docs/agents/in-game-smoke.md`, "Web look")

| # | Do | Expect | Page |
| --- | --- | --- | --- |
| 1 | `/vui gallery`, dark mode, look at the Button rows | Gradient faces with a bright glow at the bottom centre, a 2 px frame in a brighter tone, white labels | Components |
| 2 | Move the mouse onto and off a primary button | A brighter face fades in over about a third of a second, and out | Components |
| 3 | Hold the mouse down on a primary button | It darkens slightly and shrinks a little; a light ripple spreads from the pointer, clipped to the rounded shape | Components |
| 4 | Release | It returns to full size | Components |
| 5 | Hover outline, outline-neutral, ghost and link buttons | Outline: a deeper primary tint; neutral: a lighter field; ghost: a primary tint with primary text; link: an underline. No purple | Components |
| 6 | Click into an Input, type, leave it | A 2 px frame turns to the ring color with a soft 3 px ring around it; it returns when left | Components |
| 7 | Toggle a Switch | A dark azure well with a thumb that slides (a silver dome as first built; spun aluminium since ADR-0062); the on well is brighter with a brighter frame | Components |
| 8 | Open a Select | The trigger looks like the Input; the list has a hairline ring and shadow; rows hover in purple | Components |
| 9 | Look at the window corners and separators | Rounded corners with a 2 px frame; separators as thick as the frames | any |
| 10 | Look at the title bar | No `< >` arrows; a swatch left of Dark and Light. Hover: tooltip "Change colors" | any |
| 11 | Click the swatch | The Appearance page opens | Appearance |
| 12 | Pick another accent (teal) | Every gradient face, tint, switch well and focus ring follows | Appearance |
| 13 | `/vui mode light` and repeat steps 1, 5 and 7 | The same shapes; light tints and fields | Components |
| 14 | Turn on reduced motion (Motion page), repeat steps 2, 3 and 7 | The hover face switches at once; no shrink, no ripple; the thumb jumps | Motion, Components |
| 15 | Run probes W-P1 to W-P4, copy the output | Four pass lines | Testing |
| 16 | In combat (training dummy), hover and click window buttons | Faces, dim and ripple work; no Lightning Bug errors | any |
| 17 | Scroll the gallery quickly | No visible stutter compared to before | Components |

## 11. Previews

The repository has no `docs/previews/` folder, so unit W10 writes previews to `/private/tmp/claude-501/s/896555644484/scratchpad/restyle/` (a temporary folder; the owner copies what they want to keep). A Bun script there, `render-previews.ts`, reads the generated TGA files and composites, at 2x (two pixels per UI unit), each mode's sections 3.2 to 3.4 colors exactly as the painter blends them (sRGB BLEND, masks from the round textures):

- `buttons-dark.png`, `buttons-light.png`: every Button variant at md, rest, hover (hover face at full alpha) and pressed (brightness 0.9), plus one ripple at its midpoint (scale 0.5, alpha 0.29);
- `controls-dark.png`, `controls-light.png`: Switch off and on, Input rest and focused, Select trigger and an open list with a hovered row, a segmented Tabs, a card with a Separator, on `$background`.

The script reads but never writes the repository.
