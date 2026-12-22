# VaultUI monorepo

<!-- Keep this file under about 150 lines. Detail belongs in .claude/rules, skills and docs/. -->

Four World of Warcraft: Forever AddOns in one public repository, each checked, versioned and released on its own (ADR-0011). An **AddOn** is a folder the game loads through its `.toc` file. Claude Code is the only agent tool here (ADR-0010): do not add `AGENTS.md`, `.agents/`, `.cursor/`, Copilot files or `.mcp.json`.

| AddOn | Folder | What it is | Scope |
| --- | --- | --- | --- |
| VaultComponentsLib | `addons/VaultComponentsLib/` | Component library modelled on shadcn/ui: V2 palette and themes, tokens, recipes, contracts (ADR-0006, ADR-0013, ADR-0023) | `components` |
| VaultUI | `addons/VaultUI/` | The UI suite: kernel, plugin API, replaced HUD, skins (ADR-0005, ADR-0012) | `vaultui` |
| Lightning Bug | `addons/!LightningBug/` | Error catcher with a glowing bug button; replaces BugGrabber (ADR-0003, ADR-0022) | `lbug` |
| VaultUI Media | `addons/VaultUI_Media/` | Optional data-only AddOn: curated fonts, decorative textures, bar strips and flipbook sheets, handed to VaultComponentsLib (ADR-0045 to ADR-0048) | `media` |

Each AddOn folder has its own `CLAUDE.md`, which loads when you work on files there. Goals: [docs/plan/BRIEF.md](docs/plan/BRIEF.md). Phases: [docs/plan/PLAN.md](docs/plan/PLAN.md).

## Repository map

| Path | What lives there |
| --- | --- |
| `addons/<AddOn>/` | The AddOns. Lua is not compiled: the game runs the files the `.toc` lists, in order |
| `tests/<AddOn>/`, `tests/stubs/`, `tests/lib/`, `tests/run.lua` | Headless Lua tests run by LuaJIT against small WoW stubs (ADR-0017) |
| `scripts/` | Bun TypeScript: build, affected, dev-link, Git hooks, Lua parse, forbidden-API scan, wfg-sync. `scripts/addons.ts` is the one list of AddOns |
| `tools/forever-api/` | Our Forever API lookup over Blizzard's pinned API docs (ADR-0018) |
| `tools/fonts/` | The font pins (`fonts.json`): URL, version, SHA-256 and licence of every shipped font file (ADR-0045) |
| `tools/v2-palette/` | Copies of the V2 Color Palette's and V2's primitive token files, under V2's own license (ADR-0024); `bun run palette:build` turns them into `Palettes/V2/Palette.lua` and `Primitives.lua` |
| `tools/v2-gradients/` | The gradient sampler that ships, not the full packs (ADR-0033, ADR-0037): `picks.json` (the ids), `sampler.json` (generated: their CSS values) and each pack's commercial license. The full packs are read only from the owner's catalog; `bun run check:gradients` refuses any other file here. `bun run gradients:build` turns the sampler into `Palettes/V2/Gradients/*.lua` |
| `tools/VaultLab/` | Dev-only probe lab AddOn, never released (ADR-0087): `/vlab`, the F1 shape and HUD probes, its own probe masks. The StandardUI_Lab drawing pages come later. Its own `CLAUDE.md` |
| `learn/` | Planned (ADR-0036): public player and developer docs, published to vanishsvault.com/learn. Not the internal `docs/` |
| `types/` | LuaLS annotations (`---@meta`) for Forever gaps |
| `docs/decisions/` | ADRs. `README.md` is the index; read it before proposing an architecture change |
| `docs/research/` | Research notes with source tags; `README.md` is the index |
| `docs/agents/` | Review checklist and the in-game smoke-test guide |
| `docs/glossary.md` | Web terms mapped to Lua and WoW terms |
| `docs/WORKLOG.md` | Where the work stands, newest first |
| `.cache/` | Gitignored downloads: Blizzard's UI source, wowforeverguides pages. Read them; never edit or commit them |
| `.claude/` | Rules, skills, subagents, settings and Claude Code hooks |

## Commands

Run from the repository root. `bun install` once installs Biome, StyLua, rumdl and the Git hooks.

| Command | Does |
| --- | --- |
| `bun run check` | Everything CI runs: lint, unit tests, Lua tests, AddOn checks, the V2 palette, gradient, texture, font, provenance, icon and icon-set checks, repository checks |
| `bun run lint` | Biome, rumdl, luacheck, StyLua, the Lua 5.1 parse and the forbidden-API scan |
| `bun run lint:fix`, `bun run format` | Fix what the linters can fix |
| `bun run test` | Bun unit tests for `scripts/` and `tools/` (`bun test ./.claude/hooks` for the Claude Code hooks) |
| `bun run test:lua`, `luajit tests/run.lua <AddOn>` | Headless Lua tests: all, or one AddOn |
| `bun run check:addons`, `bun run build <AddOn>` | `.toc` and packaging checks; package one AddOn into `dist/` |
| `bun run affected` | Which AddOns a change touches |
| `bun run api <name>`, `bun run api:grep <pattern>` | Look up a Forever API; search Blizzard's UI source |
| `bun run api:fetch` | Download the pinned Blizzard source into `.cache/` (needs GitHub access) |
| `bun run dev:link`, `bun run dev:unlink` | Link the AddOns into the game. The owner runs these: they write outside the repository |
| `bun run wfg:sync` | Refresh the local wowforeverguides.com cache |
| `bun run lab:masks`, `bun run lab:masks check` | Regenerate VaultLab's probe mask files (`tools/VaultLab/Media/Masks/`) from `scripts/lab-masks.ts`; check the files on disk match |
| `bun run textures:build` | Redraw VaultComponentsLib's textures and `Media/Textures/Manifest.lua` from `scripts/textures.ts` |
| `bun run iconsets:build`, `bun run check:iconsets` | Redraw VaultUI Media's icon sets (`Icons/mono/`, `Icons/color/` and their manifests) from `scripts/icon-sets.ts` (ADR-0090); check the files on disk match and the icons budget holds |
| `bun run fonts:fetch`, `bun run fonts:build` | Download the pinned fonts and licences from their upstream repositories (`tools/fonts/fonts.json`; needs network, so the owner runs it when a sandbox blocks it); regenerate both `Fonts/Catalog.lua` files |
| `bun run check:fonts`, `bun run check:provenance` | Font hashes, licences, catalogs and budgets; no shipped font or texture matches a file in the owner's reference folders (ADR-0051; missing folders are skipped) |
| `bun run palette:build`, `bun run palette:sync --tokens <dir> --product <dir>` | Regenerate the V2 palette and primitives Lua; refresh `tools/v2-palette/` from the owner's V2 checkout |
| `bun run gradients:pick --max 6 [--preview <file>]`, `bun run gradients:build`, `bun run gradients:build --offline`, `bun run check:gradients` | Choose the gradient sampler from the owner's catalog (`picks.json`, `sampler.json`); refresh `sampler.json` from the catalog and regenerate the V2 gradient Lua; regenerate the Lua from `sampler.json` without the catalog; check they match (no catalog needed). The catalog: `--catalog <dir>`, else `V2_GRADIENTS_CATALOG`, else `~/Developer/vanishs-vault/products/design-products/catalog` (ADR-0037) |

## Forever rules in brief

The full rules are in `.claude/rules/forever-lua.md`, which loads when you touch a `.lua`, `.toc` or `.xml` file.

- WoW: Forever is Classic content on the modern client (about the retail 12.1.5 API). Write modern code; Classic-era code usually fails.
- **Lua 5.1 only:** no `goto`, `//`, bitwise operators or `1LL`. luacheck and LuaJIT accept some of these; the Lua 5.1 parse catches them.
- `## Interface: 16001`. Detect the client with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`, never `WOW_PROJECT_MAINLINE`. Only the `Client` modules branch on the client (ADR-0004).
- **Secret values** (ADR-0016): combat data an AddOn may display but not read. Health is always secret, power nearly always, auras and cooldowns under restrictions. Never compare, do arithmetic on, concatenate, measure or use one as a table key; pass it to a setter that accepts secrets. Secret handling lives in `VaultComponentsLib/Core/Secrets.lua`.
- **Combat lockdown:** in combat, AddOn code cannot move, show, hide, resize or reconfigure protected frames. Queue the change until combat ends.
- **Taint** (ADR-0016): post-hook Blizzard code with `hooksecurefunc` or `HookScript`; never replace Blizzard functions or write fields onto Blizzard frames or tables; check `IsForbidden()` first.
- No `loadstring`, `RunScript`, `setfenv` or `getfenv` (ADR-0008). Actions are functions or named commands.
- Never trust memory for an API: check it with `bun run api <name>` (the `wow-api-lookup` skill).

## Sources (ADR-0019, ADR-0092, ADR-0093)

We use the community libraries AddOn developers commonly use instead of building our own (ADR-0092, which superseded ADR-0021), and everything else players run is our own work. Visual elements (glows, animations, bar effects, textures, icons, the components' looks) stay our own unless a common library offers more than ours and has an acceptable license (ADR-0093). Every third-party piece is listed in [docs/THIRD-PARTY.md](docs/THIRD-PARTY.md); today they are LibStub, CallbackHandler-1.0 and LibSharedMedia-3.0 (in VaultComponentsLib) and LibDataBroker-1.1 and LibDBIcon-1.0 (in VaultUI), all unmodified (ADR-0028, ADR-0091; LibDBIcon's license statements disagree, see its `NOTICE.md`), and the open-licensed fonts in VaultComponentsLib and VaultUI Media, unmodified, each with its licence beside it (ADR-0045).

| Source | Read it? | Reuse code or text? |
| --- | --- | --- |
| The owner's own work (DaylightVault, StandardUI, StandardUI_Lab, `!BugVault`) | Yes | Yes |
| The owner's V2 Color Palette (`@v2/tokens` in the `vanishs-vault` repository) | Yes | Yes, through `bun run palette:sync`; its data keeps V2's license (ADR-0023, ADR-0024) |
| Blizzard's UI source and API docs | Yes, from `.cache/` | No. Never commit it; learn patterns only |
| DaylightUI, EllesmereUI | Yes, to learn | No |
| **ElvUI** | **No. Never open it** | No |
| BugGrabber, BugSack | Only to learn the names Lightning Bug detects (`!BugGrabber`, `BugSack`, the `BugGrabber` global) | No; Lightning Bug replaces them (ADR-0022) |
| Common community libraries (LibStub-loaded and widely embedded: LibDBIcon, LibSharedMedia, Ace3 pieces, LibEditMode and the like) | Yes | Yes: embed the whole library, unmodified, from its official source, with a short ADR and a THIRD-PARTY row (ADR-0092). For visual elements, only when it offers more than ours (ADR-0093). Never copy parts of one into our files |
| Library licenses (MIT, BSD, zlib, public domain; LGPL, no stated license or conflicting statements only when the owner approves it in an ADR, as ADR-0028 and ADR-0091 did; never All Rights Reserved alone) | Yes | Only as ADR-0092 says, unmodified, with their license file or a `NOTICE.md` beside them |
| wowforeverguides.com | Yes, from `.cache/` | No verbatim text: our own words plus a link |
| warcraft.wiki.gg and other community docs | Yes | Facts only, with a link |

## Working agreements

- **Teach the proper term.** The owner knows JavaScript, HTML and CSS and is learning Lua. When the owner uses a web term (props, component, CSS, event, deploy, hooks), name the proper Lua or WoW term once, say why it matters, then use it. [docs/glossary.md](docs/glossary.md) has the mapping; add a row when a new one comes up.
- **Say plainly when something is not doable**, and why. Don't quietly build a weaker version. PLAN.md's "What is and is not doable" table is the starting point.
- **Push back on ideas that are not best practice**, with details: what goes wrong, the better way, the trade-off. Then follow the owner's decision and record it.
- **Document as you go;** work can stop at any time.
  - Update [docs/WORKLOG.md](docs/WORKLOG.md) (newest first, ending with a `- Next:` line) after each milestone and before you stop.
  - Every decision, the owner's or yours, is an ADR (ADR-0001). The next number is the highest in [docs/decisions/README.md](docs/decisions/README.md) plus one. Use the `record-decision` skill. Never re-argue an accepted ADR: supersede it with a new one.
  - Findings go in `docs/research/` with source tags.
- Write plain English in short sentences. Define WoW and Lua jargon on first use. No marketing tone.
- Commands for the owner to run are for the fish shell: `set x (cmd)`, `set -x NAME value`, `; and`, no heredocs.

## Git

- Conventional Commits: `type(scope): subject`, subject lower-case, no period. Scopes are in `scripts/commit-scopes.ts`: `components`, `vaultui`, `lbug`, `media` (one per AddOn in `scripts/addons.ts`), plus `repo`, `ci`, `tools`, `docs`, `deps`, `release`, `agents`, `store`, `lab`. The commit-msg hook checks it.
- Commit only when the owner asks. Never push to `main`. Never push, merge, tag or release unless asked.
- Releases go through release-please pull requests. Never tag by hand and never edit `## Version` or `Version.lua` (the `release-addon` skill).
- Never bypass Git hooks with `--no-verify`.
- One AddOn per change where you can; tooling changes are their own commits. Pull requests are squash-merged, so the title is the commit subject.
- End commit messages with the attribution line your tool gives you.

## Agent tooling

- **Rules:** `.claude/rules/forever-lua.md` (Lua, `.toc`, XML), `.claude/rules/docs-and-decisions.md` (everything under `docs/`).
- **Skills** (`/name`): `wow-api-lookup`, `new-component`, `secret-values-check`, `in-game-smoke-test`, `record-decision`, `forever-debug`, `forever-review`, `wfg-sync`; human-run only: `bump-blizzard-pin`, `release-addon`.
- **Subagents:** `lua-reviewer`, `taint-auditor`, `api-researcher` (read-only), `verifier` (runs `bun run check`), `docs-sync` (keeps the work log and indexes in step).
- **Claude Code hooks:** after each edit, `.claude/hooks/after-edit.ts` lints the file (luacheck and the Lua 5.1 parse, rumdl, or Biome) and reports problems back to you; fix them. At session start, `.claude/hooks/session-start.ts` prints the Blizzard pin, the cache state, the tools found and the work log's next step.
- "Hook" means three different things here. Say which: a **Git hook** (husky), a **Claude Code hook** (`.claude/settings.json`) or a **WoW hook** (`hooksecurefunc`).
