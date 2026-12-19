# ADR-0009: Use wowforeverguides.com as linked guidance, with a local cache

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0010, ADR-0018, [research 02](../research/02-wowforeverguides-and-ai-prompts.md), [research 14](../research/14-agentic-development-setup.md)

## Context

The brief asks to bring the AI prompts from wowforeverguides.com into the project for agents to discover and use. The relevant pages are the AddOn development guide (<https://wowforeverguides.com/addons>), its "System Prompt for AI Models" section, and the AI prompt library (<https://wowforeverguides.com/addons/ai-prompts>: API cheatsheet, Forever patterns, code templates).

The site has no license, and its terms allow reading, linking and personal reference only. Copying its text into a public repository would break those terms.

## Decision

We will never commit text from wowforeverguides.com. Instead:

1. **Original adaptations.** We write our own rules and skills, in our own words, and check each fact against the pinned Forever API docs (ADR-0018) before relying on it. Each file links to the page that inspired it. These live in `.claude/rules/` and `.claude/skills/` (ADR-0010).
2. **A local cache for personal reference.** `scripts/wfg-sync.ts` downloads the listed pages into `.cache/wowforeverguides/`, which is gitignored. It sends a generic user agent, waits between requests and stops on any error. Skills may tell agents to read the cache when it exists, for extra context. CI never runs it, and nothing from the cache is published.

## Consequences

- The repository holds no third-party text; agents still get the site's guidance on the owner's machine.
- Our rules can drift from the site. `/wfg-sync` shows a diff of what changed since the last sync, so updates are noticed.
- If the site owner later grants a license, a new ADR can allow including their text.

## Alternatives considered

- **Also ask for permission:** compatible with this decision; the owner can still email the site later.
- **Original adaptations only, no cache:** agents would lose the original wording as a cross-check.
- **Verbatim import:** breaks the site's terms.
