# ADR-0003: Name the error catcher Lightning Bug

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0011, ADR-0014, [research 11](../research/11-error-catcher-naming.md), [research 10](../research/10-error-catcher-technical.md)

## Context

The error catcher needs a name before anything else can be built: the name fixes the AddOn folder, the `.toc` file, the SavedVariables table, the slash commands, the release tag prefix and the store slugs. Renaming after the first release is expensive. Players lose their saved data, tags and store pages split, and other AddOns that check for it break.

The obvious names are taken: BugGrabber, BugSack, Bugsy, Bugger, Swatter and "Bug Catcher" all exist. Research 11 checked a shortlist against CurseForge, Wago, WoWInterface and GitHub. "Vault" names were rejected for this AddOn because WoW players read "vault" as the Great Vault, which hurts search.

## Decision

We will name the error catcher **Lightning Bug**. A lightning bug is a firefly: a bug that glows, which is exactly the AddOn's icon.

| Item | Value |
| --- | --- |
| Display name (`## Title`) | Lightning Bug |
| AddOn folder and `.toc` | `!LightningBug/!LightningBug.toc` (the `!` sorts first, so it loads before most AddOns, see ADR-0014) |
| Repository path | `addons/!LightningBug/` |
| SavedVariables | `LightningBugDB` |
| Slash commands | `/lightningbug`, `/lbug` |
| Release-please component and tag prefix | `LightningBug` → tags `LightningBug/v0.1.0` |
| Conventional Commit scope | `lbug` |
| Lua namespace in code | the private AddOn table `ns`; no global except what ADR-0014 allows |

## Consequences

- The name is fixed from the first commit; changing it later needs a new ADR and a SavedVariables migration.
- **Owner action:** reserve "Lightning Bug" on CurseForge and Wago (and WoWInterface if wanted) before the first public release. Store projects can only be created by hand.
- **To verify:** release-please must accept a `!` in a package path. If it does not, the fallback is to keep the repository folder as `addons/LightningBug/` and have the build and dev-link scripts install it as `!LightningBug`. Test this with a dry run before the first release.

## Alternatives considered

- **Glowbug:** same idea, slightly less clear that it catches bugs.
- **Firebug:** recalls the famous Firefox developer tool, which could confuse.
- **BugVault:** the prototype's working name; weak for search ("vault") and not distinctive.
- **Firefly:** generic and widely used outside WoW.
