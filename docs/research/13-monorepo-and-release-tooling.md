# Monorepo, release and CI tooling for three WoW: Forever addons

Research note 13 for VaultUI. Written 2026-12-17. Status: complete (first pass); items to verify are listed under "Open questions".

How to read the evidence tags:

- **verified (local)**: checked on this machine (the DaylightVault checkout, installed addons, tools run here).
- **verified (source)**: read in the tool's own source code at the URL or commit named.
- **verified (API)**: read from a service's public API response on 2026-12-17.
- **official**: the tool's or service's own documentation, with URL.
- **community**: a third-party site, repository or addon, with URL or path.
- **unverified**: from memory or inference; treat as a hypothesis to test.

No third-party code is reproduced here. Short code blocks are written for this note to illustrate a point.

## Summary

- **Recommended setup (a hybrid):** release-please in manifest mode handles versions, changelogs, per-AddOn tags (`VaultUI/v1.2.0`) and GitHub releases. A Bun TypeScript port of DaylightVault's `build.py` checks and packages each AddOn and embeds a pinned, released library version. The BigWigs packager runs only as the store uploader on a staged copy. Per-AddOn workflows call shared `_check.yml` and `_publish.yml` workflows, and each ends in an always-reporting CI job.
- **WoW: Forever is a supported flavour on CurseForge, Wago and WoWInterface** (game version `1.60.1`, verified on each site's public data or pages). The packager has supported Forever for CurseForge and Wago since v2.6.0. WoWInterface Forever uploads are only on its unreleased `master` branch. BigWigs_Forever publishes this way today.
- **The packager does not fit a monorepo as the build system.** It uses the raw Git tag as the version, needs `.git` and a `.toc` at its top folder, and builds changelogs from every tag in the repository. Its maintainers have left the monorepo issue open since 2024. Use it only as the uploader.
- **Hard requirement: a GitHub App token (or PAT) for release-please.** PRs and tags made with the default `GITHUB_TOKEN` never start other workflows, so release PRs could not pass required checks.
- **Library embedding:** each consumer's `.toc` pins a released library version, and the build embeds that tag. Bumping the pin is a normal `fix(vaultui): ...` PR, so a library release never changes VaultUI on its own. The library's LibStub minor is computed from its release-please-managed `VERSION` string.
- **CI quality gates:** luacheck, LuaLS `--check` with Ketho's annotations (written before Forever existed, so expect gaps), StyLua (`syntax = "Lua51"`), busted plus own WoW stubs, and a parse with real Lua 5.1. A LuaJIT parse and luacheck both accepted `goto` and `1LL` (verified here); WoW's Lua 5.1 rejects them per the 5.1 grammar (not tested in game) (corrected in verification: the scope of "verified here").

## 1. The problem in one paragraph

VaultUI's repository holds three AddOns: **VaultComponentsLib** (a library), **VaultUI** (the suite, which embeds the library) and the **error catcher** (name to be chosen; it may also embed the library). Each needs its own version line, its own changelog, its own Git tag, its own zip and its own store pages, and releasing one must not touch the others (BRIEF.md). In JavaScript terms this is a **multi-package monorepo with independent versioning**, like a pnpm or Bun workspace where each package is published on its own. The difference is the "registry": WoW AddOns are zip files uploaded to CurseForge, Wago Addons, WoWInterface and GitHub Releases, and the version a player sees is the `## Version:` line in the AddOn's `.toc` file (the AddOn's "package.json").

## 2. BigWigsMods/packager (`release.sh`)

The packager is the de facto standard tool for building and uploading WoW AddOns. It is one Bash script, `release.sh`, also published as a GitHub Action (`BigWigsMods/packager@v2`). (official: [README](https://github.com/BigWigsMods/packager); verified (source): `release.sh` and `action.yml` on `master`, commit `8b152ed271`, 2026-11-30)

### What it does

1. Copies the checkout into `.release/<package>/`, applying keyword substitutions as it copies `.lua`, `.toc`, `.xml`, `.md` and `.txt` files.
2. Fetches **externals** (libraries from Git, SVN, Mercurial or a zip URL) into the package.
3. Applies `move-folders`, zips the result as `<package>-<version>.zip`.
4. Uploads the zip to CurseForge, Wago Addons, WoWInterface and/or GitHub Releases, depending on which tokens and project IDs are present.

(official: README "release.sh"; verified (source))

### How it finds the version: the Git tag, verbatim

The packager treats **the Git tag on `HEAD` as the version**. On a tagged commit the version is the tag name; otherwise it is `git describe --tags` output such as `v1.2.0-3-gabc1234`, and the build is marked **alpha**. A tag containing `alpha` or `beta` marks that release type on CurseForge; any other tag is a full release. The "previous version" for the automatic changelog is `git describe --tags` from `HEAD~`, across **all** tags in the repository. (verified (source): `set_info_git`, file-type detection after it)

This is the single biggest monorepo friction point (see "The monorepo problem with the packager" below).

### `.pkgmeta`: the build config

`.pkgmeta` is a YAML file at the repository root; `-m <file>` points the packager at a different one, so one repository can hold several (`.pkgmeta-vaultui`, `.pkgmeta-lib`, ...). (official: README "Usage"; [wiki: Preparing the PackageMeta File](https://github.com/BigWigsMods/packager/wiki/Preparing-the-PackageMeta-File); verified (source): `-m` handling)

| Directive | What it does | Web analogy |
| --- | --- | --- |
| `package-as: Name` | Name of the zip and of the top folder inside it; otherwise taken from the shortest `.toc` file name at the root | `"name"` in package.json |
| `externals:` | Map of `Libs/Foo: <url>` (with optional `tag`, `branch`, `commit`, `path`, `type: zip`) fetched at build time | `dependencies` resolved at build time and **bundled** into the output |
| `move-folders:` | Map of `Package/src/path: DestFolder`; moves a folder to the top of the zip. Used to ship several AddOn folders in one zip (tullaRange ships `tullaRange` and `tullaRange_Config` this way) | a bundler's output paths |
| `ignore:` | Paths or globs left out of the zip. Dotfiles are always left out | `.npmignore` / `files` |
| `plain-copy:` | Copied without keyword substitution | asset passthrough |
| `manual-changelog:` | Use this file (Markdown, HTML or plain) as the release notes instead of generating them from `git log` | `CHANGELOG.md` |
| `enable-toc-creation: yes` (or `-S`) | Split one `.toc` with several `## Interface-<Type>:` lines into per-flavour `.toc` files | build-time variants |
| `enable-nolib-creation` | Also build a zip without externals (GitHub only) | "peer dependency" build |
| `required-dependencies`, `optional-dependencies`, `embedded-libraries`, `tools-used` | CurseForge project relations (slugs); no files added | npm `dependencies` metadata shown on the store |
| `wowi-archive-previous`, `wowi-create-changelog`, `wowi-convert-changelog` | WoWInterface upload behaviour | n/a |

(official: README and wiki page above; community: [tullaRange `.pkgmeta`](https://github.com/tullamods/tullaRange/blob/main/.pkgmeta) for `move-folders`)

### Keyword substitution (TOC token substitution)

While copying, the packager replaces `@keyword@` tokens. The ones that matter here (official: [wiki: Repository Keyword Substitutions](https://github.com/BigWigsMods/packager/wiki/Repository-Keyword-Substitutions); verified (source)):

- `@project-version@`: the tag name (or `git describe` output). Typical use: `## Version: @project-version@` in the `.toc`. BigWigs_Forever does exactly this.
- `@project-revision@`: for Git, the **commit count** (`git rev-list --count HEAD`), which needs a full clone (`fetch-depth: 0`). The wiki text says "commit hash"; the source says commit count. (verified (source))
- `@project-hash@`, `@project-abbreviated-hash@`, `@project-date-iso@`, `@project-timestamp@`, `@build-date@` and their `@file-...@` per-file versions.
- Build-type blocks: `--@debug@ ... --@end-debug@` (commented out in packages), `--@alpha@` (kept only in untagged builds), `--@do-not-package@` (removed entirely), and `--@version-retail@`, `@version-classic@`, ... `@version-forever@` (kept only for that flavour). In a `.toc`, `#@keyword@` lines and everything between them are removed.

A JavaScript developer can read these as `process.env.NODE_ENV` dead-code blocks plus `__VERSION__`-style define replacements, done by text substitution rather than by a bundler.

### Game versions: how it chooses them, and Forever support

The packager reads every `## Interface:` value in the root `.toc` files (comma lists allowed, and per-flavour `.toc` files such as `_Mainline`, `_Classic`, `_Mists`, `_Camelot`) and maps each Interface number to a **game type**. `16xxx` maps to `forever`; game-type names `camelot` and `forever` are accepted for `-g`. `-g 1.60.1` or `-g forever` overrides detection. (verified (source): `toc_to_type`, `-g` parsing)

For each upload target it then looks the version up in that site's list and, if the exact patch is missing, falls back to the next lower or the highest known patch for that flavour, with a warning (verified (source)):

| Target | Version list it reads | Forever mapping in the packager | Forever on the site today |
| --- | --- | --- | --- |
| CurseForge | `/api/game/wow/versions` (needs `CF_API_TOKEN`) | game-version **type ID `88568`** | Yes. BigWigs_Forever's file `v12.1.13-forever` (2026-12-16) shows "Game Versions: 1.60.1", "Flavors: Forever" (community: [curseforge.com/wow/addons/bigwigs-forever](https://www.curseforge.com/wow/addons/bigwigs-forever), fetched 2026-12-17). The type ID is verified only in the packager source: CurseForge's version API refuses requests without a token (verified (API): HTTP 401). |
| Wago Addons | `https://addons.wago.io/api/data/game` (public) | flavour key `forever`, field `supported_forever_patches` | Yes: `"forever": ["1.60.1"]`, live patch `1.60.1`, TOC suffixes `_Forever`, `-Forever`, `_Camelot`, `-Camelot` (verified (API), 2026-12-17) |
| WoWInterface | `https://api.wowinterface.com/addons/compatible.json` (public) | game `Forever` | Yes: entry `1.60.1`, name "WoW Forever", game "Forever", interface `16001` (verified (API), 2026-12-17). **But** the released packager `v2` tag (= v2.7.0, 2026-11-05) still skips Forever for WoWInterface with a warning; Forever support for WoWInterface landed on `master` on 2026-11-29 (commit `a515f75cd5`, "Support Forever uploads to WoWInterface") and is not in a release yet. (verified (source): `release.sh` at tag `v2.7.0` vs `master`) |
| GitHub | GitHub REST API (`GH_API_TOKEN`) | n/a (writes `release.json` with flavour metadata) | n/a |

History: Forever support was added on 2026-09-17 (commit `7391c8ded0`, "Add WoW Forever support (#202)") and first released in v2.6.0 (published 2026-09-18; the GitHub compare of `v2.5.1...v2.6.0` lists that commit) (corrected in verification: was "inferred from the dates"); later commits allowed Forever Interface numbers in `_Mainline` TOC files and refused them in `_Classic` ones (2026-10-07). (verified (source): commit list via GitHub API)

Default file label: `{project-version}{classic}{nolib}` (corrected in verification: `{nolib}` was missing; it only adds text for nolib builds), where `{classic}` adds `-forever` for a Forever-only build. That is why BigWigs_Forever's CurseForge file is named `v12.1.13-forever`. `-n "{file template}:{label template}"` overrides both, and **literal text is allowed** in the templates. (verified (source): `filename_filter`; community: the CurseForge page above)

**Gotcha:** the packager's list of recognised `.toc` suffixes includes `_Camelot` but **not `_Forever`**, although the game and Wago accept `_Forever`. A Forever-only AddOn should use a plain `Name.toc` (with `## Interface: 16001`), not `Name_Forever.toc`. With `package-as: Name` set, the packager stops with "Could not find an addon TOC file"; without `package-as`, it takes the shortest `.toc` name as the package name and silently packages the AddOn as `Name_Forever` (corrected in verification: the second case was missing). (verified (source): the suffix lists and package-name detection in `release.sh` on `master`)

### Upload tokens

Environment variables, read from the environment or a `.env` file (official: README "Uploading"; verified (source)):

| Variable | Used for | Deprecated name still accepted |
| --- | --- | --- |
| `CF_API_TOKEN` | CurseForge uploads and localization | `CF_API_KEY` |
| `WAGO_API_TOKEN` | Wago Addons uploads | none |
| `WOWI_API_TOKEN` | WoWInterface uploads | none |
| `GH_API_TOKEN` | GitHub release creation and asset upload | `GITHUB_OAUTH`; `GITHUB_API_TOKEN` is also read as an alternative name (corrected in verification) |

Project IDs come from the TOC (`## X-Curse-Project-ID`, `## X-Wago-ID`, `## X-WoWI-ID`) or from `-p`, `-a`, `-w`. If a token or ID is missing, that upload is skipped silently. If no GitHub token is set under **any** of its three names (`GH_API_TOKEN`, `GITHUB_API_TOKEN`, `GITHUB_OAUTH`), the packager creates **no** GitHub release; the maintainers give this as the way to stop it from overwriting a release made by another tool (corrected in verification: this said "the documented way" and named only `GH_API_TOKEN`; it is a maintainer answer in an issue, and `upload_github` returns early only when no token is found under any name). (community: maintainers in [packager issue #190](https://github.com/BigWigsMods/packager/issues/190); verified (source): token loading and `upload_github` in `release.sh`)

### How BigWigs_Forever publishes (a real Forever AddOn)

From [BigWigsMods/BigWigs_Forever](https://github.com/BigWigsMods/BigWigs_Forever) (community, read 2026-12-17):

- **One repository per AddOn** (BigWigs keeps each expansion's module pack in its own repository), not a monorepo.
- `.pkgmeta`: just `package-as: BigWigs_Forever` and `wowi-archive-previous: no`.
- `.toc`: `## Interface: 16001`, then `## AllowLoadGameType: camelot` plus `## ExcludeLoadGameType: standard, classic` so the AddOn shows only on Forever; `## Version: @project-version@`; `## X-Curse-Project-ID: 1863778`; `## X-Wago-ID: 56nbJa69`.
- `.github/workflows/build.yml`: on push to `master` and on any tag (with `paths-ignore: .github/**`, which GitHub does not apply to tag pushes), run luacheck (`BigWigsMods/luacheck@main`, a Docker action), then `BigWigsMods/packager@master` with `CF_API_KEY`, `WAGO_API_TOKEN` and `GITHUB_OAUTH`. A job-level `concurrency` group `packager` with `queue: max` serialises runs (corrected in verification: added the `paths-ignore` and that the group is set on the job). Untagged pushes upload **alpha** builds; tags upload releases.
- `pull_request.yml`: luacheck only.
- Tags: plain `v12.1.13` style.

Lessons: Forever publishing through the packager works today for CurseForge and Wago; to the packager (and so to the stores) the AddOn identifies itself as Forever purely through `## Interface: 16001`, while the `AllowLoadGameType` / `ExcludeLoadGameType` lines only tell the game client where to load it (corrected in verification: "purely" overlooked those two lines); BigWigs runs the packager from `@master`, which is convenient but means any upstream commit runs with their store tokens.

### The monorepo problem with the packager

The packager was built for **one AddOn (or one zip) per repository, versioned by plain tags**. The maintainers acknowledge this in the open issue [#170 "Add support for monorepos"](https://github.com/BigWigsMods/packager/issues/170) (2024-07-11, still open): a contributor names tag-based versioning and auto-changelogs as the blockers; a BigWigsMods member answers that separate `.pkgmeta` files with a separate workflow step each already work; the reporter (also a member) replies that this is ugly and feels like it could break at any point (corrected in verification: the roles were swapped, and the earlier quotation was not verbatim). (community)

Concretely, in a repository with tags like `VaultUI/v1.2.0` (verified (source) unless noted):

| Problem | Cause | Workaround |
| --- | --- | --- |
| `@project-version@` becomes `VaultUI/v1.2.0` | the tag name is used verbatim | Do not use `@project-version@`; write the real version into the `.toc` before packaging (release-please can do this) |
| The zip name gets `VaultUI_v1.2.0` | invalid file-name characters become `_` | `-n "VaultUI-1.2.0:1.2.0"` (literal text is allowed in the template) |
| The automatic changelog mixes all AddOns | previous tag is found with `git describe` over all tags, and `git log` is not limited to the AddOn's folder | `manual-changelog:` pointing at the AddOn's own `CHANGELOG.md` |
| It needs a `.toc` at the repository root | the package name and TOC are looked up at the top directory | `package-as` plus `move-folders: Name/addons/Name: Name` (move-folders also registers TOC roots), or stage the AddOn into its own folder first |
| `-t <subfolder>` does not help | the top directory must itself contain `.git` | stage the AddOn into a temporary folder and `git init` it, or use `-m` with in-place `move-folders` |
| Root files (README, package.json, docs, other AddOns) end up in the zip | the whole checkout is copied first; `move-folders` moves the AddOn folder's contents into the package root but leaves everything else | a long `ignore:` list in every `.pkgmeta-*`, kept in sync as the repository grows; or staging |
| It wants to create the GitHub release | the release-creating tool is the packager by default | leave `GH_API_TOKEN`, `GITHUB_API_TOKEN` and `GITHUB_OAUTH` all unset (corrected in verification) and upload the zip with `gh release upload` |

So the packager **can** serve a monorepo, but as an **uploader** fed with an already-staged AddOn folder, not as the build system. Staging (copy one AddOn and its embedded library into a clean folder, `git init`, tag it `v<version>`, run `release.sh` there with `-d` to skip uploads or with tokens to upload) is the cleanest of the workarounds and is the one issue #170's reporter calls "copy the files into the root in an action step". (community; the staging recipe itself is my design, unverified in CI)

### Verdict on the packager

| Use | Verdict | Why |
| --- | --- | --- |
| As the whole build and release system of a three-AddOn monorepo | **risky** | Every friction point above needs a workaround, and each workaround depends on internals (tag parsing, `move-folders` side effects) that can change. |
| As the store uploader at the end of our own build | **doable** | It already knows CurseForge's Forever type ID, Wago's `forever` patches and WoWInterface's `Forever` game, retries uploads, and converts Markdown changelogs for WoWInterface. Writing that against three store APIs ourselves is real work. |
| Pinning | **do it** | Pin the Action to a commit SHA, not `@master` (supply chain: it runs with store tokens). Use a SHA on `master` newer than 2026-11-29 if WoWInterface Forever uploads are wanted before v2.8 ships. |

## 3. Is WoW: Forever a game version on CurseForge, Wago and WoWInterface?

Yes, on all three, as of 2026-12-17.

| Site | Evidence | How Forever is named |
| --- | --- | --- |
| CurseForge | Addon pages and file pages list "Flavors: Forever" and "Game Versions: 1.60.1" (community: [BigWigs Forever](https://www.curseforge.com/wow/addons/bigwigs-forever), [UpQuest Forever](https://www.curseforge.com/wow/addons/upquest-forever)); CurseForge's own blog post of 2026-10-25 tells players to pick their "Forever live installation" in the CurseForge app (official: [blog.curseforge.com](https://blog.curseforge.com/wow-forever-migrate-addons-beta-to-live/)) | flavour "Forever", game version `1.60.1`; packager type ID `88568` (verified (source) only) |
| Wago Addons | `addons.wago.io/api/data/game` lists `forever: ["1.60.1"]` and `supported_forever_patches: "1.60.1"` (verified (API)) | `forever` |
| WoWInterface | `api.wowinterface.com/addons/compatible.json` lists `1.60.1` "WoW Forever", game `Forever`, interface `16001` (verified (API)) | `Forever` |

Consequences:

- Forever is a **separate flavour** on every store, like Classic Era or Mists Classic, so a Forever-only AddOn is uploaded with only the `1.60.1` game version and players on Forever find it filtered correctly.
- Forever's client version has stayed `1.60.1` since beta (see 01-wow-forever-platform.md); when Blizzard ships `1.60.2` or `1.61.0`, the stores add a new version and every AddOn needs a `.toc` Interface bump and an upload. The packager's "fall back to the highest known patch" behaviour hides a missing patch with a warning rather than failing, which is convenient but can mislabel a file.
- Store projects must be created by hand in each site's web UI before the first upload (and the CurseForge project needs moderation approval); project IDs then go into the `.toc` or CI variables. (unverified: the exact moderation flow for Forever projects was not checked)

## 4. release-please in manifest mode

[release-please](https://github.com/googleapis/release-please) (Google; latest 17.12.1, 2026-12-14) reads Conventional Commits since the last release and keeps a **release pull request** open that bumps the version and prepends the changelog. Merging that PR makes it tag the commit and create a GitHub release. Its GitHub Action is `googleapis/release-please-action` (latest v5.0.3, 2026-12-14; v5 moved to Node 24; the README still shows `@v4` in examples). (verified (API): GitHub releases; official: [action README](https://github.com/googleapis/release-please-action))

In web terms: it is semantic-release's job done as a reviewable PR instead of on every push. The owner already enforces Conventional Commits with a husky `commit-msg` hook, so release-please uses data the repository already produces.

### Manifest mode for a monorepo

Two files at the repository root (official: [docs/manifest-releaser.md](https://github.com/googleapis/release-please/blob/main/docs/manifest-releaser.md)):

- `release-please-config.json`: global options and a `packages` map keyed by folder path.
- `.release-please-manifest.json`: the last released version of each path (`{"addons/VaultUI": "0.3.0"}`), updated by every release PR. Edit it by hand only to bootstrap.

Key behaviours, verified in the source on `main` (2026-12-17) unless noted:

| Behaviour | Detail |
| --- | --- |
| Commits are assigned to packages **by path** | A commit counts for every package folder it touches (`CommitSplit`, defined in `src/util/commit-split.ts` and used by `manifest.ts`; corrected in verification: the file was given as `manifest.ts`). A commit that only touches shared files (`.github/`, `scripts/`) belongs to no package and releases nothing. `exclude-paths` removes sub-paths. |
| One PR per package | `"separate-pull-requests": true` opens one release PR per package instead of a combined one. This is what makes "release the library without touching VaultUI" a merge-one-PR operation. |
| Tags | `<component><tag-separator>v<version>`. `include-component-in-tag` (default true), `include-v-in-tag` (default true), `tag-separator` (default `-`). With `"tag-separator": "/"` and `"component": "VaultUI"` the tag is `VaultUI/v1.2.0`, the DaylightVault scheme. The tag parser accepts any non-alphanumeric separator. (verified (source): `src/util/tag-name.ts`) |
| Only user-facing commits release | If the changelog entry would be empty, the package is skipped ("No user facing commits found", `strategies/base.ts`). By default only `feat`, `fix`, `perf`, `revert` and breaking changes are visible (the conventional-changelog "conventionalcommits" preset defaults, configurable with `changelog-sections`; verified (source): release-please passes `changelogSections` as the preset's `types`, and the preset `conventional-changelog-conventionalcommits` 6.x hides `docs`, `style`, `chore`, `refactor`, `test`, `build` and `ci`; corrected in verification: was "from memory"). With those defaults, `docs:`, `chore:` and `build:` commits never trigger a release on their own. |
| Bump rules | `feat` minor, `fix` patch, `!` / `BREAKING CHANGE` major; `bump-minor-pre-major` and `bump-patch-for-minor-pre-major` soften bumps below 1.0.0; `release-as` forces a version. |
| Changelog | `CHANGELOG.md` inside each package folder (`changelog-path` to change). |
| PR title | Default `chore${scope}: release${component} ${version}`, where `${scope}` is the branch, so `chore(main): release VaultUI 1.2.0`. Configurable with `pull-request-title-pattern`; the same pattern is used to recognise past release PRs, so set it once and keep it. (verified (source): `src/util/pull-request-title.ts`) |
| GitHub release | Created by release-please with the changelog section as the body, unless `skip-github-release`; `draft`, `prerelease` and `force-tag-creation` options exist. |
| Action outputs | `releases_created`, `paths_released` (JSON array), and per path `<path>--release_created`, `--tag_name`, `--version`, `--major`, `--minor`, `--patch`, `--sha`, `--body`. Paths containing `/` need bracket access: `steps.rp.outputs['addons/VaultUI--release_created']`. (official: action README "Outputs") |

### The `simple` release type and `extra-files`: bumping a `.toc`

`release-type: simple` updates only `CHANGELOG.md` and a `version.txt` (it does not create `version.txt` if it is missing). Other files are bumped with `extra-files` and the **Generic updater**, which edits lines marked with annotations (official: [docs/customizing.md](https://github.com/googleapis/release-please/blob/main/docs/customizing.md); verified (source): `src/updaters/generic.ts`, `src/strategies/simple.ts`):

- Inline: a line containing `x-release-please-version` has its first `X.Y.Z` replaced; `x-release-please-major`, `-minor`, `-patch` replace the first integer on the line.
- Block: lines between one containing `x-release-please-start-version` (or `-major`, `-minor`, `-patch`) and one containing `x-release-please-end`.
- `extra-files` paths are relative to the package folder; a leading `/` makes them relative to the repository root. Files must already exist.

A `.toc` cannot carry the inline marker on the `## Version:` line (the game would read the marker as part of the version), but a `.toc` line starting with a single `#` is a comment, so the block form works:

```toc
## Interface: 16001
## Title: VaultUI
# x-release-please-start-version
## Version: 0.1.0
# x-release-please-end
```

And a Lua constant can carry the inline marker in a Lua comment:

```lua
local VERSION = "0.1.0" -- x-release-please-version
```

**Do not** point `version-file` at the `.toc`: the `simple` strategy's version-file updater replaces the **whole file** with the version string (verified (source): `src/updaters/default.ts`).

### Example configuration (illustrative, written for this note)

```json
{
  "$schema": "https://raw.githubusercontent.com/googleapis/release-please/main/schemas/config.json",
  "release-type": "simple",
  "separate-pull-requests": true,
  "tag-separator": "/",
  "bump-minor-pre-major": true,
  "pull-request-title-pattern": "chore(release): release${component} ${version}",
  "packages": {
    "addons/VaultComponentsLib": {
      "component": "VaultComponentsLib",
      "extra-files": ["VaultComponentsLib.toc", "Core/Version.lua"]
    },
    "addons/VaultUI": { "component": "VaultUI", "extra-files": ["VaultUI.toc"] },
    "addons/ErrorCatcher": { "component": "ErrorCatcher", "extra-files": ["ErrorCatcher.toc"] }
  }
}
```

(`ErrorCatcher` stands in for the name still to be chosen. The `(release)` scope must be added to the commit-scope list, or the squash-merged release PR fails the owner's commit-message validator.)

### Gotchas

| Gotcha | Consequence | Fix |
| --- | --- | --- |
| The default `GITHUB_TOKEN` | PRs and tags made with it **do not trigger other workflows** (GitHub's recursion guard), so required checks never run on release PRs (the PR cannot merge without an admin bypass) and tag-triggered workflows never start. (official: action README quoting [GitHub docs](https://docs.github.com/en/actions/using-workflows/triggering-a-workflow#triggering-a-workflow-from-a-workflow)) | Use a GitHub App installation token (`actions/create-github-app-token`, v3.4.0) or a fine-grained PAT; an App owned by the `V2-VanishsVault` organisation is the cleaner choice. The repository setting "Allow GitHub Actions to create and approve pull requests" governs only the `GITHUB_TOKEN`, so it is needed only if the default token opens the PRs, not with an App token (corrected in verification: this said to enable it in any case; official: [Managing GitHub Actions settings for a repository](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/enabling-features-for-your-repository/managing-github-actions-settings-for-a-repository)). |
| Library changes do not cascade | release-please knows paths, not that VaultUI embeds the library. (The `node-workspace` / `cargo-workspace` plugins do this only for npm and Cargo packages; `linked-versions` would force all three AddOns onto one version, which the brief rules out.) | Make "embed library X.Y.Z in VaultUI" an explicit commit under `addons/VaultUI/` (section 10.4). Use `fix(vaultui): ...` or `feat(vaultui): ...`: a `build:` or `chore:` commit would not trigger a release. |
| First run | Without bootstrapping it scans the whole history | Seed `.release-please-manifest.json` (for example `"0.0.0"`) or set `bootstrap-sha`. |
| Changing the tag scheme later | It finds previous releases by tag and PR title | Pick `<Component>/v<x.y.z>` before the first release and keep it. |

### Verdict

**Doable and a good fit**: it turns the commits the owner already writes into per-AddOn versions, changelogs, tags and GitHub releases, and it never pushes to `main` directly (it pushes to its own `release-please--...` branches and works through PRs), which matches DaylightVault's protected-main rule. It does **not** build zips or upload to stores; that stays with our build script and (optionally) the packager.

## 5. Changesets

[Changesets](https://github.com/changesets/changesets) (`@changesets/cli` 3.2.0) is the npm-world monorepo versioning tool. Contributors add small "changeset" Markdown files (`.changeset/*.md`) that name the packages and the bump type; `changeset version` consumes them, bumps each `package.json`, writes changelogs and updates internal dependency ranges; `changeset publish` publishes to npm and tags. The `changesets/action` keeps a "Version Packages" PR open, much like release-please. (official: [docs/guide](https://github.com/changesets/changesets/tree/main/docs/guide); verified (API): npm registry)

It can version non-npm things: each package needs a `package.json` with `name`, `private: true` and `version`, plus `privatePackages: { "version": true, "tag": true }` in `.changeset/config.json`; tags are then created on publish, which a tag-triggered workflow can pick up. It reads workspaces through `@manypkg/get-packages`, which supports Bun. (official: [Beyond npm](https://github.com/changesets/changesets/blob/main/docs/guide/beyond-npm.md), [config](https://github.com/changesets/changesets/blob/main/docs/guide/config.md), [automating: "Publish Git Tags Only"](https://github.com/changesets/changesets/blob/main/docs/guide/automating.md); community: [manypkg README](https://github.com/Thinkmill/manypkg))

Why it suits npm more than WoW AddOns:

| Point | Effect for VaultUI |
| --- | --- |
| The version lives in `package.json` | A fake `package.json` in each AddOn folder, plus a script to copy the version into the `.toc` (and keep the zip from shipping `package.json`). Two sources of truth. |
| Intent comes from changeset files, not commits | Duplicates the Conventional Commits the owner already enforces. Changesets' strength (hand-written, user-facing notes) is real, but it is a second habit to keep. |
| Tags are npm-style `name@version` | Fine technically, but differs from the `<Plugin>/v<version>` scheme the owner already uses. (unverified: whether the tag format for private packages is configurable) |
| Dependency-aware bumps (`updateInternalDependencies`) | Its one real advantage here: if VaultUI's `package.json` depended on the library, a library bump could bump VaultUI. But automatic cascades are the opposite of the brief's "releasing the library must not touch VaultUI", and an explicit embed bump (section 10.4) gives the same result under the owner's control. |

**Verdict: doable but not recommended.** More glue than release-please for no gain the owner needs.

## 6. The owner's DaylightVault approach

Read from `~/Developer/Game Mods/DaylightVault` (verified (local)): `tools/build.py`, `.github/workflows/{_check,_release,lustre-vault,repo}.yml` (and four more per-plugin workflows of the same shape), `docs/RELEASING.md`, `package.json`, `.husky/`, `scripts/`. This is the owner's own work and may be reused (ADR-0002).

### How it works

| Piece | What it does |
| --- | --- |
| Layout | `plugins/<Folder>/` holds one AddOn each (`<Folder>.toc`, code, `README.md`, `CHANGELOG.md`); `lib/DaylightVault/` holds the shared hub; `store/<Plugin>/` holds store descriptions and gallery; `tests/hub.lua` loads every plugin against a stub game. A leading `!` in a folder name (load first) is dropped from the plugin's name. |
| Version source of truth | The `.toc` `## Version:` line. Changed only in a pull request with `python3 tools/build.py set-version <Plugin> <x.y.z>`. |
| Changelog | Hand-written: contributors add lines under `## Unreleased` in the plugin's `CHANGELOG.md`; at release that heading is renamed to the version. `build.py notes` extracts the section for the GitHub release. |
| Tags | `<Plugin>/v<version>` (for example `LustreVault/v1.0.0`); anything below 1.0.0 is a GitHub pre-release. |
| Touched-path detection | `build.py touched <Plugin> <base> <head>` runs `git diff --name-only` and answers `true` when a changed path is under the plugin's folders (`plugins/<Folder>/`, `store/<Plugin>/`, `tools/<Plugin>/`) or a **shared** path (`lib/`, `.luacheckrc`, `LICENSE`, `tools/build.py`, `_check.yml`, `_release.yml`). An unreadable base (new branch, first push) counts as touched. |
| Per-plugin workflow (`lustre-vault.yml`, ...) | Triggers: `pull_request`, `push` to `main`, `push` of tags `LustreVault/v*`, `workflow_dispatch`. Jobs: `changes` (touched?), `check` (calls `_check.yml` if touched), `ci` (always runs, named "Lustre Vault CI", passes when `check` succeeded or was skipped: this is the required check), `release` (calls `_release.yml` on dispatch or tag). Concurrency group per plugin and ref, cancelling only on pull requests. |
| `_check.yml` (reusable, `workflow_call`) | Installs `lua-check` and `luajit` from apt; `build.py check` (TOC fields, file list, README and CHANGELOG present, no stray symlinks, Category/Group/Dependencies rules); luacheck on the plugin and the hub; a LuaJIT `loadfile` parse of every `.lua`; `build.py package`; uploads the zip as a build artifact. |
| `_release.yml` (reusable) | Re-runs `_check.yml`, then: read the `.toc` version; refuse if a pushed tag does not match the `.toc`, or if a dispatched version is already tagged; create and push an annotated tag (dispatch only); package; extract notes; `gh release create --verify-tag`, `--prerelease` for `0.x`. Never pushes commits, so `main` can stay protected. Store uploads are a placeholder comment. |
| `repo.yml` | "Repository checks": Biome, rumdl, `bun test` for hook scripts, the pull-request title against the Conventional Commits validator, luacheck on everything, `luajit tests/hub.lua`, every plugin's `build.py check`, and an assertion that every plugin has its own workflow file. |
| Library embedding | `lib/DaylightVault/` is **not** inside any plugin. `build.py package` copies it into the zip at `<Plugin>/Libs/DaylightVault/`; `build.py link-lib` symlinks it there for playing from the repository; `.gitignore` excludes the links. The hub file guards itself with a hand-maintained `MINOR` number (newest copy loaded wins), a LibStub-like scheme without LibStub. |
| Hooks and tooling | Bun + husky; `pre-commit` (Bun TS): block secret files, `rumdl check --fix` on staged Markdown, then `lint-staged` (Biome on JS/TS/JSON/CSS, luacheck on Lua); `commit-msg`: Conventional Commits with a fixed scope list; `pre-push`: refuse pushes to `main`, then run Biome, rumdl, luacheck and every plugin's check. `bun scripts/dev-link.ts` symlinks plugins into the game's AddOns folder. |
| Store uploads (planned) | After 1.0: CurseForge and Wago steps in `_release.yml`, skipped while a plugin's project ID variable is unset; secrets `CURSEFORGE_TOKEN`, `WAGO_TOKEN`. Not implemented. |

### What is good and worth keeping

- The **always-reporting `<Plugin> CI` job** solves the required-check problem correctly (section 7.3).
- **Shared paths** in touched detection: a change to the library or the build tooling re-checks every AddOn.
- **Release refusals** (tag must match the `.toc`; no re-release of a tagged version) and "the workflow never pushes to `main`".
- **Reusable `_check.yml` / `_release.yml`** keep per-AddOn workflows tiny.
- **A test that loads every AddOn against a stub of the game**, run with plain LuaJIT: cheap and catches load-order bugs.
- The `repo.yml` assertion that every AddOn has a workflow: catches a forgotten file when an AddOn is added.

### What to change for VaultUI

| Issue | Why it matters | Suggested change |
| --- | --- | --- |
| Versions and changelog are manual although commits are already Conventional Commits | Two records of the same change; easy to forget the `## Unreleased` line or pick the wrong bump | Let release-please derive the bump and the changelog from the commits (section 4) |
| The library ships from whatever commit the plugin is released from | A plugin release can embed an **unreleased** library state, and two plugins released a week apart can embed different, unnamed library states with the same hand-set `MINOR` | Embed a **released, pinned** library version (section 10.4) |
| Tooling split between Python and Bun | Two runtimes; the build script has no tests | Port `build.py` to a Bun TypeScript `scripts/build.ts` with `bun test` (Python is preinstalled on GitHub runners, so this is a preference, not a blocker) |
| LuaJIT parse check accepts syntax WoW rejects | `goto`, `::labels::` and `1LL` parse in LuaJIT but not in Lua 5.1 (verified (local) for LuaJIT and luacheck, section 8.5) | Parse with real Lua 5.1 (`luac5.1 -p`), section 8.5 |
| One workflow file per AddOn duplicates triggers and job wiring | Fine for three AddOns; noisy for more | Keep per-AddOn files (they give each AddOn its own Actions page, which the brief asks for), hand-written and a dozen lines each; the `repo.yml` assertion keeps them complete |

## 7. GitHub Actions patterns for a multi-package repo

### 7.1 Path filters: `on.push.paths` vs `dorny/paths-filter`

| Pattern | How it works | Caveats |
| --- | --- | --- |
| Workflow-level `on.push.paths` / `on.pull_request.paths` (and `paths-ignore`) | GitHub decides before starting the workflow whether any changed file matches | If it does not match, the **whole workflow is skipped** and its checks stay **Pending** (7.3). "Path filters are not evaluated for pushes of tags." Diffs over 3,000 files may miss matches; pushes of over 1,000 commits always run. (official: [workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)) |
| Job-level filter: [`dorny/paths-filter`](https://github.com/dorny/paths-filter) (v4.0.3, 2026-08-05) | A first job computes named filters (`lib: addons/VaultComponentsLib/**`) and exposes outputs; later jobs use `if: needs.changes.outputs.lib == 'true'`, or a matrix over the `changes` JSON list | Works on `pull_request` (against the base branch), `push` (against the previous commit) and `merge_group`. Skipped jobs report **success**, so required checks resolve. Its `*_files` outputs can carry attacker-chosen file names on PRs: never interpolate them into `run:` scripts. (official: action README) |
| Own script (DaylightVault's `build.py touched`) | `git diff --name-only BASE HEAD` matched against each AddOn's folders and a list of shared paths | No third-party action; the shared-path list lives in code next to the build. Needs `fetch-depth: 0`. |

For VaultUI the own-script approach is preferable: the same code that decides "what belongs to which AddOn" for CI also drives packaging, and a `repo.yml` check can compare it with the release-please package map, so the three never drift apart (section 10).

### 7.2 Reusable workflows

A workflow with `on: workflow_call` (inputs, secrets, outputs) is called from a job with `uses: ./.github/workflows/_check.yml`. Up to ten levels can be chained. Callers in the same organisation can pass `secrets: inherit`, but secrets reach only the directly called workflow. (official: [Reuse workflows](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows)) Check names of called jobs appear as `<caller job> / <called job>` (verified (local): DaylightVault's checks; not stated in the docs). The caller's workflow-level `env` is not passed into the called workflow; pass values as `inputs` (official: [Reusing workflow configurations, limitations](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations); corrected in verification: was "unverified; from memory"). The called workflow's `GITHUB_TOKEN` permissions can only be the same as or narrower than the calling job's (same page).

This is DaylightVault's `_check.yml` / `_release.yml` pattern, and it is the right one: per-AddOn workflows stay a dozen lines and all logic lives in two files.

### 7.3 The required-check problem and the always-reporting job

GitHub's rules (official: [Troubleshooting required status checks](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks)):

- A workflow skipped by path filtering, branch filtering or a commit message leaves its checks **Pending**, which **blocks merging**. GitHub's advice: do not require workflows that can be skipped.
- A **job** skipped by an `if:` conditional reports **Success**. Successful conclusions are `success`, `skipped` and `neutral`.
- For a required job that depends on others, use `if: always()` with `needs`, so a skipped dependency does not leave the check unresolved.

So: never put `paths:` on a workflow whose check is required. Instead, run the workflow always, skip expensive jobs with `if:`, and end with one tiny **aggregator job** that always runs and fails only if a needed job failed or was cancelled. DaylightVault's `<Plugin> CI` job is exactly this; the community also packages it as the `re-actors/alls-green` action (community; not checked). The branch ruleset then requires only the aggregator names, which never change when jobs are added.

### 7.4 Tag-triggered releases per package

- `on: push: tags: ["VaultUI/v*"]` starts a per-AddOn release workflow. Tag names with `/` are valid Git refs (official: `git check-ref-format`); DaylightVault's workflows already filter on `LustreVault/v*` (verified (local) in its config; not yet exercised, as that repository has no tags).
- Tags pushed with the default `GITHUB_TOKEN` (by release-please or a `git push` in a workflow) **do not** start other workflows (section 4, "Gotchas"). Either push them with an App token, or do the packaging in the same workflow run that created the release, driven by release-please's outputs. The second avoids depending on event-chaining semantics. (unverified: whether a tag created implicitly by the GitHub Releases API fires a `push` tag event; `on: release: types: [published]` is the documented event for releases created by another token)
- Keep a `workflow_dispatch` entry with an AddOn input to **re-publish** an existing tag (re-run a failed store upload) without making a new version.

### 7.5 Concurrency

`concurrency: { group: ..., cancel-in-progress: ... }`; group expressions may use only the `github`, `inputs` and `vars` contexts; group names are case-insensitive. `queue: single` (default) keeps at most one pending run per group; `queue: max` keeps up to 100; `queue: max` together with `cancel-in-progress: true` is a validation error. (official: [workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax))

| Workflow | Group | Cancel in progress | Why |
| --- | --- | --- | --- |
| PR checks | `ci-${{ github.ref }}` | `true` for `pull_request` | A new push makes the old run useless |
| release-please | `release-please` | `false` | Two runs racing on the same release PR branch cause conflicts |
| Release / publish of one AddOn | `publish-<addon>` with `queue: max` | `false` | Never kill a half-finished store upload; queue instead (BigWigs_Forever uses `queue: max` for its packager runs) |

### 7.6 Other settings worth knowing

- **Pin third-party actions to a commit SHA** (the packager, paths-filter, setup-bun), at least in jobs that see store tokens; let Dependabot or Renovate bump the SHAs. (official: [Secure use reference](https://docs.github.com/en/actions/reference/security/secure-use), "Pin actions to a full-length commit SHA"; corrected in verification: was "from memory")
- **Store tokens as environment secrets** in a GitHub Environment named `stores` with required reviewers if the owner wants a manual gate before uploads.
- **Rulesets**: require the aggregator checks and `Repository checks`; require linear history if squash-merging (release-please and Conventional Commits both work best with squash merges whose PR title is the commit subject, which DaylightVault's `repo.yml` already validates).

## 8. Lua testing and static analysis in CI

Web-to-Lua map for this section: luacheck is **ESLint** (unused variables, accidental globals, shadowing), LuaLS `--check` is **`tsc --noEmit`** (type checking driven by `---@` annotations instead of TypeScript syntax), StyLua is **Prettier**, busted is **Jest/Vitest** (`describe` / `it` / `assert`), and a WoW API stub is a **jsdom**-style fake environment.

### 8.1 luacheck (lint)

- Upstream is [lunarmodules/luacheck](https://github.com/lunarmodules/luacheck); latest release v1.2.0 (2024-05-24). On Ubuntu runners `sudo apt-get install lua-check` installs it (verified (local): DaylightVault's `_check.yml` does this). `ubuntu-latest` now means Ubuntu 26.04, whose `lua-check` is 1.2.0; `ubuntu-24.04` still ships 1.1.2 (verified (API): actions/runner-images README and packages.ubuntu.com, 2026-12-17; corrected in verification: the apt version was "not checked"). BigWigs uses its own Docker action [`BigWigsMods/luacheck@main`](https://github.com/BigWigsMods/luacheck), which can also emit annotations and a job summary. (community)
- luacheck has no WoW standard library. Every project declares the game's globals it reads (`read_globals`) and the globals it may write (`globals`) in `.luacheckrc`, as DaylightVault does (`std = "lua51"`, a short hand-written list). BigWigs keeps a large `.luacheckrc`, but BigWigs is "All Rights Reserved", so do not copy it; write our own list.
- Keep `read_globals` **per AddOn** (`files["addons/VaultUI/"] = {...}`): the list then documents exactly which game APIs each AddOn touches, which helps the secret-values audit (note 01).
- luacheck does **not** catch Lua 5.2+ syntax: with `--std lua51` it accepted `goto continue`, `::continue::` and `1LL` without a word (verified (local): luacheck 1.2.0 on a test file). Pair it with a real Lua 5.1 parse (8.5).

### 8.2 LuaLS `--check` with Ketho's WoW API annotations (type check)

- [LuaLS](https://github.com/LuaLS/lua-language-server) (latest 3.19.4, 2026-12-13) runs headless with `--check=<folder>`, `--checklevel=Error|Warning|Information|Hint`, `--configpath=<.luarc.json>`, and `--check_format=json|pretty` (official: [LuaLS wiki "usage"](https://github.com/LuaLS/LuaLS.github.io/blob/main/src/content/wiki/usage.mdx); `--check_format` per the [changelog](https://github.com/LuaLS/lua-language-server/blob/master/changelog.md)). It exits with code 1 when any diagnostic at or above `--checklevel` is found and 0 otherwise, so it can gate CI directly (verified (source): `script/cli/check.lua`, `check_worker.lua` and `cli/init.lua` on `master`; corrected in verification: this was "not checked").
- [Ketho/vscode-wow-api](https://github.com/Ketho/vscode-wow-api) (MIT) provides the game's API as LuaLS annotations (`Annotations/Core/`: 519 files, of which 329 in `Blizzard_APIDocumentationGenerated` are generated from Blizzard's API documentation, plus widgets, FrameXML and libraries; corrected in verification: this said 330). In CI, clone it at a pinned commit and add `Annotations/Core` to `workspace.library` in `.luarc.json`, with `runtime.version = "Lua 5.1"`. (verified (API): repository tree, 2026-12-17)
- **Staleness for Forever:** its last commit is 2026-06-24 and its latest release 0.22.3 (2026-02-24), both **before** Forever launched; the tree has no Forever- or Camelot-specific file. Since Forever's API is a snapshot of retail 12.1.x (note 01), most annotations apply, but Forever-only globals (`WOW_PROJECT_CAMELOT`) and retail APIs that Forever removed will be wrong. Add a small project-local `types/forever.lua` for the gaps; regenerating annotations from Forever's own API docs with Ketho's generator is possible in principle (unverified effort). (verified (API): commits and releases)
- Payoff for VaultUI: the component library's **props** are exactly what LuaLS `---@class` / `---@field` annotations describe (the StandardUI draft already uses LuaLS contracts), so `--check` gives TypeScript-like checking of prop tables across the three AddOns.

### 8.3 StyLua (format)

[StyLua](https://github.com/JohnnyMorganz/StyLua) (v2.7.0, 2026-12-13) is available from npm as `@johnnymorganz/stylua-bin` (2.7.0), so Bun can install and pin it like Biome. Set `syntax = "Lua51"` in `.stylua.toml` (the default is a union of all Lua dialects); it falls back to `.editorconfig` when no `.stylua.toml` exists; `stylua --check` for CI. (official: StyLua README; verified (API): npm registry) Match the repository's `.editorconfig` (4-space Lua indents).

### 8.4 Unit and load tests

| Approach | What it gives | Verdict |
| --- | --- | --- |
| [busted](https://github.com/lunarmodules/busted) (v2.3.0, 2026-01-07) on Lua 5.1 or LuaJIT, installed with `leafo/gh-actions-lua` (v13.1.0) and `leafo/gh-actions-luarocks` (v6.1.1) | `describe` / `it`, spies and stubs (luassert), JUnit output. Ideal for **pure logic**: design-token resolution, color math, prop validation, the plugin registry, the error catcher's de-duplication and formatting | **doable**; recommended for library logic |
| Own WoW API stubs (a tiny fake `CreateFrame`, `C_Timer`, event bus) loaded before the code under test | Enough to load an AddOn's files in TOC order and fire `ADDON_LOADED` / `PLAYER_LOGIN`: catches load-order bugs, missing files, accidental globals (snapshot `_G` before and after) | **doable**; DaylightVault's `tests/hub.lua` is the owner's working example |
| Running Blizzard's real UI code headlessly, fetched at CI time from Gethe/wow-ui-source `forever` (never committed) | Tests against the real mixins and templates; DaylightUI does this with a pinned commit and plain LuaJIT (verified (local): `DaylightUI/tools/fetch_blizzard.py`, `.github/workflows/test.yml`) | **partly doable**: high value for VaultUI's Blizzard-frame skinning, but a big harness to build; write our own, do not copy DaylightUI's |
| [wowless](https://github.com/wowless/wowless) (a headless WoW Lua and FrameXML interpreter on a taint-aware Lua 5.1, "elune") | The most complete emulation | **not ready as a CI gate**: its README calls it pre-alpha and says errors it reports are "almost certainly" its own; Docker-only; retail-oriented (community, read 2026-12-17) |
| In-game test runners (WoWUnit-style) | Real client | **not usable in CI**: no headless WoW client exists for GitHub runners |

Run busted under the same Lua as the parse check where possible (Lua 5.1), since LuaJIT accepts syntax WoW rejects.

### 8.5 Parse check: use real Lua 5.1, not LuaJIT

DaylightVault parses every file with `luajit -e "assert(loadfile(f))"`. LuaJIT unconditionally enables several Lua 5.2/5.3 extensions, including `goto` and `::labels::`, `\x` and `\z` escapes and `\u{...}` escapes (official: [luajit.org/extensions.html](https://luajit.org/extensions.html)), and accepts `1LL` literals. A test file using `goto continue` and `1LL` loaded fine in LuaJIT 2.1 here (verified (local)). WoW runs Lua 5.1 (note 01), where those are syntax errors (`goto` is an ordinary identifier in the 5.1 grammar; official: [Lua 5.1 manual](https://www.lua.org/manual/5.1/manual.html) lists no `goto`). The `\x` and `\u` escapes are worse: in 5.1 they are not errors but mean something else (unverified in game).

So parse with PUC Lua 5.1: `luac5.1 -p <file>` (Ubuntu package `lua5.1`: its file list on 24.04 includes `/usr/bin/luac5.1`, and Launchpad shows `lua5.1` 5.1.5-12 published for 26.04, which `ubuntu-latest` now points to; corrected in verification: was "unverified on `ubuntu-latest`"; not yet run on a runner), or `leafo/gh-actions-lua` with `luaVersion: "5.1.5"` (listed in its README). Keep LuaJIT only for speed in local tools.

### 8.6 Other checks worth having

- **TOC check** (own script): required fields, `## Interface: 16001`, `## Version` is semver and equals the library's `VERSION`, every listed file exists, no `_Forever.toc` suffix (packager gotcha, section 2), `X-` IDs present before store uploads.
- **XML schema check**: Blizzard's `UI.xsd` exists on the `forever` branch at `Interface/AddOns/Blizzard_SharedXML/UI.xsd` (verified: HTTP 200 on raw.githubusercontent.com); fetch it at CI time and run `xmllint --noout --schema`. Unverified whether Blizzard's schema validates every legal addon XML without false positives.
- **Markdown, JSON, TypeScript**: rumdl and Biome, as in DaylightVault.

### 8.7 Where each check runs

| Check | pre-commit (lint-staged, staged files) | pre-push | CI |
| --- | --- | --- | --- |
| Biome, rumdl | yes (fix and re-stage) | yes | yes |
| StyLua | yes (`stylua` on staged `*.lua`, re-stage) | `--check` | `--check` |
| luacheck | yes | yes | yes |
| Lua 5.1 parse | optional (fast) | yes | yes |
| LuaLS `--check` | no (slow) | optional | yes |
| busted and load tests | no | affected AddOns | yes |
| TOC / package checks | no | yes | yes |

## 9. Options compared

| Criterion | (a) release-please + packager | (b) DaylightVault-style custom build | (c) Hybrid: release-please + own Bun build + packager as uploader only |
| --- | --- | --- | --- |
| Version and changelog | Automatic from Conventional Commits, per AddOn | Manual: `set-version` PR and hand-written `## Unreleased` | Automatic (release-please) |
| Tags `<AddOn>/v<x.y.z>` | release-please (`tag-separator: "/"`) | `_release.yml` | release-please |
| Building the zip | packager, fighting its one-AddOn-per-repo model (section 2, "The monorepo problem"): many `.pkgmeta-*` files with long `ignore` lists, `-n` overrides, no `@project-version@` | Own script; full control; already written (Python) | Own Bun script (port of `build.py`): check, stage, embed pinned library, zip |
| Embedding the library | `move-folders` into `Libs/` (fiddly) or an `externals` entry pointing back at our own repository's tag zip | Copies `lib/` from the same commit (embeds unreleased states) | Copies the **released, pinned** library tag (`git archive`) |
| Store uploads (CurseForge, Wago, WoWInterface) | Built in, Forever-aware | Must be written against three APIs (planned, not implemented) | packager run on the staged folder; Forever-aware |
| GitHub release | release-please (packager's disabled by leaving `GH_API_TOKEN` unset) | `gh release create` | release-please; zip attached with `gh release upload` |
| Moving parts | 2 third-party tools bent to fit | 0 third-party release tools; most code to own | 2 third-party tools, each used for what it was built for; ~300 lines of our own TypeScript |
| Fits the owner's standard (Bun, TS hooks, Conventional Commits) | Partly (Bash tool, YAML configs) | Partly (Python) | Yes (Bun TS for everything we write) |
| Risk | **risky**: monorepo workarounds rely on packager internals | **low risk, high effort**: store upload code and version lookups to maintain | **low to moderate**: the riskiest part (store APIs) is delegated to the tool the WoW community maintains |
| Verdict | not recommended | doable, but re-invents release-please and the uploader | **recommended** |

## 10. Recommendation for VaultUI

Option (c), the hybrid. Concretely:

### 10.1 Directory layout

```text
VaultUI/                                  repository root (V2-VanishsVault/VaultUI)
├─ addons/
│  ├─ VaultComponentsLib/                 standalone AddOn and embeddable library
│  │  ├─ VaultComponentsLib.toc           standalone TOC (lists embed.xml)
│  │  ├─ embed.xml                        the file list an embedding AddOn includes
│  │  ├─ Core/Version.lua                 VERSION string, LibStub major and minor
│  │  ├─ README.md
│  │  └─ CHANGELOG.md                     written by release-please
│  ├─ VaultUI/
│  │  ├─ VaultUI.toc                      includes Libs\VaultComponentsLib\embed.xml; pins the library version
│  │  ├─ Libs/                            git-ignored: filled by the build or by dev-link
│  │  └─ CHANGELOG.md
│  └─ ErrorCatcher/                       name to be chosen; a "!" prefix makes it load first
├─ libs/                                  third-party embeds (LibStub, CallbackHandler) with their licences, if used
├─ store/<AddOn>/                         store descriptions and gallery (DaylightVault pattern)
├─ tests/                                 busted specs and WoW API stubs, one folder per AddOn
├─ types/                                 project-local LuaLS annotations (Forever gaps)
├─ scripts/                               Bun TypeScript: build.ts, affected.ts, dev-link.ts, hooks/, commit scopes
├─ .github/workflows/                     see 10.3
├─ release-please-config.json
├─ .release-please-manifest.json
├─ package.json, bun.lock, biome.json, .rumdl.toml, .luacheckrc, .stylua.toml, .luarc.json
└─ docs/
```

Notes:

- `addons/` (not `packages/` or `plugins/`): these are AddOns, and "plugin" will mean VaultUI plugins.
- A folder name starting with `!` loads before other AddOns (DaylightVault's `!BugVault` relies on this; load order is covered in note 10). If the catcher uses it, the release-please package path contains `!` but the `component` (and so the tag) need not; unverified whether release-please handles `!` in a path key, so test it.
- One AddOn, one folder, one `.toc` named after the folder, plain `Name.toc` (not `Name_Forever.toc`, section 2).

### 10.2 Tag and version scheme

- Tags: `VaultComponentsLib/v1.4.2`, `VaultUI/v0.3.0`, `<Catcher>/v0.1.0`; release-please with `"tag-separator": "/"`, `"separate-pull-requests": true`, `"release-type": "simple"`.
- The `.toc` `## Version:` is the shipped version and is written only by release-please (block annotation, section 4).
- Below 1.0.0: `bump-minor-pre-major: true` and GitHub pre-releases (release-please's `prerelease: true` marks pre-major versions as pre-releases, per its docs).
- Squash merges only; the PR title becomes the commit subject and is validated as a Conventional Commit (DaylightVault's `repo.yml` already does this). Scopes per AddOn (`components`, `vaultui`, `catcher`) plus shared ones (`repo`, `ci`, `tools`, `docs`, `deps`, `release`).

### 10.3 Workflows

| File | Trigger | Does |
| --- | --- | --- |
| `repo.yml` → check "Repository checks" | PR (incl. `edited`), push to `main` | Biome, rumdl, `bun test` (scripts), PR title, StyLua `--check`, luacheck, Lua 5.1 parse, LuaLS `--check`, every AddOn's TOC check, and consistency asserts: every folder in `addons/` has a workflow file **and** a `release-please-config.json` entry |
| `vault-components-lib.yml`, `vaultui.yml`, `<catcher>.yml` → checks "VaultComponentsLib CI", "VaultUI CI", "<Catcher> CI" | PR, push to `main`, `workflow_dispatch` (input: existing tag) | `changes` job (`bun scripts/affected.ts <AddOn> <base> <head>`); `check` via `_check.yml` if affected; always-running aggregator (the required check); on dispatch, `_publish.yml` to re-publish an existing tag |
| `_check.yml` (`workflow_call`) | n/a | For one AddOn: TOC check, luacheck, Lua 5.1 parse, busted and load tests, build the zip with the **pinned** library, upload as artifact. For consumers of the library, a second test run against the library at `HEAD`, so a breaking library change shows up in the library's own PR |
| `_publish.yml` (`workflow_call`) | n/a | Check out the tag, build the zip, `gh release upload <tag> <zip>`, then the store step (10.6) when that AddOn's project IDs exist |
| `release-please.yml` | push to `main` | Mint a GitHub App token; run release-please; for each released path (`paths_released`), call `_publish.yml` (matrix). Then, if the library was released, open embed-bump PRs for VaultUI and the catcher (10.4) |

Sketch of the release job (illustrative, written for this note; pin actions to SHAs in the real file):

```yaml
name: Release
on:
  push:
    branches: [main]
concurrency:
  group: release-please
  cancel-in-progress: false
permissions:
  contents: read
jobs:
  release-please:
    runs-on: ubuntu-latest
    outputs:
      paths: ${{ steps.rp.outputs.paths_released }}
    steps:
      - id: app
        uses: actions/create-github-app-token@v3
        with:
          client-id: ${{ vars.RELEASE_APP_CLIENT_ID }}
          private-key: ${{ secrets.RELEASE_APP_PRIVATE_KEY }}
      - id: rp
        uses: googleapis/release-please-action@v5
        with:
          token: ${{ steps.app.outputs.token }}
  publish:
    needs: release-please
    if: needs.release-please.outputs.paths != '' && needs.release-please.outputs.paths != '[]'
    permissions:
      contents: write # gh release upload in _publish.yml; a called workflow cannot raise this
    strategy:
      matrix:
        path: ${{ fromJSON(needs.release-please.outputs.paths) }}
    uses: ./.github/workflows/_publish.yml
    with:
      path: ${{ matrix.path }}
    secrets: inherit
```

(Corrected in verification: the sketch lacked the `permissions` block on `publish`. With only the workflow-level `contents: read`, the called `_publish.yml` gets a read-only `GITHUB_TOKEN` and `gh release upload` fails; GitHub lets a called workflow only keep or narrow the caller's token permissions. Alternatively mint the App token inside `_publish.yml`.)

Branch ruleset on `main`: require "Repository checks", "VaultComponentsLib CI", "VaultUI CI", "<Catcher> CI"; squash merge only; no direct pushes (release-please works through its own branches and PRs, so it needs no bypass).

### 10.4 How the library is embedded in the other two AddOns' packages

1. **One source:** `addons/VaultComponentsLib/` is both the standalone AddOn (for players and for other authors' optional dependency) and the embed source. `embed.xml` lists its Lua files in load order; the standalone `.toc` lists `embed.xml`; consumers' `.toc` files list `Libs\VaultComponentsLib\embed.xml`. (Whether the library is embedded with LibStub, standalone, or both is an ADR for notes 03, 05 and 12 to settle; this layout supports all three.)
2. **A pin, inside the consumer:** each consumer's `.toc` carries a custom field such as `## X-VaultComponentsLib: 1.4.2`. Custom `X-` fields are readable in game with `C_AddOns.GetAddOnMetadata(addon, "X-VaultComponentsLib")`, so the bug report window can show it too. (`C_AddOns.GetAddOnMetadata` verified in Forever's API docs via `DaylightUI/tools/api.lua`. That `X-` fields are returned on Forever has strong community evidence: the BigWigs loader installed in `_forever_/Interface/AddOns` finds its Forever module through `C_AddOns.GetAddOnMetadata(i, "X-BigWigs-LoadOn-InstanceId")` and similar `X-` fields, and `BigWigs_Forever.toc` declares them. Not tested in game by us. Corrected in verification: was "community knowledge, unverified on Forever".)
3. **Build from the released tag:** `bun scripts/build.ts package VaultUI` reads the pin, extracts `addons/VaultComponentsLib` **at tag `VaultComponentsLib/v1.4.2`** (`git archive`), drops the standalone `.toc`, and copies it to `VaultUI/Libs/VaultComponentsLib/` in the zip. It refuses a pin that is not a released tag. Result: a VaultUI release can only ship a library version that was itself released and tested.
4. **Bumping the pin is a VaultUI change:** after a library release, `release-please.yml` opens a PR per consumer, titled like `fix(vaultui): embed VaultComponentsLib 1.4.2`, using the App token so CI runs. Merging it puts a user-facing commit under `addons/VaultUI/`, so release-please proposes a VaultUI release. Releasing the library therefore **never** changes VaultUI by itself, as the brief requires, and nothing ships until the owner merges.
5. **Development:** `bun run dev:link` symlinks the working-tree library into each consumer's `Libs/` (DaylightVault's `link-lib`), so in game you always run the current code; CI's second test run (10.3) covers the "consumer against library `HEAD`" case.

### 10.5 How the library's LibStub minor tracks releases

LibStub keeps the copy with the highest **minor** number for a given **major** string (note 12); on a tie the copy that loaded first stays. It reads the minor as the **first run of digits** (`tonumber(strmatch(minor, "%d+"))`), so fractions such as `4002.5` are silently cut to `4002` (verified (local): the public-domain `LibStub.lua` in `DaylightUI/Libs/LibStub/`). So every library release needs a strictly higher **integer** minor, and two copies with the same minor must be identical. Derive it from the release version, which release-please writes:

```lua
-- Core/Version.lua (illustrative)
local VERSION = "1.4.2" -- x-release-please-version
local PACKAGED = false -- build.ts rewrites this line to true in release zips
local major, minor, patch = VERSION:match("^(%d+)%.(%d+)%.(%d+)$")
local LIB_MAJOR = "VaultComponentsLib-" .. major -- a new semver major is a new LibStub library
-- 1.4.2 -> 40020 in a release zip, 40025 in a development copy, 40030 for 1.4.3
local LIB_MINOR = (tonumber(minor) * 1000 + tonumber(patch)) * 10 + (PACKAGED and 0 or 5)
```

- Release-please updates `VERSION` in the same PR as the `.toc` and the changelog (`extra-files`), so the code, the TOC and the tag always agree; the TOC check asserts this and that minor and patch stay below 1000. Keep the consumer's `## X-VaultComponentsLib:` pin line outside any `x-release-please` block, or release-please would rewrite it.
- A breaking release (2.0.0) changes the LibStub major string; old consumers keep loading `-1`, new ones `-2`, side by side.
- Between releases the working copy carries the last released version. Without the `PACKAGED` term, a linked development copy and an installed release of the same version would tie, and LibStub would keep whichever loaded first (often the stale one). The `* 10 + 5` slot makes a development copy outrank the release it started from but never the next release. A fraction (`+ 0.5`) would not work, because LibStub drops it. The `PACKAGED` line is the only text the build rewrites; drop the term if the owner prefers zero build-time edits.
- Alternative: the packager's `@project-revision@` (Git commit count) is monotonic on a linear `main` and needs no code, but it only exists in packaged builds and changes on every commit in the repository, including ones that never touched the library. Not recommended.

### 10.6 Store uploads (phase 2, after 1.0, as DaylightVault planned)

- Create each store project by hand (CurseForge, Wago; WoWInterface optional). Put the IDs in the `.toc` (`## X-Curse-Project-ID`, `## X-Wago-ID`, `## X-WoWI-ID`) so the packager finds them.
- In `_publish.yml`, after the GitHub upload: copy the built AddOn folder to `$RUNNER_TEMP/stage/<AddOn>`, `git init` it, commit, tag `v<version>`, write this version's notes (release-please's `--body` output) to a file named in a small staged `.pkgmeta` as `manual-changelog`, then run the packager (pinned to a commit SHA) with `-t <staged folder>`, `-n "<AddOn>-<version>:<version>"` and only `CF_API_TOKEN`, `WAGO_API_TOKEN` (and `WOWI_API_TOKEN`) set. No GitHub token under any of its names (`GH_API_TOKEN`, `GITHUB_API_TOKEN`, `GITHUB_OAUTH`; corrected in verification), so it leaves the GitHub release alone. The staged `.toc` needs no `@project-version@`: release-please already wrote the version, and the packager turns `## Interface: 16001` into game version `1.60.1` itself (verified (source): the interface-to-version conversion in `release.sh`). The Interface `16001` in the staged `.toc` makes it tag the uploads as Forever `1.60.1` on every site. (Design; the staging trick is the workaround named in packager issue #170; untested in CI, so try it on a throwaway project first.)
- Store tokens live in a GitHub Environment (`stores`) whose secrets only `_publish.yml` can read; add required reviewers if uploads should wait for a click.

### 10.7 Bun, hooks and lint-staged

Reuse DaylightVault's Bun TypeScript hooks almost as they are (they are the owner's): `pre-commit` (block secrets, rumdl fix, lint-staged), `commit-msg` (Conventional Commits with VaultUI's scopes), `pre-push` (no pushes to `main`; Biome, rumdl, luacheck, StyLua `--check`, TOC checks). lint-staged entries: Biome for JS/TS/JSON/CSS; `stylua` then `luacheck --no-color` for `*.lua`. Pin `@biomejs/biome` (2.6.11 current), `rumdl` (0.4.1 current; DaylightVault pins 0.2.x), `@johnnymorganz/stylua-bin` (2.7.0), `husky` (9.1.7), `lint-staged` (17.7.0) in `package.json`; `release-please` itself runs only as the Action, so it needs no local install. (verified (API): npm registry, 2026-12-17)

### 10.8 Feasibility flags for this setup

| Item | Verdict | Why |
| --- | --- | --- |
| Independent per-AddOn versions, tags, changelogs, GitHub releases | **doable** | release-please manifest mode does exactly this |
| Forever uploads to CurseForge and Wago | **doable** | Both list Forever 1.60.1; packager v2 supports both |
| Forever uploads to WoWInterface | **partly** | The site supports Forever, but only the packager's unreleased `master` uploads it; pin a SHA after 2026-11-29 or wait for v2.8 |
| Using the packager as the monorepo build system | **risky** | Section 2, "The monorepo problem with the packager" |
| Release PRs passing required checks with the default `GITHUB_TOKEN` | **not doable** | Events from `GITHUB_TOKEN` do not start workflows; a GitHub App (or PAT) is required |
| Cascading library releases into VaultUI automatically | **bad idea** | Contradicts the brief; use explicit embed-bump PRs |
| The error catcher depending on VaultComponentsLib | **risky** | A catcher must work when other AddOns are broken. With LibStub, the **newest** copy of the library wins, wherever it came from, so a buggy library copy shipped by any AddOn would also break the catcher's window. Keep the catcher's core (catching, storing, the bug button) free of the library and use the library only for its window, with a plain fallback. |
| LuaLS type checks against the Forever API | **partly** | Ketho's annotations predate Forever; fill gaps locally |
| Headless tests of Blizzard-frame skinning | **partly** | Possible with our own harness over Blizzard code fetched at CI time; no off-the-shelf tool is reliable yet |

## 11. Terms to correct

Terms from BRIEF.md (and from this note's own brief) that are imprecise for WoW or Lua work, with the term to use:

| Term used | Proper term | Why |
| --- | --- | --- |
| "build" (an AddOn) | **package** (copy, substitute keywords, embed libraries, zip) | Lua AddOns are not compiled; the game loads the `.lua` and `.xml` source files the `.toc` lists. The only "build" step is assembling the zip. (A web analogy: shipping unminified ES modules plus a copy step, not a bundler.) |
| "deployment" (per AddOn) | **release** and **publish** (upload to CurseForge, Wago, WoWInterface, GitHub Releases) | There is no server. Players' AddOn managers (the CurseForge app, WowUp, the Wago app) download the zip into `_forever_/Interface/AddOns`. |
| "TOC token substitution" | **repository keyword substitution** (packager), e.g. `@project-version@` | That is the packager's name for it ([wiki](https://github.com/BigWigsMods/packager/wiki/Repository-Keyword-Substitutions)); the game itself substitutes nothing in a `.toc` except path variables such as `[Family]` and `[Game]` (note 01). |
| "flavour" / "game version" | Game: **game type** (`camelot`, alias `forever`; `WOW_PROJECT_ID`); CurseForge: **flavor** and **game version** (`1.60.1`, type ID `88568`); Wago: **patch** (`supported_forever_patches`); WoWInterface: **game** `Forever` with a **compatible** version | Each system names the same idea differently; the TOC's `## Interface: 16001` is what all the tools read. |
| "optional dependency" (for VaultComponentsLib) | `## OptionalDeps:` affects **load order only**; an **embedded library** is a copy shipped inside each AddOn (`Libs/`), versioned by LibStub; on CurseForge an **optional dependency relation** only shows on the store page and in the app | Three different mechanisms; pick per ADR (notes 03, 05, 12). For packaging, the packager's `externals` and `embedded-libraries` are the embed side, `optional-dependencies` the store side. |
| "the library's version" | the AddOn's **version** (`## Version:`) and, separately, the LibStub **major string** and **minor number** | Players see the first; LibStub only compares the second pair. Section 10.5 ties them together. |
| "package.json" thinking for an AddOn | the **`.toc` file** | The `.toc` holds name, version, dependencies, saved variables and the file list (load order). |

## Open questions

1. **Error catcher name.** It fixes the folder name (and whether it starts with `!` to load first), the release-please component and the tag prefix. Rename after the first release is costly (tags, store slugs, saved variables).
2. **Does the error catcher embed VaultComponentsLib at all?** Section 10.8 recommends keeping its core independent of the library. Owner to confirm.
3. **Embedding model for VaultComponentsLib** (LibStub-embedded, standalone with `## Dependencies`/`OptionalDeps`, or both): an ADR, informed by notes 03, 05 and 12. This note's layout supports all three.
4. **Store presence and timing:** which stores (CurseForge, Wago, WoWInterface), and from which version (DaylightVault planned "after 1.0")? Does VaultComponentsLib get its own store project so other authors can depend on it?
5. **Alpha builds:** BigWigs uploads every push to `master` as an alpha file. Does the owner want alpha uploads, or GitHub-only pre-releases?
6. **Release token:** create a GitHub App in the `V2-VanishsVault` organisation for release-please (recommended) or use a fine-grained PAT? This needs an organisation owner.
7. **Embed-bump PRs:** opened automatically after each library release (recommended), or by hand?
8. **Port `tools/build.py` to Bun TypeScript?** Recommended for a single tooling runtime; Python would also work.
9. **Annotation gaps:** accept Ketho's retail annotations plus a local `types/forever.lua`, or invest in regenerating annotations from Forever's API documentation?
10. To verify before relying on them: `luac5.1 -p` in an actual `ubuntu-latest` run (the package is published for 26.04); release-please with a `!` in a package path; the packager on a staged folder (10.6); an in-game test that `C_AddOns.GetAddOnMetadata` returns our own `X-` field on Forever. (Corrected in verification: LuaLS `--check` exit codes are now settled from source, section 8.2.)

## Sources

Local (read 2026-12-17):

- `~/Developer/Game Mods/DaylightVault/tools/build.py`, `.github/workflows/{_check,_release,lustre-vault,repo}.yml`, `docs/RELEASING.md`, `package.json`, `.luacheckrc`, `.husky/`, `scripts/`, `lib/DaylightVault/DaylightVault.lua`, `tests/hub.lua` (the owner's own work)
- `~/Developer/Game Mods/DaylightUI/tools/api.lua` (run for `GetAddOnMetadata`), `tools/fetch_blizzard.py` and `.github/workflows/test.yml` (read only, not copied)
- `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns` (folder list)
- Local runs: LuaJIT 2.1 and luacheck 1.2.0 on a test file using `goto` and `1LL`

BigWigsMods/packager:

- README: <https://github.com/BigWigsMods/packager>
- `release.sh` and `action.yml` on `master` (commit `8b152ed271`) and at tag `v2.7.0`: <https://github.com/BigWigsMods/packager/blob/master/release.sh>
- Wiki: [Preparing the PackageMeta File](https://github.com/BigWigsMods/packager/wiki/Preparing-the-PackageMeta-File), [GitHub Actions workflow](https://github.com/BigWigsMods/packager/wiki/GitHub-Actions-workflow), [Repository Keyword Substitutions](https://github.com/BigWigsMods/packager/wiki/Repository-Keyword-Substitutions)
- Issues: [#170 monorepos](https://github.com/BigWigsMods/packager/issues/170), [#112 multiple addons in one release](https://github.com/BigWigsMods/packager/issues/112), [#145 mega package](https://github.com/BigWigsMods/packager/issues/145), [#190 skip GitHub release](https://github.com/BigWigsMods/packager/issues/190)
- Commits `7391c8ded0` (Forever support), `a515f75cd5` (WoWInterface Forever uploads), via the GitHub API
- [tullaRange `.pkgmeta`](https://github.com/tullamods/tullaRange/blob/main/.pkgmeta)

Forever on the stores:

- [BigWigsMods/BigWigs_Forever](https://github.com/BigWigsMods/BigWigs_Forever) (`.pkgmeta`, `BigWigs_Forever.toc`, `.github/workflows/build.yml`, `pull_request.yml`)
- [CurseForge: BigWigs Forever](https://www.curseforge.com/wow/addons/bigwigs-forever), [UpQuest Forever](https://www.curseforge.com/wow/addons/upquest-forever), [CurseForge blog: migrate addons from beta to live](https://blog.curseforge.com/wow-forever-migrate-addons-beta-to-live/)
- Wago Addons game data API: <https://addons.wago.io/api/data/game>
- WoWInterface compatible versions API: <https://api.wowinterface.com/addons/compatible.json>
- CurseForge upload API version endpoint (requires a token): <https://wow.curseforge.com/api/game/wow/versions>

release-please and changesets:

- [release-please](https://github.com/googleapis/release-please): `docs/manifest-releaser.md`, `docs/customizing.md`, `schemas/config.json`, `src/updaters/generic.ts`, `src/updaters/default.ts`, `src/strategies/simple.ts`, `src/strategies/base.ts`, `src/util/tag-name.ts`, `src/util/pull-request-title.ts`, `src/manifest.ts`
- [release-please-action](https://github.com/googleapis/release-please-action) README and releases
- [changesets docs](https://github.com/changesets/changesets/tree/main/docs/guide): `beyond-npm.md`, `config.md`, `automating.md`; [manypkg](https://github.com/Thinkmill/manypkg)

GitHub Actions:

- [Workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax) (path filters, concurrency, `queue`)
- [Troubleshooting required status checks](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks)
- [Reuse workflows](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows)
- [Triggering a workflow from a workflow](https://docs.github.com/en/actions/using-workflows/triggering-a-workflow#triggering-a-workflow-from-a-workflow)
- [dorny/paths-filter](https://github.com/dorny/paths-filter), [actions/create-github-app-token](https://github.com/actions/create-github-app-token)

Lua tooling:

- [lunarmodules/luacheck](https://github.com/lunarmodules/luacheck), [BigWigsMods/luacheck](https://github.com/BigWigsMods/luacheck)
- [LuaLS](https://github.com/LuaLS/lua-language-server) and its [usage wiki](https://github.com/LuaLS/LuaLS.github.io/blob/main/src/content/wiki/usage.mdx)
- [Ketho/vscode-wow-api](https://github.com/Ketho/vscode-wow-api)
- [StyLua](https://github.com/JohnnyMorganz/StyLua), [busted](https://github.com/lunarmodules/busted), [leafo/gh-actions-lua](https://github.com/leafo/gh-actions-lua), [wowless](https://github.com/wowless/wowless)
- [LuaJIT extensions](https://luajit.org/extensions.html), [Lua 5.1 reference manual](https://www.lua.org/manual/5.1/manual.html)
- Blizzard `UI.xsd` on the `forever` branch: <https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXML/UI.xsd>
- npm registry entries for `@biomejs/biome`, `rumdl`, `@johnnymorganz/stylua-bin`, `husky`, `lint-staged`, `release-please`, `@changesets/cli`

## Verification

Adversarial fact-check, 2026-12-17. About 30 load-bearing claims were checked against primary sources; corrections in the text are marked "(corrected in verification)".

### What was checked and how

| Claim | How | Result |
| --- | --- | --- |
| Packager releases: `v2` = `v2.7.0` (2026-11-05); Forever support in v2.6.0; WoWInterface Forever only on `master` (`a515f75cd5`, 2026-11-29); `master` head `8b152ed271` | GitHub API: releases, tag objects (`v2` and `v2.7.0` both resolve to commit `01e8631a69`), commit list, `compare/v2.5.1...v2.6.0`, `compare/v2.7.0...master` | Confirmed; v2.6.0 contents now verified, not inferred |
| `16xxx` maps to `forever`; `-g forever` / `camelot`; CurseForge type ID `88568`; WoWInterface game `Forever` only on `master`; v2.7.0 skips Forever for WoWInterface with a warning | `release.sh` at `master` and at `v2.7.0` | Confirmed |
| TOC suffix lists include `_Camelot`, not `_Forever` | `release.sh` on `master` | Confirmed; added what happens without `package-as` |
| Fallback to the next lower or highest known patch, with a warning | CurseForge and Wago version lookups in `release.sh` | Confirmed |
| `@project-revision@` is the commit count; the wiki says "commit hash" | `set_info_git` in `release.sh`; wiki page source | Confirmed |
| Upload token variable names | `release.sh` token loading | Mostly right; `GITHUB_API_TOKEN` was missing (corrected) |
| Issues #170 (open since 2024-07-11) and #190 | GitHub API: issue and comments | Dates and states right; roles in #170 and "documented" in #190 corrected |
| Wago: `forever: ["1.60.1"]`, `supported_forever_patches`, TOC suffixes; WoWInterface: `1.60.1`, game `Forever`, interface `16001`; CurseForge versions API answers 401 without a token | Live public APIs | Confirmed |
| CurseForge blog post (2026-10-25, "Forever live installation") | Fetched the page | Confirmed |
| BigWigs_Forever `.pkgmeta`, `.toc` (16001, `AllowLoadGameType: camelot`, project IDs), workflows, tags `v12.1.13` | Raw files and tags API | Confirmed; `paths-ignore` and the job-level concurrency added |
| tullaRange `.pkgmeta` uses `move-folders` for two AddOn folders | Raw file | Confirmed |
| release-please 17.12.1 (2026-12-14); action v5.0.3, v5 moved to Node 24, README still shows `@v4`; outputs `paths_released`, `<path>--release_created` | GitHub releases API; action README | Confirmed |
| release-please tag format and parser, default PR title, `simple` strategy (`version.txt` not created), whole-file default updater, Generic updater markers, `extra-files` leading `/`, "No user facing commits" skip, `prerelease` only for pre-major or pre-release versions, `force-tag-creation`, `component` | `src/util/tag-name.ts`, `src/util/pull-request-title.ts`, `src/strategies/simple.ts`, `src/updaters/default.ts`, `src/updaters/generic.ts`, `src/strategies/base.ts`, `src/manifest.ts`, `schemas/config.json` on `main` | Confirmed; the `CommitSplit` file location corrected |
| Default visible changelog types | `conventional-changelog-conventionalcommits` 6.1.0 from npm | Confirmed (was "from memory") |
| `GITHUB_TOKEN` events do not trigger workflows | release-please-action README quoting GitHub docs | Confirmed |
| "Allow GitHub Actions to create and approve pull requests" | GitHub docs | Applies to `GITHUB_TOKEN` only (corrected) |
| Path filters: tags not evaluated, 3,000-file and 1,000-commit limits; `concurrency` contexts, case-insensitive groups, `queue: single` / `max`, 100 pending, no `cancel-in-progress` with `max` | GitHub docs, workflow syntax (Markdown article API) | Confirmed |
| Required checks: skipped workflow stays Pending, skipped job is Success, `always()` with `needs` | GitHub docs, troubleshooting required status checks | Confirmed |
| Reusable workflows: ten levels, `secrets: inherit`, secrets only to the direct callee, `env` not propagated, token permissions only narrowed, matrix allowed | GitHub docs, reuse workflows and reusing-workflow-configurations reference | Confirmed; found the release sketch's permission bug (corrected) |
| Pin actions to a full-length SHA | GitHub docs, secure use reference | Confirmed (was "from memory") |
| Tool versions: create-github-app-token v3.4.0 (`client-id` input), paths-filter v4.0.3, luacheck v1.2.0, LuaLS 3.19.4, StyLua v2.7.0, busted v2.3.0, gh-actions-lua v13.1.0, gh-actions-luarocks v6.1.1, Ketho 0.22.3 | GitHub releases API; `action.yml` at v3.4.0 | Confirmed |
| npm: Biome 2.6.11, rumdl 0.4.1, stylua-bin 2.7.0, husky 9.1.7, lint-staged 17.7.0, `@changesets/cli` 3.2.0, `release-please` 17.12.1 | npm registry | Confirmed |
| paths-filter: events supported, `*_files` outputs untrusted | README | Confirmed |
| StyLua `syntax = "Lua51"`, default `All`, `.editorconfig` fallback | README | Confirmed |
| LuaLS `--check_format`; exit code | Changelog; `script/cli/*.lua` | Confirmed; exit code now settled (1 on findings) |
| Ketho annotations: MIT, last commit 2026-06-24, no Forever files, file count | GitHub API: repo, commits, recursive tree | Confirmed except the count (329, not 330) |
| `lua-check` and `lua5.1` on runners | actions/runner-images README (`ubuntu-latest` = 26.04); packages.ubuntu.com; Launchpad API | Filled in (was unverified) |
| LuaJIT and luacheck accept `goto`, `::label::`, `1LL` | Ran LuaJIT 2.1 and luacheck 1.2.0 (`--std lua51`) on a test file here | Confirmed; LuaJIT extensions page confirms the syntax extensions |
| LibStub reads the minor with `tonumber(strmatch(minor, "%d+"))` and keeps the first copy on a tie | `DaylightUI/Libs/LibStub/LibStub.lua` (public domain) | Confirmed |
| `C_AddOns.GetAddOnMetadata` on Forever, and `X-` fields | `luajit tools/api.lua GetAddOnMetadata` in DaylightUI; installed BigWigs loader on the Forever client | API confirmed; `X-` field reads backed by BigWigs' working Forever loader |
| `UI.xsd` on the `forever` branch | HTTP 200 on raw.githubusercontent.com | Confirmed |
| DaylightVault facts (five per-plugin workflows, apt `lua-check luajit`, LuaJIT `loadfile` parse, shared paths, `LustreVault/v*` tag filter, no tags yet, hand-kept `MINOR`, rumdl `^0.2.79`) and DaylightUI's pinned Blizzard fetch | Local files and `git tag` | Confirmed |
| wowless README: pre-alpha, errors "almost certainly" its own, Docker-only development, elune runtime | README | Confirmed |
| Changesets `privatePackages`, manypkg Bun support | Changesets `config.md`; manypkg README | Confirmed |

### What was corrected

1. Summary: "verified here" now covers only the LuaJIT and luacheck behaviour; WoW's rejection rests on the Lua 5.1 grammar.
2. Packager history: the v2.6.0 contents are verified by a GitHub compare, not inferred from dates.
3. Default upload label includes `{nolib}`.
4. `_Forever.toc` gotcha: without `package-as` the packager silently names the package `Name_Forever`.
5. Packager GitHub token: `GITHUB_API_TOKEN` is a third accepted name; all three must be unset to skip the GitHub release. "Documented" changed to a maintainer answer (issue #190). Applied in section 2's token table, the monorepo table and section 10.6.
6. BigWigs_Forever `build.yml`: added `paths-ignore: .github/**` and the job-level concurrency; "identifies itself purely through Interface" limited to what the packager and stores read.
7. Issue #170: who said what (a contributor named the blockers; a member suggested separate `.pkgmeta` files; the reporter called that fragile); the inexact quotation removed.
8. release-please: `CommitSplit` lives in `src/util/commit-split.ts`; default changelog types now sourced.
9. "Allow GitHub Actions to create and approve pull requests" is needed only when `GITHUB_TOKEN` opens the PRs.
10. Reusable workflows: `env` non-propagation now sourced; added the rule that a called workflow cannot widen token permissions.
11. **Release sketch (10.3) bug:** the `publish` job needs `permissions: contents: write`; with the workflow-level `contents: read`, `_publish.yml` could not run `gh release upload`.
12. Section 7.6 SHA pinning now sourced.
13. Section 8.1: apt `lua-check` is 1.2.0 on `ubuntu-latest` (26.04) and 1.1.2 on 24.04.
14. Section 8.2: LuaLS `--check` exits 1 on findings; Ketho's generated annotation files number 329.
15. Section 8.5: `lua5.1` (with `luac5.1`) is packaged for Ubuntu 24.04 and 26.04.
16. Section 10.4: `X-` field evidence upgraded; open question 10 trimmed accordingly.

No verdict in the feasibility tables changed: the corrections affect evidence strength and two operational details (token names and the publish job's permissions), not the recommendation of option (c).

### What remains unverified

- CurseForge pages for BigWigs Forever and UpQuest Forever ("Flavors: Forever", "Game Versions: 1.60.1"): curseforge.com answered 403 to scripted requests; CurseForge type ID `88568` is still known only from the packager source.
- CurseForge project moderation for Forever projects.
- That the game itself accepts a `_Forever.toc` suffix (Wago's data and notes 02 and 04 say so; not tested here).
- Check names of called jobs appearing as `<caller job> / <called job>` (not stated in the docs read).
- Whether a tag created through the Releases API fires a `push` tag event.
- Changesets' tag format for private packages.
- `!` in a release-please package path (CommitSplit does plain prefix matching, so it is likely harmless, but untested).
- The staging recipe for the packager (10.6) and `luac5.1 -p` on a real runner.
- An in-game test of `C_AddOns.GetAddOnMetadata` on our own `X-` field.
- The exact behaviour of `\x`, `\z` and `\u{}` escapes in WoW's Lua (from the Lua 5.1 lexer: the backslash is dropped, not an error; not tested in game).
