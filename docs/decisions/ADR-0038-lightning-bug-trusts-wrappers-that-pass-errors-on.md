# ADR-0038: Lightning Bug confirms wrappers that pass errors on, instead of warning at login

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** Agent (reversible, low risk), within the owner's brief: be friendly to other AddOns, never fight for the slot, never read their data
- **Related:** ADR-0014, ADR-0016, ADR-0022 (this ADR amends its "displaced" mode and the chat line for it), [research 10](../research/10-error-catcher-technical.md) (section 13)

## Context

WoW has one error handler slot. An AddOn reads it with `geterrorhandler()` and fills it with `seterrorhandler(fn)`. Lightning Bug loads early (`!` sorts first) and puts its handler there. ADR-0022 named three modes: `native`, `blocked` and `displaced`. "Displaced" meant that an AddOn loading later had put its own handler in the slot. Lightning Bug then printed a chat line every session: another AddOn replaced the error handler, so new errors may not reach Lightning Bug.

The owner saw that line in game. Two popular Forever AddOns load after Lightning Bug and set their own handler as their files load: Macro Vault Pro and Talents Forever. Both are wrappers: their handler records what it wants and then calls the handler it found in the slot, which is ours (research 10, section 13). So every error still reaches Lightning Bug. The chat line is a false alarm for many players, because Talents Forever is widely used.

We cannot tell a wrapper from a handler that swallows errors by looking at it. We must not read another AddOn's code or data to find out. But we can notice when our own handler runs while another AddOn's handler holds the slot: that AddOn passed the error on.

## Decision

We will:

- **Add a fourth mode, `chained`.** When our handler runs and `geterrorhandler()` is not our handler, the AddOn in the slot passed an error on to us. We remember that holder and set the mode to `chained`. The check costs two comparisons per error.
- **Redefine `displaced`:** another AddOn holds the slot, and no error has reached us through that holder yet. If the holder changes again, the mode goes back to `displaced` until an error comes through the new one. If our own handler is back in the slot, the mode is `native` again.
- **Never print a chat line for `displaced`.** `/lbug status`, the window's status line and the bug's tooltip say it quietly, in plain text with no warning colour: another AddOn took over the error handler, most AddOns that do this pass errors on, and Lightning Bug will confirm when an error comes through (or with `/lbug test`). In `chained` mode they say that errors reach Lightning Bug through the named AddOns. The chat line for `blocked` stays exactly as ADR-0022 set it.
- **Name the other AddOn without reading anything of theirs,** in two ways:
  - **When the slot changed:** at each `ADDON_LOADED` we compare the slot holder with the one we saw last. If it changed, the AddOn that just loaded is listed in `Capture.takers`. This names an AddOn that sets its handler as its files load, which both observed AddOns do. An AddOn that sets it later (in an event or a timer) may be missed or confused with another, so the text says "first noticed when X loaded", not "X did it". Blizzard's load-on-demand modules (`Blizzard_...`) and Lightning Bug itself are never listed: when one of them loads, any change was made by someone else.
  - **From the stack:** on the first error through a new holder that has an error stack height, and only then, we read the `debugstack` text between our handler and the faulting code, with the usual secret guard, under `pcall`, at most 10 lines. AddOn folders found there (`Interface/AddOns/<Name>/` or with backslashes), apart from ours and Blizzard's, are listed in `Capture.wrappers`. Without an error stack height (a library reporting a caught error calls the handler directly) we cannot tell wrappers from the faulting code, so we list none and try again on that holder's next error. Once named, a flood of repeated errors never repeats the scan.
  - **As players know them:** the texts show each AddOn's `.toc` title (`C_AddOns.GetAddOnTitle`, under `pcall`, colour and texture codes removed), and the folder name when there is no title. A title is metadata the AddOn list shows anyway, not the AddOn's data.
- **Keep the stack level formula, and correct it for tail calls.** `capture()` reads the stack at `GetCallstackHeight() - (GetErrorCallstackHeight() - 1)`. The client's error height is counted from the bottom of the stack, so frames that wrappers add above it with a plain call do not move the faulting code. A wrapper that passes the error on with a tail call (`return previous(message)`) is different: `debugstack` shows a `(tail call)` line for it, but the two heights do not count it, so the formula lands one level too high per tail call (Bugsy measured this shift, research 10). Both observed wrappers tail-call, and with both enabled the chain is client, Talents Forever, Macro Vault Pro, Lightning Bug: two tail calls. So, once per new holder, before the first capture through it, we count the `(tail call)` lines right below our handler and add that count to the level for every error that holder passes on, for the stack and the locals alike, and to the fixed fallback level used when there is no height. In `native` mode the count is 0, so the native path is unchanged.
- **Add `/lbug test`.** It raises one Lua error on the next frame (`C_Timer.After(0, ...)`), through the game's normal error path, with the text "Lightning Bug test error, raised by /lbug test. Not a bug." One second later it says whether the error arrived and, if so, through whom. Rules:
  - It runs only when the player types it. It never runs by itself.
  - Every handler in the chain receives the test error, so the game's error window and other AddOns that log errors see it too. The `/lbug help` line and the README say so before the player types the command, and the chat line repeats it as the test starts. We chose not to ask for a second confirmation: typing the command is already a deliberate act.
  - It refuses while Lightning Bug is blocked (the error would only reach the blocker), and while a test is already running.
  - The window explains the record in plain words: a test error from `/lbug test`, not a bug.
- **Never take the slot back, never install over another AddOn, never hook `seterrorhandler`.** Nothing in ADR-0022's rules about other AddOns changes.

## Consequences

- Players with Talents Forever or Macro Vault Pro no longer get a warning every session. After their first error, `/lbug status` confirms that errors arrive and names the AddOn.
- A handler that swallows errors is now shown quietly, not in chat. A player who wants to know can type `/lbug test`; the answer is plain ("did not arrive").
- "Chained" is strong evidence, not proof. An AddOn could keep a reference to our handler and call it directly while a swallowing handler holds the slot. `/lbug test` sends a real error through the slot, so it is the better check.
- Both observed wrappers pass errors on with a tail call (`return previous(message)`). A tail call leaves no frame of the wrapper on the stack, only a `(tail call)` line, so the stack scan finds no name for them. The load-time name (`Capture.takers`) covers them.
- The tail-call correction rests on Bugsy's measurement that the heights skip tail calls while `debugstack` counts them. If the game counted them in both, the correction would start the stack too low and drop the faulting line. This is an in-game check, with both AddOns enabled and the `locals` setting on: `docs/agents/in-game-smoke.md`, "Another AddOn holds the error handler", step 5.
- Only tail-call lines right below our handler are counted. A wrapper that is reached by a tail call but passes the error on with a plain call leaves its `(tail call)` line further down; that case is not corrected. Neither observed AddOn does this.
- Specs: `tests/LightningBug/chain_spec.lua`. The test harness can now route an error raised in a timer to the error handler (`world.timerErrors`), as the client does.
- `/lbug test` leaves one test record in other AddOns' error logs (Macro Vault Pro records every error it sees). That is why it only runs on request and says so first.

## Alternatives considered

- **Keep the chat line, reworded.** Still a warning every session for a situation that is fine for most players. Rejected.
- **Drop the "displaced" notice entirely.** A swallowing handler would then go unmentioned anywhere. Rejected: the quiet notice costs nothing.
- **Hook `seterrorhandler` with `hooksecurefunc` to see exactly who calls it.** It would name the caller precisely, but it changes a global function every AddOn calls, for a label. Rejected for now; it can be reconsidered in a new ADR if the load-time names prove wrong in practice.
- **Re-install our handler on top (take the slot back).** That is fighting for the slot, which ADR-0022 and research 10 reject: it breaks the other AddOn's logging.
- **Raise a test error by itself at login to confirm the chain.** Every player would get an error in other AddOns' logs and maybe in Blizzard's error window without asking. Rejected; the test runs only on request.
- **Compare the other AddOn's handler code or read its saved data to guess whether it forwards.** Reads another AddOn's work. Rejected (ADR-0022's rule, and the owner's brief).
