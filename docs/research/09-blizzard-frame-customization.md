# Moving and restyling Blizzard's own frames on WoW: Forever

Research for the VaultUI brief's goals "move any and all windows" and "set styles of windows, frames and anything else on screen" ([`../plan/BRIEF.md`](../plan/BRIEF.md)). Written 2026-12-17 against the Forever client (Interface `16001`).

## Summary

- **"Move any and all windows" is partly doable.** Blizzard's frames come in kinds with different rules: UI panels (Character, Spellbook, Map...) can be moved but snap back on every panel layout, so VaultUI must re-apply its saved spot after Blizzard; 31 HUD pieces are **Edit Mode systems** that addon code must not `SetPoint` (it taints Edit Mode), so they move only through Edit Mode layouts (reload) or by being replaced; protected frames move only out of combat; nameplates and forbidden frames never (sections 3, 4, 10, 11).
- **"Set styles of anything" is mostly doable for looks** (textures, colours, gradients, masks, fonts, animations), but **not** for logic that branches on combat data: secret values can be shown and coloured through Blizzard's secret-aware setters and colour curves, never read, compared or used for layout (section 8).
- **Taint is the governing constraint.** It spreads through field writes, method overrides, attributes, calls into Blizzard functions and global replacement; it surfaces later, often in combat, as `ADDON_ACTION_BLOCKED` ("blocked") or `ADDON_ACTION_FORBIDDEN` ("disable this addon") (section 1).
- **Prior art all ships for Forever** (BlizzMove, MoveAny, LibEditMode, ElvUI, DaylightUI). The safest proven pattern is DaylightUI's: VaultUI-owned overlay frames and movers, alpha instead of `Hide`, state in weak tables, re-apply on `OnShow` and events, combat queues, and **replacing** the hot HUD pieces (unit frames, bars, buffs, nameplates) instead of skinning them (sections 6, 7).
- **Recommendation:** one mover UI with a per-kind placement strategy, a replace-first policy for HUD pieces, `AfterCombat`/`AfterRestrictions` queues built first, Edit Mode presets offered as share strings, and plugin "hooks" as VaultUI events rather than Blizzard hooks (section 12).

## How to read this file

Every load-bearing claim carries its evidence in brackets:

| Tag | Meaning |
| --- | --- |
| **[Forever source]** | Read in Blizzard's own UI code for the Forever client (Gethe/wow-ui-source, branch `forever`) or its generated API docs, cited by file path. |
| **[Forever API docs]** | Output of `luajit tools/api.lua <name>` in the DaylightUI checkout, which reads Blizzard's API documentation files for Forever. |
| **[wiki]** | Community documentation, mostly warcraft.wiki.gg, with URL. |
| **[prior art]** | Seen in another addon's source (DaylightUI, BlizzMove, ...). Learned from, never copied. Cited by file and line. |
| **[unverified]** | From memory or inference. Treat as a hypothesis to test in game. |

Blizzard source paths below are relative to `Interface/AddOns/` in <https://github.com/Gethe/wow-ui-source/tree/forever>.

## Terms: web concepts mapped to WoW and Lua

The owner thinks in JavaScript, HTML and CSS. These are the closest mappings for this topic.

| Web concept | WoW / Lua concept | Notes |
| --- | --- | --- |
| DOM element | **Frame** (a widget); textures and font strings are **regions** | Frames nest with `SetParent`; regions belong to one frame. |
| CSS `position` + `top/left` | **Anchors**: `frame:SetPoint(point, relativeTo, relativePoint, x, y)` | A frame can have several anchors; `ClearAllPoints()` removes them. There is no flow layout: everything is absolutely positioned. |
| CSS `z-index` | **Frame strata** and **frame level** (`SetFrameStrata`, `SetFrameLevel`); **draw layer** for regions | |
| CSS `transform: scale()` | `frame:SetScale(s)` | Scale multiplies down the parent chain ("effective scale"). |
| `display: none` / `visibility` | `frame:Hide()` / `frame:SetAlpha(0)` | `Hide` also stops the frame's children and some of its scripts; `SetAlpha(0)` only makes it invisible. |
| `addEventListener('click', ...)` | **Script handlers**: `frame:SetScript("OnClick", fn)`, `frame:HookScript("OnClick", fn)` | `SetScript` replaces the handler; `HookScript` adds one after it. |
| Monkey-patching `window.fn` | Replacing a global function (`_G.SomeFunc = myFunc`) | On WoW this **taints** the function: never do it to Blizzard code. |
| A "post-hook" / `after` advice | `hooksecurefunc("SomeFunc", fn)` | Runs `fn` after the original, without tainting the original. |
| Content Security Policy, sandbox | **Secure execution and taint** | The engine tracks which code ran and refuses some actions when addon code was involved. |
| `localStorage` | **SavedVariables** | Not covered here. |
| Main thread blocked | **Combat lockdown** (`InCombatLockdown()`) | A game state, not a performance issue: some calls are refused while the player is in combat. |

### Terms in the brief that need correcting

| Brief says | Proper term | Why it matters |
| --- | --- | --- |
| "windows" (move any and all windows) | **Frames**. Blizzard calls the big ones **UI panels** (Character, Spellbook, Map) when they are managed by the panel manager; HUD pieces (action bars, unit frames, minimap) are **Edit Mode systems**. | The three kinds move by three different rules (sections 3, 4 and 5). "Window" in WoW usually means only the UI panels. |
| "set styles" | **Skinning** (restyling an existing frame) versus **replacing** (building your own frame and hiding Blizzard's) | Skinning keeps Blizzard's behaviour and has taint risk; replacing has no taint risk on display frames but must reimplement behaviour, and cannot reimplement protected behaviour in combat. |
| "hooks" (internal code offers hooks) | In Lua the word is overloaded: `hooksecurefunc`, `HookScript`, and an addon's own callback/event system | VaultUI's plugin "hooks" should be its own callback registry, not Blizzard-style function hooks (section 12). |
| "black box" for secret values | **Secret values** | They are real Lua values your code can pass to some widget setters but cannot read, compare or do arithmetic on (section 8). |

## 1. The taint model in depth

### 1.1 Secure and tainted execution

Every piece of running Lua code is either **secure** or **tainted** **[wiki: <https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting>]**:

- Execution starts secure. Blizzard's own UI code (FrameXML and `Blizzard_*` addons) is secure; every third-party addon, and its saved variables, is tainted.
- Execution becomes tainted the moment it **reads** a value that third-party code wrote, or **calls** a function that third-party code defined. Values written while execution is tainted carry that taint.
- Taint lasts until the UI reloads (`/reload` or relog). There is no way to "clean" a value from addon code.
- Tables, table keys, locals, globals and **frame attributes** can each carry taint independently.

The web analogy is a sandbox where the browser remembers which script last wrote each variable, and any privileged API called from a call stack that ever touched an untrusted value is refused.

### 1.2 Protected functions, protected frames and combat lockdown

Blizzard divides restricted calls into groups **[wiki: <https://warcraft.wiki.gg/wiki/Category:World_of_Warcraft_API/Protected_Functions>]**:

| Group | Rule | Event fired on violation |
| --- | --- | --- |
| `protected` | Insecure code may never call it (casting, targeting, movement). | `ADDON_ACTION_FORBIDDEN` |
| `nocombat` | Insecure code may not call it in combat. | `ADDON_ACTION_BLOCKED` |
| `secureframe` | Widget methods on **protected frames** are refused to insecure code in combat. Forever's own widget docs flag these methods `IsProtectedFunction = true` **[Forever API docs: `tests/blizzard/Simple*APIDocumentation.lua` in the DaylightUI checkout]**: layout `SetPoint`, `SetAllPoints`, `ClearAllPoints`, `ClearPoint`, `AdjustPointsOffset`, `SetPointsOffset`, `ClearPointsOffset`, `SetSize`, `SetWidth`, `SetHeight`, `SetScale`, `SetIgnoreParentScale`, `SetParent`; visibility and stacking `Show`, `Hide`, `SetShown`, `Raise`, `Lower`, `SetFrameStrata`, `SetFrameLevel`, `SetFixedFrameStrata`, `SetFixedFrameLevel`, `SetToplevel`; dragging `StartMoving`, `StartSizing`, `StopMovingOrSizing`, `SetClampedToScreen`, `SetClampRectInsets`, `SetHitRectInsets`; input `EnableMouse`, `EnableMouseMotion`, `EnableMouseWheel`, `EnableKeyboard`, `SetPropagateMouseClicks`, `SetPassThroughButtons`, and on buttons `Enable`, `Disable`, `SetEnabled`, `RegisterForClicks`; plus `SetID`, `ClearAttribute(s)`, `SetScrollChild`. `SetAttribute` is not flagged in the docs but the wiki's Object security page says protected regions refuse changes to "secure execution attributes" in combat. Reads such as `GetPoint`, `GetLeft`, `GetRect` are **not** in that set on Forever: they are flagged `SecretWhenAnchoringSecret` instead (section 8) (corrected in verification: the earlier text listed these reads as refused in combat and called `SetParent`/`ClearAllPoints`/`SetSize`/`SetScale` unverified). | `ADDON_ACTION_BLOCKED` |
| `restrictedframe` | Widget methods that cannot be called on **restricted** frames such as nameplates raise a Lua error instead of firing an event **[wiki]** (corrected in verification: earlier text said "any widget call on a forbidden frame"; forbidden frames are section 1.6). | Lua error |
| `hwevent` | Needs a hardware event (a real click or key press). | `ADDON_ACTION_BLOCKED` |

A frame is **protected** when it was created from a secure template (action buttons, unit buttons, secure headers) or declared protected; it is **implicitly protected** when a protected frame is its child or is anchored to it. `frame:IsProtected()` returns `isProtected, isProtectedExplicitly` **[wiki: <https://warcraft.wiki.gg/wiki/API:ScriptRegion_IsProtected>; Forever API docs: `IsProtected` on ScriptRegion]**. On Forever its returns are flagged `SecretReturnsForAspect = { ObjectSecurity }`, so for some objects they can come back secret; prefer `C_RestrictedActions.CheckAllowProtectedFunctions` (below) where it fits (added in verification). Implicit protection is the trap for skinning: parent one of Blizzard's action buttons to your own container, or anchor it to your frame, and **your** frame becomes protected in combat too.

**Why** combat blocks `SetPoint`, `SetParent`, `Show` and `Hide` on protected frames: those frames carry actions (cast a spell, target a unit). If addon code could move or reveal them mid-fight, it could put the right button under the player's cursor based on game state, which is automation by another name. So during combat only Blizzard's secure code (or secure snippets the player configured before the fight) may change them **[wiki: Secure Execution and Tainting; the reasoning is the long-standing Blizzard rationale, unverified wording]**.

Combat lockdown starts after `PLAYER_REGEN_DISABLED` and ends before `PLAYER_REGEN_ENABLED` **[wiki: <https://warcraft.wiki.gg/wiki/API:InCombatLockdown>]**.

Forever adds two tools that did not exist in older clients **[Forever source: `Blizzard_APIDocumentationGenerated/RestrictedActionsDocumentation.lua`]**:

- `C_RestrictedActions.CheckAllowProtectedFunctions(object, silent)`: "true if the calling context has permissions to call protected functions on the supplied object". It is a better question than `InCombatLockdown() and frame:IsProtected()`, because it also accounts for secure contexts. Pass `silent = true` to avoid triggering the blocked-action message.
- `C_RestrictedActions.IsAddOnRestrictionActive(type)` and the `ADDON_RESTRICTION_STATE_CHANGED` event, with restriction types `Combat`, `Encounter`, `ChallengeMode`, `PvPMatch`, `Map` and `Chat` **[Forever source: `RestrictedActionsConstantsDocumentation.lua`]**. These govern **secret values** (section 8), which are a second, separate wall next to combat lockdown.

### 1.3 `ADDON_ACTION_BLOCKED` versus `ADDON_ACTION_FORBIDDEN`

Both events carry the same payload, `isTainted` (the name of the addon last seen in the execution path) and `function` (the refused function) **[Forever source: `RestrictedActionsDocumentation.lua`]**.

| | `ADDON_ACTION_BLOCKED` | `ADDON_ACTION_FORBIDDEN` |
| --- | --- | --- |
| Meaning | The call is allowed sometimes (out of combat, with a hardware event) but not now. | The call is never allowed to insecure code. |
| Typical cause for a UI suite | Moving, showing or hiding a protected frame in combat, **or Blizzard's own code running tainted** because an addon touched something it reads. | Blizzard code that calls `CastSpell`/`UseAction`/`TargetUnit`-type functions ran tainted. |
| What the player sees | "Interface action failed because of an AddOn" in the error frame (only shown with some settings), the action simply does not happen. | A pop-up offering to **disable** the addon and reload (`StaticPopupDialogs["ADDON_ACTION_FORBIDDEN"]`, `button1 = DISABLE`, `OnAccept` calls `C_AddOns.DisableAddOn` then `ReloadUI`) **[Forever source: `Blizzard_StaticPopup_Game/GameDialogDefs.lua` ~l.718]**. |

Two lessons that matter for VaultUI:

1. **The named addon may be innocent.** `isTainted` is whoever tainted the path last, which is often a different addon from the one that caused the problem **[wiki: <https://warcraft.wiki.gg/wiki/ADDON_ACTION_FORBIDDEN>]**. BlizzMove's comment threads are full of `ADDON_ACTION_FORBIDDEN ... BlizzMove tried to call UseAction()` reports that were really caused by other addons **[wiki-adjacent: WoWAce BlizzMove comments, <https://www.wowace.com/projects/blizzmove>]**.
2. **FORBIDDEN is usually spread taint, not a direct call.** VaultUI will never call `UseAction` itself. If the player ever sees that pop-up naming VaultUI, it means VaultUI wrote a value that Blizzard's action-bar code later read. The error catcher (deliverable 3) should listen to both events and log a stack trace, as DaylightUI does in `Core.lua` ~l.1255-1278 **[prior art]**.

`MACRO_ACTION_BLOCKED` and `MACRO_ACTION_FORBIDDEN` are the macro equivalents **[Forever source: same file]**.

### 1.4 How taint spreads: the five channels that matter for a UI suite

1. **Writing a field on a Blizzard table or frame.** `PlayerFrame.myBorder = tex` taints the key `myBorder` on Blizzard's table. Harmless if no Blizzard code ever reads that key. Harmful if it does: Blizzard code that reads it becomes tainted from that point on. DaylightUI's `/dui taint` command scans `_G`, every frame and a few tables (`ChatTypeInfo`, `UISpecialFrames`, `StaticPopupDialogs`, `EventRegistry`, `ObjectiveTrackerManager`) for keys its own code wrote, using `issecurevariable(table, key)` **[prior art: DaylightUI `Taint.lua`]**. That tool is the best idea in the file: VaultUI should ship the same diagnostic.
2. **Overriding a method on a frame's table.** Edit Mode does this itself: `EditModeSystemMixin:OnSystemLoad` saves the real methods as `SetPointBase`, `ClearAllPointsBase`, `SetScaleBase`, `HideBase`, `SetShownBase` and puts overrides in the frame's table **[Forever source: `Blizzard_EditMode/Shared/EditModeSystemTemplates.lua` l.3-37]**. The override `SetPointOverride` calls `EditModeManagerFrame:OnEditModeSystemAnchorChanged()`, which writes `self.editModeSystemAnchorDirty = true` **[same, l.147-151; `EditModeManager.lua` l.1047]**. So **an addon calling `MainActionBar:SetPoint(...)` writes a tainted value into `EditModeManagerFrame`**, and the next time Blizzard's Edit Mode code reads that flag it runs tainted. This is the concrete mechanism behind DaylightUI's rule "Frames the game positions itself (action bars, the quest tracker) can't be moved by addon code without tainting them" **[prior art: DaylightUI `EditMode.lua` l.1-4]**.
3. **Frame attributes.** `frame:SetAttribute(k, v)` stores a value with the taint of the writer. The panel manager stores its layout in attributes (`UIPanelLayout-*`, `panel-*`), so an addon that writes one taints the next `ShowUIPanel` **[Forever source: `Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua` l.85-122; prior art: DaylightUI `Character/Follow.lua` l.48-52 comment]**.
4. **Calling Blizzard functions from addon code.** Blizzard functions you call run with your taint. Anything they write (panel state, cached values) is then tainted. `HideUIPanel(CharacterFrame)` from addon code leaves the panel manager's bookkeeping tainted; DaylightUI found that the **next** `ShowUIPanel`, even out of combat, then ran tainted and the world map's quest pins were blocked **[prior art: DaylightUI `Windows/Follow.lua` ~l.180-193]**. Its fix: call plain `frame:Hide()` instead, and let Blizzard's next secure `ShowUIPanel` repair the stale bookkeeping, which the Forever panel manager now does explicitly in `FramePositionDelegate:RepairUIPanelState()` **[Forever source: `UIParentPanelManager.lua` l.156-183 for the repair; the delegate's `ShowUIPanel` calls it first, with the comment "Frames hidden via direct Frame:Hide() calls bypass HideUIPanel and can leave stale panel occupancy state behind", at l.190-195 (line numbers corrected in verification)]**.
5. **Replacing a global or a mixin method.** `ToggleCharacter = myToggle` or `SomeMixin.Update = myUpdate` taints every caller. Never do this to Blizzard code.

Blizzard defends itself against these channels with `securecall`, `securecallfunction`, `secureexecuterange` and `CreateSecureDelegate`, which run a callee without letting its taint leak back into the caller. You can see them all over Edit Mode (`secureexecuterange(self.registeredSystemFrames, ...)`, `ClearSelectedSystemsDelegate`) **[Forever source: `EditModeManager.lua` l.229, l.764-775]**. Addons cannot use these to **become** secure; they only isolate.

### 1.5 `hooksecurefunc` and `HookScript`, and their limits

- `hooksecurefunc([table,] "name", fn)` replaces the function with a wrapper that calls the original, then calls `fn` with the same arguments; `fn`'s returns are discarded. The original runs untainted **[wiki: <https://warcraft.wiki.gg/wiki/API_hooksecurefunc>]**.
- `frame:HookScript("OnShow", fn)` adds a handler that runs after the frame's own.

Limits that bite:

| Limit | Consequence |
| --- | --- |
| Post-hook only | You cannot prevent the original from running, change its arguments or its return values. To "undo" what Blizzard did (snap a panel back to your spot) you must re-apply your change after it, every time. |
| Your hook runs tainted | Anything your hook writes is tainted. A hook that calls `frame:SetPoint` on a protected frame in combat is still blocked. |
| The hook changes the reference | Code that captured the original (`local f = SomeFunc`, an XML `OnHide` handler bound at load) never calls your hook **[wiki]**. The panel manager is an example: `ShowUIPanel` is a global you can post-hook, but the real work happens in the forbidden `FramePositionDelegate`, which you cannot reach **[Forever source: `UIParentPanelManager.lua` l.150-152: `FramePositionDelegate:SetForbidden()`]**. |
| Cannot be removed | Only a reload removes a hook **[wiki]**. A plugin system that lets plugins hook Blizzard functions can never cleanly disable a plugin. |
| Some names cannot be hooked | `pcall`, `securecall`, `issecurevariable`, `type`, ... raise "Cannot hook function" **[wiki]**. Some C APIs are flagged `SecureHooksAllowed = false` in the Forever docs (for example `C_RestrictedActions.CheckAllowProtectedFunctions`, `issecretvalue`) **[Forever API docs]**. |
| Hooking a **method on a frame** (`hooksecurefunc(frame, "SetPoint", fn)`) puts a tainted closure in that frame's table | Blizzard code that calls `frame:SetPoint` now looks the method up in a table whose key was written by an addon. DaylightUI reports that on Forever, for frames the game lays out "from protected code" (the loot roll column), such a hook made the game's own call fail with "attempt to call a nil value", so it never hooks `SetPoint` on game frames and re-applies positions from `OnShow` and events instead **[prior art: DaylightUI `GameMovers.lua` l.1-8; the engine mechanism is unverified]**. It also never hooks methods on font strings or textures that Blizzard sets from protected code, for the same reason **[prior art: DaylightUI `DaylightUI_Skins/Kit.lua` l.296-301, l.432-437]**. BlizzMove, by contrast, does hook `SetPoint` on the panels it moves and ships for Forever (section 6.1). Treat method hooks on Blizzard frames as **risky; test each one in combat and in an instance**. |

### 1.6 Forbidden frames

A **forbidden** frame (`frame:IsForbidden()` returns true) rejects almost every call from addon code (the wiki names `GetAttribute` and `SetAttribute` as the only exceptions, which is how `ShowUIPanel` talks to the forbidden panel delegate) with an error that `pcall` cannot always catch **[wiki: <https://warcraft.wiki.gg/wiki/Object_security>; exception added in verification]**. Examples: the panel manager's `FramePositionDelegate` **[Forever source]**, forbidden nameplates (`FORBIDDEN_NAME_PLATE_CREATED`, `ForbiddenNamePlateUnitFrameTemplate`) **[Forever source: `Blizzard_NamePlates/Blizzard_NamePlates.lua` l.12-34, l.137-145]**, which historically are friendly plates inside instances **[unverified on Forever]**, and the static popup system's `StaticPopupAttributeDelegate` **[Forever source: `Blizzard_StaticPopup/StaticPopup.lua` l.13-14]**. DaylightUI checks `IsForbidden()` before every skinning operation because "touching one raises an error pcall can't catch, which used to stop all skins at login" **[prior art: DaylightUI `DaylightUI_Skins/Kit.lua` l.47-61]**, and notes that a nameplate that once carried a restricted unit turns an addon frame placed on it forbidden for good **[prior art: DaylightUI `DaylightUI_Nameplates/Manager.lua` l.1-9]**.

### 1.7 Why some suites avoid hooking game frames entirely

Because every channel in 1.4 is invisible until combat, the cheapest bug-free design for a suite is: **touch as little of Blizzard's code as possible, and draw your own frames instead.** DaylightUI states the rule for its skin kit in so many words: "Nothing here replaces a function, moves a window or writes fields on it (state lives in weak tables). Game art is only hidden by alpha" **[prior art: DaylightUI `DaylightUI_Skins/Kit.lua` l.11-13]**. Its concrete habits, worth adopting:

- State about a Blizzard frame lives in **your own weak-keyed table** (`setmetatable({}, { __mode = "k" })`), never as a field on the frame. The web equivalent is a `WeakMap` keyed by DOM node instead of `node.myProp`.
- Hide Blizzard art with `SetAlpha(0)`, not `Hide()`: Blizzard may call `Show()` again but rarely resets alpha; and `SetAlpha` on a non-protected region is never blocked.
- For art Blizzard keeps re-showing, attach a transparent **mask texture** instead of hooking the texture's methods.
- Re-apply after Blizzard changes things by listening to `OnShow` (`HookScript`) and events, not by hooking `SetPoint`.
- For Blizzard windows it wants fully restyled, it **parks** the original under a hidden parent out of combat and shows its own window instead (`Character/Follow.lua`, `Windows/Follow.lua`).

### 1.8 Diagnostics

- `/console taintLog 1` (or `2` for more detail) makes the client write `Logs/taint.log` with each tainted read/write that led to a block **[wiki; unverified for Forever's exact levels]**.
- `issecurevariable([table,] key)` returns `isSecure, taintedBy` for one variable **[wiki; DaylightUI `Taint.lua` uses it on Forever, prior art]**.
- `C_RestrictedActions.CheckAllowProtectedFunctions(frame, true)` answers "may I touch this right now?" silently **[Forever source]**.
- Listen to `ADDON_ACTION_BLOCKED` and `ADDON_ACTION_FORBIDDEN` and record `debugstack()` for the first occurrence **[prior art: DaylightUI `Core.lua` ~l.1255]**.

## 2. The combat-lockdown queue pattern

Anything that might touch a protected frame goes through a queue: run now if allowed, otherwise remember it and run it on `PLAYER_REGEN_ENABLED`. Both DaylightUI (`DUI.AfterCombat` in `Core.lua` ~l.722-756) and BlizzMove (`AddToCombatLockdownQueue`, `BlizzMove.lua` ~l.1572-1592) do this **[prior art]**. The important details:

- **Key the jobs.** If the player drags a frame three times in combat, only the last position should apply. DaylightUI keys each job so a later one replaces an earlier one while keeping its place in the queue.
- **Run now when allowed, and return.** A queue helper that runs the job immediately must not also queue it.
- **Isolate failures.** Run each job in `pcall` (or `xpcall` with your error handler) so one broken job does not stop the rest.
- **Ask the right question.** `InCombatLockdown() and frame:IsProtected()` is the classic test; on Forever, `C_RestrictedActions.CheckAllowProtectedFunctions(frame, true)` is more precise **[Forever source]**.
- **A second queue for restrictions.** Secret-value restrictions (encounter, keystone, PvP match, restricted map) are not combat lockdown. DaylightUI keeps a separate `AfterRestrictions` queue driven by `ADDON_RESTRICTION_STATE_CHANGED`, because under restrictions the client refused its calls on aura buttons the client created ("bad self") even between pulls **[prior art: DaylightUI `Core.lua` ~l.758-815]**. Note the documented quirk: `IsAddOnRestrictionActive` "will always return false during dispatch of ADDON_RESTRICTION_STATE_CHANGED", so use the event payload inside the handler **[Forever source: `RestrictedActionsDocumentation.lua`]**.

A minimal shape, written for this file (not taken from any addon):

```lua
local queue, slot = {}, {}

local function allowed(frame)
  if not frame then return not InCombatLockdown() end
  return C_RestrictedActions.CheckAllowProtectedFunctions(frame, true)
end

-- Run fn now if frame may be touched, else once combat ends.
-- A later call with the same key replaces the earlier one.
function Vault.AfterCombat(key, frame, fn)
  if allowed(frame) then return fn() end
  if key ~= nil and slot[key] then queue[slot[key]] = fn; return end
  queue[#queue + 1] = fn
  if key ~= nil then slot[key] = #queue end -- (corrected in verification: a nil key raised "table index is nil")
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function()
  local jobs = queue
  queue, slot = {}, {}
  for i = 1, #jobs do
    xpcall(jobs[i], geterrorhandler())
  end
end)
```

The queue is necessary but not sufficient: it fixes **direct** blocked calls in combat. It does nothing for **spread taint** (section 1.4), which breaks Blizzard's own code later, often out of combat.

## 3. UIParent's panel layout manager, and why moved panels snap back

### 3.1 What it is

The big Blizzard windows (Character, Professions book, Collections, Encounter Journal, Merchant, Mail, Gossip, Quest, Friends, Communities, Game Menu, Edit Mode itself, and about forty more) are **UI panels**. Each is registered in the global table `UIPanelWindows` with an `area` (`left`, `center`, `doublewide`, `full`) and flags such as `pushable`, `whileDead`, `width`, `xoffset` **[Forever source: `Blizzard_UIParentPanelManager/Mainline/UIPanelWindows.lua`]**. Think of it as a tiny window manager with three slots, left, center and right: opening a second left-area panel pushes the first one to center, and so on.

How it works on Forever **[Forever source: `Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua`]**:

1. `ShowUIPanel(frame)` and `HideUIPanel(frame)` are globals any code may call. They first run `CheckProtectedFunctionsAllowed()`: "We no longer allow addons to show or hide UI panels in combat": if `InCombatLockdown() and not issecure()`, they show the blocked-action message and return (l.849-861, 871-936).
2. Out of combat they do not do the work themselves. They write attributes on a frame called `FramePositionDelegate` (`panel-frame`, `panel-show`, `panel-hide`), whose `OnAttributeChanged` handler does the real work. That delegate is created with `SetForbidden()` (l.150-152), so addon code can neither read nor hook it.
3. The delegate keeps the slot bookkeeping (`self.left`, `self.center`, ...) and calls `UpdateUIPanelPositions`, which for each occupied slot runs `frame:ClearAllPoints()` then `frame:SetPoint("TOPLEFT", "UIParent", "TOPLEFT", x, y)` from the layout attributes (l.616-750).
4. Each panel's layout settings are copied into frame attributes `UIPanelLayout-<name>` with `SetAttributeNoHandler` on first use (l.85-122). The panel's width is read from those attributes, not from `frame:GetWidth()`.
5. `UpdateUIPanelPositions` runs every time any panel opens or closes, when one is maximized (the world map), and when scale-to-fit changes. It never checks `IsUserPlaced()` for UI panels; the only `IsUserPlaced` checks in the file are for `MinimapCluster` and, in the Mainline overrides, `MainActionBar` and `MicroButtonAndBagsBar` **[Forever source: same file l.996; `Mainline/UIParentPanelManagerOverrides.lua`]**.

### 3.2 Why a moved panel snaps back

Because step 3 runs `ClearAllPoints` + `SetPoint` on the panel each time the layout changes. Dragging the Character window away and then opening the Spellbook makes the manager lay out the left slot again, and your position is gone. `SetUserPlaced(true)` does not help: the manager ignores it for panels.

### 3.3 Techniques that work, and their costs

| Technique | How | Verdict |
| --- | --- | --- |
| **Re-apply after Blizzard** | `hooksecurefunc("UpdateUIPanelPositions", reapply)`, also `ShowUIPanel`/`HideUIPanel`, plus `frame:HookScript("OnShow", ...)` and a next-frame retry (`C_Timer.After(0, ...)`) for panels opened without the manager. Store positions in your own saved variables, not in the layout cache (`SetUserPlaced(false)` after a drag). Forever's `ShowUIPanel`/`HideUIPanel` also fire `EventRegistry` callbacks `"UIParentPanelManager.ShowUIPanel"` and `"UIParentPanelManager.HideUIPanel"` after dispatch (`UIParentPanelManager.lua` l.872-876, l.906-910), a candidate hook-free trigger to test (added in verification). | **Doable.** This is what DaylightUI (`DaylightUI_Skins/WindowMove.lua`, `MapMove.lua`) and BlizzMove do **[prior art]**. One frame of flicker is possible. Must skip in combat for panels that are protected (they contain secure buttons: Professions, Collections, Spellbook) and queue the re-apply. |
| **Remove the panel from the manager** (`UIPanelWindows[name] = nil`, or setting `UIPanelLayout-*` attributes) | The panel then behaves as a plain frame. | **Bad idea.** Writes a tainted value into a table/attributes the manager reads, so the next `ShowUIPanel` runs tainted and blocks protected calls elsewhere (DaylightUI's Character window note in `Character/Follow.lua` l.48-52 describes exactly this failure). |
| **Replace `ShowUIPanel`** | Overwrite the global. | **Never.** Taints every panel in the game. |
| **Call `HideUIPanel` from addon code** | To close a Blizzard panel. | **Risky.** Leaves the manager's bookkeeping tainted; prefer `frame:Hide()` out of combat and let Blizzard's next `ShowUIPanel` repair the state (`RepairUIPanelState`, l.156-183) **[Forever source; prior art: DaylightUI `Windows/Follow.lua` `Win.HideGame`]**. |
| **Park and replace** | Out of combat, reparent the Blizzard panel to a hidden frame and show your own window built from VaultComponentsLib. | **Doable, large effort per panel.** DaylightUI does this for the Character window, bank, mail, trainers. Behaviour that needs protected calls (equipping in combat, casting from a spellbook) cannot be reimplemented by an addon. |

## 4. Edit Mode on Forever

### 4.1 What Edit Mode manages

Edit Mode is Blizzard's own "move the HUD" mode (Esc > Edit Mode). Its pieces are **systems**. The Forever client's `Enum.EditModeSystem` has 31 values **[Forever source: `Blizzard_APIDocumentationGenerated/EditModeManagerConstantsDocumentation.lua`]**:

ActionBar (main bar, bars 2-8, stance, pet, possess; the extra action button is the separate ExtraAbilities system) (corrected in verification: "extra" removed from ActionBar, per `EditModeActionBarSystemIndices`), CastBar, Minimap, UnitFrame (player, target, focus, party, raid, boss, arena, pet), EncounterBar, ExtraAbilities, AuraFrame (buffs, debuffs, external defensives), TalkingHeadFrame, ChatFrame, VehicleLeaveButton, LootFrame, HudTooltip, ObjectiveTracker, MicroMenu, Bags (the bag bar), StatusTrackingBar (XP/reputation), DurabilityFrame, TimerBars (breath/fatigue), VehicleSeatIndicator, ArchaeologyBar, CooldownViewer (essential, utility, buff icons, buff bars), PersonalResourceDisplay, EncounterEvents (timeline and warnings), DamageMeter, RaidWarning, TotemActionBar, MainActionBarEndCap, GroupFinder, LossOfControl, SwingTimer (main hand, off hand, ranged) and GamepadMainActionBar.

Several of these (DamageMeter, EncounterEvents, CooldownViewer, SwingTimer, GroupFinder) are new Blizzard features that replace what addons used to do; they are Edit Mode systems, so Blizzard expects players to place them there.

Each system frame inherits an `EditMode*SystemTemplate` (for example `PlayerFrame` inherits `SecureUnitButtonTemplate, EditModePlayerFrameSystemTemplate`, `ObjectiveTrackerFrame` inherits `EditModeObjectiveTrackerSystemTemplate`, the chat frame `EditModeChatFrameSystemTemplate`, the minimap cluster `EditModeMinimapSystemTemplate`) **[Forever source: `Blizzard_UnitFrame/Mainline/PlayerFrame.xml`, `Blizzard_ObjectiveTracker/Blizzard_ObjectiveTracker.xml`, `Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.xml`, `Blizzard_Minimap/Mainline/Minimap.xml`, `Blizzard_BuffFrame/BuffFrameTemplates.xml`, `Blizzard_UIPanels_Game/Mainline/CastingBarFrame.xml`]**.

### 4.2 Why addon code must not call `SetPoint` on them

Covered in 1.4: on load, each system's `SetPoint`, `ClearAllPoints`, `SetScale`, `Hide` and `SetShown` are replaced by overrides that update Edit Mode's own state (`EditModeSystemMixin:OnSystemLoad`, `SetPointOverride`, `ClearAllPointsOverride`, `SetScaleOverride`, `HideOverride`) **[Forever source: `Blizzard_EditMode/Shared/EditModeSystemTemplates.lua` l.3-37, l.117-170]**. Calling them from addon code writes tainted state into `EditModeManagerFrame`. Moreover Edit Mode re-applies the saved anchor (`ApplySystemAnchor`, l.350-383) whenever a layout is applied: at login and on every `EDIT_MODE_LAYOUTS_UPDATED`, and on `PLAYER_SPECIALIZATION_CHANGED` (both call `UpdateLayoutInfo`, which re-runs `InitSystemAnchors` and `UpdateSystems`). On `DISPLAY_SIZE_CHANGED`/`UI_SCALE_CHANGED` it only repositions the right-hand action bars and refreshes magnetism points **[Forever source: `EditModeManager.lua` l.192-214, l.1018-1045]** (corrected in verification: earlier text said display/scale changes re-apply every anchor). So a plain `SetPoint` both taints and gets undone.

Two workarounds seen in prior art, with their risks:

- **Call the stored originals**: `(frame.SetPointBase or frame.SetPoint)(frame, ...)` and `frame.ClearAllPointsBase`. MoveAny and BlizzMove both do this **[prior art: MoveAny `registerwidgets.lua` ~l.384-388; BlizzMove `BlizzMove.lua` l.675]**. It skips the tainting override, but Edit Mode still re-applies its layout and fights you, and MoveAny has to show an "Edit Mode conflict" window telling the player to turn the element off in one of the two places. **Risky**: works until Blizzard changes the base names.
- **Write the position into an Edit Mode layout** with `C_EditMode.GetLayouts()` / `C_EditMode.SaveLayouts(info)` / `C_EditMode.SetActiveLayout(i)`, then ask for a reload. This is DaylightUI's way: it keeps its own "DaylightUI - <profile>" account layout, fills its systems from each module, and writes only out of combat, never while Edit Mode is open, at most once per session, then prompts for `/reload` **[prior art: DaylightUI `EditMode.lua`; `GameMovers.lua` l.393-520]**. Its comments record why: "Writing a layout taints Edit Mode until the next reload, so every write asks for one", and a module that never matched what the game stored "would make every event write again, an endless loop of blocked actions that once froze a player's game" (EditMode.lua l.7-8, l.154-159). It also refuses to write while the controller UI is on because switching layouts there crashed the game (l.172-176) (line numbers corrected in verification). **Doable but heavy**: the player's position change needs a reload to take effect, and the layout is limited to 5 account layouts (`EditModeMaxLayoutsPerType = 5`) **[Forever source: `EditModeManagerConstantsDocumentation.lua`]**.

The **API surface** (all verified in the Forever docs) **[Forever source: `Blizzard_APIDocumentationGenerated/EditModeManagerDocumentation.lua`; Forever API docs]**:

| Function | Use |
| --- | --- |
| `C_EditMode.GetLayouts()` | Returns `{ layouts = {...}, activeLayout = n }`; presets are not in `layouts` but count in `activeLayout`. |
| `C_EditMode.SaveLayouts(info)` | Saves the whole list. Refuses secret arguments. Taints Edit Mode until reload when called from addon code (prior art). |
| `C_EditMode.SetActiveLayout(index)` | Activates a layout. |
| `C_EditMode.ConvertLayoutInfoToString` / `ConvertStringToLayoutInfo` | Edit Mode's share-string format. Good for "import a VaultUI layout" without writing it yourself: hand the player the string to paste into Edit Mode's own Import, which runs secure. |
| `C_EditMode.IsValidLayoutName`, `OnLayoutAdded`, `OnLayoutDeleted`, `GetAccountSettings`, `SetAccountSetting`, `GetEditModeDefaultLayout`, `OnEditModeExit` | Housekeeping. |
| Event `EDIT_MODE_LAYOUTS_UPDATED (layoutInfo, reconcileLayouts)` | Fires at login, after saves, on loading screens. |
| `EventRegistry` callbacks `"EditMode.Enter"`, `"EditMode.Exit"`, `"EditMode.SavedLayouts"` | Blizzard triggers these **[Forever source: `EditModeManager.lua` l.105, l.124, l.1667]**. Listening is safe. |

### 4.3 Can an addon register its own Edit Mode systems?

**Not with Blizzard's registry, safely.** `EditModeManagerFrame:RegisterSystemFrame(frame)` just inserts into `registeredSystemFrames` **[Forever source: `EditModeManager.lua` l.220-222]**, but doing it from addon code puts a tainted frame into a list Blizzard iterates with `secureexecuterange` during layout application and saving. LibEditMode's author states it plainly: Blizzard's magnetism lookups "only consider frames registered with the manager, and registering ours would taint Edit Mode" **[prior art: LibEditMode `LibEditMode.lua` ~l.184-190]**.

**LibEditMode** (p3lim, <https://github.com/p3lim-wow/LibEditMode>) is the established workaround, and its TOC lists Interface `16001`, so it targets Forever **[prior art: `LibEditMode.toc`]**. How it works, in summary:

- It shows its own selection overlays on the addon's frames when Edit Mode opens (`EditModeManagerFrame:HookScript("OnShow"/"OnHide")`, because Quick Keybind mode hides and shows Edit Mode) and gives them Blizzard-looking settings dialogs built from its own widgets.
- It never registers with the manager; it reads Blizzard's magnetism helpers through a proxy table with its own frame list, and uses a separate line pool "to avoid tainting it".
- Positions are stored **by the addon using the library, per Edit Mode layout name**, and the library tells the addon when the layout changes, is created, renamed or deleted.
- Known limitations from its README: positions are not part of shared/imported Edit Mode layouts; snapping only positions, it does not anchor; Blizzard's frames cannot snap to library frames; "The library is inoperable during combat".
- Licence: custom "All rights reserved" text with three grants: anyone may use and read it; anyone may modify it or sample from it and distribute the modified or derived work, **provided** neither LibEditMode's name nor its author's is used in the work's name or in any way that could confuse it with the original; and anyone may bundle it **unmodified** inside a WoW addon. Any other distribution (standalone, in whole or in part) needs written permission, and the names may not be used to promote derived works **[`LICENSE.txt`]**. Embedding it unmodified in VaultUI is allowed. Building VaultComponentsLib's own Edit Mode integration from parts of it is also allowed by the derivative-works grant if it carries a different name and no LibEditMode/author branding; the project's own "learn, never copy" rule may still be stricter (corrected in verification: earlier text said modification and copying parts were not permitted).

**Verdict:** VaultUI's **own** frames can join Edit Mode visually through LibEditMode (or a VaultComponentsLib equivalent built the same way). **Blizzard's** Edit Mode systems should be moved by Edit Mode itself.

## 5. Making a frame movable: `SetMovable`, `RegisterForDrag`, `StartMovingOrSizing`, `SetUserPlaced`

The engine's drag support, for any frame you are allowed to touch:

```lua
-- A drag handle on a frame VaultUI owns (written for this file).
frame:SetMovable(true)
frame:SetClampedToScreen(true)
handle:EnableMouse(true)
handle:RegisterForDrag("LeftButton")
handle:SetScript("OnDragStart", function() frame:StartMoving() end)
handle:SetScript("OnDragStop", function()
  frame:StopMovingOrSizing()
  frame:SetUserPlaced(false) -- keep the spot in VaultUI's saved variables, not the client's layout cache
  Vault.SavePosition(frame)
end)
```

Facts that matter **[Forever API docs for each method; wiki: <https://warcraft.wiki.gg/wiki/API_Frame_SetUserPlaced>]**:

- `StartMoving()` and `StartSizing()` hand the frame to the engine, which follows the cursor until `StopMovingOrSizing()`. They are refused on protected frames in combat (`secureframe` group).
- `StartMoving` marks the frame **user placed**. For a **named** frame that existed before `PLAYER_LOGIN`, the client then saves its position in `layout-local.txt` and restores it at the next login. That is how "moved windows remember their spot" worked before addons; it also means the client can restore a stale spot that fights your saved one. Call `SetUserPlaced(false)` after a drag (DaylightUI and BlizzMove both do) or `SetDontSavePosition(true)`, and keep positions in VaultUI's saved variables.
- Store positions in a scale-independent form. DaylightUI saves CENTER offsets from `UIParent`'s centre in `UIParent` units and divides by the frame's effective-scale ratio when applying, so a saved spot survives UI scale changes **[prior art: DaylightUI `Movers.lua` l.1-4, `GameMovers.lua` `place`]**.
- Some Blizzard code checks `IsUserPlaced()` to step aside: `ManageFramePositions` skips auto-scaling `MainActionBar` to fit the screen when it or `MicroButtonAndBagsBar` is user placed (it does not position the bar there; corrected in verification), and panel width maths treats a user-placed `MinimapCluster` differently **[Forever source: `UIParentPanelManagerOverrides.lua`; `UIParentPanelManager.lua` l.996]**. Setting that flag on a Blizzard frame from addon code is a call into the engine, not a table write, so it does not taint by itself; it can change Blizzard layout decisions, so test it.
- **The "mover" pattern** (ElvUI, DaylightUI, MoveAny): in unlock mode, show a labelled handle frame **that VaultUI owns** over each movable thing; the player drags the handle; VaultUI then places the real frame (now, or after combat, or via an Edit Mode layout, depending on its kind). DaylightUI calls a mover that never touches the real frame a "proxy" mover **[prior art: DaylightUI `Movers.lua` l.86-96]**. This is the right design for VaultUI because the handle is always yours (never protected, never tainting), and the per-kind placement strategy hides behind one interface.

## 6. Prior art: how other addons move Blizzard frames, and whether they work on Forever

### 6.1 BlizzMove

<https://github.com/Kiatra/BlizzMove> (licence field empty on GitHub; treat as all rights reserved, learn only). Its TOC declares Interface `120000, 16001` in debug builds and a `@toc-version-forever@` token for release builds, so **it ships for Forever** **[prior art: `BlizzMove.toc`]**.

How it works, in summary **[prior art: `BlizzMove.lua`]**:

- A table of known Blizzard frames per Blizzard addon (`Frames.lua`, about 380 entries: CharacterFrame, PlayerSpellsFrame, ContainerFrames, WorldMapFrame, CollectionsJournal, GameMenuFrame, SettingsPanel, ...), applied when each load-on-demand Blizzard addon loads.
- Dragging by the title area; for **protected** frames it creates a separate handle from Blizzard's `PanelDragBarTemplate` over the frame, with mouse clicks and motion propagated, instead of enabling mouse on the frame itself (l.1252-1268).
- It post-hooks `SetPoint` on each moved frame (`SecureHook(frame, "SetPoint", OnSetPoint)`, l.1416) and re-applies the dragged position when Blizzard repositions it; it re-applies through `frame.SetPointBase or frame.SetPoint` to bypass Edit Mode's override (l.675).
- For positions relative to a protected frame, out of combat, it applies them inside a `SecureHandlerBaseTemplate` frame's `Execute` snippet, anchored to its own `BlizzMove_FakeUIParent` built from `SecureFrameTemplate` (l.77-78, l.657-710). This keeps an insecure anchor from making a protected panel "implicitly protected" in the wrong direction.
- Everything is skipped in combat for protected frames and pushed into a lockdown queue run on `PLAYER_REGEN_ENABLED` (l.1572-1592).
- Saving is a choice: off, per session, or permanent (`savePosStrategy`).

Lesson: BlizzMove is the most mature evidence that **moving UI panels is doable on Forever**. Its method hooks on panels contradict DaylightUI's "never hook SetPoint on game frames" rule, but DaylightUI's failing case was the loot-roll column, laid out from protected code, not a UI panel. Both are consistent with "hook `SetPoint` only on frames Blizzard positions from insecure Lua, and test".

### 6.2 MoveAny

<https://github.com/d4kir92/MoveAny>. Licence: "All Rights Reserved"; viewing and local use only, no redistribution of any part **[prior art: `LICENSE`]**. Its TOC declares `## Interface-Forever: 16001` **[prior art: `MoveAny.toc`]**.

How it works, in summary **[prior art: `core.lua`, `registerwidgets.lua`]**:

- It moves far more than windows: action bars, buff/debuff frames, cast bars, micro menu, minimap, party/arena frames, and dozens of HUD pieces, with scale, alpha, strata and hide options.
- It restores and moves frames through `SetPointBase` / `ClearAllPointsBase` when Edit Mode has overridden them, and records each frame's original parent, points, scale and alpha to restore later.
- It hides frames by reparenting them to its own hidden frame and keeps them hidden with `hooksecurefunc` on the frame's `SetParent`, `Show`, `SetShown`, `SetAlpha` and `EnableMouse`, and even a post-hook on the global `CreateFrame`.
- It detects **Edit Mode conflicts** (the same element enabled in MoveAny and still managed by Edit Mode) and shows a window telling the player to resolve them.

Lesson: MoveAny proves that **almost anything can be moved**, but its approach is the high-taint end of the spectrum (many method hooks on Blizzard frames, global hooks). It needs a conflict-resolution UI because it and Edit Mode fight over the same frames. VaultUI should not copy this approach wholesale.

### 6.3 LibEditMode

See 4.3. Use it (embedded, unmodified) or follow its design for VaultUI's own frames.

### 6.4 ElvUI's movers

> **Source policy (ADR-0019):** ElvUI is off-limits to agents under its own terms. The ElvUI-derived facts in this section must be re-sourced (Blizzard's code, BlizzMove, MoveAny or DaylightUI) before any design relies on them.

ElvUI ships for Forever (`## Interface: 11509, 16001, ...` in `ElvUI/ElvUI.toc`) **[prior art]**. On the modern client it does **not** move Blizzard's objective tracker: the "modern" branch only adds auto-hide, while the holder-frame-plus-`SetPoint`-hook branch runs only on Wrath and Mists clients **[prior art: `ElvUI/Game/Shared/Modules/Blizzard/ObjectiveFrame.lua` l.122-185]**. For its own unit frames, bars and so on, ElvUI builds its own frames and places them with its own movers. Even the largest suite leaves Edit Mode's frames to Edit Mode where it cannot replace them.

### 6.5 DaylightUI

Three strategies side by side **[prior art: DaylightUI]**:

| Kind of Blizzard frame | DaylightUI strategy | Files |
| --- | --- | --- |
| UI panels it only skins (Collections, Achievements, Calendar, Auction House, Game Menu, ...) | Drag strip on the title, `StartMoving` on the panel, saved spot re-applied on `OnShow`, next frame, and after `ShowUIPanel`/`HideUIPanel`/`UpdateUIPanelPositions` post-hooks; protected panels wait for combat to end. | `DaylightUI_Skins/WindowMove.lua`, `MapMove.lua` |
| Small non-protected pop-ups (loot roll container, alert/toast frame, top-centre widgets, capture bars, error messages, Battle.net toasts) | Proxy handle; the frame is placed again on `OnShow`, `PLAYER_ENTERING_WORLD`, `EDIT_MODE_LAYOUTS_UPDATED`, `PLAYER_SPECIALIZATION_CHANGED`, and when Edit Mode closes; no hook on `SetPoint`; skips frames that are protected or are Edit Mode systems. Pulls a "managed frame" out of Blizzard's bottom/right column by reparenting it to `UIParent`. | `GameMovers.lua` l.1-60, l.276-330 |
| Edit Mode systems (loot window, loss-of-control alert, timer bars, action bars, quest tracker) | Proxy handle; the spot is written into the profile's Edit Mode layout and applied after a reload. | `GameMovers.lua` l.393-560, `EditMode.lua` |
| Unit frames, bags, character, mail, ... that it replaces | Blizzard's frame is unregistered from events and parked under a hidden parent at load; DaylightUI's own frame takes its place. | `DaylightUI_UnitFrames/Blizzard.lua`, `Character/Follow.lua`, `Windows/Follow.lua` |

## 7. Restyling (skinning) Blizzard frames

### 7.1 Two schools

> **Source policy (ADR-0019):** ElvUI is off-limits to agents under its own terms. The ElvUI-derived facts in this section must be re-sourced (Blizzard's code, BlizzMove, MoveAny or DaylightUI) before any design relies on them.

| | ElvUI style: **strip and template** | DaylightUI style: **hide by alpha and overlay** |
| --- | --- | --- |
| Removing Blizzard art | `StripTextures`: for every texture region, `SetTexture()` and `SetAtlas('')` (or `SetAlpha(0)`, or "kill": unregister events, reparent to a hidden frame, `Hide`, and for non-frames `object.Show = object.Hide`) **[prior art: ElvUI `Game/Shared/General/Toolkit.lua` l.438-490]** | `SetAlpha(0)` on art regions; a transparent mask texture for art Blizzard keeps re-showing; never `Hide`, never replace methods **[prior art: DaylightUI `DaylightUI_Skins/Kit.lua` l.286-345]** |
| Adding the new look | `SetTemplate` (a backdrop on the frame itself) or `CreateBackdrop` (a new child frame behind it, stored as `frame.backdrop`) | A "shell" frame drawn behind, its state kept in weak tables keyed by the Blizzard frame |
| Extra API | Adds methods such as `StripTextures`, `CreateBackdrop` to the shared widget metatables (`getmetatable(obj).__index`), so every frame has them | Plain functions taking the frame as an argument |
| Keeping it applied | Many `hooksecurefunc` on Blizzard globals **and on frame/region methods** (`SetTexture`, `SetAtlas`, `SetVertexColor`, `SetPoint`, `Show`...) **[prior art: ElvUI `Modules/Skins/Skins.lua`]** | `HookScript("OnShow")`, post-hooks on Blizzard **fill functions** (globals), re-runs when list rows refill; no method hooks on regions of secure buttons |
| Taint exposure | Higher: writes fields (`frame.backdrop`) and sometimes methods on Blizzard objects | Lower by design |

Both work on Forever in practice (both suites ship for it). The difference is how often a Blizzard update or an unusual code path turns a cosmetic change into a blocked action.

### 7.2 Rules for VaultUI's skin engine

Ordered by how much trouble they prevent:

1. **Check `frame:IsForbidden()` before every operation**, and wrap each skin in `pcall` so one broken skin cannot stop the others **[prior art: DaylightUI]**.
2. **Never write fields or methods onto Blizzard frames.** Keep per-frame state in weak-keyed tables (`setmetatable({}, { __mode = "k" })`).
3. **Hide art with `SetAlpha(0)`**, not `Hide()` and not `SetTexture(nil)`: Blizzard often calls `Show()`/`SetTexture()` again, rarely `SetAlpha()`. Use a mask texture for art that Blizzard animates back in.
4. **Draw the new look on frames VaultUI owns** (a backdrop frame parented to the Blizzard frame and sized with `SetAllPoints`), so the look is a VaultComponentsLib component with props, and changing a theme is one repaint.
5. **Apply skins out of combat.** A panel that is (or becomes) protected refuses some calls in combat; DaylightUI's engine applies every skin through its after-combat queue for that reason (`DaylightUI_Skins/Engine.lua` `Engine.Try`) **[prior art]**.
6. **Load-on-demand Blizzard addons**: most panels (Collections, Professions, Achievements, Encounter Journal, the Auction House...) live in `Blizzard_*` addons loaded on first use. Skin them on `ADDON_LOADED` for that addon name, retrying until the frame exists **[prior art: DaylightUI `Engine.Register({ addon = "Blizzard_X" })`; BlizzMove's per-addon frame table]**.
7. **Re-apply via `OnShow` and post-hooks on Blizzard globals**, not by hooking region methods. If a method hook seems unavoidable, never put it on a region of a secure button (DaylightUI: "hooking a texture on a secure item button ... makes the game's own calls fail").
8. **Fonts and text colour**: `FontString:SetFont`/`SetTextColor` are cheap and safe; skip text that is secret (`issecretvalue`) and avoid hooking `SetText` on Blizzard font strings set from protected code (DaylightUI `Kit.lua` l.432-437).
9. **Ship a taint scanner** (`/vault taint`) modelled on DaylightUI's idea: list every key VaultUI wrote on a Blizzard table or frame, using `issecurevariable` **[prior art: DaylightUI `Taint.lua`]**.
10. **Expect breakage per patch.** Blizzard renames `parentKey`s and atlases. Each skin should fail soft (leave the Blizzard look) and report once, as DaylightUI's `Engine.Broke` does for third-party skins.

### 7.3 "Replace instead of skin"

For the most-used HUD pieces (unit frames, action bars, buffs, nameplates, bags, chat), every major suite builds its own frames and hides Blizzard's: ElvUI, DaylightUI (`DaylightUI_UnitFrames/Blizzard.lua` parks the default unit frames under a hidden parent and silences their events; `DaylightUI_ActionBars/Bars.lua` builds its own bars and keeps the game's hidden "twin" bars so keybinds still press them) **[prior art]**. Replacing gives full styling freedom (it is your component tree) and avoids Edit Mode and panel-manager fights. Its costs: you reimplement behaviour, you must build protected things (action buttons, unit buttons) out of combat from secure templates, and you inherit every secret-value restriction on the data you display.

## 8. Secret values and restyling

> **Source policy (ADR-0019):** ElvUI is off-limits to agents under its own terms. The ElvUI-derived facts in this section must be re-sourced (Blizzard's code, BlizzMove, MoveAny or DaylightUI) before any design relies on them.

Secret values are Midnight-era Lua values that tainted code can hold and pass on but cannot inspect **[wiki: <https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes>]**. Blizzard's stated aim is to stop addons making combat **decisions** from combat data while leaving "look and feel" customisation alone (same source).

What Forever's docs say for the APIs a skinning suite uses **[Forever API docs, `luajit tools/api.lua <name>`]**:

| API | Secret behaviour on Forever |
| --- | --- |
| `UnitHealth` | **Always secret, out of combat too.** |
| `UnitHealthPercent(unit, usePredicted, curve)` | Always secret; accepts a curve object. |
| `C_UnitAuras.GetAuraDataByIndex`, `GetAuraDataByAuraInstanceID` | Secret in combat and under restrictions (encounter, keystone, PvP match, restricted map). |
| `C_UnitAuras.GetAuraDispelTypeColor(unit, auraInstanceID, colorCurve)` | Returns a (secret) colour for a dispel type through a colour curve. |
| `UnitCastingInfo` | Secret for units other than you and your pet, in combat and under restrictions. |
| `UnitThreatSituation` | Secret outside your group; `UnitDetailedThreatSituation` secret against bosses. |
| `UnitName`, `UnitClass`, `UnitGUID`, `UnitIsUnit` | Secret in a PvP match or a restricted map. |
| `StatusBar:SetValue`, `SetMinMaxValues`, `SetStatusBarColor`; `Region:SetVertexColor`; `FontString:SetText`; `TextureBase:SetTexture` | **Accept** secret arguments from addon code. |
| `Region:SetAlphaFromBoolean(bool, alphaIfTrue, alphaIfFalse)`, `Region:SetVertexColorFromBoolean(bool, colorIfTrue, colorIfFalse)` | Accept a secret boolean. |
| `GetWidth`, `GetPoint`, `GetCenter` | Return secrets when the region's anchoring is secret (for example anchored to a font string showing secret text). |
| `ScriptRegion:IsAnchoringSecret()`, `IsAnchoringRestricted()` | Ask before measuring. |

What this means for "set styles of anything on screen":

- **Static styling is unaffected.** Textures, colours, fonts, borders, gradients, animations of a frame's own look: all fine.
- **Data-driven styling is possible only through Blizzard's "display-only" pipelines.** You can feed a secret health value straight into a status bar, colour a debuff border by dispel type with `GetAuraDispelTypeColor` plus a colour curve, colour a cast bar by interruptibility with `SetVertexColorFromBoolean` (DaylightUI does this in `DaylightUI_UnitFrames/CastBar.lua` ~l.1058), fade something by a secret boolean with `SetAlphaFromBoolean` **[prior art]**.
- **Branching on data is not possible.** You cannot `if aura.dispelName == "Magic" then` pick a different texture, sort, hide or relayout. The task brief's phrase "you can style a frame but not read aura data to color by it" is close: the precise rule is **you can colour or fade by it through Blizzard's secret-aware setters, but you cannot read it, compare it, or choose layout by it.**
- **Layout by measurement breaks.** Code that reads `GetWidth()` of a Blizzard text to size a border gets a secret and cannot do arithmetic with it. Use anchors instead (`SetPoint` relative to the region), the WoW equivalent of preferring CSS layout over `getBoundingClientRect()` maths in JavaScript.
- **Blizzard's own aura buttons lock during restrictions.** Forever shows aura buttons through a new secure-environment addon, `Blizzard_AuraContainer` (`## UseSecureEnvironment: 1`) **[Forever source: `Blizzard_AuraContainer/Blizzard_AuraContainer.toc`]**. Addons can create their own container with `CreateFrame("AuraContainer", name, parent, "CustomAuraContainerTemplate")` and configure groups, filters, sorting, layout, item enchantments, plus their own button `templateNames` and an `initializeFrame` callback; the container fills, sorts and lays out the buttons itself, in combat too **[Forever source: `Blizzard_AuraContainer/Blizzard_CustomAuraContainer.lua` l.286-575, `Blizzard_CustomAuraContainer.xml`]**. Its tooltip look is set through `AuraContainerInbound.SetTooltipBackdrop`, `SetTooltipNineSlice`, `SetTooltipTextureSlice` **[Forever source: `Blizzard_AuraContainerInbound.lua`]**. DaylightUI's buff bar and ElvUI's aura module are both built on it **[prior art: DaylightUI `DaylightUI_Buffs/Bar.lua` l.1-20, l.274-280; ElvUI `Modules/Auras/Containers.lua`]**. Note from the source: once a group is added, the container gains the forbidden aspect `UntrustedLayoutScriptExecution`, so addon frames anchored to it need `DisableUntrustedLayoutScriptsTemplate` (l.320-326). **This is the recommended way to restyle buffs and debuffs on Forever.**

## 9. Nameplates

Verified on Forever:

- Nameplates come in two kinds: normal ones (`NAME_PLATE_CREATED`, `NAME_PLATE_UNIT_ADDED`) and **forbidden** ones (`FORBIDDEN_NAME_PLATE_CREATED`, `FORBIDDEN_NAME_PLATE_UNIT_ADDED`, built from `ForbiddenNamePlateUnitFrameTemplate`) **[Forever source: `Blizzard_NamePlates/Blizzard_NamePlates.lua` l.12-34, l.137-145; `NamePlateManagerDocumentation.lua`]**. Addons can do nothing with forbidden plates. Which units get forbidden plates (historically friendly players inside instances) is **[wiki/memory, unverified on Forever]**; DaylightUI leaves "Plates the game keeps from addons (friendly ones in instances)" alone **[prior art: `DaylightUI_Nameplates/Manager.lua` l.1-5]**.
- `C_NamePlate.GetNamePlateForUnit(unit, includeForbidden)` returns the plate; it refuses compound unit tokens (for example `boss1target`) from tainted code on Midnight-era clients **[wiki 12.0 notes, Beta 6 entry; the Forever API docs only show the argument type `UnitTokenNamePlate` and an `includeForbidden` flag]** (source tag corrected in verification).
- New Forever/Midnight controls: `C_NamePlate.SetNamePlateSize(w, h)` and `C_NamePlateManager.SetNamePlateHitTestInsets(type, l, r, t, b)` (clamped to the plate's bounds), both flagged `HasRestrictions` in the docs; `C_NamePlateManager.SetNamePlateSimplified(unit, bool)` (namespace added in verification) **[Forever source: `NamePlateDocumentation.lua`, `NamePlateManagerDocumentation.lua`]**.
- The engine positions the plate base frame over the unit. You never move a plate; you style what is on it.

The working pattern (DaylightUI, Plater-style addons) **[prior art: DaylightUI `DaylightUI_Nameplates/Manager.lua`]**:

1. Pre-build a pool of your own plate frames out of combat (DaylightUI makes 40 at login, more lazily).
2. On `NAME_PLATE_UNIT_ADDED`, take Blizzard's `plate.UnitFrame` off view and put your frame on the plate base; on `NAME_PLATE_UNIT_REMOVED`, take yours off immediately. "One that carries a unit addons may not touch turns everything on it forbidden for good, so an addon frame left on it would be unusable from then on."
3. Feed health with `SetMinMaxValues`/`SetValue` (they take secrets), colour tapped/untapped with `SetVertexColorFromBoolean`, and only compare values after checking `issecretvalue`.

Restrictions that limit nameplate **styling**: threat colours are secret outside your group and threat values secret against bosses; enemy casts are secret in combat (so no "colour by which spell is being cast"); Blizzard's posts collected in the 12.0 notes list simplifying enemy or cast names and colouring nameplates by priority among the things it aims to prevent, and name the APIs that identify specific enemies and enemy spellcasts as the main ones to lock down **[wiki: 12.0 notes]** (corrected in verification: the earlier wording was presented as a direct quote and is not on that page). Styling the look is allowed; styling by combat meaning mostly is not.

## 10. Per-category verdict table

"When?" means when VaultUI may apply the change. "OOC" = out of combat only (queued with section 2's pattern). "Reload" = applies after `/reload`. Evidence for each row is in the section named in the last column.

| Category | Movable? | When? | Stylable? | Main risks | Recommended technique | See |
| --- | --- | --- | --- | --- | --- | --- |
| **Action bars** (`MainActionBar`, `MultiBar*`, stance, pet) | Yes, through Edit Mode layouts; addon `SetPoint` taints Edit Mode | OOC + reload (Edit Mode write), or Edit Mode itself | Partly: button art by alpha/overlay; no method hooks on secure button regions | Buttons are `SecureActionButtonTemplate` (protected): any layout call in combat is blocked; tainting Edit Mode blocks other actions later | **Replace**: build VaultUI bars from `SecureActionButtonTemplate` at load/OOC (as DaylightUI and ElvUI do), park Blizzard's bars; or leave them and ship an Edit Mode layout string | 1.4, 4, 7.3 |
| **Unit frames** (player, target, focus, party, raid, boss, arena, pet) | Through Edit Mode only | OOC + reload, or Edit Mode itself | Partly: textures/fonts yes; health/power values are secret (display via StatusBar only) | `SecureUnitButtonTemplate` (protected); `UnitHealth` always secret; Edit Mode taint | **Replace** with own `SecureUnitButtonTemplate` frames built OOC (oUF-style); park Blizzard's under a hidden parent and unregister their events OOC | 4, 7.3, 8 |
| **Panels: Character** (`CharacterFrame`) | Yes, by re-applying after the panel manager | Any time out of combat; in combat only if the frame is not protected | Yes (skin), or replace | Panel manager re-anchors on every panel show/hide; never call `HideUIPanel` or write `UIPanelLayout-*` attributes | Drag handle + saved spot re-applied on `OnShow` + post-hook `UpdateUIPanelPositions`/`ShowUIPanel`/`HideUIPanel`; skin by alpha + backdrop frame | 3, 5, 6.1 |
| **Panels: Spellbook / Talents** (`PlayerSpellsFrame`, load-on-demand) | Yes, as above | OOC for safety (spell buttons cast spells) | Yes (skin) | A spell click calls the protected `C_SpellBook.CastSpellBookItem` from Blizzard's own click handler **[Forever source: `Blizzard_PlayerSpells/SpellBook/Blizzard_SpellBookItem.lua` l.610]**, so any taint on that path makes casting from the book fail; the frame changes its own panel attributes per tab (`SetUIPanelAttribute`, `Blizzard_PlayerSpellsFrame.lua` l.220, l.534-578); load-on-demand | Same as Character, but re-apply after tab switches too; apply skin and moves OOC; never write fields or hook methods on spell buttons | 3, 7.2 |
| **Panels: Bags** (`ContainerFrame1..N`, `ContainerFrameCombinedBags`) | Yes: containers are `movable="true"` but laid out by `UpdateContainerFrameAnchors` | Re-apply after each layout; OOC is safest | Yes (skin), or replace | Item buttons are the native `ItemButton` type and use items on click; whether `IsProtected()` is true on Forever is **[unverified]**; DaylightUI treats them as secure (no texture hooks) | Re-apply after `UpdateContainerFrameAnchors` (post-hook) and `OnShow`; or **replace** with an own bag window using `ContainerFrameItemButtonTemplate` buttons created OOC | 3.1, 7.2 |
| **Panels: World map** (`WorldMapFrame`) | Yes, with re-apply after every panel layout; maximized mode is Blizzard's | OOC (the map is a UI panel; in-combat show/hide from addon code is blocked) | Yes (skin), carefully | Quest pins and the map's own scripts break if the panel manager gets tainted (DaylightUI incident); the `Map` restriction type exists on Forever | Title-bar drag + scale grip, saved spot re-applied after panel layout and `OnShow` (DaylightUI `MapMove.lua` pattern); never call `HideUIPanel` | 3.3, 6.5 |
| **Chat** (`ChatFrame1..N`, dock, edit box) | Yes: chat frames are user-movable by Blizzard itself; `ChatFrame1` is also an Edit Mode system | Any time (chat frames are not protected) **[unverified: test]** | Yes | Chat windows feed secure code (whisper reply target, the edit box); chat events are secret under the `Chat` restriction (`SecretInChatMessagingLockdown` flag on `CHAT_MSG_*` payloads; `C_ChatInfo.InChatMessagingLockdown()` tells when it is on). Which game states turn it on (encounters, keystones, PvP matches, dungeon/raid maps are assumed) is **[unverified]** (qualifier added in verification) | Skin by clearing art and drawing a panel behind; do not write fields or replace functions on chat frames (DaylightUI's rule); place the dock through Edit Mode or Blizzard's own chat-frame positioning | 7, 8 |
| **Minimap** (`MinimapCluster`, `Minimap`) | `MinimapCluster` through Edit Mode; the inner `Minimap` can be anchored to an own holder | Any time for the inner map; Edit Mode rules for the cluster | Yes: square shape via `Minimap:SetMaskTexture`, border, buttons | `MinimapCluster` position affects panel-width maths (`IsUserPlaced` check); moving the cluster by `SetPoint` taints Edit Mode | Anchor `Minimap` to a VaultUI holder (ElvUI does this) and hide or park the cluster's art; or leave the cluster in Edit Mode and only skin | 3.1, 6.4 |
| **Tooltips** (`GameTooltip`, `ItemRefTooltip`, shopping tooltips) | Default anchor yes; tooltips are shown and hidden by Blizzard | Any time | Yes: NineSlice/backdrop, fonts, status bar; aura-button tooltips via `AuraContainerInbound.SetTooltip*` | Tooltips are shared with secure code; on Midnight-era clients `GameTooltip:Set*` are secure delegates; unit lines may be secret | Post-hook `GameTooltip_SetDefaultAnchor` to move the default spot (DaylightUI does); skin by post-hooks only; check `issecretvalue` before reading lines; never replace tooltip methods | 7.2, 8 |
| **Nameplates** | No (the engine places plates over units) | n/a | Yes on normal plates; **no** on forbidden plates | Forbidden plates; values secret; a plate that carried a restricted unit makes addon frames on it forbidden | **Replace on the plate**: own pooled frame on `NAME_PLATE_UNIT_ADDED`, removed on `NAME_PLATE_UNIT_REMOVED`; Blizzard's `UnitFrame` taken off view; secret-aware setters only | 9 |
| **Cast bars** (`PlayerCastingBarFrame`; target/focus cast bars) | Player cast bar through Edit Mode; target/focus bars move with their unit frame | OOC + reload for Edit Mode | Yes: StatusBar texture, colours, fonts | Others' cast info is secret in combat; Edit Mode taint | Replace with own StatusBar (DaylightUI does, colouring interruptibility with `SetVertexColorFromBoolean`); or skin Blizzard's bar and place it via Edit Mode | 4, 8 |
| **Buff frames** (`BuffFrame`, `DebuffFrame`, external defensives) | Through Edit Mode (AuraFrame system) | OOC + reload | Partly: Blizzard's aura buttons lock under restrictions | Aura data secret in combat; Blizzard's aura buttons refuse addon calls during restrictions | **Replace** with `CreateFrame("AuraContainer", ..., "CustomAuraContainerTemplate")` and own button templates; park `BuffFrame`/`DebuffFrame` | 8 |
| **Objective tracker** (`ObjectiveTrackerFrame`) | Through Edit Mode only (even ElvUI does not move it on modern clients) | Edit Mode itself, or OOC + reload | Yes: headers, blocks, progress bars, fonts | Re-layout code runs often; quest item buttons use items on click (`UseQuestLogSpecialItem`, attributes); Edit Mode taint | Skin by alpha + overlay, re-applied after the tracker's module updates (post-hooks on Blizzard update functions); place via Edit Mode | 4, 6.4 |
| **Popups** (`StaticPopup1..N`, alerts/toasts, loot roll frames) | Yes for alerts, loot rolls and other small non-protected containers; static popups are re-stacked from the top of the screen on each show | Any time for non-protected ones; on `OnShow` and events | Yes | Static popups use a forbidden attribute delegate and their accept handlers often call protected functions; DaylightUI saw `SetPoint` method hooks break the loot-roll column | Proxy mover + re-place on `OnShow` and events (DaylightUI `GameMovers.lua`); for static popups, skin only, or post-hook `StaticPopup_SetUpPosition` and move only the first dialog **[untested]**; for VaultUI's own dialogs use VaultComponentsLib, not `StaticPopupDialogs` | 1.6, 6.5 |
| **Edit-Mode-managed frames** (all 31 systems, section 4.1) | Yes, through Edit Mode | Edit Mode itself (player), or `C_EditMode` writes OOC + reload | Depends on the system | `SetPoint`/`SetScale`/`Hide` on them taint Edit Mode; Edit Mode re-applies its layout on many events; 5-layout limit; gamepad-mode crash on layout switch | Let the player use Edit Mode; optionally offer a VaultUI preset as an Edit Mode share string, or write one "VaultUI" layout OOC, once per session, then ask for a reload | 4 |
| **Protected secure frames** (any frame where `IsProtected()` is true) | Yes, out of combat | **OOC only**; queue changes made in combat | Yes for non-layout styling (textures, colours, fonts) at any time **[unverified per frame]** | Layout methods blocked in combat (`ADDON_ACTION_BLOCKED`); anchoring a frame to a protected one makes it protected too | Queue every layout change through `Vault.AfterCombat`; check `C_RestrictedActions.CheckAllowProtectedFunctions(frame, true)` before acting; build own secure frames only at load or OOC | 1.2, 2 |
| **Forbidden frames** (forbidden nameplates, Blizzard's delegates, store/checkout UI) | **No** | Never | **No** | Any call errors, sometimes past `pcall` | Check `IsForbidden()` first and skip | 1.6 |

## 11. Feasibility verdicts for the brief

| Brief claim | Verdict | Reason |
| --- | --- | --- |
| "Move any and all windows" | **Partly doable** | UI panels, bags, the map, chat, popups, toasts and similar non-protected frames: doable by re-applying your saved spot after Blizzard's layout code (sections 3, 5, 6). Edit Mode systems (action bars, unit frames, buffs, cast bar, minimap cluster, objective tracker and 25 more): only through Edit Mode layouts, which needs a reload when written by an addon, or by replacing them with VaultUI's own frames (section 4). Protected frames: out of combat only (section 2). Nameplates: never, by design. Forbidden frames: never. |
| "Move" in combat | **Not doable** for protected frames and UI panels | `secureframe` methods and `ShowUIPanel`/`HideUIPanel` are refused for addon code in combat (sections 1.2, 3.1). Changes made in combat are queued and applied when combat ends. |
| "Set styles of windows, frames and anything else on screen: colors, gradients, textures, animations" | **Mostly doable** | Textures, colours, `SetGradient`, masks (`frame:CreateMaskTexture()` plus `texture:AddMaskTexture(mask)`; `SetMaskTexture` exists only on the Minimap) (corrected in verification), fonts and animation groups all exist on Forever **[Forever API docs]**, and alpha/overlay skinning works on almost every non-forbidden frame (section 7). Exceptions: forbidden frames; Blizzard's aura buttons during restrictions; anything protected or chat-related needs care to avoid taint. |
| Style **by game data** ("colour a debuff border by type", "show health colour by percentage", "hide when X") | **Partly doable** | Only through Blizzard's secret-aware pipelines: StatusBar values, colour curves (`C_CurveUtil`), `GetAuraDispelTypeColor`, `SetVertexColorFromBoolean`, `SetAlphaFromBoolean`. Branching, sorting, hiding or relayout by combat data is **not doable** (section 8). |
| "Moving and restyling Blizzard's frames without taint" | **Risky** | There is no taint-free way to modify Blizzard code paths; there are only low-taint habits (weak tables, alpha, overlays, `OnShow`, post-hooks on globals, no field/method writes) and replacement. Every skin and mover needs an in-combat and in-instance test. |
| Restyle **nameplates** | **Doable on normal plates; not doable on forbidden plates** | Section 9. Colouring by threat or by the enemy's cast is mostly secret. |
| Plugins that "hook" Blizzard frames (from the brief's plugin system) | **Bad idea** | Plugin hooks on Blizzard functions cannot be removed, spread taint attributed to VaultUI, and make blame impossible. Plugins should hook **VaultUI's own** callback events (section 12). |

## 12. Recommendations for VaultUI

1. **One "placement strategy" per frame kind, behind one mover UI.** The unlock-mode handle is always a VaultUI-owned frame. On drop, VaultUI picks: (a) re-apply strategy for UI panels and small non-protected frames; (b) Edit Mode strategy for Edit Mode systems; (c) own-frame strategy for things VaultUI replaces; (d) refuse for forbidden or engine-placed frames (nameplates). The player sees one consistent "move anything" experience; the code honours each kind's rules. This is the realistic reading of "move any and all windows".
2. **Replace, don't skin, the hot HUD pieces**: unit frames, action bars, buffs/debuffs (on `CustomAuraContainerTemplate`), nameplates, cast bars, and probably bags. Skin the rest (panels, chat, tooltips, objective tracker, popups). Replacement is where VaultComponentsLib's props and theming pay off fully.
3. **Adopt DaylightUI's low-taint rules as lint rules** (section 7.2): no field writes on Blizzard frames, no method replacement, alpha instead of `Hide`, `IsForbidden()` checks, `pcall` per skin, re-apply via `OnShow` and events. These can be checked mechanically in CI with a Lua linter rule (no assignment to `_G.Blizzard*` fields, no `hooksecurefunc(frame, "SetPoint", ...)` outside an allow-list).
4. **Build the queues first**: `Vault.AfterCombat(key, frame, fn)` (section 2) and an `AfterRestrictions` equivalent keyed on `ADDON_RESTRICTION_STATE_CHANGED`. Every mover, skin and Edit Mode write goes through them.
5. **Edit Mode policy**: never call `SetPoint`/`SetScale`/`Hide` on an Edit Mode system. Offer (a) "open Edit Mode" and (b) a VaultUI preset as an Edit Mode **share string** the player imports through Blizzard's own dialog (no taint, no reload logic of ours). Only if needed, (c) write one VaultUI layout with `C_EditMode`, out of combat, never while Edit Mode is open, never in gamepad mode, at most once per session, then prompt for a reload (DaylightUI's hard-won rules).
6. **For VaultUI's own frames in Edit Mode**, embed LibEditMode unmodified (its licence allows embedding) or build the same pattern in VaultComponentsLib. Do not register frames with `EditModeManagerFrame`. Superseded 2026-12-17: we build our own; no LibEditMode ([ADR-0021](../decisions/ADR-0021-build-our-own-unless-noted.md)).
7. **Plugin hooks are VaultUI events.** The brief's plugin "hooks" should be a callback registry (`Vault:On("unitframe:created", fn)`, `Vault:On("panel:shown", fn)`), with VaultUI being the only code that touches Blizzard frames. That keeps taint attributable and lets a plugin be disabled without a reload. Plugins must never receive raw Blizzard frames to call layout methods on; give them VaultUI wrappers or VaultUI-owned overlay frames.
8. **Ship diagnostics in the error catcher** (brief item 3): log `ADDON_ACTION_BLOCKED`/`ADDON_ACTION_FORBIDDEN` with `debugstack()` and the function name; a `/vault taint` scanner over Blizzard tables using `issecurevariable`; a toggle for `taintLog`. Make each Blizzard-touching module disableable from the error catcher so a player can isolate a taint source without uninstalling.
9. **Test matrix per module**: open/close each moved panel in sequence; enter combat with each panel open; `/reload` in combat; a dungeon (forbidden plates, chat restrictions); a keystone and a PvP match if available (restriction states); controller mode (Edit Mode crash path); UI scale changes.
10. **Track BlizzMove's and LibEditMode's changelogs** as an early-warning system: they react to Blizzard's Forever changes quickly, and their issue trackers document taint regressions.

## Open questions

For the owner:

1. **Replace or skin?** Is VaultUI meant to replace the HUD (its own unit frames, bars, buffs, nameplates built on VaultComponentsLib) like ElvUI and DaylightUI, or to restyle Blizzard's frames in place? This decides most of the architecture and the effort estimate.
2. **Is "move in combat" a requirement?** It is not doable for protected frames and UI panels; changes made in combat would apply when combat ends. Is that acceptable to you?
3. **Edit Mode: cooperate or take over?** Options: (a) leave Edit Mode systems to Edit Mode and only skin them; (b) offer a VaultUI preset as a share string; (c) write a VaultUI layout with a reload prompt, as DaylightUI does; (d) replace the systems. Which is closest to your intent?
4. **Plugins touching Blizzard frames:** may third-party VaultUI plugins move or skin Blizzard frames directly, or only through VaultUI's API? (Recommendation: only through VaultUI.)
5. **LibEditMode:** are you comfortable embedding a library under a custom licence (embedding unmodified permitted; renamed derivative works permitted; other redistribution needs permission, see 4.3), or should VaultComponentsLib carry its own Edit Mode integration? Answered 2026-12-17: our own ([ADR-0021](../decisions/ADR-0021-build-our-own-unless-noted.md)).
6. **Which Blizzard panels matter most** for the first release (Character, bags, map, spellbook, chat, tooltips)? Each panel is its own skin and test effort, and Blizzard changes them every patch.

Still to verify in game (research gaps):

- Whether `ContainerFrameItemButtonTemplate` buttons and the chat frames report `IsProtected()` true on Forever.
- The engine mechanism behind DaylightUI's "attempt to call a nil value" after a `SetPoint` method hook on the loot-roll column, and whether it applies to UI panels (BlizzMove suggests it does not).
- ~~The full `secureframe` method list~~ Answered in verification from Forever's widget docs (`IsProtectedFunction` flags, section 1.2). Still open: whether `SetAttribute` on a protected frame fires `ADDON_ACTION_BLOCKED` in combat on Forever (wiki says it is refused; the docs carry no flag).
- Which units get forbidden nameplates on Forever.
- Whether post-hooking `StaticPopup_SetUpPosition` to move the first static popup is taint-safe for popups whose accept button calls protected functions.
- `taintLog` levels on Forever.

## Sources

Blizzard UI source for Forever (branch `forever` of <https://github.com/Gethe/wow-ui-source/tree/forever>), paths under `Interface/AddOns/`:

- `Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua`, `Shared/UpdateUIPanelPositions.lua`, `Shared/UIPanelLayoutFrame.lua`, `Mainline/UIPanelWindows.lua`, `Mainline/UIParentPanelManagerOverrides.lua`
- `Blizzard_EditMode/Shared/EditModeManager.lua`, `Shared/EditModeSystemTemplates.lua`, `Mainline/EditModePresetLayouts.lua`, `Mainline/EditModeUtil.lua`, `Mainline/EditModeManagerOverrides.lua`
- `Blizzard_APIDocumentationGenerated/EditModeManagerDocumentation.lua`, `EditModeManagerConstantsDocumentation.lua`, `RestrictedActionsDocumentation.lua`, `RestrictedActionsConstantsDocumentation.lua`, `NamePlateDocumentation.lua`, `NamePlateManagerDocumentation.lua`, `AuraContainerUtilDocumentation.lua`
- `Blizzard_NamePlates/Blizzard_NamePlates.lua`
- `Blizzard_StaticPopup/StaticPopup.lua`; `Blizzard_StaticPopup_Game/GameDialogDefs.lua`
- `Blizzard_AuraContainer/Blizzard_AuraContainer.toc`, `Blizzard_AuraContainerInbound.lua`, `Blizzard_CustomAuraContainer.lua`, `Blizzard_CustomAuraContainer.xml`
- `Blizzard_BuffFrame/BuffFrame.xml`, `BuffFrameTemplates.xml`
- `Blizzard_PlayerSpells/SpellBook/Blizzard_SpellBookItem.lua`, `Blizzard_SpellBookItem.xml`, `Blizzard_PlayerSpellsFrame.lua`
- `Blizzard_ObjectiveTracker/Blizzard_ObjectiveTracker.xml`, `Blizzard_ObjectiveTrackerShared.xml`, `Blizzard_ObjectiveTrackerShared.lua`
- Templates read for protection: `Blizzard_UnitFrame/Mainline/PlayerFrame.xml`, target and boss frame XML, `Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.xml`, `Blizzard_Minimap/Mainline/Minimap.xml`, `Blizzard_UIPanels_Game/Mainline/CastingBarFrame.xml`, action bar button templates, `ContainerFrame` templates, `SecureTemplates.lua`

Forever API documentation, queried with `luajit tools/api.lua <name>` in the local DaylightUI checkout (`/Users/vanish/Developer/Game Mods/DaylightUI/tools/api.lua`, data in `tests/blizzard/api/`): `UnitHealth`, `UnitHealthPercent`, `UnitCastingInfo`, `UnitCastingDuration`, `C_UnitAuras.*`, `UnitThreatSituation`, `UnitDetailedThreatSituation`, `UnitName`, `UnitClass`, `UnitGUID`, `UnitIsUnit`, `C_NamePlate.GetNamePlateForUnit`, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`, `IsAnchoringSecret`, `IsAnchoringRestricted`, `SetGradient`, `SetMaskTexture`, `CreateAnimationGroup`, `SetTimerDuration`, `SetDontSavePosition`, `SetClampedToScreen`, `C_SpellBook.CastSpellBookItem`, `C_ChatInfo.InChatMessagingLockdown`, `SecretInChatMessagingLockdown`. Widget method flags (`IsProtectedFunction`, `SecretWhenAnchoringSecret`, `SecretReturnsForAspect`) read directly in `tests/blizzard/SimpleFrameAPIDocumentation.lua`, `SimpleScriptRegionAPIDocumentation.lua`, `SimpleScriptRegionResizingAPIDocumentation.lua` and siblings (added in verification).

warcraft.wiki.gg:

- <https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting>
- <https://warcraft.wiki.gg/wiki/ADDON_ACTION_BLOCKED>
- <https://warcraft.wiki.gg/wiki/ADDON_ACTION_FORBIDDEN>
- <https://warcraft.wiki.gg/wiki/API_hooksecurefunc>
- <https://warcraft.wiki.gg/wiki/API_InCombatLockdown>
- <https://warcraft.wiki.gg/wiki/API_ScriptRegion_IsProtected>
- <https://warcraft.wiki.gg/wiki/Category:World_of_Warcraft_API/Protected_Functions>
- <https://warcraft.wiki.gg/wiki/Object_security> (added in verification)
- <https://warcraft.wiki.gg/wiki/API_Frame_SetUserPlaced>
- <https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes>
- <https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes>

Prior art (read to learn, nothing copied):

- BlizzMove: <https://github.com/Kiatra/BlizzMove> (`BlizzMove.toc`, `BlizzMove.lua`, `Frames.lua`); comments at <https://www.wowace.com/projects/blizzmove>
- MoveAny: <https://github.com/d4kir92/MoveAny> (`MoveAny.toc`, `core.lua`, `registerwidgets.lua`, `LICENSE`)
- LibEditMode: <https://github.com/p3lim-wow/LibEditMode> (`LibEditMode.toc`, `LibEditMode.lua`, `README.md`, `LICENSE.txt`)
- ElvUI: <https://github.com/tukui-org/ElvUI> (`ElvUI/ElvUI.toc`, `Game/Shared/General/Toolkit.lua`, `Game/Shared/Modules/Skins/Skins.lua`, `Game/Shared/Modules/Blizzard/ObjectiveFrame.lua`, `Game/Shared/Modules/Maps/Minimap.lua`, `Game/Shared/Modules/Auras/Containers.lua`, `Game/Shared/Modules/Chat/Chat.lua`)
- DaylightUI, local checkout `/Users/vanish/Developer/Game Mods/DaylightUI`: `Core.lua`, `Taint.lua`, `EditMode.lua`, `EditModeBase.lua`, `GameMovers.lua`, `Movers.lua`, `GameMenu.lua`, `Windows/Follow.lua`, `Character/Follow.lua`, `DaylightUI_Skins/Engine.lua`, `Kit.lua`, `WindowMove.lua`, `MapMove.lua`, `DaylightUI_Nameplates/Manager.lua`, `Plate.lua`, `DaylightUI_UnitFrames/Blizzard.lua`, `CastBar.lua`, `DaylightUI_Buffs/Bar.lua`, `Feel.lua`, `DaylightUI_ActionBars/Bars.lua`, `Hide.lua`, `Skin.lua`, `DaylightUI_Tooltip/Tooltip.lua`, `DaylightUI_Chat/Chat.lua`

VaultUI: [`../plan/BRIEF.md`](../plan/BRIEF.md).

## Verification

Adversarial fact-check run on 2026-12-17. Ground truth used: Blizzard's UI source on the `forever` branch of Gethe/wow-ui-source (latest commit "1.60.1 (71427)", matching the live client), downloaded raw with `curl`; `luajit tools/api.lua <name>` and the raw widget docs under `tests/blizzard/` in the DaylightUI checkout (build 70205 pin, slightly older than live); the prior-art repos' current `HEAD` files and GitHub licence metadata; warcraft.wiki.gg pages. Every edit made in this pass is marked "(corrected in verification)" or "(added in verification)" in place.

### What was checked and how

| # | Claim | How checked | Result |
| --- | --- | --- | --- |
| 1 | Forever is Interface `16001` | Forever branch head is 1.60.1; LibEditMode, ElvUI and MoveAny TOCs list `16001` | Confirmed |
| 2 | `Enum.EditModeSystem` has 31 values, the listed names | `EditModeManagerConstantsDocumentation.lua` (`NumValues = 31`) | Confirmed; the ActionBar sub-list wrongly included "extra" (fixed) |
| 3 | `EditModeMaxLayoutsPerType = 5` | Same file | Confirmed (5 per layout type, account or character) |
| 4 | `C_RestrictedActions.CheckAllowProtectedFunctions(object, silent)`, its doc string, `IsAddOnRestrictionActive` "always false during dispatch", `ADDON_RESTRICTION_STATE_CHANGED`, six restriction types | `RestrictedActionsDocumentation.lua`, `RestrictedActionsConstantsDocumentation.lua`, `api.lua` | Confirmed (there is also `GetAddOnRestrictionState`, and the event's `state` can be `Activating`) |
| 5 | `ADDON_ACTION_BLOCKED`/`FORBIDDEN` payload `isTainted, function`; `MACRO_ACTION_*` exist | Same docs, `api.lua` | Confirmed |
| 6 | `StaticPopupDialogs["ADDON_ACTION_FORBIDDEN"]` disables the addon and reloads | `GameDialogDefs.lua` l.718-731 | Confirmed |
| 7 | Edit Mode method overrides (`SetPointBase` etc.), `SetPointOverride` writes `editModeSystemAnchorDirty` | `EditModeSystemTemplates.lua` l.3-37, l.147-151; `EditModeManager.lua` l.1047-1048 | Confirmed |
| 8 | Edit Mode re-applies anchors on layouts update, spec change and display/scale change | `EditModeManager.lua` `OnEvent` l.192-214, `UpdateLayoutInfo` l.1018 | Partly wrong: display/scale changes do not re-apply every anchor (fixed) |
| 9 | `RegisterSystemFrame` is a plain `table.insert`; `secureexecuterange`, `CreateSecureDelegate`; `EditMode.Enter/Exit/SavedLayouts` callbacks | `EditModeManager.lua` l.95-124, l.220-222, l.764-772, l.1663-1667 | Confirmed |
| 10 | `C_EditMode` function list and `EDIT_MODE_LAYOUTS_UPDATED(layoutInfo, reconcileLayouts)` | `EditModeManagerDocumentation.lua` | Confirmed |
| 11 | Panel manager: combat check in `ShowUIPanel`/`HideUIPanel`, forbidden `FramePositionDelegate`, attribute dispatch, `ClearAllPoints`+`SetPoint` on layout, only `MinimapCluster` checks `IsUserPlaced` | `UIParentPanelManager.lua` l.85-122, l.150-152, l.616-750, l.853-936, l.996 | Confirmed; the "stale panel occupancy" quote is at l.190-192, not inside l.156-183 (citation fixed) |
| 12 | `ManageFramePositions` respects user-placed `MainActionBar` | `UIParentPanelManagerOverrides.lua` | Overstated: it only skips auto-scaling the bar (fixed). It also calls `UpdateContainerFrameAnchors`, supporting the bags row |
| 13 | Which widget methods are blocked on protected frames in combat | Forever widget docs `IsProtectedFunction = true` flags; wiki Object security page | Previously "unverified" methods confirmed; `GetPoint`/`GetLeft`/`GetRect` are **not** protected on Forever but `SecretWhenAnchoringSecret` (fixed) |
| 14 | `IsProtected()` returns `isProtected, isProtectedExplicitly` | `SimpleScriptRegionAPIDocumentation.lua` l.540-552 | Confirmed; returns can be secret (`ObjectSecurity` aspect), note added |
| 15 | `restrictedframe` group raises a Lua error | Wiki protected-functions category | Confirmed, but it is about restricted frames such as nameplates, not "any call on a forbidden frame" (fixed) |
| 16 | Forbidden frames reject every addon call | Wiki Object security | Nearly: `GetAttribute`/`SetAttribute` are exceptions (fixed) |
| 17 | `hooksecurefunc`: returns discarded, cannot be removed, unhookable names (`pcall`, `securecall`, `issecurevariable`, `type`), captured references bypass hooks | Wiki `API_hooksecurefunc` | Confirmed |
| 18 | `SecureHooksAllowed = false` on `CheckAllowProtectedFunctions` and `issecretvalue` | `api.lua` | Confirmed |
| 19 | `SetUserPlaced`/layout cache: named frames created before `PLAYER_LOGIN`; `StartMoving` sets the flag; `StartMoving` protected | Wiki `API_Frame_SetUserPlaced`; widget docs | Confirmed |
| 20 | Secret-value table in section 8 (`UnitHealth`, `UnitHealthPercent`, aura data, `GetAuraDispelTypeColor`, `UnitCastingInfo`, threat, identity APIs, setters that take secrets, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`, `IsAnchoringSecret`) | `api.lua` for each name | Confirmed |
| 21 | Masks via `SetMaskTexture` | `api.lua SetMaskTexture`, `AddMaskTexture`, `CreateMaskTexture` | Wrong for general regions: `SetMaskTexture` is Minimap only (fixed) |
| 22 | `Blizzard_AuraContainer` uses the secure environment; `CustomAuraContainerTemplate` can be created by addons; `templateNames`/`initializeFrame`; `UntrustedLayoutScriptExecution`; `AuraContainerInbound.SetTooltip*` | `.toc`, `Blizzard_CustomAuraContainer.lua` l.13-25, l.286-326, `.xml` (`allowUntaintedCreation="true"`), `Blizzard_AuraContainerInbound.lua` | Confirmed |
| 23 | Nameplate events, `ForbiddenNamePlateUnitFrameTemplate`, `SetNamePlateSize`/`SetNamePlateHitTestInsets` `HasRestrictions`, `GetNamePlateForUnit(unit, includeForbidden)` | `Blizzard_NamePlates.lua` l.10-34, l.137-145; NamePlate docs | Confirmed; the compound-token rule comes from the wiki, not the API docs (tag fixed) |
| 24 | 12.0 notes quote about "priority-colorizing" nameplates | Wiki 12.0 notes, both halves of the page | Not a verbatim quote; replaced with a paraphrase of what the page says |
| 25 | Spellbook: `CastSpellBookItem` called from the click handler and protected; `SetUIPanelAttribute` per tab | `Blizzard_SpellBookItem.lua` l.610, `Blizzard_PlayerSpellsFrame.lua` l.220, l.534-578; wiki `#protected` tag | Confirmed (the Forever API docs carry no protected flag for it) |
| 26 | System frame templates (`PlayerFrame` inherits `SecureUnitButtonTemplate, EditModePlayerFrameSystemTemplate`, chat, minimap, cast bar, objective tracker) | The cited XML files | Confirmed |
| 27 | LibEditMode: TOC `16001`, does not register with the manager, README limitations, licence | `LibEditMode.toc`, `LibEditMode.lua` l.185, l.310, l.647-659, `README.md`, `LICENSE.txt` | Code and README claims confirmed; **licence summary was wrong** (modification and renamed derivative works are permitted) (fixed) |
| 28 | BlizzMove: TOC tokens/debug `16001`, `SecureHook(frame, "SetPoint")` l.1416, `SetPointBase` l.675, `FakeUIParent` l.77-78, queue l.1572, drag bar l.1255, `savePosStrategy`, about 380 frame entries; no licence | `BlizzMove.toc`, `BlizzMove.lua`, `Frames.lua`, GitHub API (`license: null`) | Confirmed |
| 29 | MoveAny: `Interface-Forever: 16001`, all-rights-reserved licence, `SetPointBase` at `registerwidgets.lua` l.384-385, global `CreateFrame` post-hook | `MoveAny.toc`, `LICENSE`, `registerwidgets.lua`, `core.lua` l.176 | Confirmed |
| 30 | ElvUI: TOC `16001`; modern clients only auto-hide the objective tracker; `StripTextures`/`Kill`; aura containers | `ElvUI.toc`, `ObjectiveFrame.lua` l.173-186 (Forever counts as `E.Modern` per `Initialize.lua` l.113-116), `Toolkit.lua` l.438-490, `Containers.lua` | Confirmed |
| 31 | DaylightUI comments and line references (`Kit.lua`, `GameMovers.lua`, `EditMode.lua`, `Core.lua` queues and blocked handler, `Taint.lua` tables, `Windows/Follow.lua`, `Character/Follow.lua`, nameplate `Manager.lua`, `CastBar.lua` l.1058, `Buffs/Bar.lua` l.276, `Movers.lua`) | Read in the local checkout | Confirmed; two `EditMode.lua` line ranges were off by a few lines (fixed) |

### What was corrected

1. Section 1.2: the `secureframe` method list rebuilt from Forever's `IsProtectedFunction` flags; positional reads removed from it; `restrictedframe` wording.
2. Section 1.2: `IsProtected()` returns can be secret (note added).
3. Section 1.4 item 4: citation for the `RepairUIPanelState` comment.
4. Section 1.6: forbidden objects still accept `GetAttribute`/`SetAttribute`.
5. Section 2: the sample queue crashed on a `nil` key.
6. Section 3.3: added Forever's `UIParentPanelManager.ShowUIPanel`/`HideUIPanel` `EventRegistry` callbacks as a hook-free trigger to test.
7. Section 4.1: "extra" is not an ActionBar index.
8. Section 4.2: display/scale changes do not re-apply all Edit Mode anchors; DaylightUI `EditMode.lua` line numbers.
9. Section 4.3 and open question 5: LibEditMode licence.
10. Section 5: `ManageFramePositions` only skips auto-scaling.
11. Section 9: compound-token source tag; `C_NamePlateManager` namespace; 12.0 "quote" replaced by a paraphrase.
12. Section 10 chat row: which states trigger chat lockdown marked unverified.
13. Section 11: mask API names.
14. Open questions: the `secureframe` list item is answered; `SetAttribute` in combat stays open.

No verdict in the summary, section 10 or section 11 changed: every correction either tightened a citation or affected detail below the verdict level. The LibEditMode licence correction widens the options for recommendation 6 (a renamed in-house integration derived from it would be licence-compatible) but does not change the recommendation.

### What remains unverified

- Everything already tagged **[unverified]** in the body: whether bag item buttons and chat frames report `IsProtected()` true on Forever; which units get forbidden nameplates; the engine mechanism behind DaylightUI's "attempt to call a nil value" after a `SetPoint` hook; `taintLog` levels and output on Forever; whether post-hooking `StaticPopup_SetUpPosition` is taint-safe.
- "On Midnight-era clients `GameTooltip:Set*` are secure delegates" (section 10, tooltips row): no source found in this pass.
- The BlizzMove WoWAce comment threads about misattributed `ADDON_ACTION_FORBIDDEN` reports were not re-read.
- The rationale wording for combat blocks (section 1.2) remains the long-standing community explanation, not a Blizzard quote.
- Whether `SetAttribute` on a protected frame is refused in combat on Forever (wiki says yes; Forever's widget docs carry no `IsProtectedFunction` flag for it).
- Whether the `UIParentPanelManager.*` `EventRegistry` callbacks fire in every case where the panel manager re-lays out (they fire from the global `ShowUIPanel`/`HideUIPanel`, not from the delegate's internal re-layouts).
- The DaylightUI API docs are pinned at build 70205; the live client is 71427. The Blizzard source checked here is 71427, so source-based claims are current, but API-doc flags could differ slightly.
