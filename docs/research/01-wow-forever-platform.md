# WoW: Forever as an addon platform

Research note 01 for VaultUI. Written 2026-12-17 against the installed client `1.60.1.71427` and the `forever` branch of Gethe/wow-ui-source at the same build. Status: complete (first pass).

How to read the evidence tags:

- **verified (client)**: checked on this machine in the installed Forever client folder (`/Volumes/FTL/Gaming/World of Warcraft/_forever_`), its addons or its logs.
- **verified (Blizzard source)**: checked in Blizzard's own UI code or generated API documentation for Forever (Gethe/wow-ui-source, branch `forever`, `version.txt` = `1.60.1.71427`, downloaded 2026-12-17).
- **official**: Blizzard's own public statement, with URL.
- **community**: a third-party site or addon, with URL or path.
- **unverified**: from memory or inference; treat as a hypothesis to test in game.

## Summary

- **Forever is Classic content on the modern client.** Blizzard launched it on 2026-11-04. Technically it is the retail engine and addon API (a snapshot of roughly retail 12.1.5): product `wowf`, version `1.60.1` (build 71427 installed), **Interface `16001`** (verified), game type `camelot` (alias `forever`), `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT == 18`. Write retail-style addons, not Classic ones.
- **The Lua sandbox is WoW's Lua 5.1:** no `os`, `io` or `require`, a restricted `debug` library; `loadstring` and `setfenv` exist; WoW adds `strsplit`, `wipe`, `tinsert` and friends plus new native `table`, `string` and `math` helpers and `C_EncodingUtil` (JSON, Base64, compression).
- **Midnight's secret values are live on Forever** (seen in the owner's own `taint.log`). `UnitHealth` and other health/heal values are secret even out of combat, and so is `UnitPower` for any power type the server has not flagged never-secret (added in verification); auras and cooldowns are secret in any combat, encounter or PvP match; other units' casts and identities are secret under restrictions; the combat log is closed to addons entirely; addon chat is locked inside instances. Styling and layout stay allowed, and Blizzard ships tools (curves, duration objects, formatters, the heal-prediction calculator) to *display* secrets without reading them.
- **Taint and combat lockdown, the pre-Midnight rules, matter more to a UI suite than secrets do:** protected frames cannot be moved, shown, hidden or resized from addon code in combat; Blizzard code must be hooked, never replaced or written into. Edit Mode is fully present on Forever and should be cooperated with, not fought.
- **Modern systems present:** Settings API, Menu API, ScrollBox, Edit Mode, Cooldown Manager, damage meter, a Forever-only swing timer, `C_AddOnProfiler`, `C_AddOns`, the addon compartment. **Absent:** Encounter Timeline/Warnings, Encounter Journal, housing, Mythic+ UI.
- **Feasibility flags:** custom aura/cooldown logic and combat-log features are not doable; "raw Lua" as a component prop is a bad idea; "private APIs closed to plugins" is only possible by convention; the error catcher cannot see errors that other addons swallow with `pcall`, and must treat error text as possibly secret.

## 1. What WoW: Forever is

### Who runs it and what it is

- Blizzard Entertainment develops and runs it. It was announced at BlizzCon on 2026-09-12, the beta opened 2026-09-17, and it launched worldwide on 2026-11-04. It is included in a normal WoW subscription. A Hardcore ruleset is scheduled for 2027-02-04. (community: [Wikipedia](https://en.wikipedia.org/wiki/World_of_Warcraft:_Forever), [Blizzard Watch](https://blizzardwatch.com/2026/09/12/world-warcraft-forever-long-speculated-classic-plus-unveiled-will-launch-worldwide-november-4-2026/))
- As a game it is "Classic Plus": the 2004 world, level cap 60, plus new zones, dungeons, raids, the Skyborne elf race and new race/class pairs. Blizzard calls it a separate branch that runs alongside retail (Midnight) and Classic. (community: same sources)

### What it is technically: a modern client with Classic content

This is the most important platform fact for VaultUI. Forever's **content** is Classic, but its **client and addon API are the modern (retail) ones**, including Midnight's addon restrictions.

| Fact | Value on Forever | Evidence |
| --- | --- | --- |
| Product code | `wowf` | verified (client): `.build.info` lists products `wowf` 1.60.1.71427, `wow` 12.1.7.71423, `wow_classic` 5.5.4.71317 |
| Client version | `1.60.1`, build `71427` (installed) | verified (client) `.build.info`; verified (Blizzard source) `version.txt` |
| Internal code name / game type | `camelot` (alias `forever`) | verified (Blizzard source): TOC directives `[AllowLoadGameType camelot]`, folders named `Camelot` in 62 Blizzard addons; community: [warcraft.wiki.gg TOC format](https://warcraft.wiki.gg/wiki/TOC_format) says `forever` is an alias and the name "may be changed to Forever" later |
| Game-type family | `mainline` (shared with retail), not `classic` | verified (Blizzard source): Blizzard TOCs such as `Blizzard_GarrisonUI.toc` say `AllowLoadGameType: mainline` and then must add `ExcludeLoadGameType: camelot`; `[Family]` resolves to `Mainline` |
| `WOW_PROJECT_ID` | `WOW_PROJECT_CAMELOT` = `18` | verified (Blizzard source): `Blizzard_ProjectConstants/Camelot/ProjectConstants.lua` |
| Other project constants | only `WOW_PROJECT_MAINLINE` (1) and `WOW_PROJECT_CLASSIC` (2) are defined; `WOW_PROJECT_BURNING_CRUSADE_CLASSIC` and friends are `nil` | verified (Blizzard source): `Blizzard_ProjectConstants/ProjectConstants.lua` |
| API level | a snapshot of the retail 12.1.x line, roughly 12.1.5 | community: a Blizzard representative told addon authors in the WoW UI dev Discord on 2026-09-15 that Forever shares most retail 12.1.5 APIs and that Midnight's restrictions, secrets included, are active ([wowforevertierlist.com](https://wowforevertierlist.com/addons/restrictions), [forevermeta.me](https://forevermeta.me/en/guides/wow-forever-addons-interface)); [warcraft.wiki.gg](https://warcraft.wiki.gg/wiki/TOC_format) says "Modern changes up to 12.1.5" |
| Exact API level check | contains at least one item the wiki tags 12.1.7 (the `FrameStrata` secret aspect) and lacks 12.2.0 items (the `Quantity` secret tag, the predicted-power-cost predicate) | verified (Blizzard source): `SecretAspectConstantsDocumentation.lua`, `SecretPredicatesDocumentation.lua` |

What this means in web terms: Forever is the same **browser engine** as retail (same Lua runtime, same widget API, same secret-value rules) serving a different **site** (Classic content). So the right mental model is "retail addon development, minus the retail-only content, plus a few Forever-only systems". It is **not** Classic addon development: Classic-only addons (Interface 11509 and similar) do not load, and Classic APIs that retail removed are gone.

Consequences to remember:

- `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE` is **false** on Forever. Retail addons that gate features on that check silently switch them off or take Classic code paths. Detect Forever with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` (guard for `nil` if code ever runs elsewhere). (verified (Blizzard source))
- Retail-only content APIs are often still **documented** (for example `C_Housing` has 62 functions and `C_EncounterTimeline` 34 in Forever's API docs) while the Blizzard UI that uses them does not load on Forever (`Blizzard_HousingDashboard.toc` and `Blizzard_EncounterTimeline.toc` say `AllowLoadGameType: standard`). "In the docs" does not mean "the feature exists on Forever". (verified (Blizzard source))
- Community trackers report that the 1.60.1 interface removed about 1,041 globals compared with retail, so retail code can hit `nil` globals. (community: [wowforevertierlist.com](https://wowforevertierlist.com/addons/restrictions); not re-counted here)

### Release history (client builds)

The Forever client has stayed at version `1.60.1` since the beta; only the build number moves. Gethe's mirror commits each build to the `forever` branch (and test builds to `forever_ptr`).

| Date | Build | What | Evidence |
| --- | --- | --- | --- |
| 2026-09-12 | n/a | Announced at BlizzCon | community: [Wikipedia](https://en.wikipedia.org/wiki/World_of_Warcraft:_Forever) |
| 2026-09-15 | n/a | Blizzard tells addon authors Forever uses the modern 12.1.5 API with secrets active | community (second-hand report of a Discord post): [wowforevertierlist.com](https://wowforevertierlist.com/addons/restrictions) |
| 2026-09-17 | beta builds | Beta opens | community: [Blizzard Watch](https://blizzardwatch.com/2026/09/12/world-warcraft-forever-long-speculated-classic-plus-unveiled-will-launch-worldwide-november-4-2026/) |
| 2026-10-01 | 70170 | `WOW_PROJECT_CAMELOT` added | community: [wowforevertierlist.com](https://wowforevertierlist.com/addons/restrictions) |
| 2026-10-03 | 70205 | The build DaylightUI's `tests/blizzard/` is pinned to (`e3ecc27b64`) | verified (GitHub API) |
| 2026-10-08 | n/a | `_Forever` TOC suffix added as alias of `_Camelot` | community: [forevermeta.me](https://forevermeta.me/en/guides/wow-forever-addons-interface) |
| 2026-10-21 | 70450 | Beta ends | community: [forevermeta.me](https://forevermeta.me/en/guides/wow-forever-addons-interface) |
| 2026-11-04 | n/a | Launch | community: [Wikipedia](https://en.wikipedia.org/wiki/World_of_Warcraft:_Forever) |
| 2026-12-14 | 71427 | Latest build; matches the installed client | verified (GitHub API: commit `28a0b3411e` "1.60.1 (71427)"; client `.build.info`) |

Hotfix-level builds land every few days (14 build commits from 2026-11-02 to 2026-12-14 inclusive, builds 70707 to 71427 (corrected in verification: was "11 builds")). Any tool that pins Blizzard source should be refreshed regularly: DaylightUI's pinned copy (build 70205) has 572 API documentation files, the current branch has 644.

## 2. Client version and TOC Interface number

### The number: 16001 (verified)

- **Installed addons:** of the TOC files in `_forever_/Interface/AddOns`, 86 declare exactly `## Interface: 16001` and 18 more include `16001` in a comma-separated list (corrected in verification: was "about 15"). (verified (client))
- **Where it comes from:** the Interface number is the client version packed into digits: `major * 10000 + minor * 100 + patch`. Forever `1.60.1` gives `10000 + 6000 + 1 = 16001`, just as retail `12.1.7` gives `120107`. (verified by arithmetic against `.build.info`; the formula is community knowledge)
- **At runtime:** `GetBuildInfo()` returns `buildVersion, buildNumber, buildDate, interfaceVersion, ...`; the fourth return is the number to compare. (verified (Blizzard source): `BuildDocumentation.lua`)
- **Test realm:** warcraft.wiki.gg lists `16002` for Forever's test client. (community: [TOC format](https://warcraft.wiki.gg/wiki/TOC_format))

When Blizzard moves Forever to `1.60.2` or `1.61.0`, the number changes (to `16002` or `16100`) and every addon still saying `16001` is marked "out of date" until it ships a new TOC. Plan a one-line release for each such bump.

### Making a TOC load only on Forever

VaultUI targets Forever only, so the simplest correct TOC is a single `VaultUI.toc` with `## Interface: 16001`. If the monorepo ever ships multi-client builds, the client offers three tools (community: [TOC format](https://warcraft.wiki.gg/wiki/TOC_format); verified in installed addons and Blizzard TOCs):

| Tool | Forever spelling | Notes |
| --- | --- | --- |
| Interface list | `## Interface: 16001, 120107` | One TOC, several clients. |
| TOC file suffix | `MyAddon_Forever.toc` or `MyAddon_Camelot.toc`; family suffix `MyAddon_Mainline.toc` is shared with retail | The client picks game suffix first, then family suffix, then plain `MyAddon.toc`. |
| Load directives | `## AllowLoadGameType: camelot` plus `## ExcludeLoadGameType: standard, classic` | A client that does not recognise any listed game type treats `AllowLoadGameType` as satisfied, so pair it with `ExcludeLoadGameType` (added in 12.0.0). BigWigs' Forever module uses exactly this pair. Both also work inline on file lines: `File.lua [AllowLoadGameType camelot]`. |

Path variables `[Family]` (Mainline on Forever) and `[Game]` (Camelot on Forever) work in file lines, as Blizzard's own `Blizzard_EditMode.toc` shows. (verified (Blizzard source))

Other modern TOC features present on Forever: `## IconTexture`, `## AddonCompartmentFunc` (the minimap addon compartment), `## Category`, `## Group`, and the `Bootstrap` inline directive. (verified (client): DaylightUI's TOC uses the first three; community for `Bootstrap`)

## 3. The addon Lua sandbox

### The runtime

WoW runs its own modified **Lua 5.1** (not LuaJIT, not 5.2+), extended with taint tracking and secret values. (community: [warcraft.wiki.gg Lua functions](https://warcraft.wiki.gg/wiki/Lua_functions); the secret-value machinery is verified (Blizzard source))

For a JavaScript developer, the things that bite first:

| JavaScript habit | Lua 5.1 reality |
| --- | --- |
| `!==`, `!x` | `~=`, `not x` |
| `0`, `""` and `NaN` are falsy | only `nil` and `false` are falsy; `0` and `""` are true |
| arrays start at 0 | sequences start at 1; `#t` is the length of the sequence part |
| `let` / `const` block scope | `local` (always write it; a missing `local` creates a **global**, which in WoW also risks taint and name clashes) |
| objects and arrays | one type, the **table**; "classes" are tables with metatables (`setmetatable`, `__index`) |
| `this` | `self`, passed implicitly by the colon syntax `obj:Method()` |
| bitwise operators such as `a & b` | none in 5.1: use `bit.band(a, b)`, `bit.bor(a, b)`, `bit.lshift(a, n)` |
| `continue`, `goto` | neither exists in 5.1; restructure the loop |
| template strings | `string.format("%s: %d", name, n)` or `..` concatenation |
| `JSON.parse` / `JSON.stringify` | `C_EncodingUtil.DeserializeJSON` / `SerializeJSON` (modern client API, present on Forever) |
| `try / catch` | `pcall(fn, ...)` / `xpcall(fn, handler, ...)` |
| `setTimeout` | `C_Timer.After(seconds, fn)`, `C_Timer.NewTimer`, `C_Timer.NewTicker`, or Blizzard's `RunNextFrame(fn)` |
| `addEventListener` | `frame:RegisterEvent("EVENT")` + `frame:SetScript("OnEvent", fn)`, or the modern `RegisterEventCallback` / `EventRegistry` |
| ES modules, `import` | none. Files listed in the TOC run top to bottom in order; each file receives two varargs, `local addonName, ns = ...`, where `ns` is a table private to the addon (the usual "module scope") |

### Standard libraries: what exists

| Library / function | Status on WoW | Evidence |
| --- | --- | --- |
| base: `assert error pcall xpcall select type pairs ipairs next unpack rawget rawset rawequal tonumber tostring setmetatable getmetatable print` | present | community: [Lua functions](https://warcraft.wiki.gg/wiki/Lua_functions) |
| `string`, `table`, `math`, `coroutine` | present | community: same; Blizzard's Forever code uses `coroutine.create/resume/yield/status/running` (verified (Blizzard source)) |
| `bit` (Lua BitOp style: `band bor bxor bnot lshift rshift`) | present | verified (Blizzard source): 300+ uses in Forever UI code |
| `os`, `io` | **absent** as libraries; `date()`, `time()`, `difftime()` exist as globals | community: [Lua functions](https://warcraft.wiki.gg/wiki/Lua_functions) says OS and file I/O libraries "are not present"; Blizzard's Forever code never touches `os.*` (verified (Blizzard source)) |
| `require`, `module`, `package`, `dofile`, `loadfile` | absent (files load only through the TOC) | community (not listed on the wiki page); unverified in game |
| `string.dump` | absent | community (not listed); unverified |
| `debug` library | **restricted**. The wiki lists no `debug.*` functions; Blizzard's Forever UI code never calls `debug.*`; installed addons that use `debug.getinfo` guard it as possibly missing. Use WoW's replacements instead: `debugstack(level)`, `debuglocals(level)`, `debugprofilestart()` / `debugprofilestop()`, `GetCallstackHeight()`. | community + verified (Blizzard source) for the replacements; exact contents of `debug` unverified (test with `/dump debug`) |
| `loadstring(code, chunkname)` | present; the compiled function is **tainted** (it runs as addon code) | verified (Blizzard source): used by Blizzard's Forever code; community for taint behaviour |
| `setfenv`, `getfenv` | present | verified (Blizzard source): used 8 and 4 times in Forever UI code |
| `RunScript(text)` | present (what `/run` uses) | verified (Blizzard source): `FrameScriptDocumentation.lua` |
| `collectgarbage` | present; `gcinfo` is deprecated | community: [Lua functions](https://warcraft.wiki.gg/wiki/Lua_functions) |
| `newproxy` | present | verified (Blizzard source) |

### WoW's extras on top of Lua

Old, stable globals (verified (Blizzard source) by usage counts in Forever UI code; community docs on [Lua functions](https://warcraft.wiki.gg/wiki/Lua_functions)):

- Strings: `strsplit(sep, s)`, `strjoin(sep, ...)`, `strtrim(s)`, `strconcat(...)`, `strlenutf8(s)`, `strcmputf8i(a, b)`, `string.split`, `string.join`, `strsplittable`, `tostringall(...)`. (Corrected in verification: `strsplittable` here and `issecurevariable` below have **no** uses in Forever's UI code and are not in its API docs, so for those two the evidence is community docs only; test in game before relying on them.)
- Tables: `tinsert` / `tremove` (aliases of `table.insert` / `table.remove`), `wipe(t)` / `table.wipe(t)` (empty a table in place, keeping its identity), `tContains(t, v)`.
- Time: `date`, `time`, `difftime`, `GetTime()` (seconds since client start, with milliseconds), `GetServerTime()`.
- Security and hooks: `hooksecurefunc`, `securecall`, `securecallfunction`, `secureexecuterange`, `issecure`, `issecurevariable`, `forceinsecure`.
- Errors: `geterrorhandler`, `seterrorhandler`, `debugstack`, `debuglocals`.

New in the modern client and present on Forever, documented as native extensions with `Environment = "All"` (verified (Blizzard source): `LuaStringExtensionsDocumentation.lua`, `LuaTableExtensionsDocumentation.lua`, `LuaMathExtensionsDocumentation.lua`):

- `string.trim / ltrim / rtrim / contains / startswith / endswith`
- `table.contains / indexof / count / isempty / keys / values / create / freeze / isfrozen / removevalue / removeunordered / getcountinfo` (`tContains` is now just `table.contains`)
- `math.clamp / lerp / remap / normalize / round / saturate / sign / wrap / isnan / isinf / isfinite`

Also native now: `Mixin`, `CreateFromMixins`, `CreateFrameWithOptions`, `securecopy`, `RegisterEventCallback` / `RegisterUnitEventCallback`, and `C_EncodingUtil` (Base64, hex, CBOR, JSON, compress/decompress). (verified (Blizzard source): `FrameScriptDocumentation.lua`, `EncodingUtilDocumentation.lua`)

Caution: several of these new helpers **refuse secret arguments from addon code** (`SecretArguments = "AllowedWhenUntainted"` on `table.contains`, `table.count` and others) and `table.count` returns a secret when the table has secret keys. They are not secret-safe utilities. (verified (Blizzard source))

### Lua-as-data ("raw Lua as a prop")

The brief suggests a styling addon might pass "raw Lua" as an action. `loadstring` makes this technically possible, but it is a bad idea for a library API:

- The string runs with **full addon privileges**: it can read every SavedVariable, call every API, and hook other addons. `setfenv` can give it a restricted environment table, but WoW offers no real sandbox: any environment useful for UI work must expose WoW API functions and frames, which are powerful on their own, so isolating code this way is fragile. (inference; unverified in detail)
- Errors in it carry a meaningless chunk name, so debugging is poor.
- It is the same pattern as `eval` in JavaScript, with the same reasons to avoid it.

Recommendation: accept **functions** (Lua closures are first-class, exactly like JS callbacks). If a profile string must carry behaviour (for example an imported layout), carry **data** that names a registered action (`{ action = "openBags" }`) and look it up in a table of functions the addon defines.

## 4. Midnight-era restrictions on Forever: secret values

### Are they really active on Forever?

Yes, on three independent pieces of evidence:

- Blizzard told addon authors (UI dev Discord, 2026-09-15) that Midnight's restrictions including secrets apply to Forever. (community report: [wowforevertierlist.com](https://wowforevertierlist.com/addons/restrictions))
- **The installed client's own taint log** (`_forever_/Logs/taint.log`, written 2026-12-13) contains 41 lines of the form "An attempt to perform boolean test on a secret value was blocked because of taint from …"; all 41 blame one addon, DaylightUI (one function in its options widgets), within seconds of login (corrected in verification: was "raised by installed addons"). That is direct evidence that secret values reach addon code on this client, even shortly after login. (verified (client))
- DaylightUI, built for Forever, calls `issecretvalue` 136 times in its addon code (about 290 times counting its test suite, which includes copies of Blizzard code; corrected in verification: was "about 290 times"); its test harness notes that `UnitHealth("target")` was observed secret out of combat. (community: local checkout `~/Developer/Game Mods/DaylightUI`, `tests/secret_api.lua`; read, not copied)
- `C_Secrets.HasSecretRestrictions()` exists to ask the client whether secrets are enabled in this build. (verified (Blizzard source))

### What a secret value is

Blizzard's stated design goal: addons may customise how combat information **looks**, but must not give a combat **advantage**, so live combat state can be displayed but not inspected by addon code. (official: [Combat Philosophy and Addon Disarmament in Midnight](https://news.blizzard.com/en-us/article/24246290/combat-philosophy-and-addon-disarmament-in-midnight), Ion Hazzikostas)

Technically (community: [warcraft.wiki.gg Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values); function list verified (Blizzard source) in `FrameScriptDocumentation.lua`):

- A secret is an ordinary Lua value wrapped so that **tainted** code (all addon code) can hold it but not look inside. Untainted Blizzard code sees the real value.
- Addon code **may**: store it in variables and table fields, pass it to functions, concatenate it, `string.format` / `string.join` it, call `type()` on it, and pass it to widget methods that accept secrets (for example `FontString:SetText`, `StatusBar:SetValue`, cooldown and duration setters).
- Addon code **may not** (immediate Lua error): do arithmetic, compare it (`<`, `>`, `==`), test a boolean secret in `if` (a non-boolean secret is simply truthy), take `#`, use it as a table key, index it, or call it.
- **Secret aspects:** when a widget receives a secret (say, a secret text), that widget's related getters start returning secrets too, and a secret position spreads through anchoring to child frames. Only `SetToDefaults()` clears an aspect. `HasSecretAspect` and `IsAnchoringSecret` test for it. **Forbidden aspects** go further and block some setters on an object.
- Secrets are never written to SavedVariables (they become `nil`). (community: [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/Planned_API_changes))

The helper functions present on Forever (verified (Blizzard source)):

| Function | Use |
| --- | --- |
| `issecretvalue(v)` | Is this value secret? The first check before any arithmetic or comparison. |
| `canaccessvalue(v)`, `canaccessallvalues(...)` | May the calling code operate on it? |
| `issecrettable(t)`, `canaccesstable(t)` | Secret tables, which error when indexed by addon code. |
| `hasanysecretvalues(...)` | Any of these secret? |
| `scrubsecretvalues(...)`, `scrub(...)` | Replace secrets (and, for `scrub`, non-primitive values) with `nil`: makes a payload safe to log or store. |
| `secretwrap(...)` | Turn ordinary values into secrets (Blizzard uses this so a branch is not readable back). |
| `canaccesssecrets()`, `dropsecretaccess()` | Query or give up secret access for the current function. |
| `C_Secrets.*` | Predicates: `ShouldAurasBeSecret`, `ShouldCooldownsBeSecret`, `ShouldSpellCooldownBeSecret(spellID)`, `ShouldSpellAuraBeSecret(spellID)`, `GetSpellAuraSecrecy`, `GetSpellCooldownSecrecy`, `ShouldUnitIdentityBeSecret(unit)`, `ShouldUnitPowerBeSecret`, `ShouldUnitThreatValuesBeSecret`, `HasSecretRestrictions` (27 functions in all). Ask before you fetch. |
| `C_RestrictedActions.IsAddOnRestrictionActive(type)`, `GetAddOnRestrictionState(type)`, event `ADDON_RESTRICTION_STATE_CHANGED` | Which restriction is on right now. |

Display-side helpers that exist precisely so addons can **show** secrets without reading them (verified (Blizzard source)): `C_CurveUtil.CreateCurve` / `CreateColorCurve` (map a secret percentage to a colour, the way a CSS gradient maps a value to a colour without JavaScript), `C_DurationUtil.CreateDuration` and `StatusBar:SetTimerDuration` (cooldown and cast bars), `AbbreviateNumbers` / `AbbreviateLargeNumbers` (accept secrets from addon code), the secret-aware `SecondsFormatter` and `NumericFormatter` objects, and the `UnitHealPredictionCalculator` object.

### When values become secret: restriction types

The client tracks six restriction types (verified (Blizzard source): `Enum.AddOnRestrictionType` in `RestrictedActionsConstantsDocumentation.lua`):

| Type | Active when |
| --- | --- |
| `Combat` | the player is actively affecting combat |
| `Encounter` | the player is in an instance boss encounter |
| `ChallengeMode` | an active, unfinished challenge mode / Mythic keystone run (whether Forever has keystones at all is not established; the enum is shared code) |
| `PvPMatch` | an active, unfinished PvP match |
| `Map` | the player is on a map that applies addon restrictions (dungeons and raids) |
| `Chat` | addon chat communications are restricted |

Each guarded API is tagged in Blizzard's generated docs with a **predicate** that says which restrictions make it secret. Counted across Forever's API docs with a scratch script (verified (Blizzard source)):

| Predicate | Secret when | Main API families (count of functions/events) |
| --- | --- | --- |
| `SecretReturns` | no condition in the docs: treat as **always**, in or out of combat (DaylightUI observed `UnitHealth("target")` secret out of combat) | `Unit` (15): `UnitHealth`, `UnitHealthPercent`, `UnitHealthMissing`, `UnitGetIncomingHeals`, `UnitGetTotalAbsorbs`, `UnitInRange`, `UnitCastingDuration`; also `GetRaidTargetIndex`, `C_CombatText.GetCurrentEventInfo` |
| `SecretWhenInCombat` | combat | `C_DamageMeter` session queries (4) |
| `SecretWhenUnitAuraRestricted` / `SecretWhenAurasRestricted` | combat, encounter, keystone, PvP match; per-spell overrides win | `C_UnitAuras` (16), `C_TooltipInfo` (6), `C_Spell` (2) |
| `SecretWhenCooldownsRestricted` | same four; per-spell overrides win | `C_Spell` (6: `GetSpellCooldown`, `GetSpellCharges`, ...), `C_ActionBar` (5: `GetActionCooldown`, ...), `C_SpellBook` (4) |
| `SecretWhenUnitSpellCastRestricted` | unit is not you or your pet | `UnitCastingInfo`, `UnitChannelInfo` and 19 more `Unit*` cast APIs |
| `SecretWhenUnitIdentityRestricted` / `...NameIdentity...` | unit is not player-controlled or not in your group (exception: `UnitName` of an enemy player in PvP) | `UnitGUID`, `UnitClass`, `UnitName` and ~30 more |
| `SecretWhenUnitHealthMaxRestricted`, `...PowerMaxRestricted` | unit not player-controlled; power types can be flagged never- or always-secret | `UnitHealthMax`, `UnitPowerMax` |
| `SecretWhenUnitPowerRestricted` | **any unit, the player included**, for every power type not flagged never-secret (not secret only if the unit has no power of that type); no combat condition in the docs (corrected in verification: was grouped with the "unit not player-controlled" rule) | `Unit` (7): `UnitPower`, `UnitPowerPercent`, `UnitPowerMissing`, `UnitPartialPower`, `GetComboPoints`, ... |
| `SecretWhenUnitStatsRestricted` | restricted states | `PlayerScript` (52), `Unit` (11): character-sheet stats |
| `SecretWhenUnitThreatStateRestricted` / `...ThreatValues...` | threat vs bosses / outside your group | `UnitThreatSituation`, `UnitDetailedThreatSituation` |
| `SecretWhenUnitComparisonRestricted` | addon-restricted maps; compound tokens like `boss1target` always | `UnitIsUnit` |
| `SecretInChatMessagingLockdown` | encounter, keystone, PvP match, or on a dungeon/raid map | `C_ChatInfo` (50), `C_VoiceChat` (20), `C_Club` (13), `C_LFGList` (5), `C_Calendar` (4) |
| `SecretOnRestrictedMaps`, `SecretInActivePvPMatch` | dungeon/raid maps; PvP matches | a handful |
| `SecretWhenLossOfControl...` | always, unless spectating PvP | `C_LossOfControl` |
| `SecretWhenCurveSecret`, `...NumericFormatterSecret`, `...AnchoringSecret`, `...LuaTableHasSecretKeys` | the input was already secret | curve, duration, formatter and anchor APIs |

Arguments are tagged too: 3,686 documented functions and widget methods **refuse** secret arguments from addon code (`AllowedWhenUntainted`), 176 accept them (`AllowedWhenTainted`, for example `UnitName`, `C_Spell.GetSpellCooldown`, `AbbreviateNumbers`, `FontString:SetText`, `StatusBar:SetValue`), and 92 refuse them from everyone (`NotAllowed`) (corrected in verification: was 3,420 / 144 / 48, which matches neither build 71427 nor the 70205 pin). So "can I pass this secret onward?" has an exact answer per function. (verified (Blizzard source))

The quickest way to ask about one function, from the DaylightUI checkout (pinned to build 70205, so slightly stale):

```sh
cd "$HOME/Developer/Game Mods/DaylightUI" && luajit tools/api.lua UnitHealth
```

### What is locked

- **Combat log:** `COMBAT_LOG_EVENT_UNFILTERED` is still documented but flagged `HasRestrictions`, and Forever's docs contain **no** addon-callable `CombatLogGetCurrentEventInfo`; the reader lives in `C_CombatLogSecure` (`Environment = "SecureOnly"`). Blizzard's deprecation shim (`Blizzard_DeprecatedCombatLog`) still aliases the old name to `C_CombatLog.GetCurrentEventInfo`, which no longer exists, and says the secure-only functions intentionally get no fallback. (Corrected in verification: the note also called `C_CombatLogInternal` restricted; its docs show `Environment = "All"`, no restriction flag and no documented return values, so what it gives addon code is unverified. `C_CombatLog.IsCombatLogRestricted()` also exists, which hints the restriction may be state-dependent; unverified.) Combat-log-driven addons (classic WeakAuras triggers, DPS meters reading the log) cannot work. (verified (Blizzard source): `CombatLogDocumentation.lua`, `CombatLogSecureDocumentation.lua`; community: [forevermeta.me](https://forevermeta.me/en/guides/wow-forever-addons-interface) reports WeakAuras forks whose combat-log triggers never fire)
- **Cooldowns and auras:** secret in combat, encounters, keystones and PvP matches, apart from whitelisted spells. Aura instance IDs were made non-secret during the Midnight alpha (2025-11-04) and Forever's docs mark the list returned by `C_UnitAuras.GetUnitAuraInstanceIDs` `NeverSecret`, while aura **contents** stay secret; but the `UNIT_AURA` event itself is tagged `SecretWhenAurasRestricted` in Forever's docs, and Blizzard said (2025-12-08) it would lock down workarounds that compare instance IDs, later making them non-unique across units, so do not build on that edge. (Corrected in verification: was "aura lists, the `UNIT_AURA` event and `auraInstanceID`s were made non-secret".) (verified (Blizzard source) for the predicates; community: [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/Planned_API_changes) for the instance-ID history)
- **Other units' casts, health, identity in instances:** secret as in the table above. Inside instances, creature names and GUIDs are secret regardless of combat; GUIDs were additionally obfuscated on 2026-10-16. (community: [wowforevertierlist.com](https://wowforevertierlist.com/addons/restrictions), [forevermeta.me](https://forevermeta.me/en/guides/wow-forever-addons-interface))
- **Addon communication:** inside instances, incoming chat arrives as secrets and addons cannot send chat or addon messages during encounters, keystones and PvP matches. (community: same sources and [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/Planned_API_changes); predicate verified (Blizzard source))

### Whitelists and rollbacks (retail, December 2025 to January 2026)

After the first Midnight alpha, Blizzard relaxed several rules. The dated entries below come from Blizzard's posts in the WoW UI dev Discord as collected on [warcraft.wiki.gg Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/Planned_API_changes) (community, citing Blizzard), and press coverage ([Wowhead, 2025-12-16](https://www.wowhead.com/news/blizzard-continues-to-loosen-addon-api-restrictions-and-whitelist-select-spells-379691), [Icy Veins](https://www.icy-veins.com/wow/news/blizzard-relaxing-more-addon-limitations-in-midnight/)):

| Date (2025-26) | Change |
| --- | --- |
| Oct 27 to Nov 24 | Player max health and power, then the player's **own** casts and pet casts (Nov 4), then player secondary resources such as runes and holy power (Nov 24) made non-secret; aura instance IDs made non-secret. |
| Nov 11 | Mechanism to flag individual spells and auras as "never secret". |
| Dec 1 | Cooldowns can be flagged non-secret; Maelstrom Weapon and Ebon Might slated for it. |
| Dec 8 | `C_Secrets`, `C_RestrictedActions` and the restriction enum added. |
| **Dec 16 (Beta 5)** | **Heal prediction:** `CreateUnitHealPredictionCalculator()` + `UnitGetDetailedHealPrediction(...)` fill a calculator object that clamps absorbs and incoming heals for unit-frame bars. Cast bars gain a never-secret cast sequence ID. Whitelist work announced: Skyriding, the GCD spell, Maelstrom Weapon, Devourer DH resources, combat-res spells. |
| Dec 18 (PTR 1) | Whitelist lands: GCD dummy spell 61304 and Skyriding abilities have non-secret cooldowns; Maelstrom Weapon, Void Metamorphosis, Collapsing Star and Skyriding auras have non-secret data; all combat-res spells have non-secret cooldowns and charges. |
| Dec 22 | The cast ID is renamed `castBarID`; `isEmpowered`, `numEmpowerStages`, `isTradeskill` made non-secret. |
| Jan 12 and Jan 27, 2026 | Calculator gains current/max/missing health, percent and curve-evaluation methods. |

How this applies to Forever:

- The **mechanisms** are on Forever: `CreateUnitHealPredictionCalculator`, `UnitGetDetailedHealPrediction`, the `UnitHealPredictionCalculator` object with its `GetCurrentHealthPercent` / `EvaluateCurrentHealthPercent` methods, and the per-spell secrecy queries in `C_Secrets`. (verified (Blizzard source): `UnitDocumentation.lua`, `UnitHealPredictionCalculatorAPIDocumentation.lua`, `SecretPredicateAPIDocumentation.lua`)
- The **whitelist content** is retail's. Most whitelisted spells (Skyriding, Maelstrom Weapon as an Enhancement talent, Devourer DH, Evoker's Ebon Might) do not exist in Forever's Classic-era game. Which Forever spells are flagged never-secret is server data, not in the UI source. Ask the client per spell with `C_Secrets.GetSpellAuraSecrecy(spellID)` / `GetSpellCooldownSecrecy(spellID)`. (inference; unverified per spell)

### What is explicitly still allowed

Blizzard's own list (official: [Combat Philosophy and Addon Disarmament in Midnight](https://news.blizzard.com/en-us/article/24246290/combat-philosophy-and-addon-disarmament-in-midnight)): moving and resizing buff and debuff frames; changing the size, shape and texture of **nameplates** and **cast bars**; other cosmetic changes and custom displays. The owner's summary adds quest helpers, gathering assistants and bag mods; those are out-of-combat tools that never touch secret data, so they are unaffected (inference, consistent with [forevermeta.me](https://forevermeta.me/en/guides/wow-forever-addons-interface)).

For VaultUI this is the good news: **almost everything a UI suite does is styling and layout**, and styling is what Blizzard protected. The cost is technique, not permission:

- Do not compute with combat numbers. Pass them straight to widgets: `bar:SetValue(UnitHealth(unit))` works even when the value is secret; `if UnitHealth(unit) < 1000` errors.
- Colour by value with curve objects instead of `if` chains.
- Format numbers with `AbbreviateNumbers` and the formatter objects, not with your own arithmetic.
- Before any arithmetic, comparison or table-key use on game data, check `issecretvalue(v)` and fall back.

### Testing secret behaviour without a raid

warcraft.wiki.gg documents console variables that force restriction states for testing: `addonCombatRestrictionsForced`, `addonEncounterRestrictionsForced`, `addonChallengeModeRestrictionsForced`, `addonPvPMatchRestrictionsForced`, `addonChatRestrictionsForced`, `addonMapRestrictionsForced` (not saved across restarts). (community: [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values); **not verified on Forever**: check with `/dump C_CVar.GetCVar("addonEncounterRestrictionsForced")`)

## 5. Taint and protected frames

Secret values (section 4) are the new Midnight-era layer. Taint and protected functions are the **old** layer, in place since patch 2.0 (2006), and on Forever they work exactly as on retail. A UI suite that moves and restyles Blizzard frames lives or dies by this section.

### The model in web terms

The closest browser analogy is the **user-activation rule**: `window.open()` or `requestFullscreen()` only work when called from a real click handler. WoW generalises that to an origin check on every call stack:

- Code shipped by Blizzard runs **secure**. Code from any addon (and anything typed after `/run`) is **tainted**, labelled with the addon's name. (community: [Secure Execution and Tainting](https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting))
- Taint **spreads by data**: when secure code reads a global variable or table field that an addon wrote, that execution path becomes tainted for the rest of that call. Taint lasts until the next `/reload`. (same source)
- **Protected functions** only run on an untainted path. Some are protected always (casting spells, targeting units: the reason addons cannot play the game for you); many frame methods are protected only on **protected frames during combat**. (same source)
- `InCombatLockdown()` returns true while that combat lockdown is in force. The events `PLAYER_REGEN_DISABLED` / `PLAYER_REGEN_ENABLED` bracket it. (verified (Blizzard source): `InCombatLockdown` in `RestrictedActionsDocumentation.lua`)

### What is protected (verified in Forever's API docs)

74 functions carry `IsProtectedFunction = true` in Forever's generated docs. Apart from one tooltip function they are **widget methods**, and the list reads like a list of everything a layout addon wants to do (verified (Blizzard source)):

- Position and size: `SetPoint`, `ClearAllPoints`, `SetAllPoints`, `AdjustPointsOffset`, `SetSize`, `SetWidth`, `SetHeight`, `SetScale`, `SetIgnoreParentScale`, `SetClampedToScreen`, `StartMoving`, `StartSizing`, `StopMovingOrSizing`.
- Visibility and stacking: `Show`, `Hide`, `SetShown`, `SetParent`, `SetFrameStrata`, `SetFrameLevel`, `Raise`, `Lower`, `SetToplevel`.
- Input: `EnableMouse`, `EnableMouseWheel`, `EnableKeyboard`, `RegisterForClicks`, `SetPropagateMouseClicks`, `SetHitRectInsets`.
- Secure state: `ClearAttribute`, `ClearAttributes`, plus cooldown setters.

On a **protected frame** (action buttons, unit frames with click-casting, nameplates, raid frames, anything inheriting a `Secure*Template`) these calls fail from addon code while `InCombatLockdown()` is true. Restrictions also extend to frames anchored to or parenting a protected frame. Out of combat they work. (community: [Secure Execution and Tainting](https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting); the list is verified (Blizzard source))

New helper on the modern client: `C_RestrictedActions.CheckAllowProtectedFunctions(frame, silent)` returns whether the current context may call protected functions on that object, optionally without raising the error. (verified (Blizzard source))

### What happens when it goes wrong

| Signal | Meaning | Evidence |
| --- | --- | --- |
| `ADDON_ACTION_BLOCKED` (payload: the blamed addon's name, documented under the field name `isTainted`, and the function name) | A tainted path called a protected function. Blizzard's Mainline handler shows the "Interface action failed because of an AddOn" message and blames the addon. This is **not** a Lua error, so `seterrorhandler` never sees it. | verified (Blizzard source): `RestrictedActionsDocumentation.lua`, `Blizzard_Game/Mainline/EventImplementation.lua` |
| `ADDON_ACTION_FORBIDDEN` (same payload) | An addon called something it may **never** call; Blizzard shows a popup offering to disable the addon. | verified (Blizzard source): `Blizzard_Game/Shared/EventImplementation.lua` |
| `MACRO_ACTION_BLOCKED` / `MACRO_ACTION_FORBIDDEN` | The same for `/run` macros. | verified (Blizzard source) |
| `ADDON_RESTRICTION_STATE_CHANGED` | A Midnight restriction (combat, encounter, ...) is turning on or off; fires **before** a restriction becomes active. | verified (Blizzard source) |
| `Logs/taint.log` | With the `taintLog` console variable on, the client writes every taint event and blocked secret operation with file and line. The owner's client already has one (1.8 MB, 2026-12-13), listing for example which addon tainted which global. | verified (client) |

### Safe techniques (the rules VaultUI must follow)

- **Hook, do not replace.** `hooksecurefunc("BlizzardFunction", myFn)` and `frame:HookScript("OnShow", myFn)` run your code *after* Blizzard's without tainting it. Replacing a Blizzard function or script (`BlizzardFunction = myFn`, `frame:SetScript(...)` on a Blizzard frame) taints every caller. 26 functions are documented `SecureHooksAllowed = false` and cannot be hooked at all. (community: [Secure Execution and Tainting](https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting); count verified (Blizzard source))
- **Never write fields on Blizzard frames or Blizzard globals.** `PlayerFrame.myColor = x` taints that table entry for every later reader. Keep your own state in your own tables, keyed by frame (a weak-keyed table is the Lua equivalent of a JS `WeakMap`). (community knowledge; the taint log shows the pattern "Execution tainted by X while reading global Y" about 2,700 times on the owner's client: verified (client))
- **Do layout work out of combat.** Check `InCombatLockdown()`; if true, queue the change and apply it on `PLAYER_REGEN_ENABLED`. Do it at login, on `/reload`, and when the user changes a setting. (community: [Secure Execution and Tainting](https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting))
- **Prefer your own frames over restyling protected Blizzard ones** when behaviour must change in combat. For clickable things that cast or target, use Blizzard's secure templates (`SecureActionButtonTemplate`, secure handlers and state drivers from `Blizzard_RestrictedAddOnEnvironment`, which loads on Forever) and configure them only through attributes set out of combat. (verified (Blizzard source): `Blizzard_RestrictedAddOnEnvironment.toc` allows `camelot`; community: wowforeverguides.com reports that secure snippet compilation failed on beta build 69913, **unverified** on live)
- **Do not pass Blizzard-owned data through your code and back into Blizzard code.** That carries your taint into Blizzard's path; it is the classic cause of "blocked" errors that show up far from the real culprit.

Key consequence for "move any and all windows": everything can be moved, but **protected frames can only be moved out of combat**, and moving a frame that Blizzard positions itself (Edit Mode systems, UI panels managed by `UIParent`'s panel layout, the `ManagedFrameSystem` containers) needs hooks that re-apply your position after Blizzard's code runs, not a one-off `SetPoint`.

## 6. Edit Mode on Forever

Edit Mode (Blizzard's built-in HUD layout editor, introduced in retail 10.0) is fully present on Forever. (verified (Blizzard source): `Blizzard_EditMode` has a `Camelot` folder with five Forever overrides; verified (client): the owner's `_forever_/Logs/EditMode.log` records account Edit Mode data loading)

What it offers (verified (Blizzard source) unless noted):

- **Preset layouts** `Modern`, `Classic` and `Gamepad` (`Enum.EditModePresetLayouts`), plus user layouts saved per account or per character on Blizzard's servers through `C_EditMode.SaveLayouts`. Forever's `Camelot/EditModePresetLayoutConstants.lua` gives the default action bar and micro menu positions a Classic look.
- **Import/export strings:** `C_EditMode.ConvertLayoutInfoToString` / `ConvertStringToLayoutInfo`.
- **31 managed systems** (`Enum.EditModeSystem`): action bars, cast bar, minimap, unit frames, encounter bar, extra abilities, aura (buff/debuff) frames, talking head, chat, vehicle leave button, loot frame, HUD tooltip, objective tracker, micro menu, bags, status tracking (XP/rep) bars, durability, timer bars, vehicle seat indicator, archaeology bar, **Cooldown Manager**, personal resource display, encounter events, **damage meter**, raid warning, totem bar, main bar end caps, group finder, loss of control, **swing timer**, gamepad main bar. (Some entries are shared code; for example the encounter events system belongs to UI that does not load on Forever.)
- **Hooks for addons:** `EventRegistry` callbacks `EditMode.Enter`, `EditMode.Exit`, `EditMode.SavedLayouts`, and the game event `EDIT_MODE_LAYOUTS_UPDATED`. Installed addons (DaylightUI, Tessera) use the enter/exit callbacks to show their own movers while Edit Mode is open. (verified (Blizzard source) and (client))

What it does **not** offer:

- **No public API to register an addon's own frame as an Edit Mode system.** Addons that want their frames inside Edit Mode use community libraries (LibEditMode) that hook Blizzard's internals, with taint risk. (community knowledge; unverified on Forever)
- **Edit Mode is a taint hot spot.** Its frames include protected action bars; an addon that calls `SetPoint` on an Edit Mode-managed frame, or writes into the manager's tables, can taint the layout code and cause blocked actions later, often in combat. Blizzard fixed several secret-related Edit Mode errors during the Midnight beta (January 2026), showing that the code is sensitive. (community: [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/Planned_API_changes); taint mechanics from section 5)

Recommendation: treat Edit Mode as **the** mover for frames it manages (read its positions, offer "open Edit Mode" from VaultUI, follow its enter/exit callbacks), and run VaultUI's own mover system only for frames Edit Mode does not manage (UI panels such as the character window, VaultUI's own frames, third-party frames). Fighting Edit Mode for the same frame produces flicker and taint.

## 7. Modern client systems present on Forever

Presence was checked in two ways (verified (Blizzard source)): the API is in Forever's generated docs, **and** the Blizzard addon that provides the UI loads on the `camelot` game type (a TOC that says `standard` only does not load on Forever).

| System | On Forever? | Evidence and notes |
| --- | --- | --- |
| **Settings API** (`Settings.RegisterVerticalLayoutCategory`, `RegisterCanvasLayoutCategory`, `RegisterAddOnCategory`, `RegisterAddOnSetting`, `CreateCheckbox` / `CreateSlider` / `CreateDropdown`, `OpenToCategory`) | Yes | `Blizzard_Settings_Shared/Blizzard_Settings.lua`; Forever has its own `Camelot/NewDefinitions.lua`. The way an addon gets an entry in the game's Options window. |
| **Menu API** (`MenuUtil.CreateContextMenu`, `CreateButtonMenu`, `CreateCheckboxMenu`, `CreateRadioMenu`, `CreateColorSwatch`, `CreateSearchEntry`; `WowStyle1DropdownTemplate` and other `DropdownButtonMixin` templates) | Yes | `Blizzard_Menu` (with a `Camelot` folder). The modern replacement for `UIDropDownMenu`, which also still loads (`[Family]\UIDropDownMenu.lua` in `Blizzard_SharedXML.toc`) but is the old, taint-prone option. |
| **ScrollBox / ScrollBar / DataProvider** (linear, grid, tree, sequence views) | Yes | `Blizzard_SharedXML/Shared/Scroll/`. Blizzard's virtualised list: the WoW counterpart of a virtual-scrolling list component in a web UI kit. |
| **CallbackRegistry / EventRegistry**, `Mixin`, `CreateFromMixins`, frame and object **Pools**, `LayoutFrame` (horizontal, vertical, grid layout) | Yes | `Blizzard_SharedXMLBase`, `Blizzard_SharedXML`; `Mixin` and `CreateFromMixins` are now native functions. These are the building blocks VaultComponentsLib should reuse. |
| **Edit Mode** (`C_EditMode`, 12 functions) | Yes | Section 6. |
| **Cooldown Manager** (`C_CooldownViewer`, `Blizzard_CooldownViewer`) | Yes | TOC: `AllowLoadGameType: standard, camelot`. Off by default in options (community: [wowforevertierlist.com](https://wowforevertierlist.com/addons/restrictions)). Blizzard's answer to aura and cooldown tracking under secrets; skinnable. |
| **Damage meter** (`C_DamageMeter`, `Blizzard_DamageMeter`) | Yes | TOC: `standard, camelot`, with a `Camelot` folder. Session queries are secret in combat. |
| **Swing timer** (`C_SwingTimer`, `PLAYER_SWING` events, `Blizzard_SwingTimer`) | Yes, **Forever-only** | TOC: `AllowLoadGameType: camelot`. An example of an API retail does not have. |
| **Addon profiler** (`C_AddOnProfiler`: `GetAddOnMetric`, `GetOverallMetric`, `GetApplicationMetric`, `GetTopKAddOnsForMetric`, `MeasureCall`, `IsEnabled`) | Yes | `AddOnProfilerDocumentation.lua`. Metrics: session average, recent average (last 60 ticks), encounter average, last tick, peak, and counts of ticks over 1/5/10/50/100/500/1000 ms. The docs say it is enabled for all users. Older `GetAddOnCPUUsage` / `GetAddOnMemoryUsage` / `UpdateAddOnMemoryUsage` also exist. |
| **Addon management** (`C_AddOns`: `EnableAddOn`, `DisableAddOn`, `GetAddOnInfo`, `IsAddOnLoaded`, `LoadAddOn`, `DoesAddOnHaveLoadError`, `GetAddOnMetadata`, ...) | Yes | `AddOnsDocumentation.lua`. Changes take effect after `ReloadUI()` (defined in `Blizzard_SharedXML/InterfaceUtil.lua`) / `C_UI.Reload()`. |
| **Addon compartment** (minimap addon menu; TOC `AddonCompartmentFunc`) | Yes | `Blizzard_Minimap.toc` loads `[Game]\AddonCompartment.lua` for `camelot`. (wowforeverguides.com calls this unconfirmed; the Blizzard source settles it.) |
| **Secret-value toolkit** (`C_Secrets`, `C_RestrictedActions`, `C_CurveUtil`, `C_DurationUtil`, `UnitHealPredictionCalculator`, formatters) | Yes | Section 4. |
| **`C_EncodingUtil`** (Base64, hex, CBOR, **JSON**, compression) | Yes | Useful for profile import/export strings. |
| **Personal resource display**, **private auras**, **combat audio alerts**, **compact raid frames** | Yes | TOCs without a game-type limit or with `mainline`. |
| **Gamepad UI** | Yes | `Blizzard_Gamepad*` TOCs allow `camelot`. |
| **Hardcore UI**, **legacy systems**, vanilla-style group finder, stable UI, statistics, quest timer | Yes, Forever-specific | TOCs allow `camelot`. |
| **Encounter Timeline**, **Encounter Warnings** (Blizzard's boss mod replacements) | **No** | TOCs: `AllowLoadGameType: standard`. The `C_EncounterTimeline` API is documented, but the UI does not load on Forever. |
| **Encounter Journal** | **No** | TOC: `standard, classic`. |
| **Housing**, **Delves**, **Mythic+ UI (ChallengesUI)**, **expansion landing page**, **Garrisons**, retail **PvP UI** and **group finder** | **No** | TOCs limited to `standard` (or excluding `camelot`). Their APIs remain in the docs: do not take docs presence as proof. |
| `SimpleWindow` / `CreateWindow` (OS-level tool windows) | Documented | In `FrameScriptDocumentation.lua`, used by `ToolWindowOwnerMixin`. Whether addons may use it on Forever is **unverified**. |

## 8. Terms in BRIEF.md that need correcting

The owner asked to be told when a term is wrong or imprecise for Lua/WoW. These come from [`../plan/BRIEF.md`](../plan/BRIEF.md).

| Brief says | Proper term | Why it matters |
| --- | --- | --- |
| "Lua 5.1 against Blizzard's **FrameXML API**" | the **WoW API** (global functions and `C_*` namespaces provided by the game engine) plus the **widget API** (methods on frames, textures, font strings); **FrameXML** is Blizzard's own UI code (the `Blizzard_*` addons) that runs beside yours | You *call* the WoW and widget APIs; you *hook* FrameXML. Mixing them up leads to replacing Blizzard functions, which taints (section 5). |
| components take **props** | an **options table** passed to a constructor, or a **template + mixin** with an init method; do **not** call them "attributes" | In WoW, *attributes* are a specific secure-frame mechanism (`SetAttribute`) with combat restrictions. "Props" is fine as an internal design word if defined. |
| the **trigger** "(for example a click)" | a **script handler** (`OnClick`, `OnEnter`, set with `SetScript` / `HookScript`) | In WoW an **event** is a *game* event (`PLAYER_LOGIN`, `UNIT_HEALTH`) registered with `RegisterEvent`; a widget interaction is a **script**. This is the reverse of DOM vocabulary, where a click is an event. |
| an **action** as "a function (or raw Lua)" | a **callback** (a Lua function value). Raw Lua means compiling a string with `loadstring` | Functions are first-class in Lua exactly as in JS. A code string is `eval` (section 3: bad idea). |
| **hooks** for plugin developers | call VaultUI's extension points **callbacks** (or "VaultUI events"), built on Blizzard's `CallbackRegistry` pattern | "Hook" already means `hooksecurefunc` / `HookScript` in WoW (post-hooking Blizzard code). Reusing the word for VaultUI's own extension points will confuse plugin authors. |
| private APIs **closed** to plugins | **file-local** (`local`) functions and upvalues, or the addon's private namespace table (`local addonName, ns = ...`) | Lua has no access modifiers. Anything reachable from a global or a shared table is callable and hookable by any addon. "Closed" can only mean "not exported", never "enforced". |
| **plugin** | an **AddOn** (its own folder and TOC) that declares `## Dependencies: VaultUI`, or a **module** inside VaultUI | Plugins are separate AddOns that the player enables in the AddOn list; load order comes from the dependency line. |
| **optional dependency** | TOC `## OptionalDeps: VaultUI` (a load-order hint) plus a runtime check such as `C_AddOns.IsAddOnLoaded("VaultUI")` | `OptionalDeps` only orders loading; it does not load anything. |
| **windows** | **frames**; Blizzard's windows are **UI panels** positioned by `UIParent`'s panel manager; HUD elements are Edit Mode **systems** | The three kinds are moved by three different mechanisms (section 5 and 6). |
| **styles** (colors, gradients, textures, animations) | imperative widget calls: `Texture:SetColorTexture`, `SetGradient` with `CreateColor`, `SetVertexColor`, `BackdropTemplate` / `NineSlice` borders, `AnimationGroup` | There is no CSS and no cascade; "a style" has to be a Lua table that VaultUI's code applies. |
| secret values: cooldowns, buffs and the combat log are "locked **during encounters**" | auras and cooldowns are secret during **any combat**, encounters, keystone runs and PvP matches; some values (`UnitHealth`) are secret **always**; the combat log is closed **always** | The brief's wording understates the restrictions (section 4). |
| "**repositioning** Blizzard-provided UI elements" is allowed | allowed by policy, but **protected frames cannot be moved in combat** (taint/combat lockdown, a separate older system) | Allowed does not mean "any time" (section 5). |
| the catcher catches a Lua error thrown by **any** AddOn | catches every **uncaught** Lua error (via the global error handler); errors inside another addon's `pcall` never reach it; blocked actions are **events**, not errors | Sets the right expectation for the feature (section 9). |
| Divide and Conquer **enables and disables** AddOns | changes the **enabled state for the next load**; every step needs a `/reload` | Lua cannot unload code that has already run. |

## 9. Implications for VaultUI, VaultComponentsLib and the error catcher

Verdicts: **doable**, **partly** (doable with limits), **risky** (doable but likely to cause bugs or break with a patch), **not doable**.

| Area | Platform fact | Implication / recommendation | Verdict |
| --- | --- | --- | --- |
| All three: targeting | Interface `16001`, game type `camelot`, `WOW_PROJECT_CAMELOT` (sections 1-2) | One TOC per AddOn with `## Interface: 16001`; detect Forever with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`; budget a release for each Interface bump. Do not gate on `WOW_PROJECT_MAINLINE`. | doable |
| All three: API truth | Forever's API is a retail 12.1.x snapshot; docs include retail-only APIs whose UI does not load | Keep a refreshed copy of Forever's API docs (DaylightUI's pin is 70205; live is 71427) and check every API against both the docs and the TOC that loads its UI. | doable |
| All three: future patches | retail 12.2.0 tightened secrets further (secret tags; untagged secrets refused by some `StatusBar` and `Texture` setters) | Expect Forever to inherit stricter rules later; isolate all secret handling in one module of VaultComponentsLib so a patch is a one-file fix. | risky |
| VaultUI: "move any and all windows" | protected frames cannot be moved in combat; Edit Mode owns HUD systems; UI panels are positioned by Blizzard's panel manager (sections 5-6) | Apply positions out of combat and on `PLAYER_REGEN_ENABLED`; hook panel show/position functions to re-apply; send HUD systems to Edit Mode instead of competing with it. | partly |
| VaultUI: styling (colors, gradients, textures, fonts, animations) | explicitly allowed (section 4); styling Blizzard frames requires hooking, not writing fields | Restyle through `hooksecurefunc` / `HookScript` and own child textures; keep per-frame state in VaultUI tables, never on Blizzard frames. | doable |
| VaultUI: unit frames, nameplates, cast bars | health/heal values always secret; power values (`UnitPower`) secret for any unit unless that power type is flagged never-secret (added in verification); other units' casts secret under restrictions; nameplate and cast-bar appearance allowed | Feed values straight into widgets; colour with `C_CurveUtil`; text with `AbbreviateNumbers`; heal prediction with `UnitHealPredictionCalculator`; no arithmetic or comparisons on game numbers. | partly |
| VaultUI: buff/cooldown tracking, proc glows, "WeakAuras-like" features | aura and cooldown contents secret in combat; whitelists are retail spells | Not as custom logic. Offer skins for Blizzard's Cooldown Manager and buff frames instead. | not doable (custom logic) / doable (skinning) |
| VaultUI: combat text, damage meters, interrupt announcers | combat log closed; damage-meter sessions secret in combat | Skin Blizzard's damage meter; read its data only out of combat. | not doable (own meter) |
| VaultUI: profile sync between players | addon chat blocked in instances and during encounters | Sync only outside instances; prefer import/export strings (`C_EncodingUtil` JSON + compression). | partly |
| VaultUI: options window | Settings API and Menu API present | Register a category with `Settings.RegisterCanvasLayoutCategory` that opens VaultUI's own window; use `MenuUtil` for dropdowns, never `UIDropDownMenu`. | doable |
| VaultUI: plugin system with private APIs | Lua has no access control (section 8) | Export a deliberate public API table; keep internals in file-local `local`s; document that anything else is unsupported. Enforcement is impossible. | partly |
| VaultUI: plugin callbacks | `CallbackRegistry` exists; a plugin error inside VaultUI's dispatch would break VaultUI | Dispatch plugin callbacks through `xpcall` (or Blizzard's `securecallfunction`, which reports errors to the handler and carries on: community knowledge) and forward the error to `geterrorhandler()` so it still reaches the error catcher. | doable |
| VaultComponentsLib: "every Blizzard component" | ScrollBox, Menu, Settings controls, LayoutFrame, Pools, mixins all exist and load on Forever | Build on Blizzard's templates and mixins instead of re-implementing them; wrap them with a prop-style API. Re-implementing all of them is a very large job. | partly |
| VaultComponentsLib: "action" props | functions are first-class | Accept functions. Reject code strings (`loadstring`): no sandbox, poor debugging, `eval`-style risk. | doable (functions) / risky (raw Lua) |
| VaultComponentsLib: components showing combat data | secret aspects spread: secret text makes `GetText` secret; secret anchoring makes `GetPoint` and string measurements secret, and spreads to anchored children | Layout code must not measure text or positions of frames that may hold secrets (no auto-width from secret text); every getter result needs an `issecretvalue` check. | risky |
| VaultComponentsLib: clickable components that cast or target | only secure templates may do protected actions; attributes settable only out of combat | Provide a separate "secure button" component built on `SecureActionButtonTemplate`, configured only outside combat. | partly |
| VaultComponentsLib: used by other addons | taint reports name the addon whose code or data was read; a standalone library AddOn's functions carry the library's own name (an embedded LibStub copy carries the name of the addon that loaded the winning copy) (community knowledge, unverified in detail) | Keep the library side-effect free towards Blizzard frames, so it never becomes the named culprit in someone else's taint report. | doable |
| Error catcher: catching errors | `seterrorhandler` / `geterrorhandler` present; Blizzard's `AddLuaErrorHandler` requires secure code (`assert(issecure())`) | Install a handler with `seterrorhandler` that records and then calls the previous handler; load as early as possible to catch other addons' load-time errors. Errors swallowed by another addon's `pcall` are invisible. | partly |
| Error catcher: error content | error strings can be secret (Blizzard's handler checks `canaccessvalue` before logging); `debugstack`, `debuglocals`, `GetErrorCallstackHeight` exist | Check `issecretvalue` / `canaccessvalue` before parsing, deduplicating (never use a possibly secret message as a table key) or saving; show secret text with `SetText` only; secrets saved to SavedVariables become `nil`. | risky |
| Error catcher: other failure signals | `ADDON_ACTION_BLOCKED`, `ADDON_ACTION_FORBIDDEN` (addon name + function), `LUA_WARNING` events | Record these alongside Lua errors; they are the taint problems players see as "Interface action failed". | doable |
| Error catcher: bug button and error window | ordinary non-protected frames | Movable and lockable button and window work in and out of combat. | doable |
| Error catcher: performance metrics and trends | `C_AddOnProfiler` (always enabled; per-addon session, recent, encounter and peak times, slow-tick counts), `GetAddOnMemoryUsage`; `SAVED_VARIABLES_TOO_LARGE` exists | Sample periodically, store bounded ring buffers per addon. | doable |
| Error catcher: Divide and Conquer | `C_AddOns.EnableAddOn` / `DisableAddOn` + `ReloadUI()`; state survives reloads only through SavedVariables | Run a bisection over reloads, one step per `/reload`, out of combat, with the plan saved in SavedVariables. | partly |

## Open questions

For the owner:

1. Is VaultUI **Forever-only**, or should it one day also run on retail Midnight? This decides the TOC strategy (single TOC vs `_Forever` suffix files and `AllowLoadGameType`).
2. Does "move any and all windows" need to work **during combat**? For protected frames it cannot (section 5).
3. Is skinning Blizzard's **Cooldown Manager and damage meter** an acceptable substitute for custom aura, cooldown and meter features?

To test in game (each is quick with `/dump` or `/run`):

1. What is in the `debug` table on Forever, and is `os` really `nil`? (`/dump debug`, `/dump os`)
2. Do the restriction-forcing CVars exist on Forever? (`/dump C_CVar.GetCVar("addonCombatRestrictionsForced")`)
3. Which Forever spells are flagged never-secret? (`C_Secrets.GetSpellAuraSecrecy(spellID)` / `GetSpellCooldownSecrecy(spellID)` for each class's key spells)
4. Does `SetText(secret)` make `GetStringWidth()` secret? This decides whether auto-sizing components can show combat values.
5. Do secure snippets and state drivers (`SecureHandlerStateTemplate`, `RegisterStateDriver`) work on live Forever? wowforeverguides.com reported failures on beta build 69913.
6. Can an addon call `ReloadUI()` / `C_UI.Reload()` in combat, and from a non-click context? (needed by Divide and Conquer)
7. Can addon frames be registered into Edit Mode on Forever (for example through LibEditMode) without taint?
8. Does `CreateWindow` (OS-level tool windows) work for addon code?
9. Will Blizzard rename the `camelot` game type to `forever`? (warcraft.wiki.gg says it may.) TOC directives should then list both.

## Sources

Ground truth (Blizzard, read on 2026-12-17; summarised, not copied):

- Installed client: `/Volumes/FTL/Gaming/World of Warcraft/.build.info`; `_forever_/Interface/AddOns/*/*.toc`; `_forever_/Logs/taint.log`, `EditMode.log`.
- Blizzard UI source for Forever: [Gethe/wow-ui-source, branch `forever`](https://github.com/Gethe/wow-ui-source/tree/forever), commit `28a0b3411e` "1.60.1 (71427)". Files cited: `version.txt`; `Interface/AddOns/Blizzard_ProjectConstants/`; `Blizzard_EditMode/`; `Blizzard_ScriptErrors/Blizzard_ScriptErrors.lua`; `Blizzard_Game/*/EventImplementation.lua`; `Blizzard_Settings_Shared/Blizzard_Settings.lua`; `Blizzard_Menu/MenuUtil.lua`; `Blizzard_SharedXML/Shared/Scroll/`; `Blizzard_Minimap/Blizzard_Minimap.toc`; module TOCs for load conditions.
- Blizzard API documentation for Forever (`Interface/AddOns/Blizzard_APIDocumentationGenerated/`): `FrameScriptDocumentation.lua`, `SecretPredicateAPIDocumentation.lua`, `SecretPredicatesDocumentation.lua`, `SecretAspectConstantsDocumentation.lua`, `RestrictedActionsDocumentation.lua`, `RestrictedActionsConstantsDocumentation.lua`, `CombatLogDocumentation.lua`, `CombatLogSecureDocumentation.lua`, `UnitDocumentation.lua`, `UnitHealPredictionCalculatorAPIDocumentation.lua`, `LuaStringExtensionsDocumentation.lua`, `LuaTableExtensionsDocumentation.lua`, `LuaMathExtensionsDocumentation.lua`, `AddOnProfilerDocumentation.lua`, `AddOnProfilerConstantsDocumentation.lua`, `AddOnsDocumentation.lua`, `EditModeManagerDocumentation.lua`, `EditModeManagerConstantsDocumentation.lua`, `EncodingUtilDocumentation.lua`, `BuildDocumentation.lua`, `PerformanceDocumentation.lua`, `ScriptWarningsDocumentation.lua`, `SimpleFontStringAPIDocumentation.lua`.
- DaylightUI checkout (`~/Developer/Game Mods/DaylightUI`, source-available, read only): `tools/api.lua` (run, not copied), `tools/fetch_blizzard.py` (pinned commit), `tests/secret_api.lua` (observation that `UnitHealth("target")` is secret out of combat).

Official:

- Blizzard: [Combat Philosophy and Addon Disarmament in Midnight](https://news.blizzard.com/en-us/article/24246290/combat-philosophy-and-addon-disarmament-in-midnight) (Ion Hazzikostas, November 2025).

Community:

- warcraft.wiki.gg: [TOC format](https://warcraft.wiki.gg/wiki/TOC_format), [Secret Values](https://warcraft.wiki.gg/wiki/Secret_Values), [Patch 12.0.0 API changes](https://warcraft.wiki.gg/wiki/Patch_12.0.0/Planned_API_changes) (collects Blizzard's dated WoW UI dev Discord posts), [Lua functions](https://warcraft.wiki.gg/wiki/Lua_functions), [Secure Execution and Tainting](https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting), [API seterrorhandler](https://warcraft.wiki.gg/wiki/API_seterrorhandler).
- [Wikipedia: World of Warcraft: Forever](https://en.wikipedia.org/wiki/World_of_Warcraft:_Forever).
- [Blizzard Watch, 2026-09-12](https://blizzardwatch.com/2026/09/12/world-warcraft-forever-long-speculated-classic-plus-unveiled-will-launch-worldwide-november-4-2026/).
- [wowforevertierlist.com: addon restrictions](https://wowforevertierlist.com/addons/restrictions) (updated 2026-10-31).
- [forevermeta.me: WoW Forever addons and interface](https://forevermeta.me/en/guides/wow-forever-addons-interface) (2026-10-23).
- [wowforeverguides.com: AI prompts](https://wowforeverguides.com/addons/ai-prompts) (cross-checked; several of its claims are marked "reported" by the site itself).
- [Wowhead, 2025-12-16: Blizzard continues to loosen addon API restrictions](https://www.wowhead.com/news/blizzard-continues-to-loosen-addon-api-restrictions-and-whitelist-select-spells-379691); [Icy Veins: Blizzard relaxing more addon limitations](https://www.icy-veins.com/wow/news/blizzard-relaxing-more-addon-limitations-in-midnight/).
- Installed third-party addons used as evidence of conventions (read only): BigWigs_Forever, GTFO (`GTFO_Camelot.toc`), Manners (`Flavour.lua`), DaylightUI, Tessera.

## Verification

Adversarial fact-check done 2026-12-17 by a second agent. Method: downloaded Gethe/wow-ui-source at commit `28a0b3411e` (branch `forever`, `version.txt` = `1.60.1.71427`) into a scratch folder, loaded every file in `Blizzard_APIDocumentationGenerated/` with a small LuaJIT script and counted flags, names and enums; read the TOCs and Lua files named below; listed the branch history with the GitHub API; read the installed client's `.build.info`, AddOn TOCs and `Logs/` read-only; ran DaylightUI's `tools/api.lua`; re-read the cited community and official web pages. Nothing third-party was copied into the repo.

Checked and confirmed (26 claims):

- **Versions and builds:** `.build.info` lists `wowf` 1.60.1.71427, `wow` 12.1.7.71423, `wow_classic` 5.5.4.71317. Commit `28a0b3411e` "1.60.1 (71427)" is dated 2026-12-14 and is the branch head; `e3ecc27b64` is build 70205 (2026-10-03); 70170 is 2026-10-01; a `forever_ptr` branch exists. API doc files: 644 at head, 572 in DaylightUI's pin.
- **Project constants:** `Camelot/ProjectConstants.lua` sets `WOW_PROJECT_CAMELOT = 18` and `WOW_PROJECT_ID` to it; the shared file defines only `MAINLINE` (1) and `CLASSIC` (2) (a `WOW_PROJECT_WOWLABS` file loads only for `plunderstorm`).
- **Game types and TOCs:** 62 Blizzard addons have a `Camelot` folder. `Blizzard_GarrisonUI` (mainline, exclude camelot), `Blizzard_HousingDashboard`, `Blizzard_EncounterTimeline`, `Blizzard_EncounterWarnings` (standard), `Blizzard_EncounterJournal` (standard, classic), `Blizzard_ChallengesUI` (standard, mists), `Blizzard_CooldownViewer` and `Blizzard_DamageMeter` (standard, camelot), `Blizzard_SwingTimer`, `Blizzard_Statistics`, `Blizzard_LegacySystem`, `Blizzard_Gamepad` (camelot only), `Blizzard_RestrictedAddOnEnvironment` (classic, standard, camelot), `Blizzard_Minimap` (loads `[Game]\AddonCompartment.lua` for camelot): all as stated. Installed: 86 TOCs with exactly `16001`; `BigWigs_Forever.toc` uses `AllowLoadGameType: camelot` + `ExcludeLoadGameType: standard, classic`; DaylightUI's TOC has `Category`, `IconTexture`, `AddonCompartmentFunc`.
- **warcraft.wiki.gg TOC format:** `16001` live, `16002` test; `forever` is an alias of `camelot`, which "may be changed to Forever"; `ExcludeLoadGameType` added in 12.0.0; unrecognised game types satisfy `AllowLoadGameType`; Forever "includes all Modern changes up to 12.1.5".
- **API docs:** `GetBuildInfo` 4th return is `interfaceVersion`; string, table and math extension lists exact; `C_EncodingUtil` has the 10 listed functions; `FrameScript` documents every secret helper named in section 4 plus `CreateWindow`, `RunScript`, `GetCallstackHeight`, `GetErrorCallstackHeight`; `C_Secrets` has 27 functions; `Enum.AddOnRestrictionType` has exactly the six types; 74 `IsProtectedFunction` entries (73 widget methods plus `C_TooltipComparison.CompareItem`) including every method listed in section 5; 26 `SecureHooksAllowed = false`; `C_EditMode` 12 functions; `Enum.EditModeSystem` 31 values matching the list; presets Modern/Classic/Gamepad; `C_AddOnProfiler` metrics and the "enabled for all users" note; `C_SwingTimer` with `PLAYER_SWING` / `PLAYER_SWING_RANGE_UPDATE`; `C_Housing` 62 and `C_EncounterTimeline` 34 functions; `ADDON_ACTION_BLOCKED` payload field named `isTainted`; `SecretReturns` functions (`Unit` 15) and the per-family predicate counts for auras, cooldowns, stats, chat lockdown and the damage meter; `FrameStrata` secret aspect present, no `Quantity` tag.
- **Blizzard code:** `AddLuaErrorHandler` asserts `issecure()`; the Lua error handler checks `canaccessvalue` before logging; the Mainline `ADDON_ACTION_BLOCKED` handler (loaded on Forever through `[Family]`) shows the blocked message; `EventRegistry` fires `EditMode.Enter`, `EditMode.Exit`, `EditMode.SavedLayouts`; Settings and `MenuUtil` functions exist where stated; `UIDropDownMenu` still loads; `ReloadUI` is in `InterfaceUtil.lua`; usage counts for `bit` (317), `setfenv` (8), `getfenv` (4), `loadstring`, `newproxy`, `coroutine`; no `os.*` or `debug.*` calls.
- **Client logs:** `taint.log` has 41 "boolean test on a secret value" lines and about 2,700 "while reading" lines; `EditMode.log` records account Edit Mode data loading.
- **Web sources:** Wikipedia dates (announce 2026-09-12, beta 2026-09-17, launch 2026-11-04, Hardcore 2027-02-04); wowforevertierlist.com (2026-09-15 statement, 1,041 globals, 70170, Cooldown Manager off by default); forevermeta.me (`_Forever` alias 2026-10-08, GUID obfuscation 2026-10-16, beta end 2026-10-21 at 70450, WeakAuras-fork combat-log triggers); wowforeverguides.com (secure snippets failed on 69913; compartment called unconfirmed); warcraft.wiki.gg Secret Values (allowed and forbidden operations, `SetToDefaults`, the six forcing CVars) and Patch 12.0.0 page (SavedVariables secrets become `nil`; `C_Secrets` etc. on Dec 8; calculator in Beta 5; whitelist dates); Blizzard's article is signed by Ion Hazzikostas.

Corrected (each marked "(corrected in verification)" or "(added in verification)" in place):

1. Section 4, argument tags: 3,686 / 176 / 92 functions (`AllowedWhenUntainted` / `AllowedWhenTainted` / `NotAllowed`), not 3,420 / 144 / 48.
2. Section 4, predicate table: `SecretWhenUnitPowerRestricted` applies to any unit, the player included, per power type unless flagged never-secret; it was grouped with the "unit not player-controlled" rule. Summary and the section 9 unit-frame row now mention power.
3. Section 4, combat log: `C_CombatLogInternal` is not shown as restricted in the docs (`Environment = "All"`, no flag); only `C_CombatLogSecure` is `SecureOnly`. Added the deprecation-shim detail and `C_CombatLog.IsCombatLogRestricted`.
4. Section 4, auras: the `UNIT_AURA` event is tagged `SecretWhenAurasRestricted` on Forever; only aura instance IDs (and the `GetUnitAuraInstanceIDs` list) are documented non-secret.
5. Section 4, evidence: all 41 secret-value taint lines blame DaylightUI, not "installed addons" in general; DaylightUI calls `issecretvalue` 136 times in addon code (about 290 only when its tests are counted).
6. Section 1: 14 builds from 2026-11-02 to 2026-12-14, not 11.
7. Section 2: 18 TOCs list `16001` among several numbers, not "about 15".
8. Section 3: `strsplittable` and `issecurevariable` have no uses in Forever's UI code and are not in its API docs, so "verified by usage counts" did not hold for them.

Still unverified (no change made; each needs an in-game test or a primary source):

- Everything already marked unverified in the note (contents of `debug`, `os` being `nil`, `require` / `string.dump` absence, the forcing CVars on Forever, per-spell never-secret flags, `CreateWindow` for addons, LibEditMode taint, secure snippets on live).
- The 2025 year of Blizzard's "Combat Philosophy" article: the page shows "November 13th" with no year.
- The wiki's 12.1.7 / 12.2.0 tags used in the "Exact API level check" row; the retail 12.2.0 claims in section 9.
- The Blizzard Discord statement of 2026-09-15 is only known second-hand (two community sites agree).
- Whether the combat log is closed in every state or only while `C_CombatLog.IsCombatLogRestricted()` is true, and what `C_CombatLogInternal.GetCurrentEventInfo` returns to addon code.
- Blizzard's exact wording for `SecretWhenUnitIdentityRestricted` ("isn't player-controlled or in the party/raid") is ambiguous about whether either condition alone makes a unit non-secret; test with a party member that is not player-controlled (for example a follower NPC) and an enemy player.
- Taint propagation details, `securecallfunction` error behaviour and LibStub naming in taint reports (community knowledge, not re-checked).
