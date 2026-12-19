# ADR-0052: Remove font import from the Font Manager

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19 ("Let's remove the import function all together"), after an agent explained that an automatic folder scan cannot be done
- **Related:** [ADR-0047](ADR-0047-a-font-manager-page-with-reload-based-disable-and-typed-import.md) (this ADR supersedes its import part), ADR-0028, ADR-0034, ADR-0040, ADR-0046, [research 18](../research/18-fonts-and-a-font-manager.md), [the media spec](../plan/vcl-media.md)

## Context

ADR-0047 gave the Fonts page an import flow. The player copied a `.ttf` or `.otf` file into `Interface/AddOns/VaultUI_MyMedia/Fonts/`, restarted the game, and then typed the file name and a display name. VaultComponentsLib (VCL) checked the file and saved it in an `imports` list.

Typing a file name is friction. The owner asked whether VaultUI could scan the `VaultUI_MyMedia` folder and add new fonts by itself.

It cannot. AddOn Lua has no file system access: it cannot list a folder, read a file or open a file dialog (research 18). The game only knows a file when an AddOn's code names its exact path.

Two workarounds were considered:

- **Numbered slots.** The player names files `1.ttf`, `2.ttf` and so on, and VCL probes each path with `C_UIFileAsset.IsKnownFile`. This replaces typing a name with renaming a file, and it still needs a restart.
- **A desktop helper script.** A script outside the game lists the folder and writes a Lua manifest that the game loads. This means shipping and supporting a program that runs on the player's computer, outside WoW.

The owner rejected both and chose to remove import.

## Decision

We will remove font import completely. ADR-0047 stays in force for everything else.

What goes:

- `VCL.Fonts.Import`, `VCL.Fonts.RemoveImport` and the file name check behind them.
- The "import" font group and source, and the `VCL.FontImport` contract class. A field that only imports used (such as a "missing" flag) goes with it.
- The `imports` list in `VaultComponentsLibDB.fonts`. On load, if a saved table still has an `imports` field, VCL sets it to `nil`, so old data does not linger.
- The session bookkeeping for removed imports.
- In VaultUI: the import path, folder and key prefix in the fonts code, and the handling of `mymedia:` keys in the Style module. A saved style key that names a font that is no longer known falls back the same way any unknown key already does.
- On the Fonts page: the Import section, the "Imported" filter, the remove buttons, and their strings.
- Probe F3 (are loose files in a folder with no `.toc` known?) and its `VaultUI_ProbeF3` setup. It only decided where the drop folder went.

What stays:

- Enabling and disabling each of our fonts, as ADR-0047 describes.
- The "From other AddOns" list, read from LibSharedMedia-3.0 (LSM), and hiding those fonts in our pickers.
- The core fonts in VCL and the curated fonts in the VaultUI Media AddOn (ADR-0046).
- Probe F2 (is a newly added font file known after `/reload`?). It still matters for AddOn updates copied in while the game runs. Its wording no longer mentions import.

VCL contract 0.8 has never been released, so we amend 0.8 in place and do not bump it. ADR-0034's deprecation rules cover released surfaces only. The contract file stays at 0.8, and its spec matches the amended surface.

## Consequences

- The Fonts page is simpler, and there is nothing to type and no folder to explain.
- A player who wants their own font can still use one. Any AddOn that registers fonts through LSM, such as a SharedMedia pack, makes the font appear under "From other AddOns", where VaultUI can use it.
- Saved `imports` lists are dropped at the next load. A VaultUI style that chose an imported font falls back to the default font for that role.
- VCL's SavedVariables now hold only the `disabled` list.
- Probe F3 leaves the Testing page and the in-game checklist. Probe F9 (are files in an import folder with an out-of-date `.toc` still known?) only fed the import text, so it no longer decides anything.
- The media spec, the in-game checklist and the work log must stop describing import.

## Alternatives considered

- **Keep import by typed file name (ADR-0047).** Works, but the owner found typing a file name too much friction for players.
- **Numbered slots probed with `IsKnownFile`.** No typing, but players must rename files, and a restart is still needed. The owner chose removal.
- **A desktop helper script that writes a manifest.** Closest to a real scan, but it is a second program to ship, support and trust, outside the game. The owner chose removal.
- **Scan the folder from Lua.** Not possible: AddOn Lua cannot list files.
