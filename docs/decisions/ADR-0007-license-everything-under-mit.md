# ADR-0007: License everything under MIT

- **Status:** Superseded by ADR-0024
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0002, ADR-0009, [research 04](../research/04-ellesmereui-and-ui-suites.md), [research 13](../research/13-monorepo-and-release-tooling.md)

## Context

The repository is public on GitHub under the V2-VanishsVault organization. VaultComponentsLib exists so other authors can build on it, and a restrictive license would stop them. DaylightUI and EllesmereUI are "all rights reserved" (source-available); ElvUI forbids AI use of its repository. The owner's earlier DaylightVault used MIT.

## Decision

We will license the whole repository, and every AddOn released from it, under the **MIT License**, copyright **DreamScape Visionery, LLC**.

- One `LICENSE` file at the repository root. The build copies it into every released zip.
- Third-party code we embed (for example LibStub, which is public domain) keeps its own license file next to it under `libs/`.
- Every contributor's code is accepted under MIT; the pull request template says so.

## Consequences

- Anyone may use, modify, fork and embed the code, including in closed-source AddOns, as long as they keep the notice.
- MIT does not change what we may take from others: code and text from DaylightUI, EllesmereUI, ElvUI, BugGrabber, Blizzard and wowforeverguides.com are still never copied (ADR-0002, ADR-0009).

## Alternatives considered

- **MIT library, GPL-3.0 suite:** forks of VaultUI and Lightning Bug would have to stay open, at the cost of two licenses to explain.
- **All rights reserved:** other authors could not legally embed or fork the library, which defeats its purpose.
