# ADR-0001: Record architecture decisions

- **Status:** Accepted
- **Date:** 2026-12-16
- **Decided by:** Owner (asked for ADRs); agent (format and numbering)

## Context

VaultUI is a long project, built by the owner together with AI agents across many sessions that can stop at any time. Decisions made in one session must survive into the next, with the reasons behind them, or later work will undo them or argue them again.

The owner asked for every decision, theirs or an agent's, to be an Architecture Decision Record in `docs/decisions/`, "named ADR-x where x is the next number in sequence".

## Decision

1. Every decision that shapes the architecture, the public API, the tooling, the process or the scope gets an ADR in `docs/decisions/`.
2. Files are named `ADR-NNNN-short-title.md`, numbered in sequence with **four digits** (`ADR-0001`, `ADR-0002`, ...).
3. Each ADR uses [`TEMPLATE.md`](TEMPLATE.md): status, date, who decided, context, decision, consequences, and the alternatives that were considered and why they lost.
4. **Status** is one of: `Proposed` (an agent's recommendation awaiting the owner), `Accepted`, `Rejected`, `Deprecated`, or `Superseded by ADR-NNNN`.
5. **Decided by** says whether the owner made the call, an agent made it and the owner approved it, or an agent made it on its own (low-risk, reversible calls). The owner can overturn any agent decision with a new ADR.
6. An accepted ADR is not rewritten. To change a decision, write a new ADR that supersedes it and set the old one's status to `Superseded by ADR-NNNN`. Typos and broken links may be fixed in place.
7. [`README.md`](README.md) in this folder lists every ADR with its status, so agents and people can find them at a glance.

## Consequences

- Agents read `docs/decisions/` before changing anything the ADRs cover, and add an ADR when they make a new decision (see `AGENTS.md`).
- Some extra writing for every decision. Worth it: the reasons are the part that gets lost.

## Alternatives considered

- **`ADR-1`, `ADR-2` (no padding)**, as the owner first wrote it. File browsers and `ls` sort `ADR-10` before `ADR-2`, so the list reads out of order once there are ten. Four digits is the common convention (Michael Nygard's original ADR format, adr-tools, MADR) and keeps the order right up to 9999. Same idea as the owner's, padded.
- **Decisions in a single DECISIONS.md.** Harder to link to one decision, and merge conflicts when two branches add decisions.
- **Decisions only in pull request descriptions.** Lost to anyone reading the repository rather than GitHub, including agents.
