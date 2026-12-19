---
name: forever-review
description: "Review a change to this repo's WoW Forever AddOns before it is committed or merged, against docs/agents/review-checklist.md: Lua 5.1 syntax, globals, API existence on Forever, secret values, combat lockdown, taint and hooks, forbidden APIs, performance, tests, docs and ADRs, sources, and the Conventional Commit message. Use when asked to review code or a pull request, before a commit, or after finishing a feature."
---

# Review a change before it ships

Our own procedure, inspired by the "review before I ship" prompt in wowforeverguides.com's prompt library (<https://wowforeverguides.com/addons/ai-prompts>); nothing is copied from it (ADR-0009). The checklist itself is [docs/agents/review-checklist.md](../../../docs/agents/review-checklist.md).

## 1. Collect the change

- `git status`, then `git diff` and `git diff --staged`, or `git diff main...HEAD` for a branch.
- `bun run affected` says which AddOns the change touches.
- Read changed functions in full, not only the changed lines.

## 2. Run the mechanical checks first

```sh
bun run lint
bun run test:lua
```

Or `bun run check` for everything CI runs. Report failures as they are; do not re-run until they pass by luck.

## 3. Walk the checklist

Go through every section of `docs/agents/review-checklist.md` for the changed files. For each new game API, run `bun run api <name>` (the `wow-api-lookup` skill). For anything touching unit, aura, cooldown, cast or error data, follow the `secret-values-check` skill.

For an independent read that is not anchored on the author's thinking, delegate to the `lua-reviewer` and `taint-auditor` subagents with the list of changed files.

## 4. Report

Group findings:

- **Must fix:** breaks in game, breaks a rule in an ADR, or fails a check.
- **Should fix:** works, but is fragile, slow or hard to maintain.
- **Notes:** questions and small things.

Give each one `file:line`, what is wrong, why it matters in WoW terms, and the fix. End with:

- What only the game can confirm, as in-game steps (the `in-game-smoke-test` skill).
- Whether docs, the work log and ADRs were updated.
- Whether the commit message or pull request title is a valid Conventional Commit with the right scope.
