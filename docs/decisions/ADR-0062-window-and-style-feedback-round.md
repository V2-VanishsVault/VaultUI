# ADR-0062: Window and style feedback round: four color settings, gradient group headings, tinted bevels, an aluminium switch thumb and font warm-up

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Owner (the requests and the heading gradient), agent (the details, reversible)
- **Related:** [ADR-0023](ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md), [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0046](ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md), [ADR-0048](ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md), [ADR-0054](ADR-0054-a-select-component-and-a-palette-swatch-picker.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md), [ADR-0061](ADR-0061-a-font-that-fails-to-load-is-tried-again-before-it-is-reported.md) (this ADR amends 0023, 0057 and 0061), [research 22](../research/22-select-dropdowns.md), [plan/web-look.md](../plan/web-look.md), [plan/select-and-swatch-picker.md](../plan/select-and-swatch-picker.md), [plan/vaultui-window.md](../plan/vaultui-window.md)

## Context

On 2026-12-19 the owner looked at the VaultUI window after the web look (ADR-0057) and the font retry (ADR-0061) and sent five pieces of feedback:

1. "The first time I issued /vui the Appearance tab label was missing." This was after a full client restart. The selected navigation tab draws in `sansBold` (Atkinson Hyperlegible Next Bold); its label stayed empty. ADR-0061's retry did not help: `SetFont` did not fail, it took and still drew nothing.
2. "The Developer heading [is] the same as the tab labels. It should be bigger and carry my default gradient for color." Asked which gradient, the owner answered "Accent to secondary to tertiary".
3. "It appears we're only allowing the user to set Accent and Surface. (We should rename surface to background to reduce confusion) The user should be able to also change the Secondary and Tertiary colors."
4. "The Bevel textures should not be pure white. It makes the 'lit' edges look too washed out and not part of the object." This is the Lighting section of VaultUI's Textures page.
5. "On all of the toggles, can we apply a radial aluminum gradient to the thumbs? Give them a slight 3D look as well with a narrow bevel."

Items 1, 3 and 5 change accepted ADRs: ADR-0061 (how a font is loaded), ADR-0023 (VaultUI's two color settings and their names) and ADR-0057 (the Switch thumb follows the web's silver dome, and the texture budget numbers). Accepted ADRs are never rewritten, so this ADR records the changes. Each change was built test first and reviewed in the same session.

## Decision

### 1. Fonts are warmed at login and repainted once after first use (amends ADR-0061)

We will load every font file before a widget needs it, and give the first widgets that use a file a second paint:

- **Warm-up** (`VaultComponentsLib/Core/Fonts.lua`). Once the player has logged in (`PLAYER_LOGIN`, or at once when `IsLoggedIn()` is already true because the library loaded on demand), every registered, enabled, usable font file is set on a hidden font string of our own, at size 12, with the text "Aa". Each path is warmed once per session. A file that registers later (a pack added after login, a family enabled) is warmed when it registers. The warm-up runs under `pcall` and never reports: the painter's retry covers a real failure.
- **First-use repaint** (`VaultComponentsLib/Core/Paint.lua`). The first time a font path is set in a session, every font string that takes it joins one batch. One shared timer, `FIRST_USE_DELAY` = 0.5 seconds later, sets the font again on each and, on a font string only, sets its text to `""` and back. Only the first batch per path is repainted, never every paint. A font string painted with another font since is left alone. A secret text is never read or compared (ADR-0016). A repaint whose `SetFont` fails joins ADR-0061's retry. Without `C_Timer` there is no batch.
- ADR-0061's retry (1, 2, 4 and 8 seconds, then one report per path) is unchanged.

### 2. Four color settings; players see Background (amends ADR-0023)

ADR-0023 gave the VaultUI style two player settings, accent and surface. We will have four, shown in this order (`Style.COLOR_KEYS`):

| Saved key | Players see | Theme slots | Default | Custom family for a hex | Slash command |
| --- | --- | --- | --- | --- | --- |
| `accent` | Accent | primary, highlight | azure (amber before this ADR) | `vaultuiaccent` | `/vui accent` |
| `secondary` | Secondary | secondary | strawberry | `vaultuisecondary` | `/vui secondary` |
| `tertiary` | Tertiary | tertiary | purple | `vaultuitertiary` | `/vui tertiary` |
| `surface` | Background | surface | neutral | `vaultuisurface` | `/vui background` |

- The defaults are V2's own families for those slots, so nothing changes for a player who sets nothing.
- **Background is a label, not a rename.** The saved key, the setting's name in `Style.Get` and `Style.Set`, the custom family and the named command `vaultui.setSurface` keep "surface": saved profiles and other AddOns use them (ADR-0034). The Appearance page, the Palette page, chat lines and the command's label say "background". `/vui surface` stays as an alias of `/vui background`, for saved macros and older docs; `/vui help` does not list it.
- After a hex color each command prints the shade the player really gets: "Primary buttons use", "Secondary buttons use", "Tertiary buttons use", "Backgrounds use".
- The Appearance page has four color rows, 54 units apart, and its controls band grows from 140 to 248 units ([select-and-swatch-picker.md](../plan/select-and-swatch-picker.md) section 6.1). The Palette page's "Use it" row has four buttons: "Use as accent", "Use as secondary", "Use as tertiary", "Use as background".
- **Versions.** VaultUI's plugin API goes from 0.2 to **0.3** (`ns.API_MINOR = 3`): the secondary and tertiary settings and `/vui secondary`, `/vui tertiary` and `/vui background` are additions, marked "since plugin API 0.3" in `contracts/VaultUI.lua`. VaultUI is unreleased (0.0.0), so nothing is deprecated and no end-of-support date applies yet. VaultUI now needs **VaultComponentsLib contract 0.8** (`ns.VCL_CONTRACT = "0.8"`, was "0.7"): it already used 0.8's Select, popup functions, `VCL.Fonts`, texture packs, bar effects, glows and web-look roles, and the headings and bevels below use `Color.MixOKLCH`. `Core/Version.lua` checks eight 0.8 functions at load (`Select`, `IsPopupOpen`, `ClosePopups`, `Color.MixOKLCH`, `Fonts.Status`, `Textures.AddPack`, `BarEffects.Attach`, `Glow.Start`); an older library is reported as too old and the window stays shut.
- Named commands `vaultui.setSecondary`, `vaultui.setTertiary` and `vaultui.setBackground` (since plugin API 0.3); `vaultui.setSurface` stays as the background's alias.

### 3. Navigation group headings: bigger, in the display font, graded accent to secondary to tertiary

- A group heading ("Developer") uses the `display` font token (VaultUI's `fontDisplay` setting, the game font by default, ADR-0046) at size `xl` (17 units), two type-scale steps above a tab label (`base`, 12 units). It still fits the Tabs heading row (24 units). VaultUI sets this through the Tabs' `heading` part in `Core/Window.lua`; the library's Tabs recipe is unchanged.
- **The gradient** runs `$primary` to `$secondary` to `$tertiary`, resolved from the current style's tokens, so it follows the player's colors and the mode. `Kit.GradientText(text, colors)` (`Core/WindowKit.lua`) wraps each visible UTF-8 character in its own `|cffrrggbb ... |r` escape. A multi-byte character is never split; spaces get no color and do not count as a step; a `|` is doubled. The colors are spaced evenly from the first letter to the last and mixed with `VCL.Color.MixOKLCH`, hue along the shorter arc, so the steps look even. If `MixOKLCH` is missing the sRGB channels are mixed instead; since VaultUI now needs contract 0.8 that branch is only a defence. Only our own text goes through it, never a secret value.
- The navigation item keeps the colored text in `heading` and the plain words in `plain`. `Window.Open` and `Window.Refresh` build the colors again and set the items only when a heading's text changed. If a stop does not resolve, or building the text fails, the heading shows plain.
- **Light mode.** With the amber accent the light-mode heading was faint: amber's light `$primary` (#dca707) is 2.06:1 on the light background, and the first letters measured about 2.1, 2.4 and 2.9:1 on #f8f8f8, under the 3:1 that large text needs (WCAG). Asked, the owner answered (2026-12-19): darken every stop in light mode until it reaches 3:1, "but even in light mode the default should be azure". So `Core/Window.lua` darkens: on a light background (luminance 0.5 or more), each stop under 3:1 is moved down in OKLCH lightness, 0.02 a step, until it reaches 3:1. A dark background keeps the stops as they are. `window_spec.lua` pins every letter of "Developer" at 3:1 or more in light mode with amber.
- **The default accent is azure** (amends ADR-0023, which chose amber, and closes ADR-0057's open item). Azure is V2's own primary and the library's default. Its light `$primary` reads 5.93:1, so the default heading needs no darkening. A player who saved amber keeps it. With azure the Switch's off well, a dark recess on a dark page, measures 1.00 to 1.35:1 against the dark surfaces (amber: 1.84 to 2.50) and 10.74 to 12.92:1 in light mode; the well's frame shows it, as on the web (ADR-0057). `style_spec.lua` pins the new numbers.

### 4. Bevels are tinted from the object's own color (VaultUI's Textures page)

The bevel textures stay white shapes with their strength in alpha (VaultComponentsLib's rule). The Lighting section of VaultUI's Textures page now chooses their color from the box's own fill:

- highlight: `color-mix(in oklch, fill 65%, white)`, drawn with `BLEND` at alpha 0.7;
- shade: `color-mix(in oklch, fill 55%, black)`, drawn with `BLEND` at alpha 0.85.

`MixOKLCH` gives white and black the fill's hue, so the edges are the same family a few steps lighter and darker. `BLEND` moves an edge toward that tone and never past it; the textures' `ADD` default clipped a light fill to white. At full texture strength the lit edge is the fill about a quarter of the way to white, and the shaded edge about 40% of the way to black. The tints are worked out from the current mode's tokens, so the page's `refresh` works them out again after a mode or color change. The page's caption says so. The gloss layer is unchanged (`ADD`, alpha 0.25). This is the page's example of how to light a colored object; nothing in the library changes.

### 5. A spun-aluminium switch thumb (amends ADR-0057)

ADR-0057 copied the web's silver dome thumb (near-white, with a white dome highlight). We will draw a spun (radial brushed) aluminium thumb instead, lit from the top left:

- **Layers** (`Styles/Base/Switch.lua`), inside the `$switch-thumb-border` frame over a `$switch-thumb-dark` base, in this order: the machined rings (`thumb-brushed`, 64 x 64, in `$switch-thumb`), the sheen's two opposite wedges on the light's diagonal (`thumb-sheen`, 32 x 32, in `$switch-thumb-sheen`), and a narrow bevel: a lit rim at the top left (`thumb-bevel-light`, in `$switch-thumb-bevel-light`, `BLEND`) and a shaded rim at the bottom right (`thumb-bevel-shade`, in `$switch-thumb-bevel-shade`), each 2.75 of 32 texels deep. The drop shadow, size, slide and reduced-motion jump are unchanged.
- **The rings are coarse**: 11 noise cells along the radius for the grooves and 4 for the bands under them, mixed half and half, so at 14 px they blur to an even face without shimmer.

**Colors.** Every thumb role is a plain step of V2's neutral family, with no mix toward white. A white rim was what the owner called washed out.

| Role | Dark | Light |
| --- | --- | --- |
| `switch-thumb-border` | neutral-55 #8a8a90 | neutral-60 #98989d |
| `switch-thumb-dark` (base) | neutral-65 #a5a5aa | neutral-70 #b3b3b7 |
| `switch-thumb` (rings) | neutral-80 #cfcfd1 | neutral-80 #cfcfd1 |
| `switch-thumb-light` | neutral-85 #ddddde | neutral-90 #eaeaeb |
| `switch-thumb-sheen` (new) | neutral-85 #ddddde | neutral-85 #ddddde |
| `switch-thumb-bevel-light` (new) | neutral-90 #eaeaeb | neutral-90 #eaeaeb |
| `switch-thumb-bevel-shade` (new) | neutral-45 #6f6f75 | neutral-50 #7c7c83 |

The face reads as about step 70 to 75. The lit rim (OKLCH L 0.937) is clearly above the rings but not white; the sheen stays below the rim; the shaded rim is a darker tone of the metal, not black; the frame is darker than the face, so the lit rim inside it shows. Light mode is a step lighter. The old values were a #f1f1f2 frame, #cfcfd1 base, #eaeaeb body and #f8f8f8 light in both modes.

- **Textures.** `thumb-body-inner`, `thumb-body-outer` and `thumb-dome` (3 x 4,114 bytes) are removed; `thumb-brushed` (16,402), `thumb-sheen`, `thumb-bevel-light` and `thumb-bevel-shade` (4,114 each) are added. The library now ships **47 files, 320,910 bytes**, 6,770 under the 320 KiB (327,680-byte) budget. `scripts/textures.test.ts` is the one place the exact total and count are pinned; `textures_spec.lua` keeps only the budget check.
- **Contract 0.8**, amended in place (never released): the theme role list gains `switch-thumb-sheen`, `switch-thumb-bevel-light` and `switch-thumb-bevel-shade`, and the texture list names the four new textures instead of the three old ones.

## Consequences

- The first `/vui` after a full restart should draw every label at once or within half a second. Only the game can show this; it is a step in the in-game checklist. The warm-up costs a hidden frame and one font string per font file.
- **A known gap** ([research 22](../research/22-select-dropdowns.md), Open questions): the first-use batch is per path, not per size. If the client's glyphs are made per size, the first use of a new size of an already used path is not repainted. Not seen yet.
- Players can set all four theme colors that VaultUI's buttons use. Saved profiles keep working, and `/vui surface` still works. Two words now name one setting ("surface" in code and saved data, "Background" on screen); the contract and the Style module's header say which is which.
- Plugins that need the new settings or commands ask for `needs = { 0, 3 }`. VaultUI no longer opens its window with a contract 0.7 library; that library was never released.
- The headings follow the colors and mode. In light mode an amber heading starts darker than the amber buttons; the default azure one does not need to. Each letter is its own escape, so the string is long; only VaultUI's own short headings use it.
- The Textures page shows bevels that read as part of the object. Other AddOns copying the example should tint bevels the same way rather than drawing them white with `ADD`.
- The Switch no longer matches the website's thumb exactly; [web-look.md](../plan/web-look.md) records the difference. The thumb uses 16 KB more of the texture budget, leaving 6,770 bytes. How the rings look at the real sizes (14 px and 17 px) can only be judged in the game.
- Specs: `fonts_spec.lua` and `paint_spec.lua` (warm-up, first-use batch), `style_spec.lua`, `slash_spec.lua`, `kernel_spec.lua`, `window_spec.lua` (headings, contract 0.8 checks), `pages/appearance_spec.lua`, `pages/palette_spec.lua`, `pages/textures_spec.lua`, `theme_spec.lua`, `switch_spec.lua`, `contract08_spec.lua`, `textures_spec.lua` and `scripts/textures.test.ts`.

## Alternatives considered

### Fonts

- **Rely on ADR-0061's retry alone.** Lost: the failing case was a `SetFont` that took and drew nothing, which the retry never sees.
- **Repaint every font string a little after every paint.** Lost: it doubles the work of every restyle for a problem seen only on first use.
- **Warm up only, no repaint.** Lost: the warm-up runs at `PLAYER_LOGIN`, and we do not know that the client has finished with a file by the time the first widget uses it. The repaint covers what the warm-up misses.
- **Warm up at file load, before login.** Lost: fonts are not reliably loadable before login (ADR-0061's report came from login).

### Color settings

- **Rename the `surface` key to `background`.** Lost: saved profiles, `vaultui.setSurface` and other AddOns use the name; ADR-0034 needs a deprecation period for that, and the gain is only a word on screen.
- **Drop `/vui surface`.** Lost: macros and older docs use it, and an alias costs one line.
- **Offer secondary and tertiary only on the Appearance page, without slash commands.** Lost: every other color setting has one, and `/vui` is the one command (ADR-0044).
- **Keep VaultUI at library contract 0.7.** Lost: VaultUI already used 0.8 functions, so an older library could open a window that then failed.

### Headings

- **A gradient texture behind the heading, masked by the text.** Lost: WoW cannot mask a texture with a font string; the web's `background-clip: text` has no equivalent. Per-character color escapes are the one way to color text in steps.
- **One color for the heading (`$primary`).** Lost: the owner asked for the gradient.
- **Mix in sRGB.** Lost: a path from amber to strawberry to purple goes muddy in the middle in sRGB; OKLCH keeps the steps even. sRGB stays only as the fallback.
- **Accept the light-mode faintness as decoration.** This was the open question put to the owner. The code follows the answer it records: darken to 3:1 in light mode.
- **A bold or larger heading only, no new font token.** Lost: the owner asked for a heading that stands apart from the tab labels; `display` is the font token for headings (ADR-0046).

### Bevels

- **Keep white bevels with `ADD`.** Lost: the owner's complaint; `ADD` clips light fills to white.
- **Bake colored bevel textures.** Lost: VaultComponentsLib's rule is white textures tinted at run time; a baked color would serve one fill only.
- **Mix in sRGB toward white and black.** Lost: it washes the hue out; OKLCH keeps it.

### Switch thumb

- **Keep the web's silver dome.** Lost: the owner asked for aluminium with a bevel.
- **Fine rings (26 and 9 cells, the first draft).** Lost: about 1.2 texels a cell shimmers and aliases at 14 to 17 px.
- **Mix the thumb roles toward white (the first draft).** Lost: the lit rim read as white again, the owner's complaint about the bevels.
- **One baked aluminium texture with its shading.** Lost: VaultComponentsLib's textures stay white shapes tinted at run time, so the thumb follows the theme's neutral steps in both modes.
