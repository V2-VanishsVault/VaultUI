# Contributing to VaultUI

This repository holds three World of Warcraft: Forever AddOns: **VaultComponentsLib** (the component library), **VaultUI** (the UI suite) and **Lightning Bug** (the error catcher). Each is checked, versioned and released on its own ([ADR-0011](docs/decisions/ADR-0011-monorepo-layout-and-per-addon-releases.md)).

Every change reaches `main` through a pull request. This page is what a pull request has to meet. Review comes back on these points first.

## Before you start

- **Ask first for big things.** Open an issue with the Idea form before a new feature, so we agree it fits before you build it. Bug fixes are welcome any time.
- **One AddOn, one thing.** A pull request is one fix or one feature, in one AddOn, with the smallest diff that does it. Tooling and docs changes are their own pull requests.
- **Read the decisions.** [docs/decisions/](docs/decisions/README.md) records why things are the way they are. Don't re-argue an accepted decision in a pull request: propose a new ADR instead (see [Decisions](#decisions-adrs)).
- **WoW: Forever only.** Interface `16001`, Lua 5.1, the modern client with secret values and combat lockdown. Code written for the old Classic clients usually doesn't apply. The rules for safe code are in [ADR-0016](docs/decisions/ADR-0016-combat-taint-and-secret-value-rules.md) and, in short, [.claude/rules/forever-lua.md](.claude/rules/forever-lua.md).

## Setting up

You need:

| Tool | What for |
| --- | --- |
| Bun, the version in `package.json` (`packageManager`) | The tooling, the Git hooks and the unit tests |
| LuaJIT | The headless Lua tests |
| Lua 5.1 (`luac5.1`, or a `luac` that prints `Lua 5.1`) | The syntax gate: the game runs Lua 5.1, and LuaJIT accepts newer syntax the game rejects |
| luacheck | The Lua linter |
| `zip` | Packaging an AddOn |

On Ubuntu or Debian: `sudo apt-get install lua5.1 luajit lua-check zip`. On macOS, install LuaJIT, Lua 5.1 and luacheck from your package manager, then check that `luac5.1 -v` (or `luac -v`) prints `Lua 5.1`.

Then, from a clone of the repository:

```fish
bun install
```

That installs Biome, rumdl, StyLua, husky and lint-staged, and turns on the Git hooks. The AddOns themselves are Lua and need none of it.

### The Git hooks

| Hook | Does |
| --- | --- |
| pre-commit | Refuses staged secrets (`.env` files, keys). Fixes staged Markdown with rumdl and re-stages it. Runs Biome (fixing and re-staging) on staged JS, TS, JSON and CSS, and StyLua then luacheck on staged Lua. Fails on anything it can't fix. |
| commit-msg | Checks the message is a Conventional Commit with our scopes (below). |
| pre-push | Refuses pushes to `main`, then runs `bun run check`, which is what CI runs: lint, unit tests, Lua tests, the AddOn checks, the palette check and the repository checks. |

Don't skip them (`--no-verify`): CI runs the same checks and the branch rules require them.

## Playing from the repository

`bun run dev:link` links every AddOn in `addons/` (and the dev-only VaultLab from `tools/`) into the game's AddOns folder, so `/reload` in game runs what is on disk. Whatever branch is checked out is what the game loads.

```fish
set -x WOW_ADDONS "/path/to/World of Warcraft/_forever_/Interface/AddOns"
bun run dev:link
bun run dev:unlink
```

Or pass the folder each time: `bun run dev:link --addons "/path/to/AddOns"`. A real folder with the same name as an AddOn is never touched: move it out of AddOns first. The `set -x` line is for the fish shell; in bash or zsh, use `export WOW_ADDONS=...`.

## Commits and pull requests

### Commit format

[Conventional Commits](https://www.conventionalcommits.org): `type(scope): subject`.

- **Types:** `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`, `revert`.
- **Scopes:** one per AddOn, `components` (VaultComponentsLib), `vaultui`, `lbug` (Lightning Bug), then the shared parts: `repo`, `ci`, `tools`, `docs`, `deps`, `release`, `agents`, `store`, `lab`. The list lives in `scripts/commit-scopes.ts`.
- **Subject:** one plain sentence, lower-case first word, no period, at most 100 characters, saying what changes for the player: `fix(lbug): keep the bug button in place after a reload`, `feat(components): add the Switch component`.
- **Breaking changes** add `!` before the colon: `feat(components)!: rename the Button size prop to scale`.

The type matters beyond style: release-please reads it. `feat`, `fix` and `perf` commits that touch an AddOn's folder are what make that AddOn's next release ([docs/RELEASING.md](docs/RELEASING.md)). `docs`, `chore`, `ci`, `build`, `refactor`, `style` and `test` commits never release anything on their own.

### From branch to `main`

1. Branch off `main`: `git switch -c fix/lbug-button-position`.
2. Commit as you go; the commit-msg hook checks each message.
3. Push the branch. The pre-push hook runs the checks first.
4. Open a pull request. Its **title** is a Conventional Commit (CI checks it), because pull requests are **squash-merged**: the title becomes the one commit on `main`. Fill in the template honestly; "not applicable" is a fine answer.
5. CI runs "Repository checks" and the CI of every AddOn the change reaches. All of them must pass.
6. A code owner (`.github/CODEOWNERS`) reviews and squash-merges.

Don't change an AddOn's `## Version:` line, its `Version.lua` or its `CHANGELOG.md`: release-please writes them when the AddOn is released.

## Checks

CI runs these, and so does the pre-push hook. Run them yourself before you push:

| Command | Does |
| --- | --- |
| `bun run check` | Everything below |
| `bun run lint` | Biome, rumdl, luacheck, StyLua, the Lua 5.1 parse and the forbidden-API scan (no `loadstring`, `RunScript` or `setfenv`) |
| `bun run lint:fix`, `bun run format` | Fix what the linters can fix |
| `bun run test` | Bun unit tests for `scripts/` and `tools/` |
| `bun run test:lua` | Every AddOn's headless Lua tests |
| `luajit tests/run.lua tests/VaultUI` | One AddOn's Lua tests (`tests/VaultComponentsLib`, `tests/VaultUI`, `tests/LightningBug`) |
| `bun run check:addons` | Every `.toc`: fields, Interface, version, the files it lists |
| `bun run check:palette` | `Palettes/V2/Palette.lua` and its license copy match `tools/v2-palette` ([ADR-0023](docs/decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md)) |
| `bun run check:gradients` | The generated V2 gradient Lua matches `tools/v2-gradients/sampler.json` and `picks.json`, and that folder holds only its allowed files; no catalog needed ([ADR-0037](docs/decisions/ADR-0037-keep-the-full-v2-gradient-packs-out-of-the-repository.md)) |
| `bun run check:repo` | Every AddOn is in `scripts/addons.ts`, has its workflow, its release-please entry and its tests folder |
| `bun run build VaultUI` | Package one AddOn into `dist/` |

### Gradients without the catalog

The full V2 gradient packs live in the owner's private catalog, not in this repository ([ADR-0037](docs/decisions/ADR-0037-keep-the-full-v2-gradient-packs-out-of-the-repository.md)). Without it:

- Rebuild the gradient Lua with `bun run gradients:build --offline`. Plain `gradients:build` needs the catalog and stops with an error.
- `bun run test` shows the catalog-only gradient tests as skipped. That is expected; CI skips them too.
- You can't add, drop or re-pick gradients, because changing `picks.json` needs the catalog. Ask the owner.

See [tools/v2-gradients/README.md](tools/v2-gradients/README.md) for the whole workflow.

The Lua tests run outside the game against small stubs of the WoW API ([ADR-0017](docs/decisions/ADR-0017-testing-and-verification-strategy.md)). They cover logic, not drawing, taint or combat. Anything that touches the game also needs the in-game checklist in [docs/agents/in-game-smoke.md](docs/agents/in-game-smoke.md): `/reload`, use the feature in and out of combat, and no Lua errors in Lightning Bug.

### What CI runs

| Workflow | Check name | Runs |
| --- | --- | --- |
| `repo.yml` | Repository checks | Biome, rumdl, the unit tests, the pull request title, StyLua, luacheck and the Lua 5.1 parse on `tests/`, every `.toc`, the generated V2 palette (`check:palette`), the generated V2 gradients (`check:gradients`), and `check:repo` |
| `vault-components-lib.yml`, `vaultui.yml`, `lightning-bug.yml` | VaultComponentsLib CI, VaultUI CI, LightningBug CI | When the change reaches that AddOn (its folder, its tests, its workflow, a shared file, or one of its `extraPaths` in `scripts/addons.ts`, such as the library its specs load: [ADR-0026](docs/decisions/ADR-0026-addon-ci-also-runs-when-code-its-specs-load-changes.md)): its `.toc`, luacheck, StyLua, the Lua 5.1 parse, the forbidden-API scan, its Lua tests and its package. The packaged zip is attached to the run. |

Adding an AddOn means a folder in `addons/`, an entry in `scripts/addons.ts`, a workflow like the three above, a release-please entry and a `tests/<Name>` folder. `bun run check:repo` lists whatever is missing.

## Decisions (ADRs)

Every decision about the project is an Architecture Decision Record in [docs/decisions/](docs/decisions/README.md) ([ADR-0001](docs/decisions/ADR-0001-record-architecture-decisions.md)). If your change makes one (a new dependency, a new pattern, a change to how an AddOn is built or released), write it in the same pull request:

1. Copy [TEMPLATE.md](docs/decisions/TEMPLATE.md) to `ADR-NNNN-short-title.md`, where `NNNN` is the highest number in the index plus one.
2. Fill in the context, the decision, its consequences and the alternatives you considered.
3. Add it to the index in [docs/decisions/README.md](docs/decisions/README.md).

Accepted ADRs are never edited except for typos and links. To change one, write a new ADR that supersedes it.

## Sources

What you may read and reuse is set by [ADR-0019](docs/decisions/ADR-0019-sources-policy-for-agents-and-contributors.md) and [ADR-0021](docs/decisions/ADR-0021-build-our-own-unless-noted.md). In short: read other AddOns to learn how they work, then write your own code. Never copy code, art or text from DaylightUI, EllesmereUI, BugGrabber, BugSack or Blizzard's UI source. Don't use ElvUI's repository at all. We build our own solution for everything players run. A third-party library comes in only when an ADR approves it as an exception; it then sits unmodified, with its license file beside it, and gets a row in [docs/THIRD-PARTY.md](docs/THIRD-PARTY.md). Today the only exception is LibStub.

## License

The repository and every AddOn released from it are under the [MIT License](LICENSE), except the V2 Color Palette's files: `tools/v2-palette/` and `addons/VaultComponentsLib/Palettes/V2/` keep the V2 Color Palette's own license (`LICENSE.md` in each folder; [ADR-0024](docs/decisions/ADR-0024-v2-palette-data-keeps-its-own-license.md)). By opening a pull request you agree that your contribution is licensed under MIT.

Don't edit the V2 palette files by hand. They are refreshed from V2 with `bun run palette:sync`, and `Palette.lua` is generated with `bun run palette:build`.

## Bug reports and ideas

Use the issue forms: **Bug report** (which AddOn, its version, the game client build, the steps, and the error text from Lightning Bug) or **Idea**.
