# Releasing

Each AddOn is versioned, tagged and released on its own ([ADR-0011](decisions/ADR-0011-monorepo-layout-and-per-addon-releases.md)): releasing VaultComponentsLib never changes VaultUI or Lightning Bug. Nobody picks version numbers or writes changelogs by hand. [release-please](https://github.com/googleapis/release-please) reads the Conventional Commits on `main` and does both.

| AddOn | Folder | Tags | Release zip |
| --- | --- | --- | --- |
| VaultComponentsLib | `addons/VaultComponentsLib` | `VaultComponentsLib/v0.1.0` | `VaultComponentsLib-0.1.0.zip` |
| VaultUI | `addons/VaultUI` | `VaultUI/v0.1.0` | `VaultUI-0.1.0.zip` |
| Lightning Bug | `addons/!LightningBug` | `LightningBug/v0.1.0` | `LightningBug-0.1.0.zip` |

Versions are `MAJOR.MINOR.PATCH`. Every release below 1.0.0 is a GitHub **pre-release**.

## The files

| File | Does |
| --- | --- |
| [release-please-config.json](../release-please-config.json) | One package per AddOn folder: its component (the tag prefix), the files whose version it bumps, the changelog sections |
| [.release-please-manifest.json](../.release-please-manifest.json) | The last released version of each AddOn. release-please updates it in every release pull request; never edit it by hand |
| [.github/workflows/release-please.yml](../.github/workflows/release-please.yml) | On every push to `main`: runs release-please, then publishes whatever it released |
| [.github/workflows/_publish.yml](../.github/workflows/_publish.yml) | Packages one AddOn at its tag and attaches the zip to the GitHub release. Also runs by hand to publish a tag again |

In each AddOn, release-please writes three things and nothing else does:

- the `## Version:` line of the `.toc`, between `# x-release-please-start-version` and `# x-release-please-end`;
- the `VERSION` line of its `Version.lua` (`-- x-release-please-version`);
- its `CHANGELOG.md`.

## How a release happens

1. **Changes land on `main`.** Pull requests are squash-merged, so each one is a single Conventional Commit on `main`, titled like `fix(lbug): keep the bug button in place after a reload`.
2. **release-please opens a release pull request** for every AddOn that has something to release, one per AddOn, titled `chore(release): release LightningBug 0.2.0`. It bumps the `.toc`, `Version.lua` and the manifest, and adds the new changelog section. Every later merge to `main` updates it.
3. **CI runs on it** like on any pull request ("Repository checks" and that AddOn's CI). This works only because release-please acts with a GitHub App token (see [One-time setup](#one-time-setup)).
4. **Review and squash-merge it** when you want to ship. You may edit the changelog in the pull request first.
5. **release-please tags the merge commit** (`LightningBug/v0.2.0`) and creates the GitHub release with that changelog section as its notes, marked as a pre-release below 1.0.0.
6. **`_publish.yml` attaches the zip.** It checks out the tag, checks that the `.toc` says the tag's version, packages the AddOn (`bun scripts/build.ts package`) and uploads `LightningBug-0.2.0.zip` to the release.

Steps 5 and 6 happen in the Release run that the merge starts, a minute or two after it. Merging several release pull requests one after the other is fine: Release runs never overlap, and each run tags every merged release pull request that is not tagged yet.

### Before you merge a release pull request

On the owner's machine, with the V2 gradient catalog present, run `bun run check`. CI runs without the catalog, so it skips the gradient tests that need the full packs: the parser over every pack gradient, the `MAX_PACK_ERROR` bound and the exact match with DisplayVault's picks ([ADR-0037](decisions/ADR-0037-keep-the-full-v2-gradient-packs-out-of-the-repository.md)). Confirm that those tests ran and were not skipped, and that `check:gradients` prints "also checked against the catalog".

### What makes a release

A commit counts for an AddOn when it changes a file in that AddOn's folder. Whether it releases anything depends on its type:

| Commit | Next version from 0.3.1 | In the changelog under |
| --- | --- | --- |
| `fix(vaultui): ...` | 0.3.2 | Bug Fixes |
| `perf(vaultui): ...` | 0.3.2 | Performance |
| `feat(vaultui): ...` | 0.4.0 (1.x: next minor) | Features |
| `feat(vaultui)!: ...` (breaking) | 0.4.0 below 1.0.0 (`bump-minor-pre-major`); next major from 1.0.0 | Features, plus a breaking-change note |
| `revert: ...` | 0.3.2 | Reverts |
| `docs`, `chore`, `ci`, `build`, `refactor`, `style`, `test` | nothing on their own | hidden |

A change outside every AddOn folder (`scripts/`, `.github/`, `tests/`, `docs/`) never releases anything, even when it changes what gets packaged. If such a change should ship, follow it with a `fix(<scope>): ...` commit that touches the AddOn.

Dependency updates (Dependabot's `build(deps)` and `ci` pull requests) change only the repository's tooling, never an AddOn folder, so they never appear in an AddOn's changelog or trigger a release.

### The first release

The manifest starts every AddOn at `0.0.0`, which release-please reads as "never released". An AddOn's first release is then **0.1.0** (`initial-version` in the config; without it release-please would start at 1.0.0), as soon as one `feat`, `fix` or `perf` commit touches its folder.

Each AddOn's `CHANGELOG.md` should be an empty file until then. On the first release, release-please writes its own `# Changelog` heading and the new entry, and moves any text already in the file below that entry with its `#` headings turned into `##` (read in its source, `src/updaters/changelog.ts`). A placeholder line would end up as a stray "Changelog" section at the bottom.

### Choosing a version yourself

To release a specific version, for example 1.0.0, add `"release-as": "1.0.0"` to that AddOn's package in `release-please-config.json` in a pull request. release-please then proposes exactly that version. Remove the line again in the next pull request after the release, or every later release pull request will propose 1.0.0 again.

## Publishing a tag again

If the upload failed, or a zip has to be rebuilt from the same tag, run `_publish.yml` by hand. It never makes a new version. In the browser: Actions › Publish an AddOn › Run workflow, and enter the tag. Or from a terminal:

```fish
gh workflow run _publish.yml --repo V2-VanishsVault/VaultUI -f tag=LightningBug/v0.2.0
gh run watch --repo V2-VanishsVault/VaultUI
```

It replaces the zip on the release (`--clobber`). A release whose code is wrong is never re-tagged: fix it on `main` and let release-please make the next patch release.

If the release-please run itself failed (for example, before the App was set up), re-run it from Actions › Release, or merge any next pull request: every run catches up on merged release pull requests that are not yet tagged.

## One-time setup

The owner does this once, before the first release. It needs an owner of the V2-VanishsVault organization.

### 1. A GitHub App for release-please

Pull requests and tags created with a workflow's own `GITHUB_TOKEN` never start other workflows (GitHub blocks that to prevent loops). A release pull request opened that way would never get its required checks and could not be merged. So release-please uses a token from a GitHub App owned by the organization.

1. Open <https://github.com/organizations/V2-VanishsVault/settings/apps/new>.
2. **GitHub App name:** something unique on GitHub, for example `VaultUI Release`. **Homepage URL:** `https://github.com/V2-VanishsVault/VaultUI`.
3. **Webhook:** untick **Active**.
4. **Repository permissions:**
   - **Contents:** Read and write (release branches, tags, releases)
   - **Pull requests:** Read and write (the release pull requests)
   - **Issues:** Read and write (release-please labels its pull requests `autorelease: pending` and `autorelease: tagged` and finds them by those labels; labels use the issues API)
   - **Metadata:** Read-only (GitHub adds it)
5. **Where can this GitHub App be installed?** Only on this account. Create it.
6. On the app's page, copy the **Client ID**. Under **Private keys**, generate a private key: a `.pem` file downloads.
7. **Install App** › V2-VanishsVault › **Only select repositories** › VaultUI.

`release-please.yml` asks for exactly these three write permissions when it mints its token. If the App lacks one, minting the token fails.

### 2. The variable and the secret

Store the Client ID as a repository **variable** and the private key as a repository **secret**:

```fish
gh variable set RELEASE_APP_CLIENT_ID --repo V2-VanishsVault/VaultUI --body "Iv23li..."
gh secret set RELEASE_APP_PRIVATE_KEY --repo V2-VanishsVault/VaultUI < ~/Downloads/vaultui-release.2026-12-17.private-key.pem
```

Use your Client ID and your `.pem` file's name. Then keep the `.pem` in your password manager, or delete it: a new key can be generated on the App's page at any time. Until both are set, every run of the Release workflow fails at its first step with a message saying so.

### 3. Repository settings

**Settings › General › Pull Requests:**

- Allow squash merging only (untick merge commits and rebase merging).
- Default commit message for squash merging: **Pull request title**. The title is the Conventional Commit release-please reads; mark breaking changes with `!` in the title.
- Tick **Automatically delete head branches**.

**Settings › Actions › General › Workflow permissions:** **Read repository contents and packages permissions**, and leave **Allow GitHub Actions to create and approve pull requests** unticked. Every workflow asks for the permissions it needs, and release-please uses the App token.

### 4. A branch ruleset for `main`

**Settings › Rules › Rulesets › New ruleset › New branch ruleset:**

- **Name:** `main`. **Enforcement status:** Active. **Target branches:** Include default branch. No bypass list.
- **Restrict deletions** and **Block force pushes**.
- **Require linear history.**
- **Require a pull request before merging**, with **Allowed merge methods:** Squash. **Required approvals:** 0 while you are the only maintainer, because GitHub does not let you approve your own pull request; CODEOWNERS still requests your review on everyone else's. Raise it to 1 with **Require review from Code Owners** once there is a second maintainer.
- **Require status checks to pass**, with these four checks:
  - `Repository checks`
  - `VaultComponentsLib CI`
  - `VaultUI CI`
  - `LightningBug CI`

If GitHub does not offer a name yet, push a branch and open a pull request first, so that each check has run once. Each AddOn's CI job always reports, and passes when the change did not reach that AddOn, so requiring all four never blocks an unrelated pull request.

### 5. Check the first run

The first release has two things nobody could test before the repository existed:

- **The `!` in `addons/!LightningBug`.** release-please assigns commits to packages by plain path prefix (read in its source, `src/util/commit-split.ts`), so the `!` should not matter, but it has not been run end to end. After the first push to `main`, open the Release run's log and check that release-please lists `addons/!LightningBug`, and that Lightning Bug's release pull request bumps `!LightningBug.toc` and `Version.lua`. If it fails, the fallback in [ADR-0003](decisions/ADR-0003-name-the-error-catcher-lightning-bug.md) applies: keep the repository folder as `addons/LightningBug` and install it as `!LightningBug`.
- **`luac5.1` on the runner.** Ubuntu 26.04 (`ubuntu-latest`) packages `lua5.1` with `/usr/bin/luac5.1`, and `lua-check` 1.2.0 and `luajit` too (checked on packages.ubuntu.com), but no workflow has run them yet. The first AddOn CI run shows it.

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| The Release run fails at "Check the release app is set up" | The variable or the secret is missing: [step 2](#2-the-variable-and-the-secret) |
| "Mint a GitHub App token" fails | The App is not installed on VaultUI, or lacks one of its three permissions: [step 1](#1-a-github-app-for-release-please) |
| A release pull request shows no checks | It was opened with `GITHUB_TOKEN`, not the App token. Check `release-please.yml` passes `steps.app.outputs.token` |
| "Repository checks" fails on a release pull request at rumdl | release-please writes two blank lines after each version heading, which rumdl's MD012 rejects. `.rumdl.toml` must ignore MD012 for `addons/*/CHANGELOG.md` |
| No release pull request appears | Only `docs`, `chore` and other hidden types reached the AddOn since its last release, or the change was outside its folder ([What makes a release](#what-makes-a-release)) |
| The release has no zip | `_publish.yml` failed: read its log, fix the cause, then [publish the tag again](#publishing-a-tag-again) |

## Store uploads

Not yet. Releases go to GitHub only until an AddOn reaches its store phase ([research 13, section 10.6](research/13-monorepo-and-release-tooling.md)). Then:

- The owner creates each store project by hand (CurseForge and Wago; WoWInterface if wanted) and puts its IDs in the `.toc` (`## X-Curse-Project-ID`, `## X-Wago-ID`, `## X-WoWI-ID`).
- The store tokens go in a GitHub Environment named `stores`, so only the publish job can read them; add required reviewers there for a manual click before each upload.
- `_publish.yml` gains a step after the GitHub upload, where a placeholder comment sits now: the BigWigs packager, pinned to a commit, run on a staged copy of the packaged AddOn, which uploads it as WoW: Forever (`## Interface: 16001`).

VaultComponentsLib must reach each store no later than VaultUI's first store release, because VaultUI depends on it ([ADR-0006](decisions/ADR-0006-ship-vaultcomponentslib-as-a-standalone-addon.md)).
