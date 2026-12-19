# ADR-0004: Target WoW: Forever only, behind a client seam

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0006, ADR-0011, [research 01](../research/01-wow-forever-platform.md), [research 04](../research/04-ellesmereui-and-ui-suites.md), [research 15](../research/15-standardui-prior-art-review.md)

## Context

WoW: Forever runs Classic content on the modern client: roughly the retail 12.1.5 API, Interface `16001`, game type `camelot` (alias `forever`). `WOW_PROJECT_ID` is `WOW_PROJECT_CAMELOT` (18), so a check for `WOW_PROJECT_MAINLINE` returns false on Forever.

The brief mentioned EllesmereUI as supporting "all WoW versions". That is not correct: EllesmereUI ships only for Midnight retail and Forever, the two clients on the 12.x API. Classic-era clients run a different, older API and would be a separate project. StandardUI, the ancestor of VaultComponentsLib, planned Retail, Classic and Forever, which would triple the test matrix for no goal in the brief.

## Decision

We will support **WoW: Forever only**, and keep every client difference behind one seam so Midnight retail can be added later.

- Each AddOn ships one plain `.toc` (for example `VaultUI.toc`, no `_Forever` suffix) with `## Interface: 16001`.
- Code detects the client with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`, never with `WOW_PROJECT_MAINLINE`.
- On any other client, each AddOn prints one clear message and does not start.
- Every call whose name, arguments or availability could differ between Forever and retail goes through a `Client` module. Nothing else may branch on the client. VaultComponentsLib owns it (`Core/Client.lua`) and VaultUI uses the library's; Lightning Bug keeps its own small copy because it must not depend on the library (ADR-0014).
- Each Forever patch that changes the Interface number gets a one-line release per AddOn.

## Consequences

- One client to test, one set of API docs to pin (ADR-0018), one store flavour (Forever `1.60.1`).
- Adding Midnight retail later means a `_Mainline.toc` (or a second Interface value), a branch in each `Client` module, and a second CI test target. That needs its own ADR.
- Players on retail or Classic will see the AddOns as out of date or disabled. This is intended.

## Alternatives considered

- **Forever and Midnight retail from v1:** doubles testing (two clients, different spell data and content) while the foundation is still moving.
- **Forever only, no seam:** cheaper today, but client checks scattered through the code would make a later port a rewrite.
- **Every client, StandardUI's plan:** not doable within this project's scope (technically possible, but it triples the test matrix and the asset probes).
