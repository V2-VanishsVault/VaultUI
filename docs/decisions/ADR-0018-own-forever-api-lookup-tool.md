# ADR-0018: Our own Forever API lookup tool, pinned to a Blizzard UI source commit

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent, within the owner's brief (reversible)
- **Related:** ADR-0004, ADR-0009, ADR-0010, [research 01](../research/01-wow-forever-platform.md), [research 14](../research/14-agentic-development-setup.md)

## Context

Agents (and the owner) need a fast, reliable answer to "does this function exist on Forever, what does it take and return, and are its values secret?". Guessing from retail knowledge is the most common source of wrong WoW code. DaylightUI's `tools/api.lua` proved the approach, but its data is pinned to build 70205 (stale; the live client is 71427) and DaylightUI's code may not be copied.

Blizzard's generated API documentation (`Blizzard_APIDocumentationGenerated`) is machine-readable Lua, mirrored per client branch by the community repository Gethe/wow-ui-source. The `forever` branch at commit `28a0b34` matches build 71427. The docs do not cover mixins, templates, Blizzard's own UI functions or Edit Mode, so a source search is also needed. It is Blizzard's code, and the mirror has no license, so it must not be committed.

## Decision

We will write `tools/forever-api/` in Bun TypeScript:

- `bun run api:fetch` downloads the pinned commit of Gethe/wow-ui-source (`forever` branch) into `.cache/wow-ui-source/` (gitignored). The pin lives in `tools/forever-api/pin.json` (commit, build, date).
- An extractor turns the API documentation files into a JSON index (functions, events, enums, tables, widget methods, and their secret and restriction flags).
- `bun run api <name>` looks up a function, event or widget method; `bun run api:grep <pattern>` searches the UI source for things the docs do not cover.
- A skill (`/wow-api-lookup`) tells agents to use it before relying on any API; a human-run skill (`/bump-blizzard-pin`) updates the pin after a patch and shows what changed.

## Consequences

- Every API claim in code review can be checked against the exact client build.
- The cache is needed locally (and fetched in CI when a check needs it); first use needs network access to GitHub.
- Some flags in the docs are known to be imperfect (research 14 found `issecretvalue`'s flags looking wrong), so in-game checks still decide disputed cases.

## Alternatives considered

- **Reuse DaylightUI's tool:** not ours to copy, and its data is stale.
- **An MCP server:** more moving parts; a CLI plus a skill covers every shell-capable agent.
- **Commit the docs:** Blizzard's code under no license; not allowed.
