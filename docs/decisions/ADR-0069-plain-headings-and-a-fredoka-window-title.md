# ADR-0069: Plain headings and a Fredoka window title

- **Status:** Accepted
- **Date:** 2026-12-20
- **Decided by:** Owner (the request), agent (the details, reversible)
- **Related:** [ADR-0062](ADR-0062-window-and-style-feedback-round.md) (amended), [ADR-0064](ADR-0064-headings-header-gradient-and-mode-switch.md) (amended), [ADR-0066](ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md) (amended), [ADR-0067](ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) (amended), [the in-game checklists](../agents/in-game-smoke.md)

## Context

On 2026-12-20 the owner looked at the VaultUI window and wrote:

> The AddOn Title in the header should be using Fredoka. Remove the gradient from the headings. White/Black should do fine. With the gradient dividers the gradient text is just too much.

Where things stood:

- ADR-0064 made every VaultUI heading the library's gradient heading: `VCL.Text` `variant = "heading"`, whose Base recipe (`Styles/Base/Text.lua`) colors the text letter by letter `$primary` to `$secondary` to `$tertiary`. The navigation's "Developer" heading used `VCL.GradientText` under `pcall`, with the plain words kept in the item's `plain` field as a fallback. ADR-0062 started that gradient on the nav heading.
- ADR-0066 added a gradient divider under every heading and a gradient Separator under the nav heading, and put the same colors behind the selected nav item (`NAV_SELECTED_STOPS`).
- The window title "VaultUI" was `xl` in the body (sans) font, in the title band's text step (ADR-0064, ADR-0066).
- ADR-0067 made Fredoka SemiBold the `display` font token's default in VaultUI's Style module (the game font on ruRU, koKR, zhCN and zhTW).
- A style registered with `VCL.RegisterStyle` can carry `components`, merged over Base's recipes by VaultComponentsLib's `Core/Style.lua`; in a recipe `stops = false` removes Base's field.

## Decision

### 1. Headings are plain `$foreground`

- We will draw every VaultUI heading in solid `$foreground`: white in dark mode, near-black in light mode. Size `xl` and the `display` font (Fredoka by default) stay.
- **In the VaultUI style.** `Modules/Style.lua` registers the VaultUI style with `components = COMPONENTS`, which overrides one recipe: the Text heading variant's text part gets `stops = false` and `color = "$foreground"`. Every heading under VaultUI's style is plain, other AddOns' headings included.
- **In `Kit.Heading`.** It also passes `parts = { text = { stops = false, color = "$foreground" } }`, so page titles, section headings (`Kit.Section`) and the Fonts page's pooled group headings are plain under any global style, the library's Base (the Style module off) included.
- **The nav group heading** is the plain `L["Developer"]` (`{ heading = L["Developer"] }`, no `plain` field), colored by `HEADING_PARTS` (`{ heading = { fontSize = "xl", font = "display", color = "$foreground" } }`). `headingText`, `HEADING_STOPS`, `HEADING_ON` and the `pcall` fallback are removed.
- **The gradients that stay.** The divider under each heading (`divider = true` in `Kit.Heading`), the nav heading's gradient Separator, and `NAV_SELECTED_STOPS` behind the selected nav item do not change.
- **The library does not change.** Base's heading recipe (gradient stops), `VCL.GradientText` and `VCL.ReadableGradient` stay as they are: the gradient heading is still the library's default for third-party styles.
- **The contract check.** VaultUI no longer calls `VCL.GradientText`, so it leaves `VCL_NEEDS` (`Core/Version.lua`). `ReadableGradient` stays: it stands for Tabs' `selectedGradient`, the Text divider and the Separator's gradient variant.
- **Contrast.** `$foreground` meets 4.5:1 on `$card` and `$background` by the theme's contrast rules; the specs check it for the headings in both modes.

### 2. The window title is in the display font

- The title "VaultUI" in the title band draws in `font = "display"` (Fredoka SemiBold by default; the game font on ruRU, koKR, zhCN and zhTW). Its size (`xl`) and color (the band's text step from `Window.TitleBand`) stay.
- `titleParts(color)` in `Core/Window.lua` builds the title's parts with the font every time, so the band's repaint (`readTitleBand`, on Open, Refresh and color or mode changes) never drops it.
- The version next to it stays in the body font (`versionParts(color)`).
- The title is not a heading: it has no divider.

## Consequences

- The headings read calmly next to the gradient dividers; the accent colors show in the dividers, the title band and the selected item instead.
- VaultUI's style now carries a component recipe override, the first. Later per-style looks can go in the same `COMPONENTS` table.
- A third-party AddOn's heading under VaultUI's style is plain too. Under Base (VaultUI's style off) its heading keeps the library's gradient; VaultUI's own headings stay plain either way.
- An older contract 0.8 library without `VCL.GradientText` no longer keeps the window shut.
- **This amends ADR-0062 and ADR-0064** (gradient headings, the nav heading through `VCL.GradientText`, the title in the body font) **and ADR-0066** (`GradientText` in `VCL_NEEDS`). ADR-0066's dividers and selected-item gradient stand. **It extends ADR-0067:** the `display` token, Fredoka SemiBold by default, now also draws the window title, not only the headings; the ruRU, koKR, zhCN and zhTW fallback to the game font applies to the title too.
- **What only the game can show:** that the headings read white (dark) and near-black (light) in Fredoka with the divider under them, and that "VaultUI" in the title band draws in Fredoka on every band color while the version stays in the body font.

## Alternatives considered

- **Change Base's heading recipe in VaultComponentsLib.** Lost: the gradient heading is the library's documented default for third-party developers (contract 0.8); the owner asked about VaultUI's look.
- **Only `Kit.Heading`, no style override.** Lost as the only fix: other headings drawn under VaultUI's style (the nav heading part aside) would keep the gradient. Kept as a second layer so VaultUI's headings stay plain with the Style module off.
- **`$muted-foreground` or the accent as the heading color.** Not asked for; the owner named white and black, which is `$foreground` in each mode.
- **The title as a `Kit.Heading` on the band.** Lost: a heading brings a divider and `$foreground`, which does not follow the band's text step.
