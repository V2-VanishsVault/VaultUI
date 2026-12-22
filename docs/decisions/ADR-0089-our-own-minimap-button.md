# ADR-0089: Our own minimap button

- **Status:** Superseded by ADR-0091
- **Date:** 2026-12-21
- **Decided by:** Owner (a minimap button, amending ADR-0028's compartment-only choice), agent (the details, reversible)
- **Related:** [ADR-0015](ADR-0015-moving-frames-one-mover-per-kind-strategies.md), [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [ADR-0021](ADR-0021-build-our-own-unless-noted.md), [ADR-0028](ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md) (amended), [ADR-0029](ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md), [ADR-0044](ADR-0044-one-slash-command-vui-and-none-in-the-library.md), [ADR-0049](ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md), [ADR-0068](ADR-0068-a-scroll-bar-that-shows-on-hover.md), [ADR-0070](ADR-0070-our-own-unlock-mode-first-edit-mode-overlays-after-probes.md), [ADR-0088](ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md), [the build spec](../plan/settings-minimap-icons.md), [research 26](../research/26-minimap-game-windows-and-icon-sets.md), [the glossary](../glossary.md)

## Context

On 2026-12-21 the owner asked for a minimap button for VaultUI.

Where things stood:

- ADR-0028 embedded LibDataBroker but not LibDBIcon, the usual library for minimap buttons. The owner chose Blizzard's AddOn compartment (the menu behind the minimap's AddOns button) instead. The glossary's "minimap button" row says the same.
- VaultUI's launchers are the compartment entry and a LibDataBroker launcher, both in `Core/Launcher.lua`. VaultUI draws nothing of its own there.
- A button that is our own code is allowed by ADR-0021. It reverses ADR-0028's compartment-only choice, so it needs this ADR.
- On Forever the minimap is the shared `Minimap` frame, 198 by 198 units by default, scaled by Edit Mode's Size setting through its container. Blizzard does not define the community `GetMinimapShape` function. Things on or near the rim: the day and night frame at about 57 degrees, the group finder eye at 225 degrees, the zoom buttons at about 310 to 320 degrees, and a news button at about 185 degrees (research 26, section 1).
- Our Lua rules forbid an `OnUpdate` script per widget (a script the game runs every rendered frame). A button that follows the pointer around the rim needs per-frame updates while it is dragged.

## Decision

### 1. Our own button, no LibDBIcon

- We will write the button ourselves in `Core/MinimapButton.lua`, listed after `Core/Launcher.lua` in `VaultUI.toc`. No library is added, and ADR-0028's "not embedded: LibDBIcon" stands.
- **This amends ADR-0028:** VaultUI now has a minimap button as well as the compartment. The compartment entry and the LibDataBroker launcher stay. The glossary's "minimap button" row changes with this ADR: VaultUI has its own button, and the compartment entry too.

### 2. The frame

- An unnamed `Button` parented to `Minimap`, strata `MEDIUM`, fixed frame level 8, 31 by 31 units. No global name.
- Its art is a round dark disc, a ring and VaultUI's `.toc` icon (`Launcher.Icon()` exposes it), drawn with VaultComponentsLib's own white textures, tinted at run time (ADR-0029). No Blizzard border art. Hover brightens it.
- Clicks call `Launcher.Open`: left opens or closes the window, right lists modules and plugins, as the other launchers do. The tooltip is `Launcher.FillTooltip`, plus "Drag: move around the minimap" while it is unlocked.
- Parenting to `Minimap` itself, not its cluster or container, means the button follows any rescale, re-anchor or future restyle of the map, and hides when the map hides.

### 3. Position

- The position is an angle in degrees around `Minimap`'s centre, at radius `Minimap:GetWidth() / 2 + 10`. The width is read each time, never a constant.
- **The default is 150 degrees** (top left). It keeps clear of the group finder eye (225, which is also LibDBIcon's default), the zoom buttons (about 315) and the day and night frame (about 57).
- **Shape.** We read the community `GetMinimapShape` global only when it is a function, inside `pcall`. A non-string, secret or unknown answer means `"ROUND"`. Square, corner, side and tricorner shapes clamp the button to the square's edge in the right quadrants. We define no global, so other AddOns' minimap shapes are not ours to set.
- The button is created at `PLAYER_LOGIN`, after any AddOn that defines `GetMinimapShape` has loaded.

### 4. Drag, and the one `OnUpdate` exception

- `RegisterForDrag("LeftButton")`. On drag start we set an `OnUpdate` script on the button, and on drag stop we clear it. It runs only while the player holds the button down and moves it.
- **This is a named exception** to "no `OnUpdate` per widget". The button must follow the pointer every frame while dragged; a `C_Timer` ticker either lags (at 0.1 s) or runs as often as `OnUpdate` (at 0). The precedent is VaultComponentsLib's internal ticker, which is set only while a ticked scroll runs. No other VaultUI widget gets this exception from this ADR.
- Each step reads `GetCursorPosition`, the minimap's centre and its effective scale. If any value is nil or secret (`issecretvalue`), the step is skipped (ADR-0016).
- When locked, the drag scripts do nothing.

### 5. Saved account-wide

- `VaultUIDB.global.minimap = { hide, angle, lock }`. Each key is absent while it has its default (shown, 150, unlocked). This is the same pattern as `global.window` and `developerMode`.
- Account-wide, not per profile: the minimap is the same on every character, and a profile change should not move the button. No schema change: `DB.Load` keeps unknown global keys.
- The button is shown by default. It is part of the launchers, not a module, so ADR-0017's rule that a module ships off until its checklist passes does not apply. Its in-game checklist still has to pass before release.

### 6. Settings and commands

- About's Launchers section gets a line, "Minimap button: shown at 150 degrees" (or hidden, or locked), and two Switches, "Show minimap button" and "Lock its position".
- `/vui minimap` prints the state and usage; `/vui minimap show`, `hide`, `lock`, `unlock` and `reset` (back to 150 degrees). These are words under `/vui`, the one command (ADR-0044). No named command is added, so the plugin API does not change.

### 7. Combat

- `Show`, `Hide` and `SetPoint` on our own unprotected button are allowed in combat. Nothing protected is anchored to it.
- We do not move, hook or reparent `Minimap` or `MinimapCluster`. The cluster stays under Edit Mode (ADR-0015, ADR-0070).

## Consequences

- Players who look for a minimap button find one, as with most suites. Those who dislike it hide it from About or `/vui minimap hide`.
- One more frame on the minimap. It may overlap another AddOn's button at the same angle; the player can drag either.
- The `OnUpdate` exception is narrow and named. A reviewer can check it by looking for a matching clear on drag stop.
- Square-map AddOns that define `GetMinimapShape` are followed. If VaultUI later squares the minimap itself, it passes its own shape to the button through `ns` first.
- **What only the game can show:** that the button takes the mouse above the hybrid minimap and the day and night frame; that it stays on the rim at every Edit Mode size; that dragging is smooth; that `Minimap`'s width and centre are never secret; that the Forever map's mask is round.

## Alternatives considered

- **LibDBIcon.** Lost: another embedded library (ADR-0021 needs an exception ADR), and it names a global frame per button. The owner turned it down in ADR-0028.
- **Blizzard's `MiniMapButtonTemplate`.** Lost: it needs a named frame and Blizzard's border art, and it has no rim drag.
- **Per-profile storage as an internal module.** Lost: a profile change would move or hide the button, and the minimap is the same on every character.
- **A `C_Timer` ticker while dragging.** Lost: at a useful interval it lags the pointer; at 0 it is an `OnUpdate` by another name.
- **Default 225 degrees** (LibDBIcon's). Lost: Forever puts the group finder eye there.
- **Define `GetMinimapShape` ourselves.** Lost: a new global, and when another AddOn defines it too, the last one loaded wins.
- **Fade the button in only when the pointer is over the map.** Not asked for. It would need a `HookScript` on `Minimap` in `Core/Hooks.lua`.
- **Keep the compartment only.** The owner asked for a button.
