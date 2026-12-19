# ADR-0014: Lightning Bug: an independent core that coexists with BugGrabber

- **Status:** Superseded by ADR-0020
- **Date:** 2026-12-17
- **Decided by:** Agent, within the owner's brief (reversible)
- **Related:** ADR-0003, ADR-0006, ADR-0016, [research 10](../research/10-error-catcher-technical.md), [research 13](../research/13-monorepo-and-release-tooling.md)

## Context

Lightning Bug must catch Lua errors from any AddOn, show a movable, lockable glowing bug button, and open a window with the error details. Later it adds performance metrics and an AddOn bisect mode ("Divide and Conquer").

Facts that shape the design (research 10):

- There is one global error handler slot (`seterrorhandler`). Only **uncaught** errors reach it; errors inside another AddOn's `pcall` never do. Blocked actions are the events `ADDON_ACTION_BLOCKED` and `ADDON_ACTION_FORBIDDEN`, not errors.
- BugGrabber takes the slot and turns `seterrorhandler` into a no-op. Fighting it breaks BugSack and every tool built on it.
- Error messages can be **secret values**. Using one as a table key or parsing it raises an error.
- `CopyToClipboard` is restricted to secure code.
- With LibStub, the newest copy of a library wins wherever it came from, so a broken library could break a catcher that depends on it.

## Decision

- **No dependencies in the capture path.** Catching, storing and the bug button use only the WoW API, initialise at file scope, and never need VaultComponentsLib or any library. The window uses VaultComponentsLib when it is loaded (`## OptionalDeps: VaultComponentsLib`) and plain frames otherwise.
- **Load early.** Folder `!LightningBug` (ADR-0003); `## OptionalDeps: !BugGrabber, VaultComponentsLib`.
- **Two modes.** Native mode installs a handler with `seterrorhandler` that chains to the previous handler. When BugGrabber is present, display mode reads BugGrabber's data and events instead of competing. We do **not** provide a fake `BugGrabber` global. Lightning Bug re-checks `geterrorhandler()` at `ADDON_LOADED`, `PLAYER_LOGIN` and when the window opens, and tells the player if another AddOn has replaced its handler.
- **A tiny handler.** One `pcall` around the whole body; capture `debugstack` (and `debuglocals` only when enabled) immediately; queue the record; deduplicate, store and update the UI in a `C_Timer.After(0)` drain with a time budget.
- **Secret-safe.** Every message, stack and locals string is checked with `issecretvalue` before use, never used as a table key, and only strings and numbers are accepted.
- **Problems, not occurrences.** Group by a normalised message signature plus the top stack frames, store `time()` and counts, cap at about 250 problems and 150 new per session. Local variables are off by default (privacy and size).
- **Also record** `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN` and `LUA_WARNING`.
- **Copying** uses a read-only EditBox with the text highlighted and a "press Ctrl+C" prompt.
- **Blizzard's own error popup** is suppressed only if the player opts in.
- **Agent-readable data.** `LightningBugDB` uses stable keys and never stores account names, so agents can read it after a `/reload` (ADR-0017).
- **From the owner's `!BugVault` prototype** we keep its text formatting, blame heuristic, button behaviour and settings set; the capture core is rewritten.
- **Later phases:** metrics from `C_AddOnProfiler`, sampled every 5 seconds into preallocated ring buffers; bisect only after an in-game test shows whether AddOn code can reload the UI on Forever (it may need a secure `/reload` macro button).

## Consequences

- Lightning Bug keeps working when the library or VaultUI is broken, which is when it matters most.
- With BugGrabber installed, Lightning Bug is a second display, not a second catcher.
- AddOns that only work with a `BugGrabber` global (DaylightUI's bug report, some others on the owner's machine) will not see Lightning Bug's data. A compatibility shim would need its own ADR.

## Alternatives considered

- **Take the handler from BugGrabber:** breaks BugSack and its ecosystem.
- **Provide a BugGrabber-compatible shim:** BugGrabber is all rights reserved, the shim is an ongoing compatibility promise, and it conflicts with embedded BugGrabber copies.
- **Build the whole AddOn on VaultComponentsLib:** a broken library copy would take the catcher down with it.
