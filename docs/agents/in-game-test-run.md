# In-game test run

This page is one ordered run through every in-game checklist in [in-game-smoke.md](in-game-smoke.md). It is current as of contract 0.9 on the branch `feat/frames-f0-f1`. Each step was checked against the code and the decisions (ADRs) of that branch, and steps that changed since their checklist was written are given here as they are true today.

[in-game-smoke.md](in-game-smoke.md) stays the source for each feature's checklist, its setup and its "Last passed" date. This page only puts the steps in a sensible order, so that you restart the game and switch AddOns on and off as few times as possible. The "From" column names the checklist and step each row comes from, so the agent can record a pass against the right checklist.

How to record results:

- Fill in the Result column with pass or fail and a few words on anything odd, or keep a plain list of row numbers with pass or fail.
- Rows are numbered once across the whole page, so a row number is enough to point at a step.
- A row that says "skip" or that you cannot do (for example, no second character): write "not run" and why. That is not a failure.
- Never write the account folder, realm or character names in your results.

## Before you start

1. Note the branch and commit at the top of your results. In fish, from the repository root:

   ```fish
   git rev-parse --abbrev-ref HEAD; and git rev-parse --short HEAD
   ```

   Expect `feat/frames-f0-f1`.

2. Link the AddOns into the game. You run this, not the agent: it writes outside the repository. It links all four AddOns and the dev-only VaultLab (ADR-0087):

   ```fish
   bun run dev:link
   ```

   If `WOW_ADDONS` is not set, add `--addons "/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns"` (see "Set up once" in [in-game-smoke.md](in-game-smoke.md)).

3. While the game is still running from your last session, put the settings at their start values: `/vui accent default`, `/vui secondary default`, `/vui tertiary default` and `/vui background default`, dark mode (`/vui mode dark`), Motion's "Reduce motion" following the game (click "Follow the game" on the Motion page if it shows), "Show developer pages" on (About page), and `/lbug button` at its default (`errors`). Untick Options > Accessibility > Motion Sickness.

4. **Quit the game fully and start it again.** A `/reload` is not enough: this branch adds new font and texture files, a new file in VaultComponentsLib's `.toc` and a new AddOn (VaultLab). The first session also needs a fresh font cache. While the game is closed, put the `!!ErrTest` folder in the AddOns folder: the game finds a new AddOn only at start-up, and row 33 needs it.

5. At the character select screen, enable Vault Components Lib (VaultComponentsLib), VaultUI, Lightning Bug, VaultUI Media and VaultLab. Turn off `!!ErrTest` (a new AddOn starts enabled), and BugGrabber, BugSack, Talents Forever and Macro Vault Pro if they are installed. Use an English (or other Western) client.

### Have ready

- A training dummy. Do most sessions standing next to one: several steps fight it.
- A hostile NPC that casts spells, ideally one with buffs or debuffs on it (VaultLab HD1, HD2 and HD13; a training dummy does not cast).
- Any target you can put a raid marker on (VaultLab HD6).
- A spell with a cast time and a spell with a targeting circle.
- A second character on the same account (two Lightning Bug steps).
- Copies of BugGrabber and BugSack, installed but turned off at the start.
- Talents Forever and Macro Vault Pro, installed but turned off at the start.
- A test AddOn folder named `!!ErrTest` whose one Lua file calls `error("errtest at load")`. It goes into the AddOns folder before the full restart in "Before you start" and stays turned off until row 33.
- Optional: a broker display AddOn (a minimap-button or broker-bar AddOn), another AddOn that embeds LibSharedMedia and has a texture picker, and a class-color AddOn that sets `CUSTOM_CLASS_COLORS`. Leave each turned off until its session; skip its rows if you have none.
- A browser on a computer that can sign in to GitHub.
- A bright outdoor spot (snow or a sunny open zone) and a dark spot nearby (a cave, a building, or night).
- A way to change the UI scale: the game's settings, or `/console uiscale <value>`. You will use 0.64, 1.0 and 1.15, then put your usual scale back.
- Sound on, and your screenshot key.
- No step needs a dungeon or raid: there is no restricted content pass in this run.

## Session 1: Fresh start

Goal: check the AddOn list, the load, and first-use font labels on a client that was just started.

Setup: the full restart from "Before you start". Do not open the VaultUI window, or click anything in it, before row 4.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 1 | At character select, open the AddOn list | Vault Components Lib, VaultUI, Lightning Bug and VaultUI Media are listed, plus VaultLab (linked by `bun run dev:link`), with the titles as the list shows them. None is "out of date" | Foundation load 1; Fonts, bar effects, textures and glows 1 | |
| 2 | Look at the four AddOn icons in that list | All four look smooth: round rings, no jagged steps, no ring cut off at the top or any edge (VaultComponentsLib's especially). Lightning Bug's bug sits on a green glow with a warm tail light, so it looks lit. VaultUI shows a vault door handle (a hub with three spokes) in a blue ring, not a shield. VaultComponentsLib shows a two-layer stack in purple; VaultUI Media three bars in teal | Dropdowns, swatch pickers and AddOn-list icons 1; Fonts, bar effects, textures and glows 1 | |
| 3 | Log in and wait 20 seconds | Load check: no glowing Lightning Bug button, no error in chat, including from `Libs/` (CallbackHandler, LibSharedMedia; LibDataBroker now lives in VaultUI's `Libs/`), the `Core/` files and `Core/Launcher.lua`. Note anything at all that printed in chat at login | Run a session 2; Foundation load 1; Textures, gradients, class colors and libraries 1; The VaultUI window 1; Fonts, bar effects, textures and glows 1; Dropdowns, swatch pickers and AddOn-list icons 2; Part model and contract 0.9 1; VaultLab: F1 shape and HUD probes 1 | |
| 4 | Type `/vui` once and do not click | Every navigation label is readable at once (or within about a second): the selected one and every other one, the "Developer" heading included. Note any label that is empty and whether it shows after a second | Headings, header and mode switch 1; Window and style round 1 | |
| 5 | Click Components, Fonts, Media and Motion for the first time | Their tab labels, headings and text show at once or within about a second; nothing stays empty until clicked | Headings, header and mode switch 2 | |
| 6 | `/lbug` | No "could not load font" report from VaultComponentsLib. Buttons in `/vui` and `/lbug` draw in the theme's font, not Friz Quadrata. If the report is back, note how long the login took | Fonts, bar effects, textures and glows 22; Window and style round 1 | |

## Session 2: Lightning Bug basics

Goal: Lightning Bug catches errors on its own, and VaultUI answers its slash commands.

Setup: BugGrabber, BugSack, Talents Forever and Macro Vault Pro off. Sound on. Stand by a training dummy.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 7 | `/lbug status` | "catching errors itself" and session 1 or higher | Foundation load 2 | |
| 8 | `/run error("lightning bug test")` | The bug button fades in near the top right, glows and pulses, and plays a sound. Note which sound: the buzz, or the game's raid-warning sound | Foundation load 3 | |
| 9 | Click the bug | The window opens: one problem, the plain-words line, the AddOn and place, the report below. The glow stops | Foundation load 4 | |
| 10 | Click Copy, press Ctrl+C (Command+C on a Mac), paste into the chat box (don't send) | The report text pastes, with `\|` shown as typed | Foundation load 5 | |
| 11 | Drag the bug somewhere else, right-click it, try to drag again | It moves, then says "button locked" and no longer moves | Foundation load 6 | |
| 12 | Close the VaultUI window if it is open, then `/vui`, then `/vui plugins` | `/vui` opens the VaultUI window at the last page you used (Motion, from row 5). The title band shows "VaultUI" in Fredoka with "version <version>, plugin API 0.3" beside it (About lists "VaultUI <version>, plugin API 0.3" too). `/vui plugins` prints "Style (module): enabled" | Foundation load 7 | |
| 13 | `/vui version`, then `/vui mode light`, then `/vui mode dark` | "version <version>, plugin API 0.3", then `VaultComponentsLib <version>, style: <style>, mode: <mode>`. Lightning Bug's window buttons change look with the mode. The sun and moon mode switch in the VaultUI title bar follows each command | Foundation load 8 | |
| 14 | Fight the training dummy; during the fight, `/run error("in combat")` | The button updates; no "Interface action failed because of an AddOn" | Foundation load 9 | |
| 15 | `/reload`, open the window, click "Session / all" | The bug stays where you put it, locked; both test errors are listed with their counts | Foundation load 10 | |

## Session 3: Another AddOn holds the error handler

Goal: Lightning Bug works and explains itself when another AddOn takes over the error handler.

Setup: in the game's AddOn list, enable Talents Forever and Macro Vault Pro (both). BugGrabber and BugSack stay off. Type `/lbug locals on` before row 16.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 16 | `/reload` | No Lightning Bug chat line about the error handler. The old line "another AddOn replaced the error handler, so new errors may not reach Lightning Bug" must not appear | Another AddOn holds the error handler 1 | |
| 17 | `/lbug status` | The version, then "Another AddOn took over the error handler (first noticed when Forever Pixels: Macro Vault Pro and Talents Forever loaded)" (the AddOns' titles as the AddOn list shows them, not their folder names), "Most AddOns that do this pass errors on", and the hint to type /lbug test. Report the exact names | Another AddOn holds the error handler 2 | |
| 18 | `/lbug test` | First a line warning that the game's error window and other AddOns that log errors will see a test error. About a second later: "the test error arrived. Errors reach Lightning Bug through ...". If the game's error window is on, it shows the test error too: that is expected. Report the exact names. If it says the error did not arrive, report which AddOns were enabled | Another AddOn holds the error handler 3 | |
| 19 | Open the window and select the test error | The plain-words line says it is a test error from /lbug test, not a bug. The status line under the title says "errors reach Lightning Bug through ...", in plain colour, not red | Another AddOn holds the error handler 4 | |
| 20 | Copy the test error (full). Read the first lines of its stack and its locals. Then turn one of the two AddOns off, `/reload`, and repeat rows 18 and 20 | The first line names Lightning Bug's `Slash.lua`, and the locals are not empty. Report any line above Slash.lua, such as `(tail call): ?` or `[C]: ?` (correction too small), or a missing Slash.lua line (too big). With one AddOn off, the same result is expected with one tail call | Another AddOn holds the error handler 5 | |
| 21 | `/run error("chain check")`, then `/lbug status` | The new problem appears. The status says "catching errors" and "through ..." | Another AddOn holds the error handler 6 | |
| 22 | Hover the bug | The tooltip says errors reach Lightning Bug through ..., in white | Another AddOn holds the error handler 7 | |
| 23 | Turn both AddOns off, `/reload`, `/lbug status`, then `/lbug test` | "catching errors itself". `/lbug test` then says "the test error arrived: Lightning Bug catches errors itself." | Another AddOn holds the error handler 8 | |

After this session `/lbug clear` is optional. Talents Forever and Macro Vault Pro stay off from here on.

## Session 4: Lightning Bug replaces BugGrabber

Goal: Lightning Bug spots BugGrabber, turns it off for every character, and reads errors the game caught before it loaded.

Setup: enable BugGrabber and BugSack, with Lightning Bug, VaultComponentsLib and VaultUI. Talents Forever and Macro Vault Pro off. `!!ErrTest` is already in the AddOns folder (from "Before you start") and turned off; row 33 turns it on. Its name sorts before `!LightningBug`, so it loads first. Row 35 needs a full restart.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 24 | `/reload` | One chat line: "BugGrabber is blocking Lightning Bug, so Lua errors aren't caught. Type /lbug replace to turn off BugGrabber and BugSack for every character and reload, or click the bug." The bug shows with a red "!" even with no errors. Report the exact chat lines | Lightning Bug replaces BugGrabber 1 | |
| 25 | `/lbug status` | One line: the version, "blocked:", why, and what to do | Lightning Bug replaces BugGrabber 2 | |
| 26 | Hover the bug, then click it | The tooltip explains the block. The window shows a notice band at the top with a "Turn off BugGrabber and reload" button. The text fits beside the button | Lightning Bug replaces BugGrabber 3 | |
| 27 | `/lbug warnings on`, then `/run TargetNearestEnemy()` near an enemy, then open the window | The blocked action is listed, and the notice still shows: blocked actions are caught even while BugGrabber blocks Lua errors | Lightning Bug replaces BugGrabber 4 | |
| 28 | Click the notice's button once and wait about 4 seconds | The label changes to "Click again to confirm", then goes back by itself | Lightning Bug replaces BugGrabber 5 | |
| 29 | Click it twice | Chat: BugGrabber and BugSack turned off for every character. Record whether the UI reloads by itself, and any Blizzard popup. If it does not reload: chat says "the game didn't let Lightning Bug reload the UI. Type /reload to finish switching.", no new problem appears, the bug does not buzz, and the notice says to type /reload, with no button. Then type `/reload` | Lightning Bug replaces BugGrabber 6 | |
| 30 | Open the AddOn list. Set its character dropdown to another character, then to "All" | BugGrabber and BugSack are off for every character | Lightning Bug replaces BugGrabber 7 | |
| 31 | `/lbug status` | "catching errors itself" | Lightning Bug replaces BugGrabber 8 | |
| 32 | Turn BugGrabber back on, `/reload`, then `/lbug replace` | It turns BugGrabber off and reloads in one step. Record whether the slash command reloads by itself, and any Blizzard popup | Lightning Bug replaces BugGrabber 9 | |
| 33 | With BugGrabber off, enable `!!ErrTest` in the in-game AddOn list, then `/reload` | The test error is listed once, with "First caught by the game's own error list, before Lightning Bug loaded." `/lbug status` says "1 read from the game's own error list at load." If it says the list "could not be read", AddOn code cannot read Blizzard's error frame here: report it | Lightning Bug replaces BugGrabber 10 | |
| 34 | `/run error("errtest at load")`, then open the window | A second problem appears with count 1: it comes from `/run`, not from `ErrTest.lua`, so it is a different place. The back-filled problem still shows 1: the game's own list was read once, at load, and is never read again | Lightning Bug replaces BugGrabber 11 | |
| 35 | Quit the game fully. While it is closed, move BugSack and `!!ErrTest` out of the AddOns folder (the game learns the AddOn list only at start-up). Start the game, enable BugGrabber at character select (Lightning Bug, VaultComponentsLib and VaultUI stay on), log in | The chat line and `/lbug status` name only BugGrabber | Lightning Bug replaces BugGrabber 12 | |

After this session: turn BugGrabber off, and `/lbug warnings off` if you had it off before. `/lbug clear` empties the list for the next sessions. If you want BugSack back, put it in the AddOns folder later, while the game is closed, and leave it turned off.

## Session 5: Colors from the V2 palette

Goal: the color commands work, and Lightning Bug's window follows them.

Setup: VaultComponentsLib, VaultUI and Lightning Bug enabled, dark mode, Reduce motion following the game (click "Follow the game" on the Motion page if it shows) and Motion Sickness unticked.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 36 | `/reload` | Load check: no glowing bug button, no chat errors | Run a session 2 | |
| 37 | `/run error("palette test")`, then `/lbug`, and leave the window open | The window shows the one error. It is blamed on no AddOn, so the Report button stays hidden | Colors from the V2 palette (setup) | |
| 38 | `/vui accent` | "accent: azure" (the default since ADR-0062), then a usage line | Colors from the V2 palette 1 | |
| 39 | `/vui colors` | The 30 V2 families in V2's order, crimson to neutral, and a line about hex colors | Colors from the V2 palette 2 | |
| 40 | `/vui accent forest` | The Copy button (primary, a gradient face) turns green at once, without a reload. Clear all (destructive) keeps its red. The field-look buttons (Full / short, Session / all, Report when shown, and the X at the top right) are no longer gray: their frame and faint fill tint come from the accent family, so they turn slightly green too | Colors from the V2 palette 3 | |
| 41 | Hover and press each kind of button in Lightning Bug's window | Copy and Clear all: a brighter face fades in over about a third of a second on hover. Field-look buttons: a lighter field on hover. On press every button darkens slightly and shrinks a little, with a light ripple clipped to its rounded shape. All fills are opaque (no see-through blend); labels are crisp, with no dark smudge, and readable in every state | Colors from the V2 palette 4 | |
| 42 | `/vui accent #ffff00` | "accent: #ffff00", then a second line "Primary buttons use #... in this mode. A hex color sets the hue; ...". The Copy button's gradient face is built around that color (its middle tone) in the same hue, and its label is readable | Colors from the V2 palette 5 | |
| 43 | `/vui background slate`, then `/vui surface #123456` | Chat confirms each as "background: ..."; after the hex, a second line "Backgrounds use #... in this mode". Lightning Bug's window frame and background do not change (it draws its own). The field-look buttons (Full / short, Session / all, the X) shift slightly toward the new background, since their fill is mixed over it. No Lua error | Colors from the V2 palette 6 | |
| 44 | `/vui mode light`, then `/vui accent amber` and `/vui background amber` | Labels stay readable. Amber primary buttons keep the same deep gradient face and white label as in dark mode (faces no longer change with the mode); text on the light amber background reads | Colors from the V2 palette 7 | |
| 45 | `/vui mode dark` | "mode: dark"; back to dark mode (saved in the profile); the VaultUI window's title bar switch shows the moon if the window is open | Colors from the V2 palette 8 | |
| 46 | `/vui accent zinc` and `/vui accent amber-400` | An "Unknown color" line each time; nothing changes | Colors from the V2 palette 9 | |
| 47 | `/reload` | Your accent and background stay | Colors from the V2 palette 10 | |
| 48 | `/vui accent default` and `/vui background default` | Back to azure and neutral | Colors from the V2 palette 11 | |

## Session 6: Textures, gradients, class colors and libraries

Goal: the library's painting, gradients, animation, LibSharedMedia and launcher work in game.

Setup: VaultComponentsLib, VaultUI and Lightning Bug. Leave VaultUI Media and VaultLab on: they do not change these steps. Turn on the optional broker display, LibSharedMedia and class-color AddOns if you have them (each needs a `/reload`). Motion Sickness unticked and Reduce motion off. This line makes the test frame and the test globals `V`, `VT` and `VF`; run it again after every `/reload`:

```text
/run local f=CreateFrame("Frame",nil,UIParent) f:SetSize(200,50) f:SetPoint("CENTER") VT=f:CreateTexture() VT:SetAllPoints() VF=f V=LibStub("VaultComponentsLib-1.0")
```

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 49 | `/reload`, then run the test-frame line | Load check: no glowing bug button, no chat errors. A white 200 x 50 box in the middle of the screen | Run a session 2; Textures, gradients, class colors and libraries (setup) | |
| 50 | `/dump LibStub("LibSharedMedia-3.0"):Fetch("statusbar","Blizzard")` and `/dump V.Media.HasShared()` | A texture path; `true` | Textures, gradients, class colors and libraries 2 | |
| 51 | `/dump LibStub("LibSharedMedia-3.0"):Fetch("statusbar","Vault Gloss")` | The path to `gloss.tga` | Textures, gradients, class colors and libraries 3 | |
| 52 | Open another AddOn's LibSharedMedia texture picker, if you have one | Vault White, Vault Gloss, Vault Noise and Vault Stripes are listed and draw (not green or black: that means an unknown file) | Textures, gradients, class colors and libraries 4 | |
| 53 | Click the minimap's AddOns (compartment) button | A "VaultUI" entry with its icon. Hover: three tooltip lines, the second "Left-click: open or close the window". Left-click opens or closes the VaultUI window; right-click lists modules and plugins | Textures, gradients, class colors and libraries 5 | |
| 54 | With the broker display AddOn | A "VaultUI" launcher appears; clicks behave as in row 53 | Textures, gradients, class colors and libraries 7 | |
| 55 | With the other LibSharedMedia AddOn enabled, `/reload`, run the test-frame line again, then `/dump V.Media.List("statusbar")` | No errors; the list includes that AddOn's textures | Textures, gradients, class colors and libraries 8 | |
| 56 | `/run V.Paint(VT,{gradient={kind="linear",angle=0,stops={"white","black"}}})` | Black at the **top**, white at the bottom (confirms `SetGradient`'s vertical orientation). Note if it is the other way. Screenshot | Textures, gradients, class colors and libraries 9 | |
| 57 | `/run V.Paint(VT,{gradient={kind="linear",angle=90,stops={"white","black"}}})` | Black on the **right**. Screenshot | Textures, gradients, class colors and libraries 10 | |
| 58 | `/run V.Paint(VT,"$primary")`, then `/run V.Unpaint(VT)` | The azure primary color (or your accent), then plain white again, with no gradient tint left | Textures, gradients, class colors and libraries 11 | |
| 59 | `/run V.Paint(VT,"pop/carnival")` | Smooth bands left to right, no gaps between segments | Textures, gradients, class colors and libraries 12 | |
| 60 | `/run V.Paint(VT,"rare-earth/weathered-dirt")` | Diagonal stripes, clipped exactly to the 200 x 50 box, nothing drawn outside it (tests masks on skewed quads). Screenshot | Textures, gradients, class colors and libraries 13 | |
| 61 | `/run V.Paint(VT,"synthwave/black-hole")` | A roughly elliptical radial gradient, no seams. Say how visible the polygon edges are. Screenshot; note any frame-rate drop | Textures, gradients, class colors and libraries 14 | |
| 62 | `/run V.Paint(VT,"synthwave/coral-whirl-vortex")` | A conic sweep. Look for a seam or pinch near the center. Screenshot; note any frame-rate drop | Textures, gradients, class colors and libraries 15 | |
| 63 | `/run V.Paint(VT,"cyberpunk/digital-cluster")` | Three soft color blobs (right of centre, left, bottom right), the first CSS layer on top. Screenshot; note any frame-rate drop | Textures, gradients, class colors and libraries 16 | |
| 64 | `/run VF:SetSize(300,120)` with row 63 still painted | The pieces follow the new size (tests `OnSizeChanged` on the sizer) | Textures, gradients, class colors and libraries 17 | |
| 65 | `/run VT:SetDrawLayer("ARTWORK",6) V.Paint(VT,"synthwave/black-hole")`, then `/run VT:SetDrawLayer("ARTWORK",0) V.Paint(VT,"synthwave/black-hole")` | A two-color stand-in, no pieces (not enough sublevels left). Then, at sublevel 0, the full gradient returns | Textures, gradients, class colors and libraries 18 | |
| 66 | `/run V.Paint(VT,"$primary")`, then `/vui mode light`, `/vui mode dark`, `/vui accent forest`, `/vui accent default` | The texture follows each change within a frame | Textures, gradients, class colors and libraries 19 | |
| 67 | `/run V.Paint(VT,{texture="Vault Gloss",color="azure-50",blend="ADD"})`, then the same with `blend="MOD"` and the texture `"Vault Bevel Shade"` | `ADD` lightens what is behind; `MOD` darkens it. Note whether the layer's `alpha` changes the `MOD` result (it may be ignored). Screenshot | Textures, gradients, class colors and libraries 20 | |
| 68 | Snippet A: `/run V=LibStub("VaultComponentsLib-1.0") VB=V.Button(UIParent,{label="Test",width=120}) VB:SetPoint("CENTER",0,-80)`. Then B: `/run V.RegisterStyle("T",{components={Button={variants={variant={default={root={bg="azure-50",layers={{texture="gloss",blend="ADD",alpha=0.25},{texture="bevel-highlight"},{texture="bevel-shade"}}}}}}}}}) V.SetGlobalStyle("T")`. Then C: `/run V.RegisterStyle("T",{components={Button={variants={variant={default={root={bg="crimson-50",layers={{texture="gloss",blend="ADD",alpha=0.25},{texture="bevel-highlight"},{texture="bevel-shade"}}}}}}}}})` | A blue, then a red button with the same lit, bevelled look (gloss, highlight and shade layers), with no colored art. Do not judge the hover: the hover face is still the primary gradient | Textures, gradients, class colors and libraries 21 | |
| 69 | D: `/run V.RegisterStyle("T",{components={Button={base={root={radius="md",mask=true}}}}}) VB:SetSize(120,32)`; E: `/run VB:SetSize(300,80)`; F: `/run V.RegisterStyle("T",{components={Button={base={root={radius="md",mask="full"}}}}})` | Round corners of the same size at 120 x 32 and at 300 x 80 (tests nine-slice on a mask); then a pill shape. Screenshot | Textures, gradients, class colors and libraries 22 | |
| 70 | G: `/run V.RegisterStyle("T",{components={Button={variants={variant={default={root={shadow="surface"}}}}}}}) VB:SetSize(120,32)`; H: `/run V.RegisterStyle("T",{components={Button={variants={variant={default={root={shadow="floating"}}}}}}})`; I: `/run V.RegisterStyle("T",{components={Button={variants={variant={default={root={shadow=false}}}}}}})`. Then `/reload` to put VaultUI's own style back, and run the test-frame line again | A soft falloff on all four sides, offset downward, no seams between corner and edge pieces, no darker band in the middle of the small button (32 tall); floating heavier; gone with I. Screenshot | Textures, gradients, class colors and libraries 23 | |
| 71 | With the class-color AddOn: `/run V.Paint(VT,"class:player")`, then `/run V.Paint(VT,"class/player")`, then change your class color in that AddOn | Your class color, then a derived class gradient; both update after the change | Textures, gradients, class colors and libraries 24 | |
| 72 | `/dump V.ClassColor("MAGE")` and `/dump V.ClassFiles()` | A color, and this client's class list | Textures, gradients, class colors and libraries 25 | |
| 73 | `/run V.Animate.Fade(VF,0,1,{duration="emphasis"})` | The frame fades in over about a third of a second and stays visible | Textures, gradients, class colors and libraries 26 | |
| 74 | `/run V.Animate.Scale(VF,1,1.25)`, `/run V.Animate.Slide(VF,240,0)`, `/run V.Animate.Rotate(VT,360)` and `/run V.Animate.Color(VT,"white","crimson-50")` | Each plays. The color one tests the `VertexColor` animation type: if nothing happens and the texture just ends crimson, report it | Textures, gradients, class colors and libraries 27 | |
| 75 | `/run V.Animate.SetReducedMotion(true) V.Animate.Fade(VF,1,0)`, then `/run V.Animate.Fade(VF,0)`, then `/run V.Animate.SetReducedMotion(false)` | Alpha jumps to 0 at once, then to 1; no animation. The last line turns animation back on | Textures, gradients, class colors and libraries 28 | |
| 76 | Look at Lightning Bug's window buttons (`/lbug`), the buttons on the Components page (`/vui gallery`) and any VaultUI text | Lightning Bug's buttons are the small size, with 10-unit labels; md buttons have 12 and lg 14. All read comfortably, in the theme's font (Atkinson Next by default), not Friz Quadrata; line spacing in wrapped text looks right (`SetSpacing`). Say if labels look too big or too small | Textures, gradients, class colors and libraries 32 | |

The combat steps of this checklist (6 and 29 to 31) are in Session 17.

## Session 7: The VaultUI window

Goal: the window, its pages, Escape and keys, and Lightning Bug's close icon.

Setup: all AddOns from "Before you start". Turn "Show developer pages" **off** on About before row 78. Know your spell with a cast time and your spell with a targeting circle. Untick Motion Sickness.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 77 | `/reload` | Load check: no glowing bug button, no chat errors | Run a session 2 | |
| 78 | `/vui`; then click Appearance | The window opens at About, the page you used last (this session's setup), in the middle of the screen unless an earlier session moved it (row 110 resets the position). The title band shows "VaultUI" in Fredoka (round letters), the version line "version ..., plugin API 0.3" in the body font, the mode switch (sun and moon) and the X. There is no color swatch and there are no Dark and Light tabs. The navigation lists Appearance, Fonts, Motion and About only. After the click, under the selected Appearance row are its section links: Buttons, Sizes, Text, Surfaces | The VaultUI window 2 | |
| 79 | About: turn on "Show developer pages"; `/reload`; `/vui` | The navigation gains Developer: Palette, Textures, Gradients, Class colors, Media, Components, Testing. After the reload it is still on | The VaultUI window 3 | |
| 80 | Hover the X at the top right, then click it | A "Close" tooltip and a hover fill; the X is crisp; the window closes. Report P5 | The VaultUI window 4 | |
| 81 | Click the minimap's AddOns button, then VaultUI: left-click, then right-click | Left-click opens or closes the window; right-click lists modules and plugins in chat; the hover tooltip says "Left-click: open or close the window" | The VaultUI window 5 | |
| 82 | Drag the title bar near a corner, switch to Palette, `/reload`, `/vui` | It moves and stays on screen; after the reload it opens in the same place, at Palette | The VaultUI window 6 | |
| 83 | Press Escape with the window open | The window closes and the game menu does **not** open. A second Escape opens the game menu. Report P1 | The VaultUI window 7 | |
| 84 | With the window open, walk and turn with your movement keys | The character moves: keys still reach the game. Report P1 | The VaultUI window 8 | |
| 85 | Start a cast, press Escape | The cast is cancelled; the window stays. Report P2 | The VaultUI window 9 | |
| 86 | Pick a spell with a targeting circle, press Escape | Targeting is cancelled; the window stays. Report P2 | The VaultUI window 10 | |
| 87 | Right-click your own portrait to open its menu, press Escape | The menu closes; the window stays. A second Escape closes the window. Report P2 | The VaultUI window 11 | |
| 88 | Click in the Accent field on Appearance, press Escape twice | The first gives up the field's focus; the second closes the window | The VaultUI window 12 | |
| 89 | Open Components; open Appearance from the navigation and click another Accent swatch; go back to Components; click the mode switch in the title bar, then click it again | The examples follow each change; the switch shows the current mode (thumb right with a moon in dark mode, left with a sun in light mode) | The VaultUI window 15 | |
| 90 | Appearance: type `forest` in Accent | The examples turn green as you type the last letter; neutral and destructive Buttons keep their colors; the hover and pressed columns differ clearly from rest | The VaultUI window 16 | |
| 91 | Type `zinc`, press Enter; then `#ffff00` and Enter; then Reset | zinc: the field is outlined in red and one line under the last grid reads `Unknown color "zinc". Use a color family from /vui colors, or a hex color such as #ff8800.`; nothing changes. #ffff00: "Custom #..." under the Accent label names the yellow the buttons really get (the hex sets the hue only), and no swatch has Corner Lock brackets. Reset: azure again, with the brackets back on its swatch | The VaultUI window 17 | |
| 92 | Click a few swatches in the Accent, Secondary, Tertiary and Background grids; hover a few | Each change shows at once on the examples and backgrounds; text stays readable. The glowing Corner Lock brackets and the family name under each label follow each click (no brackets left on the old swatch). Each tooltip names its family | The VaultUI window 18; Dropdowns, swatch pickers and AddOn-list icons 14 and 15 | |
| 93 | Type `#ff8800` in the Accent field, press Enter; then Reset | "Custom #..." under Accent and no swatch has corner brackets; Reset brings back Azure, with the corner brackets on its swatch | Dropdowns, swatch pickers and AddOn-list icons 16 | |
| 94 | `/vui accent forest`, with Appearance open; then `/vui accent default` | The Accent grid's corner brackets move to Forest, then back to Azure | Dropdowns, swatch pickers and AddOn-list icons 17 | |
| 95 | Click the mode switch in the title bar until it shows light mode (or `/vui mode light`); open `/lbug`; `/reload` | The window and Lightning Bug's buttons switch to light; after the reload the mode is still light. Then `/vui mode dark` | The VaultUI window 19 | |
| 96 | Look at Appearance's Text section | Sizes read 8 to 30 units as listed; the paragraph's line spacing reads comfortably; the error text is readable in both modes | The VaultUI window 20 | |
| 97 | Motion: play each effect with each duration. Turn on Reduce motion; Fade out, Fade in, Scale; `/reload` | Each plays as chosen. Rotate played once turns a calm quarter turn; with Repeat it turns about once every 1.6 s at Standard, around the tile's centre. With reduced motion, Fade out makes the tile vanish at once, Fade in brings it back at once, Scale does nothing. The switch is still on after the reload. Then turn Reduce motion off | The VaultUI window 21 | |
| 98 | Palette: click a few swatches; "Use as accent", then "Use as secondary", "Use as tertiary" and "Use as background" | The outline moves to the clicked cell and the inspector line fills in; each button changes its color (Appearance shows it); the role table's hover and pressed swatches differ visibly from their fills | The VaultUI window 22 | |
| 99 | Textures: drag Layer alpha in Blend modes | ADD lightens and MOD darkens; note whether alpha changes MOD | The VaultUI window 23 | |
| 100 | Textures: Lighting, Masks (each corner choice, drag Width and Height), Shadows (each choice) | The blue and red boxes are lit the same way; corners keep their size as the box grows and Full is a pill, with no square corners and no seam where its two end caps meet; the shadows stand on a light backdrop in both modes, None, Surface and Floating are clearly different, and they fall off softly with no seams or dark band | The VaultUI window 24 | |
| 101 | Gradients: each check tile; drag Width and Height; Unpaint | Each tile matches its caption, the sublevel-6 tile shows the stand-in; the pieces follow the size; Unpaint leaves plain white | The VaultUI window 25 | |
| 102 | Gradients: Theme gradients; then pick another accent on Appearance, come back, and click the mode switch in the title bar (twice, to end in dark mode) | The theme gradients follow the accent and the mode | The VaultUI window 26 | |
| 103 | Class colors | Every class of this client with its localized name, color and gradient; yours marked "You"; the source line | The VaultUI window 27 | |
| 104 | Media: each type | Entries draw (no green or black boxes); fonts show sample text or "missing"; borders draw or say "could not draw"; Play plays a sound, or nothing: note which. Report P12 and P13 | The VaultUI window 28 | |
| 105 | Testing: "Register a test entry", then Media, Status bars | "VaultUI Test Stripes" is listed and draws stripes | The VaultUI window 29 | |
| 106 | Testing: "Send a test error"; "Broker right-click"; hover a broker button | Lightning Bug catches "VaultUI test error from the Testing page"; chat lists modules and plugins; the tooltip shows the launcher's lines | The VaultUI window 30 | |
| 107 | Components: every section | Switches are dark wells in the accent color with a spun-aluminium round thumb, not an egg shape; the on well is brighter. Switches toggle, sliders drag, inputs take text and Enter, tabs select, the small scroll area scrolls on its own; the event line updates; "Open About" goes to About. Report P6 and P11 | The VaultUI window 31 | |
| 108 | With every page visited once, click ten Accent swatches on Appearance quickly | No visible hitch. Report P9, with how long the first open took | The VaultUI window 33 | |
| 109 | `/vui gallery`; then turn developer pages off on About and `/vui gallery` again | The window opens at Components; then at About, with "Turn on developer pages to see the Components page." Turn developer pages back on | The VaultUI window 34 | |
| 110 | About: "Reset window position" | The window returns to the middle | The VaultUI window 35 | |
| 111 | `/lbug` | Lightning Bug's window has an X at the top right with a "Close" tooltip; it closes the window; Copy sits at the bottom right; no Close button at the bottom | The VaultUI window 36 | |
| 112 | `/vui accent default`, `/vui secondary default`, `/vui tertiary default`, `/vui background default` | Back to the default colors after the Palette and swatch rows | (clean-up) | |

The combat steps of this checklist (13, 14 and 32) are in Session 17. Step 37 is in Session 18.

## Session 8: Fonts page and dropdowns

Goal: the Fonts page, its dropdowns, the new fonts, and the Select component.

Setup: VaultUI Media enabled, "Show developer pages" on, Fredoka under Headings.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 113 | `/reload` | Load check: no glowing bug button, no chat errors | Run a session 2 | |
| 114 | `/vui`, open Fonts, read the font list | Groups from Clean to Fantasy (and "From other AddOns" if another AddOn registers fonts), with plain headings. Every sample is drawn in its own font. No row says "Not loaded yet" (if one does, the client was not fully restarted). Overpass and Public Sans are under Clean, Fira Code under Mono, each with a readable sample. Cinzel and Fredoka are tagged "Headings only". "No Russian letters" shows on every family without Cyrillic (Cinzel, Fredoka, Lexend, Oxanium, Public Sans and the Atkinson fonts). JetBrains Mono is not listed. The "Has ⌘" tag is readable (the page's own font may draw ⌘ as a box: note it) | Fonts, bar effects, textures and glows 2; Fonts and the hover scroll bar 4 | |
| 115 | Read the font list for status lines | No "The game could not read this font file" and no "Not loaded yet" line. A font that is not loaded shows two lines that say why, such as "Not loaded yet: quit and restart the game" and "The game finds new font files only when it starts." | Dropdowns, swatch pickers and AddOn-list icons 13 | |
| 116 | Type in the preview box; move the size slider in the Preview row (10 to 24); pick each Outline (None, Outline, Thick) | Every sample and numbers line follows within the same frame; Thick draws a visibly thicker outline than Outline | Fonts, bar effects, textures and glows 3 | |
| 117 | Click the Body dropdown | A list below it in the window's colors; every font name drawn in its own font; a check by the current one; fonts the game has not loaded show "(not loaded)" | Dropdowns, swatch pickers and AddOn-list icons 3 | |
| 118 | Pick another font | The list closes; the dropdown shows the new font's name in that font; every VaultUI text changes at once | Dropdowns, swatch pickers and AddOn-list icons 4 | |
| 119 | Open Headings, Monospace and Condensed in turn | Each lists its fonts in groups, each drawn in itself; opening one closes the one before | Dropdowns, swatch pickers and AddOn-list icons 5 | |
| 120 | Open the Headings dropdown | Fredoka is listed (drawn in itself) and selected. "Game default" is offered | Fonts and the hover scroll bar 2 | |
| 121 | Pick "Game default" under Headings, look at a page and at the title bar, then pick Fredoka again; `/reload` | The headings and the title "VaultUI" switch to the game font and back together, at once; the headings stay plain. After the reload Fredoka is still chosen | Fonts and the hover scroll bar 3; Plain headings and the Fredoka title 6 | |
| 122 | Open the Body dropdown, then the Monospace dropdown | Body offers Overpass and Public Sans (Fredoka only under "Show all"). Monospace offers Fira Code. Each name is drawn in its font, none "(not loaded)" | Fonts and the hover scroll bar 5 | |
| 123 | Choose Overpass, then Public Sans for Body; Fira Code for Monospace; look at a page with body text and at a code sample (the Fonts preview, or the gallery's mono text) | Body text draws in each face, normal and bold; code draws in Fira Code. ⌘ (if any sample shows it) draws in Overpass and Fira Code | Fonts and the hover scroll bar 6 | |
| 124 | In the Fonts preview, with Fira Code, type `=> != -> <= ===` | Expected: plain separate characters, no joined ligature arrows. Say what you see either way. Screenshot | Fonts and the hover scroll bar 7 | |
| 125 | Only if you had chosen JetBrains Mono for Monospace before this build: open the Monospace dropdown | Fira Code is selected and code draws in it. Otherwise skip | Fonts and the hover scroll bar 8 | |
| 126 | Body → Source Sans 3 | The window's body text and its bold text both change at once, and stay about the same apparent size | Fonts, bar effects, textures and glows 4 | |
| 127 | Body → Game default | Friz Quadrata again. Then pick Atkinson Hyperlegible Next for Body and set Monospace back to what it was | Fonts, bar effects, textures and glows 5 | |
| 128 | Open the Monospace dropdown | Lists only mono families until "Show all" is on | Fonts, bar effects, textures and glows 6 | |
| 129 | With "Show all" off, open the Body dropdown (a short list with no scroll bar) and turn the mouse wheel over the list | The list and the page behind it stay still; the list stays under its dropdown | Dropdowns, swatch pickers and AddOn-list icons 12 | |
| 130 | Open a dropdown, then click the game world; open it again and click the minimap | The list closes each time. Report S2 | Dropdowns, swatch pickers and AddOn-list icons 6 | |
| 131 | Open a dropdown and press Escape | The list closes and the window stays; Escape again closes the window. Report S1 | Dropdowns, swatch pickers and AddOn-list icons 7 | |
| 132 | Open a dropdown, then type `/vui mode light` in chat and press Enter; open it again and type `/vui mode dark` | The list repaints in the new mode and keeps each font (a click on the title bar's mode switch is a click outside, which closes the list first) | Dropdowns, swatch pickers and AddOn-list icons 11 | |
| 133 | Scroll so a dropdown sits low in the window, open it; then change the UI scale and repeat | The list opens above, not cut by the page edge, and draws above the window. Report S3 | Dropdowns, swatch pickers and AddOn-list icons 8 | |
| 134 | `/console uiscale 0.64`, then open the Fonts page's Select for the first time at that scale; then `/console uiscale 1.0` (or your usual scale) | The list's hairline frame and the lines between groups are one crisp pixel, the first time it opens. Say whether `/console uiscale` worked or you had to use the game's settings | Web look 23 | |
| 135 | Turn Exo 2 off | The reload line and a Reload button | Fonts, bar effects, textures and glows 7 | |
| 136 | Press the page's Reload button; open the Media page, Fonts | The UI reloads; Vault Exo 2 is gone from the font list | Fonts, bar effects, textures and glows 8 | |
| 137 | Turn Exo 2 back on | Listed again on the Fonts page without a reload | Fonts, bar effects, textures and glows 9 | |
| 138 | Open Components, the Select section; open each example; pick in each | The event line shows "Select: value = ..."; the disabled Select does not open; "Missing font" shows "(not loaded)"; "Disable all" disables the Selects too | Dropdowns, swatch pickers and AddOn-list icons 18 | |
| 139 | Paste `/run local f=UIParent:CreateFontString() print(pcall(f.SetFont,f,"Interface\\AddOns\\nope.ttf",12,""))` | Prints whether an unknown file raises an error or returns false. Copy the line into your notes. Report S4 | Dropdowns, swatch pickers and AddOn-list icons 19 | |
| 140 | Paste `/run print("\226\140\152 C")` in chat; open Components → Icon button and look at the `command` button | Note whether the game font draws ⌘ (session 13's question); the `command` icon is crisp (it is drawn at md only). No VaultUI screen shows a "⌘ + C" hint yet, so there is no hint to check | Fonts, bar effects, textures and glows 20 | |

The combat steps of the dropdown checklist (9 and 10) are in Session 17.

## Session 9: Motion page, glows and Motion Sickness

Goal: bar effects, glows, the probes, and reduced motion that follows the game's Motion Sickness setting.

Setup: VaultUI Media enabled, "Show developer pages" on, Reduce motion following the game (click "Follow the game" on the Motion page if it shows), Motion Sickness unticked.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 141 | `/reload`, `/vui`, open Motion and look at the Bars stage and the Glows stage, then `/lbug` | Load check: no glowing bug button, no chat errors. No Lightning Bug error from the Motion page. The scrolling bar effects (`current`, `undertow`, `wavefront`, `barber`) still move, through their tiled fallback. In Glows, `marching-ants` and `light-pillar` move too: the dashes march and the pillar's noise drifts up, with no white block | Run a session 2; Report link, Clear all and Motion Sickness 1 | |
| 142 | Motion → Bars, Level at 100, 50, 30 and 10 | `redline` invisible at 50 and visible at 30 and 10; `brim` visible only at 100; `spectrum` changes color between 50 and 10; every looping effect visibly moves and none loops faster than once a second; no preset shows "Not shown: too many effects are running" | Fonts, bar effects, textures and glows 11 | |
| 143 | Bars: bar textures at 1x and with the UI scale at its largest; then put the scale back | No visible seam in any strip; each shows its LibSharedMedia name | Fonts, bar effects, textures and glows 12 | |
| 144 | Motion → Glows; then drag Intensity and Speed from end to end | Every glow plays; world effects sit on the ground scene; `double-thump`, `star-scatter`, `pulse-ring` and `ground-rings` are invisible during their pauses and before their staggered start; Gate off hides all, on shows all; no hitch while dragging; the glow on the accent-coloured icon tiles is still visible | Fonts, bar effects, textures and glows 14 | |
| 145 | Watch "Marching ants" | The dashes march round the icon clockwise (along the top to the right, down the right side, back along the bottom, up the left), smoothly, without jumps. Note the label as shown | Section links and glows 10 | |
| 146 | Watch "Light pillar" in dark mode, then `/vui mode light` | A beam in the accent color rising from the point and fading upwards, with noise drifting up through it. It keeps its color: no white block in either mode. Then `/vui mode dark` | Section links and glows 11 | |
| 147 | Watch Flash for about ten seconds | Flash brightens the icon briefly about every 1.5 seconds, again and again | Section links and glows 12 | |
| 148 | Click another page while the glows run, come back, then close the window and reopen it | The Motion glows and the swatch corners stop when their page goes away and start again when it shows. No errors | Section links and glows 13 | |
| 149 | Motion: turn Reduce motion on | Loops stop and stay still; glows become a still border glow | Fonts, bar effects, textures and glows 15 | |
| 150 | With Reduce motion still on, go to Appearance; then back to Motion and turn it off; look at Appearance again | With reduced motion each selected swatch shows a still glow, no movement; say whether it spills onto the neighbours. Turned off, the corners animate again | Section links and glows 9 | |
| 151 | Paste `/run local A=LibStub("VaultComponentsLib-1.0").Animate local t=UIParent:CreateTexture() t:SetSize(64,64) t:SetPoint("CENTER") t:SetColorTexture(1,1,1) A.Fade(t,0,.8,{startDelay=2}) A.SetReducedMotion(true) C_Timer.After(3,function()print(t:GetAlpha())end)` | A white square appears in the middle at once, without fading, and chat prints about 0.8 (a delayed fade lands at its end when reduced motion turns on during its wait). Then turn Reduce motion off again on the Motion page and `/reload` to remove the square | Fonts, bar effects, textures and glows 16 | |
| 152 | Textures page | The library's textures, then a "VaultUI Media" section with the pack's textures; bar strips show "LSM: Vault Bar …", masks and sprites "Not in LibSharedMedia"; the four text lines of each tile fit without clipping | Fonts, bar effects, textures and glows 17 | |
| 153 | Testing → Probes → "Run probes" | Every probe prints pass, fail or "not run" with one line; G3's line is about the ring texture; F8 says "not run" (no public read yet). A1 says fail: the game makes a `TextureCoordTranslation` but setting it up fails (no `SetOffset` on build 71542); it prints one line and raises no Lightning Bug error. On a newer build, record what A1 says. Copy the whole list into your notes: F1, F7, F8, T1, A1, A4, A9, G3, G4, G5 | Fonts, bar effects, textures and glows 18; Report link, Clear all and Motion Sickness 2 | |
| 154 | The hand probes, when their feature is next: F2, F4 to F6, A2, A3, A5 to A8, G1, G2, G6, G7 | Write each result in your notes | Fonts, bar effects, textures and glows 21 | |
| 155 | `/vui`, open Motion with Motion Sickness unticked. If "Follow the game" shows, click it first: rows 149 to 151 set the Switch by hand | The Reduce motion Switch is off, its caption reads "Following the game's Motion Sickness setting.", no "Follow the game" button, glows move | Report link, Clear all and Motion Sickness 10 | |
| 156 | With the Motion page open, tick Options > Accessibility > Motion Sickness | The Switch turns on and the glows go still, with no `/reload`; no Lightning Bug error | Report link, Clear all and Motion Sickness 11 | |
| 157 | `/reload`; before opening the Motion page, look at a glow or an animation; then open Motion | Animations are already still; the Switch is on with the "Following the game" caption | Report link, Clear all and Motion Sickness 12 | |
| 158 | Click the Switch yourself (off), then untick and tick Motion Sickness again | Your choice stays; the caption reads "Animations end at once instead of playing." and "Follow the game" shows | Report link, Clear all and Motion Sickness 13 | |
| 159 | Click "Follow the game". Then `/dump C_CVar.GetCVar("CameraKeepCharacterCentered")` and `/dump C_CVar.GetCVar("CameraReduceUnexpectedMovement")` | The Switch matches the game again (on) and the button hides. Record whether the Switch followed live in row 156, and copy both `/dump` lines into your notes | Report link, Clear all and Motion Sickness 14 | |
| 160 | Untick Motion Sickness; `/reload` | Animations play; no errors | Report link, Clear all and Motion Sickness 15 | |

The combat steps of the fonts checklist (13 and 19) are in Session 17. Step 10 is in Session 18.

## Session 10: Lightning Bug's Report link and Clear all

Goal: the Report button, the GitHub link it builds, and Clear all.

Setup: "Show developer pages" on. A browser on a computer that can sign in to GitHub. Your second character for the last row.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 161 | `/reload` | Load check: no glowing bug button, no chat errors | Run a session 2 | |
| 162 | Testing: "Send a test error"; open `/lbug` and select it. Then `/run error("report test")` and select that problem | For the test error: a Report button left of Copy; "Full / short" moves left of it; the copy hint does not overlap the buttons. For the `/run` error (blamed on another AddOn or none): no Report button. Note how the three buttons at the bottom right look together | Report link, Clear all and Motion Sickness 3 | |
| 163 | Select the test error again and click Report | The box shows one GitHub link, highlighted; the heading says it opens a bug report; the hint says Ctrl+C (Command+C on a Mac). Typing does not change it; selecting another problem, or Full / short, brings the report back | Report link, Clear all and Motion Sickness 4 | |
| 164 | Press Ctrl+C (Command+C on a Mac) and paste the link into the browser's address bar | GitHub opens the Bug report form with the title, version, client and Lightning Bug output filled in. Record: did the AddOn dropdown take "VaultUI"? Was the Lightning Bug output textarea filled? If GitHub asked you to sign in, were the fields still filled after it? Do not submit | Report link, Clear all and Motion Sickness 5 | |
| 165 | Read the pasted Lightning Bug output | No character or realm name (they show as `<me>`), no local variables, no counts or dates | Report link, Clear all and Motion Sickness 6 | |
| 166 | In Lightning Bug's window, click Clear all | The list empties and the bug button hides | Report link, Clear all and Motion Sickness 7 | |
| 167 | `/run error("after clear")` | The bug button shows again, glowing. `/lbug status` still counts every error this session | Report link, Clear all and Motion Sickness 8 | |
| 168 | Log in on a second character of the same account; `/lbug`, "Session / all", and Report a VaultUI problem caught on the first character whose text names it, if there is one | The link shows `<me>`, not the first character's name | Report link, Clear all and Motion Sickness 9 | |

Log back in to your main character afterwards.

## Session 11: Web look

Goal: button faces, hover, press and ripple, fields, the switch, the Select, the window frame, and probes W-P1 to W-P4.

Setup: dark mode, default colors, "Show developer pages" on, Reduce motion following the game, Motion Sickness unticked.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 169 | `/reload` | Load check: no glowing bug button, no chat errors | Run a session 2 | |
| 170 | `/vui gallery`, dark mode, look at the Button rows | Gradient faces with a bright glow at the bottom centre, a 2 px frame in a brighter shade of the tone, white labels. Say whether the faces look like the website's | Web look 1 | |
| 171 | Move the mouse onto and off a primary (Default) button | A brighter face fades in over about a third of a second, and out again | Web look 2 | |
| 172 | Hold the mouse down on a primary button | It darkens slightly and shrinks a little; a light ripple spreads from the pointer, clipped to the rounded shape | Web look 3 | |
| 173 | Release | It returns to full size | Web look 4 | |
| 174 | Hover outline, outline-neutral, ghost and link buttons | Outline: a deeper primary tint; neutral: a lighter field; ghost: a primary tint with primary text; link: an underline. No purple anywhere. Say whether any link button is hard to read | Web look 5 | |
| 175 | Click into an Input, type, then click elsewhere | A 2 px frame turns to the ring color with a soft 3 px ring around it; it returns when the Input loses focus | Web look 6 | |
| 176 | Toggle a Switch | A dark well in the accent color with a spun-aluminium thumb that slides; the on well is brighter with a brighter frame. No flicker when the thumb stops. Say whether on and off are easy to tell apart | Web look 7 | |
| 177 | Open a Select | The trigger looks like the Input, with the soft ring flush around it while open, not touching the list; the list has a hairline ring and a shadow; rows hover in the `$accent` highlight fill. In the VaultUI window this follows your accent (azure by default), not a fixed purple: say which color you see | Web look 8 | |
| 178 | Look at the window corners, the title band and the dividers under it and under page controls, the edge between navigation and page, a card, and the selected navigation item | Rounded corners with a 2-unit accent frame; glowing accent dividers; no line between navigation and page (the page is a shade lighter); a card with rounded corners and a 2 px frame; the selected navigation row filled left to right with accent, secondary and tertiary fading to black, with a white label and rounded corners, and no bar on its left edge | Web look 9 | |
| 179 | Open Appearance from the navigation and pick another accent (teal) | Every gradient face, tint, switch well and focus ring follows. Then `/vui accent default` | Web look 12 | |
| 180 | Scroll the gallery quickly | No visible stutter compared to before | Web look 17 | |
| 181 | Look at the Warning button next to the Default one, in dark and in light mode | A deep gold face with a muted gold glow, the same in both modes (the website's amber-40), not a bright yellow one | Web look 18 | |
| 182 | Look at an invalid Input (or set one invalid) without clicking into it | A destructive frame and a soft destructive ring around it even while it is not focused; clicking into it keeps the destructive ring | Web look 19 | |
| 183 | Look at a segmented Tabs row (the gallery's Tabs section, or the Fonts page) | Labels in the normal text color, not grey; the selected segment a clearly visible blue (or accent) fill, deeper than the outline buttons' tint | Web look 20 | |
| 184 | Hover W-P4's pill "Ripple" button on the Testing page | The brighter hover face is a pill too: no square corners past the round ends | Web look 21 | |
| 185 | In dark mode with the accent set to gold (Appearance), press and hold an `outline-neutral` button; then the same in light mode | The label stays easy to read on the pressed field. In light mode, a pressed `outline-neutral` is a little darker than its hover, not lighter. Then `/vui accent default` and `/vui mode dark` | Web look 22 | |
| 186 | `/vui mode light` and repeat rows 170, 174 and 176 | The same shapes; light tints and fields. Then `/vui mode dark` | Web look 13 | |
| 187 | Turn on Reduce motion (Motion page), repeat rows 171, 172 and 176 | The hover face switches at once; no shrink, no ripple; the thumb jumps | Web look 14 | |
| 188 | On the Motion page click "Follow the game". Testing → Web look probes → "Run web look probes"; during W-P3 keep your eyes on "Press and hold"; then `/console uiscale 0.64`, run them again, and `/console uiscale 1.0` | Reduce motion is off, following the game. Four pass lines each time: copy them into your notes. By eye: W-P1's focus ring has round 12-unit corners and no stretched corners; W-P2's card frame is even on every side at both scales; "Press and hold" stays small for the 3 seconds; W-P4's ripple is cut to the pill. Report W-P1 to W-P4 at both scales | Web look 15 | |

The combat step of this checklist (16) is in Session 17.

## Session 12: Window frame, title band, mode switch and colors

Goal: the window as a card, the title band per accent, the mode switch, and the secondary and tertiary colors.

Setup: default colors, dark mode, "Show developer pages" on, Reduce motion following the game (click "Follow the game" on the Motion page if it shows).

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 189 | `/reload`, then `/vui` | Load check: no glowing bug button, no chat errors. The window opens with a thin azure frame all round, even on every side, and rounded corners with nothing square poking past them | Run a session 2; Window as a card 1 | |
| 190 | Hover the X in the title bar | The X shows its hover fill and stays readable on the band | Window as a card 3 | |
| 191 | Look under the title bar, and under the controls of Palette, Motion and Textures | A crisp accent line with a soft glow on both sides, not a wash. The glow fades near the ends of the line; note whether that looks deliberate or cut short. At the window's left and right edges the line does not brighten the frame noticeably. Screenshot | Window as a card 4 | |
| 192 | Look at the edge between the navigation and the page | No line. The page area is a shade lighter than the navigation column, and the edge can be seen | Window as a card 5 | |
| 193 | `/vui mode light` and repeat rows 189, 190, 191 and 192 | Same, in light colors. The body is still visibly lighter than the navigation (near white on near white: say if it is too faint). The glow lines read as a soft glow, not a blurred thick line. Screenshot. Then `/vui mode dark` | Window as a card 6 | |
| 194 | `/vui accent default`; look at the title bar, in dark and light mode | Shaded top to bottom in the accent's family, lighter at the top and darker at the bottom, the same in both modes. With azure, "VaultUI" and the version are solid light text (not graded) and read clearly at both ends. "VaultUI" is in Fredoka (round letters, heavier than the version), in the same color and size as before; the version is in the body font. The mode switch and the X still read. Screenshot | Headings, header and mode switch 5; Section links and glows 15; Plain headings and the Fredoka title 4 | |
| 195 | `/vui accent gold`, then `/vui accent lime`, then `/vui accent turquoise`; each in dark and light mode | A bright band in that color (not a dark, muddy one), with dark title and version text that reads clearly. The mode switch's well has a dark frame in the same color as the text, and the X still reads. Say whether the bright bands look good. Screenshot | Section links and glows 16 | |
| 196 | `/vui accent wheat`, then `/vui accent coral`, both modes | Wheat: a bright band, a little lighter than gold's, with dark text. Coral: a light-text band, a little darker than azure's. Both read | Section links and glows 17 | |
| 197 | `/vui accent #3060c0` (a hex blue), then `/vui accent #ffcc00` (a hex yellow), both modes | Both get a bright band with dark text (the hex blue too, unlike azure: say whether it looks right). Text, switch and X read. Screenshot | Section links and glows 18 | |
| 198 | `/vui accent #ffff00`, then `/vui accent gold`, then `/vui accent forest`, then `/vui accent #20203a`; each in light and in dark mode | The frame, title band and glow lines follow each accent at once. Yellow and gold get a bright band with dark title and version text, and the mode switch's well gets a dark frame in the text color. `#20203a` (a dark hex) also gets a bright, light grey-blue band with dark text, because a hex sets only the hue (ADR-0066). Say whether that looks right. No text on the bar is hard to read; the X still reads | Window as a card 7 | |
| 199 | `/vui accent royal`, `/vui accent #8040c0`, `/vui accent forest`; each in light and dark mode | The band follows each accent at once and stays in that color's family. The title, version, mode switch and X read on every one. Say whether forest's band looks too flat | Headings, header and mode switch 6 | |
| 200 | `/vui accent gold`, then `/vui accent royal`, in both modes. Then `/vui accent default` | "VaultUI" stays in Fredoka after each change (the band's repaint keeps the font) and reads on the band | Plain headings and the Fredoka title 5 | |
| 201 | Look at the mode switch left of the X, in dark mode, then click it | A wide rounded well in the secondary color (strawberry by default) with a round light thumb a little taller than the well. In dark mode the thumb is at the right with a moon on it and a sun in the well's empty end. The click slides the thumb left; the mode turns light and the thumb shows a sun, the well a moon. Screenshot | Headings, header and mode switch 7 | |
| 202 | Click the switch again; then `/vui mode light`, then `/vui mode dark` from chat | Back to dark with the moon. After each chat command the switch follows (thumb and icons on the right side), without sliding back and forth | Headings, header and mode switch 8 | |
| 203 | `/vui secondary pumpkin`, both modes | The switch's well turns pumpkin; its icons still read. Then `/vui secondary default` | Headings, header and mode switch 9 | |
| 204 | Look closely at the sun and moon (zoom a screenshot if needed) | The sun reads as a disc with rays, the moon as a crescent with clean tips; the thumb's icon moves with the thumb during the slide | Headings, header and mode switch 10 | |
| 205 | With Motion's "Reduce motion" on, click the switch | The thumb and its icon jump, with no slide. Then turn Reduce motion off | Headings, header and mode switch 11 | |
| 206 | Only if you have a way to turn VaultUI's Style module off (none from chat today): turn it off and `/vui` | The switch is greyed and does not respond. Expect to skip | Headings, header and mode switch 12 | |
| 207 | `/vui background slate`, then `/vui background purple`, in both modes | The navigation and the page area change together; the page area stays a shade lighter. Then `/vui background default` | Window as a card 10 | |
| 208 | Open Appearance; scroll with the mouse wheel over the color grids, over a field and over the tabs | The colors and the examples scroll together as one page; the wheel works over every control. The Button examples have most of the page's height | Window as a card 11 | |
| 209 | Scroll back up; type `#ff8800` in the Accent field and Enter; click Reset | The field holds the full value; Reset's label fits. Between the colors and the Buttons section a glowing accent line | Window as a card 12 | |
| 210 | Components: the "Surface and separator" section | Three separator pairs, each horizontal and vertical: a plain one, a glowing one, and a gradient one (black, through accent, secondary and tertiary, to black) | Window as a card 13 | |
| 211 | Drag the title bar to each screen corner and partly off screen; `/reload`; `/vui` | It drags as before and stays clamped by the window's own edge (the glow may go off screen); it reopens where you left it | Window as a card 14 | |
| 212 | Appearance: click a swatch in the Secondary grid, then one in the Tertiary grid | The Secondary and Tertiary example buttons (and their outline tints) change at once. The selected swatch's Corner Lock brackets and the color name follow each click | Window and style round 6 | |
| 213 | `/vui secondary forest`, `/vui tertiary #ff8800`, `/vui background slate` | Chat confirms each; after the hex, a second line says "Tertiary buttons use #..."; the window follows each | Window and style round 7 | |
| 214 | `/vui surface neutral`, then `/vui help` | The alias works and confirms as "background: neutral"; the help line lists accent, secondary, tertiary and background, not surface | Window and style round 8 | |
| 215 | Palette: click a swatch, then each of "Use as accent", "Use as secondary", "Use as tertiary" and "Use as background" | Each sets its color (look at Appearance) | Window and style round 9 | |
| 216 | Textures: the Lighting section, in dark mode and in light mode; choose a light fill and a dark one | The lit edges are a lighter tone of each box's color, not white; the shaded edges a darker tone, not black. The edges look part of the box | Window and style round 10 | |
| 217 | Components: look at the Switches at real size, off and on, in dark mode and in light mode | A mid-gray metal disc, a light rim at the top left (not white) and a darker rim at the bottom right; the frame is visible. Note whether the rings show at 14 px (sm) and 17 px (md) | Window and style round 11 | |
| 218 | Toggle a few Switches and watch the thumb slide | No shimmer or crawling rings while it moves; no flicker when it stops | Window and style round 12 | |
| 219 | `/vui accent default`, `/vui secondary default`, `/vui tertiary default`, `/vui background default`, `/vui mode dark`; `/reload` | Back to azure, strawberry, purple and neutral; kept after the reload; no errors | Window and style round 13 | |

## Session 13: Navigation, headings and section links

Goal: the sidebar's section links, its hover scroll bar, the plain Fredoka headings, the gradient dividers, and Corner Lock on the swatches.

Setup: default colors, dark mode, Reduce motion following the game (click "Follow the game" on the Motion page if it shows), Fredoka under Headings. Turn "Show developer pages" **off** before row 220.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 220 | `/reload`, then `/vui` | Load check: no glowing bug button, no chat errors. The title bar shows "VaultUI", the version, the mode switch and the X: no color swatch. The switch and the X sit centred on the bar, and the bar still looks balanced. Appearance is the first item in the navigation | Run a session 2; Section links and glows 1 | |
| 221 | Click Appearance, then Fonts, Motion and About in turn | Under the current page's name, its section headings are listed a little indented, in smaller, quieter text (Appearance: Buttons, Sizes, Text, Surfaces). Other pages show no links until you open them. Note whether the links read as children of their page | Section links and glows 2 | |
| 222 | On Appearance, click "Surfaces", then "Buttons", then "Surfaces" again | Each click jumps at once (no animation) so that heading is at the top of the page area, or as far as the page can scroll. "Appearance" stays selected; the clicked link gets a thin, fainter bar. The second click on Surfaces works too | Section links and glows 3 | |
| 223 | Scroll the Appearance page slowly with the mouse wheel, then drag its scroll bar | The thin mark moves to each section as its heading reaches the top, and back as you scroll up; at the very top the first link is marked. Say whether the mark is visible but clearly quieter than the page's own selection bar, in dark and light mode (`/vui mode light`, then `/vui mode dark`). If it does not follow, say so | Section links and glows 4 | |
| 224 | With developer pages still off, type `/vui gallery`; then hover the navigation | The developer pages and their links are gone; About shows and says how to turn them on. The navigation has no scroll bar, even on hover: the list fits | Section links and glows 6; Fonts and the hover scroll bar 15 | |
| 225 | Turn on "Show developer pages" on About; open Components, then Textures and Testing | Developer pages show their links only now. On Components (10 links) the navigation is taller than the window, and the list is scrolled so Components and all its links are in view. The scroll bar beside it shows only while the pointer is over the navigation or the wheel scrolls it. Each link jumps to its section | Section links and glows 5 | |
| 226 | On Components, keep the pointer over the page body, away from the navigation | The navigation is taller than the window, but no scroll bar shows beside it. The navigation list does not change width | Fonts and the hover scroll bar 9 | |
| 227 | Move the pointer over the navigation (a link, then the empty strip at its right edge) | The scroll bar fades in quickly and stays while the pointer is anywhere over the navigation, buttons included | Fonts and the hover scroll bar 10 | |
| 228 | Move the pointer back to the page body and wait | About half a second later the bar fades out, a little slower than it came in. Clicking where it was does nothing | Fonts and the hover scroll bar 11 | |
| 229 | With the pointer outside the navigation, then just inside it without moving, scroll the navigation with the wheel | The wheel scrolls the list and the bar shows; it fades out after the pointer leaves | Fonts and the hover scroll bar 12 | |
| 230 | Drag the bar's thumb, and keep dragging with the pointer outside the navigation; release | The bar stays while you drag, and fades out after you release outside | Fonts and the hover scroll bar 13 | |
| 231 | Motion: turn "Reduce motion" on; repeat rows 227 and 228; then turn it off | The bar appears and disappears at once, with no fade | Fonts and the hover scroll bar 14 | |
| 232 | Look at each page's title and section headings: Appearance, Motion, About, Palette, Textures, Gradients, Class colors, Media, Components, Testing, Fonts (its "Fonts" heading and the list's group headings, Clean to From other AddOns), and the navigation's "Developer" heading | Each is large (the size of "Developer"), in Fredoka: round, friendly letters, clearly heavier than the body text (SemiBold, not a thin Medium). Plain white, one color, no letter-by-letter colors, with the gradient divider underneath (under "Developer" too). Nothing overlaps or is cut off; there is room between a heading and what follows. Screenshot | Headings, header and mode switch 3; Fonts and the hover scroll bar 1; Plain headings and the Fredoka title 1 | |
| 233 | `/vui mode light` and look at the same headings and the "Developer" heading | Plain near-black, every letter readable on the page, the gradient divider still graded under each. Screenshot. Then `/vui mode dark` | Headings, header and mode switch 4; Plain headings and the Fredoka title 3 | |
| 234 | Click Appearance, then Fonts, in the navigation | The selected page's row is filled left to right with your accent, secondary and tertiary colors, fading to black at the right end, with white label text that reads everywhere. No accent bar at its left edge. The row's corners are rounded. Other rows are plain. Note whether the label is bold | Section links and glows 19; Plain headings and the Fredoka title 2 | |
| 235 | `/vui mode light` and look at the selected row; then `/vui secondary forest` and `/vui tertiary gold`; then all three back to default and `/vui mode dark` | The row keeps its colors and black end in light mode, the label still reads; the colors follow each change (they may look darker than the headings: say whether that is acceptable). Hovering the selected row changes nothing | Section links and glows 20 | |
| 236 | Click Motion, then a section link on it, then About | Each time only the current page has links under it; the page you left shows only its own name. The thin mark on a clicked link still shows next to the gradient row | Section links and glows 21 | |
| 237 | Look under every page title and section heading (Appearance, Fonts, Motion, About, every developer page and the Fonts list's group headings) | A thin line under each, fading in from black, through the accent, secondary and tertiary colors, and out to black, as wide as the page column (the title's across the page). No gaps or seams in the line; nothing overlaps the text below. The description under a page title is not crowded. Note any seam at your UI scale | Section links and glows 22 | |
| 238 | Look under the "Developer" heading in the navigation, then scroll the navigation on Components | The same line under the heading, from the list's left edge to the sidebar's edge; it scrolls with the heading. Say whether the short fade at each end reads on this short line | Section links and glows 23 | |
| 239 | `/vui mode light` and repeat rows 237 and 238 | The lines fade into the page (and the sidebar) at their ends instead of turning black; no dark dots at the ends. Then `/vui mode dark` | Section links and glows 24 | |
| 240 | Open Appearance and look at the selected color in each of the four grids (Accent, Secondary, Tertiary, Background) | Four glowing corner brackets slide in around each selected swatch, then breathe slowly. Their color is the same on every swatch: chosen against the page behind the grid (light in dark mode), and readable there. Say whether neighbouring swatches crowd it. Screenshot | Section links and glows 7 | |
| 241 | Click another swatch in the Accent grid; then type `#ff8800` in its field and Enter; then Reset | The corners move to the clicked swatch (none left on the old one). With the hex color no swatch has corners. Reset brings the corners back on the default swatch | Section links and glows 8 | |
| 242 | Look at the selected swatch in all four grids, in dark mode, then light mode | Glowing corner brackets on the selected swatch of each of the four grids, clearly visible in both modes. After the mode change they take the new mode's color. Screenshot. Then `/vui mode dark` | Section links and glows 25 | |
| 243 | Look at the Appearance page's colors block; type `#zz` in a field and Enter | Accent, Secondary, Tertiary and Background rows, then the status line; no Mode row and no Dark or Light buttons. The description says the title bar switch sets the mode. After `#zz`, the explanation shows on one line under the last grid and does not touch the line below. Then Reset | Section links and glows 26 | |
| 244 | Only if you have a way to turn VaultUI's Style module off (none from chat today): turn it off and look at page titles | Still plain, not graded. Expect to skip | Plain headings and the Fredoka title 7 | |

## Session 14: Part model and contract 0.9

Goal: the part model (phase F0) changes no look and raises no error.

Setup: default colors, dark mode, "Show developer pages" on, Reduce motion following the game (click "Follow the game" on the Motion page if it shows). The part model has been loaded since the full restart in Session 1, so Sessions 11 to 13 already show the look after this change. If you have screenshots from a run before this branch (or from the last passed run), compare with those. Otherwise these rows are a consistency check only: the headless snapshot (`tests/lib/resolve_snapshot.lua`) is the real proof that nothing changed.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 245 | `/reload` | Load check: no glowing bug button, no chat errors | Run a session 2 | |
| 246 | `/vui` and look at the window: frame, title band, navigation, the selected row, the mode switch | The same as before this change (see the session's setup for what to compare with) | Part model and contract 0.9 2 | |
| 247 | Open Components (`/vui gallery`) and look at every Button variant at md and sm, with hover and pressed forced, the Inputs, the Selects (open one), the Switches and the Surfaces | Exactly as before: same frames, faces, hover faces, rings, wells and thumbs. Screenshot | Part model and contract 0.9 3 | |
| 248 | Hover and press a few buttons, focus an Input, type into it, open and close a Select, flip a Switch | Same hover fade, ripple, press scale, focus ring and thumb slide as before | Part model and contract 0.9 4 | |
| 249 | `/vui mode light` and repeat rows 246 and 247 | Exactly as before in light mode. Screenshot. Then `/vui mode dark` | Part model and contract 0.9 5 | |
| 250 | `/run print(LibStub("VaultComponentsLib-1.0").Parts("Button").root.kind)` | Prints `box` | Part model and contract 0.9 6 | |
| 251 | Open Lightning Bug's window (`/run error("part model")`, then click the bug button) | It opens and looks as before, with no error other than the test one | Part model and contract 0.9 7 | |

## Session 15: VaultLab shape and HUD probes

Goal: phase F1's probes SH1 to SH10 and HD1 to HD14, run from `/vlab`.

Setup: VaultLab enabled (from the full restart). Lightning Bug on. A character that can fight, a training dummy, a hostile NPC that casts spells (one with buffs or debuffs for HD13), and any target for a raid marker. Each probe shows its own steps: follow them. Pick a probe on the left, read its steps, press Run; when it asks for your eyes, press Pass or Fail and type a note if something looked odd.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 252 | `/reload` and wait ten seconds | Load check: no Lightning Bug error; the bug button does not glow | Run a session 2; VaultLab: F1 shape and HUD probes 1 | |
| 253 | `/vlab` | The VaultLab window opens, with a Shapes group (SH1 to SH10) and a HUD group (HD1 to HD14) | VaultLab: F1 shape and HUD probes 2 | |
| 254 | Shapes: out of combat, run SH1, SH2 and SH4 to SH10 one at a time. Run SH9 twice and do not move while it runs | Each draws on the stage, logs its checks and asks a question. Answer with Pass or Fail | VaultLab: F1 shape and HUD probes 3 | |
| 255 | SH3: in the game's settings set the UI scale to 0.64, run SH3 and answer; repeat at 1.0 and 1.15. Put the scale in the note each time, then put your usual scale back | Outside the round corners everything stays solid at every scale. The last box is a control and may look wrong | VaultLab: F1 shape and HUD probes 4 | |
| 256 | HD3, HD4, HD5 and HD14: run them out of combat; for HD5 and HD14 then fight a training dummy | The bars and icons behave as the steps say | VaultLab: F1 shape and HUD probes 5 | |
| 257 | HD1, HD2 and HD13: target a hostile NPC that casts spells (HD13: one with buffs or debuffs on it), press Run, then fight it | Each probe stays "waiting" until the cast or aura comes. The log says whether each call worked | VaultLab: F1 shape and HUD probes 6 | |
| 258 | HD9 and HD10: target an enemy, press Run, fight it | The number and the colours follow its health in combat | VaultLab: F1 shape and HUD probes 7 | |
| 259 | HD6: target anything, press Run. Put a raid marker on the target, change it once, then clear it | Write in the note what the left icon showed with no marker | VaultLab: F1 shape and HUD probes 8 | |
| 260 | HD8 and HD11: press Run out of combat, then start a fight. HD8: right-click the blue button in and out of combat | HD8: the unit menu opens both times. HD11 changes a test box once, when combat lockdown begins; it needs no eyes. "Interface action failed" during HD11 is expected | VaultLab: F1 shape and HUD probes 9 | |
| 261 | HD7: out of combat, target something, press Run, then follow its Edit Mode, combat and reset steps. Then run it again and `/reload` instead of resetting | Blizzard's target frame stays hidden until `/vlab reset` or `/reload`, then comes back and works | VaultLab: F1 shape and HUD probes 10 | |
| 262 | HD12: out of combat, press Run, cast a spell, follow its Edit Mode steps, then `/vlab reset` | The bottom frames keep their places; the cast bar comes back after the reset | VaultLab: F1 shape and HUD probes 11 | |
| 263 | `/reload` after HD7 and HD12, even if they passed | VaultLab's hook on the target frame is gone; no errors | VaultLab: F1 shape and HUD probes 12 | |
| 264 | `/vlab report`, press Ctrl+C (Command+C on a Mac), and paste the whole report into chat for the agent | One table row per probe, with status, verdict and note, then each probe's log | VaultLab: F1 shape and HUD probes 13 | |

`/vlab list` prints every probe's letter in chat, `/vlab reset` undoes probe changes and keeps the results, and `/vlab clear` forgets all results. Results survive `/reload`, so you can copy the report once at the end. A probe marked M (missing) means Forever lacks the API it needs: that is a result, not a bug.

## Session 16: Bright and dark places

Goal: the window's dark glow keeps it apart from the scene.

Setup: stand in the bright outdoor spot. Default colors.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 265 | `/reload` | Load check: no glowing bug button, no chat errors | Run a session 2 | |
| 266 | In the bright place, open the window, dark mode then light mode | A dark glow around the whole window, a little heavier below, so it looks raised above the game. Say whether it is too heavy in light mode. Screenshot | Window as a card 8 | |
| 267 | Go to the dark place and look again, both modes | The glow still separates the window from the scene; it does not look like a dirty smear. Screenshot. Then `/vui mode dark` | Window as a card 9 | |

## Session 17: Combat pass

Goal: every combat step left over from the checklists above, at the training dummy. Watch for "Interface action failed because of an AddOn" and for the bug button lighting up.

Setup: stand at a training dummy. "Show developer pages" on, VaultUI Media on.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 268 | `/reload` (the load check: no glowing bug button, no chat errors). Then fight the dummy and, on the first probe run since the reload, Testing → Probes → "Run probes" in combat | The A4 line does not change the G3 and G4 results; no "Interface action failed". Copy the lines into your notes | Run a session 2; Fonts, bar effects, textures and glows 19 | |
| 269 | `/reload`, start combat on the dummy, then `/vui` | The window builds and opens in combat. Change the accent and switch pages: all works. Escape opens the game menu and the window stays. Close it with the X. No "Interface action failed because of an AddOn". Report P3 | The VaultUI window 13 | |
| 270 | After combat, `/vui`, walk, then Escape | Movement keys work at once; Escape closes the window again. Report P14 | The VaultUI window 14 | |
| 271 | Hover several icon buttons during combat, then use your action bars | No "Interface action failed because of an AddOn". Report P7 | The VaultUI window 32 | |
| 272 | Fight the dummy; during the fight, open a Fonts page dropdown, pick a font, open it again, click outside | It opens, picks and closes; no "Interface action failed"; no Lightning Bug error. Escape opens the game menu in combat (expected); the list stays until a click outside | Dropdowns, swatch pickers and AddOn-list icons 9 | |
| 273 | After combat, open a dropdown, pick a font, open it again and press Escape | All work again as in rows 118 and 131 | Dropdowns, swatch pickers and AddOn-list icons 10 | |
| 274 | Motion → Bars: "Use my health", fight the dummy | `wake` shows a draining loss chunk after each hit; no Lightning Bug errors | Fonts, bar effects, textures and glows 13 | |
| 275 | In combat, hover and click window buttons | Faces, dim and ripple work; no "Interface action failed"; no Lightning Bug errors | Web look 16 | |
| 276 | Fight the dummy with the window open; drag it and change the accent | All works; no "Interface action failed"; no Lightning Bug errors | Window as a card 15 | |
| 277 | Fight the dummy with the window open; click the mode switch and change the accent | All works; no "Interface action failed"; no Lightning Bug errors | Headings, header and mode switch 13 | |
| 278 | Fight the dummy with the window open; click section links and swatches and scroll | All works; no "Interface action failed"; no Lightning Bug errors | Section links and glows 14 | |
| 279 | Fight the dummy with the window open; hover and scroll the navigation, change fonts | All works; no "Interface action failed"; no Lightning Bug errors | Fonts and the hover scroll bar 16 | |
| 280 | Open and close the minimap compartment menu, then fight the dummy using your action bars | No "Interface action failed because of an AddOn" blaming VaultUI | Textures, gradients, class colors and libraries 6 | |
| 281 | Run the test-frame line from Session 6. In combat: `/run V.Animate.Fade(VF,0,1)` (it plays), then the same on a frame built from a secure template (nothing happens); then use your action bars | No "Interface action failed" | Textures, gradients, class colors and libraries 29 | |
| 282 | Paint a Blizzard texture (for example the player frame's portrait ring) with `"$primary"`, then `V.Unpaint` it, then fight the dummy | The original color returns. No taint report in combat | Textures, gradients, class colors and libraries 30 | |
| 283 | In combat, paint a texture whose frame is protected with a multi-stop gradient, then resize that frame in combat if you can | A two-color stand-in in combat; the full gradient after combat; no "Interface action failed" | Textures, gradients, class colors and libraries 31 | |

## Session 18: Without an AddOn

Goal: Lightning Bug and VaultUI cope when the library or the media pack is missing.

Setup: none beyond the run so far. This session needs three trips to character select (log out, change the AddOn list, log in) and no full restart: no file is added or removed, so the game already knows every file.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 284 | Log out to character select, disable Vault Components Lib (VaultComponentsLib) in the AddOn list, log in, `/lbug` | A gold X at the top right with a hover fill and a "Close" tooltip; it closes the window | The VaultUI window 37 | |
| 285 | Log out to character select, turn Vault Components Lib back on and disable VaultUI Media, log in; then open the Fonts, Motion and Textures pages | Fonts shows the four core families only: Atkinson Hyperlegible Next, Atkinson Hyperlegible Mono, IBM Plex Sans Condensed and Fredoka. Headings still draw in Fredoka. On Motion, media-only effects say "Needs the media AddOn". The Textures page's Texture packs section says "No texture pack is loaded. VaultUI Media adds one." Then log out to character select, turn VaultUI Media back on, and log back in | Fonts, bar effects, textures and glows 10 | |

## Session 19: Finish

Goal: write the SavedVariables and confirm nothing was lost.

| # | Do | Expect | From | Result |
| --- | --- | --- | --- | --- |
| 286 | `/lbug` | No Lightning Bug errors from any row above, other than the test errors you made on purpose | Dropdowns, swatch pickers and AddOn-list icons 20 | |
| 287 | `/reload` | The fonts, accent and background you picked are kept; no errors. The game writes `LightningBugDB`, `VaultUIDB` and VaultLab's results now | Run a session 7; Dropdowns, swatch pickers and AddOn-list icons 21; Foundation load 11; Textures, gradients, class colors and libraries 33; The VaultUI window 38; Fonts, bar effects, textures and glows 23 | |

Then tell the agent the run is done. The agent reads `LightningBugDB` and `VaultUIDB` through a shell glob, so the account folder name is never typed.

## Notes to report

Report these even when every row passed.

- Anything that printed in chat at login, and whether the bug and its glow ring look right (both are PNG files).
- Which sound the bug played in row 8: the buzz or the raid-warning sound.
- The exact chat lines in Sessions 3 and 4; the exact AddOn names in rows 17 and 18; whether the reload happened by itself in rows 29 and 32, and any Blizzard popup.
- Any label that was hard to read, with its accent, background and mode. Families that look wrong by eye (try wheat, mahogany and `#ffffff`). Whether `/reload` felt slower.
- Screenshots of the Session 6 rows marked "Screenshot", and any frame-rate drop while the gradients in rows 61 to 63 are on screen.
- Window probes by number: P1, P2, P3, P5, P6, P7, P9, P11, P12, P13 and P14 (section 13 of [the window spec](../plan/vaultui-window.md)). Whether icons look crisp at each size, diagonals included (P5), whether round thumbs look round (P6), and how long the first open took (P9).
- Fonts probes: the "Run probes" list (F1, F7, F8, T1, A1, A4, A9, G3, G4, G5) from rows 153 and 268, and the hand probes F2, F4 to F6, A2, A3, A5 to A8, G1, G2, G6 and G7. F8 "not run" and A1 "fail" on build 71542 are expected, not regressions.
- Select probes S1 to S4; the S4 line; the two `/dump` CVar lines from row 159.
- Web look probes W-P1 to W-P4 at both UI scales (0.64 and 1.0), and whether `/console uiscale` worked.
- How the fonts read at the smallest sizes, whether a font change keeps text about the same size, and whether "Restart the game to load new files" ever showed in chat, and for which file.
- How the AddOn-list icons look at the list's size; whether any font name is hard to read in its own font in a dropdown; how the three buttons at the bottom right of Lightning Bug's window look together; the three GitHub answers from row 164.
- Whether the faces look like the website's; whether the Switch's on and off states are easy to tell apart; whether any link button is hard to read (ADR-0059); the Select hover color you saw in row 177.
- Whether the switch rings show and shimmer at 14 and 17 px; how the dark glow reads over bright and dark scenes; whether the body and sidebar step shows in light mode; any navigation label that was empty after the restart, and for how long; whether the section mark follows the wheel and the scroll bar; any seams in the heading lines at your UI scale.

## What to paste back

1. The branch and commit.
2. Pass or fail per row number, with a few words on anything odd. "Not run" and why for rows you skipped.
3. Your notes from "Notes to report".
4. The probe lines: the "Run probes" lists, the hand probes, S1 to S4, P1 to P14, and W-P1 to W-P4.
5. The whole `/vlab report` output from row 264.
6. The screenshots, named by row number.

## Steps left out

Every source step that has no row of its own, or that was merged into another row as a duplicate, is listed here, so nothing disappears without a reason. A merged step, and a superseded step whose check moved into a row, is also named in the From column of each row it went to. For the other superseded steps, "Where it went" only points to the rows that now check that part of the window.

| Source step | Why | Where it went |
| --- | --- | --- |
| Foundation load 1 | Duplicate: the session load check, now with the four AddOns plus VaultLab that `bun run dev:link` links (ADR-0087) | Rows 1 and 3 |
| Foundation load 11 | Duplicate: the generic closing `/reload` | Row 287 |
| Textures, gradients, class colors and libraries 1 | Duplicate: the load check after the full restart | Row 3 |
| Textures, gradients, class colors and libraries 33 | Duplicate: the generic closing `/reload` | Row 287 |
| The VaultUI window 1 | Duplicate: the load check | Row 3 |
| The VaultUI window 38 | Duplicate: the generic closing `/reload` | Row 287 |
| Fonts, bar effects, textures and glows 1 | Duplicate: the load check; the VaultUI Media icon is checked with all four icons | Rows 1, 2 and 3 |
| Fonts, bar effects, textures and glows 23 | Duplicate: the generic closing `/reload` | Row 287 |
| Dropdowns, swatch pickers and AddOn-list icons 2 | Duplicate: the load check | Row 3 |
| Dropdowns, swatch pickers and AddOn-list icons 20 | Duplicate: the closing error check, needed once at the end | Row 286 |
| Plain headings and the Fredoka title 6 | Duplicate: the same action as Fonts and the hover scroll bar 3, which now also checks the title (ADR-0069) | Row 121 |
| Part model and contract 0.9 1 | Duplicate: the load check | Row 3 |
| VaultLab: F1 shape and HUD probes 1 | Duplicate: the load check | Rows 3 and 252 |
| Web look 10 | Superseded: ADR-0065 removed the title bar swatch and its "Change colors" tooltip. The title bar now has "VaultUI", the version, the mode switch and the X | Row 220 checks the title bar |
| Web look 11 | Superseded: there is no swatch to click (ADR-0065). Appearance is the first navigation item | Row 179 opens Appearance from the navigation |
| Window and style round 1 | Superseded: ADR-0064 replaced the 0.5 s first-use repaint (ADR-0062) with a repaint per path, size and flags. Its `/lbug` font-report check moved | Rows 4 and 6 |
| Window and style round 2 | Superseded: ADR-0069 made the navigation's "Developer" heading plain, with no letter-by-letter colors | Row 232 |
| Window and style round 3 | Superseded: ADR-0069; headings no longer follow the accent | Rows 232 and 233 |
| Window and style round 4 | Superseded: ADR-0069 removed the graded heading, so the amber darkening in light mode no longer applies | Row 233 |
| Window and style round 5 | Superseded: ADR-0066 removed the Mode row; ADR-0063 moved the colors into the scrolling body | Row 243 |
| Window as a card 2 | Superseded: the left-to-right title bar is gone. ADR-0064 shades the band top to bottom and replaced the Dark and Light tabs with a switch; ADR-0065 removed the swatch; ADR-0066 picks a band per hue | Rows 194, 195, 201 and 220 |
