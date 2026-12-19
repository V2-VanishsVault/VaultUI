---
name: bump-blizzard-pin
description: "Human-run: move the Forever API lookup to a newer commit of Blizzard's UI source after a game patch. Updates tools/forever-api/pin.json, re-fetches the cache, diffs the API docs between the old and new commits, and reports what changed for our code."
disable-model-invocation: true
argument-hint: "[commit, or empty for the forever branch head]"
---

# Bump the Blizzard UI source pin

Requested pin: **$ARGUMENTS** (empty means the head of the `forever` branch).

The lookup tool answers API questions from one pinned commit of Gethe/wow-ui-source, branch `forever`, which mirrors Blizzard's UI code for each client build (ADR-0018). After a Forever patch the pin goes stale. Only the owner starts this skill, by typing `/bump-blizzard-pin`.

## 1. Prepare

- Work on a branch, never on `main`. If the owner has not made one, suggest `chore/bump-blizzard-pin` and wait for a yes before creating it.
- Read the current pin: `cat tools/forever-api/pin.json`. Note its `commit` and `build`.

## 2. Find the new commit

```sh
gh api repos/Gethe/wow-ui-source/commits/forever --jq '.sha, .commit.message, .commit.committer.date'
```

The commit message names the client version and build, for example `1.60.1 (71427)`. If `gh` cannot reach GitHub from the sandbox, ask the owner to run the command in their terminal and paste the result.

Compare with the build the owner's client runs, if they can tell you (the game's login screen shows it). Pin the commit that matches the live client, not a test build (`forever_ptr` is the test branch).

## 3. Diff the API docs before switching

GitHub's compare view lists what changed between the two commits without downloading either:

```sh
gh api 'repos/Gethe/wow-ui-source/compare/OLD...NEW' --jq '.files[] | select(.filename | contains("Blizzard_APIDocumentationGenerated")) | .status + " " + .filename'
```

Replace `OLD` and `NEW` with the two commits. For each changed documentation file, read the patch (`.files[].patch` in the same call, filtered to that file) and list:

- functions, events and widget methods added or removed;
- changed arguments or returns;
- newly secret or no-longer-secret values, and changed `SecretArguments`;
- new `IsProtectedFunction` or `HasRestrictions` flags.

Also check `version.txt` in the new commit. If the client version changed (for example from 1.60.1 to 1.60.2), the Interface number changes too (`16001` to `16002`), and every AddOn needs a one-line `## Interface` update and release (ADR-0004). That is a separate change.

## 4. Switch the pin

- Edit `tools/forever-api/pin.json`: set `commit`, `build` and `date`; keep the other fields as they are.
- Re-fetch: `bun run api:fetch`. If the sandbox blocks the download, ask the owner to run it.
- Spot-check a few names we use: `bun run api UnitHealth`, plus any name from step 3.

## 5. Check our code

- For every removed or changed API, search our code: `git grep -n '<name>' addons tests tools`.
- Run `bun run check`.

## 6. Report and stop

Write a short summary for the owner: old and new pin, what changed in the API, which of our files are affected, and what needs an in-game check. Add a work log entry. Record an ADR only if a decision changes.

Do not commit until the owner asks. The suggested message is `chore(tools): bump the Blizzard source pin to build <build>`.
