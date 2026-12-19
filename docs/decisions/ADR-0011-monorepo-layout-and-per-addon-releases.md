# ADR-0011: Monorepo layout and per-AddOn releases

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent, within the owner's brief (reversible)
- **Related:** ADR-0003, ADR-0006, ADR-0007, ADR-0017, [research 13](../research/13-monorepo-and-release-tooling.md), [research 03](../research/03-daylightui-study.md)

## Context

The brief asks for one public monorepo in which each AddOn is checked, versioned, tagged and released on its own: the library can ship without touching VaultUI or Lightning Bug. The owner's standard for every repository is Bun, husky hooks written in Bun TypeScript, lint-staged, rumdl, Biome and Conventional Commits, plus luacheck for Lua. DaylightVault, the owner's earlier monorepo, already has per-AddOn workflows and a Python `build.py`.

Research 13 compared three release setups. The BigWigs packager does not fit a monorepo as a build system (it uses the raw tag as the version, needs a `.toc` at its top folder, and builds changelogs from every tag in the repository). release-please in manifest mode handles per-package versions, changelogs and tags. A small build script of our own handles checking and zipping.

A note on terms: Lua AddOns are not compiled. "Building" an AddOn means **packaging** it (copy files, add the license, zip). "Deploying" means **releasing** (a GitHub release) and **publishing** (uploading to CurseForge, Wago and WoWInterface).

## Decision

**Layout:**

```text
addons/
  VaultComponentsLib/   standalone library AddOn (ADR-0006)
  VaultUI/              the UI suite
  !LightningBug/        the error catcher (ADR-0003)
tests/                  busted specs and WoW stubs, one folder per AddOn
types/                  local LuaLS annotations for Forever gaps
scripts/                Bun TypeScript: build, affected, dev-link, hooks, commit scopes, wfg-sync
tools/forever-api/      Forever API lookup (ADR-0018)
tools/VaultLab/         dev-only probe and drawing lab AddOn, never released (ADR-0017)
store/<AddOn>/          store descriptions and images (later)
docs/                   research, decisions, plan, glossary, agent docs
```

**Versions and tags:** release-please in manifest mode, `release-type: simple`, `tag-separator: "/"`, one release PR per AddOn, `bump-minor-pre-major: true`, pre-releases below 1.0.0. Tags look like `VaultComponentsLib/v0.1.0`, `VaultUI/v0.1.0`, `LightningBug/v0.1.0`. The `.toc` `## Version:` line and each AddOn's `Version.lua` are written only by release-please (`x-release-please-version` markers).

**Packaging:** `bun run build <AddOn>` (a Bun TypeScript port of DaylightVault's `build.py`) checks the `.toc` (fields, version format, listed files exist, version matches `Version.lua`), copies the AddOn with the root `LICENSE`, leaves out development files, and writes `dist/<AddOn>-<version>.zip`.

**Workflows:**

| File | Does |
| --- | --- |
| `repo.yml` | Biome, rumdl, `bun test`, PR title check, StyLua, luacheck, Lua 5.1 parse, forbidden-API check, every `.toc` check, and asserts every `addons/*` folder has a workflow and a release-please entry |
| `vault-components-lib.yml`, `vaultui.yml`, `lightning-bug.yml` | Detect whether the AddOn changed; if so call `_check.yml`; an always-reporting job is the required check |
| `_check.yml` | Reusable: check, lint, parse, unit tests and package one AddOn; upload the zip as an artifact |
| `release-please.yml` | On push to `main`: run release-please; for each released AddOn call `_publish.yml` |
| `_publish.yml` | Reusable: package the tagged AddOn and attach the zip to its GitHub release; store uploads come later through the BigWigs packager run on a staged copy (phase 2) |

**Git rules:** squash merges only; the PR title is a Conventional Commit and becomes the commit subject. Scopes: `components`, `vaultui`, `lbug`, plus `repo`, `ci`, `tools`, `docs`, `deps`, `release`, `agents`. Husky hooks in Bun TypeScript: pre-commit (block secrets, rumdl fix, lint-staged), commit-msg (Conventional Commits with these scopes), pre-push (no pushes to `main`, run the checks).

## Consequences

- Each AddOn has its own version, changelog, tag and release; a library release never changes VaultUI by itself.
- **Owner action:** release-please's pull requests only trigger CI when made with a GitHub App token or a fine-grained PAT, not the default `GITHUB_TOKEN`. Create a GitHub App in the V2-VanishsVault organization (recommended) and store its id and key as `RELEASE_APP_CLIENT_ID` and `RELEASE_APP_PRIVATE_KEY`.
- **To verify** before the first release: release-please with `!` in a package path; `luac5.1` availability on `ubuntu-latest`.
- Because the library is standalone, research 13's "embed a pinned library tag" machinery is not needed now. Third-party code an AddOn needs (for example LibStub, public domain) is committed inside that AddOn's own `Libs/` folder together with its license file, so no build or link step is needed to play from the repository. `docs/THIRD-PARTY.md` lists every such piece, its license and whether it ships in a zip.
- When VaultUI first goes to the stores, VaultComponentsLib must go with it (ADR-0006).

## Alternatives considered

- **BigWigs packager as the build system:** fights its one-AddOn-per-repository model.
- **DaylightVault-style custom release (no release-please):** hand-written versions and changelogs, and store upload code we would have to maintain.
- **Keeping `build.py` in Python:** works, but the owner's standard is Bun TypeScript for tooling.
