# ADR-0026: An AddOn's CI also runs when code its specs load changes

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent (reversible, low risk)
- **Related:** ADR-0011, ADR-0017, ADR-0023

## Context

Each AddOn has its own workflow, and `scripts/affected.ts` runs it only when the change touches that AddOn's folder, its test folder, its workflow, or a shared path (ADR-0011).

Building ADR-0023 showed that this misses real breakage:

- VaultUI's specs boot VaultComponentsLib, and so do some of Lightning Bug's. Changing the library's palette broke a VaultUI spec, but CI would only have run the library's checks.
- VaultComponentsLib's specs read the V2 palette copies in `tools/v2-palette/` at test time, and `scripts/palette.ts` generates its `Palette.lua`. Neither path re-ran its CI.
- No workflow ran `bun run check:palette`, so a stale `Palette.lua` could merge.

## Decision

- **We will list, per AddOn, the extra paths that can break its checks.** `scripts/addons.ts` gives each AddOn an optional `extraPaths`, and `scripts/affected.ts` counts them as the AddOn's own.
  - VaultComponentsLib: `tools/v2-palette/` and `scripts/palette.ts`.
  - VaultUI and Lightning Bug: `addons/VaultComponentsLib/` and the same two palette paths.
- **The Repository workflow runs `bun run check:palette`** on every pull request and push to `main`.
- When an AddOn's specs start loading another AddOn, or reading a file outside its folders, add that path to its `extraPaths` in the same change.

## Consequences

- A library change re-runs the checks of every AddOn whose specs use the library, so breakage shows on the pull request that causes it.
- Library changes cost more CI minutes: three AddOn workflows instead of one.
- `extraPaths` is kept by hand. A missing entry fails open, as before: CI skips the checks, and the full `bun run check` before merging still catches it.

## Alternatives considered

- **Add the paths to `SHARED_PATHS`:** re-runs every AddOn's checks, even those that never load the library.
- **Work out what specs load from `tests/lib/harness.lua` calls:** precise, but fragile to parse and more code than a short list.
