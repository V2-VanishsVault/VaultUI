## Summary

<!-- What was wrong, or what this adds, in one or two sentences. Link the issue: "Fixes #12". -->

**AddOn:** <!-- VaultComponentsLib / VaultUI / Lightning Bug / repository, tooling or docs -->

## How I checked it

<!-- The commands you ran, and what you did in game (class, group size, in or out of combat) if it matters. -->

## Checklist

"Not applicable" is a fine answer: tick it and say so.

- [ ] One fix or feature, in one AddOn (CONTRIBUTING.md)
- [ ] The title is a Conventional Commit with our scope, for example `fix(lbug): keep the bug button in place after a reload`; breaking changes add `!` (`feat(components)!: ...`)
- [ ] `bun run check` passes
- [ ] New logic has tests under `tests/<AddOn>/`
- [ ] In-game checklist run (`docs/agents/in-game-smoke.md`) if it touches the game, with no Lua errors in Lightning Bug
- [ ] ADR written in `docs/decisions/` if a decision was made
- [ ] No hand edits to `## Version:`, `Version.lua` or `CHANGELOG.md` (release-please writes them)
- [ ] Nothing copied from a source ADR-0019 rules out
- [ ] My contribution is licensed under the MIT License (`LICENSE`), like the rest of the repository except the V2 palette files, which I did not edit by hand (ADR-0024)
