# ADR-0034: Public API versioning and deprecation policy

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (the policy, the windows, the notices). Agent, within that decision: the wording, the definition of a breaking change, the ledger and check design
- **Related:** ADR-0006, ADR-0008, ADR-0011, ADR-0012, ADR-0013, ADR-0014, ADR-0016, ADR-0017, ADR-0033, ADR-0035, ADR-0036, [research 12](../research/12-plugin-architecture-lua.md)

## Context

VaultUI is meant to host plugins written by other people, and VaultComponentsLib is meant to be used by other AddOns (ADR-0006, ADR-0012). Those authors build on what we expose. If we change it without warning, their AddOns break for players, and players blame whichever AddOn shows the error.

Today the surfaces are versioned loosely:

- VaultComponentsLib has one contract number for everything (0.5) and one LibStub major, `VaultComponentsLib-1.0`. `VCL.AtLeast("x.y.z")` checks the release version.
- VaultUI's plugin kernel has contract 0.1. A plugin passes `needs = { major, minor }` to `VaultUI.Register`, and the kernel rejects any other major. A plugin's `.toc` must declare `## X-VaultUI-Plugin: 1`.
- Nothing says what counts as a breaking change, how long an old API keeps working, or how authors hear about a change.

WoW adds two facts. A player can run a plugin that has not been updated for years. And there is no package manager: each AddOn carries the code it was written against, so we cannot ask anyone to "upgrade a dependency".

## Decision

We will version each public surface on its own, keep old majors working side by side for a fixed window, and announce every deprecation in the same places on the same schedule.

### When it applies

- The policy applies to each public surface from its 1.0, which is go-live. A surface reaches 1.0 on its own; the plugin API and the VCL contracts reach 1.0 in PLAN Phase 8.
- **0.x is exempt.** Breaking changes are allowed before 1.0. Each one is still announced, with migration notes, in the AddOn's changelog. The changelog is written by release-please from Conventional Commits (ADR-0011), so the migration note goes in the commit: a `!` after the type and a `BREAKING CHANGE:` footer that says what changed and what to use instead. release-please copies that footer into the changelog. The same rule applies after 1.0.

### What is public

- **Public surface** is anything a plugin or another AddOn can call or rely on:
  - functions and fields on the public tables (`VaultUI`, the plugin handle, `VCL` and its sub-tables);
  - named commands (ADR-0008);
  - events and messages we send, and their payloads;
  - the shapes of settings a plugin reads or writes;
  - the contract files (`contracts/*.lua`);
  - recipe, token, style and gradient names;
  - `.toc` fields we read (`X-VaultUI-Plugin` and any field this ADR adds).
- **Everything else is internal:** anything on the private namespace `ns`, and anything marked `---@private` in a contract. Plugins must not rely on it. It can change in any release without notice.
- Lightning Bug exposes no surface to other AddOns today. If it gains one, the same rules apply.

### One version per surface

- Each surface has its own semantic version, `major.minor.patch`. The first surfaces:

| Surface | AddOn | Covers |
| --- | --- | --- |
| Plugins | VaultUI | `VaultUI.Register`, the plugin handle, hook points, plugin settings shapes |
| Commands (VaultUI) | VaultUI | VaultUI's named commands and their arguments |
| Commands (VCL) | VaultComponentsLib | VaultComponentsLib's named commands and their arguments |
| Components | VaultComponentsLib | components, their options tables and recipes |
| Tokens | VaultComponentsLib | token, style and theme names, palette and color helpers |
| Paint | VaultComponentsLib | `VCL.Paint`, `VCL.Gradient`, gradient ids and techniques, textures |

- Each surface belongs to one AddOn. Its version and its deprecation ledger live in that AddOn's contract, so a surface's version only moves when its own AddOn releases (the AddOns release on their own, ADR-0011). That is why the commands are two surfaces, one per AddOn.
- The list can grow. Adding or splitting a surface is noted in the changelog and the contract; it is not itself breaking.
- **Breaking** means a plugin written against the old version can stop working or behave differently: removing or renaming a function, field, command, event, token, recipe or id; changing the order, meaning or type of arguments or returns; accepting less input than before; changing an event payload; changing a settings shape without a migration; changing documented behavior. A breaking change needs a new major.
- **Not breaking** (minor): new functions, new optional arguments, new tokens or ids, new events. **Patch:** fixes that bring behavior back in line with the contract.
- Token values, colors and the look are not part of the surface. Names are.
- The LibStub major stays `VaultComponentsLib-1.0`. LibStub's minor only decides which loaded copy wins; surface versions live inside the library.

### Majors side by side

- A breaking change ships as a new major **beside** the old one. Both work until the old one's end of support.
- Plugins ask for a major explicitly: the existing `needs = { 1, 0 }` in `VaultUI.Register`, which will select a major instead of rejecting it, and for other surfaces a method on the plugin handle, for example `vault:API("Commands", 1)`. The `VaultUI` global keeps its four members (ADR-0012). `VCL.AtLeast` stays for minimum-release checks; a per-surface request for VCL is added on `VCL` with a matching spelling. The exact names are chosen when the helper is built (PLAN Phase 8).
- A plugin may also declare the majors it uses in its `.toc`, in an `X-` field. The name is chosen with the helper; reusing `X-VaultUI-Plugin` as the Plugins major is one option.
- **An old major is an adapter over the new implementation, not a fork.** It translates old calls into new ones. There is one implementation to fix, and old plugins get the fixes.

### Changes to ADR-0012

ADR-0012 set out the plugin API's versioning. This ADR changes two parts of it and keeps a third:

- **When 1.0 comes.** ADR-0012 said the plugin API becomes 1.0 at the first public release. It now becomes 1.0 at go-live (PLAN Phase 8). The first public releases (PLAN Phases 3 and 4) stay on 0.x.
- **What `needs` does.** Under ADR-0012 the kernel rejects a plugin that asks for another major (today's `checkNeeds` in `Core/Kernel.lua`). From 1.0, `needs` selects a supported major, and only a major that is unknown or past its end of support is rejected.
- **The global stays sealed with four members** (`Register`, `Version`, `Has`, `Each`). Per-surface requests go on the plugin handle, not on the `VaultUI` global.

The rest of ADR-0012 stands. Its index row points here.

### Deprecation

Every deprecated item is marked in three places:

- **The contract:** `---@deprecated` with the replacement, the version it was deprecated in, and when it may be removed (the ledger's date and minor). LuaLS then strikes it through in the author's editor.
- **The changelog and a migration guide:** the release that deprecates it says so, and links a migration guide on vanishsvault.com/learn (ADR-0036).
- **At run time:** a warning once per session, per plugin and per API. It shows only in developer mode, and Lightning Bug records it when installed. Ordinary players never see it.

A deprecation ledger beside each contract feeds the check below and the calendar in ADR-0036. It is one machine-readable list of deprecated items. Each entry has:

- `surface`, `since` (the surface version that deprecated it), `replacement` and `guide` (the migration guide link);
- `removableAfter`: a date at least 6 months after the notice;
- `removableFromMinor`: the surface minor from which it may be removed, at least `since` plus two minors;
- `forcedBy`, only for the Blizzard exception below: the reason, and where the owner's approval is recorded.

### Support window

- An old major or deprecated item keeps working for **at least 6 months or two minor releases of its surface after the deprecation notice, whichever is longer**.
- In the ledger, an item may be removed only when both hold: `removableAfter` has passed and the surface's current minor is at or above `removableFromMinor`.
- **Exception:** a change Blizzard forces (a client patch, new secret values, new taint rules) may shorten the window. The owner approves each shortened window, and the release notes record that approval and the reason. The window is never shorter than 30 days, unless the client change has already broken the item. The ledger entry carries `forcedBy`, and the notice says why and gives as much warning as we can.

### Notices

- **When:** at deprecation; reminders 90, 30 and 7 days before end of support; a final notice at removal.
- **Where, in this order:**
  1. The deprecation calendar on vanishsvault.com/learn, with an RSS or Atom feed (ADR-0036).
  2. GitHub release notes and a pinned GitHub Discussion.
  3. An opt-in newsletter for plugin developers.
  4. Discord `#api-changes`, set up so other servers can follow it.
- **Players** get a plain-language notice when a plugin they have installed will stop working: which plugin, when, and that its author needs to update it. It names no API.

### Enforcement

- Contract tests for every supported major keep running in CI until that major's end of support.
- Removal happens only in a release that meets both of the ledger's conditions (`removableAfter` and `removableFromMinor`), or the `forcedBy` floor.
- A CI check fails when a `---@deprecated` item has no ledger entry, no replacement or no guide; when the contract and the ledger disagree; or when an item is removed before both `removableAfter` has passed and the surface has reached `removableFromMinor`. An entry with `forcedBy` is checked against the 30-day floor instead, from its `since` release date, unless `forcedBy` says the client already broke it.

## Consequences

- Plugin authors can rely on a surface for at least 6 months after any notice, and they hear about changes in predictable places.
- We carry adapters and their tests for each old major during the window. That is real work, and a reason to break rarely.
- We must build before 1.0: the deprecation helper, a developer-mode setting, the ledger, the CI check, per-surface version requests on the plugin handle, and the `.toc` field. These are PLAN Phase 8 items.
- VaultComponentsLib's single contract number will split into per-surface numbers. Until 1.0, the current contract number keeps working as today.
- Attributing a warning to the calling plugin is easy for the plugin handle (it knows its plugin). For global `VCL` calls it needs the call stack, which costs time, so it happens only in developer mode.
- Gradient ids join the Paint surface. Cutting the sampler further (ADR-0033) is free before 1.0 and follows this policy after.
- The calendar, the feed, the newsletter and the Discord channel need someone to keep them current. The ledger makes the calendar and feed automatic; the reminders and the other channels are owner work.

## Alternatives considered

- **No versioning, fix plugins as they break:** cheap for us, costly for every author and player. Abandoned plugins would simply break.
- **Bump the LibStub major per library (`VaultComponentsLib-2.0`):** the common WoW pattern. It loads two whole copies of the library side by side, forks every fix, and breaks everything at once even when one function changed.
- **Global breaking releases (one version for everything):** simpler to explain, but one change in Paint would force every plugin to re-check against everything.
- **Shorter windows (one minor release, or 3 months):** less upkeep, but many plugin authors update only a few times a year, and players run old plugins long after.
