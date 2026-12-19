# Error catcher naming

Status: complete, 2026-12-17. Topic: a clever, available name for the error catcher (deliverable 3 in [`../plan/BRIEF.md`](../plan/BRIEF.md)). No decision is made here: the owner picks, and the pick becomes an ADR.

## Summary

- **Recommendation: Lightning Bug** (folder `!LightningBug`, `/lightningbug` and `/lbug`, SavedVariables `LightningBugDB`). It is a real name for a glowing insect that also says "bug", so it is clever and obvious at once, matches the glowing-bug icon exactly, and "lightning" suits the later performance features. Runner-up: **Glowbug**, shorter and more literal.
- **All of the top 5 (Lightning Bug, Glowbug, Firebug, BugVault, Firefly) look free** on CurseForge, Wago Addons and WoWInterface, with no WoW repository on GitHub, as of 2026-12-17. Confidence is medium-high, not certain: store searches are fuzzy and the niche is filling up fast. A name is only safe once its CurseForge and Wago projects exist.
- **The niche is crowded**: a CurseForge search for "bug" returns 105 WoW projects and "lua error" 42. "Bug" + container (BugSack, BugStash, **BugJar**, BugFolder) and "Error" + anything are saturated. **Bug Jar is taken, and Flypaper clashes** with a dormant WoW frame library on GitHub (last commit 2021) (corrected in verification). Nobody uses a glowing-insect name yet.
- **"Vault" is a weak search word in WoW**: it means the Great Vault to players (271 CurseForge results). That makes BugVault the safe family pick rather than the best one, and it is worth a decision on how the whole suite is listed.
- **The folder name needs a leading `!`** so the catcher loads before most other AddOns (not all: `!!TOGT` already uses `!!` to load earlier; corrected in verification); `## LoadFirst` is restricted to Blizzard. Renaming after release is expensive (new AddOn identity, SavedVariables not loaded), so choose before the first public release.

## What the name has to do

A WoW AddOn does not have one name, it has five, and each has its own rules. Think of an npm package: the package name, the product name on the website, the CLI `bin` name and the `localStorage` key are all different strings. WoW is the same.

| Name | Where it shows | Rules | Web analogy |
| --- | --- | --- | --- |
| **Folder name** (the AddOn's real name) | The folder in `Interface/AddOns/`; what `C_AddOns` functions, `## Dependencies` and `## OptionalDeps` refer to | Must match the `.toc` file name. A leading `!` makes it load before almost every other AddOn (see below). | npm package name |
| **Title** (`## Title` in the `.toc`) | The AddOn list in game; may carry colour codes (common practice: BigWigs on this Forever install does it; corrected in verification) | Free text. Can say "Firefly (VaultUI)" while the folder says `!Firefly`. | The product name on the landing page |
| **Slash command** (`SLASH_NAME1 = "/name"`) | What players type in chat | Must not collide with Blizzard's commands, emotes or other AddOns. Short is good; give a long and a short alias. | A CLI `bin` name |
| **SavedVariables** name (`## SavedVariables: NameDB`) | Never seen by players; the file `WTF/Account/<account>/SavedVariables/<folder>.lua` | A Lua **global** variable, so a valid identifier (letters, digits, `_`, no `!`), and unique across every AddOn the player has. Convention: `<Name>DB`. | A `localStorage` key, but it is a global like `window.foo` |
| **Store name and slug** | CurseForge, Wago, WoWInterface, GitHub | Slugs must be unique per site; display names can collide | Domain name |

Why the folder needs a `!`: the game loads Blizzard's AddOns first, then everyone else's in alphabetical order (verified: warcraft.wiki.gg "AddOn loading process"). The community reads that as alphabetical by folder name, so `!` (which sorts before digits and letters) loads first; that is why the catcher is called `!BugGrabber`, and why the owner's earlier catcher was `!BugVault` (community sources: the CurseForge page of `!!TOGT` says so in plain words, and that AddOn uses two `!` to load before `!BugGrabber` and capture Lua errors itself (corrected in verification: the folder is `!!TOGT`, not `!TOGT`); the exact sorting of `!` is not in Blizzard's docs, so treat it as "community-verified, not documented"). The TOC directive `## LoadFirst` exists but is **restricted** to Blizzard's own code, so a third-party AddOn cannot use it (verified: warcraft.wiki.gg "TOC format"). An error raised while an AddOn loads is only seen by a catcher that is already installed, so the folder name of the error catcher is not just cosmetic: it should start with `!`.

Criteria used to rank the names, as the brief asks:

1. **Clever:** a second meaning a player smiles at.
2. **Obvious:** a player reading it in a list of 300 AddOns guesses it is about Lua errors ("bugs").
3. **Fits the glowing-bug icon** the brief asks for.
4. **Fits the Vault family** (VaultUI, VaultComponentsLib).
5. **Searchable:** a player who types it on CurseForge or Google finds this AddOn, not 40 others.
6. **Short slash command** that nobody else uses.
7. **Room to grow:** the roadmap adds performance metrics and a Divide and Conquer mode, so a name that only means "bug bin" ages worse than one that means "a light in the dark".

## Terms from the brief

| Owner's term | Proper Lua/WoW term | Why |
| --- | --- | --- |
| "error catcher", "catches a Lua error" | **error handler** (the function set with `seterrorhandler`, verified: warcraft.wiki.gg "API seterrorhandler"); the community calls the AddOns "error catchers" or "bug grabbers" | Lua has no `try`/`catch` statement. Code protects itself with `pcall`/`xpcall` (protected call). An error nobody protected against goes to the global error handler, which the game calls with the error message. The browser equivalent is `window.onerror` / `addEventListener("error")`, not `try/catch`. |
| "a Lua error **thrown**" | an error **raised** (with `error()`) | "Throw" is JavaScript vocabulary; Lua texts usually say an error is raised or generated (from memory of the Lua 5.1 manual and *Programming in Lua*). Everyone will understand "throw", so this is a nuance, not a mistake. |
| "button on screen" | a `Button` **frame** (widget) parented to `UIParent` | WoW has no DOM; everything visible is a frame or a region (texture, font string) on a frame. |
| "window" | a **frame** (often called a panel or dialog) | WoW has no windows; a "window" is a `Frame` with a backdrop, a title and a close button. |
| "movable, lockable" | `SetMovable(true)`, `RegisterForDrag("LeftButton")`, `StartMoving`/`StopMovingOrSizing`, and a saved anchor | The CSS idea of dragging an absolutely positioned element; the position has to be saved yourself (or through Edit Mode). |
| "glowing" | an additive-blend texture (`SetBlendMode("ADD")`) plus an `AnimationGroup` | Like a CSS `@keyframes` animation on a `mix-blend-mode: screen` layer. |
| "Divide and Conquer mode" | an **AddOn bisect** (like `git bisect`): disable half the AddOns with `C_AddOns.DisableAddOn`, `ReloadUI()`, repeat | Support guides usually describe it as "disable half your AddOns, reload, repeat" (unverified / from memory). The name of the error catcher does not need to mention it, but should not rule it out. |
| "plugin" (for the error catcher) | a standalone **AddOn** | The error catcher must work without VaultUI and load before it, so it is its own AddOn, not a VaultUI plugin. "Plugin" in WoW is a suite's own word (ElvUI plugins, DaylightUI plugins), not a game concept. |
| "name" | five names (folder, Title, slash command, SavedVariables, store slug) | See the table above. |

## The existing field: error-catcher AddOns

The error-catcher niche is crowded, and many of the entries are labelled for WoW: Forever, so it is still filling up. A CurseForge search for "bug" returned 105 WoW projects and a search for "lua error" returned 42 (searched 2026-12-17, both via the public search pages, see Sources). The names below are **taken on CurseForge** for this exact purpose or something close to it, so they are out, and they also show which words are already worn thin.

| Name on CurseForge | Author | What it is | Why it matters for our name |
| --- | --- | --- | --- |
| BugGrabber (folder `!BugGrabber`) | Funkeh | The classic catcher, about 20 million downloads | Owns "Bug" + verb. The owner's "Bug Grabber" is this. |
| BugSack | Funkeh | The classic viewer for BugGrabber, about 19 million downloads | Owns "Bug" + container noun. Its icon is a sack. |
| Swatter (folder `!Swatter`) | ships with the Auctioneer suite | Older catcher and viewer, common in 2007 to 2012 bug reports | Owns the "swatter" pest-control idea. Community sources: WoWInterface forum threads list `!Swatter` among Auctioneer's AddOns and quote its reports; it has no standalone CurseForge page (the `swatter` slug is a 404). The Norganna authorship is from memory. |
| Bugger | Phanx | Viewer for BugGrabber's errors | Owns the cheeky "Bug-er" pun. |
| BugJar, listed as "BugJar \| Lua Error Browser" | Nargoyle | Sortable error browser | **Takes "Bug Jar"**, one of the brief's themes. |
| !BugTabs and !BugTabs Forever | luthteur | All-in-one catcher and viewer, about 53 thousand downloads | Biggest of the new wave. |
| Bugsy - A BugGrabber for WoW Forever | Spotnick | Catcher with history | Takes "Bugsy". |
| ForeverBugs, Forever Bugs, Forever Bug Tracker, Free Bugs | iThomthi, ExplicitBaka, sarifynna, DecardCain | Forever-specific catchers | "Forever" + "Bug" is used up. |
| BugStash | Lorade | IDE-style error debugger | Takes "Bug" + storage noun, very close to "BugVault". |
| BugLab, Slick Bug, Zbugs, Lazy Bugs, DeadBugs, WOWBUG, Amelie Bug Grabber | various | Catchers or debug tools | More "Bug" compounds. |
| Sentinel BugFolder, RL BugFolder, RL BugHistory | RLDevDE | Catchers | "BugFolder" taken. |
| Sentinel | Kkthnx | Error watcher with saved errors | Takes "Sentinel". |
| Sentry: Addon Lag & Error Finder | Royaleint | Lag and error finder | Takes "Sentry" (also a famous web error-tracking product). |
| Snag | Chris221221 | Catches errors and builds a report | Takes "Snag". |
| BambyTrace | xBambyQT | Error monitor with a "minimap light" | Closest to the "glowing light" idea; not a bug name. |
| ErrorCrate, Lumens ErrorGrabber, EzWoW - Error Catcher, Lua Error Catcher by 0xgle, NEXOS Error Collector, ErrorMonster Retail/Forever, MidnightGrabber, tekErr, BlameThrower, Error Source Finder | various | Catchers or viewers | "Error" + container or verb is used up; "Lumens" is a light word already taken as an author brand. |
| ErrorMonster (original) | Funkeh | Redirects UI error messages (red text), not Lua errors | "Error Monster" and gremlin/monster ideas are adjacent. |
| BlizzBugsSuck | shefkin | Fixes Blizzard UI bugs, not a catcher | Avoid "Blizz" + "Bugs". |
| IssueReporter+ | Spillmaker | Adds a `/bug` slash command | **`/bug` is already claimed** by at least one AddOn. |

What this tells us:

- **Plain "Bug" + noun or verb is saturated.** A new "BugSomething" will be one of a dozen near-identical names in search results, and players will assume it is a BugSack fork.
- **"Error" + noun is saturated too**, and "error" in WoW also means the red UI error text (the `UIErrorsFrame`, "Not enough rage"), which several AddOns above hide. A name with "Error" in it is ambiguous between Lua errors and red text.
- **No error catcher found so far uses a glowing-insect word** (Firefly, Lightning Bug, Glowworm, Lampyris) or "Amber". That gap is where the shortlist below looks.

## Candidate brainstorm

47 candidates, grouped by the themes in the brief. "Verdict" is a first-pass call before any availability check; the ones marked **shortlist** get checked in the next section. Facts about existing AddOns come from the searches in the previous section and the next one.

### Glowing bugs

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 1 | Firefly | The universal word for the glowing beetle; "a light that shows up in the dark" | **shortlist** |
| 2 | Lightning Bug | The American name for a firefly. Says "bug", and "lightning" is the flash when an error strikes (and speed, for the future performance metrics) | **shortlist** |
| 3 | Glowbug | Literally the icon: glow + bug | **shortlist** |
| 4 | Glowworm | Glowing larva | **shortlist** to check, but see risk: "worm" means malware in computing |
| 5 | Lampyris | Latin genus of the common European glowworm; has "lamp" in it | **shortlist** (nerdy, free) |
| 6 | Glowfly | WoW's own word: the Darkmoon Glowfly and Effervescent Glowfly companion pets | **shortlist** |
| 7 | Firebug | Fire + bug; also the name of Firefox's famous web debugger (2006 to 2017), the tool that taught a generation of web developers to debug | **shortlist** |
| 8 | Lanternfly | A real insect (the spotted lanternfly, an invasive pest) with "lantern" in its name | **shortlist** |
| 9 | Lumibug | Made-up lumi + bug | Cute, but reads like a kids' toy |
| 10 | Luciferin | The molecule that makes fireflies glow | Out: the "Lucifer" half reads as the devil |
| 11 | Photinus | A firefly genus | Out: obscure and hard to say |

### Light that attracts bugs

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 12 | Bug Light | Light that bugs gather at | Out: a "bug light" is the yellow bulb that attracts **fewer** insects, so the name means the opposite (community sources: University of Florida IFAS extension blog, 1000Bulbs blog) |
| 13 | Bug Zapper | The glowing blue trap | **shortlist** to check; but it promises to kill bugs, and a catcher only reports them |
| 14 | Porchlight | Everything gathers at the porch light | Pleasant; not obvious |
| 15 | Mothlight | Moths to a flame | The icon would be a moth, not a glowing bug |
| 16 | Lantern / Bug Lantern | A light that draws bugs | Out: "Lantern" is already a CurseForge brand (Sponsorn's "Lantern - QoL Core" family) |
| 17 | Beacon | A light that calls attention | Generic; not about bugs |

### Preservation

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 18 | Amber | Bugs preserved forever in amber = errors kept between sessions; amber glows; Pandaria's mantid preserve their champions in amber (lore, from memory) | Clever but not obvious; "Amber" is already an author brand on CurseForge (playinghooky's "Amber Bank", "Amber Count Tooltips") |
| 19 | Amberglow | Amber + glow; the WoW companion pet "Amberglow Stinger" uses the word | **shortlist** |
| 20 | AmberVault | Amber + Vault family | **shortlist** (with Amberglow) |
| 21 | Fossil | Dead bugs in stone | Out: "fossil" also means outdated software |

### Pests and exterminators

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 22 | Exterminator | Gets rid of bugs | Promises to fix bugs, which a catcher cannot do |
| 23 | Pest Control | Same | Generic phrase |
| 24 | Flypaper | Passive and sticky: catches everything that lands, which is exactly what an error handler does | **shortlist**; turned out to clash with a dormant WoW library (see below; corrected in verification) |
| 25 | Bugspray | Kills bugs | Same problem as Exterminator |
| 26 | Roach Motel | "Bugs check in, they don't check out" | Out: a pest-control brand name (Black Flag; from memory, not checked) |
| 27 | Swatter | Pest control | Out: taken (`!Swatter`) |

### Gremlins

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 28 | Gremlin | "Gremlins in the machine": the folk name for mystery faults | Fun, but the icon is a bug, not a gremlin; also the 1984 film |
| 29 | Gremlin Trap | Same, plus catching | Long; same icon mismatch |

### Nets and jars

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 30 | Bug Jar | A jar of caught bugs | Out: taken ("BugJar \| Lua Error Browser") |
| 31 | Specimen Jar | A jar of labelled bugs | Clever; long; not obvious |
| 32 | Terrarium | A home for live bugs | Pleasant; not obvious |
| 33 | Bug Net | The catching tool | "Net" also means networking |
| 34 | Glowjar / Firefly Jar | The childhood jar of fireflies: a container that lights up, which is a vault with a glow | **shortlist** (Glowjar); "jar" sits next to BugJar |

### Entomology

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 35 | Entomologist | Studies bugs | Long; hard to spell |
| 36 | Specimen | A collected bug | Clinical |
| 37 | Pinboard | Pinned specimens | "Pin" also means map pins in WoW |
| 38 | Bug Collector | Plain | Obvious but bland; next to "NEXOS Error Collector" |

### Debugging puns

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 39 | Bugbear | A persistent annoyance, and a goblin-like monster in folklore and D&D | **shortlist**; but see risk: a game studio has this name |
| 40 | Stacktrace / Traceback | What the window shows | Too technical; "BambyTrace" exists |
| 41 | Debuggle | Debug + giggle | Unclear |
| 42 | Squash | "Squash a bug" | Also a vegetable and a sport; vague |
| 43 | Buzz | Bugs buzz (the owner's earlier catcher played a buzz) | Generic |

### Vault family

| # | Name | The idea | Verdict |
| --- | --- | --- | --- |
| 44 | BugVault | The owner's DaylightUI-era working name | **shortlist** |
| 45 | VaultBugs | Reversed | Out: reads as "the bugs of VaultUI", as if the suite is buggy |
| 46 | Vaultlight | A light in the vault | Family fit; says nothing about bugs |
| 47 | GlowVault | Glow + Vault | Says nothing about bugs |

## Shortlist and availability checks

Checked on 2026-12-17. How each site was checked, and how far to trust it:

| Site | Method | Confidence |
| --- | --- | --- |
| CurseForge | The public search page `https://www.curseforge.com/wow/search?search=NAME`, read through a fetch tool, plus the project URL `https://www.curseforge.com/wow/addons/SLUG` (404 means the slug is free; `bugsack` returned 200 as a control) | Medium-high. The search is fuzzy (a search for "firefly" returns "Prefly"), and a free slug does not prove the name is free (BugJar's slug is `bugjar-lua-error-browser`). |
| Wago Addons | The site's own search, `https://addons.wago.io/?game_version=forever&search=NAME` and `game_version=retail`, in a real browser, plus `https://addons.wago.io/addons/SLUG` (control: `bugsack` returned 200) | High for "not on Wago today". Wago's catalogue is smaller than CurseForge's. |
| WoWInterface | `https://www.wowinterface.com/downloads/search.php?search=NAME` (title or author, substring match: a search for "bug" found "Humbug") | Medium-high |
| GitHub | REST search `search/repositories?q=NAME in:name language:Lua` and `NAME in:name,description wow` | High for repository names; says nothing about code inside other repositories |
| Not checked | wowace.com (CurseForge's sister site), Tukui/ElvUI's site, trademark registers (USPTO, EUIPO), domain names | A trademark search is worth doing before a public launch; none was done here. |

Availability can change any day: many of the catchers in the previous section are labelled for WoW: Forever, so the niche is still filling up. A name is only safe once the project exists on CurseForge and Wago.

| Name | CurseForge | Wago | WoWInterface | GitHub | Confusion risks | Verdict |
| --- | --- | --- | --- | --- | --- | --- |
| **Lightning Bug** | No project by that name: "lightning bug" 0 results; "lightningbug" 5 fuzzy hits (Lightning Shield trackers and the like); slugs `lightning-bug`, `lightningbug` free | None (Forever and Retail); slugs free | None ("lightning" finds LightningTip, PinkLightning, TCL) | 0 Lua or WoW repositories; about 50 unrelated "lightning-bug" repositories | Shaman "Lightning" AddOns in fuzzy search; US-English word | **Available** |
| **Glowbug** | No project by that name (1 fuzzy hit: WOWBUG); slug free | None; slug free | None (the "bug" search, which matches substrings, lists no Glowbug) | 0 WoW repositories; 19 unrelated (a finance app, a game) and one Morrowind mod "OAAB-Glowbugs" | "Glow" AddOns usually mean action-button proc glow (GlowFoSho, oGlow, Glowing Bars); a Firefox add-on is also called Glowbug (its page would not load) | **Available** |
| **Firebug** | No project by that name (1 unrelated fuzzy hit); slug free | None; slug free | None (not in the "bug" substring search) | 0 Lua repositories | The retired Firefox debugger of the same name dominates web search; "firebug" is also slang for an arsonist | **Available** |
| **Firefly** | No project by that name ("firefly" fuzzy hit: Prefly; "fireflies" 0); slug free | None; slug free | None | 19 Lua repositories named firefly, none a WoW error catcher; one Forever AddOn (HerbAssist) has a feature called "Fireflies" | Web search is flooded (Adobe Firefly, the TV series, Firefly III); the WoW battle pet "Firefly" | **Available**, poor web searchability |
| **BugVault** | "bug vault" 0 results; slug `bugvault` free | None; slugs `bugvault`, `bug-vault` free | None (not in the "bug" substring search) | 27 unrelated repositories named BugVault (bug trackers, a Claude Code extension); the owner's own public `V2-VanishsVault/DaylightVault` repository has `plugins/!BugVault` | "Vault" means the Great Vault to WoW players: a CurseForge search for "vault" returns 271 projects; about half of the first 20 are Great Vault tools and most of the rest use "Vault" as a storage word (AltVault, ProfessionsVault, LoreVault) (corrected in verification). Forever's UI source ships `Blizzard_WeeklyRewards`, the Great Vault UI (its code uses the `GREAT_VAULT_*` strings; checked in verification). "Bug" + container is the most crowded pattern (BugSack, BugStash, BugJar, BugFolder, ErrorCrate). | **Available**, crowded pattern |
| **Amberglow / AmberVault** | "amberglow" 0 results; "amber" 180 fuzzy results including playinghooky's "Amber Bank" and "Amber Count Tooltips"; slug `amber` free | "amber", "amberlight" none; slug `amberglow` free | "amber": AmberAlert (Vrul), others | AmberGlow: a few unrelated colour-scheme repositories; AmberVault: 0 | playinghooky's Amber series; "Amber Alert" (the US child-abduction alert) is a pun to stay away from | **Available**, not obvious |
| **Glowfly** | No project by that name (fuzzy hits: GlowFoSho, BuffGlow); slug free | None; slug free | None | 0 | Reads like a pet-collection AddOn (two WoW companion pets are "Glowflies") | **Available** |
| **Lanternfly** | No project by that name (9 "Lantern" hits: Sponsorn's Lantern family, Path Lantern, LootLantern); slug free | None; slug free | None ("lantern" 0 results) | 0 | Sponsorn's "Lantern" brand | **Available**, brand clash |
| **Glowworm** | No project by that name; slug free | None; slug free | None | 0 | "Worm" is malware vocabulary: a bad word for an AddOn that hooks the game's error handler | **Available**, bad connotation |
| **Lampyris** | 0 results; slug free | None; slug free | None | 0 | None, because nobody knows the word | **Available**, not obvious |
| **Bugbear** | No project by that name; slug free | None; slug free | None (not in the "bug" substring search) | 0 Lua repositories | Bugbear Entertainment, the THQ Nordic studio behind FlatOut and Wreckfest: a game-industry name | **Available**, name clash in games |
| **Bug Zapper** | 0 results; slugs free | None; slugs free | None (not in the "bug" substring search) | 1 unrelated Garry's Mod script | Promises to kill bugs | **Available**, wrong promise |
| **Flypaper** | No project by that name | None; slug free | None | **Used in the WoW world, but dormant: `Tuller/FlyPaper` (`LibFlyPaper-1.0`, last commit 2018-12-01) and `Tuller/FlyPaper-2.0` (last commit 2021-02-20), Lua libraries for sticking frames together, by Tuller, the author of Dominos** (corrected in verification: the earlier "updated 2026-11-29" is not a code change; neither repository has a commit after 2021) | Library name clash | **Out** (a weak clash, but Flypaper is not in the top 5 anyway) |
| **Glowjar** | 0 results; slug free | None; slug free | None (not in the "glow" search) | 0 | Next to BugJar | **Available**, near a competitor |

Slash commands: none of `/lightningbug`, `/lbug`, `/glowbug`, `/gbug`, `/firebug`, `/fbug`, `/firefly`, `/ffly`, `/bugvault`, `/bvault`, `/amberglow`, `/glowfly` is a Blizzard command or emote according to warcraft.wiki.gg's "Macro commands" list (community source; Forever's `GlobalStrings.lua`, where Blizzard's command strings live, is not in the Forever UI source mirror, so this was not checked against the Forever client itself). `/bug` is out: at least one AddOn (IssueReporter+) already registers it. Collisions with other AddOns' slash commands can only be found by trying them in game with popular AddOns loaded.

## Top 5, ranked

Scores are 1 (poor) to 5 (strong) on the criteria from "What the name has to do". They are judgement calls, written down so the owner can disagree with a specific number rather than with a vague feeling. "Obvious" counts most: a player who does not know what the AddOn does will never install it.

| Name | Clever | Obvious | Icon | Vault family | Searchable | Slash | Room to grow |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1. Lightning Bug | 5 | 4 | 5 | 2 | 4 | 3 | 5 |
| 2. Glowbug | 3 | 4 | 5 | 2 | 5 | 5 | 3 |
| 3. Firebug | 4 | 4 | 3 | 2 | 3 | 4 | 3 |
| 4. BugVault | 2 | 5 | 2 | 5 | 2 | 4 | 2 |
| 5. Firefly | 3 | 2 | 5 | 2 | 2 | 4 | 4 |
| Honourable: Glowfly | 3 | 2 | 5 | 2 | 4 | 4 | 3 |
| Honourable: Amberglow / AmberVault | 4 | 1 | 4 | 2 (4 for AmberVault) | 4 | 4 | 3 |

### 1. Lightning Bug (recommended)

- **Why:** it is the only candidate that is a real, everyday name for a glowing insect **and** contains the word "bug", so it is clever and obvious at once. "Lightning" carries two more meanings: the flash on screen when an error strikes (the glowing button), and speed, which suits the planned performance metrics. The glowing-bug icon is literally a lightning bug.
- **Availability:** no project of that name on CurseForge, Wago or WoWInterface; no WoW repository on GitHub; slugs free on CurseForge and Wago (see the table above).
- **Weak spots:** two words and 12 letters, so the main slash command is long (give a short alias). "Lightning bug" is the American word; British and Australian players say firefly, but the phrase is widely understood (unverified / from general knowledge). CurseForge's fuzzy search will show Shaman "Lightning Shield" AddOns next to it, which is harmless.
- **Suggested names:**
  - Folder: `!LightningBug`
  - Title: `Lightning Bug`
  - Store name: `Lightning Bug | Lua Error Catcher` (CurseForge search matches project names, and the "lua error" search lists names containing "Lua Error" first, as BugJar and !BugTabs do)
  - Slash commands: `/lightningbug` and `/lbug`, under the `SlashCmdList` key `LIGHTNINGBUG`
  - SavedVariables: `LightningBugDB`
  - Store slugs: `lightning-bug`

### 2. Glowbug

- **Why:** the shortest, most literal match for the brief: a glowing bug. Unique on every site checked, so search is excellent. Best slash command of the five.
- **Weak spots:** less clever than Lightning Bug (it describes the icon rather than making a pun). In WoW AddOn names, "Glow" usually means the action-button proc glow (GlowFoSho, oGlow, Glowing Bars), though the "bug" half removes the doubt.
- **Suggested names:** folder `!Glowbug`; Title `Glowbug`; slash `/glowbug` and `/gbug` (key `GLOWBUG`); SavedVariables `GlowbugDB`; slug `glowbug`.

### 3. Firebug

- **Why:** a quiet homage from a web developer: Firebug (2006 to 2017) was the Firefox extension that taught a generation of web developers to debug, and Firefox's built-in DevTools absorbed it (verified: Wikipedia, "Firebug (software)"). For players it still reads as "fire + bug": a bug that burns bright.
- **Weak spots:** real firebugs are red bugs that do not glow (from general knowledge), so the icon fits less well. Web search for "Firebug" returns the old Firefox tool for years to come. "Firebug" is also slang for an arsonist. Borrowing a famous developer-tool name invites comparison; whether the name is a trademark was not checked (it was an open-source project under the New BSD licence, per Wikipedia).
- **Suggested names:** folder `!Firebug`; Title `Firebug`; slash `/firebug` and `/fbug` (key `FIREBUG`); SavedVariables `FirebugDB`; slug `firebug`.

### 4. BugVault (the safe family pick)

- **Why:** the only shortlisted name that carries the family word, it says exactly what it is, and it is the owner's own earlier working name.
- **Weak spots:** not clever, which the brief asked for. It joins the most crowded naming pattern in the niche (BugSack, BugStash, BugJar, BugFolder, ErrorCrate), so players will file it as "another BugSack clone". "Vault" means the Great Vault to WoW players. And the owner's DaylightUI-era plugin already uses **the same folder `!BugVault` and the same SavedVariables `BugVaultDB`** (verified in the v1.0.0 copy's `.toc` on `/Volumes/FTL`; the v0.1.0 copy in the DaylightVault repository has no SavedVariables or slash commands yet; corrected in verification). The owner's Forever client already holds such data: `WTF/Account/<account>/SavedVariables/!BugVault.lua.bak` sets `BugVaultDB` with a `version = 1` field (checked in verification). If both ever meet on one machine, the new folder replaces the old one and the new code loads the old data. That is fine only if the new code expects it (a `version` field and a migration). Otherwise pick a fresh SavedVariables name.
- **Suggested names:** folder `!BugVault`; Title `Bug Vault`; slash `/bugvault` and `/bvault` (key `BUGVAULT`, the same as the prior art); SavedVariables `BugVaultDB` only with a migration, otherwise `BugVault2DB`; slug `bugvault`.

### 5. Firefly

- **Why:** the most universal word for a glowing insect, a perfect match for the icon, and free on CurseForge, Wago and WoWInterface. "A light in the dark" also leaves room for the later features.
- **Weak spots:** nothing in the word says "bug" or "error", so players must read the description. Web search is hopeless (Adobe Firefly, the TV series, Firefly III and many more; "Adobe Firefly" being a registered trademark is from memory). A Forever AddOn (HerbAssist) already uses "Fireflies" as a feature name, and "Firefly" is a WoW battle pet.
- **Suggested names:** folder `!Firefly`; Title `Firefly`; slash `/firefly` and `/ffly` (key `FIREFLY`); SavedVariables `FireflyDB`; slug `firefly`.

### Honourable mentions

- **Glowfly:** WoW's own word (Darkmoon Glowfly, Effervescent Glowfly). Free everywhere, but reads like a pet-collection AddOn.
- **Amberglow / AmberVault:** the cleverest idea in the list: errors preserved like insects in amber, kept between sessions, warm and glowing, with a nod to Pandaria's amber. It fails the "obvious" test, so it may work better as the **name of a feature** inside the catcher (for example the saved error history) than as the AddOn's name.
- **Lampyris:** free everywhere and nobody will ever collide with it, which makes it a decent internal codename if the public name is still undecided.

### Wiring the names together

A tiny sketch (written for this note, not copied from anywhere) of where each of the five names lives, using the recommended pick:

```text
Interface/AddOns/!LightningBug/!LightningBug.toc

## Interface: 16001
## Title: Lightning Bug
## Notes: Catches Lua errors from every AddOn. Part of the VaultUI family.
## Category: Development Tools
## SavedVariables: LightningBugDB
```

```lua
-- Slash commands are globals: the key LIGHTNINGBUG must be unique across all AddOns.
SLASH_LIGHTNINGBUG1 = "/lightningbug"
SLASH_LIGHTNINGBUG2 = "/lbug"
SlashCmdList.LIGHTNINGBUG = function(msg)
  -- open the error window, or handle "lock", "reset", ...
end
```

How the family shows without "Vault" in the name: the Title can carry a tag (`Lightning Bug |cff888888(VaultUI)|r`, using WoW's inline colour codes, which work like a `<span style="color:...">`; colour codes in Titles are common practice: BigWigs' Titles on this Forever install use them; corrected in verification), the Notes line says "Part of the VaultUI family", and the icon and window use VaultUI's look. `## Category: Development Tools` is one of Blizzard's standard AddOn-list categories (verified: warcraft.wiki.gg "Addon Categories"; the owner's earlier `.toc` already used `## Category` on Forever); a custom category such as "VaultUI" is possible but the wiki "strongly" recommends the standard names (verified: warcraft.wiki.gg "TOC format"); custom categories are common on Forever all the same (AddOns installed on this client use "Polestar", "DaylightUI" and "DaylightUI Plugins"; checked in verification). Do not use `## Group: VaultUI`: a group must name the main AddOn, and the catcher has to work when VaultUI is not installed (what the AddOn list does with a group whose main AddOn is missing is untested).

## Risks and things to avoid

| Risk | Verdict | Why |
| --- | --- | --- |
| Renaming after release | **Risky, avoid** | The folder name is the AddOn's identity. A renamed folder is a new AddOn to the game: players must enable it again, other AddOns' `## OptionalDeps` stop matching, and the SavedVariables file (`WTF/Account/<account>/SavedVariables/<folder>.lua`, verified: warcraft.wiki.gg "TOC format") is not loaded, so settings and saved errors are lost unless the new version migrates them. A migration is harder than it sounds: the game reads only the file named after a folder it loads, so reading the old data needs a small AddOn under the old folder name to be loaded at least once (inference from how SavedVariables files are keyed, not tested; added in verification). Choose once, before the first public release. |
| A `!` folder name | **Doable, needed** | Without it the catcher loads in the middle of the alphabet and misses errors raised by AddOns that load before it. With it, the AddOn sits among the other `!` AddOns in alphabetical order (`!BugGrabber`, `!BugTabs`, `!Swatter`...). Who loads first among those, and who ends up owning the one global error handler, is a design question for the catcher research, not something the name can solve. Tricks like `!!LightningBug` to jump the queue work by the same sorting rule (community knowledge, not documented) but start an arms race, and the race has already started: `!!TOGT` on CurseForge uses `!!` to load before `!BugGrabber` and captures Lua errors (checked in verification). So a single `!` will not make the catcher the very first AddOn. |
| "Vault" in WoW | **Risky for searchability** | To WoW players "Vault" means the Great Vault weekly reward; CurseForge returns 271 projects for "vault"; about half of the first 20 are Great Vault tools and most of the others use "Vault" as a storage word (AltVault, ProfessionsVault, LoreVault), so the word is crowded both ways (corrected in verification). This touches the whole suite, not only the catcher: "VaultUI" as one word did not show up in the first 20 of CurseForge's 129 fuzzy results for "vaultui" (low confidence), but players typing "vault ui" will see Great Vault AddOns. Worth a separate decision record. |
| "Bug" + container noun | **Bad idea** | BugSack, BugStash, BugJar, BugFolder, ErrorCrate: the most crowded pattern in the niche. BugVault joins it. |
| "Error" in the name | **Bad idea** | Ambiguous: in WoW "errors" also means the red UI error text ("Not enough mana") that ErrorMonster, Error Filter and many others hide. |
| Names that promise a fix (Exterminator, Bug Zapper, Bugspray) | **Bad idea** | The catcher reports errors; it cannot fix another author's code. Players who expect fewer errors will leave bad reviews. |
| Trademark-adjacent names (Firebug, Firefly, Bugbear, Roach Motel, Gremlins, Amber Alert) | **Risky, small** | A free AddOn is a small target, but a forced rename is expensive (see the first row). None of these was checked in a trademark register. Roach Motel and Amber Alert are the clearest no's. |
| `/bug` or another very short slash command | **Risky** | `/bug` is already registered by at least one AddOn (IssueReporter+). Two-letter commands collide easily, and when two AddOns register the same command the game silently uses one of them (corrected in verification: this is in Forever's `Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua`, not only `SlashCommandsRegistry.lua`. `ImportListToHash` copies every `SLASH_<KEY><n>` string into `hash_SlashCmdList` with a plain assignment, so the AddOn imported last wins and nothing warns; two AddOns that use the same `SlashCmdList` key overwrite each other outright). Keep a long, unique primary command and a 4 to 5 letter alias. |
| SavedVariables name collisions | **Avoid** | SavedVariables are plain Lua globals (like `window.*` in a browser): two AddOns with the same name overwrite each other's data. Use one global, `<Name>DB`, and keep everything else in the AddOn's private namespace table (the `...` vararg every AddOn file receives). Reusing `BugVaultDB` collides with the owner's own prior art (see BugVault above). warcraft.wiki.gg also lists a newer `## PrivateSavedVariables` directive (added in Midnight 12.2.0, PTR) that loads the data into the AddOn's namespace instead of a global. Forever almost certainly does not support it (corrected in verification): the string `PrivateSavedVariables` does not appear in the Forever 1.60.1 client binary, while `SavedVariablesPerCharacter`, `SavedVariablesMachine`, `LoadSavedVariablesFirst` and `LoadFirst` do. Plan for a global `<Name>DB`. |
| Localisation | **Fine** | The folder name stays English. The display name can be translated per client language with localised Title lines (`## Title-deDE:` and so on; documented on warcraft.wiki.gg "TOC format", which says the plain `## Title` must come first, and BigWigs on this Forever install ships such lines; whether the Forever AddOn list shows them was not tested in game; corrected in verification). A pun rarely survives translation, so a localised Title should translate the meaning ("Glühwürmchen" in German, for example), not the joke. |

## Open questions

1. **Which name?** The research recommends **Lightning Bug**, with **Glowbug** as the shorter, more literal alternative. The owner decides; record the choice as an ADR in `docs/decisions/`.
2. **Family by name or by tag line?** Should the catcher carry "Vault" in its name (only BugVault does), or be its own brand that says "Part of the VaultUI family" in its Title tag, Notes and look?
3. **AddOn-list category:** the standard `Development Tools`, or a custom `VaultUI` category shared by all three AddOns (as the owner's DaylightUI-era `.toc` did with "DaylightUI Plugins")?
4. **Continuity with `!BugVault`:** should the new catcher read the old plugin's `BugVaultDB` data (migration), or start fresh under a new SavedVariables name?
5. **Reserve the name now?** Creating the CurseForge and Wago projects early is the only way to hold a name in a niche that is filling up fast. Creating accounts and projects is for the owner to do.
6. **Trademark search before launch?** None was done; worth a short look at USPTO and EUIPO for the chosen name.
7. **The "Vault" word for the whole suite:** given that "Vault" means the Great Vault to players, does the owner want a decision record on how VaultUI is listed (for example "VaultUI | UI Suite") so store searches find it?
8. **The icon** should follow the name: a lightning bug or glowbug with a glowing tail, or a bug in a glowing amber drop if an amber name wins.

## Sources

Prior art and project files (read on this machine):

- `/Users/vanish/Developer/Game Mods/VaultUI/docs/plan/BRIEF.md`: the owner's goals.
- `/Users/vanish/Developer/Game Mods/DaylightVault/plugins/!BugVault/` and `/Volumes/FTL/Claude/DreamArrowsClassic/sweet-zhukovsky-e1d6b7/app/!BugVault/`: the owner's earlier catcher (`!BugVault.toc`: folder `!BugVault`, `## Category: DaylightUI Plugins`, `## Group: !BugVault`; the v1.0.0 copy on `/Volumes/FTL` also has `## SavedVariables: BugVaultDB` and `Plugin.lua` with `/bugvault`, `/bvault` under the key `BUGVAULT`, while the v0.1.0 repository copy has neither (corrected in verification); README: why the folder starts with `!`).
- `/Users/vanish/Developer/Game Mods/DaylightVault/docs/plans/BugVault.md`: the earlier plan.
- Forever UI source tree (Gethe/wow-ui-source, branch `forever`), listed through `https://api.github.com/repos/Gethe/wow-ui-source/git/trees/forever?recursive=1`: `Blizzard_WeeklyRewards` present; `GlobalStrings.lua` not in the mirror. `Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommandsRegistry.lua` read to confirm how `SLASH_<KEY><n>` globals and `SlashCmdList` work; the duplicate handling is in `Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua` (`ImportListToHash`) and `ChatFrameEditBox.lua` (corrected in verification).
- `luajit tools/api.lua` in the DaylightUI checkout: no documented API named Firefly, Glowbug, Lightning, Amber, Lantern or Vault.

Official and community documentation:

- warcraft.wiki.gg, "TOC format": <https://warcraft.wiki.gg/wiki/TOC_format> (LoadFirst is restricted; Category; Group; SavedVariables file path).
- warcraft.wiki.gg, "AddOn loading process": <https://warcraft.wiki.gg/wiki/AddOn_loading_process> (Blizzard AddOns first, then the rest in alphabetical order).
- warcraft.wiki.gg, "Addon Categories": <https://warcraft.wiki.gg/wiki/Addon_Categories>.
- warcraft.wiki.gg, "API seterrorhandler": <https://warcraft.wiki.gg/wiki/API_seterrorhandler>.
- warcraft.wiki.gg, "Macro commands": <https://warcraft.wiki.gg/wiki/Macro_commands> (slash command and emote collisions).
- warcraft.wiki.gg, "Fireflies": <https://warcraft.wiki.gg/wiki/Fireflies> (Darkmoon Glowfly, Effervescent Glowfly, Amberglow Stinger).
- `!!TOGT` on CurseForge (corrected in verification: the folder has two `!`), a community statement that AddOns load alphabetically and that its `!!` prefix loads it before every other AddOn, BugGrabber included: <https://www.curseforge.com/wow/addons/togt>.
- Wikipedia, "Firebug (software)": <https://en.wikipedia.org/wiki/Firebug_(software)>.
- Wikipedia, "Bugbear Entertainment": <https://en.wikipedia.org/wiki/Bugbear_Entertainment>.
- Bug lights attract fewer insects: <https://blogs.ifas.ufl.edu/sarasotaco/2023/08/17/shining-a-spotlight-on-exterior-lighting/>, <https://blog.1000bulbs.com/do-yellow-bug-light-bulbs-work>.
- Swatter in old bug reports: WoWInterface forum threads such as <https://wowinterface.com/forums/showthread.php?p=270610> and <https://wowinterface.com/forums/showthread.php?p=177890>.

Availability searches (all on 2026-12-17):

- CurseForge search pages: `https://www.curseforge.com/wow/search?search=` with `bug` (pages 1 to 6), `error`, `lua%20error` (pages 1 to 3), `bug%20catcher`, `firefly`, `fireflies`, `lightning%20bug`, `lightningbug`, `glowbug`, `firebug`, `amber`, `amberglow`, `lanternfly`, `glowworm`, `glowfly`, `lampyris`, `flypaper`, `bug%20zapper`, `glowjar`, `bug%20vault`, `bugbear`, `vault`, `vaultui`.
- CurseForge project URLs (404 = slug free): `https://www.curseforge.com/wow/addons/` + `firefly`, `glowbug`, `lightning-bug`, `lightningbug`, `firebug`, `amber`, `bugvault`, `glowworm`, `lanternfly`, `glowfly`, `lampyris`, `bugbear`, `swatter`, `bugcatcher`; control `bugsack` (200).
- Wago Addons: `https://addons.wago.io/?game_version=forever&search=` and `game_version=retail` for the shortlist; `https://addons.wago.io/addons/<slug>` for the shortlist slugs; control `bugsack` (200).
- WoWInterface: `https://www.wowinterface.com/downloads/search.php?search=` with `bug`, `swatter`, `firefly`, `glow`, `glowworm`, `glowfly`, `amber`, `lantern`, `lampyris`, `flypaper`, `lightning`.
- GitHub REST search: `https://api.github.com/search/repositories?q=` with each shortlisted name plus `in:name language:Lua` and `in:name,description wow`, and plain `in:name` for Lightning Bug, Glowbug, Amberglow and BugVault. Notable hits: <https://github.com/Tuller/FlyPaper>, <https://github.com/Tuller/FlyPaper-2.0>, <https://github.com/mio-s-archive/HerbAssist>, <https://github.com/V2-VanishsVault/DaylightVault>.

## Verification

Adversarial fact-check on 2026-12-17 of the claims that the naming decision rests on. Changes in the text above are marked "(corrected in verification)" or "(checked in verification)".

### What was checked, and how

| Claim | How it was checked | Result |
| --- | --- | --- |
| Forever's TOC Interface number is 16001 | Both `!BugVault.toc` copies; GTFO on the Forever install ships a `16001` TOC | Confirmed |
| SavedVariables file is keyed by folder name, `!` included | Listed `WTF/Account/<account>/SavedVariables/` on the Forever install: `!BugGrabber.lua`, `!BugVault.lua.bak` | Confirmed on the real client (the wiki writes the path without the `Account` folder) |
| Prior art uses folder `!BugVault`, `BugVaultDB`, `/bugvault`, `/bvault`, key `BUGVAULT` | Read both copies of the `.toc` and grepped `Plugin.lua` and `Core.lua` | Confirmed for the v1.0.0 copy on `/Volumes/FTL` only; the v0.1.0 DaylightVault repository copy has no SavedVariables or slash command. Corrected |
| `## LoadFirst` is restricted to Blizzard | warcraft.wiki.gg "TOC format" (listed under "Restricted"); the string is in the Forever client binary | Confirmed |
| Blizzard AddOns load first, then the rest alphabetically | warcraft.wiki.gg "AddOn loading process" | Confirmed; the wiki does not say folder name vs Title, or how `!` sorts |
| The `!` community source is `!TOGT` | CurseForge project page | Wrong name: it is `!!TOGT`, which uses `!!` to load before `!BugGrabber` and captures Lua errors. Corrected, and the `!` risk row updated |
| `Development Tools` is a standard category; custom names discouraged | warcraft.wiki.gg "Addon Categories" (27 names) and "TOC format" ("strongly recommended") | Confirmed; custom categories are still common on this Forever install |
| `## Group` must name the main AddOn | warcraft.wiki.gg "TOC format" | Confirmed |
| `## PrivateSavedVariables` might work on Forever | warcraft.wiki.gg "TOC format" (Patch 12.2.0, PTR); byte search of the Forever 1.60.1 client binary | Not present in the Forever binary, while other directive names are. Corrected to "almost certainly unsupported" |
| Colour codes in Title; `## Title-deDE:` | warcraft.wiki.gg "TOC format"; TOC files installed on this Forever client (BigWigs) | Confirmed as documented and common practice. Not tested in game |
| `Blizzard_WeeklyRewards` is in the Forever source and is the Great Vault | Blobless clone of Gethe/wow-ui-source, branch `forever` (build 1.60.1.71427); its Lua uses `GREAT_VAULT_*` strings | Confirmed |
| `GlobalStrings.lua` is not in the mirror | Same tree listing (4,506 files) | Confirmed |
| Duplicate slash commands collide silently | Read `SlashCommandsRegistry.lua`, `ChatFrameUtil.lua` (`ImportListToHash`) and `ChatFrameEditBox.lua` on the `forever` branch | Confirmed, but the mechanism is in `ChatFrameUtil.lua` and is code, not inference. Corrected |
| `seterrorhandler`, `C_AddOns.DisableAddOn`, `SetBlendMode` exist on Forever | `luajit tools/api.lua` (DisableAddOn, SetBlendMode found); `seterrorhandler` is not in the API docs but `Blizzard_ScriptErrors.lua` calls it on the `forever` branch | Confirmed |
| Flypaper is "taken", repo "updated 2026-11-29" | Blobless clones of `Tuller/FlyPaper` and `Tuller/FlyPaper-2.0` | Wrong date: last commits are 2018-12-01 and 2021-02-20 (the date was probably GitHub's metadata timestamp). Dominos' current `.pkgmeta` no longer pulls FlyPaper. Downgraded to "dormant library clash"; still Out |
| `V2-VanishsVault/DaylightVault` is public and has `plugins/!BugVault` | `git ls-remote` without credentials; tree listing | Confirmed |
| HerbAssist has a "Fireflies" feature | Repository tree and GALLERY.md | Confirmed |
| BugJar \| Lua Error Browser is by Nargoyle and supports Forever | CurseForge project page | Confirmed |
| IssueReporter+ adds `/bug` | CurseForge search result summary (Spillmaker, Forever 1.60.1) | Confirmed by its summary; its code was not read |
| "lua error" gives 42 results; "vault" gives 271 | CurseForge search pages | Both counts confirmed. "Mostly Great Vault trackers" was too strong (about 11 of the first 20). Corrected |
| Lightning Bug, Glowbug and BugVault are free on CurseForge | Search "lightning bug" (0), "lightningbug" (5 unrelated), "glowbug" (1, WOWBUG), "bugvault" (0); slug `lightning-bug` returned 404 | Confirmed |
| Lightning Bug, Glowbug and BugVault slugs are free on Wago | HTTP status of `addons.wago.io/addons/<slug>`: `lightning-bug`, `lightningbug`, `glowbug`, `bugvault` 404; control `bugsack` 200 | Confirmed |
| No Lua repository named Lightning Bug or Glowbug on GitHub | GitHub search API | Confirmed (Glowbug: only the Morrowind mod) |
| BugGrabber about 20 million and BugSack about 19 million downloads, by Funkeh | CurseForge project pages (20.58 M and 19.49 M) | Confirmed |
| Other taken names: BugStash (Lorade), Sentinel (Kkthnx), Sentinel BugFolder and RL BugFolder (RLDevDE), Bugsy (Spotnick), Bugger (Phanx), ErrorMonster (Funkeh) | CurseForge searches | Confirmed |
| Firebug: 2006 to 2017, New BSD licence, replaced by Firefox DevTools | Wikipedia | Confirmed (final release February 2017) |
| Bugbear Entertainment: THQ Nordic, FlatOut, Wreckfest | Wikipedia | Confirmed |
| Darkmoon Glowfly, Effervescent Glowfly, Amberglow Stinger are WoW pets | warcraft.wiki.gg "Fireflies" | Confirmed |

### Verdicts in the summary that do not match this document

- "Rename the AddOn after release" was summarised as **not doable**. The document itself rates it **risky, avoid**, and that is the right call: a rename is possible, but a migration needs a stub AddOn under the old folder name.
- "Use a very short slash command such as `/bug`" was summarised as **not doable**. **Risky** is more accurate (the document's own table says so): `/bug` can be registered, but it then collides silently with IssueReporter+, and whichever is imported last wins.
- "Make the catcher load before other AddOns through its name" stays **partly**, now on firmer ground: `!!TOGT` already loads ahead of every single-`!` AddOn.

### Still unverified

- WoWInterface availability: its search page returned no readable result list to a script, so those cells are the original author's.
- Whether the game sorts AddOns by folder name, and how it sorts `!`, on Forever itself; no in-game test was run.
- Blizzard slash commands defined in Forever's client-side `GlobalStrings.lua` (not in the mirror); only warcraft.wiki.gg's list and the Lua in the mirror were checked. Forever's own PTR Issue Reporter uses `/ptr` and `/ptrfeedback`, which clash with nothing here.
- Whether IssueReporter+'s code really registers `/bug` (only its summary was read).
- Trademarks (Firebug, Firefly, Roach Motel, Bugbear) and the claims about everyday English usage ("lightning bug" being American, "bug light", "fossil", "worm").
- Smaller entries in the "existing field" table that were not re-searched: !BugTabs download count, Snag, BambyTrace, Lantern, the Amber series, Swatter's slug.
