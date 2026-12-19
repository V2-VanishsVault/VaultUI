# VaultUI

A user interface suite for World of Warcraft: Forever. It will replace the core HUD (unit frames, cast bars, action bars, buffs, nameplates) with its own frames, restyle the rest of the interface, let you move any window, and accept plugins from other authors. Everything it draws comes from [VaultComponentsLib](../VaultComponentsLib/README.md), which it requires.

Status: early development (0.x). Today it holds the plugin kernel, the VaultUI style and the VaultUI window; the HUD modules follow the plan in the repository's `docs/plan/PLAN.md`.

## The VaultUI window

Type `/vui` to open the window, and `/vui` again (or its X at the top right, or Escape) to close it. The minimap's AddOns button has a VaultUI entry that does the same on a left-click. Drag the title bar to move the window; it remembers where you left it and which page you were on.

The bar at the top shows your accent color as a swatch and switches the mode from any page: click the swatch ("Change colors") to open the Appearance page and pick colors there, and click Dark or Light to switch the mode.

The pages: **Appearance** sets the accent and surface by clicking a color in a palette grid (or typing a hex color), and the mode, with live examples of buttons and text in every state; **Fonts** picks VaultUI's fonts and manages the font list (below); **Motion** plays each animation, shows every bar effect, preset, bar texture and glow, and turns on reduced motion; **About** shows the versions, your modules and plugins, and the launchers, and resets the window's position.

**Developer pages** are for AddOn authors and testers, and are hidden until you turn on "Show developer pages" on the About page (saved for your whole account): Palette, Textures (the library's textures, and each texture pack, such as VaultUI Media's, under its own heading with its LibSharedMedia names), Gradients, Class colors, Media, Components (every VaultComponentsLib component in every state, all 15 Button variants included; `/vui gallery` opens it too) and Testing (a test error, the launcher's clicks, a test LibSharedMedia entry, the Probes section and the web look probes).

The window works in combat. Escape closes it out of combat only: during combat, Escape goes to the game as usual, and the window's X closes it. When a dropdown list is open, Escape closes the list first and the window stays; a click anywhere outside the list also closes it, in combat too.

## Fonts

VaultUI draws its text in **Atkinson Hyperlegible Next**, a font made to be easy to read, with Atkinson Hyperlegible Mono for code and IBM Plex Sans Condensed Bold for numbers on bars. Headings keep the game's own font. These three come with VaultComponentsLib. The optional **VaultUI Media** AddOn adds more: Source Sans 3, Lexend, JetBrains Mono, Exo 2, Oxanium and Cinzel (for headings only).

The **Fonts** page (right after Appearance):

- **Preview:** type your own sample text, set the size and the outline; every row follows at once.
- **Use for VaultUI:** four dropdowns, Body, Headings, Monospace and Condensed. Each lists the fonts that suit it, grouped, plus "Game default", and draws every font name in that font so you can see it before you pick; "Show all" lists every font. A font the game has not loaded shows its name in the window's own font with "(not loaded)". Body sets both the normal and the bold weight. Saved in your profile.
- **The font list,** grouped Clean, Condensed, Mono, Futuristic, Fantasy and From other AddOns, each font drawn in itself, with tags such as "No Russian letters" and "Headings only". A switch turns one of our fonts off, or hides another AddOn's font from VaultUI's dropdowns. VaultUI follows at once; other AddOns see a change after `/reload`, so the page then shows a Reload button. A font that cannot be shown says why on two lines instead of a sample. The usual one is "Not loaded yet: quit and restart the game": the game finds new font files only when it starts, so after installing or updating VaultUI Media while the game runs, quit fully and start it again (`/reload` is not enough).

To use a font of your own, add it with any AddOn that registers fonts with LibSharedMedia. It is listed under From other AddOns, and "Show all" offers it in the dropdowns. The game does not let AddOns read your disk, so VaultUI cannot import font files itself.

Russian clients: the two Atkinson fonts have no Russian letters, so VaultUI uses the game's font for body text and code until you choose Source Sans 3, JetBrains Mono or Exo 2 (from VaultUI Media). IBM Plex Sans Condensed has them, so numbers on bars keep it. Korean and Chinese clients keep the game's fonts: none of these fonts has their characters.

## Bar effects and glows

The **Motion** page has two more stages:

- **Bars:** every bar effect and preset of VaultComponentsLib at once, with a Level slider and a Ping button, and "Use my health" to drive them from your real health. Below, every bar texture with its name in other AddOns' menus (they come from VaultUI Media).
- **Glows:** every glow at once, on icons and on a small ground scene, with Intensity, Speed and a Gate switch that hides and shows them all.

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
| `/vui surface <color>` | Sets the surface color: backgrounds, panels, text and borders |
| `/vui colors` | Lists the color families you can use |
| `/vui mode <dark, light or default>` | Sets the color mode, saved in your profile; `/vui mode` alone shows it |
| `/vui gallery` | Opens the Components page, every component in every state (a developer page) |

## Colors and motion

VaultUI's colors come from the V2 Color Palette. Two settings choose them, and both are saved in your profile:

- **Accent** (default `amber`) sets the primary and highlight colors (ADR-0023): primary buttons (their face, frame and shadow), focus rings, the focused frame of inputs and dropdowns, the tint of outline and ghost buttons, the switch's well and the selected tab. Secondary, tertiary, success, info, warning and destructive buttons keep V2's own colors (strawberry, purple, forest, sky, amber and crimson).
- **Surface** (default `neutral`) colors backgrounds, panels, popups, text and borders.

Each takes one of the palette's 30 color families, such as `amber`, `forest`, `azure`, `slate` or `rose` (`/vui colors` lists them all), or any hex color such as `#ff8800`. `/vui accent default` goes back to the default. Every VaultUI window updates at once, in both light and dark mode, and text is kept readable against its background whatever you pick, on hover and when pressed too.

A hex color becomes a full family of shades at that color's hue. Your color sets the hue, and its saturation peaks at the middle shade; the palette sets how light each shade is. So a very light or very dark hex color, such as `#ffff00` or `#123456`, looks darker or lighter on buttons than the hex itself. After a hex color, `/vui accent` and `/vui surface` print the color the buttons or backgrounds really use.

Change them on the window's Appearance page or its top bar, or with the slash commands. On the Appearance page, Accent and Surface each have a grid of the 30 families, each swatch painted with that family's middle shade (step 50); click one to use it, and hover it for its name. The chosen family is outlined and named beside the grid. The field beside the grid takes a hex color such as `#ff8800`, and Reset goes back to the default. Other AddOns and buttons can use the named commands `vaultui.setAccent` and `vaultui.setSurface` with `{ color = "forest" }`.

Two more settings, also saved in your profile:

- **Mode:** dark (the default) or light, on the top bar or the Appearance page.
- **Reduce motion:** on the Motion page. Animations then jump straight to their end. By default it follows the game's own Options > Accessibility > Motion Sickness setting, and changes with it at once. Once you set it on the Motion page, your choice wins; click "Follow the game" to go back.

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

The page ids are `appearance`, `fonts`, `motion`, `about`, `palette`, `textures`, `gradients`, `classcolors`, `media`, `components` and `testing`. A developer page opens About instead while developer pages are off. A plugin that relies on the command asks for `needs = { 0, 2 }`; any other AddOn checks with `VCL.HasCommand`, as above.

## License

MIT. See the repository's `LICENSE`. The V2 Color Palette data ships inside VaultComponentsLib under its own license, and the fonts in VaultComponentsLib and VaultUI Media keep their own licence, the SIL Open Font License 1.1.
