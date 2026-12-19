# ADR-0054: A Select component and a palette swatch picker replace the previous and next choosers

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19, for what players see: dropdowns for fonts ("I think dropdown make more sense"), a palette of each color family's step 50 to click for colors, and each font drawn in its own typeface in the dropdown ("the fonts can be rendered in the dropdown so the user can see what they look like"); an agent, on its own proposal, for the technical choices (our own popup instead of Blizzard's Menu, the API, the layout, the font status text)
- **Related:** ADR-0008, ADR-0013, ADR-0016, ADR-0023, ADR-0034, ADR-0040 (amends the Appearance page's color rows), ADR-0047 (amends how the Fonts page's choosers look), ADR-0052 (contract 0.8 amended in place), [research 22](../research/22-select-dropdowns.md), [research 05](../research/05-shadcn-base-ui.md), [research 18](../research/18-fonts-and-a-font-manager.md), [the build spec](../plan/select-and-swatch-picker.md)

## Context

Two pages of the VaultUI window choose a value by stepping through a list with previous and next arrows ("< >"):

- The Fonts page (ADR-0047): four role choosers, Body, Headings, Monospace and Condensed. Each is a chevron-left IconButton, the current font's name, and a chevron-right IconButton.
- The Appearance page (ADR-0040): Accent and Surface rows, each with the same arrows stepping through the 30 V2 color families, beside a hex Input.

The owner said on 2026-12-19: "I don't like the < > for selecting colors and fonts. I think dropdown make more sense. Or, for the colors, maybe a palette view with the -50 version of each color family the user can click on to select what they prefer." The owner also asked whether the "Could not load" text in the Fonts page's list was there to show what the fonts look like, and said: "If we change to dropdowns, the fonts can be rendered in the dropdown so the user can see what they look like."

A **Select** is shadcn's and Base UI's name for this control; in WoW it is a **dropdown menu** (glossary). VaultComponentsLib (VCL) has no Select yet. PLAN.md listed "Select (on Blizzard's Menu)", and research 05 mapped it to Blizzard's `DropdownButton`. Research 22 looked at that path again with the font requirement in mind:

- Blizzard's Menu works for AddOns, in and out of combat, and closes on Escape even in combat.
- Its open list looks like Blizzard's UI. Theming it means a style mixin of ours that Blizzard mixes onto its own pooled menu frame, which ADR-0016 forbids.
- Drawing each item in its own font means calling `SetFont` and attaching a font string on Blizzard's pooled item buttons, which every other menu in the game reuses.
- It does not repaint on a mode change and is not in our headless test stubs.

The "Could not load" rows were not previews: they were fonts whose files the game did not know, most likely because VaultUI Media was installed or updated while the game ran (research 18, probe F2). The text did not say that.

## Decision

### The Select component (VCL)

We will add `VCL.Select` to VaultComponentsLib, built on **our own popup**, not Blizzard's Menu:

- A trigger (our own Button) shows the current option's label and a `chevron-down` icon. A click opens a list of options below it (above it when there is no room); a click on an enabled option picks it, closes the list and calls `onValueChange`.
- Options are `{ value, label, disabled?, group?, font? }`. A `group` name starts a labelled section. `font` is a file path, a VCL font family key (resolved through `VCL.Fonts.Path`) or `"game"`. The option's label is drawn in that font. When the font cannot be used (the family is not loaded, or `SetFont` fails or errors under `pcall`), the label falls back to the theme's font and the row shows "(not loaded)". The closed trigger draws the current value in its font in the same way. Failures here are expected and are not reported to Lightning Bug.
- The list closes on a pick, on a click anywhere outside it (`GLOBAL_MOUSE_DOWN`, registered only while open), when the trigger is clicked again, hides or is disabled, when another Select opens, and on Escape while no restriction is active (the VaultUI window's keyboard rule, ADR-0040). Keyboard navigation is not required.
- It follows the component rules of contract 0.7: props table, `SetProps` and `GetProp`, the widget owns its value, setters never call back, behaviour props take a function or a named command (ADR-0008), colors from theme tokens, opaque state fills (ADR-0025), a Base recipe for `Select` and one for its items (`SelectItem`, made by Select and never created directly, like `TabsTrigger`).
- It is safe in combat: it uses only our own unprotected frames and changes settings, so nothing waits for combat to end. Escape does not close it in combat; a click outside does.
- The popup is a single shared frame in VCL, parented to `UIParent` at the `FULLSCREEN_DIALOG` strata, so a page's ScrollArea cannot clip it. Two new library functions let any window cooperate with it: `VCL.IsPopupOpen()` and `VCL.ClosePopups()`. The VaultUI window's Escape handler closes an open VCL popup and keeps the window open.

### The palette swatch picker (VaultUI)

We will replace the Appearance page's previous and next color arrows with a **swatch picker**: a grid of clickable swatches, one per V2 family in `VCL.Palette.Families()` order, each painted with that family's step 50 (`<family>-50`). A click runs `Style.Set(key, family)`. The selected family gets an outline (four edges painted `$foreground`, as the Palette page outlines its selected cell), its name shows beside the grid, and each swatch has a `GameTooltip` with the family name (only called, never written to). The valid families are the ones `Style.Parse` already accepts for accent and for surface: all 30 V2 families for both. The hex Input stays for `#rrggbb` colors, and Reset stays.

The picker is a VaultUI page helper (`Kit.SwatchPicker` in `Core/WindowKit.lua`), not a VCL component: only the Appearance page uses it, and its families and actions are VaultUI's Style settings. If a second user appears, it can move to VCL with a contract entry.

### The Fonts page

- The four choosers become four Selects. Each option carries its family's font, so the list shows every font in its own typeface. The "Show all" Switch stays.
- The font list stays: it is where each font is turned on or off and previewed. A row whose font is not available says why, in plain words: "Not loaded yet: quit and restart the game" when the game does not know the file, and "The game could not read this font file" when it refused the file, each with a tooltip that explains. A new `VCL.Fonts.Status(family)` gives the reason.

### Contract 0.8, amended in place

Contract 0.8 has never been released (ADR-0052), so `Select`, `SelectItem`, `VCL.IsPopupOpen`, `VCL.ClosePopups` and `VCL.Fonts.Status` are added to 0.8 in place, each marked "since contract 0.8". No bump. ADR-0034's deprecation rules cover released surfaces only.

### Out of scope

The title bar's previous and next accent arrows (window spec section 3.3) are also "< >" choosers. This ADR does not change them; the build spec proposes a default for the owner to confirm.

## Consequences

- Players pick fonts from a list that shows each font, and colors from a visible palette, instead of stepping blind.
- VCL gains its first floating component. Its shared popup frame and click-outside handling can serve Popover, Menu and Tooltip later.
- PLAN.md's "Select (on Blizzard's Menu)" and research 05's Select mapping no longer describe the plan; the `new-component` skill's advice to wrap the Menu API for selects should be read with this ADR. Blizzard's Menu stays the right tool for context menus on Blizzard's own objects.
- Escape does not close an open list in combat or during restrictions; the game menu opens instead and the list stays until a click outside. This is the gap the window already has (ADR-0040).
- New in-game probes S1 to S4 (research 22). The Fonts and Appearance pages, the Components gallery and their specs change; the window spec's locale keys gain and lose strings.
- The "(not loaded)" note and the list's status text depend on the client telling unknown files apart from refused ones; `VCL.Fonts.Validate` already does.

## Alternatives considered

- **Blizzard's Menu (`DropdownButton` with `WowStyle1DropdownTemplate`).** Escape works in combat and there is less code. Lost: its list cannot follow VCL's tokens or repaint on mode changes without writing onto Blizzard's pooled frames (ADR-0016), per-item fonts need code on frames that every other menu reuses, and it cannot be tested headlessly.
- **A `DropdownButton` trigger of ours with Blizzard's list.** Keeps the trigger themed, but the list, the part the owner looks at, stays Blizzard's. Lost for the same reasons.
- **Keep the arrows and add a preview.** The owner asked for dropdowns.
- **A Select for colors too.** A list of 30 names hides the colors; the owner suggested the palette, which shows them.
- **Make the swatch picker a VCL component now.** One user; its values are VaultUI's Style settings. Lost for now; easy to move later.
- **Remove the font list's failure rows.** The list is where fonts are turned on and off; hiding a broken font would hide the reason. Lost: the rows stay with a clear status.
