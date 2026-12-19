---
name: release-addon
description: "Human-run: walk through releasing one AddOn (VaultComponentsLib, VaultUI, Lightning Bug or VaultUI Media) through its release-please pull request: preflight checks, reviewing the version and changelog, the merge the owner makes, and checking the tag, GitHub release and zip afterwards. Never tags or versions by hand."
disable-model-invocation: true
argument-hint: "[AddOn: VaultComponentsLib | VaultUI | LightningBug | VaultUIMedia]"
---

# Release an AddOn

AddOn to release: **$ARGUMENTS**

Each AddOn is versioned, tagged and released on its own (ADR-0011). Releases are made by **release-please**, never by hand. Only the owner starts this skill, by typing `/release-addon`. `docs/RELEASING.md` holds the full process and one-time setup.

## How releases work here

1. Changes reach `main` through squash-merged pull requests whose titles are Conventional Commits.
2. On every push to `main`, release-please keeps one release pull request open per AddOn with unreleased changes, titled like `chore(release): release VaultUI 0.2.0`. It bumps the `## Version` line in the `.toc` (between the `x-release-please` markers) and the version in the AddOn's `Version.lua`, and updates the AddOn's `CHANGELOG.md`. Before 1.0.0, a `feat` bumps the minor version and versions are pre-releases.
3. Merging that pull request makes release-please tag the commit (`VaultUI/v0.2.0`, `VaultComponentsLib/v0.1.0`, `LightningBug/v0.1.0`, `VaultUIMedia/v0.1.0`) and write the GitHub release. The publish workflow then packages the AddOn and attaches its zip.

So the work here is checking, not making: **never run `git tag`, never create a release with `gh release create`, never edit `## Version` or `Version.lua`, never push to `main`.**

## 1. Identify the AddOn

Find it in `scripts/addons.ts`: folder, release-please component (the tag prefix, without the `!`) and commit scope.

## 2. Find its release pull request

```sh
gh pr list --state open --search 'chore(release) in:title'
```

Open the one for this AddOn and read its diff: the new version, the `.toc` and `Version.lua` changes, and the changelog. If there is none, there is nothing unreleased for this AddOn, or the release workflow has not run.

## 3. Preflight

- The release pull request's checks pass.
- On an up-to-date `main` checkout: `bun run check`, then `bun run build <AddOn>` and look at the zip's file list in `dist/` (no `CLAUDE.md`, contracts or other development files).
- Every module this release enables by default has a passed in-game checklist (`docs/agents/in-game-smoke.md`).
- The changelog reads well for players. If an entry is wrong, edit the changelog text in the release pull request before merging; never change the version by hand.
- Library order: if VaultUI needs a newer VaultComponentsLib than the last library release, release the library first. When VaultUI first goes to the stores, the library goes with it (ADR-0006). VaultUI Media (folder `VaultUI_Media`, component `VaultUIMedia`, scope `media`) needs VaultComponentsLib contract 0.8, so release the library first.

## 4. The merge

Merging the release pull request is the owner's call. Ask for a clear yes. If the owner wants you to run it, `gh pr merge` asks for permission first.

## 5. After the merge

```sh
gh release view '<Component>/v<version>'
gh run list --workflow release-please.yml --limit 3
```

Check the tag exists, the release has its notes, and the zip is attached. Store uploads (CurseForge, Wago, WoWInterface) come later and stay with the owner.

## 6. Record

Add a work log entry: AddOn, version, tag, anything that went wrong.
