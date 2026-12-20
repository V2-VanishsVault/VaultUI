# ADR-0064: Gradient headings everywhere, a darker title band in the accent's family, an icon mode switch, and first use per font size

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Owner (the look: the headings, the band's direction and darkness, the mode toggle), agent (the details, the per-family fallback rule and the font fix; reversible)
- **Related:** [ADR-0014](ADR-0014-lightning-bug-architecture.md), [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [ADR-0019](ADR-0019-sources-policy-for-agents-and-contributors.md), [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0046](ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md) (amended), [ADR-0062](ADR-0062-window-and-style-feedback-round.md) (amended), [ADR-0063](ADR-0063-the-vaultui-window-as-a-card.md) (amended), [research 22](../research/22-select-dropdowns.md), [plan/vaultui-window.md](../plan/vaultui-window.md), [plan/web-look.md](../plan/web-look.md), [the in-game checklists](../agents/in-game-smoke.md)

## Context

On 2026-12-19 the owner tested the window as ADR-0063 left it, in the game, and wrote:

> 1. All headings should adopt the selected gradient and be sized like the Developer heading. THis should be the case wherever a heading is shown
> 2. The heading gradient should go top to bottom, light to dark, and use darker colors overall, like the default azure header gradient used on vanishs-vault
> 3. The Light and Dark button group is unreadable. We should really replace that with the mode toggle from vanishs-vault.
> 4. Most of the tabs cannot be seen in the sidebar.

and then, about point 4:

> The sidebar tabs show up when clicked and stay readable after

Where things stood:

- **Headings.** Only the navigation's group heading ("Developer") had the look the owner likes: size `xl` in the `display` font, colored letter by letter from `$primary` to `$secondary` to `$tertiary` and darkened in light mode to 3:1 (ADR-0062, section 3). That code lived in VaultUI (`Kit.GradientText` and `readableStop`). Page titles and section headings were plain `VCL.Text` at `xl` and `lg`.
- **Point 2 is about the title band**, the window's title bar background (ADR-0063, section 2): a left-to-right gradient from `$primary` to `$primary-pressed`, which reads light. vanishs-vault's header band runs top to bottom from azure step 45 to azure step 25 (its `--gradient-azure-subtle-medium`), with azure step 90 text, in both themes. For us "azure" is always the accent (ADR-0063).
- **Point 3.** The mode was a `segmented` Tabs, Dark and Light, on the band. vanishs-vault's mode toggle is an icon switch: a recessed well twice as wide as it is tall (1.75 rem), a dome thumb 2 px taller than the well and flush with its ends, the current mode's icon on the thumb (a sun when light, a moon when dark) and the other in the well. Its colors come from strawberry, V2's secondary. We read it to learn the design only; no code was copied (ADR-0019).
- **Point 4.** On a fresh client start the nav labels that were not selected drew empty until a click. ADR-0062's first-use repaint batched only the first font strings per font **path**. Something earlier in the session had used Atkinson Hyperlegible Regular at another size, which closed that path's batch, so the nav labels at their own size joined no batch. A click sets `sansBold` on the selected tab and then the regular font back, which repaints it. ADR-0062 had recorded this as a known gap.

These change accepted ADRs (0057, 0062 and 0063), which are never rewritten, so this ADR records the changes. Each part was built test first and reviewed in the same session.

## Decision

### 1. First use is per (path, size, flags), and hidden font strings wait (amends ADR-0062, section 1)

In `VaultComponentsLib/Core/Paint.lua` (contract 0.8, amended in place):

- **The key.** We will treat a font as the triple (path, size, flags), not the path alone. Each key gets its own first-use batch, once per session. The set of keys is limited by the font tokens, sizes and flags in use. `STANDARD_TEXT_FONT` is never batched, as before.
- **The current font is tracked by key.** A batched repaint is skipped for a font string painted with another key since. This also stops a batch from setting an old size over a newer paint of the same path at another size, which only became possible once batches were per size.
- **Hidden font strings wait.** When the batch runs (`FIRST_USE_DELAY` = 0.5 s after the first use), a font string whose `IsVisible()` says false moves to a weak-keyed wait list. A poll every `FIRST_USE_POLL` = 1 s repaints each one at the first poll after it shows. The wait is bounded: after `FIRST_USE_POLLS` = 60 polls since a font string last joined the wait, the rest are dropped, and polling stops when nothing waits. A font string painted with another key meanwhile is dropped. A missing `IsVisible`, an error or a secret answer counts as visible, so the repaint runs as before.
- The repaint itself is unchanged: `SetFont` again, then the text set to `""` and back, read again at repaint time; secret text is never read (ADR-0016); EditBoxes are skipped; a failing `SetFont` joins ADR-0061's retry. The warm-up at login in `Core/Fonts.lua` is unchanged (one size, 12).

### 2. Gradient text and a heading variant in the library (contract 0.8, amended in place)

The heading look moves from VaultUI into `VCL.Text`, so every AddOn can use it. All of it is marked "since contract 0.8".

- **`variant = "default" | "heading"`.** The heading variant is size `xl`, the `display` font token, and the gradient stops `{ "$primary", "$secondary", "$tertiary" }` (the text part's new `stops` field, in `Styles/Base/Text.lua`). A `size` prop still wins over its `xl`, and a `gradient` prop replaces its stops.
- **`gradient = { ref, ... } | false`.** Any color references. Each visible UTF-8 character gets its own `|cffrrggbb ... |r` escape, the stops spaced evenly from the first character to the last and mixed with `Color.MixOKLCH`. Spaces stay plain and do not count. Escapes already in the text are read, not broken: a lone `|` is doubled, an escaped `||` stays one character, color escapes give way, and `|n`, textures, atlases, Battle.net names and links pass through whole. No byte is ever dropped, valid UTF-8 or not. `false` turns any gradient off.
- **`on = colorRef`** (default `"$background"`): the background the text sits on. When it is light (luminance 0.5 or more), each stop under 3:1 against it is darkened 0.02 OKLCH lightness at a time, chroma and hue kept, until it reaches 3:1, measured on the 8-bit colors the escape shows. On a dark background the stops stay as they are. This is ADR-0062's rule, now in the library.
- The colored string is rebuilt from `props.text` on every paint (mode, palette, style or state change). With a gradient on, the text is changed with `SetProps`; `GetText` returns the escaped string and the new **`GetPlainText`** (or `GetProp("text")`) the words. Secret text is never colored or read. A stop that does not resolve shows the plain text.
- **`VCL.GradientText(text, stops, options)`**, `options = { on, host }`: the same string for a font string that is not a Text, such as a Tabs heading item. It resolves against the active style in the current mode; the caller builds it again after a mode, palette or style change. Secret, empty or non-string text, an empty list or a stop that does not resolve returns `text` unchanged.

### 3. Every heading in the VaultUI window is a gradient heading

- `Kit.Heading(parent, text, on)` (`Core/WindowKit.lua`) is `VCL.Text` with `variant = "heading"` and `on` (default `"$card"`, the page body). `Kit.Section` uses it. VaultUI's own `Kit.GradientText`, `readableStop` and `headingText` copies are deleted.
- Page titles, every section heading (through `Kit.Section`, or `kit.Heading` on About, Gradients, Textures and the Fonts page's "Fonts" heading) and the Fonts page's list group headings (Clean, Condensed, Mono, Futuristic, Fantasy, From other AddOns) are heading Texts on `$card`. Each sits in a stack that measures it, so the step from `lg` to `xl` moves the content below down; nothing overlaps.
- The navigation's group heading is `VCL.GradientText(plain, { "$primary", "$secondary", "$tertiary" }, { on = "$background" })`, the sidebar's shade, in the Tabs `heading` part at `xl` in `display`, built again on Open and Refresh, under `pcall` with the plain words as the fallback.
- **Exceptions, already told to the owner:**
  - The "VaultUI" title and the version on the title band stay solid: they sit on the accent gradient, where letters in the accent's own colors would not read (section 4).
  - Lightning Bug keeps its plain headings: it may not depend on the library (ADR-0014).
  - Two headings keep the library's default look on purpose: the Components gallery's sample nav Tabs heading ("Group"), which shows the Tabs as other authors get them, and the group headings inside an open Select list, which come from the library's Select.

### 4. The title band: top to bottom in the accent's family, step 45 to 25, step 90 text (amends ADR-0063, section 2)

- **The family.** The band uses the accent's own palette family: the family of the active style's `$primary` reference (`"azure-65"` gives `azure`; a hex accent gives Style's custom family `vaultuiaccent`). Never a fixed azure.
- **The gradient** is linear at angle 180 (CSS "to bottom"): the family's step 45 at the top, step 25 at the bottom, the same in both modes, as vanishs-vault's header band. It stays a layer of the window Surface, so the window's mask rounds it.
- **The text.** The title, the version and the swatch's frame (thick on hover) use the family's step 90.
- **The fallback rule** (`Window.TitleBand(family)`), because step 90 on a 45-to-25 band reaches 4.5:1 for only 7 of the 30 V2 families: try text step 90, then 95; when neither reads 4.5:1 at all 33 sampled points of the band (blended in sRGB, as the GPU draws it), move the band down 5 steps (40 to 20, 35 to 15, 30 to 10, 25 to 10; the bottom never below 10) and try again. The results, pinned family by family in `window_spec.lua`:

| Band and text | Families |
| --- | --- |
| 45 to 25, text 90 | azure, cobalt, royal, violet, purple, amethyst, olive |
| 45 to 25, text 95 | crimson, strawberry, sapphire, fuchsia, pink, gray, neutral |
| 40 to 20, text 90 | coral, scarlet, mahogany, slate |
| 40 to 20, text 95 | wheat, rose |
| 35 to 15, text 90 | pumpkin |
| 35 to 15, text 95 | chestnut, sky |
| 30 to 10, text 90 | lime, forest, meadow, teal |
| 30 to 10, text 95 | amber |
| 25 to 10, text 90 | gold, turquoise |

The rest of the band:

- Before a family is known (for example the Style module off, or a family the palette does not know), the band falls back to ADR-0063's `$primary` to `$primary-pressed` with `$primary-foreground` text.
- The band's steps are worked out again on Open and on Refresh (`readTitleBand`), which sets only what changed.
- The close icon stays `outline-neutral`. In dark mode its face can match the band (mahogany 1:1), but its `$foreground` glyph reads 3:1 or better at every point of every band.

### 5. The mode toggle is the library's icon Switch (amends ADR-0057 and ADR-0063 where they describe the theme bar)

**In the library** (`Components/Switch.lua`, `Styles/Base/Switch.lua`, `Core/Icons.lua`, `Core/Theme.lua`; all since contract 0.8):

- **Props.** `onIcon` and `offIcon` (icon names; `false` or nil for none), `tone = "primary" | "secondary"` (default primary), and a new size `lg` (a 21-unit well; 1.75 rem at 12 units a rem). Icons are 9 units at `sm`, 11 at `md`, 12 at `lg`.
- **Geometry, only when an icon is set.** The well is twice as wide as it is tall; the dome thumb is the well's height + 2 units, flush with the left end when off and the right end when on. Without icons a Switch is exactly as before.
- **Icons.** The thumb carries the icon of the current state (checked shows `onIcon`), as its child, so it rides the slide and jumps with it under reduced motion. The well shows the other icon at the empty end, `height * 3/14` in from the edge. Frame levels keep the well icon under the thumb and the thumb under its icon. An unknown icon name is reported once and not drawn.
- **Two new icons**, `sun` (a disc made of two rings and a centre line, plus 8 rays; 29 lines) and `moon` (one closed crescent; 19 lines), as line strokes on the 24-unit grid. The set has 11 icons.
- **New opaque theme roles** at the end of `Theme.DERIVED`, for every mode and family: `switch-well-secondary`, `-border`, `-on`, `-on-border` (the secondary slot's family with vanishs-vault's mixes: 45 with 25 at 55%, 50 with 40 at 55%, 40 with 20 at 60%, 45 with 35 at 60%, the same in both modes); `switch-well-icon`, `-on`, `switch-well-icon-secondary`, `-on` (neutral-95 at 58% premixed over the well, so crossing strokes do not show darker spots); `switch-icon-thumb` (neutral-90), `switch-icon-thumb-border` (white 72% over neutral-90 darkened 8%) and `switch-thumb-icon` (neutral-35, 3:1 or more on the dome).
- **The dome** is the `iconThumb` part: the rim, a soft centre glow and a top gloss in white (BLEND), and the existing drop shadow. A host that overrides `parts.thumb` does not reach the dome; it overrides `iconThumb`.

**In VaultUI** (`Core/Window.lua`):

- The theme bar's Dark and Light Tabs are replaced by `VCL.Switch(titleBar, { size = "lg", tone = "secondary", onIcon = "moon", offIcon = "sun", checked = VCL.GetMode() == "dark", onCheckedChange })`. Checked means dark: a sun on the thumb in light mode, a moon in dark mode. The secondary well is the web's strawberry, which for us is the player's Secondary color.
- It sits `RIGHT` of the close button's `LEFT` at -16, centred on the bar. A click runs the same `setMode` as the tabs did: `Style.Set("mode")`, then `Window.Refresh`, so the mode is saved per profile. It is disabled while the Style module is off. Refresh calls `SetChecked` only when the mode changed elsewhere, because `SetChecked` stops a slide in progress. `Window.ThemeBar()` still returns `{ swatch, mode }`.
- The Appearance page keeps its own Dark and Light segmented Tabs for now (section "Consequences").

## Consequences

- **What only the game can show:**
  - After a fresh client start, whether the first `/vui` draws every nav label with no click, and whether pages first opened later show their labels within about a second. If labels still draw empty, the next step is a repaint that sets a different font and then the wanted one, which is what a click does. We did not add it, because the same-font repaint is what fixed the selected tab in ADR-0062.
  - Whether the client really loads glyphs per size, or per pixel size after the UI scale ([research 22](../research/22-select-dropdowns.md), Open questions).
  - How the darker bands look: gold and turquoise get 25 to 10, amber, lime and the greens 30 to 10, which may read as nearly flat. That the band really runs light at the top and dark at the bottom.
  - How the icon switch looks on the band: the secondary well against each accent, the dome's 1-unit overhang inside the 44-unit bar, the sun and moon at 12 units, and the thumb icon riding the slide.
  - How xl gradient headings look in the display font on `$card`, the spacing between sections now that headings are taller, six group headings in the Fonts list, and whether `|n`, textures and links look right inside a gradient heading.
- **Open risks:**
  - A font string first painted while hidden and shown more than about 60 s later gets no repaint. A font string that takes an already finished key while hidden is not tracked. A UI scale change creates new pixel sizes that our size keys do not see. The warm-up still runs at one size.
  - Each new (path, size, flags) costs one repaint 0.5 s after its first use.
  - The title band, the switch and the nav heading refresh only on Open and Refresh. A plugin that calls `VCL.SetMode` directly, or the `vaultui.set*` named commands in `Modules/Style.lua` (which call `Style.Set` without `Window.Refresh`), or the kernel turning the Style module off, leaves them stale until the next refresh. The fix is for `Modules/Style.lua`'s `OnDisable` and those commands to call `ns.Window.Refresh()`; not done in this change.
  - `Core/Version.lua`'s `VCL_NEEDS` does not check `GradientText` or the Switch's icons. A contract 0.8 library from before these amendments would open the window with plain nav headings, unknown-variant reports for headings and a Switch with no icons. Adding `"GradientText"` there closes it.
  - Gradient escapes ignore a text part's `brightness`; nothing uses the two together today. An unknown Switch `tone` falls back to primary without a report.
  - A heading on any background but `$background` needs `on` set by its caller, or its light-mode contrast is measured against the wrong color.
  - The owner's point 3 may also mean the Appearance page's Dark and Light group. The brief read it as the title bar's; ask the owner.
- Contract 0.8 grows again, in place (never released): the Text props, `GetPlainText`, `VCL.GradientText`, the text part's `stops`, the Switch props, size `lg`, parts `iconThumb`, `thumbIcon` and `wellIcon`, the icons `sun` and `moon` in `VCL.IconName`, and the new roles. `contract08_spec.lua` does not yet check the new role names in the contract text.
- Specs: `tests/VaultComponentsLib/paint_spec.lua` (four first-use specs), `text_spec.lua` (gradient, heading variant, `VCL.GradientText`, escapes, stray bytes), `icons_spec.lua`, `theme_spec.lua`, `switch_spec.lua` (nine icon-switch specs); `tests/VaultUI/window_spec.lua` (the mode switch, nav heading, page titles, every page's headings, the band per family, hex accents, the swatch frame), `pages/fonts_spec.lua`, `pages/components_spec.lua`, `pages/palette_spec.lua` and `pages/textures_spec.lua`. Totals at the end of the session: VaultComponentsLib 688 passed, VaultUI 420 passed, none failed.

## Alternatives considered

### The empty labels

- **Keep path keys and warm every size at login.** Lost: the warm-up would need the font tokens and the UI scale, which `Core/Fonts.lua` does not have, and it would still miss sizes a host sets.
- **Repaint every font string a little after every paint.** Lost again (as in ADR-0062): it doubles every restyle for a first-use problem.
- **Repaint by setting another font and then the wanted one.** Kept in reserve: it is what a click does, but the same-font repaint already fixed the selected tab, so it is the next step only if the game shows labels still empty.
- **Repaint hidden font strings at once.** Lost as the only path: whether a hidden string loads glyphs is unknown, and waiting until it shows costs nothing either way.

### Headings

- **Keep the gradient in VaultUI's `Kit.GradientText`.** Lost: the owner wants it wherever a heading shows; in the library, other AddOns get it and it follows the mode with every repaint.
- **A gradient texture masked by the text.** Lost for the reason in ADR-0062: WoW cannot mask a texture with a font string.
- **Gradient headings on the title band too.** Lost: the band is the accent itself, so accent-colored letters on it would not read.

### The title band

- **Step 90 text on 45 to 25 for every family.** Lost: it misses 4.5:1 for 23 of 30 families; gold and turquoise miss it even with white text.
- **Keep `$primary` to `$primary-pressed`, left to right.** Lost: the owner found it too light and asked for top to bottom.
- **A fixed azure band.** Lost: the window follows the accent (ADR-0063).
- **A darker band for every family (for example 30 to 10).** Lost: it darkens families that read well at vanishs-vault's own steps; the rule keeps 45 to 25 wherever it works.

### The mode toggle

- **Restyle the Dark and Light Tabs for the band.** Lost: the owner asked for vanishs-vault's toggle.
- **A Switch in VaultUI only.** Lost: a mode switch is useful to any AddOn, and the icons and roles belong with the theme.
- **Primary tone for the well.** Lost: it would sit on an accent band in the accent's own colors; the web uses the secondary family.
- **Translucent well icons.** Lost: crossing strokes show darker spots; premixed opaque colors do not.
