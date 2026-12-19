# shadcn/ui on Base UI as a model for VaultComponentsLib

Research note for the VaultUI project. Date: 2026-12-17. Status: complete first pass.

Question answered: what VaultComponentsLib should take from shadcn/ui (Base UI flavour) and Base UI, how each idea maps to WoW: Forever, and which parts are not doable.

## Summary

- **The model transfers well; the delivery does not.** Base UI's split (headless behaviour in parts, looks applied from outside) maps cleanly onto WoW frames plus a style resolver. Of 37 Base UI primitives and 66 shadcn components, almost all are doable in WoW; the misses are web-only (OTP input, native select, RTL, CSP, file attachments) (§2).
- **Styling ideas carry over as Lua tables.** `data-slot` becomes named parts, Base UI's presence attributes (`data-open`, `data-checked`, `data-side`...) become state flags, cva becomes recipe tables with the same key names, CSS variables become tokens. The big difference: no cascade and no re-render, so the library must re-apply styles itself (§3 to §5).
- **Behaviour is where WoW pushes back.** Keyboard focus exists only for EditBoxes; arrow-key navigation and typeahead need raw key capture that cannot be safely toggled in combat; screen readers and ARIA have no equivalent. Portals (reparent, or a parentless frame as Blizzard uses, plus strata), dismissal (Escape, outside press) and collision-aware positioning are all doable, and Blizzard's own `Blizzard_Menu` already does them (§8, §9; portal detail corrected in verification).
- **Copy Base UI's state API verbatim**: `value` / `defaultValue` / `onValueChange(value, details)` with `details.reason` and `details:Cancel()`. Blizzard menus already use the controlled pattern. Secret values must only be passed through, never compared (§7).
- **The "action prop" should be a function, never a Lua string.** Strings lose closures, fail late, hide from tooling and are unsafe when shared. Game actions (casting, using items) cannot be done from Lua at all and must use secure action attributes, which already encode "trigger in the prop" (`shift-type1`). For saved or shared actions use a named-action registry; for power-user snippets, an opt-in WeakAuras-style `loadstring` + `setfenv` sandbox (§11).

## How claims are labelled

Every load-bearing claim carries a tag saying how it is known:

| Tag | Meaning |
|---|---|
| `[docs]` | Official shadcn/ui or Base UI documentation, read on 2026-12-17 (URLs in [Sources](#sources)). |
| `[reg]` | shadcn/ui's own registry source for the Base UI flavour (`https://ui.shadcn.com/r/styles/base-nova/<name>.json`), read on 2026-12-17. |
| `[api]` | Blizzard's API documentation for the Forever client, read with `luajit tools/api.lua <name>` in the DaylightUI checkout, or the files in `tests/blizzard/api/`. |
| `[src]` | Blizzard UI source for Forever (`Gethe/wow-ui-source`, branch `forever`), file path given. |
| `[src: WeakAuras]` | WeakAuras' own source on GitHub (`WeakAuras/AuraEnvironment.lua`, GPL-2.0), read and summarised, not copied. |
| `[wiki]` | Community source: warcraft.wiki.gg (URL given). |
| `[mem]` | Unverified, from memory. Treat as a lead to check, not a fact. |

Nothing in this note copies third-party code. Code blocks are illustrations written for this note.

## 1. What shadcn/ui and Base UI are

### 1.1 Two layers

| Layer | What it is | Licence |
|---|---|---|
| **Base UI** (`@base-ui/react`) | Unstyled ("headless") React components: behaviour, state, keyboard handling, focus, accessibility attributes, positioning. Ships no CSS. Made by people from Radix, Material UI and Floating UI. `[docs]` | MIT (GitHub licence API) |
| **shadcn/ui** | Styled components built on a headless library, styled with Tailwind CSS classes and semantic CSS variables, delivered by copying the source into your project with a CLI. `[docs]` | MIT (GitHub licence API) |

The split is the most useful idea to take: **behaviour lives in one layer, looks in another**. VaultComponentsLib maps to Base UI plus the shadcn component shapes; VaultUI's styling maps to a shadcn theme. The owner's earlier StandardUI draft (`~/Developer/Game Mods/StandardUI/docs/SPEC.md`, the owner's own work) already makes this split ("The library owns ... / A style owns ...", §3) and its table in §1.1 maps shadcn ideas to WoW ideas. This note goes deeper on the Base UI side (behaviour, state, keyboard, positioning), which the StandardUI draft only touches.

### 1.2 Where shadcn/ui stands at the end of 2026

These changed recently and matter when reading older tutorials:

- **Base UI is now shadcn's default primitive library** (changelog "July 2026 - Base UI as the Default", 2026-07-02). Radix is still supported; a React Aria base was added on 2026-07-17. `[docs]`
- shadcn rebuilt every component for Base UI and kept the same public component names, so `Dialog`, `DialogTrigger`, `DialogContent` look the same whichever primitive library sits under them (changelog "January 2026 - Base UI Documentation"). `[docs]`
- The Radix prop `asChild` became Base UI's `render` prop (changelog 2026-07-02). `[docs]`
- Every component carries a `data-slot` attribute (introduced with the Tailwind v4 update). `[docs]`
- `cn` (the class-merge helper) is now its own npm package instead of a local `clsx` + `tailwind-merge` helper (changelog "September 2026 - cn"). `[docs]`
- Base UI is at 1.x; shadcn's July 2026 changelog cites 1.6.0. `[docs]`

### 1.3 Web concept to WoW concept, at a glance

| Web (React, DOM, CSS) | WoW (Lua 5.1, FrameXML) | Note |
|---|---|---|
| DOM element | Frame or Region (Texture, FontString) | Frames are objects you create with `CreateFrame` and keep. |
| Component | A Lua "class" built from a mixin plus a frame, optionally an XML template | Blizzard's own term for frame kinds is **widget type** (Frame, Button, EditBox...). |
| Props | A Lua table of options passed to a constructor or `SetProps` | Lua has no JSX; a table literal plays the role. |
| Re-render | You call methods yourself (`SetText`, `SetVertexColor`, `SetPoint`) | No virtual DOM. Every change is an explicit call. |
| CSS class / selector | None | No cascade, no selectors. Looks are applied by Lua code. |
| CSS variable | A field in a Lua table (a token) | Changing it does nothing until code re-applies it. |
| `data-*` attribute | A boolean field on the widget (a state flag) | Nothing reads it unless your code does. |
| `addEventListener` / `onClick` | Script handlers: `frame:SetScript("OnClick", fn)` or `frame:HookScript(...)` | Game events (`RegisterEvent("PLAYER_REGEN_DISABLED")`) are a separate system. |
| Portal to `document.body` | Reparent to `UIParent` (or a layer frame) and set a frame strata | See §8.5. |
| `z-index` | Frame strata (9 bands) plus frame level (0 to 10000) | `[wiki]` Frame Strata. |
| Garbage-collected nodes | Frames are never destroyed | "Frames cannot be deleted or garbage collected" `[wiki]` API_CreateFrame. Pool and reuse them. |

The last row changes how a component library must work: a popup that is "unmounted" on the web must be **hidden and returned to a pool** in WoW, because a destroyed frame does not exist.

## 2. Component catalog

### 2.1 Base UI primitives (37 components, 4 utilities)

Source: `https://base-ui.com/llms.txt` and each component's `.md` page `[docs]`. "Parts" lists the main anatomy; see §3 for what the parts do. "WoW native" names what the Forever client already ships. Verdicts: **doable**, **partly** (core works, some behaviour does not transfer), **risky**, **not doable**, **skip** (no use in WoW).

| Base UI component | Main parts | WoW native equivalent | Verdict |
|---|---|---|---|
| Accordion | Root, Item, Header, Trigger, Panel | None as a primitive; collapsible headers are hand-built in Blizzard panels | **doable**: Button header plus content frame, height animated with an AnimationGroup or OnUpdate |
| Alert Dialog | Root, Trigger, Portal, Backdrop, Popup, Title, Description, Close | `StaticPopup` system (`Blizzard_StaticPopup/StaticPopup.lua`) `[src]` | **doable** as our own frame. Reusing Blizzard's StaticPopup from addon code is a known taint source `[mem]`; build our own. |
| Autocomplete | Root, Input, Portal, Positioner, Popup, List, Item, Empty | EditBox plus a list; Blizzard has name autocomplete for chat `[mem]` | **doable** |
| Avatar | Root, Image, Fallback | `SetPortraitTexture` on a Texture, class icons, MaskTexture for circles `[mem]` | **doable** |
| Button | single part | `Button` widget type; `UIPanelButtonTemplate` (`Blizzard_SharedXML/Shared/Button/UIPanelButtonTemplates.xml`) `[src]`; secure variant `SecureActionButtonTemplate` | **doable** (secure buttons: see §11) |
| Checkbox | Root, Indicator | `CheckButton` widget type; `Shared/Button/CheckButtonTemplates.xml` `[src]` | **doable** |
| Checkbox Group | Root (shared value, "parent" checkbox for select-all) | None | **doable** |
| Collapsible | Root, Trigger, Panel | None | **doable** |
| Combobox | Root, Input, Trigger, Clear, Chips, Portal, Positioner, Popup, List, Item, ItemIndicator, Group, Empty | EditBox plus Menu or ScrollBox | **doable**, sizeable work |
| Context Menu | Root, Trigger (the right-click area), then Menu parts | `MenuUtil.CreateContextMenu(owner, generator)` in `Blizzard_Menu` `[src]` | **doable**; decide wrap-or-build (§9) |
| Dialog | Root, Trigger, Portal, Backdrop, Popup, Title, Description, Close, Viewport | Window templates `ButtonFrameTemplate`, `PortraitFrameTemplate` (`Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml`) `[src]` | **doable** |
| Drawer | Dialog parts plus swipe-to-dismiss | None | **doable** as a slide-in panel; touch swipe is irrelevant on PC, mouse drag-to-dismiss is possible |
| Field | Root, Label, Control, Description, Error, Validity | None | **doable** |
| Fieldset | Root, Legend | None | **doable** |
| Form | Root with consolidated errors and submit | None (no forms, nothing is "submitted" to a server) | **partly**: validation plus an Apply/Revert pattern transfers; submission does not |
| Input | single part | `EditBox` widget type; `InputBoxTemplate` (`Shared/InputBox/InputBoxTemplates.xml`) `[src]` | **doable** |
| Menu | Root, Trigger, Portal, Backdrop, Positioner, Popup, Arrow, Item, LinkItem, CheckboxItem, RadioGroup/RadioItem, SubmenuRoot/SubmenuTrigger, Group, GroupLabel, Separator, plus filtering parts | `Blizzard_Menu` with the `DropdownButton` intrinsic `[src]` | **doable** |
| Menubar | Root containing Menus | Micro menu bar is the closest visual cousin | **doable** visually; arrow-key roving is **partly** (§8) |
| Meter | Root, Track, Indicator, Label, Value | `StatusBar` widget type | **doable**; `StatusBar:SetValue` takes secret values `[api]` |
| Navigation Menu | Root, List, Item, Trigger, Content, Link, Portal, Positioner, Popup, Viewport | None; WoW has no pages or URLs | **partly**: the flyout-panel pattern transfers, link semantics do not |
| Number Field | Root, Group, Input, Increment, Decrement, ScrubArea | `NumericInputSpinnerTemplate`, `NumericInputBoxTemplate` `[src]`; `EditBox:SetNumeric` `[mem]` | **doable**; scrub area via cursor deltas from `GetCursorPosition` `[api]` |
| OTP Field | Root, Input per digit | None | **skip**: no one-time codes in addon UI |
| Popover | Root, Trigger, Portal, Backdrop, Positioner, Popup, Arrow, Viewport, Title, Description, Close | None as a primitive | **doable** |
| Preview Card | Root, Trigger, Portal, Positioner, Popup, Arrow | Hyperlink hover (`OnHyperlinkEnter`) with `GameTooltip:SetHyperlink` `[mem]` | **doable** |
| Progress | Root, Track, Indicator, Label, Value | `StatusBar` | **doable**, secret-value safe if values are only passed through |
| Radio Group | RadioGroup, Radio.Root, Radio.Indicator | `CheckButton` with radio art | **doable** |
| Scroll Area | Root, Viewport, Content, Scrollbar, Thumb, Corner | `ScrollFrame` widget type; modern `ScrollBox` + `MinimalScrollBar` (`Blizzard_SharedXML/Shared/Scroll/`) `[src]` | **doable**; build on ScrollBox for long lists |
| Select | Root, Label, Trigger, Value, Icon, Portal, Positioner, Popup, List, Item, ItemText, ItemIndicator, Group, ScrollUp/DownArrow | `DropdownButton` + `WowStyle1DropdownTemplate` `[src]` | **doable**; Base UI's "align selected item with trigger" mode is possible with manual math |
| Separator | single part | A Texture | **doable** |
| Slider | Root, Control, Track, Indicator, Thumb, Value | `Slider` widget type; `MinimalSliderWithSteppersTemplate` (`Shared/Slider/MinimalSlider.xml`) `[src]` | **doable**; note `Slider:SetValue` refuses secret values `[api]` |
| Switch | Root, Thumb | None | **doable** (CheckButton plus textures) |
| Tabs | Root, List, Tab, Indicator, Panel | `TabSystemTemplate` (`Blizzard_SharedXML/Shared/TabSystem/`) `[src]` | **doable** |
| Toast | Provider, Viewport, Root, Title, Description, Action, Close; a manager with add/close/update/promise | `AlertFrame` system (`Blizzard_FrameXML/Mainline/AlertFrameSystems.lua`) `[src]`, `UIErrorsFrame`, `RaidWarningFrame` `[mem]` | **doable** as our own toaster |
| Toggle | single part (pressed state) | None | **doable** |
| Toggle Group | Root containing Toggles | None | **doable** |
| Toolbar | Root, Button, Link, Input, Group, Separator | Rows of buttons | **doable** visually; roving focus **partly** (§8) |
| Tooltip | Provider, Root, Trigger, Portal, Positioner, Popup, Arrow | `GameTooltip` (`Blizzard_GameTooltip/Mainline/GameTooltip.lua`) `[src]` | **doable**; game data (items, spells, units) should go through a GameTooltip-type frame, plain text can use our own popup |
| *Utility:* CSP Provider | | Nothing like CSP | **skip** |
| *Utility:* Direction Provider (RTL) | | WoW clients ship no right-to-left locale `[mem]` | **skip** |
| *Utility:* `mergeProps` | | A Lua table-merge helper | **doable**; rules in §6 |
| *Utility:* `useRender` | | A per-part `render` hook function | **doable**; see §6 |

### 2.2 shadcn/ui components, Base UI flavour (66)

Source: `https://ui.shadcn.com/docs/components.md` (66 entries on 2026-12-17) `[docs]`; "Built on" read from each item's registry source `[reg]`. Several 2026 additions (Attachment, Bubble, Marker, Message, Message Scroller, Questionnaire, Trace, Code Block) are chat/AI-assistant components.

| shadcn component | Built on | WoW equivalent / use | Verdict |
|---|---|---|---|
| Accordion | Base UI Accordion | Collapsible settings sections | **doable** |
| Alert | plain markup + variants | Inline callout in a panel | **doable** |
| Alert Dialog | Base UI AlertDialog + Button | Confirm dialogs ("Delete profile?") | **doable** |
| Aspect Ratio | plain markup | Fixed-ratio boxes for art; manual `SetSize` math | **doable** |
| Attachment | `useRender`, Button | File attachments | **skip** (no files in WoW) |
| Avatar | Base UI Avatar | Unit portraits, class icons | **doable** |
| Badge | `useRender` + variants | Counters on bag slots, "New" tags | **doable** |
| Breadcrumb | `useRender` | Settings path ("VaultUI > Unit frames > Player") | **doable** |
| Bubble | `useRender` | Chat bubbles (Blizzard's chat bubbles are restricted in instances `[mem]`) | **partly** for our own chat UI |
| Button | Base UI Button + cva | Everywhere | **doable** |
| Button Group | `useRender` + Separator | Segmented buttons | **doable** |
| Calendar | react-day-picker, date-fns | Blizzard Calendar exists (`Blizzard_Calendar`) `[src]`; date math via `C_DateAndTime` `[mem]` | **doable**, low priority |
| Card | plain markup | Panels; the StandardUI draft's reference component | **doable** |
| Carousel | Embla | Paged panels (talent loadouts, transmog sets) | **doable** with Translation animations |
| Chart | Recharts | Performance graphs for the error catcher's metrics | **partly**: lines and bars need Texture/`Line` regions; no SVG |
| Checkbox | Base UI Checkbox | Settings | **doable** |
| Code Block | highlighting hook | Showing Lua errors and stack traces in the error catcher | **doable** (colour codes in FontStrings) |
| Collapsible | Base UI Collapsible | Sections | **doable** |
| Combobox | Base UI Combobox + Input Group | Searchable pickers (fonts, textures, spells) | **doable** |
| Command | cmdk + Dialog | A command palette for VaultUI (`/vault` + fuzzy search) | **doable**; a good "never seen in WoW" feature |
| Context Menu | Base UI ContextMenu | Right-click menus | **doable** |
| Data Table | TanStack Table + Table (a guide, not a component) | Sortable lists (error list, AddOn list) on ScrollBox | **doable** |
| Date Picker | Popover + Calendar (a composition) | Rare | **skip** for now |
| Dialog | Base UI Dialog | Windows | **doable** |
| Direction | Base UI DirectionProvider | RTL | **skip** |
| Drawer | Base UI Drawer | Edge panels | **doable** |
| Dropdown Menu | Base UI Menu | Menus | **doable** |
| Empty | plain markup | "No errors caught" states | **doable** |
| Field | Label + Separator | Settings rows | **doable** |
| Hover Card | Base UI PreviewCard | Link previews | **doable** |
| Input | Base UI Input | EditBox | **doable** |
| Input Group | Button, Input, Textarea | Search box with icon and clear button (`SearchBoxTemplate` exists `[src]`) | **doable** |
| Input OTP | input-otp | None | **skip** |
| Item | `useRender` + Separator | List rows | **doable** |
| Kbd | plain markup | Key-binding chips ("Shift+F") | **doable** |
| Label | plain markup | FontString | **doable** |
| Marker | `useRender` | Chat status lines | **partly** |
| Menubar | Base UI Menu + Menubar | Top bar of the VaultUI options | **doable** |
| Message | plain markup | Chat-style messages | **partly** |
| Message Scroller | `@shadcn/react` | Chat log scrolling; WoW has `ScrollingMessageFrame` `[mem]` | **partly** |
| Native Select | plain `<select>` | None (no native OS controls in WoW) | **skip**; use Select |
| Navigation Menu | Base UI NavigationMenu | Options hub flyouts | **partly** |
| Pagination | Button | Paged lists | **doable** |
| Popover | Base UI Popover | Popovers | **doable** |
| Progress | Base UI Progress | Bars | **doable** |
| Questionnaire | `@shadcn/react` | First-run setup wizard | **doable** as a step wizard |
| Radio Group | Base UI Radio + RadioGroup | Settings | **doable** |
| Resizable | react-resizable-panels | Split panes; `StartSizing`, `SetResizable` exist `[api]` | **doable** |
| Scroll Area | Base UI ScrollArea | Scroll | **doable** |
| Select | Base UI Select | Dropdowns | **doable** |
| Separator | Base UI Separator | Dividers | **doable** |
| Sheet | Base UI Dialog + Button | Side panels | **doable** |
| Sidebar | `useRender` + Sheet, Tooltip, Skeleton... | Options navigation | **doable** |
| Skeleton | plain markup + pulse | Loading placeholders while item data loads (`Item:ContinueOnItemLoad` `[mem]`) | **doable** |
| Slider | Base UI Slider | Settings | **doable** |
| Spinner | plain markup + spin | `Blizzard_SharedXML/Spinner.xml` exists `[src]` | **doable** |
| Switch | Base UI Switch | Settings | **doable** |
| Table | plain `<table>` | Grid layout on ScrollBox | **doable** |
| Tabs | Base UI Tabs | Tabs | **doable** |
| Textarea | plain `<textarea>` | Multi-line EditBox (`SetMultiLine`) `[mem]` | **doable** |
| Toast | Base UI Toast | Notifications; the error catcher's "new error" toast | **doable** |
| Toggle | Base UI Toggle | Toolbar toggles | **doable** |
| Toggle Group | Base UI Toggle + ToggleGroup | Segmented options | **doable** |
| Tooltip | Base UI Tooltip | Tooltips | **doable** |
| Trace | Collapsible | Step-by-step logs | **doable**; useful for Divide and Conquer mode |
| Typography | styles only | Font tokens | **doable** |

Older shadcn indexes also list **Sonner** (a third-party toast library); the registry item still exists `[reg]`, but the Base UI flavour now has its own Toast `[docs]`.

### 2.3 What WoW needs that shadcn does not have

The brief asks for "every component found in the standard Blizzard interface". shadcn has no equivalents for these, so VaultComponentsLib needs its own designs. Each is listed with the Blizzard system it relates to; the full inventory is in [06-blizzard-ui-component-inventory.md](06-blizzard-ui-component-inventory.md).

| Component | Blizzard system | Caveat |
|---|---|---|
| Window (movable, resizable, closable, Escape-closable) | `ButtonFrameTemplate`, `UISpecialFrames` `[src]` | Movement of protected frames is blocked in combat (`StartMoving` is protected) `[api]` |
| Action button | `SecureActionButtonTemplate` (`Blizzard_FrameXML/SecureTemplates.lua`) `[src]` | Secure; attributes only out of combat (§11) |
| Item slot / item button | Item button templates `[mem]` | Item data loads asynchronously |
| Cooldown swipe | `Cooldown` widget type `[api]` | Midnight-era secret cooldown data |
| Colour picker | `ColorPickerFrame` (`Blizzard_ColorPickerFrame`) `[src]`; `ColorSwatch` (`Blizzard_SharedXMLBase/ColorSwatch.xml`) `[src]` | shadcn has no colour picker; VaultUI needs one |
| Money and currency display | Money frame templates `[mem]` | |
| Unit health/power bar | `StatusBar` | Values are secret in combat; pass through only |
| Glow / proc highlight | Action button overlay glow `[mem]` | |
| Model / 3D preview | `ModelScene`, `PlayerModel` `[api]` | |
| Minimap button | Community LibDBIcon pattern `[mem]` | |

## 3. Anatomy: parts, slots and data attributes

### 3.1 Base UI's part model

Base UI splits every component into named **parts**, each rendering one element. The floating components (Popover, Menu, Select, Tooltip, Preview Card, Navigation Menu) share one skeleton `[docs]`:

| Part | Renders | Job | WoW equivalent | Verdict |
|---|---|---|---|---|
| `Root` | nothing | Holds state (`open`, `value`) and context for the other parts | A Lua controller table (no frame) | **doable** |
| `Trigger` | `<button>` | Opens/closes; gets `data-popup-open`, `data-pressed` | A `Button`; Blizzard Menu calls this the **owner region** `[src]` | **doable** |
| `Portal` | moves children to `<body>` | Escapes parent clipping and stacking | Reparent the popup to `UIParent` or a library layer frame and set a strata | **doable** (§8.5) |
| `Backdrop` | `<div>` | Full-screen scrim behind modal popups | A full-screen `Frame` with `EnableMouse(true)` | **partly**: blocks clicks to the 3D world too; risky in combat (§8.7) |
| `Positioner` | `<div>` | Places the popup against the anchor; handles collisions; outputs `data-side`, `data-align` and CSS variables such as `--available-height`, `--anchor-width`, `--transform-origin` | An invisible frame positioned with `SetPoint` relative to the trigger, after screen-bound math | **doable** (§8.6) |
| `Popup` | `<div>` | The visible surface; focus target; `data-open`/`data-closed`, `data-starting-style`/`data-ending-style` for animation | The styled frame (background, border, shadow) | **doable** |
| `Arrow` | `<div>` | Pointer to the anchor; `data-side`, `data-uncentered` | A Texture, rotated or swapped per side | **doable** |
| `Viewport` | `<div>` | Clips and animates content changes when one popup serves several triggers | A child frame with `SetClipsChildren(true)` `[api]` | **doable** |
| `Title`, `Description` | `<h2>`, `<p>` | Accessible name and description | FontStrings (no accessibility tree, §8.1) | **doable** visually |
| `Close` | `<button>` | Closes | A `Button` | **doable** |

List-type parts follow the same idea: `Item`, `ItemText`, `ItemIndicator`, `Group`, `GroupLabel`, `Separator`, `CheckboxItem`, `RadioItem`, `SubmenuTrigger` (Menu and Select, `[docs]`).

How to read this as a WoW developer: a Base UI component is **several cooperating frames plus one controller table**. That is also how Blizzard builds its own menu: a generator describes the content, the menu system creates and pools the frames, and a "proxy" frame is handed back so callers can `SetPoint` it (`Blizzard_Menu/Menu.lua`) `[src]`.

### 3.2 `data-slot`: naming the parts

shadcn puts `data-slot="<component>-<part>"` on every element it renders (`data-slot="dialog-content"`, `data-slot="dropdown-menu-item"`) `[reg]`. Two uses:

1. **Identity**: tools, tests and agents can find a part by name.
2. **Parent-aware styling**: a part can style itself according to where it sits. The Base UI Button uses Tailwind variants that react to being inside a `data-slot="button-group"`, or to containing an icon marked `data-icon="inline-start"` `[reg]`.

WoW equivalent: the part's **key on the widget table**. Blizzard XML already does this with `parentKey="Title"`, which makes the child reachable as `frame.Title` `[mem]`. VaultComponentsLib should give every part a fixed, documented key (`widget.parts.title`) and a slot name used by styles. The StandardUI draft calls these **parts** and **slots** (§6, §10). Parent-aware styling has no selector engine to lean on; the resolver must be told the context (for example, a `Button` created inside a `ButtonGroup` receives `context = { group = "button-group", position = "first" }`). **Verdict: doable**, but context must be passed explicitly.

### 3.3 State attributes: `data-state` versus Base UI's presence attributes

Radix (shadcn's old default) mostly used one attribute with values: `data-state="open|closed"`, `data-state="checked|unchecked"`, `data-state="active|inactive"`. **Base UI uses separate presence attributes** instead `[docs]`:

| Attribute | Meaning | Found on |
|---|---|---|
| `data-open` / `data-closed` | Popup open or closed | Positioner, Popup, Backdrop, Arrow, Collapsible |
| `data-popup-open` | This trigger's popup is open | Triggers, SubmenuTrigger |
| `data-pressed` | Trigger held down | Triggers |
| `data-checked` / `data-unchecked` / `data-indeterminate` | Check state | Checkbox, Radio, Switch, menu items |
| `data-highlighted` | Keyboard or pointer highlight in a list | Menu and Select items |
| `data-active` | Selected tab | Tabs.Tab |
| `data-disabled`, `data-readonly`, `data-required` | Interactivity | Most controls |
| `data-valid`, `data-invalid`, `data-dirty`, `data-touched`, `data-filled`, `data-focused` | Form validity | Field-aware controls |
| `data-side`, `data-align` | Where the popup actually landed after collision handling | Positioner, Popup, Arrow |
| `data-orientation` | Horizontal or vertical | Tabs, Toolbar, Separator, Slider |
| `data-activation-direction` | Direction of the last tab change, for slide animations | Tabs |
| `data-starting-style` / `data-ending-style` | First and last frame of an enter/exit transition | Animated parts |
| `data-instant` | Skip animation (for example after a keyboard open) | Popup |
| `data-nested`, `data-nested-dialog-open` | Stacked dialogs | Dialog.Popup |

In shadcn's Base UI registry source, `data-state` is written only by two shadcn-own components, Sidebar (`expanded`/`collapsed`) and Attachment (upload status: `idle`, `uploading`, `processing`, `error`, `done`), and read by stray selectors in Navigation Menu (`hidden`/`visible`), Table (rows the caller marks `selected`) and Toggle (`on`); every Base UI primitive uses the presence attributes above (counted in the registry JSON, 2026-12-17) `[reg]` (corrected in verification: the first pass said "Sidebar and two leftovers").

**WoW equivalent: state flags.** A boolean field per state on the widget (`widget.state.open = true`) plus a way to style each state and each combination (`"checked+hover"`), which the StandardUI draft already defines (§7). Base UI adds three ideas worth copying:

1. **Output states**, not just input states: `side` and `align` after collision handling, so a style can flip the arrow texture.
2. **Transition states** (`startingStyle`, `endingStyle`) so styles can define enter/exit animations, and the component waits for the exit animation before hiding (Base UI's `onOpenChangeComplete`, `keepMounted`) `[docs]`. WoW: an `AnimationGroup` with an `OnFinished` script that then calls `Hide()` and releases the frame to its pool.
3. **Validity states** for settings forms (`invalid`, `dirty`, `touched`), so a "Revert" button knows what changed.

**Verdict: doable.** The important difference: on the web the browser re-matches CSS selectors whenever an attribute changes. In WoW nothing happens until your code reacts, so every state change must call one central `Apply` that re-resolves the style for the changed parts.

### 3.4 CSS variables exposed by parts

Base UI parts expose measured values as CSS variables, for example Positioner's `--anchor-width`, `--available-height`, `--transform-origin`, Tabs.Indicator's `--active-tab-left`/`--active-tab-width`, Dialog's `--nested-dialogs` `[docs]`. WoW equivalent: pass the same numbers in the **render context** handed to styles (`ctx.anchorWidth`, `ctx.availableHeight`). **Verdict: doable.** Caveat, Midnight-era: geometry getters such as `GetLeft`, `GetRect` and `GetWidth` "go secret when anchoring is secret" `[api]`, so measurements of frames whose size depends on secret text (a tooltip showing a secret aura name, for instance) can come back as secret values that cannot be used in math. Check with `issecretvalue` before using a measured number.

## 4. Variant model: class-variance-authority

### 4.1 How cva works

`cva(base, config)` returns a function that turns variant props into a class string `[docs]` (cva.style):

| Key | Meaning |
|---|---|
| `base` (first argument) | Classes always applied |
| `variants` | `{ axis = { option = classes } }`, for example `variant = { default = ..., outline = ... }`, `size = { sm = ..., lg = ... }` |
| `defaultVariants` | The option used when a prop is not passed |
| `compoundVariants` | A list of rules that add classes when several axes match at once; an axis can match a list of options (`intent = { "primary", "secondary" }`) |
| boolean variants | Options named `true` / `false` |
| `null` | An option that adds nothing |
| `class` / `className` | Extra classes appended by the caller |

The result goes through `cn()` (tailwind-merge) so that when two classes conflict (`px-2` then `px-4`) the later one wins `[docs]`.

shadcn's Base UI `Button` is the reference `[reg]`: axis `variant` = `default`, `outline`, `secondary`, `ghost`, `destructive`, `link`; axis `size` = `default`, `xs`, `sm`, `lg`, `icon`, `icon-xs`, `icon-sm`, `icon-lg`; `defaultVariants` = `default`/`default`; the root gets `data-slot="button"`. Its classes also style states (`hover:`, `focus-visible:`, `disabled:`, `aria-expanded:`, `aria-invalid:`) inside the variant strings.

### 4.2 WoW equivalent: recipe tables

There are no class strings in WoW. The equivalent is a **recipe**: nested Lua tables, one entry per part, merged in a fixed order. This is cva with tables instead of strings, and it removes tailwind-merge's whole problem: two tables merge key by key, so "later wins" is exact.

```lua
-- Illustration only. A recipe for a button, cva-shaped.
local ButtonRecipe = {
  base = {
    root  = { height = "control.md", radius = "md", paddingX = "sm" },
    label = { font = "body", size = "sm" },
  },
  variants = {
    variant = {
      default     = { root = { fill = "$primary" },          label = { color = "$primaryForeground" } },
      outline     = { root = { fill = "$background", border = "$border" } },
      ghost       = { root = { fill = false } },
      destructive = { root = { fill = "$destructive/10" },   label = { color = "$destructive" } },
    },
    size = {
      sm = { root = { height = "control.sm" }, label = { size = "xs" } },
      lg = { root = { height = "control.lg" } },
    },
  },
  defaultVariants = { variant = "default", size = "md" },
  compoundVariants = {
    -- outline OR ghost, at size sm: tighter padding
    { when = { variant = { "outline", "ghost" }, size = "sm" }, set = { root = { paddingX = "xs" } } },
  },
  states = {  -- WoW addition: cva has no states; Tailwind puts them in class prefixes
    hover    = { root = { fill = "$accent" } },
    pressed  = { root = { offsetY = -1 } },
    disabled = { root = { alpha = "disabled" } },
  },
}
```

| cva / shadcn | VaultComponentsLib | Verdict |
|---|---|---|
| `base` | `base` per part | **doable** |
| `variants` | `variants` per axis, per part | **doable** |
| `defaultVariants` | `defaultVariants` | **doable** |
| `compoundVariants` (array match) | `compoundVariants` with `when`/`set`, lists allowed in `when` | **doable** |
| Tailwind state prefixes (`hover:`, `data-open:`) | `states` with `+` combinations | **doable** |
| `className` override | per-instance `parts` override, subject to the style's lock policy (StandardUI §9.3) | **doable** |
| tailwind-merge conflict resolution | Plain deep merge, later wins | **doable**, simpler than the web |

Recommendation: **use cva's key names** (`variants`, `defaultVariants`, `compoundVariants`) rather than the StandardUI draft's `defaults` and `compound`. The owner already knows cva; matching names costs nothing and makes shadcn docs directly readable as a guide.

Performance note `[mem]`: building merged tables on every hover creates garbage, and WoW's Lua garbage collector runs inside the frame budget. Cache the resolved recipe per `(component, variant combination)` and only merge the small `states` layer on state changes.

## 5. Theming with CSS variables

### 5.1 shadcn's token set

shadcn uses **semantic pairs**: a surface token and a `-foreground` token for text and icons on that surface (`--primary` with `--primary-foreground`) `[docs]` (Theming page). The full default set:

| Token | Controls |
|---|---|
| `background` / `foreground` | App background, default text |
| `card` / `card-foreground` | Elevated surfaces |
| `popover` / `popover-foreground` | Floating surfaces (popover, menus) |
| `primary` / `primary-foreground` | High-emphasis actions, selection |
| `secondary` / `secondary-foreground` | Lower-emphasis filled actions |
| `muted` / `muted-foreground` | Subtle surfaces, helper text |
| `accent` / `accent-foreground` | Hover, focus and active surfaces |
| `destructive` | Destructive actions and errors (no foreground pair in the current default theme) |
| `border`, `input`, `ring` | Borders, form-control borders, focus rings |
| `chart-1` ... `chart-5` | Chart palette; a chart's config maps each data series to one of these (`color: "var(--chart-1)"`) |
| `sidebar`, `sidebar-foreground`, `sidebar-primary`(+`-foreground`), `sidebar-accent`(+`-foreground`), `sidebar-border`, `sidebar-ring` | A separate palette for the sidebar so it can contrast with the page |
| `radius` | Base corner radius; derived `radius-sm` = 0.6x, `md` = 0.8x, `lg` = 1x, `xl` = 1.4x, `2xl` = 1.8x, `3xl` = 2.2x, `4xl` = 2.6x |

Other facts `[docs]`: colours are OKLCH; dark mode overrides the same variables under a `.dark` class; new tokens are added in `:root` and `.dark` and exposed to Tailwind with `@theme inline`; base colour presets are Neutral, Stone, Zinc, Mauve, Olive, Mist, Taupe; opacity modifiers like `bg-primary/80` and `color-mix()` derive hover shades from tokens `[reg]`.

### 5.2 WoW equivalents and verdicts

| shadcn theming idea | WoW equivalent | Verdict |
|---|---|---|
| CSS variables | A token table owned by the active style (`tokens.primary`) | **doable** |
| Semantic surface/foreground pairs | Same pairs in Lua (`primary`, `primaryForeground`) | **doable** |
| OKLCH colours | WoW takes RGBA as 0 to 1 floats (`SetVertexColor`, `SetTextColor`, `CreateColor`) `[mem]`. Store tokens as hex or OKLCH, convert once at load (the maths is a few lines) | **doable** |
| `bg-primary/80` | Alpha multiply at resolve time (`"$primary/80"`, as in StandardUI §5.2) | **doable** |
| `color-mix()` hover shades | Lua colour interpolation at resolve time | **doable** |
| `.dark` class | Token **modes** (StandardUI §5.4). WoW's UI is dark by convention; a light mode has little value in game | **doable**, low value |
| Changing a variable restyles the page instantly | No cascade: the library must keep a registry of live widgets (a weak-keyed table) and re-apply them; spread a full restyle over a few frames to avoid a hitch | **doable** |
| `radius` scale | No border-radius in WoW. Rounded corners need corner textures, nine-slice art or masks (StandardUI §4.1) | **partly**: the scale transfers; drawing arbitrary radii crisply at every UI scale needs art and pixel snapping |
| `chart-1..5` | A series palette for the error catcher's performance charts | **doable** |
| `sidebar-*` palette | A "navigation" palette for the VaultUI options window | **doable** |
| Fonts as tokens | Font families with locale coverage (StandardUI §5.3) | **doable** |
| (no web equivalent) | **Game tokens**: class colours from `C_ClassColor.GetClassColor` `[api]`, item quality colours from `C_Item.GetItemQualityColor` `[api]` | **doable**; read at load so a style may override them |

Tailwind itself is out of scope for this note ([07-tailwind-design-tokens.md](07-tailwind-design-tokens.md) covers it), but one Tailwind idea is directly useful here: **scales**. Props should take scale keys (`radius = "lg"`, `space = "md"`), never raw pixels, so that a style decides what "large" means. The StandardUI draft already does this (§5.3, §9.3).

## 6. Composition: Base UI's `render` prop versus Radix `asChild`

### 6.1 The two web patterns

**Radix `asChild`** `[docs]` (radix-ui.com composition guide): the part renders no element of its own. It clones its single child and passes its props and handlers to it, so `<Tooltip.Trigger asChild><a href=...></a></Tooltip.Trigger>` makes the link the trigger. Custom child components must forward refs and spread all props. `asChild` can nest.

**Base UI `render`** `[docs]` (Composition handbook): the part takes `render={<MyButton />}` (an element) or `render={(props, state) => <span {...props}>...</span>}` (a function). When given an element, the part's props and the element's props are merged onto one element:

| Merged item | Rule |
|---|---|
| `className` | Concatenated, starting with the render element's class |
| `style` | Shallow-merged; the render element's values win |
| Event handlers | Both run, the render element's first; calling `event.preventBaseUIHandler()` skips the handlers after it |
| Refs | All kept, all point to the same element |
| Other attributes (`id`, `title`) | The render element's value wins |
| Component props (`disabled`) | Read by each part separately; not overridden |

The **function form** gives full control and access to the part's `state` (for example rendering a different icon when `state.checked`). `useRender` and `mergeProps` let you give your own components the same `render` prop `[docs]`. shadcn's Base UI components use `render` everywhere, for example the Dialog close button is rendered as a ghost `Button` through `render` `[reg]`.

### 6.2 WoW has no element cloning

A WoW frame is an object, not a description that can be cloned and re-rendered. The composition problems `render` solves still exist, though, and each has a WoW-shaped answer:

| Web problem | `render` / `asChild` answer | WoW answer | Verdict |
|---|---|---|---|
| "Make my existing button the trigger" | `render={<MyButton/>}` | **Attach behaviour to a caller-owned frame**: `Lib.Popover({ trigger = myButton, ... })`. The library hooks the frame's scripts with `HookScript` (which chains after existing handlers, like merged handlers) instead of `SetScript` (which replaces them) `[mem]` | **doable** |
| "Change the element type" (h3 to h2) | `render={<h2/>}` | Choose the widget type or XML template for a part: `parts = { root = { template = "MyTemplate" } }` | **doable** at creation time only; a frame's type cannot change later |
| "Render different content from state" | `render={(props, state) => ...}` | A per-part **render hook**: `render = function(part, state, ctx) ... end`, called after the style is applied | **doable** |
| "Combine several behaviours on one element" (Tooltip trigger that is also a Dialog trigger) | nested `render` | Attach several behaviours to the same frame; each uses `HookScript` | **doable**; order of hooked handlers is the order of attachment |
| Handler ordering and veto | `preventBaseUIHandler()` | The library calls its own handler, then the caller's, and passes a `details` object with `Cancel()` (see §7) | **doable** |

Blizzard's own menu system already uses the render-hook pattern: `elementDescription:AddInitializer(function(frame, description, menu) ... end)` customises the frame created for a menu entry, and a "compositor" attaches temporary textures and font strings that are stripped when the menu closes (`Blizzard_Menu/11_0_0_MenuImplementationGuide.lua`) `[src]`.

Caution: attaching behaviour to **Blizzard's** frames (not the caller's own) can spread taint into Blizzard code paths, and attaching to protected frames inherits their combat restrictions (§8.5) `[wiki]` (Secure Execution and Tainting). The attach API should refuse, or at least warn about, protected frames in dev mode (`frame:IsProtected()` `[api]`).

## 7. Controlled versus uncontrolled state

### 7.1 Base UI's model

Base UI components are **uncontrolled by default**: they keep their own state `[docs]` (Customization handbook). Every stateful prop comes in three parts:

| Uncontrolled seed | Controlled value | Change callback |
|---|---|---|
| `defaultOpen` | `open` | `onOpenChange(open, eventDetails)` |
| `defaultValue` | `value` | `onValueChange(value, eventDetails)` |
| `defaultChecked` | `checked` | `onCheckedChange(checked, eventDetails)` |
| (Toggle) `defaultPressed` | `pressed` | `onPressedChange(pressed, eventDetails)` |

Passing `open` plus `onOpenChange` makes the component **controlled**: it never changes its own value; it asks the owner, and the owner decides. `[docs]`

The second argument, `eventDetails`, is the part web libraries rarely get right and Base UI does well `[docs]`:

| Field | Purpose |
|---|---|
| `reason` | Why the change happened. For Popover: `trigger-hover`, `trigger-focus`, `trigger-press`, `outside-press`, `escape-key`, `close-press`, `focus-out`, `imperative-action`, `none` |
| `event` | The underlying DOM event |
| `cancel()` / `isCanceled` | Stop the change while staying uncontrolled |
| `allowPropagation()` / `isPropagationAllowed` | Let an Escape key reach parent popups too |
| `trigger` | Which trigger element caused it (several triggers can share one popup) |
| `preventUnmountOnClose()` | Keep the popup until an exit animation finishes |

Related tools `[docs]`: `onOpenChangeComplete(open)` fires after animations end; `actionsRef` exposes `close()` and `unmount()`; `createHandle()` returns a handle with `open()`, `close()` and `isOpen` so a trigger can live far away from its popup ("detached triggers"); `keepMounted` on Portal keeps a closed popup in the DOM.

### 7.2 WoW equivalent

Blizzard already uses the controlled pattern. A menu radio is defined by an `IsSelected(data)` getter and a `SetSelected(data)` setter supplied by the caller; the menu never stores the selection itself, and after outside code changes the value the caller asks the dropdown to regenerate (`GenerateMenu()`) (`Blizzard_Menu/11_0_0_MenuImplementationGuide.lua`) `[src]`. A selected element's **responder** returns a `MenuResponse` (`Open`, `Refresh`, `Close`, `CloseAll`), which is Base UI's `closeOnClick` plus "keep parent menus open" in one value `[src]`.

What changes without React: there is no re-render. "Controlled" in Lua means:

1. The component never writes its own value on user input.
2. It calls `onValueChange(value, details)`.
3. The owner commits by calling `widget:SetValue(value)` (or `widget:SetProps({ value = value })`), which updates the frames.

```lua
-- Illustration only.
-- Uncontrolled: the widget owns its value; the callback just reports.
Lib.Switch(parent, {
  defaultChecked = true,
  onCheckedChange = function(checked, details)
    MyAddonDB.autoLoot = checked
  end,
})

-- Controlled: the caller owns the value; the widget only asks.
Lib.Switch(parent, {
  checked = MyAddonDB.autoLoot,
  onCheckedChange = function(checked, details)
    if InCombatLockdown() then
      details:Cancel()                 -- refuse: the switch stays as it was
      return
    end
    MyAddonDB.autoLoot = checked
    details.widget:SetChecked(checked) -- commit
  end,
})
```

Two Lua traps the owner will meet here:

- **`nil` versus `false`.** In Lua, `if props.checked then` treats `false` and `nil` alike. "Controlled and false" must be detected with `props.checked ~= nil`. (Same idea as `undefined` versus `false` in JavaScript.)
- **A local is not in scope inside its own initialiser.** `local sw = Lib.Switch(parent, { onCheckedChange = function() sw:SetChecked(...) end })` does not work: inside the function, `sw` refers to a **global** named `sw`, because `local sw` only comes into scope after the whole statement. Pass the widget to callbacks (`details.widget`, as above) or declare `local sw` on its own line first. JavaScript's `const` behaves differently, so this one surprises web developers.

| Base UI feature | WoW equivalent | Verdict |
|---|---|---|
| `value` / `defaultValue` / `onValueChange` | Same names in the props table | **doable** |
| `eventDetails.reason` | `details.reason` strings: `click`, `keyboard`, `outside-press`, `escape`, `owner-hidden`, `imperative`, `combat` | **doable** |
| `eventDetails.event` | `details.button` (`"LeftButton"`), modifier keys (`IsShiftKeyDown()` `[mem]`), `details.trigger` (the frame) | **doable** |
| `cancel()` | `details:Cancel()` | **doable** |
| Programmatic set does not fire change events | Blizzard's Slider does **not** follow this: `OnValueChanged` still fires after `Slider:SetValue`, with `userInput = false` ("false if set by Slider:SetValue") `[wiki]`. So the Blizzard convention is "fire, but flag it", which matches the `reason = "imperative"` option, not silence (corrected in verification) | **doable** either way; pick one rule library-wide to avoid feedback loops |
| `onOpenChangeComplete` | Fire from the exit AnimationGroup's `OnFinished` | **doable** |
| `actionsRef`, `createHandle()` | Return a handle table with `Open()`, `Close()`, `IsOpen()`; triggers register against it | **doable** |
| `keepMounted` | The default in WoW: frames are hidden, never destroyed | **doable** (inverted: pooling is the "unmount") |

**Secret values** (Midnight-era rules): a controlled value may be secret, for example a health amount. Components must pass such values straight to APIs that accept them and never compare or do arithmetic on them. From the API docs `[api]`: `StatusBar:SetValue` and `FontString:SetText` accept secret values; `Slider:SetValue`, `Button:SetText` and `EditBox:SetText` refuse them. So a Progress or Meter component can display secret data, but a Slider, a button label or an input cannot. A change callback must not do `if new ~= old then` on a value that might be secret.

## 8. Accessibility and keyboard primitives

Base UI follows the WAI-ARIA Authoring Practices: arrow keys, Home/End, Enter, Escape, typeahead, focus management with `initialFocus`/`finalFocus`, focus trapping in modals, `aria-*` attributes for screen readers `[docs]` (Accessibility page). WoW's input model is very different, so each piece needs its own verdict.

### 8.1 Screen readers and ARIA

The WoW client exposes **no accessibility tree** for addon frames: there is nothing like `role`, `aria-label` or `aria-live` for addon UI `[mem]`. **Verdict: not doable** in game today.

Nuance found in verification (corrected in verification): the Forever client does ship a screen-narration system, `Blizzard_Narration` `[src]`. It reads the region under the mouse aloud through `C_VoiceChat.SpeakText`, using duck-typed methods on the region (`NarrationGetName`, `NarrationGetContext`, `NarrationGetDescription`, `NarrationGetIndexInfo`, falling back to `GetText` and checkbox state), which is the closest thing to ARIA labels in the client. But `NarrationUtil.ShouldBeEnabled()` requires both the `accessibilityScreenNarrationEnabled` CVar and `C_Glue.IsOnGlueScreen()`, so it only runs on the login and character screens, not in game (`Blizzard_Narration/Blizzard_NarrationUtil.lua`). Cheap future-proofing: give VaultComponentsLib parts the same `NarrationGet*` methods, so they would narrate if Blizzard enables it in game.

Partial substitute: the client has text-to-speech, `C_VoiceChat.SpeakText(voiceID, text, rate, volume, overlap)`, which accepts secret text `[api]`. An opt-in "announce" option (for example reading out a new error in the error catcher) is possible, the closest thing to `aria-live`. **Verdict: partly.** Colour contrast, colour-blind-safe tokens and font scaling remain the main accessibility work, and they are all in the style layer.

### 8.2 Focus

On the web every button can hold focus. In WoW, **keyboard focus exists only for EditBoxes**: `EditBox:SetFocus()`, `ClearFocus()`, `HasFocus()`, `SetAutoFocus()` `[api]`, and `GetCurrentKeyBoardFocus()` returns the EditBox that has it `[wiki]`. Any other frame can only receive keys by calling `EnableKeyboard(true)` and handling `OnKeyDown` `[api]`.

The trap: a frame that takes keyboard input **swallows every key, including movement and spell key bindings**, unless it lets keys through with `SetPropagateKeyboardInput(true)` `[wiki]`. Since patch 10.1.5, insecure (addon) code **cannot call `SetPropagateKeyboardInput` in combat** `[wiki]`; the Forever API docs mark it `HasRestrictions = true` `[api]`. `EnableKeyboard` is protected on protected frames `[api]`. A keyboard-navigable menu left open when combat starts could therefore lock the player's keys.

| Base UI focus feature | WoW equivalent | Verdict |
|---|---|---|
| Focus moves into a popup on open (`initialFocus`) | A library-managed **highlight pointer** plus a visual ring; only EditBoxes truly focus | **partly** |
| Focus returns to the trigger on close (`finalFocus`) | Restore the highlight to the trigger; restore EditBox focus if one had it | **partly** |
| Focus trap in modals | Only meaningful for EditBoxes; Tab cycling between EditBoxes is manual (Blizzard does it with a name list in `EditBox_HandleTabbing`, `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua`) `[src]` | **partly** |
| `:focus-visible` ring | A `focused` state drawn by the style | **doable** |
| Keyboard input on non-EditBox frames | `EnableKeyboard` + `OnKeyDown` + per-key `SetPropagateKeyboardInput` | **risky**: must be turned off when combat starts (`PLAYER_REGEN_DISABLED` `[api]`) because propagation cannot be changed in combat |

### 8.3 Roving tabindex

Base UI gives a composite widget (Tabs, Toolbar, Menu, RadioGroup) a single tab stop; arrow keys move between items (`loopFocus` wraps at the ends; Tabs has `activateOnFocus`) `[docs]`. WoW has no tab order at all. Equivalent: the component keeps an index of the highlighted item and moves it in `OnKeyDown`. **Verdict: partly**, with the same keyboard caveats as §8.2: out of combat only, and opt-in.

### 8.4 Typeahead

Menu and Select items take a `label` that "overrides the text used for keyboard text navigation" `[docs]`; typing letters jumps to a matching item. WoW: buffer typed characters in `OnKeyDown`/`OnChar`, reset after a short pause with `C_Timer.After` `[mem]`, match item labels by prefix. **Verdict: partly** (keyboard caveats). For Select and Combobox, a visible search EditBox is the better WoW answer: EditBoxes take focus properly and do not fight key bindings. **Verdict: doable.**

### 8.5 Portals and layering

Base UI's `Portal` moves the popup to `document.body` (or a `container`) so it escapes parent clipping and stacking; `keepMounted` keeps it in the DOM when closed `[docs]`.

WoW equivalent, verified against Blizzard's menu code (`Blizzard_Menu/Menu.lua`) `[src]`:

1. **Parent**: Blizzard does **not** reparent its menus. Menu frames come from a frame factory with a `nil` parent, and the pool's reset sets the parent back to `nil` (`Menu.lua`, `ResetMenu`) `[src]`, so an open menu is a parentless top-level frame. `GetAppropriateTopLevelParent()` (which returns an alternate top-level parent when one is shown, otherwise `UIParent`; `Blizzard_SharedXMLBase/FrameUtil.lua` `[src]`) is only consulted for the scale and window to copy (corrected in verification: the first pass said menus are reparented to it). For VaultComponentsLib either form works: parent to `UIParent` (or a library layer frame) to inherit UI scale and hide with Alt+Z, or stay parentless like Blizzard and copy the scale yourself.
2. **Strata**: Blizzard's menus use `FULLSCREEN_DIALOG`, raised to `TOOLTIP` if the owner is already on the tooltip strata `[src]`. The strata order is `WORLD` (reserved), `BACKGROUND`, `LOW`, `MEDIUM`, `HIGH`, `DIALOG`, `FULLSCREEN`, `FULLSCREEN_DIALOG`, `TOOLTIP`; levels within a strata run 0 to 10000; children default to their parent's strata, one level up `[wiki]`.
3. **Scale**: after reparenting, the popup takes the new parent's scale, not the trigger's. Blizzard's parentless menu calls `SetScale(parent:GetScale())` with the top-level parent from step 1 `[src]`. A trigger inside a scaled VaultUI window needs the popup scaled to match (`GetEffectiveScale` `[api]`).
4. **Anchor** to the trigger with `SetPoint` (allowed across parents).
5. **Lifetime**: the popup no longer hides with its old parent, so it must close when the trigger hides. Blizzard closes a menu when its owner region hides, by polling `ownerRegion:IsVisible()` in an `OnUpdate` on the menu (unless `ignoreOwner` is set) rather than hooking `OnHide` `[src]` (corrected in verification).

| Concern | Verdict |
|---|---|
| Escaping clipping (`SetClipsChildren`) and stacking | **doable** |
| Library layer frames per strata (`DIALOG` for dialogs, `FULLSCREEN_DIALOG` for menus, `TOOLTIP` for tooltips) | **doable** |
| Anchoring to a **protected** trigger (an action button, a unit frame) | **risky**, for a different reason than the first pass gave (corrected in verification). The wiki rule runs the other way: restrictions on a protected frame are "also applied to their parents and any frames they are anchored to" `[wiki]` (Secure Execution and Tainting), so a library frame becomes restricted when a protected frame anchors **to it** (never let a protected frame anchor to a popup or layer frame), not when our popup anchors to a protected frame. Separately, the client has cross-hierarchy anchoring restrictions (`IsAnchoringRestricted` `[api]`; restricted regions cannot be anchored across hierarchies and refuse position queries such as `GetPoint` `[wiki]`), and whether anchoring an insecure popup to a protected button is blocked in combat is untested. Anchor to an unprotected proxy, or position by coordinates. |
| `SetFrameStrata`, `SetFrameLevel`, `SetScale`, `Show`, `Hide` | Protected functions: fine on our own unprotected frames, blocked on protected frames in combat `[api]`. The same docs also flag `SetParent`, `SetPoint`, `ClearAllPoints`, `SetSize`, `EnableMouse` and `SetToplevel` as protected (added in verification), so the whole portal sequence only works on our own frames. |

### 8.6 Collision-aware positioning

Base UI's Positioner props `[docs]`: `side` (default `bottom`; `top` for Tooltip), `align` (`start`/`center`/`end`), `sideOffset`, `alignOffset` (numbers or functions of the anchor and popup sizes), `collisionPadding` (default 5), `collisionBoundary` (default the clipping ancestors), `collisionAvoidance` (`side`: `flip`, `shift` or `none`; `align`: `flip`, `shift` or `none`; plus a fallback axis), `arrowPadding`, `sticky`, `anchor` (any element or a virtual rectangle), `disableAnchorTracking`. It reports the result as `data-side`/`data-align` and exposes `--available-width`/`--available-height`.

WoW equivalents:

- **Simple clamp**: `SetClampedToScreen(true)` and `SetClampRectInsets` keep a frame on screen `[api]` (both protected on protected frames). Clamping alone overlaps the trigger; it is not flipping.
- **Blizzard's rules** for menus `[src]` (implementation guide): root context menus always clamp to the screen; dropdown root menus never clamp vertically: if they do not fit they are mirrored to the other side, then clamped horizontally; submenus never clamp: they mirror across the item they open from. Blizzard positions unclamped first, measures overflow, swaps anchors, then clamps (`Menu.lua`).
- **Manual maths** for flip and shift: convert the trigger's and popup's rectangles to screen pixels (`GetLeft`/`GetRight`/`GetTop`/`GetBottom` times `GetEffectiveScale()` `[api]`), compare against the screen (`UIParent` size times its effective scale, or `GetScreenWidth`/`GetScreenHeight` `[api]`), pick a side, then call `SetPoint` once.

| Base UI behaviour | Verdict |
|---|---|
| `side`, `align`, offsets | **doable** |
| `flip` and `shift` | **doable** with manual maths |
| `--available-height` for scrollable popups | **doable**: compute and pass to the style; switch Menu to scroll mode (Blizzard's `SetScrollMode`) `[src]` |
| Anchor to the cursor (context menus, `trackCursorAxis` tooltips) | **doable**: `GetCursorPosition()` divided by effective scale `[api]` |
| Anchor tracking (follow a moving trigger) | **doable**: a frame anchored with `SetPoint` follows its anchor for free; flip decisions need re-checking on `OnSizeChanged`/movement |
| Measuring popups whose content is secret | **risky**: geometry returns can be secret (§3.4) |
| Collision boundary = clipping ancestors | **partly**: WoW has no notion of scroll containers clipping popups once they are portalled; the screen is the practical boundary |

### 8.7 Dismissable layers and modality

| Base UI behaviour | WoW equivalent | Verdict |
|---|---|---|
| Escape closes the top-most popup only (propagation stopped; `allowPropagation()` to override) | Blizzard closes **all** open menus on Escape (`MenuManagerMixin:HandleESC`) `[src]`. Windows close on Escape when their global name is in `UISpecialFrames`; `CloseSpecialWindows()` hides every listed frame (`Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua`) `[src]` | **doable**: keep a library layer stack and close the top layer; register windows in `UISpecialFrames` (they need a global name) |
| Outside press closes | Blizzard listens to the `GLOBAL_MOUSE_DOWN` event `[api]`, checks the top mouse focus (`GetMouseFoci()` `[api]`) and closes menus when the cursor is outside every open menu (`IsMouseOver()`) `[src]` | **doable** |
| Owner/trigger hidden closes | Hook the trigger's `OnHide`. Blizzard instead polls `ownerRegion:IsVisible()` every frame from the open menu's `OnUpdate` `[src]` (corrected in verification: the first pass said Blizzard hooks `OnHide`). Either works; `OnHide` is cheaper and also fires when an ancestor hides | **doable** |
| Nested popups (submenu inside menu inside dialog) | Layer stack with parent links | **doable** |
| `modal = true`: page scroll locked, outside pointer blocked | A full-screen mouse-enabled backdrop frame. It also blocks clicks on the 3D world (targeting, camera) | **risky** in combat; prefer non-modal popups, never a world-blocking backdrop while `InCombatLockdown()` |
| `modal = "trap-focus"` | EditBox-only (§8.2) | **partly** |

### 8.8 Hover intent, delays and animation

| Base UI | WoW | Verdict |
|---|---|---|
| Tooltip `delay` 600 ms, `closeDelay` 0, Provider `timeout` 400 ms for moving between adjacent tooltips without waiting again `[docs]` | `OnEnter`/`OnLeave` + `C_Timer.NewTimer` `[mem]` | **doable** |
| `openOnHover` on Popover and Menu triggers | Same | **doable** |
| Submenu hover delay (Menu `delay` 100 ms) `[docs]` | Same | **doable** |
| Enter/exit transitions via `data-starting-style` / `data-ending-style` `[docs]` | `AnimationGroup` with Alpha, Scale, Translation animations; hide in `OnFinished` | **doable** |
| `prefers-reduced-motion` | No OS signal in WoW; offer a VaultUI setting that sets motion durations to zero | **doable** |
| Disabled but still hoverable (`focusableWhenDisabled` on Toolbar items) `[docs]` | `Button:SetMotionScriptsWhileDisabled(true)` keeps `OnEnter`/`OnLeave` working on a disabled button `[api]` | **doable** |

## 9. Blizzard precedents already in the Forever client

The Forever client ships a small headless framework of its own. Several Base UI ideas exist there under other names, which is strong evidence they work in WoW. All rows `[src]` (paths under `Interface/AddOns/` in `Gethe/wow-ui-source`, branch `forever`).

| Base UI / shadcn idea | Blizzard equivalent | Where |
|---|---|---|
| Headless menu with styled templates | `Blizzard_Menu`: content comes from a **generator function**; looks come from **style mixins** chosen per menu (`MenuVariants`) | `Blizzard_Menu/11_0_0_MenuImplementationGuide.lua`, `Menu.lua` |
| `render` function per part | `AddInitializer(function(frame, description, menu) ... end)` and the compositor (`AttachTexture`, `AttachFontString`) | same |
| Controlled value | Radios and checkboxes defined by `IsSelected` / `SetSelected` functions | same |
| `closeOnClick`, nested close | Responder returning `MenuResponse.Open`, `Refresh`, `Close`, `CloseAll` | same |
| Portal + strata | Parentless menu frame (pool parent `nil`) that copies the scale of `GetAppropriateTopLevelParent()`; strata `FULLSCREEN_DIALOG` (`TOOLTIP` if the owner is on it); frame level owner + 500, or 9500 without an owner (corrected in verification) | `Menu.lua`, `Blizzard_SharedXMLBase/FrameUtil.lua` |
| Collision handling | Clamp / mirror rules per menu kind | implementation guide, `Menu.lua` |
| Outside press, Escape, owner hidden | `GLOBAL_MOUSE_DOWN` (left or right button) + `IsMouseOver`; `HandleESC`; auto-close when owner stops being visible (polled in `OnUpdate`) | `Menu.lua` |
| Select with selection text | `DropdownButton` intrinsic; `SetSelectionTranslator`, `SetDefaultText`, `OverrideText` live in `DropdownSelectionTextMixin` (corrected in verification: not in `DropdownButton.lua`) | implementation guide, `DropdownButton.lua`, `MenuTemplates.lua` |
| Event emitter for callbacks | `CallbackRegistryMixin` (`RegisterCallback`, `TriggerEvent`), global `EventRegistry` | `Blizzard_SharedXMLBase/CallbackRegistry.lua` |
| Error isolation between listeners | `TriggerEvent` runs each callback through `securecallfunction` inside `secureexecuterange`, so one failing listener does not stop the rest | `CallbackRegistry.lua` |
| Action + trigger as data | Secure action attributes: `type` plus payload, qualified by modifier and mouse button (`shift-type1`, `*type2`) | `Blizzard_FrameXML/SecureTemplates.lua` (see §11.3) |
| Virtualised lists | `ScrollBox` with list/grid/tree views and `DataProvider` | `Blizzard_SharedXML/Shared/Scroll/` |
| Object pools | Frame and object pools | `Pools.lua` (copy in DaylightUI `tests/blizzard/`) |

**Decision needed** (open question in StandardUI §20 too): wrap `Blizzard_Menu` or build menus from scratch. Wrapping gets Blizzard's tested positioning, dismissal and sound behaviour, and menus look native by default; Blizzard's own menu styles are mixins, so a VaultUI style mixin is plausible. Building from scratch gives total control over looks and the same anatomy as every other VaultComponentsLib popup. A spike that restyles a `Blizzard_Menu` through a custom style mixin would settle this.

## 10. Recommendations for VaultComponentsLib

### 10.1 Props

- **One props table per widget**, passed at creation and merged by `widget:SetProps(partial)`, which re-applies only what changed. This is the closest thing to React's re-render.
- **Naming**: camelCase prop keys (`defaultValue`, `onValueChange`), PascalCase methods (`widget:SetValue()`), matching Blizzard's convention for methods.
- **Scale keys, not pixels** (`size = "sm"`, `radius = "lg"`); raw numbers allowed only where the style's lock policy permits (StandardUI §9.3).
- **Validate in dev mode only**: unknown prop keys, wrong types, a controlled prop without its change callback (Base UI warns about the same mistake in React `[mem]`).
- **Never store secret values** in props for later comparison; pass them through (§7.2).

### 10.2 Controlled and uncontrolled state

Adopt Base UI's triplets verbatim (`value`/`defaultValue`/`onValueChange`, `open`/`defaultOpen`/`onOpenChange`, `checked`/`defaultChecked`/`onCheckedChange`, `pressed`/`defaultPressed`/`onPressedChange`). Rules:

1. A prop present (`~= nil`) means controlled.
2. Change callbacks receive `(newValue, details)`; `details` has `reason`, `widget`, `trigger`, `button`, `modifiers`, `Cancel()`.
3. `SetValue` from code never fires `onValueChange` (Base UI's convention), or fires it with `reason = "imperative"` (closest to Blizzard's Slider, which fires `OnValueChanged` with `userInput = false`, §7.2) (corrected in verification); pick one and document it.
4. Popups get handles: `local h = Lib.CreateHandle(); Lib.Popover({ handle = h, ... }); h:Open()`.
5. `onOpenChangeComplete` after exit animations.

### 10.3 Callbacks

- **Functions only** (see §11 for why not strings).
- **Isolate errors**: call user callbacks through `securecallfunction` (which calls a function "without propagating taint to the caller" and, on error, triggers the default error handler and returns nothing `[wiki]`) or `xpcall` with the library's error handler. Blizzard's `CallbackRegistryMixin` does exactly this `[src]`. A broken plugin callback must not break the component, and the error must still reach the error catcher.
- **Multi-listener library events** (`StyleActivated`, `WidgetCreated`) through a `CallbackRegistryMixin`-style registry, so VaultUI plugins can hook without monkey-patching.

### 10.4 Parts and slots

- Every component declares a fixed list of **parts** with stable names, documented as contract (StandardUI §6). Mirror shadcn's names where one exists (`trigger`, `content`, `header`, `title`, `description`, `footer`, `item`, `indicator`, `thumb`, `track`) so shadcn docs read across.
- **Slots** accept children; both declarative (props) and compositional (`widget:Slot("content"):Add(child)`) filling (StandardUI §10.1).
- Per-part `render` hooks (§6.2) for anything the recipe cannot express.
- Publish a **composition tree** per component in the docs, as shadcn started doing in April 2026 because coding agents "compose elements more reliably" when they can see the structure `[docs]`. This fits the brief's agentic-first goal.

### 10.5 Variants and states

- Recipe tables with cva key names (§4.2): `base`, `variants`, `defaultVariants`, `compoundVariants`, plus `states`.
- States as boolean flags, including Base UI's output states (`side`, `align`), transition states and validity states (§3.3).
- Resolution order as in StandardUI §8.1; cache resolved recipes.

### 10.6 Floating components

- One shared **positioner** module (side, align, offsets, flip/shift, available size, cursor anchors) used by Popover, Menu, Select, Tooltip, Hover Card, Combobox.
- One shared **layer manager**: layer frames per strata, a stack for Escape and outside-press handling, `UISpecialFrames` registration for windows, closing on owner hide.
- **Combat policy** built in: on `PLAYER_REGEN_DISABLED`, turn off keyboard capture and close modal backdrops; never anchor popups to protected frames, and never let a protected frame anchor to a library frame (that is the direction the wiki says spreads restrictions, §8.5; added in verification).
- **Pooling** for every popup and list row, since frames are never freed `[wiki]`.

## 11. The "action prop with a trigger" idea, and why not raw Lua strings

### 11.1 What the owner proposed

From the brief: a styling AddOn passes an **action**, either a function or "raw Lua", that runs when the component's **trigger** (for example a click) fires, and the trigger is passed as part of the prop.

The function half is the right idea and is how every web library does it (`onClick={fn}`). The raw-Lua half is the web equivalent of `onclick="doThing()"` attributes, `setTimeout("code", 100)` or `eval`: it works, and it is a bad API.

### 11.2 Why a raw Lua string is a bad API

A Lua string is turned into code at run time with `loadstring(source)`, a Lua 5.1 built-in `[mem]` (it is not in Blizzard's API docs because it is part of the language; WeakAuras calls it, see §11.4 `[src: WeakAuras]`).

| Problem | Why it matters |
|---|---|
| **No closures** | Code compiled from a string runs in the global environment. It cannot see the caller's `local` variables or its addon namespace table. Authors are pushed into globals, which collide between addons. A function value closes over everything it needs. (Like `new Function("...")` in JavaScript, which also cannot see local variables.) |
| **Errors arrive late and anonymous** | Syntax errors surface only when the trigger fires, and stack traces point at a `[string "..."]` chunk instead of a file and line. |
| **Tooling is blind** | Linters, LuaLS type checking and the project's Biome-style pre-commit hooks cannot analyse code hidden in a string. |
| **Security** | A string that comes from a shared profile, an import code or SavedVariables can do anything the addon can do. Import strings have been used to scam players (WeakAuras blocks `SendMail` and trade-money functions in its sandbox for this reason, §11.4). |
| **No extra power** | String code is just as tainted as the addon that compiles it. It cannot cast spells or use items: those functions are protected (`CastSpellByName` "can only be called from secure code" `[wiki]`). Strings buy nothing a function cannot do. |
| **Cost** | Compiling on every trigger creates garbage; caching compiled chunks adds complexity. |

The one real advantage of strings is that they are **serialisable**: they can live in SavedVariables and be exported in a profile string. That need has better answers (§11.3, point 4).

### 11.3 What to do instead

**1. Functions (closures) for code written by addon developers.** This covers every addon-to-library call:

```lua
-- Illustration only.
Lib.Button(parent, {
  label = "Reset",
  onClick = function(widget, details)
    MyAddon:ResetLayout()
  end,
})
```

**2. The trigger belongs to the event name, the details belong to the call.** Instead of `action = { trigger = "click", run = ... }`, expose one callback prop per trigger (`onClick`, `onDoubleClick`, `onEnter`, `onLeave`, `onOpenChange`) and pass the specifics in `details` (`details.button == "RightButton"`, `details.modifiers.shift`). That is the web model the owner knows, and it keeps one prop per behaviour. If a configurable binding is wanted (a player chooses "Shift + right-click opens the menu"), add a declarative `bindings` table that maps `"shift-RightButton"` to a named action (point 4).

**3. Game actions must be secure attributes, not Lua.** Casting a spell, using an item, targeting a unit or running a macro from a button is only possible through a **secure action button**: the button inherits `SecureActionButtonTemplate` and is configured with attributes such as `type = "spell"` and `spell = ...`, set out of combat `[src]` (`Blizzard_FrameXML/SecureTemplates.lua`, `SECURE_ACTIONS` covers `spell`, `item`, `macro`, `target`, `focus`, `assist`, `click`, `action`, `toy`, `equipmentset`, `cancelaura`, `worldmarker` and more). Blizzard already encodes "the trigger is part of the prop": attribute names carry a modifier prefix and a mouse-button suffix (`shift-type1` for Shift+left-click, `type2` for right-click, `*` for any), resolved by `SecureButton_GetModifiedAttribute` `[src]`. VaultComponentsLib should expose this as a declarative prop, for example `secureAction = { type = "spell", spell = 1459, ["shift-type1"] = "macro", ... }`, applied only out of combat (attributes on protected frames cannot change in combat `[wiki]`). This is the true WoW form of the owner's "action prop with a trigger".

**4. Named actions for anything that must be saved or shared.** A registry of actions referenced by ID, like VS Code command IDs or Redux action types: `Lib.RegisterAction("vault.toggleBags", fn)` at load; profiles store only `"vault.toggleBags"`. Profiles stay serialisable and safe to import because they reference code, they never contain it.

**5. User-authored snippets, if VaultUI ever allows them: a sandbox.** For power users who want to type Lua (WeakAuras' "custom code"), compile with `loadstring` and run the result with `setfenv(fn, env)` in a restricted environment `[src: WeakAuras]`. Make it opt-in, show imported code before first run, never auto-run code from imports, and run it through `pcall`/`securecallfunction`.

### 11.4 How WeakAuras sandboxes custom code

Read from `WeakAuras/AuraEnvironment.lua` in `WeakAuras/WeakAuras2` (GPL-2.0; summarised, not copied):

- A **denylist of functions**: the environment-escape functions (`getfenv`, `setfenv`, `loadstring`, `pcall`, `xpcall`), plus dangerous game functions (mail and trade money, `RunScript`, macro creation and editing, guild disband/uninvite, `securecall`, frame metatable getters, chat-send functions, `EnumerateFrames`) and a few namespaced ones (`C_TradeInfo` money functions, `C_GuildInfo.Disband`).
- A **denylist of tables**: `SlashCmdList`, the default chat frame, mail UI pieces, and WeakAuras' own saved data.
- An **environment table with a metatable**: reads go through `__index`, which returns a harmless stub for blocked names and otherwise falls back to the real global; `_G` inside the sandbox points at the sandbox; writes go through `__newindex`, which warns when a snippet's write shadows a real global name and then stores the value in the sandbox table itself (`rawset`), so the real global is untouched but every aura sharing that environment sees the new value (clarified in verification); the metatable itself is hidden (`__metatable = false`).
- **Compiled functions are cached** by source string in a weak table, and compile errors are reported per aura.

Two lessons for VaultUI. First, the pattern is sound and familiar to WoW players. Second, it is a **guardrail, not a security boundary**: a denylist blocks what its authors thought of, and everything else in `_G` stays reachable. If VaultUI ships a snippet feature, treat imported snippets as untrusted code and say so in the UI. Whether WoW's Lua exposes `debug.sethook` for time limits is unverified `[mem]`; assume runaway loops cannot be interrupted.

A minimal shape, written for this note:

```lua
-- Illustration only: a sandboxed snippet runner.
local BLOCKED = {
  getfenv = true, setfenv = true, loadstring = true, pcall = true, xpcall = true,
  RunScript = true, SendMail = true,                -- a real list is much longer (§11.4)
}

local function makeEnv(api)
  local env = { vault = api }                       -- what snippets are meant to use
  return setmetatable(env, {
    __index = function(_, key)
      if BLOCKED[key] then return function() end end -- stub, not an error
      return _G[key]
    end,
    __metatable = false,
  })
end

local function compileSnippet(source, name, api)
  local fn, err = loadstring(source, name)          -- name shows up in error messages
  if not fn then return nil, err end
  setfenv(fn, makeEnv(api))
  return fn
end
```

### 11.5 Verdicts

| Idea | Verdict |
|---|---|
| Action as a function prop | **doable**, recommended |
| Trigger encoded in the prop (`action = { trigger = ..., run = ... }`) | **doable** but awkward; prefer one callback prop per trigger plus `details` |
| Action as a raw Lua string in the public API | **bad idea**: no closures, late errors, invisible to tooling, unsafe when shared, no extra power |
| Game actions (spells, items, macros) via Lua callbacks | **not doable**: protected functions; use secure action attributes |
| Saved/shared actions by name (action registry) | **doable**, recommended |
| User-typed snippets in a WeakAuras-style sandbox | **risky** but doable as an opt-in power feature |

## 12. Terms to correct

Terms from `docs/plan/BRIEF.md` that are imprecise for Lua or WoW, with the proper term.

| Owner's term | Proper term | Explanation |
|---|---|---|
| "raw Lua" (to run as an action) | A **Lua source string** (a "chunk") compiled with `loadstring`, versus a **function value** (closure) | Both are "Lua"; the distinction that matters is code-as-text versus code-as-value. Only the second keeps access to local variables and is checked by tooling. |
| "trigger" | **Script handler** (`OnClick`, `OnEnter`, `OnMouseDown`), set with `SetScript`/`HookScript`; distinct from **game events** (`RegisterEvent("PLAYER_REGEN_DISABLED")`) | On the web both are "events". In WoW, UI input arrives through script handlers on a frame; game state changes arrive as events on any frame that registered for them. |
| "action" | Use **callback** or **handler** for code props; reserve **action** for secure actions | In WoW, "action" already means something: action-bar slots and the secure action types (`type = "action"`, `type = "spell"`). Naming a callback prop `action` will confuse WoW developers. |
| "props" | Fine as the library's own vocabulary; in Lua it is an **options table** | Lua has no JSX or props concept. Say "props table" in docs so both audiences follow. |
| "components" | **Widgets** built from **widget types** (Frame, Button, EditBox...), **templates** (XML `virtual` frames) and **mixins** | Blizzard calls frame kinds widget types. A VaultComponentsLib "component" is a Lua constructor that assembles several widgets. |
| "hooks" (for plugin developers) | In WoW, a **hook** is a post-hook on an existing function or script: `hooksecurefunc`, `HookScript` | Not React hooks (`useState`). For plugin extension points, **callbacks** or **events** on a callback registry are the clearer words; "hook" in WoW implies wrapping someone else's function. |
| "private APIs closed to plugins" | **Locals and upvalues** (closure-private state), the addon's **private namespace table** (`local addonName, ns = ...`) | Lua has no access modifiers. Privacy is achieved by not exposing things in a global or in a returned table. It cannot be enforced against code that hooks globals, so "closed" means "not exposed", not "impossible to reach". |
| "optional dependency" | TOC `## OptionalDeps:` for load order; a **library embedded with LibStub** for shared code | An optional dependency means the other addon must work without it (it needs its own fallback UI). Component libraries are normally embedded (each addon ships a copy; LibStub keeps the newest), which is what StandardUI §17 proposes. The owner's model "styled by VaultUI when present" works with either; embedding avoids a hard install requirement. |
| CSS variables / theme | **Tokens** in a Lua table | No cascade; widgets must be re-applied when tokens change (§5.2). |
| "data-state" | **State flags** on the widget | Base UI itself has moved from `data-state` to separate presence attributes (§3.3). |
| "focus" | **Keyboard focus**, which in WoW only EditBoxes hold | Other frames can take raw key input, with the combat caveats in §8.2. |
| "portal" | **Reparenting** (`SetParent`) plus **frame strata** and **frame level** | §8.5. |
| "unmount" | **Hide and release to a pool** | Frames are never destroyed (§1.3). |

## Open questions

1. **Wrap or build menus?** Restyle `Blizzard_Menu` through a custom style mixin, or draw VaultComponentsLib menus from scratch (§9). Needs an in-game spike.
2. **Keyboard navigation scope.** Is out-of-combat-only keyboard navigation (menus, tabs, toolbars) worth the complexity, given that it must switch off at `PLAYER_REGEN_DISABLED`? Or is mouse plus search EditBoxes enough for v1?
3. **Snippets at all?** Does VaultUI need user-typed Lua (WeakAuras-style), or do named actions plus declarative settings cover the owner's use cases? If yes, who is the audience, and what warning UI is acceptable?
4. **Callback error policy.** Should a component disable a callback after repeated errors (StandardUI does this for renderers, §12 of its spec) or keep calling it and report each error to the error catcher?
5. **`SetValue` and change events.** Silent (Base UI's convention) or fire with `reason = "imperative"` (Blizzard Slider's convention: it fires with `userInput = false`) (corrected in verification)? Pick one library-wide.
6. **Distribution.** Embedded via LibStub (other addons ship a copy) or a standalone dependency? This affects how "automatically picks up VaultUI's styling" works and should get its own ADR.
7. **Naming**: keep cva's `variants` / `defaultVariants` / `compoundVariants` (recommended here) or the StandardUI draft's `defaults` / `compound`?
8. **Secret geometry.** How often do popups end up measuring secret-anchored content in practice (tooltips over unit frames in combat, for example)? Needs an in-game test with `issecretvalue` checks.
9. **Unverified items** marked `[mem]` above, chiefly: StaticPopup taint when addons reuse it, `debug.sethook` availability, and whether any Forever locale is right-to-left.

## Sources

Official documentation (read 2026-12-17):

- shadcn/ui component index: <https://ui.shadcn.com/docs/components.md>
- shadcn/ui LLM index: <https://ui.shadcn.com/llms.txt>
- shadcn/ui theming: <https://ui.shadcn.com/docs/theming.md>
- shadcn/ui Tailwind v4 notes (`data-slot`): <https://ui.shadcn.com/docs/tailwind-v4.md>
- shadcn/ui Base UI Button, Dialog, Dropdown Menu, Chart docs: <https://ui.shadcn.com/docs/components/base/button.md> (and `/dialog.md`, `/dropdown-menu.md`, `/chart.md`)
- shadcn/ui changelog entries: <https://ui.shadcn.com/docs/changelog/2026-01-base-ui>, <https://ui.shadcn.com/docs/changelog/2026-07-base-ui-default>, <https://ui.shadcn.com/docs/changelog/2026-04-component-composition>, <https://ui.shadcn.com/docs/changelog/2026-09-cn>, <https://ui.shadcn.com/docs/changelog/2026-07-react-aria>, <https://ui.shadcn.com/docs/changelog/2026-07-toast>
- shadcn/ui registry source, Base UI flavour: `https://ui.shadcn.com/r/styles/base-nova/<component>.json` (button, dialog, dropdown-menu, tabs, tooltip, sidebar and the other 60 items listed in §2.2)
- Base UI LLM index: <https://base-ui.com/llms.txt>
- Base UI handbook: <https://base-ui.com/react/handbook/styling.md>, <https://base-ui.com/react/handbook/composition.md>, <https://base-ui.com/react/handbook/customization.md>, <https://base-ui.com/react/handbook/animation.md>
- Base UI overview: <https://base-ui.com/react/overview/accessibility.md>, <https://base-ui.com/react/overview/about.md>
- Base UI components (API tables): <https://base-ui.com/react/components/popover.md>, `/menu.md`, `/select.md`, `/tabs.md`, `/toolbar.md`, `/dialog.md`, `/tooltip.md`, `/checkbox.md`, `/radio-group.md`, `/toast.md`
- Base UI utilities: <https://base-ui.com/react/utils/use-render.md>, <https://base-ui.com/react/utils/merge-props.md>
- Radix composition guide (`asChild`): <https://www.radix-ui.com/primitives/docs/guides/composition>
- class-variance-authority variants: <https://cva.style/docs/getting-started/variants>
- Licences: GitHub licence API for `shadcn-ui/ui` (MIT), `mui/base-ui` (MIT), `WeakAuras/WeakAuras2` (GPL-2.0)

Game API ground truth:

- Forever API docs via `luajit tools/api.lua` in `~/Developer/Game Mods/DaylightUI` (queries: SetFrameStrata, SetToplevel, SetClampedToScreen, SetPropagateKeyboardInput, SetFocus, EnableKeyboard, GetScreenWidth, GetEffectiveScale, GLOBAL_MOUSE_DOWN, GetMouseFoci, InCombatLockdown, PLAYER_REGEN_DISABLED, IsKeyDown, SpeakText, ClearFocus, SetAutoFocus, IsProtected, GetCursorPosition, SetClampRectInsets, SetValue, SetText, GetClassColor, GetItemQualityColor, SetClipsChildren, RunScript, SetMotionScriptsWhileDisabled, IsMouseOver, GetUnboundedStringWidth, GetLeft, GetRect)
- `~/Developer/Game Mods/DaylightUI/tests/blizzard/SimpleFrameAPIDocumentation.lua` (protected and restricted Frame methods)
- Blizzard UI source, branch `forever` (<https://github.com/Gethe/wow-ui-source/tree/forever>):
  - `Interface/AddOns/Blizzard_Menu/11_0_0_MenuImplementationGuide.lua`
  - `Interface/AddOns/Blizzard_Menu/Menu.lua`, `MenuUtil.lua`, `DropdownButton.lua`, `MenuTemplates.lua` (added in verification)
  - `Interface/AddOns/Blizzard_Narration/Blizzard_NarrationUtil.lua`, `Blizzard_NarrationManager.lua`, `Blizzard_NarrationSourceMouse.lua` (added in verification)
  - `Interface/AddOns/Blizzard_FrameXML/SecureTemplates.lua`
  - `Interface/AddOns/Blizzard_SharedXMLBase/FrameUtil.lua`, `CallbackRegistry.lua`
  - `Interface/AddOns/Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua`
  - `Interface/AddOns/Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua` and `.xml`
  - `Interface/AddOns/Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml`
  - file tree: <https://api.github.com/repos/Gethe/wow-ui-source/git/trees/forever?recursive=1>

Community sources:

- warcraft.wiki.gg: <https://warcraft.wiki.gg/wiki/API_ScriptRegion_IsAnchoringRestricted> (added in verification), <https://warcraft.wiki.gg/wiki/API_Frame_SetPropagateKeyboardInput>, <https://warcraft.wiki.gg/wiki/API_securecallfunction>, <https://warcraft.wiki.gg/wiki/Frame_Strata>, <https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting>, <https://warcraft.wiki.gg/wiki/API_GetCurrentKeyBoardFocus>, <https://warcraft.wiki.gg/wiki/API_CastSpellByName>, <https://warcraft.wiki.gg/wiki/UIHANDLER_OnValueChanged>, <https://warcraft.wiki.gg/wiki/API_CreateFrame>
- WeakAuras sandbox: <https://github.com/WeakAuras/WeakAuras2/blob/main/WeakAuras/AuraEnvironment.lua> (GPL-2.0, read and summarised only)

Owner's prior art:

- StandardUI draft spec: `~/Developer/Game Mods/StandardUI/docs/SPEC.md`

## Verification

Adversarial fact-check of this note, 2026-12-17. 31 load-bearing claims checked. Blizzard source was read at the pinned `forever` commit `e3ecc27b` that DaylightUI's `tools/fetch_blizzard.py` uses; API facts came from `luajit tools/api.lua <name>` and the `Simple*APIDocumentation.lua` files in DaylightUI's `tests/blizzard/`.

### Checked and confirmed

| Claim | How checked |
|---|---|
| Base UI has 37 components and 4 utilities | `base-ui.com/llms.txt`, entries counted and compared with §2.1 |
| shadcn lists 66 components | `ui.shadcn.com/docs/components.md`: 68 lines, two of them repeats (Code Block, Trace), 66 unique; matches §2.2 exactly |
| Changelog dates and facts: Base UI default 2026-07-02, React Aria 2026-07-17, `cn` package 2026-09-03, Base UI docs 2026-01-20, composition trees 2026-04-06, Toast 2026-07-23, Base UI "at 1.6.0", `asChild` becomes `render` | changelog `.md` pages front matter and text |
| Licences: shadcn/ui MIT, Base UI MIT, WeakAuras GPL-2.0 | licence files in each repo (the GitHub licence API was rate-limited) |
| Base UI defaults: Tooltip `delay` 600, `closeDelay` 0, Provider `timeout` 400, Menu hover `delay` 100, `collisionPadding` 5, Popover `side` bottom; Popover change reasons and `eventDetails` fields; Tabs `--active-tab-*`, Dialog `--nested-dialogs`, `data-nested-dialog-open` | Base UI component `.md` API tables |
| shadcn Button variants, sizes, `defaultVariants`, `data-slot="button"` | registry `base-nova/button.json` |
| Theming: radius multipliers 0.6/0.8/1/1.4/1.8/2.2/2.6, no `destructive-foreground`, base colours Neutral to Taupe, OKLCH | `docs/theming.md` |
| `SetPropagateKeyboardInput` has `HasRestrictions = true`; insecure code cannot call it in combat since 10.1.5 | `SimpleFrameAPIDocumentation.lua`; wiki page |
| Protected on protected frames: `Show`, `Hide`, `SetFrameStrata`, `SetFrameLevel`, `SetScale`, `SetClampedToScreen`, `SetClampRectInsets`, `StartMoving`, `StartSizing`, `EnableKeyboard` | `IsProtectedFunction = true` in the Frame API docs |
| Secret values: `StatusBar:SetValue`, `FontString:SetText` take them; `Slider:SetValue`, `Button:SetText`, `EditBox:SetText` refuse them; `GetLeft`, `GetRect`, `GetWidth` go secret when anchoring is secret; `issecretvalue` exists | `tools/api.lua` (`SecretWhenAnchoringSecret` flag) |
| `C_VoiceChat.SpeakText(voiceID, text, rate, volume, overlap)` takes secret text | `tools/api.lua` |
| Other APIs exist on Forever: `GetMouseFoci`, `GLOBAL_MOUSE_DOWN`, `SetMotionScriptsWhileDisabled`, `SetClipsChildren`, `C_ClassColor.GetClassColor`, `C_Item.GetItemQualityColor`, `IsProtected`, `SetResizable`, `GetCursorPosition`, `GetScreenWidth`/`Height`; several `[mem]` items too: `EditBox:SetNumeric`, `SetMultiLine`, `SetPortraitTexture`, `C_DateAndTime`, `C_Timer.After`/`NewTimer`, `IsShiftKeyDown` | `tools/api.lua` |
| `[mem]` items that exist in Forever source: `ItemMixin:ContinueOnItemLoad` (`Blizzard_ObjectAPI/Mainline/Item.lua`), `ScrollingMessageFrame` (now Lua, `Blizzard_SharedXML/ScrollingMessageFrame.lua`), chat name autocomplete (`Blizzard_AutoComplete`), money frames (`Blizzard_MoneyFrame`), item button templates (`Blizzard_ItemButton`) | forever file tree |
| Every Blizzard file path in §2 and §9 exists (UIPanelButtonTemplates, CheckButtonTemplates, InputBoxTemplates, MinimalSlider, TabSystem, Spinner.xml, ColorSwatch, AlertFrameSystems, GameTooltip, StaticPopup, Calendar, ColorPickerFrame, Scroll); `ButtonFrameTemplate`, `PortraitFrameTemplate`, `SearchBoxTemplate`, `NumericInputBoxTemplate`, `NumericInputSpinnerTemplate`, `MinimalSliderWithSteppersTemplate`, `WowStyle1DropdownTemplate` are defined; `EditBox_HandleTabbing` is in `Mainline/SharedUIPanelTemplates.lua` | forever file tree and the files themselves |
| Blizzard_Menu: strata `FULLSCREEN_DIALOG` raised to `TOOLTIP`; scale copied from the top-level parent; outside press via `GLOBAL_MOUSE_DOWN`, top focus from `GetMouseFoci`, `IsMouseOver` on every open menu; `HandleESC` closes all menus; `MenuResponse` values; `AddInitializer`, `AttachTexture`/`AttachFontString`; `IsSelected`/`SetSelected` radios with `GenerateMenu()` to refresh; clamp/mirror rules; `SetScrollMode`; `MenuUtil.CreateContextMenu(ownerRegion, generator, ...)` | `Menu.lua`, `MenuUtil.lua`, implementation guide |
| `CallbackRegistryMixin:TriggerEvent` runs each listener through `securecallfunction` inside `secureexecuterange` | `CallbackRegistry.lua` |
| `GetAppropriateTopLevelParent` returns the shown alternate top-level parent, else `UIParent` | `FrameUtil.lua` |
| `UISpecialFrames` / `CloseSpecialWindows` hide listed frames by global name | `UIParentPanelManager.lua` |
| `SECURE_ACTIONS` includes every type §11.3 lists; `SecureButton_GetModifiedAttribute` builds prefix + name + button suffix | `SecureTemplates.lua` |
| `CastSpellByName` "can only be called from secure code"; secure attributes only out of combat; frames cannot be deleted or garbage collected; `securecallfunction` swallows errors into the default handler; strata order and levels 0 to 10000 | warcraft.wiki.gg pages listed in Sources |
| WeakAuras sandbox: blocked functions, namespaced functions and tables as summarised; `_G` maps to the sandbox; stubs for blocked names; `__metatable = false`; compiled chunks cached in a weak-valued table | `WeakAuras/AuraEnvironment.lua` (main), read only |

### Corrected

1. **Blizzard menus are not reparented** (§8.5 point 1, §9, Summary). Menu frames have a `nil` parent; `GetAppropriateTopLevelParent()` is used only to copy scale and window. Verdict unchanged (doable).
2. **Anchoring to protected frames: wrong direction** (§8.5 table, §10.6). The wiki says restrictions spread from a protected frame to its parents and to the frames it is anchored **to**, not to frames anchored to it. Verdict stays **risky**: the reason is now the cross-hierarchy anchoring restriction (`IsAnchoringRestricted`) plus an untested in-game case, and §10.6 adds "never let a protected frame anchor to a library frame".
3. **Owner-hidden close** (§8.5 point 5, §8.7, §9). Blizzard polls `ownerRegion:IsVisible()` in `OnUpdate`; it does not hook `OnHide`.
4. **Slider convention** (§7.2, §10.2, Open question 5). `Slider:SetValue` does fire `OnValueChanged`, with `userInput = false`. The Blizzard convention is "fire and flag", not "silent".
5. **`data-state` count** (§3.3). It is written by Sidebar and Attachment and read by selectors in Navigation Menu, Table and Toggle. The first pass said "Sidebar and two leftovers". The conclusion (Base UI primitives use presence attributes) stands.
6. **Accessibility nuance** (§8.1). Forever ships `Blizzard_Narration`, a screen-narration system with `NarrationGet*` region methods, but it is enabled only on glue screens. Verdict unchanged (not doable in game). Matching the method names was added as optional future-proofing.
7. **Selection-text methods** (§9). `SetSelectionTranslator`, `SetDefaultText` and `OverrideText` are in `DropdownSelectionTextMixin` (`Blizzard_Menu/MenuTemplates.lua`), not `DropdownButton.lua`.
8. **Protected-function list extended** (§8.5). `SetParent`, `SetPoint`, `ClearAllPoints`, `SetSize`, `EnableMouse` and `SetToplevel` are also protected. Nothing was wrong, but the portal and backdrop steps depend on these.
9. **WeakAuras `__newindex`** (§11.4). Writes land in the shared sandbox table, not the real `_G`.

### Still unverified

- `debug.sethook` availability in the WoW client: only the offline luajit tests use it. Keep the assumption that runaway snippet loops cannot be interrupted.
- Whether anchoring an insecure popup to a protected button, or measuring one, is blocked or returns nothing in combat. Needs an in-game test with `IsAnchoringRestricted`.
- That secret text makes a popup's anchoring secret. The flag exists on `GetLeft`, `GetRect`, `GetWidth` and on `FontString:GetStringWidth`; what triggers it is inferred (open question 8).
- `GetCurrentKeyBoardFocus`: wiki only, absent from the generated API docs. Probably present.
- StaticPopup taint when reused by addons, and whether any Forever locale is right-to-left (`[mem]`, as noted in open question 9).
- Base UI's other `[docs]` part and attribute tables beyond the spot checks above (Popover, Menu, Tooltip, Tabs, Dialog were checked).
