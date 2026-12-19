---
name: wow-api-lookup
description: "Check a WoW Forever game API against Blizzard's pinned API docs with this repo's lookup tool (bun run api). Answers whether a function, event, enum or widget method exists on Forever (Interface 16001), its arguments and returns, when its values are secret, and whether it accepts secret arguments from AddOn code. Use before writing or reviewing any call to a C_ namespace function, Unit* function, widget method such as SetText or SetValue, game event or Blizzard global, and whenever you are not sure an API exists on Forever."
allowed-tools: Bash(bun run api *) Bash(bun run api:grep *) Bash(bun run api:fetch *)
---

# Look up a WoW: Forever API

Guessing from retail or Classic knowledge is the most common source of wrong WoW code. This repository pins one commit of Blizzard's UI source for Forever (`tools/forever-api/pin.json`) and answers API questions from it (ADR-0018).

## 1. Make sure the cache exists

The session-start facts say whether `.cache/wow-ui-source` is present and matches the pin. If it is missing or stale, run:

```sh
bun run api:fetch
```

It downloads from GitHub. If the sandbox blocks the download, ask the owner to run `bun run api:fetch` in their terminal, then carry on.

## 2. Look the name up

```sh
bun run api UnitHealth
bun run api C_Spell.GetSpellCooldown
bun run api SetText
bun run api UNIT_AURA
```

Use the exact name when you know it. A partial name lists candidates. The tool's own usage text lists its other options.

Read the answer for:

- **Does it exist on Forever?** If not, find the modern replacement (`C_AddOns`, `C_Spell`, `C_Item`, ...) before writing anything.
- **Arguments and returns**, including which ones may be `nil`.
- **Secret returns.** `SecretReturns` with no condition means always secret, in or out of combat (`UnitHealth`). `SecretWhen...` predicates name the restriction that makes it secret: combat, encounter, keystone, PvP match, auras or cooldowns restricted, unit identity restricted, and so on. `NeverSecret` and `ReturnsNeverSecret` mean never secret.
- **Secret arguments.** `SecretArguments = "AllowedWhenTainted"` accepts secrets from AddOn code. `"AllowedWhenUntainted"` refuses them from AddOn code: passing a secret raises an error. `"NotAllowed"` refuses them from everyone.
- **Widget type.** The same method can differ by type: `SetText` accepts secrets on a FontString and refuses them on a Button or EditBox. Check the type you are calling.
- **Restrictions.** `IsProtectedFunction` (blocked in combat on protected frames, or always), `HasRestrictions`, `SecureHooksAllowed = false` (cannot be hooked), `Environment = "SecureOnly"` (Blizzard code only).

## 3. When the docs say nothing

The generated docs leave out mixins, templates, Blizzard's own UI functions and Edit Mode. Search the source:

```sh
bun run api:grep 'MenuUtil.CreateContextMenu'
bun run api:grep 'AllowLoadGameType'
```

"Not documented" does not mean "missing", and "documented" does not mean "it runs on Forever": some retail systems are documented while their UI never loads. When in doubt, check the Blizzard AddOn's `.toc` for its load conditions (`AllowLoadGameType`, `ExcludeLoadGameType`; Forever's game type is `camelot`).

## 4. Report it

- Cite the pin: "Forever API docs at `<short commit>` (build `<build>`)".
- Quote the flags exactly as the docs write them, then say in plain words what they mean for our code.
- Some flags are known to look wrong (`issecretvalue` itself is flagged `AllowedWhenUntainted`). When behaviour matters and the docs are doubtful, say so and add an in-game probe to the checklist (the `in-game-smoke-test` skill).
- Never cite memory, a retail wiki page or a Classic example as proof.

For background, `.cache/wowforeverguides/` may hold the owner's local copy of wowforeverguides.com's API cheat sheet (ADR-0009). Read it for context only; never copy its text.
