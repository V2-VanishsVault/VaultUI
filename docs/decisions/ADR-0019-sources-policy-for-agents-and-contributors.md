# ADR-0019: Sources policy: what agents and contributors may read and reuse

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent, applying the owner's ADR-0002 and ADR-0009 and the stated terms of third parties (reversible)
- **Related:** ADR-0002, ADR-0007, ADR-0009, ADR-0018, [research 04](../research/04-ellesmereui-and-ui-suites.md), [research 99](../research/99-cross-check.md)

## Context

The project learns from a lot of other people's work: other UI suites, Blizzard's UI source, community libraries and guides. Their terms differ, the repository is public and MIT-licensed (ADR-0007), and agents read source quickly and widely. Research 04 found that ElvUI's own `AGENTS.md` forbids using its repository as input or reference for AI tools without permission; the cross-check (note 99) found that notes 09 and 12 nevertheless cite ElvUI source with line ranges.

## Decision

| Source | May agents read it? | May we reuse code or text? |
| --- | --- | --- |
| The owner's own earlier work (DaylightVault, StandardUI, StandardUI_Lab, `!BugVault`) | Yes | Yes |
| Blizzard's UI source and API docs (Gethe/wow-ui-source, pinned) | Yes, from `.cache/` | No: never committed (ADR-0018); patterns may be learned |
| DaylightUI, EllesmereUI (source-available, all rights reserved) | Yes, to learn | No (ADR-0002) |
| **ElvUI** | **No**: off-limits to agents, as its own terms require | No |
| BugGrabber, BugSack (all rights reserved) | Yes, to learn their public data format for coexistence | No |
| LibEditMode (custom license) | Yes | Only embedded unmodified, if ever adopted (ADR-0015) |
| MIT, BSD or public-domain libraries (LibStub, CallbackHandler, CheckThat) | Yes | Yes, with their license file kept beside them |
| wowforeverguides.com | Yes, from the local cache | No verbatim text (ADR-0009) |
| warcraft.wiki.gg and other community docs | Yes | Facts only, with a link; no copied text |

The ElvUI-derived passages in research notes 09 (sections 6.4, 7.1, 8) and 12 (section 4.1) are marked with a note and will be re-sourced from Blizzard's code, BlizzMove, MoveAny or DaylightUI. No design may depend on them alone.

## Consequences

- `CLAUDE.md` carries this table in short form, and the review agents check new code against it.
- Some ElvUI-confirmed facts must be found again elsewhere.

## Alternatives considered

- **Treat ElvUI like DaylightUI (learn-only):** contradicts ElvUI's stated terms for AI tools.
