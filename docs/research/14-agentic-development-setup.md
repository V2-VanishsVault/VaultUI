# Agentic-first development setup for the VaultUI monorepo

Research note 14 for VaultUI. Started 2026-12-17. Status: complete (first pass, 2026-12-17; fact-checked 2026-12-17, see "Verification" at the end).

How to read the evidence tags:

- **verified (local)**: checked on this machine (the owner's repositories, the DaylightUI checkout, tools run locally).
- **verified (Blizzard source)**: checked in Blizzard's API docs or UI code for Forever (Gethe/wow-ui-source, branch `forever`).
- **official**: the tool's or standard's own documentation, with URL.
- **community**: a third-party site, repository or addon, with URL or path.
- **unverified**: from memory or inference; treat as a hypothesis to test.

## Summary

- **One shared instruction file, imported by Claude.** Make `AGENTS.md` the source of truth (read by Codex, Copilot, Cursor and, since v2.1.277, Claude Code) and add a `CLAUDE.md` that imports it with `@AGENTS.md`, as DaylightVault already does. Without the import, any `CLAUDE.md` or `CLAUDE.local.md` on the path silently stops Claude Code from reading `AGENTS.md`. Nested per-addon `AGENTS.md` files need the same one-line `CLAUDE.md` beside them.
- **Facts in rules, procedures in skills, judgement in subagents, guarantees in hooks.** Forever platform rules go in a path-scoped `.claude/rules/forever-lua.md`; about a dozen root-level skills (`wow-api-lookup`, `new-component`, `secret-values-check`, `in-game-smoke-test`, `record-decision`, human-only `release-addon`, plus four adapted from wowforeverguides.com); five subagents (`lua-reviewer`, `taint-auditor`, `verifier`, `api-researcher`, `docs-sync`); hooks that lint every edited file. Nested skills do not load while the owner's Bash sandbox is on, so skills live at the root.
- **The API lookup tool is the keystone.** Our own CLI over Blizzard's machine-readable Forever API docs, pinned to a current `forever` commit (`28a0b34`, build 71427, 643 Lua doc files plus a `.toc`; corrected in verification), cached outside Git, answers "does this exist on Forever, and when is it secret?" from a primary source. DaylightUI's `tools/api.lua` proves the approach; we write ours.
- **Headless checks cover logic, not looks or taint.** luacheck in hooks, LuaLS against `---@meta` contract files (the Lua `.d.ts`), busted or the MIT-licensed CheckThat toolkit for lifecycle tests. Rendering, taint and real secret-value behaviour need a short, generated in-game smoke checklist; agents can read the results back from `Logs/FrameXML.log` and the error catcher's SavedVariables.
- **Watch these risks:** wowlua-ls has Forever-aware secret diagnostics but builds them from retail docs (trial it non-blocking); Codex reads `.agents/skills/` while Claude Code ignores `.agents/`; sources disagree on whether `secret == nil` errors (probe in game); luacheck and LuaJIT both accept Lua 5.2+ `goto` (verified locally), so add a real Lua 5.1 syntax gate (CheckThat's `ct test` has one built in, per its docs; corrected in verification); verbatim wowforeverguides text stays out of the repo.

## 1. What "agentic-first" means for this repository

"Agentic-first" here means: an AI coding agent that opens the repository cold can (a) find the rules that apply to the file it is about to touch, (b) look up any WoW: Forever API fact from a pinned, primary source instead of guessing, (c) check its own work without the game running, and (d) hand a human a short, specific in-game test when only the game can answer. Everything in this note serves one of those four.

The web analogy for the owner: it is the same idea as making a front-end repository friendly to a new teammate, with a `README`, a `CONTRIBUTING.md`, typed APIs, a linter in the editor, tests in CI and a QA checklist. The difference is that the "teammate" reads every word literally, forgets between sessions, and has never seen WoW: Forever's rules, so the instructions must be short, current and checkable.

Four layers, each with a different loading behaviour (all verified in the Claude Code docs, see section 3):

| Layer | What goes in it | Loads | Web analogy |
| --- | --- | --- | --- |
| Instruction files (`AGENTS.md`, `CLAUDE.md`, path-scoped rules) | Facts and "always/never" rules | Every session, or when a matching file is touched | `README` + `CONTRIBUTING.md` + `.editorconfig` |
| Skills (`SKILL.md` folders) | Procedures and reference material | Only the one-line description until used | npm scripts plus their docs, loaded on demand |
| Subagents (`.claude/agents/*.md`) | Specialist reviewers that work in their own context | When delegated to | A code-review bot or a separate CI job |
| Hooks and tools (`.claude/settings.json`, lint, tests, API lookup) | Anything that must happen every time, mechanically | On events (after an edit, at session start, before stopping) | Prettier-on-save, husky, CI checks |

The guiding rule, stated by Anthropic's own docs: instructions are advice the model may not follow; for "anything that has to happen every time, use a hook" (official, <https://code.claude.com/docs/en/features-overview.md>). So: put facts in instruction files, procedures in skills, judgement in subagents, and every mechanically checkable rule in a tool or hook.

## 2. The instruction-file layer: AGENTS.md and CLAUDE.md

### 2.1 AGENTS.md, the tool-neutral file

- **What it is:** plain Markdown, no required fields or frontmatter, described as a "README for agents" (official, <https://agents.md/>, fetched 2026-12-17). The format is now stewarded by the Agentic AI Foundation under the Linux Foundation (same source).
- **Nesting:** you may put one in each sub-project; "the closest AGENTS.md to the edited file wins" (same source). Explicit user prompts override it.
- **Who reads it** (each verified on the tool's own docs, 2026-12-17):

| Tool | Reads `AGENTS.md`? | Nested files? | Notes |
| --- | --- | --- | --- |
| Claude Code | Yes, since v2.1.277, but **only when there is no `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` in the working directory or above it** | Yes, a subdirectory's `AGENTS.md` loads when Claude opens a file there, under the same condition | Never reads `AGENTS.local.md`, `AGENTS.override.md` or anything under `.agents/` (official, <https://code.claude.com/docs/en/memory.md>) |
| OpenAI Codex | Yes | Only from the project root **down to the current working directory**; files below the working directory are not loaded | Combined size cap `project_doc_max_bytes`, default 32 KiB; `AGENTS.override.md` wins per directory (official, <https://learn.chatgpt.com/docs/agent-configuration/agents-md>, redirected from developers.openai.com) |
| GitHub Copilot (cloud agent, code review) | Yes, anywhere in the repository; nearest wins | Yes | `CLAUDE.md`/`GEMINI.md` accepted only as a single root file (official, <https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions>) |
| Cursor | Yes, root and subdirectories, combined with parents | Yes | See section 4.2 for the docs redirect oddity |

The installed Claude Code here is v2.1.322 (verified (local): `claude --version`), so direct `AGENTS.md` loading is available.

### 2.2 CLAUDE.md importing AGENTS.md

Claude Code's docs give three ways to keep one shared file (official, <https://code.claude.com/docs/en/memory.md>, section "Share one file with other coding tools"):

1. **No `CLAUDE.md` at all.** Claude reads `AGENTS.md` directly. Simplest, but fragile: the moment anyone adds a `CLAUDE.md` or a personal `CLAUDE.local.md` anywhere on the path, `AGENTS.md` silently stops loading for that person (the docs call this out explicitly for `CLAUDE.local.md`). Sessions on old versions, or the first session after an upgrade, also miss it.
2. **A `CLAUDE.md` whose content is `@AGENTS.md`** plus optional Claude-only notes below the import. Works on every version and survives a `CLAUDE.local.md`. `@path` imports expand at load time (max four hops), relative to the importing file; an import inside backticks or a code block is not expanded.
3. **`CLAUDE.md` as a symlink to `AGENTS.md`.** Works, but the Edit/Write tools refuse to write through a symlink, and Git on Windows checks a symlink out as a one-line text file unless `core.symlinks` is on.

**Recommendation: option 2**, exactly as the owner already does in DaylightVault (verified (local): `DaylightVault/CLAUDE.md` is one sentence plus `@AGENTS.md`). One extra reason that is specific to this machine: the VaultUI checkout sits inside `~/Developer/Game Mods/`, a folder that holds many other repositories. If a workspace-wide `CLAUDE.md` is ever added there, option 1 would stop loading VaultUI's `AGENTS.md` without warning (verified (local): no such file exists today).

For **nested per-addon files** the same logic applies: with a root `CLAUDE.md` present, Claude Code does not load a subdirectory's `AGENTS.md` by default, so each addon folder that has an `AGENTS.md` also gets a one-line `CLAUDE.md` containing `@AGENTS.md`. Nested `CLAUDE.md` files load on demand the first time Claude reads or edits a file in that folder (official, memory docs, "How CLAUDE.md files load").

### 2.3 Size and wording rules that apply to every instruction file

From the Claude Code docs (official, memory and best-practices pages):

- Target **under 200 lines per file**; adherence drops as files grow. Imports help organisation but do not reduce context cost.
- Write checkable instructions ("Run `bun run check` before committing") rather than vague ones ("test your changes").
- Contradictions between files make the model pick one arbitrarily; `/doctor prompt-audit` (v2.1.283+) audits all instruction files, rules, skills and agents for stale or conflicting content.
- Block-level HTML comments in `CLAUDE.md` are stripped before injection, so maintainer notes cost no tokens.
- Codex stops reading at 32 KiB combined, which is another reason to keep the root file short.

What belongs in VaultUI's root `AGENTS.md` (short): what the repo is, the three addons and where they live, the commands (`bun run check`, `bun run test`, `bun run api <name>`), the handful of Forever rules that apply everywhere, the copyright rule, the commit and push rules, and pointers to the glossary, specs, ADRs and skills. Everything procedural goes to skills; everything that applies only to Lua files goes to a path-scoped rule.

## 3. Claude Code project features, verified against the official docs

All of this section is **official**, from the Markdown versions of the docs pages downloaded on 2026-12-17 (`https://code.claude.com/docs/en/<page>.md`; index at <https://code.claude.com/docs/llms.txt>). Version numbers matter because the features move quickly.

### 3.1 The `.claude/` folder at a glance

| Path | Purpose | Shared via Git? |
| --- | --- | --- |
| `CLAUDE.md` or `.claude/CLAUDE.md` | Project instructions | Yes |
| `CLAUDE.local.md` | Personal project notes | No (gitignore it) |
| `.claude/rules/**/*.md` | Topic rules; optional `paths:` frontmatter scopes them to files | Yes |
| `.claude/skills/<name>/SKILL.md` | Skills (procedures, reference) and their bundled files | Yes |
| `.claude/commands/*.md` | Legacy custom commands; still work, merged into skills | Yes |
| `.claude/agents/*.md` | Subagent definitions | Yes |
| `.claude/output-styles/*.md` | Custom output styles | Yes |
| `.claude/settings.json` | Hooks, permissions, enabled plugins and MCP servers | Yes |
| `.claude/settings.local.json` | Personal overrides | No |
| `.mcp.json` (repo root) | Project MCP servers | Yes |

### 3.2 Path-scoped rules (`.claude/rules/`)

- Every `.md` file under `.claude/rules/` is discovered recursively. A rule **without** `paths` loads at launch like `CLAUDE.md`; a rule **with** `paths` loads only when Claude reads, writes or edits a matching file (including `cat`/`head` on one file).
- `paths` is the **only** frontmatter field Claude Code reads from a rule; others are ignored silently. It takes a YAML list or comma-separated string of globs relative to the folder holding `.claude/`, with brace expansion (`**/*.{lua,toc,xml}`).
- **Quote every glob** (corrected in verification): the docs' examples write `- "src/**/*.ts"`. An unquoted value that starts with `*`, such as `paths: **/*.{lua,toc,xml}`, is not valid YAML (both PyYAML and Bun's YAML parser reject it, tested 2026-12-17), and a rule whose frontmatter does not parse loads **as if it had no `paths`**, that is, in every session. The same applies to a skill's `paths`.
- A path-scoped rule loaded on demand is truncated past a per-file limit (40,000 characters on a 200K context window), so keep each rule small.
- Note: some of the owner's existing reference files in vanishs-vault use a `globs:` field (verified (local): `.claude/references/skills-contributing.md`). That is Cursor's field name; Claude Code ignores it, and those files are not in `.claude/rules/` anyway, so they only load when something links to them.

### 3.3 Skills (`.claude/skills/<skill>/SKILL.md`)

**Format.** YAML frontmatter between `---` lines (the opening `---` must be line 1), then Markdown instructions. Frontmatter fields Claude Code accepts:

| Field | Use for VaultUI |
| --- | --- |
| `name` | Lowercase, hyphens; defaults to the folder name. Keep it **equal to the folder name** for portability (VS Code and the Agent Skills spec require that) |
| `description` | The only field Claude sees before loading the skill. Lead with the trigger words. Claude Code truncates `description` + `when_to_use` at 1,536 characters; the Agent Skills spec and VS Code cap `description` at 1,024, so stay under 1,024 |
| `when_to_use` | Claude Code-only extra trigger text (counts toward the 1,536 cap) |
| `argument-hint`, `arguments` | `/new-component <Name>` style arguments, substituted as `$ARGUMENTS`, `$0`, `$name` |
| `disable-model-invocation: true` | For side-effecting workflows (release, tagging): only a human can start it by typing `/name` |
| `user-invocable: false` | Background knowledge only Claude should pull in |
| `allowed-tools` | Pre-approve tools while the skill runs, for example `Bash(luajit tools/api/lookup.lua *)` |
| `context: fork` + `agent` | Run the skill as a task in a separate subagent context (good for a hostile review) |
| `paths` | Auto-activate when matching files are touched |
| `hooks`, `model`, `effort`, `shell`, `metadata`, `license`, `compatibility` | As needed; `license` and `compatibility` are Agent Skills spec fields that Claude Code accepts but ignores |

**Progressive disclosure** (official, Claude Code skills page and <https://agentskills.io/specification>): at startup only each skill's name and description load (about 100 tokens each); the `SKILL.md` body (recommended under 5,000 tokens and 500 lines) loads when the skill is used; bundled files (`references/`, `scripts/`, `assets/`) load or run only when the body points Claude at them. Keep file references one level deep. Once loaded, a skill body stays in context for the rest of the session, and after compaction only its first 5,000 tokens are re-attached, so put the essentials first.

**Bundled scripts.** `${CLAUDE_SKILL_DIR}` expands to the skill's own folder and `${CLAUDE_PROJECT_DIR}` to the session's start folder, in both the body and `allowed-tools`. That lets a skill run its own script without a permission prompt. Dynamic context injection (a line of the form "!`command`") runs a command when the skill loads and inlines its output.

**Slash commands.** "Custom commands have been merged into skills": every user-invocable skill is also `/skill-name`, and `.claude/commands/*.md` still works but cannot bundle files and does not accept `name` or `paths`. New work should be skills. (The owner's vanishs-vault still has a `.claude/commands/` folder; verified (local).)

**Monorepo loading.** Skills load from `.claude/skills/` in the start folder and every parent up to the repo root. Skills in a nested `<subdir>/.claude/skills/` load the first time Claude touches a file in that subdir, **except while the Bash sandbox is on**, when nested skills do not load until you start Claude in that folder or `/cd` there. Because the owner runs with the sandbox on (verified (local): this session), **put all VaultUI skills at the root** and use `paths:` to scope them instead of nesting them per addon.

**Validation.** `claude plugin validate .claude/skills` reports frontmatter that does not parse (v2.1.233+); `skills-ref validate` checks the open-standard rules (<https://agentskills.io/specification>).

### 3.4 Subagents (`.claude/agents/*.md`)

- Markdown with YAML frontmatter; the body is the subagent's system prompt. **Required:** `name` (no `:`, at most 256 characters) and `description` (when to delegate). Field names are camelCase.
- Useful optional fields: `tools` (allowlist, for a read-only reviewer: `Read, Grep, Glob, Bash`), `disallowedTools`, `model`, `effort`, `skills` (preloads full skill bodies at startup; cannot preload skills with `disable-model-invocation: true`), `hooks`, `memory`, `isolation: worktree`, `omitClaudeMd`, `maxTurns`, `color`.
- A subagent starts with a fresh context: its own prompt, the delegation message, the project's `CLAUDE.md`/`AGENTS.md`/rules (unless `omitClaudeMd`), and git status. It does not see the conversation. Built-in Explore and Plan agents skip `CLAUDE.md`, so a skill that forks into `agent: Explore` must carry all its own context.
- A file with no `name` is treated as documentation and skipped, so a `README.md` can sit next to the agents.
- Skill versus subagent (official, features overview): a skill is reusable content that runs in the current context; a subagent is an isolated worker that returns only a summary. A skill can run in a subagent (`context: fork`), and a subagent can preload skills (`skills:`).

### 3.5 Hooks (`.claude/settings.json`)

- Three levels: **event** (`PreToolUse`, `PostToolUse`, `SessionStart`, `Stop`, and about thirty more), **matcher** (for tool events, a tool-name pattern such as `Edit|Write`), **handler** (`command`, `http`, `mcp_tool`, `prompt`, or experimental `agent`). Handlers receive JSON on stdin (for Edit/Write: `tool_input.file_path`).
- **Exit code 2** blocks on `PreToolUse` and `Stop`; on `PostToolUse` it cannot undo the edit but **shows stderr to Claude**, which is what we want for "luacheck found 3 problems in the file you just wrote". JSON output can add `additionalContext`, phrased as facts rather than commands (the docs warn that command-like text can trip prompt-injection defences).
- A `Stop` hook receives `stop_hook_active`; check it to avoid an endless loop.
- The `if` field filters a handler with one permission-rule pattern (for example `Edit(**/*.lua)`); it is best-effort, so the docs say to enforce allow/deny with **permissions**, not hooks.
- `${CLAUDE_PROJECT_DIR}` is set for command hooks; reference scripts by that path.
- Hooks from project settings also fire inside subagents.
- The owner already has a working pattern: vanishs-vault runs `bun scripts/hooks/format-edited-file.ts` on `PostToolUse` for `Edit|MultiEdit|Write`, choosing Biome or rumdl by extension (verified (local), owner's own code, reusable).

### 3.6 `.mcp.json`

Project MCP servers are declared under `mcpServers` in `.mcp.json` at the repo root (stdio servers with `command`/`args`, or `http` with `url`). Claude Code asks each person to approve project servers in an interactive session; a cloned repo cannot pre-approve its own servers until the workspace is trusted. VaultUI has no need for an MCP server on day one (see section 7.1 for when it might).

### 3.7 Plugins worth enabling

- **`lua-lsp@claude-plugins-official`** gives Claude live diagnostics after each edit and go-to-definition, backed by `lua-language-server` (LuaLS) on the PATH (official, <https://code.claude.com/docs/en/plugins/code-intelligence.md>). Adding it to `enabledPlugins` in `.claude/settings.json` turns it on for everyone who has installed it. LuaLS is **not installed** on this machine today (verified (local): `which lua-language-server` fails). See section 7.3 for the LuaLS versus wowlua-ls choice.
- Output styles: Claude Code ships **Explanatory** and **Learning** styles (official, <https://code.claude.com/docs/en/output-styles.md>). Learning leaves small pieces for the human to write, which suits an owner learning Lua. A project style in `.claude/output-styles/` (with `keep-coding-instructions: true`) could add "explain Lua and WoW terms with a web analogy the first time they appear".

## 4. Other agents: Codex, Cursor, Copilot, llms.txt

The owner works in Claude Code first. Supporting other tools costs almost nothing if the shared content lives in `AGENTS.md` and in Agent Skills-compliant `SKILL.md` files, and costs a lot if each tool gets its own copy of the rules. The table summarizes what each tool needs beyond `AGENTS.md`.

### 4.1 OpenAI Codex

- Reads `AGENTS.md` from the repo root down to the working directory only (see 2.1). Starting Codex at the repo root therefore loads only the root file; per-addon guidance must either be in the root file, or the person starts Codex inside the addon folder.
- Skills: Codex scans **`.agents/skills/`** in each folder from the working directory up to the repo root; `name` and `description` are required; it loads the full `SKILL.md` only after selecting a skill (official, <https://learn.chatgpt.com/docs/build-skills.md>, redirected from developers.openai.com; one older OpenAI page says `.codex/skills/`, which looks outdated).
- Conflict: Claude Code reads `.claude/skills/` and **ignores `.agents/`**; Codex reads `.agents/skills/` and does not mention `.claude/skills/`. Options: committed symlinks, or a small Bun script that mirrors the folder and a CI check that they match. Codex's skills page says it supports symlinked skill folders and follows their targets when scanning (corrected in verification; this said Codex symlink support was unverified), so one symlink **per skill** (`.agents/skills/<name> -> ../../.claude/skills/<name>`) is the documented form; whether a symlink of the whole `.agents/skills` directory works is still **unverified**. Claude Code also follows symlinked skill folders. Symlinks still check out as text files on Windows without `core.symlinks` (section 2.2). Decide only if the owner actually uses Codex.
- Skill names matter more in Codex (added in verification): since Codex CLI 0.176.0 the model's initial skill list holds only names and locations, not descriptions, and by default the model picks a skill implicitly when the skill's name matches the task (same page; descriptions can be turned back on with a config flag). Descriptive names such as `wow-api-lookup` and `secret-values-check` therefore carry the discovery load in Codex; a vague name like `check` would never be picked implicitly.

### 4.2 Cursor

- Fetching Cursor's rules page on 2026-12-17 (`https://cursor.com/docs/context/rules`) returned a permanent redirect to `https://docs.grok.com/build/agents-window/rules`, where the product is called "Grok Build" while still using `.cursor/` paths (community-grade observation of an official redirect; verify in a browser before relying on it).
- Rules there: `.cursor/rules/*.mdc` (a plain `.md` file there is ignored by the Agents Window), frontmatter `description`, `globs`, `alwaysApply`, four activation types (always, intelligent, file-scoped, manual). `AGENTS.md` is supported at root and in subfolders. Its terminal UI also reads `.claude/rules/` "for compatibility", but loads each such file **in full every session**, so a path-scoped `forever-lua.md` is always on there (added in verification, re-read 2026-12-17).
- Skills (corrected in verification; the summary table said "not documented"): the skills page (<https://docs.grok.com/build/agents-window/skills>) lists `.agents/skills/` and `.cursor/skills/` as project locations for the Agents Window and says that, for compatibility, it also loads skills from the Claude and Codex folders `.claude/skills/` and `.codex/skills/`. So VaultUI's `.claude/skills/` should already reach Cursor without a copy; test it before relying on it.
- For VaultUI: `AGENTS.md` already covers Cursor. Only add a `.cursor/rules/forever-lua.mdc` if the owner uses Cursor, and then **generate** it from `.claude/rules/forever-lua.md` (different frontmatter: `globs` instead of `paths`) rather than hand-maintaining a copy.

### 4.3 GitHub Copilot

- Reads `AGENTS.md` anywhere (nearest wins), `.github/copilot-instructions.md` (repository-wide), and `.github/instructions/*.instructions.md` with an `applyTo` glob (and optional `excludeAgent`). Copilot code review reads these from the pull request's head branch (official, GitHub docs URL above).
- VS Code's agent-skills reference lists `.github/skills/` (Copilot), `.claude/skills/` (Claude) and `.agents/skills/` (Codex) as native locations, and says its local sessions also read `.claude/skills/` and `.agents/skills/`. That last part belongs to the **Local harness, which the page marks deprecated and due for removal in February 2027**; the Copilot harness's own project location is `.github/skills/` (corrected in verification). So Copilot in VS Code will not keep seeing `.claude/skills/` unless the Claude harness is the one running. It requires `name` to match the folder name, lowercase-hyphen, at most 64 characters, and `description` at most 1,024 characters (official, <https://code.visualstudio.com/docs/agents/reference/agent-skills-reference>).
- For VaultUI: no `.github/copilot-instructions.md` is needed while `AGENTS.md` exists. If the owner turns on Copilot code review, one short `copilot-instructions.md` that says "follow AGENTS.md; review against docs/agents/review-checklist.md" keeps review comments on-topic.

### 4.4 llms.txt

- A proposal by Jeremy Howard (2024; the page now shows version 2.1) for a Markdown file at a **website's** root (or a subpath) that lists the pages an LLM should read, plus `.md` twins of HTML pages (official, <https://llmstxt.org/>). Only the H1 is required.
- Coding agents do not load it automatically; they are "expected to view or search" it when needed (same source). Anthropic publishes one for the Claude Code docs, which is how this note found the Markdown pages.
- Verdict for VaultUI: **not useful inside the repository**. **Useful later** if VaultComponentsLib gets a public docs site for third-party addon authors: publish `llms.txt` plus `.md` pages so other people's agents can use the library correctly. Park it until a docs site exists.

### 4.5 Summary table

| Tool | Instructions | Path-scoped rules | Skills | Extra files VaultUI needs |
| --- | --- | --- | --- | --- |
| Claude Code | `CLAUDE.md` (`@AGENTS.md`) | `.claude/rules/` (`paths`) | `.claude/skills/` | none beyond the plan |
| Codex | `AGENTS.md` (root to cwd) | none | `.agents/skills/` | optional mirror of skills |
| Cursor | `AGENTS.md` | `.cursor/rules/*.mdc` (`globs`) | `.agents/skills/`, `.cursor/skills/`; also `.claude/skills/` "for compatibility" (corrected in verification) | optional generated `.mdc` |
| Copilot | `AGENTS.md`, `.github/copilot-instructions.md` | `.github/instructions/*.instructions.md` (`applyTo`) | `.github/skills/`; VS Code reads `.claude/skills/` only through the Claude harness or the deprecated Local harness (corrected in verification) | none, or one pointer file; a `.github/skills/` mirror if Copilot skills are wanted after February 2027 |

## 5. How the owner's other repositories do it

Read-only survey, verified (local) on 2026-12-17.

### 5.1 DaylightVault (`~/Developer/Game Mods/DaylightVault`)

- `AGENTS.md` (about 20 lines): what the repo is, three "read first" pointers (`CONTRIBUTING.md`, Daylight UI's `API.md`, `docs/ARCHITECTURE.md`), then the rules reviews keep catching (Forever is the modern client; check an API with the API tool; never copy Daylight UI's code; one plugin per change; hooks must run, no `--no-verify`; never push to `main`, merge, tag or release unless asked; commit attribution).
- `CLAUDE.md`: one sentence plus `@AGENTS.md`.
- No `.claude/skills`, agents or hooks; the work is carried by `CONTRIBUTING.md`, husky hooks (Bun TypeScript: block secrets, rumdl on staged Markdown, lint-staged with Biome and luacheck; commit-msg validator; pre-push refuses `main` and runs the CI checks) and a `.luacheckrc` with a hand-kept WoW globals list.
- **Keep:** the short `AGENTS.md` shape, the "rules reviews come back on most" list, the `CLAUDE.md` import, the hook scripts, the "never push/merge/tag unless asked" rule.
- **Improve:** the Forever rules and the API-check instruction are prose an agent may skip; VaultUI should back them with a hook and a skill.

### 5.2 vanishs-vault (`~/Developer/vanishs-vault`)

- `CLAUDE.md` (about 100 lines) is the single instruction file; it states "Claude Code is the only supported agent surface" and forbids `AGENTS.md` and `.agents/` trees (an ADR records this). It has a table of `.claude/` homes, stack, decided direction, commands and numbered rules.
- `.claude/skills/` (7 skills, some adapted from addyosmani/agent-skills with attribution in a README), `.claude/references/` (policies and checklists linked from skills), `.claude/commands/` (8 legacy commands), `.claude/agents/` (6 personas: `verifier`, `security-auditor`, `docs-sync`, `code-reviewer`, `test-engineer`, `web-performance-auditor`), `.claude/settings.json` (a `PostToolUse` format hook, a permissions allowlist of read-only and check commands, deny rules for secrets and production migrations, enabled MCP servers), `.mcp.json`.
- A written policy for adding skills: a skill must be project-specific or fix a recurring mistake; anything mechanically checkable becomes a hook or test instead; a skill is a procedure and an agent is a delegated session; do not bulk-sync upstream skill packs.
- **Keep:** the skills policy (it matches Anthropic's guidance), the `verifier` agent idea (run the checks, report passed / failed / not run), the format hook, the permission allowlist, attribution of adapted skills.
- **Do differently for VaultUI:** the owner's brief asks for Codex, Cursor and Copilot support too, so VaultUI uses `AGENTS.md` as the source and `CLAUDE.md` as an import, the DaylightVault way, not the vanishs-vault way. New procedures go in skills, not `.claude/commands/`. Record this as an ADR because it reverses the vanishs-vault decision for this repo.

### 5.3 DaylightUI (`~/Developer/Game Mods/DaylightUI`, read to learn only)

- Root `AGENTS.md` plus one in **each** of its 14 sub-addon folders; all are a ten-line licence notice telling agents not to help copy the code. Lesson: a nested `AGENTS.md` is a cheap way to make sure an agent sees a rule whenever it works in that folder, whatever folder it started in.
- `tools/api.lua` (about 200 lines, LuaJIT): loads every Blizzard API documentation file in a sandbox whose `APIDocumentation:AddDocumentationTable` collects functions, events and widget methods, then prints arguments, returns, the secret-value flags translated into plain words, the secret-argument rule per widget type, and where the repo already calls the name (via `git grep`). Partial names list candidates. When nothing matches it says "not documented doesn't mean missing" and points at the Blizzard UI source. This is the model for our tool (section 7.1); we write our own.
- `tests/`: a headless LuaJIT runner with about 290 test files, a hand-written fake client (`stub.lua`) including a secret-value wrapper that errors on use, "world" fixtures per feature, a "hostile" sweep that turns on every module under the strictest restrictions, and a loader that runs selected real Blizzard UI files inside the fake game with an inert stand-in for anything not modelled. CI installs LuaJIT, downloads the pinned Blizzard files and runs the suite. This shows a headless harness at that scale is practical for a UI suite (section 7.2).

### 5.4 StandardUI (`~/Developer/Game Mods/StandardUI`, the owner's own draft)

- `contracts/*.lua` are LuaLS definition files starting with `---@meta`: classes, props (`---@field`), method signatures and comments listing parts, states and variants, with a `.luarc.json` that adds the folder as a workspace library. This is the ancestor of VaultComponentsLib's contract files and the strongest existing piece of "spec that also type-checks" (section 6.2).

## 6. Structuring docs so agents find the right context

An agent finds context three ways: it is **pushed** (instruction files and rules load automatically), it is **advertised** (skill descriptions it can choose to load), or it is **searched** (Grep/Glob over the repo). Good structure puts the few always-true facts in the first, procedures in the second, and makes the third cheap by giving every topic one obvious home.

### 6.1 One home per kind of knowledge

| Kind | Home | Why an agent finds it |
| --- | --- | --- |
| Goals | `docs/plan/BRIEF.md` | Linked from root `AGENTS.md` |
| Decisions | `docs/decisions/ADR-NNNN-*.md` plus an index `docs/decisions/README.md` (one line per ADR: number, title, status) | Agents scan the index instead of opening every ADR; superseded ADRs say so in their status line |
| Research | `docs/research/NN-*.md` | Linked from the plan; read on demand |
| Specs (behaviour, in prose) | `docs/specs/<addon>/<topic>.md` | Linked from the addon's `AGENTS.md` |
| Contracts (API, as code) | `addons/<Addon>/contracts/*.lua` (`---@meta`) | Linked from the addon's `AGENTS.md`; also type-checks code (6.2) |
| Glossary | `docs/glossary.md` | Linked from root `AGENTS.md`; used by the output style (3.7) |
| Agent checklists | `docs/agents/*.md` (review checklist, smoke-test template, upstream index) | Linked from skills and subagents |
| Session state | `docs/WORKLOG.md` | Already exists; newest first, so a resumed session reads the top |

Keep instruction files as **maps**, not encyclopedias: a line saying where a thing lives costs a few tokens; pasting the thing costs thousands on every session.

### 6.2 Specs and LuaLS contract files as the source of truth

The owner's StandardUI draft already does this (section 5.4). Carry it into VaultComponentsLib and VaultUI's plugin API:

- A **contract file** starts with `---@meta`, which marks a file "used for definitions and not for its functional Lua code" (official, <https://luals.github.io/wiki/annotations/>). It holds `---@class`, `---@field`, `---@param`, `---@return`, `---@alias`, `---@enum` declarations and empty function bodies. `---@meta _` makes it impossible to `require`, which suits WoW (WoW has no `require` anyway; files load through the `.toc`).
- The same file is: the **spec** a human reviews, the **type information** LuaLS uses to flag a wrong prop name or a missing argument (in the editor, in the `lua-lsp` Claude Code plugin, and in `lua-language-server --check` in CI), the **context** an agent reads instead of the implementation, and the **input** for generated API docs.
- Web analogy: a `.d.ts` file. `---@class SUI.ButtonProps` with `---@field variant? "solid"|"ghost"` is the Lua equivalent of `interface ButtonProps { variant?: "solid" | "ghost" }`.
- **Workflow rule for agents:** change the contract first, in the same change as the code; a breaking contract change needs an ADR. The `new-component` skill starts by writing the contract and the spec page from templates.
- **Public versus private** (the brief's "private APIs closed to plugins"): contracts list only the public surface. Lua has no access modifiers, so "private" means "never exported" (file-local `local`s, the addon's private namespace table). LuaLS's `---@private` / `---@package` annotations only warn; they do not stop another addon at run time. Say so in the plugin docs.
- Prose specs (`docs/specs/...`) cover what types cannot: behaviour, states, combat-lockdown rules, secret-value handling, the Blizzard component it replaces or restyles.

### 6.3 Nested per-addon AGENTS.md

Each addon folder gets a short `AGENTS.md` (under about 60 lines) plus the one-line `CLAUDE.md` importer (section 2.2). Suggested sections: what this addon is; its public surface (contract paths); what is private; its `.toc` dependencies; how to test it; the "never" list specific to it (for example, the error catcher must never depend on VaultComponentsLib so it still works when the library is broken); links to its specs.

Caveat for Codex users: Codex loads only files from the repo root down to the folder it was started in (section 2.1). Anything an agent must know when started at the root belongs in the root file.

### 6.4 ADRs for agents

- Agents need to know a decision exists before they re-litigate it. The index file is the cheap way; root `AGENTS.md` says "check `docs/decisions/README.md` before proposing an architecture change".
- A `record-decision` skill creates the next number from `docs/decisions/TEMPLATE.md`, fills Context / Decision / Consequences / Alternatives, and adds the index line. The brief requires every decision, the agent's included, to be an ADR, so this skill earns its place.

### 6.5 A glossary mapping web terms to Lua and WoW terms

`docs/glossary.md`, one table: web term, Lua/WoW term, one-line explanation, link. Seed it from note 02's table ("Web concepts and their WoW/Lua counterparts") and the terms in section 11 here. It serves two readers:

- The owner, learning Lua.
- Agents: root `AGENTS.md` says "the owner writes in web terms; map them with `docs/glossary.md` and use the WoW term in code, comments and commit messages".

Example rows (my own wording; facts are general Lua/WoW knowledge, unverified unless linked elsewhere in the research set):

| Web term | Lua / WoW term | Note |
| --- | --- | --- |
| `.d.ts` / TypeScript interface | LuaLS `---@meta` contract with `---@class` / `---@field` | Types are comments; the game ignores them |
| npm package | Embedded library (LibStub) or a separate AddOn listed in `## Dependencies` | No package manager in the game |
| `import` / ES module | `.toc` file order plus the private namespace from `local addonName, ns = ...` | No `require` in WoW |
| props | An options table passed to a constructor; mixins and XML `<KeyValues>` | See note 02 |
| event listener | `frame:RegisterEvent` + `OnEvent` script (game events) or `SetScript`/`HookScript` (widget scripts) | Two different systems |
| `localStorage` | SavedVariables (declared in `.toc`, written on reload or logout) | Not available until `ADDON_LOADED` |
| CSP / sandboxing | Taint and protected functions; combat lockdown | Restrictions you cannot opt out of |
| unit test runner (Jest) | busted or a custom LuaJIT runner (section 7.2) | `describe` / `it` look the same |
| ESLint | luacheck; LuaLS or wowlua-ls diagnostics | Section 7.3 |

## 7. Verifying WoW code without the game

The rule for agents: **never trust a WoW API fact from memory or from a wiki when a pinned primary source can answer it**, and never call a change done until the mechanical checks pass. This section is the tooling that makes that rule cheap to follow.

### 7.1 An API lookup CLI over Blizzard's Forever API docs

**Ground truth.** Blizzard ships machine-readable API documentation as Lua files in `Interface/AddOns/Blizzard_APIDocumentationGenerated/`; Gethe/wow-ui-source mirrors them per client branch. On 2026-12-17 the `forever` branch head is `28a0b34` ("1.60.1 (71427)", committed 2026-12-14) with **644** entries in that folder: 643 Lua documentation files plus `Blizzard_APIDocumentationGenerated.toc` (verified (Blizzard source) via the GitHub API; corrected in verification, this said 644 documentation files). DaylightUI's checkout is pinned to an older commit, `e3ecc27` ("1.60.1 (70205)", 2026-10-03), which has 640 Lua documentation files; DaylightUI's fetch script downloads all of them, putting 69 widget-type files in `tests/blizzard/` and the other 571 in `tests/blizzard/api/` (572 entries there with its `FILES.txt`) (verified (local) and via the GitHub API; corrected in verification, this said the pinned commit had 572 files). Three more files and three months of patches separate the two pins, so **pin VaultUI to a current commit, not to DaylightUI's**.

Each file calls `APIDocumentation:AddDocumentationTable{...}` with `Functions`, `Events` and `Tables`. Field names counted across DaylightUI's copy (verified (local), a count only): `Arguments`, `Returns`, `Payload`, `Namespace`, `LiteralName`, and secret-related keys such as `SecretArguments` (3,313 entries in the non-widget files under `api/`, 3,942 with the widget files; corrected in verification; its values are `AllowedWhenUntainted`, `AllowedWhenTainted` or `NotAllowed`), `SecretReturns`, a family of `SecretWhen...` predicates, `ReturnsNeverSecret`, `ConstSecretAccessor`, `SecretInChatMessagingLockdown`, `HasRestrictions`, plus per-field `NeverSecret` / `ConditionalSecret` / `SecretValue`.

**What DaylightUI's tool teaches** (read to learn; we write our own): run the doc files in a sandbox whose `AddDocumentationTable` collects entries; translate secret flags into plain words ("secret in combat", "refuses secret arguments from addon code"); group widget methods by widget type because the same method can accept secrets on a `FontString` and refuse them on a `Button` (verified (local): its output for `SetText`); list partial matches; show where the repo already calls the name; and say "not documented doesn't mean missing" with a pointer to the UI source. Running it showed, for example, that `UnitHealth`'s returns are flagged secret always, not only in combat (verified (local), Blizzard docs at DaylightUI's pinned commit; re-checked in verification on `28a0b34`: `UnitDocumentation.lua` still has an unconditional `SecretReturns = true` with `SecretArguments = "AllowedWhenUntainted"`).

**Proposed VaultUI tool** (`tools/forever-api/`):

| Piece | Language | Job |
| --- | --- | --- |
| `fetch.ts` | Bun TS | Download the doc files (and optionally the whole UI source) for the commit in `tools/forever-api/PIN` into `.cache/wow-ui-source/<sha>/` (gitignored: Blizzard's code, and the mirror repo has no licence, verified via the GitHub API) |
| `extract.lua` | LuaJIT | Load the doc files in a sandbox, write `.cache/forever-api/<sha>.json` (one index every other tool reads) |
| `cli.ts` (`bun run api <query> [--json]`) | Bun TS | Lookup and plain-English output as above; `--json` for hooks and subagents |
| `bun run api:diff <old> <new>` | Bun TS | What changed between two pins (new, removed, newly secret); run after every game patch |
| `bun run api:globals` | Bun TS | Emit the list of documented global names for luacheck's `read_globals` (section 7.3) |
| `bun run blizz:grep <pattern>` | Bun TS | `rg --no-ignore` over the cached UI source, for anything the docs do not cover (FrameXML mixins, templates, Edit Mode) |

Why the split: the doc files are Lua, so a Lua loader is the simplest correct parser; the rest follows the owner's Bun TypeScript standard. LuaJIT is already installed (verified (local)).

Two gotchas:

- Claude Code's content search **respects `.gitignore` by default** (official, <https://code.claude.com/docs/en/large-codebases.md>). That is good (Blizzard's 600+ files never flood normal searches) but means agents must search the cache on purpose, through `blizz:grep` or the skill.
- The docs have known oddities: note 02 found `issecretvalue` itself flagged `AllowedWhenUntainted`, which read literally contradicts its purpose. The tool should print flags verbatim alongside the plain-English reading so a human can judge.

**MCP server or CLI?** A CLI plus a skill works in every agent that can run a shell command, costs nothing at session start and needs no approval prompt. An MCP server (`.mcp.json`, stdio, `bun tools/forever-api/mcp.ts`) only pays off if a non-shell surface (for example claude.ai chat or a cloud session without the cache) needs the lookup. Community prior art exists for the MCP route: falkicon/mechanic exposes WoW addon test and stub tools over MCP (community, <https://skills.sh/falkicon/mechanic/s-test>; Forever support not stated). **Start with the CLI.**

**Keeping the pin fresh.** A weekly GitHub Actions job can compare the pin with the branch head and open a pull request that bumps it and attaches `api:diff` output. Mind the owner's Actions-minutes concern (vanishs-vault rule 11); weekly and path-filtered is cheap.

### 7.2 Headless Lua tests with a fake WoW environment

What a fake environment can and cannot prove:

| Can test headlessly | Cannot test headlessly (needs the game) |
| --- | --- |
| Pure logic: token resolution, style recipes, prop validation, plugin registry, callback/event bus, error-catcher formatting and de-duplication | How anything **looks**: textures, fonts, gradients, animations, pixel snapping |
| Lifecycle order: files run, then SavedVariables, then `ADDON_LOADED`, `PLAYER_LOGIN`, `/reload` | **Taint** propagation and "action blocked" errors; secure template behaviour |
| Event handling, `C_Timer` with a fake clock, combat-lockdown queues (by toggling a fake `InCombatLockdown`) | Real secret-value behaviour under restrictions (only simulated) |
| Secret-value misuse, approximately: a wrapper value that errors on arithmetic, ordering, indexing, length | Edit Mode interplay, real event timing, server data, performance under load |

Options:

| Option | What it is | For | Against |
| --- | --- | --- | --- |
| A. Own harness | Our own fake client (frames, scripts, events, timers, SavedVariables, secret wrapper) run by **busted** (`describe`/`it`, spies and stubs; supports Lua 5.1 and LuaJIT; official, <https://lunarmodules.github.io/busted/>) | Full control; the owner learns Lua by building it; DaylightUI shows it scales to about 290 test files (section 5.3) | Large upfront work; must track client changes ourselves |
| B. CheckThat toolkit | MIT-licensed (community, <https://github.com/NullStatBonus/wow-checkthat>, licence file read 2026-12-17). Offline `ct test` loads an addon's `.toc` against "measured API surfaces" of Classic Era and **WoW Forever**; simulates lifecycle, `/reload`, combat lockdown, `C_Timer`, `OnUpdate`, clicks and hovers; replays live API answers recorded in game with its CTProbe addon; in-game guided test plans whose results export as JUnit XML or Markdown (community, its README and CurseForge page, last updated 2026-12-10) | Forever-aware today; links offline tests to in-game test plans and evidence | Young, single-maintainer project with a fast-moving contract (its agent-integration doc carries version numbers that change); unknown depth for a UI-suite-sized fake; an external dependency in CI |
| C. Mixed | busted with tiny stubs for pure logic; option A or B for `.toc`-level lifecycle tests; in-game smoke tests for rendering and taint | Cheapest path to value; logic tests do not depend on anyone's fake client | Two test styles to learn |

**Recommendation: C, after a one-day spike on CheckThat.** Whatever the harness, the design rule that makes testing possible is to keep WoW calls at the edges: components and plugins call a thin adapter module (`Game.UnitHealth`, `Game.CreateFrame`) that tests replace. Web analogy: not calling `fetch` directly inside a React component, so tests can inject a fake.

A note on secret values in fakes: plain Lua cannot make `x == nil` call a metamethod, so a fake secret cannot reproduce an error on `== nil` (DaylightUI's stub says so in a comment; verified (local)). Whether the **client** errors on `secret == nil` is itself disputed: DaylightUI's comment says it does; wowlua-ls's docs list `==`/`~=` against `nil` as allowed (community, <https://tradeskillmaster.github.io/wowlua-ls/guide/secrets.html>). See Open questions: settle it with an in-game probe before writing a rule.

### 7.3 Static analysis: luacheck, LuaLS, wowlua-ls

| Tool | Status here | Good at | Limits |
| --- | --- | --- | --- |
| **luacheck** 1.2.0 | Installed (verified (local)); DaylightVault already uses it with a hand-kept WoW globals list | Fast per-file: syntax, undefined and leaked globals, unused variables, shadowing. Ideal in a `PostToolUse` hook | Knows nothing about types or WoW semantics; the globals list must be maintained (generate it with `api:globals`) |
| **LuaLS** (`lua-language-server`) | Not installed (verified (local)); Claude Code's official `lua-lsp` plugin wraps it (official) | Type checks against `---@meta` contracts; `--check=<path> --checklevel=Warning` writes a diagnosis report for CI (official, <https://luals.github.io/wiki/usage/>; output format and exit code not documented there, so test it) | No WoW knowledge without an annotation pack; whether Ketho's WoW annotations cover Forever is **unverified** |
| **wowlua-ls** v0.41.0 | Not installed; GPL-3.0 (verified via GitHub API), from the TradeSkillMaster organisation, first created 2026-03 | Built for WoW: flavor filtering with **`forever`** as a flavor, TOC and XML awareness, and secret-value diagnostics (`secret-arithmetic`, `secret-comparison`, `secret-table-key`, `secret-access`, `secret-argument`) with guard narrowing for `issecretvalue` / `canaccessvalue`; `wowlua_ls check <dir>` exits 1 on findings, suitable for CI and hooks (community, <https://tradeskillmaster.github.io/wowlua-ls/guide/cli.html>) | Its secret annotations are generated from the **retail** (`live`) branch's docs and then applied to retail and Forever (community, its stub-generation page); Forever's rules can differ (note 02 found retail-only rules on the wiki). It reads `.wowluarc.json`, not `.luarc.json`, and running it next to LuaLS in one editor duplicates every diagnostic (its getting-started page). Pre-1.0 and young |

**A gap that luacheck and LuaJIT leave open: Lua 5.2+ syntax.** WoW runs Lua 5.1 (brief; note 02 lists "Lua 5.2+ syntax" as a common fault), but a local test on 2026-12-17 showed that luacheck 1.2.0 with `--std lua51` reports **no error** for `goto` and `::label::`, or for the `//` integer-division operator, and that LuaJIT (the test runner, and also what `lua` points to on this machine) **runs** `goto` code happily (verified (local), scratch files; re-run in verification with the same result). LuaJIT does **reject** `//` with a syntax error (re-checked in verification), so a headless LuaJIT test catches `//` but not `goto`. Code with `goto` passes lint and headless tests and then fails to load in game. Close the gap with a real Lua 5.1 parser (`luac5.1 -p` from a PUC-Rio Lua 5.1 build) in the edit hook and CI, or at minimum a pattern check for `goto`, `::name::`, `//` and other 5.2+ constructs. (Corrected in verification: this heading said no listed tool closes the gap. CheckThat, option B in 7.2, documents that `ct test` scans every TOC-loaded file for LuaJIT-only syntax that Lua 5.1 rejects, naming `goto` and `::label::`, and fails the load step; community, its `docs/offline-and-recordings.md`, not tested here. wowlua-ls's diagnostics list has only a generic `syntax` error, so whether it flags `goto` is unverified.)

Recommendation:

1. **luacheck** in the Claude Code `PostToolUse` hook and in husky's pre-commit (already the owner's pattern), with WoW globals generated from our API index.
2. **LuaLS** through the `lua-lsp` plugin for live type feedback against our contracts, plus `--check` in CI.
3. **wowlua-ls `check` in CI as non-blocking** for a trial period, compared against our Forever API index. Promote it to blocking only if its Forever secret findings match the forever docs. Using GPL-3.0 software as a development tool does not affect VaultUI's own licence (it is not shipped).
4. A **`secret-values-check`** skill and the `taint-auditor` subagent (section 8) cover what no linter can: secure templates, taint, combat lockdown.

### 7.4 Hooks: wiring the checks into the agent loop

Claude Code hooks (official, section 3.5) and husky git hooks run **the same Bun scripts**, so humans, Claude Code and other agents hit identical checks.

| When | Mechanism | What runs | Effect |
| --- | --- | --- | --- |
| After Claude edits a file | Claude Code `PostToolUse`, matcher `Edit\|Write` | `bun scripts/agent-hooks/after-edit.ts`: by extension, `.lua` → luacheck on that file; `.toc` → our TOC validator (interface `16001`, listed files exist, required fields); `.md` → `rumdl check --fix`; `.ts`/`.json` → Biome | Exit 2 with findings on stderr, which Claude sees and fixes in the same turn; must stay fast (seconds) |
| Session start | Claude Code `SessionStart` | `bun scripts/agent-hooks/session-start.ts` prints facts: pinned Blizzard commit and build, whether the cache exists, which tools are on the PATH | Context, phrased as facts (the docs warn against command-like text) |
| Before Claude stops (optional) | Claude Code `Stop` | `bun run check:changed` (luacheck, tests for touched addons) | Exit 2 once if failing; skip when `stop_hook_active` is true to avoid loops; opt-in, since it slows every turn |
| Commit | husky pre-commit | Existing DaylightVault scripts (secrets, rumdl, lint-staged with Biome and luacheck) | Same checks for humans and all agents |
| Push / pull request | husky pre-push, GitHub Actions | luacheck, LuaLS check, tests, TOC validation, wowlua-ls (non-blocking) | Authority of last resort |

Enforcement belongs in **permissions**, not hooks (official): in `.claude/settings.json`, deny `Bash(git commit --no-verify *)`, `Edit(./.cache/**)` and reads of `.env*`; ask before `git push`, `git tag` and `gh release`; allow the read-only and check commands so agents are not stopped by prompts.

Caveat on the `--no-verify` rule (added in verification): Claude Code matches everything before the first `*` literally, and its permissions page warns that Bash rules which try to constrain a command's arguments are fragile. `Bash(git commit --no-verify *)` therefore does not match `git commit -m "x" --no-verify` or the short form `git commit -n`. A `*` may sit anywhere in a rule (same page), so `Bash(git *--no-verify*)` covers more orderings and `git push --no-verify` too, but no pattern is complete; CI on the pull request stays the real backstop.

### 7.5 The human in-game smoke test

Some things only the game can answer (7.2). Make that step small, specific and machine-readable:

- **A template**, `docs/agents/in-game-smoke.md`, and an `in-game-smoke-test` skill that turns a change into a numbered checklist of 5 to 15 steps, each with the exact slash command and the expected result. Standard steps: link the dev build into AddOns (the owner's `dev-link` script; needs a write outside the sandbox, so a human runs it), `/reload`, check for load errors, open the changed UI, repeat in combat against a target dummy (taint and "action blocked"), `/reload` again to prove SavedVariables persist, and, when secret values are involved, a test in restricted content.
- **Reading results back without asking the human to copy text:** the client writes `Logs/FrameXML.log`, which records `.toc` and XML load problems (verified (local): an entry for a `.toc` that could not be opened). Our error catcher (deliverable 3) should save captured Lua errors, with stacks, to its SavedVariables, which the client writes to `WTF/Account/<account>/SavedVariables/<Addon>.lua` on `/reload` or logout (path verified (local); write timing from memory, corroborated only by CheckThat's README, which tells testers to `/reload` or log out so the game saves the run: community, not a Blizzard source). A skill can then read both files after the human's session. **Privacy:** that path contains the account name; the skill must never print or commit it. (Corrected in verification: this said CheckThat's agent docs give the same warning about `ct doctor`. I did not find that warning in CheckThat's current README, `AGENTS.md`, agent-integration, setup or FAQ pages; its agent-integration page does say exported results never hold character, realm, BattleTag, chat or guild names.)
- **Optional structure:** if the CheckThat spike goes well, express smoke tests as its plans and harvest results as JUnit XML.

## 8. Proposed layout for VaultUI

A proposal for the plan and an ADR, not a decision. Folder names for the addons follow whatever note 13 (monorepo tooling) settles; `addons/` is a placeholder.

### 8.1 Tree

```text
AGENTS.md                         # source of truth for every agent (under ~150 lines)
CLAUDE.md                         # "@AGENTS.md" + a few Claude-only notes
.claude/
  settings.json                   # hooks, permissions, enabledPlugins (lua-lsp)
  rules/
    forever-lua.md                # paths: "**/*.{lua,toc,xml}" (quote it, see 3.2; corrected in verification); the Forever platform rules
    contracts.md                  # paths: "**/contracts/**/*.lua"; how to edit ---@meta files
    docs.md                       # paths: docs/**/*.md; ADR, spec and worklog conventions
  skills/                         # all at the root (nested skills don't load under the sandbox)
    wow-api-lookup/               # SKILL.md + references/flags.md (what each secret flag means)
    new-component/                # SKILL.md + assets/ (spec, contract, test, example templates)
    new-plugin/                   # SKILL.md + assets/ (toc, plugin entry, contract stub)
    secret-values-check/          # SKILL.md + references/checklist.md
    in-game-smoke-test/           # SKILL.md + scripts/read-results.ts
    record-decision/              # SKILL.md (uses docs/decisions/TEMPLATE.md)
    release-addon/                # SKILL.md, disable-model-invocation: true
    bump-blizzard-pin/            # SKILL.md, disable-model-invocation: true
    forever-debug/                # adapted from wowforeverguides "Debug a Forever Error"
    forever-review/               # adapted from "Review Before I Ship"; context: fork
    forever-port/                 # adapted from the two porting prompts
    forever-settings/             # adapted from "Settings Panel and Addon Compartment"
    README.md                     # what each skill is for, the bar for adding one, attributions
  agents/
    lua-reviewer.md
    taint-auditor.md
    verifier.md
    api-researcher.md
    docs-sync.md
    README.md                     # no frontmatter, so Claude Code treats it as documentation
  output-styles/
    lua-for-web-devs.md           # optional; keep-coding-instructions: true
addons/
  VaultComponentsLib/
    AGENTS.md  CLAUDE.md          # nested pair (CLAUDE.md = "@AGENTS.md")
    contracts/*.lua               # ---@meta public API
    tests/
  VaultUI/
    AGENTS.md  CLAUDE.md
    contracts/*.lua               # internal API + plugin API
    tests/
  <ErrorCatcher>/
    AGENTS.md  CLAUDE.md
    tests/
docs/
  glossary.md
  agents/
    review-checklist.md           # shared by forever-review, lua-reviewer, Copilot review
    in-game-smoke.md              # template
    upstream-wowforeverguides.md  # index: upstream prompt -> our skill, URL, last reviewed
  decisions/README.md             # ADR index
  specs/<addon>/*.md
tools/forever-api/                # PIN, fetch.ts, extract.lua, cli.ts
scripts/agent-hooks/              # after-edit.ts, session-start.ts, stop-check.ts (Bun)
scripts/hooks/                    # husky scripts, reused from DaylightVault
.luacheckrc  .luarc.json          # (.wowluarc.json only if wowlua-ls is adopted)
.gitignore                        # .cache/, CLAUDE.local.md, .claude/settings.local.json
```

Not included on purpose: `.claude/commands/` (superseded by skills), `.mcp.json` (no server needed yet), `.cursor/`, `.github/copilot-instructions.md`, `.agents/` (add each only when the owner actually uses that tool, generated from the Claude files), `llms.txt` (only for a future public docs site).

### 8.2 Skills

Bar for a skill (the owner's own vanishs-vault policy, which matches Anthropic's guidance): project-specific or fixing a recurring mistake; anything mechanically checkable becomes a hook or test instead. Names equal folder names, lowercase-hyphen, descriptions under 1,024 characters, so the same files work in Claude Code, VS Code and Codex (section 4).

| Skill | Phase | Invoked by | What it does |
| --- | --- | --- | --- |
| `wow-api-lookup` | 1 | Claude or human | Before using any game function, event or widget method: run `bun run api <name>`, read secrecy and argument rules, search the Blizzard source when undocumented, check `docs/decisions/` for known exceptions. `allowed-tools: Bash(bun run api *) Bash(bun run blizz:grep *)` |
| `new-component` | 1 | Human (`/new-component <Name>`) or Claude | Spec page → `---@meta` contract → implementation → tests → example in the lab/gallery addon; checks the Blizzard component it replaces; runs checks |
| `new-plugin` | 2 | Human or Claude | A VaultUI plugin AddOn: `.toc` with dependencies, registration through the public plugin API only, contract stub, tests |
| `secret-values-check` | 1 | Claude or human; preloaded by `taint-auditor` | Audit a diff: every value from a secret-capable API is only stored, passed or handed to an accepting widget; guards use `issecretvalue`/`canaccessvalue`; no arithmetic, ordering, table keys or length on it |
| `in-game-smoke-test` | 1 | Claude or human | Write the human checklist for a change (7.5); afterwards read `FrameXML.log` and the catcher's SavedVariables and summarise, never printing the account path |
| `record-decision` | 1 | Claude or human | Next ADR number, template, index line |
| `release-addon` | 2 | **Human only** (`disable-model-invocation: true`) | Per-addon version bump, changelog, tag, release; never touches the other addons (the brief's independent-release rule) |
| `bump-blizzard-pin` | 2 | **Human only** | Fetch the newest `forever` commit, run `api:diff`, run tests, write a summary, open a branch |
| `forever-debug`, `forever-review`, `forever-port`, `forever-settings` | 1-2 | Claude or human | Platform know-how adapted from wowforeverguides.com (section 9) |

Sketch of one `SKILL.md` frontmatter (my own wording; spec-compliant fields first, Claude Code extensions after):

```yaml
---
name: wow-api-lookup
description: >-
  Check a WoW: Forever game function, event or widget method against Blizzard's
  pinned API docs before using it: does it exist, its arguments and returns, when
  it returns secret values, and whether it accepts secrets from addon code. Use
  before calling any C_ namespace function, Unit* function, widget method or event.
metadata:
  owner: vaultui
allowed-tools: Bash(bun run api *) Bash(bun run blizz:grep *)
---
```

### 8.3 Subagents

| Agent | Tools | Preloads | Job |
| --- | --- | --- | --- |
| `lua-reviewer` | Read, Grep, Glob, Bash | `forever-review`, `wow-api-lookup` | Review Lua diffs: Lua 5.1 only (no `goto`, which slips past luacheck and LuaJIT; no `//`, which slips past luacheck, though LuaJIT rejects it; corrected in verification), no leaked globals, contract conformance, `OnUpdate` cost, SavedVariables timing, API claims checked with the tool. Read-only; returns findings with file and line |
| `taint-auditor` | Read, Grep, Glob, Bash | `secret-values-check` | Taint, secure templates, protected calls, combat lockdown, hooks on Blizzard frames (`hooksecurefunc`/`HookScript` instead of replacing functions), secret values |
| `verifier` | Read, Grep, Glob, Bash | none | The owner's existing pattern: run `bun run check` and the tests, report passed / failed / not run, and list what only the game can verify |
| `api-researcher` | Read, Grep, Glob, Bash | `wow-api-lookup` | Answer "can Forever do X?" from the API index, the Blizzard source cache and the installed addons (read-only), with citations; keeps heavy searching out of the main context |
| `docs-sync` | Read, Grep, Glob, Edit | none | After a change, update contracts, specs, glossary, ADR index and `WORKLOG.md` |

Sketch (my own wording). The `description` is quoted because "WoW: Forever" contains a colon followed by a space, which breaks an unquoted YAML value; Claude Code skips a subagent file whose frontmatter does not parse (official, sub-agents page). The unquoted first draft failed Bun's YAML parser (corrected in verification):

```markdown
---
name: taint-auditor
description: "Audits Lua changes for taint, combat-lockdown and secret-value mistakes in WoW: Forever addons. Use after editing code that touches secure frames, Blizzard frames, action buttons, unit data or anything run in combat."
tools: Read, Grep, Glob, Bash
skills:
  - secret-values-check
---

You audit VaultUI Lua changes for taint and secret-value problems. ...
```

A copyright guard is worth a mechanical check rather than an agent: an optional local script that compares new Lua files against the owner's local DaylightUI checkout (and any other reference addon on disk) by overlapping token runs, and flags long matches. It never runs in CI (those checkouts are not there), only on the owner's machine before a commit.

### 8.4 Hooks and settings

```json
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json",
  "hooks": {
    "SessionStart": [
      { "hooks": [{ "type": "command", "command": "bun \"$CLAUDE_PROJECT_DIR\"/scripts/agent-hooks/session-start.ts", "timeout": 20 }] }
    ],
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [{ "type": "command", "command": "bun \"$CLAUDE_PROJECT_DIR\"/scripts/agent-hooks/after-edit.ts", "timeout": 30 }]
      }
    ]
  },
  "permissions": {
    "allow": ["Bash(bun run check *)", "Bash(bun run test *)", "Bash(bun run api *)", "Bash(luacheck *)", "Bash(git status *)", "Bash(git diff *)", "Bash(git log *)"],
    "ask": ["Bash(git push *)", "Bash(git tag *)", "Bash(gh release *)"],
    "deny": ["Bash(git *--no-verify*)", "Edit(./.cache/**)", "Read(./**/.env*)"]
  },
  "enabledPlugins": { "lua-lsp@claude-plugins-official": true }
}
```

The JSON shape follows the docs and the owner's working vanishs-vault file (official and verified (local)). The first deny rule was `Bash(git commit --no-verify *)` before verification; it is widened here for the reason in 7.4's caveat (corrected in verification). `enabledPlugins` maps `plugin-name@marketplace-name` to a boolean; in project settings it turns the plugin on for everyone but does not install it, so each person still runs `/plugin install lua-lsp@claude-plugins-official` and installs `lua-language-server` (official, <https://code.claude.com/docs/en/settings-reference.md>). Permission rules are checked deny first, then ask, then allow, and an allow rule cannot carve an exception out of a deny (official, <https://code.claude.com/docs/en/permissions.md>).

### 8.5 What goes in root AGENTS.md (outline)

1. One paragraph: what VaultUI is; the three addons and their folders; link to `docs/plan/BRIEF.md`.
2. Commands: install, check, test, API lookup, Blizzard source search, dev-link.
3. Platform rules that apply everywhere (short; details in `.claude/rules/forever-lua.md`): Forever is the modern client, interface `16001`, Lua 5.1; Blizzard's pinned Forever docs beat the wiki; check every API with the tool; secret values; combat lockdown.
4. Copyright: never copy DaylightUI, EllesmereUI, Blizzard UI code or wowforeverguides.com text; read to learn, write our own.
5. Where things live: glossary, specs, contracts, ADR index, skills README, worklog.
6. Working agreements: the owner writes in web terms (map with the glossary and teach the WoW term); every decision is an ADR; update `WORKLOG.md` before stopping; one addon per change; never push, merge, tag or release unless asked; hooks must run; Conventional Commits.

## 9. Plugging in the wowforeverguides.com prompt library

The licence question is covered in note 02 (`02-wowforeverguides-and-ai-prompts.md`): the site publishes no licence and its terms allow personal reference only, so **verbatim copies stay out of the public repository** unless the owner gets written permission (then record it in an ADR). This section assumes original adaptations that link to the source.

### 9.1 From a chat workflow to an agent workflow

The site tells readers to paste a system prompt, then a task prompt, then a review prompt (note 02). Each step has a native home in an agent repository:

| Chat-era step | Agent-repository equivalent | Loads |
| --- | --- | --- |
| "System Prompt for AI Models" | `AGENTS.md` (short list) + `.claude/rules/forever-lua.md` (path-scoped) | Automatically, only when Lua, TOC or XML files are touched |
| A task prompt with `{BRACE}` placeholders | A skill with `arguments` / `$ARGUMENTS` | When its description matches, or by `/name` |
| "Review Before I Ship" | `forever-review` skill run with `context: fork` in the `lua-reviewer` subagent, or the subagent preloading it | On demand, in a separate context so the review is not biased by the writing session |
| "Grade the answer, write a `/run` probe" | `wow-api-lookup` + `in-game-smoke-test` | On demand |
| API cheatsheet, patterns, pitfalls | `references/` files inside the relevant skills, in our own words, verified against the pinned docs | Only when the skill points at them |

### 9.2 Mapping

| Upstream prompt or page | VaultUI home | Change from upstream |
| --- | --- | --- |
| System prompt | `.claude/rules/forever-lua.md` + `AGENTS.md` | Drop the "skin and inform, don't replace Blizzard frames" policy and the secure-snippet ban (they conflict with a UI suite; note 02); drop "emit whole files"; keep one "verified against pin X" line instead of per-rule build history |
| Create a Forever Addon | `new-component`, `new-plugin` | Target VaultUI's structure, run checks instead of pasting files |
| Port a Midnight / Classic Era Addon | `forever-port` | Keep "decide first, refuse if impossible" |
| Secret-Safe Unit Strip | An example in `secret-values-check/references/` | A worked example, not a skill |
| Debug a Forever Error | `forever-debug` | Add: read the error catcher's saved errors and `FrameXML.log`; check the API with the tool |
| Review Before I Ship | `forever-review` + `docs/agents/review-checklist.md` | Headings rewritten for a UI suite: interface and TOC, Lua 5.1, API existence on Forever, secret values, taint and combat lockdown, hooks on Blizzard frames, SavedVariables timing, contract conformance, private-API leaks, performance, copyright |
| Settings Panel and Addon Compartment | `forever-settings` | VaultUI's own options UI is built from VaultComponentsLib; the Blizzard Settings entry becomes a launcher |
| Timer Without a Poll Loop | A rule line in `forever-lua.md` | Too small for a skill |

### 9.3 Provenance and drift

- Each adapted skill names its inspiration in the body ("Adapted from: <URL>, reviewed 2026-12-17") and in `metadata` (string values only, per the Agent Skills spec). `docs/agents/upstream-wowforeverguides.md` lists every upstream prompt, its URL and anchor, our skill, and the last review date.
- Optional (note 02, option C): a Bun script that fetches the upstream pages into gitignored `.cache/`, hashes each prompt block, and reports which ones changed since our last review. Only URLs, anchors and hashes are committed, never upstream text.
- Every rule taken from the site is re-verified against the pinned Forever docs or an in-game probe before it enters a rule file; the site itself says its prompts have not been tested in game (note 02).

## 10. Feasibility verdicts

| Idea | Verdict | Why |
| --- | --- | --- |
| `AGENTS.md` as the single source, `CLAUDE.md` importing it | **Doable** | Documented by Anthropic; already the owner's DaylightVault pattern |
| Nested per-addon `AGENTS.md` that every tool loads | **Partly** | Claude Code needs a sibling `CLAUDE.md` importer; Codex only loads files between the repo root and the start folder |
| Skills that work unchanged in Claude Code, VS Code/Copilot and Codex | **Partly** | Same `SKILL.md` format, but Codex reads `.agents/skills/` and Claude Code ignores `.agents/`; needs per-skill symlinks (documented by Codex) or a mirror script. Cursor/Grok Build reads `.claude/skills/` for compatibility; Copilot in VS Code loses `.claude/skills/` when the Local harness goes in February 2027 (corrected in verification) |
| Per-addon nested skills | **Risky** | Do not load while the Bash sandbox is on (official); keep skills at the root with `paths:` |
| Our own Forever API lookup CLI | **Doable** | Docs are machine-readable Lua, pinned per commit; DaylightUI proves the approach; about a day's work |
| Treating the API docs as complete | **Not doable** | Mixins, templates, FrameXML functions and Edit Mode are not in the generated docs; the tool must fall back to source search, and some flags look wrong (`issecretvalue`) |
| Committing Blizzard's UI source or API docs to the repo | **Bad idea** | Blizzard's code; the mirror has no licence; download into a gitignored cache instead |
| Headless tests for logic and lifecycle | **Doable** | busted or CheckThat; DaylightUI shows scale |
| Headless tests for rendering, taint and real secret behaviour | **Not doable** | No renderer or taint engine outside the client; these stay in the in-game smoke test |
| Faithful secret-value fakes | **Partly** | Plain Lua cannot trap `== nil`; client behaviour on `== nil` is itself disputed between sources |
| luacheck in an edit hook | **Doable** | Installed, fast, already used by the owner |
| Relying on luacheck and LuaJIT tests to catch Lua 5.2+ syntax | **Not doable** | Verified locally: both accept `goto`; luacheck also accepts `//` (LuaJIT rejects it). Add a PUC-Rio Lua 5.1 `luac -p` gate, or rely on CheckThat's built-in Lua 5.1 scan if it is adopted (its docs; corrected in verification) |
| LuaLS type checks via `---@meta` contracts and the `lua-lsp` plugin | **Doable** | Official plugin; needs `lua-language-server` installed on each machine |
| wowlua-ls secret diagnostics as a blocking gate | **Risky** | Young, pre-1.0, and its secrecy data comes from the retail branch; trial as non-blocking first |
| An MCP server for the API lookup on day one | **Not worth it yet** | CLI + skill covers every shell-capable agent with no approval prompts |
| Agents reading in-game results (FrameXML.log, catcher SavedVariables) | **Doable, with care** | Files exist on disk; must never echo the account name in the path; SavedVariables only update on `/reload` or logout |
| Agents starting the game or running in-game tests themselves | **Not doable / not wanted** | The sandbox blocks launching apps and writes outside the repo; in-game steps stay human (CheckThat makes the same "never plays for you" choice) |
| `llms.txt` in the repository | **Not useful** | Coding agents don't load it automatically; revisit for a public docs site |
| Verbatim wowforeverguides prompts in the repo | **Not doable** | No licence (note 02); adapt in our own words with links |
| Hooks as security enforcement | **Bad idea** | The docs say hook `if` filters are best-effort; enforce allow/deny with permissions |

## 11. Terms to correct

Terms from `BRIEF.md` (and the task) that are imprecise for this topic. Note 02 covers the component and plugin terms; these are the agent-tooling ones.

| Owner's term | Proper term | Why it matters |
| --- | --- | --- |
| "AI prompts ... brought into the project" / "System Prompt for AI Models" | **Project instructions** (`AGENTS.md`, `CLAUDE.md`, rules) and **skills** | In Claude Code the system prompt is the tool's own; your files are added as project context. Calling them system prompts leads people to paste them into chats, where they drift |
| "hooks" | Three different things here: **git hooks** (husky), **Claude Code hooks** (`.claude/settings.json`), and **WoW hooks** (`hooksecurefunc`, `HookScript`, callback registries in the plugin API) | Always qualify the word in docs, ADRs and commit scopes |
| "plugins" | **VaultUI plugins** (separate AddOns using VaultUI's API) versus **Claude Code plugins** (packaged skills, agents, hooks, MCP servers) | Same word, unrelated systems |
| "workflows" | **GitHub Actions workflows** (CI) versus Claude Code **dynamic workflows** (scripted multi-agent runs) | The brief means CI |
| "slash commands" | **Skills** (custom commands were merged into skills; `.claude/commands/` is legacy) | New procedures should be skills |
| "set up for agent discovery" | **Progressive disclosure**: descriptions are always visible, bodies load on use, bundled files load when referenced | Discovery quality depends on the `description` line, not the body; in Codex CLI 0.176+ it depends on the skill **name**, because descriptions are left out of the initial list by default (corrected in verification) |
| "agentic-first" | Fine as a goal; concretely: instructions, skills, subagents, and **mechanical checks** (hooks, lint, tests) | Without the checks, instructions are only advice |
| "spec" (for components) | **Prose spec** plus a **LuaLS definition file** (`---@meta`) | The definition file is the Lua analogue of a `.d.ts` file and is checkable |
| "private APIs ... closed to plugins" | **Not exported** (file-local `local`s, private namespace table); LuaLS `---@private` only warns | Lua has no access control at run time |

## Open questions

1. **Which agents besides Claude Code will the owner actually use?** If Codex, decide between committed per-skill symlinks under `.agents/skills/` and a mirror script (corrected in verification: per-skill symlinks are the form Codex documents). If Cursor or Copilot review, add their generated files. Until then, `AGENTS.md` alone covers them.
2. **ADR needed:** VaultUI uses `AGENTS.md` + `CLAUDE.md` import (DaylightVault style), reversing vanishs-vault's "Claude Code only, no `AGENTS.md`" rule for this repository. Confirm.
3. **Test harness:** own busted harness, CheckThat, or a mix? A one-day spike on CheckThat against a small VaultComponentsLib component would answer it.
4. **Secret-value semantics to probe in game** before writing rules: does `secret == nil` error on Forever (DaylightUI's stub comment says yes, wowlua-ls's docs say no); does `issecretvalue` accept secrets from addon code despite its doc flag (note 02); is `UnitHealth` really secret out of combat as the docs flag it.
5. **Linters:** install `lua-language-server` (and the `lua-lsp` plugin) on the owner's machine? Trial wowlua-ls in CI?
6. **Error catcher format:** should the catcher's SavedVariables format be designed so agents can read it (stable keys, no account data), as section 7.5 proposes?
7. **Who bumps the Blizzard pin** after a patch: a weekly Actions job opening a pull request, or the owner running `/bump-blizzard-pin`?
8. **Output style:** does the owner want the optional "Lua for web developers" output style, or the built-in Learning style, while learning Lua?

## Sources

Official documentation (fetched 2026-12-17):

- Claude Code docs index: <https://code.claude.com/docs/llms.txt>
- Memory, `CLAUDE.md`, `AGENTS.md`, rules: <https://code.claude.com/docs/en/memory.md>
- Skills: <https://code.claude.com/docs/en/skills.md>
- Subagents: <https://code.claude.com/docs/en/sub-agents.md>
- Hooks reference and guide: <https://code.claude.com/docs/en/hooks.md>, <https://code.claude.com/docs/en/hooks-guide.md>
- Settings and settings reference: <https://code.claude.com/docs/en/settings.md>, <https://code.claude.com/docs/en/settings-reference.md>
- Permissions: <https://code.claude.com/docs/en/permissions.md>
- MCP: <https://code.claude.com/docs/en/mcp.md>
- Monorepos and large codebases: <https://code.claude.com/docs/en/large-codebases.md>
- Features overview: <https://code.claude.com/docs/en/features-overview.md>
- Code intelligence plugins (lua-lsp): <https://code.claude.com/docs/en/plugins/code-intelligence.md>
- Output styles: <https://code.claude.com/docs/en/output-styles.md>
- AGENTS.md: <https://agents.md/>
- Agent Skills specification: <https://agentskills.io/specification>
- OpenAI Codex `AGENTS.md`: <https://learn.chatgpt.com/docs/agent-configuration/agents-md> (redirected from developers.openai.com)
- OpenAI Codex skills: <https://learn.chatgpt.com/docs/build-skills.md> (redirected from developers.openai.com)
- GitHub Copilot repository instructions: <https://docs.github.com/en/copilot/how-tos/configure-custom-instructions/add-repository-instructions> (now redirects to <https://docs.github.com/en/copilot/how-tos/copilot-on-github/customize-copilot/add-custom-instructions/add-repository-instructions>; noted in verification)
- VS Code agent skills reference: <https://code.visualstudio.com/docs/agents/reference/agent-skills-reference>
- Cursor rules: <https://cursor.com/docs/context/rules>, which redirected to <https://docs.grok.com/build/agents-window/rules> (HTTP 308, re-checked in verification)
- Cursor / Grok Build skills: <https://docs.grok.com/build/agents-window/skills> (added in verification)
- llms.txt proposal: <https://llmstxt.org/>
- LuaLS annotations and command line: <https://luals.github.io/wiki/annotations/>, <https://luals.github.io/wiki/usage/>
- busted: <https://lunarmodules.github.io/busted/>

Blizzard source:

- Gethe/wow-ui-source, branch `forever`, head `28a0b34` (1.60.1, build 71427): <https://github.com/Gethe/wow-ui-source/tree/forever> (checked through the GitHub API: 644 entries in `Blizzard_APIDocumentationGenerated`, of which 643 are Lua doc files and one is the `.toc`; no licence on the repository)
- DaylightUI's pin for comparison: `e3ecc27` (1.60.1, build 70205, 2026-10-03), 640 Lua doc files (added in verification)

Community:

- wowlua-ls: <https://tradeskillmaster.github.io/wowlua-ls/guide/why-wowlua-ls.html>, `.../guide/cli.html`, `.../guide/secrets.html`, `.../guide/flavor-filtering.html`, `.../guide/configuration.html`, `.../guide/stub-generation.html`; repository <https://github.com/TradeSkillMaster/wowlua-ls> (GPL-3.0, release v0.41.0, 2026-12-10)
- CheckThat: <https://github.com/NullStatBonus/wow-checkthat> (MIT), <https://www.curseforge.com/wow/addons/check-that>; its `docs/offline-and-recordings.md` (Lua 5.1 syntax scan) and `docs/agent-integration.md` (read in verification)
- falkicon/mechanic test skill: <https://skills.sh/falkicon/mechanic/s-test>
- WoWUnit: <https://github.com/Jaliborc/WoWUnit>
- wowforeverguides.com prompt library: <https://wowforeverguides.com/addons/ai-prompts> (see note 02 for licence and content)

Local, read-only (verified 2026-12-17):

- `~/Developer/Game Mods/DaylightVault/AGENTS.md`, `CLAUDE.md`, `package.json`, `.husky/`, `scripts/hooks/`, `.luacheckrc`
- `~/Developer/vanishs-vault/CLAUDE.md`, `.claude/settings.json`, `.claude/skills/README.md`, `.claude/references/agent-skills.md`, `.claude/references/skills-contributing.md`, `.claude/agents/verifier.md`, `.claude/commands/create-component.md`, `scripts/hooks/format-edited-file.ts`
- `~/Developer/Game Mods/DaylightUI/AGENTS.md` and nested copies, `tools/api.lua` (run on `UnitHealth`, `UNIT_AURA`, `SetText`, `C_Secrets`), `tools/fetch_blizzard.py`, `tests/run.lua`, `tests/stub.lua`, `tests/blizzard.lua`, `.github/workflows/test.yml`
- `~/Developer/Game Mods/StandardUI/README.md`, `.luarc.json`, `contracts/components/Actions.lua`
- `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Logs/FrameXML.log` and the AddOns folder listing
- Research notes 02 and 13 in this folder

## Verification

Adversarial fact-check on 2026-12-17 by a second agent. I tried to refute the claims that decisions rest on: about 45 claim groups (many with several facts each) were checked. The method for each is in brackets.

### Checked and confirmed

- **Installed tools** [ran locally]: Claude Code 2.1.322; luacheck 1.2.0; `lua` on this machine is a symlink to LuaJIT 2.1; `lua-language-server` and `wowlua_ls` are not on the PATH.
- **Lua 5.2+ syntax** [scratch files, re-run]: `luacheck --std lua51` passes a file with `goto`, `::label::` and `//`; LuaJIT runs `goto`. New detail: LuaJIT rejects `//` (now stated in 7.3, 8.3 and section 10).
- **Forever API facts** [`luajit tools/api.lua` in DaylightUI, plus the raw files at `28a0b34`]: `UnitHealth` has an unconditional `SecretReturns = true` at both pins. `issecretvalue` and `canaccessvalue` carry `SecretArguments = "AllowedWhenUntainted"` at both pins, so the oddity from note 02 still stands. `SetText` takes secrets on `FontString`/`Tooltip` and refuses them on `Button`/`EditBox`/`HTML`. Interface `16001` matches the installed addons' TOCs.
- **Blizzard source pin** [GitHub API]: the `forever` head is `28a0b34`, "1.60.1 (71427)", 2026-12-14. Gethe/wow-ui-source has no licence (`license: null`).
- **DaylightUI layout** [local]: 14 sub-addon `AGENTS.md` files plus the root one; `tools/api.lua` is 196 lines; there are 293 `*_test.lua` files, matching "about 290".
- **Owner's repositories** [local]: DaylightVault `CLAUDE.md` is one sentence plus `@AGENTS.md`. vanishs-vault has these: the Claude-only rule, rule 11 (Actions minutes), the `PostToolUse` format hook, six agents, the `globs:` field in `skills-contributing.md`, and eight legacy commands. There is no `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` in `~/Developer/Game Mods/`.
- **Claude Code docs** [downloaded the `.md` pages from code.claude.com]: these all match.
  - Instruction files: AGENTS.md loading since v2.1.277 and only when no `CLAUDE.md`/`.claude/CLAUDE.md`/`CLAUDE.local.md` is on the path; files never read (`AGENTS.local.md`, `AGENTS.override.md`, `.agents/`); four-hop import depth; imports skipped in code spans; symlink caveats (Edit/Write refusal, Windows `core.symlinks`); 200-line target; stripping of block HTML comments; `/doctor prompt-audit` (v2.1.283+).
  - Rules: `paths` is the only rule field; the 40,000-character on-demand limit on a 200K window (since v2.1.309).
  - Skills: the 1,536-character description cap; nested skills not loading while the sandbox is on; `claude plugin validate` (v2.1.233+); `${CLAUDE_SKILL_DIR}` in the body and `allowed-tools`; 5,000 tokens re-attached after compaction; `.claude/commands/` without `name` and `paths`.
  - Subagents: `name` limits (no `:`, 256 characters); camelCase fields; `omitClaudeMd`; no preloading of `disable-model-invocation` skills; a file with no `name` treated as documentation; Explore and Plan skipping `CLAUDE.md`.
  - Hooks: handler types (`agent` experimental); exit 2 shows stderr to Claude on `PostToolUse`; `if` is best-effort; `stop_hook_active`; hooks fire inside subagents; `additionalContext` should be written as facts.
  - Settings, permissions and plugins: deny, then ask, then allow; project `enabledPlugins` does not install; `lua-lsp` is in the official marketplace; searches respect `.gitignore`; `.mcp.json` approval needs workspace trust; `keep-coding-instructions`.
- **Other tools' docs** [fetched]: these all match.
  - Codex: AGENTS.md from root down to the working directory; 32 KiB `project_doc_max_bytes`; `AGENTS.override.md`; `.agents/skills/` from the working directory up to the repository root.
  - Copilot: nearest AGENTS.md wins; a single root `CLAUDE.md`/`GEMINI.md` is accepted; `excludeAgent`; code review reads from the head branch.
  - Cursor: the 308 redirect to docs.grok.com; `.mdc` only; `.claude/rules/` read for compatibility.
  - VS Code: `name` must match the folder, 64 characters at most; `description` 1,024 at most.
  - Specs and projects: Agent Skills spec limits; agents.md stewardship and "closest wins"; llms.txt v2.1; LuaLS `---@meta _` and `--check`/`--checklevel`; busted on Lua 5.1 and LuaJIT.
- **wowlua-ls** [GitHub API and its guide pages]: GPL-3.0; created 2026-03-03; v0.41.0 released 2026-12-10; `forever` flavor; secret annotations generated from the retail branch; `check` exits 1 on findings; reads `.wowluarc.json`; duplicate diagnostics next to LuaLS; `==`/`~=` against `nil` listed as allowed.
- **CheckThat** [GitHub API and raw docs]: MIT; created 2026-11-22; release v1.4.0 on 2026-12-10; one main maintainer. It supports Classic Era and Forever, simulates lifecycle, `/reload`, combat lockdown and `C_Timer`, has JUnit/Markdown export, and its README says it never plays for you.
- **Local files** [listed]: `FrameXML.log` exists and records a `.toc` that could not be opened. A `WTF/Account/*/SavedVariables` folder exists.

### Corrected

1. **Doc file count**: `28a0b34` has 644 entries: 643 Lua doc files plus the `.toc` (Summary, 7.1, Sources).
2. **DaylightUI's pin**: it is `e3ecc27` (build 70205) with 640 Lua doc files, not "572 files". 572 is only its `api/` subfolder, which excludes the 69 widget docs (7.1).
3. **`SecretArguments` count**: 3,313 covers the `api/` subfolder only; it is 3,942 with the widget docs (7.1).
4. **"No listed tool closes the Lua 5.2+ gap"**: CheckThat's `ct test` documents a Lua 5.1 syntax scan that fails on `goto`/`::label::` (7.3, Summary, section 10). Also, LuaJIT rejects `//`, so the `lua-reviewer` row no longer says `//` slips past LuaJIT (8.3).
5. **Codex symlinks**: Codex documents symlinked skill folders, so per-skill symlinks are supported; a whole-directory symlink is still unverified. Codex CLI 0.176+ lists skills by name only by default, so names carry discovery there (4.1, section 10, section 11, Open question 1).
6. **Cursor skills**: Grok Build documents skills in `.agents/skills/` and `.cursor/skills/`, and loads `.claude/skills/` for compatibility. The table had said "not documented". Its terminal UI also loads `.claude/rules/` files in full, ignoring `paths` (4.2, 4.5).
7. **VS Code reading `.claude/skills/`**: this comes through the Local harness, which is deprecated and due for removal in February 2027 (4.3, 4.5, section 10).
8. **YAML quoting**: an unquoted `paths: **/...` and the unquoted `taint-auditor` description (because of "WoW: Forever") are invalid YAML, rejected by Bun's parser and by PyYAML or Ruby's parser. Per the docs, a rule that fails to parse loads everywhere, and a subagent that fails to parse is skipped. The globs and the description are now quoted (3.2, 8.1 tree, 8.3 sketch).
9. **`--no-verify` deny rule**: argument-order patterns are fragile, so the rule is widened to `Bash(git *--no-verify*)`, with CI named as the backstop (7.4, 8.4).
10. **CheckThat's `ct doctor` privacy warning**: not found in its current docs, so that attribution was removed. SavedVariables write timing is now marked as corroborated by CheckThat's README (community) only (7.5).

### Still unverified

- Whether the Forever client errors on `secret == nil`: DaylightUI's stub comment says yes, wowlua-ls says no. Probe in game (Open question 4).
- Whether `issecretvalue` accepts secrets from addon code despite its `AllowedWhenUntainted` flag (in game).
- Exactly when SavedVariables are written (`/reload`, logout, disconnect): no Blizzard source checked.
- Whether Codex follows a symlink of the whole `.agents/skills` directory, and whether Grok Build really loads `.claude/skills/` (both are documentation only, not tested).
- Whether wowlua-ls flags `goto`. Whether CheckThat's Lua 5.1 scan catches everything it lists (not run here).
- Whether Ketho's annotations cover Forever. LuaLS `--check` output format and exit code.
- The CurseForge "last updated" date for CheckThat (CurseForge not fetched; the GitHub release date matches).
- The wowforeverguides.com licence and prompt names: taken from note 02, whose own verification covers them; not re-fetched here.
