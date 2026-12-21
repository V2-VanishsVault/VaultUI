# ADR-0091: Embed LibDBIcon-1.0 for the minimap button

- **Status:** Accepted
- **Date:** 2026-12-21
- **Decided by:** Owner (switch the minimap button to LibDBIcon; download the official release; embed it unmodified despite the license conflict); agent (the wiring and the default position of 150 degrees, reversible)
- **Related:** [ADR-0019](ADR-0019-sources-policy-for-agents-and-contributors.md), [ADR-0021](ADR-0021-build-our-own-unless-noted.md), [ADR-0028](ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md) (amended), [ADR-0044](ADR-0044-one-slash-command-vui-and-none-in-the-library.md), [ADR-0089](ADR-0089-our-own-minimap-button.md) (superseded), [the build spec](../plan/settings-minimap-icons.md), [research 26](../research/26-minimap-game-windows-and-icon-sets.md), [THIRD-PARTY.md](../THIRD-PARTY.md)

## Context

ADR-0089 gave VaultUI a minimap button written as our own code (`Core/MinimapButton.lua`, commit 07c5963 on `feat/settings-pages-minimap-icons`). It was never released.

On 2026-12-21 the owner asked why the button was not built on LibDBIcon-1.0, the library most AddOns use for minimap buttons, and chose to switch to it.

What matters about LibDBIcon:

- **Button collectors find it.** Minimap button collector AddOns (the ones that gather every AddOn's minimap button into one bar or menu) look for frames named `LibDBIcon10_<name>`, or ask LibDBIcon for its list. An unnamed button of our own is invisible to them.
- **Players know how it behaves.** Drag around the rim, the same tooltip placement, the same lock and hide settings as every other AddOn's button.
- **It is small for us.** It is one Lua file of 20,532 bytes. It needs LibStub, CallbackHandler-1.0 and LibDataBroker-1.1, which we already embed (ADR-0021, ADR-0028), and it draws the LibDataBroker launcher object VaultUI already has.

What it costs:

- **Two global names.** It creates a named Button, `LibDBIcon10_VaultUI`, parented to `Minimap`, and one shared named GameTooltip, `LibDBIconTooltip`. Our rules avoid named frames. These two come from the library, not from our code.
- **Blizzard-style art.** The button uses Blizzard's tracking border and minimap background textures, not our themed ring and disc. It does not follow the accent color.
- **A hook on `Minimap`.** At load it calls `Minimap:HookScript("OnEnter")` and `("OnLeave")`, for its fade-on-hover option. `HookScript` is a post-hook, which our taint rules allow; the rule that only `Core/Hooks.lua` hooks Blizzard frames covers our own code, and the library is not ours to change.
- **An `OnUpdate` while dragging.** It sets one on drag start and clears it on drag stop, as ADR-0089 did.
- **A license conflict.** The CurseForge and WowAce project pages (<https://www.curseforge.com/wow/addons/libdbicon-1-0>, <https://www.wowace.com/projects/libdbicon-1-0>) state "Ace3 Style BSD". The release's own `LibDBIcon-1.0.toc` says `## X-License: All Rights Reserved`. The zip has no license file. There is no official source repository (`funkydude/LibDBIcon-1.0` on GitHub does not exist; mirrors are unofficial and out of date).

The owner approved downloading the official release from CurseForge (project 15552, file 9278071, v12.1.2, released 2026-10-21, author Funkeh, maintainer nebula169), and, told of the conflict, chose to embed it anyway and record both statements.

## Decision

### 1. Embed LibDBIcon-1.0 unmodified

- We will embed `LibDBIcon-1.0.lua` and `lib.xml` from the v12.1.2 release, byte for byte, in `addons/VaultUI/Libs/LibDBIcon-1.0/`, with a `NOTICE.md` that gives the source URLs, the version (LibStub minor 57), the CurseForge file id, the SHA-256 of the zip and of each file, the author and maintainer, "Changes: none", both license statements and this decision.
- The LibStub, CallbackHandler-1.0 and LibDataBroker-1.1 copies bundled in the zip are not taken. VaultComponentsLib's LibStub and CallbackHandler and VaultUI's LibDataBroker load first.
- `VaultUI.toc` lists `Libs\LibDBIcon-1.0\lib.xml` right after `Libs\LibDataBroker-1.1\LibDataBroker-1.1.lua`. Its `## X-License` line names the folder and both statements.
- Like every file in `Libs/`, it is skipped by luacheck, StyLua, the Lua parse and the forbidden-API scan, and the package build lists its `NOTICE.md` in the packaged `LICENSE`.
- **This amends ADR-0028**, whose "Not embedded: LibDBIcon" no longer holds. The AddOn compartment entry and the LibDataBroker launcher stay as ADR-0028 set them.

### 2. Which license we go by

- We treat the project pages' "Ace3 Style BSD" as the license that applies, by the owner's decision. We do not invent a license text: the NOTICE quotes the two statements and nothing more.
- Before the first release, the owner decides whether that risk is acceptable, as ADR-0028 asked for LibDataBroker's missing license. Asking the author to correct the `.toc` is one way to settle it.

### 3. `Core/MinimapButton.lua` becomes a thin layer

- At `PLAYER_LOGIN` it registers the LibDataBroker launcher object from `Core/Launcher.lua` (`Launcher.broker`, which carries the `.toc` icon, `OnClick` and `OnTooltipShow`) with `LibDBIcon:Register("VaultUI", object, db)`.
- The call is guarded: nothing happens when LibDBIcon, the launcher object or the saved variables are missing, and `Register` runs inside `pcall`, its error going to the error handler.
- We do not call LibDBIcon's AddOn compartment functions. `Core/Launcher.lua` registers with the compartment itself, so a second entry would be a duplicate.
- The public functions stay, so `/vui minimap` and the About page's switches work as before: `Angle`, `IsHidden`, `IsLocked`, `SetShown`, `SetLocked`, `Reset`, `Describe` and `Button`, plus `Register`. They write the saved table and call LibDBIcon's `Show`, `Hide`, `Lock`, `Unlock` and `Refresh`.
- Our own drawing, drag, shape and `OnUpdate` code is deleted, and so is ADR-0089's named `OnUpdate` exception: the only drag `OnUpdate` left is the library's. `Launcher.Icon()` goes back to a file-local function.

### 4. Saved settings and the default place

- `VaultUIDB.global.minimap` is LibDBIcon's own format: `minimapPos` (degrees, 0 right, 90 top), `hide` and `lock`. Still account-wide.
- **The default is 150 degrees** (top left). LibDBIcon's own default, 225, is where Forever puts the group finder eye (research 26, section 1). When `minimapPos` is absent at login, we set it to 150.
- LibDBIcon keeps a reference to the table and writes `minimapPos` while the player drags, so the table stays once made: `{ minimapPos = 150 }` is saved even when nothing changed. If the table is replaced, the next setting change points LibDBIcon at the new one (`Refresh`).
- ADR-0089's keys (`angle`, `hide`, `lock`) never shipped, so there is no migration. A developer's old `angle` is ignored.

## Consequences

- Button collector AddOns and players' habits work with VaultUI's button.
- About, `/vui minimap` and the public functions behave as before; the saved position key is `minimapPos`.
- VaultUI now has a third-party file that creates two global names and hooks `Minimap`. The window spec's "no new globals" test allows exactly those two.
- The button no longer follows the theme. A themed look later would use LibDBIcon's own `SetButtonBorder`, `SetButtonBackground` and `SetButtonIcon`, not a fork.
- A newer LibDBIcon in another AddOn wins through LibStub and draws our button too. Our layer uses only `Register`, `IsRegistered`, `GetMinimapButton`, `Show`, `Hide`, `Lock`, `Unlock` and `Refresh`.
- The repository carries a second library whose license is unclear. THIRD-PARTY.md and the NOTICE record it, and it is a release check.
- The headless specs load the real library against the stubs, which gained a default `Minimap`, `CreateFrame("GameTooltip", ...)`, `LockHighlight` and `UnlockHighlight`, and a `SetPoint` that replaces a point already set, as the game does.
- **What only the game can show:** the button's look and place at every Edit Mode minimap size, that it takes clicks above the map, that a button collector AddOn finds it, and that the `Minimap` hooks cause no taint.

## Alternatives considered

- **Keep our own button (ADR-0089).** Lost: collectors cannot find an unnamed button, and players expect LibDBIcon's behaviour.
- **Write our own button with a `LibDBIcon10_`-style name.** Lost: a fake name would pretend to be the library to collectors that ask the library for its list.
- **Embed LibDBIcon from an unofficial GitHub mirror.** Lost: there is no official repository, and the mirrors are out of date.
- **Wait for the author to settle the license.** The owner chose to embed now and record the conflict.
- **Use LibDBIcon's compartment functions.** Lost: VaultUI registers with the compartment itself; both would show two entries.
- **Keep LibDBIcon's default of 225 degrees.** Lost: Forever puts the group finder eye there.
