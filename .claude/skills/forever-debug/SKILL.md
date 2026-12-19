---
name: forever-debug
description: "Triage a Lua error or blocked action in WoW Forever from Lightning Bug output, BugSack text, chat output or Logs/FrameXML.log: read the message and stack, map each stack line to a file in this repo, check every API involved with the Forever API lookup, then propose a fix or an in-game probe. Use when the owner pastes an error or stack trace, reports an ADDON_ACTION_BLOCKED or ADDON_ACTION_FORBIDDEN message or an 'Interface action failed because of an AddOn' line, or when Lightning Bug's saved errors need explaining."
---

# Debug a WoW: Forever error

Our own procedure, inspired by the "debug a Forever error" prompt in wowforeverguides.com's prompt library (<https://wowforeverguides.com/addons/ai-prompts>); nothing is copied from it (ADR-0009).

## 1. Get the whole error

You need the message, the full stack, the count and when it happened. Locals help when they were captured. If the owner has not pasted it, read it from Lightning Bug's SavedVariables after a `/reload`, following Part B of the `in-game-smoke-test` skill. Never print the account folder name.

## 2. Say what kind of problem it is

| Kind | How it looks | What it means |
| --- | --- | --- |
| Lua error | A message plus a stack | Our code, another AddOn or Blizzard code raised an error |
| Secret-value error | A message about a secret value, often only in combat or in an instance | Code compared, computed with, concatenated or indexed a secret value (ADR-0016) |
| Blocked action | `ADDON_ACTION_BLOCKED`, or "Interface action failed because of an AddOn" | A tainted code path called a protected function, usually on a protected frame in combat. It is an event, not a Lua error, so `pcall` never sees it |
| Forbidden action | `ADDON_ACTION_FORBIDDEN`, with a popup offering to disable the AddOn | An AddOn called something AddOns may never call |
| Load error | A line in `Logs/FrameXML.log` | A `.toc` lists a missing file, XML does not parse, or Lua 5.2+ syntax stopped a file from loading |

## 3. Read the stack

- The first line is where the error was raised; the lines below are the callers.
- A line under `Interface/AddOns/<Folder>/` maps to `addons/<Folder>/` in this repository (`!LightningBug` keeps its `!`). The game loads whatever branch was dev-linked: check `git log -1` with the owner if line numbers do not match.
- A line under `Interface/AddOns/Blizzard_*` is Blizzard code. Find it with `bun run api:grep`, then look for what our code passed in, or what it tainted.
- An error raised entirely inside another AddOn is that AddOn's bug. Name it, explain it, and do not try to patch it from our code.

## 4. Check the APIs involved

Run `bun run api <name>` for every game function and widget method on the failing path (the `wow-api-lookup` skill). Common causes on Forever:

- A Classic-era or removed global (`GetSpellInfo`, `GetItemInfo`, old options functions) is `nil`.
- A retail system that is documented but does not load on Forever.
- A secret value used in logic, or passed to a setter that refuses secrets for that widget type.
- A protected frame changed in combat without the combat queue.
- Taint from writing a field onto a Blizzard frame or table, or replacing a Blizzard function.
- SavedVariables read at file scope, before `ADDON_LOADED`.
- `C_AddOns.GetAddOnMetadata` called for an AddOn that does not exist.

## 5. Fix and confirm

- Fix the cause, not the symptom. Turning a feature off is not a fix.
- If the bug is in logic, add a headless spec that fails before the fix (`luajit tests/run.lua <AddOn>`).
- Run `bun run check`.
- Give the owner the in-game steps that reproduced it, to confirm it is gone.
- If you could not find the cause, say what you ruled out and propose a probe: a small, safe step the owner runs in game that settles the question.
