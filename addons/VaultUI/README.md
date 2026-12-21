# VaultUI

A user interface suite for World of Warcraft: Forever. It will replace the core HUD (unit frames, cast bars, action bars, buffs, nameplates) with its own frames, restyle the rest of the interface, let you move any window, and accept plugins from other authors. Everything it draws comes from [VaultComponentsLib](../VaultComponentsLib/README.md), which it requires.

Status: early development (0.x). Today it holds the plugin kernel, the VaultUI style and the VaultUI window; the HUD modules follow the plan in the repository's `docs/plan/PLAN.md`.

## The VaultUI window

Type `/vui` to open the window, and `/vui` again (or its X at the top right, or Escape) to close it. The minimap's AddOns button has a VaultUI entry that does the same on a left-click, and VaultUI has a round button on the edge of the minimap too, made by the LibDBIcon library that most AddOns use, so minimap button collector AddOns can gather it: left-click opens or closes the window, right-click lists your modules and plugins, and you drag it to move it around the minimap. Hide it or lock its place on the About page or with `/vui minimap` ([ADR-0091](../../docs/decisions/ADR-0091-embed-libdbicon-for-the-minimap-button.md)). Drag the title bar to move the window; it remembers where you left it and which page you were on.

The window is drawn as a card in your accent color ([ADR-0063](../../docs/decisions/ADR-0063-the-vaultui-window-as-a-card.md)): a thin accent frame all round, a title bar shaded from the accent, light at the top and dark at the bottom ([ADR-0064](../../docs/decisions/ADR-0064-headings-header-gradient-and-mode-switch.md)); for bright accents such as yellows, oranges and greens the title bar is a bright shade with dark text instead, so it never turns muddy ([ADR-0066](../../docs/decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)), glowing accent lines under the title bar and the page controls, a page area a shade lighter than the navigation beside it, and a dark glow around it so it stands out from the game. All of it follows your Accent and Background colors and the mode.

The bar at the top switches the mode from any page: click the switch (a sun in light mode, a moon in dark mode). Colors are picked on the Appearance page, the first item in the navigation; the selected color in each grid is marked by four glowing corners (Corner Lock), which stay still when motion is reduced ([ADR-0065](../../docs/decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md)). The switch in the title bar is the only mode control: the Appearance page has no Mode row ([ADR-0066](../../docs/decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)).

When a page has two or more sections, their headings are listed under the page's name in the navigation, a little indented, while that page shows (other pages show only their own name). The selected page's row is filled with your Accent, Secondary and Tertiary colors, fading to black at its right end, darkened where needed so its label stays readable ([ADR-0066](../../docs/decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)). Click one to jump to that section. As you scroll the page, a thin mark in the navigation shows which section you are in. With the developer pages on, the navigation scrolls when the list is taller than the window; its scroll bar stays hidden until the pointer is over the navigation or you scroll it with the wheel ([ADR-0068](../../docs/decisions/ADR-0068-a-scroll-bar-that-shows-on-hover.md)). Other AddOns can open the window at a section with the `vaultui.openWindow` named command, for example `page = "appearance#motion"`; the section ids are listed in [contracts/VaultUI.lua](contracts/VaultUI.lua).

Every page title and section heading is drawn large, in the headings font, in plain white in dark mode and near-black in light mode ([ADR-0069](../../docs/decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md); before that, the headings were colored from your Accent to your Secondary to your Tertiary color, [ADR-0064](../../docs/decisions/ADR-0064-headings-header-gradient-and-mode-switch.md)). The title "VaultUI" in the title bar is drawn in the headings font too. A thin line under each heading fades in from black, runs through the same three colors and fades out again (in light mode it fades into the page instead of black) ([ADR-0066](../../docs/decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)).

The pages hold settings only; the examples are on the developer pages ([ADR-0088](../../docs/decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md)). **Appearance** sets the accent, secondary, tertiary and background colors by clicking a color in a palette grid (or typing a hex color), and under Motion turns on reduced motion; **Font Manager** picks VaultUI's fonts and manages the font list (below); **About** shows the versions, your modules and plugins, and the launchers (the minimap button's switches included), and resets the window's position.

**Developer pages** are for AddOn authors and testers, and are hidden until you turn on "Show developer pages" on the About page (saved for your whole account): Palette, Textures (the library's textures, and each texture pack, such as VaultUI Media's, under its own heading with its LibSharedMedia names), Gradients, Class colors, Media, Animation (plays each animation, and shows every bar effect, preset, bar texture and glow), Components (every VaultComponentsLib component in every state, all 15 Button variants included, and each text size with its size in units; `/vui gallery` opens it too), Icons (every icon of the icon sets VaultUI Media adds, at 16 to 64 units, tinted or in color; [ADR-0090](../../docs/decisions/ADR-0090-icon-sets-for-the-game-windows.md)) and Testing (a test error, the launcher's clicks, a test LibSharedMedia entry, the Probes section and the web look probes).

The window works in combat. Escape closes it out of combat only: during combat, Escape goes to the game as usual, and the window's X closes it. When a dropdown list is open, Escape closes the list first and the window stays; a click anywhere outside the list also closes it, in combat too.

## Fonts

VaultUI draws its text in **Atkinson Hyperlegible Next**, a font made to be easy to read, with Atkinson Hyperlegible Mono for code and IBM Plex Sans Condensed Bold for numbers on bars. Headings are drawn in **Fredoka** SemiBold, a rounded, friendly face ([ADR-0067](../../docs/decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md)); pick "Game default" under Headings to keep the game's own font. These four come with VaultComponentsLib. The optional **VaultUI Media** AddOn adds more: Source Sans 3, Lexend, Overpass, Public Sans, Fira Code (for code), Exo 2, Oxanium and Cinzel (for headings only). If you had chosen JetBrains Mono, which VaultUI Media no longer ships, VaultUI uses Fira Code instead. Fira Code's ligatures (such as `=>` drawn as one arrow) are not expected to show in game: the characters draw one by one.

The **Font Manager** page (right after Appearance):

- **Preview:** type your own sample text, set the size and the outline; every row follows at once.
- **Use for VaultUI:** four dropdowns, Body, Headings, Monospace and Condensed. Each lists the fonts that suit it, grouped, plus "Game default", and draws every font name in that font so you can see it before you pick; "Show all" lists every font. A font the game has not loaded shows its name in the window's own font with "(not loaded)". Body sets both the normal and the bold weight. Saved in your profile.
- **The font list,** grouped Clean, Condensed, Mono, Futuristic, Fantasy and From other AddOns, each font drawn in itself, with tags such as "No Russian letters" and "Headings only". A switch turns one of our fonts off, or hides another AddOn's font from VaultUI's dropdowns. VaultUI follows at once; other AddOns see a change after `/reload`, so the page then shows a Reload button. A font that cannot be shown says why on two lines instead of a sample. The usual one is "Not loaded yet: quit and restart the game": the game finds new font files only when it starts, so after installing or updating VaultUI Media while the game runs, quit fully and start it again (`/reload` is not enough).

To use a font of your own, add it with any AddOn that registers fonts with LibSharedMedia. It is listed under From other AddOns, and "Show all" offers it in the dropdowns. The game does not let AddOns read your disk, so VaultUI cannot import font files itself.

Russian clients: the two Atkinson fonts and Fredoka have no Russian letters, so VaultUI uses the game's font for body text, code and headings until you choose Source Sans 3, Overpass, Fira Code or Exo 2 (from VaultUI Media). IBM Plex Sans Condensed has them, so numbers on bars keep it. Korean and Chinese clients keep the game's fonts: none of these fonts has their characters.

## Bar effects and glows

The **Animation** page (a developer page) has two more stages:

- **Bars:** every bar effect and preset of VaultComponentsLib at once, with a Level slider and a Ping button, and "Use my health" to drive them from your real health. Below, every bar texture with its name in other AddOns' menus (they come from VaultUI Media).
- **Glows:** every glow at once, on icons and on a small ground scene, with Intensity, Speed and a Gate switch that hides and shows them all. Flash repeats every 1.5 seconds so you can see it more than once.

An effect that cannot be shown says why, for example "Needs the media AddOn". Reduced motion stops the looping effects and turns the glows into a still border glow.

## Probes

The Testing page (a developer page) has a **Probes** section. "Run probes" runs the in-game checks a script can answer, such as whether the client accepts a new animation type or what alpha range a call takes, and prints pass, fail or "not run" with one line each, on the page and in chat. No probe changes a setting. The checks that need a person (looks, combat, files copied by hand) are in the repository's in-game checklist.

Below it, **Web look probes** check the library's default look: whether the focus ring is drawn as one nine-sliced outline around a 120 x 32 button (W-P1), whether a card's frame is a whole number of screen pixels at the current UI scale (W-P2; run it at `/console uiscale 0.64` and `1.0`), whether a held press keeps the "Press and hold" button small for 3 seconds (W-P3), and whether a ripple on a pill-shaped button is clipped (W-P4). W-P1, W-P2 and W-P4 also ask you to look: the corners, every side of the frame, and the ripple's edge. Under reduced motion W-P3 and W-P4 say "not run".

## Slash commands

| Command | Does |
| --- | --- |
| `/vui` | Opens or closes the VaultUI window |
| `/vui help` | Prints the version, the plugin API version and the list of commands |
| `/vui version` | Prints the version and the plugin API version, then VaultComponentsLib's version, style and mode |
| `/vui plugins` | Lists modules and plugins with their state |
| `/vui profile` | Shows the active profile; `/vui profile <name>` switches to another |
| `/vui accent <color>` | Sets the accent color: primary buttons, focus rings, the focused frame of inputs and dropdowns, outline and ghost buttons, switches and selected tabs |
| `/vui secondary <color>` | Sets the secondary color: secondary buttons and the secondary tint |
| `/vui tertiary <color>` | Sets the tertiary color: tertiary buttons and the tertiary tint |
| `/vui background <color>` | Sets the background color: backgrounds, panels, text and borders. `/vui surface` is the old name and still works |
| `/vui colors` | Lists the color families you can use |
| `/vui mode <dark, light or default>` | Sets the color mode, saved in your profile; `/vui mode` alone shows it |
| `/vui gallery` | Opens the Components page, every component in every state (a developer page) |
| `/vui minimap` | Shows the minimap button's state; `/vui minimap show`, `hide`, `lock`, `unlock` or `reset` (back to its first place, top left) |

## Colors and motion

VaultUI's colors come from the V2 Color Palette. Four settings choose them, all saved in your profile ([ADR-0062](../../docs/decisions/ADR-0062-window-and-style-feedback-round.md) added Secondary and Tertiary and renamed Surface to Background on screen):

- **Accent** (default `azure`) sets the primary and highlight colors (ADR-0023): primary buttons (their face, frame and shadow), focus rings, the focused frame of inputs and dropdowns, the tint of outline and ghost buttons, the switch's well and the selected tab. Success, info, warning and destructive buttons keep V2's own colors (forest, sky, amber and crimson).
- **Secondary** (default `strawberry`) colors secondary buttons and the secondary tint.
- **Tertiary** (default `purple`) colors tertiary buttons and the tertiary tint.
- **Background** (default `neutral`) colors backgrounds, panels, popups, text and borders. Its saved name is still `surface`, so profiles, macros and other AddOns that use that name keep working.

Each takes one of the palette's 30 color families, such as `amber`, `forest`, `azure`, `slate` or `rose` (`/vui colors` lists them all), or any hex color such as `#ff8800`. `/vui accent default` goes back to the default. Every VaultUI window updates at once, in both light and dark mode, and text is kept readable against its background whatever you pick, on hover and when pressed too.

A hex color becomes a full family of shades at that color's hue. Your color sets the hue, and its saturation peaks at the middle shade; the palette sets how light each shade is. So a very light or very dark hex color, such as `#ffff00` or `#123456`, looks darker or lighter on buttons than the hex itself. After a hex color, each command prints the color the buttons or backgrounds really use.

Change them on the window's Appearance page or its top bar, or with the slash commands. On the Appearance page, Accent, Secondary, Tertiary and Background each have a grid of the 30 families, each swatch painted with that family's middle shade (step 50); click one to use it, and hover it for its name. The chosen family is outlined and named beside the grid. The field beside the grid takes a hex color such as `#ff8800`, and Reset goes back to the default. The Palette developer page also has "Use as accent", "Use as secondary", "Use as tertiary" and "Use as background" buttons for the selected color. Other AddOns and buttons can use the named commands `vaultui.setAccent`, `vaultui.setSecondary`, `vaultui.setTertiary` and `vaultui.setBackground` with `{ color = "forest" }` (the last three since plugin API 0.3; `vaultui.setSurface` still works for the background).

The navigation's group headings ("Developer") are drawn larger, in the heading font, in plain white (dark mode) or near-black (light mode), with the same thin gradient line under it ([ADR-0069](../../docs/decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md)).

Two more settings, also saved in your profile:

- **Mode:** dark (the default) or light, with the switch on the top bar or `/vui mode`.
- **Reduce motion:** on the Appearance page, under Motion. Animations then jump straight to their end. By default it follows the game's own Options > Accessibility > Motion Sickness setting, and changes with it at once. Once you set it there, your choice wins; click "Follow the game" to go back.

`/vui mode dark`, `/vui mode light` or `/vui mode default` sets the mode from chat and saves it the same way. `/vui gallery` opens the Components page (a developer page). `/vui version` also prints VaultComponentsLib's version, style and mode.

## Writing a plugin

A plugin is its own AddOn. Its `.toc` declares:

```text
## Dependencies: VaultUI
## X-VaultUI-Plugin: 1
```

While its files load, it registers once and keeps the handle it gets back:

```lua
local addonName, ns = ...

local vault = VaultUI.Register(addonName, {
    needs = { 0, 1 }, -- plugin API major 0, at least minor 1
    defaults = { showGreeting = true },
    OnEnable = function(handle)
        if handle.db.showGreeting then
            print("Hello from " .. handle.name)
        end
    end,
})

vault:RegisterEvent("PLAYER_TARGET_CHANGED", function(event)
    -- game events arrive through VaultUI's kernel
end)

vault:RegisterCommand("greet", {
    run = function(args)
        print("Hello, " .. (args and args.name or "you"))
    end,
})
```

Everything a plugin registers goes through its handle, so turning the plugin off removes all of it. A plugin that keeps erroring is turned off until the next reload, and its errors still reach your error catcher. The full API is described in `contracts/VaultUI.lua` and `Core/Kernel.lua`.

Plugin API 0.2 adds the named command `vaultui.openWindow`. It opens the window, at the page `args.page` names when there is one, and never closes it:

```lua
local VCL = LibStub("VaultComponentsLib-1.0", true)
if VCL and VCL.HasCommand("vaultui.openWindow") then
    VCL.RunCommand("vaultui.openWindow", { page = "appearance" })
end
```

The page ids are `appearance`, `fonts`, `about`, `palette`, `textures`, `gradients`, `classcolors`, `media`, `animation`, `components`, `icons` and `testing`. A developer page opens About instead while developer pages are off. The old id `motion` still opens Appearance at its Motion section, and `motion#bars`, `motion#presets`, `motion#bar-textures` and `motion#glows` open the same sections on the Animation page; `appearance#buttons`, `#sizes`, `#text` and `#surfaces` are gone and open Appearance at its top. These old ids are listed in [contracts/Deprecations.lua](contracts/Deprecations.lua) and stay until at least 2027-06-30 and plugin API 0.5 ([ADR-0088](../../docs/decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md)). A plugin that relies on the command asks for `needs = { 0, 2 }`; any other AddOn checks with `VCL.HasCommand`, as above.

Plugin API 0.3 adds the Style module's secondary and tertiary color settings (saved keys `secondary` and `tertiary`) and the slash commands `/vui secondary`, `/vui tertiary` and `/vui background` (`/vui surface` stays as an alias). A plugin that relies on them asks for `needs = { 0, 3 }`. VaultUI is unreleased, so these changes stay within plugin API 0.3.

VaultUI needs VaultComponentsLib contract 0.8. It checks for the library functions it uses when it loads; with an older library it says the library is too old and the window stays shut.

## License

MIT. See the repository's `LICENSE`. The V2 Color Palette data ships inside VaultComponentsLib under its own license, and the fonts in VaultComponentsLib and VaultUI Media keep their own licence, the SIL Open Font License 1.1.
