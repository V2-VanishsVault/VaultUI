# ADR-0006: Ship VaultComponentsLib as a standalone AddOn

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0011, ADR-0013, ADR-0014, [research 12](../research/12-plugin-architecture-lua.md), [research 13](../research/13-monorepo-and-release-tooling.md), [research 15](../research/15-standardui-prior-art-review.md)

## Context

The brief asks for other AddOn authors to be able to use VaultComponentsLib "as an optional dependency", picking up VaultUI's look when VaultUI is installed. WoW has three different mechanisms behind that phrase:

- `## Dependencies:` makes the game load another AddOn first and refuse to load without it.
- `## OptionalDeps:` only changes **load order**; it does not install or load anything.
- An **embedded library** is a copy shipped inside each AddOn's `Libs/` folder. LibStub keeps the copy with the highest version at runtime.

Embedding is the classic model for small libraries, but it is hard for a UI library: a newer copy has to upgrade live widgets in place, every copy's art lives under a different AddOn folder, and many copies ship in many zips (research 15, section 6.5).

## Decision

We will ship VaultComponentsLib as **one standalone AddOn** that players install once.

- Folder and `.toc`: `VaultComponentsLib/VaultComponentsLib.toc`. Its art lives at the fixed path `Interface\AddOns\VaultComponentsLib\Media\`.
- VaultUI declares `## Dependencies: VaultComponentsLib`.
- Lightning Bug declares only `## OptionalDeps: VaultComponentsLib` and must work without it (ADR-0014).
- Third-party AddOns declare `## Dependencies: VaultComponentsLib`, or `## OptionalDeps: VaultComponentsLib` with their own fallback when it is missing. On CurseForge and Wago they add a "required dependency" relation, so the CurseForge app installs the library automatically.
- The library also registers itself with LibStub as `VaultComponentsLib-1.0`, so code can find it with `LibStub("VaultComponentsLib-1.0", true)` and a later switch to embedding changes nothing for callers. LibStub's minor number is computed from the release version (research 13, section 10.5).
- Consumers that need a minimum library version check `lib.VERSION` at load and show one clear message if it is too old.
- When VaultUI is present it registers the **global style**, so every VaultComponentsLib widget, including other authors' widgets, takes VaultUI's look. Without VaultUI, a widget uses its host's own fallback style, or the library's neutral Base style.

## Consequences

- One copy in memory, one media path, no in-place widget upgrades to engineer.
- Players who install a third-party AddOn by hand must also install the library. Store relations cover app users.
- **To verify:** that CurseForge, Wago and WoWInterface offer dependency relations for the Forever flavour and that their apps (and WowUp) install them. VaultComponentsLib must reach every store no later than the first VaultUI store release.
- Library releases are independent of VaultUI releases (ADR-0011), so VaultUI must state and check the minimum library version it needs.
- Embedding stays possible: it needs a new ADR after the library's contract reaches 1.0.

## Alternatives considered

- **Embedded LibStub copy:** the usual WoW library model, nothing extra to install, but live-widget upgrades and per-copy media paths make it the hardest option to get right.
- **Both from day one:** carries all the embedding complexity immediately.
