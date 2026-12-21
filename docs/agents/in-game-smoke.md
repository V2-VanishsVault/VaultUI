# In-game smoke tests

Some things only the game can show: how frames look, taint, combat lockdown, real secret values, load order and SavedVariables. Agents cannot start the game (the sandbox blocks it), so the owner runs a short session in game, and agents write the checklist beforehand and read the results afterwards ([ADR-0017](../decisions/ADR-0017-testing-and-verification-strategy.md)). A module is not enabled by default until its checklist has passed ([ADR-0005](../decisions/ADR-0005-replace-the-core-hud-with-vaultui-frames.md)).

Agents: the `in-game-smoke-test` skill writes checklists from the template below and reads the results back.

## Set up once

The game is installed at `/Volumes/FTL/Gaming/World of Warcraft/_forever_`, on the FTL drive, which must be mounted.

Link this checkout's AddOns into the game, so `/reload` loads what is on disk. In fish, from the repository root:

```fish
bun run dev:link --addons "/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns"
```

Or set the folder once and leave out `--addons` from then on (`-U` keeps it across fish sessions):

```fish
set -Ux WOW_ADDONS "/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns"
bun run dev:link
```

- The owner runs this, not an agent: it writes outside the repository.
- The game loads whatever branch is checked out. Note the branch and commit at the top of the results: `git rev-parse --abbrev-ref HEAD; and git rev-parse --short HEAD`.
- `bun run dev:unlink` removes the links again. A real folder of the same name in `AddOns` is never touched.

## Run a session

1. Start the game, or `/reload` if it is running. Log in to the character the checklist names.
2. **Load check.** No glowing Lightning Bug button, no error in chat. At the character select screen, the AddOns list shows our AddOns enabled and not "out of date".
3. **The checklist.** Do each step and note pass or fail, with a few words on anything odd.
4. **Combat pass,** when the checklist asks for one: fight a target dummy and repeat the steps in combat. Watch for "Interface action failed because of an AddOn" and for the bug button lighting up.
5. **Restricted content pass,** when secret values are involved: repeat inside a dungeon or raid, where combat data becomes secret.
6. **Taint log,** only when taint is suspected: `/console taintLog 1`, then `/reload` and repeat the steps. Turn it off afterwards with `/console taintLog 0`; the log grows fast.
7. **Finish with `/reload`.** The game writes SavedVariables only on `/reload` and logout, so this is what makes the results readable.
8. Tell the agent the session is done, with your pass or fail per step.

## Where results land

| What | Where | Who reads it |
| --- | --- | --- |
| Lua errors, blocked and forbidden actions, Lua warnings | `LightningBugDB`, in `WTF/Account/<account folder>/SavedVariables/!LightningBug.lua` under the game folder | The agent, through the `in-game-smoke-test` skill |
| `.toc` and XML load problems | `Logs/FrameXML.log` under the game folder | The agent |
| Taint events, when `taintLog` is on | `Logs/taint.log` under the game folder | The agent |
| Pass or fail per step | Your reply in chat | The agent, who records it in [`../WORKLOG.md`](../WORKLOG.md) and in the table at the end of this page |

**Privacy:** the account folder name, realm names and character names never appear in commands, output, docs or commits. Agents reach the SavedVariables file through a shell glob, so the folder name is never typed or printed. `LightningBugDB` itself never stores account names ([ADR-0014](../decisions/ADR-0014-lightning-bug-architecture.md)).

## Checklist template

Copy this for each feature. Keep it to 5 to 15 steps, each with the exact action and the result to expect.

```markdown
### <Feature> (<AddOn>)

- Branch and commit: <branch> @ <short commit>
- Setup: <AddOns enabled, character, where to stand, settings to change first>

| # | Do | Expect | Result |
| --- | --- | --- | --- |
| 1 | `/reload` | No glowing bug button, no chat errors | |
| 2 | <action or slash command> | <what you should see> | |
| 3 | <...> | <...> | |
| 4 | Fight a target dummy and repeat steps 2 to 3 | Same results; no "Interface action failed" | |
| 5 | `/reload` | Settings kept; still no errors | |

Notes: <anything odd, even when every step passed>
```

## Checklists

To run every checklist in one go, in an order that keeps restarts and AddOn changes to a minimum, follow [in-game-test-run.md](in-game-test-run.md). It cites each step's checklist, so results still land here.

Each feature with a checklist that will be re-run gets a section here, and a row in this table. "Last passed" is the date and commit of the last full pass.

A step with a page in its "Window page" column can now also be checked on that page of the VaultUI window (`/vui`; developer pages need "Show developer pages" on its About page). "Partly" means the page covers only part of the step. The "Do" column holds only what to do: copy a command from it exactly as shown, without the text around it. Keep doing the step as written until the window's own checklist has passed; the mapping is in section 4.0 of [the window spec](../plan/vaultui-window.md).

| Feature | AddOn | Checklist | Last passed |
| --- | --- | --- | --- |
| Foundation: first load of all three AddOns | All | [Foundation load](#foundation-load-all-three-addons) | Not run yet |
| BugGrabber blocked, turned off, back-fill | Lightning Bug | [Lightning Bug replaces BugGrabber](#lightning-bug-replaces-buggrabber-lightning-bug) | Not run yet |
| Another AddOn's wrapper in the error handler slot, `/lbug test` | Lightning Bug | [Another AddOn holds the error handler](#another-addon-holds-the-error-handler-lightning-bug) | Not run yet |
| Accent and surface from any family | VaultComponentsLib, VaultUI | [Colors from the V2 palette](#colors-from-the-v2-palette-vaultcomponentslib-vaultui) | Not run yet |
| Textures, blend modes, masks, shadows, gradients, class colors, animation, LSM, LDB, compartment, token sizes | VaultComponentsLib, VaultUI | [Textures, gradients, class colors and libraries](#textures-gradients-class-colors-and-libraries-vaultcomponentslib-vaultui) | Not run yet |
| The VaultUI window, its pages, Escape, the new components and icons, Lightning Bug's close icon | VaultComponentsLib, VaultUI, Lightning Bug | [The VaultUI window](#the-vaultui-window-vaultcomponentslib-vaultui-lightning-bug) | Not run yet |
| Fonts and the Font Manager, bar effects and presets, bar textures, glows, texture packs, the Probes section | VaultComponentsLib, VaultUI, VaultUI Media | [Fonts, bar effects, textures and glows](#fonts-bar-effects-textures-and-glows-vaultcomponentslib-vaultui-vaultui-media) | Not run yet |
| The Select dropdowns (Font Manager, gallery), the Appearance swatch pickers, the font list's status lines, the four AddOn-list icons | All four | [Dropdowns, swatch pickers and AddOn-list icons](#dropdowns-swatch-pickers-and-addon-list-icons-all-four-addons) | Not run yet |
| Lightning Bug's Report link and Clear all, reduced motion following Motion Sickness, the Motion page's scroll fix (now the Animation page) | Lightning Bug, VaultUI, VaultComponentsLib | [Report link, Clear all and Motion Sickness](#report-link-clear-all-and-motion-sickness-lightning-bug-vaultui-vaultcomponentslib) | Not run yet |
| The web look: button faces, hover, press and ripple, fields, switch, select, frames, the title bar swatch, probes W-P1 to W-P4 | VaultComponentsLib, VaultUI | [Web look](#web-look-vaultcomponentslib-vaultui) | Not run yet |
| First-use font labels, four color settings and their commands, graded nav headings, tinted bevels, the aluminium switch thumb | VaultUI, VaultComponentsLib | [Window and style round](#window-and-style-round-vaultui-vaultcomponentslib) | Not run yet |
| The window as a card: accent frame, title gradient, glowing dividers, no sidebar divider, body lighter than the sidebar, the dark-glow shadow, Appearance scrolling as one | VaultUI, VaultComponentsLib | [Window as a card](#window-as-a-card-vaultui-vaultcomponentslib) | Not run yet |
| Nav labels on a fresh client, headings on every page (plain white or near-black since ADR-0069), the title band in the accent's family, the icon mode switch | VaultUI, VaultComponentsLib | [Headings, header and mode switch](#headings-header-and-mode-switch-vaultui-vaultcomponentslib) | Not run yet |
| Section links in the sidebar, the section mark while scrolling, Corner Lock on the selected swatches, no title bar swatch, Marching Ants, Light Pillar and Flash on the shared ticker; since ADR-0066 the title band per hue, dark text on bright bands, the selected item's gradient, dividers under every heading, Corner Lock on all four pickers, no Mode row | VaultUI, VaultComponentsLib | [Section links and glows](#section-links-and-glows-vaultui-vaultcomponentslib) | Not run yet |
| Fredoka SemiBold headings, Overpass, Public Sans and Fira Code on the Font Manager, Fira Code's ligatures, the sidebar scroll bar shown on hover or the wheel and its fade | All four | [Fonts and the hover scroll bar](#fonts-and-the-hover-scroll-bar-all-four-addons) | Not run yet |
| Plain white or near-black headings with the gradient dividers kept, the title "VaultUI" in Fredoka | VaultUI, VaultComponentsLib | [Plain headings and the Fredoka title](#plain-headings-and-the-fredoka-title-vaultui-vaultcomponentslib) | Not run yet |
| Phase F0: the part model and contract 0.9 change no look; the Components page and the window look as before, with no errors | VaultComponentsLib, VaultUI, Lightning Bug | [Part model and contract 0.9](#part-model-and-contract-09-vaultcomponentslib-vaultui-lightning-bug) | Not run yet |
| Phase F1: shape probes SH1 to SH10 and HUD probes HD1 to HD14, run from `/vlab`, results pasted back with `/vlab report` | VaultLab | [VaultLab: F1 shape and HUD probes](#vaultlab-f1-shape-and-hud-probes-vaultlab) | Not run yet |
| Appearance with Reduce motion, Font Manager, the Animation and Icons developer pages, old page ids through `/vui`, the minimap button (drag, lock, hide, reset, shapes, combat), both icon sets with VaultUI Media on and off | All four | [Settings pages, minimap button and icon sets](#settings-pages-minimap-button-and-icon-sets-all-four) | Not run yet |

### Foundation load (all three AddOns)

- Branch and commit: the first commit on `main` (or the branch the agent names).
- Setup: `bun run dev:link` once (see "Set up once"). Enable VaultComponentsLib, VaultUI and Lightning Bug. Turn BugGrabber and BugSack off first, if they are installed; the next checklist covers them.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/reload` | No chat errors. No bug button (no errors yet). The AddOn list shows the three AddOns, not out of date, Lightning Bug with its bug icon | | |
| 2 | `/lbug status` | "catching errors itself" and session 1 or higher | | |
| 3 | `/run error("lightning bug test")` | The bug button fades in near the top right, glows and pulses, and plays a sound. Note which sound: the buzz, or the game's raid-warning sound | Testing | |
| 4 | Click the bug | The window opens: one problem, the plain-words line, the AddOn and place, the report below. The glow stops | | |
| 5 | Click Copy, press Ctrl+C (Command+C on a Mac), paste into the chat box (don't send) | The report text pastes, with `\|` shown as typed | | |
| 6 | Drag the bug somewhere else, right-click it, try to drag again | It moves, then says "button locked" and no longer moves | | |
| 7 | `/vui` and `/vui plugins` | `/vui` opens the VaultUI window, its title showing the version and plugin API 0.3 (About lists them too); `/vui plugins` prints "Style (module): enabled" | About | |
| 8 | `/vui version` and `/vui mode light`, then `/vui mode dark` | The VaultUI version, then a VaultComponentsLib line with its version, style and mode; Lightning Bug's window buttons change look with the mode | The theme bar or Appearance | |
| 9 | Fight a target dummy; during the fight, `/run error("in combat")` | The button updates; no "Interface action failed because of an AddOn" | | |
| 10 | `/reload`, open the window, click "Session / all" | The bug stays where you put it, locked; both test errors are listed with their counts | | |
| 11 | `/reload` once more | Done: the agent reads `LightningBugDB` and `VaultUIDB` | | |

Notes: also report whether the bug and its glow ring look right (both PNG), and whether anything printed in chat at login.

### Lightning Bug replaces BugGrabber (Lightning Bug)

- Branch and commit: the commit that adds `Replace.lua` (ADR-0022).
- Setup: install BugGrabber and BugSack and enable them, with Lightning Bug. Keep VaultComponentsLib and VaultUI enabled. For steps 9 to 11, make a test AddOn folder named `!!ErrTest` whose one Lua file calls `error("errtest at load")`; its name sorts before `!LightningBug`, so it loads first.

| # | Do | Expect | Result |
| --- | --- | --- | --- |
| 1 | `/reload` | One chat line: "BugGrabber is blocking Lightning Bug, so Lua errors aren't caught. Type /lbug replace to turn off BugGrabber and BugSack for every character and reload, or click the bug." The bug shows with a red "!" even with no errors | |
| 2 | `/lbug status` | One line: the version, "blocked:", why, and what to do | |
| 3 | Hover the bug, then click it | The tooltip explains the block. The window shows a notice band at the top with a "Turn off BugGrabber and reload" button. The text fits beside the button | |
| 4 | `/lbug warnings on`, then `/run TargetNearestEnemy()` near an enemy, then open the window | The blocked action is listed, and the notice still shows: blocked actions are caught even while BugGrabber blocks Lua errors | |
| 5 | Click the button once and wait about 4 seconds | The label changes to "Click again to confirm", then goes back by itself | |
| 6 | Click it twice | Chat: BugGrabber and BugSack turned off for every character. Record whether the UI reloads by itself. If it does not: chat says "the game didn't let Lightning Bug reload the UI. Type /reload to finish switching.", no new problem appears, the bug does not buzz, and the notice says to type /reload, with no button. Type `/reload` | |
| 7 | Open the AddOn list. Set its character dropdown to another character, then to "All" | BugGrabber and BugSack are off for every character | |
| 8 | `/lbug status` | "catching errors itself" | |
| 9 | Turn BugGrabber back on, `/reload`, then `/lbug replace` | It turns BugGrabber off and reloads in one step. Record whether the slash command reloads by itself | |
| 10 | With BugGrabber off and `!!ErrTest` enabled, `/reload` | The test error is listed once, with "First caught by the game's own error list, before Lightning Bug loaded." `/lbug status` says "1 read from the game's own error list at load." If it says the list "could not be read", AddOn code cannot read Blizzard's error frame here: report it | |
| 11 | `/run error("errtest at load")`, then open the window | A second problem appears with count 1: it comes from `/run`, not from `ErrTest.lua`, so it is a different place. The back-filled problem still shows 1: the game's own list was read once, at load, and is never read again | |
| 12 | Remove BugSack, enable BugGrabber, `/reload` | The chat line and `/lbug status` name only BugGrabber | |

Notes: report the exact chat lines, and for steps 6 and 9 whether the reload happened by itself. If the game blocks it, Blizzard may also show its own popup: report that too. Remove `!!ErrTest` afterwards.

### Another AddOn holds the error handler (Lightning Bug)

- Branch and commit: the commit that adds the `chained` mode and `/lbug test` (ADR-0038).
- Setup: BugGrabber and BugSack off. Lightning Bug enabled, with both Talents Forever and Macro Vault Pro enabled (step 5 needs both). Both load after Lightning Bug and put their own handler in the slot. Turn locals on first: `/lbug locals on`.

| # | Do | Expect | Result |
| --- | --- | --- | --- |
| 1 | `/reload` | No Lightning Bug chat line about the error handler. The old line "another AddOn replaced the error handler, so new errors may not reach Lightning Bug" must not appear | |
| 2 | `/lbug status` | The version, then "Another AddOn took over the error handler (first noticed when Forever Pixels: Macro Vault Pro and Talents Forever loaded)" (the AddOns' titles, as the AddOn list shows them, not their folder names), "Most AddOns that do this pass errors on", and the hint to type /lbug test | |
| 3 | `/lbug test` | First a line warning that the game's error window and other AddOns that log errors will see a test error. About a second later: "the test error arrived. Errors reach Lightning Bug through ...". If the game's error window is on, it shows the test error too: that is expected | |
| 4 | Open the window and select the test error | The plain-words line says it is a test error from /lbug test, not a bug. The status line under the title says "errors reach Lightning Bug through ...", in plain colour, not red | |
| 5 | Copy the test error (full). Read the first lines of its stack and its locals | The first line names Lightning Bug's `Slash.lua`, and the locals are not empty. Both AddOns pass errors on with a tail call, two in a row, and Lightning Bug adds two levels for that (ADR-0038). Report any line above Slash.lua, such as `(tail call): ?` or `[C]: ?` (the correction is too small), or a missing Slash.lua line (too big). Then turn one of the two AddOns off, `/reload`, and repeat steps 3 and 5: the same result is expected with one tail call | |
| 6 | `/run error("chain check")`, then `/lbug status` | The new problem appears. The status says "catching errors" and "through ..." | |
| 7 | Hover the bug | The tooltip says errors reach Lightning Bug through ..., in white | |
| 8 | Turn both AddOns off, `/reload`, `/lbug status` | "catching errors itself". `/lbug test` then says "the test error arrived: Lightning Bug catches errors itself" | |

Notes: report the exact names shown in steps 2 and 3. If step 3 says the error did not arrive with Talents Forever or Macro Vault Pro on, report which AddOns were enabled. Clear the test errors afterwards with `/lbug clear` if you like.

### Colors from the V2 palette (VaultComponentsLib, VaultUI)

- Branch and commit: the commit that adds `Palettes/V2/Palette.lua` (ADR-0023, ADR-0025, ADR-0039).
- Setup: the three AddOns enabled. This checklist uses Lightning Bug's window, the first window built from VaultComponentsLib widgets; the VaultUI window's Components page (a developer page) now shows the same examples (since ADR-0088 Appearance holds settings only). Force one error first with `/run error("palette test")`, then open the window and leave it open.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/vui accent` | "accent: azure" (the default since ADR-0062) | Appearance | |
| 2 | `/vui colors` | The 30 V2 families in V2's order, crimson to neutral, and a line about hex colors | Palette | |
| 3 | `/vui accent forest` | The Copy button (the primary button) turns green at once, without a reload. The gray buttons (Full / short, Session / all: the `neutral` variant, ADR-0039; the X at the top right is `neutral` too) and Clear all (destructive) keep their colors | Components | |
| 4 | Hover and press each kind of button in the window | Every button's fill visibly changes on hover and again on press, to a solid, darker or lighter shade (no see-through blend). Labels are crisp, with no dark smudge around the letters, and stay readable | Components | |
| 5 | `/vui accent #ffff00` | A second chat line names the color primary buttons use in this mode. The Copy button matches it, and its label is readable | Components | |
| 6 | `/vui background slate`, then `/vui surface #123456` (the old name, now an alias) | Chat confirms each color, as "background: ..." both times. Lightning Bug's window does not change: it draws its own background and border, and none of its buttons uses the surface colors. No Lua error | Appearance, partly | |
| 7 | `/vui mode light`, then try `/vui accent amber` and `/vui background amber` | Labels stay readable. Amber buttons have dark text in light mode | Components | |
| 8 | `/vui mode dark` | Back to dark mode (the mode is saved in the profile) | Appearance | |
| 9 | `/vui accent zinc` and `/vui accent amber-400` | An "Unknown color" line each time; nothing changes | Appearance | |
| 10 | `/reload` | Your accent and background stay | | |
| 11 | `/vui accent default` and `/vui background default` | Back to azure and neutral | Appearance | |

Notes: report any label that was hard to read, with the accent, surface and mode, and any family that looks wrong by eye even though it passes (try a pale one such as wheat, a dark one such as mahogany, and `#ffffff`). Also say whether `/reload` felt slower.

### Textures, gradients, class colors and libraries (VaultComponentsLib, VaultUI)

- Branch and commit: the commit that adds `Core/Textures.lua`, `Core/Region.lua`, `Core/Gradient.lua` and the `Libs/` folders (ADR-0027 to ADR-0032).
- Setup:
  - **Fully quit and restart the client** (not `/reload`), so the game knows the new TGA files.
  - Enable only VaultComponentsLib and VaultUI for steps 1 to 30, plus Lightning Bug to catch errors.
  - For step 7 install a broker display AddOn (a minimap-button or broker-bar AddOn). For step 8, another AddOn that embeds LibSharedMedia. For step 24, a class-color AddOn that sets `CUSTOM_CLASS_COLORS`.
  - Most steps paint one test texture. Make it once with this line (it creates a test global `VT`, which is fine in a test session):

```text
/run local f=CreateFrame("Frame",nil,UIParent) f:SetSize(200,50) f:SetPoint("CENTER") VT=f:CreateTexture() VT:SetAllPoints() VF=f V=LibStub("VaultComponentsLib-1.0")
```

The line also sets the test global `V` to the library, which the commands below use. After a `/reload`, run it again.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | Log in after the full restart | No Lua errors from `Libs/` (CallbackHandler, LibSharedMedia, LibDataBroker), `Core/Media.lua`, `Core/Textures.lua`, `Core/Paint.lua`, `Core/Animate.lua`, `Core/Gradient.lua`, `Core/Region.lua`, `Core/ClassColor.lua` or `Core/Launcher.lua` | | |
| 2 | `/dump LibStub("LibSharedMedia-3.0"):Fetch("statusbar","Blizzard")` and `/dump V.Media.HasShared()` | A texture path; `true` | Media | |
| 3 | `/dump LibStub("LibSharedMedia-3.0"):Fetch("statusbar","Vault Gloss")` | The path to `gloss.tga` | Media | |
| 4 | Open another AddOn's LibSharedMedia texture picker, if you have one | Vault White, Vault Gloss, Vault Noise and Vault Stripes are listed and draw (not green or black: that means an unknown file) | Media and Textures | |
| 5 | Click the minimap's AddOns (compartment) button | A "VaultUI" entry with its icon. Hover: three tooltip lines, the second "Left-click: open or close the window". Left-click opens or closes the VaultUI window; right-click lists modules and plugins | About, partly | |
| 6 | Open and close the compartment menu, then fight a target dummy using your action bars | No "Interface action failed because of an AddOn" blaming VaultUI | | |
| 7 | With the broker display AddOn | A "VaultUI" launcher appears; clicks behave as in step 5 | Testing, partly | |
| 8 | With the other LibSharedMedia AddOn enabled, `/reload`, then `/dump V.Media.List("statusbar")` | No errors; the list includes that AddOn's textures | Testing and Media | |
| 9 | `/run V.Paint(VT,{gradient={kind="linear",angle=0,stops={"white","black"}}})` | Black at the **top**, white at the bottom (confirms `SetGradient`'s vertical orientation). Note if it is the other way | Gradients | |
| 10 | `/run V.Paint(VT,{gradient={kind="linear",angle=90,stops={"white","black"}}})` | Black on the **right** | Gradients | |
| 11 | `/run V.Paint(VT,"$primary")`, then `/run V.Unpaint(VT)` | The amber primary color, then plain white again, with no gradient tint left | Gradients | |
| 12 | `/run V.Paint(VT,"pop/carnival")` | Smooth bands left to right, no gaps between segments | Gradients | |
| 13 | `/run V.Paint(VT,"rare-earth/weathered-dirt")` | Diagonal stripes, clipped exactly to the 200 x 50 box, nothing drawn outside it (tests masks on skewed quads) | Gradients | |
| 14 | `/run V.Paint(VT,"synthwave/black-hole")` | A roughly elliptical radial gradient, no seams. Say how visible the polygon edges are | Gradients | |
| 15 | `/run V.Paint(VT,"synthwave/coral-whirl-vortex")` | A conic sweep. Look for a seam or pinch near the center | Gradients | |
| 16 | `/run V.Paint(VT,"cyberpunk/digital-cluster")` | Three soft color blobs (right of centre, left, bottom right), the first CSS layer on top | Gradients | |
| 17 | `/run VF:SetSize(300,120)` with step 16 still painted | The pieces follow the new size (tests `OnSizeChanged` on the sizer) | Gradients | |
| 18 | `/run VT:SetDrawLayer("ARTWORK",6) V.Paint(VT,"synthwave/black-hole")`, then `/run VT:SetDrawLayer("ARTWORK",0) V.Paint(VT,"synthwave/black-hole")` | A two-color stand-in, no pieces (not enough sublevels left). Then, at sublevel 0, the full gradient returns | Gradients | |
| 19 | `/run V.Paint(VT,"$primary")`, then `/vui mode light`, `/vui mode dark`, `/vui accent forest`, `/vui accent default` | The texture follows each change within a frame | Gradients and the theme bar | |
| 20 | `/run V.Paint(VT,{texture="Vault Gloss",color="azure-50",blend="ADD"})`, then the same with `blend="MOD"` and the texture `"Vault Bevel Shade"` | `ADD` lightens what is behind; `MOD` darkens it. Note whether the layer's `alpha` changes the `MOD` result (it may be ignored) | Textures | |
| 21 | Snippets A, B, then C (below the table): a test style with gloss (ADD, 0.25), bevel-highlight and bevel-shade layers over a blue fill, then a red one | The same textures give a lit, bevelled look in both colors, with no colored art | Textures | |
| 22 | Snippets D, E, then F | Round corners of the same size at 120 x 32 and at 300 x 80 (tests nine-slice on a mask); then a pill shape | Textures | |
| 23 | Snippets G, H, then I (the button is 32 tall) | A soft falloff on all four sides, offset downward, no seams between corner and edge pieces, no darker band in the middle of the small button; gone with I. Then `/reload` to put VaultUI's own style back | Textures | |
| 24 | With the class-color AddOn: `/run V.Paint(VT,"class:player")`, then `/run V.Paint(VT,"class/player")`, then change your class color in that AddOn | Your class color, then a derived class gradient; both update after the change | Class colors, first half | |
| 25 | `/dump V.ClassColor("MAGE")` and `/dump V.ClassFiles()` | A color, and this client's class list | Class colors | |
| 26 | `/run V.Animate.Fade(VF,0,1,{duration="emphasis"})` | The frame fades in over about a third of a second and stays visible | Animation | |
| 27 | `/run V.Animate.Scale(VF,1,1.25)`, `/run V.Animate.Slide(VF,240,0)`, `/run V.Animate.Rotate(VT,360)` and `/run V.Animate.Color(VT,"white","crimson-50")` | Each plays. The color one tests the `VertexColor` animation type: if nothing happens and the texture just ends crimson, report it | Animation | |
| 28 | `/run V.Animate.SetReducedMotion(true) V.Animate.Fade(VF,1,0)`, then `/run V.Animate.Fade(VF,0)` | Alpha jumps to 0 at once, then to 1; no animation | Appearance (Motion section), Animation | |
| 29 | In combat: `V.Animate.Fade` on `VF` (it plays) and on a frame built from a secure template (nothing happens); then use your action bars | No "Interface action failed" | | |
| 30 | Paint a Blizzard texture (for example the player frame's portrait ring) with `"$primary"`, then `V.Unpaint` it, then fight a target dummy | The original color returns. No taint report in combat | | |
| 31 | In combat, paint a texture whose frame is protected with a multi-stop gradient, then resize that frame in combat if you can | A two-color stand-in in combat; the full gradient after combat; no "Interface action failed" | | |
| 32 | Look at Lightning Bug's window buttons and any VaultUI text | Button labels are 12 (small 10, large 14) and read comfortably; line spacing in wrapped text looks right (`SetSpacing`). Say if labels look too big or too small | Components | |
| 33 | `/reload` | Done; still no errors | | |

Snippets for steps 21 to 23, one chat line each. They make a test button below the centre of the screen and switch every VaultComponentsLib widget to a test style "T" until you `/reload`. Each was run headlessly first (2026-12-18).

A:

```text
/run V=LibStub("VaultComponentsLib-1.0") VB=V.Button(UIParent,{label="Test",width=120}) VB:SetPoint("CENTER",0,-80)
```

B:

```text
/run V.RegisterStyle("T",{components={Button={base={root={bg="azure-50",layers={{texture="gloss",blend="ADD",alpha=0.25},{texture="bevel-highlight"},{texture="bevel-shade"}}}}}}}) V.SetGlobalStyle("T")
```

C:

```text
/run V.RegisterStyle("T",{components={Button={base={root={bg="crimson-50",layers={{texture="gloss",blend="ADD",alpha=0.25},{texture="bevel-highlight"},{texture="bevel-shade"}}}}}}})
```

D:

```text
/run V.RegisterStyle("T",{components={Button={base={root={radius="md",mask=true}}}}}) VB:SetSize(120,32)
```

E:

```text
/run VB:SetSize(300,80)
```

F:

```text
/run V.RegisterStyle("T",{components={Button={base={root={radius="md",mask="full"}}}}})
```

G:

```text
/run V.RegisterStyle("T",{components={Button={base={root={shadow="surface"}}}}}) VB:SetSize(120,32)
```

H:

```text
/run V.RegisterStyle("T",{components={Button={base={root={shadow="floating"}}}}})
```

I:

```text
/run V.RegisterStyle("T",{components={Button={base={root={shadow=false}}}}})
```

Run A once per session before the others.

Notes: for steps 9, 10, 13 to 16, 20 and 22 to 23, a screenshot helps more than words. Report frame-rate drops while the gradients from steps 14 to 16 are on screen.

### The VaultUI window (VaultComponentsLib, VaultUI, Lightning Bug)

- Branch and commit: the commit that adds `Core/Window.lua`.
- Setup: **fully quit and restart the client once**: this change adds Lua files, and whether `/reload` picks up new files on Forever is unverified (research 08). No new texture files. Enable VaultComponentsLib, VaultUI and Lightning Bug only. Know a spell with a cast time and one with a targeting circle. Have a target dummy nearby.

| # | Do | Expect | Result |
| --- | --- | --- | --- |
| 1 | Log in | No Lua errors | |
| 2 | `/vui` | The window opens in the middle of the screen at Appearance: "VaultUI" with the version and plugin API 0.3, the theme bar, and the navigation with Appearance, Font Manager and About only (since ADR-0088) | |
| 3 | About: turn on "Show developer pages"; `/reload`; `/vui` | The navigation gains Developer: Palette, Textures, Gradients, Class colors, Media, Components, Testing. After the reload it is still on | |
| 4 | Hover the X at the top right, then click it | A "Close" tooltip and a hover fill; the X is crisp (P5); the window closes | |
| 5 | Click the minimap's AddOns button, then VaultUI: left-click, then right-click | Left-click opens or closes the window; right-click lists modules and plugins in chat; the hover tooltip says "Left-click: open or close the window" | |
| 6 | Drag the title bar near a corner, switch to Palette, `/reload`, `/vui` | It moves and stays on screen; after the reload it opens in the same place, at Palette | |
| 7 | Press Escape with the window open (P1) | The window closes and the game menu does **not** open. A second Escape opens the game menu | |
| 8 | With the window open, walk and turn with your movement keys (P1) | The character moves: keys still reach the game | |
| 9 | Start a cast, press Escape (P2) | The cast is cancelled; the window stays | |
| 10 | Pick a spell with a targeting circle, press Escape (P2) | Targeting is cancelled; the window stays | |
| 11 | Right-click your own portrait to open its menu, press Escape (P2) | The menu closes; the window stays. A second Escape closes the window | |
| 12 | Click in the accent field, press Escape twice | The first gives up the field's focus; the second closes the window | |
| 13 | `/reload`, start combat on a target dummy, then `/vui` (P3) | The window builds and opens in combat. Change the accent and switch pages: all works. Escape opens the game menu and the window stays. Close it with the X. No "Interface action failed because of an AddOn" | |
| 14 | After combat, `/vui`, walk, then Escape (P14) | Movement keys work at once; Escape closes the window again | |
| 15 | Open Components; click the theme bar's swatch, pick another accent on Appearance, go back to Components; switch Dark and Light | The swatch opens Appearance (the theme bar's arrows were removed by ADR-0057); the examples follow each change; the mode tabs show the current mode | |
| 16 | Appearance: type `forest` in Accent, then open Components | The examples on Components are green (the colors change as you type the last letter); neutral and destructive Buttons keep their colors; the hover and pressed columns differ clearly from rest | |
| 17 | Type `zinc`, press Enter; then `#ffff00` and Enter; then Reset | "Unknown color" under the controls, the field outlined in red, and nothing changes; then "Custom #..." under Accent names the yellow the buttons really get (the hex sets the hue only) and no swatch is outlined; Reset gives azure | |
| 18 | Click a few swatches in the Accent, Secondary, Tertiary and Background grids (ADR-0054, ADR-0062) | The outline and the family name follow each click, and the examples on Components follow | |
| 19 | Mode: Light; open `/lbug`; `/reload` | The window and Lightning Bug's buttons switch; after the reload the mode is still Light | |
| 20 | Components: look at the Text section | Each size's line names its size in units, 8 to 30, as listed; the 420-wide paragraph's line spacing reads comfortably; the error text is readable in both modes | |
| 21 | Animation: play each effect with each duration. Turn on Reduce motion on Appearance (Motion section), go back to Animation; Fade out, Fade in, Scale; `/reload` | Each plays as chosen. Rotate played once turns a calm quarter turn; with Repeat it turns about once every 1.6 s at Standard, around the tile's centre. With reduced motion, Fade out makes the tile vanish at once, Fade in brings it back at once, Scale does nothing. The Reduce motion switch is still on after the reload, and Animation's line says it is set on the Appearance page | |
| 22 | Palette: click a few swatches; "Use as accent", then "Use as secondary", "Use as tertiary" and "Use as background" | The outline moves to the clicked cell and the inspector line fills in; each button changes its color (Appearance shows it); the role table's hover and pressed swatches differ visibly from their fills | |
| 23 | Textures: drag Layer alpha in Blend modes | ADD lightens and MOD darkens; note whether alpha changes MOD | |
| 24 | Textures: Lighting, Masks (each corner choice, drag Width and Height), Shadows (each choice) | The blue and red boxes are lit the same way; corners keep their size as the box grows and Full is a pill, with no square corners and no seam where its two end caps meet; the shadows stand on a light backdrop in both modes, None, Surface and Floating are clearly different, and they fall off softly with no seams or dark band | |
| 25 | Gradients: each check tile; drag Width and Height; Unpaint | Each tile matches its caption, the sublevel-6 tile shows the stand-in; the pieces follow the size; Unpaint leaves plain white | |
| 26 | Gradients: Theme gradients, then step the accent and switch the mode with the theme bar | They follow the accent and the mode | |
| 27 | Class colors | Every class of this client with its localized name, color and gradient; yours marked "You"; the source line | |
| 28 | Media: each type | Entries draw (no green or black boxes); fonts show sample text or "missing"; borders draw or say "could not draw" (P12); Play plays a sound, or nothing: note which (P13) | |
| 29 | Testing: "Register a test entry", then Media, Status bars | "VaultUI Test Stripes" is listed and draws stripes | |
| 30 | Testing: "Send a test error"; "Broker right-click"; hover a broker button | Lightning Bug catches "VaultUI test error from the Testing page"; chat lists modules and plugins; the tooltip shows the launcher's lines | |
| 31 | Components: every section | Switch tracks are pills with round thumbs (not egg shapes); record whether the unchecked track stays visible on hover (headless contrast says it matches the card on hover); switches toggle, sliders drag, inputs take text and Enter, tabs select, the small scroll area scrolls on its own (P11); the event line updates; "Open About" goes to About | |
| 32 | Hover several icon buttons during combat, then use your action bars | No "Interface action failed because of an AddOn" (P7) | |
| 33 | With every page visited once, click ten Accent swatches on Appearance quickly | No visible hitch (P9) | |
| 34 | `/vui gallery`; then turn developer pages off on About and `/vui gallery` again | The window opens at Components; then at About, with "Turn on developer pages to see the Components page." | |
| 35 | About: "Reset window position" | The window returns to the middle | |
| 36 | `/lbug` | Lightning Bug's window has an X at the top right with a "Close" tooltip; it closes the window; Copy sits at the bottom right; no Close button at the bottom | |
| 37 | Disable VaultComponentsLib at the character select AddOn list, log in, `/lbug` | A gold X at the top right with a hover fill and a "Close" tooltip; it closes the window. Turn the library back on | |
| 38 | `/reload` | Done; no errors | |

Notes: say whether the icons look crisp at each size, diagonals included (P5), whether round thumbs and pills look round (P6), and how long the first open took (P9). The probe numbers (P1 to P14) are in section 13 of [the window spec](../plan/vaultui-window.md), with what to do if one fails. Report each probe's result, even when the step passed.

### Fonts, bar effects, textures and glows (VaultComponentsLib, VaultUI, VaultUI Media)

- Branch and commit: the commit that adds `addons/VaultUI_Media/` and `Core/Fonts.lua`.
- Spec: [vcl-media.md](../plan/vcl-media.md), section 12 (this list; its import steps were removed by [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md), so the numbers differ) and section 11 (the probes, with what each decides).
- Setup:
  - **Fully quit and restart the client.** This change adds font, texture and Lua files, and a new AddOn; the game only learns new files at start-up (probe F2 asks whether `/reload` is enough).
  - Enable VaultComponentsLib, VaultUI, Lightning Bug and VaultUI Media. Turn on "Show developer pages" on VaultUI's About page.
  - Have a target dummy nearby.

| # | Do | Expect | Result |
| --- | --- | --- | --- |
| 1 | Log in; look at the character select AddOn list too | No Lua errors. VaultUI Media is listed with its own icon (teal bars) | |
| 2 | `/vui`, open the Font Manager | Groups Clean to Fantasy; every sample drawn in its own font; no row says "Not loaded yet" (if one does, the client was not fully restarted); Cinzel tagged "Headings only"; the "Has ⌘" tag readable (the page's own font may draw ⌘ as a box: note it) | |
| 3 | Type in the preview box; move Size; pick each Outline (None, Outline, Thick) | Every sample and numbers line follows within the same frame; Thick draws a visibly thicker outline than Outline | |
| 4 | Body → Source Sans 3 | The window's body text and its bold text both change at once, and stay about the same apparent size | |
| 5 | Body → Game default | Friz Quadrata again | |
| 6 | Open the Monospace dropdown | Lists only mono families until "Show all" is on | |
| 7 | Turn Exo 2 off | The reload line and a Reload button | |
| 8 | Press the page's Reload button; open the Media page, Fonts | The UI reloads; Vault Exo 2 is gone from the font list | |
| 9 | Turn Exo 2 back on | Listed again on the Font Manager without a reload | |
| 10 | Disable VaultUI Media at the character select screen, restart | The Font Manager shows the three core families (Atkinson Next, Atkinson Mono, IBM Plex Sans Condensed Bold only); on Animation, media-only effects say "Needs the media AddOn"; the Textures page says no texture pack is loaded. Turn the media AddOn back on and restart | |
| 11 | Animation → Bars, Level at 100, 50, 30 and 10 | `redline` invisible at 50 and visible at 30 and 10; `brim` visible only at 100; `spectrum` changes color between 50 and 10; every looping effect visibly moves and none loops faster than once a second; no preset shows "Not shown: too many effects are running" | |
| 12 | Bars: bar textures at 1x and with the UI scale at its largest | No visible seam in any strip; each shows its LibSharedMedia name | |
| 13 | Bars: "Use my health", fight a dummy | `wake` shows a draining loss chunk after each hit; no Lightning Bug errors | |
| 14 | Animation → Glows; then drag Intensity and Speed from end to end | Every glow plays; world effects sit on the ground scene; `double-thump`, `star-scatter`, `pulse-ring` and `ground-rings` are invisible during their pauses and before their staggered start; Gate off hides all, on shows all; no hitch while dragging; the glow on the accent-coloured icon tiles is still visible | |
| 15 | Appearance → Motion: turn Reduce motion on, then open Animation | Loops stop and stay still; glows become a still border glow | |
| 16 | Turn Reduce motion off; then paste `/run local A=LibStub("VaultComponentsLib-1.0").Animate local t=UIParent:CreateTexture() t:SetSize(64,64) t:SetPoint("CENTER") t:SetColorTexture(1,1,1) A.Fade(t,0,.8,{startDelay=2}) A.SetReducedMotion(true) C_Timer.After(3,function()print(t:GetAlpha())end)` | A white square appears in the middle at once, without fading, and chat prints about 0.8 (a delayed fade lands at its end when reduced motion turns on during its wait). Then turn Reduce motion off again on the Appearance page (Motion section) and `/reload` to remove the square | |
| 17 | Textures page | The library's textures, then a "VaultUI Media" section with the pack's textures; bar strips show "LSM: Vault Bar …", masks and sprites "Not in LibSharedMedia"; the four text lines of each tile fit without clipping | |
| 18 | Testing → Probes → "Run probes" | Every probe prints pass, fail or "not run" with one line; G3's line is about the ring texture; F8 says "not run" (no public read yet). Copy the list into the work log | |
| 19 | Run the probes again in combat, on the first run after a `/reload` | The A4 line does not change the G3 and G4 results; no "Interface action failed" | |
| 20 | Paste `/run print("\226\140\152 C")` in chat; look at a "⌘ + C" hint where VaultUI shows one | Note whether the game font draws ⌘ (session 13's question); the `command` icon is crisp at each size | |
| 21 | The Hand probes (F2, F4 to F6, A2, A3, A5 to A8, G1, G2, G6, G7) when their feature is next | Write each result in the work log | |
| 22 | Fully restart the client, log in, wait 20 seconds, then `/lbug` ([ADR-0061](../decisions/ADR-0061-a-font-that-fails-to-load-is-tried-again-before-it-is-reported.md)) | No "could not load font" report from VaultComponentsLib; buttons in `/vui` and `/lbug` draw in the theme's font, not Friz Quadrata. If the report is back, note how long the login took | |
| 23 | `/reload` | Done; no errors | |

Notes: say how the fonts read at the smallest sizes, whether a font change keeps text about the same size (`fontNormalize`), and whether the restart line ("Restart the game to load new files") ever showed in chat, and for which file. A Russian client is not needed; if you have one, note which fonts the Font Manager marks "No Russian letters" and that IBM Plex Sans Condensed stays usable.

### Dropdowns, swatch pickers and AddOn-list icons (all four AddOns)

- Branch and commit: the commit that adds `Components/Select.lua`, `Core/Popup.lua` and `Kit.SwatchPicker`, and the new `Media/icon.png` files.
- Spec: [select-and-swatch-picker.md](../plan/select-and-swatch-picker.md), section 13 (this list) and [research 22](../research/22-select-dropdowns.md) (probes S1 to S4). Decisions: [ADR-0053](../decisions/ADR-0053-addon-list-icons-at-32-pixels-with-a-margin-and-new-glyphs.md) (icons) and [ADR-0054](../decisions/ADR-0054-a-select-component-and-a-palette-swatch-picker.md) (Select and swatch picker).
- Setup:
  - **Fully quit and restart the client.** The icons are changed files and the game reads files only at start-up.
  - Enable VaultComponentsLib, VaultUI, Lightning Bug and VaultUI Media. Turn on "Show developer pages" on VaultUI's About page.
  - Have a target dummy nearby.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | At character select, open the AddOn list | All four icons look smooth: round rings, no jagged steps, no ring cut off at the top or any edge (VaultComponentsLib's especially). Lightning Bug's bug sits on a green glow with a warm tail light, so it looks lit. VaultUI shows a vault door handle (a hub with three spokes) in a blue ring, not a shield. VaultComponentsLib shows a two-layer stack in purple; VaultUI Media three bars in teal | | |
| 2 | Log in | No Lua errors; no bug button | | |
| 3 | `/vui`, open the Font Manager, click the Body dropdown | A list below it in the window's colors; every font name drawn in its own font; a check by the current one; fonts the game has not loaded show "(not loaded)" | Font Manager | |
| 4 | Pick another font | The list closes; the dropdown shows the new font's name in that font; every VaultUI text changes at once | Font Manager | |
| 5 | Open Headings, Monospace and Condensed in turn | Each lists its fonts in groups, each drawn in itself; opening one closes the one before | Font Manager | |
| 6 | Open a dropdown, then click the game world; open it again and click the minimap (probe S2) | The list closes each time | Font Manager | |
| 7 | Open a dropdown and press Escape (probe S1) | The list closes and the window stays; Escape again closes the window | Font Manager | |
| 8 | Scroll so a dropdown sits low in the window, open it; then change the UI scale and repeat (probe S3) | The list opens above, not cut by the page edge, and draws above the window | Font Manager | |
| 9 | Fight a target dummy; during the fight, open a dropdown, pick a font, open it again, click outside | It opens, picks and closes; no "Interface action failed"; no Lightning Bug error. Escape opens the game menu in combat (expected); the list stays until a click outside | Font Manager | |
| 10 | After combat, open a dropdown, pick a font, open it again and press Escape | All work again as in steps 4 and 7 | Font Manager | |
| 11 | Open a dropdown, then type `/vui mode light` in chat and press Enter; open it again and type `/vui mode dark` (a click on the theme bar is a click outside, which closes the list first) | The list repaints in the new mode and keeps each font | Font Manager | |
| 12 | With "Show all" off, open the Body dropdown (a short list with no scroll bar) and turn the mouse wheel over the list | The list and the page behind it stay still; the list stays under its dropdown | Font Manager | |
| 13 | Read the font list | No "The game could not read this font file". A font that is not loaded shows two lines that say why, such as "Not loaded yet: quit and restart the game" and "The game finds new font files only when it starts." | Font Manager | |
| 14 | Open Appearance; click several swatches in the Accent grid; hover a few | The window's accent (the title band, the selected navigation row) changes at once (the Button examples are on Components since ADR-0088); the outline moves to the clicked swatch and the name beside the grid follows; each tooltip names its family | Appearance | |
| 15 | Click several swatches in the Background grid | Backgrounds change at once; the outline and the name follow; text stays readable | Appearance | |
| 16 | Type `#ff8800` in the Accent field, press Enter; then Reset | "Custom #..." under Accent and no outline; Reset brings back Azure, outlined | Appearance | |
| 17 | `/vui accent forest`, with Appearance open | The Accent outline moves to Forest | Appearance | |
| 18 | Open Components, the Select section; open each example; pick in each | The event line shows "Select: value = ..."; the disabled Select does not open; "Missing font" shows "(not loaded)"; "Disable all" disables the Selects too | Components | |
| 19 | Paste `/run local f=UIParent:CreateFontString() print(pcall(f.SetFont,f,"Interface\\AddOns\\nope.ttf",12,""))` (probe S4) | Prints whether an unknown file raises an error or returns false: copy the line into the work log | | |
| 20 | `/lbug` | No Lightning Bug errors from any step above | | |
| 21 | `/reload` | The fonts, accent and background you picked are kept; no errors | | |

Notes: report probes S1 to S4 by number, even when the step passed. Say how the icons look at the AddOn list's size, and whether any font's name is hard to read in its own font in the dropdown.

### Report link, Clear all and Motion Sickness (Lightning Bug, VaultUI, VaultComponentsLib)

- Branch and commit: the commit that adds `addons/!LightningBug/Report.lua` and `tests/LightningBug/clear_spec.lua`.
- Decisions: [ADR-0055](../decisions/ADR-0055-a-report-link-in-lightning-bug-for-a-prefilled-github-issue.md) (Report link) and [ADR-0056](../decisions/ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md) (Motion Sickness).
- Setup:
  - `/reload` is enough: no new texture or font files. `Report.lua` is a new Lua file; if `/reload` does not load it (the window has no Report button), fully quit and restart the client.
  - Enable VaultComponentsLib, VaultUI, Lightning Bug and VaultUI Media. Turn on "Show developer pages" on VaultUI's About page. Leave `/lbug button` at its default, `errors`.
  - Untick Options > Accessibility > Motion Sickness before you start, and have a browser open on a computer where you can sign in to GitHub. Steps 9 and 10 need a second character on the same account.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/reload`, `/vui`, open Animation (developer pages on) and look at the Bars stage, then `/lbug` | No Lightning Bug error from the Animation page (the Motion page before ADR-0088) (before this fix, the scroll effects raised one). The scrolling bar effects (`current`, `undertow`, `wavefront`, `barber`) still move, through their tiled fallback. In Glows, `marching-ants` and `light-pillar` have no fallback: note whether their dashes and noise stand still | Animation | |
| 2 | Testing → Probes → "Run probes" | A1 says fail: the game makes a `TextureCoordTranslation` but setting it up fails (no `SetOffset` on build 71542). It prints one line and raises no Lightning Bug error. Copy the A1 line into the work log | Testing | |
| 3 | Testing: "Send a test error"; open `/lbug` and select it | A Report button left of Copy; "Full / short" moves left of it; the copy hint does not overlap the buttons. `/run error("report test")` and select that problem (blamed on another AddOn or none): no Report button | Testing | |
| 4 | Select the test error again and click Report | The box shows one GitHub link, highlighted; the heading says it opens a bug report; the hint says Ctrl+C (Command+C on a Mac). Typing does not change it; selecting another problem, or Full / short, brings the report back | | |
| 5 | Press Ctrl+C (Command+C on a Mac) and paste the link into the browser's address bar | GitHub opens the Bug report form with the title, version, client and Lightning Bug output filled in. Record: did the AddOn dropdown take "VaultUI"? Was the Lightning Bug output textarea filled? If GitHub asked you to sign in, were the fields still filled after it? Do not submit | | |
| 6 | Read the pasted Lightning Bug output | No character or realm name (they show as `<me>`), no local variables, no counts or dates | | |
| 7 | In Lightning Bug's window, click Clear all | The list empties and the bug button hides | | |
| 8 | `/run error("after clear")` | The bug button shows again, glowing. `/lbug status` still counts every error this session | | |
| 9 | Log in on a second character of the same account; `/lbug`, "Session / all", and Report a VaultUI problem caught on the first character whose text names it, if there is one | The link shows `<me>`, not the first character's name | | |
| 10 | `/vui`, open Appearance's Motion section with Motion Sickness unticked | The Reduce motion Switch is off, its caption reads "Following the game's Motion Sickness setting.", no "Follow the game" button, the selected swatches' corners move | Appearance | |
| 11 | With Appearance open at its Motion section, tick Options > Accessibility > Motion Sickness | The Switch turns on and the swatch corners go still, with no `/reload`; no Lightning Bug error | Appearance | |
| 12 | `/reload`; before opening the window, look at a glow or an animation; then open Appearance's Motion section | Animations are already still; the Switch is on with the "Following the game" caption | Appearance | |
| 13 | Click the Switch yourself (off), then untick and tick Motion Sickness again | Your choice stays; the caption reads "Animations end at once instead of playing." and "Follow the game" shows | Appearance | |
| 14 | Click "Follow the game" | The Switch matches the game again (on) and the button hides. Record whether the Switch followed live in step 11 (`CVAR_UPDATE` passes the CVar's name) and whether both CVars exist: `/dump C_CVar.GetCVar("CameraKeepCharacterCentered")` and `/dump C_CVar.GetCVar("CameraReduceUnexpectedMovement")` | Appearance | |
| 15 | Untick Motion Sickness; `/reload` | Animations play; no errors | | |

Notes: say how the three buttons at the bottom right of Lightning Bug's window look together, and copy the A1 line and the two `/dump` lines into the work log. Report the three GitHub answers from step 5 even when the step passed.

### Web look (VaultComponentsLib, VaultUI)

- Branch and commit: the commit that adds `addons/VaultComponentsLib/Core/ButtonFace.lua` and the new face, thumb, well and ring textures.
- Spec: [web-look.md](../plan/web-look.md), section 10 (this list and probes W-P1 to W-P4). Decision: [ADR-0057](../decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md).
- Setup:
  - **Fully quit and restart the client.** This change adds 13 texture files and a Lua file; the game reads new files only at start-up.
  - Enable VaultComponentsLib and VaultUI (Lightning Bug too, to catch errors). Turn on "Show developer pages" on VaultUI's About page. Dark mode.
  - VaultUI's accent defaulted to amber when this list was written; since ADR-0062 it is azure, like the library's own default, so the faces are azure in the window. Have a target dummy nearby.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/vui gallery`, dark mode, look at the Button rows | Gradient faces with a bright glow at the bottom centre, a 2 px frame in a brighter shade of the tone, white labels | Components | |
| 2 | Move the mouse onto and off a primary (Default) button | A brighter face fades in over about a third of a second, and out again | Components | |
| 3 | Hold the mouse down on a primary button | It darkens slightly and shrinks a little; a light ripple spreads from the pointer, clipped to the rounded shape | Components | |
| 4 | Release | It returns to full size | Components | |
| 5 | Hover outline, outline-neutral, ghost and link buttons | Outline: a deeper primary tint; neutral: a lighter field; ghost: a primary tint with primary text; link: an underline. No purple anywhere | Components | |
| 6 | Click into an Input, type, then click elsewhere | A 2 px frame turns to the ring color with a soft 3 px ring around it; it returns when the Input loses focus | Components | |
| 7 | Toggle a Switch | A dark well in the accent color with a spun-aluminium thumb that slides (the silver dome before ADR-0062); the on well is brighter with a brighter frame. No flicker when the thumb stops | Components | |
| 8 | Open a Select | The trigger looks like the Input, with the soft ring flush around it while open, not touching the list; the list has a hairline ring and a shadow; rows hover in purple | Components | |
| 9 | Look at the window corners, the title and navigation separators, and a card | Rounded corners with a 2 px frame; separators as thick as the frames (since ADR-0063 the frame is 2 units of the accent, the separators glow and there is no navigation separator: see "Window as a card"); the nav Tabs' selected item has a bar on its left edge and bold text, with no purple | any | |
| 10 | Look at the title bar | No `< >` arrows; a 20 x 20 swatch left of Dark and Light. Hover it: the tooltip "Change colors" below it, and a ring-colored frame around the swatch (since ADR-0063 a frame in the title text's color that thickens on hover) | any | |
| 11 | Click the swatch | The Appearance page opens | Appearance | |
| 12 | Pick another accent (teal) | Every gradient face, tint, switch well and focus ring follows | Appearance | |
| 13 | `/vui mode light` and repeat steps 1, 5 and 7 | The same shapes; light tints and fields | Components | |
| 14 | Turn on Reduce motion (Appearance, Motion section), repeat steps 2, 3 and 7 | The hover face switches at once; no shrink, no ripple; the thumb jumps | Appearance, Components | |
| 15 | Turn Reduce motion off. Testing → Web look probes → "Run web look probes"; during W-P3 keep your eyes on "Press and hold"; then `/console uiscale 0.64`, run them again, and `/console uiscale 1.0` | Four pass lines each time (copy them into the work log). By eye: W-P1's focus ring has round 12-unit corners and no stretched corners; W-P2's card frame is even on every side at both scales; "Press and hold" stays small for the 3 seconds; W-P4's ripple is cut to the pill | Testing | |
| 16 | In combat (training dummy), hover and click window buttons | Faces, dim and ripple work; no "Interface action failed"; no Lightning Bug errors | any | |
| 17 | Scroll the gallery quickly | No visible stutter compared to before | Components | |
| 18 | Look at the Warning button next to the Default one, in dark and in light mode | A deep gold face with a muted gold glow, the same in both modes (the website's amber-40), not a bright yellow one | Components | |
| 19 | Look at an invalid Input (or set one invalid) without clicking into it | A destructive frame and a soft destructive ring around it even while it is not focused; clicking into it keeps the destructive ring | Components | |
| 20 | Look at a segmented Tabs row (the gallery) | Labels in the normal text color, not grey; the selected segment a clearly visible blue (or accent) fill, deeper than the outline buttons' tint | Components | |
| 21 | Hover W-P4's pill "Ripple" button on the Testing page | The brighter hover face is a pill too: no square corners past the round ends | Testing | |
| 22 | In dark mode with the accent set to gold (Appearance), press and hold an `outline-neutral` button | The label stays easy to read on the pressed field. In light mode, a pressed `outline-neutral` is a little darker than its hover, not lighter | Components, Appearance | |
| 23 | Open a Select inside a scaled frame (for example with `/console uiscale 0.64`, then open the Font Manager's Select) | The list's hairline frame and the lines between groups are one crisp pixel, the first time it opens | Font Manager | |

Notes: report probes W-P1 to W-P4 by number at both UI scales, even when the step passed. Say whether the faces look like the website's, whether the Switch's on and off states are easy to tell apart (the old 3:1 track rule no longer holds, ADR-0057). Link buttons use a slightly moved primary that keeps 4.5:1 on every page (ADR-0059): say if one is hard to read.

### Window and style round (VaultUI, VaultComponentsLib)

- Branch and commit: the commit that adds `addons/VaultComponentsLib/Media/Textures/thumb-brushed.tga` and `Kit.GradientText` in `addons/VaultUI/Core/WindowKit.lua`.
- Decision: [ADR-0062](../decisions/ADR-0062-window-and-style-feedback-round.md).
- Setup:
  - **Fully quit and restart the client.** This change adds four texture files and removes three; the game reads new files only at start-up. Step 1 also needs a fresh start.
  - Enable VaultComponentsLib, VaultUI and Lightning Bug. Leave every color at its default (`/vui accent default`, and the same for `secondary`, `tertiary` and `background`) before you quit. Dark mode.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | Right after the restart and login, `/vui` (the first time this session) | The selected Appearance tab shows its label at once, or within half a second; every other label is drawn. `/lbug` shows no "could not load font" report | Appearance | |
| 2 | Turn on "Show developer pages" (About); look at the "Developer" heading in the navigation | Clearly larger than the tab labels, in the heading font, each letter graded from amber through strawberry to purple | any | |
| 3 | Pick another accent (Appearance), then `/vui mode light`, then `/vui mode dark` | The heading's first letters follow the accent; it changes with the mode without reopening the window | Appearance | |
| 4 | In light mode, read the "Developer" heading with the default azure accent, then after `/vui accent amber` | Azure: every letter at its own color. Amber: every letter is still easy to read on the light background, because the amber starts darker than the amber buttons (it is darkened to 3:1). Note whether it looks too faint or too muddy. Then `/vui accent default` | any | |
| 5 | Look at the Appearance page's controls | Four color rows, Accent, Secondary, Tertiary and Background, each with its grid, field and Reset, then Mode (since ADR-0066 no Mode row: the title bar switch sets the mode); since ADR-0088 the Motion section follows, with no examples below | Appearance | |
| 6 | Click a swatch in the Secondary grid, then one in the Tertiary grid | The Secondary and Tertiary buttons (and their outline tints) on Components change; the outline and the name follow each click | Appearance, Components | |
| 7 | `/vui secondary forest`, `/vui tertiary #ff8800`, `/vui background slate` | Chat confirms each; after the hex, a second line says "Tertiary buttons use #..."; the window follows each | Appearance | |
| 8 | `/vui surface neutral`, then `/vui help` | The alias works and confirms as "background: neutral"; the help line lists accent, secondary, tertiary and background, not surface | | |
| 9 | Palette: click a swatch, then each of "Use as accent", "Use as secondary", "Use as tertiary" and "Use as background" | Each sets its color (look at Appearance) | Palette, Appearance | |
| 10 | Textures: the Lighting section, in dark mode and in light mode; choose a light fill and a dark one | The lit edges are a lighter tone of each box's color, not white; the shaded edges a darker tone, not black. The edges look part of the box | Textures | |
| 11 | Components: look at the Switches at real size, off and on, in dark mode and in light mode | A mid-gray metal disc, a light rim at the top left (not white) and a darker rim at the bottom right; the frame is visible. Note whether the rings show at 14 px (sm) and 17 px (md) | Components | |
| 12 | Toggle a few Switches and watch the thumb slide | No shimmer or crawling rings while it moves; no flicker when it stops | Components | |
| 13 | `/vui accent default`, `/vui secondary default`, `/vui tertiary default`, `/vui background default`; `/reload` | Back to azure, strawberry, purple and neutral; kept after the reload; no errors | Appearance | |

Notes: say whether the switch rings are visible at all at the real sizes, and whether they shimmer. Say how the graded heading reads in both modes, and if any label was missing after the restart, which one and for how long.

### Window as a card (VaultUI, VaultComponentsLib)

- Branch and commit: the commit that adds the Separator's `glow` variant (`addons/VaultComponentsLib/Styles/Base/Separator.lua`) and `Window.Chrome()` in `addons/VaultUI/Core/Window.lua`.
- Decision: [ADR-0063](../decisions/ADR-0063-the-vaultui-window-as-a-card.md).
- Setup: Enable VaultComponentsLib, VaultUI and Lightning Bug. No new texture files, so a `/reload` is enough. Default colors (`/vui accent default`, `/vui background default`), dark mode, "Show developer pages" on. Stand somewhere bright (snow, a sunny open zone) for steps 8 and 9, and know a dark place nearby (a cave, a building, or night).

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/reload`, then `/vui` | The window opens with a thin azure frame all round, even on every side, and rounded corners with nothing square poking past them. No Lightning Bug errors | any | |
| 2 | Look at the title bar | Shaded from the accent at the left to a deeper accent at the right. "VaultUI" and the version line read clearly at both ends. The X has an opaque face; the Dark and Light tabs and the swatch (with a light frame) stand out on the bar | any | |
| 3 | Hover the swatch, then the X | The swatch's frame thickens; the X shows its hover fill. Both readable on the bar | any | |
| 4 | Look under the title bar, and under the controls of Palette, Animation and Textures | A crisp accent line with a soft glow on both sides, not a wash. The glow fades near the ends of the line; note whether that looks deliberate or cut short. At the window's left and right edges the line does not brighten the frame noticeably | Palette, Animation, Textures | |
| 5 | Look at the edge between the navigation and the page | No line. The page area is a shade lighter than the navigation column, and the edge can be seen | any | |
| 6 | `/vui mode light` and repeat steps 1 to 5 | Same, in light colors. The body is still visibly lighter than the navigation (near white on near white: say if it is too faint). The glow lines read as a soft glow, not a blurred thick line | any | |
| 7 | `/vui accent #ffff00` (yellow), then `/vui accent gold`, then `/vui accent forest`, then `/vui accent #20203a` (a dark accent); each in light and in dark mode | Frame, title bar and lines follow each accent at once. On yellow and gold the title text and swatch frame turn dark and stay readable; on the dark accent they are light and readable. No text on the bar is hard to read. Then `/vui accent default` | any | |
| 8 | In the bright place, open the window, dark mode then light mode | A dark glow around the whole window, a little heavier below, so it looks raised above the game. Say whether it is too heavy in light mode | any | |
| 9 | Go to the dark place and look again, both modes | The glow still separates the window from the scene; it does not look like a dirty smear | any | |
| 10 | `/vui background slate`, then `/vui background purple`, in both modes | The navigation and the page area change together; the page area stays a shade lighter. Then `/vui background default` | any | |
| 11 | Open Appearance; scroll with the mouse wheel over the color grids, over a field and over the Reduce motion switch | The colors and the Motion section scroll together as one page, if the window is short enough to scroll; the wheel works over every control (since ADR-0088 there are no examples) | Appearance | |
| 12 | Scroll back up; type `#ff8800` in the Accent field and Enter; click Reset | The field holds the full value; Reset's label fits. Under the colors, the Motion section's heading (since ADR-0088 no glowing line there) | Appearance | |
| 13 | Components: the "Surface and separator" section | A plain separator pair and a glowing pair, horizontal and vertical | Components | |
| 14 | Drag the title bar to each screen corner and partly off screen; `/reload`; `/vui` | It drags as before and stays clamped by the window's own edge (the glow may go off screen); it reopens where you left it | any | |
| 15 | Fight a target dummy with the window open; drag it and change the accent | All works; no "Interface action failed"; no Lightning Bug errors | any | |

Notes: screenshots of steps 2, 4, 6, 8 and 9 help most. Say how the dark glow reads over the bright and the dark scene, whether the body-sidebar step is visible in light mode, and whether the glow lines need more strength or spread.

### Headings, header and mode switch (VaultUI, VaultComponentsLib)

- Branch and commit: the commit that adds `VCL.GradientText` (`addons/VaultComponentsLib/Components/Text.lua`), `Window.TitleBand` (`addons/VaultUI/Core/Window.lua`) and the per-size first-use key (`addons/VaultComponentsLib/Core/Paint.lua`).
- Decision: [ADR-0064](../decisions/ADR-0064-headings-header-gradient-and-mode-switch.md); steps 3 to 5 as changed by [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md) (plain `$foreground` headings, the title in Fredoka). It changes step 2 of [Window as a card](#window-as-a-card-vaultui-vaultcomponentslib): the title bar now runs top to bottom, and the Dark and Light tabs are a switch.
- Setup: Enable VaultComponentsLib, VaultUI and Lightning Bug (VaultUI Media too, if you use it). **Quit the game fully and start it again** before step 1: a `/reload` does not clear the client's font cache. Default colors (`/vui accent default`, `/vui secondary default`, `/vui tertiary default`, `/vui background default`) from the session before, dark mode, "Show developer pages" on. Do not open the window, or click anything in it, before step 1.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | After the fresh start, type `/vui` once and do not click | Every navigation label is readable at once (or within about a second), the selected one and every other one, "Developer" heading included. Note any label that is empty and whether it shows after a second | any | |
| 2 | Click Components, Font Manager, Media and Animation for the first time (pages not opened yet) | Their tab labels, headings and text show at once or within about a second; nothing stays empty until clicked | Components, Font Manager, Media, Animation | |
| 3 | Look at each page's title and section headings: Appearance, About, Palette, Textures, Gradients, Class colors, Media, Components, Animation, Icons, Testing, Font Manager (its "Fonts" heading and the list's group headings, Clean to From other AddOns) | Each is large (the size of "Developer"), in the headings font (Fredoka), in plain white (dark mode), with the gradient divider underneath; no letter-by-letter colors (since [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md)). Nothing overlaps; there is room between a heading and what follows | every page | |
| 4 | `/vui mode light` and look at the same headings and the "Developer" heading | Plain near-black (since [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md)), every letter readable on the page, the gradient divider still under each | every page | |
| 5 | Look at the title bar, in dark and light mode | Shaded top to bottom, lighter at the top and darker at the bottom, in the accent's color, darker overall than before. "VaultUI" and the version are solid (not graded) and read clearly; since [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md) "VaultUI" is in Fredoka (round letters, heavier than the version), the version in the body font. The X still reads | any | |
| 6 | `/vui accent royal`, `/vui accent gold`, `/vui accent #ffff00` (yellow), `/vui accent #8040c0` (a hex purple), `/vui accent forest`; each in light and dark mode | The band follows each accent at once and stays in that color's family. Title, version and the swatch's frame read on every one. Gold and the greens may look nearly flat: say whether that is acceptable. Then `/vui accent default` | any | |
| 7 | Look at the mode switch left of the X, in dark mode, then click it | A wide rounded well in the secondary color (strawberry by default) with a round light thumb a little taller than the well. In dark mode the thumb is at the right with a moon on it and a sun in the well's empty end. The click slides the thumb left; the mode turns light and the thumb shows a sun, the well a moon | any | |
| 8 | Click the switch again; then `/vui mode light`, then `/vui mode dark` from chat | Back to dark with the moon. After each chat command the switch follows (thumb and icons on the right side), without sliding back and forth | any | |
| 9 | `/vui secondary pumpkin`, both modes | The switch's well turns pumpkin; its icons still read. Then `/vui secondary default` | any | |
| 10 | Look closely at the sun and moon (zoom a screenshot if needed) | The sun reads as a disc with rays, the moon as a crescent with clean tips; the thumb's icon moves with the thumb during the slide | any | |
| 11 | With "Reduce motion" on (Appearance, Motion section), click the switch | The thumb and its icon jump, with no slide | Appearance, then any | |
| 12 | If you have a way to turn VaultUI's Style module off (none from chat today; skip otherwise), turn it off and `/vui` | The switch is greyed and does not respond; the swatch still opens Appearance | any | |
| 13 | Fight a target dummy with the window open; click the switch and change the accent | All works; no "Interface action failed"; no Lightning Bug errors | any | |

Notes: screenshots of steps 1, 3, 5, 6 and 7 help most. For step 1, say which labels were empty and for how long; if any stayed empty, that is the case [research 22](../research/22-select-dropdowns.md) describes as the next step (a repaint through another font).

### Section links and glows (VaultUI, VaultComponentsLib)

- Branch and commit: the commit that adds `Window.ShowSection` (`addons/VaultUI/Core/Window.lua`), Tabs' `SetMarked` (`addons/VaultComponentsLib/Components/Tabs.lua`) and `ns.Animate.PlayScroll` (`addons/VaultComponentsLib/Core/Animate.lua`).
- Decision: [ADR-0065](../decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md). It changes step 2 of [Window as a card](#window-as-a-card-vaultui-vaultcomponentslib) and steps 6 and 12 of [Headings, header and mode switch](#headings-header-and-mode-switch-vaultui-vaultcomponentslib): there is no title bar swatch any more. Steps 15 to 26 check [ADR-0066](../decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md), which changes step 5 of [Headings, header and mode switch](#headings-header-and-mode-switch-vaultui-vaultcomponentslib) (bright accents get a bright band with dark text) and step 5 of [Window and style round](#window-and-style-round-vaultui-vaultcomponentslib) (no Mode row); for those, also the commit that adds `VCL.ReadableGradient` (`addons/VaultComponentsLib/Components/Text.lua`) and `window_gradients_spec.lua`.
- Setup: Enable VaultComponentsLib, VaultUI and Lightning Bug (VaultUI Media too, for the media glows). No new texture files, so a `/reload` is enough. Default colors, dark mode, Appearance's "Reduce motion" off. Start with "Show developer pages" **off**.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/reload`, then `/vui` | The title bar shows "VaultUI", the version, the mode switch and the X: no color swatch. The switch and the X sit centred on the bar, and the bar still looks balanced. Appearance is the first item in the navigation. No Lightning Bug errors | any | |
| 2 | Click Appearance, then Font Manager and About in turn | Under the current page's name, its section headings are listed a little indented, in smaller, quieter text (Appearance: Colors, Motion, since ADR-0088). Other pages show no links until you open them. Note whether the links read as children of their page | Appearance, Font Manager, About | |
| 3 | On Appearance, click "Motion", then "Colors", then "Motion" again | Each click jumps at once (no animation) so that heading is at the top of the page area, or as far as the page can scroll. "Appearance" stays selected; the clicked link gets a thin, fainter bar. The second click on Motion works too | Appearance | |
| 4 | Scroll the Appearance page slowly with the mouse wheel, then drag its scroll bar | The thin mark moves to each section as its heading reaches the top, and back as you scroll up; at the very top the first link is marked. Say whether the mark is visible but clearly quieter than the page's own selection bar, in dark and light mode (`/vui mode light`, then `/vui mode dark`) | Appearance | |
| 5 | Turn on "Show developer pages" on About; open Components, then Textures and Testing | Developer pages show their links only now. On Components (10 links) the navigation is taller than the window: a scroll bar appears beside it, and the list is scrolled so Components and all its links are in view. Each link jumps to its section | Components, Textures, Testing | |
| 6 | Turn "Show developer pages" off; type `/vui gallery` | The developer pages and their links are gone; About shows and says how to turn them on. The navigation has no scroll bar | About | |
| 7 | Open Appearance and look at the selected color in each of the four grids (Accent, Secondary, Tertiary, Background) | Four glowing corner brackets slide in around each selected swatch, then breathe slowly. Each is light on a dark swatch and dark on a light one, and readable on every swatch. Say whether neighbouring swatches crowd it | Appearance | |
| 8 | Click another swatch in the Accent grid; then type `#ff8800` in its field and Enter; then Reset | The corners move to the clicked swatch (none left on the old one). With the hex color no swatch has corners. Reset brings the corners back on the default swatch | Appearance | |
| 9 | Appearance: turn "Reduce motion" on in the Motion section, scroll back up to the colors; then turn it off again | With reduced motion each selected swatch shows a still glow, no movement; say whether it spills onto the neighbours. Turned off, the corners animate again | Appearance | |
| 10 | Animation (developer pages on): scroll to Glows and watch Marching Ants | The dashes march round the icon clockwise (along the top to the right, down the right side, back along the bottom, up the left), smoothly, without jumps | Animation | |
| 11 | Watch the Light Pillar in dark mode, then `/vui mode light` | A beam in the accent color rising from the point and fading upwards, with noise drifting up through it. It keeps its color: no white block in either mode | Animation | |
| 12 | Watch Flash for about ten seconds | Flash brightens the icon briefly about every 1.5 seconds, again and again | Animation | |
| 13 | Click another page while the glows run, come back, then close the window and reopen it | The Animation glows and the swatch corners stop when their page goes away and start again when it shows. No errors | Animation, Appearance | |
| 14 | Fight a target dummy with the window open; click links and swatches and scroll | All works; no "Interface action failed"; no Lightning Bug errors | any | |
| 15 | `/vui accent default` (azure), dark mode; look at the title bar | Azure band, light at the top and darker at the bottom, with light "VaultUI" and version text that reads at both ends. The mode switch and the X read on it | any | |
| 16 | `/vui accent gold`, then `/vui accent lime`, then `/vui accent turquoise`; each in dark and light mode | A bright band in that color (not a dark, muddy one), with dark title and version text that reads clearly. The mode switch's well has a dark frame in the same color as the text, and the X still reads. Say whether the bright bands look good | any | |
| 17 | `/vui accent wheat`, then `/vui accent coral`, both modes | Wheat: a bright band, a little lighter than gold's, with dark text. Coral: a light-text band, a little darker than azure's. Both read | any | |
| 18 | `/vui accent #3060c0` (a hex blue), then `/vui accent #ffcc00` (a hex yellow), both modes; then `/vui accent default` | Both get a bright band with dark text (the hex blue too, unlike azure: say whether it looks right). Text, switch and X read | any | |
| 19 | Click Appearance, then Font Manager, in the navigation | The selected page's row is filled left to right with your accent, secondary and tertiary colors, fading to black at the right end, with white label text that reads everywhere. No accent bar at its left edge. The row's corners are rounded. Other rows are plain | Appearance, Font Manager | |
| 20 | `/vui mode light` and look at the selected row; then `/vui secondary forest` and `/vui tertiary gold`; then all three back to default and `/vui mode dark` | The row keeps its colors and black end in light mode, the label still reads; the colors follow each change (they may look darker than the headings: say whether that is acceptable). Hovering the selected row changes nothing | any | |
| 21 | Click Animation, then a section link on it, then About | Each time only the current page has links under it; the page you left shows only its own name. The thin mark on a clicked link still shows next to the gradient row | Animation, About | |
| 22 | Look under every page title and section heading (Appearance, Font Manager, About; with developer pages on, every developer page and the Fonts list's group headings) | A thin line under each, fading in from black, through the accent, secondary and tertiary colors, and out to black, as wide as the page column (the title's across the page). No gaps or seams in the line; nothing overlaps the text below. The description under a page title is not crowded | every page | |
| 23 | With developer pages on, look under the "Developer" heading in the navigation, then scroll the navigation on Components | The same line under the heading, from the list's left edge to the sidebar's edge; it scrolls with the heading. Say whether the short fade at each end reads on this short line | Components | |
| 24 | `/vui mode light` and repeat steps 22 and 23 | The lines fade into the page (and the sidebar) at their ends instead of turning black; no dark dots at the ends | every page | |
| 25 | Open Appearance; look at the selected swatch in all four grids, in dark mode, then light mode | Glowing corner brackets on the selected swatch of each of the four grids: Accent, Secondary, Tertiary and Background alike, clearly visible in both modes. After the mode change they take the new mode's color | Appearance | |
| 26 | Look at the Appearance page's colors block | Accent, Secondary, Tertiary and Background rows, then the status line; no Mode row and no Dark or Light buttons. The description says the title bar switch sets the mode. Type `#zz` in a field and Enter: the explanation shows on one line under the last grid and does not touch the line below | Appearance | |

Notes: screenshots of steps 2, 4, 5, 7 and 11 help most. If the mark in step 4 does not follow the wheel or the scroll bar (it still moves on clicks), the client does not fire `OnVerticalScroll` for these scrolls: say so, it changes how the mark is driven. For steps 15 to 26, screenshots of steps 16, 18, 19, 22 and 25 help most; say whether any heading line shows seams at your UI scale.

### Fonts and the hover scroll bar (all four AddOns)

- Branch and commit: the commit that adds `Media/Fonts/Fredoka/` (`addons/VaultComponentsLib`), `Fonts/Overpass/`, `Fonts/PublicSans/` and `Fonts/FiraCode/` (`addons/VaultUI_Media`), `headingValue` (`addons/VaultUI/Modules/Style.lua`) and ScrollArea's `scrollbar = "hover"` (`addons/VaultComponentsLib/Components/ScrollArea.lua`).
- Decisions: [ADR-0067](../decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md) (steps 1 to 8) and [ADR-0068](../decisions/ADR-0068-a-scroll-bar-that-shows-on-hover.md) (steps 9 to 14). ADR-0067 changes step 3 of [Headings, header and mode switch](#headings-header-and-mode-switch-vaultui-vaultcomponentslib): the headings font is now Fredoka, not the game font. ADR-0068 changes step 5 of [Section links and glows](#section-links-and-glows-vaultui-vaultcomponentslib): the navigation's scroll bar shows only while the pointer is over the navigation or the wheel scrolls it.
- Setup: Enable all four AddOns. There are new font files, so **quit the game fully and start it again** (`/reload` is not enough). Default colors, dark mode, Appearance's "Reduce motion" off, no headings font chosen before (or choose Fredoka under Headings on the Font Manager). An English (or other Western) client.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/vui` and look at every page title, section heading and the navigation's "Developer" heading (developer pages on) | Headings are in Fredoka: round, friendly letters, clearly heavier than the body text (SemiBold, not a thin Medium). Plain white, not graded (since [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md)), with the gradient divider under them. Nothing overlaps or is cut off | every page | |
| 2 | Font Manager: open the Headings dropdown | Fredoka is listed (drawn in itself) and selected. "Game default" is offered | Font Manager | |
| 3 | Pick "Game default" under Headings, look at a page, then pick Fredoka again; `/reload` | The headings switch to the game font and back at once. After the reload Fredoka is still chosen | Font Manager, any | |
| 4 | Font Manager: look at the font list | Overpass and Public Sans under Clean, Fira Code under Mono, each drawn in itself with a readable sample. Fredoka under Clean tagged "Headings only" and "No Russian letters". JetBrains Mono is not listed | Font Manager | |
| 5 | Open the Body dropdown, then the Monospace dropdown | Body offers Overpass and Public Sans (Fredoka only under "Show all"). Monospace offers Fira Code. Each name is drawn in its font, none "(not loaded)" | Font Manager | |
| 6 | Choose Overpass, then Public Sans for Body; Fira Code for Monospace; look at a page with body text and at a code sample (the Font Manager's preview, or the gallery's mono text) | Body text draws in each face, normal and bold; code draws in Fira Code. ⌘ (if any sample shows it) draws in Overpass and Fira Code. Then set Body and Monospace back | Font Manager, Components | |
| 7 | In the Font Manager's preview, with Fira Code, type `=> != -> <= ===` | Expected: plain separate characters, no joined ligature arrows (WoW is not known to apply them). Say what you see either way | Font Manager | |
| 8 | If you had chosen JetBrains Mono for Monospace before this build, open the Monospace dropdown | Fira Code is selected and code draws in it | Font Manager | |
| 9 | Turn on "Show developer pages" (About), open Components, keep the pointer over the page body, away from the navigation | The navigation is taller than the window, but no scroll bar shows beside it. The navigation list does not change width | Components | |
| 10 | Move the pointer over the navigation (a link, then the empty strip at its right edge) | The scroll bar fades in quickly and stays while the pointer is anywhere over the navigation, buttons included | Components | |
| 11 | Move the pointer back to the page body and wait | About half a second later the bar fades out, a little slower than it came in. Clicking where it was does nothing | Components | |
| 12 | With the pointer outside the navigation, then just inside it without moving, scroll the navigation with the wheel | The wheel scrolls the list and the bar shows; it fades out after the pointer leaves | Components | |
| 13 | Drag the bar's thumb, and keep dragging with the pointer outside the navigation; release | The bar stays while you drag, and fades out after you release outside | Components | |
| 14 | Appearance → Motion: turn "Reduce motion" on; repeat steps 10 and 11; then turn it off | The bar appears and disappears at once, with no fade | Appearance, Components | |
| 15 | With developer pages off, hover the navigation | No scroll bar: the list fits | any | |
| 16 | Fight a target dummy with the window open; hover and scroll the navigation, change fonts | All works; no "Interface action failed"; no Lightning Bug errors | any | |

Notes: screenshots of steps 1, 4 and 7 help most. On a Russian client, also check that headings draw in the game font and that the Headings dropdown lists Fredoka under "Not available"; Overpass and Fira Code are offered for Body and Monospace.

### Plain headings and the Fredoka title (VaultUI, VaultComponentsLib)

- Branch and commit: the commit that adds `COMPONENTS` (`addons/VaultUI/Modules/Style.lua`), `titleParts` (`addons/VaultUI/Core/Window.lua`) and the plain text part in `Kit.Heading` (`addons/VaultUI/Core/WindowKit.lua`).
- Decision: [ADR-0069](../decisions/ADR-0069-plain-headings-and-a-fredoka-window-title.md). It changes steps 3 to 5 of [Headings, header and mode switch](#headings-header-and-mode-switch-vaultui-vaultcomponentslib) and step 1 of [Fonts and the hover scroll bar](#fonts-and-the-hover-scroll-bar-all-four-addons).
- Setup: Enable VaultComponentsLib and VaultUI (VaultUI Media and Lightning Bug too, if you use them). No new files, so a `/reload` is enough. Default colors, dark mode, Fredoka under Headings on the Font Manager, "Show developer pages" on. An English (or other Western) client.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | `/vui` and look at every page title, section heading, the Fonts list's group headings and the navigation's "Developer" heading | Plain white, one color, no letter-by-letter accent colors. Large, in Fredoka. The gradient divider is still under each heading and under "Developer" | every page | |
| 2 | Look at the selected page's row in the navigation | Still filled with the accent, secondary and tertiary gradient, fading to black, with a white label | any | |
| 3 | `/vui mode light` and repeat step 1 | Plain near-black, readable on the page; the dividers still graded | every page | |
| 4 | Look at the title bar in both modes | "VaultUI" is in Fredoka (round letters), in the same color and size as before; the version beside it stays in the body font | any | |
| 5 | `/vui accent gold`, then `/vui accent royal`, in both modes | "VaultUI" stays in Fredoka after each change (the band's repaint keeps the font) and reads on the band | any | |
| 6 | Font Manager: pick "Game default" under Headings, look at the title bar and a page; then pick Fredoka again | The title and the headings switch to the game font and back together; the headings stay plain | Font Manager, any | |
| 7 | If you have a way to turn VaultUI's Style module off (none from chat today; skip otherwise), turn it off and look at page titles | Still plain, not graded | any | |

Notes: a screenshot of step 1 and one of step 3 help most. On a Russian, Korean or Chinese client Fredoka is not registered, so the title and the headings draw in the game font; they should still be plain white or near-black.

### Part model and contract 0.9 (VaultComponentsLib, VaultUI, Lightning Bug)

- Branch and commit: the commit that adds `addons/VaultComponentsLib/Core/Parts.lua` and moves the contract to 0.9.
- Decision: [ADR-0071](../decisions/ADR-0071-one-part-model-key-grammar-and-contract-0-9-merges.md), phase F0 of [frames-and-windows.md](../plan/frames-and-windows.md). Nothing is meant to look different: the merges changed, and the headless snapshot says every look resolves as before. This checklist confirms it in game: the Components page and the VaultUI window look unchanged, and there are no errors.
- Setup: Enable VaultComponentsLib, VaultUI and Lightning Bug (VaultUI Media too, if you use it). A new file is listed in the `.toc`, so restart the game or log out to the character screen and back in; a `/reload` alone may not load a new file. Default colors, dark mode, "Show developer pages" on.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | Log in and wait ten seconds | No Lightning Bug error; the bug button does not glow | none | |
| 2 | `/vui` and look at the window: frame, title band, navigation, the selected row, the mode switch | Exactly as before this change | any | |
| 3 | Open Components (`/vui gallery`) and look at every Button variant at md and sm, with hover and pressed forced, the Inputs, the Selects (open one), the Switches and the Surfaces | Exactly as before: same frames, faces, hover faces, rings, wells and thumbs | Components | |
| 4 | Hover and press a few buttons, focus an Input, type into it, open and close a Select, flip a Switch | Same hover fade, ripple, press scale, focus ring and thumb slide as before | Components | |
| 5 | `/vui mode light` and repeat steps 2 and 3 | Exactly as before in light mode | Components, any | |
| 6 | `/run print(LibStub("VaultComponentsLib-1.0").Parts("Button").root.kind)` | Prints `box` | none | |
| 7 | Open Lightning Bug's window (click the bug button) | It opens and looks as before, with no error | none | |

Notes: a screenshot of step 3 in each mode helps most. Any difference at all is a failure: the phase promises no visual change.

### VaultLab: F1 shape and HUD probes (VaultLab)

- Branch and commit: the commit that adds `tools/VaultLab/` (not committed yet when this was written).
- Decision: [ADR-0087](../decisions/ADR-0087-vaultlab-starts-as-a-probe-runner.md), phase F1 of [frames-and-windows.md](../plan/frames-and-windows.md). What each probe asks and what we expect is in the Probes table of [research 25](../research/25-shapes-and-hud-frames-on-forever.md).
- Setup:
  - VaultLab is a new AddOn with new files. Run `bun run dev:link` once (you, not the agent; see "Set up once"), then quit the game fully and start it again. A `/reload` does not find a new AddOn.
  - At the character screen, enable VaultLab. Lightning Bug on helps: it catches any error.
  - Each probe shows its own steps in the window. Follow them; this list says only what to prepare.
  - Use a character that can fight. You need three kinds of target: a training dummy, a hostile NPC that casts spells (a training dummy does not cast), and any target for the raid marker.
- How the window works: pick a probe on the left, read its steps, press Run. When a probe asks for your eyes, press Pass or Fail and type a note if something looked odd. The letter beside each probe is its status (P pass, F fail, I info, B blocked, M missing, E error, ? waiting for you, W waiting for an event).

| # | Do | Expect | Result |
| --- | --- | --- | --- |
| 1 | Log in and wait ten seconds | No Lightning Bug error; the bug button does not glow | |
| 2 | `/vlab` | The VaultLab window opens, with a Shapes group (SH1 to SH10) and a HUD group (HD1 to HD14) | |
| 3 | Shapes: out of combat, run SH1, SH2 and SH4 to SH10 one at a time. Run SH9 twice and do not move while it runs | Each draws on the stage, logs its checks and asks a question. Answer with Pass or Fail | |
| 4 | SH3: in the game's settings set the UI scale to 0.64, run SH3 and answer; repeat at 1.0 and 1.15. Put the scale in the note each time | Outside the round corners everything stays solid at every scale. The last box is a control and may look wrong | |
| 5 | HD3, HD4, HD5 and HD14: run them out of combat; for HD5 and HD14 then fight a training dummy | The bars and icons behave as the steps say | |
| 6 | HD1, HD2 and HD13: target a hostile NPC that casts spells (HD13: one with buffs or debuffs on it), press Run, then fight it | Each probe stays "waiting" until the cast or aura comes. The log says whether each call worked | |
| 7 | HD9 and HD10: target an enemy, press Run, fight it | The number and the colours follow its health in combat | |
| 8 | HD6: target anything, press Run. Put a raid marker on the target, change it once, then clear it | Write in the note what the left icon showed with no marker | |
| 9 | HD8 and HD11: press Run out of combat, then start a fight. HD8: right-click the blue button in and out of combat | HD8: the unit menu opens both times. HD11 changes a test box once, when combat lockdown begins; it needs no eyes | |
| 10 | HD7: out of combat, target something, press Run, then follow its Edit Mode, combat and reset steps. Then run it again and `/reload` instead of resetting | Blizzard's target frame stays hidden until `/vlab reset` or `/reload`, then comes back and works | |
| 11 | HD12: out of combat, press Run, cast a spell, follow its Edit Mode steps, then `/vlab reset` | The bottom frames keep their places; the cast bar comes back after the reset | |
| 12 | `/reload` after HD7 and HD12, even if they passed | VaultLab's hook on the target frame is gone; no errors | |
| 13 | `/vlab report`, press Ctrl+C (Cmd+C on a Mac), and paste the whole report into chat for the agent | One table row per probe, with status, verdict and note, then each probe's log | |

Notes:

- `/vlab list` prints every probe's letter in chat. `/vlab reset` undoes every probe change and keeps the results. `/vlab clear` forgets all results.
- Results are kept across `/reload`, so you can do the probes over several sessions and copy one report at the end. Agents never read the game's account folder: the pasted report is how results arrive.
- "Interface action failed" during HD11 is expected: that is the test. Anywhere else, note it.
- A probe marked M (missing) means Forever lacks the API it needs. That is a result, not a bug.

### Settings pages, minimap button and icon sets (all four)

- Branch and commit: `feat/settings-pages-minimap-icons`, the commit that adds `addons/VaultUI/Pages/Icons.lua` and `addons/VaultComponentsLib/Core/IconSets.lua`, and the later change that embeds `addons/VaultUI/Libs/LibDBIcon-1.0/` for the minimap button.
- Decisions: [ADR-0088](../decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md) (pages), [ADR-0091](../decisions/ADR-0091-embed-libdbicon-for-the-minimap-button.md) (minimap button, LibDBIcon; supersedes ADR-0089), [ADR-0090](../decisions/ADR-0090-icon-sets-for-the-game-windows.md) (icon sets); spec [settings-minimap-icons.md](../plan/settings-minimap-icons.md). The probes still open are in research 26's Probes table ([note 26](../research/26-minimap-game-windows-and-icon-sets.md)).
- Setup: Enable all four AddOns. There are new Lua files and new icon files, so **quit the game fully and start it again** (`/reload` is not enough). Default colors, dark mode, Motion Sickness unticked, "Show developer pages" **off**. If you use an AddOn that makes the minimap square (any that defines `GetMinimapShape`, such as a minimap replacement), keep it off until step 9. Have a target dummy nearby.

| # | Do | Expect | Window page | Result |
| --- | --- | --- | --- | --- |
| 1 | Log in, wait ten seconds, then `/vui` | No Lightning Bug error. The navigation lists Appearance, Font Manager and About only. Appearance's links under it are Colors and Motion | Appearance | |
| 2 | Look at Appearance from top to bottom; click the Motion link | The four color rows and the status line, then the Motion heading and one row: "Reduce motion", its switch, the caption and (once you set it) "Follow the game". No button, size, text or surface examples, and no glowing line between the colors and Motion. The description mentions whether VaultUI animates | Appearance | |
| 3 | Turn Reduce motion on, then tick and untick Options > Accessibility > Motion Sickness, then click "Follow the game" | As in the Motion Sickness checklist, now on Appearance: your choice wins until "Follow the game", the switch then matches the game, and the swatch corners go still while it is on | Appearance | |
| 4 | Click Font Manager | Its title reads "Font Manager"; the Preview band, the four dropdowns and the font list are as before | Font Manager | |
| 5 | With developer pages off, type `/run LibStub("VaultComponentsLib-1.0").RunCommand("vaultui.openWindow", { page = "motion" })`, then the same with `page = "motion#glows"` and with `page = "appearance#buttons"` | The first opens Appearance scrolled to its Motion section. The second opens About (Animation is a developer page). The third opens Appearance at its top. No errors | Appearance, About | |
| 6 | On About, turn on "Show developer pages"; repeat the `motion#glows` command, then click Animation and Components in the navigation | `motion#glows` now opens Animation at Glows. Animation's controls are Duration, then Smoothing and Loop; its sections are Effects, Bars, Presets, Bar textures and Glows; the line under the stage says Reduce motion is set on the Appearance page. Components has a Focused button row, each text size with its units, and a wrapped paragraph | Animation, Components | |
| 7 | Look at the minimap | A round VaultUI button on the minimap's edge at the top left (about 10 o'clock), in LibDBIcon's usual look: Blizzard's gold tracking border, a dark background and the VaultUI icon. Hovering highlights it and shows the VaultUI tooltip (three lines). Left-click opens and closes the window; right-click lists modules and plugins. It does not cover the group finder eye, the zoom buttons or the day and night icon. `/run print(LibDBIcon10_VaultUI ~= nil)` prints true | none | |
| 8 | Drag the button around the whole minimap and drop it at the bottom right; `/reload` | It follows the cursor on the edge all the way round, with no jumps or lag, at your UI scale. After the reload it is where you dropped it. `/vui minimap` prints its angle | About | |
| 8a | If you have a minimap button collector AddOn (one that gathers other AddOns' minimap buttons into a bar or menu), open it | VaultUI's button is among the collected buttons, and clicking it there opens the window. Without such an AddOn, write "skipped" | none | |
| 9 | If you have a square-minimap AddOn, turn it on, restart, and drag the button round again | It runs along the square's edge, corners included, not on a circle inside it. Without such an AddOn, write "skipped" | none | |
| 10 | `/vui minimap lock`, try to drag; then on About turn off "Lock its position" and on again; `/vui minimap unlock` | Locked, it does not move. The About switch and the chat line agree each time | About | |
| 11 | `/vui minimap hide`, then turn "Show minimap button" back on on About; then `/vui minimap reset` | Hidden, then shown again; reset puts it back at the top left. The About line ("Minimap button: shown at 150 degrees") follows each change | About | |
| 12 | Fight the target dummy; during combat drag the button, click it, `/vui minimap hide` and `/vui minimap show` | Each works in combat, with no "Interface action failed" and no Lightning Bug error | none | |
| 13 | `/vui mode light`; look at the minimap button; then open the AddOns (compartment) menu | The button keeps LibDBIcon's look (it does not follow the theme). The compartment menu has exactly one VaultUI entry | none | |
| 14 | Open Icons; pick Vault Mono; click each size, 16, 24, 32, 48 and 64; then in light mode (`/vui mode light`) again | 20 icons with their names, crisp at every size, centred in their tiles, none cut off or blurred. Note any glyph that is hard to tell at 16 (quest log, bags and PvP are the likeliest) | Icons | |
| 15 | Pick a few tints, then Foreground; pick Vault Color and repeat step 14's sizes in both modes | Mono icons take each tint; Foreground goes back. Vault Color icons look lit from the top left, with a soft shadow, readable on the dark and the light page; the tint picker is off. Note whether the highlight looks washed out on gold and amber icons in light mode | Icons | |
| 16 | Disable VaultUI Media at the character screen, restart, open Icons; then turn it back on and restart | Icons says no icon set is loaded and that the sets come from VaultUI Media, with no tiles and no errors. With the media AddOn back, both sets return. Chat shows no "Restart the game to load new files" line after the restart | Icons | |

Notes: screenshots of step 2, of the minimap at step 7 and of the Icons page at 16 and 64 in both modes help most. Say whether the minimap button sits above the minimap's own map (it should take clicks everywhere on it), and how it looks at a UI scale of 0.64.
