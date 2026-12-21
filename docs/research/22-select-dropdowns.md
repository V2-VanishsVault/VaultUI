# Select and dropdowns: Blizzard's Menu system or our own popup

Research note 22. Status: desk research, 2026-12-19; nothing was run in the game, except the font-load finding in Verification (client 1.60.1, build 71542). Checked against the pinned Blizzard UI source (Gethe/wow-ui-source, branch `forever`, commit `28a0b34`, build 1.60.1.71427) and `bun run api`. Blizzard's code and comments were read to learn; nothing is copied (ADR-0019, ADR-0021).

Scope: the owner asked on 2026-12-19 for dropdowns instead of the previous and next arrows that choose fonts and colors, and for each font to be drawn in its own typeface in the dropdown. This note covers what Blizzard's Menu system (`Blizzard_Menu`) offers AddOns, its taint risks, how it behaves in combat and with Escape, how far it can be styled, whether each item can have its own font, and what we recommend for VaultComponentsLib's (VCL) `Select` component. The decision is [ADR-0054](../decisions/ADR-0054-a-select-component-and-a-palette-swatch-picker.md); the build spec is [plan/select-and-swatch-picker.md](../plan/select-and-swatch-picker.md).

Tags: **verified (Blizzard source)** = the pinned source or `bun run api`; **verified (local)** = this repository; **unverified** = a hypothesis that needs an in-game probe (probes S1 to S5 at the end).

## Summary

- **Blizzard's Menu system is available and documented for AddOns.** A `DropdownButton` (a native frame type, an "intrinsic") plus a generator function that fills a description of the menu. `MenuUtil` has helpers for radio lists. Blizzard ships its own guide in the source (`11_0_0_MenuImplementationGuide.lua`). verified (Blizzard source)
- **It looks like Blizzard's UI, not ours.** The trigger template uses Blizzard atlases; the open menu's background comes from a "menu style" mixin. Theming it means supplying our own style mixin, which Blizzard mixes onto its own pooled menu frame. That is exactly what ADR-0016 forbids us to do (write fields onto Blizzard frames), even though Blizzard resets the frame afterwards. verified (Blizzard source) for the mechanism; the taint outcome is unverified
- **Per-item fonts are possible only by touching Blizzard's frames.** Each item is a pooled Blizzard button; an "initializer" we pass receives it, and we would call `SetFont` on its font string and attach a second font string for "(not loaded)". Calling methods on Blizzard's regions is not writing fields, but the regions are shared with every other menu in the game. verified (Blizzard source) for the mechanism; unverified for taint
- **In combat the Menu system works, and its Escape works too**, because Blizzard's own Escape handler closes open menus at a high priority. Our own popup cannot catch Escape in combat (the same limit as the VaultUI window). verified (Blizzard source)
- **Our own popup is simple to build** from what VCL already has: a `popover` Surface, item rows like Tabs' triggers, a ScrollArea for long lists, `GLOBAL_MOUSE_DOWN` for click-outside, and the window's keyboard rule for Escape. It follows the theme and mode, draws each item in its own font, and can be tested headlessly.
- **Recommendation: our own popup.** The owner's font requirement, theming by tokens, live repaint on mode changes, and ADR-0016 all point the same way. The one loss, Escape in combat, is the gap the window already has; a click outside still closes the list.

## 1. The Menu API surface an AddOn can use

| Fact | Source |
| --- | --- |
| `Blizzard_Menu` loads first (`LoadFirst: 1`) on every game type. On Forever it loads the `Mainline` variant files, because `[Family]` is `Mainline`, plus `Camelot\Menu.xml` for the menu frame template | verified (Blizzard source): `Blizzard_Menu.toc`; research 01 for `[Family]` |
| On Forever the default menu style is `MenuStyle1Mixin` (from `Mainline/MenuVariants.lua`) | verified (Blizzard source) |
| A dropdown is `CreateFrame("DropdownButton", nil, parent, "WowStyle1DropdownTemplate")`. The frame is ours; the template's regions are Blizzard atlases (`common-dropdown-textholder` for the field, `common-dropdown-a-button` for the arrow) and a `GameFontHighlight` font string | verified (Blizzard source): `Mainline/MenuTemplates.xml` |
| `dropdown:SetupMenu(generator)` stores the generator; `GenerateMenu()` rebuilds the description; `OpenMenu()`, `CloseMenu()`, `IsMenuOpen()`, `SetMenuAnchor(anchor)`. A mouse press toggles the menu (Shift-press does nothing). The menu is regenerated on every open | verified (Blizzard source): `DropdownButton.lua` |
| The generator receives the owner and a root description. It adds items with `CreateButton`, `CreateRadio(text, isSelected, setSelected, data)`, `CreateCheckbox`, `CreateTitle`, `CreateDivider`, `CreateSpacer`, `CreateTemplate`, `CreateFrame`. Long lists: `SetScrollMode(maxExtent)`; grids: `SetGridMode` | verified (Blizzard source): guide, `Menu.lua` |
| Radios are "controlled": the caller supplies `isSelected(data)` and `setSelected(data)`. After an outside change the caller calls `GenerateMenu()` so the button's text follows | verified (Blizzard source): guide |
| Button text: `SetDefaultText`, `OverrideText`, `SetSelectionTranslator`, `SetSelectionText` live in `DropdownSelectionTextMixin` | verified (Blizzard source): `MenuTemplates.lua` |
| Per-item customisation: `description:AddInitializer(function(button, description, menu) ... end)`. The first argument is the pooled Blizzard frame for that item. `AttachTexture` and `AttachFontString` add regions for the life of the open menu; they are stripped on close | verified (Blizzard source): guide, `Compositor.lua` |
| Tooltips: `description:SetTooltip(function(tooltip, description) ... end)` | verified (Blizzard source): guide |
| `MenuUtil.CreateRadioMenu(dropdown, isSelected, setSelected, ...)`, `CreateButtonMenu`, `CreateContextMenu(owner, generator)` and others | verified (Blizzard source): `MenuUtil.lua` |
| `Menu.GetManager()` returns a proxy with `IsAnyMenuOpen()`, `CloseMenus()`, `GetOpenMenu()`, `OpenMenu`, `OpenContextMenu`. `Menu.ModifyMenu(tag, callback)` appends to Blizzard's tagged menus | verified (Blizzard source): `Menu.lua` |
| Open menus are parented to `WorldFrame` (Blizzard's comment: the usual top-level parent hides in some full-screen UIs), copy that parent's scale, and use the `FULLSCREEN_DIALOG` strata (raised to `TOOLTIP` when the owner is on it) | verified (Blizzard source): `Menu.lua`, `MenuManagerMixin:AcquireMenu` |
| Root dropdown menus never clamp vertically: if one does not fit below, it flips above, then clamps sideways | verified (Blizzard source): guide; research 05 section 9 |

## 2. Taint risks

ADR-0016's rule: never write a field onto a Blizzard frame or into a Blizzard table; post-hook only; check `IsForbidden()`.

| Fact | Source |
| --- | --- |
| Blizzard designed the Menu system for AddOn use: generators, initializers and responders run through `securecallfunction`, and its descriptions keep their lists in "secure" containers (`SecureTypes.CreateSecureArray`, `CreateSecureFunction`), so an AddOn's callback cannot taint the code around it. The guide says AddOns can add items anywhere in a menu without tainting the other items' handlers | verified (Blizzard source): `Menu.lua` lines 1 to 4, 1138 to 1228; guide, "Taint" |
| Menu frames come from a pool and are never released. On acquire, Blizzard mixes the description's style mixin onto the pooled frame (`Mixin(proxy, menuMixin)`) and calls its `Generate()`. On release it calls `SetToDefaults()`, which Blizzard's comment says discards every value change since `Init` | verified (Blizzard source): `Menu.lua`, `ResetMenu`, `SecureGenerate`, `AcquireMenu` |
| So a VCL-themed menu needs a style mixin of ours, whose functions Blizzard copies onto its own frame while the menu is open, and whose `Generate` adds and paints textures on that frame. Even with the reset, this is a write of our values onto a Blizzard frame, which ADR-0016 forbids | verified (Blizzard source) for the mechanism; ADR-0016 for the rule |
| A per-item font needs an initializer that calls `SetFont` on the item's font string (Blizzard's region, read from the button) and `AttachFontString` for a note. The item buttons are pooled and later reused by Blizzard's own menus (unit menus, chat menus) | verified (Blizzard source): guide; `MenuVariants.CreateFontString` |
| Whether a region that AddOn code changed spreads taint to a later Blizzard menu that reuses the frame | unverified (probe S5, only if we ever take this path) |
| VCL's painter keeps per-region state in a weak side table and repaints on theme changes (ADR-0030). Painting Blizzard's pooled regions would keep them in that table and repaint them after they return to the pool | verified (local): `Core/Paint.lua`, ADR-0030 |
| The old `UIDropDownMenu` still loads but is the taint-prone system the Menu API replaced | verified (Blizzard source); research 01 |

Taken together: the plain Blizzard look is low risk; a themed look with per-item fonts means writing onto, or painting, Blizzard's pooled frames.

## 3. Combat behaviour

| Fact | Source |
| --- | --- |
| `Menu.lua`, `DropdownButton.lua` and `MenuUtil.lua` contain no combat-lockdown check. Menus and dropdowns are not protected frames; Blizzard's unit menus open in combat | verified (Blizzard source): searched for `InCombatLockdown` |
| Our own popup is our own unprotected frames. Showing, hiding, anchoring and `SetFont` on them work in combat, like the VaultUI window (window spec section 3.9) | verified (local): window spec; unverified in the client for the popup itself (probe S3) |
| `GLOBAL_MOUSE_DOWN(button)` is a documented event, flagged `SynchronousEvent`. Blizzard's menu manager uses it to close menus when a press lands outside every open menu | verified (Blizzard source): `bun run api GLOBAL_MOUSE_DOWN`; `Menu.lua`, `HandleGlobalMouseEvent` |
| `ScriptRegion:IsMouseOver()` has no combat restriction. It takes secret arguments only from untainted code (we pass none) and returns a secret only for a region with secret anchoring (ours has none) | verified (Blizzard source): `bun run api IsMouseOver` |
| A setting changed from the Select in combat restyles every widget on the next frame, as today | verified (local): window spec section 3.9 |
| Nothing the Select changes is a protected attribute, so nothing needs `VCL.AfterCombat` | verified (local) |

## 4. Escape

| Fact | Source |
| --- | --- |
| Blizzard registers an Escape handler at priority `Menu` (2) that closes every open menu and consumes the key (`Menu.GetManager():HandleESC()`). It runs before the AddOn priorities, and as Blizzard code it works in combat | verified (Blizzard source): `Blizzard_Game/Shared/Game.lua`, `Blizzard_GameMenuEsc.lua` |
| The VaultUI window's `Keys.GameWantsEscape()` already returns true while `Menu.GetManager():IsAnyMenuOpen()` is true, so with a Blizzard menu open the key goes to the game, which closes the menu and leaves the window open | verified (local): window spec section 3.7; `Core/WindowKeys.lua` |
| Our own popup must catch Escape itself. The only way without a named frame, a Blizzard table or a hook is the window's way: `EnableKeyboard` and `SetPropagateKeyboardInput` on our own frame, off while `VCL.IsRestricted()` is true, because `SetPropagateKeyboardInput` does nothing during restrictions | verified (local): window spec section 3.7; verified (Blizzard source) for the API flags |
| Which keyboard-enabled frame gets a key first when two are shown (our popup at `FULLSCREEN_DIALOG`, the window at `HIGH`), and whether a frame that stops propagation hides the key from the other | unverified (probe S1). The spec does not depend on the answer: the window also closes an open VCL popup on Escape and keeps itself open |
| In combat and during restrictions our popup ignores Escape (the game menu opens and the list stays); a click anywhere outside the list closes it | verified (local) as a design consequence |

## 5. Styling limits of the Menu system

| Fact | Source |
| --- | --- |
| The trigger template draws Blizzard atlases. We could build the trigger from our own frames instead, because any `DropdownButton` frame works, but then the trigger is ours and only the open list is Blizzard's | verified (Blizzard source): `Mainline/MenuTemplates.xml`, `DropdownButton.lua` |
| The open list's look (background, inset, item padding) comes from the style mixin's `Generate`, `GetInset` and `GetChildExtentPadding`. Blizzard's own variants draw an atlas, a solid black, or (for tests) a random color. There is no colour or token parameter | verified (Blizzard source): `MenuTemplates.lua`, `MenuStyleMixin` and subclasses |
| Item text uses Blizzard's font objects; the hover highlight is a fixed texture with additive blending (`MenuVariants.CreateHighlight`) | verified (Blizzard source): `MenuVariants.lua` |
| The open list does not repaint when VCL's mode or style changes; it is rebuilt only when opened again | verified (Blizzard source) for the rebuild; verified (local) for VCL's repaint |
| On Forever the Camelot menu template adds gamepad focus and an `OnUpdate` script (Blizzard's own, running only while a menu is shown) | verified (Blizzard source): `Camelot/Menu.xml` |
| Blizzard_Menu is not in the headless test stubs; testing a Select built on it would need a fake Menu system | verified (local): `tests/stubs/` |

## 6. Per-item fonts in our own popup

| Fact | Source |
| --- | --- |
| `FontString:SetFont(file, height, flags)` returns `success` (a boolean). It is flagged `RequiresValidFontAsset`; an unknown file can raise an error or return false, so every call goes under `pcall` and both outcomes count as failure | verified (Blizzard source): `bun run api SetFont`; VCL's own rule in `Core/Paint.lua` |
| VCL already resolves a font family key with `VCL.Fonts.Path(key)`, which returns the game font and `false` for a disabled, unusable or unregistered family, so the Select can tell "not loaded" without trying the file | verified (local): `contracts/Fonts.lua` |
| `VCL.Fonts.Validate(path)` already tells "unknown" (`C_UIFileAsset.IsKnownFile` is false) from "refused" (`SetFont` failed) | verified (local): `contracts/Fonts.lua` |
| A font file copied in while the game runs stays unknown until a full restart, or perhaps until `/reload` (probe F2 is still open). This is the likely cause of the "Could not load" rows the owner saw | verified (local): research 18; unverified for the cause on the owner's machine |
| VCL's painter reports a font that fails once per session through `ns.Report`. A Select listing fonts that are expected to be missing should not report them | verified (local): `Core/Paint.lua` |

## 7. Recommendation

Build `VCL.Select` with our own popup, not Blizzard's Menu.

1. **The owner's requirement.** Each font drawn in its own typeface, with a "(not loaded)" note on failure, means per-item `SetFont` and an extra font string per item. With the Menu system that is code of ours on Blizzard's pooled frames. With our own popup it is ordinary painting of our own regions.
2. **Theming.** VCL widgets take every color from theme tokens and repaint on a mode change. The Menu system's list can only be themed by mixing our style onto Blizzard's frame (against ADR-0016), and it never repaints while open.
3. **Testing.** Our popup runs in the headless harness like Tabs and ScrollArea. The Menu system would need a fake.
4. **Cost.** The popup reuses Surface (`popover`), the Tabs trigger pattern for items, ScrollArea and the icons. It adds one event (`GLOBAL_MOUSE_DOWN`, only while open) and the window's keyboard rule.
5. **What we lose.** Escape in combat and during restrictions (the window has the same gap), gamepad navigation (out of scope, window spec section 1.2), and Blizzard's typed-letter navigation. The list closes on a click outside, on a pick, when its trigger hides or is disabled, and on Escape out of combat.

PLAN.md's "Select (on Blizzard's Menu)" and research 05's mapping of Select to `DropdownButton` become history; ADR-0054 records the change. If a later component needs a true context menu on Blizzard's own objects (a unit frame's right-click menu), `Menu.ModifyMenu` and `MenuUtil.CreateContextMenu` stay the right tools for that.

## Probes

| Id | Question | How |
| --- | --- | --- |
| S1 | With the VaultUI window and an open Select both keyboard-enabled, which gets Escape first, and does the window see a key the popup stopped? | Open a Select on the Fonts page, press Escape: the list closes and the window stays; press again: the window closes |
| S2 | Does `GLOBAL_MOUSE_DOWN`, registered by an AddOn frame only while the list is open, fire for presses on the game world and on Blizzard frames, in and out of combat? | Open a Select, click the world, then the minimap; then repeat in combat with a training dummy |
| S3 | Does the popup parented to `UIParent` at `FULLSCREEN_DIALOG` draw above the window and outside the page's ScrollArea clipping, at UI scales 0.64 and 1.0? | Fonts page, scroll so a Select sits near the bottom edge; open it; change the UI scale and repeat |
| S4 | Does `SetFont` on an unknown font file raise an error or return false on Forever? | `/run local f=UIParent:CreateFontString() print(pcall(f.SetFont,f,"Interface\\AddOns\\nope.ttf",12,""))` |
| S5 | (Only if the Menu path is ever revisited.) Does painting or re-fonting a pooled Blizzard menu item taint a later unit menu? | Not planned |

## Verification

Checked in the game on 2026-12-19, client 1.60.1 (71542), after a full client restart at 16:31:

| Finding | Tag |
| --- | --- |
| A core font the game knows can fail to load at login. The first library button painted during login (16:32:38) could not set Atkinson Hyperlegible Next Regular: `SetFont` under `pcall` raised an error or returned false (the report does not say which). The file was valid, matched its pin, and was reached through the dev link, and the arguments were valid (size 12, no flags) | verified (client), from Lightning Bug's report; verified (local) for the file, the link and the arguments |
| After login, the same call succeeds: `pcall(f.SetFont, f, <Atkinson path>, 12, "")` printed `true true` | verified (client) |
| So a failed `SetFont` at login is not proof that the file is unknown. Why the client refuses it then (fonts still loading during the loading screen, or another cause) is not known | unverified |
| S4 (an unknown file raises or returns false) is still open: this was a known file | unverified |

[ADR-0061](../decisions/ADR-0061-a-font-that-fails-to-load-is-tried-again-before-it-is-reported.md) makes the painter retry a failed font before it reports it.

## Open questions

- Why the client refuses a known font at login, and for how long. VCL's retries run 1, 2, 4 and 8 seconds apart (15 seconds in all); if a slow login outlasts them, the report comes back.
- Whether the client keeps its glyphs per font file or per file and size. A fresh client start showed a second failure: a `SetFont` that took and still drew no text (the selected nav tab's label on the first `/vui`; unverified why). [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md) warms every registered file at login at size 12 and repaints the first font strings to use each path 0.5 seconds later. That batch is per path, not per size: if the glyphs are made per size, the first use of a new size of an already used path is not repainted and could still draw empty. Not seen yet; watch for a label that is blank until the window repaints.
  - **Update 2026-12-19 (seen, and what we now believe).** It was seen: after a fresh client start the owner found most nav labels empty (the ones not selected, drawn in Atkinson Hyperlegible Regular), and each showed once clicked and stayed readable (verified (client), the owner's report). A click sets `sansBold` on the selected label and then the regular font back. We now believe the client loads glyphs per (path, size, flags), or at least per size: something earlier in the session had used the regular file at another size, which closed its per-path batch, so the nav labels at their own size were never repainted (unverified: an inference from what was seen, and the same-font repaint is what fixed the selected label in ADR-0062). [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md) keys the first-use batch on (path, size, flags) and repaints a font string that was hidden when its batch ran once it shows (1-second polls, at most 60).
  - **What the game must confirm:** that the first `/vui` after a fresh start shows every nav label with no click, and that pages first opened later show theirs within about a second; whether glyphs are kept per size or per pixel size after the UI scale (a UI scale change would then make new pixel sizes that the size keys do not see); and whether a hidden font string loads its glyphs when it is laid out or only when it draws (which decides whether the wait for hidden strings matters). If labels still draw empty, the next step is a repaint that sets a different font and then the wanted one, as a click does (unverified).
- `VCL.Fonts.Validate` (the Fonts page's status rows) tries `SetFont` once, with no retry. A status checked during login could say a family is not loaded when it is. Not seen yet.
- The title bar's previous and next accent arrows (window spec section 3.3) are also "< >" choosers. ADR-0054 leaves them for the owner to decide; the spec proposes a default.
- Typing letters to jump to an item, and arrow-key navigation, are left out, as for the rest of the window (window spec section 1.2).

## Sources

- verified (Blizzard source), `.cache/wow-ui-source/Interface/AddOns/`: `Blizzard_Menu/Blizzard_Menu.toc`, `11_0_0_MenuImplementationGuide.lua`, `Menu.lua` (secure containers, `ResetMenu`, `SecureGenerate`, `AcquireMenu`, `HandleESC`, `HandleGlobalMouseEvent`, `IsAnyMenuOpen`), `DropdownButton.lua`, `MenuUtil.lua`, `MenuTemplates.lua` (`DropdownSelectionTextMixin`, `MenuStyleMixin` and subclasses), `MenuVariants.lua`, `Mainline/MenuVariants.lua`, `Mainline/MenuTemplates.xml`, `Camelot/Menu.xml`, `Compositor.lua`; `Blizzard_Game/Shared/Game.lua`; `Blizzard_GameMenuEsc/Blizzard_GameMenuEsc.lua`. API docs via `bun run api`: `GLOBAL_MOUSE_DOWN`, `ScriptRegion:IsMouseOver`, `FontString:SetFont`.
- verified (local): [research 01](01-wow-forever-platform.md) (`[Family]` on Forever, the Menu API row), [research 05](05-shadcn-base-ui.md) (Select parts and the earlier mapping), [research 18](18-fonts-and-a-font-manager.md) (unknown font files, probe F2), [the window spec](../plan/vaultui-window.md) sections 3.7 and 3.9, `addons/VaultComponentsLib/Core/Paint.lua`, `contracts/Fonts.lua`, ADR-0016, ADR-0030.
