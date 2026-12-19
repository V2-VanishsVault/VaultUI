# ADR-0037: Keep the full V2 gradient packs out of the repository

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (keep the full packs out of the public repository; commit only the picked gradients). Agent, within that decision: the file layout, the commands and the checks
- **Related:** ADR-0024, ADR-0033 (this ADR amends its "Source copies" part), ADR-0034, [research 16](../research/16-textures-gradients-animation.md)

## Context

ADR-0033 ships a sampler of the owner's six paid V2 gradient packs: at most 6 gradients per group, 668 of 2,183. But it kept full copies of every pack in `tools/v2-gradients/`: each pack's design-token JSON (all 2,183 CSS values) and its whole stylesheet. Those files are the paid product. ADR-0033 left open whether a public repository may carry them, and release was blocked on that question.

The repository has no commits yet, so nothing has been published. The owner decided: trim the repository. The full packs stay in the owner's private catalog (in the `vanishs-vault` repository). The public repository holds only the gradients that ship.

The build needs very little from the packs: each picked gradient's CSS value and kind, and each pack's count for the Lua header. The picker (`gradients:pick`) is the only step that needs every gradient and every stylesheet, and only the owner runs it.

## Decision

We will read the full packs only from the owner's catalog, and commit only what the AddOn build needs.

### Where the catalog is

The scripts look for the catalog in this order:

1. `--catalog <dir>`;
2. the `V2_GRADIENTS_CATALOG` environment variable;
3. the default, `~/Developer/vanishs-vault/products/design-products/catalog` under the home folder of whoever runs the script.

Each pack's files are read in place (`<catalog>/<pack>/dist/<pack>/`). Nothing is copied from the catalog except each pack's license. When a command needs the catalog and finds none, it fails with a message that names the folder it tried and all three ways to give one.

### What is committed in `tools/v2-gradients/`

| File | What it is |
| --- | --- |
| `picks.json` | The ids that ship, by pack and group. Unchanged shape; editable by hand |
| `sampler.json` | Generated. Per pack: its total gradient count, and per picked group, each picked gradient's name, CSS value and kind, in `picks.json` order. Nothing about unpicked gradients except the counts |
| `LICENSE.<pack>.md` | Each pack's license, copied from the catalog. They ship in the AddOn anyway |
| `README.md`, `NOTICE.md` | What the folder is and its licenses |

`bun run check:gradients` refuses any other file in the folder. That allow-list is the guard that stops the full packs from being added back. The check also refuses any field in `sampler.json` or `picks.json` beyond the known ones, so pack data cannot ride inside an allowed file either. Every build rewrites both files with only their known fields. `.gitignore` also ignores `tools/v2-gradients/*.css` and `tools/v2-gradients/v2-*.json` as a second guard; the check is the real one. macOS's `.DS_Store` is allowed, because `.gitignore` keeps it out of Git.

### The commands

- `bun run gradients:pick --max 6 [--preview <file>] [--catalog <dir>]` runs the picker over the catalog. It writes `picks.json` and `sampler.json`, copies the licenses and writes the Lua.
- `bun run gradients:build [--catalog <dir>]` needs the catalog. It refreshes `sampler.json` from `picks.json` and the catalog, naming every picked id the catalog lacks, and refreshes the license copies. Then it writes the Lua from `sampler.json`.
- `bun run gradients:build --offline` writes the Lua from the committed `sampler.json` alone. It is for contributors without the catalog. We chose an explicit flag over falling back quietly: a build that silently skips the catalog could hide a stale `sampler.json` on the owner's machine. An offline build cannot add a pick, because `sampler.json` has no value for it; it fails and names the id.
- `bun run check:gradients` runs in CI and needs no catalog. It fails when `sampler.json` and `picks.json` differ (membership, group or order, naming the ids), when a group holds more than 6, when a sampled value does not parse or its kind is wrong, when the Lua is stale against `sampler.json`, when a license copy differs, when a `NOTICE.md` is missing, when `sampler.json` or `picks.json` holds a field beyond the known ones, or when the folder holds a file outside the allow-list. When it finds a catalog, it also checks `sampler.json` and the licenses against it.
- `bun run gradients:sync` is removed: its job, copying the packs into the repository, is gone. The tooling is before 1.0 and only the owner used it, so there is no deprecation window (ADR-0034 starts at 1.0).

### Tests

Tests that need the full packs skip, with a message, where no catalog is found: every one of the 2,183 gradients parses, the error bound holds over every pack gradient, the port matches DisplayVault's 838 picks exactly, and the preview. The owner's machine runs them. Everything else runs in CI on a small synthetic catalog built in a temporary folder, or on the committed `sampler.json`.

### What this changes in ADR-0033

Only its "Source copies" bullet: `tools/v2-gradients/` no longer holds each pack's JSON and stylesheet, and `gradients:sync` is gone. The sampler, the picker, the limit of 6, `picks.json` and the AddOn data are unchanged. The generated Lua is byte for byte the same. ADR-0033 is not edited; this ADR amends it.

## Consequences

- The public repository holds 668 gradient values (the ones that also ship in the AddOn), not 2,183, and no stylesheet. The repository question ADR-0033 left open is closed, and release is no longer blocked on it.
- CI and contributors never need the catalog. `bun run check` passes without it; the catalog-only tests show as skipped.
- Changing the selection (re-picking, or adding a hand-picked id) needs the catalog, so only the owner can do it. Removing an id by hand needs it too, because `sampler.json` must be refreshed; the check names the id until then.
- After a pack update in the catalog, `bun run gradients:build` refreshes `sampler.json`. On the owner's machine, `check:gradients` reports a `sampler.json` that no longer matches the catalog.
- The parser test over every pack gradient, the error-bound test and the 838-pick match no longer run in CI. They run wherever the catalog is, so the owner should run `bun run check` locally before a release.
- Owner action: none to adopt it. The full pack files were deleted from `tools/v2-gradients/` only after each was confirmed byte-identical to the catalog's copy.

## Alternatives considered

- **Keep the full copies in the repository (ADR-0033 as written):** puts every paid gradient and stylesheet in a public repository.
- **A private Git submodule or a separate private repository for the packs:** adds access setup for CI and contributors, for files only the picker needs.
- **Commit only `picks.json` and require the catalog to build:** CI and contributors could not build or check the Lua at all.
- **Fall back to offline automatically when no catalog is found:** simpler to type, but on the owner's machine a moved catalog would silently build from an old `sampler.json`. The explicit `--offline` flag makes the choice visible.
- **Keep `gradients:sync` and deprecate it:** nothing would remain for it to do, and the tooling is before 1.0.
