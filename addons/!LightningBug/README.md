# Lightning Bug

An error catcher for World of Warcraft: Forever. When an AddOn raises a Lua error, a small glowing bug appears instead of a pop-up. Click it to see every error, grouped by kind, with the AddOn to blame, what the error means in plain words, and a report you can copy for the AddOn's author.

Lightning Bug replaces BugGrabber and BugSack. You need nothing else.

Status: early development (0.x).

## What it does

- Catches Lua errors from every AddOn, including errors raised while other AddOns load: its folder name starts with `!`, so it loads first.
- Also picks up the errors the game recorded before Lightning Bug loaded (from Blizzard's own AddOns and from AddOns that load earlier). It reads the game's own error list once, so nothing is counted twice. Their reports say "First caught by the game's own error list". It keeps up to 100 of them; warnings count only when you record warnings. An entry it is not allowed to read shows as a hidden error.
- Records blocked and forbidden actions (the game stopping an AddOn from doing something during combat), and, if you turn it on, the game's Lua warnings.
- Groups repeats into one problem with a count, so a broken AddOn that errors every frame shows up once.
- Keeps errors across `/reload` and logins: up to 250 kinds, and up to 150 new kinds per session.
- Never reads values the game keeps secret during combat; such messages show as hidden.
- Copies and Report links swap your character and realm names, and those of every character that logged in on this account with Lightning Bug, for `<me>`.

## If you have BugGrabber

The game has one slot for an error catcher. BugGrabber loads before Lightning Bug, takes that slot and locks it, so while BugGrabber is turned on, Lightning Bug can't catch Lua errors. It still records blocked actions and, if you turn it on, Lua warnings.

When that happens:

- The bug button shows with a red "!", even with no errors (unless you set `/lbug button never`). Hover it for the reason.
- One chat line says so when you log in.
- The window shows a notice with a "Turn off BugGrabber and reload" button. Click it twice: the first click asks you to confirm, and the question goes away after a few seconds.
- Or type `/lbug replace`, which does it at once.

Either way, Lightning Bug turns off BugGrabber, and BugSack if you have it, for every character, saves your AddOn list and reloads. The game may not let an AddOn reload the UI. If nothing happens, type `/reload`: the AddOn list is already saved, and until you reload, the notice, the button and `/lbug status` ask for `/reload` instead of offering the fix again. To go back, turn BugGrabber on again in the AddOn list.

If BugGrabber comes as a copy inside another AddOn, or another AddOn locks the slot, Lightning Bug can't tell which AddOn it is. It explains in the window and in `/lbug status`, and turns nothing off: that choice is yours.

Lightning Bug never reads BugGrabber's saved errors, so errors BugGrabber caught stay in BugGrabber.

### When another AddOn takes over the error handler

Some AddOns that load after Lightning Bug, such as Talents Forever and Macro Vault Pro, put their own error handler in the slot. Most of them pass every error on, so Lightning Bug still catches it. Lightning Bug does not warn you in chat about this. `/lbug status`, the window and the bug's tooltip say that another AddOn took over the error handler, and once an error comes through, they say which AddOn passes errors on. To check at once, type `/lbug test`: it raises one harmless test error and tells you whether it arrived. Other AddOns that log errors, and the game's error window, see that test error too.

## The bug button

| Action | Does |
| --- | --- |
| Left-click | Open or close the window |
| Drag | Move the button (while unlocked) |
| Right-click | Lock or unlock the button |

In its default setting (`/lbug button errors`) the button shows once an error is caught this session. Clear all hides it until the next error. The button glows while there are errors you haven't looked at. A red "!" means another AddOn stops Lightning Bug from catching Lua errors (see above).

## The window

Click the bug, or type `/lbug`, to open the window. Close it with the X at the top right (hover it for a "Close" tooltip), or with `/lbug` again. At the bottom right, Copy selects the report so you can press Command+C on a Mac or Ctrl+C elsewhere (the hint under the report says which); Escape then gives the keys back to the game. Full / short switches the report between its full and short forms. At the bottom left, Session / all switches between this session's errors and every stored one, and Clear all forgets every stored error and hides the bug button until the next one (unless you set `/lbug button always`).

**Report a bug in our AddOns.** Report, left of Copy, shows only for errors from VaultUI, VaultComponentsLib, VaultUI Media or Lightning Bug itself. It does not show for a copy of VaultComponentsLib that another AddOn carries in its own folder: report those to that AddOn's author. Click Report and the box holds a link instead of the report. Press Ctrl+C (Command+C on a Mac), paste the link into your browser's address bar, and GitHub opens our bug form with the AddOn, its version, your game build and the error already filled in. Check the form, add your steps and submit; you need a GitHub account. Nothing is sent from the game. The link never holds the error's local values, and character and realm names in it are replaced with `<me>`. AddOns cannot copy to your clipboard or open a browser themselves, which is why it takes the copy and paste. Selecting a problem or Full / short brings the report back. There is no Close button at the bottom, and Escape does not close the window yet.

## Slash commands

| Command | Does |
| --- | --- |
| `/lbug` or `/lightningbug` | Open or close the window |
| `/lbug status` | Whether it is catching errors itself, through another AddOn that passes them on, is blocked (and by what), or another AddOn took over the error handler; then this session's counts, and how many errors it read from the game's own error list |
| `/lbug test` | Raise one harmless test error, and say whether it reached Lightning Bug |
| `/lbug replace` | When BugGrabber blocks Lightning Bug: turn off BugGrabber and BugSack for every character, and reload |
| `/lbug lock`, `/lbug unlock`, `/lbug reset` | Lock, unlock or re-place the button |
| `/lbug clear` | Forget every stored error (as Clear all) |
| `/lbug button always`, `errors` or `never` | When the button shows: always, once an error is caught since login or the last Clear all (the default), or never |
| `/lbug sound buzz`, `game` or `none` | The sound for new errors |
| `/lbug locals on` or `off` | Keep each error's local variables (off by default: they can hold names and chat text) |
| `/lbug chain on` or `off` | Pass errors on to the game's own error handler (on by default) |
| `/lbug blocked`, `warnings` or `chat` with `on` or `off` | Record blocked actions, record Lua warnings, print a chat line for each new error |

## License

MIT. See the repository's `LICENSE`.
