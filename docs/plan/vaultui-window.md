# The VaultUI window: build spec

- **Status:** accepted by the owner, 2026-12-18 (ADR-0040); revised the same day after two reviews (section 14). U0 and U1 are built.
- **Decisions:** [ADR-0040](../decisions/ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md).
- **Checked against:** client 1.60.1 (Interface 16001), Blizzard's UI source at the repository's pin, and `bun run api` (docs build 1.60.1.71427).
- **Public API changes:** VaultComponentsLib contract 0.6 to 0.7, and VaultUI plugin API 0.1 to 0.2. Both are additions only. Since [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md), VaultUI's plugin API is 0.3 and it needs VaultComponentsLib contract 0.8 (`ns.VCL_CONTRACT`, checked at load through eight 0.8 functions).

This spec tells each build unit what to make. The unit briefs point at its section numbers. "Verified" means checked on 2026-12-18 with `bun run api` or in the pinned Blizzard source; "probe" means only the game can tell (section 13).

## 1. Scope

### 1.1 What is built

- **Lightning Bug's close icon** (section 7). It is built first: it needs nothing from the other units.
- **The window**, in VaultUI's core: a title bar with a theme bar (accent and mode) and a close icon, navigation, ten pages, Escape, dragging, and a saved position and page (section 3).
- **Ten pages** under `addons/VaultUI/Pages/`. Appearance, Motion and About are for every player. Palette, Textures, Gradients, Class colors, Media, Components and Testing are developer pages, listed under a "Developer" heading only while the account-wide "Show developer pages" switch is on (sections 3.4 and 4).
- **VaultComponentsLib contract 0.7:** Surface, Text, Separator, IconButton, Switch, Slider, Input, Tabs (with TabsTrigger) and ScrollArea; eight icons drawn as line strokes, with no texture files; `forceStates`, `iconSize` tokens, `VCL.IsRestricted`, `VCL.TextureList`, `VCL.IconNames`, the `VCL.WidgetBase` contract class (section 5). The library's `/vcl` command was removed in contract 0.7 ([ADR-0044](../decisions/ADR-0044-one-slash-command-vui-and-none-in-the-library.md)); `/vui gallery` opens the gallery.
- **A fix to VaultComponentsLib's restriction queue:** it no longer runs queued calls inside `ADDON_RESTRICTION_STATE_CHANGED` (section 5.2).
- **Two new Style settings,** mode and reduced motion (section 6).
- **Slash and launcher changes** and the named command `vaultui.openWindow`, which makes VaultUI's plugin API 0.2 (section 3.6).

### 1.2 Not in this version

- Resizing the window or remembering a size.
- A public page API, plugin pages, and a `vaultui.style.changed` hook point.
- An entry in Blizzard's Settings panel and a game-menu button (PLAN Phase 4; each needs its own probe).
- Checkbox, Select (since specified in [select-and-swatch-picker.md](select-and-swatch-picker.md), ADR-0054), Tooltip, Popover, Dialog, Toast, VirtualList, Stack, TabsContent, Icon as a component of its own, and icons drawn from texture files.
- Moving keyboard focus between controls (Tab, arrow keys) and gamepad navigation.
- A Switch thumb animation, a vertical Slider, a multi-line Input, and a scroll callback on ScrollArea.
- Turning modules on and off, or managing profiles, from the window. About lists their state; `/vui profile` stays.
- Escape for Lightning Bug's window: a later change, after probe P1 passes.
- The deprecation warnings of ADR-0034. They come in PLAN Phase 8 and will read the developer-mode setting this change adds.

## 2. Rules every unit follows

- **Lua 5.1, Interface 16001.** Check every API with `bun run api <name>` or `bun run api:grep <pattern>`. Undocumented FrameXML globals (Blizzard's own Lua, such as `SpellIsTargeting` or `Menu.GetManager`) are read in `.cache/wow-ui-source` and always guarded with a `type(...)` check and `pcall`.
- **Taint (ADR-0016).** Never write a field onto a Blizzard frame or into a Blizzard table. `GameTooltip` is only called; `Menu`, `StaticPopup_ForEachShownDialog`, `LOCALIZED_CLASS_NAMES_MALE` and the frames in section 3.7 are only called or read. Nothing in this spec needs a WoW hook (`hooksecurefunc`), a secure template or a named frame. `HookScript` is used on our own frames only. The one Blizzard template used is `BackdropTemplate`, on frames we create (Media page): that copies no code.
- **Behaviour props (ADR-0008).** Every callback prop takes a function or a named command, `{ command = "owner.name", args = { ... } }`. Use the Button's pattern: `ns.Commands.Kind` checks the value; a wrong value is reported and leaves the control disabled; an unregistered command leaves it disabled until `ns.Commands.Watch` sees it registered. Run it with `ns.Commands.Invoke(prop, widget, details)`. Callbacks run for the player's own actions only; setters never call them.
- **Secret values.** No new component shows combat data. Text shows its `text` prop with `ns.Secrets.ShowText`; never measure a font string unless `ns.Secrets.CanMeasure` says so. Values from combat APIs (the casting check in section 3.7) are tested with `VCL.Secrets.IsSecret` before any comparison.
- **Opaque state fills (ADR-0025, ADR-0039).** Hover and pressed fills use the theme's `-hover` and `-pressed` tokens, never a see-through fill such as `$primary/90`.
- **Borders and rings are square.** The box painter does not mask them. A round part (radius `full` with `mask = true`) uses fills only, with no border or ring.
- **Text sizes.** The library's `sm` (10 units) is small for WoW (`Styles/Base.lua` says so). In the window: `base` (12) for labels, captions and body text; `lg` for section headings; `xl` for titles (since [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md) every title and section heading is a heading Text, `variant = "heading"`: `xl`, `display`, the `$primary` to `$secondary` to `$tertiary` gradient; since [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md) plain `$foreground`, the gradient divider kept); `sm` only for ids, paths, version numbers and column heads; `xs` only in the Text size sample.
- **Localisation.** Every string a VaultUI player sees goes through `L`, with the exact English text from section 8. Product names (VaultUI, VaultComponentsLib, Lightning Bug, LibSharedMedia) are not translated. VaultComponentsLib and Lightning Bug have no locale table; their few new strings stay English.
- **Sources (ADR-0019, ADR-0021).** Our own code only. Never copy from Blizzard, DaylightUI, EllesmereUI or community libraries; never open ElvUI.
- **Public API (ADR-0034).** The contract files are the source of truth. Change them in the same unit as the code. Mark every addition "since contract 0.7" (VaultComponentsLib) or "since plugin API 0.2" (VaultUI).
- **No new globals.** Nothing in this spec adds one. Window, pages and helpers live in VaultUI's private namespace `ns`.
- **No `OnUpdate` scripts.** Use `C_Timer.After` and script handlers.
- **Props tables.** A widget keeps the props table it is given and changes it in `SetProps`, as Button does. Pass each widget a fresh table.
- **Tests.** Every unit adds or updates headless specs (section 11) and runs `bun run check` before it reports. A stub method missing from section 11.2's list: add it to that one test frame inside your own spec (an instance field overrides the stub's method), and name it in your report. Do not edit files your unit does not own.
- **Git.** No git write commands. Commits are the owner's.

## 3. The window

### 3.1 Files

| File | Holds |
| --- | --- |
| `addons/VaultUI/Core/WindowKit.lua` | `ns.WindowKit`: layout helpers for pages (section 3.12) |
| `addons/VaultUI/Core/Window.lua` | `ns.Window`: the frame, title bar, theme bar, navigation, developer mode, page registry and page host, open, close, toggle, saved position, refresh, and the `vaultui.openWindow` command (sections 3.2 to 3.11) |
| `addons/VaultUI/Core/WindowKeys.lua` | `ns.WindowKeys`: Escape (section 3.7) |
| `addons/VaultUI/Pages/<Name>.lua` | One page each. Calls `ns.Window.AddPage(spec)` when it loads |

They load after `Modules\Style.lua` and before `Core\Slash.lua` (section 9.2). Nothing is built at load: the window is built the first time it opens, and each page the first time it shows.

### 3.2 Layout

All sizes are UI units. Positions are offsets from the window's top-left corner, x to the right and y downward.

```text
+------------------------------------------------------------------------------------+
| VaultUI  version x.y.z, plugin API 0.2          (<) [#] (>)  [ Dark | Light ]  (X) |  title bar, 44 tall
+------------------------------------------------------------------------------------+  separator at y 44
| Appearance        | Appearance                                                     |
| Motion            | Colors and light or dark mode. ...                             |  page header, 60
| About             |----------------------------------------------------------------|
| DEVELOPER         | controls band: rows 32 tall, 10 apart                          |
| Palette           |----------------------------------------------------------------|
| Textures          | scrolling body: the live examples                            | |
| ...               |                                                              | |
+------------------------------------------------------------------------------------+
```

| Element | Position | Size |
| --- | --- | --- |
| Window | centred on `UIParent` until moved | 880 x 580 |
| Title bar (the drag handle) | top edge, full width | 880 x 44 |
| Title "VaultUI" | x 16, centred in the title bar | Text, size `xl` |
| Version | left edge 8 right of the title, bottoms aligned | Text, size `sm`, tone `muted` (since ADR-0063 `$primary-foreground`, like the title) |
| Close button | right edge 9 in from the window's, centred in the title bar | IconButton, size `sm` (26 x 26), `outline-neutral` since ADR-0063 |
| Mode tabs | right edge 16 left of the close button, centred | Tabs, `segmented`, size `sm` (28 tall); since ADR-0064 the mode Switch, `lg`: a 42 x 21 well and a 23-unit dome; since [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md) its track is framed in the band's text color on a dark-text band |
| Accent swatch | Removed by [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md): Appearance is the sidebar's first item. Before: right edge 12 left of the mode tabs (since ADR-0064 the mode Switch), centred | `Kit.SwatchButton`, 20 x 20 (since ADR-0057; the "Previous accent" and "Next accent" IconButtons on either side of a 16 x 16 swatch are gone) |
| Title separator | y 44, full width | 1 physical pixel (since ADR-0057 the Separator's `DEFAULT` thickness: 1.5 units, snapped to whole pixels; since ADR-0063 the `glow` variant) |
| Navigation | top-left (12, 56) | 168 wide, to y 568. Since [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md) the Tabs sit in a `VCL.ScrollArea` 180 x 512 at (12, 56), whose 12-unit gutter ends at x 192 (section 3.4) |
| Navigation separator | Removed by ADR-0063: the body's `$card` shade, from x 192, marks the edge | none |
| Page area | top-left (204, 56), bottom-right 12 in from the window's | 664 x 512 |

Inside the page area:

| Part | Top-left in the page area | Size |
| --- | --- | --- |
| Page title | (0, 0) | Text, size `xl` (since ADR-0064 `Kit.Heading(pageFrame, title, "$card")`, `page.title`; since [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md) `Kit.Heading(pageFrame, title, "$card", 664)`, with a gradient divider 664 long under it; title and divider take about 22 units, so the description stays at y 24) |
| Page description | (0, 24) | Text, size `base`, tone `muted`, wrapping at 664; two lines at most |
| Controls band | (0, 60) | 664 x `controlsHeight` |
| Controls separator | (0, 60 + `controlsHeight` + 8) | 664 wide, 1 pixel; only when `controlsHeight` is above 0 (since ADR-0063 the `glow` variant, `page.separator`) |
| Body (ScrollArea) | (0, 60 + `controlsHeight` + 16), or (0, 60) without controls | 664 wide, to the bottom of the page area |
| Body content | the ScrollArea's content frame | 652 wide (664, less the ScrollArea's 12-unit gutter) |

The controls band holds rows. Row *n* (counting from 1) starts at y `(n - 1) * 42` in the band and is 32 tall. A row has a label column 96 wide (Text, size `base`, centred vertically), then its controls from x 104, 8 apart: 560 units for controls. `controlsHeight` is `rows * 32 + (rows - 1) * 10`: 0, 32, 74, 116 or 158. Every row in section 4 was checked against the 560 units, and every body row against the 652.

### 3.3 Title bar, theme bar and frame

> Changed 2026-12-19 by [ADR-0063](../decisions/ADR-0063-the-vaultui-window-as-a-card.md): the window is a card. `VCL.Surface(UIParent, { variant = "window", border = { width = { units = 2 }, color = "$primary" }, shadow = { offsetX = 0, offsetY = 10, blur = 36, spread = 4, color = "black/60" }, parts = { root = { layers = <two layers> } } })`. Layer 1, the title band: inset `{ 0, 0, 0, 580 - 44 }`, a linear gradient at angle 90 from `$primary` (left) to `$primary-pressed` (right). Layer 2, the body shade: inset `{ 192, 44, 0, 0 }`, `$card`; the sidebar keeps the window's `$background`. The window's inner mask rounds both. The title and version use `parts = { text = { color = "$primary-foreground" } }` (4.5:1 at every point of the gradient for every V2 family and hex accent, both modes). The close icon is `outline-neutral`, not `ghost`. The swatch button passes `restFrame = "$primary-foreground"` and `hoverFrame = { color = "$primary-foreground", width = "thick" }` instead of the `$ring` hover. The title separator is `VCL.Separator(window, { variant = "glow", length = 880 })` at (0, -44). `Window.Chrome()` returns `{ titleBar, title, version, titleSeparator, titleBand, bodyShade }` for specs. The bullets below show the design before this change where they differ.
>
> Changed 2026-12-19 by [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md):
>
> - **The title band** (layer 1) is `{ kind = "linear", angle = 180, stops = { { <family>-<top>, 0 }, { <family>-<bottom>, 1 } } }`: top to bottom in the accent's own family (the family of the style's `$primary` reference; `vaultuiaccent` for a hex accent), step 45 to step 25 in both modes. The title, the version and the swatch's frames (`kit` `SwatchButton:SetFrames(rest, hover)`, thick on hover) use the family's step 90. `Window.TitleBand(family)` returns `{ top, bottom, text }`: text 90, then 95; where neither reads 4.5:1 at all 33 points of the band, the band moves down 5 steps (bottom at least 10) and the text steps are tried again (ADR-0064 has the table per family). `readTitleBand` sets it on Open and Refresh, only what changed. Before a family is known the band is `$primary` to `$primary-pressed` with `$primary-foreground` text, as ADR-0063.
> - **The mode** is `VCL.Switch(titleBar, { size = "lg", tone = "secondary", onIcon = "moon", offIcon = "sun", checked = VCL.GetMode() == "dark", onCheckedChange = <setMode> })` at `RIGHT` of the close button's `LEFT`, -16, 0. Disabled while the Style module is off; `Refresh` calls `SetChecked` only when the mode changed elsewhere. The Dark and Light Tabs below are gone.
>
> Changed 2026-12-19 by [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md): the accent swatch is gone. The title bar holds the title, the version, the mode Switch and the close icon; the Switch and the close icon keep their `RIGHT` anchors with no vertical offset, so both stay centred. `ThemeBar()` returns `{ mode }`. `Kit.SwatchButton`, `SWATCH_SIZE` and the swatch-frame painting in `readTitleBand` are deleted. The swatch bullet below is history.
>
> Changed 2026-12-19 by [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md): `Window.TitleBand(family)` returns `{ top, bottom, text, dark }` and tries, in order, 45 to 25 with text step 95 then 90 (light text), 65 to 45 with step 05 then 10 (dark text, `dark = true`), and 70 to 50 with step 05 then 10. The first text that reads 4.5:1 at all 33 points wins. A family that passes none (coral, of the 30) falls back to ADR-0064's rule: the light band moves down 5 steps at a time with the light text steps (coral: 40 to 20, step 95). Steps are referenced as `%s-%02d` (`gold-05`). Results: 14 families on 45 to 25, 12 on 65 to 45, wheat, rose and slate on 70 to 50, coral on 40 to 20; ADR-0066 has the table and the measurements. On a dark-text band, `paintModeFrame` (run on build and whenever the band changes) sets the mode Switch's `parts = { track = { frame = { width = "DEFAULT", color = <text step> } } }`; on a light-text band it clears it. The close icon is unchanged.

- The window is `VCL.Surface(UIParent, { variant = "window" })`, sized 880 x 580, with `SetFrameStrata("HIGH")`, `SetToplevel(true)`, `SetClampedToScreen(true)`, `SetMovable(true)` and `EnableMouse(true)` (clicks never fall through to the game world). All verified.
- The title bar is a plain child frame across the top, 44 tall, with `EnableMouse(true)` and `RegisterForDrag("LeftButton")`.
- Title: `VCL.Text` with the text "VaultUI", size `xl`. Since [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md) the title passes `parts = { text = { color = <band text>, font = "display" } }` (Fredoka by default), on every repaint; the version stays in the body font. Version: `VCL.Text` with `string.format(L["version %s, plugin API %d.%d"], ns.VERSION, ns.API_MAJOR, ns.API_MINOR)`, size `sm`, tone `muted`.
> Changed 2026-12-19 by [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md) ([web-look.md](web-look.md) section 5.10, as [select-and-swatch-picker.md](select-and-swatch-picker.md) section 10 proposed): the previous and next accent arrows are gone, and the swatch is a button that opens the Appearance page. `Kit.StepFamily` went with its last caller. The window is a `window` Surface with rounded `xl` corners and a 1.5-unit `$border` frame.

- **Theme bar,** so the mode can change while any page shows, and the colors are one click away:
  - The swatch: `Kit.SwatchButton(titleBar, "$primary", 20, { tooltip = L["Change colors"], onClick = <runs guard:Call(Window.ShowPage, "appearance")> })`: our own Button holding a `Kit.Swatch` that fills it. `OnEnter` shows `GameTooltip` "Change colors" (`ANCHOR_BOTTOM`) and sets the swatch's frame to `$ring`; `OnLeave` clears the frame color and hides the tooltip if this button still owns it. Only a left-click runs `onClick`. It repaints itself.
  - Mode: `VCL.Tabs(titleBar, { variant = "segmented", size = "sm", items = { Dark (`dark`), Light (`light`) }, value = VCL.GetMode(), onValueChange = <runs Style.Set("mode", value), then ns.Window.Refresh()> })`.
  - While `ns.Modules.Style` is missing or `Style.IsOn()` is false, the mode Tabs are disabled; the swatch stays enabled and still opens Appearance, which explains that the Style module is off. `ns.Window.Refresh()` reads them again: the mode tabs get `SetValue(VCL.GetMode())`, so a mode another AddOn sets with `VCL.SetMode` shows at the next refresh (`/vui mode` refreshes the window itself).
- Close: `VCL.IconButton(titleBar, { icon = "x", label = L["Close"], variant = "ghost", size = "sm", onClick = <closes the window> })`. `ghost` suits the window: its own background is the theme's.
- The close button and the theme bar sit two frame levels above the title bar, so a click on them never starts a drag.
- A horizontal `VCL.Separator` under the title bar.

### 3.4 Navigation and developer mode

- `VCL.Tabs(window, { orientation = "vertical", variant = "nav", width = 168, items = <pages>, value = <current page>, onValueChange = <shows the page> })`.
- Items: the `settings` pages by `order`; then, only while developer mode is on, `{ heading = L["Developer"] }` and the `developer` pages by `order`. Each item's `value` is the page id and its `label` the page title.
- **Group headings** (changed 2026-12-19 by [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md)). The Tabs get `parts = { heading = { fontSize = "xl", font = "display" } }`: 17 units in VaultUI's heading font, two type-scale steps above a tab label (`base`, 12), still inside the 24-unit heading row. The heading item is `{ heading = <colored text>, plain = L["Developer"] }`: `Kit.GradientText` colors each visible letter along `$primary`, `$secondary`, `$tertiary` (resolved from the current style's `Tabs` tokens), mixed in OKLCH. On a light background (luminance 0.5 or more) each stop below 3:1 against `$background` is darkened 0.02 OKLCH lightness at a time until it reaches 3:1 (amber's light primary, `#dca707`, is 2.06:1; the default accent is azure since ADR-0062). If a stop does not resolve or building the text fails, the heading shows `plain`. `Open` and `Refresh` build the headings again and call `SetItems` only when a heading's text changed.
  - Changed 2026-12-19 by [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md): the colored text comes from the library, `VCL.GradientText(L["Developer"], { "$primary", "$secondary", "$tertiary" }, { on = "$background" })`, under `pcall` with the plain words as the fallback. `Kit.GradientText` is deleted.
  - Changed 2026-12-19 by [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md): a gradient `VCL.Separator(nav, { variant = "gradient", orientation = "horizontal", length = 180, on = "$background" })` sits under the group heading, anchored to the heading's font string at its `TOPLEFT` (x back to the list's left edge, 22 down), so it scrolls and hides with it (`Window.NavigationDivider()`). The x offset is read from `nav.vcl.headings`, a library internal, when the items change.
  - Changed 2026-12-20 by [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md): the heading item is the plain words, `{ heading = L["Developer"] }`, in `$foreground` (`parts = { heading = { fontSize = "xl", font = "display", color = "$foreground" } }`). There is no `VCL.GradientText` call, `pcall` fallback or `plain` field. The gradient Separator under it stays.
- A vertical `VCL.Separator` at x 192. Removed by [ADR-0063](../decisions/ADR-0063-the-vaultui-window-as-a-card.md): no divider beside the navigation.
- **The selected item** (changed 2026-12-19 by [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)): the Tabs get `selectedGradient = NAV_SELECTED_STOPS`, `{ { "$primary", 0 }, { "$secondary", 0.4 }, { "$tertiary", 0.7 }, { "#000000", 0.85 }, { "#000000", 1 } }`, the same in light mode. The selected row is that gradient, left to right, under its label; the wash and the `$primary` indicator bar go. The library chooses the label (`VCL.ReadableGradient`): always white here, with the colored stops darkened in OKLCH in 169 of the 180 combinations measured. The mark on a section link is unchanged.
- **Section links** (changed 2026-12-19 by [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md)):
  - Confirmed by [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md) (the owner asked for exactly this): links show only under the current page; `sections_spec.lua` checks every real page after page and link clicks, Refresh, a mode change, reopening and `about#window`.
  - A page spec may declare `sections = { { id = "buttons", title = L["Buttons"] }, ... }`, in the order they show (section 3.11). The page's build binds each id with `Kit.Section(stack, title, caption, sectionId)` or `Kit.BindSection` (section 3.12).
  - A page with two or more sections lists them under its own item, only while it is the current page, as Tabs sub-items (`{ value = "<pageId>#<sectionId>", label = title, indent = 1 }`). Every page's links at once would be 1714 units tall with developer pages on, against 512; the current page's alone reach 699 (Components). `sections_spec.lua` measures and prints both.
  - The Tabs sit in a `VCL.ScrollArea` (180 x 512 at (12, 56); `Window.NavigationArea()`). After each page change it scrolls so the current page's item and its links are in view, estimating rows from Base's heights (item 32, sub-item 26, heading 24, gap 3) scaled to the list's real height. Its bar shows only when the list is taller than 512.
  - A link click runs `Window.ShowSection(pageId, sectionId)`: the page shows (built if needed), then `body:SetScroll(offset)` at once, clamped by the ScrollArea; the offset is the heading's TOPLEFT anchor chain up to the content, else the difference of `GetTop` values after secret checks. The list's value goes back to the page and the link is marked (`SetMarked`), so a second click on the same link works.
  - The mark follows scrolling: `HookScript("OnVerticalScroll")` on `page.content:GetParent()` (the ScrollArea's ScrollFrame) marks the last section whose heading is within 24 units of the top of the body, else the first. A clicked link stays marked until the body moves. A page without links clears the mark.
- **Developer mode** is account-wide: `VaultUIDB.global.developerMode`, true or absent. It is off by default.
  - `ns.Window.DeveloperMode()`: true when `ns.DB.IsLoaded()` and `ns.DB.Global().developerMode == true`.
  - `ns.Window.SetDeveloperMode(on)`: when `ns.DB.IsLoaded()`, stores `true`, or removes the key when off. When the window is built, it gives the navigation its new items (`SetItems`). Turning it off while a developer page shows shows `about`.
  - The About page's "Show developer pages" switch calls it (section 4.3). PLAN Phase 8's deprecation warnings will read the same value.
  - `DB.Load` keeps unknown keys under `global`, so the saved-variables schema does not change.

### 3.5 Page frames and lifecycle

For each registered page the window keeps a record (internal):

| Field | Holds |
| --- | --- |
| `id`, `spec` | The page id and the spec it registered (section 3.11) |
| `frame` | A frame filling the page area; shown only while the page is current |
| `controls` | The controls band frame |
| `body` | The body `VCL.ScrollArea` |
| `content` | `body:GetContent()`, 652 wide |
| `kit` | `ns.WindowKit` |
| `state` | An empty table for the page's own choices this session |
| `built`, `failed` | Whether `build` ran, and whether it raised an error |

1. **First show:** the window creates the frame, header, controls band, separator and body, then runs `spec.build(page)`, then `spec.refresh(page)` when there is one.
2. **Each later show:** `spec.refresh(page)`.
3. **Hide** (another page shows, developer mode turns off, or the window closes): `spec.hide(page)` when there is one. Pages stop their animations there.
4. **Errors:** `build`, `refresh` and `hide` run through the page's guard, `ns.Errors.NewGuard("VaultUI page " .. id)`. An error reaches the error handler (Lightning Bug). After a failed build the body shows "This page failed to load. Lightning Bug has the details." and the page is marked failed; it is not built again until `/reload`. The window keeps working.

The window's own code runs through `ns.Errors.NewGuard("VaultUI window")`. Its events are registered with `ns.Events.Register(owner, event, fn)`, where `owner = { name = "VaultUI window", id = "vaultui", guard = <that guard> }`.

### 3.6 Opening and closing

- **A page is visible** when it is registered and either a `settings` page, or a `developer` page while developer mode is on.
- `ns.Window.Open(pageId)` builds the window on first use and shows it, at:
  1. `pageId` when it names a visible page;
  2. `about` when `pageId` names a developer page and developer mode is off. `ns.Window.Refused()` then returns that id, until another page is shown or developer mode turns on. The About page uses it (section 4.3);
  3. otherwise the saved page when it is visible, else `appearance`, else the first visible page in navigation order. With no pages at all, the page area stays empty.
- `ns.Window.Close()` hides it.
- `ns.Window.Toggle(pageId)` closes the window when it is shown and `pageId` is nil or already current; otherwise it opens it. It returns true when the window ends up shown, false when it was closed or could not open.
- **`/vui`:** a bare `/vui` runs `ns.Window.Toggle()`. When the window was closed before the call and is still not shown after it (building it raised an error, which the guard reported), it prints "The VaultUI window could not open. /vui help lists the commands." Nothing else is printed.
- **`/vui help`:** prints the version line (`handlers.version`), then the new help line from section 8. An unknown word prints the same. The other words do not change.
- **After `/vui accent`, `/vui surface`, `/vui mode` (ADR-0044) and `/vui profile <name>` succeed** (since [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md) also `/vui secondary`, `/vui tertiary` and `/vui background`, of which `/vui surface` is now an alias), `Core/Slash.lua` calls `ns.Window.Refresh()` when `ns.Window` exists.
- **Launcher:** `Launcher.Open` keeps calling `ns.RunSlash("")` for a left-click, which now toggles the window, and `ns.RunSlash("plugins")` for a right-click. The tooltip's second line becomes "Left-click: open or close the window". Update the file's header comment.
- **Sections** (since [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md)): `ns.Window.Open(pageId, sectionId)` opens at a section; `pageId` may also be `"<page>#<section>"`. `vaultui.openWindow` takes `args.page = "appearance#motion"` or `args.section`. A section of a page that does not show is refused like the page (About shows, with no scroll).
- **Named command `vaultui.openWindow` (since plugin API 0.2).** `Core/Window.lua` registers it when it loads with `ns.VCL.RegisterCommand("vaultui.openWindow", def)`, with the label "Open the VaultUI window" and the description "Opens the VaultUI window, at the page args.page names when there is one.". `run(args)` takes `args.page`, a page id (optional; anything that is not a string is ignored), and runs `ns.Window.Open(page)` through the window's guard. It never closes the window. It returns nothing: `VCL.RunCommand` reports only whether a command ran without an error, so the contract promises no result. `VCL.HasCommand("vaultui.openWindow")` is how other AddOns check for it.
- **The surface it belongs to.** ADR-0034 lists VaultUI's named commands as their own surface. Until that surface has its own number, the plugin API number covers it, as `contracts/VaultUI.lua` already lists `vaultui.setAccent` and `vaultui.setSurface`. The page ids in section 3.11 are part of it: list them in the contract, and never rename or remove one without ADR-0034's deprecation steps. A developer page id opens About while developer mode is off.
- **Version:** `ns.API_MINOR` becomes 2. No feature flag is added. In `addons/VaultUI/contracts/VaultUI.lua` the header says contract 0.2, and the named-command list gains `vaultui.openWindow   args.page: a page id (optional); opens the window and never closes it (since plugin API 0.2)`, the ten page ids, the developer-mode rule, and one sentence saying the plugin API number covers the named commands until they get their own.
- **`/vui gallery`** (since [ADR-0044](../decisions/ADR-0044-one-slash-command-vui-and-none-in-the-library.md), which removed VaultComponentsLib's `/vcl` and its `Core/Slash.lua`): runs `ns.Window.Open("components")`. While developer mode is off, the window opens at About, which names the refused page (step 2 above); nothing is printed. When the window is still not shown afterwards, it prints "The VaultUI window could not open. /vui help lists the commands."
- **`/vui mode [dark|light|default]`** (ADR-0044): runs `Style.Set("mode", arg)`, so the mode is saved per profile, then refreshes the window. With no word it prints `mode: <mode>` and the usage line; an unknown word prints the "Unknown mode" line; while the Style module is off it prints the "turned off" line. All are in section 8.
- **`/vui version`** (ADR-0044): after the version line, a second line with VaultComponentsLib's version, the global style (Base when none is set) and the mode.

### 3.7 Escape

`Core/WindowKeys.lua` gives the window Escape without a named frame, without a Blizzard table and without a WoW hook. It sets keyboard input on our own frame only.

What the client does (verified in the API docs at the pin):

- `Frame:SetPropagateKeyboardInput` does nothing while the client's AddOn restrictions are on (combat, encounters, keystones, PvP matches), and raises no error. "Propagate" means a key the frame receives also goes on to the game's key bindings.
- `Frame:GetPropagateKeyboardInput` reads the flag and has no restriction.
- `Frame:EnableKeyboard` carries the same "protected" flag as `EnableMouse` and `ScrollFrame:SetScrollChild`. Research notes 15 and 99 read that flag as "blocked on protected frames only", reasoned from the docs; probes P1 and P3 confirm it for our frames.
- `C_RestrictedActions.IsAddOnRestrictionActive` always returns false while `ADDON_RESTRICTION_STATE_CHANGED` is being dispatched. The client fires that event before a restriction becomes active and after one ends. So `VCL.IsRestricted()` reads false inside it, even while another restriction is still on.

**The invariant:** the window's keyboard is on only while the window is shown, `VCL.IsRestricted()` is false, and `GetPropagateKeyboardInput()` has just read true. The window never holds the keyboard while keys stop reaching the game.

- `Keys.ENABLED = true`: the one switch. Set it to false if probe P1 fails; the window then closes only with its icon and `/vui`.
- `Keys.Attach(frame)`, called once when the window is built:
  - sets the frame's `OnKeyDown` script and hooks its `OnShow` and `OnHide` with `HookScript` (our own frame);
  - registers `PLAYER_REGEN_DISABLED`, `PLAYER_REGEN_ENABLED` and, when `VCL.Client.hasRestrictions`, `ADDON_RESTRICTION_STATE_CHANGED` through `ns.Events.Register`.
- `Keys.Update()`:
  1. When `Keys.ENABLED` is false, or the frame is hidden, or `VCL.IsRestricted()`: `frame:EnableKeyboard(false)`. When restricted, also `VCL.AfterRestrictions(Keys.Update, "vaultui.window.keys")`. Stop.
  2. `frame:SetPropagateKeyboardInput(true)`.
  3. When `frame:GetPropagateKeyboardInput()` is true: `frame:EnableKeyboard(true)`. Otherwise `frame:EnableKeyboard(false)`: the client refused, and a later event tries again.
- **When to update:**
  - `OnShow`: `Keys.Update()`. `OnHide`: `EnableKeyboard(false)`.
  - `PLAYER_REGEN_DISABLED`: `EnableKeyboard(false)` at once.
  - `ADDON_RESTRICTION_STATE_CHANGED(kind, state)`: ignore `kind == Enum.AddOnRestrictionType.Chat`. When `state` is not `Enum.AddOnRestrictionState.Inactive`: `EnableKeyboard(false)` at once (turning the keyboard off is always safe). When it is `Inactive`: `C_Timer.After(0, Keys.Update)`. Never call `Keys.Update`, `VCL.IsRestricted` or `VCL.AfterRestrictions` inside this event.
  - `PLAYER_REGEN_ENABLED`: `C_Timer.After(0, Keys.Update)`.
- **`OnKeyDown(self, key)`:**
  1. Any key other than `"ESCAPE"`: return. The key propagates, so movement and bindings keep working.
  2. When `VCL.IsRestricted()`: `EnableKeyboard(false)` and return. Never call `SetPropagateKeyboardInput` here.
  3. When `Keys.GameWantsEscape()`: return. The game gets the key.
  4. `self:SetPropagateKeyboardInput(false)`. When `self:GetPropagateKeyboardInput()` is still true (the client refused): `EnableKeyboard(false)` and return; the game gets the key and the window stays.
  5. `ns.Window.Close()`. If the window is still shown afterwards (closing raised an error), `self:SetPropagateKeyboardInput(true)` at once, so keys reach the game again.
  6. One frame later (`C_Timer.After(0, ...)`), when the frame is hidden and `VCL.IsRestricted()` is false: `SetPropagateKeyboardInput(true)`, so the flag rests on.
- **`Keys.GameWantsEscape()`** is true when any check below is true. Each check runs in `pcall`; one that errors counts as true. They follow Blizzard's Escape handlers that run before the AddOn slot (priorities 1 to 6 in Blizzard_GameMenuEsc at the pin); bags and character panels close after it.
  - The player is casting or channelling: the first value of `UnitCastingInfo("player")` or `UnitChannelInfo("player")` is secret (`VCL.Secrets.IsSecret`) or not nil (both documented).
  - A spell is waiting for a target: `SpellIsTargeting` exists (undocumented; Blizzard's secure templates call it) and returns a secret value or true.
  - A Blizzard menu is open: `Menu` and `Menu.GetManager` exist and `Menu.GetManager():IsAnyMenuOpen()` is true (Blizzard_Menu at the pin).
  - A popup Escape hides is shown: `StaticPopup_ForEachShownDialog` exists and calls back at least once with a dialog whose `hideOnEscape` is secret or truthy (Blizzard_StaticPopup at the pin; its Escape handler closes only those, so a popup without it, such as the death popup, does not count).
  - A Blizzard window in `Keys.FRAMES` is shown: `GameMenuFrame`, `SettingsPanel`, `EditModeManagerFrame`, `HelpFrame`, `OpacityFrame`, `SpellFlyout`, `DropDownList1`, `DropDownList2`, `ReportFrame`, `TimeManagerFrame`, `HouseEditorFrame`, `HousingBlueprintExportFrame`, `HousingBlueprintImportFrame`, `HousingBlueprintRenameFrame`. Each is read with `_G[name]` (a data list, so no `.luacheckrc` entries) and skipped when it is not a table. `IsForbidden()` true or secret counts as shown; otherwise `IsShown()` true or secret counts as shown.
  - The chat dock's overflow list is shown: `GENERAL_CHAT_DOCK` (read with `_G`), its `overflowButton`, and that button's `list` are tables, and the list's `IsShown()` is true.
- A focused text field (our Input) takes keys before the window does; its own Escape clears the focus.
- **Never:** `UISpecialFrames`, `RegisterGameMenuEscHandler`, a hook on `ToggleGameMenu`, or a named frame (ADR-0040).
- **Known gaps in this version:** in combat and during restrictions Escape opens the game menu and the window stays; a game-menu key bound to anything other than Escape is not handled; the gamepad cursor's own Escape handling is not checked.

### 3.8 Dragging and the saved position

- The title bar's `OnDragStart` runs `window:StartMoving()`; `OnDragStop` runs `window:StopMovingOrSizing()`, then saves.
- **Save:** only when `ns.DB.IsLoaded()`. Read `window:GetLeft()` and `window:GetTop()`. When both are numbers, store them rounded in `ns.DB.Global().window` (created when missing) as `{ point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = left, y = top }`, keeping the table's `page` field. Then anchor the window to exactly that point (`ClearAllPoints`, then `SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)`), so what is saved and what is shown agree.
- **Restore** when the window is built: use the saved point when `x` is a number from 0 to `UIParent:GetWidth()` and `y` a number from 0 to `UIParent:GetHeight()`, and the point names are the two above; otherwise centre the window. Clamping to the screen does the rest.
- **The page:** `ns.Window.ShowPage` saves `page`; `Open` reads it. An unknown or hidden saved page is ignored.
- `ns.Window.ResetPosition()` removes `x` and `y` and centres the window (a button on the About page).
- This is `VaultUIDB.global.window`, account-wide. A player cannot open the window before the saved variables load. If another AddOn opens it earlier (through `vaultui.openWindow` while it loads), the window centres, opens at `appearance` with developer mode off, and saves nothing until `ns.DB.IsLoaded()` is true.

### 3.9 Combat and restrictions

- The window and everything in it are our own frames and are not secure. Showing, hiding, moving, switching pages, the theme bar, the controls and the examples all work in combat.
- Escape is off in combat and during restrictions (section 3.7).
- A setting changed in combat restyles every widget on the next frame, as today.
- Building the window for the first time in combat creates frames and calls `ScrollFrame:SetScrollChild`, which carries the same "protected" flag as `EnableKeyboard`. Probe P3 confirms it works on ours. If P3 fails, `Open` during combat before the first build waits with `VCL.AfterCombat(..., "vaultui.window.open")` and prints "The VaultUI window opens when combat ends." That fallback is built only if P3 fails.

### 3.10 Live updates

- VaultComponentsLib widgets and `VCL.Paint` regions repaint themselves on the next frame after any style, color or mode change. Pages never repaint them by hand for that.
- A page control changes its own examples at once, through `widget:SetProps` or `VCL.Paint`.
- A control that changes a setting calls the Style module (section 6), then `ns.Window.Refresh()`, so text such as hex values and the other controls follow. The theme bar does the same, so a developer page can be watched while the accent and mode change.
- `refresh` re-reads values. It never creates frames: a list rebuilt on refresh reuses rows from a pool (`Kit.Pool`). It never writes into an Input that has the keyboard focus (`input:HasFocus()`).
- **Known gap:** a change made by another AddOn through `vaultui.setAccent` or `vaultui.setSurface` shows at once in the examples, and in the controls the next time the page shows.

### 3.11 The window API (internal)

`ns.Window` is internal (ADR-0034: anything on `ns` may change in any release).

| Function | Does |
| --- | --- |
| `AddPage(spec)` | Registers a page. Errors on a missing `id` or `build`, an unknown `group`, or a duplicate `id`. A page added after the window is built is added to the navigation too |
| `Pages()` | The page specs in navigation order, developer pages included |
| `Open(pageId)`, `Close()`, `Toggle(pageId)`, `IsShown()` | Section 3.6 |
| `ShowPage(id)` | Shows a visible page, building it on first show, and saves it as the last page. Does nothing for an unknown or hidden id |
| `Current()` | The current page id, or nil before the first open |
| `Refresh()` | When the window is shown: reads the theme bar again, then runs the current page's `refresh` |
| `DeveloperMode()`, `SetDeveloperMode(on)`, `Refused()` | Sections 3.4 and 3.6 |
| `ResetPosition()` | Section 3.8 |
| `ShowSection(pageId, sectionId)`, `SplitValue(value)`, `NavigationArea()` | Since [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md): show a page scrolled to a section (false for an unknown or hidden page, an unbound section, or a closed window); split `"<page>#<section>"`; the navigation's ScrollArea |
| `Frame()`, `Page(id)`, `ThemeBar()` | The window frame, a page record, and the theme bar's widgets (`{ mode }` since ADR-0065; `{ swatch, mode }` since ADR-0057, `mode` the Switch since ADR-0064; before, `{ previous, swatch, next, mode }`), for specs. Nil before they are built |

Page spec fields:

| Field | Type | Meaning |
| --- | --- | --- |
| `id` | string of lower-case letters and digits | Unique; the value of `args.page` and of the saved page |
| `title` | string, through `L` | Navigation label and page title |
| `description` | string, through `L` | One or two lines under the title |
| `group` | `"settings"` or `"developer"` | Navigation group |
| `order` | number | Order within the group |
| `controlsHeight` | number | 0, 32, 74, 116 or 158 (section 3.2) |
| `build` | function(page), required | Creates the page's widgets, once |
| `refresh` | function(page), optional | Re-reads values |
| `hide` | function(page), optional | Stops animations |
| `sections` | list of `{ id, title }`, optional | Since [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md): the page's sections, in order. Ids match `^[%l%d][%l%d%-]*$` and are unique; titles go through `L`. `AddPage` raises an error on a bad list, entry, id, duplicate or missing title. Two or more give the page section links (section 3.4). Part of plugin API 0.3 with the page ids |

A page may keep other fields on its spec for its own specs (the Palette page's `CellAt`, section 4.4).

> Changed 2026-12-21 by [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) and [ADR-0090](../decisions/ADR-0090-icon-sets-for-the-game-windows.md) ([settings-minimap-icons.md](settings-minimap-icons.md) section 1): settings pages hold settings, examples live on developer pages. The pages now:
>
> | Page | id | group | order | controls rows |
> | --- | --- | --- | --- | --- |
> | Appearance | `appearance` | settings | 10 | 0 (sections `colors`, `motion`) |
> | Font Manager | `fonts` | settings | 15 | 2 (74) |
> | About | `about` | settings | 30 | 0 |
> | Palette | `palette` | developer | 110 | 2 (74) |
> | Textures | `textures` | developer | 120 | 3 (116) |
> | Gradients | `gradients` | developer | 130 | 3 (116) |
> | Class colors | `classcolors` | developer | 140 | 1 (32) |
> | Media | `media` | developer | 150 | 1 (32) |
> | Components | `components` | developer | 160 | 1 (32) |
> | Animation | `animation` | developer | 165 | 2 (74) |
> | Icons | `icons` | developer | 168 | 3 (116) |
> | Testing | `testing` | developer | 170 | 0 |
>
> The Motion page is gone: its setting is Appearance's Motion section and its examples are the Animation page. The old ids still open through `Window.Resolve` (`motion` opens `appearance#motion`, `motion#<stage>` opens `animation#<stage>`). The table below is the first version.

The ten pages:

| Page | id | group | order | controls rows |
| --- | --- | --- | --- | --- |
| Appearance | `appearance` | settings | 10 | 4 (158) |
| Motion | `motion` | settings | 20 | 3 (116) |
| About | `about` | settings | 30 | 0 |
| Palette | `palette` | developer | 110 | 2 (74) |
| Textures | `textures` | developer | 120 | 3 (116) |
| Gradients | `gradients` | developer | 130 | 3 (116) |
| Class colors | `classcolors` | developer | 140 | 1 (32) |
| Media | `media` | developer | 150 | 1 (32) |
| Components | `components` | developer | 160 | 1 (32) |
| Testing | `testing` | developer | 170 | 0 |

### 3.12 WindowKit (internal)

`ns.WindowKit`, used by pages through `page.kit` and by the window itself:

| Helper | Does |
| --- | --- |
| `ROW_HEIGHT` 32, `ROW_GAP` 10, `LABEL_WIDTH` 96, `GAP` 8, `SECTION_GAP` 24, `CONTENT_WIDTH` 652, `CONTROLS_WIDTH` 560 | Layout constants |
| `ControlRow(controls, index, labelText)` | Row `index` of a controls band (section 3.2): places the label (Text, size `base`; none when `labelText` is nil) and returns a horizontal stack that starts at x 104, centred on the row |
| `Stack(parent, opts)` | A column (`opts.direction = "vertical"`, the default) or a row (`"horizontal"`) of children. `opts.gap` (default 8), `opts.x` and `opts.y` (start, from the parent's top-left), `opts.width` (a column's width, for captions), `opts.height` (a row's height; children are then centred on it, else top-aligned). `stack:Add(region, extent)` anchors the region after the previous one; `extent` is its height in a column or its width in a row, and defaults to the region's own (a font string's text height when it can be measured). `stack:Space(n)`, `stack:Extent()`, and `stack:Reset()`, which forgets the children without hiding them |
| `Grid(parent, opts)` | Equal cells left to right, then down: `opts.columns`, `opts.cellWidth`, `opts.cellHeight`, `opts.gap` (default 8), `opts.x`, `opts.y`. `grid:Add(region)` anchors the region's top-left at the next cell's; `grid:Extent()` is the height used; `grid:Reset()` |
| `Heading(parent, text, on, width)` | Since ADR-0064: `VCL.Text(parent, { text = text, variant = "heading", on = on or "$card" })`. Since [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md) also `divider = true, dividerWidth = width or CONTENT_WIDTH` (652): a 2-unit gradient line 3 units under the text, black, `$primary`, `$secondary`, `$tertiary`, black (in light mode the ends take `on`); `GetStringHeight` includes it. `Section` passes the stack's width |
| `Section(stack, title, caption, sectionId, on)` (since [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md); before, `on` was 4th) | Adds a heading (Text, size `lg`; since ADR-0064 `Heading(parent, title, on)`, measured by the stack) and, when given, a caption (Text, size `base`, tone `muted`, wrapping at the stack's width), with `SECTION_GAP` above unless it is the first child. With `sectionId` the heading is bound as that section |
| `SectionHost(content)`, `BindSection(parent, sectionId, region)`, `SectionFrame(content, sectionId)` | Since [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md): mark a page's content as a section host (the window does it); bind `region` as a section of the page whose content holds `parent` (walking up from a nested block; a later binding of the same id wins); look one up. A weak-keyed table in WindowKit |
| `Caption(parent, text, width)` | Text, size `base`, tone `muted`, wrapping at `width` |
| `Label(parent, text, width)` | Text, size `base` |
| `Swatch(parent, colorRef, width, height)` | `VCL.Surface(parent, { variant = "card", width = width, height = height, parts = { root = { bg = colorRef } } })`; `swatch:SetColor(ref)` sets a new `bg` with `SetProps`. Since ADR-0057 the card has a `$border` frame, and `swatch:SetFrameColor(ref)` sets its color (nil for the default); it sends the whole `frame` table, because a part's `frame` replaces the recipe's |
| `SwatchButton(parent, colorRef, size, opts)` | Deleted by [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md) with the title bar swatch. Was, since ADR-0057: our own Button, `size` square, holding a `Swatch` with `SetAllPoints`; `opts.tooltip` and `opts.onClick` (left-click only). Hover shows the tooltip at `ANCHOR_BOTTOM` and frames the swatch in `$ring`. `button.swatch` is the Swatch; `button:SetColor(ref)` sets its fill. Since ADR-0063 `opts.restFrame` and `opts.hoverFrame`; since ADR-0064 `button:SetFrames(rest, hover)` |
| `BUTTON_VARIANTS` | Since ADR-0057: the 15 Button variants as `{ value, label, short }`, in the order of VaultComponentsLib's internal `ns.ButtonFace.VARIANTS` (VaultUI cannot read it, so the two lists change together) |
| `Texture(parent, width, height, layer)` | A texture on `parent` that already shows the library's `white` texture (its `path` from `VCL.TextureList("fill")`, else `Interface\Buttons\WHITE8X8`). `VCL.Paint` with only a color sets the vertex color and leaves the file alone, and a new texture has no file, so it would draw nothing; and `VCL.Unpaint` then returns to plain white. Every texture a page paints comes from here |
| `Format(number, decimals)` | A number with at most `decimals` decimals, trailing zeros removed |
| `Pool(create)` | `pool:Acquire()` returns a hidden row from earlier or a new one from `create()`; `pool:ReleaseAll()` hides every row for reuse |

A page body is built in a column: `local stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })`, then `page.body:SetContentHeight(stack:Extent())` at the end of `build` and whenever the column's height changes.

## 4. Pages

Checklist steps are named by their checklist in [docs/agents/in-game-smoke.md](../agents/in-game-smoke.md): "Foundation" is "Foundation load", "Colors" is "Colors from the V2 palette", and "Textures" is "Textures, gradients, class colors and libraries". Every string in quotes is a locale key from section 8.

### 4.0 What the pages cover, and what stays manual

> Changed 2026-12-21 by [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md): where this table says Appearance for buttons, sizes or text (the Button matrix, the Text section), read Components; where it says Motion, read Animation, and Appearance's Motion section for reduced motion. The in-game checklist names the new pages.

| Checklist steps | Where they go |
| --- | --- |
| Foundation 3 (a test error) | Testing: "Send a test error" |
| Foundation 7 (version, plugin API, modules) | About |
| Foundation 8 (mode) | The theme bar or Appearance; look at Lightning Bug's buttons too |
| Foundation 1, 2, 4 to 6, 9 to 11 | Manual: Lightning Bug, combat and reloads |
| Colors 1 to 5, 7 to 9, 11 | Appearance (controls and the Button matrix), Palette (Colors 2) |
| Colors 6 | Partly: Appearance shows the surface; look at Lightning Bug's window too |
| Colors 10 (`/reload` keeps the settings) | Manual |
| Textures 2, 3 (LibSharedMedia entries and paths) | Media |
| Textures 4 (our textures draw) | Media and Textures; another AddOn's picker stays optional |
| Textures 5 (the compartment entry) | Partly: About says whether it is registered; clicking it stays manual |
| Textures 6 (compartment, then combat) | Manual |
| Textures 7 (broker launcher) | Partly: Testing clicks it and shows its tooltip as a display AddOn would; a real display AddOn can still differ |
| Textures 8 (another AddOn's LibSharedMedia entries) | Testing registers one straight with LibSharedMedia; Media lists it |
| Textures 9 to 19 (gradients, Unpaint, resizing, sublevel 6, following changes) | Gradients, with the theme bar for 19 |
| Textures 20 to 23 (blend modes, lighting, masks, shadows) | Textures |
| Textures 24, first half (`class:player`, `class/player`) | Class colors |
| Textures 24, second half (a class-color AddOn changes a color) | Manual: simulating `CUSTOM_CLASS_COLORS` would write a shared global; that belongs in VaultLab |
| Textures 25 | Class colors |
| Textures 26 to 28 (fade, scale, slide, rotate, color, reduced motion) | Motion. Rotate turns the tile's texture: rotating a whole frame is unverified (research 08) |
| Textures 29 to 31 (secure frames, Blizzard textures, protected parents) | Manual: a settings window must not create secure frames or paint Blizzard's |
| Textures 32 (label sizes) | Appearance's Text section; Lightning Bug's buttons by eye |
| Textures 1, 33 | Manual: log in and reload |

### 4.1 Appearance

> Changed 2026-12-21 by [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) ([settings-minimap-icons.md](settings-minimap-icons.md) section 1.1): the page holds settings only. Sections `colors` ("Colors") and `motion` ("Motion"), each under a `Kit.Section` heading. The colors block is unchanged; the Motion section is one 32-unit row, `page.state.motionRow`, which was section 4.2's first control row (the Reduce motion Switch, its caption and "Follow the game"); `refresh` calls `Style.SyncGame(true)`. The glow break (`colorsBreak`) and the Buttons, Sizes, Text and Surfaces examples are gone: the Focused Button row, the text sizes with their units and the line-spacing paragraph moved to Components (section 4.9). The old section ids `buttons`, `sizes`, `text` and `surfaces` have no alias and open the page at its top. The description: "Your colors, and whether VaultUI animates. Every change shows at once in every VaultUI window. The switch in the title bar sets light or dark mode." The notes below describe the page before this change where they differ.
>
> Changed 2026-12-19 by [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md): the Mode row and its label are gone (`state.mode`, `state.modeLabel`); the title bar's Switch is the one mode control. The status line moves to (104, 216), 548 wide, 16 units reserved, and the colors frame is 652 x 232. The selected swatch's Corner Lock color is chosen against the surface under the picker (`Kit.SwatchPicker` `opts.on`, default `"$card"`), not the swatch: the brackets lie almost wholly on the page, and strawberry and neutral had been given `$background`, 1.14:1 on `$card`. The picker stores the resolved color (`picker.vcl.glow.rgb`) and restarts the glow when a mode change moves it. Row 3 below (Mode) and the mode-tabs bullet are history.
>
> Changed 2026-12-19 by [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md): each picker's selected cell runs `VCL.Glow.Start(cell, "corner-lock", { owner = "VaultUI swatches", key = "vaultui-swatch-selected", color = <$foreground or $background, whichever contrasts more with the cell>, size = 0.75 })` instead of the outline. It restarts only when the cell, the color or reduced motion changes; it stops when the selection moves, on a hex value, and in the page's new `hide` (the window hiding too). Under reduced motion the library draws it as a still border-glow. The outline stays as the fallback (no `VCL.Glow`, Start nil or raising) and for a disabled picker. The page declares `sections` `buttons`, `sizes`, `text` and `surfaces`; the colors block has no heading and is not a section.
>
> Changed 2026-12-19 by [ADR-0063](../decisions/ADR-0063-the-vaultui-window-as-a-card.md): the page has no controls band (`controlsHeight = 0`), so its body is at (0, 60) and 452 tall. The four color rows, Mode and the status line sit in a 652 x 248 frame (`page.state.colors`) at the top of the body's content, at the offsets of [select-and-swatch-picker.md](select-and-swatch-picker.md) section 6.1, with the Input at x 468 and 104 wide, Reset at x 580 and the status line 372 wide (the content column is 652). Then a `glow` Separator 652 long (`page.state.colorsBreak`), 24 units from the colors and from the Buttons section, then the live preview. Colors and examples scroll together; the content height covers all of them.
>
> Changed 2026-12-19 by [ADR-0054](../decisions/ADR-0054-a-select-component-and-a-palette-swatch-picker.md): the Accent and Surface rows use a palette swatch picker instead of the previous and next arrows. [select-and-swatch-picker.md](select-and-swatch-picker.md) section 6 replaces the controls below; the live preview is unchanged.

- **Purpose:** the player's colors and light or dark mode, with every Button variant in every state, the text sizes and the surfaces drawn live.
- **Controls** (4 rows; each row's controls total at most 520 of the 560 units):
  1. "Accent": an Input (width 160, size `md`, placeholder "family or #hex"); IconButtons `chevron-left` ("Previous color") and `chevron-right` ("Next color"), both `ghost`, size `md`; a 32 x 32 `Kit.Swatch` with `$primary`; a Text, size `base`, 150 wide, one line: "Buttons use %s" with `Style.Swatch("accent")`; a Button, `neutral`, size `md`: "Reset".
  2. "Surface": the same with a `$background` swatch and "Backgrounds use %s" with `Style.Swatch("surface")`.
  3. "Mode": Tabs, `segmented`: "Dark" (`dark`) and "Light" (`light`). Its value is `VCL.GetMode()`.
  4. No label: a status Text, size `base`, tone `default`, 560 wide, one line, empty unless there is an error to show. It uses the default tone so it is always readable (the `destructive` tone is not contrast-checked, section 5.5); the Input's `invalid` state draws the red border.
- **Behaviour:**
  - While the player types (`onValueChange`): when the text is a V2 family name or a full `#rrggbb` and `Style.Parse(key, text)` accepts it, call `Style.Set(key, text)` at once, so the examples change while typing. A three-digit hex (`#f80`) waits for Enter: otherwise typing `#ff8800` would flash `#ff8` on the way. An incomplete value changes nothing and shows no error.
  - Enter (`onSubmit`): when the text is not accepted, set the Input's `invalid` and show `Style.UnknownColorText(text)` in the status line; when it is, apply it (if not already) and clear the focus. The next change clears `invalid` and the status line.
  - The chevrons run `Style.Set(key, Kit.StepFamily(key, -1 or 1))`.
  - "Reset" runs `Style.Set(key, "default")`.
  - The mode tabs run `Style.Set("mode", value)`.
  - After any change: `ns.Window.Refresh()`.
  - When `ns.Modules.Style` is missing or `Style.IsOn()` is false, `refresh` disables the controls of rows 1 to 3 and shows "The Style module is turned off, so its colors cannot change." in the status line. `Style.Set` returning `false, "off"` shows the same.
- **Live preview** (body, top to bottom). Changed 2026-12-19 by [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md): the Buttons matrix has one row per entry of `Kit.BUTTON_VARIANTS` (15 rows): a row label 108 wide with the full name, then five Buttons 100 wide labelled with the short name (108 + 8 + 5 x 100 + 4 x 8 = 648 of 652). Reset and the size IconButtons use `outline-neutral`.
  1. "Buttons", with the caption "Each variant at rest and with each state forced on. Hover and pressed fills must look clearly different from rest, and every label must stay crisp." Column heads (Text, size `sm`, tone `muted`, centred over each column): "Rest", "Hover", "Pressed", "Focused", "Disabled". One row per variant: a row label (Text, size `base`, 88 wide: "Default", "Secondary", "Neutral", "Outline", "Ghost", "Destructive"), then five Buttons, size `md`, 104 wide, 8 apart, labelled with the variant's name (88 + 8 + 5 x 104 + 4 x 8 = 648). Columns 2 to 4 pass `forceStates = { hover = true }`, `{ pressed = true }` and `{ focused = true }`; column 5 passes `disabled = true`.
  2. "Sizes": Buttons `sm`, `md` and `lg` labelled "Small", "Medium" and "Large", then IconButtons `xs`, `sm`, `md` and `lg` with the `plus` icon, variant `neutral`, labelled "Extra small", "Small", "Medium" and "Large".
  3. "Text": for each size `xs`, `sm`, `base`, `lg`, `xl`, `2xl`, `3xl` and `4xl`, a Text in that size: "%s: %d units. The quick brown fox jumps over the lazy dog." with the size name and its font size from `VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Text", { size = size }).tokens.fontSize[size]`. Then "Muted text, for captions and hints." (tone `muted`), "Error text, for problems the player must fix." (tone `destructive`), and the paragraph "Wrapped text uses the line spacing of its size. This paragraph wraps at 420 units so you can judge the space between lines: it should read comfortably, neither cramped nor loose." in size `base`, 420 wide. `refresh` updates the numbers.
  4. "Surfaces": Surfaces `card`, `muted`, `popover` and `inset`, 150 x 72, 8 apart, each holding a Text naming it ("Card", "Muted", "Popover", "Inset").
- **Not on this page:** Lightning Bug's own colors (its background is fixed by design), the theme role table (Palette).

### 4.2 Motion

> Changed 2026-12-21 by [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) ([settings-minimap-icons.md](settings-minimap-icons.md) section 1.4): this page is now the Animation developer page (`Pages/Animation.lua`, id `animation`, order 165, `controlsHeight` 74). Its controls are Duration, then Smoothing and Loop; sections `effects` (a new "Effects" heading above the stage), `bars`, `presets`, `bar-textures`, `glows`. Reduce motion moved to Appearance's Motion section (section 4.1); the line under the stage only reports it, with "Reduce motion is set on the Appearance page." The old id `motion` opens `appearance#motion`, and `motion#<stage>` opens `animation#<stage>`.
>
> Changed 2026-12-19 by [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md): the Glows stage passes `replay = 1.5` (`GLOW_REPLAY`) to `VCL.Glow.Start`, so Flash repeats while the stage shows; other effects ignore it. Sections: `bars`, `presets`, `bar-textures`, `glows`.

- **Purpose:** the reduced-motion setting, and a stage to play each animation with a chosen duration, smoothing and loop.
- **Controls** (3 rows; each choice is a Tabs `segmented`, size `sm`):
  1. "Reduce motion": a Switch, then the caption "Animations end at once instead of playing." (Text, size `base`, tone `muted`). Its value is `Style.Get("reducedMotion")`; `onCheckedChange` runs `Style.Set("reducedMotion", checked)`. While `Style.IsOn()` is false the Switch is disabled and the caption reads "The Style module is turned off, so this setting cannot change." Since [ADR-0056](../decisions/ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md) (2026-12-19): while `Style.ReducedMotionSource()` is "game" the caption reads "Following the game's Motion Sickness setting."; once the player sets it, "Animations end at once instead of playing." and a "Follow the game" Button (`ghost`, `sm`), anchored right of the caption, that runs `Style.Set("reducedMotion", "default")`. While the module is off the Switch shows `VCL.Animate.IsReducedMotion()`.
  2. "Duration": "Instant", "Fast", "Standard", "Emphasis" (`instant`, `fast`, `standard`, `emphasis`; default `standard`).
  3. "Smoothing": "None", "In", "Out", "In and out" (`NONE`, `IN`, `OUT`, `IN_OUT`; default `OUT`); then the label "Loop" (Text, size `base`) and "Once", "Repeat", "Bounce" (`NONE`, `REPEAT`, `BOUNCE`; default `NONE`).
- **Live preview:**
  1. A row of Buttons, size `sm`: "Fade out", "Fade in", "Scale", "Slide", "Rotate" and "Color" (`neutral`), and "Stop" (`outline`).
  2. The stage: a Surface `inset`, 640 x 180. In it, 24 from its left edge and centred, the tile: a Surface `card`, 72 x 72, holding a 48 x 48 `Kit.Texture` painted with `VCL.Paint(texture, "$primary")`.
  3. A status Text (size `base`): "%s: %.2f seconds, smoothing %s" with the button's name, `VCL.Animate.Duration(duration)` and the smoothing's name. Under it, while reduced motion is on: "Reduced motion is on: fades and color changes jump to their end; scale, slide and rotate are skipped."
- **The buttons** first reset the stage as Stop does, so a new effect replaces the one running, then play with `opts = { duration = <choice>, smoothing = <choice>, loop = <choice> }`. They pass no `key`: each effect keeps Animate's default key (its kind), so its animation group is reused. One key shared by every effect would make Animate build a new group each time the kind changes (`entryFor` in `Core/Animate.lua`).
  - Fade out: `VCL.Animate.Fade(tile, 1, 0, opts)`. Fade in: `VCL.Animate.Fade(tile, 0, 1, opts)`. With reduced motion on, Fade out makes the tile vanish at once and Fade in brings it back at once, so the setting is visible.
  - Scale: `VCL.Animate.Scale(tile, 1, 1.25, opts)`; Slide: `VCL.Animate.Slide(tile, 240, 0, opts)`.
  - Rotate: it turns the texture, not the tile: a Rotation on a whole frame is unverified (research 08). A full turn in the duration token is a blur (360 degrees in 0.2 s is five turns a second), so Rotate scales its turn instead. With loop `NONE`: `VCL.Animate.Rotate(texture, 90, opts)`, a quarter turn in the chosen duration. With `REPEAT` or `BOUNCE`: `VCL.Animate.Rotate(texture, 360, opts)` with `opts.duration` set to 8 times `VCL.Animate.Duration(duration)` (1.6 s a turn at `standard`). The status line shows the seconds it used.
  - Color: `VCL.Animate.Color(texture, "$primary", "$destructive", opts)`.
  - Stop, and the page's `hide`: `VCL.Animate.Stop(tile)` and `VCL.Animate.Stop(texture)`, then the tile's alpha back to 1 and the texture painted `$primary` again.
- **Not on this page:** Flipbook and Path (they need sprite art and points; nothing uses them yet), the combat refusal for secure frames (Textures 29).

### 4.3 About

- **Purpose:** versions, what is loaded, the launchers, the developer-pages switch and the window's position. Nothing here raises errors or simulates other AddOns: those tools are on the Testing page.
- **Controls:** none.
- **Body** (lines are Text, size `base`):
  1. When `ns.Window.Refused()` returns a page id: a line at the very top, "Turn on developer pages to see the %s page." with that page's title.
  2. "Versions":
     - `string.format(L["VaultUI %s, plugin API %d.%d"], ns.VERSION, ns.API_MAJOR, ns.API_MINOR)`;
     - `string.format(L["VaultComponentsLib %s"], VCL.VERSION)`;
     - when `C_AddOns.IsAddOnLoaded("!LightningBug")`: `string.format(L["Lightning Bug %s"], <its Version metadata, read in pcall>)`; otherwise "Lightning Bug: not loaded";
     - "Client: %s, build %d, interface %d" from `VCL.Client.version`, `.build` and `.interface`;
     - "Style: %s, mode: %s, reduced motion: %s" with `VCL.GetGlobalStyle() or "Base"`, `VCL.GetMode()`, and "on" or "off".
  3. "Modules and plugins": one line per `ns.Kernel.List()` entry, as `/vui plugins` prints it (`name (kind): state`, or `name (kind): state - reason` when there is a reason; kind is "module" or "plugin"). Then "Plugin API features: %s" with the sorted names in `ns.FEATURES`.
  4. "Launchers": "AddOns menu by the minimap: registered" when `ns.Launcher.compartment` is set, else "AddOns menu by the minimap: not available"; "Broker launcher: registered" when `ns.Launcher.broker` is set, else "Broker launcher: not available".
  5. "Developer pages": a Switch, size `md`, labelled "Show developer pages", checked when `ns.Window.DeveloperMode()`; `onCheckedChange` runs `ns.Window.SetDeveloperMode(checked)`. Caption: "Pages for testing VaultUI and VaultComponentsLib: the palette, textures, gradients, class colors, media, every component, and test tools. Saved for this account."
  6. "Window": a Button, `neutral`, size `sm`: "Reset window position", which runs `ns.Window.ResetPosition()`.
- **Replaces:** Foundation 7; Textures 5 partly (section 4.0).
- **Not on this page:** turning modules on and off; profiles; the live widget count (internal since ADR-0044 removed `/vcl style`).

### 4.4 Palette

- **Purpose:** every palette color, the theme roles the current settings make, and the changes the contrast rules made.
- **Controls** (2 rows):
  1. "Selected": a Text, size `base`, 560 wide, one line: "%s: %s, contrast %.1f:1 with white, %.1f:1 with black" (the color's name, its hex, and `VCL.Color.Contrast` with white and with black), or "Click a swatch to inspect it." before a click.
  2. "Use it": Buttons, size `sm`, `neutral`: "Use as accent" and "Use as surface" (since [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md) four buttons, left to right: "Use as accent", "Use as secondary", "Use as tertiary" and "Use as background", setting `accent`, `secondary`, `tertiary` and `surface`). Disabled until a swatch is selected, and while `Style.IsOn()` is false. They run `Style.Set("accent", family)` or `Style.Set("surface", family)`, then `ns.Window.Refresh()`.
- **Live preview:**
  1. "Families": step heads (Text, size `sm`, tone `muted`) over the columns, for `VCL.Palette.Steps()`; then one label per `VCL.Palette.Families()` entry down the left (its `label`, Text size `base`, 100 wide, one per grid row) and, 8 to their right, the grid.
     - **The grid** is **one** frame with mouse input: 19 columns by 30 rows of 24 x 16 cells, 2 apart (492 x 538). It holds 570 textures colored with `SetColorTexture` from `VCL.Palette.Get("<family>-<step>")`. Palette colors do not depend on the theme, so the grid never repaints.
     - **Clicks:** the grid's `OnMouseUp(self, button)`, for `"LeftButton"`: read `GetCursorPosition()` (documented; pixels from the screen's bottom-left), divide both by `self:GetEffectiveScale()`, then `dx = x - self:GetLeft()` and `dy = self:GetTop() - y`. When `GetLeft` or `GetTop` returns nil, ignore the click. `spec.CellAt(dx, dy)` gives the cell.
     - **`spec.CellAt(dx, dy)`** is a pure function on the page spec (internal, for specs): the column is `math.floor(dx / 26) + 1` and the row `math.floor(dy / 18) + 1` when `dx % 26 < 24`, `dy % 18 < 16` and both are inside the grid; otherwise nil (a gap or outside). It returns the column and the row.
     - **Selection:** four 1-pixel `Kit.Texture` edges painted `$foreground` outline the selected cell; the inspector line and the "Use it" buttons follow. There is no hover outline: finding the cell under a still pointer would need a check every frame (section 14).
  2. "Theme roles, %s mode" (the mode's name: "dark" or "light"): one row per role: `background`, `foreground`, `card`, `popover`, `primary`, `secondary`, `tertiary`, `muted`, `accent`, `destructive`, `success`, `warning`, `info`, `border`, `input`, `ring`. The role's foreground is `foreground` for `background`, and `<role>-foreground` for the others when `Style.Theme()[mode]` has it. A row holds the role name (Text, size `base`, 100 wide); a 64 x 24 `Kit.Swatch` with `$<role>`, holding "Aa" (Text, size `base`, `align = "center"`, `parts = { text = { color = "$<foreground>" } }`) when the role has a foreground; the palette reference from `Style.Theme()[mode][role]` (Text, size `sm`, tone `muted`, 120 wide); the contrast of the role with its foreground ("%.1f:1", from `VCL.Palette.Get` and `VCL.Color.Contrast`); and, for roles with state fills (primary, secondary, tertiary, accent, destructive, success, warning, info, muted), two 40 x 24 swatches with `$<role>-hover` and `$<role>-pressed` under the heads "Hover" and "Pressed" (Text, size `sm`, tone `muted`).
  3. "Adjustments": one line per entry of `Style.Theme().adjustments` for the current mode: "Rule %d: %s against %s, %s to %s (%.1f:1 to %.1f:1)", followed by " (did not reach the target)" when `passed` is false. With none: "No adjustments: every role passes as V2 defines it."
- **Replaces:** Colors 2 (section 4.0).
- **Not on this page:** custom families made from hex colors (they show as the accent or surface on Appearance).

### 4.5 Textures

- **Purpose:** the library's white textures, tinted at run time, and the layers, masks and shadows built from them (ADR-0029).
- **Controls** (3 rows):
  1. "Fill": Tabs `segmented` size `sm`: "Primary", "Secondary", "Destructive", "Neutral" (`$primary`, `$secondary`, `$destructive`, `$muted`; default `$primary`).
  2. "Width": a Slider, 60 to 208, step 4, default 160, width 160, and its value (Text, size `base`). 208 is the most that fits three boxes in a body row (3 x 208 + 2 x 8 = 640).
  3. "Height": a Slider, 24 to 120, step 4, default 64, and its value.
- **Live preview:**
  1. "Library textures", caption "Every white texture VaultComponentsLib ships, tinted with the fill color and drawn with its own blend mode.": `Kit.Grid` tiles, 3 per row, each 208 x 72. A tile is a Surface `inset`, 72 x 72, holding a 56 x 56 `Kit.Texture` painted with `VCL.Paint(texture, { texture = entry.name, color = <fill>, blend = entry.blend })`, and to its right four Text lines, 128 wide, one line each: `entry.name` (size `base`), "%s, %d x %d" (kind, width, height; size `base`, tone `muted`), "Blend: %s" (size `base`, tone `muted`) and "LSM: %s" with the LibSharedMedia name, or "Not in LibSharedMedia" (size `base`, tone `muted`). One tile for every library entry (`entry.pack == nil`) of `VCL.TextureList()` whose kind is `fill`, `highlight` or `shade`. (Since the media build, 2026-12-18: the first line was `entry.label` and there were three lines.)
  2. "Mask textures": the same tiles for the library's `mask` entries, each texture painted `{ texture = entry.name, color = "$foreground" }`, so it shows in both modes.
  2a. Texture packs (since the media build, 2026-12-18): one section per pack, headed with the pack's name and captioned "A texture pack another AddOn added. The last line of each tile is the name other AddOns find the texture under in LibSharedMedia.", with the same tiles for every texture of that pack. With no pack, one section "Texture packs" with the line "No texture pack is loaded. VaultUI Media adds one." A pack added after the page was first built shows after `/reload` (the page builds its frames once).
  3. "Blend modes": a Slider "Layer alpha", 0 to 1, step 0.05, default 1, and its value. Two boxes at Width x Height, 8 apart: a Surface `card` with `parts = { root = { bg = <fill>, layers = { { texture = "gloss", color = "azure-50", blend = "ADD", alpha = <alpha> } } } }`, and the same with `{ texture = "bevel-shade", blend = "MOD", alpha = <alpha> }`. Captions under them: "ADD only lightens what is behind it." and "MOD only darkens what is behind it. Watch whether the layer alpha changes it."
  4. "Lighting", caption "Gloss and bevel layers: the same white textures light any color.": three boxes at Width x Height (Surface `card`) with fills `azure-50`, `crimson-50` and the chosen fill, each with the layers `gloss` (ADD, alpha 0.25), `bevel-highlight` and `bevel-shade`. Changed 2026-12-19 by [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md): the bevels are tinted from each box's own fill, `bevel-highlight` in `MixOKLCH(fill, white, 0.65)` with `BLEND` at alpha 0.7 and `bevel-shade` in `MixOKLCH(fill, black, 0.55)` with `BLEND` at alpha 0.85; `refresh` works the tints out again. The caption is now "Gloss and bevel layers on white textures. Each bevel is tinted with a lighter and a darker tone of the box's own color, so its edges look part of the box."
  5. "Masks": Tabs `segmented` size `sm` "Corners": "None", "Small", "Medium", "Large", "Extra large", "Full" (`none`, `sm`, `md`, `lg`, `xl`, `full`; default `md`). A box at Width x Height and one at 120 x 32, both `parts = { root = { bg = <fill>, mask = true, radius = <corners> } }`, and a pill (`radius = "full"`) at 120 x 32. All three are Surfaces with `variant = "muted"`, which has no border: a border would draw square corners over the round fill. Caption: "Corners keep their size as the box grows; Full makes a pill. These boxes have no border: borders cannot be rounded yet."
  6. "Shadows": Tabs `segmented` size `sm` "Shadow": "None", "Surface", "Floating" (`false`, `"surface"`, `"floating"`; default `"surface"`). A stage, a Surface `muted` 652 wide and (the taller of Height and 32) + 64 high, with `parts = { root = { bg = "$background" } }`, the mode's own background: since ADR-0042 dark mode draws shadows in its `$shadow` color, so they show there without a light backdrop. On it, 32 in from its top-left corner, a Surface at Width x Height, and 64 to its right a Button, size `md` (32 tall), both with `parts = { root = { shadow = <choice> } }` (a part field set to `false` is removed). Caption: "Drawn on the background of the current mode: V2's own colors in light mode, the mode's shadow color in dark mode. A soft falloff on all four sides, offset downward: no seams, and no darker band on the small button."
  - Every control updates its boxes at once with `SetProps`.
- **Replaces:** Textures 4 (ours), 20 to 23 (section 4.0). Snippets are no longer needed: previews use instance `parts` and host shape props, which go through the same resolver and painter as a test style.
- **Not on this page:** painting Blizzard textures (Textures 30) and protected parents in combat (Textures 31); icons (they are not textures: Components page).

### 4.6 Gradients

- **Purpose:** the V2 gradient sampler the library ships, drawn with textures, plus the checks that test the drawing techniques.
- **Controls** (3 rows):
  1. "Pack": Tabs `segmented` size `sm`, one item per `VCL.Gradient.Packs()` entry except `class`; value the pack's `id`. The label is a short name keyed by id, because the packs' own labels ("V2 '80s Synthwave Gradients") would not fit: `color` "Color", `synthwave` "Synthwave", `cyberpunk` "Cyberpunk", `pastel` "Pastel", `pop` "Pop", `rare-earth` "Rare earth". A pack id not in that table uses its own label. Default the first.
  2. "Group": IconButton `chevron-left` ("Previous group", `ghost`, size `sm`); a Text, size `base`, 220 wide, one line: "%s (%d of %d)" (the group's name, its position, the number of groups, from `VCL.Gradient.Groups(pack)`); IconButton `chevron-right` ("Next group"); then a Button, size `sm`, `outline`: "Unpaint". The arrows wrap around.
  3. "Size": the label "Width" (Text, size `base`), a Slider 140 wide (120 to 640, step 8, default 400) and its value (36 wide); then "Height", a Slider 140 wide (24 to 200, step 4, default 80) and its value.
- **Live preview:**
  1. The preview: one `Kit.Texture` at Width x Height painted with `VCL.Paint(texture, id)`, the selected gradient (default the group's first). Under it the id (Text, size `sm`, tone `muted`) and "Technique: %s" with `VCL.Gradient.Technique(VCL.Gradient.Get(id))`.
     - "Unpaint" runs `VCL.Unpaint(texture)` and shows "Unpainted: plain white, with no tint left." until the next selection (Textures 11).
  2. "In this group": per id in `VCL.Gradient.List(pack, group)` (6 at most), its id (Text, size `sm`, tone `muted`) over a 640 x 24 `Kit.Texture` strip painted with it, with a plain Button frame (no visuals) over the strip that selects it into the preview.
  3. "Checks": `Kit.Grid` tiles, 3 per row, each a 200 x 50 `Kit.Texture` with its caption under it (Text, size `base`, tone `muted`, 200 wide, at most 3 lines); a cell is 200 x 114. When `VCL.Gradient.Has(id)` is false for a named id, the tile shows "Not in this sampler: %s" instead.
  4. "Theme gradients": `Kit.Grid` tiles, 6 per row, each a 96 x 40 `Kit.Texture` painted with a theme gradient `{ gradient = "$primary" }`, then `$secondary`, `$tertiary`, `$accent`, `$destructive`, `$success`, `$warning` and `$info` (the `tokens.gradient` names), each named under it: "Primary", "Secondary", "Tertiary", "Accent", "Destructive", "Success", "Warning", "Info". They follow the theme bar (Textures 19).
  - The Width and Height sliders resize the preview at once; the pieces follow (Textures 17).
- **Replaces:** Textures 9 to 19 (section 4.0).
- **Not on this page:** class gradients (Class colors), protected parents in combat (Textures 31).

The check tiles, in order:

| Paint | Caption |
| --- | --- |
| `{ gradient = { kind = "linear", angle = 0, stops = { "white", "black" } } }` | "Angle 0: black at the top, white at the bottom." |
| the same with `angle = 90` | "Angle 90: black on the right." |
| `"$primary"` | "The accent color, flat." |
| `"pop/carnival"` | "Smooth bands left to right, with no gaps between them." |
| `"rare-earth/weathered-dirt"` | "Diagonal stripes clipped exactly to the box, nothing outside it." |
| `"synthwave/black-hole"` | "A roughly elliptical radial gradient with no seams." |
| `"synthwave/black-hole"`, on a texture set to `SetDrawLayer("ARTWORK", 6)` before it is painted | "Drawn at sublevel 6: a two-color stand-in, because there are not enough sublevels left for the pieces." |
| `"synthwave/coral-whirl-vortex"` | "A conic sweep: look for a seam or pinch near the center." |
| `"cyberpunk/digital-cluster"` | "Three soft blobs: right of center, left, and bottom right." |

### 4.7 Class colors

- **Purpose:** each class color as the client gives it, and the gradient derived from it.
- **Controls** (1 row): "Source": a Text, size `base`: "CUSTOM_CLASS_COLORS from another AddOn" when `type(CUSTOM_CLASS_COLORS) == "table"`, else "The game's class colors".
- **Live preview:**
  1. "Your class": a 64 x 24 `Kit.Texture` painted `"class:player"`, a 240 x 24 strip painted `"class/player"`, and the class name.
  2. "Every class": one row per `VCL.ClassFiles()` entry: the localized name (Text, size `base`, 110 wide), the class file (Text, size `sm`, tone `muted`, 90 wide), a 64 x 24 `Kit.Texture` painted `"class:<file>"`, its hex (Text, size `base`, 64 wide; `VCL.Color.ToHex(VCL.ClassColor(file))`, empty when `VCL.ClassColor` returns nil), a 240 x 24 strip painted `"class/<file>"`, and "You" after the player's class (630 wide in all).
     - The localized name comes from `LOCALIZED_CLASS_NAMES_MALE[file]` (Blizzard_FrameXMLBase's table, read only), when that is a table and the value a string that is not secret; otherwise the file. `VCL.ClassFiles()` already handles the undocumented `GetNumClasses`, so the page calls neither it nor `GetClassInfo`.
     - The player's class: the second value of `UnitClass("player")`, read in `pcall` and tested with `VCL.Secrets.IsSecret` before it is compared.
  - `refresh` updates the hex values; the paints follow by themselves.
- **Replaces:** Textures 24 (first half) and 25 (section 4.0).
- **Not on this page:** editing class colors.

### 4.8 Media

- **Purpose:** what LibSharedMedia offers, drawn or played: status bars, backgrounds, borders, fonts and sounds.
- **Controls** (1 row): "Type": Tabs `segmented` size `sm`: "Status bars", "Backgrounds", "Borders", "Fonts", "Sounds" (`statusbar`, `background`, `border`, `font`, `sound`; default `statusbar`).
- **Live preview:**
  1. A line: "Shared registry: LibSharedMedia-3.0" when `VCL.Media.HasShared()`, else "VaultComponentsLib's own list: no LibSharedMedia-3.0 found". Under it "%d entries, %d from VaultComponentsLib" (Text, size `base`, tone `muted`). For sounds when `type(PlaySoundFile) ~= "function"`: "Sounds cannot play: this client has no PlaySoundFile."
  2. One row per name in `VCL.Media.List(type)`, sorted without regard to case, at most 100, then "and %d more". A row is 40 tall: the name (Text, size `base`, one line) over its path (`VCL.Media.Fetch(type, name)`; Text, size `sm`, tone `muted`, one line), 220 wide; "Ours" (Text, size `sm`, tone `muted`) when the path is a string that starts with `Interface\AddOns\VaultComponentsLib\`. The path can also be a file ID (a number); pass it on as it is. Then the preview:
     - status bar: a 300 x 16 `Kit.Texture` painted `{ texture = <path>, color = "$primary" }`;
     - background: a 120 x 28 `Kit.Texture` painted `{ texture = <path> }`;
     - border: a 120 x 28 frame made from `BackdropTemplate` with `SetBackdrop({ edgeFile = path, edgeSize = 12 })`, in `pcall`; on failure the Text "could not draw" (probe P12);
     - font: a font string with `SetFont(path, 14, "")` showing "The quick brown fox jumps over the lazy dog 0123456789"; when `SetFont` returns false or errors, "missing";
     - sound: a Button, size `sm`, `neutral`, "Play", which runs `PlaySoundFile(path, "Master")` in `pcall`. It is disabled when `type(PlaySoundFile) ~= "function"`. `PlaySoundFile` is not in the API docs or the UI source at the pin (`bun run api:grep PlaySoundFile` finds nothing); LibSharedMedia and Lightning Bug call it the same guarded way. Probe P13.
  - Rows come from a pool; `refresh` lists again, since other AddOns can register more media at any time.
- **Replaces:** Textures 2, 3 and 4 (ours), and 8 together with the Testing page (section 4.0).
- **Not on this page:** choosing media for VaultUI (no setting uses them yet).

### 4.9 Components

> Changed 2026-12-21 by [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) ([settings-minimap-icons.md](settings-minimap-icons.md) section 1.5): what only Appearance showed moved here. A Button row with `forceStates = { focused = true }` at md, labelled "Focused"; in the Text section each size reads "%s: %d units. The quick brown fox jumps over the lazy dog." with the resolved size; a 420-wide line-spacing paragraph; `refresh` rewrites the numbers.
>
- **Purpose:** every VaultComponentsLib component in every variant and state, following the style, colors and mode as they change. This is the gallery (`/vui gallery`, and step 5 of the `new-component` skill).
- **Controls** (1 row): "Examples": a Switch, size `sm`, labelled "Disable all", which sets `disabled` on every interactive example and, when turned off, gives each example back its own `disabled` value; then "Last event: %s", or "No events yet" (Text, size `base`, 380 wide, one line).
- **The event line:** each example's callback writes `string.format(L["%s: %s"], <component name>, <details>)`, where the details are plain data such as `checked = true` or `value = 0.35`.
- **Live preview,** one section per component (rows use `Kit.Grid` or fixed widths so nothing passes 652). Changed 2026-12-19 by [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md): the Button section is a 4-column grid of Buttons 156 wide (4 x 156 + 3 x 8 = 648) with every variant of `Kit.BUTTON_VARIANTS` in four blocks (md, sm, md with hover forced, md with pressed forced; captions "Hover" and "Pressed"), then a row of Buttons in sizes `xs` to `xl`. IconButtons show every variant, and their sizes run `xs` to `xl` (the row is 44 tall). Neutral samples use `outline-neutral`.
  1. "Button": every variant in sizes `sm`, `md` and `lg`, one row per size, each Button 100 wide (6 x 100 + 5 x 8 = 640). Then "Open About" with `onClick = { command = "vaultui.openWindow", args = { page = "about" } }`, caption "A named command: opens the About page."
  2. "Icon button": every icon in `VCL.IconNames()` as an IconButton, `ghost`, size `md`, labelled with its name; the `x` icon in every variant; sizes `xs` to `lg` ("Extra small", "Small", "Medium", "Large"); one with `tooltip = false`.
  3. "Switch": "Off" and "On" (size `md`), each again with `disabled = true`; one in size `sm`; one with `forceStates = { hover = true }` and one with `{ pressed = true }`.
  4. "Slider": 0 to 100, step 1, value 40; 0 to 1, step 0.05, value 0.5; and a disabled one. Each with its value as Text.
  5. "Input": empty with the placeholder "Placeholder text"; one with the value "Some text"; one with `invalid = true`; a disabled one; one in size `sm`; one whose `onSubmit` writes the text to the event line (caption "Press Enter to send the text to the event line.").
  6. "Tabs": `segmented` size `md` with "First", "Second", "Third"; `segmented` size `sm` with a disabled item "Unavailable"; a vertical `nav`, 160 wide, with the heading "Group" over "First" and "Second".
  7. "Surface and separator": Surfaces `card`, `muted`, `popover`, `inset` and `window`, 120 x 64, each holding a Text naming it ("Card", "Muted", "Popover", "Inset", "Window"); a horizontal Separator 300 long and a vertical one 48 long (since ADR-0063 a second pair in the `glow` variant: `separatorGlow` and `separatorGlowVertical`).
  8. "Text": every size; the tones `default`, `muted` and `destructive`; `align` left, center and right ("Left", "Center", "Right") in 300-wide boxes; wrapping with `maxLines = 2`: "This text wraps at 300 units and stops after two lines, so the end of this long sentence is cut off when it runs past the second line."
  9. "Scroll area": a 300 x 120 ScrollArea holding 20 lines "Line %d". Caption: "Scroll this area with the mouse wheel; the page scrolls when the pointer is outside it."
- An unregistered command is not shown: it would report an error to Lightning Bug each session (`Commands.Watch`). `button_spec.lua` covers it headlessly.
- **Not on this page:** components that do not exist yet (section 1.2).

### 4.10 Testing

- **Purpose:** tools that make the game do what a bug or another AddOn would, so we can check how VaultUI, VaultComponentsLib and Lightning Bug handle it without installing anything.
- **Controls:** none.
- **Body:**
  1. "Errors": a Button, `neutral`, size `sm`: "Send a test error", which runs `C_Timer.After(0, function() error(L["VaultUI test error from the Testing page"]) end)`, so the error is raised outside every VaultUI guard. Caption: "Raises a Lua error on the next frame, outside VaultUI's error guards, so Lightning Bug catches it."
  2. "Broker launcher": "Broker launcher: registered" or "Broker launcher: not available" (the About page's keys); two Buttons, `neutral`, size `sm`: "Broker left-click" and "Broker right-click". Each calls `ns.Launcher.broker.OnClick(button, "LeftButton")` or `"RightButton"`. Hovering either (`HookScript("OnEnter")` on the Button, our own frame) runs `GameTooltip:SetOwner(button, "ANCHOR_TOP")`, `ns.Launcher.broker.OnTooltipShow(GameTooltip)` and `GameTooltip:Show()`; leaving hides the tooltip. Caption: "These buttons call the launcher as a broker display AddOn would. A left-click closes this window." Both are disabled when there is no broker object.
  3. "LibSharedMedia": a Button, `neutral`, size `sm`: "Register a test entry". It runs, in `pcall`, `LibStub("LibSharedMedia-3.0", true):Register("statusbar", "VaultUI Test Stripes", <path>)`, where the path is the `stripes` entry's `path` from `VCL.TextureList("fill")`, then `ns.Window.Refresh()`. This registers the way another AddOn would, straight with LibSharedMedia and not through `VCL.Media`. On success a status Text says "Registered: see Media, Status bars." and the button is disabled. Without LibSharedMedia the button is disabled and the status says "LibSharedMedia-3.0 is not loaded." Caption: "Registers a status bar texture straight with LibSharedMedia, as another AddOn would; the Media page then lists it. It stays until /reload, and other AddOns' texture pickers list it too." The key "VaultUI Test Stripes" is a shared media name, like "Vault Gloss", so it is not translated.
- **Replaces:** Foundation 3; Textures 7 partly and 8 (section 4.0).
- Changed 2026-12-19 by [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md): the page's neutral Buttons use `outline-neutral`, and a "Web look probes" section follows the Probes section ([web-look.md](web-look.md) section 10.1): four samples (a 120 x 32 Button with `focused` forced, a card Surface, a "Press and hold" Button and a pill Button) and a "Run web look probes" Button. W-P1 reports the focus ring's outset and slice margin; W-P2 checks that the card's frame is a whole number of physical pixels; W-P3 presses the button through its own `OnMouseDown` and passes if the scale still holds after 3 seconds (a cancellable `C_Timer.NewTimer`), then releases it; W-P4 presses the pill button and passes if a ripple played under a mask. W-P3 and W-P4 say "not run" under reduced motion; hiding the page cancels W-P3 and releases the button. The probes read the library's internal `widget.vcl`.

## 5. Components (VaultComponentsLib contract 0.7)

> Changed 2026-12-19 by [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md): the Base recipes and looks in this section are those of contract 0.7. The default look is now the web look, built from [web-look.md](web-look.md) section 5; behaviour, props and specs here still hold, except where that spec changes them (Switch thumb geometry, Slider's `thumbCenter`, segmented Tabs heights, Separator thickness).

### 5.1 Rules for every component

- Files: `Components/<Name>.lua`; its Base recipe in `Styles/Base/<Name>.lua`, which sets `ns.BaseRecipes.<Name>`; its contract in `contracts/Components/<Name>.lua` (`---@meta`). The contract file holds `VCL.<Name>Props: VCL.CommonProps`, the widget class, its methods, and `function VCL.<Name>(parent, props) end`, each marked "since contract 0.7". Frame-based widgets are `VCL.<Name>: VCL.Widget, <widget type>`; Text and Separator are `VCL.WidgetBase` plus their region type (section 5.2).
- Built like Button: `Widget.Init(frame, "<Name>", props, apply)`; `state.onProps` reacts to `SetProps`; methods mixed onto our own frame; scripts on our own frames only; `ns.Report` for misuse (a wrong prop value).
- **Every box part has its own frame.** `Paint.ApplyBox` ends by setting its frame's alpha, so two box parts painted on one frame would overwrite each other's opacity. The root's opacity dims the whole widget, because child frames inherit their parent's alpha. A root with opacity and no box sets it with `root:SetAlpha`.
- **Disabled:** the `disabled` prop, or a blocked behaviour prop, sets the `disabled` state and clears `hover` and `pressed`. Use the widget type's own `Enable` and `Disable` where it has them.
- **States** go through `Widget.SetState`. `forceStates` needs nothing in a component (section 5.2).
- **Values a widget owns** (Switch's `checked`; the `value` of Slider, Input and Tabs): the prop is the widget's current value. A player action changes it, stores it in the props table, and then calls back. `SetProps` and the setters change it without a callback. Say this in each contract, for web developers: these are not React-style controlled props; to refuse a change, set the old value back in the callback.
- **Callback names:** `onValueChange` for a value, `onCheckedChange` for Switch, `onClick`, and `onSubmit` for Input's Enter.
- **Recipes** have Button's shape (`Styles/Base.lua` today): `surface`, `variantOrder`, `base`, `variants`, `defaultVariants` (each variant prop's default from the contract), `states` and `compoundVariants` (`when` tables; entries with as many conditions apply in list order, so a pressed entry follows its hover entry). The tables in sections 5.4 to 5.12 give the values.
- **Sizes:** heights come from the recipe (a `size` token name or a number); widths from props or measured text. Turn token names into numbers with `ns.Style.Scale(tokens, scale, value)`, as Button does: `size` for heights, `space` for `paddingX`, `inset` and `gap`, `iconSize` for icon `size`, `borderWidth` for `thickness`.
- A component whose name would clash with a method the widget type already has (Slider's `SetValue`) uses a plain Frame as its root and keeps the native widget inside, in `frame.vcl.native` (internal, reachable by specs).
- **Specs** (`tests/VaultComponentsLib/<name>_spec.lua`, lower-case) cover at least: defaults; each variant's resolved tokens; each state; callbacks for user actions only; setters without callbacks; disabled, and that the disabled opacity goes away when it ends; the behaviour prop as a function, as a registered command, as an unregistered command (disabled until registered), and as a wrong value (reported, disabled); a restyle after `VCL.SetMode` or a style change (after `session:flush()`); `forceStates`.

### 5.2 Foundation changes

| Change | File | Contract text (all "since contract 0.7") |
| --- | --- | --- |
| `forceStates` | `Core/Widget.lua` | `VCL.CommonProps.forceStates?: table<VCL.State, boolean>`: states shown as always on, for galleries and previews. It changes the look only: a forced `disabled` still clicks (use `disabled`). Unknown names are reported once and ignored |
| `iconSize` tokens | `Core/Tokens.lua` | `VCL.Tokens.iconSize`: xs 12, sm 14, md 16, lg 20, xl 24 (UI units; the library's own, like `size`) |
| New part fields | contract `VCL.PartFields` | `size` (icon parts: an `iconSize` token or UI units), `thickness` (Separator: a `borderWidth` token or physical pixels), `inset` and `gap` (container parts: a space token or UI units) |
| `VCL.WidgetBase` | contract | `---@class VCL.WidgetBase` with `SetProps`, `GetProp` and `HasState`; `VCL.Widget` becomes `VCL.Widget: VCL.WidgetBase, Frame` (same methods; an addition). Text and Separator extend `VCL.WidgetBase` and their region type |
| `VCL.IsRestricted()` | `Core/Combat.lua` | True in combat lockdown or while any AddOn restriction other than Chat is active: what `VCL.AfterRestrictions` waits for. It reads false inside an `ADDON_RESTRICTION_STATE_CHANGED` handler, because the client's own check does; call it from a later frame |
| Restriction queue fix | `Core/Combat.lua` | No API change; add to `VCL.AfterRestrictions`'s text: "Queued calls run one frame after combat or a restriction ends, when nothing is restricted then." The event handler no longer flushes the restriction queue itself: on `PLAYER_REGEN_ENABLED` (after flushing the combat queue, as today) and on `ADDON_RESTRICTION_STATE_CHANGED` it runs `C_Timer.After(0, tryFlush)`, and `tryFlush` flushes only when the queue is not empty, `Combat.InLockdown()` is false and `Combat.Restricted()` is false |
| `VCL.TextureList(kind)` | `Core/Textures.lua` | The library's textures as new tables `{ name, label, path, width, height, kind, blend, slice, tile }`, sorted by name: `label` is the LibSharedMedia name ("Vault Gloss"), `blend` the kind's default blend mode, `slice` and `tile` as in the manifest. Only `kind` ("fill", "highlight", "shade" or "mask") when given |
| Icons | `Core/Icons.lua` (new) | `---@alias VCL.IconName "x"\|"check"\|"minus"\|"plus"\|"chevron-up"\|"chevron-down"\|"chevron-left"\|"chevron-right"` and `VCL.IconNames()`: the names, sorted, in a new table each call. The drawing is internal (section 5.3) |
| `Paint.ApplyText` alpha | `Core/Paint.lua` (internal) | When the target is a font string (`GetObjectType() == "FontString"`), always `SetAlpha(opacityOf(part.opacity, tokens) or 1)`: today it sets alpha only when the part has an opacity, so a dimmed label stays dim after `disabled` ends. Other targets (an EditBox) keep their alpha, which their root box sets |
| Base recipes split | `Styles/Base.lua`, `Styles/Base/Button.lua` | No API change. Each `Styles/Base/<Name>.lua` does `ns.BaseRecipes = ns.BaseRecipes or {}` and sets its entry; `Styles/Base.lua` registers Base with `components = ns.BaseRecipes`. Button's recipe moves unchanged |
| Contract split | `contracts/VaultComponentsLib.lua`, `contracts/Components/Button.lua` | The header says contract 0.7. `VCL.ButtonProps`, `VCL.Button` and its methods move unchanged. LuaLS reads the whole `contracts` folder (`.luarc.json`); packaging leaves it out |
| `/vui gallery` (was `/vcl gallery`, ADR-0044) | VaultUI `Core/Slash.lua` | Section 3.6 |
| Load order | `VaultComponentsLib.toc` | Section 9.2 |

**`forceStates` in `Widget.Resolve`:** when `props.forceStates` is a table with at least one known state set to true, resolve with a new table holding the widget's real states plus the forced ones, and use that union's bitmask (the sum of each state's bit, counted once) as the cache key. Otherwise resolve as today. `SetProps` already clears the cache, so a change of `forceStates` repaints at once. `HasState` keeps reporting the real states.

### 5.3 Icons

Icons are strokes drawn with the client's line regions, not texture files. A line needs no file, so an update shows it after `/reload`; it costs nothing from the 256 KB texture budget; and it follows the theme like text.

- **Verified:** `Frame:CreateLine(name, drawLayer, templateName, subLevel)`, `Line:SetStartPoint(relativePoint, relativeTo, offsetX, offsetY)`, `Line:SetEndPoint(...)` and `Line:SetThickness(thickness)` are in the API docs at the pin. Blizzard_GamepadTargeting draws a highlight from lines with `SetThickness` and `SetColorTexture`, the same way. How clean a diagonal stroke looks at small sizes is probe P5.
- **The strokes,** on a 24-unit design grid (y downward), each segment a line:

| Name | Strokes |
| --- | --- |
| `x` | (6,6) to (18,18); (18,6) to (6,18) |
| `plus` | (12,5) to (12,19); (5,12) to (19,12) |
| `minus` | (5,12) to (19,12) |
| `check` | (5,12.5) to (9.5,17) to (19,7) |
| `chevron-up` | (6,15) to (12,9) to (18,15) |
| `chevron-down` | (6,9) to (12,15) to (18,9) |
| `chevron-left` | (15,6) to (9,12) to (15,18) |
| `chevron-right` | (9,6) to (15,12) to (9,18) |

- **`ns.Icons` (internal):**
  - `Icons.Create(parent)`: a holder frame on `parent` with the mouse off and no lines yet.
  - `Icons.Apply(holder, name, part, tokens, inherited)`: returns false and hides the holder for an unknown name; otherwise:
    - size: `ns.Style.Scale(tokens, "iconSize", part.size or "md")`; `holder:SetSize(size, size)`; `k = size / 24`;
    - one line per segment (`holder:CreateLine(nil, "ARTWORK")`, created once and reused by index; lines left over from another icon are hidden), anchored with `SetStartPoint("TOPLEFT", holder, x1 * k, -y1 * k)` and `SetEndPoint("TOPLEFT", holder, x2 * k, -y2 * k)`;
    - where two segments of one stroke meet, each segment is extended past the joint by half the thickness along its own direction, so the outer corner has no notch;
    - thickness: `size / 12` UI units (2 grid units), and never less than one physical pixel (`PixelUtil.ConvertPixelsToUIForRegion(1, holder)`);
    - color: `SetColorTexture(r, g, b, a)` from `ns.Color.Resolve(part.color or inherited or "$foreground", tokens)`;
    - `part.opacity` sets the holder's alpha (the holder is its own frame).
  - `Icons.Names()`: the names, sorted; `VCL.IconNames()` returns a copy.
- **Spec** (`icons_spec.lua`): each name draws its documented segments with the right end points at size 16 (k = 2/3), joints extended; thickness at each `iconSize`; the color from the part, then the inherited color, then `$foreground`; an unknown name returns false and hides the holder; a second `Apply` with another icon reuses the lines and hides the extras; `VCL.IconNames()` is a sorted copy.

### 5.4 Surface

A box with a fill, border and shadow: cards, panels, popovers, the window itself.

#### Surface contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `variant` | one of `card`, `muted`, `popover`, `inset`, `window` | `card` | |
| `width`, `height` | number | none | Set with `SetSize` when given; otherwise anchor it |
| Common props | `host`, `radius`, `border`, `shadow`, `parts`, `forceStates` | | `shadow` on the `root` part (the surface) |

- Parts: `root` (a box). Base styles no states.
- Methods: those of every widget. Returns `VCL.Surface: VCL.Widget, Frame`.

#### Surface Base recipe

| Variant | `root` |
| --- | --- |
| base | `bg = "$card"`, `border = { width = "thin", color = "$border" }`, `radius = "lg"` |
| `card` | the base |
| `muted` | `bg = "$muted"`, `border = { width = "none" }` |
| `popover` | `bg = "$popover"`, `shadow = "floating"` |
| `inset` | `bg = "$background"` |
| `window` | `bg = "$background"`, `shadow = "floating"` |

Corners stay square (no `mask`) because borders cannot be rounded yet; a style may set `mask = true` on a borderless surface, such as `muted`.

#### Surface behaviour and specs

- A Frame with `Paint.Box`. It does not take the mouse; the caller decides.
- Spec cases: the default is `card` with a thin border; each variant's `bg`; `muted` has no border; `popover` and `window` show the shadow pieces; `parts` overrides `bg` (the swatch use); `width` and `height`; the fill follows `VCL.SetMode`.

### 5.5 Text

A font string painted from the theme: every label, caption and heading in the window.

#### Text contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `text` | any | `""` | Shown with `Secrets.ShowText`; secret text is never measured |
| `size` | one of `xs`, `sm`, `base`, `lg`, `xl`, `2xl`, `3xl`, `4xl` | `base` | The `fontSize` tokens |
| `tone` | one of `default`, `muted`, `destructive` | `default` | `default` and `muted` are checked for contrast on background, card and popover (the theme's rule 2). `destructive` is not: use it only beside words that say the same thing, never as the only sign of an error |
| `align` | one of `left`, `center`, `right` | `left` | |
| `width` | number | none | None: one line, no wrapping. A number wraps at that width |
| `maxLines` | integer | none | With `width` only. `maxLines = 1` with a `width` keeps text to one line, cut off at the width |
| `layer` | a draw layer | `ARTWORK` | |
| `disabled` | boolean | false | Dims the text |

- Parts: `text`. States: `disabled`.
- Returns `VCL.Text: VCL.WidgetBase, FontString`. It is a font string, not a frame: it cannot take the mouse. Change the text with `SetProps({ text = ... })` or the font string's own `SetText`; a repaint never changes the text.

#### Text Base recipe

| Axis or state | Value | `text` part |
| --- | --- | --- |
| base | | `fontSize = "base"`, `color = "$foreground"`, `justifyH = "LEFT"` |
| `size` | each name | `fontSize = <the name>` |
| `tone` | `muted` | `color = "$muted-foreground"` |
| `tone` | `destructive` | `color = "$destructive"` |
| `align` | `center`, `right` | `justifyH = "CENTER"`, `"RIGHT"` |
| state | `disabled` | `opacity = "disabled"` |

Variant order: `size`, `tone`, `align`.

#### Text behaviour and specs

- `parent:CreateFontString(nil, layer, "GameFontHighlight")`, so it has a font before any text; `Paint.ApplyText` then sets the font, size, color, spacing, alpha and no shadow.
- With `width`: `SetWidth(width)`, `SetWordWrap(true)`, and `SetMaxLines(maxLines)` when given. Without: `SetWordWrap(false)`.
- Spec cases: defaults; each size gives its token's font size; tones; align; wrapping; `maxLines`; disabled opacity, and alpha 1 again after `disabled` ends; `text` through `SetProps`; secret text shown and not measured (`Harness.secret`); a restyle keeps the text; no shadow from the template.

### 5.6 Separator

A one-pixel line between sections.

#### Separator contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `orientation` | `horizontal` or `vertical` | `horizontal` | |
| `length` | number | none | Width (horizontal) or height (vertical); otherwise anchor both ends |
| `layer` | a draw layer | `BORDER` | |

- Parts: `root` with `bg` and `thickness`. Returns `VCL.Separator: VCL.WidgetBase, Texture`.

#### Separator Base recipe

`root`: `bg = "$border"`, `thickness = "thin"`.

#### Separator behaviour and specs

- A texture on the parent, colored with `SetColorTexture` from `ns.Color.Resolve`. Its thickness is converted from physical pixels with `PixelUtil.ConvertPixelsToUIForRegion`, as box borders are.
- Spec cases: horizontal by default, 1 pixel thick; vertical; `length`; `thickness = "thick"` gives 2 pixels; the color follows the mode.

### 5.7 IconButton

A square button that shows an icon instead of a label.

#### IconButton contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `icon` | `VCL.IconName` | required | An unknown name is reported; the button shows no icon and still works |
| `label` | string | required | What the button does. It is the tooltip text |
| `variant` | one of `default`, `secondary`, `neutral`, `outline`, `ghost`, `destructive` | `default` | As Button, with the same default. Icon buttons in toolbars usually pass `ghost` |
| `size` | one of `xs`, `sm`, `md`, `lg` | `md` | Squares of 22, 26, 32, 38 with icons of 12, 14, 16, 20 |
| `disabled` | boolean | false | |
| `tooltip` | boolean | true | Shows `label` in `GameTooltip` on hover |
| `onClick` | `VCL.Action` | none | `details = { button = <mouse button> }` |

- Parts: `root` (a box), `icon` (`size`, `color`, `opacity`). States: `hover`, `pressed`, `focused`, `disabled`.
- Methods: `SetIcon(name)`, `GetIcon()`, `SetLabel(text)`, `GetLabel()`, `SetDisabled(disabled)`, `IsDisabled()`, `SetOnClick(action)`. Returns `VCL.IconButton: VCL.Widget, Button`.
- Contract note: a style that restyles Button does not restyle IconButton; it sets `IconButton` too (there is no recipe inheritance between components in this version).

#### IconButton Base recipe

Built in `Styles/Base/IconButton.lua` from Button's Base recipe, which loads first: a deep copy of `ns.BaseRecipes.Button`'s `variants.variant`, `states`, `compoundVariants` and `defaultVariants`, so Base's IconButton always matches Base's Button in color, hover, pressed, focus and disabled. Then its own parts:

| Axis | Value | Parts |
| --- | --- | --- |
| base | | `root`: Button's base `root`, with `height = "md"` and no `paddingX`; `icon`: `size = "md"` |
| `size` | `xs`, `sm`, `md`, `lg` | `root.height` and `icon.size` set to the same name (replaces Button's `size` axis) |

The icon's color is the root's `fg`, as Button's label is. Variant order: `variant`, `size`. Surface part: `root`.

#### IconButton behaviour and specs

- A Button with `Paint.Box` and an icon holder from `ns.Icons.Create(root)`, centred; `ns.Icons.Apply(holder, props.icon, parts.icon, tokens, root.fg)` on each paint. Width equals height.
- Scripts as Button's (hover, pressed, click, the behaviour checks). `SetMotionScriptsWhileDisabled(true)`, so a disabled button still shows its tooltip; it never takes the hover state while disabled.
- Tooltip: on enter, when `tooltip` is not false, `GameTooltip:SetOwner(self, "ANCHOR_TOP")`, `GameTooltip:SetText(label)`, `GameTooltip:Show()`; on leave, `GameTooltip:Hide()` when this button showed it.
- Spec cases: defaults (`default`, 32 x 32, icon 16, the `x` icon's two lines); each variant's fill, hover and pressed equal Button's for the same variant; the icon color follows `fg`; an unknown icon is reported and hidden; the tooltip on enter and leave, and none with `tooltip = false`; disabled: no click, no hover, the tooltip still shows, and the dimming ends with `disabled`; `onClick` details; commands; `SetIcon`; sizes.

### 5.8 Switch

An on/off control with a track and a thumb.

#### Switch contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `checked` | boolean | false | The switch's current state (section 5.1: it owns it) |
| `disabled` | boolean | false | |
| `label` | string | none | Text to the right of the track; clicking it toggles too |
| `size` | `sm` or `md` | `md` | Track 28 x 16 or 36 x 20 |
| `onCheckedChange` | `VCL.Action` | none | `details = { checked = <boolean> }`; only when the player toggles it |

- Parts: `root` (opacity only), `track` (a box), `thumb` (a box), `label` (text). States: `hover`, `pressed`, `checked`, `disabled`. `focused` exists but Base draws nothing for it: rings are square.
- Methods: `SetChecked(checked)` and `Toggle()` (neither calls back), `GetChecked()`, `SetLabel(text)`, `SetDisabled(disabled)`, `IsDisabled()`, `SetOnCheckedChange(action)`. Returns `VCL.Switch: VCL.Widget, Button`.

#### Switch Base recipe

| Axis or state | Value | Parts |
| --- | --- | --- |
| base | | `track`: `bg = "$muted"`, `radius = "full"`, `mask = true`, `height = 20`; `thumb`: `bg = "$muted-foreground"`, `radius = "full"`, `mask = true`; `label`: `fontSize = "base"`, `color = "$foreground"` |
| `size` | `sm` | `track`: `height = 16`; `label`: `fontSize = "sm"` |
| state | `hover` | `track`: `bg = "$muted-hover"` |
| state | `pressed` | `track`: `bg = "$muted-pressed"` |
| state | `checked` | `track`: `bg = "$primary"`; `thumb`: `bg = "$primary-foreground"` |
| state | `checked+hover` | `track`: `bg = "$primary-hover"` |
| state | `checked+pressed` | `track`: `bg = "$primary-pressed"` |
| state | `disabled` | `root`: `opacity = "disabled"` |

Surface part: `track`. Every pairing is checked for contrast: `muted-foreground` on `muted` and `primary-foreground` on `primary` (the theme's rule 1).

#### Switch behaviour and specs

- The root is a Button sized to the track, plus 8 and the label's width when there is a label. The track is a child frame with `Paint.Box`, 1.8 times as wide as it is tall (rounded); the thumb is a child frame of the track with its own `Paint.Box`, `height - 4` square, 2 in from the track's left edge when off and from its right edge when on. The root's opacity is set with `root:SetAlpha`. No animation in this version.
- A click, when not disabled: flip `checked`, store it in the props, set the `checked` state, then run `onCheckedChange` with `{ checked = <new value> }`.
- Spec cases: defaults (off, 36 x 20, thumb 16); a click turns it on and calls back with true, a second with false; `SetChecked` and `Toggle` do not call back; disabled ignores clicks, and the root's alpha is back to 1 after `disabled` ends; commands; track and thumb fills for each state; `checked+hover`; size `sm`; the label is part of the click area; `forceStates = { checked = true }`.

### 5.9 Slider

A horizontal slider for a number.

#### Slider contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `min`, `max` | number | 0, 100 | |
| `step` | number | 1 | Values snap to `min + n * step` |
| `value` | number | `min` | The current value (section 5.1), clamped and snapped |
| `width` | number | 160 | |
| `disabled` | boolean | false | |
| `onValueChange` | `VCL.Action` | none | `details = { value = <number> }`; only when the player moves it |

- Parts: `root` (opacity, height), `track`, `range`, `thumb` and `thumbCenter` (boxes, each on its own frame). States: `hover` (the pointer is over it), `pressed` (dragging), `disabled`.
- Methods: `SetValue(value)` (clamps and snaps; no callback), `GetValue()`, `SetMinMax(min, max)`, `SetStep(step)`, `SetDisabled(disabled)`, `IsDisabled()`, `SetOnValueChange(action)`. Returns `VCL.Slider: VCL.Widget, Frame`: a frame that holds the native slider, because the native slider's own `SetValue` and `GetValue` would clash.

#### Slider Base recipe

| State | Parts |
| --- | --- |
| base | `root`: `height = 20`; `track`: `bg = "$muted"`, `radius = "full"`, `mask = true`, `height = 4`; `range`: `bg = "$primary"`, `radius = "full"`, `mask = true`; `thumb`: `bg = "$primary"`, `radius = "full"`, `mask = true`, `height = 14`; `thumbCenter`: `bg = "$primary-foreground"`, `radius = "full"`, `mask = true`, `height = 6` |
| `hover` | `thumb`: `bg = "$primary-hover"` |
| `pressed` | `thumb`: `bg = "$primary-pressed"` |
| `disabled` | `root`: `opacity = "disabled"` |

A ring around a round thumb would be square, so the thumb is two discs: `primary` with a `primary-foreground` centre.

#### Slider behaviour and specs

- The native slider: `CreateFrame("Slider", nil, root)`, covering the root, with `SetOrientation("HORIZONTAL")`, `SetMinMaxValues`, `SetValueStep(step)` and `SetObeyStepOnDrag(true)` (all verified). Its thumb texture is the library's `white` texture (`SetThumbTexture(<path>)`), sized to the thumb and made invisible with its vertex alpha. The `thumb` frame is anchored by its centre to that thumb texture's centre, so it moves with the value; `thumbCenter` is its child. The `range` frame runs from the track's left edge to the thumb texture's centre. Probe P4.
- The native slider's `OnValueChanged` snaps the value. While the widget itself is setting the value (a `quiet` flag around its own `SetValue` calls), nothing else happens. Otherwise it stores the value and runs `onValueChange`.
- Hover from the native slider's `OnEnter` and `OnLeave`; pressed from `OnMouseDown` and `OnMouseUp`. Disabled uses the native `SetEnabled`. The mouse wheel is left off, so a page under the pointer scrolls.
- Spec cases: defaults (0 to 100, value 0, 160 wide); `SetValue` clamps and snaps without a callback; a player change calls back once with the snapped value; steps of 0.05 snap without float noise (0.35, not 0.35000000001); disabled ignores input; `SetMinMax` clamps the value again; hover and pressed fills; the thumb frame is anchored to the native thumb texture.

### 5.10 Input

A one-line text field.

#### Input contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `value` | string | `""` | The current text (section 5.1) |
| `placeholder` | string | none | Shown while the field is empty |
| `width` | number | 160 | |
| `size` | `sm` or `md` | `md` | Heights 26 or 32 |
| `maxLetters` | integer | 64 | |
| `disabled` | boolean | false | |
| `invalid` | boolean | false | Draws the field as wrong |
| `selectOnFocus` | boolean | true | Selects all text when the field takes the focus |
| `onValueChange` | `VCL.Action` | none | `details = { value = <string> }`; each change the player types |
| `onSubmit` | `VCL.Action` | none | `details = { value = <string> }`; on Enter |

- Parts: `root` (a box), `text` (the field's font), `placeholder` (text). States: `hover`, `focused`, `invalid`, `disabled`.
- Methods: `SetValue(text)` (no callback), `GetValue()`, `SetInvalid(invalid)`, `SetDisabled(disabled)`, `IsDisabled()`, `SetOnValueChange(action)`, `SetOnSubmit(action)`. The edit box's own `SetFocus`, `ClearFocus` and `HasFocus` work as usual. Returns `VCL.Input: VCL.Widget, EditBox`.

#### Input Base recipe

| Axis or state | Value | Parts |
| --- | --- | --- |
| base | | `root`: `bg = "$background"`, `border = { width = "thin", color = "$input" }`, `height = "md"`, `paddingX = "3"`; `text`: `fontSize = "base"`, `color = "$foreground"`; `placeholder`: `fontSize = "base"`, `color = "$muted-foreground"` |
| `size` | `sm` | `root`: `height = "sm"`, `paddingX = "2"`; `text` and `placeholder`: `fontSize = "sm"` |
| state | `hover` | `root`: `border = { color = "$ring" }` |
| state | `focused` | `root`: `border = { color = "$ring" }`, `ring = { width = "thick", color = "$ring", offset = 1 }` |
| state | `invalid` | `root`: `border = { color = "$destructive" }` |
| state | `focused+invalid` | `root`: `ring = { width = "thick", color = "$destructive", offset = 1 }` |
| state | `disabled` | `root`: `opacity = "disabled"` |

Borders and rings merge field by field, so a state that sets only `color` keeps the width.

#### Input behaviour and specs

- `CreateFrame("EditBox", nil, parent)` with `SetAutoFocus(false)`, `SetMultiLine(false)`, `SetMaxLetters`, and `SetTextInsets(paddingX, paddingX, 0, 0)`. The edit box is the root box (`Paint.Box`). It takes `SetFont`, `SetTextColor`, `SetSpacing`, `SetJustifyH` and `SetShadowColor` (verified), so `Paint.ApplyText` paints its text; that leaves the edit box's alpha to the root box (section 5.2). It must have a font before its first `SetText`: paint it once first.
- The placeholder is a font string on the edit box, shown while the text is empty.
- Scripts: `OnTextChanged(self, userInput)` updates the placeholder, and when `userInput` is true and the `quiet` flag is off, stores the value and runs `onValueChange`. `OnEnterPressed` runs `onSubmit`, then `ClearFocus()`. `OnEscapePressed` and `OnTabPressed`: `ClearFocus()`. `OnEditFocusGained`: the `focused` state, and `HighlightText()` when `selectOnFocus`. `OnEditFocusLost`: `focused` off and `HighlightText(0, 0)`. `OnEnter` and `OnLeave`: hover.
- Disabled: `ClearFocus()` and `Disable()`; `Enable()` when it ends (verified).
- Spec cases: defaults; `SetValue` without a callback; typing calls `onValueChange`; Enter calls `onSubmit` and clears the focus; Escape clears the focus; the focused border and ring; the invalid border, and its ring while focused; disabled, and the edit box's alpha back to 1 after it ends; the placeholder shows only while empty; `maxLetters`; `selectOnFocus`; commands; size `sm`.

### 5.11 Tabs and TabsTrigger

A row or column of choices, one of them selected: segmented controls and the window's navigation. Tabs draws the tab list only, like shadcn's `TabsList` with its `TabsTrigger`s; the caller shows the content for the selected value. There is no `TabsContent` in this version. Say both in the contract.

#### Tabs contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `items` | `VCL.TabsItem[]` | `{}` | `{ value = <string>, label = <string>, disabled = <boolean> }`, or `{ heading = <string> }`: a group label in a vertical list, like shadcn's sidebar group labels (vertical only) |
| `value` | string | the first enabled item | The selected item's value (section 5.1) |
| `orientation` | `horizontal` or `vertical` | `horizontal` | |
| `variant` | `segmented` or `nav` | `segmented` | |
| `size` | `sm` or `md` | `md` | |
| `width` | number | horizontal: none; vertical: 160 | Horizontal with a width: the triggers share it evenly |
| `itemWidth` | number | none | Horizontal: each trigger this wide instead of its label's width plus padding |
| `disabled` | boolean | false | Every trigger |
| `onValueChange` | `VCL.Action` | none | `details = { value = <string>, previous = <string or nil> }`; only for the player's clicks |

- Parts of `Tabs`: `root` (a box with `inset` and `gap`), `heading` (text). Parts of `TabsTrigger`: `root` (a box), `label` (text).
- States: `Tabs`: `disabled`. `TabsTrigger`: `hover`, `pressed`, `selected`, `disabled`.
- Methods: `SetValue(value)` (no callback), `GetValue()`, `SetItems(items)` (keeps the value when it is still there, else the first enabled item), `SetDisabled(disabled)`, `IsDisabled()`, `SetOnValueChange(action)`. Returns `VCL.Tabs: VCL.Widget, Frame`.
- Each trigger is a widget of the component `TabsTrigger`. It gets `variant`, `size`, `orientation` and `host` from the Tabs. `contracts/Components/Tabs.lua` documents it too: `---@class VCL.TabsTrigger: VCL.Widget, Button`, made by Tabs and never created directly; styles restyle it under the component name `TabsTrigger`; since contract 0.7. Specs reach the triggers through `tabs.vcl.triggers`.

#### Tabs Base recipes

`Tabs` (variant order `variant`, `orientation`):

| Axis | Value | `root` and `heading` |
| --- | --- | --- |
| base | | `root`: `bg = "$muted"`, `radius = "lg"`, `inset = "1"`, `gap = "1"`; `heading`: `fontSize = "sm"`, `color = "$muted-foreground"`, `justifyH = "LEFT"` |
| `variant` | `nav` | `root`: `bg = "transparent"`, `inset = "0"` |
| state | `disabled` | `root`: `opacity = "disabled"` |

`TabsTrigger` (variant order `variant`, `size`):

| Axis or state | Value | Parts |
| --- | --- | --- |
| base | | `root`: `bg = "transparent"`, `fg = "$muted-foreground"`, `height = "sm"`, `paddingX = "3"`, `radius = "md"`; `label`: `fontSize = "base"`, `justifyH = "CENTER"` |
| `variant` | `nav` | `root`: `height = "md"`, `paddingX = "4"`; `label`: `justifyH = "LEFT"` |
| `size` | `sm` | `root`: `height = "xs"`, `paddingX = "2"`; `label`: `fontSize = "sm"` |
| state | `hover` | `root`: `fg = "$foreground"` |
| state | `selected` | `root`: `bg = "$background"`, `fg = "$foreground"` |
| state | `disabled` | `root`: `opacity = "disabled"` |

Compound variants for `nav`, in this order: hover gives `bg = "$muted"`, `fg = "$foreground"`; pressed gives `bg = "$muted-pressed"`, `fg = "$foreground"`; selected gives `bg = "$accent"`, `fg = "$accent-foreground"`; selected with hover gives `bg = "$accent-hover"`; selected with pressed gives `bg = "$accent-pressed"` (both keep `fg = "$accent-foreground"`).

A `segmented` list at size `md` is 32 tall (a 26-unit trigger and 3 on each side), the height of a `md` Button; at size `sm` it is 28 tall.

#### Tabs behaviour and specs

- Horizontal: triggers left to right, `gap` apart, `inset` from the edges. Vertical: top to bottom, each as wide as the list less twice the `inset`; a heading item is a font string 24 tall at the triggers' left padding.
- A click on an enabled trigger that is not selected selects it and runs `onValueChange`. A click on the selected one does nothing.
- Triggers are reused from a pool when `SetItems` runs. Labels are measured only when `Secrets.CanMeasure` allows.
- Spec cases: defaults; a click selects and calls back with `value` and `previous`; the selected trigger ignores clicks; a disabled item ignores clicks; `SetValue` does not call back; `SetItems` keeps or replaces the value; vertical positions and the heading; the selected `segmented` fill `$background`; `nav` selected `$accent` and hover `$muted`; size `sm` is 28 tall; commands.

### 5.12 ScrollArea

A clipped area that scrolls its content with the mouse wheel and a thin scrollbar.

#### ScrollArea contract

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `width`, `height` | number | none | Otherwise anchor it |
| `scrollStep` | number | 40 | UI units per notch of the mouse wheel |
| `scrollbar` | `auto` or `never` | `auto` | `auto`: the bar shows only when the content is taller than the area, and its 12-unit gutter is always kept free, so text never re-wraps when it appears. `never`: no bar, no gutter |

- Parts: `root` (a box), `scrollbar` (a box: the track), `thumb` (a box), each on its own frame. States: `highlighted` (the pointer is over the scrollbar) and `pressed` (the thumb is being dragged).
- Methods: `GetContent()` (the frame to put content in), `SetContentHeight(height)`, `GetScroll()`, `SetScroll(offset)` (clamped), `ScrollToTop()`, `GetScrollRange()`. Returns `VCL.ScrollArea: VCL.Widget, Frame`.

#### ScrollArea Base recipe

| State | Parts |
| --- | --- |
| base | `root`: `bg = "transparent"`; `scrollbar`: `bg = "transparent"`; `thumb`: `bg = "$border"`, `radius = "full"`, `mask = true` |
| `highlighted` | `thumb`: `bg = "$muted-foreground"` |
| `pressed` | `thumb`: `bg = "$foreground"` |

#### ScrollArea behaviour and specs

- A root frame holding a `ScrollFrame` (all of the root, less the gutter on the right) and a content frame set with `SetScrollChild`. The content is as wide as the scroll frame.
- The scrollbar is a native vertical slider 8 wide at the right edge, from top to bottom. Its thumb texture is the library's `white` texture, invisible; the `thumb` frame (6 wide) is anchored to it as Slider's is. The thumb is as long as `visible / content` of the track, and at least 24.
- The scroll range is `max(0, content height - visible height)`. The bar's value and `ScrollFrame:SetVerticalScroll` follow each other.
- The mouse wheel is on for the scroll frame: `OnMouseWheel(delta)` scrolls by `-delta * scrollStep`, clamped.
- `SetContentHeight(height)` sets the content's height, runs `UpdateScrollChildRect()`, then updates the range, the thumb and (with `auto`) whether the bar shows, and clamps the scroll. `OnScrollRangeChanged` does the same, because the game fires it when the content's size changes.
- No callbacks in this version.
- Spec cases: the content is 12 narrower than the area with `auto` and as wide with `never`; short content shows no bar and a range of 0; tall content shows the bar, with the right range and a thumb length in proportion and at least 24; the wheel scrolls by `scrollStep` and stops at both ends; `SetScroll` clamps; dragging the bar scrolls; the `highlighted` and `pressed` thumb fills.

## 6. Style settings: mode and reduced motion

`addons/VaultUI/Modules/Style.lua` gains two per-profile settings:

| Setting | Values | Default | Applied with |
| --- | --- | --- | --- |
| `mode` | `"dark"`, `"light"` | `"dark"` | `VCL.SetMode` |
| `reducedMotion` | true, false | false | `VCL.Animate.SetReducedMotion` |

- `DEFAULTS`, `Style.KEYS` and the `defaults` passed to `Kernel.RegisterInternal` gain both. Update the header comment, which still says the settings window does not exist.
- `Style.Parse(key, value)` branches on the key. `accent` and `surface` keep today's rules (a color is never a mode). `mode`: a string, trimmed and lower-cased, `"dark"` or `"light"`; `"default"` gives `"dark"`; anything else nil. `reducedMotion`: a boolean as it is; `"default"` gives false; anything else nil.
- `Style.Get` reads both like the colors: a saved value that no longer parses reads as the default.
- `Style.Set(key, value)` accepts both: it saves, then calls `VCL.SetMode` or `VCL.Animate.SetReducedMotion` instead of `Style.Apply`. It returns `true, <value>`, or `false, "off"` while the module is off, or `false, "invalid"`. The color keys work as today.
- **`false` is a valid value now.** Three places in today's code treat a false value as missing and must change: `Set`'s unknown-key check (`not DEFAULTS[key]` would reject `reducedMotion`: use `DEFAULTS[key] == nil`), `Set`'s invalid check (`not parsed`: use `parsed == nil`), and `Get` (`(saved and Parse(...)) or DEFAULTS[key]` happens to work for false; write it as an explicit nil check).
- New `Style.IsOn()`: true when the module's handle has its settings (`handle.db`) and its state is not `"disabled"`, the same test `Set` makes. The window's theme bar and the Appearance, Motion and Palette pages use it.
- `OnEnable` also applies both. `OnProfileChanged` applies both when the handle's state is `"enabled"`. `OnDisable` leaves them as they are: the library has no "unset".
- `VCL.SetMode`, called by another AddOn, stays a session-only switch; it does not change the saved setting.
- `/vui mode` sets the saved mode (ADR-0044, section 3.6). No new slash word or named command for reduced motion.
- **Spec cases** (`tests/VaultUI/style_spec.lua`): defaults are dark and false; setting `light` changes `VCL.GetMode()` and is saved; an unknown mode is `"invalid"` and changes nothing; `reducedMotion` true turns on `VCL.Animate.IsReducedMotion()`, and false turns it off again; both survive a reload; a profile change applies the new profile's values; while the module is off, `Set` returns `"off"` and `IsOn()` is false; `VCL.SetMode("light")` leaves `Style.Get("mode")` as saved.

## 7. Lightning Bug's close icon

The exact change to `addons/!LightningBug/Window.lua`. It needs nothing from the other units: it uses VaultComponentsLib's IconButton when the library has one, and draws its own otherwise.

1. **A new local `makeCloseButton(parent)`,** next to `makeButton`:
   - When `library()` returns the library and `type(VCL.IconButton) == "function"`: `pcall(VCL.IconButton, parent, { icon = "x", label = "Close", variant = "neutral", size = "sm", onClick = function() Window.Hide() end })`. On success, use it. If the call raised an error, keep that reason in `Window.libraryError` when it is still empty, as `makeButton` does.
   - Otherwise Lightning Bug's own: a 24 x 24 `Button` with:
     - two lines in an X: `button:CreateLine(nil, "ARTWORK")` each, `SetThickness(2)`, `SetColorTexture(1, 0.83, 0.35, 1)` (the title's gold), one from `("TOPLEFT", button, 7, -7)` to `("TOPLEFT", button, 17, -17)` and one from `(17, -7)` to `(7, -17)`;
     - a hover fill: a `BACKGROUND` texture with `SetColorTexture(1, 0.83, 0.35, 0.15)` (the list's selected-row color), all of the button, shown on enter and hidden on leave;
     - a tooltip: on enter `GameTooltip:SetOwner(self, "ANCHOR_TOP")`, `GameTooltip:SetText("Close")`, `GameTooltip:Show()`; on leave `GameTooltip:Hide()`;
     - `OnClick`: `Window.Hide()`.
   - No Blizzard template and no texture file, so nothing can fail to load.
2. **Placement:** in `create()`, after the title: `close:SetPoint("CENTER", frame, "TOPRIGHT", -21, -20)`. Its centre sits on the title line, so the 26-unit IconButton ends 8 from the right edge, and the 24-unit fallback 9.
3. **The status line** stops short of it: `status:SetPoint("RIGHT", frame, "RIGHT", -(PAD + 26 + 8), 0)`.
4. **The bottom row:** remove the "Close" button. Anchor Copy with `copy:SetPoint("BOTTOMRIGHT", -PAD, PAD)`. Full / short stays to Copy's left.
5. **For the specs:** `Window.CloseButton()` returns the close button, nil until the window first opens, like `Window.Status()`.
6. **Header comment:** "No Escape-to-close yet: adding the frame to UISpecialFrames writes into Blizzard's table (taint), and SetPropagateKeyboardInput is restricted during combat. Use the close button at the top right, or /lbug."

The label stays English "Close", as all of Lightning Bug's labels are. `tests/LightningBug/window_spec.lua` (update the cases that count six Buttons or check `variants.Close`):

- **With the library's IconButton:** the spec replaces `VCL.IconButton` with its own recorder (spec-local; it returns a plain Button frame), so it tests Lightning Bug's call without waiting for the component. It is called once with `icon = "x"`, `label = "Close"`, `variant = "neutral"`, `size = "sm"`; running its `onClick` hides the window. `VCL.Button` is now asked for five buttons (the spec's `made` list: the BugGrabber fix button, Copy, Full / short, Session / all, Clear all), none labelled "Close", and the contrast and hover checks still hold for them; the status line ends at `-(PAD + 26 + 8)`.
- **With the real IconButton** (only when the library has one; the case passes without checking anything before the component unit lands): the close button's `GetProp("icon")` is `"x"` and a click hides the window.
- **When the library has no IconButton** (the spec sets it to nil): Lightning Bug's own X, with two lines of thickness 2 and the end points above; a click hides the window; entering shows "Close" in `GameTooltip` and the hover fill; leaving hides both.
- **Without the library:** the same.
- **When `VCL.IconButton` raises an error:** Lightning Bug's own X, and `Window.libraryError` is set.

## 8. Locale keys (enUS)

`L` returns its key when there is no translation (`Core/Locale.lua`), so the English table stays empty. Use these keys exactly; a unit that needs another string adds it and lists it in its report. Strings already in VaultUI keep their keys. A key is shared wherever its English is the same (Hover, Width, Small).

`Core/Window.lua`:

```text
Close
Developer
Change colors                                        (since ADR-0057; unused since ADR-0065)
Dark
Light
This page failed to load. Lightning Bug has the details.
Open the VaultUI window
Opens the VaultUI window, at the page args.page names when there is one.
VaultUI needs VaultComponentsLib contract %s or newer (found %s). Update VaultComponentsLib.
version %s, plugin API %d.%d                       (existing)
The VaultUI window opens when combat ends.           (only if probe P3 fails)
```

"Previous accent" and "Next accent" were removed with the arrows (ADR-0057).

Since ADR-0057 (`Core/WindowKit.lua`, `Pages/Components.lua`, `Pages/Appearance.lua`): the Button variant labels `Tertiary`, `Success`, `Info`, `Warning`, `Outline primary`, `Outline secondary`, `Outline tertiary`, `Outline neutral`, `Primary` (the short label of `outline-primary`) and `Link`, and the size `Extra large`.

Since ADR-0057 (`Pages/Testing.lua`, the web look probes):

```text
Web look probes
Run web look probes
Focus ring
Press and hold
Ripple
Is the focus ring nine-sliced around a 120 x 32 button?
Is a card's frame a whole number of pixels?
Does a held press keep the button small for 3 seconds?
Is a ripple on a pill button clipped to the pill?
Hold on: the button is pressed for 3 seconds.
The focused button shows no focus-ring texture.
The ring's slice margins could not be read.
The ring's width could not be read.
The ring texture is not nine-sliced.
The ring sits %s units outside, slice %s. Check by eye: 12-unit corners, no stretched corners.
The card has no frame.
PixelUtil is missing.
The pixel size could not be read.
The frame is %s units, %s physical pixels, at UI scale %s. Check every side by eye at 0.64 and 1.0.
Reduced motion is on: there is no press scale to hold.
The press did not start a scale animation.
The scale still held after 3 seconds; the button was small until released.
The scale stopped before 3 seconds.
Reduced motion is on: no ripple is drawn.
The press drew no ripple.
The ripple has no mask: it is not clipped.
A ripple played under a mask. Check by eye that it is cut to the pill.
The probe stopped with an error: %s
```

`Core/Slash.lua` and `Core/Launcher.lua`:

```text
The VaultUI window could not open. /vui help lists the commands.
/vui opens the window. Commands: /vui help, /vui version, /vui plugins, /vui profile [name], /vui accent [color], /vui surface [color], /vui colors, /vui mode [dark|light|default], /vui gallery
VaultComponentsLib %s, style: %s, mode: %s
mode: %s
usage: /vui mode dark, light or default
The Style module is turned off, so the mode cannot change.
Unknown mode "%s". Use dark, light or default.
Left-click: open or close the window
```

The old help lines (the one without `mode` and `gallery`, and the one before the window) and "Left-click: version and commands" are no longer used. Changed 2026-12-19 by [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md): the help line lists `/vui secondary [color], /vui tertiary [color], /vui background [color]` in place of `/vui surface [color]`; `secondary: %s`, `tertiary: %s` and `background: %s` are new (`surface: %s` is gone); "Buttons use %s in this mode. ..." is replaced by "Primary buttons use %s in this mode. A hex color sets the hue; the palette sets each shade's lightness.", with "Secondary buttons use %s ..." and "Tertiary buttons use %s ..." beside it. The `mode` and `gallery` words, the second version line and their keys come from ADR-0044.

`Pages/Appearance.lua` (changed 2026-12-19 by [ADR-0054](../decisions/ADR-0054-a-select-component-and-a-palette-swatch-picker.md): `family or #hex`, `Previous color`, `Next color`, `Buttons use %s` and `Backgrounds use %s` are gone; `#rrggbb` and `Custom %s` are new. The Fonts page's keys, `Previous font`, `Next font` and `Could not load` among the removed ones, are in [select-and-swatch-picker.md](select-and-swatch-picker.md) section 11; changed 2026-12-19 by [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md): `Mode`, `Dark` and `Light` are no longer used on this page, and the description is now "Your colors. Every change shows at once in the examples below and in every VaultUI window. The switch in the title bar sets light or dark mode.", which has no locale entry yet and uses the English fallback):

```text
Appearance
Colors and light or dark mode. Every change shows at once in the examples below and in every VaultUI window.
Accent
Surface
Mode
Dark
Light
#rrggbb
Custom %s
Reset
Buttons
Each variant at rest and with each state forced on. Hover and pressed fills must look clearly different from rest, and every label must stay crisp.
Rest
Hover
Pressed
Focused
Disabled
Default
Secondary
Neutral
Outline
Ghost
Destructive
Sizes
Extra small
Small
Medium
Large
Text
%s: %d units. The quick brown fox jumps over the lazy dog.
Muted text, for captions and hints.
Error text, for problems the player must fix.
Wrapped text uses the line spacing of its size. This paragraph wraps at 420 units so you can judge the space between lines: it should read comfortably, neither cramped nor loose.
Surfaces
Card
Muted
Popover
Inset
The Style module is turned off, so its colors cannot change.     (existing)
```

`Pages/Motion.lua`:

```text
Motion
Animations, and the switch that turns them off. Pick a duration and a smoothing, then play an effect on the tile.
Reduce motion
Animations end at once instead of playing.
Following the game's Motion Sickness setting.
Follow the game
The Style module is turned off, so this setting cannot change.
Duration
Instant
Fast
Standard
Emphasis
Smoothing
None
In
Out
In and out
Loop
Once
Repeat
Bounce
Fade out
Fade in
Scale
Slide
Rotate
Color
Stop
%s: %.2f seconds, smoothing %s
Reduced motion is on: fades and color changes jump to their end; scale, slide and rotate are skipped.
```

`Pages/About.lua`:

```text
About
Versions, modules and plugins, the launchers, and the developer pages.
Turn on developer pages to see the %s page.
Versions
VaultUI %s, plugin API %d.%d
VaultComponentsLib %s
Lightning Bug %s
Lightning Bug: not loaded
Client: %s, build %d, interface %d
Style: %s, mode: %s, reduced motion: %s
on
off
Modules and plugins
Plugin API features: %s
Launchers
AddOns menu by the minimap: registered
AddOns menu by the minimap: not available
Broker launcher: registered
Broker launcher: not available
Developer pages
Show developer pages
Pages for testing VaultUI and VaultComponentsLib: the palette, textures, gradients, class colors, media, every component, and test tools. Saved for this account.
Window
Reset window position
module                                                (existing)
plugin                                                (existing)
```

`Pages/Testing.lua`:

```text
Testing
Tools that do what a bug or another AddOn would, so you can check how VaultUI and Lightning Bug handle it without installing anything.
Errors
Send a test error
VaultUI test error from the Testing page
Raises a Lua error on the next frame, outside VaultUI's error guards, so Lightning Bug catches it.
Broker launcher
Broker left-click
Broker right-click
These buttons call the launcher as a broker display AddOn would. A left-click closes this window.
LibSharedMedia
Register a test entry
Registered: see Media, Status bars.
LibSharedMedia-3.0 is not loaded.
Registers a status bar texture straight with LibSharedMedia, as another AddOn would; the Media page then lists it. It stays until /reload, and other AddOns' texture pickers list it too.
```

`Pages/Palette.lua` (changed 2026-12-19 by [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md): `Use as surface` is gone; `Use as secondary`, `Use as tertiary` and `Use as background` are new):

```text
Palette
The V2 Color Palette: 30 color families of 19 steps each, and the theme roles they make. Click a swatch to inspect it.
Selected
%s: %s, contrast %.1f:1 with white, %.1f:1 with black
Click a swatch to inspect it.
Use it
Use as accent
Use as surface
Families
Theme roles, %s mode
dark
light
Aa
%.1f:1
Hover
Pressed
Adjustments
Rule %d: %s against %s, %s to %s (%.1f:1 to %.1f:1)
 (did not reach the target)
No adjustments: every role passes as V2 defines it.
```

`Pages/Textures.lua`:

```text
Textures
The library's white textures, tinted at run time, and the layers, masks and shadows built from them.
Fill
Primary
Secondary
Destructive
Neutral
Width
Height
Library textures
Every white texture VaultComponentsLib ships, tinted with the fill color and drawn with its own blend mode.
%s, %d x %d
Blend: %s
LSM: %s
Not in LibSharedMedia
Mask textures
Texture packs
A texture pack another AddOn added. The last line of each tile is the name other AddOns find the texture under in LibSharedMedia.
No texture pack is loaded. VaultUI Media adds one.
Blend modes
Layer alpha
ADD only lightens what is behind it.
MOD only darkens what is behind it. Watch whether the layer alpha changes it.
Lighting
Gloss and bevel layers: the same white textures light any color.
Masks
Corners
None
Small
Medium
Large
Extra large
Full
Corners keep their size as the box grows; Full makes a pill. These boxes have no border: borders cannot be rounded yet.
Shadows
Shadow
Surface
Floating
Drawn on a light backdrop in both modes: on the dark background a shadow barely shows. A soft falloff on all four sides, offset downward: no seams, and no darker band on the small button.
```

`Pages/Gradients.lua`:

```text
Gradients
The V2 gradient packs VaultComponentsLib ships, drawn with textures. Pick a pack and a group, then a gradient.
Pack
Color
Synthwave
Cyberpunk
Pastel
Pop
Rare earth
Group
%s (%d of %d)
Previous group
Next group
Unpaint
Size
Width
Height
Technique: %s
Unpainted: plain white, with no tint left.
In this group
Checks
Not in this sampler: %s
Angle 0: black at the top, white at the bottom.
Angle 90: black on the right.
The accent color, flat.
Smooth bands left to right, with no gaps between them.
Diagonal stripes clipped exactly to the box, nothing outside it.
A roughly elliptical radial gradient with no seams.
Drawn at sublevel 6: a two-color stand-in, because there are not enough sublevels left for the pieces.
A conic sweep: look for a seam or pinch near the center.
Three soft blobs: right of center, left, and bottom right.
Theme gradients
Primary
Secondary
Tertiary
Accent
Destructive
Success
Warning
Info
```

`Pages/ClassColors.lua`:

```text
Class colors
Each class color as the client gives it, and the gradient derived from it.
Source
CUSTOM_CLASS_COLORS from another AddOn
The game's class colors
Your class
Every class
You
```

`Pages/Media.lua`:

```text
Media
What LibSharedMedia offers: status bars, backgrounds, borders, fonts and sounds, drawn or played.
Type
Status bars
Backgrounds
Borders
Fonts
Sounds
Shared registry: LibSharedMedia-3.0
VaultComponentsLib's own list: no LibSharedMedia-3.0 found
%d entries, %d from VaultComponentsLib
Sounds cannot play: this client has no PlaySoundFile.
Ours
Play
could not draw
missing
and %d more
The quick brown fox jumps over the lazy dog 0123456789
```

`Pages/Components.lua`:

```text
Components
Every VaultComponentsLib component in every variant and state. They follow the style, the colors and the mode as you change them.
Examples
Disable all
Last event: %s
No events yet
%s: %s
Button
Open About
A named command: opens the About page.
Icon button
Extra small
Small
Medium
Large
Switch
Off
On
Slider
Input
Placeholder text
Some text
Press Enter to send the text to the event line.
Tabs
First
Second
Third
Unavailable
Group
Surface and separator
Card
Muted
Popover
Inset
Window
Text
Left
Center
Right
This text wraps at 300 units and stops after two lines, so the end of this long sentence is cut off when it runs past the second line.
Scroll area
Line %d
Scroll this area with the mouse wheel; the page scrolls when the pointer is outside it.
```

## 9. File plan

### 9.1 Every file

| File | New or changed | Unit |
| --- | --- | --- |
| `tests/stubs/wow.lua`, `tests/lib/harness.lua` | changed | U0 |
| `addons/!LightningBug/Window.lua`, `tests/LightningBug/window_spec.lua` | changed | U1 |
| `addons/VaultUI/Modules/Style.lua`, `tests/VaultUI/style_spec.lua` | changed | U2 |
| `addons/VaultComponentsLib/VaultComponentsLib.toc` | changed | U3 |
| `addons/VaultComponentsLib/contracts/VaultComponentsLib.lua` | changed | U3 |
| `addons/VaultComponentsLib/contracts/Components/Button.lua` | new (moved) | U3 |
| `addons/VaultComponentsLib/Core/Widget.lua`, `Core/Tokens.lua`, `Core/Paint.lua`, `Core/Combat.lua`, `Core/Textures.lua`, `Core/Slash.lua` (later deleted by ADR-0044) | changed | U3 |
| `addons/VaultComponentsLib/Core/Icons.lua` | new | U3 |
| `addons/VaultComponentsLib/Styles/Base.lua` | changed | U3 |
| `addons/VaultComponentsLib/Styles/Base/Button.lua` | new (moved) | U3 |
| `tests/VaultComponentsLib/widget_spec.lua`, `icons_spec.lua` | new | U3 |
| `tests/VaultComponentsLib/tokens_spec.lua`, `paint_spec.lua`, `core_spec.lua`, `slash_spec.lua`, `button_spec.lua` | changed | U3 |
| `Components/`, `Styles/Base/` and `contracts/Components/` files for Surface, Text, Separator, IconButton; `tests/VaultComponentsLib/surface_spec.lua`, `text_spec.lua`, `separator_spec.lua`, `iconbutton_spec.lua` | new | U4 |
| The same three folders for Switch, Slider, Input; `switch_spec.lua`, `slider_spec.lua`, `input_spec.lua` | new | U5 |
| The same three folders for Tabs (its recipe file holds `Tabs` and `TabsTrigger`); `tabs_spec.lua` | new | U6 |
| The same three folders for ScrollArea; `scrollarea_spec.lua` | new | U7 |
| `addons/VaultUI/VaultUI.toc` | changed | U8 |
| `addons/VaultUI/Core/WindowKit.lua`, `Core/Window.lua`, `Core/WindowKeys.lua` | new | U8 |
| `addons/VaultUI/Core/Slash.lua`, `Core/Launcher.lua`, `Core/Version.lua` | changed | U8 |
| `addons/VaultUI/contracts/VaultUI.lua` | changed | U8 |
| `.luacheckrc` | changed: add `UnitCastingInfo`, `UnitChannelInfo`, `SpellIsTargeting`, `Menu`, `StaticPopup_ForEachShownDialog`, `GetCursorPosition` and `LOCALIZED_CLASS_NAMES_MALE` to the read-only globals, each with a comment naming its use (the frames in `Keys.FRAMES` and `GENERAL_CHAT_DOCK` are read through `_G`) | U8 |
| `tests/VaultUI/window_spec.lua`, `windowkeys_spec.lua` | new | U8 |
| `tests/VaultUI/slash_spec.lua`, `launcher_spec.lua` | changed | U8 |
| `addons/VaultUI/Pages/Appearance.lua`, `Pages/Motion.lua`; `tests/VaultUI/pages/appearance_spec.lua`, `motion_spec.lua` | new | U9 |
| `addons/VaultUI/Pages/About.lua`, `Pages/Testing.lua`, `Pages/Media.lua`; `tests/VaultUI/pages/about_spec.lua`, `testing_spec.lua`, `media_spec.lua` | new | U10 |
| `addons/VaultUI/Pages/Palette.lua`, `Pages/ClassColors.lua`; `tests/VaultUI/pages/palette_spec.lua`, `classcolors_spec.lua` | new | U11 |
| `addons/VaultUI/Pages/Textures.lua`, `Pages/Gradients.lua`; `tests/VaultUI/pages/textures_spec.lua`, `gradients_spec.lua` | new | U12 |
| `addons/VaultUI/Pages/Components.lua`; `tests/VaultUI/pages/components_spec.lua` | new | U13 |
| `addons/VaultComponentsLib/CLAUDE.md`, `README.md`; `addons/VaultUI/CLAUDE.md`, `README.md`; `addons/!LightningBug/CLAUDE.md`, `README.md` | changed | U14 |
| `docs/agents/in-game-smoke.md`, `docs/WORKLOG.md`, `docs/plan/PLAN.md`, `docs/glossary.md` | changed | U14 |

Nobody edits CHANGELOGs (release-please writes them) or `## Version` lines. No texture files or `scripts/textures.ts` changes: icons are drawn (section 5.3). `.claude/skills/new-component/SKILL.md` needs the new file layout too; agents cannot write there, so the owner makes that change (section 10.3).

### 9.2 Load orders

`addons/VaultComponentsLib/VaultComponentsLib.toc`, from `Core\Animate.lua` on (everything above it stays):

```text
Core\Animate.lua
Core\Icons.lua

Styles\Base\Button.lua
Styles\Base\Surface.lua
Styles\Base\Text.lua
Styles\Base\Separator.lua
Styles\Base\IconButton.lua
Styles\Base\Switch.lua
Styles\Base\Slider.lua
Styles\Base\Input.lua
Styles\Base\Tabs.lua
Styles\Base\ScrollArea.lua
Styles\Base.lua

Components\Button.lua
Components\Surface.lua
Components\Text.lua
Components\Separator.lua
Components\IconButton.lua
Components\Switch.lua
Components\Slider.lua
Components\Input.lua
Components\Tabs.lua
Components\ScrollArea.lua
```

`Core\Slash.lua` was the last line until ADR-0044 removed it.

`Styles\Base\IconButton.lua` copies from Button's recipe, so it must stay after `Styles\Base\Button.lua`.

`addons/VaultUI/VaultUI.toc`, from `Modules\Style.lua` on:

```text
Modules\Style.lua

Core\WindowKit.lua
Core\Window.lua
Core\WindowKeys.lua

Pages\Appearance.lua
Pages\Motion.lua
Pages\About.lua
Pages\Palette.lua
Pages\Textures.lua
Pages\Gradients.lua
Pages\ClassColors.lua
Pages\Media.lua
Pages\Components.lua
Pages\Testing.lua

Core\Slash.lua
Core\Launcher.lua
```

Navigation order comes from each page's `group` and `order`, not from the `.toc`.

## 10. Build units

### 10.1 Units and order

Each unit owns the files listed for it in section 9.1 and no others. A unit may start as soon as the units it depends on are done. A `.toc` lists files a later unit creates: the harness change in U0 skips a missing file, as the game does, so specs run in between. `bun run check:addons` still fails on a missing file, so it fails until the last unit that creates listed files has finished. Each unit's brief names the failures to expect.

| Unit | Depends on | What |
| --- | --- | --- |
| U0 Test infrastructure | none | Stubs and harness (section 11.2) |
| U1 Lightning Bug close icon | U0 | Section 7. Ships on its own: the owner's first request |
| U2 Style settings | none | Section 6 |
| U3 VaultComponentsLib foundation | U0 | Sections 5.2 and 5.3 (`/vcl gallery` was later removed by ADR-0044) |
| U4 Display components | U3 | Surface, Text, Separator, IconButton (5.4 to 5.7) |
| U5 Control components | U3 | Switch, Slider, Input (5.8 to 5.10) |
| U6 Tabs | U3 | Section 5.11 |
| U7 ScrollArea | U3 | Section 5.12 |
| U8 Window shell | U2, U4, U6, U7 | Section 3, with 3.6's slash, launcher and command changes |
| U9 Appearance and Motion pages | U2, U5, U8 | Sections 4.1, 4.2 |
| U10 About, Testing and Media pages | U5, U8 | Sections 4.3, 4.10, 4.8 |
| U11 Palette and Class colors pages | U2, U8 | Sections 4.4, 4.7 |
| U12 Textures and Gradients pages | U5, U8 | Sections 4.5, 4.6 |
| U13 Components page | U5, U8 | Section 4.9 |
| U14 Docs | all | Section 10.2 |

The owner can stop after U9 or U10 and still have a working window with the player pages; the developer pages (U11 to U13) can follow.

### 10.2 The docs unit

- `addons/VaultComponentsLib/CLAUDE.md`: layout rows for `Core/Icons.lua`, `Styles/Base.lua` (registers Base from the per-component recipes), `Styles/Base/<Name>.lua`, `contracts/Components/<Name>.lua`; the gallery line points at the VaultUI window's Components page and `/vui gallery`; the `new-component` convention names the new files; the rules that every box part has its own frame and that widgets own their values.
- `addons/VaultComponentsLib/README.md`: the component list, the icons, `/vui gallery`, contract 0.7.
- `addons/VaultUI/CLAUDE.md`: layout rows for `Core/WindowKit.lua`, `Core/Window.lua`, `Core/WindowKeys.lua`, `Pages/`; the Slash and Launcher rows; developer mode; the tests paragraph.
- `addons/VaultUI/README.md`: `/vui` opens the window; `/vui help`; the pages in one paragraph; the theme bar; mode and reduced motion; developer pages.
- `addons/!LightningBug/CLAUDE.md` and `README.md`: the close icon at the top right (VaultComponentsLib's IconButton, or Lightning Bug's own drawn X); no Close button at the bottom.
- `docs/agents/in-game-smoke.md`: add section 12's checklist. In the older checklists, add a "Window page" column before "Result" and name in it the page that now covers each step (keeping the step), as section 4.0 lists; never put the page in the "Do" column, whose commands are copied as they stand; Foundation 7 expects plugin API 0.2 and `/vui` opens the window; Textures 5's left-click now opens the window.
- `docs/plan/PLAN.md`: note under Phase 2's component list which components are built (headless) and that `/vui gallery` opens the Components page; under Phase 4, that the window exists and the launcher points at it; under Phase 8, that the developer-mode setting exists (`VaultUIDB.global.developerMode`). Tick nothing before the in-game checklist passes (the plan's own rule).
- `docs/glossary.md`: rows for "close on Escape" (keyboard propagation, `SetPropagateKeyboardInput`), "z-index" (frame strata and frame level), "scroll container" (`ScrollFrame` and its scroll child), "controlled input" (here a widget owns its value and calls back after it changes; setters never fire callbacks), "SVG icon" (line regions drawn between two points).
- `docs/WORKLOG.md`: a session entry and a `- Next:` line pointing at section 12's checklist and the probes.

### 10.3 For the owner

- Update `.claude/skills/new-component/SKILL.md` for the new layout: step 1 writes `contracts/Components/<Name>.lua`; step 2 writes `Styles/Base/<Name>.lua` and adds it to the `.toc` before `Styles\Base.lua`; step 5's gallery is the VaultUI window's Components page (`Pages/Components.lua`). The sandbox does not let agents write under `.claude/skills`.
- Run section 12's checklist after a full client restart.

## 11. Test plan

### 11.1 Headless specs

| Unit | Spec files | Covers |
| --- | --- | --- |
| U0 | specs of every AddOn still pass | The new stub behaviour does not change old results |
| U1 | `tests/LightningBug/window_spec.lua` | Section 7 |
| U2 | `tests/VaultUI/style_spec.lua` | Section 6's cases |
| U3 | `widget_spec.lua`, `icons_spec.lua`, `tokens_spec.lua`, `paint_spec.lua`, `core_spec.lua`, `slash_spec.lua`, `button_spec.lua` | Listed below |
| U4 to U7 | one spec per component | The cases in sections 5.4 to 5.12 |
| U8 | `window_spec.lua`, `windowkeys_spec.lua`, `slash_spec.lua`, `launcher_spec.lua` | Listed below |
| U9 to U13 | `tests/VaultUI/pages/<id>_spec.lua` | Listed below |

**U3:** `forceStates` (union, cache key, unknown names reported once, `HasState` unchanged); `iconSize`; section 5.3's icon cases; `Paint.ApplyText` resets a font string's alpha to 1 when the part has no opacity, and leaves an EditBox's alpha alone; `VCL.IsRestricted` in combat, under a restriction, and with only Chat restricted; the restriction queue: a call queued under two restrictions does not run while the first one's end is dispatched (the check reads false then), does not run a frame later while the second is still on, and runs a frame after the second ends (update the existing "waits for restrictions to end" case: the call now runs after `session:flush()`, not during the event); the combat queue flushes on `PLAYER_REGEN_ENABLED` as before; `VCL.TextureList` (copies, sorting, kind filter); (`/vcl gallery` was later removed by ADR-0044; `tests/VaultComponentsLib/slash_spec.lua` now checks the library registers no slash command, and `tests/VaultUI/slash_spec.lua` covers `/vui gallery`, `/vui mode` and `/vui version`); Button unchanged after its recipe moved.

**U8, `window_spec.lua`:** these specs register their own test pages with ids of their own (such as `zztesta` in `settings` and `zztestb` in `developer`) and must pass both before and after the page units add the real pages, so they never assert the total number of pages. `/vui` builds and shows the window, a second `/vui` hides it, and neither prints; with nothing saved it opens at `appearance` when that page exists and otherwise at the first visible page, then at the saved page, and an unknown or hidden saved page falls back; the navigation lists the settings pages in order and, only with developer mode on, the Developer heading and the developer pages; `SetDeveloperMode` saves, survives a reload, updates the navigation, and turning it off on a developer page shows `about`; `vaultui.openWindow` with a developer page and developer mode off opens `about` and `Refused()` returns the id, which clears when another page shows; a page is built once and refreshed on each show; a page whose `build` raises shows the failure text, reports the error, and the window keeps working; a drag stop saves the position, which survives a reload (`session:logout()`, then a new session with the saved variables); an invalid saved position centres the window; `vaultui.openWindow` opens at `args.page`, ignores unknown pages and never closes the window; the theme bar: the accent arrows step `Style.Get("accent")` through the families and wrap, the mode tabs set the mode, all three are disabled while the Style module is off, and `Refresh` reads the mode again (since ADR-0057 the arrows are gone: `window_spec.lua` checks the swatch button's place, tooltip, `$ring` frame, left-click to Appearance and that it stays enabled with the Style module off); `/vui help` and unknown words print the version and the commands; a successful `/vui accent` refreshes the current page; opening in combat works; `ResetPosition`; the close icon hides the window; strata `HIGH`, 880 x 580, clamped, top-level; no new globals.

**U8, `windowkeys_spec.lua`:**

- Shown out of combat: propagation is set on and read back before the keyboard turns on.
- Escape hides the window and does not propagate; one frame later propagation is back on while hidden. Other keys leave it shown and propagating.
- Escape is left to the game while casting, channelling (also with a secret name), targeting, with a menu open, with a popup shown, with each frame in `Keys.FRAMES` shown (one case per name), with the chat dock's overflow list shown, and when a check raises an error.
- `PLAYER_REGEN_DISABLED` turns the keyboard off, and no `SetPropagateKeyboardInput` call is recorded while restricted.
- A restriction that is activating turns the keyboard off. When it ends, nothing changes while the event is dispatched; after `session:flush()` the keyboard is back on.
- **The trap case:** close the window with Escape (propagation off); start restrictions A and B; open the window with `/vui` (keyboard off); end A. During and after A's event the keyboard stays off and `session:key(frame, "W")` propagates. End B, flush: propagation on, keyboard on.
- **Read-back:** when the stub ignores `SetPropagateKeyboardInput` (a restriction is on) and the spec replaces `VCL.IsRestricted` to read false, `Keys.Update` leaves the keyboard off.
- **A refused Escape:** when propagation cannot be turned off, Escape leaves the window shown and the key propagates.
- `Keys.ENABLED = false` never turns the keyboard on; hidden means off.

**U8, slash and launcher:** "bare /vui opens and closes the window"; "/vui help shows the version and the commands once"; "an unknown word shows the commands"; "left-click opens and closes the window; right-click lists modules and plugins"; the tooltip's second line.

**U9 to U13, each page:** the page registers with its id, group and order; it builds and refreshes with no error (`session:errors()` empty) after booting VaultComponentsLib and VaultUI, with developer mode on for developer pages; then:

- Appearance: typing `forest` sets the accent; typing `#ff8` changes nothing until Enter; submitting `zinc` shows the unknown-color text and keeps the accent; the chevrons step and wrap; Reset; the mode tabs set the mode; `refresh` leaves a focused Input alone; the Button matrix has 30 Buttons with the documented `forceStates` and `disabled`; with the module off, rows 1 to 3 are disabled and the status line explains.
- Motion: the Switch saves `reducedMotion`; each button calls `VCL.Animate` with the chosen options and the documented region and values (Rotate on the texture; wrap the functions in the spec to record calls); `hide` stops the animations and restores the tile.
- About: the version lines; one line per module and plugin; the launcher lines; the developer switch calls `SetDeveloperMode`; the refused-page line shows only while `Refused()` returns an id; Reset window position.
- Testing: with `session.world.timerErrors = true`, the test error reaches the error handler after `session:flush()`; the broker buttons call `OnClick` with each mouse button and fill the tooltip on enter; with no broker object they are disabled; "Register a test entry" registers `VaultUI Test Stripes` with LibSharedMedia, after which `VCL.Media.List("statusbar")` includes it; without LibSharedMedia the button is disabled.
- Media: each type lists `VCL.Media.List` entries; the 100-row cap with its "and %d more" line; the "Ours" tag; a font that fails shows "missing"; Play calls `PlaySoundFile` (recorded by the stub); with `PlaySoundFile` missing, Play is disabled and the line explains.
- Palette: 30 rows of 19 cells; `spec.CellAt` for a cell's corners, the gaps and outside; a click (the spec sets `world.cursor` and gives the grid frame `GetLeft`, `GetTop` and `GetEffectiveScale`) fills the inspector and moves the outline; Use as accent; one row per role; the adjustment lines.
- Class colors: one row per `VCL.ClassFiles()` entry with the names from `LOCALIZED_CLASS_NAMES_MALE`, and the file when it has none; the player's class marked; the source line with and without `CUSTOM_CLASS_COLORS`.
- Textures: tiles for every `fill`, `highlight` and `shade` texture, and for the masks; changing the fill repaints; the alpha slider changes the layer's resolved alpha; the corners and shadow choices change the boxes' props; the mask boxes are `muted` (no border); the size sliders resize the boxes, and Width stops at 208.
- Gradients: the packs from `VCL.Gradient.Packs()` without `class`, with the short labels; the group arrows step and wrap; a strip click paints the preview; Unpaint; every check tile, the sublevel-6 tile's draw layer, and the "Not in this sampler" text for a missing id; theme gradient tiles 6 per row.
- Components: every section builds; the Switch, Slider, Input and Tabs examples write the event line; Disable all turns every example off and back to its own value; Open About shows the About page.

### 11.2 Stub and harness changes (U0)

`tests/stubs/wow.lua` and `tests/lib/harness.lua` gain:

- **Missing files:** `Session:load` skips a file the `.toc` lists but that does not exist, as the game does. It records the path in `session.world.missingFiles` and prints one line per file: `harness: <AddOn>.toc lists missing file <path> (skipped, as the game does)`.
- **Restrictions as the client dispatches them:** `Enum.AddOnRestrictionState` (Inactive 0, Activating 1, Active 2) when missing. While `ADDON_RESTRICTION_STATE_CHANGED` is dispatched, by `session:fire` too, `C_RestrictedActions.IsAddOnRestrictionActive` returns false for every kind (`world.restrictionDispatch` is true only during that dispatch). `session:setRestriction(kind, on)`: on fires the event with `Activating`, then sets `world.restrictions[kind] = true`; off sets it false, then fires the event with `Inactive`.
- **Keyboard:** `EnableKeyboard`, `IsKeyboardEnabled`, `SetPropagateKeyboardInput` and `GetPropagateKeyboardInput` are recorded. `SetPropagateKeyboardInput` while `world.combat` is on or any non-Chat restriction is active does nothing (`GetPropagateKeyboardInput` keeps the old value) and appends `"SetPropagateKeyboardInput"` to `world.restrictedCalls`, as the game ignores it. `session:key(frame, key)` runs `OnKeyDown(frame, key)` when the frame is shown with the keyboard on, and returns whether the key propagated (true when the keyboard is off or propagation is on after the script).
- **Lines:** `Frame:CreateLine(name, layer, template, subLevel)` returns a `Line` region with the Texture methods plus `SetStartPoint`, `SetEndPoint`, `GetStartPoint`, `GetEndPoint`, `SetThickness` and `GetThickness`, all recorded.
- **Slider** (a new widget type with Frame's methods): `SetOrientation`, `GetOrientation`, `SetMinMaxValues`, `GetMinMaxValues`, `SetValueStep`, `GetValueStep`, `SetObeyStepOnDrag`, `SetStepsPerPage`, `SetValue(value, treatAsMouseEvent)` (clamps, then fires `OnValueChanged(self, value, userInput)` when the value changed), `GetValue`, `SetThumbTexture(path)` (creates or reuses a Texture region), `GetThumbTexture`, `SetEnabled`, `Enable`, `Disable`, `IsEnabled`, `IsDraggingThumb`. `session:drag(slider, value)` sets the value as the player would and fires `OnValueChanged` with `userInput` true.
- **EditBox:** `SetText` fires `OnTextChanged(self, false)`; `session:type(editBox, text)` sets the text and fires `OnTextChanged(self, true)`; `SetFocus` and `ClearFocus` fire `OnEditFocusGained` and `OnEditFocusLost` when the focus changes; `Enable`, `Disable` and `IsEnabled`; `SetJustifyH`, `SetSpacing`, `SetShadowColor`, `SetShadowOffset` (recorded); `HighlightText` records its range.
- **ScrollFrame:** `GetVerticalScrollRange` returns `max(0, child height - frame height)`; `UpdateScrollChildRect` fires `OnScrollRangeChanged(self, 0, range)`; `SetVerticalScroll` clamps to the range.
- **Regions:** `GetLeft`, `GetTop`, `GetRight`, `GetBottom` and `GetCenter` computed from the recorded points for frames anchored to `UIParent` (at least the `TOPLEFT` and `CENTER` cases the window uses), nil otherwise; `Button:SetMotionScriptsWhileDisabled`.
- **StatusBar:** `GetMinMaxValues`.
- **Globals,** idle by default and settable per test: `UnitCastingInfo` and `UnitChannelInfo` return `world.casting` and `world.channeling`; `SpellIsTargeting` returns `world.targeting == true`; `Menu.GetManager()` returns an object whose `IsAnyMenuOpen()` reads `world.menuOpen`; `StaticPopup_ForEachShownDialog(fn)` calls `fn` once per entry in `world.popups`; hidden Frames named `GameMenuFrame`, `SettingsPanel` and `EditModeManagerFrame` (specs add the other `Keys.FRAMES` names and `GENERAL_CHAT_DOCK` to `session.env` themselves); `PlaySoundFile(path, channel)` appends to `world.sounds` and returns true, and is absent when `world.noPlaySoundFile` is set before boot; `GetCursorPosition` returns `world.cursor` (x, y), 0, 0 by default; `LOCALIZED_CLASS_NAMES_MALE` maps the stub's class files to names.
- `CreateFrame` keeps recording `_template` and accepts `BackdropTemplate`; a frame made from it gains a recorded `SetBackdrop`.

Every existing spec must still pass unchanged after U0.

### 11.3 Commands

Each unit runs `bun run check` from the repository root, and `luajit tests/run.lua <AddOn>` while it works. Expected failures between units: `check:addons` reports the `.toc` entries later units create (section 10.1). Nothing else may fail. `bun run check` stops at the first failing step, so when `check:addons` fails only on those entries, also run the steps after it: `bun run check:palette`, `bun run check:textures`, `bun run check:gradients` and `bun run check:repo`.

## 12. In-game checklist (draft for `docs/agents/in-game-smoke.md`)

### The VaultUI window (VaultComponentsLib, VaultUI, Lightning Bug)

- Branch and commit: the commit that adds `Core/Window.lua`.
- Setup: **fully quit and restart the client once**: this change adds Lua files, and whether `/reload` picks up new files on Forever is unverified (research 08). No new texture files. Enable VaultComponentsLib, VaultUI and Lightning Bug only. Know a spell with a cast time and one with a targeting circle. Have a target dummy nearby.

| # | Do | Expect | Result |
| --- | --- | --- | --- |
| 1 | Log in | No Lua errors | |
| 2 | `/vui` | The window opens in the middle of the screen at Appearance: "VaultUI" with the version and plugin API 0.2 (0.3 since ADR-0062), the theme bar, and the navigation with Appearance, Motion and About only | |
| 3 | About: turn on "Show developer pages"; `/reload`; `/vui` | The navigation gains Developer: Palette, Textures, Gradients, Class colors, Media, Components, Testing. After the reload it is still on | |
| 4 | Hover the X at the top right, then click it | A "Close" tooltip and a hover fill; the X is crisp (P5); the window closes | |
| 5 | Click the minimap's AddOns button, then VaultUI: left-click, then right-click | Left-click opens or closes the window; right-click lists modules and plugins in chat; the hover tooltip says "Left-click: open or close the window" | |
| 6 | Drag the title bar near a corner, switch to Palette, `/reload`, `/vui` | It moves and stays on screen; after the reload it opens in the same place, at Palette | |
| 7 | Press Escape with the window open (P1) | The window closes and the game menu does **not** open. A second Escape opens the game menu | |
| 8 | With the window open, walk and turn with your movement keys (P1) | The character moves: keys still reach the game | |
| 9 | Start a cast, press Escape (P2) | The cast is cancelled; the window stays | |
| 10 | Pick a spell with a targeting circle, press Escape (P2) | Targeting is cancelled; the window stays | |
| 11 | Right-click your own portrait to open its menu, press Escape (P2) | The menu closes; the window stays. A second Escape closes the window | |
| 12 | Click in the accent field, press Escape twice | The first gives up the field's focus; the second closes the window | |
| 13 | `/reload`, start combat on a target dummy, then `/vui` (P3) | The window builds and opens in combat. Change the accent and switch pages: all works. Escape opens the game menu and the window stays. Close it with the X. No "Interface action failed because of an AddOn" | |
| 14 | After combat, `/vui`, walk, then Escape (P14) | Movement keys work at once; Escape closes the window again | |
| 15 | Open Components; click the theme bar's swatch, pick another accent on Appearance, go back to Components; switch Dark and Light | The swatch opens Appearance (the theme bar's arrows were removed by ADR-0057); the examples follow each change; the mode tabs show the current mode | |
| 16 | Appearance: type `forest` in Accent | The examples turn green as you type the last letter; neutral and destructive Buttons keep their colors; the hover and pressed columns differ clearly from rest | |
| 17 | Type `zinc`, press Enter; then `#ffff00` and Enter; then Reset | "Unknown color" under the controls, the field outlined in red, and nothing changes; then "Custom #..." under Accent names the yellow the buttons really get (the hex sets the hue only) and no swatch is outlined; Reset gives azure | |
| 18 | Click a few swatches in the Accent and Surface grids (ADR-0054) | The outline and the family name follow each click, and the examples follow | |
| 19 | Mode: Light; open `/lbug`; `/reload` | The window and Lightning Bug's buttons switch; after the reload the mode is still Light | |
| 20 | Look at the Text section | Sizes read 8 to 30 units as listed; the paragraph's line spacing reads comfortably; the error text is readable in both modes | |
| 21 | Motion: play each effect with each duration. Turn on Reduce motion; Fade out, Fade in, Scale; `/reload` | Each plays as chosen. With reduced motion, Fade out makes the tile vanish at once, Fade in brings it back at once, Scale does nothing. The switch is still on after the reload | |
| 22 | Palette: click a few swatches; "Use as accent" | The outline moves to the clicked cell and the inspector line fills in; the accent changes; the role table's hover and pressed swatches differ visibly from their fills | |
| 23 | Textures: drag Layer alpha in Blend modes | ADD lightens and MOD darkens; note whether alpha changes MOD | |
| 24 | Textures: Lighting, Masks (each corner choice, drag Width and Height), Shadows (each choice) | The blue and red boxes are lit the same way; corners keep their size as the box grows and Full is a pill, with no square corners; shadows fall off softly with no seams or dark band | |
| 25 | Gradients: each check tile; drag Width and Height; Unpaint | Each tile matches its caption, the sublevel-6 tile shows the stand-in; the pieces follow the size; Unpaint leaves plain white | |
| 26 | Gradients: Theme gradients, then step the accent and switch the mode with the theme bar | They follow the accent and the mode | |
| 27 | Class colors | Every class of this client with its localized name, color and gradient; yours marked "You"; the source line | |
| 28 | Media: each type | Entries draw (no green or black boxes); fonts show sample text or "missing"; borders draw or say "could not draw" (P12); Play plays a sound, or nothing: note which (P13) | |
| 29 | Testing: "Register a test entry", then Media, Status bars | "VaultUI Test Stripes" is listed and draws stripes | |
| 30 | Testing: "Send a test error"; "Broker right-click"; hover a broker button | Lightning Bug catches "VaultUI test error from the Testing page"; chat lists modules and plugins; the tooltip shows the launcher's lines | |
| 31 | Components: every section | Switches toggle, sliders drag, inputs take text and Enter, tabs select, the small scroll area scrolls on its own (P11); the event line updates; "Open About" goes to About | |
| 32 | Hover several icon buttons during combat, then use your action bars | No "Interface action failed because of an AddOn" (P7) | |
| 33 | With every page visited once, click ten Accent swatches on Appearance quickly | No visible hitch (P9) | |
| 34 | `/vui gallery`; then turn developer pages off on About and `/vui gallery` again | The window opens at Components; then at About, with "Turn on developer pages to see the Components page." | |
| 35 | About: "Reset window position" | The window returns to the middle | |
| 36 | `/lbug` | Lightning Bug's window has an X at the top right with a "Close" tooltip; it closes the window; Copy sits at the bottom right; no Close button at the bottom | |
| 37 | Disable VaultComponentsLib at the character select AddOn list, log in, `/lbug` | A gold X at the top right with a hover fill and a "Close" tooltip; it closes the window. Turn the library back on | |
| 38 | `/reload` | Done; no errors | |

Notes: say whether the icons look crisp at each size, diagonals included (P5), whether round thumbs and pills look round (P6), and how long the first open took (P9).

## 13. Risks and in-game probes

| Probe | Question | If it fails |
| --- | --- | --- |
| P1 | Does `SetPropagateKeyboardInput(false)` inside `OnKeyDown` stop that Escape press from opening the game menu, while every other key keeps reaching the game? | Set `Keys.ENABLED = false`: no Escape (ADR-0040's fallback); record it in a research note |
| P2 | Do the casting, targeting, menu, popup and Blizzard-window checks leave Escape to the game when they should? | Drop the failing check and list the case as a known gap |
| P3 | Does the window build in combat (`SetScrollChild` and `EnableKeyboard` on our own frames, many frames at once)? | Build the fallback in section 3.9 |
| P4 | Does a frame anchored to the native slider's thumb texture follow it while dragging, and does `OnValueChanged` fire during the drag? | Position the thumb frame from the value in `OnValueChanged` instead of anchoring it |
| P5 | Are the line icons clean at 12 to 24 units, diagonals included, at UI scales from 0.64 to 1.15? | Raise the stroke width (one number in `Core/Icons.lua`). If they still look poor: texture icons, which need a client restart and about 33 KB of the 256 KB texture budget (the owner decides) |
| P6 | Do masked round parts (a 6-unit thumb centre, 16-unit thumbs, 4-unit tracks) look round? | Use square thumbs for small parts, or a dedicated round texture |
| P7 | Does showing `GameTooltip` from our buttons during combat taint anything? | Show IconButton tooltips only out of combat |
| P8 | Does typing in an Input keep keys away from the game's bindings, and does Escape there only clear the focus? | Report the key that leaked; an Input that lets typing move the character is a bug to fix before release |
| P9 | Is the first open quick, and does a color change stay quick once every page is built? `Widget.ScheduleRestyleAll` repaints every live widget, hidden pages included; the Palette grid makes 570 textures; Media up to 100 rows | Build the Palette grid over several frames with `C_Timer.After(0)`, or lower the Media cap. If restyling hidden pages is the cost: a VaultComponentsLib change (its own unit and ADR) that marks hidden widgets stale and repaints them when shown |
| P10 | Do strata stack well: Lightning Bug and Blizzard dialogs above the window, the compartment menu above it? | Lower the window to `MEDIUM` |
| P11 | Does the mouse wheel scroll the nested scroll area under the pointer and the page elsewhere? | Report it, and keep scroll areas out of scrolling pages until it is solved (the Components page example goes) |
| P12 | Does `BackdropTemplate` draw borders on Forever? | Show "could not draw" for borders (already the error path) |
| P13 | Does `PlaySoundFile` exist and play a LibSharedMedia sound on Forever? It is not in the API docs or the UI source at the pin | Leave Play disabled when the function is missing (already the path); if it exists but plays nothing, say so on the Media page |
| P14 | After combat ends, does the keyboard come back with propagation on, and does `GetPropagateKeyboardInput` report the flag the client really holds after a refused set? | If the read-back cannot be trusted, turn Escape off (`Keys.ENABLED = false`) until a safe signal is found |

Other risks:

- **Contract surface.** Contract 0.7 adds nine components, eight icons and three helpers that third-party authors may start using. Before 1.0 a breaking change is allowed but must be announced (ADR-0034). Keep each contract minimal; add later rather than remove.
- **Developer mode off by default.** The owner turns it on once per account (checklist row 3).
- **The restriction queue fix** makes queued calls run one frame later than today after a restriction ends. Nothing in the repository depends on the old timing; `core_spec.lua` pins the new one.
- **Parallel builds.** A unit that needs a change in a file another unit owns reports it instead of making it.

## 14. Review notes

Two reviews (taint and API; UX and third-party developers) checked the first draft on 2026-12-18. Each point was checked against the code and the Blizzard source.

### 14.1 Changed after review

- **Escape could trap the keyboard.** Fixed: the read-back invariant, no updates inside `ADDON_RESTRICTION_STATE_CHANGED`, a refused Escape leaves the window open, and the same one-frame deferral in VaultComponentsLib's restriction queue (sections 3.7 and 5.2).
- **Escape closed the window before Blizzard's own windows.** Fixed: the checks now cover every Blizzard handler that runs before the AddOn slot (section 3.7).
- **The "Missing command" example reported an error each session.** Removed (section 4.9).
- **The Palette grid's hover outline needed a check every frame,** and its click could not be tested. Hover removed; the click uses a pure `CellAt` that specs call directly (section 4.4).
- **Opacity was not reset:** `ApplyText` never restored alpha, and two box parts on one frame overwrote each other's. Fixed (sections 5.1 and 5.2).
- **Contract types:** Text and Separator are not frames. `VCL.WidgetBase` added; TabsTrigger documented (sections 5.2 and 5.11).
- **The command surface and its return value.** The plugin API number covers the commands until they get their own; page ids are versioned; no return value is promised (section 3.6).
- **`PlaySoundFile` is undocumented.** Guarded, disabled when missing, probe P13 (section 4.8).
- **Rows that overflowed:** the pack labels, Lighting at full width, eight theme tiles in a row, tile captions, the class-color rows, the Media count. All refit and measured against 560 and 652 units (sections 4.5 to 4.8).
- **Test tools on a player page.** Moved to the new Testing page, behind developer mode (sections 3.4, 4.3 and 4.10).
- **Icons would not show after an update and a `/reload`.** Icons are now line strokes, with no files (section 5.3). Lightning Bug's fallback is its own drawn X instead of Blizzard's template (section 7).
- **Reduced motion was invisible** on a fade into a visible tile. Fade out and Fade in (section 4.2).
- **Mask boxes drew square borders.** They use `muted`, which has none (section 4.5).
- **Coverage was overstated.** Section 4.0 lists each step as covered, partly covered or manual.
- **The sublevel switch did nothing** for one-piece gradients. It is a fixed check tile on a many-piece gradient (section 4.6).
- **Rotate on a frame may do nothing.** It turns the texture (section 4.2).
- **Developer pages could not be watched while the colors change.** The theme bar (section 3.3).
- **Text too small.** Labels and captions use `base` (section 2).
- **`destructive` text is not contrast-checked.** Documented; the Appearance status line uses the default tone (sections 4.1 and 5.5).
- **About's buttons** use `neutral`.
- **Input's callback** is `onValueChange`, like Slider's and Tabs' (section 5.10).
- **IconButton** copies Button's Base recipe and shares its default variant (section 5.7).
- **Restyling every hidden page** may cost time: added to probe P9 with a fallback.
- **Locale keys** were incomplete: section 8 lists every string, including the theme gradient names, size names, align names and version lines.
- **Class names** come from `LOCALIZED_CLASS_NAMES_MALE` through `VCL.ClassFiles()`; the page no longer calls the undocumented `GetNumClasses` (section 4.7).
- **Scope:** Lightning Bug's close icon is built first and alone, and the owner can stop after the player pages (section 10.1).
- **ADR-0040** was Proposed for the owner, not Accepted by an agent. The owner accepted it on 2026-12-18.
- **"Both verified"** about `EnableKeyboard` overstated it: it is reasoned from the docs' flags and confirmed by probes P1 and P3 (section 3.7).

### 14.2 Considered and rejected

- **Splitting the navigation into two Tabs lists to avoid `heading` items.** Rejected: two lists would need a "nothing selected" state and code to keep them in step. Group labels in a vertical list are a general need (shadcn's sidebar has them), so `heading` stays, documented as vertical-only.
- **Renaming Tabs to TabsList.** Rejected: `VCL.Tabs` with a contract note that it draws the list only, and that `TabsContent` may come later, keeps the name third-party authors look for.
- **`checked` and `defaultChecked` (React-style controlled and uncontrolled props).** Rejected for now: every page would have to write each value back after each click. Section 5.1 states the rule instead; a controlled mode can be added later as an addition.
- **A hover outline on the Palette grid driven by a ticker between `OnEnter` and `OnLeave`.** Rejected: it is still polling, and the rules forbid per-frame checks for cosmetics. A click selects.
- **Texture icons with a run-time `C_UIFileAsset.IsKnownFile` check and a drawn fallback.** Rejected: two drawing paths where line strokes alone work.
- **An X from two rotated textures (`SetRotation`).** Rejected: whether `SetRotation` turns the drawn shape or only the image inside a fixed box is unverified (research 08); a solid color would look the same in the second case.
- **`C_RestrictedActions.GetAddOnRestrictionState` inside the event instead of waiting a frame.** Rejected: its answers during the event are undocumented; waiting one frame works either way.
- **Skipping hidden widgets in `Widget.ScheduleRestyleAll` now.** Deferred to probe P9: it changes a VaultComponentsLib behaviour every widget relies on, and may not be needed.
- **Deferring Escape until the probes pass.** Rejected: with the read-back invariant the failure mode is "Escape does nothing", not a trapped keyboard, and one switch turns it off.
- **Making IconButton inherit Button's recipe through the style system.** Rejected for now: the library has no recipe inheritance between components. Base copies Button's tables, and the contract tells style authors to set both.
- **Simulating `CUSTOM_CLASS_COLORS` on the Class colors page.** Rejected: it writes a global other AddOns read. It belongs in VaultLab.
- **Raising the test error from the About page.** Rejected: About is for every player.
