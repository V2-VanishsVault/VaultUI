---
name: in-game-smoke-test
description: "Write a short in-game test checklist for the owner after a change to VaultUI, VaultComponentsLib, Lightning Bug or VaultUI Media, from the template in docs/agents/in-game-smoke.md, then read the results back from Lightning Bug's SavedVariables, Logs/FrameXML.log and Logs/taint.log after the owner's /reload, without ever printing the WoW account folder name. Use when a change affects how something looks, combat or taint behaviour, secret values, secure frames, load order or SavedVariables, before a module is enabled by default, and when the owner says an in-game session is done."
---

# In-game smoke test

Agents cannot start the game. Some things only the game shows: rendering, taint, combat lockdown, real secret values, load order. So the owner runs a short session, and you write the checklist and read the results (ADR-0017). The full guide for the owner is [docs/agents/in-game-smoke.md](../../../docs/agents/in-game-smoke.md).

## Part A: write the checklist

1. Read `docs/agents/in-game-smoke.md` and copy its checklist template.

2. Write 5 to 15 numbered steps for this change. Each step has the exact action or slash command and the result to expect. Include:
   - `/reload` first, and a check that the Lightning Bug button is not glowing.
   - The feature itself, every state that changed.
   - A combat pass (a target dummy is enough) when the change touches protected frames, secure templates, layout, or combat data.
   - A pass inside an instance when secret values are involved.
   - A final `/reload` to prove settings persist and to write SavedVariables.

3. Start with the setup commands for the owner, written for the fish shell, for example:

   ```fish
   bun run dev:link --addons "/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns"
   ```

   Name the branch and commit the game will load (`git rev-parse --short HEAD`).

4. Add the checklist to the "Checklists" section of `docs/agents/in-game-smoke.md` when it belongs to a module or feature that will be re-tested; otherwise give it in chat.

## Part B: read the results

The game folder is `/Volumes/FTL/Gaming/World of Warcraft/_forever_`. The SavedVariables live under `WTF/Account/<account folder>/SavedVariables/`.

**Privacy rule: the account folder name, realm names and character names must never appear in a command you type, in output you print, in a file you write, or in a commit.** Reach the file through a shell glob, so the name is never typed, and print only the contents:

```sh
WOW="/Volumes/FTL/Gaming/World of Warcraft/_forever_"
test -d "$WOW" || echo "The game drive is not mounted."
for f in "$WOW"/WTF/Account/*/SavedVariables/'!LightningBug.lua'; do
  [ -f "$f" ] && cat "$f"
done 2>/dev/null
```

Do not use the Read tool on a path under `WTF/Account/`: the path would show in the transcript. If the output itself contains an account, realm or character name, leave it out of your summary.

Also read, when relevant (these paths hold no account name):

```sh
WOW="/Volumes/FTL/Gaming/World of Warcraft/_forever_"
grep -n -i -E 'VaultUI|VaultComponentsLib|LightningBug' "$WOW/Logs/FrameXML.log"
tail -n 200 "$WOW/Logs/taint.log" 2>/dev/null | grep -i -E 'VaultUI|VaultComponentsLib|LightningBug'
```

`FrameXML.log` records `.toc` and XML load problems. `taint.log` exists only if the owner turned on the `taintLog` console variable.

SavedVariables are written on `/reload` and logout. If the file is older than the session, ask the owner to `/reload`.

## Part C: summarise and record

- Group errors from `LightningBugDB` by AddOn and by problem, with counts and the first stack line mapped to a repository file (the `forever-debug` skill takes it from there).
- Compare with the owner's pass or fail per step.
- Record the outcome: a line in `docs/WORKLOG.md`, and for a module's checklist, its "Last passed" entry in `docs/agents/in-game-smoke.md`. Probe results that change what we know go in a research note; a result that changes a decision needs a superseding ADR.
