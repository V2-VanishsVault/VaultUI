# ADR-0066: A title band per hue with dark text on bright bands, a gradient behind the selected page, dividers under headings, and no Mode row

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Owner (the requests, and the 65 to 45 band for bright hues), agent (the details; reversible)
- **Related:** [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0040](ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md) (amended), [ADR-0050](ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md), [ADR-0062](ADR-0062-window-and-style-feedback-round.md), [ADR-0063](ADR-0063-the-vaultui-window-as-a-card.md) (amended), [ADR-0064](ADR-0064-headings-header-gradient-and-mode-switch.md) (amended), [ADR-0065](ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md) (amended), [ADR-0067](ADR-0067-overpass-public-sans-fira-code-and-fredoka.md), [plan/vaultui-window.md](../plan/vaultui-window.md), [the in-game checklists](../agents/in-game-smoke.md)

## Context

On 2026-12-19 the owner tested the window as ADR-0065 left it and wrote:

> Show section links only under the current page.
>
> The section links for a settings page should not be shown in the sidebar unless that settings is currently selected.
>
> I've been thinking maybe we need to use the heading gradient as a background for the selected settings page. Would be good if it included a black stop at the right end so the background fades to black.
>
> For the header gradients and text, I fear that dark yellows will look muddy and terrible. Can we use the regular 45 to 25 and use a dark text instead of a light text?
>
> The glow is not displaying on the secondary and background colors that are selected.
>
> There is no need for the Mode setting. We provide that same feature in the window header.
>
> For the Headings, lets add a divider under them with the following gradient: Black -> Accent -> Secondary -> Tertiary -> Black. The black segments should be short so it looks like th divider fades in and out just a bit

The agent measured the third request before building it (below). Dark text on a 45 to 25 band never reaches 4.5:1 for any V2 family; the best is 3.95:1 (pure black on turquoise). The owner then chose:

> Build it with the 65 to 45 band for bright hues

Where things stood:

- **Section links.** ADR-0065 already shows links only under the current page. Its measurements ruled out every page's links at once (1714 units against 512). So the first request needed no change in behaviour, only a spec that checks it on the real pages.
- **The title band** (ADR-0064, section 4): 45 to 25 with step 90 text, then 95. Where neither read 4.5:1, the band moved down five steps at a time, to 25 to 10 for gold and turquoise. Those are the dark, muddy yellows and greens the owner means.
- **The selected nav item** was the Tabs `nav` look: a wash and a 2-pixel `$primary` indicator bar on the leading edge.
- **Corner Lock** (ADR-0065, section 3) took `$foreground` or `$background`, whichever contrasted more with the swatch's own step-50 fill.
- **The Appearance page** still had a Mode row (Dark and Light Tabs) under the four color rows. ADR-0064 had left it and asked the owner.
- **Headings** were gradient Text (ADR-0064) with nothing under them.

## Measurements behind the band rule

Every figure is the lowest contrast of the text against 33 points of the band, blended in sRGB as the GPU draws it (`Window.TitleBand`'s own measure). "Light text" is the better of steps 95 and 90; "dark text" the better of steps 05 and 10. The bold cell is what the rule picks.

| Family | 45 to 25, light text | 45 to 25, dark text | 45 to 25, pure black | 65 to 45, step 05 | 70 to 50, step 05 |
| --- | --- | --- | --- | --- | --- |
| turquoise | 1.58 | 3.72 | 3.95 | **12.23** | 15.45 |
| gold | 1.71 | 3.53 | 3.76 | **11.30** | 14.27 |
| amber | 2.12 | 3.01 | 3.19 | **9.03** | 11.34 |
| teal | 2.31 | 2.81 | 2.97 | **8.26** | 10.37 |
| forest | 2.33 | 2.79 | 2.94 | **8.25** | 10.39 |
| meadow | 2.37 | 2.77 | 2.92 | **8.12** | 10.15 |
| lime | 2.32 | 2.54 | 2.96 | **7.29** | 9.14 |
| chestnut | 2.80 | 2.48 | 2.60 | **6.85** | 8.52 |
| sky | 3.09 | 2.30 | 2.40 | **6.15** | 7.61 |
| mahogany | 3.60 | 1.72 | 1.78 | **5.58** | 7.48 |
| pumpkin | 3.40 | 2.15 | 2.24 | **5.57** | 6.84 |
| scarlet | 3.81 | 1.91 | 1.96 | **4.64** | 5.62 |
| wheat | 3.88 | 1.89 | 2.13 | 4.32 | **5.29** |
| rose | 4.01 | 1.85 | 2.08 | 4.19 | **5.10** |
| slate | 4.47 | 1.76 | 1.96 | 3.74 | **4.50** |
| coral | 4.41 | 1.64 | 1.68 | 3.49 | 4.18 |
| azure | **5.66** | 1.57 | 1.62 | 3.24 | 3.88 |

- Dark text on 45 to 25 is under 4.5:1 for all 30 families, even pure black. So the owner's first idea could not be built as asked.
- The 13 families not in the table read on 45 to 25 with light text: crimson 4.51, strawberry 4.51, olive 5.31, sapphire 5.16, cobalt 7.15, royal 8.63, violet 8.15, purple 7.77, amethyst 6.21, fuchsia 5.25, pink 5.11, gray 4.76 and neutral 4.69. On 65 to 45 those blues and purples would fail with dark text (azure 3.24), which is why the light band is tried first.
- Coral passes none of the three tries. On 40 to 20 with step 95 it reads 5.29.

## Decision

### 1. The title band: a light band with light text, else a bright band with dark text (amends ADR-0064, section 4)

`Window.TitleBand(family)` (`Core/Window.lua`) now returns `{ top, bottom, text, dark }` and tries, in order (`BAND_TRIES`):

1. 45 to 25 with text step 95, then 90 (light text). Step 95 is now tried before 90.
2. 65 to 45 with text step 05, then 10 (dark text; `dark = true`).
3. 70 to 50 with text step 05, then 10 (dark text).

The first text that reads 4.5:1 at all 33 points of its band wins. Step references are written `%s-%02d`, so step 05 is `"gold-05"`. The band is the same in both modes. The result for every V2 family is pinned in `tests/VaultUI/window_gradients_spec.lua`:

| Band and text | Families |
| --- | --- |
| 45 to 25, text 95 | crimson, strawberry, olive, sapphire, azure, cobalt, royal, violet, purple, amethyst, fuchsia, pink, gray, neutral |
| 65 to 45, text 05 | scarlet, pumpkin, mahogany, chestnut, amber, gold, lime, forest, meadow, turquoise, teal, sky |
| 70 to 50, text 05 | wheat, rose, slate |
| 40 to 20, text 95 | coral (the fallback below) |

- **Coral, the agent's choice:** a family that passes none of the three falls back to ADR-0064's rule. The light band moves down five steps at a time (the bottom never below 10), with the light text steps, so coral lands on 40 to 20 with step 95 (5.29). This keeps it nearest the regular band.
- **Hex accents** use their custom family (`vaultuiaccent`), with the same rule. The 70 hex accents in `window_spec.lua` all pass one of the three tries, in both modes. A custom family's step 45 is lighter than a V2 family's, so dark hex colors such as `#0000ff` (3.87 on 45 to 25 with 95), `#3060c0` (3.76) and `#808080` (3.70) get the bright 65 to 45 band with dark text, while azure and gray get the light band. That follows the rule; no spec pins which band a hex gets, only its contrast.
- **The mode Switch.** On a bright band its secondary-colored well read only about 1.9:1 against the band. There, the track's frame takes the band's text color through `parts` (`paintModeFrame`, run when the window is built and whenever the band changes), which reads 4.5:1 on every point. On a light band the Switch keeps its own look: its well or thumb reads 4.14:1 at worst. Moving from a bright band to a light one clears the frame.
- **The close icon** needs no change: its face or its glyph reads 3.27:1 or better on every chosen band.
- The swatch frame that used the text step in ADR-0064 went with the swatch (ADR-0065).

### 2. The selected nav item sits on the heading gradient, fading to black (VaultComponentsLib and VaultUI)

**In the library** (`Components/Tabs.lua`; since contract 0.8):

- **`selectedGradient`**: a list of stops, or `false`. A stop is `{ color, position }` or `{ color = ..., position = ... }` (`VCL.GradientStop`). It becomes the selected trigger's root gradient at angle 90 (left to right), filling the row under the label, rounded by the root's mask. It replaces the selected wash and the indicator on that trigger. The mark on other triggers stays. It works in any variant and orientation; without it the look is unchanged.
- **`selectedForeground`**: a color reference for the selected label, used as given; the stops are then not darkened.
- **`VCL.ReadableGradient(stops, { host, mode, ratio = 4.5 })`** chooses the label when `selectedForeground` is not set. It tries white and near-black (`#111111`) against every stop and 31 points between each pair, blended in sRGB. The one with the higher worst contrast wins if it reaches the ratio. When neither does, each stop that fails white is darkened in OKLCH lightness, 0.02 at a time, keeping chroma and hue, and the text is white. It returns `{ stops, foreground, contrast, darkened, ratio }`, or nil for invalid stops or a color that does not resolve. Stop alpha is ignored; the gradient is treated as opaque.

**In VaultUI** (`Core/Window.lua`), the navigation passes `selectedGradient = NAV_SELECTED_STOPS`:

| Stop | Position |
| --- | --- |
| `$primary` | 0 |
| `$secondary` | 0.4 |
| `$tertiary` | 0.7 |
| `#000000` | 0.85 |
| `#000000` | 1 |

- The same stops in light mode; the owner asked for black.
- The positions 0.4 and 0.7 are the agent's choice.
- The old `$primary` indicator bar on the selected item is gone. The mark on a section link stays.
- **Measured over 180 combinations** (every V2 family as accent, secondary and tertiary with the other two at their defaults, in both modes): near-black text always fails on the black end, so the label is always white. White reads without darkening in only 11, all "secondary X, light mode", which are pinned. In the other 169, the defaults in both modes among them, the library darkens the colored stops. So the selected item usually looks darker than the heading gradient.

### 3. A gradient divider under every heading (VaultComponentsLib and VaultUI)

**In the library** (all since contract 0.8):

- **Separator `variant = "gradient"`** (`Components/Separator.lua`, `Styles/Base/Separator.lua`). New props `stops` (replaces the recipe's and turns the gradient on in any variant; `false` uses the recipe's) and `on` (the surface under the line, default `"$background"`). Base: thickness 2 units, snapped, no halo, stops black at 0, `$primary` at 0.06, `$secondary` at 0.5, `$tertiary` at 0.94, black at 1. In light mode Base sets `lightEnds = "on"`, which gives the first and last stops the `on` color. Horizontal lines run left to right, vertical ones top to bottom. Two stops at 0 and 1 are one `SetGradient` on the line; more go through `Paint.Gradient`'s canvas, one texture per segment one sublevel above the line. The segments show, hide and fade with the line, also after a later layout (a review fix: the canvas can first draw from its own `OnSizeChanged`).
- **Text `divider`** (`Components/Text.lua`, `Styles/Base/Text.lua`). Default `false`, for headings too, because it adds height and a texture on the parent. `dividerWidth` sets the length; without it the length is `width`, else the measured words. The divider is a gradient Separator on the font string's parent, anchored to the text's `BOTTOMLEFT`, lower by the new `divider = { gap = "1" }` part (3 units). It takes the Text's `on` and `host`. While it is on, `text:GetStringHeight()` returns the text height + gap + the divider's current height (read live, a review fix), so stacks need no change. Secret text returns its plain height. New method `text:GetDivider()`.

**In VaultUI:**

- `Kit.Heading(parent, text, on, width)` passes `divider = true` and `dividerWidth = width or Kit.CONTENT_WIDTH` (652). `Kit.Section` passes the stack's width.
- Page titles use 664 (the page frame) on `$card`. The title plus divider is about 22 units in game, so the description stays at y 24.
- The Fonts, About, Gradients and Textures headings get dividers through `Kit.Heading`. Every gradient heading on every page has one.
- **The navigation's group heading** is a font string inside the Tabs, not a Text, so the window adds its own gradient Separator: 180 long (from the list's left edge to the sidebar's edge, the agent's choice over the full 192), `on = "$background"`, anchored to the heading 22 units below its top, so it scrolls and hides with it. `Window.NavigationDivider()` returns it for specs.
- **Light mode, the agent's choice:** the divider's end stops take the surface it sits on (`$card` in the body, `$background` in the sidebar) instead of black, so it still fades out on a light page. The owner asked for black; on near-white surfaces black ends would show as dark dots, not a fade. Reversible: Base's `lightEnds` is one recipe field.
- No glow line sat directly under a heading, so none was removed. The title bar's glow separator stays.

### 4. Corner Lock shows on every picker (amends ADR-0065, section 3)

- **The cause.** The glow ran on all four pickers. Corner Lock draws its brackets 1.5 units outside the cell (pad 2 × size 0.75); the stroke sits about 1 unit outside to 0.3 units inside the cell edge, so nearly all of it lands on the page's `$card`, not on the swatch. Choosing the color against the swatch's step-50 fill gave strawberry-50 and neutral-50 a `$background` glow, which is 1.14:1 on `$card` in dark mode: there, but unseen. Azure and purple got `$foreground`, about 13:1, which is why only Accent and Tertiary showed it. The causes first suspected did not apply: keys are per host, the owner cap was 4 of 40, and Start, Refresh and hide and show all ran.
- **The fix** (`Kit.SwatchPicker`, `Core/WindowKit.lua`): the color is the end (`$foreground` or `$background`) that contrasts more with the surface under the picker, the new `opts.on`, default `"$card"`. The swatch decides only when the surface does not resolve. In practice it is always `$foreground` on `$card`, 3:1 or better for every family in both modes (pinned).
- **A second fix:** the picker stores the resolved color as `picker.vcl.glow.rgb` and restarts the glow when it changes. Before, a mode change kept the same reference (`$foreground`), so the glow kept the old mode's color.

### 5. No Mode row on Appearance (amends ADR-0040's Appearance controls and ADR-0063's colors frame)

- The Mode row and its label are gone; `state.mode` and `state.modeLabel` no longer exist. The title bar's Switch is the one mode control on the window. `/vui mode` and the `mode` setting are unchanged.
- The status line moves up into the old row's place: (104, 216), 548 wide, ending at 652, with 16 units reserved. The colors frame is now 652 x 232 (was 248).
- The page description now says that the switch in the title bar sets light or dark mode. Its string has no locale entry yet and uses the English fallback.

### 6. Section links: kept as ADR-0065 built them

ADR-0065's rule already matched the owner's request: a page's links show only while it is the current page. Nothing changed in the code. A new spec in `sections_spec.lua` checks the triggers shown on every real page after a page click, a link click, Refresh, a mode change, reopening the window and opening at `about#window`.

## Consequences

- Bright accents (yellows, oranges, greens, sky) now get a bright band with dark text instead of a near-black one. Blues, purples, pinks, reds and grays keep the light-text 45 to 25 band.
- The selected page's row is a colored strip, darker than the heading gradient in most combinations, fading to black at the right.
- Every heading has a thin colored line under it; headings take 5 more units of height, which stacks already measure.
- Contract 0.8 grows again, in place (never released), every addition marked "since contract 0.8": the Separator `gradient` variant and its `stops`, `on` and `lightEnds`; the Text `divider`, `dividerWidth`, `divider` part and `GetDivider`; the Tabs `selectedGradient` and `selectedForeground`; `VCL.ReadableGradient`; `VCL.GradientStop`. The Components page shows the gradient separators (`separatorGradient`, `separatorGradientVertical`), a heading with a divider (`headingDivider`) and a nav Tabs with a selected gradient (`tabsNavGradient`).
- `contracts/VaultUI.lua` is unchanged: no public VaultUI surface moved.
- **Specs:** `tests/VaultUI/window_gradients_spec.lua` (new: the band per family, the bright band's colors, the Switch and close icon on both kinds of band, the selected item over 180 combinations, the dividers on every page and in the sidebar), `sections_spec.lua`, `pages/appearance_spec.lua` (no Mode row, the new layout, Corner Lock on all four pickers measured against `$card`, the restart on a mode change), `window_spec.lua` (text step 95 first, the per-family pin moved to the new spec); `tests/VaultComponentsLib/separator_spec.lua`, `text_spec.lua`, `tabs_spec.lua`, `tests/VaultUI/pages/components_spec.lua`. Each new spec failed before its code, except those that pin behaviour that already existed. Totals at the end of the session: VaultComponentsLib 735 passed, VaultUI 465 passed, none failed.
- **What only the game can show:**
  - The 65 to 45 and 70 to 50 bands with dark text, gold, lime, turquoise and wheat above all; coral's 40 to 20 band; a dark hex accent on the bright band.
  - The mode Switch's text-colored frame on a bright band.
  - The selected-row gradient under its rounded mask, whether the darkened colors look right, and white text on it. Hovering the selected item shows no change, because the hover wash is under the gradient.
  - Whether the 2-unit divider's segments join without seams at fractional UI scales; whether the 6% fade reads on short headings and on the 180-unit nav divider; the divider's spacing under a page title (about 2 units above the description).
  - That the gradient canvas lays out again through `OnSizeChanged` when a trigger or line first gets its size (the stubs model it with an extra repaint).
  - Corner Lock in `$foreground` on every swatch, light mode included.
  - Whether a two-line status message on Appearance runs into the separator below.
- **Open risks:**
  - The nav divider reads `nav.vcl.headings`, a library internal, and is placed again only when the items change.
  - The gradient caches are keyed by the stops table's identity: changing a stops list in place and passing the same table does not redraw.
  - The Text divider does not follow the Text's disabled opacity or alpha. A direct `SetText` without `SetProps` does not resize it.
  - `TitleBand` has a `dark` field and tries 95 before 90; no caller outside the specs depended on 90.
  - `Core/Version.lua`'s `VCL_NEEDS` lists neither `ReadableGradient` nor `GradientText`. An older contract 0.8 library would open the window without the selected gradient or the dividers, and report unknown props.
  - A Text painted before `Separator.lua` loads gets its divider only at its next paint.

## Alternatives considered

### The title band

- **Dark text on 45 to 25** (the owner's first idea). Lost: under 4.5:1 for every family, 3.95 at best with pure black.
- **65 to 45 with dark text for every family.** Lost: blues and purples fail (azure 3.24), and they already read well on 45 to 25.
- **ADR-0064's rule unchanged.** Lost: it pushes the yellows and greens to 25 to 10 or 30 to 10, the dark, muddy bands the owner disliked.
- **Coral on a bright band.** Lost: it fails 70 to 50 too (4.18). Its light band moved down five steps keeps it nearest the regular look.
- **Leave the mode Switch alone on bright bands.** Lost: its well read 1.9:1 against the band.

### The selected item

- **A fixed white label.** Lost: on bright stops white fails, so the library must choose, and darken where neither color reads.
- **Keep the indicator bar too.** Lost: the gradient already marks the item; two marks compete.
- **Black ends replaced by `$background` in light mode, as the divider does.** Lost: the owner asked for black here, and the white label needs a dark end.

### The divider

- **Black ends in light mode too.** Lost (the agent's choice, reversible): on a near-white page they read as dark dots rather than a fade.
- **A divider on by default for every heading Text.** Lost: it adds height and a texture on the parent, which other authors may not want.
- **Draw the nav heading's divider in the library's Tabs.** Not now: VaultUI adds one Separator itself; a Tabs heading divider can come later if other authors need it.

### Corner Lock

- **Keep choosing against the swatch.** Lost: the brackets sit on the page, not on the swatch.
- **A larger glow size, so the brackets fall on the swatch.** Lost: it changes the look the owner approved, and the color would still be measured against the wrong surface for part of the stroke.
