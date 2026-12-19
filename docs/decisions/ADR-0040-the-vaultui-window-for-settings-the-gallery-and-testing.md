# ADR-0040: The VaultUI window: settings, the component gallery and the in-game testing ground

- **Status:** Accepted
- **Date:** 2026-12-18 (revised the same day after two reviews; the spec's section 14 lists what changed)
- **Decided by:** The owner, 2026-12-18, on an agent's proposal (see "The owner's answers")
- **Related:** ADR-0008, ADR-0012, ADR-0013, ADR-0016, ADR-0017, ADR-0019, ADR-0021, ADR-0023, ADR-0025, ADR-0029, ADR-0034, ADR-0039, [the build spec](../plan/vaultui-window.md), [the in-game checklists](../agents/in-game-smoke.md)

## Context

The owner asked for three things on 2026-12-18:

- a close icon on Lightning Bug's window;
- no more installing other AddOns just to test our work;
- the VaultUI window, with pages that show the element being changed and update live as the player changes it. The window doubles as our testing ground.

Where things stand:

- **Settings are slash commands.** `/vui accent`, `/vui surface` and `/vcl mode` change the look, and nothing shows the result except the widgets that happen to be on screen. PLAN Phase 4 plans "VaultUI's own window"; Phase 2 plans `/vcl gallery`; Phase 1 plans VaultLab, a dev-only AddOn that does not exist yet; Phase 8 plans a developer-mode setting, off by default.
- **The in-game checklists lean on chat and on other AddOns.** The "Textures, gradients, class colors and libraries" checklist uses `/run` and `/dump` lines, a test global, nine paste-in snippets, a broker display AddOn, another LibSharedMedia AddOn and a class-color AddOn. The "Colors" checklist judges the colors on Lightning Bug's six buttons.
- **VaultComponentsLib has one component, Button,** and no icons. A window needs a surface, text, a close icon, navigation, scrolling and a few controls.
- **A texture file added to an AddOn is unknown to the client until it restarts** (`Core/Textures.lua`; unverified on Forever). A player who updates and only types `/reload` would not see an icon drawn from a new file.
- **The rules that bind any answer:** never write onto Blizzard frames or into Blizzard's tables, post-hook only, respect combat lockdown (ADR-0016); behaviour props are functions or named commands (ADR-0008); never copy DaylightUI, EllesmereUI or Blizzard code (ADR-0019, ADR-0021); public surfaces are versioned and additions are minor (ADR-0034); Lua 5.1, Interface 16001.

Closing a window with Escape is the hard part on Forever. Checked against the Blizzard source at the pin and `bun run api`:

- `UISpecialFrames` needs a named global frame and a write into a Blizzard table (ADR-0016 rule 2).
- Blizzard's Escape handler list (`RegisterGameMenuEscHandler`, Blizzard_GameMenuEsc) is a plain local table that the function fills with `table.insert` and then sorts. A call from AddOn code would leave tainted entries that every later Escape press reads before it shows the game menu.
- Those handlers run in priority order. Popups, menus, casting and targeting, and Blizzard's Help, Settings, Edit Mode, Report and clock windows come before the slot for AddOns; bags and character panels close after it.
- `Frame:SetPropagateKeyboardInput` is restricted while the client's AddOn restrictions are on (combat, encounters, keystones, PvP matches): it then does nothing, and raises no error. `Frame:GetPropagateKeyboardInput` reads the flag and has no restriction. `Frame:EnableKeyboard` is documented as protected, like `EnableMouse`; research notes 15 and 99 read that flag as "blocked on protected frames only", which a probe confirms for ours.
- `C_RestrictedActions.IsAddOnRestrictionActive` always returns false while `ADDON_RESTRICTION_STATE_CHANGED` is being dispatched (its documentation says so). Code that checks restrictions inside that event sees none, even while another restriction is still on. VaultComponentsLib's `AfterRestrictions` queue checks inside that event today.

## Decision

We will build one VaultUI window, in VaultUI's core, made only of VaultComponentsLib components. It holds the player's settings and a set of developer pages that show every part of the library live. It is the component gallery and the testing ground. The build spec is [docs/plan/vaultui-window.md](../plan/vaultui-window.md); this ADR fixes the choices it follows.

### The window

- It is **core, not a module.** It lives in `addons/VaultUI/Core/Window.lua`, with its Escape handling in `Core/WindowKeys.lua` and page layout helpers in `Core/WindowKit.lua`. Modules can be turned off; the window that will one day turn them on and off cannot be. Core code may call a module's functions, as `Core/Slash.lua` already calls the Style module.
- It is built the first time it opens, never at load. Its events go through `ns.Events` with its own owner and error guard.
- It is 880 by 580 UI units, not resizable in this version, clamped to the screen, at `HIGH` strata (a strata is a drawing layer; Lightning Bug and Blizzard's dialogs sit above it at `DIALOG`), and raised when clicked.
- A 44-unit title bar holds the name, the version, a small theme bar (previous and next accent color, and Dark or Light) and a close icon button. The theme bar is there on every page, so a developer page can be watched while the colors change. Below the title bar: a vertical navigation list on the left and the current page on the right. Each page has a fixed header, a fixed band of controls and a scrolling body of live examples.
- The title bar is the drag handle. The position and the last page are saved account-wide in `VaultUIDB.global.window` when a drag ends or the page changes, checked when read, and need no change to the saved-variables schema. A window's place belongs to the screen, not to a profile.

### Developer pages and developer mode

- The pages come in two groups. For every player: Appearance, Motion and About. Developer pages: Palette, Textures, Gradients, Class colors, Media, Components and Testing.
- Developer pages show only while the account-wide "Show developer pages" switch on the About page is on. It is saved as `VaultUIDB.global.developerMode` and is off by default. This is PLAN Phase 8's developer-mode setting, built early; ADR-0034's deprecation warnings will read the same value.
- A developer page asked for while the switch is off (by a macro, a button or `/vcl gallery`) opens About instead, and About says how to see that page.

### Opening it

- A bare `/vui` opens or closes the window. That also gives a way to close it in combat.
- `/vui help` prints what a bare `/vui` printed before: the version and the commands. An unknown word still prints help.
- The launcher's left-click opens or closes the window (its tooltip says so); right-click still lists modules and plugins.
- A new named command, `vaultui.openWindow` (`args.page`: a page id, optional), lets buttons, macros and other AddOns open it. It never closes the window. Callers get nothing back from it: `VCL.RunCommand` only reports whether a command ran without an error.
- The command is an addition, so VaultUI's plugin API moves from 0.1 to 0.2. ADR-0034 lists VaultUI's named commands as a surface of their own; until that surface gets its own number, the plugin API number covers it, as `contracts/VaultUI.lua` already lists `vaultui.setAccent` and `vaultui.setSurface`. The page ids it takes belong to that surface: renaming or removing one follows ADR-0034's deprecation steps. `VCL.HasCommand("vaultui.openWindow")` is the check; no feature flag is added.
- An entry in Blizzard's Settings panel and a game-menu button wait for their own probes (PLAN Phase 4).

### Escape

We will handle Escape with the window's own keyboard input, which needs no global, no Blizzard table and no WoW hook:

1. The window turns keyboard input on only while it is shown and nothing is restricted, and only after it has turned key propagation on and read it back as on. ("Propagation" means a key the window receives also goes on to the game.) So the window never holds the keyboard while keys stop reaching the game.
2. Keyboard input turns off at once when combat starts or a restriction is about to start. It is turned back on one frame after combat or a restriction ends, never inside `ADDON_RESTRICTION_STATE_CHANGED`, and only when nothing is restricted then.
3. On Escape, the key goes on to the game when the game would use it before an AddOn: the player is casting, channelling or targeting a spell, or a Blizzard menu, popup or window whose Escape handler runs before the AddOn slot is shown (the spec lists them). Otherwise the window turns propagation off for that key, reads it back as off, and closes.
4. A focused text field handles its own Escape first: it gives up the focus.

In combat and during restrictions Escape opens the game menu and the window stays; the close icon and `/vui` still work. A game-menu key bound to anything other than Escape is not handled in this version. The rules depend on in-game probes (the spec's section 13). If the first probe fails, the window ships without Escape (an alternative below) behind one switch in `Core/WindowKeys.lua`.

VaultComponentsLib's restriction queue gets the same fix: it runs its queued calls one frame after a restriction changes, and only when nothing is restricted then.

### Pages

- Ten pages: the three for every player and the seven developer pages above.
- Each page names the checklist steps it replaces. Steps that need a protected frame, a Blizzard frame, another AddOn's own settings, a reload or a client restart stay manual; the spec lists them.
- The Testing page holds tools that do what a bug or another AddOn would: a test error, clicks on the broker launcher as a broker display would make them, and a texture registered straight with LibSharedMedia. The About page holds no test tools: it is for every player.
- **Page registration is internal in this version.** Pages call `ns.Window.AddPage(spec)` from files under `addons/VaultUI/Pages/`. Plugins cannot add pages yet. A public page API, with its own feature flag and a plugin API minor version, comes once these pages show which needs are stable, and needs its own ADR.

### Live updates

- VaultComponentsLib widgets and `VCL.Paint` regions repaint themselves on the next frame after any style, color or mode change. The previews need no code to follow the theme.
- A page's controls change their own examples at once with `widget:SetProps`, and change settings through the Style module.
- Controls read their values again each time their page shows, after a change in the theme bar, and after `/vui accent`, `/vui surface` or `/vui profile` (the slash code calls `ns.Window.Refresh()`). A change made by another AddOn through a named command shows at once in the examples, and in the controls the next time the page shows. A `vaultui.style.changed` hook point would close that gap later.

### Settings and saved variables

- The Style module gains two per-profile settings, `mode` ("dark" or "light", default "dark") and `reducedMotion` (default false). It applies them with `VCL.SetMode` and `VCL.Animate.SetReducedMotion` when it is enabled and when they change. `/vcl mode` stays a session-only switch for library developers.
- No new slash words or named commands for these two: the window calls the module directly so it can show errors inline.
- `VaultUIDB.global` gains `window` (position and page) and `developerMode`. Developer pages keep their other choices (the pack shown, a slider's value) for the session only.

### Localisation and combat

- Every string a player sees goes through VaultUI's locale table. The enUS strings are listed in the spec. Product names (VaultUI, VaultComponentsLib, Lightning Bug, LibSharedMedia) are not translated. VaultComponentsLib and Lightning Bug have no locale table, so their few new strings are English, like their others.
- The window is not secure, so it opens, moves, changes settings and plays its examples in combat. Only Escape is off in combat. Building it for the first time in combat is a probe.

### New VaultComponentsLib components, contract 0.7

We will add, each through the `new-component` skill's steps (contract, Base recipe, component file, spec, gallery entry):

- **Surface** (card, muted, popover, inset, window), **Text** (a font string widget), **Separator**, **IconButton**, **Switch**, **Slider**, **Input** (one line), **Tabs** (the tab list only, with a **TabsTrigger** recipe; segmented and navigation variants) and **ScrollArea**.
- **Not yet:** Icon as its own component, Stack, Checkbox, Select, Tooltip, Popover, Dialog, Toast, VirtualList and TabsContent. The window lays pages out with a small internal helper in VaultUI until a Stack can wrap Blizzard's layout frames (ADR-0013).

With them, all additions marked "since contract 0.7":

- `forceStates` on every component's props: states shown as always on, for galleries and previews. It changes the look only, never behaviour.
- An `iconSize` token scale (xs 12, sm 14, md 16, lg 20, xl 24); the part fields `size` (icon parts), `thickness` (Separator), `inset` and `gap` (Tabs).
- `VCL.IsRestricted()`: true in combat or while any AddOn restriction other than Chat is active, the condition `VCL.AfterRestrictions` waits for. Like the client's own check, it reads false inside `ADDON_RESTRICTION_STATE_CHANGED`; the contract says so.
- `VCL.TextureList(kind)` and `VCL.IconNames()`: copies of the library's texture entries and icon names, so galleries list them without hard-coding names.
- A `VCL.WidgetBase` contract class for what every widget has, because Text and Separator are a font string and a texture, not frames.
- Behaviour props follow ADR-0008: `onCheckedChange` and `onValueChange` (Switch, Slider, Input, Tabs) and `onSubmit` (Input) take a function or a named command.
- A value a widget owns (Switch's `checked`, the `value` of Slider, Input and Tabs) changes on the player's action, and then the widget calls back. These are not React-style controlled props; the contract says so.

To let several people build components at once, the Base recipes move to one file per component (`Styles/Base/<Name>.lua`, registered by `Styles/Base.lua`), and the contract's component types move to `contracts/Components/<Name>.lua`. Neither move changes the API. The `new-component` skill's text needs the same update, which only the owner can make (agents cannot write under `.claude/skills`).

### The gallery

The VaultUI window's Components page is the gallery. `/vcl gallery` runs `vaultui.openWindow` with `page = "components"` when that command exists, and otherwise prints one line saying the gallery needs VaultUI. VaultComponentsLib never depends on VaultUI.

### Icons and the close icon

- We will draw icons as strokes with the client's line regions (`Frame:CreateLine`), not as texture files: eight icons (`x`, `check`, `minus`, `plus` and four chevrons), each one or two strokes on a 24-unit grid, colored from the theme like text. Lines need no file, so an update shows them after a `/reload`, they use none of the texture budget, and they scale to any size. A probe checks how diagonal strokes look; texture icons are the fallback if they look poor.
- IconButton draws one of them. The VaultUI window's close button is an IconButton with the `x` icon.

### Lightning Bug

- With VaultComponentsLib loaded and new enough to have `VCL.IconButton`, the close icon is an IconButton (`x`, `neutral`, small) at the top right of the title row. `neutral` has its own fill, so it reads on Lightning Bug's own dark background in both modes.
- Otherwise Lightning Bug draws its own: a small button with two gold line strokes in an X, a hover fill and a "Close" tooltip. It needs no file and no Blizzard template.
- The bottom "Close" button goes; Copy takes its corner. Labels stay English, as in the rest of Lightning Bug, which has no locale table.
- It is built first: it needs nothing from the other parts of this change.
- Lightning Bug gets Escape later, with the same rules, once the window's Escape probe passes. It cannot use VaultUI's code, because it must work alone.

## Consequences

- The owner tests colors, textures, gradients, class colors, media, motion and every component from one window, live, without other AddOns, `/run` lines or a test global. Most of two in-game checklists collapse into "open this page and look"; the spec lists the steps that stay manual.
- Players see three pages unless they turn on developer pages.
- Third-party authors get nine more components, eight icons and three helpers, all versioned in contract 0.7. That is more public surface to keep stable and to document.
- VaultUI's core grows by three files and a `Pages/` folder. Pages are core code, so each page runs under its own error guard: a page error shows a short message on that page instead of breaking the window.
- Escape rests on probes. If they fail, the window closes only with its icon and `/vui`, as Lightning Bug's does today.
- Queued calls in `VCL.AfterRestrictions` run one frame later than today after a restriction ends.
- No new texture files: the texture budget does not change. New Lua files may still need one client restart (research 08: whether `/reload` picks up new files on Forever is unverified).
- The IconButton tooltip uses `GameTooltip`, as the launcher already does; a probe checks that hovering it in combat taints nothing.
- VaultLab shrinks to what must never ship: secure-frame probes, a simulated `CUSTOM_CLASS_COLORS`, and taint experiments.
- The owner updates the `new-component` skill text for the new file layout.

## Alternatives considered

- **Escape through `UISpecialFrames`.** The standard trick. Rejected: it needs a named global frame and an insert into Blizzard's table, which taints the code that closes all windows (ADR-0016 rule 2).
- **Escape through `RegisterGameMenuEscHandler`.** Blizzard's own route. Rejected: the handler list is a plain table filled and sorted by the caller, so a call from AddOn code taints the Escape chain for every later key press.
- **No Escape at all.** Safe and simple, and what Lightning Bug does today. Kept only as the fallback if the probes fail: closing a settings window with Escape is what players expect.
- **Turning keyboard input back on inside `ADDON_RESTRICTION_STATE_CHANGED`.** Rejected: the restriction check always reads false there, so the window could turn its keyboard on while the client refuses to turn propagation on, and then swallow every key, movement included.
- **`C_RestrictedActions.GetAddOnRestrictionState` instead of waiting a frame.** Not chosen: what it returns during that event is not documented, and waiting one frame works whatever it returns.
- **The window as a module.** Rejected: a player could turn off the window that turns modules on and off.
- **A window component in VaultComponentsLib (Dialog) hosting the pages.** Deferred: the library ships components, not VaultUI's windows (ADR-0013). Dialog comes later with focus and Escape rules of its own, informed by this window's probes.
- **A separate `/vcl gallery` window owned by the library.** Rejected: it would duplicate the window, and the library has no locale table. One gallery, in VaultUI, opened by a named command.
- **VaultLab as the testing ground.** Rejected for now: it does not exist, and the owner asked for one window. It keeps the tests that must never ship.
- **Developer pages for every player.** Rejected: they crowd a settings window, and the Testing page raises errors on purpose.
- **Test tools on the About page.** Rejected: About is for every player, and a "Send a test error" button there would light the bug for players who press it.
- **A public page API now.** Rejected for now: these pages first, then a versioned API shaped by what they needed.
- **Previews through test styles.** Rejected: a widget cannot pick a style; only the global style or its host's fallback applies (`Style.Active`). Instance `parts`, `radius` and `shadow` go through the same resolver and painter, so previews use them.
- **Texture icons (32 by 32 files drawn by `scripts/textures.ts`).** Rejected for now: a new file is unknown until the client restarts, so after an update and a `/reload` the close icon would not show; they would also take about 33 KB of the 256 KB texture budget. Kept as the fallback if line strokes look poor.
- **Texture icons with a run-time check (`C_UIFileAsset.IsKnownFile`) and a drawn fallback.** Rejected: two ways to draw every icon, where one is enough.
- **Rotated plain textures for the X (`TextureBase:SetRotation`).** Rejected: whether it turns the drawn shape or only the image inside a fixed box is unverified (research 08), and a solid color looks the same in the second case.
- **Blizzard's close button template for Lightning Bug.** Rejected: its red art does not match Lightning Bug's window, and the template fixes the button's frame level at 510, above other dialogs.
- **Blizzard's red close art (`RedButton-Exit`) in our IconButton.** Rejected: it does not follow the theme.
- **A "×" glyph from a font.** Rejected: fonts differ (LibSharedMedia fonts may lack it), and glyphs sit on a text baseline, not centered in a box.
- **A hover outline on the Palette page's color grid.** Rejected: finding the cell under the pointer needs a check every frame. A click selects a cell instead.
- **React-style controlled props (`checked` with `defaultChecked`).** Rejected for now: every page would have to write each value back after each click. The widget owns its value and calls back; a controlled mode can be added later.
- **A CheckButton for Switch.** Rejected: a plain Button keeps the library's state model (hover, pressed, checked) in one place.
- **Saving the window position per profile.** Rejected: position belongs to the screen, and switching profiles should not move the window.

## The owner's answers

The owner accepted this ADR on 2026-12-18 and answered the open questions:

- **Developer pages:** hidden by default. They show after "Show developer pages" on the About page is turned on, which is saved for the account.
- **Scope:** build every unit, U0 to U14, in this round.
- **Escape to close:** ship it on, with the one switch in `Core/WindowKeys.lua` that turns it off if probe P1, P2 or P14 fails.
- **Icons:** line-drawn, as specified. Texture icons stay the fallback if probe P5 shows the lines look poor at small sizes.
