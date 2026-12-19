# ADR-0022: Lightning Bug replaces BugGrabber, and offers to turn it off

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (replace BugGrabber; offer to turn it off); agent (the details)
- **Related:** ADR-0003, ADR-0014, ADR-0020 (superseded by this ADR), ADR-0021, [research 10](../research/10-error-catcher-technical.md)

## Context

ADR-0014, kept by ADR-0020, made Lightning Bug a display over BugGrabber whenever BugGrabber was installed. Lightning Bug then read BugGrabber's database and events instead of catching errors itself.

The owner now wants Lightning Bug to replace BugGrabber, and wants our own solutions everywhere (ADR-0021).

One fact limits what "replace" can mean. BugGrabber's folder, `!BugGrabber`, sorts before `!LightningBug`, so it loads first. It installs its handler, then replaces the global `seterrorhandler` with an empty function (research 10, section 3). While BugGrabber is enabled, no AddOn that loads after it can install an error handler. Fighting for the slot breaks BugGrabber and every AddOn built on it, and research 10 rejects it.

Blizzard's own error frame (`ScriptErrorsFrame`) keeps every error it receives in `errorData`, whether or not its popup is turned on. It does so before any AddOn loads. Verified (Blizzard source) at the pinned build: `Blizzard_ScriptErrorsFrame.lua`, `DisplayMessageInternal` and `AddErrorData`.

## Decision

Everything in ADR-0020 stands except its BugGrabber parts, which this ADR replaces:

- **Lightning Bug is the whole error catcher:** its own handler, its own storage (`LightningBugDB`), its own window. It never reads BugGrabber's database, events or SavedVariables, never provides a BugGrabber-compatible global or API, and never fires BugGrabber's events. BugSack and other BugGrabber displays do not work with it.
- **No `## OptionalDeps`.** Lightning Bug depends on nothing.
- **Modes**, checked when it loads and again when it matters:
  - `native`: our handler holds the slot.
  - `blocked`: `seterrorhandler` had no effect, because BugGrabber (as its own AddOn or as a copy inside another AddOn) or some other AddOn disabled it.
  - `displaced`: we held the slot and another AddOn replaced our handler later.
- **When blocked by BugGrabber installed as its own AddOn:**
  - The bug button shows with a warning mark, even with no errors, unless the player set the button to `never`.
  - The window shows a notice and a button, "Turn off BugGrabber and reload", which takes two clicks.
  - `/lbug replace` does the same in one step, because typing it is already deliberate.
  - The action disables `!BugGrabber`, and `BugSack` if it is installed, for every character. It saves the AddOn list and reloads the UI.
  - A chat line says so once per session.
- **When blocked by a copy of BugGrabber inside another AddOn, or by an unknown AddOn,** the notice says what Lightning Bug can tell. It offers no automatic fix, because turning off the host AddOn is the player's call.
- **While blocked,** Lightning Bug still records blocked and forbidden actions, and Lua warnings when that setting is on. Those are game events and do not need the handler slot.
- **Back-fill from Blizzard's error frame.** When Lightning Bug loads, it copies the errors Blizzard's own error frame recorded before then: errors from Blizzard's AddOns and from AddOns that load earlier than ours. The rules:
  - It only reads, under `pcall`, and checks every value for secrets as the handler does.
  - It never writes to Blizzard's frame or tables.
  - It reads those errors once, so errors that reach Blizzard's frame later, through our chained handler, are not counted twice.
- **Sources (ADR-0019, narrowed):** we read BugGrabber and BugSack only to learn the names we detect, `!BugGrabber`, `BugSack` and the `BugGrabber` global. Their data format is no longer used.

## Consequences

- Players need nothing besides Lightning Bug. Players who have BugGrabber see one notice, and one click switches them over.
- Until the player turns BugGrabber off, Lightning Bug catches no Lua errors, only blocked actions and warnings. The notice makes that plain rather than showing half the picture.
- BugSack users lose BugSack when they switch. Lightning Bug's window does that job.
- The capture code shrinks: BugGrabber display mode and its back-fill from BugGrabber's database are deleted.
- Errors from AddOns that load before Lightning Bug are now caught through Blizzard's frame. BugGrabber cannot do that.

## Alternatives considered

- **Keep reading BugGrabber's errors while it stays enabled:** nothing is lost in the meantime, but Lightning Bug would still depend on BugGrabber. The owner chose not to.
- **Load before BugGrabber and keep the slot:** a fight over one slot. It breaks BugGrabber and every AddOn built on it (research 10, alternative A).
- **Provide a BugGrabber-compatible API so BugSack keeps working:** a fake global that clashes when the real BugGrabber is installed, and it is someone else's interface rather than our own.
