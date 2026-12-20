# Select, the palette swatch picker, and the Fonts and Appearance pages: build spec

- **Status:** accepted with [ADR-0054](../decisions/ADR-0054-a-select-component-and-a-palette-swatch-picker.md), 2026-12-19. Built: units P1 to P4 (sections 2 to 9). Open: unit P5's in-game run (section 13 is in `docs/agents/in-game-smoke.md`; not run yet). Where the build differs from this text is listed in section 14.
- **Research:** [research 22](../research/22-select-dropdowns.md) (why our own popup, not Blizzard's Menu).
- **Checked against:** client 1.60.1 (Interface 16001), Blizzard's UI source at the repository's pin (`28a0b34`), `bun run api`.
- **Public API changes:** VaultComponentsLib (VCL) contract 0.8, amended in place (never released; ADR-0052): `VCL.Select` with `VCL.SelectItem`, `VCL.IsPopupOpen`, `VCL.ClosePopups`, `VCL.Fonts.Status`. Every addition is marked "since contract 0.8". VaultUI's plugin API does not change.

This spec builds on [the window spec](vaultui-window.md) (its sections 2 and 5.1 apply to every unit here) and [the media spec](vcl-media.md) section 5 (the Fonts page). Where they disagree, this spec wins for the parts it names.

## 1. Scope

### 1.1 What is built

- **`VCL.Select`** (section 2): a trigger that shows the current option and a chevron, and a popup list of options. Each option can be drawn in its own font.
- **A shared popup** inside VCL (`Core/Popup.lua`, internal) with click-outside and Escape, and two public functions, `VCL.IsPopupOpen()` and `VCL.ClosePopups()` (section 3).
- **`VCL.Fonts.Status(family)`** (section 4): why a family is or is not loaded.
- **`Kit.SwatchPicker`** in VaultUI's WindowKit (section 5): a grid of clickable V2 family swatches.
- **The Appearance page:** the Accent and Surface rows use the swatch picker (section 6).
- **The Fonts page:** the four choosers become Selects, and the list's failure text says why (section 7).
- **The window's Escape** closes an open VCL popup first (section 8).
- **The Components page** gets a Select section (section 9).

### 1.2 Not in this version

- Keyboard navigation inside the list (arrow keys, typing letters to jump), gamepad support, and a search field.
- Multiple selection, a `Combobox` (typing to filter), and nested submenus.
- Escape closing the list in combat or during restrictions (research 22, section 4). A click outside still closes it.
- The title bar's accent arrows: see section 10, a proposal waiting for the owner.

## 2. `VCL.Select` (contract 0.8)

### 2.1 Files

| File | Holds |
| --- | --- |
| `addons/VaultComponentsLib/contracts/Components/Select.lua` | `---@meta`: `VCL.SelectOption`, `VCL.SelectProps`, `VCL.Select`, `VCL.SelectItem`, `function VCL.Select(parent, props) end`, all "since contract 0.8" |
| `addons/VaultComponentsLib/Styles/Base/Select.lua` | `ns.BaseRecipes.Select` and `ns.BaseRecipes.SelectItem` |
| `addons/VaultComponentsLib/Components/Select.lua` | The component |
| `addons/VaultComponentsLib/Core/Popup.lua` | `ns.Popup` (internal), `VCL.IsPopupOpen`, `VCL.ClosePopups` (section 3) |

`.toc` order: `Core\Popup.lua` after `Core\Icons.lua`; `Styles\Base\Select.lua` after `Styles\Base\ScrollArea.lua` and before `Styles\Base.lua`; `Components\Select.lua` after `Components\ScrollArea.lua` (it builds the list from Surface, Separator, Icons and ScrollArea).

### 2.2 Options

```lua
---@class VCL.SelectOption
---@field value string|number    # required; unique within the list (the first of two equal values wins)
---@field label string           # required; shown in the list and, when selected, on the trigger
---@field disabled? boolean      # shown dimmed; cannot be picked
---@field group? string          # a section heading; see below
---@field font? string           # a font file path, a VCL font family key, or "game"
```

- **Groups:** options keep their order. A heading row is drawn before an option whose `group` differs from the previous option's `group` (and is not nil). A separator is drawn before every heading except a heading that is the list's first row. Options with no `group` after a group get a separator and no heading.
- **Fonts:** `font` is resolved like this:
  1. nil: the theme's font (the part's `font` token). No note.
  2. `"game"`: `STANDARD_TEXT_FONT`, scale 1.
  3. A string containing `\` or `/`: that path, scale 1.
  4. Any other string: a family key. `local path, scale, ok = VCL.Fonts.Path(key)`. When `ok` is false, the font is **not loaded** without trying the file.
  5. Then `pcall(fontString.SetFont, fontString, path, size, flags)`. When it raises or returns false, the font is **not loaded**.
  - `size` is the part's resolved `fontSize` in UI units, multiplied by `scale` when the tokens' `fontNormalize` is true (as `Paint.ApplyText` does). `flags` are the part's.
  - **Not loaded:** paint the part again with the theme's font (`Paint.ApplyText` with no override), and show the note (section 2.5). Never call `ns.Report`: a missing font in a list of fonts is expected.
  - The resolution runs on every paint of the row or the trigger (after `Paint.ApplyText`), so a mode or style change keeps the option's font.
- **Validation** (in `SetProps`, `SetOptions` and the constructor): an entry that is not a table, or whose `value` is not a string or a number, or whose `label` is not a string, is skipped and reported once per call with `ns.Report("VCL.Select: option <i> needs a string or number value and a string label")`. A repeated value is skipped and reported the same way.
- Labels are plain strings. Show them with `ns.Secrets.ShowText`; measure only when `ns.Secrets.CanMeasure` allows.

### 2.3 Props

| Prop | Type | Default | Notes |
| --- | --- | --- | --- |
| `options` | `VCL.SelectOption[]` | `{}` | Copied (shallow) when set |
| `value` | string, number or nil | nil | The selected value. The widget owns it (window spec section 5.1). A value with no matching option is kept; the trigger then shows the placeholder |
| `placeholder` | string | `"Select"` | Shown on the trigger when no option matches `value` |
| `width` | number | 200 | The trigger's width in UI units |
| `size` | `"sm"` or `"md"` | `"md"` | Trigger 26 or 32 tall; rows 22 or 26 tall |
| `popupWidth` | number | nil | The list's width; nil: the trigger's width |
| `maxVisible` | number | 8 | Option rows shown before the list scrolls |
| `notLoadedText` | string | `"(not loaded)"` | The note for an option whose font is not loaded. VCL has no locale table; VaultUI passes `L["(not loaded)"]` |
| `disabled` | boolean | false | Disables the trigger and closes the list |
| `onValueChange` | `VCL.Action` | none | `details = { value = <new>, previous = <old or nil>, label = <string> }`. Only when the player picks an option that is not already selected |
| `onOpenChange` | `VCL.Action` | none | `details = { open = <boolean>, reason = <string> }`. Reasons: `"trigger"` (a click on the trigger), `"pick"`, `"outside"`, `"escape"`, `"hidden"` (the trigger hid), `"disabled"`, `"replaced"` (another popup opened), `"closeAll"` (`VCL.ClosePopups`). Never for `Open()`, `Close()` or `SetProps` called by code, except that disabling an open Select by code (`SetDisabled(true)` or a `disabled` prop) closes it with reason `"disabled"` |
| `forceStates` | (common) | | `open` forced styles the trigger as open; it does not show the list |

Common props (`parts`, `style`, `host`) behave as for every component.

### 2.4 Methods

`VCL.Select(parent, props)` returns `VCL.Select: VCL.Widget, Button`. Besides `SetProps`, `GetProp` and `HasState`:

| Method | Does |
| --- | --- |
| `SetValue(value)` | Sets the value; repaints the trigger and, when open, the check marks. No callback |
| `GetValue()` | The value |
| `SetOptions(options)` | Replaces the options (validated, copied). Keeps the value even when no option matches. When open, rebuilds the list in place |
| `GetOptions()` | A new list of new option tables |
| `Open()` | Opens the list (does nothing while disabled, hidden or already open). No callback |
| `Close()` | Closes the list. No callback |
| `IsOpen()` | True while this Select's list is shown |
| `SetDisabled(disabled)`, `IsDisabled()` | As Switch. `IsDisabled()` is also true while a behaviour prop is blocked |
| `SetOnValueChange(action)`, `SetOnOpenChange(action)` | As Switch's `SetOnCheckedChange` |

`VCL.SelectItem: VCL.Widget, Button` is documented in the same contract file: made by Select for each option row, never created directly; styles restyle it under the component name `SelectItem`. Specs reach the rows through `select.vcl.items` while open.

### 2.5 Parts, states and layout

Parts of `Select`:

| Part | Kind | What it is |
| --- | --- | --- |
| `root` | box | The trigger. The surface part (host shape props) |
| `value` | text | The selected option's label, left-aligned, one line, cut with an ellipsis by width |
| `placeholder` | text | The placeholder, shown instead of `value` when nothing matches |
| `icon` | icon | `chevron-down`, right-aligned |
| `popup` | box | The list's frame |
| `groupLabel` | text | A group heading row |
| `separator` | line | The line between groups |

Parts of `SelectItem`: `root` (box), `label` (text), `indicator` (icon `check`), `note` (text).

States: `Select`: `hover`, `pressed`, `open`, `disabled` (`focused` exists; Base draws nothing for it). `SelectItem`: `hover`, `pressed`, `selected`, `disabled`.

Layout (UI units; sizes in brackets are for `size = "sm"`):

- **Trigger:** `width` wide, the recipe's height (32 [26]). `value` and `placeholder` start at `paddingX` (9 [6]: space tokens `3` and `2`) from the left and end 8 before the icon. The icon (16 [14]) is `paddingX` from the right, centred vertically. When the selected option's font is not loaded, `value` shows `label .. " " .. notLoadedText`.
- **Popup:** one frame for all Selects (section 3), sized `popupWidth or width` by the rows' height plus twice the `inset` (3: space token `1`). It holds a `VCL.ScrollArea` (`scrollbar = "auto"`, `scrollStep` = 3 rows) when the rows are taller than `maxVisible` option rows; the ScrollArea's height is then `maxVisible` rows.
- **Rows,** top to bottom inside the inset:
  - Option row: 26 [22] tall, full width. The indicator (check, `iconSize` `sm`, 14) at `paddingX` (6: space token `2`) from the left, shown only on the selected row. The label from x 26 (6 + 14 + 6) to 8 before the note (or to `paddingX` from the right). The note, right-aligned at `paddingX` from the right, shown only when the option's font is not loaded.
  - Group heading row: 22 tall, text from the row's `paddingX` (6).
  - Separator row: 9 tall, a thin line of the `separator` part's color centred, inset from each side; Select paints the line itself (a pooled texture), not a VCL `Separator`.
- **Position:** the popup's `TOPLEFT` on the trigger's `BOTTOMLEFT`, 4 below. If the popup would cross the bottom of `UIParent` there (trigger bottom × trigger scale less the popup's height and 4 is below 0), its `BOTTOMLEFT` goes on the trigger's `TOPLEFT`, 4 above. `SetClampedToScreen(true)`. Scale: `popup:SetScale(trigger:GetEffectiveScale() / UIParent:GetEffectiveScale())`, so a Select in a scaled window opens at its size.
- **On open,** the ScrollArea scrolls so the selected row is visible, as near the middle as the range allows.

### 2.6 Base recipes

`Select` (variant order `size`), modelled on Input for the trigger and on Surface `popover` for the list:

| Axis or state | Value | Parts |
| --- | --- | --- |
| base | | `root`: `bg = "$background"`, `fg = "$foreground"`, `border = { width = "thin", color = "$input" }`, `height = "md"`, `paddingX = "3"`; `value`: `fontSize = "base"`, `color = "$foreground"`, `justifyH = "LEFT"`; `placeholder`: `fontSize = "base"`, `color = "$muted-foreground"`, `justifyH = "LEFT"`; `icon`: `size = "md"`, `color = "$muted-foreground"`; `popup`: `bg = "$popover"`, `border = { width = "thin", color = "$border" }`, `radius = "lg"`, `shadow = "floating"`, `inset = "1"`; `groupLabel`: `fontSize = "sm"`, `color = "$muted-foreground"`, `justifyH = "LEFT"`; `separator`: `color = "$border"`, `thickness = "thin"` |
| `size` | `sm` | `root`: `height = "sm"`, `paddingX = "2"`; `value` and `placeholder`: `fontSize = "sm"`; `icon`: `size = "sm"` |
| state | `hover` | `root`: `border = { color = "$ring" }` |
| state | `open` | `root`: `border = { color = "$ring" }`; `icon`: `color = "$foreground"` |
| state | `disabled` | `root`: `opacity = "disabled"` |

`SelectItem` (variant order `size`):

| Axis or state | Value | Parts |
| --- | --- | --- |
| base | | `root`: `bg = "transparent"`, `fg = "$popover-foreground"`, `height = "sm"`, `paddingX = "2"`; `label`: `fontSize = "base"`, `justifyH = "LEFT"`; `indicator`: `size = "sm"`; `note`: `fontSize = "base"`, `color = "$muted-foreground"`, `justifyH = "RIGHT"` |
| `size` | `sm` | `root`: `height = "xs"`; `label` and `note`: `fontSize = "sm"` |
| state | `hover` | `root`: `bg = "$accent"`, `fg = "$accent-foreground"`; `note`: `color = "$accent-foreground"` |
| state | `pressed` | `root`: `bg = "$accent-pressed"`, `fg = "$accent-foreground"`; `note`: `color = "$accent-foreground"` |
| state | `disabled` | `root`: `opacity = "disabled"` |

`label` and `indicator` take the root's `fg`. `selected` paints nothing; it shows the indicator. A disabled row never takes `hover` or `pressed`.

### 2.7 Behaviour

- **Trigger click** (`OnClick`, left button): closed and enabled: open (reason `"trigger"`); open: close (reason `"trigger"`).
- **Row click** on an enabled row: close the list (reason `"pick"`), then, when the value changed, store it in the props table, repaint the trigger and run `onValueChange`. A click on the selected row only closes. A disabled row ignores clicks and keeps the list open.
- **Closing** also happens on: a press outside (`"outside"`), Escape (`"escape"`), the trigger hiding (`OnHide` on the trigger, our own frame: `"hidden"`), `SetDisabled(true)` (by code too) or a blocked behaviour prop (`"disabled"`), another Select or popup opening (`"replaced"`), `VCL.ClosePopups()` (`"closeAll"`). `onOpenChange` runs after the list is hidden.
- **Hover and pressed** are cleared on hide, and on every row taken from the pool (contract 0.7 rule).
- Rows come from pools in `Components/Select.lua` (one for option rows, one for headings and separators), parented to the shared popup and shared by every Select, and are restyled for the opening Select's `size` and style. Opening never creates frames once the pool is as long.
- **Combat:** nothing waits for combat. Everything is our own unprotected frames.
- **Restyle:** while open, a mode or style change repaints the trigger, the popup and every row, and re-applies each option's font.

### 2.8 Specs (`tests/VaultComponentsLib/select_spec.lua`)

At least, each failing when the code it covers is broken:

1. Defaults: 200 x 32, placeholder "Select" in `$muted-foreground`, closed, chevron-down icon.
2. `size = "sm"`: 26 tall, rows 22.
3. The selected label shows on the trigger; an unknown value shows the placeholder and keeps the value.
4. A trigger click opens; a second click closes; `onOpenChange` gets `open` and `reason = "trigger"` both times.
5. A row click picks: list closed, value stored in the props table, `onValueChange` with `value`, `previous` and `label`; the trigger shows the new label.
6. Clicking the selected row closes without `onValueChange`; a disabled row neither picks nor closes.
7. `SetValue`, `SetOptions`, `SetProps`, `Open` and `Close` never call back.
8. Groups: heading rows, separators before the second and later groups, none before a first heading.
9. Fonts: a family key whose `VCL.Fonts.Path` gives `ok = false` shows the note and the theme font, without calling `SetFont` with the family's path; a path whose `SetFont` returns false, and one that raises, show the note; a good path sets that font; `"game"` sets `STANDARD_TEXT_FONT`; nothing is reported to the error handler. The trigger shows `label .. " (not loaded)"` for a selected option whose font fails; `notLoadedText` replaces the note.
10. The option fonts survive `VCL.SetMode` (after `session:flush()`).
11. Closes on a `GLOBAL_MOUSE_DOWN` outside both the popup and the trigger (`"outside"`), not on one over either; the event is registered only while open.
12. Closes when the trigger hides, when disabled, and when another Select opens (the first gets `"replaced"`).
13. Escape (section 3.3): closes and consumes the key while unrestricted; while `VCL.IsRestricted()` is true the popup's keyboard is off and the list stays.
14. More options than `maxVisible`: a ScrollArea of `maxVisible` rows, scrolled to show the selected row.
15. Position: below the trigger, or above when there is no room below.
16. Option validation: bad entries and repeated values are skipped and reported once per call.
17. Behaviour props: a function, a registered command, an unregistered command (disabled until registered), a wrong value (reported, disabled).
18. `forceStates = { open = true }` styles the trigger and shows no list.
19. Hover and pressed cleared on hide and on pooled rows.

## 3. The shared popup (`Core/Popup.lua`)

### 3.1 The frame

- One frame for the whole library, created the first time a popup opens: `CreateFrame("Frame", nil, UIParent)`, `SetFrameStrata("FULLSCREEN_DIALOG")`, `SetToplevel(true)`, `SetClampedToScreen(true)`, `EnableMouse(true)` (clicks never reach the world), hidden. A box child frame takes the `popup` part's paint (window spec section 5.1: every box part has its own frame).
- `ns.Popup.Open(owner, opts)` closes any open owner first (that owner's close callback gets `"replaced"`), then shows the frame for `owner`. `opts.onClose(reason)` runs once when it closes for any reason. `ns.Popup.Close(owner, reason)` closes it if `owner` holds it. `ns.Popup.Owner()` returns the holder or nil.
- `VCL.IsPopupOpen()`: true while any owner holds the popup. `VCL.ClosePopups()`: closes it with reason `"closeAll"`; returns true when something was open. Both "since contract 0.8", in `contracts/VaultComponentsLib.lua`.

### 3.2 Click outside

- While open, the popup's event frame registers `GLOBAL_MOUSE_DOWN` (documented, synchronous); it unregisters on close.
- On the event: when `popup:IsMouseOver()` is true, or the owner says the press is its own (Select: `trigger:IsMouseOver()`), do nothing; the owner's `OnClick` handles a trigger press. Otherwise close with `"outside"`.

### 3.3 Escape

The window's keyboard rule (window spec section 3.7), on the popup's own frame:

- On open, when `VCL.IsRestricted()` is false: `SetPropagateKeyboardInput(true)`; when `GetPropagateKeyboardInput()` then reads true, `EnableKeyboard(true)`; otherwise `EnableKeyboard(false)`.
- While open, register `PLAYER_REGEN_DISABLED` and, when `VCL.Client.hasRestrictions`, `ADDON_RESTRICTION_STATE_CHANGED`. On either (except the `Chat` restriction kind): `EnableKeyboard(false)` at once. Never call `VCL.IsRestricted` inside `ADDON_RESTRICTION_STATE_CHANGED`. The keyboard does not come back while the popup stays open; a click outside still closes it.
- `OnKeyDown(self, key)`: any key but `"ESCAPE"`: return (it propagates). When `VCL.IsRestricted()`: `EnableKeyboard(false)`, return. Otherwise `SetPropagateKeyboardInput(false)`; when it still reads true, `EnableKeyboard(false)` and return. Close with `"escape"`. One frame later (`C_Timer.After(0, ...)`), when `VCL.IsRestricted()` is false, `SetPropagateKeyboardInput(true)`.
- On close: `EnableKeyboard(false)`, unregister the events.
- Which keyboard-enabled frame gets Escape first is probe S1; the window's own handler (section 8) makes the answer not matter inside the VaultUI window.

### 3.4 Specs

In `select_spec.lua`: cases 11 to 13 above; `VCL.IsPopupOpen` and `VCL.ClosePopups` before, during and after a popup; `ClosePopups` returns false with nothing open.

## 4. `VCL.Fonts.Status(family)` (contract 0.8)

- Returns one of `"ok"` (registered and usable), `"disabled"`, `"unusable"` (this client's alphabet is not covered), `"unknown"` (the game does not know the family's file: `C_UIFileAsset.IsKnownFile` false), `"refused"` (the file is known but `SetFont` refused it, or LibSharedMedia did not register it), or `"missing"` (no family has this key).
- For `"unknown"` and `"refused"` it checks the family's regular file (else its bold file) with `VCL.Fonts.Validate(path)`. Results are cached for the session per family; `Enable` and `AddCatalog` clear the cache for the families they touch.
- Documented in `contracts/Fonts.lua`. Specs in `tests/VaultComponentsLib/fonts_spec.lua`: each status from stubbed families; the cache; `Enable` clears it.

## 5. `Kit.SwatchPicker` (VaultUI, internal)

`Kit.SwatchPicker(parent, opts)` in `addons/VaultUI/Core/WindowKit.lua`, added to the list at the top of the file. Not a VCL component (ADR-0054).

### 5.1 Options and methods

| Option | Default | Notes |
| --- | --- | --- |
| `families` | `VCL.Palette.Families()` | `{ name, label }` in V2's order. Accent and surface both use all 30: `Style.Parse` accepts every V2 family for both |
| `step` | `"50"` | Each swatch's color is `VCL.Palette.Get(name .. "-" .. step)` |
| `columns` | 15 | |
| `cell` | 20 | Square cells, UI units |
| `gap` | 4 | |
| `onPick` | none | `function(name)`: a click on an enabled swatch |

Methods on the returned picker (a plain frame of our own):

- `picker:SetSelected(name)`: outlines that family's swatch; nil or a name not in `families` (a hex color) hides the outline.
- `picker:SetDisabled(disabled)`: every cell stops taking clicks and the whole picker takes the `disabled` opacity from the tokens (`VCL.Tokens` `opacity.disabled`).
- `picker:GetSize()`: as for any frame. Size: `columns * cell + (columns - 1) * gap` wide, `rows * cell + (rows - 1) * gap` tall: 356 x 44 with the defaults.

### 5.2 Drawing and input

- One `Button` of our own per family, `cell` x `cell`, left to right, then down, in `families` order. Row 1 is crimson to turquoise, row 2 teal to neutral, so the grays end the grid.
- Each holds one texture filled with `SetColorTexture` from `VCL.Palette.Get`. Palette colors do not depend on the theme, so the swatches never repaint (as on the Palette page).
- **Outline:** four `Kit.Texture` edges painted `$foreground` (they repaint with the mode), each 2 units thick, drawn 1 unit outside the selected cell: the outer box is `cell + 6` square, the inner gap 1 unit. It sits in the 4-unit gap and never touches a neighbour. The Palette page's 1-unit outline on 2-unit gaps is the model.
- **Tooltip:** `OnEnter` on a cell: `GameTooltip:SetOwner(cell, "ANCHOR_TOP")`, `GameTooltip:SetText(label)`, `GameTooltip:Show()`; `OnLeave`: `GameTooltip:Hide()`. `GameTooltip` is only called (ADR-0016).
- **Click:** `OnClick` with the left button runs `opts.onPick(name)` through the page's guard.
- No `OnUpdate`.

### 5.3 Specs

In `tests/VaultUI/pages/appearance_spec.lua` (or a new `tests/VaultUI/windowkit_spec.lua`): 30 cells in order and the 356 x 44 size; each cell's color is the family's step 50; `SetSelected` places the four edges around the right cell and hides them for nil and for a hex value; clicks call `onPick` with the name; disabled cells ignore clicks; tooltips set and hide `GameTooltip` text.

## 6. The Appearance page (`Pages/Appearance.lua`)

Replaces window spec section 4.1's controls; the live preview below is unchanged.

### 6.1 Controls band (`controlsHeight = 248` since ADR-0062; 140 as first built; no band since ADR-0063)

> Changed 2026-12-19 by [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md): the Mode row (the "Mode" label and the Dark and Light tabs) is gone; the title bar's switch is the window's one mode control. The status line takes the row's place at (104, 216), 548 wide, and the colors frame is 652 x 232. The notes and the table below keep the Mode row as it was built; the mode tabs in 6.2 are gone too.
>
> Changed 2026-12-19 by [ADR-0063](../decisions/ADR-0063-the-vaultui-window-as-a-card.md): the controls band no longer applies to the Appearance page (`controlsHeight = 0`). The same blocks, at the same y offsets, now sit in a 652 x 248 colors frame at the top of the page's scrolling body, so they scroll with the examples. The content column is 652, not 664: the Input is at x 468 and 104 wide, Reset at x 580, and the status line 372 wide; the label and picker columns are unchanged. A glow Separator follows the colors.
>
> Changed 2026-12-19 by [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md): the band has four color rows, Accent, Secondary, Tertiary and Background (the `surface` setting, shown to players as Background), `ROW_STEP` = 54 apart (a 44-tall picker and a 10-unit gap), so Mode moves to y 216 (`ROW_STEP x 4`) and the band is 216 + 32 = 248 tall (`CONTROLS_HEIGHT`: the Mode tabs and the two-line status line are 32 tall). The columns do not change. The table below shows the band as first built.

The band no longer uses `Kit.ControlRow` for the color rows; their blocks are placed by offset (x to the right, y down, from the band's top-left).

| Element | Position | Size and props |
| --- | --- | --- |
| "Accent" label | (0, 4) | Text, `base`, 96 wide, one line |
| Accent family name | (0, 24) | Text, `base`, tone `muted`, 96 wide, one line |
| Accent picker | (104, 0) | `Kit.SwatchPicker`, 356 x 44 |
| Accent Input | (472, 6) | `VCL.Input`, size `md`, width 112, placeholder `L["#rrggbb"]` |
| Accent Reset | (592, 6) | `VCL.Button`, `neutral`, size `md`, "Reset" (at most 72 wide) |
| "Surface" block | as Accent, 54 lower | The same, for `surface` |
| "Mode" label | (0, 108 + 16), centred | Text, `base` |
| Mode tabs | (104, 108) | `VCL.Tabs`, `segmented`, size `md`, `width = 160`: Dark, Light |
| Status line | (280, 108) | Text, `base`, tone `default`, 384 wide, two lines at most |

Widest point: 104 + 356 + 12 + 112 + 8 + 72 = 664, the band's width.

Gone: the previous and next IconButtons, the 32 x 32 `$primary` and `$background` swatches, and the "Buttons use %s" and "Backgrounds use %s" lines (the family name and the grid show the choice; the window's live examples show the result).

### 6.2 Behaviour

- A swatch click runs `change(page, key, name)`: `Style.Set(key, name)`, then `ns.Window.Refresh()`.
- **The family name:** `VCL.Palette.Label(value)` when `Style.Get(key)` is a V2 family; for a hex value, `string.format(L["Custom %s"], Style.Swatch(key))` (the color the buttons really get; the hex sets the hue only).
- **The Input** now holds only a hex color: `refresh` sets it to the value when the value is a hex, and to `""` when it is a family (the picker shows families). Typing keeps today's rules: a full `#rrggbb` or a V2 family name applies while typing, a three-digit hex waits for Enter, Enter on a refused value marks the field invalid and explains in the status line.
- Reset and the mode tabs behave as today.
- `refresh`: `picker:SetSelected(Style.Get(key))` when the value is a family name, else `nil`; disables both pickers, Inputs, Resets and the tabs while the Style module is missing or off, with today's status text.

### 6.3 Specs (`tests/VaultUI/pages/appearance_spec.lua`)

Replace the chevron cases with (since ADR-0062 the spec also covers the four rows, their labels and a band of 248): a swatch click sets the setting and refreshes; the outline follows `Style.Get`, also after `/vui accent` changes it; a hex value shows "Custom #rrggbb", no outline, and the hex in the Input; a family value leaves the Input empty; everything disabled with the Style module off; the band is 140 tall and nothing passes x 664.

## 7. The Fonts page (`Pages/Fonts.lua`, `Modules/Fonts.lua`)

Replaces media spec section 5.2 items 2 and 3 where they differ.

### 7.1 `ns.Fonts.Choices(role, showAll)`

Each entry gains two fields: `{ value, label, font, groupKey }`.

- `"game"`: `font = "game"`, `groupKey = nil`.
- A family: `font = family.key`, `groupKey = family.group`.
- Another AddOn's font (`showAll` only): `font = <its LibSharedMedia path>` (from `Fonts.Others()`), `groupKey = "other"`.

### 7.2 "Use for VaultUI"

- Each of the four rows: the label (Text, `base`, 96 wide), then at x 104 a `VCL.Select` with `width = 320`, `size = "md"`, `maxVisible = 10`, `placeholder = L["Choose a font"]`, `notLoadedText = L["(not loaded)"]`.
- Its options are `ns.Fonts.Choices(role, showAll)` mapped to `{ value, label, font, group = L[<the GROUPS label for groupKey>] }` (nil group for "game").
- When `Style.Get(key)` matches no option but `ns.Fonts.Choices(role, true)` has it (a family picked for another role with "Show all" on, or another AddOn's `lsm:` font), the page appends that entry as it is: enabled, in its group and its real font. It is in use, so it is never shown as unavailable.
- When it is in neither list (a disabled or unknown family, an `lsm:` name no AddOn registers), the page appends `{ value = current, label = ns.Fonts.Label(current), font = <current, or Style.FontValue(current) for an lsm: value>, disabled = true, group = L["Not available"] }`, so the trigger names it and, through the font check, shows "(not loaded)".
- `onValueChange`: `choose(info, details.value)` (today's `Style.Set` and refresh).
- `refresh`: `SetOptions`, `SetValue(Style.Get(key))`, `SetDisabled(not on)`. The "Show all" Switch stays and refreshes.
- Gone: the previous and next IconButtons and the value Text.

### 7.3 The font list's status

`fillFamily` uses `VCL.Fonts.Status(family.key)`; `fillOther` checks its path with `VCL.Fonts.Validate(path)` (nil path: its own case). The sample area shows the sample and numbers line only for `"ok"` (and for another AddOn's font that validates). Otherwise it shows two lines instead, starting at x 232:

| Case | Line 1 (Text, `base`, tone `default`) | Line 2 (Text, `base`, tone `muted`) |
| --- | --- | --- |
| `"unknown"` | "Not loaded yet: quit and restart the game" | "The game finds new font files only when it starts." |
| `"refused"` | "The game could not read this font file" | "The file is there, but the game would not load it as a font." |
| `"disabled"` | "Turned off" | "Turn it on to preview it." |
| `"unusable"` | "Not available in your game language" | "Its letters do not cover your game language." |
| Another AddOn's font with no path | "No font file" | "Its AddOn gave this font a name but no file." |

Both lines are 372 wide, one line each, at y -12 and y -30 in the 56-tall row. The tone is `default`, not `destructive` (window spec section 2: the destructive tone is not contrast-checked). The `"unknown"` text asks for a full restart because it always works; probe F2 may later show `/reload` is enough, and then the text changes.

### 7.4 Specs (`tests/VaultUI/pages/fonts_spec.lua`, `tests/VaultUI/fonts_spec.lua`)

The four Selects with the right options, groups and fonts; a pick sets the setting; the appended "Not available" option for a disabled current family; `Choices` carries `font` and `groupKey`; each status row's two lines; "Could not load" appears nowhere.

## 8. Escape in the window (`Core/WindowKeys.lua`)

In `OnKeyDown`, after step 2 (restricted) and before step 3 (`GameWantsEscape`), add:

- When `VCL.IsPopupOpen` exists and returns true: `self:SetPropagateKeyboardInput(false)`; when it still reads true, `EnableKeyboard(false)` and return (the game gets the key). Otherwise `VCL.ClosePopups()`, and one frame later, when the frame is shown and `VCL.IsRestricted()` is false, `SetPropagateKeyboardInput(true)`. The window stays open.

Spec (`tests/VaultUI/windowkeys_spec.lua`): with a Select open, Escape closes the list and not the window; a second Escape closes the window; while restricted nothing changes.

## 9. The Components page (`Pages/Components.lua`)

A new section "Select", after "Tabs":

1. Size `md`, 200 wide, options "First", "Second", "Third", a disabled "Unavailable"; value "first".
2. Grouped: groups "Fruit" ("Apple", "Pear") and "Vegetables" ("Leek", "Kale"), no value (shows the placeholder "Choose").
3. Size `sm`; and a disabled Select.
4. Fonts: "Game default" (`font = "game"`), every family from `VCL.Fonts.Families()` that is enabled (`font = family.key`), and one with `font = "vcl-gallery-missing"`, label "Missing font", to show the note.
5. `forceStates = { hover = true }` and `{ open = true }` (the trigger only).

The interactive ones join `page.state.examples` ("Disable all"). Their callbacks write `"Select: value = %s"` to the event line. Extend `tests/VaultUI/pages/components_spec.lua`.

## 10. Proposal for the owner: the title bar's accent arrows

- **Status:** accepted by the owner on 2026-12-19 and recorded in [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md); built by web-look unit W8 ([web-look.md](web-look.md) section 5.10), not by unit P4. The arrows and `Kit.StepFamily` are gone; the swatch is `Kit.SwatchButton`, 20 x 20, with the tooltip "Change colors", and a left-click opens Appearance.

The title bar (window spec section 3.3) still has "Previous accent", a 16 x 16 swatch and "Next accent". ADR-0054 does not change them. Proposed default, for the owner to accept or refuse: remove both arrows and make the swatch a 20 x 20 button with the tooltip "Change colors" that opens the Appearance page (`ns.Window.ShowPage("appearance")`). If the owner accepts, record it in a short ADR and build it with unit P4.

## 11. Locale keys (VaultUI, enUS)

Add:

```text
#rrggbb
Custom %s
Choose a font
(not loaded)
Not available
Not loaded yet: quit and restart the game
The game finds new font files only when it starts.
The game could not read this font file
The file is there, but the game would not load it as a font.
Turned off
Turn it on to preview it.
Not available in your game language
Its letters do not cover your game language.
No font file
Its AddOn gave this font a name but no file.
Select
Choose
Fruit
Apple
Pear
Vegetables
Leek
Kale
Missing font
Select: value = %s
```

Remove when no longer used: `Previous color`, `Next color`, `Buttons use %s`, `Backgrounds use %s`, `family or #hex`, `Previous font`, `Next font`, `Could not load`. Update window spec section 8 to match.

## 12. Build units

| Unit | AddOn | Does | Needs |
| --- | --- | --- | --- |
| P1 | VaultComponentsLib | Sections 2, 3 and 4: Popup, Select, recipes, `Fonts.Status`, contract 0.8 files, `.toc`, specs, README and `CLAUDE.md` component tables | none |
| P2 | VaultUI | Sections 5 and 6: `Kit.SwatchPicker`, the Appearance page, specs | none |
| P3 | VaultUI | Section 7: the Fonts page and module, specs | P1 |
| P4 | VaultUI | Sections 8 and 9: WindowKeys, the Components page, specs; section 10 only if the owner accepts it | P1 |
| P5 | docs | Section 13's checklist into `docs/agents/in-game-smoke.md`; window spec sections 4.1 and 8, media spec section 5.2 and PLAN.md point here; the work log | P1 to P4 |

Each unit runs `bun run check` before it reports. Stub additions (tell the lead): a way to fire `GLOBAL_MOUSE_DOWN` and to set `IsMouseOver` per frame, if the harness lacks them; `SetFont` returning false for a path the stubs mark unknown.

## 13. In-game checklist (draft for `docs/agents/in-game-smoke.md`)

| # | Do | Expect | Window page |
| --- | --- | --- | --- |
| 1 | `/vui`, open Fonts, click the Body dropdown | A list below it in the window's colors; every font name drawn in its own font; a check by the current one | Fonts |
| 2 | Pick another font | The list closes; every VaultUI text changes at once | Fonts |
| 3 | Open it again and click the game world | The list closes (probe S2) | Fonts |
| 4 | Open it again and press Escape | The list closes and the window stays; Escape again closes the window (probe S1) | Fonts |
| 5 | Scroll so a dropdown sits low in the window, open it | The list opens above, not cut by the page edge (probe S3) | Fonts |
| 6 | In combat (training dummy), open a dropdown, click outside | It opens and closes; no error in Lightning Bug | Fonts |
| 7 | Read the font list | No "Could not load"; any font not loaded says why in two lines | Fonts |
| 8 | Open Appearance, click several swatches in the Accent grid | Buttons below change at once; the outline and the name follow; tooltips name each family | Appearance |
| 9 | Type `#ff8800` in the Accent field, press Enter | "Custom #..." under Accent; no outline; Reset returns to Amber | Appearance |
| 10 | Open a dropdown on the Fonts page, then type `/vui mode light` and `/vui mode dark` in chat (a click on the theme bar is a click outside and closes the list first) | The list repaints in the new mode and keeps each font | Fonts |
| 11 | `/run local f=UIParent:CreateFontString() print(pcall(f.SetFont,f,"Interface\\AddOns\\nope.ttf",12,""))` | Prints whether an unknown file raises or returns false (probe S4) | none |

## 14. Where the build differs

Recorded after units P1 to P4 were built (2026-12-19). The sections above already say what was built; this list keeps the original numbers so a reader can see what changed.

- Section 2.5's paddings were written as 12 [8] for the trigger, 8 for rows and 4 for the popup inset, with the row label at x 28. The recipe's space tokens `3`, `2` and `1` resolve to 9, 6 and 3 UI units (12 units per rem), so the label starts at x 26. The recipe was kept; the numbers were corrected.
- Separators are a line Select paints from its own pool, not a VCL `Separator`.
- The row pools live in `Components/Select.lua`, not in `Core/Popup.lua`.
- The `IsPopupOpen` and `ClosePopups` specs are in `select_spec.lua`, not `core_spec.lua`.
- `SetDisabled(true)` called by code on an open Select fires `onOpenChange` with reason `"disabled"` (sections 2.3 and 2.7).
- The shared popup takes the mouse wheel (`EnableMouseWheel(true)` with an `OnMouseWheel` script that does nothing), so the wheel over a short list never scrolls the page behind it and leaves the list detached from its trigger. A list that scrolls still takes the wheel first through its own ScrollArea.
- The font list's status rows explain themselves with a second, muted line (section 7.3). ADR-0054 says "a tooltip"; the second line replaced it, and there is no tooltip. The owner kept the second line (2026-12-19, [ADR-0058](../decisions/ADR-0058-font-status-rows-explain-with-a-second-line-not-a-tooltip.md)).
- The Fonts page keeps a current value that the role's own list leaves out but the full list has (a family picked for another role with "Show all" on, or another AddOn's font) as an enabled option in its group and its real font. Only a value in neither list is the disabled "Not available" option; for an `lsm:` value its font comes from `Style.FontValue`.
- Section 10's proposal was accepted (2026-12-19, [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md)) and built by web-look unit W8, not by P4: the title bar's arrows and `Kit.StepFamily` are gone, and the swatch is a `Kit.SwatchButton` that opens Appearance.
- Section 2.6's Base recipes were replaced by the web look ([ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md), [web-look.md](web-look.md) section 5.7): the trigger has Input's field look (a 1.5-unit `$input` frame over `$field`, radius `lg`, no hover change; open shows the `$ring` frame and the `field-ring` texture); the popup is `$popover` with a `thin` `$popover-ring` frame and the `surface` shadow; rows are rounded `md` and use `sans`, and still hover in the purple `$accent`, with the check in `$accent-foreground` on hover. The trigger's text and chevron sit the frame width further in, and separators are measured with `Paint.FrameWidth`. Select's behaviour, props and section 2.5's layout are unchanged.
