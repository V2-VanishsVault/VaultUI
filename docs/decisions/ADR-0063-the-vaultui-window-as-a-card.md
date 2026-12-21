# ADR-0063: The VaultUI window as a card: an accent frame, a gradient title bar, glowing dividers, two shades and a dark glow

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Owner (the look, and that the accent is its color), agent (the details, and the answer to the owner's question about a second background setting; reversible)
- **Related:** [ADR-0023](ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md), [ADR-0025](ADR-0025-opaque-state-fills-and-styles-that-follow-their-theme.md), [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0040](ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md) (amended), [ADR-0042](ADR-0042-shadow-colors-follow-the-mode.md), [ADR-0048](ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md) (amended), [ADR-0062](ADR-0062-window-and-style-feedback-round.md), [plan/vaultui-window.md](../plan/vaultui-window.md), [plan/web-look.md](../plan/web-look.md), [plan/select-and-swatch-picker.md](../plan/select-and-swatch-picker.md), [the in-game checklists](../agents/in-game-smoke.md)

## Context

On 2026-12-19 the owner wrote:

> On the Appearance tab, make the color selection area join with the examples so they scroll together. By default the example section is too small.
>
> Ok, now to modernize the windows themselves. Windows are basically cards. The border should be 2px Azure all around the window. Headers should use my azure gradient for the background. Dividers should be glowing azure lines. The sidebar should not have a divider. The background of the body content should be slightly lighter than the sidebar background so the division can be seen.
>
> When I say azure, I mean Accent color. Should we add a secondary background color so the user can set the 2 different colors we use?
>
> We need to figure out how to add a dropshadow or a dark glow around the window to make it feel as though it is floating above the game

Where things stood (ADR-0040, ADR-0057, [web-look.md](../plan/web-look.md) section 5.10):

- The window was a `window` Surface: one `$background` fill, a 1.5-unit `$border` frame, radius `xl`, and the `floating` shadow (blur 18, offset 6 down, spread -3; V2's own shadow color at 24% in light mode, the mode's `$shadow` in dark mode, ADR-0042).
- The title bar had no fill of its own. The version text was `muted`. The close icon was a `ghost` IconButton. The title bar's accent swatch showed a `$ring` frame on hover.
- A plain `$border` Separator ran under the title bar, and another, vertical, at x 192 beside the navigation.
- The Appearance page kept its four color rows and Mode in a fixed controls band 248 units tall (ADR-0062). That left 452 - 248 - 16 = 188 units of scrolling body for the examples.

"Azure" in the owner's words means the **Accent** setting, which is the theme's `$primary` role. It is never a fixed color: the window follows whatever accent the player picks.

## Decision

### 1. The frame: 2 units of accent all round

The window's frame is 2 UI units of `$primary` on every side: `border = { width = { units = 2 }, color = "$primary" }`, the Surface's `border` host prop. The painter snaps 2 units to whole physical pixels for the window's scale (`Paint.FrameWidth`, ADR-0057), so the frame is crisp and even. The `xl` radius is unchanged. "2px" in the request is read as 2 UI units, the same way ADR-0057 read the web's 2 px as 1.5 units: WoW draws in UI units, and a fixed pixel count would change size with the UI scale.

### 2. The title bar: a gradient from the accent, with readable text

- **The fill.** The title band (the top 44 units) is a linear gradient, left to right, from `$primary` to `$primary-pressed`. "My azure gradient" is read as a gradient built from the accent. `$primary-pressed` is the accent's own pressed shade from the theme (ADR-0025), so the gradient follows the accent, the background and the mode.
- **Text contrast rule.** Text on the title bar must keep at least 4.5:1 against every point of the gradient, in both modes, for every accent. The title "VaultUI" and the version line use `$primary-foreground`, the role the theme already pairs with `$primary` at 4.5:1. The theme moves a pressed fill away from its foreground, so the contrast only rises from the `$primary` end towards the `$primary-pressed` end. `window_spec.lua` checks it at 33 points of the gradient for all 31 V2 families and 70 hex accents, in both modes; the lowest is 4.64:1 (scarlet, light mode). The version line is no longer `muted`: the muted tone is for the window's surfaces, not for the accent.
- **The swatch.** The title bar's accent swatch is a `$primary` square on a `$primary` bar. Its frame is `$primary-foreground` at rest (at least 3:1 on every point of the gradient, checked by the same spec) and the `thick` border width on hover. The usual hover frame, `$ring`, is the accent itself, 1:1 on the bar. `Kit.SwatchButton` gains two options for this, `restFrame` and `hoverFrame`; its defaults are unchanged.
- **The close icon** is `outline-neutral`, not `ghost`. Ghost has no face at rest, so its `$foreground` X sat straight on the gradient with no contrast promise. `outline-neutral` has an opaque field face, like the Dark and Light Tabs beside it, whose segmented list is already an opaque `$background`.
- **How it is drawn.** The title band is a layer of the window Surface itself (`parts.root.layers`), not a separate frame. The Surface's inner mask therefore rounds its top corners inside the frame, and it restyles with every other widget on a mode, accent or background change.

### 3. Glowing dividers through the library's Separator (contract 0.8, amended in place)

- VaultComponentsLib's Separator gains a `variant` prop: `default` (unchanged: a `$border` line at `DEFAULT` thickness, 1.5 units) and **`glow`**. A glow separator is a crisp core line in `$primary` at the same thickness, plus a `halo` part: the existing `edge-glow` texture (8 x 64, a soft gaussian across its width that fades over the last 10 of 64 texels at each end), tinted `$primary` at alpha 0.7, reaching 6 UI units (space token "2") past each side of the line. It is drawn one sublevel under the core line, so the core stays sharp on top. Its blend is ADD in dark mode (light on a dark surface) and BLEND in light mode, where added light would not show. A style can override the halo's `texture`, `color`, `spread`, `alpha` and `blend`. A horizontal line turns the texture a quarter turn with texture coordinates; no new texture file is added (the budget keeps its 6,770 spare bytes).
- These are additions to the unreleased contract 0.8, marked "since contract 0.8" and amended in place, as ADR-0052, ADR-0054, ADR-0057 and ADR-0062 did: the `VCL.SeparatorVariant` alias, the `variant` prop, the halo part, and the halo fields in `VCL.PartFields`.
- The window uses the glow separator under the title bar (y 44, the full 880 width) and under every page's controls band (pages whose `controlsHeight` is above 0), and the Appearance page uses one between its colors and its examples (section 6). The Components page shows both variants, horizontal and vertical.

### 4. No divider beside the navigation

The vertical separator at x 192 is removed. The two shades in section 5 mark the edge instead.

### 5. Two shades from one Background setting

- The sidebar (x 0 to 192, below the title bar) keeps the window's own `$background`. The page body, from x 192 to the window's right edge and from the title bar down, is `$card`, the theme's next lighter surface. Like the title band, the body shade is a layer of the window Surface (inset 192, 44, 0, 0), so the window's inner mask rounds its bottom-right corner.
- `$card` is lighter than `$background` in both modes for every family checked (neutral, zinc, slate, forest, amber, azure, purple, strawberry and hex backgrounds). The step is small: 1.03 to 1.31:1 between the two, for example neutral 1.14:1 in dark mode and 1.06:1 in light mode. `window_spec.lua` pins "lighter" for five families in both modes.
- Text on the body keeps its roles: the theme's rule 2 already makes `foreground` and `muted-foreground` reach 4.5:1 on `background`, `card` and `popover`.

**The owner's question, "Should we add a secondary background color so the user can set the 2 different colors we use?": no, not now.**

- The one Background setting already gives both shades. `$background` and `$card` are steps of the same family that `VCL.Theme` picks together, with their light and dark pairs, and every contrast rule (text, borders, fields, state fills, the Switch well) is checked against both. A player who changes Background gets a matching pair at once.
- A second, free setting would let the two shades clash (two hues side by side) or match (the edge disappears again), and every rule that is checked against `card` would have to be checked against a color the theme did not choose. Each role tied to the card (popovers sit near it too) would need a decision.
- It is reversible. If players want it, a `surfaceAlt` setting can be added later in a plugin API minor version (an addition under ADR-0034), feeding the theme's `card` slot from its own family, with the same contrast rules. Nothing decided here blocks it.

### 6. The Appearance page scrolls as one

- The page has no controls band (`controlsHeight = 0`). Its four color rows, Mode and the status line sit in a 652 x 248 "colors" frame at the top of the page's scrolling body, so the body has the page's whole height below the header (452 units) and everything scrolls together.
- The body's content column is 652 wide (the scroll bar keeps 12 of the band's 664), so the Input moves to x 468 and is 104 wide (was 472 and 112), Reset moves to x 580, and the status line is 372 wide. The label and picker columns are unchanged.
- A glow Separator, 652 long, follows the colors, with a 24-unit gap on each side; then the examples (Buttons, Sizes, Text, Surfaces). The content height covers all of it.
- [select-and-swatch-picker.md](../plan/select-and-swatch-picker.md) section 6.1's controls band no longer applies to this page; the columns it describes, offset as above, now live in the colors frame.

### 7. A dark glow under the window

The window keeps the `floating` preset as its base and replaces every field with the `shadow` host prop: `{ offsetX = 0, offsetY = 10, blur = 36, spread = 4, color = "black/60" }`, in both modes.

- Blur 36 is twice the preset's, so the glow reaches well past the frame.
- Offset 10 down keeps the light from above, so the window reads as raised, not as a hole.
- Spread 4 (the preset's is -3) puts the glow on the top edge too.
- Black at 60% in both modes: the backdrop is the game world, often bright and busy, not a light page. ADR-0042's per-mode shadow colors were chosen for a UI page behind the shadow; here they would be too faint in light mode and too close to the scene in dark mode. No colored glow.
- The shadow is textures outside the window's rectangle. They never take the mouse, and clamping and dragging use the window's own rectangle, as before. At 880 x 580 the window is far larger than 2 x blur, so all eight pieces keep their full size.

### What this amends

**ADR-0040 (the window):**

- Its Decision says "each page has a fixed header, a fixed band of controls and a scrolling body". The Appearance page now has no band; its controls scroll with the examples (section 6). Other pages keep their bands.
- Its build spec ([vaultui-window.md](../plan/vaultui-window.md) sections 3.2 to 3.4) drew the title bar on the window's plain background, the version in tone `muted`, the close icon as `ghost` ("its own background is the theme's"), a plain Separator under the title bar and under each controls band, and a vertical Separator at x 192. Now: the gradient title band, the version in `$primary-foreground`, the close icon `outline-neutral`, glow separators, and no navigation separator.
- The window's look is otherwise as ADR-0040 decided: size, strata, dragging, clamping, saved position, pages, Escape.

**ADR-0057 (the window's surface look, through [web-look.md](../plan/web-look.md) section 5.10):**

- The window keeps the `window` Surface variant and its `xl` radius, but its frame is 2 units of `$primary`, not 1.5 units of `$border`.
- Its fill is two shades, `$background` for the sidebar and `$card` for the body, plus the gradient title band, not one `$background`.
- Its shadow is the dark glow in section 7, not the plain `floating` preset (ADR-0042's per-mode colors still apply to every other `floating` and `surface` shadow).
- The title and navigation separators no longer "take the Separator thickness" in `$border`: the title separator is a glow separator, and the navigation separator is gone. The Base Separator's default look is unchanged.
- The title bar swatch's frame is `$primary-foreground`, thick on hover, not `$ring` on hover.
- The library's Base recipes are not changed: the `window` variant still means `$background`, a `DEFAULT` `$border` frame and `floating` for any other AddOn that uses it. Only VaultUI's window passes the new props.

## Consequences

- The window reads as a card in the player's accent: a colored frame, a colored title bar, glowing lines, and a lighter body. It changes with every accent, background and mode change, with no window code to run again: the band and the shade are layers of the window Surface, and the separators are library widgets.
- Text on the title bar stays readable for every V2 family and the 70 hex accents checked. A light accent (yellow, amber) gets dark title text and a dark swatch frame. That is correct for contrast; how it looks is for the owner to judge.
- The step between sidebar and body is small (as low as 1.03 to 1.06:1 in some cases). The owner asked for "slightly lighter"; if it does not show in game, a later change can pick a different role for the body, not a second setting.
- The Appearance examples get the page's full height. A focused Input can scroll out of view while the player types; nothing breaks, and `refresh` still never writes into it.
- Contract 0.8 grows by the Separator's `glow` variant and halo part. Third-party styles can override the halo; the default Separator is unchanged.
- **What only the game can show:**
  - how the dark glow reads over a bright scene (snow, a sunny zone) and a dark one (a cave, night), and whether 60% black is too heavy in light mode;
  - how the glowing dividers read in both modes: ADD over the gradient's lower edge in dark mode, BLEND in light mode; the halo is narrow (its gaussian is about half strength 2.5 units from the line) and fades over about the last 15% of a long line at each end;
  - whether the body's `$card` is visibly lighter than the sidebar, especially in light mode, where the card is near white on a near-white background;
  - the 2-unit frame at different UI scales, and the gradient's strength (`$primary` to `$primary-pressed` is a gentle shift);
  - two small edges a reviewer noted: the title separator runs across the frame at both ends (`$primary` on `$primary`, but its ADD halo may brighten the frame for a few units in dark mode), and the gradient's `$primary-pressed` right end meets the `$primary` frame at the top right. Each has a one-line fix if seen.
- Specs: `tests/VaultUI/window_spec.lua` ("the window as a card": frame, title band and gradient, text contrast for V2 families and hex accents, the swatch frame, dividers, the body shade against the sidebar, the shadow), `tests/VaultUI/pages/appearance_spec.lua` (the colors in the body, the glow break, the content height), `tests/VaultUI/pages/components_spec.lua` (both Separator variants) and `tests/VaultComponentsLib/separator_spec.lua` (the glow variant: core, halo, texture coordinates, blend per mode, overrides, visibility, one halo per separator, orientation changes, a color's own alpha).
- `Window.Chrome()` (for specs) reads the window Surface's layer textures, which are library internals. If the `window` variant ever adds layers of its own, the indexing changes.

## Alternatives considered

### The frame

- **2 physical pixels.** Lost: it would shrink and grow with the UI scale. The library measures frames in UI units snapped to pixels (ADR-0057).
- **A fixed azure.** Lost: the owner said azure means the accent.

### The title bar

- **A gradient from one V2 gradient pack (ADR-0033).** Lost: it would not follow the accent, and its text contrast could not be promised for every pick.
- **`$primary` to a lighter or darker step chosen by lightness.** Lost: the step could move toward the foreground and drop the text under 4.5:1 for some families. `$primary-pressed` is the one role the theme already moves away from `$primary-foreground`.
- **A flat `$primary` bar.** Lost: the owner asked for a gradient.
- **A separate frame or texture for the band.** Lost: its square corners would poke past the window's rounded frame; as a Surface layer, the window's own mask rounds it.
- **Keep the ghost close icon and give it `$primary-foreground` text.** Lost: ghost's hover and pressed faces are tints over `$background`, so its states would no longer pair with its text on the gradient. `outline-neutral` is opaque in every state.

### The dividers

- **A new glow texture or a texture per divider.** Lost: `edge-glow` already has the right shape, and the budget has 6,770 bytes left.
- **`VCL.Glow` (ADR-0050) on each line.** Lost: it is an effects API for frames, with per-caller caps; a divider needs a static halo that follows the line's own layout, mode and visibility, restyled with it.
- **Draw the glow in VaultUI's window code only.** Lost: the Appearance break and other AddOns would not get it, and it would have to follow the mode by hand. A Separator variant is restyled by the library.
- **ADD in both modes.** Lost: added light does not show on a light surface.

### The sidebar and body

- **A darker sidebar on a `$background` body.** Lost: the theme has no surface role darker than `$background`, and a mix toward black would be a color the theme's contrast rules never check. `$card` is the theme's own next surface, and rule 2 already checks text on it.
- **A second background setting.** Not now; see section 5. A `surfaceAlt` setting stays possible in a later plugin API minor version.

### The shadow

- **The `floating` preset as it was.** Lost: it was made for a light UI page; over the game world it barely shows.
- **A colored (accent) glow.** Lost: a glow in the accent would compete with the frame and the title bar, and the aim is "floating above the game", which a dark shadow says.
- **A new, stronger shadow preset in the library.** Not now: only the VaultUI window needs it, and the host prop does the job. A preset can be added later if other AddOns ask.

### The Appearance page

- **A taller controls band, or a shorter one with fewer rows.** Lost: either the examples or the colors would still be cramped; scrolling them together gives each the room it needs.
- **Collapsible color rows.** Lost: more state and code for a page players visit rarely.
