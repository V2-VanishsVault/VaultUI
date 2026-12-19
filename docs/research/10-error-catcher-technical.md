# Error catcher: technical foundation on WoW: Forever

Status: complete for a first pass (researched 2026-12-17). Items marked "verify in game" and the Open questions still need in-game tests.

> **Note, 2026-12-17:** the recommendation below to become a display over BugGrabber (sections 4 and 5: display mode, `## OptionalDeps: !BugGrabber`, `## X-BugGrabber-Display:`, back-fill from `BugGrabber:GetDB()`) is superseded by [ADR-0022](../decisions/ADR-0022-lightning-bug-replaces-buggrabber.md). Lightning Bug now replaces BugGrabber: it never reads BugGrabber's data or events, and offers to turn BugGrabber off. The findings about how BugGrabber and the handler slot work still stand, and the back-fill from `ScriptErrorsFrame.errorData` (section 2) is what Lightning Bug does.

Ground truth used throughout:

- **Forever UI source:** `Gethe/wow-ui-source`, branch `forever`, downloaded 2026-12-17; its `version.txt` reads `1.60.1.71427`. Paths below such as `Blizzard_ScriptErrors/Blizzard_ScriptErrors.lua` are relative to `Interface/AddOns/` in that branch (<https://github.com/Gethe/wow-ui-source/tree/forever/Interface/AddOns>).
- **Forever API docs:** `luajit tools/api.lua <name>` in the DaylightUI checkout, plus the generated documentation files in `Blizzard_APIDocumentationGenerated/` of the same branch.
- **BugGrabber:** v12.1.0 source as repackaged at <https://github.com/hippuli/BugGrabber> (the upstream lives in CurseForge's SVN, `r400`, 2026-09-17; current CurseForge release is v12.1.4). Licence: "All Rights Reserved". Read to learn; nothing is copied here.
- **BugSack:** <https://github.com/funkydude/BugSack> (HEAD on 2026-12-17). Licence: "All Rights Reserved", with the TOC adding that forking and modifying on GitHub is allowed and anything else needs the authors' permission (corrected in verification).

## Summary

- **The error hook is one global slot.** `seterrorhandler` on Forever replaces Blizzard's `HandleLuaError` (`Blizzard_ScriptErrors`), which feeds `ScriptErrorsFrame`; the `scriptErrors` CVar only controls whether that window pops up. AddOns cannot join Blizzard's own handler list. Chain to the previous handler instead of discarding it.
- **BugGrabber owns the slot when installed** (it loads first as `!BugGrabber`, then turns `seterrorhandler` into a no-op). Our catcher should detect it and become a **display** over its `EventRegistry` events (`"BugGrabber.BugGrabbed"`) and `GetDB()`, with `## OptionalDeps: !BugGrabber`, and capture natively otherwise. A BugGrabber-compatible shim is not worth the licence and compatibility risk for v1. A Forever-native competitor, **Bugsy** (MIT), already does all of this and publishes in-game measurements we rely on.
- **Load order:** `!` names still load first among third-party AddOns on Forever (community, measured by Bugsy); `## LoadFirst` is Blizzard-only, `## LoadSavedVariablesFirst: 1` works for AddOns and is honoured on Forever. Errors from AddOns that load before us can probably be back-filled from `ScriptErrorsFrame.errorData` (unverified in game).
- **Secrets and taint:** error text *can* be secret (Blizzard guards for it) but measured cases were readable; check every field before use, never key a table with it. The client pauses all error handlers after 100 errors in one frame until reload. Keep the handler tiny (capture, queue) and do the rest in a deferred drain.
- **Metrics:** `C_AddOnProfiler` is present on Forever, always on, no `scriptProfile` needed: per-AddOn recent, session, peak and encounter averages plus spike counters in ms. Sample every few seconds into ring buffers; scan memory rarely.
- **Bisect is feasible** with `C_AddOns` per-character enable state, dependency-aware test units (toggle only AddOns with no required dependencies) and a snapshot kept in SavedVariables. **Risk:** reloading from AddOn code may be blocked on Forever; plan a secure `/reload` macro button and verify in game. No bisect tool exists for Forever yet; Bisector (retail, CC0) is the model.

## 1. Error handler API: seterrorhandler and geterrorhandler

### What they are

`seterrorhandler(fn)` and `geterrorhandler()` are WoW's global hook for uncaught Lua errors. They are Lua-environment globals, not `C_` namespace functions, so they are absent from the generated API docs (the `api.lua` tool answers "Nothing in the game's API docs matches"). They exist on Forever: Blizzard's own `Blizzard_ScriptErrors.lua` calls `seterrorhandler(HandleLuaError)` and `Blizzard_SharedXMLBase/ErrorUtil.lua` calls `geterrorhandler()` (verified in Forever source). warcraft.wiki.gg lists `seterrorhandler` for the Forever game type (community source, <https://warcraft.wiki.gg/wiki/API_seterrorhandler>).

Web analogy: `seterrorhandler` is `window.onerror` with a twist: there is exactly **one** slot, and whoever writes last owns it. There is no `addEventListener("error")` equivalent for third-party code.

Semantics (verified in Forever source unless noted):

| Aspect | Behaviour |
| --- | --- |
| Signature | `seterrorhandler(handler)`; for a real Lua error the client calls `handler(errorMessage)` with one string (an error whose value is a table arrives as the string `UNKNOWN ERROR`, Bugsy probe "secrets"). Code that calls the handler directly (`CallErrorHandler(...)`, Ace3's `geterrorhandler()(err)`, other wrappers) can pass any value and extra arguments, so accept `(msg, ...)` and type-check `msg`. Nothing useful is returned. (corrected in verification: "receives one string" holds only for client-raised errors) |
| Who calls it | The client calls the current handler when any Lua error escapes: a frame script, an event handler, a timer callback, a file body during load, an `error()` with no `pcall` around it. |
| What `pcall` does | Errors caught by `pcall` never reach the handler. `xpcall(f, geterrorhandler())` is the idiom for "report but keep running". `securecallfunction` and `secureexecuterange` (used by `EventRegistry`, see `Blizzard_SharedXMLBase/CallbackRegistry.lua`) also route a callback's error to the handler and carry on with the next callback. |
| Soft errors | Blizzard code calls `CallErrorHandler(...)` and `assertsafe(...)` (`ErrorUtil.lua`) to report a problem through `geterrorhandler()` without stopping. They first call `SetErrorCallstackHeight(GetCallstackHeight() - 1)` so the reported stack starts at the caller. |
| Stack position | Inside the handler, `GetErrorCallstackHeight()` (documented in `FrameScriptDocumentation.lua`, returns `number?`) gives the stack height at the moment of the error. Blizzard computes `debugstack` level as `GetCallstackHeight() - (GetErrorCallstackHeight() - 1)`; BugGrabber does the same with a fallback of level 3 when the height is `nil`. |
| `debugstack(level)` | Returns a traceback string. Undocumented in the API docs (Lua global), used by Blizzard's handler on Forever. |
| `debuglocals(level)` | Returns a text dump of locals and upvalues at that level. Blizzard passes a second argument `true` to skip functions and userdata. Since patch 10.1.0 it may be called outside the error handler (community source, <https://warcraft.wiki.gg/wiki/API_debuglocals>; the same page's Details section still says it returns nothing outside the handler, so treat outside use as unverified; corrected in verification). Forever availability: used by Blizzard's own handler (verified). |
| Replacing vs. chaining | The function returned by `geterrorhandler()` can be wrapped: `local prev = geterrorhandler(); seterrorhandler(function(msg) record(msg); return prev(msg) end)`. Nothing stops a later addon from replacing your handler, and nothing stops an earlier one (BugGrabber) from replacing `seterrorhandler` itself with a no-op (see section 3). |
| `issecure()`-only helpers | `AddLuaErrorHandler(fn)` in `Blizzard_ScriptErrors.lua` starts with `assert(issecure())`. Third-party addons **cannot** use it. |

### Calling `debugstack` correctly

Inside the handler, the stack contains the handler's own frames on top of the faulting code. Use Blizzard's level arithmetic (`GetCallstackHeight` / `GetErrorCallstackHeight`) rather than a hard-coded level, and fall back to a fixed level when `GetErrorCallstackHeight()` is `nil`. The constant is "our own frames + 1": BugGrabber uses 3 (handler, then a helper, then the caller), but a handler whose body runs inside `pcall` (as recommended in sections 4 and 10) adds the body and `pcall`'s C frame, so Bugsy measured **4** for that shape (`Capture.FALLBACK_LEVEL`, probe "stacks", build 70959). Blizzard's own handler has no fixed fallback: with a `nil` height it uses an offset of 0. (corrected in verification: copying BugGrabber's 3 into a `pcall`-wrapped handler would start the stack one frame too high) Capture stack and locals **immediately** inside the handler: a deferred call (timer, next frame) sees a different stack.

## 2. The default handler: ScriptErrorsFrame, scriptErrors CVar, Blizzard_DebugTools

The default error pipeline on Forever is newer than the one most guides describe. It is split over three Blizzard AddOns (verified in Forever source):

1. **`Blizzard_ScriptErrors`** (`## EscalateErrorDuringLoad: 1`, `## AllowLoad: Both`, no frame). At file scope it calls `seterrorhandler(HandleLuaError)`. `HandleLuaError(message)`:
   - computes the stack level (section 1), captures `debugstack` and `debuglocals(level, true)`, and strips `|k` escape sequences from the locals through a secure delegate;
   - if `canaccessvalue(formattedMessage)` is true, writes the message to the client log (`addframetext`, `C_Log.LogErrorMessage`). Blizzard's comment says tainted execution "can't pass secret messages into logging APIs": **error messages can be secret** (section 6);
   - calls every handler registered through `AddLuaErrorHandler` (secure code only) inside `pcall`, or queues the error with `RunNextFrame` until one registers;
   - forwards to `ProcessExceptionClient` (crash/telemetry reporter) when that global exists.
2. **`Blizzard_ScriptErrorsFrame`** (depends on the above, `EscalateErrorDuringLoad: 1`). Defines `ScriptErrorsFrame`, the familiar "Lua Error" window. On load it registers with `AddLuaErrorHandler` and listens for `LUA_WARNING`. For each error it:
   - dedupes by the key `message .. "\n" .. stack`, but **only when the key is not secret** (`issecretvalue(messageKey)`); Blizzard's comment explains that indexing the `seen` table with a secret key would either error or permanently forbid that table to tainted code;
   - stores `{ count, message, messageType, time = date(), stack, locals }` in `self.errorData`, escaping non-printable bytes with `C_StringUtil.EscapeDecimalNonPrintables`, through a `CreateSecureDelegate` so tainted errors can still be stored;
   - shows the window only if the frame is hidden and `GetCVarBool("scriptErrors")` is true (and an internal Blizzard-only predicate does not veto it);
   - after 1000 messages calls `OnExcessiveErrors()`, which in `Blizzard_DebugUtil/DebugUtil.lua` shows the static popup `TOO_MANY_LUA_ERRORS`.
3. **`Blizzard_DebugTools`** (`## LoadOnDemand: 1`) is **not** part of error display any more. It holds the frame-stack tooltip (`/fstack`), the `/dump` output, the table inspector and texture tools; `/etrace` lives in a separate `Blizzard_EventTrace`. Loading it is not needed for error catching.

The **`scriptErrors` CVar** (`/console scriptErrors 1`) only decides whether `ScriptErrorsFrame` pops up. No settings panel in the Forever Lua source references it (searched the whole branch: the only use is `ShouldHideErrorFrame("scriptErrors")`), so the user may only be able to change it with `/console` or an AddOn. Errors are recorded in `ScriptErrorsFrame.errorData` whether the CVar is on or off. Our catcher should not change this CVar silently; it is the user's setting.

**Useful consequence:** errors raised *before* our catcher's file runs (Blizzard code, AddOns that load earlier) are already sitting in `ScriptErrorsFrame.errorData`. Reading that table from our code is a plain table read of a global frame's field: it does not taint Blizzard code (verified by reading the source; the field name is internal and could change, so guard every access). This gives a cheap way to back-fill "errors during load" without needing to load first. Values in it may be secret (section 6), so check each one with `issecretvalue` before use.

`LUA_WARNING` (event, payload `warningText`, verified with `api.lua`) carries non-fatal warnings, for example XML parse problems and deprecated-API notices. `ScriptErrorsFrame` shows them with a warning title; BugGrabber unregisters `ScriptErrorsFrame` from it and stores them itself.

## 3. How BugGrabber works

Summary of BugGrabber v12.1.0 (`BugGrabber.lua`, 579 lines, about 120 of them translations; corrected in verification, the earlier "most of them translations" was wrong). Described in our own words; see the source link in the header.

### Loading and the global

- Folder `!BugGrabber`, TOC `## SavedVariables: BugGrabberDB` and `## LoadSavedVariablesFirst: 1`, interface list includes `16001` (Forever). The `!` makes it sort before letters, so it loads before nearly every third-party AddOn (section 5).
- Because of `LoadSavedVariablesFirst`, `BugGrabberDB` already exists while the file runs, so it initialises at file scope instead of waiting for `ADDON_LOADED`. It keeps a `loadErrors` list for errors caught before the database is ready (now mostly a leftover from older clients and the embedded case).
- It can also be **embedded** inside another AddOn (a copy of the file in someone else's folder). The embedded copy bails out if the standalone `!BugGrabber` is enabled for the character, and bails out first of all if a global `BugGrabber` already exists. There is no version negotiation.
- It disables two older conflicting catchers (`!Swatter`, `!ImprovedErrorFrame`) with `C_AddOns.DisableAddOn` on every load.
- The public object is the global `BugGrabber`: a read-only proxy (`setmetatable` with a no-op `__newindex` and `__metatable = false`) over its internal table. Other AddOns test `if BugGrabber then` and call its methods.

### Taking the handler

- It saves the real `seterrorhandler`, installs its own `grabError`, then **overwrites the global `seterrorhandler` with an empty function**. Any AddOn that loads later and calls `seterrorhandler` silently does nothing. It does **not** chain to Blizzard's `HandleLuaError`, so with BugGrabber installed `ScriptErrorsFrame` never sees Lua errors, and the client log / `ProcessExceptionClient` forwarding in `HandleLuaError` is skipped.
- It calls `ScriptErrorsFrame:UnregisterEvent("LUA_WARNING")` and takes `LUA_WARNING` itself.
- It registers `ADDON_ACTION_BLOCKED` and `ADDON_ACTION_FORBIDDEN` on its own frame, then unregisters them from `UIParent` and, on the 12.1-style client, from Blizzard's `GameEvent` dispatcher via `GameEvent.UnregisterInternalEvent`. Effect: Blizzard's "AddOn x has been blocked from an action" popup and the one-time chat notice are suppressed; BugGrabber records one entry per offending AddOn name per session instead. On Forever these events are routed through `GameEvent` (verified: `Blizzard_Game/Shared/EventRouting.lua`, `Blizzard_Game/Mainline/EventRouting.lua`).
- Its event frame overwrites its own `RegisterEvent`, `UnregisterEvent` and `SetScript` with no-ops so other code cannot detach it.

### Recording an error

- **Flood protection:** a token bucket that refills at 10 errors per second. When empty, errors are dropped and (standalone only) a "too many errors" line is printed at most every 10 seconds.
- **Secret check:** the message goes through `tostring`; if `issecretvalue(message)` is true, it is printed to chat and **not stored**. Stack and locals that come back secret are replaced with a placeholder string.
- **Recursion guard:** any non-warning message containing the text "BugGrabber" is printed, not stored, to avoid looping on its own errors.
- **Dedupe:** linear scan from the newest entry for an identical `message` string. A repeat increments `counter`. If the repeat is from an older session, the entry moves to the end, its `session` and `time` update, and stack/locals are recaptured. Within the same session, it moves to the end only if more than 10 s passed since last seen, reprints a chat link after 30 s, and recaptures stack/locals after 120 s.
- **Store first, then capture:** the entry is stored before calling `debugstack`/`debuglocals`, so a failure while capturing still leaves a record.
- **Error object:** `{ message, stack, locals, session, time, counter }`. `time` is `time()` (epoch seconds).
- **Caps:** `MAX_BUGGRABBER_ERRORS = 500` (global). Oldest entries are removed with `table.remove(db, 1)` both on store and on load.
- **Sessions:** `BugGrabberDB.session` is an integer incremented on every load (every login and every `/reload`). There is no per-session sub-table; displays filter `db` by `err.session`.
- **Chat links:** `|Haddon:buggrabber:<player>:<table id>:|h[Error ...]|h`, handled through the `EventRegistry` callback `"SetItemRef"`. The id is `tostring(errorObject)`, which is only stable for the current session.

### The callback API other AddOns use

| Member | Purpose |
| --- | --- |
| `BugGrabber:GetDB()` | The live error array (shared by all sessions). |
| `BugGrabber:GetSessionId()` | Current session number. |
| `BugGrabber:GetErrorByID(id)`, `:GetErrorByPlayerAndID(player, id)` | Look up by `tostring(errorObject)`. |
| `BugGrabber:GetChatLink(err)`, `:HandleBugLink(player, id)` | Chat link helpers. |
| `BugGrabber:Reset()` | Wipe all errors, session back to 1. |
| `BugGrabber:IsPaused()` | True while flood protection is dropping errors. |
| `BugGrabber:StoreError(err)` | Insert an error object (used by BugSack to import errors received from other players). |
| `EventRegistry` event `"BugGrabber.BugGrabbed"` | Fired after each capture, payload `tostring(errorObject)`. |
| `EventRegistry` event `"BugGrabber.DisplayRegistered"` | A display fires this to tell BugGrabber to stop printing chat links. |
| TOC field `## X-BugGrabber-Display: <GlobalName>` | BugGrabber scans all AddOns' metadata for it; the named global should implement `:FormatError(err)` for `/buggrabber <n>` output. |

Older BugGrabber versions exposed a CallbackHandler-1.0 API (`BugGrabber.RegisterCallback(obj, "BugGrabber_BugGrabbed", fn)`); v12.1.0 no longer does (verified by reading the file). Code written for old guides will break.

BugSack (the usual display) checks for the global at file scope, registers `"BugGrabber.BugGrabbed"` on `ADDON_LOADED`, fires `"BugGrabber.DisplayRegistered"`, then reads `GetDB()` filtered by `GetSessionId()` to catch errors that happened before it loaded. Its TOC also uses `LoadSavedVariablesFirst`, declares `OptionalDeps: !BugGrabber`, supports `16001`, and has a `forever.lua` loaded only under `[AllowLoadGameType camelot]` (verified in the BugSack repository).

## 4. Coexisting with BugGrabber and BugSack

### The options

| Option | What it means | Verdict |
| --- | --- | --- |
| **A. Fight for the handler** (load before BugGrabber, keep a private copy of the real `seterrorhandler`, re-install ourselves later) | Two catchers racing for one slot. | **Bad idea.** BugGrabber deliberately no-ops `seterrorhandler`; re-taking the slot breaks BugSack and every tool built on BugGrabber, and users get two windows or none. |
| **B. Detect and defer** | If a global `BugGrabber` exists, do not touch the handler. Subscribe to `"BugGrabber.BugGrabbed"`, read `BugGrabber:GetDB()`, show our button and window from that data. | **Recommended default.** BugGrabber stays the single source of truth; our UI becomes an alternative display, exactly the role BugSack plays. |
| **C. BugGrabber-compatible shim** (we provide a global `BugGrabber` with the same API when the real one is absent) | Lets BugSack and other BugGrabber consumers run on our catcher. | **Risky, not for v1.** BugGrabber is "All Rights Reserved"; re-implementing its public interface is legally grey and becomes an unpaid compatibility promise. If BugGrabber is installed later, the two fight over the global: any BugGrabber copy that loads **after** our shim bails out because the global exists, leaving users on our shim without knowing. (corrected in verification: with a `!V…`-style name the standalone `!BugGrabber` sorts and loads first, so in practice the clash hits embedded copies inside other AddOns, and any shim name that sorts before `!BugGrabber`.) |

### Recommended design

1. Our catcher is its own AddOn with its own handler. At load time:
   - If `_G.BugGrabber` exists (BugGrabber loaded first, which it will because of `!`), switch to **display mode**: never call `seterrorhandler`, register `EventRegistry:RegisterCallback("BugGrabber.BugGrabbed", ...)`, fire `"BugGrabber.DisplayRegistered"` only if the user chose our window as the display (otherwise BugSack and our button would both claim the role; firing it only silences BugGrabber's chat prints, which is harmless), and add `## X-BugGrabber-Display: <OurGlobal>` with a `FormatError` method so `/buggrabber n` uses our formatting. (Added in verification: BugGrabber takes only the **first** AddOn in AddOn-list order that has this field and is enabled for the character; BugSack declares `X-BugGrabber-Display: BugSack`, and a `!`-named catcher sorts before it, so declaring the field silently takes `/buggrabber n` formatting away from BugSack. Any declared display also stops BugGrabber's "no display AddOn" chat nag.)
   - If BugGrabber is listed but loads after us (it should not, given `!`), declare `## OptionalDeps: !BugGrabber` so the client loads it before us whenever it is installed and enabled. This one line removes the race.
   - Otherwise, **capture mode**: wrap the current handler (`geterrorhandler()`, normally Blizzard's `HandleLuaError`) and **chain** to it, so the user's `scriptErrors` setting, the client log and Blizzard's crash telemetry keep working. Offer a setting "Suppress Blizzard's Lua error window" that simply does not chain (or chains only when the user wants both).
2. Back-fill errors raised before we loaded from `ScriptErrorsFrame.errorData` (section 2) in capture mode, and from `BugGrabber:GetDB()` filtered by session in display mode.
3. Never overwrite the global `seterrorhandler`, never unregister Blizzard's `ADDON_ACTION_*` handlers by default. Record those events ourselves (they are synchronous events any AddOn can register) and offer suppression of Blizzard's popup as an opt-in setting with a warning that the user then relies on our button to learn about blocked actions.
4. Keep a reentrancy flag in our handler: if our own code errors while handling an error, print it once to chat and return, instead of recursing.

### Prior art already on Forever: Bugsy

There is already a Forever-only catcher, **Bugsy** (folder `!Bugsy`, MIT licence, <https://github.com/Spotnick2/Bugsy>, CurseForge <https://www.curseforge.com/wow/addons/bugsy>, v1.0.0 of 2026-12-09). Its `docs/DESIGN.md` and `docs/FOREVER-PROBE.md` are the best public record of how the Forever client actually behaves, because the author measured it in game with a probe AddOn on builds 70959 to 71309. Bugsy solves the same coexistence problem with explicit modes:

- **native:** no collector present, its own handler is installed;
- **collector:** BugGrabber's global and API are present, so it reads through BugGrabber (as recommended above) and states BugGrabber's limits to the user;
- **displaced / chained:** another AddOn replaced the handler after Bugsy (detected by comparing `geterrorhandler()` with its own function at each `ADDON_LOADED`, at `PLAYER_LOGIN` and before each drain);
- **front:** once per session it installs a second handler *in front of* such a wrapper and passes every error on to it, with a time-based circuit breaker.

It also unregisters Blizzard's blocked-action popup and Lua warning window by default. Treat Bugsy as a competitor to learn from; its MIT licence would even allow reuse with the licence notice kept, if the owner ever wanted that. Its name also rules out "Bugsy" for us.

Bugsy is not the only catcher with a Forever build (added in verification, CurseForge pages read 2026-12-17): **BugJar | Lua Error Browser** (Nargoyle, All Rights Reserved, 1.2.10 of 2026-11-13, lists a WoW Forever file) records errors itself, groups repeats with a count, attributes them to an AddOn, and says it reads from other error-capture AddOns instead of competing for the handler (<https://www.curseforge.com/wow/addons/bugjar-lua-error-browser>). Retail-only neighbours: **BlameThrower** (MIT, captures through BugGrabber or its own handler, one-click disable of the blamed AddOn) and **DoorDoctor** (error journal plus on-demand lag scans, never disables anything).

Two things Bugsy found on the owner's own kind of setup matter for our design (community source, measured in game, `docs/FOREVER-PROBE.md` section 7):

- Several Forever AddOns install their own **chaining wrapper** around the handler at load (Bugsy says "some UI suites and large addons"; corrected in verification from "many"). Two of the AddOns installed on this machine do: `MacroVaultPro/Core.lua` and `TalentsForeverBook/Core.lua`, and both always pass the error on (verified by reading, 2026-12-17). One wrapper Bugsy met keeps its own errors and **stops passing errors on after about 1000**. A catcher that loads first and is then wrapped still receives errors only as long as the wrapper keeps forwarding.
- With the full BugGrabber stack installed, the embedded BugGrabber copy inside another AddOn did not become a collector on that setup; the host AddOn installed its own wrapper instead.

So "who owns the handler" is not a one-time decision at load: our catcher must re-check `geterrorhandler() == ourHandler` at later moments (each `ADDON_LOADED`, `PLAYER_LOGIN`, when the window opens) and tell the user when it has been displaced.

### The wider ecosystem expects BugGrabber

AddOns installed on this machine read BugGrabber directly: `GloweyLib/ErrorTag.lua` (in GloweyGear and DaylightEssentials) and `SkyborneLeyLineConvergenceMarker/ErrorTag.lua` subscribe to `"BugGrabber.BugGrabbed"` and **append a version tag to `err.stack`** of their own errors; `DaylightUI/BugReport.lua`, `Polestar/UI/Report.lua` and `DaylightAutoloot/Debug.lua` read `BugGrabber:GetDB()` (or `BugGrabberDB`) to build bug reports. When BugGrabber is absent these features simply do nothing. That is the honest cost of option B without option C, and the main argument for ever building a shim. Note also that third parties mutate BugGrabber's error objects, so in display mode we must copy fields as strings when we read them, never keep references and assume they are stable.

## 5. Load order on Forever

### Does a "!" folder name still load first?

Yes, in practice, with caveats.

- The client loads Blizzard's own AddOns first, then enabled, non-load-on-demand third-party AddOns in AddOn-list order, which is **alphabetical by folder name**, except that an AddOn's `Dependencies` and available `OptionalDeps` are loaded before it. `!` (ASCII 33) sorts before digits and letters. This rule is implemented in the C++ client, so it is **not visible in Blizzard's Lua source**; it is community knowledge, not official documentation (warcraft.wiki.gg's TOC page describes dependencies but says nothing about alphabetical order: <https://warcraft.wiki.gg/wiki/TOC_format>).
- Forever evidence: BugGrabber (`!BugGrabber`) and Bugsy (`!Bugsy`) both rely on it on Interface `16001`, and Bugsy's probe recorded on build 71309 that "Bugsy loads first, so its handler had already run" before the probe AddOn's errors (community source, measured in game, Bugsy `docs/FOREVER-PROBE.md`).
- Unverified details: whether the comparison is case-insensitive, and how several `!` names order among themselves. Assume plain byte order: `!!X` before `!BugGrabber` before `!Bugsy` before `!V...`. An arms race of `!!!` prefixes is possible and pointless; do not join it.

What "first" buys: errors raised while **later** AddOns' files execute reach our handler. What it cannot buy: errors raised by AddOns that load **before** us (another `!` AddOn, or an AddOn we depend on). Those go to Blizzard's handler and land in `ScriptErrorsFrame.errorData`, from where we can back-fill them (section 2).

Folder name is identity. The folder name is the AddOn's name for `C_AddOns`, the SavedVariables file name (`WTF/Account/<ACCOUNT>/SavedVariables/<FolderName>.lua`) and the enable-state key. Choose the final `!Name` before the first public release; renaming later loses users' saved errors and settings. The `## Title:` shown in the AddOn list can be anything.

### TOC directives

Checked in Forever source (TOCs that use them) and the community TOC reference:

| Directive | Usable by us? | Evidence |
| --- | --- | --- |
| `## LoadFirst: 1` | **No.** Restricted to secure Blizzard AddOns that "cannot be disabled". | Used by 17 Blizzard TOCs in the Forever branch (for example `Blizzard_DebugUtil`, `Blizzard_Menu`); warcraft.wiki.gg marks it restricted (introduced as `GuardedAddOn` in 10.1.0, renamed in 10.2.7). |
| `## LoadSavedVariablesFirst: 1` | **Yes.** SavedVariables are loaded before the AddOn's files, so the saved table exists at file scope. | Used by Blizzard (`Blizzard_DamageMeter` and others) and by BugGrabber, BugSack and Bugsy on `16001`; added for AddOns in 11.1.5 (community TOC page). Measured honoured on Forever build 70959 (Bugsy probe). |
| `## EscalateErrorDuringLoad: 1` | **No** (restricted). | Only `Blizzard_ScriptErrors`, `Blizzard_ScriptErrorsFrame`, `Blizzard_GlueParent` use it. The community TOC page lists it under "Restricted" directives and says it appears to have no effect in public clients (corrected in verification: it is documented there, not undocumented). |
| `## AllowLoad:` | No (restricted, community TOC page). | Blizzard TOCs. |
| `## AllowLoadGameType:` / `## ExcludeLoadGameType:` | Yes (insecure use allowed since 11.1.5; exclude since 12.0.0). Forever's game type is `camelot`; the wiki's Forever patch history says 1.60.1 also accepts `forever` as an alias game type and TOC suffix, while a footnote says the `Camelot` value itself may be renamed later; family `mainline`. Prefer `camelot`, which every Forever TOC uses. | `camelot` appears on 410 lines across 92 of the branch's 350 TOC files (corrected in verification; the earlier count of 239 did not match the 71427 branch); BugSack loads `forever.lua` with `[ExcludeLoadGameType standard, classic][AllowLoadGameType camelot]`. |
| `## OptionalDeps: !BugGrabber` | Yes. Forces BugGrabber to load before us when present. | Standard directive. |
| `## PrivateSavedVariables:` | Probably **absent** on Forever: the community page adds it in 12.2.0, and its Forever patch history says 1.60.1 "includes all Modern changes up to 12.1.5" (added in verification). Not used by any Forever Blizzard TOC. Do not rely on it. | Community TOC page; grep of all 350 Forever TOCs. |

Recommended TOC shape for the catcher (illustrative, written for this note):

```text
## Interface: 16001
## Title: <Display name>
## SavedVariables: <Name>DB
## LoadSavedVariablesFirst: 1
## OptionalDeps: !BugGrabber
## X-BugGrabber-Display: <GlobalName>

Capture.lua
...
```

Rules that follow:

- The capture file is the **first file** in the TOC and installs the handler at file scope, before any other file of ours can fail.
- **No required dependencies and no embedded libraries in the capture path.** A `Dependencies:` entry would load the library first (outside our net) and would make our catcher fail to load if the library is missing. VaultComponentsLib may be used by the window, but the capture core must stand alone; load the UI part lazily or tolerate the library being absent.

## 6. Secret values and taint in the error path

### Can error messages carry secret values?

**Yes, in principle; rarely in practice.**

- Blizzard's own handler guards for it twice (verified in Forever source): `HandleLuaError` logs only when `canaccessvalue(formattedMessage)`, and `ScriptErrorsFrame` turns off dedupe when `issecretvalue(messageKey)`, with comments saying tainted code can throw "a fully secret error message". BugGrabber refuses to store a message that `issecretvalue` reports secret, and replaces secret stacks/locals with placeholder text.
- Measured on Forever build 70959 (community source, Bugsy probe "secrets"): three errors deliberately raised by tainted code in combat around secret aura data all arrived with a readable message, stack and locals; `issecretvalue` and `canaccessvalue` agreed. An error whose value is a table arrives as the string `UNKNOWN ERROR`. A fully secret message was **not** produced in those tests, so the secret path remains unmeasured.
- Error text produced by secrets has its own wording, for example a "secret boolean value, while execution tainted by" phrase, or an aura API refusing access "while tainted by" an AddOn. These are useful hints to show the user ("this AddOn touched combat-locked data"), but the wording is client text and may be localised.

Rules for our handler (web analogy: treat every input like untrusted user input in a sanitiser):

1. Check **each** of message, stack and locals with `issecretvalue(v)` (and `canaccessvalue(v)` when present) **inside `pcall`**, before any other operation. A throw counts as "not readable".
2. Never use an unchecked value as a **table key**, never compare it, never truth-test it (`if msg then` on a secret boolean throws), never concatenate it. Blizzard's comment explains the worst case: a secret key can make a table permanently unusable for tainted code.
3. Only turn strings (and numbers) into text. Never call `tostring` on a table: an AddOn's `__tostring` would run inside our handler.
4. Store an unreadable field as a marker (`{ restricted = true }`) so the user sees that something was hidden.

Docs caveat: `FrameScriptDocumentation.lua` flags `issecretvalue` and `canaccessvalue` with `SecretArguments = "AllowedWhenUntainted"`, which the DaylightUI `api.lua` tool renders as "REFUSES secret arguments from our code". Taken literally that would make the test useless; BugGrabber and Bugsy call it on possibly secret values from insecure code, which is why rule 1 wraps it in `pcall`. Verify in game.

### Can the handler be tainted?

Our handler is AddOn code, so it **always runs tainted** ("insecure"). Consequences:

| Concern | Status |
| --- | --- |
| Joining Blizzard's handler list (`AddLuaErrorHandler`) | Impossible (`assert(issecure())`). |
| Blizzard's tricks for storing tainted errors (`CreateSecureDelegate`) | Not for us: the Forever docs flag it `HasRestrictions`. |
| Making error text displayable | `C_StringUtil.EscapeDecimalNonPrintables(text)` (Forever docs: accepts secret arguments from AddOn code) escapes control bytes that would make an `EditBox` show nothing; Blizzard uses it for message, stack and locals. Use it at display or copy time. |
| Running our handler in combat: writing our tables, `C_Timer.After(0, ...)` from inside it | Clean: no blocked action (Bugsy probe "combat", build 70959; `taintLog` off). With `taintLog 1`, a handler installed in combat produced no taint-log line (probe "frontown"). |
| Unregistering `ADDON_ACTION_*` from `GameEvent` and `LUA_WARNING` from `ScriptErrorsFrame` | No taint-log line naming the AddOn after a minute of play with `taintLog 1` (Bugsy probe "gate", build 70959). On Forever, `UIParent` does not register those events at all; `GameEvent` does. |
| Blizzard "soft" errors | `CallErrorHandler` and `assertsafe` (`ErrorUtil.lua`) call `geterrorhandler()(...)` **directly** from secure code and then continue. With an AddOn handler installed, the rest of that Blizzard call probably runs tainted. This follows from how `securecall` is documented: it exists precisely so that a secure path "will remain secure" after calling tainted code (<https://warcraft.wiki.gg/wiki/API_securecallfunction>). It is the same for BugGrabber and every wrapper; nobody can avoid it except by not replacing the handler. **Risk: low frequency, unmeasured.** Keep the handler tiny and side-effect free so the taint carries no protected work. |
| A handler that throws | The client neither recurses nor swallows it: the error shows in Blizzard's "Lua Warning" window and fires `LUA_WARNING`; the next error is captured normally (Bugsy probe "throw", build 70959). Still, run the whole body under `pcall` with a `busy` flag. |
| Handler time budget | Work done inside the handler counts against our AddOn: when a downstream handler ran long, the client logged `LUA_WARNING` "insecure scripts exceeded execution limit for addon" naming the front AddOn (Bugsy probe). Do the minimum in the handler (capture strings, push to a queue) and format, dedupe, save and draw later in a `C_Timer.After(0, ...)` drain. |
| Client pause after a burst | After **100 errors in one frame** the client stops calling any error handler until `/reload`; with 1000 errors it also sends "Error reporting is now paused and will resume after reloading the UI." (Bugsy probe "pause", build 70959; this text comes from the client, not Blizzard's Lua). Spread floods (about 250 per second) were not paused. Our UI should say "error reporting may have paused" when it sees 100 deliveries with the same `GetTime()`. |
| Stack level edge cases | `GetErrorCallstackHeight()` is `nil` for a direct `geterrorhandler()(msg)` call (how Ace3 and other libraries report caught errors) and inside `xpcall`; it is **0** for an error in a file's main chunk, where Blizzard's formula overshoots and yields an empty stack; clamp to 1 (Bugsy probe "stacks"/"early"). A chaining wrapper that tail-calls the next handler shifts the stack by one level (`[tail call]` frame). |

## 7. SavedVariables size and per-session caps

### Limits that exist

- **No documented byte limit.** The community TOC page gives none (<https://warcraft.wiki.gg/wiki/TOC_format>).
- **`SAVED_VARIABLES_TOO_LARGE`** (event, payload `addOnName`, synchronous; in the Forever docs `AddOnsDocumentation.lua`): fired after `ADDON_LOADED` when the client could not load an AddOn's saved variables because of an out-of-memory error; the community page says that AddOn's SavedVariables "will not save on the next logout" (<https://warcraft.wiki.gg/wiki/SAVED_VARIABLES_TOO_LARGE>). Our catcher should listen for its own name and tell the user.
- **Lua constant limits.** SavedVariables files are Lua source executed at load. Lua 5.1 limits literal constants per function (reports put it around 2^18), so a single gigantic table can fail to load; reports also describe silent loss at tens of megabytes (community, mostly Elder Scrolls Online forums, which embeds Lua 5.1 the same way; unverified for WoW: <https://cdn.esoui.com/forums/showthread.php?p=33202>, Blizzard forum request <https://us.forums.blizzard.com/en/wow/t/option-to-compress-savedvariables/1752880>).
- **Load time.** Every byte is parsed at each login and `/reload`, before the loading screen ends. Big error logs slow every reload; that is the real everyday limit.
- **When files are written.** On `/reload`, logout and exit, after `PLAYER_LOGOUT`; measured order on Forever: `PLAYER_LEAVING_WORLD`, `ADDONS_UNLOADING`, `PLAYER_LOGOUT` (Bugsy probe "shutdown", build 71309). If the client **crashes**, nothing from that session is written (from memory, standard WoW behaviour): errors that preceded a crash are lost. A Forever beta bug once failed to restore some saved data at startup; it was reported fixed in build 70009 (community, <https://us.forums.blizzard.com/en/wow/t/2356559>).

### Caps used by prior art

| Tool | Cap |
| --- | --- |
| Client | Pauses all error handlers after 100 errors in one frame, until `/reload` (measured, see section 6). |
| `ScriptErrorsFrame` | `TOO_MANY_LUA_ERRORS` popup after 1000 messages; no storage cap, no persistence. |
| BugGrabber | 500 stored errors (all sessions together), flood bucket 10 per second, no size cap on message, stack or locals. |
| Bugsy | 300 problems, 150 **new** problems per session (the rest only counted), 5 samples per problem, last 3 sessions, queue 200; strings cut at capture: message 2 KB, stack 6 KB, locals 3 KB (locals off by default); token buckets of 15 full + 5 "never seen" + 40 "top of stack" captures per second, unlimited counting. |

### Recommendation for our catcher

- **Store problems, not occurrences:** one record per signature (normalised message + top stack frames), with a counter, first/last seen, the session ids seen, and at most a few sample stacks.
- **Caps (starting values, tune after measuring):** 250 problems kept; 150 new problems per session, then count only; 5 samples per problem; message 2 KB, stack 6 KB, locals 2-3 KB; keep the last 5 sessions' summaries. These keep the file in the low hundreds of KB.
- **Locals off by default.** `debuglocals` output can contain character names, chat text and other personal data; it is also the biggest field. Offer it as a developer setting.
- **Count what is dropped** (per session) and show it, so the user knows the list is incomplete.
- **Cut at capture time** inside the handler, but do the expensive work (signature, grouping, saving) in the drain.

## 8. Performance metrics

### What exists on Forever

All verified with `luajit tools/api.lua <name>` and the generated docs in the Forever branch (`AddOnProfilerDocumentation.lua`, `AddOnProfilerConstantsDocumentation.lua`, `PerformanceDocumentation.lua`, `ConnectionDocumentation.lua`). None of these is flagged as returning secret values.

| API | Returns | Cost and notes |
| --- | --- | --- |
| `C_AddOnProfiler.IsEnabled()` | bool | Docs: the profiler "will be enabled for all users, but this will return false if it ever isn't". Always check it. |
| `C_AddOnProfiler.GetAddOnMetric(name, metric)` | number, **milliseconds** | Per AddOn. Always-on native measurement; **no `scriptProfile` CVar, no reload** (community, <https://warcraft.wiki.gg/wiki/API_C_AddOnProfiler.GetAddOnMetric>). Blizzard AddOns cannot be queried. |
| `C_AddOnProfiler.GetOverallMetric(metric)` | ms | All AddOns together. |
| `C_AddOnProfiler.GetApplicationMetric(metric)` | ms | The whole client, not only UI. |
| `C_AddOnProfiler.GetTopKAddOnsForMetric(metric, k)` | `{ { addOnName, metricValue }, ... }` | Cheapest way to get "the worst five" without looping over every AddOn. Blizzard's `Blizzard_PerformanceBar` uses it with `k = 3`. |
| `C_AddOnProfiler.MeasureCall(func, ...)` | `{ elapsedMilliseconds, elapsedTicks, allocatedBytes, deallocatedBytes, events }`, then the function's returns | Profiles one call, including bytes allocated. Useful for our own code and a "measure this" developer tool. `AddMeasuredCallEvent(name)` marks points inside it. |
| `C_AddOnProfiler.GetTicksPerSecond()` | ticks per second | For converting `elapsedTicks`. |
| `GetAddOnMemoryUsage(name)` after `UpdateAddOnMemoryUsage()` | KB | `UpdateAddOnMemoryUsage` walks the whole Lua heap: Blizzard's AddOn list comments "Expensive call" and refreshes at most every 15 s, only while shown (`Blizzard_AddOnList/AddonList.lua`). Includes uncollected garbage, so values are upper bounds (Bugsy probe note). |
| `collectgarbage("count")` | KB, whole Lua heap | Standard Lua 5.1, cheap. Never call `collectgarbage("collect")` on a timer: a full collection is a visible hitch (from memory, standard Lua behaviour). |
| `GetFramerate()` | frames per second | Cheap. |
| `GetNetStats()` | `bandwidthIn, bandwidthOut, latencyHome, latencyWorld` (KB/s, ms) | Cheap; names as used by `Blizzard_PerformanceBar/PerformanceBar.lua`. |
| `GetAddOnCPUUsage(name)` / `UpdateAddOnCPUUsage()` / `GetFunctionCPUUsage` / `GetFrameCPUUsage` / `GetEventCPUUsage` / `ResetCPUUsage()` | ms | The **legacy** profiler. Meaningful only with the `scriptProfile` CVar set to 1 and a reload; that mode instruments every Lua call and slows the whole UI (from memory and community tool pages; not measured here). Querying a secure Blizzard AddOn raises an error since 10.1.0 (<https://warcraft.wiki.gg/wiki/API_GetAddOnCPUUsage>). **Do not use for always-on metrics.** At most, offer it as an explicit "deep profiling" mode with a warning. |
| `debugprofilestop()` / `GetTimePreciseSec()` | ms / s | High-resolution timers for our own measurements. |

`Enum.AddOnProfilerMetric` values on Forever (verified): `SessionAverageTime` (since start-up), `RecentAverageTime` ("over the last 60 ticks"), `EncounterAverageTime` (during a boss encounter), `LastTime` (most recent tick), `PeakTime` (highest since start-up), and the spike counters `CountTimeOver1Ms`, `5Ms`, `10Ms`, `50Ms`, `100Ms`, `500Ms`, `1000Ms` ("number of ticks where time exceeded" the threshold). The docs do not define "tick"; it behaves like one rendered frame (assumption, verify). The community page adds: metrics reset on reload; frames and timers are attributed to the AddOn that created them; `OnClick`, `OnEnter`, `OnLeave`, `OnMouseDown/Up` are not covered; callbacks fired through the global `EventRegistry` are not profiled.

How Blizzard turns these into a percentage (verified, `AddonList.lua`): an AddOn's share is `addon / (application - overall + addon)`, and the warning threshold comes from the CVar `addonPerformanceMsgWarning`. Blizzard's own `Blizzard_AddOnPerformance` polls `C_AddOnProfiler.CheckForPerformanceMessage()` every 10 s out of combat and can show a "disable this AddOn" popup. Our catcher can reuse the same formula so numbers match what players see in Blizzard's AddOn list.

### Trends, cheaply

Web analogy: this is a tiny time-series dashboard; think `setInterval` sampling into fixed-size ring buffers, with the chart redrawn only while its tab is visible.

- **Sample on a timer, not `OnUpdate`:** `C_Timer.NewTicker(5, sample)` (5 s is plenty). Each sample reads `GetFramerate()`, `GetNetStats()` latency, `collectgarbage("count")`, `GetOverallMetric(RecentAverageTime)`, `GetApplicationMetric(RecentAverageTime)`, and `GetTopKAddOnsForMetric(RecentAverageTime, 5)`.
- **Spikes are the useful signal:** read `CountTimeOver50Ms` / `100Ms` per AddOn each sample and store the **delta** since the last sample; "AddOn X caused 12 frames over 50 ms in the last minute" is more actionable than an average.
- **Memory on demand:** call `UpdateAddOnMemoryUsage()` only while the metrics window is open, at most every 15-30 s, matching Blizzard.
- **Ring buffers:** one preallocated Lua array per series (for example 120 slots = 10 minutes at 5 s), written in place with a moving index, so sampling allocates nothing. Draw with a small pool of `Texture`/`Line` regions reused every redraw (VaultComponentsLib sparkline).
- **Persist summaries only:** per session, store peak and average per metric and the top AddOns by `SessionAverageTime` and by spike count. Raw samples stay in memory.
- **Combat:** reading these APIs is not protected and none returns secret values, so sampling can continue in combat; skip redrawing a hidden window and do not open windows automatically in combat.
- **Encounter view:** after `ENCOUNTER_END`, snapshot `EncounterAverageTime` for the top AddOns; that is a ready-made "which AddOn cost the most during that boss" report.

## 9. Divide and Conquer (AddOn bisect)

The established name for this is **bisecting**, after `git bisect`: repeatedly turn half of the candidate AddOns off, reload, ask "is the problem still there?", and keep the half that reproduces it.

### The APIs (all verified present in the Forever docs)

| API | Notes |
| --- | --- |
| `C_AddOns.GetNumAddOns()` | Count of installed AddOns (index order = AddOn list order). |
| `C_AddOns.GetAddOnInfo(nameOrIndex)` | `name, title, notes, loadable, reason, security`. `reason` strings seen in Blizzard code include `DEP_DISABLED`, `INTERFACE_VERSION`, `DEMAND_LOADED`, `DEP_DEMAND_LOADED`; display text is the global `ADDON_<reason>`. |
| `C_AddOns.GetAddOnDependencies(name)` / `GetAddOnOptionalDependencies(name)` | **Multiple return values** (the docs mark the return with `StrideIndex`), so wrap in `{ ... }`. Blizzard's `AddOnUtil` builds the recursive closure this way. |
| `C_AddOns.GetAddOnEnableState(name, character)` | `Enum.AddOnEnableState`: `None` 0, `Some` 1, `All` 2. Character `nil` means "all characters". |
| `C_AddOns.EnableAddOn(name, character)` / `DisableAddOn(name, character)` | `character` is a name (without realm) or GUID; omitted means **all characters** since 10.2.0 (community, <https://warcraft.wiki.gg/wiki/API_C_AddOns.EnableAddOn>). Blizzard's in-game AddOn list passes `UnitGUID("player")`. Takes effect at the next reload. |
| `C_AddOns.SaveAddOns()` / `ResetAddOns()` | Commit or discard pending enable-state changes. Blizzard's AddOn list calls `SaveAddOns()` on OK and **`ResetAddOns()` when closed with Cancel**, so a user who opens and cancels that list can wipe our unsaved changes. Always call `SaveAddOns()` straight after changing states. |
| `C_AddOns.IsAddOnLoadOnDemand`, `IsAddOnLoaded`, `IsAddOnLoadable(name, character, demandLoaded)`, `DoesAddOnHaveLoadError`, `GetAddOnSecurity`, `IsAddonVersionCheckEnabled`, `ResetDisabledAddOns` | Helpers for classifying AddOns and explaining results. |
| `C_UI.Reload()` (`ReloadUI()` is a thin wrapper in `Blizzard_SharedXML/InterfaceUtil.lua`) | **Restricted, needs a hardware event** (community, <https://warcraft.wiki.gg/wiki/API_C_UI.Reload>). The Forever generated docs (`UIManagerDocumentation.lua`, 71427) carry **no** restriction flag for `Reload`, so the restriction is known only from the wiki and the local block report below (added in verification). See the reload problem below. |

`UnitGUID("player")` and `UnitNameUnmodified("player")` are both flagged `SecretWhenUnitIdentityRestricted` in the Forever docs (secret in a PvP match or restricted map). Read the player's GUID at `PLAYER_LOGIN` in the open world and keep it, and do not run bisect steps in instances.

### The reload problem (risky; verify first)

Every bisect step needs a UI reload, because a loaded AddOn can never be unloaded and enable states only apply at the next load.

- Community evidence that on this client **AddOn code cannot reload the UI even from a real mouse click**: a comment in an installed library (`GloweyGear/Libs/GloweyLib/Handover.lua`) records `ADDON_ACTION_BLOCKED ... 'Reload()'` raised from a plain button's `OnClick` on 2026-12-08. Its workaround, also used by DaylightUI's options (`Options/Widgets.lua` in the fork), is a **`SecureActionButtonTemplate` button with `type = "macro"` and `macrotext = "/reload"`**: the player's own click runs `/reload` through Blizzard's secure code.
- Contrary evidence: Bisector (retail 12.0.1) calls `C_UI.Reload()` from its slash-command handler, and Blizzard's static popups that reload are secure code.
- **Unverified on Forever:** `C_UI.Reload()` from (a) a slash command, (b) a plain `Button` `OnClick`, (c) a secure macro button. Test all three before designing the bisect UI. Plan on (c), with "type `/reload`" as the fallback text. Secure buttons cannot be created, moved or re-attributed in combat, so bisect steps run out of combat only.

The prototype's "Save to disk" and "turn BugGrabber off and reload" both call `ReloadUI()` from AddOn code and are affected (section 10).

### A bisect design that keeps dependencies working

Lessons from **Bisector** (<https://github.com/emptyrivers/wow-bisector>, CC0 public domain, retail only; algorithm in `Bisector.lua`, `loadNextSet`):

1. **Snapshot** at start: for every AddOn, its state for this character and for all characters (`GetAddOnEnableState(name, guid)` and `(name, nil)`), its version (`GetAddOnMetadata(name, "Version")`), dependencies and load-on-demand flag. Store in our SavedVariables (account-wide), with the character GUID, a session id and a start time.
2. **Classify:**
   - *always on:* our catcher, VaultComponentsLib if the catcher needs it, BugGrabber/BugSack if the user uses them, and anything the user pins with a `+` hint;
   - *excluded:* AddOns already disabled at start, AddOns not loadable anyway (`INTERFACE_VERSION` when out-of-date loading is off), AddOns the user marks `-`;
   - *test units:* AddOns **with no required dependencies** (roots). AddOns that have dependencies are **not toggled directly**: they load exactly when all their dependencies are enabled, because the client refuses to load an AddOn whose required dependency is disabled (`DEP_DISABLED`). This keeps plugins (`BigWigs_*`, `Polestar_*`, `DaylightUI_*`) following their core automatically. Standalone library AddOns are roots too, so if the problem needs a library, bisect proves the library.
   - *load-on-demand:* leave their state alone; they only load when something enabled asks for them.
3. **Search:** halve the test units; mark good/bad; keep proven units enabled. A single culprit among 60 roots needs about 6 reloads. Conflicts need two or more AddOns, so plain halving can fail (each half alone is "good"); handle that the way delta debugging (`ddmin`) does: when both halves are good, split into quarters and test complements. Show progress as "step k of about n".
4. **Each step:** apply states with `character = playerGUID` (never touch the all-characters state), `SaveAddOns()`, persist our state, then ask the player to click the secure reload button.
5. **After each reload:** compare actual loaded/enabled states with what we expected. AddOns that enable or disable others on load (BugGrabber disables `!Swatter` and `!ImprovedErrorFrame`; some suites enable their modules) are reported and can be marked "ignore" (Bisector's `!` hint). Hooking `C_AddOns.EnableAddOn` / `DisableAddOn` with `hooksecurefunc` to log who changed what is cheap and safe.
6. **Restore:** reapply the snapshot exactly (per-character state, and the all-characters state if it differed), skip AddOns installed or removed during the session (report them), `SaveAddOns()`, reload, then verify and report any difference.

Safety rules:

- **The snapshot never changes during a session**, so a client crash mid-bisect still leaves a valid restore point in the last written SavedVariables. Also show the snapshot as copyable text at start ("your original AddOn set"), in case our SavedVariables file is lost.
- If the catcher is disabled or deleted mid-session, the user is stuck in a partial set; the start dialog must say so, and the catcher must never put itself in the test set.
- A session started on another character, or older than a configurable time, asks before doing anything.
- Out-of-date AddOns: whether "Load out of date AddOns" is on changes what is loadable; record `IsAddonVersionCheckEnabled()` in the snapshot.
- Blizzard's own AddOns are not part of bisect.

### Existing tools

| Tool | What it does | Forever? |
| --- | --- | --- |
| Bisector (emptyrivers / tinyrivers), <https://www.curseforge.com/wow/addons/bisector> | Command-line bisect: `/bisect start/good/bad/reset`, hints `+ - ! ?`, dependency tree report, LibStub library list; public API under the global `Bisector` (unstable). CC0. | No (retail `120001`). Its algorithm and report format are a good, legally reusable model. |
| Bugsy | "Patch-day check": flags AddOns built for an older interface and suggests disabling them; never disables anything itself. | Yes, but no bisect. |
| Error Source Finder, TweakIdentifier, Addon Load Profiler | Attribution and load-time diagnostics, no bisect. | Not listed for Forever. |
| SpikeSpotter (Bencepo, All Rights Reserved, v1.1.1-forever of 2026-12-13) | Ranks the AddOns behind short FPS spikes using the game's AddOn profiler; copyable report. No bisect. (added in verification) | Yes, Forever only. Prior art for section 8's spike metrics. |
| BlameThrower, DoorDoctor | Blame and lag diagnostics; BlameThrower offers one-click disable of the blamed AddOn, DoorDoctor never disables anything. No bisect. (added in verification) | No (retail). |

No bisect tool for Forever was found (searches 2026-12-17). A Forever-native, UI-driven bisect inside our catcher would be new for this client.

## 10. Review of the owner's !BugVault prototype

Reviewed: `/Volumes/FTL/Claude/DreamArrowsClassic/sweet-zhukovsky-e1d6b7/app/!BugVault` (v1.0.0, unreleased; about 2 500 lines over `Core.lua`, `Text.lua`, `Kit.lua`, `Button.lua`, `Window.lua`, `Import.lua`, `Plugin.lua`, plus generated art and a buzz sound). An older, smaller variant lives in `~/Developer/Game Mods/DaylightVault/plugins/!BugVault`. This is the owner's own code and may be reused.

### Design in one paragraph

A `!`-named AddOn that installs `seterrorhandler(OnError)` at the end of `Core.lua`'s file scope, keeps errors in `BugVaultDB.errors` (500 by default) across sessions, dedupes by exact message text, records blocked and forbidden actions (also `MACRO_ACTION_*`) and optionally `LUA_WARNING`, and shows a bug button that fades in, pulses and buzzes. Clicking opens a DaylightUI-styled window with session tabs, search, a "Simple view" (plain-language meaning, blamed AddOn, place, count) and "Full details" (Lua-coloured stack and locals), and copy buttons that replace the character's name. `Import.lua` reads `BugGrabberDB` once and offers to disable BugGrabber and BugSack. When no `BugGrabber` global exists, it publishes a minimal stand-in (`GetDB`, `GetSessionId`) so DaylightUI's `/dui bug` keeps working.

### What is good (keep)

- **Right foundations:** `!` folder, handler at file scope, an `early` list for errors before SavedVariables, a reentrancy flag, `issecretvalue` checks before reading text, per-session counters with a total counter, unread state, and a storm limiter for new errors with a "skipped N" entry.
- **Blame heuristic** (`ns.Blame`): folder from the message's first line ("sure"), else first non-Blizzard, non-own frame in the stack; library detection from `Libs/` paths. Same idea as Bugsy's `inStack`/`suspect` split; keep it and label it as a guess in the UI.
- **Text.lua is pure** (no frames), so it is unit-testable outside the game. Keep that split: capture, model, text and UI as separate layers.
- **Privacy:** name scrubbing in copies; copy-for-author and short copy. Good product thinking.
- **UX:** bug button instead of a modal popup, sound throttled to once per burst, never opening the window in combat.
- **Escaping awareness:** the prototype colours Lua text; remember Bugsy's measurement that text must have every `|` doubled to copy back exactly.

### What to change

| # | Problem | Evidence | Change |
| --- | --- | --- | --- |
| 1 | **Blind when BugGrabber is installed.** `!BugGrabber` sorts before `!BugVault`, replaces the global `seterrorhandler` with a no-op, so `seterrorhandler(OnError)` silently does nothing. `Import.lua` copies BugGrabber's database once per login but does not subscribe to new errors. | Section 3; `Core.lua` lines 493-495; `Import.lua`. | Implement display mode (section 4): detect `BugGrabber`, subscribe to `"BugGrabber.BugGrabbed"`, read new objects as strings. Add `## OptionalDeps: !BugGrabber`. |
| 2 | **The reentrancy flag can stick, and UI code runs unprotected.** `Words` and `Grab` run before the `pcall`; if either throws, `handling` stays `true` and the catcher ignores every later error for the session. `Caught` (sound, button, chat, window) runs after it, outside any `pcall`. | `Core.lua` `OnError`. | Run the whole handler body in one `pcall`; reset the flag in every path; count internal failures. |
| 3 | **Stack level by guesswork.** `Grab` calls `debugstack(1, 60, 20)` and treats the first non-`[C]`, non-own line's index as the level for `debuglocals`. Truncated stacks (the `...` gap between the 60 top and 20 bottom lines) and tail calls break the index-to-level mapping. | Section 1; Bugsy probe "stacks". | Use `GetCallstackHeight()` and `GetErrorCallstackHeight()` like Blizzard, clamp height 0 to 1, fall back to a fixed level when `nil`. Call `debugstack`/`debuglocals` directly from the handler body. |
| 4 | **Heavy work inside the handler.** Every repeat calls `date()`, mutates the entry and fires `"Caught"` listeners synchronously, so an error raised every frame runs UI code every frame inside the error handler. | `Record`, `Caught`, `ns.Fire`. | Handler only captures and queues; a `C_Timer.After(0, drain)` does dedupe, saving and UI under a time budget (for example 4 ms per frame). |
| 5 | **`tostring` on unknown values.** `Words` calls `tostring(msg)` on non-strings; a table with `__tostring` runs foreign code inside our handler. | `Core.lua` `Words`. | Accept strings and numbers only; store other types as `{ unsupported = type(msg) }`. |
| 6 | **Date strings as time.** `time` is `date("%Y/%m/%d %H:%M:%S")`, parsed back with a pattern for sorting (`ns.Seconds`), including inside a sort comparator. | `Stamp`, `ns.Seconds`, `ns.Adopt`. | Store `time()` (an integer); format only for display. |
| 7 | **Size and privacy defaults.** 500 entries, each with up to 6 000 characters of stack and 6 000 of locals, locals **on** by default: several MB of SavedVariables in the worst case, parsed at every reload, and locals may hold names and chat text. | `ns.DEFAULTS`, `MAX_STACK`, `MAX_LOCALS`. | Caps from section 7: about 250 problems, 150 new per session, stack 6 KB, locals 2-3 KB and **off** by default. |
| 8 | **Partial BugGrabber stand-in.** The global `BugGrabber = { GetDB, GetSessionId }` is writable, lacks the `EventRegistry` events and other methods, uses a different time format, and makes any embedded BugGrabber copy that loads later bail out (it returns early when the global exists). | `Core.lua` section 06; section 3. | Remove it, or turn it into a deliberate, documented decision (ADR) with the full risk list in section 4 option C. |
| 9 | **Reload from AddOn code.** "Save to disk" and "Turn BugGrabber off" call `ReloadUI()` from a button and a chat link. On this client that may be blocked (`ADDON_ACTION_BLOCKED ... 'Reload()'`). | Section 9, the reload problem. | Use a secure macro button with `/reload`, or tell the player to type `/reload`. |
| 10 | **Disables other AddOns for every character, without `SaveAddOns()`.** `Import.Retire` calls `DisableAddOn(name)` with no character argument. | `Import.lua`. | Ask which scope; pass the player GUID by default; call `SaveAddOns()`. Respect that some players use BugSack on purpose: offer display mode instead of retiring it. |
| 11 | **No chaining, no displacement check.** Blizzard's `HandleLuaError` (client log, crash telemetry) is never called, and if another AddOn wraps the handler later and stops forwarding, Bug Vault goes blind without noticing. | Sections 2 and 4. | Chain to the previous handler (setting to suppress Blizzard's window), re-check `geterrorhandler()` identity at `ADDON_LOADED`, `PLAYER_LOGIN` and window open, show a status line. |
| 12 | **Per-frame `OnUpdate`** on the event frame only to flush the storm counter once a second. | `Core.lua` section 07. | Schedule the flush with `C_Timer.After` only when something was skipped. |
| 13 | **No client-pause awareness.** After 100 errors in one frame the client stops calling handlers until reload. | Section 6. | Detect 100 deliveries with the same `GetTime()` and tell the user that reporting may have paused. |
| 14 | **TOC.** No `LoadSavedVariablesFirst`, no `OptionalDeps`, title and `## Category:` tied to DaylightUI. (`## Category:` and `## Group:` are fine: Forever's AddOn list reads both, `Blizzard_AddOnList/AddonList.lua`.) | `!BugVault.toc`. | Add `LoadSavedVariablesFirst: 1` (then initialise at file scope), `OptionalDeps: !BugGrabber`, `X-BugGrabber-Display`; drop DaylightUI coupling; UI through VaultComponentsLib with plain fallbacks, as `Kit.lua` already does for DaylightUI. |
| 15 | **Dedupe by full message text only.** Messages that embed changing numbers, GUIDs or table addresses (`table: 0x...`) never group. | `byMessage`. | Group by a signature: message with numbers, hex addresses and quoted values normalised, plus the top two or three non-`[C]` stack frames; keep the raw message as a sample. |

Overall verdict: a solid UX prototype whose capture core should be rewritten around a queue, Blizzard's stack-level formula, explicit provider modes (native, BugGrabber display, displaced) and bounded storage. `Text.lua`, the blame idea, the button and window concepts, and the settings set are worth carrying over.

## 11. Feasibility verdicts

| Goal (from the brief) | Verdict | Why |
| --- | --- | --- |
| Catch a Lua error from **any** AddOn | **Partly doable.** | Only errors that escape to the global handler. Not: errors inside someone's `pcall`; errors raised before our file runs (back-fill from `ScriptErrorsFrame.errorData` instead); errors after the client's 100-per-frame pause; errors swallowed by a wrapper installed after us that stops forwarding; secret messages (we can record that one happened, not its text). |
| Catch errors **while BugGrabber is installed** | Doable as a display (read BugGrabber's data), **not** as a second catcher. | BugGrabber no-ops `seterrorhandler`. Fighting it is a bad idea. |
| Button on screen, movable, lockable, glowing bug icon | Doable. | Plain frames and animations; avoid secure templates for the button itself so it can move in combat. |
| Window with the error information, copyable | Doable. | Read-only multi-line `EditBox`; 64 KB set and read back intact in 0.8 ms (Bugsy probe); double every `\|` for faithful copies. |
| Persist errors across sessions | Doable, with caps. | SavedVariables written at reload/logout only; lost on a client crash. |
| Performance metrics and trends | Doable, cheaply. | `C_AddOnProfiler` is always on and returns milliseconds per AddOn with spike counters; memory scans must be rare. |
| Divide and Conquer (bisect) | Doable, **risky in one place**. | Enable/disable/save APIs exist and work per character. The reload step may require a secure `/reload` macro button; verify in game first. Conflicts between two AddOns need a smarter search than halving. |
| A drop-in BugGrabber replacement (shim) | **Not recommended** for v1. | Licence (All Rights Reserved), compatibility burden, conflicts with embedded copies; see section 4. |
| Hide Blizzard's blocked-action popup and Lua warning window | Doable (BugGrabber and Bugsy do it; no taint measured), but make it **opt-in**. | It changes Blizzard behaviour the user may rely on. |

## 12. Terms from the brief

The brief is mostly precise. Terms that are wrong or imprecise for Lua and WoW, with the right word:

| Owner's term | Proper term | Explanation |
| --- | --- | --- |
| "an error **thrown** by any AddOn" | an error **raised** that reaches the **global error handler** (`seterrorhandler`) | Lua says "raise" (`error(...)`) and "catch" with `pcall`/`xpcall`. "Thrown" is understood, but the important nuance is *uncaught*: errors caught by an AddOn's own `pcall` never reach us. |
| "catch" (as in `try/catch`) | **error handler** (one global slot), `pcall` / `xpcall` (protected call) | `seterrorhandler` is like `window.onerror` with a single slot; `pcall(f, ...)` is the `try` around a call; `xpcall(f, handler)` adds a custom handler. |
| "button" with a glowing icon | a **Button** frame with **Texture** regions and an **AnimationGroup** (`Alpha`/`Scale` animations, often an additive-blend glow texture) | Not to be confused with **SecureActionButton**, which is only needed for protected actions (and for the `/reload` trick). |
| "movable, lockable" | `frame:SetMovable(true)`, `RegisterForDrag`, `StartMoving`/`StopMovingOrSizing`; "lock" = stop accepting drags; position saved by us in SavedVariables | WoW has no CSS positioning; frames are anchored with `SetPoint`. Blizzard's Edit Mode does not manage AddOn frames. |
| "window" | a top-level **Frame** (optionally a "UI panel" managed by `UIParent`'s panel manager) | |
| "performance metrics" | per-AddOn **CPU time in milliseconds per tick** (`C_AddOnProfiler`), **memory in KB** (`GetAddOnMemoryUsage`), FPS, latency | |
| "Divide and Conquer mode" | **bisect** (as in `git bisect`); conflicts call for **delta debugging** | AddOns cannot be unloaded: each step means changing enable states and **reloading the UI**. |
| "enables and disables AddOns" | `C_AddOns.EnableAddOn` / `DisableAddOn` + `SaveAddOns` + reload; **per character** or **all characters** | Changes apply only at the next load. |
| "hooks" (brief, VaultUI section) | `hooksecurefunc` (post-hook a function), `frame:HookScript` (post-hook a script handler), or a **callback registry** (`EventRegistry`, `CallbackRegistryMixin`) | For an event-emitter style API, Blizzard's `CallbackRegistryMixin` is the native pattern; BugGrabber publishes its events through the global `EventRegistry`. |
| "private APIs closed to plugins" | **file-local variables** and the AddOn's **private namespace table** (`local addonName, ns = ...`) | Lua has no access modifiers. Anything placed in `_G` or handed to a plugin is reachable; privacy means not exporting it. |
| "props" (component library section) | an **options table** passed to a constructor or mixin `Init`, or XML **KeyValues** on a template | WoW frames have no props/re-render model; components are created once and updated by method calls. Not error-catcher specific; other research files may cover it. |
| "Bug Grabber and Bug Catcher are taken" | also **Bugsy** (Forever, MIT, 2026-12), **BugSack**, **Bugger**, **Swatter**, **ImprovedErrorFrame**, **BugJar** (has a Forever file) and **BlameThrower** are in use (last two added in verification) | Avoid these names for our catcher; the owner's prototype name "Bug Vault" is free as far as this research saw (not checked on CurseForge/Wago). |

## 13. Wrappers that pass errors on (added 2026-12-18)

Checked on the owner's install, client build 1.60.1.71427, against the AddOns in `Interface/AddOns` (read only; nothing copied). This section led to [ADR-0038](../decisions/ADR-0038-lightning-bug-trusts-wrappers-that-pass-errors-on.md).

- **Two popular AddOns load after Lightning Bug and fill the slot with a wrapper.** Macro Vault Pro (`MacroVaultPro/Core.lua`, lines 203 to 257) and Talents Forever (`TalentsForeverBook/Core.lua`, lines 2856 to 2880) each read `geterrorhandler()` and then call `seterrorhandler` as their files load. Their handler records what it wants, under its own guard, and then calls the handler it found. Macro Vault Pro passes on only the message; Talents Forever passes on the message and any extra arguments. So Lightning Bug's handler still runs for every error, one or two calls deeper. (prior art, verified (local))
- **Both pass the error on with a tail call** (`return previous(...)` as the last statement). In Lua 5.1 a tail call reuses the caller's stack frame, and a traceback shows a `(tail call)` line in its place. So the wrapper's own frame is not on the stack when our handler reads it: its folder cannot be read from `debugstack`. (unverified: standard Lua 5.1 behaviour; check in game)
- **Stack levels under wrappers.** Lightning Bug reads the stack at `GetCallstackHeight() - (GetErrorCallstackHeight() - 1)`, Blizzard's formula (section 1). The error height is counted from the bottom of the stack, at the faulting code, so frames added above it by wrappers do not move it, as long as both heights and `debugstack` count levels the same way. Bugsy's probe measured that a tail call into the next handler shifts that handler's stack by one level, which suggests the counts can differ around a tail call. The likely effect is one extra line without an AddOn folder at the top of the stack, which blame and signatures skip. (measured by Bugsy, see Sources; effect on Lightning Bug unverified)
- **The shift is one level per tail call, and it hits the locals too** (added on review, 2026-12-18). Following standard Lua 5.1 (`lua_getstack` counts each tail call of a Lua frame as a level; a C function is never tail-called), and taking Bugsy's measurement to mean the stack heights do not count them, each wrapper that tail-calls into our handler moves the formula's level up by one. Macro Vault Pro loads before Talents Forever (alphabetical), so with both enabled the chain is client, Talents Forever, Macro Vault Pro, Lightning Bug, and our handler's frame carries two tail calls. Then the computed level lands on a `(tail call)` line or the client's `[C]` frame, and `debuglocals` at that level reads the wrong frame, so locals come out empty. The tail-call lines sit right below our handler, so they can be counted once per slot holder and added to the level (ADR-0038). (reasoned from Lua 5.1 and Bugsy's measurement; unverified in game: in-game smoke, "Another AddOn holds the error handler", step 5)
- **What an AddOn can know without reading another's data:** whether its own handler is the slot holder (`geterrorhandler() == handler`), whether its handler ran while another holder was in the slot (that holder passed the error on), and which AddOn had just loaded when the slot holder changed (`ADDON_LOADED` carries the name). An AddOn that sets its handler as its files load is named exactly by the last one. (verified (local) for the two AddOns above, which both set it at file scope)
- **Talents Forever skips most work for errors that are not its own** and remembers the last message it skipped, because one error can repeat tens of thousands of times. The same pressure applies to Lightning Bug's handler: anything beyond the capture must not run per error. (prior art)

## Open questions

1. **Reload from AddOn code on Forever:** does `C_UI.Reload()` work from a slash command, from a plain button click, or only through a secure macro button? (Blocks the bisect design and the prototype's "Save to disk".)
2. **Back-fill from `ScriptErrorsFrame.errorData`:** readable from AddOn code at our load time, and does it contain the errors raised by AddOns that loaded before us? The frame is declared inside a `ScopedModifier addToSecureEnv="true"` block; BugGrabber and Bugsy call its methods, so the global is reachable, but reading the table is unmeasured.
3. **Enable-state round trip:** if an AddOn is enabled for all characters and we disable it for one character then re-enable it, does `GetAddOnEnableState(name, nil)` return `All` again or stay `Some`? Restore logic depends on it.
4. **Do pending `EnableAddOn`/`DisableAddOn` changes persist across a reload without `SaveAddOns()`?** (Assume not; always call it.)
5. **What exactly is a profiler "tick"** (one frame?), and how do the `CountTimeOver*` counters behave across `/reload`?
6. **A fully secret error message:** can we produce one in a test, and what do `issecretvalue`/`canaccessvalue` return for it from AddOn code?
7. **Blizzard soft errors through our handler** (`CallErrorHandler`, `assertsafe`): does the calling Blizzard code continue tainted, and does that ever cause a blocked action? Test with `taintLog 1`.
8. **Owner decisions needed:** (a) default behaviour when BugGrabber/BugSack are installed (display mode only, or offer to retire them); (b) should we hide Blizzard's Lua error window and blocked-action popup by default or only on request; (c) are locals captured by default (privacy); (d) the name, since "Bugsy" is also taken; (e) should a BugGrabber shim ever be built (needs an ADR).
9. **Which AddOn on a typical Forever setup wraps the handler and stops forwarding after about 1000 errors** (reported by Bugsy's author, AddOn unnamed)? Worth identifying on the owner's own install, since it can blind any catcher. (Partly answered in verification: on this install only `MacroVaultPro` and `TalentsForeverBook` reference `seterrorhandler` at all, and both forward every error, so that wrapper is not installed here as of 2026-12-17. Section 13 describes those two wrappers.)

## Sources

Primary (verified locally):

- Forever UI source, `Gethe/wow-ui-source` branch `forever`, `version.txt` 1.60.1.71427: <https://github.com/Gethe/wow-ui-source/tree/forever>. Files read: `Blizzard_ScriptErrors/Blizzard_ScriptErrors.lua` and `.toc`; `Blizzard_ScriptErrorsFrame/Blizzard_ScriptErrorsFrame.lua`, `.xml`, `.toc`; `Blizzard_SharedXMLBase/ErrorUtil.lua`, `AddOnUtil.lua`, `CallbackRegistry.lua`; `Blizzard_DebugTools/*.toc`, `Blizzard_DebugTools_Bootstrap.lua`, `Blizzard_DebugTools.lua`; `Blizzard_DebugUtil/DebugUtil.lua`; `Blizzard_AddOnList/AddonList.lua`; `Blizzard_AddOnPerformance/AddOnPerformance.lua`; `Blizzard_PerformanceBar/PerformanceBar.lua`; `Blizzard_Game/Shared/EventRouting.lua`, `Shared/EventImplementation.lua`, `Mainline/EventRouting.lua`, `Mainline/EventImplementation.lua`; `Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua`, `Shared/SlashCommands.lua`; `Blizzard_SharedXML/InterfaceUtil.lua`; all `*.toc` files (directive survey); `Blizzard_APIDocumentationGenerated/` `AddOnsDocumentation.lua`, `AddOnConstantsDocumentation.lua`, `AddOnProfilerDocumentation.lua`, `AddOnProfilerConstantsDocumentation.lua`, `PerformanceDocumentation.lua`, `FrameScriptDocumentation.lua`, `ConnectionDocumentation.lua`, `UIManagerDocumentation.lua`.
- `luajit tools/api.lua` in `~/Developer/Game Mods/DaylightUI` (docs pinned to `Gethe/wow-ui-source@e3ecc27`, build 70205, older than the 71427 branch head; the entries this note relies on were rechecked against the 71427 generated docs in verification).
- Installed AddOns (read only): `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns`, in particular `MacroVaultPro/Core.lua`, `TalentsForeverBook/Core.lua`, `GloweyGear/Libs/GloweyLib/ErrorTag.lua` and `Handover.lua`, `SkyborneLeyLineConvergenceMarker/ErrorTag.lua`, `DaylightUI/BugReport.lua`, `Polestar/UI/Report.lua`, `DaylightAutoloot/Debug.lua`.
- The owner's prototype: `/Volumes/FTL/Claude/DreamArrowsClassic/sweet-zhukovsky-e1d6b7/app/!BugVault`.

Third-party AddOn sources (read to learn; nothing copied):

- BugGrabber v12.1.0 (All Rights Reserved), repackaged at <https://github.com/hippuli/BugGrabber>; project page <https://www.curseforge.com/wow/addons/bug-grabber>; release mirror <https://github.com/curseforge-mirror/bug-grabber>.
- BugSack (All Rights Reserved): <https://github.com/funkydude/BugSack> (`BugSack.toc`, `core.lua`, `forever.lua`).
- Bugsy (MIT): <https://github.com/Spotnick2/Bugsy> (`!Bugsy.toc`, `docs/DESIGN.md`, `docs/FOREVER-PROBE.md`); <https://www.curseforge.com/wow/addons/bugsy>.
- Bisector (CC0): <https://github.com/emptyrivers/wow-bisector> (`Bisector.toc`, `README.md`, `Bisector.lua`); <https://www.curseforge.com/wow/addons/bisector>.
- Error Source Finder: <https://www.curseforge.com/wow/addons/error-source-finder>.

Community documentation:

- TOC format: <https://warcraft.wiki.gg/wiki/TOC_format>
- `seterrorhandler`: <https://warcraft.wiki.gg/wiki/API_seterrorhandler>
- `debuglocals`: <https://warcraft.wiki.gg/wiki/API_debuglocals>
- `securecallfunction`: <https://warcraft.wiki.gg/wiki/API_securecallfunction>
- Secure execution and tainting: <https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting>
- `SAVED_VARIABLES_TOO_LARGE`: <https://warcraft.wiki.gg/wiki/SAVED_VARIABLES_TOO_LARGE>
- `C_AddOns.EnableAddOn`: <https://warcraft.wiki.gg/wiki/API_C_AddOns.EnableAddOn>
- `C_AddOns.SaveAddOns`: <https://warcraft.wiki.gg/wiki/API_C_AddOns.SaveAddOns>
- `C_UI.Reload`: <https://warcraft.wiki.gg/wiki/API_C_UI.Reload>
- `GetAddOnCPUUsage`: <https://warcraft.wiki.gg/wiki/API_GetAddOnCPUUsage>
- `C_AddOnProfiler.GetAddOnMetric`: <https://warcraft.wiki.gg/wiki/API_C_AddOnProfiler.GetAddOnMetric>
- Profiler forum threads: <https://us.forums.blizzard.com/en/wow/t/addon-profiler-forced-on-now/2096273>, <https://us.forums.blizzard.com/en/wow/t/questions-about-new-feature-addon-profiling/2080486>
- SavedVariables size reports: <https://cdn.esoui.com/forums/showthread.php?p=33202>, <https://us.forums.blizzard.com/en/wow/t/option-to-compress-savedvariables/1752880>, <https://www.github.com/WeakAuras/WeakAuras2/issues/4912>
- Forever beta SavedVariables restore bug: <https://us.forums.blizzard.com/en/wow/t/2356559>
- Manual half-splitting guide: <https://addonstudio.org/wiki/WoW:Troubleshooting_a_mod>

## Verification

Adversarial fact-check, 2026-12-17. The goal was to refute the claims decisions rest on, not to redo the research. About 45 claims were checked; most held.

### What was checked and how

- **Forever source (branch `forever`, `version.txt` 1.60.1.71427, head commit of 2026-12-14), fetched raw from GitHub:** `Blizzard_ScriptErrors.lua` and `.toc` (handler installed at file scope, stack-level formula, `canaccessvalue` guard before logging, `AddLuaErrorHandler` with `assert(issecure())`, `ProcessExceptionClient`); `Blizzard_ScriptErrorsFrame.lua`, `.toc`, `.xml` (dedupe key and `issecretvalue` guard, `errorData` fields stored through `CreateSecureDelegate`, `ShouldHideErrorFrame("scriptErrors")`, 1000-message `OnExcessiveErrors`, `LUA_WARNING` registration, `ScopedModifier addToSecureEnv`); `ErrorUtil.lua` (`CallErrorHandler`, `assertsafe`); `DebugUtil.lua` (`TOO_MANY_LUA_ERRORS`); `Blizzard_DebugTools.toc` (`LoadOnDemand`); `UIParent.lua` (registers no `ADDON_ACTION_*` or `LUA_WARNING`); `Blizzard_Game.toc` plus `Shared`, `Mainline` and `Camelot` `EventRouting.lua` (on `camelot` the Mainline family file loads, so `ADDON_ACTION_BLOCKED` and `_FORBIDDEN` do go through `GameEvent`); `AddonList.lua` (player GUID, `SaveAddOns`/`ResetAddOns` in `OnHide`, 15 s memory refresh, the percentage formula and `addonPerformanceMsgWarning`, `Category`/`Group` metadata); `AddOnPerformance.lua` (10 s ticker, skipped in combat); `PerformanceBar.lua` (`GetTopKAddOnsForMetric(..., 3)`, `GetNetStats`); `AddOnUtil.lua`; `InterfaceUtil.lua` (`ReloadUI` wraps `C_UI.Reload`).
- **TOC survey:** downloaded all 350 TOC files of the branch. `LoadFirst` in 17 (incl. `Blizzard_DebugUtil`, `Blizzard_Menu`), `EscalateErrorDuringLoad` in exactly the 3 named, `LoadSavedVariablesFirst` in 3 Blizzard TOCs incl. `Blizzard_DamageMeter`, `PrivateSavedVariables` in none. The `camelot` count was wrong (see below). The 45 settings-definition Lua files contain no `scriptErrors` reference.
- **Generated API docs at 71427 and `tools/api.lua` (pin e3ecc27, build 70205):** `GetErrorCallstackHeight` (`number?`), `GetCallstackHeight`, `SetErrorCallstackHeight`, `issecretvalue`/`canaccessvalue` (`AllowedWhenUntainted`), `CreateSecureDelegate` (`HasRestrictions`), `C_StringUtil.EscapeDecimalNonPrintables` (`AllowedWhenTainted`), the whole `C_AddOnProfiler` surface and `Enum.AddOnProfilerMetric` texts, `AddOnProfilerCallResults` and `AddOnProfilerResult` fields, `C_AddOns` functions used for bisect (`StrideIndex` on dependencies, `Default = "0"` character, `GetAddOnInfo` returns, `Enum.AddOnEnableState`), `UnitGUID`/`UnitNameUnmodified` (`SecretWhenUnitIdentityRestricted`), `SAVED_VARIABLES_TOO_LARGE` and `LUA_WARNING` payloads, `C_UI.Reload` (no flag). `seterrorhandler`, `geterrorhandler`, `debugstack`, `debuglocals` are absent from the docs, as stated.
- **BugGrabber v12.1.0** (hippuli repackage): TOC (`16001`, `LoadSavedVariablesFirst`, "All Rights Reserved", `r400` of 2026-09-17), early bail-out on an existing global, embedded-copy check, `!Swatter`/`!ImprovedErrorFrame` disabling, token bucket (10/s), secret and recursion guards, store-then-capture, dedupe scan and the 10/30/120 s rules, 500-entry cap on store and load, session counter, chat-link format and `SetItemRef` callback, `ADDON_ACTION_*` and `LUA_WARNING` takeover including `GameEvent.UnregisterInternalEvent`, no-op'd frame methods, `seterrorhandler` no-op, read-only proxy global, `X-BugGrabber-Display` scan, absence of CallbackHandler. CurseForge files page: v12.1.0 uploaded 2026-09-17, v12.1.4 (2026-12-08) is current.
- **BugSack** (TOC and `core.lua` from GitHub), **Bugsy** (GitHub metadata, `LICENSE`, TOC, `CHANGELOG.md`, `Capture.lua` and `Store.lua` constants, `docs/DESIGN.md` modes, `docs/FOREVER-PROBE.md` sections 4 and 7), **Bisector** (TOC with CC0 notice and Interface 120001, README hints and API, `C_UI.Reload` calls in `Bisector.lua`). Every measured figure quoted from Bugsy's probe (100-per-frame pause, the 1000-error notice, ~250/s not paused, throw behaviour, stack heights 0 and `nil`, tail-call shift, secrets table, combat and `frontown` taint, "insecure scripts exceeded execution limit", 64 575 bytes in 0.8 ms, `|` doubling, shutdown order on 71309, wrapper cut-off at 1 000, embedded copy not becoming a collector) matches the probe document.
- **warcraft.wiki.gg** raw pages: TOC format (directive history, restricted list, Forever patch notes), `seterrorhandler` (rendered page lists a Forever build), `debuglocals`, `C_UI.Reload` (`restrictedapi|hwevent`), `C_AddOns.EnableAddOn`, `C_AddOns.GetAddOnEnableState`, `SAVED_VARIABLES_TOO_LARGE`, `C_AddOnProfiler.GetAddOnMetric`, `GetAddOnCPUUsage`, `securecallfunction`. Blizzard forum thread 2356559 (SavedVariables restore bug, users report it fixed in 70009).
- **Local files (read only):** `MacroVaultPro/Core.lua` and `TalentsForeverBook/Core.lua` wrappers; the `GloweyLib/Handover.lua` reload comment; `GloweyLib/ErrorTag.lua`, `DaylightUI/BugReport.lua`, `Polestar/UI/Report.lua`, `DaylightAutoloot/Debug.lua`; the `!BugVault` prototype (TOC, `seterrorhandler(OnError)` at `Core.lua` 493-495, `OnError` reentrancy flow, `debugstack(1, 60, 20)`, `Import.lua` `DisableAddOn(name)` without character or `SaveAddOns`, `ReloadUI()` calls); DaylightUI's secure `/reload` button; `tests/blizzard/SOURCE.txt` pin.
- **Prior-art search:** one web search and CurseForge pages for BugJar, BlameThrower, DoorDoctor and SpikeSpotter.

### What was corrected

1. Section 1, handler signature: "receives one string" is true only for client-raised errors; direct callers can pass any value and extra arguments.
2. Section 1, `debugstack` fallback: BugGrabber's fixed level 3 is wrong for a handler whose body runs inside `pcall`; Bugsy measured 4 for that shape. Blizzard's handler has no fixed fallback.
3. Section 1, `debuglocals`: the wiki page contradicts itself about use outside the handler; flagged as unverified.
4. Header, BugSack licence: the TOC qualifies "All Rights Reserved" (forking and modifying on GitHub allowed).
5. Section 3: `BugGrabber.lua` is 579 lines with about 120 lines of translations, not "most of them".
6. Section 4, option C: an existing global makes **later-loading** BugGrabber copies bail out; with a `!V…` name the standalone copy loads first, so the clash mainly hits embedded copies.
7. Section 4, recommended design: `X-BugGrabber-Display` is first-come in AddOn-list order, so declaring it takes `/buggrabber` formatting away from BugSack.
8. Section 4: "many" Forever AddOns wrap the handler softened to "several"; the two local wrappers both forward every error.
9. Section 4 and sections 9 and 12: other catchers and tools added (BugJar with a Forever file; SpikeSpotter, Forever only; BlameThrower and DoorDoctor, retail).
10. Section 5 TOC table: `EscalateErrorDuringLoad` is documented as restricted (not undocumented); the `camelot` count is 410 lines in 92 TOCs, not 239; `forever` is already an accepted alias game type per the wiki; `PrivateSavedVariables` is probably absent because Forever 1.60.1 tracks Modern only up to 12.1.5.
11. Section 9: the Forever docs carry no restriction flag on `C_UI.Reload`; its restriction rests on the wiki and the local block report.
12. Open question 9 partly answered for this install; Sources: the `api.lua` pin is build 70205.

No feasibility verdict changed.

### What remains unverified

- Everything marked "verify in game" and the Open questions: reloading from AddOn code on Forever (all three paths), reading `ScriptErrorsFrame.errorData` from AddOn code, enable-state round trips, pending changes without `SaveAddOns()`, the profiler "tick", a fully secret error message, taint from Blizzard soft errors routed through our handler.
- `issecretvalue`/`canaccessvalue` being callable on secret values from tainted code: the docs say `AllowedWhenUntainted`; only indirect evidence (BugGrabber, Bugsy and DaylightUI call it) says it works.
- Alphabetical load order and how several `!` names sort: community knowledge plus one Bugsy observation, not in any official source.
- Whether `securecallfunction`/`secureexecuterange` route a callback's error to the handler: standard behaviour, not re-checked against a source in this pass.
- BugGrabber v12.1.1 to v12.1.4 source was not read. The v12.1.4 changelog only mentions tidying 12.2 PTR code around a `ScriptErrorsEventFrame`, which the Forever 71427 branch does not have, but other changes since v12.1.0 are unknown.
- Bugsy's measurements are one author's in-game runs on builds 70959 to 71309, not reproduced here; the live client is 71427.
- The SavedVariables size limits (Lua constant limit, silent loss at tens of MB) and the legacy profiler's cost remain community reports or general Lua knowledge.
- The `!BugVault` review rows not listed above (for example rows 4 to 7 and 12 to 15) were not re-read line by line.
