# wowforeverguides.com and its AI prompts

Status: complete (2026-12-17). Pages were fetched on 2026-12-17; the site itself says its addon pages were last checked on 2026-11-29 against live client build 1.60.1.71139. The live client is now 1.60.1.71427.

## Summary

- **Found the missing link.** The "System Prompt for AI Models" is on the Addon Developer Guide, <https://wowforeverguides.com/addons/developers#system-prompt-for-ai-models>. A slightly better-worded copy opens the prompt library at <https://wowforeverguides.com/addons/ai-prompts#system-prompt>, which also holds eight task prompts (new addon, Midnight port, Classic port, unit strip, debug, hostile review, settings and compartment, timer).
- **No licence.** The site publishes no licence, its terms allow reading, linking and personal reference only, and no public source repository exists. **Copying the prompts verbatim into the public monorepo is not allowed** without written permission. Summaries in our own words, links and a local-only sync are fine.
- **Technically sound, a little stale.** Every fact I checked against Blizzard's Forever source at build 71427 holds (interface 16001, project ID 18, secret flags, restricted combat log, `C_Spell`/`C_Item` shapes, Settings API, StatusBar accepting secrets). Weak spots: beta-era warnings kept as rules (secure snippets), unverified community claims, hard-coded build numbers, and a Warcraft Wiki that now documents retail-only secret rules.
- **Not fit to adopt as-is for VaultUI.** Its "skin and inform, don't replace Blizzard unit frames, use your own buttons" policy conflicts with a full UI suite, and its "emit whole files" output rules are for chat, not for agents working in a repository.
- **Recommendation:** write original VaultUI agent instructions (`AGENTS.md`, a path-scoped `.claude/rules/forever-lua.md`, and six `.claude/skills/`) that encode the same facts with "Adapted from" links, verified by a VaultUI-owned API lookup tool against a pinned Blizzard commit; optionally add a Bun sync script that keeps upstream pages in a gitignored `.cache/` and reports when they change.

## Site map: addon-development section

The site is an independent fan site by an author who signs as "Harenil" (HTML `meta name="author"` on most pages; author page `/authors/harenil`). The Forever Beacon and Addon Maker pages name the second author, Decarebia, in that tag instead (corrected in verification). The addon-development material is a seven-page "Addon guide" series under `/addons/`, with a few player-facing pages around it. Every page exists in German, French, Spanish and Russian as well (`/de/`, `/fr/`, `/es/`, `/ru/` prefixes; verified in `sitemap.xml`).

How I know: page list from <https://wowforeverguides.com/sitemap.xml> and <https://wowforeverguides.com/llms.txt> (both fetched 2026-12-17), page order from the "Addon guide page N of 7" label on each page.

| # | Page | URL | What it is |
| --- | --- | --- | --- |
| hub | WoW Forever Addons | <https://wowforeverguides.com/addons> | Player-facing: which addons work, install folder, compatibility by build, list of UI suites that shipped. Links to the developer series. |
| 1 | Addon Developer Guide ("Start here") | <https://wowforeverguides.com/addons/developers> | Ten "Golden Rules", a two-file quick start, confirmed-vs-observed table, **the "System Prompt for AI Models"**, and a 10-item verification checklist. |
| 2 | Forever Patterns | <https://wowforeverguides.com/addons/patterns> | How Forever differs from Classic Era and Midnight: detection, the secret-value pipeline, aura containers, what is worth building, porting order, addon compartment, Settings panels. |
| 3 | API Cheat Sheet | <https://wowforeverguides.com/addons/api-cheatsheet> | Old global to `C_` namespace replacements, unit/secret table, events that replace the combat log, TOC fields, `C_GameRules`, SOUNDKIT IDs, secure snippets, SavedVariables timing. |
| 4 | Pitfalls & AI Traps | <https://wowforeverguides.com/addons/pitfalls> | Twelve mistakes AI models make plus four beta traps. |
| 5 | Code Templates | <https://wowforeverguides.com/addons/code-templates> | Copy-paste starter code: hello world, SavedVariables, secret-safe bar, addon compartment, combat-lockdown queue, slash commands, popups. |
| 6 | AI Prompts | <https://wowforeverguides.com/addons/ai-prompts> | The prompt library: system prompt (second copy), task prompts, porting prompts, debug prompt, hostile review prompt, plus advice on talking to the model. |
| 7 | Forever Beacon | <https://wowforeverguides.com/addons/forever-beacon> | A downloadable reference addon (`.toc`, `.lua`, `.zip`) with a guarded health bar and an API probe. |
| tool | Addon Maker | <https://wowforeverguides.com/addons/maker> | An in-browser addon generator tool (see below). |
| player | Install, Questie, WeakAuras | `/addons/install`, `/addons/questie`, `/addons/weakauras` | Player guides; not developer material. |

Other site features seen on every addon page: an "Ask our AI" box that answers from the site's own pages (a site chatbot, not a prompt you can reuse), a per-claim evidence label ("Confirmed", "Reported", "Unverified") and a dated source list at the foot of each page. `robots.txt` disallows `/api/` and `/mcp`. The terms page mentions a talent calculator that used to be the site's "Talents MCP plugin", so `/mcp` most likely serves that, not addon content; I did not probe it (unverified).

## The "System Prompt for AI Models"

**Where it is.** The owner's missing link is almost certainly <https://wowforeverguides.com/addons/developers#system-prompt-for-ai-models> (section heading "System Prompt for AI Models" on the Addon Developer Guide, page 1 of 7). A second, near-identical copy titled "System Prompt" is the first entry on the AI Prompts page: <https://wowforeverguides.com/addons/ai-prompts#system-prompt>. Verified by fetching both pages on 2026-12-17 and diffing the two code blocks.

**Differences between the two copies** (verified by diff): two of the 17 bullets are worded differently, and so is the opening provenance paragraph (corrected in verification; this said "three bullets"). The AI Prompts copy attributes the "modern API" statement to the September 17 Q&A and to Wowhead's quote of Blizzard by name, and its project-ID bullet tells the model to compare `WOW_PROJECT_ID` with `WOW_PROJECT_CAMELOT` when that constant exists, then probe the API. The developer-page copy says "compare named constants when available" instead. Both copies forbid reusing the old `WOW_PROJECT_MAINLINE` plus `LE_EXPANSION_LEVEL_CURRENT` check for Forever; only the wording differs (corrected in verification; this said only the AI Prompts copy forbade it). Treat the AI Prompts copy as canonical, because it names the constant to compare with.

**Purpose.** Pasted once at the start of a chat (or as the model's system prompt) so the model stops writing Classic Era code. It opens by telling the model that Forever is neither Classic Era nor a private server, carries a dated provenance paragraph (checked 2026-09-28 on beta builds, project ID refreshed 2026-10-13, rechecked 2026-11-29 on live build 1.60.1.71139), and tells the model to retest every claim on the current build.

**Rules it encodes**, summarized in my own words (the original is about 800 words with 17 bullets; the last two are merged in the final row here):

| Topic | What the model is told |
| --- | --- |
| TOC | Forever-only addons declare interface `16001`. Never use Classic Era numbers (115xx). |
| Lua version | Lua 5.1 only: no `goto`, no `//` integer division, no native bitwise operators, no `_ENV`; use the `bit` library for bit operations. |
| Modules | No `require`, `dofile`, `loadfile`, `io` or `os`. The `.toc` file list is the load order; share state through the addon namespace table. |
| API family | Forever is a Mainline-family game type (internal name "Camelot") sharing most of the 12.1.5 API, with Midnight's restrictions and secret values active. |
| Client detection | `WOW_PROJECT_ID` is 18 (`WOW_PROJECT_CAMELOT`) on the live build; never pick a Classic code path from that number alone; probe `GetBuildInfo()` and the presence of the API you need. |
| Removed globals | `GetSpellInfo`, `GetItemInfo`, `GetSpellBookItemName`, `GetNumTalentTabs`, `GetTalentInfo`, `GetNumSkillLines` were missing in beta; use `C_Spell` / `C_Item`, handle `nil` until data is cached, request loading and wait for the `*_DATA_LOAD_RESULT` event. |
| Combat log | Do not register `COMBAT_LOG_EVENT_UNFILTERED`; do not build damage meters, healing meters or combat-log boss mods (Blizzard ships a damage meter and cooldown manager). |
| Secret values | Health is a secret number; names may be secret strings; guard with `issecretvalue` before any comparison, branch or print; feed health straight into a `StatusBar`. |
| Protected calls | `pcall` does not rescue a blocked protected call; avoid a short list of chat and super-track functions; never put secure attributes on Blizzard unit frames; use `HandleModifiedItemClick` and `C_Map.SetUserWaypoint`. |
| Secure snippets | Beta builds could not compile secure snippets; do not depend on them; use your own buttons. |
| SavedVariables | Only touch them inside `ADDON_LOADED` for this addon, never at file scope. |
| File header | Every Lua file starts by capturing the addon name and namespace from `...`. |
| Events | One event frame with a handler table keyed by event name; no long `if/elseif` chains; no `OnUpdate` polling when an event exists. |
| Combat lockdown | Check `InCombatLockdown()` before showing, hiding or moving protected frames; queue the work for `PLAYER_REGEN_ENABLED`. |
| Scope | "Skin and inform": no combat automation, do not replace Blizzard unit frames, damage meter or cooldown manager. |
| Output format | Always emit a complete `.toc` and every `.lua` file, state the install path under `_forever_\Interface\AddOns\`, and say so when unsure an API exists (show a probe; never invent `C_` functions). |

The "Scope" bullet conflicts with the VaultUI brief: VaultUI intends to restyle and move Blizzard frames, and may replace some (see "Quality check" below).

## AI prompt library

Source: <https://wowforeverguides.com/addons/ai-prompts> (page 6 of 7, "Updated Nov 29, 2026"). The page tells you to use the system prompt once per session, then one task prompt, then the review prompt on the result, and to fill in the `{BRACE}` placeholders yourself. It states that the prompts themselves "have not been tested in game" (quoted short phrase).

| Prompt (site title) | Anchor | Purpose | What it tells the AI to do or avoid | Key technical rules |
| --- | --- | --- | --- | --- |
| System Prompt | `#system-prompt` | Session primer | See the section above | See the section above |
| Create a Forever Addon ("New addon") | `#create-a-forever-addon` | Generate a new addon from a name and a one-sentence purpose | No combat log, no secure snippets, no arithmetic on health, power or names; deliver every file; tell the user the install path and which lines to retest if the interface number changes | TOC with interface 16001 and metadata (SavedVariables, Category, IconTexture, optional AddonCompartmentFunc); namespace header in every file; SavedVariables created in `ADDON_LOADED` and merged onto defaults; one event frame; a slash command with help; `issecretvalue` guards; combat-lockdown queue |
| Port a Midnight Addon | `#port-a-midnight-addon` | Move a Midnight (retail 12.x) addon to Forever | Do not rewrite it as Classic; flag anything that relies on secure snippets or printing secrets and give it a fallback; list what to retest | Keep 12.1.5 `C_` APIs, secret handling and AuraContainer use; accept Forever via 16001, a multi-value interface line or a `_Forever.toc`; compare against `WOW_PROJECT_CAMELOT`, then probe features |
| Port a Classic Era Addon | `#port-a-classic-era-addon` | Decide whether a Classic Era addon can exist on Forever, then port it | Refuse (with the reason) if it needs the combat log, damage totals, health comparisons, reading auras by index in combat, or secure click-cast snippets | Interface 16001; `C_` replacements with nil checks (including `C_AddOns.GetAddOnMetadata`); guard names; `PlaySound` with a SOUNDKIT ID instead of `PlaySoundFile` on interface sound paths; `C_Map.SetUserWaypoint`; no `WOW_PROJECT_ID`-only branch |
| Secret-Safe Unit Strip | `#secret-safe-unit-strip` | Build a small player frame | No percentages, no arithmetic, no combat log, no secure header or click-cast snippet; refuse to start dragging in combat | `StatusBar` fed directly by `UnitHealth` / `UnitHealthMax`; show the name only if not secret, else a fallback label; position saved via SavedVariables; a toggle slash command |
| Debug a Forever Error | `#debug-a-forever-error` | Find the faulting line from an error plus code | Answer with the single faulting line and only the corrected function, plus how to confirm in game | Ordered checklist: removed global, secret arithmetic/compare/print, Lua 5.2+ syntax, SavedVariable before `ADDON_LOADED`, protected call `pcall` cannot save, failed secure snippet |
| Review Before I Ship ("Review") | `#review-before-i-ship` | Hostile code review | No praise; report under nine fixed headings only; quote the line, say why it fails, give the fix; write "clean" for clean sections | Headings: interface, Lua 5.2+ / missing libraries, removed globals, secret misuse, combat log / CLEU-derived meters or timers, secure snippets on Blizzard frames, SavedVariables at file scope, project-ID Classic branch, fragments instead of files |
| Settings Panel and Addon Compartment ("Settings and compartment") | `#prompt-for-a-settings-panel-and-an-addon-compartment-entry` | Add a Blizzard-native options page and a minimap compartment entry | Every function named in the TOC must really exist as a global; never touch the saved table before `ADDON_LOADED`; say plainly that the compartment is not confirmed on Forever | `Settings.RegisterVerticalLayoutCategory` then `Settings.RegisterAddOnCategory`, opened with `Settings.OpenToCategory`; `Settings.RegisterAddOnSetting` bound to the saved table and key, not a copied value |
| Timer Without a Poll Loop ("Timer reminder") | `#prompt-for-a-timer-that-does-not-become-a-poll-loop` | A reset reminder (vendor or quest), explicitly not a spell cooldown | Never use `OnUpdate`; name any Blizzard system that already does this before writing code | `C_Timer.After` or `C_Timer.NewTicker`; keep a cancel handle so reloads do not stack tickers; no arithmetic on possibly secret values |

The page also carries non-prompt advice worth keeping as agent guidance (summarized):

- **How to talk to the model:** name the client as "WoW Forever" (not "WoW" or "Classic"); forbid the combat log next to any feature description ("combat tracker" gets read as a combat-log parser); ask for whole files; demand runtime probes for APIs not on the Warcraft Wiki; never call the client a private server.
- **Grading the answer:** the review prompt's output is another model claim, not a test; make the model write a `/run` probe for any API you cannot find; run a short six-point pass (interface, secrets, CLEU, nil checks, SavedVariables timing, matching global names) before loading the addon; watch the default error frame in game because protected-call failures can be silent.
- **Keep claims dated:** ask the model to state which build its claims assume; delete a stale rule rather than adding caveats to it; compare with a shipped addon's TOC (Questie, RestedXP, TomTom).

## API cheatsheet

Source: <https://wowforeverguides.com/addons/api-cheatsheet> (page 3 of 7). The page says none of its examples were tested in game by the author; most are "source-checked" against Blizzard's UI code mirror or taken from Warcraft Wiki Mainline docs.

Sections and the rules each encodes (my summary):

| Section | Rule |
| --- | --- |
| Globals that were gone | Table mapping old globals to replacements: `C_Spell.GetSpellInfo` (returns a table), `C_Item.GetItemInfo` (returns multiple values), `C_SpellBook.GetSpellBookItemName`, `C_Traits` for talents, `C_AddOns.GetAddOnMetadata`; no verified replacement for the combat-log reader. |
| Spells and items | Lookups return `nil` until cached: request the load and listen for `SPELL_DATA_LOAD_RESULT` / `ITEM_DATA_LOAD_RESULT`; a `false` success means not found. |
| Units and secrets | Which unit queries can be secret (health always; max health and names when restricted; `UnitCanAttack` / `UnitExists` reported in beta but not flagged in live docs) and the safe use for each; a tiny `issecretvalue` guard helper. Also: `UnitIsEnemy` means "attackable now", not "other faction". |
| Events instead of the combat log | Map of goals to unit events (`UNIT_HEALTH` via `RegisterUnitEvent`, `UNIT_POWER_UPDATE`, `UNIT_SPELLCAST_*`, `PLAYER_REGEN_*`, `ENCOUNTER_*`, zone events); auras should be drawn by Blizzard's aura frames. |
| Frames, time, chat | `BackdropTemplate` for backdrops, `C_Timer.NewTimer` (cancellable) vs `C_Timer.After`, slash command globals, chat output; `SetTexCoord` argument order is left, right, top, bottom. |
| Calls that fail silently | Avoid chat-opening functions, the super-track waypoint call, secure attributes on Blizzard frames, `PlaySoundFile` on interface paths; `pcall` does not unblock anything. |
| TOC fields | A sample TOC (interface, title, notes, SavedVariables, per-character SavedVariables, IconTexture, Category, AddonCompartmentFunc); compartment callbacks and SavedVariables are globals, everything else should be local. |
| Settings API | Use the Settings API, not `InterfaceOptions_AddCategory`. |
| Detecting Forever | Compare `WOW_PROJECT_ID` with `WOW_PROJECT_CAMELOT` when that constant exists, then probe the feature API; alternatively declare custom `X-` TOC fields and read them with `C_AddOns.GetAddOnMetadata`. |
| Ruleset API | `C_GameRules` functions for game mode, Hardcore, a specific rule, and the Forever experience preset (enum `Classic` = 0, `Enhanced` = 1 on live; it was `Modern` in a beta build). |
| Sound IDs | Six `SOUNDKIT` constants with IDs; `PlaySound` is an alias for `C_Sound.PlaySound`; do not raise the player's volume. |
| Secure snippets | Beta builds lacked the engine function `loadstring_untainted`, so every secure snippet failed; live Blizzard code still calls it; test in game. |
| What tainted code can do with a secret | Allowed: store, pass, concatenate, `string.format`. Forbidden: arithmetic, comparison, length, table key, indexing, calling; truthiness works on secret strings and numbers but not booleans. |
| SavedVariables order | Files run, then SavedVariables load, then `ADDON_LOADED` fires; `PLAYER_LOGIN` after all non-load-on-demand addons; `PLAYER_LOGOUT` is the last chance to change data. Notes an AceDB region-ID crash seen in beta. |
| Nameplate timing | Beta report that `NAME_PLATE_UNIT_ADDED` can fire before the unit is populated; recheck a moment later. |
| Addon compartment in Lua | `AddonCompartmentFrame:RegisterAddon` for entries whose label or icon changes at runtime. |

## Forever patterns

Source: <https://wowforeverguides.com/addons/patterns> (page 2 of 7). Summary of the rules it encodes:

- **"Forever is a third client"**: not Classic Era with new zones, not Midnight with the old world. A comparison table puts Classic Era, Midnight and Forever side by side (world, UI code family, interface number, combat log, health math, project ID).
- **Detection:** test `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` only when the constant exists, then check for the specific API the feature needs; log the interface number but do not hard-code it as the test. Mainline UI architecture does not imply the Mainline project ID.
- **The secret pipeline:** call the API, ask `issecretvalue`, and if secret hand it to a widget (status bar) or show a fixed label; do not trust `pcall` with protected actions. Includes a one-line `/run` test to see whether health is secret.
- **Aura containers:** let Blizzard's aura frames decide what to show; skin them, never read aura data to drive a play decision.
- **What is worth building:** bags, bank, vendor, tooltips, quest log, map pins and a secret-safe personal strip: build. Nameplates: build carefully. Damage meters: do not. Classic WeakAuras packs: do not port. Click-cast healer frames and snippet-based action-bar paging: retest first.
- **Porting order:** from Midnight, add 16001 or a Forever TOC and remove "project ID 1 means Midnight" branches; from Classic Era, treat it as a new addon that keeps the saved-data schema.
- **Beta defects versus design:** snippet compile failure, SavedVariables not loading and project ID 1 were beta reports; retest before calling them permanent.
- **Addon compartment instead of a minimap button**, and **Settings API instead of a custom options window**, both present in live Blizzard code; the compartment entry on a live Forever screen is still marked unconfirmed by the site.

## Code templates

Source: <https://wowforeverguides.com/addons/code-templates> (page 5 of 7). The page says plainly that the site has not run any of these templates in a Forever client; they follow Warcraft Wiki Mainline docs and Blizzard's UI source.

| Template (site heading) | Purpose | Rule it teaches |
| --- | --- | --- |
| Functions with more than one command | Explain that a Lua function body runs statements in order | Lua statements are not macro slash commands; keep reusable code in a file listed in the TOC, not in `/run`. |
| Message command and slash command aliases | Two slash commands for one handler | `SLASH_<KEY>1`, `SLASH_<KEY>2` globals plus a matching `SlashCmdList["<KEY>"]`; `print` is local only; sending chat (`C_ChatInfo.SendChatMessage`) is restricted and must follow a deliberate player action. |
| Display a popup message | `StaticPopupDialogs` entry plus `StaticPopup_Show` | Use your own dialog key; never overwrite Blizzard's dialogs; do not fire popups from an update loop. |
| Hello | Smallest addon | Print once on login without touching a possibly secret name. |
| SavedVariables | Defaults merged in `ADDON_LOADED` | The saved table is filled after your files run; never assign it at file scope. |
| Secret-safe bar | A health `StatusBar` | Feed health and max health straight in; no percentages. |
| Addon compartment | Minimap compartment entry from TOC fields | No LibDataBroker needed; the named callbacks must be globals. |
| Combat lockdown queue | Defer protected changes | Queue closures while `InCombatLockdown()` is true and run them on `PLAYER_REGEN_ENABLED`. |
| Write for Forever; compare the named project ID constant | Client detection | A Forever-only addon needs no branch; shared addons compare `WOW_PROJECT_CAMELOT`. Also shows TOC `[Family]` / `[Game]` path variables for per-client files. |
| Look up an item / a spell without racing the cache | Async data loading | Request, then read on `ITEM_DATA_LOAD_RESULT` / `SPELL_DATA_LOAD_RESULT`; `C_Item.GetItemInfo` returns 18 values, `C_Spell.GetSpellInfo` one table. |
| Delay work without an OnUpdate script | Debounce with `C_Timer.After` | Timers cost nothing per frame; `OnUpdate` runs every frame. |
| Read your own TOC metadata | `C_AddOns.GetAddOnMetadata` | Can read custom `X-` fields; errors on an unknown addon name, so wrap uncertain lookups in `pcall`. |
| Options panel with the Settings API | Checkbox bound to a saved key | Build it inside `ADDON_LOADED`, after the saved table exists. |
| Set a waypoint without a protected call | Map pin | `C_Map.SetUserWaypoint` with a `UiMapPoint`; avoid the super-track call reported as protected. |

## Pitfalls

Source: <https://wowforeverguides.com/addons/pitfalls> (page 4 of 7). Each trap pairs the line a model tends to write with the line to ship.

| # | Trap | Fix it teaches |
| --- | --- | --- |
| 1 | Wrong interface number (a Midnight or Classic Era number) | `## Interface: 16001` |
| 2 | Branching on `WOW_PROJECT_ID` as "not Mainline means Classic" | Compare with `WOW_PROJECT_CAMELOT`, then probe the feature API |
| 3 | Arithmetic on `UnitHealth` (percentages) | Feed the values to a `StatusBar` |
| 4 | Printing a possibly secret name | Guard with `issecretvalue`, fall back to a fixed label |
| 5 | `GetSpellInfo` / `GetItemInfo` globals | `C_Spell` / `C_Item` with nil checks and load requests |
| 6 | A damage meter in disguise (`COMBAT_LOG_EVENT_UNFILTERED`) | Presentation only, unit events, let the built-in meter count |
| 7 | Click-casting through a secure snippet | Your own button with a plain script, no secure attribute on Blizzard frames |
| 8 | SavedVariables defaults at file scope | Initialise in `ADDON_LOADED` |
| 9 | Cancelling `C_Timer.After` (it returns nothing) | `C_Timer.NewTimer` returns a cancellable handle |
| 10 | Wrapping protected calls in `pcall` | Use the non-protected alternative (`C_Map.SetUserWaypoint`) |
| 11 | `UnitIsEnemy` as a faction test | Compare `UnitFactionGroup` of both units |
| 12 | Slash command registered with a local or a mismatched key | Global `SLASH_NAME1` and matching `SlashCmdList` key |
| 13 | `PlaySoundFile` on an interface sound path | `PlaySound(SOUNDKIT.X)` |
| 14 | Reading a nameplate's unit as soon as `NAME_PLATE_UNIT_ADDED` fires | Re-read a frame later |
| 15 | Expecting `C_AddOns.GetAddOnMetadata` to return nil for a missing addon | `pcall` it |
| 16 | Old `InterfaceOptionsFrame_OpenToCategory` | `Settings.RegisterVerticalLayoutCategory`, `Settings.RegisterAddOnCategory`, `Settings.OpenToCategory` |

The page states these are risks, not a measured error rate, and that most fixes come from beta reports to retest on the live build.

## Forever Beacon and Addon Maker

**Forever Beacon** (<https://wowforeverguides.com/addons/forever-beacon>, byline Decarebia): a small reference addon you can download as a zip or as two files (`/addons/ForeverBeacon.zip`, `/addons/ForeverBeacon/ForeverBeacon.toc`, `/addons/ForeverBeacon/ForeverBeacon.lua`). It keeps notes, draws a guarded health bar, registers an addon compartment entry from the TOC, and has a `/fb probe` command that prints build, interface, project ID, `C_Spell` availability and whether health is secret. Its TOC names the author as "Forever Codex" and calls it a proof of concept; the page says the site has reviewed but never run it in a Forever client. The Lua header still names the beta install folder. There is **no licence header** in either file (verified by reading the TOC and the first lines of the Lua file, 2026-12-17). Its probe idea (print what the client really reports) is the most reusable concept on the site.

**Addon Maker** (<https://wowforeverguides.com/addons/maker>, byline Decarebia): an in-browser tool that generated an addon from one sentence using Claude (the page's own AI disclaimer says so), "checked against the Forever client API list" for API names, Lua parsing, Forever traps and addon policy. As fetched on 2026-12-17 the page says custom builds are turned off; eight pre-built examples still download, each marked "Not tested in game yet" for client 1.60.1.70338. Not relevant to VaultUI beyond showing that the site's authors validate generated code against an API list, which is exactly what the DaylightUI `tools/api.lua` approach does.

## Licence and terms of use

**Verdict: there is no licence. The content is all rights reserved by default, and the site's own terms allow reading, linking and personal reference only. Verbatim import of the prompts into a public GitHub repository is not permitted without written permission.**

What I checked (all fetched 2026-12-17):

| Place | Finding | How I know |
| --- | --- | --- |
| Terms of Use, <https://wowforeverguides.com/terms> (updated 2026-11-02) | Use is described as reading, linking and personal reference. The page says nothing on it grants permission to copy, modify, redistribute or commercially use material owned by another party, lists the intellectual-property and takedown process as "Not announced", and calls itself a site-use notice, "not a complete enforceable agreement". | Read the page |
| Fan-site disclaimer, <https://wowforeverguides.com/disclaimer> | States the writing and page structure are original unless a page names another source; rights questions go to the editorial email. Original writing with no licence means default copyright applies. | Read the page |
| About, <https://wowforeverguides.com/about> | Two authors (Harenil runs the site, Decarebia contributes). States that AI tools help build the site and draft content, and that the authors take responsibility for what they publish. | Read the page |
| Footer of every page | No copyright line, no Creative Commons or other licence badge. | `grep` of every fetched page for copyright, licence and CC strings: no hits |
| `robots.txt` | `Content-Signal: search=yes, ai-input=yes, ai-train=yes`; `/api/` and `/mcp` disallowed. Under Cloudflare's Content Signals Policy, `ai-input` covers feeding content to AI models at answer time (RAG, grounding). These are **usage preferences, not a copyright licence**; they do suggest the operator is happy for an AI agent to fetch and read the pages. | Fetched `robots.txt`; definition from Cloudflare's announcement, <https://blog.cloudflare.com/content-signals-policy/> |
| `llms.txt` | Exists (<https://wowforeverguides.com/llms.txt>), lists every page with a one-line summary, and names the editorial contact `wowforeverguides@gmail.com`. No licence text. | Fetched |
| "Copy" buttons on each prompt | The site plainly invites readers to paste the prompts into their own AI sessions. That supports personal use of the prompts, not republishing them. | Read the pages |
| Forever Beacon files | No licence header in the `.toc` or `.lua`. Author field: "Forever Codex". | Fetched both files |
| Public source repository | None found for the addon guide. A GitHub account named `wowforeverguides` (display name "WoW Forever Guides", created 2026-10-31) has two repositories, `WoW-Forever` ("To hold HTML pages": class and profession guide HTML, no addon pages) and `overlord-activity`; neither has a licence, and the site does not link to the account, so the connection is unconfirmed. A repository search for the name also finds three repositories by other users (`oppahansi/wowforeverguides`, `TheAgns/WowForeverGuides`, `Sandrochkhaidzee/WowForeverGuides`). All three are player guides, and none holds this site's addon pages. The Sandrochkhaidzee one carries an Apache-2.0 licence, but it covers that user's own beginner guides, not wowforeverguides.com, so it is no route to a licence (added in verification). | GitHub API search and repository tree listing |

Consequences for VaultUI (the monorepo will be public):

- **Do not commit the prompts verbatim**, not even with attribution. Attribution is not a substitute for permission.
- **Allowed without asking:** linking to each page and anchor; summarising rules in our own words (as this file does); short quotations; writing original prompts and skills that encode the same technical facts, because facts about the game API are not copyrightable, only the site's wording and arrangement are.
- **Allowed for the owner locally:** fetching the pages for personal reference, including a script that downloads them into a gitignored folder on the owner's machine (personal reference use under the terms; robots and content signals allow automated reading).
- **If the owner wants the wording itself in the repo:** email the editorial address (`wowforeverguides@gmail.com`, published on the contact page and in `llms.txt`) and ask for written permission, ideally a named licence such as CC BY 4.0 for the `/addons/` pages. Record the reply as an ADR before importing anything. The disclaimer page also sends rights questions to the Gmail address. One entry in the terms' change log (Oct 30) names `contact@wowforeverguides.com` instead, but the contact page, which is newer (updated Nov 2), lists only the Gmail address (added in verification).

## Links to other resources

The addon pages have no separate "resources" page; their outbound links sit in each page's "Sources" list, inline "Source:" notes and the "Further Reading" anchor (which jumps to "The Rest of the Guide", the list of the seven pages). Below is every distinct outbound resource across the seven developer pages and the addons hub, collected by extracting links from the fetched HTML (2026-12-17), grouped and with one line on each. Affiliate and social-sharing links are left out.

### Blizzard (first-party)

| Resource | Why it matters |
| --- | --- |
| [Developer Q&A stream, add-on answer at 01:20:52](https://www.youtube.com/watch?v=Y5zzSMSVhRo&t=4852s) | Blizzard says Forever chose the modern API; at 01:21:51 the damage meter and cooldown manager are announced. |
| [What's Next panel recap](https://worldofwarcraft.blizzard.com/en-us/news/24303862/world-of-warcraft-forever-whats-next-panel-recap) | Official roadmap context. |
| [Deep Dive panel recap](https://worldofwarcraft.blizzard.com/en-us/news/24303313/world-of-warcraft-forever-deep-dive-panel-recap) | Source of the Options-window screenshot the patterns page uses. |
| [Forum thread: SavedVariables not restored (beta)](https://us.forums.blizzard.com/en/wow/t/wowf-beta-addon-savedvariables-appear-to-write-correctly-to-disk-but-are-not-restored-at-startup/2356559) | Player bug report; history of the beta persistence bug. |
| [Beta development notes thread](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-development-notes-%E2%80%93-updated-september-24/2360696) and [known issues](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-known-issues-september-18/2352687/5) | Cooldown Manager rollout notes (linked from the hub page). |
| [Hotfixes, November 17, 2026](https://worldofwarcraft.blizzard.com/en-us/news/24315281/wow-forever-hotfixes-november-17-2026) | Live hotfix notes (hub page). |

### Blizzard UI source (mirror by Gethe)

[Gethe/wow-ui-source, branch `forever`](https://github.com/Gethe/wow-ui-source/tree/forever). The site pins most links to commit `d9c22e3` (build 1.60.1.71139). The files it cites, each useful to VaultUI as ground truth:

| File | What it settles |
| --- | --- |
| `Blizzard_ProjectConstants/Camelot/ProjectConstants.lua`, `Blizzard_ProjectConstants.toc` | Project ID 18 and the `camelot` game type. |
| `Blizzard_APIDocumentationGenerated/UnitDocumentation.lua` | Which unit queries return secrets. |
| `CombatLogDocumentation.lua`, `CombatLogSecureDocumentation.lua`, `CombatLogInternalDocumentation.lua`, `CombatTextDocumentation.lua` | Combat log restrictions. |
| `GameRulesDocumentation.lua`, `ChatInfoDocumentation.lua`, `SoundDocumentation.lua`, `UITimerDocumentation.lua` | `C_GameRules`, chat sending restrictions, `PlaySound`, `C_Timer`. |
| `Blizzard_SharedXML/Mainline/SoundKitConstants.lua`, `Sound.lua` | SOUNDKIT IDs and the `PlaySound` alias. |
| `Blizzard_ChatFrameBase/Shared/SlashCommandsRegistry.lua`, `Blizzard_StaticPopup/StaticPopup.lua` | Slash command and popup patterns. |
| `Blizzard_Settings_Shared/Blizzard_Settings.lua` | Settings API signatures. |
| `Blizzard_Minimap/Blizzard_Minimap.toc`, `Mainline/AddonCompartment.lua` | Addon compartment on Forever; `[Family]`/`[Game]` TOC variables in practice. |
| `Blizzard_DamageMeter.toc`, `Blizzard_CooldownViewer.toc` | Built-in meter and cooldown manager load on Forever. |
| `Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua` | The secure-snippet compiler (`loadstring_untainted`). |

### Warcraft Wiki (warcraft.wiki.gg)

| Page | Why it matters |
| --- | --- |
| [TOC format](https://warcraft.wiki.gg/wiki/TOC_format) | Interface numbers, client-specific TOC suffixes, `[Family]`/`[Game]` variables. |
| [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values) | What tainted code may and may not do with secrets. Documents retail; see the quality check below for a retail-only rule. |
| [Patch 12.0.0/API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes) | The Midnight API break that Forever inherits. |
| [WOW_PROJECT_ID](https://warcraft.wiki.gg/wiki/WOW_PROJECT_ID) | Project constants and detection examples (the site says its older Forever example is wrong). |
| [Lua functions](https://warcraft.wiki.gg/wiki/Lua_functions) | Which Lua 5.1 libraries exist in WoW (`bit`, no `io`/`os`). |
| [Saving variables between game sessions](https://warcraft.wiki.gg/wiki/Saving_variables_between_game_sessions) | SavedVariables load order. |
| [Addon compartment](https://warcraft.wiki.gg/wiki/Addon_compartment) | TOC fields and `AddonCompartmentFrame:RegisterAddon`. |
| [Settings API](https://warcraft.wiki.gg/wiki/Settings_API) | Options panels since 10.0 / 11.0.2. |
| API pages: [C_Timer.After](https://warcraft.wiki.gg/wiki/API_C_Timer.After), [GetBuildInfo](https://warcraft.wiki.gg/wiki/API_GetBuildInfo), [C_Item.GetItemInfo](https://warcraft.wiki.gg/wiki/API_C_Item.GetItemInfo), [C_Spell.GetSpellInfo](https://warcraft.wiki.gg/wiki/API_C_Spell.GetSpellInfo), [InCombatLockdown](https://warcraft.wiki.gg/wiki/API_InCombatLockdown), [C_Map.SetUserWaypoint](https://warcraft.wiki.gg/wiki/API_C_Map.SetUserWaypoint), [C_AddOns.GetAddOnMetadata](https://warcraft.wiki.gg/wiki/API_C_AddOns.GetAddOnMetadata), [PlaySound](https://warcraft.wiki.gg/wiki/API_PlaySound) | Signatures and behaviour of the calls the templates use. |
| Events: [SPELL_DATA_LOAD_RESULT](https://warcraft.wiki.gg/wiki/SPELL_DATA_LOAD_RESULT), [ITEM_DATA_LOAD_RESULT](https://warcraft.wiki.gg/wiki/ITEM_DATA_LOAD_RESULT) | Async data loading. |

### Lua

| Resource | Why it matters |
| --- | --- |
| [Lua 5.1 Reference Manual, §2.5.9 function definitions](https://www.lua.org/manual/5.1/manual.html#2.5.9) and [§2.7 error handling](https://www.lua.org/manual/5.1/manual.html#2.7) | The language version WoW runs (modified). |

### Press and community reports

| Resource | Why it matters |
| --- | --- |
| [Wowhead: WoW Forever will have addon changes from Midnight](https://www.wowhead.com/news/wow-forever-will-have-addon-changes-from-midnight-382921) | Quotes Blizzard's WoW UI Discord statement (Mainline family, 12.1.5 APIs, secrets active, "Camelot" game type). |
| [Icy Veins: Blizzard devs address addons](https://www.icy-veins.com/wow-forever/news/addons-in-wow-forever-blizzard-devs-just-addressed-the-big-question/) | Blizzard's stated limits on addon power. |
| [Icy Veins: EllesmereUI on Forever](https://www.icy-veins.com/wow-forever/news/wow-forever-players-can-now-build-their-perfect-ui-with-ellesmereui/) | Evidence a full UI suite ships on Forever (hub page). |
| [WoW Forever Builds: what the beta breaks for addons](https://wowforeverbuilds.com/news/what-the-wow-forever-beta-breaks-for-addons-secret-health-values-dead-secure-sni) | The build 69913 tests: secret health, snippets failing, missing globals, project ID. Historical. |
| [Warcraft Forever: Addons](https://warcraftforever.games/addons) | Community beta notes: protected calls that fail silently, secret names, nameplate timing, sound files. Unverified reports with no build named. |
| [CurseForge: migrate Forever addons from beta to live](https://blog.curseforge.com/wow-forever-migrate-addons-beta-to-live/) | The live `_forever_` AddOns folder. |
| [wago.tools builds](https://wago.tools/builds) | Client build list (hub page). |
| YouTube, Kenneth Henseler: [AI getting Forever addon code wrong](https://www.youtube.com/watch?v=_RP-CQRNKKg) and [an AI said the function didn't exist](https://www.youtube.com/watch?v=C8AYMjWB-Rk) | Case studies of model failure on Forever code. |

### Shipped addons used as working examples

| Resource | Why it matters |
| --- | --- |
| [Questie_Forever.toc](https://github.com/Questie/Questie/blob/master/Questie_Forever.toc), commits [c32cb88](https://github.com/Questie/Questie/commit/c32cb8825c79cc4d85a0b9056372d7f4a891339c) and [0a92aa0](https://github.com/Questie/Questie/commit/0a92aa090f56c5b8ef0ba03c0b437846d9d66f7a), [release notes](https://github.com/Questie/Questie/releases/tag/bundle/v12.0.1%2Bv1.0.3) | A real Forever TOC (16001), the `_Forever.toc` vs `_Camelot.toc` switch, secret-value safeguards. |
| [RXPGuides releases](https://github.com/RestedXP/RXPGuides/releases) and [Forever guides folder](https://github.com/RestedXP/RXPGuides/tree/v4.11.19/Guides/forever) | How a shared codebase separates Forever content. |
| [Guidelime v6.000](https://github.com/max-ri/Guidelime/releases/tag/v6.000) | A fix for secret values in a spellcast event. |
| [Musca Auras](https://www.curseforge.com/wow/addons/musca-auras), [WeakAuras Forever](https://www.curseforge.com/wow/addons/weakauras-forever) | Aura addons on Forever and their limits. |
| [EllesmereUI files](https://www.curseforge.com/wow/addons/ellesmereui/files/all), [ClassicUI Forever](https://www.curseforge.com/wow/addons/classicui-forever/files/9076195), [DaylightUI](https://addons.wago.io/addons/daylightui), [ForeverForge](https://addons.wago.io/addons/foreverforge), [ForeverArtisan](https://addons.wago.io/addons/foreverartisan) | UI suites that shipped for Forever (hub page): VaultUI's competition and prior art. |
| [TomTom](https://www.curseforge.com/wow/addons/tomtom), [Questie on CurseForge](https://www.curseforge.com/wow/addons/questie), [RestedXP guide](https://www.curseforge.com/wow/addons/restedxp-guide) | Addons listing Forever files. |

The site also links RestedXP and Zygor Guides (affiliate links, per its own disclosure), a Zygor manual page and social channels; none are development resources.

## Quality check against the Forever API

**Overall:** good. The site is unusually careful for a fan site: every claim carries an evidence label and a dated source, it says plainly which examples were never run in game, and the facts I could check against Blizzard's own files hold up on the newest build. Its weaknesses are staleness (hard-coded build numbers), a scope policy written for small single-purpose addons, beta-era warnings that live on in the prompts, and content partly drafted with AI (its own About page says so).

### Ground truth used

- **Newest Forever source:** Gethe/wow-ui-source `forever` branch, commit `28a0b34`, labelled "1.60.1 (71427)", committed 2026-12-14 (GitHub API). The owner's installed client reports version `1.60.1.71427` in its `.build.info`, so this commit matches the live client.
- **The site's baseline:** commit `d9c22e3`, build 71139 (2026-11-25). The site is three builds behind: the mirror has 71309 (2026-12-05), 71346 (2026-12-09) and 71427 after it, all still patch 1.60.1 (corrected in verification; this said "one build behind").
- **DaylightUI's `tools/api.lua`:** reads Blizzard's API docs from `tests/blizzard/`, pinned to commit `e3ecc27`, labelled "1.60.1 (70205)", 2026-10-03, which is a **beta build**. Where the two disagree I used the newest commit. (VaultUI should build its own lookup tool against a newer pin; DaylightUI's tool is not the owner's code and must not be copied.)
- **Installed addons:** `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns` (read only).

### Claims checked

| Site claim | Result | Evidence |
| --- | --- | --- |
| Forever TOC interface is `16001` | **Correct** | 86 installed addon TOCs declare `## Interface: 16001` alone, more list it among several. Blizzard's own TOCs carry no interface line, so this is community evidence, not first-party. |
| `WOW_PROJECT_ID` is 18, named `WOW_PROJECT_CAMELOT` | **Correct** on 71427 | `Blizzard_ProjectConstants/Camelot/ProjectConstants.lua` at `28a0b34` sets the constant to 18 and the project ID to it. |
| `UnitHealth` is always secret; `UnitHealthMax` secret when restricted; names secret when identity is restricted; `UnitCanAttack` / `UnitExists` have no secret flag | **Correct** | `UnitDocumentation.lua` at `28a0b34`: `SecretReturns`, `SecretWhenUnitHealthMaxRestricted`, `SecretWhenUnitNameIdentityRestricted`; no flag on the two booleans. Same in the 70205 docs via `tools/api.lua`. |
| `COMBAT_LOG_EVENT_UNFILTERED` is restricted | **Correct** | `CombatLogDocumentation.lua` at `28a0b34` marks the event `HasRestrictions`. Whether registering it throws on Forever (as on Midnight) is not in the docs: unverified. |
| `C_Spell.GetSpellInfo` returns one table, `C_Item.GetItemInfo` returns 18 values, both may return nothing; load-result events carry `(id, success)` | **Correct** | `tools/api.lua`: `MayReturnNothing` on both, 18 named returns, event payloads as stated. Rechecked in verification in `SpellDocumentation.lua` and `ItemDocumentation.lua` at `28a0b34`: unchanged. |
| `C_Timer.After` returns nothing; `NewTimer` / `NewTicker` return a handle | **Correct** | `tools/api.lua` (`UITimerDocumentation`). |
| A `StatusBar` accepts secret values in `SetValue` and `SetMinMaxValues` | **Correct, and better than the site says** | `SimpleStatusBarAPIDocumentation.lua` at `28a0b34`: both have `SecretArguments = "AllowedWhenTainted"` (addon code may pass secrets). The Beacon page still says no source confirms it for `SetMinMaxValues`; Blizzard's docs do. Both also carry `SecretArgumentsAddAspect = { Enum.SecretAspect.BarValue }`, and `GetValue` / `GetMinMaxValues` carry `SecretReturnsForAspect` for that aspect. So once a secret goes in, reading the bar back returns a secret as well (added in verification). |
| `C_GameRules.GetForeverExperiencePreset` enum is `Classic` 0 / `Enhanced` 1 | **Correct** on 71427 | `GameRulesDocumentation.lua` at `28a0b34`. The DaylightUI 70205 pin still says `Modern`, so code generated from that tool would be wrong. |
| Settings API: `RegisterVerticalLayoutCategory`, `RegisterAddOnCategory`, `RegisterAddOnSetting(category, variable, key, table, type, name, default)`, `OpenToCategory(id)` | **Correct** | `Blizzard_Settings_Shared/Blizzard_Settings.lua` at `28a0b34`. |
| Addon compartment loads on Forever; damage meter loads on Forever | **Correct** (code present; on-screen behaviour untested by me) | `Blizzard_Minimap.toc` loads `[Game]\AddonCompartment.lua` for `camelot`; `Blizzard_DamageMeter.toc` has `AllowLoadGameType: standard, camelot`. |
| Secure snippets may not compile (`loadstring_untainted` missing) | **Probably outdated; hedged on the site but stated as a rule in the prompts** | `RestrictedExecution.lua` at `28a0b34` still calls `loadstring_untainted`; the source cannot show whether the engine supplies it. Indirect evidence that snippets work on live: DaylightUI (shipped on Wago for Forever) uses `SecureHandlerWrapScript`, `_onstate-page` attributes and `RegisterStateDriver` in `DaylightUI_ActionBars/Paging.lua`. Not tested in game by me. |
| `C_SuperTrack.SetSuperTrackedUserWaypoint` is protected and fails silently | **Unverified** | Its doc entry at `28a0b34` shows only `SecretArguments = "AllowedWhenUntainted"`. The generated docs do mark some protected functions: 74 entries carry `IsProtectedFunction = true` across the 643 doc files at `28a0b34`. But 73 of them are widget methods (`Hide`, `SetPoint` and similar), and the only namespaced API marked is `C_TooltipComparison.CompareItem`. So the docs neither confirm nor refute protection for a `C_` function (corrected in verification; this said the flag "appears twice in 572 doc files", a count from DaylightUI's `api/` folder that leaves out the widget docs). Weak indirect hint that it is not protected: DaylightUI calls it from addon code after `C_Map.SetUserWaypoint` in `DaylightUI_Quests/Route.lua`. Source of the claim is a community page with no build named. |
| Printing a secret throws | **Unverified** | Community report only; the wiki's Secret Values page does not address `print`. |
| `pcall` does not rescue a blocked protected call; failure shows as "Interface action failed because of an AddOn" | **Correct in general WoW behaviour** (unverified on Forever) | From memory of how `ADDON_ACTION_BLOCKED` works across WoW versions; the "counter resets only on full restart" detail is a community report. |
| Lua 5.1: no `goto`, `//`, bitwise operators, `_ENV`; use `bit` | **Correct** | `goto` and `_ENV` arrived in Lua 5.2, `//` and native bitwise operators in 5.3 (Lua manuals, from memory); the wiki confirms the `bit` library and "a modified version of Lua 5.1". |
| No `io` or `os` library | **Mostly correct** | The wiki says the OS and file I/O libraries are absent, but lists global `time()`, `date()` and `difftime()`. A model told "no `os`" may wrongly conclude it cannot read the clock. |
| Midnight uses interface `120100` | **Outdated** | Retail is at 12.1.7 (`.build.info`: `12.1.7.71423`), and installed multi-client addons declare `120105`, `120107` and `120200`. Harmless for Forever-only code. |

### Problems for an agentic, VaultUI-sized project

1. **Retail rules leak in through the wiki.** The Warcraft Wiki's Secret Values page now says tainted code may only pass secrets to `StatusBar:SetValue` if they carry a "Quantity" secret tag, and documents `hassecrettag`. Forever's docs at `28a0b34` have no such requirement and no `hassecrettag` (they do have `issecretvalue` and `canaccessvalue`). An agent that "checks the wiki" will apply a retail-only rule to Forever. Rule for VaultUI agents: **Blizzard's Forever docs beat the wiki**.
2. **The scope rule conflicts with the brief.** "Skin and inform; do not replace Blizzard unit frames" is the site's policy, not a technical limit. VaultUI wants to restyle and move everything; DaylightUI ships its own unit frames on Forever (`DaylightUI_UnitFrames` in the local checkout), and Icy Veins quotes EllesmereUI's author saying every module works on Forever. Keep the technical half (no secure attributes on Blizzard's frames, no combat automation) and drop the policy half.
3. **"Use your own buttons, avoid secure snippets"** would steer an agent away from the secure templates and state drivers that action bars and click-casting need. Replace it with "secure code is allowed; test it in game and respect combat lockdown".
4. **Chat-shaped output rules.** "Emit a complete `.toc` and every `.lua` file, no fragments, state the install path" suits copy-paste from a chat window. In an agentic repository the agent edits files in place, runs the linters and tests, and the build installs the AddOn; the rule would make it rewrite whole files needlessly.
5. **Prompt bloat and drift.** Each system prompt spends a paragraph on provenance and keeps beta history (project ID 1, build 69913) that no longer applies. The two copies of the system prompt already differ. Hard-coded build numbers go stale with every patch (71139 vs 71427 today).
6. **Missing topics a UI suite needs:** Edit Mode and moving Blizzard frames, taint-safe hooking (`hooksecurefunc`, `HookScript`), mixins and XML templates, embedded libraries, frame strata and levels, `SecureActionButtonTemplate` and state drivers, and how to verify a claim with an API lookup tool rather than by asking the model.
7. **One doc oddity to watch:** Blizzard's generated entry for `issecretvalue` itself carries `SecretArguments = "AllowedWhenUntainted"`, which read literally would mean addon code cannot pass a secret to it. That contradicts the function's purpose and its wide use in shipped Forever addons, so treat it as a documentation artefact and confirm with an in-game probe before writing an agent rule around it. The flag is the generator's usual value, not a deliberate choice: every secret helper (`canaccessvalue`, `canaccesstable`, `issecrettable`, `secretwrap`, `scrubsecretvalues`) carries it too, as do 3,686 of the 3,954 doc entries with a `SecretArguments` field at `28a0b34`. DaylightUI's `tools/api.lua` prints this flag as "REFUSES secret arguments from our code", so a VaultUI lookup tool must not translate it that literally for the secret helpers (added in verification).

## Terms used in BRIEF.md

Terms from the brief that are wrong or imprecise for Lua and WoW, with the proper term. These are general WoW facts from my own knowledge unless a source is named.

| Owner's term | Proper term | Why |
| --- | --- | --- |
| "the AI prompts ... brought into the project" | **Agent instructions**: `AGENTS.md` / `CLAUDE.md`, path-scoped **rules**, and **skills** | A pasted "system prompt" is a chat-era technique. Agent tools load instructions from files (see the recommendation below). |
| "props" | An **options table** (also "config table") passed to a constructor, plus **mixins** and **XML templates** with `<KeyValues>` | Lua has no JSX or props. A component is usually a function `Create(parent, opts)` or a template plus a mixin; the closest thing to props is a plain table of settings. |
| "action ... raw Lua" passed as a prop | A **callback** (a function reference); raw Lua would need **`loadstring`** | Compiling strings at runtime is possible but makes errors hard to trace and runs the code under the caller's taint. Pass functions, not strings. |
| "trigger" (for example a click) | A **script handler** (`OnClick`, `OnEnter`, set with `SetScript` / `HookScript`) or a game **event** (`RegisterEvent`) | Like DOM `onclick` versus `addEventListener`; WoW separates widget scripts from game events. |
| "hooks" | **`hooksecurefunc`** (run after a Blizzard function), **`HookScript`** (add a script handler), or a **callback registry** (`EventRegistry`, `CallbackRegistryMixin`) | Not React hooks. Replacing a Blizzard function outright spreads **taint**; post-hooks do not. |
| "plugins" | Separate **AddOns** that list the host in `## Dependencies:` or `## OptionalDeps:`, or **modules** inside one AddOn | WoW has no plugin loader; every unit of code the client loads is an AddOn with a `.toc`. |
| "optional dependency" | `## OptionalDeps:` in the `.toc` | Correct idea; this is the field. It only changes load order; the code must still check whether the other AddOn loaded. |
| "private APIs ... closed to them" | **File-local `local` variables** and the AddOn's **private namespace table** (the second value of `...`) | Lua has no access modifiers. Anything put on a global or on a table you hand out is reachable by any AddOn; "closed" can only mean "never exported". |
| "black box" for combat data | **Secret values** (and the related **taint** system and combat **restrictions**) | Matches the brief's own later wording; the official term is "secret". |
| "repositioning Blizzard-provided UI elements" | **Anchoring** (`SetPoint`) and **Edit Mode**; protected frames cannot be moved during **combat lockdown** | See `InCombatLockdown` in the templates above. |

### Web concepts and their WoW/Lua counterparts (from the prompt material)

| Web | WoW / Lua |
| --- | --- |
| `package.json` plus `<script>` order | The `.toc` file: metadata plus the list of files, loaded top to bottom |
| ES module scope and a shared module object | File-local `local`s plus the namespace table from `local addonName, ns = ...` |
| `localStorage` | **SavedVariables**: declared in the `.toc`, loaded after your files run, written on logout or `/reload` |
| `addEventListener` | `frame:RegisterEvent(...)` with one `OnEvent` script dispatching to handlers |
| `requestAnimationFrame` | An `OnUpdate` script (runs every rendered frame; avoid when an event exists) |
| `setTimeout` / `setInterval` | `C_Timer.After` / `C_Timer.NewTicker` (cancel with `:Cancel()`) |
| An opaque value you may pass on but not inspect (like a cross-origin response) | A **secret value**: store it, pass it to widgets that accept it, never do maths or comparisons on it |
| `window.alert` / a modal | `StaticPopupDialogs` + `StaticPopup_Show` |
| A browser extension's toolbar menu | The **addon compartment** on the minimap |
| A preferences page | The **Settings API** category in the game's Options window |

## Recommendation: bringing the prompts into the repository

### Options, judged against the licence

| Option | Verdict | Why |
| --- | --- | --- |
| A. Commit the prompts verbatim with attribution | **Not doable** today | No licence; terms allow personal reference only. Becomes possible only with written permission (then record it in an ADR and keep the permission text next to the files). |
| B. Write original VaultUI agent instructions that encode the same facts, verified against Blizzard's Forever source, each rule linking to the wowforeverguides page that inspired it | **Recommended** | Facts are free to use; our wording is ours. It also lets us fix the problems found above (scope policy, secure-snippet ban, chat-shaped output rules, stale builds). |
| C. A Bun script that fetches the upstream pages into a gitignored folder for local reference and reports when upstream changes | **Doable, optional add-on to B** | Personal reference use is allowed; `robots.txt` permits these paths and signals `ai-input=yes`. Scrapers break when the HTML changes, so keep it small and treat failures as warnings. |
| D. Paste the system prompt into chats by hand | **Works, but not agentic** | No discovery, no versioning, drifts silently. |

### Proposed layout (option B, with C optional)

```text
AGENTS.md                          # tool-neutral entry point: map of the repo, commands, top Forever rules, links
.claude/
  rules/
    forever-lua.md                 # path-scoped: loads only when an agent touches .lua/.toc/.xml files
  skills/
    forever-api-check/SKILL.md     # how to verify an API against the pinned Blizzard docs (+ scripts/)
    forever-new-module/SKILL.md    # new AddOn, module or component, VaultUI-style
    forever-port/SKILL.md          # decide-then-port for Midnight or Classic Era code
    forever-debug/SKILL.md         # ordered fault checklist for a Forever error
    forever-review/SKILL.md        # hostile review under fixed headings
    forever-settings/SKILL.md      # Settings API panel + addon compartment entry
docs/agents/upstream-wowforeverguides.md   # index: upstream prompt -> our skill, URL, last reviewed date
scripts/wfg-sync.ts                # optional (option C): fetch to .cache/wowforeverguides/, compare hashes
.gitignore                         # add .cache/
```

How each piece is discovered (verified in Claude Code's docs, <https://code.claude.com/docs/en/skills> and <https://code.claude.com/docs/en/memory>, fetched 2026-12-17):

- **`AGENTS.md`**: Claude Code reads it as project instructions when there is no `CLAUDE.md`, `.claude/CLAUDE.md` or `CLAUDE.local.md` in the working directory or any directory above it (the user-level `~/.claude/CLAUDE.md` does not count). This needs Claude Code v2.1.277 or later; the installed version is 2.1.322. A session started in the parent `Game Mods` folder loads `VaultUI/AGENTS.md` only once it reads a file inside `VaultUI/` (corrected in verification; this said only "when the repository has no `CLAUDE.md`"). Other coding agents read `AGENTS.md` too. If a `CLAUDE.md` is ever added, make it import `@AGENTS.md`, because a `CLAUDE.md` otherwise replaces `AGENTS.md`. Claude Code does not read anything under a `.agents/` folder, so do not put instructions there.
- **`.claude/rules/*.md` with `paths:` frontmatter**: loaded alongside `AGENTS.md`, and only when the agent works on matching files. The Forever Lua rules belong here (`paths: ["**/*.lua", "**/*.toc", "**/*.xml"]`) so they cost no context when the agent edits TypeScript build scripts or Markdown.
- **`.claude/skills/<name>/SKILL.md`**: one folder per workflow; the `description` frontmatter decides when the agent loads it automatically, and each skill is also a `/name` slash command. Skills may carry extra files (reference notes, scripts); keep `SKILL.md` under 500 lines. Claude Code skills follow the Agent Skills open standard (<https://agentskills.io>), which other tools also read.

Mapping from the upstream library to VaultUI skills (all rewritten in our own words, each with an "Adapted from" link):

| Upstream prompt | VaultUI home | Changes from upstream |
| --- | --- | --- |
| System prompt (both copies) | `.claude/rules/forever-lua.md` plus a short list in `AGENTS.md` | Drop the scope policy, the secure-snippet ban and the "emit whole files / state install path" rules; keep one "verified at build N, commit X" line in a single place instead of per-rule history; add "Blizzard's Forever docs beat the wiki". |
| Create a Forever Addon | `forever-new-module` | Target a VaultComponentsLib component or VaultUI module, not a standalone chat-generated AddOn; run lint and tests instead of pasting files. |
| Port a Midnight / Classic Era Addon | `forever-port` | Keep the "decide first, refuse if impossible" structure, which is the best idea in the library. |
| Debug a Forever Error | `forever-debug` | Add: read the error catcher's output (the third deliverable) and check the API with `forever-api-check`. |
| Review Before I Ship | `forever-review` (can run as a forked subagent via the `context`/`agent` frontmatter) | Replace "fragments instead of files" with taint and combat-lockdown checks for UI-suite code. |
| Settings Panel and Addon Compartment | `forever-settings` | VaultUI will have its own options UI built from VaultComponentsLib; keep the Blizzard Settings entry as the launcher. |
| Timer Without a Poll Loop | Fold into `forever-lua.md` as a rule | Too small for a skill. |
| "How to talk to the model", grading, dating claims | `AGENTS.md` working agreements | Becomes: probe before trusting, pin and record the build, delete stale rules. |
| API cheatsheet, patterns, pitfalls, templates | `forever-api-check/reference.md` (our own summary) plus links | Verified against the pinned Blizzard commit; link out for the long explanations. |

The `forever-api-check` skill is the piece the site cannot give us: a VaultUI-owned script (Bun TypeScript, per the owner's tooling standard) that reads Blizzard's `Blizzard_APIDocumentationGenerated/*.lua` files from a pinned `forever` commit (downloaded into a gitignored folder, as DaylightUI does) and answers "does this function exist, what does it return, can it be secret, does it accept secrets from addon code". DaylightUI's `tools/api.lua` proves the idea works, but it is not the owner's code: write ours from scratch, and pin a current commit (DaylightUI's pin is a beta build).

### Optional sync script (option C), in outline

```ts
// scripts/wfg-sync.ts (sketch, not final)
// 1. For each of the seven /addons/ pages: fetch with a generic User-Agent, one request per second.
// 2. Pull out each <h2>/<h3> title and the <pre> block that follows it.
// 3. Write .cache/wowforeverguides/<page>.md with a header: source URL, fetch date,
//    "local reference copy, all rights reserved by wowforeverguides.com, do not commit".
// 4. Hash each block (sha256) and compare with docs/agents/upstream-wowforeverguides.json,
//    which stores only URLs, anchors, hashes and our last-reviewed date (no upstream text).
// 5. Print the prompts whose hash changed, so a human re-reviews the matching skill.
```

Committing only hashes and anchors keeps third-party text out of the repository while still telling us when upstream advice changes.

## Open questions

1. **Permission:** do you want to email the site (`wowforeverguides@gmail.com`) to ask for a licence on the `/addons/` pages? Until there is a written yes, the plan above uses original wording only.
2. **Agent tools:** do you use agents besides Claude Code (Codex, Cursor, others)? That decides whether `AGENTS.md` alone is enough or whether we also need tool-specific files.
3. **Policy divergence:** confirm that VaultUI's agent rules may allow secure templates and state drivers, and replacing or reskinning Blizzard unit frames, unlike the site's "skin and inform" policy. (The technical limits on secret values and combat lockdown stay.)
4. **API ground truth:** should VaultUI build its own Forever API lookup tool against a pinned Gethe `forever` commit, and who bumps the pin after each patch (a scheduled CI job could open a PR)?
5. **Sync script:** is the optional local sync of upstream pages worth having, or are links plus a periodic manual review enough?
6. **Open technical points to settle in game:** do secure snippets compile on live 71427; does printing a secret value throw; is `C_SuperTrack.SetSuperTrackedUserWaypoint` protected; does `issecretvalue` accept secrets from addon code despite its doc flag. A small probe AddOn (our own, in the spirit of Forever Beacon) would answer all four.

## Sources

wowforeverguides.com pages (all fetched 2026-12-17; the site's own "checked" date is 2026-11-29):

- <https://wowforeverguides.com/addons>
- <https://wowforeverguides.com/addons/developers> (system prompt at `#system-prompt-for-ai-models`)
- <https://wowforeverguides.com/addons/patterns>
- <https://wowforeverguides.com/addons/api-cheatsheet>
- <https://wowforeverguides.com/addons/pitfalls>
- <https://wowforeverguides.com/addons/code-templates>
- <https://wowforeverguides.com/addons/ai-prompts> (prompt library, system prompt at `#system-prompt`)
- <https://wowforeverguides.com/addons/forever-beacon>, `/addons/ForeverBeacon/ForeverBeacon.toc`, `/addons/ForeverBeacon/ForeverBeacon.lua`
- <https://wowforeverguides.com/addons/maker>
- <https://wowforeverguides.com/terms>, <https://wowforeverguides.com/disclaimer>, <https://wowforeverguides.com/about>, <https://wowforeverguides.com/contact>, <https://wowforeverguides.com/editorial-policy>
- <https://wowforeverguides.com/robots.txt>, <https://wowforeverguides.com/sitemap.xml>, <https://wowforeverguides.com/llms.txt>

Repository search:

- GitHub API: repository search for "wowforeverguides" and "wow forever guides"; account `wowforeverguides` and its repositories `WoW-Forever`, `overlord-activity` (no licence, no addon pages).

Blizzard UI source (Gethe mirror, `forever` branch):

- Newest commit checked: `28a0b3411eda620d36866662e04400b8d27cdd2f`, "1.60.1 (71427)", 2026-12-14. Files read: `Blizzard_ProjectConstants/Camelot/ProjectConstants.lua`, `Blizzard_APIDocumentationGenerated/{GameRules,Unit,CombatLog,SuperTrackManager,UITimer,SimpleStatusBarAPI,FrameScript}Documentation.lua`, `Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua`, `Blizzard_Settings_Shared/Blizzard_Settings.lua`, `Blizzard_Minimap/Blizzard_Minimap.toc`, `Blizzard_DamageMeter/Blizzard_DamageMeter.toc`.
- Site's baseline commit: `d9c22e32cb240afb82bb2ecefbb78ef935333f59`, "1.60.1 (71139)", 2026-11-25.
- DaylightUI pin: `e3ecc27b64d30fdc735a3f6579b866858f9f9df1`, "1.60.1 (70205)", 2026-10-03, queried with `luajit tools/api.lua` in `/Users/vanish/Developer/Game Mods/DaylightUI` (read only).

Local, read only:

- `/Volumes/FTL/Gaming/World of Warcraft/.build.info` (installed Forever client `1.60.1.71427`).
- `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns/*/*.toc` (interface numbers, TOC suffixes).
- `/Users/vanish/Developer/Game Mods/DaylightUI/DaylightUI_ActionBars/Paging.lua` (secure snippet use on Forever).

Other:

- Warcraft Wiki: <https://warcraft.wiki.gg/wiki/Secret_Values>, <https://warcraft.wiki.gg/wiki/Lua_functions> (fetched 2026-12-17).
- Cloudflare, Content Signals Policy: <https://blog.cloudflare.com/content-signals-policy/>.
- Claude Code docs: <https://code.claude.com/docs/en/skills>, <https://code.claude.com/docs/en/memory> (fetched 2026-12-17).
- Agent Skills standard: <https://agentskills.io>.

## Verification

An adversarial check of the claims that decisions rest on, done 2026-12-17. Blizzard files were read at Gethe commit `28a0b34` (all 643 files in `Blizzard_APIDocumentationGenerated/` plus the named UI files). The site's pages were fetched again, and the GitHub API, the Warcraft Wiki and Claude Code's docs were queried directly. DaylightUI's `luajit tools/api.lua` (pin `e3ecc27`, build 70205) and the installed client were used read only.

### Checked and confirmed

| Claim | How it was checked |
| --- | --- |
| Gethe `forever` commits: `28a0b34` = "1.60.1 (71427)" 2026-12-14, `d9c22e3` = 71139 2026-11-25, `e3ecc27` = 70205 2026-10-03 (a beta build: beta ran until 2026-10-21 per `01-wow-forever-platform.md`) | GitHub API, commit and branch history |
| Installed clients: Forever `1.60.1.71427` (`wowf`), retail `12.1.7.71423`, Classic `5.5.4.71317` | `.build.info` columns |
| 86 installed TOCs declare `## Interface: 16001` alone, 104 include it; multi-client TOCs declare 120105 (30), 120107 (34), 120200 (25) and one still declares 120100 | `grep` over `_forever_/Interface/AddOns/*/*.toc` |
| `WOW_PROJECT_CAMELOT = 18`, `WOW_PROJECT_ID = WOW_PROJECT_CAMELOT` | `ProjectConstants.lua` at `28a0b34` |
| `UnitHealth` `SecretReturns`; `UnitHealthMax` `SecretWhenUnitHealthMaxRestricted`; `UnitName` `SecretWhenUnitNameIdentityRestricted`; no secret flag on `UnitCanAttack` / `UnitExists` | `UnitDocumentation.lua` at `28a0b34` |
| `COMBAT_LOG_EVENT_UNFILTERED` has `HasRestrictions = true` | `CombatLogDocumentation.lua` at `28a0b34` |
| `C_Item.GetItemInfo` 18 returns and `C_Spell.GetSpellInfo` one table, both `MayReturnNothing`; load-result payloads `(id, success)`; `C_Timer.After` returns nothing, `NewTimer` / `NewTicker` return a handle | Docs at `28a0b34` and `tools/api.lua` (both agree) |
| StatusBar `SetValue` / `SetMinMaxValues` take secrets from addon code | `SimpleStatusBarAPIDocumentation.lua` at `28a0b34` |
| `ForeverExperiencePreset`: `Classic` 0 / `Enhanced` 1 live; `Modern` 1 at the DaylightUI pin | `GameRulesDocumentation.lua` at `28a0b34` versus `tests/blizzard/api/GameRulesDocumentation.lua` in DaylightUI |
| Settings API signatures | `Blizzard_Settings.lua` at `28a0b34` |
| Addon compartment and damage meter load for `camelot`; `AddonCompartmentMixin:RegisterAddon` exists | `Blizzard_Minimap.toc`, `Blizzard_DamageMeter.toc`, `Mainline/AddonCompartment.lua` at `28a0b34` |
| `RestrictedExecution.lua` still calls `loadstring_untainted`; DaylightUI uses `SecureHandlerWrapScript`, `_onstate-page` and `RegisterStateDriver` | Source at `28a0b34`; `DaylightUI_ActionBars/Paging.lua` |
| Forever docs have no `hassecrettag` and no secret-tag system; they do have `issecretvalue` and `canaccessvalue`. The wiki's Secret Values page documents the "Quantity" tag rule for StatusBar setters | `grep` over all 643 docs at `28a0b34`; wiki page source (`action=raw`) |
| `issecretvalue` carries `SecretArguments = "AllowedWhenUntainted"` | `FrameScriptDocumentation.lua` at `28a0b34` |
| Both system prompt copies: 17 bullets, about 800 words (806 and 826) | Extracted both code blocks and diffed them |
| Prompt library: system prompt plus 8 task prompts (9 code blocks, matching anchors); "Updated Nov 29, 2026"; says the prompts were not tested in game | Re-fetched `/addons/ai-prompts` |
| Developer guide: 10 Golden Rules, 10-item checklist; pitfalls page: 12 traps plus 4 beta traps; all 8 `/addons/` pages exist in de/fr/es/ru | Page headings; `sitemap.xml` |
| Terms: "read, link and use it for personal reference", IP and takedown "Not announced", "not a complete enforceable agreement", updated 2026-11-02; no copyright line or licence on any fetched page or in `llms.txt` | Re-fetched and searched the pages |
| `robots.txt`: `Content-Signal: search=yes, ai-input=yes, ai-train=yes`; `/addons/` not disallowed | Re-fetched |
| Forever Beacon: no licence text in the `.toc` or `.lua`; author "Forever Codex"; header names the beta folder. Addon Maker: uses Claude, custom builds turned off, examples marked for 70338 | Re-fetched the files and page |
| GitHub account `wowforeverguides`: "WoW Forever Guides", created 2026-10-31, two unlicensed repos (`WoW-Forever`, `overlord-activity`) | GitHub API |
| Claude Code: `AGENTS.md` support needs v2.1.277+; `CLAUDE.md` takes precedence unless it imports `AGENTS.md`; `.agents/` is not read; path-scoped rules with `paths:`; skills at `.claude/skills/<name>/SKILL.md`, under 500 lines, `context: fork` plus `agent`, Agent Skills standard | `code.claude.com/docs/en/memory.md` and `skills.md`; `claude --version` is 2.1.322; no `CLAUDE.md` or `CLAUDE.local.md` above `VaultUI/` other than `~/.claude/CLAUDE.md` |
| DaylightUI is not the owner's code | Its `LICENSE` reserves all rights to Daylight; the local copy is the owner's fork |
| Icy Veins quotes EllesmereUI's creator saying all modules work on Forever | Re-fetched the article |

### Corrected

1. **Differences between the two system prompts:** two bullets plus the provenance paragraph differ, not three bullets. Both copies forbid the old `WOW_PROJECT_MAINLINE` plus `LE_EXPANSION_LEVEL_CURRENT` check; the AI Prompts copy only adds the named `WOW_PROJECT_CAMELOT` comparison.
2. **How stale the site is:** three builds behind (71309, 71346, 71427 since 71139), not one. It is still the same patch (1.60.1), so "one patch behind" in the summary handed to the coordinator is also wrong.
3. **Protected-function markers in Blizzard's docs:** 74 entries in 643 files at `28a0b34` (73 widget methods plus `C_TooltipComparison.CompareItem`), not "twice in 572 files". The conclusion stands: the docs cannot settle whether a `C_` function is protected.
4. **Author meta tag:** Harenil on most pages; the Beacon and Maker pages name Decarebia.
5. **When Claude Code reads `AGENTS.md`:** `CLAUDE.local.md`, `.claude/CLAUDE.md` and any `CLAUDE.md` in a parent directory also block it. A session started in the parent `Game Mods` folder picks up `VaultUI/AGENTS.md` only when it reads a file in `VaultUI/`.

Additions (not errors): the StatusBar `BarValue` secret aspect, the fact that every secret helper carries `AllowedWhenUntainted` and DaylightUI's tool misreports it, three other GitHub repos of the same name (none is the site's guide), and the second contact address in the terms' change log.

### Still unverified

- Whether secure snippets compile on live 71427. The source still calls `loadstring_untainted`, and DaylightUI ships snippet-based paging, but neither proves the engine supplies the function. Needs an in-game test.
- Whether `C_SuperTrack.SetSuperTrackedUserWaypoint` is protected. The docs are silent, and DaylightUI calling it is only weak evidence.
- Whether printing a secret value throws, and whether registering `COMBAT_LOG_EVENT_UNFILTERED` throws on Forever.
- Whether `issecretvalue` (and the other secret helpers) really accept secrets from addon code despite the doc flag. Wide use in shipped addons suggests they do.
- The `pcall` behaviour with blocked protected calls on Forever (general WoW knowledge, not tested here).
- Cloudflare's definition of `ai-input` (taken from the announcement; not re-fetched).
- Every link in "Links to other resources" except those named above was not re-opened.
