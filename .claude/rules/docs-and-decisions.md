---
paths:
  - "docs/**"
---

# Rules for docs, decisions and research

`docs/` is the project's memory: sessions can stop at any time, and the next one (human or agent) starts from here. Keep each kind of knowledge in its one home.

| Kind | Home |
| --- | --- |
| Goals | `docs/plan/BRIEF.md` |
| Phases and what is doable | `docs/plan/PLAN.md` |
| Decisions | `docs/decisions/ADR-NNNN-*.md`, indexed in `docs/decisions/README.md` |
| Findings | `docs/research/NN-*.md`, indexed in `docs/research/README.md` |
| Where the work stands | `docs/WORKLOG.md` |
| Web term to Lua or WoW term | `docs/glossary.md` |
| Checklists for agents and the owner | `docs/agents/` |

## Architecture Decision Records (ADR-0001)

- Every decision that shapes the architecture, the public API, the tooling, the process or the scope gets an ADR, whether the owner or an agent made it. The `record-decision` skill walks through it.
- File name: `ADR-NNNN-short-title.md`, four digits. The next number is the highest one in `docs/decisions/README.md` plus one; also list the folder, in case a parallel change took a number.
- Copy `docs/decisions/TEMPLATE.md`: status, date, who decided, related links, then Context, Decision ("We will ..."), Consequences, and Alternatives considered with why each lost.
- **Status** is one of `Proposed` (an agent's recommendation waiting for the owner), `Accepted`, `Rejected`, `Deprecated` or `Superseded by ADR-NNNN`.
- **Decided by** says who made the call: the owner, an agent with the owner's approval, or an agent alone (only for low-risk, reversible calls, which the owner can overturn with a new ADR).
- Add the ADR's row to the index table in `docs/decisions/README.md` in the same change.
- **Never rewrite an accepted ADR.** Only typos and broken links may be fixed in place. To change a decision, write a new ADR that supersedes it, set the old one's status to `Superseded by ADR-NNNN`, and update both rows in the index.
- Cite the research behind a decision with relative links (`../research/NN-topic.md`).

## Research notes

- One note per topic: `docs/research/NN-topic.md`, numbered in sequence, with a row in `docs/research/README.md`. Note 99 is the cross-check of all notes.
- Open with a status line (date, and the client build or pin the facts were checked against), then a Summary. End with Open questions and Sources. A note that was fact-checked gets a Verification section listing what was confirmed, corrected and still unverified.
- **Tag every claim with its source**, using the tags the existing notes use: `verified (client)` (checked in the installed game), `verified (Blizzard source)` (Blizzard's UI code or API docs at the pin), `verified (local)` (checked on this machine), `official` (the vendor's own docs, with URL), `community` (third-party site or AddOn, with URL), `prior art` (another AddOn's code, read to learn), `measured`, and `unverified` (memory or inference: a hypothesis to test). Keep one tag style within a note.
- Facts change with Blizzard patches. Prefer `bun run api` and the pinned source over wikis, and say which build a fact was checked on.
- Never copy text or code from DaylightUI, EllesmereUI, BugGrabber, BugSack, Blizzard or wowforeverguides.com; summarise in your own words and link. Never open ElvUI (ADR-0019).

## The work log

- `docs/WORKLOG.md` is newest first: a `## YYYY-MM-DD` heading per day, a `### Session N: title` heading per session, then short bullets.
- Record what was done, what is blocked and why, and finish each entry with a `- Next:` line. The session-start hook prints the newest `Next:` line, so keep it current and specific.
- Decisions do not go in the work log: link the ADR. Findings do not go there either: link the research note.
- Update it after each milestone and before stopping.

## The plan and the glossary

- When a plan item finishes, tick its box in `docs/plan/PLAN.md` and log it in the work log.
- When the owner uses a web term that has a different meaning in Lua or WoW, add a row to `docs/glossary.md` with the proper term and why it matters.

## Writing

- Plain English, short sentences, no marketing tone. Define WoW and Lua jargon on first use.
- Markdown must pass rumdl with the repository's `.rumdl.toml` (the Claude Code hook runs it on every file you edit; `bun run lint:md` runs it on all).
- Commands written for the owner are for the fish shell: `set x (cmd)`, `set -x NAME value`, `; and`, no heredocs.
- Never put the WoW account folder name, realm or character names in docs.
