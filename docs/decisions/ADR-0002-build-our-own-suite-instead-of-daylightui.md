# ADR-0002: Build our own UI suite instead of extending DaylightUI

- **Status:** Accepted
- **Date:** 2026-12-16
- **Decided by:** Owner
- **Related:** [BRIEF.md](../plan/BRIEF.md), [03-daylightui-study.md](../research/03-daylightui-study.md)

## Context

Until now the owner built plugins for DaylightUI, a third-party UI suite for WoW: Forever, in the DaylightVault monorepo. That work kept running into DaylightUI's limits: features plugins needed (such as nested plugin families) had to be sent upstream as pull requests, and in the meantime plugins leaned on DaylightUI internals that can change in any update. The owner wants full control over the look, the plugin model and the roadmap.

## Decision

We build our own suite, **VaultUI**, with its own component library (**VaultComponentsLib**) and error catcher, in a new monorepo. DaylightUI is no longer a target or a dependency.

- DaylightUI and EllesmereUI are **inspiration only**: we study how they behave and look, and write our own code, art and text. DaylightUI is source-available, not open source; copying from it is not allowed.
- The owner's own prior work is reusable and is treated as prior art:
  - DaylightVault's repository tooling (build script, per-addon workflows, Bun husky hooks, commit-message validator, dev-link script).
  - The StandardUI draft spec and contracts (component model, tokens, recipes), which VaultComponentsLib evolves from.
  - The experimental `!BugVault` catcher code.
- DaylightVault and the DaylightUI fork are no longer developed. Whether to archive those repositories is the owner's call, outside this project.

## Consequences

- We take on everything DaylightUI gave for free: unit frames, action bars, options UI, profiles, movers. The plan has to phase this work; VaultUI will not match DaylightUI's breadth on day one.
- No upstream dependency: our plugin API can offer what plugins need without waiting on someone else.
- Players moving from DaylightUI need a reason to switch; the plan should consider import of comparable settings where it's cheap, and coexistence where it isn't.

## Alternatives considered

- **Keep building DaylightUI plugins.** Rejected by the owner: too constrained, and dependent on upstream pull requests and internals.
- **Fork DaylightUI and diverge.** Not allowed by its license (source-available), and it would inherit an architecture we didn't design.
