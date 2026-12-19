# ADR-0044: One slash command, /vui, and none in the library

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** Owner, on an agent's recommendation ("Move all to /vui")
- **Related:** ADR-0013 (named `/vcl`), [ADR-0040](ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md) (this ADR amends its `/vcl gallery` and `/vcl mode`), ADR-0012, ADR-0034, [the window spec](../plan/vaultui-window.md)

## Context

A **slash command** is a word a player types in chat, such as `/vui`. An AddOn registers one by setting a `SLASH_<NAME>1` global and a function in `SlashCmdList`.

Until now there were two. VaultUI owns `/vui`: the window, plugins, profiles and colors. VaultComponentsLib, the component library, had `/vcl`: the library's version, the active style, a dark or light mode switch for the session, and `/vcl gallery`, which opened the Components page of VaultUI's window (ADR-0040).

The owner's first look in game asked why there are two commands. The reasons to have one:

- VaultComponentsLib is a standalone library. Other AddOns may embed and use it without VaultUI. Most libraries register no slash command at all; a library that does adds a word to every player's chat, whether or not they know the library is there.
- Players found `/vcl` anyway and used it. Its mode switch did not save, while the Appearance page's did, so the same setting behaved two ways.
- `/vcl gallery` only worked with VaultUI loaded, because the gallery is a VaultUI page.
- One command is simpler to learn and to document.

## Decision

We will register no slash command in VaultComponentsLib. `Core/Slash.lua` and its `.toc` line are removed, and `SLASH_VAULTCOMPONENTSLIB1` leaves `.luacheckrc`. This is part of contract 0.7, which has not been released, so no deprecation period applies (ADR-0034 covers released surfaces).

The library's developer surface is its functions: `VCL.VERSION`, `VCL.GetGlobalStyle`, `VCL.SetMode` and `VCL.GetMode`, and the named command `vaultui.openWindow` that VaultUI registers. `VCL.SetMode` stays a session-only switch: it does not touch any saved setting.

We will move what `/vcl` did to VaultUI's `/vui`:

- `/vui version` (and `/vui help`, which starts with it) prints a second line: VaultComponentsLib's version, the active style and the mode.
- `/vui mode [dark|light|default]` sets the mode through the Style module's `Style.Set("mode", ...)`, so it is saved per profile, like the Appearance page. With no word it shows the mode and its usage. An unknown word is refused with a message, and a message says so while the Style module is off.
- `/vui gallery` opens the window at the Components page with `ns.Window.Open("components")`. While developer pages are off, the window opens at About, which names the refused page and says how to turn developer pages on (window spec section 3.6).

Every new chat line is a locale key, listed in section 8 of the window spec.

## Consequences

- Players learn one command. The mode behaves the same from chat and from the window.
- AddOns that use VaultComponentsLib without VaultUI have no chat command for it; their authors read the version and mode from the functions above.
- `/vcl style` printed the live widget count. That count is internal (`ns.Widget.Count`), so `/vui version` does not show it. It can be added to the public API later if a page or command needs it.
- ADR-0040 stays accepted; its index row notes that its `/vcl gallery` and `/vcl mode` lines are amended by this ADR. ADR-0013, which named `/vcl`, is already superseded by ADR-0023.
- Docs, checklists and specs that told someone to type `/vcl` now say `/vui`. Old work log entries stay as they were.
- The in-game checklists use `/vui mode light` and `/vui mode dark`, which now save. A tester who ends on light mode keeps it after a reload.

## Alternatives considered

- **Keep `/vcl` as a developer-only command.** Lost: it keeps two commands, players find and use it anyway, and its mode switch would still disagree with the saved setting.
- **Keep `/vcl` as an alias that forwards to `/vui`.** Lost: it still takes a chat word for a library, and the library would have to know about VaultUI's commands.
