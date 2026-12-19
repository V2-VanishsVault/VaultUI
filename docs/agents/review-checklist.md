# Review checklist

What every change to this repository is reviewed against, by people and by agents (the `forever-review` skill and the `lua-reviewer` and `taint-auditor` subagents). The rules behind each line are in the root `CLAUDE.md`, `.claude/rules/forever-lua.md` and the ADRs in [`../decisions/`](../decisions/). A box that does not apply to the change is simply skipped.

## 1. Lua 5.1

- [ ] No `goto` or `::label::`, no `//`, no `&`, `|`, `~`, `<<` or `>>`, no `1LL` or `1ULL`, no `_ENV`.
- [ ] No `require`, `dofile`, `loadfile`, `io` or `os`; files load in `.toc` order and share state through `ns`.
- [ ] `bun run lint:parse` passes (luacheck and LuaJIT miss some Lua 5.2+ syntax; this step does not).

## 2. Files and globals

- [ ] Each file opens with a short comment saying what it is, then `local addonName, ns = ...` (or `local _, ns = ...`).
- [ ] Every variable is `local`. luacheck reports no new globals.
- [ ] Globals are only the documented ones: `VaultUI`, SavedVariables tables named in a `.toc`, slash-command entries, `LibStub`. Any other needs an ADR and a `.luacheckrc` entry.
- [ ] SavedVariables are not touched at file scope, only from the AddOn's own `ADDON_LOADED` on.

## 3. The API exists on Forever

- [ ] Every new game API was checked with `bun run api <name>` (or `bun run api:grep`), not taken from memory, a retail wiki or Classic code.
- [ ] Modern APIs only: `C_AddOns.*`, `C_Timer.*`, the Settings API, the Menu API (`MenuUtil`), `C_Spell` and `C_Item`. No `UIDropDownMenu`, no `InterfaceOptions_AddCategory`, no old global versions.
- [ ] Client checks use `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` and live only in a `Client` module ([ADR-0004](../decisions/ADR-0004-target-wow-forever-only-with-a-client-seam.md)).
- [ ] `.toc` files: `## Interface: 16001`; `## Title`, `## Notes`, `## Author`, `## Category` and `## IconTexture` present; `## Version` untouched between the `x-release-please` markers; every listed file exists.

## 4. Secret values ([ADR-0016](../decisions/ADR-0016-combat-taint-and-secret-value-rules.md))

- [ ] No comparison, arithmetic, concatenation, length, indexing, table key or boolean test on a value a combat API may return as secret (health, power, auras, cooldowns, casts, unit identity, error text).
- [ ] No measuring of a part that may show a secret without an `IsAnchoringSecret` or `issecretvalue` check.
- [ ] Secrets reach only setters that accept them for that widget type (checked with `bun run api`).
- [ ] Secret handling goes through `VaultComponentsLib/Core/Secrets.lua` (Lightning Bug keeps its own checks).

## 5. Combat lockdown

- [ ] Layout, visibility and attribute changes on protected frames check `InCombatLockdown()` and go through the shared combat queue.
- [ ] Secure frames are created and configured out of combat only.
- [ ] No protected frame anchors to one of our non-protected frames.

## 6. Taint and hooks

- [ ] Blizzard code is only post-hooked (`hooksecurefunc`, `HookScript`); no Blizzard function or method replaced; no `SetScript` on frames we did not create.
- [ ] A post-hook on a frame's method has a `hook-reason:` comment naming the reason and the in-game check that passed.
- [ ] In VaultUI only the kernel hooks Blizzard code; VaultComponentsLib never does.
- [ ] No fields written onto Blizzard frames or into Blizzard tables (`UIPanelWindows`, `StaticPopupDialogs`, global font objects); our own weak-keyed tables instead.
- [ ] `IsForbidden()` is checked before touching any frame we do not own.
- [ ] Blizzard art hidden with `SetAlpha(0)`; whole frames parked out of combat only ([ADR-0005](../decisions/ADR-0005-replace-the-core-hud-with-vaultui-frames.md)).
- [ ] No `SetPoint` on Edit Mode systems and no `EditModeManagerFrame` registration ([ADR-0015](../decisions/ADR-0015-moving-frames-one-mover-per-kind-strategies.md)).

## 7. Forbidden APIs

- [ ] No `loadstring`, `RunScript`, `setfenv` or `getfenv`; `bun run lint:forbidden` passes ([ADR-0008](../decisions/ADR-0008-actions-are-functions-and-named-commands.md)).
- [ ] No `## AllowAddOnTableAccess`; no code strings in props, profiles or commands.
- [ ] No `CopyToClipboard`; no combat-log reading.

## 8. AddOn boundaries

- [ ] VaultUI exposes one global and registers modules through the same handles plugins get ([ADR-0012](../decisions/ADR-0012-plugin-architecture-kernel-handles-and-hook-points.md)).
- [ ] VaultComponentsLib changes start with the contract in `contracts/`; a breaking contract change has an ADR ([ADR-0013](../decisions/ADR-0013-design-system-tokens-recipes-and-contracts.md)).
- [ ] Lightning Bug's capture path uses no library and no VaultComponentsLib ([ADR-0014](../decisions/ADR-0014-lightning-bug-architecture.md)).
- [ ] One AddOn per change where possible; tooling changes in their own commits.

## 9. Performance

- [ ] No `OnUpdate` script per widget; events, `C_Timer`, AnimationGroups or the shared ticker instead.
- [ ] No table allocation in hot paths (hook dispatch, event handlers, the resolver); frames come from pools where many are made.
- [ ] Bursty events (`UNIT_AURA` and friends) are coalesced.

## 10. Player-facing text

- [ ] Every string a player sees goes through the AddOn's locale table.
- [ ] Wording is short and plain, and says what changes in play.

## 11. Tests

- [ ] Logic changes have headless specs in `tests/<AddOn>/`; `bun run test:lua` passes.
- [ ] Tooling changes have `bun test` tests; `bun run test` passes.
- [ ] What only the game can show has an in-game checklist ([in-game-smoke.md](in-game-smoke.md)).
- [ ] `bun run check` passes.

## 12. Docs and decisions

- [ ] Every decision made in the change has an ADR, listed in the index ([ADR-0001](../decisions/ADR-0001-record-architecture-decisions.md)).
- [ ] `docs/WORKLOG.md` has an entry ending with a `- Next:` line.
- [ ] `CLAUDE.md` maps, contracts, the glossary and the plan still match the code.

## 13. Sources ([ADR-0019](../decisions/ADR-0019-sources-policy-for-agents-and-contributors.md))

- [ ] Nothing copied from DaylightUI, EllesmereUI, ElvUI, BugGrabber, BugSack, Blizzard's UI source or wowforeverguides.com.
- [ ] Third-party code in `Libs/` keeps its license file and is listed where the repository tracks third-party code.

## 14. Commit

- [ ] The commit message (or squash-merge pull request title) is a Conventional Commit: `type(scope): subject`, subject lower-case, no period, at most 100 characters.
- [ ] The scope is one from `scripts/commit-scopes.ts`, and matches the AddOn or area changed.
- [ ] No `## Version` or `Version.lua` edits outside release-please pull requests.
