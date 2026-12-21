# ADR-0065: Section links in the sidebar, Corner Lock on the selected swatch, no title bar swatch, and glow fixes with a shared scroll ticker

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Owner (the requests), agent (the details; reversible)
- **Related:** [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0040](ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md), [ADR-0049](ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md) (amended), [ADR-0050](ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md), [ADR-0054](ADR-0054-a-select-component-and-a-palette-swatch-picker.md), [ADR-0056](ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md) (amended), [ADR-0063](ADR-0063-the-vaultui-window-as-a-card.md) (amended), [ADR-0064](ADR-0064-headings-header-gradient-and-mode-switch.md) (amended), [plan/vaultui-window.md](../plan/vaultui-window.md), [the in-game checklists](../agents/in-game-smoke.md)

## Context

On 2026-12-19 the owner wrote:

> When a settings page has more than 1 section, we should list the headings for each section under the page name in the sidebar, indented a bit, and clicking it should take the user to that section of the settings page.
>
> On the Appearance tab, for the colors that are selected, Corner Lock glow animation instead of a plain white border?
>
> I'm not sure the "Choose colors" widget in the header is necessary...

The agent agreed with the third: the title bar's accent swatch only opened Appearance, and Appearance is already the sidebar's first item.

Earlier the same day, the owner reported that several glows on the Motion page looked wrong in game:

- Marching Ants and the Light Pillar's noise stood still. Forever 1.60.1 refuses a `TextureCoordTranslation` animation (probe A1), so `VCL.Animate.Play` returned nil for every scroll and nothing moved.
- The Light Pillar clipped to a white block.
- Flash played once when the Glows stage opened and was never seen again.
- A glow with no color of its own asked for `$highlight`, a role the theme does not define.

Where things stood:

- The navigation was a vertical `VCL.Tabs` (`nav` variant) of pages, with a "Developer" heading over the developer pages.
- Each page body is a `VCL.ScrollArea`. The library offers no scroll callback, and the ScrollArea has no smooth scrolling.
- The Appearance swatch pickers marked the selected cell with a still outline, 2 units of `$foreground`, 1 unit out.
- ADR-0049 says that "no shared ticker exists" and that "a shared per-frame driver would need its own ADR". This is that ADR, for texture scrolls only.

## Decision

### 1. Section links in the sidebar (VaultUI; plugin API 0.3)

- **Pages declare sections up front.** A page spec takes `sections = { { id = "buttons", title = L["Buttons"] }, ... }`, in the order the sections show. The navigation knows them before the page is built. `Window.AddPage` raises an error when the field is not a list, when an entry is not a table, when an id is bad or used twice, or when a title is missing. An id is lower-case letters, digits and hyphens: `^[%l%d][%l%d%-]*$`.

- **The build binds them.** `Kit.Section(stack, title, caption, sectionId, on)` binds its heading as that section; `sectionId` is the new 4th argument, and `on` moved to 5th. `Kit.BindSection(parent, id, region)` binds any other frame (for example the first texture pack's heading on Textures). `Kit.SectionHost(content)` marks a page's content frame as the place sections bind to, and `Kit.SectionFrame(content, id)` looks one up. The bindings are kept in a weak-keyed table in WindowKit. Nothing is written onto the frames.

- **Which pages get links.** Only a page with two or more sections. A link is a Tabs sub-item (`indent = 1`, section 2) whose value is `"<pageId>#<sectionId>"`. Settings pages and developer pages both get links. Developer pages, and so their links, appear only while developer mode is on.

- **The visibility rule: only under the current page.** The brief was to show every page's links at all times, unless that overflows the 512-unit sidebar with developer pages on. `tests/VaultUI/sections_spec.lua` measures the list with the real Tabs and Base's sizes (item 32, sub-item 26, heading 24, gap 3; height = the sum of entries + 3 × (entries − 1)):

  | Links shown, developer pages on | Height (limit 512) |
  | --- | --- |
  | Every page's links at once | 1714 units |
  | Current page only: Components (10 links), the tallest | 699 units |
  | Current page only: Testing, Textures | 612 units |
  | Current page only: About | 554 units |
  | Current page only: Appearance | 525 units |

  Every page at once overflows by more than three times, so links show only under the current page. Even that passes 512 for any page with 4 or more sections, so the navigation also scrolls (next bullet).

- **The navigation scrolls.** The Tabs sit in a `VCL.ScrollArea` 180 x 512 at (12, 56). Its 12-unit scroll-bar gutter keeps the list 168 wide and ends at the sidebar's edge (x 192). The bar only shows when the list is taller than 512, which never happens with developer mode off. After each page change the window scrolls the list so the current page's item and all its links are in view. It estimates the rows' positions from Base's heights, scaled to the list's real height.

- **A click.** `Window.ShowSection(pageId, sectionId)` shows the page, building it first if needed. It then calls `body:SetScroll(offset)` at once, and the ScrollArea clamps the offset to its range. The offset follows the chain of `TOPLEFT` anchors from the heading up to the content. If that chain breaks, it falls back to the difference of the game's `GetTop` values, after secret checks. The scroll is instant in every case: the ScrollArea has no smooth scrolling, so reduced motion needs nothing more.

- **The selection stays on the page.** After a link click the list's value is set back to the page, and the link gets the Tabs mark (`SetMarked`). This keeps the page's item selected, and a second click on the same link still works, because Tabs ignores a click on the item that is already selected.

- **The mark while scrolling.** The mark goes to the last section whose heading is within 24 units (`MARK_SLACK`, a heading's height) of the top of the body. If no heading has reached the top yet, it goes to the first section. A clicked link stays marked until the body moves (a "pin"), so the last section stays marked when its heading cannot reach the top. A page without links clears the mark.

- **How scrolling is seen.** VaultUI hooks `OnVerticalScroll` with `HookScript` on `page.content:GetParent()`, the ScrollArea's own ScrollFrame (our frame, not Blizzard's). No `OnUpdate`.

- **Opening at a section.** `vaultui.openWindow` accepts `page = "appearance#buttons"` or `args.section`; a plain page id works as before. `Window.Open(pageId, sectionId)` also splits a combined value; `Window.SplitValue` and `Window.NavigationArea()` are new internal helpers. A section of a page that does not show (a developer page while developer mode is off) is refused, and About shows with no scroll.

- **Section ids per page:**

  | Page | Sections |
  | --- | --- |
  | appearance | buttons, sizes, text, surfaces |
  | fonts | use, fonts |
  | motion | bars, presets, bar-textures, glows |
  | about | versions, modules, launchers, developer, window |
  | palette | families, theme-roles, adjustments |
  | textures | library-textures, mask-textures, texture-packs, blend-modes, lighting, masks, shadows |
  | gradients | in-this-group, checks, theme-gradients |
  | classcolors | your-class, every-class |
  | components | button, icon-button, switch, slider, input, tabs, select, surface-and-separator, text, scroll-area |
  | testing | errors, broker-launcher, libsharedmedia, probes, web-look-probes |

  Media has no sections. Appearance's colors block has no heading, so it is not a section.

- **Public surface.** Page ids are part of plugin API 0.3, which is unreleased. Section ids, `spec.sections` and the new `vaultui.openWindow` forms join it in `contracts/VaultUI.lua`, with no version bump. Plugins cannot add pages yet (`ns.Window.AddPage` is internal). The contract says that when they can, their page specs take `sections` the same way. Once VaultUI is released, renaming a section id follows ADR-0034's deprecation steps.

### 2. Tabs sub-items and the mark (VaultComponentsLib; since contract 0.8)

- **Sub-items.** A Tabs item takes `indent` (an integer, default 0; 1 is one level in; values above 1 count as 1). A non-number is reported (`"VCL.Tabs: item N indent must be a number"`) and counts as 0. Indent applies only to vertical lists; a horizontal list sets every trigger's indent to 0.
- **The mark.** A second, quieter selection, independent of the value: the `marked` prop (it also works through `SetProps`), `tabs:SetMarked(value)` and `tabs:GetMarked()`. `SetMarked` never runs `onValueChange`. `nil` clears the mark; an unknown or secret value is ignored. `SetItems` clears a mark whose item is gone.
- **What triggers get.** Two new variant props and axes, `indent` (0 or 1) and `marked` (true or false). TabsTrigger's `variantOrder` is now `{ "variant", "size", "indent", "marked" }`. A host style that sets its own `variantOrder` must list both, or the compiled cache can mix up looks. The mark is applied before states, so hover, pressed and selected win over it. The root part has a new `indent` field (a space token).
- **Base's look.**
  - A sub-item moves in by `indent = "4"` (12 units) and is narrower by the same amount. Its label is `fontSize = "sm"` (10, against 12) in `$muted-foreground`. A selected nav sub-item shows no indicator of its own.
  - In a md list a sub-item is `sm` height (26 units, against 32) with `paddingX "3"`. In a sm list it keeps the sm item's `xs` height and `"2"` padding, so it is never taller than its parent item (a review fix).
  - The mark is `$foreground` text and a 1-pixel indicator in `$primary` at 50% (`thickness = "thin"`). The selected nav item keeps its full 2-pixel `$primary` indicator.
  - An item with no indent and no mark looks exactly as before; the specs pin this.
  - Headings take their left padding from the first top-level trigger, not from `triggers[1]`, so a list that starts with a sub-item does not shift them (a review fix).
- These are additions to the unreleased contract 0.8, marked "since contract 0.8", amended in place as ADR-0052, ADR-0054, ADR-0057, ADR-0062, ADR-0063 and ADR-0064 did.

### 3. Corner Lock on the selected swatch (VaultUI)

- Each Appearance picker's selected cell runs `VCL.Glow.Start(cell, "corner-lock", { owner = "VaultUI swatches", key = "vaultui-swatch-selected", color = <see below>, size = 0.75 })`. Four bracket corners slide in, then breathe. At size 0.75 each bracket is 9 units on a 20-unit cell, so the four read as corners, not a full ring.
- **Its own owner.** The glow does not share the Motion page's per-owner cap ("VaultUI", 40 glows). Four picker glows are far under the cap.
- **Color.** `$foreground` or `$background`, whichever contrasts more with the cell's step-50 fill. The spec checks at least 3:1 on all 30 V2 families in both modes.
- **When it starts and stops.** The library reads the color once at Start. So the picker starts the glow again only when the cell, the color or reduced motion changes; a plain Refresh starts nothing new. It stops when the selection moves, when the value becomes a hex color (no cell is selected), and in the page's new `hide`, which also runs when the window hides. `refresh` starts it again on show. New method: `picker:StopGlow()`.
- **Reduced motion.** The library builds every glow as a still border-glow under reduced motion (ADR-0050), so the selection still shows, without movement. The picker restarts the glow when reduced motion turns on or off.
- **A disabled picker** (the Style module off) runs no glow and shows the still outline, because a disabled control should not move. `SetDisabled` re-applies the selection when the disabled state changes, so the glow comes back when the picker is enabled (a review fix).
- **Fallback.** The old outline, 2 units of `$foreground` 1 unit out, shows when `VCL.Glow` is missing, when Start returns nil, or when Start raises. A raise is reported through the picker's guard, not hidden.

### 4. The title bar swatch is removed (VaultUI)

- The title bar shows the title, the version, the mode Switch and the close icon. `Window.ThemeBar()` returns `{ mode }`.
- `Kit.SwatchButton` is deleted (nothing else used it), with `SWATCH_SIZE` and the swatch-frame painting in `readTitleBand`. The close icon and the mode Switch keep their `RIGHT` anchors with no vertical offset, so both stay centred on the bar. A spec pins this and that Appearance is the sidebar's first item.
- `Kit.Swatch:SetFrameColor`'s `width` argument came in for the removed button; it stays, as ADR-0057 documents the method.

### 5. A shared ticker for texture scrolls (VaultComponentsLib, internal)

- `ns.Animate.PlayScroll(region, spec)` (internal) tries `VCL.Animate.Play` first. When the client refuses scrolls (Forever 1.60.1), it moves the texture's coordinates from **one shared ticker**: a single hidden frame whose `OnUpdate` is set only while a ticked scroll runs, and cleared when none does. There is never one per widget.
- It keeps Play's meaning: duration, delay, startDelay, speed, `u`, `v`, loop (`NONE` ends at the start coordinates and calls onFinished), ambient, `Stop` (puts the coordinates back), reduced motion (no movement), and the forbidden-frame and combat rules.
- It pauses while the region is not visible. It adds to the coordinates the texture had when it started (all eight values, so a transposed strip scrolls along its own u). It allocates nothing per tick, and runs at most 256 ticked scrolls at once (`Animate.MAX_TICKED`).
- `VCL.Animate.Play` itself still returns nil for a refused scroll, so callers with their own fallback (`VCL.BarEffects`) keep it. Today only `VCL.Glow` uses PlayScroll: Marching Ants and the Light Pillar's noise.
- **This amends ADR-0049** where it says "no shared ticker exists" and that a shared per-frame driver "would need its own ADR". There is now one, limited to texture-coordinate scrolls the client refuses, inside the library, not public. ADR-0049's bar effects still use no per-frame Lua, and the rest of ADR-0049 stands: nothing reacts to secret values, and there is no value-driven motion.

### 6. Glow fixes and `replay` (VaultComponentsLib; since contract 0.8)

- **Marching Ants** runs its four dashed edges clockwise, through PlayScroll, so it marches on Forever 1.60.1.
- **Light Pillar** is a beam fading upwards with noise rising through it. Both layers use ADD in dark mode and BLEND in light mode (added light on a light ground turns white; the glow Separator's rule, ADR-0063). The beam's alpha is 0.5 and the noise's 0.3, so together they stay under 0.85 and the beam keeps its color instead of clipping to white. The noise scrolls up through PlayScroll.
- **`opts.replay`** (seconds; a plain number above the flash's 0.25) makes Flash repeat every `replay` seconds while shown, as an ambient loop: the last fade's end delay fills the rest of the cycle. Other effects ignore it. Without it, Flash plays once, as before. The Motion page passes `replay = 1.5` (`GLOW_REPLAY`), so the preview repeats.
- **The default glow color** is `$primary`, not the undefined `$highlight`. An effect with its own color (Flash is white) keeps it.

## Consequences

- Long pages are one click from any section, and the sidebar shows where the player is on the page. Seeing only the current page's links keeps the list short; the scrolling navigation covers the developer pages with many sections.
- The navigation is rebuilt on every page change, and its items are set only when they differ.
- Third-party Tabs styles that set their own TabsTrigger `variantOrder` must add `indent` and `marked`. None exists today. The mark is a prop, not a state, so `forceStates` cannot force it; galleries use `SetMarked`.
- `Kit.Section`'s argument order changed. Inside the repository only one spec passed `on` as the 4th argument, and it is updated. `ns.WindowKit` is internal (ADR-0034), so no plugin can depend on it.
- The selected swatch moves while the Appearance page shows. It stops when the page or window goes away, and stays still under reduced motion and on a disabled picker.
- The ticker is the first per-frame Lua in the library. It runs only while a refused scroll is visible, and does no allocation per tick. On a client that accepts scrolls it never starts.
- **Risks:**
  - **The scroll hook.** It relies on the content's parent being the ScrollArea's ScrollFrame, a library internal. If that changes, the mark stops following scrolling (clicks and page shows still set it), but nothing breaks. VaultComponentsLib should add a public scroll callback to ScrollArea, and optionally a way to get a Tabs item's offset, so the window can stop estimating row positions.
  - **Uneven row heights.** A style with uneven row sizes could leave the last link a few units out of view when the window scrolls the list.
  - **A stale list height.** `refreshNav` sets the navigation ScrollArea's content height only when the items change. A style change that changes row heights leaves it stale until the next page change.
  - **`Window.Toggle("page#section")`** never closes the window, because it compares against the page id. Only plain ids are used today.
  - **The mark after Alt+Z.** When UIParent shows again, the window refreshes but does not move the mark. It corrects itself on the next scroll.
  - **A failing glow.** If `VCL.Glow.Start` raised every time, each Refresh would report 4 errors through the "appearance swatches" guard. That guard also runs the swatch clicks, so after about 10 errors in 10 s it trips and the clicks stop until a reload. Start raises only when its host is not a frame or region, so this is unlikely.
- **What only the game can show:**
  - That `ScrollFrame:SetVerticalScroll` (the wheel, a thumb drag, `SetScroll`) fires `OnVerticalScroll`. The stubs do not model it, so the specs fire the script by hand. If it does not fire, the mark moves only on clicks and page shows.
  - Whether the links read as children of their page: 12 units in, a 10-point muted label, 26-unit rows.
  - Whether the mark's 1-pixel bar at 50% is visible but quieter than the selection bar, in both modes and at real UI scales.
  - The scrolling navigation and its bar with developer mode on (Components, Testing, Textures).
  - Corner Lock at size 0.75 on 20-unit cells with 4-unit gaps: whether it reads as a selection, and whether neighbouring cells crowd it. Whether the `$foreground`/`$background` color shows on every swatch in both modes.
  - Under reduced motion, the still border-glow reaches about 6 units out (8 × 0.75), so it overlaps neighbouring cells; whether that looks right.
  - The outline on a disabled picker at the disabled opacity.
  - The title bar without the swatch: whether it still looks balanced.
  - Marching Ants moving clockwise; the Light Pillar as a beam with rising noise, not white, in both modes; Flash every 1.5 s; the ticker's cost (probe A1 and the glows' caps, probe G6).

## Alternatives considered

### Section links

- **Every page's links at all times** (the brief's first choice). Lost: 1714 units against 512 with developer pages on.
- **Current page only, with no scrolling navigation.** Lost: Components alone needs 699 units.
- **Links in a second column or a popup per page.** Lost: the owner asked for links under the page name, indented.
- **Find sections by walking the built page for headings.** Lost: the navigation would not know a page's sections before it is built, and ids would depend on heading text, which is localised.
- **Use the link as the Tabs value.** Lost: the page's item would lose its selection, and Tabs ignores a second click on the selected item.
- **Watch the scroll with `OnUpdate`.** Lost: per-frame Lua for something the ScrollFrame already reports.
- **Smooth scrolling to a section.** Not now: `VCL.ScrollArea` has none. If it gains it, clicks can use it outside reduced motion.

### The selected swatch

- **Keep the outline.** Lost: the owner asked for Corner Lock.
- **Corner Lock in `$primary`.** Lost: on a cell of the accent's own family it would not show; `$foreground`/`$background` by contrast always reaches 3:1.
- **Share the Motion page's owner.** Lost: four swatch glows would count against the Motion page's cap of 40.
- **Keep the glow on a disabled picker.** Lost: a disabled control should not move.

### The title bar swatch

- **Keep it.** Lost: Appearance is already one click away as the sidebar's first item, and the owner doubted it was needed.

### Refused scrolls

- **Leave Marching Ants and the Light Pillar still on Forever 1.60.1.** Lost: the effects did not read as themselves.
- **Rebuild them from flipbooks or slides.** Lost: a flipbook needs new texture files against the budget, and a slide moves the strip, not the dashes.
- **A ticker per glow, or a public ticker API.** Lost: one internal ticker, set only while needed, is cheaper and keeps ADR-0049's rule for everything else. A public driver would still need its own ADR.
- **Make `VCL.Animate.Play` tick refused scrolls itself.** Lost: `VCL.BarEffects` relies on Play returning nil to use its own fallback.
