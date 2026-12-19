---
name: record-decision
description: "Write a new Architecture Decision Record (ADR) in docs/decisions from TEMPLATE.md with the next four-digit number, and add it to the ADR index in the same change. Use whenever the owner or an agent decides something about architecture, public API, tooling, process or scope, when an accepted ADR must be superseded, and when the owner overturns or approves an agent's decision."
argument-hint: "[short title]"
---

# Record a decision

Decision to record: **$ARGUMENTS**

Every decision, the owner's or an agent's, is an ADR ([ADR-0001](../../../docs/decisions/ADR-0001-record-architecture-decisions.md)). The reasons are the part that gets lost between sessions, so write them down.

## 1. Check it is new

- Read `docs/decisions/README.md`. If an accepted ADR already covers this, do not re-argue it: either follow it, or write a new ADR that **supersedes** it (step 5).
- Find the research behind the decision in `docs/research/README.md`.

## 2. Take the next number

The next number is the highest in the index plus one, four digits. Also list the folder, in case a parallel change already took a number:

```sh
ls docs/decisions/ADR-*.md | tail -n 3
```

## 3. Write the file

Copy `docs/decisions/TEMPLATE.md` to `docs/decisions/ADR-NNNN-short-title.md` (lower-case words, hyphens). Fill in:

- **Status:** `Proposed` when an agent recommends and the owner has not answered yet; `Accepted` when the owner decided, or when an agent made a low-risk, reversible call within the brief.
- **Date:** today, `YYYY-MM-DD`.
- **Decided by:** `Owner`, `Agent, approved by owner`, or `Agent (reversible, low risk)`. If the owner chose against an agent's recommendation, say so and record the recommendation under Alternatives.
- **Related:** other ADRs and research notes, as relative links.
- **Context:** the situation and the forces, with WoW and Lua terms defined on first use. Cite research notes.
- **Decision:** "We will ..." sentences with the details someone needs to follow it.
- **Consequences:** what gets easier, what gets harder, what we must now do, owner actions, what still needs an in-game check.
- **Alternatives considered:** each option that lost, and why.

Write in your own words; never copy text from third-party sources (ADR-0019).

## 4. Update the index

Add a row to the table in `docs/decisions/README.md`: number (linked), title, status, decided by (`Owner` or `Agent`). Same change as the ADR.

## 5. Superseding an ADR

- Write the new ADR as above, explaining what changed and why.
- In the old ADR, change only the status line to `Superseded by ADR-NNNN`. Nothing else in an accepted ADR is edited, apart from typos and broken links.
- Update both rows in the index.
- Fix anything that pointed at the old decision: `CLAUDE.md` files, `.claude/rules/`, skills, `docs/plan/PLAN.md`.

## 6. Finish

- Run `rumdl check` on the files you changed.
- Add a work log line linking the ADR.
- Tell the owner plainly what was decided. Agent decisions stay open to the owner's veto.
- Suggested commit, when the owner asks for one: `docs: record ADR-NNNN <short title>` (add the AddOn's scope when the decision is about one AddOn).
