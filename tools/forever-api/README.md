# Forever API lookup

Answers "does this exist on WoW: Forever, what does it take and return, and when are its values secret?" from Blizzard's own API documentation, at one pinned client build (ADR-0018).

Blizzard ships machine-readable docs for the game's API as Lua files in `Interface/AddOns/Blizzard_APIDocumentationGenerated/`. The community repository [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source) mirrors the game's UI code for each client branch, and its `forever` branch matches the Forever client. This tool downloads one commit of that branch and builds a searchable index from the docs.

## Commands

Run them from the repository root.

| Command | Does |
| --- | --- |
| `bun run api:fetch` | Download the pinned commit into `.cache/wow-ui-source/` and build `.cache/forever-api/index.json`. Skips the download when the cache already matches the pin; `--force` downloads again |
| `bun run api <name>` | Look up a function, widget method, event, enum, table, predicate or system: `UnitHealth`, `C_Timer.After`, `issecretvalue`, `UNIT_AURA`, `Enum.EditModeSystem`, `SetGradient`, `FontString:SetText` |
| `bun run api <name> --kind <kind>` | Only one kind: `function`, `method`, `event`, `enum`, `table`, `predicate` or `system` |
| `bun run api <name> --json` | The raw index entries, for scripts and Claude Code hooks |
| `bun run api:grep <pattern>` | Search the whole cached `Interface/` tree (a regular expression; `-i` ignores case, `--max N` changes the 50-hit cap). Uses `rg` when it is installed |
| `bun run api diff <old.json> <new.json>` | What changed between two indexes: added, removed and changed entries, and which ones became secret |

Names match whole and ignoring case. When nothing matches whole, the lookup lists up to 20 names that contain the query.

A lookup prints the signature, the system and file it comes from, and every flag the docs set, secret and restriction flags first. Flags are printed exactly as the docs spell them. Where the docs define a flag themselves (their "predicates"), their explanation is shown; for the others we add a short reading in our own words. The docs have known oddities: `issecretvalue` is flagged as refusing secret arguments from AddOn code, which contradicts its purpose. In-game checks decide disputed cases.

The docs cover the game's C API only. Blizzard's Lua code (mixins, templates, Edit Mode, FrameXML functions such as `seterrorhandler`) is not in them: search for it with `bun run api:grep`. Not documented does not mean missing.

## The pin

[`pin.json`](pin.json) names the repository, branch, full commit SHA, client build and commit date. Today it is commit `28a0b34` on `forever`, build 1.60.1.71427, from 2026-12-14.

## Why the cache is never committed

`.cache/` is in `.gitignore`. The downloaded files are Blizzard's code, and the mirror repository has no license, so this public, MIT-licensed repository must not carry them (ADR-0018, ADR-0019). Read them locally to learn how the game works; write our own code.

## Bumping the pin after a game patch

1. Find the newest commit on the branch: `git ls-remote https://github.com/Gethe/wow-ui-source.git refs/heads/forever`. Its commit message names the build, for example "1.60.1 (71427)".
2. Put the full SHA, the build and the commit date into `pin.json`.
3. Run `bun run api:fetch`. It keeps the old index beside the new one as `index.<old commit>.json` and prints the `bun run api diff` command that compares them.
4. Read the diff, above all the "Newly secret" list, and check the code that uses those APIs.
5. Commit `pin.json` alone, as `chore(tools): bump the Blizzard UI source pin to <build>`.

## Files

| File | Job |
| --- | --- |
| `pin.json` | The pinned commit |
| `fetch.ts` | Downloads the commit's archive from GitHub, then builds the index |
| `extract.lua` | Runs the doc files under LuaJIT with a stand-in `APIDocumentation` and prints their tables as JSON, keeping every field |
| `cli.ts` | Lookup, grep and diff |
| `fixtures/` | Small hand-written doc files and source for the tests. None of it is Blizzard's |
