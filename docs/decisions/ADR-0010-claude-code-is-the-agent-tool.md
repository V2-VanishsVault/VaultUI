# ADR-0010: Claude Code is the agent tool; CLAUDE.md is the instruction source

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0009, ADR-0017, ADR-0018, [research 14](../research/14-agentic-development-setup.md)

## Context

The brief asks for agentic-first development. Research 14 recommended `AGENTS.md` as a shared instruction file (read by Codex, Copilot, Cursor and Claude Code), with `CLAUDE.md` importing it. The owner will use only Claude Code. The owner's current standard (the vanishs-vault repository) says Claude Code only: no `AGENTS.md`, `.agents/`, `.codex/` or Cursor trees.

## Decision

We will set the repository up for **Claude Code only**:

| Path | Purpose |
| --- | --- |
| `CLAUDE.md` | Root instructions, under about 150 lines: repository map, commands, core Forever rules, the copy rule, working agreements, and the "teach the proper term" agreement |
| `addons/<AddOn>/CLAUDE.md` | Per-AddOn notes; Claude Code loads a nested `CLAUDE.md` when it works on files in that folder |
| `.claude/rules/*.md` | Path-scoped rules (frontmatter `paths:`), for example Forever Lua rules for `**/*.lua`, `**/*.toc`, `**/*.xml` |
| `.claude/skills/<name>/SKILL.md` | Skills, all at the repository root (nested skill folders do not load while the Bash sandbox is on) |
| `.claude/agents/*.md` | Read-only review and research subagents |
| `.claude/settings.json` | Hooks (after-edit checks, session-start facts) and permissions (ask before push, tag and release; deny `--no-verify`) |
| `docs/glossary.md` | Web term to Lua/WoW term, for the owner and for agents |

We will not add `AGENTS.md`, `.agents/`, `.codex/`, `.cursor/`, `.github/copilot-instructions.md`, `.mcp.json` or `llms.txt`.

## Consequences

- One instruction system to maintain, consistent with the owner's other repositories.
- Contributors using other tools get no tailored instructions; `CONTRIBUTING.md` and `CLAUDE.md` stay readable as plain Markdown for them.
- Adding another tool later means generating its files from the Claude files (never hand-copying), under a new ADR.

## Alternatives considered

- **AGENTS.md with a CLAUDE.md import (research 14):** future-proof for other tools, but contradicts the owner's standard and adds a file nobody reads today.
