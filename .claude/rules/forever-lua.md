---
paths:
  - "**/*.lua"
  - "**/*.toc"
  - "**/*.xml"
---

# WoW: Forever rules for Lua, TOC and XML files

These rules apply to every AddOn, test and tool file in Lua, `.toc` or XML. They are our own summary of research notes 01, 08, 09 and 10 and of ADR-0004, ADR-0005, ADR-0008, ADR-0012 and ADR-0016, checked against Blizzard's Forever API docs at the pinned build. For background, wowforeverguides.com has a good developer guide and prompt library (<https://wowforeverguides.com/addons>, <https://wowforeverguides.com/addons/ai-prompts>); read it, never copy from it (ADR-0009). When a rule here and an ADR disagree, the ADR wins: tell the owner so this file gets fixed.

## The platform

- WoW: Forever runs Classic content on the modern client: client 1.60.1, Interface `16001`, game type `camelot`, roughly the retail 12.1.5 API with Midnight's restrictions. Write modern, retail-style code. Classic-era code and APIs usually fail.
- Being in Blizzard's API docs does not mean a feature runs on Forever: some retail systems (housing, the encounter timeline) are documented but their UI never loads. Being missing from the docs does not mean an API is gone: mixins, templates and FrameXML functions are not documented there.
- **Check every API before you use it:** `bun run api <name>`, and `bun run api:grep <pattern>` for what the docs do not cover (the `wow-api-lookup` skill). Never rely on memory, retail wikis or Classic examples.

## Lua 5.1 only

The game runs its own Lua 5.1. Our tools run LuaJIT, which accepts more, and luacheck accepts some Lua 5.2+ syntax too. These load fine in tests and then fail in the game:

| Not in Lua 5.1 | Write instead |
| --- | --- |
| `goto` and `::label::` (Lua 5.1 has no `continue` either) | An `if` around the loop body, or a helper function that returns early |
| `a // b` (integer division) | `math.floor(a / b)` |
| `&`, `\|`, `~`, `<<`, `>>` | `bit.band`, `bit.bor`, `bit.bxor`, `bit.lshift`, `bit.rshift` |
| `1LL`, `1ULL` (LuaJIT integer literals) | Plain numbers; every Lua 5.1 number is a double |
| `_ENV`, `require`, `dofile`, `loadfile`, `io`, `os` | The `.toc` file list is the load order; share state through `ns`. `date()` and `time()` are globals |

The Claude Code hook runs `bun scripts/lua-parse.ts` on every Lua file you edit; CI runs a real Lua 5.1 parser.

## Every Lua file

- Start with a short comment saying what the file is and anything a reader must know before changing it.
- Then `local addonName, ns = ...`: the game passes every file of an AddOn its folder name and a private table shared by that AddOn's files (its module scope). Write `local _, ns = ...` when the name is unused, so luacheck stays quiet. VaultComponentsLib files then add `local VCL = ns.VCL` and `if not VCL then return end`.
- Always write `local`. A missing `local` creates a global, which other AddOns can read and overwrite, and which can spread taint.
- **No new globals** except the documented ones: `VaultUI` (ADR-0012), each AddOn's SavedVariables table named in its `.toc` (for example `LightningBugDB`), the `SLASH_<NAME>1` and `SlashCmdList` entries of its slash commands, and `LibStub` from the embedded library. Anything else needs an ADR and an entry in `.luacheckrc`.
- Never read or write SavedVariables at file scope. They exist from the AddOn's own `ADDON_LOADED` event and are written on `/reload` and logout. Secret values are never saved: they turn into `nil`.
  - The one exception is an AddOn whose `.toc` sets `## LoadSavedVariablesFirst: 1` and whose `ADDON_LOADED` handler still adopts a table that arrives late. Today that is Lightning Bug (`Store.Load` at file scope, `Store.Adopt` at `ADDON_LOADED`). Whether Forever honours that field is a Phase 1 probe (PLAN.md); do not "fix" this code, and do not copy the pattern elsewhere without an ADR.

## Use the modern APIs

| Need | Use | Never |
| --- | --- | --- |
| AddOn state and `.toc` metadata | `C_AddOns.*` (`IsAddOnLoaded`, `GetAddOnMetadata`, `GetAddOnInfo`) | The old globals of the same names |
| Delay or repeat work | `C_Timer.After` (returns nothing), `C_Timer.NewTimer` and `C_Timer.NewTicker` (return a handle you can `:Cancel()`) | An `OnUpdate` script that counts time |
| An entry in the game's Options window | The Settings API: `Settings.RegisterCanvasLayoutCategory` or `Settings.RegisterVerticalLayoutCategory`, then `Settings.RegisterAddOnCategory` | `InterfaceOptions_AddCategory` and the old options frame |
| Selects and dropdowns in our own UI | `VCL.Select`, which draws its own popup list so each option can have its own font and our theme (ADR-0054) | Blizzard's Menu for a Select; `UIDropDownMenu` (it still loads, but it is old and spreads taint) |
| Context menus on Blizzard's objects | The Menu API: `MenuUtil.CreateContextMenu`, `MenuUtil.CreateButtonMenu`, only called, never written onto | `UIDropDownMenu` |
| Spell and item data | `C_Spell.*`, `C_Item.*`; handle `nil` until the data has loaded | `GetSpellInfo`, `GetItemInfo` |
| JSON, Base64, compression | `C_EncodingUtil` | Hand-written encoders |
| Copy text for the player | A read-only, highlighted EditBox with a "press Ctrl+C" prompt | `CopyToClipboard` (secure code only) |

`C_AddOns.GetAddOnMetadata` can raise an error for an AddOn that does not exist (research 02), so wrap uncertain lookups in `pcall`.

## Events and performance

- Game **events** (`RegisterEvent("PLAYER_LOGIN")`) are not widget **scripts** (`OnClick`, `OnShow`). One event frame per module, with a handler table keyed by event name; in VaultUI, the kernel's event frame.
- No `OnUpdate` script per widget: it runs every rendered frame. Use events, `C_Timer`, AnimationGroups, or the one shared ticker.
- Coalesce bursty events (`UNIT_AURA` and friends) with `C_Timer.After(0, ...)`. Do not allocate tables in hot paths; reuse them, or pool frames.

## Secret values (ADR-0016)

A **secret value** is combat data the game lets AddOn code hold and display but not read. On Forever, health values are always secret (even out of combat); `UnitPower` is secret for every unit, the player included, unless that power type is flagged never-secret; auras, cooldowns and the `UNIT_AURA` payload are secret under combat, encounter, keystone and PvP restrictions; other units' casts and identities are secret under restrictions; error messages can be secret; the combat log is closed to AddOns.

- **Never** compare one (`<`, `>`, `==`, `~=`), do arithmetic on it, concatenate it, take its length (`#`), index it, use it as a table key, or test a secret boolean in an `if`. Comparing a secret with `nil` is disputed between sources; treat it as not allowed until the Phase 1 probe settles it.
- **Never measure** a part that may show a secret (string width, text height) without checking `IsAnchoringSecret` and `issecretvalue` first. A secret spreads: secret text makes the font string's measurements secret.
- **Display** secrets only through setters that accept them, such as `StatusBar:SetValue`, `FontString:SetText`, `Cooldown:SetCooldownFromDurationObject`, `SetAlphaFromBoolean` and `SetVertexColorFromBoolean`; color by value with curves; format with `AbbreviateNumbers` and Blizzard's formatter objects. Whether a setter accepts secrets depends on the widget type (`SetText` accepts them on a FontString and refuses them on a Button), so check it with `bun run api`.
- Check with `issecretvalue(v)` before any logic on game data, and fall back when it is secret. Ask first with the `C_Secrets.Should...` predicates where one exists.
- All secret handling goes through `VaultComponentsLib/Core/Secrets.lua`. Lightning Bug keeps its own checks because it may not depend on the library (ADR-0014).
- Some new Lua helpers refuse secrets from AddOn code (`table.contains`, `table.count`); they are not secret-safe.

Custom aura timers, "color by cast" and combat-log features are not doable on Forever. Say so instead of trying.

## Combat lockdown

During combat, AddOn code cannot change **protected frames**: frames built from a `Secure*Template`, action buttons, unit frames, and frames anchored to or parenting them. The blocked calls include `SetPoint`, `ClearAllPoints`, `SetSize`, `SetScale`, `Show`, `Hide`, `SetShown`, `SetParent`, `SetFrameStrata`, `SetFrameLevel`, `EnableMouse` and attribute changes.

- Check `InCombatLockdown()`. Queue the change with the shared combat queue in `VaultComponentsLib/Core/Combat.lua`: work that waits for `PLAYER_REGEN_ENABLED`, or for `ADDON_RESTRICTION_STATE_CHANGED` to report that a restriction ended.
- Create and configure secure frames out of combat only (at load, on login, or when a setting changes).
- A blocked call is not a Lua error: the game fires `ADDON_ACTION_BLOCKED` and blames the AddOn. `pcall` does not help.
- Never anchor a protected frame to one of our non-protected frames.

## Taint and hooks

**Taint** marks code and data as coming from an AddOn. When Blizzard's secure code reads something an AddOn wrote, it becomes tainted and its protected calls get blocked.

1. Post-hook Blizzard code only: `hooksecurefunc("GlobalFunction", fn)` or `frame:HookScript("OnShow", fn)`. Never replace a Blizzard function or method, and never `SetScript` on a Blizzard frame.
2. Post-hooks on global functions are fine. A post-hook on a frame's method (`hooksecurefunc(frame, "SetPoint", fn)`) needs a `hook-reason:` comment on the same line or the line above, giving the reason and the in-game check that passed. `bun run lint:forbidden` enforces the comment.
3. In VaultUI only the kernel hooks Blizzard code, once per function (ADR-0012). VaultComponentsLib never hooks Blizzard code (ADR-0013).
4. Never write fields onto Blizzard frames or into Blizzard's shared tables (`UIPanelWindows`, `StaticPopupDialogs`, global font objects). Keep per-frame state in our own weak-keyed table, `setmetatable({}, { __mode = "k" })`, the Lua version of a `WeakMap`.
5. Call `frame:IsForbidden()` before touching any frame we did not create. Forbidden nameplates are never touched.
6. Hide Blizzard art with `SetAlpha(0)`, not `Hide()`. Park whole Blizzard frames (reparent to a hidden parent, unregister their events) out of combat only (ADR-0005).
7. Never move an Edit Mode system with `SetPoint`, and never register frames with `EditModeManagerFrame` (ADR-0015).
8. No `loadstring`, `RunScript`, `setfenv` or `getfenv`, and no `## AllowAddOnTableAccess` (ADR-0008, ADR-0012). `bun run lint:forbidden` fails on them outside its reviewed allowlist.

## TOC files

The `.toc` file is the AddOn's manifest, the closest thing to a `package.json`: metadata, dependencies, SavedVariables and the file load order. Lines starting `##` are fields; lines starting with a single `#` are comments.

```text
## Interface: 16001
## Title: Lightning Bug
## Notes: Catches Lua errors and shows them behind a glowing bug button.
## Author: <author>
## Category: <category>
## IconTexture: Interface\AddOns\!LightningBug\Media\<icon>
# x-release-please-start-version
## Version: 0.1.0
# x-release-please-end
## SavedVariables: LightningBugDB
```

- One plain `.toc` per AddOn (`VaultUI.toc`, no `_Forever` suffix) with exactly `## Interface: 16001` (ADR-0004).
- `## Title`, `## Notes`, `## Author`, `## Category` and `## IconTexture` are always present (`bun run check:addons` checks them).
- The `## Version:` line sits between `# x-release-please-start-version` and `# x-release-please-end`. Only release-please changes it; it must match the AddOn's `Version.lua` (`bun run check:addons`).
- `## Dependencies:` loads another AddOn first and refuses to load without it. `## OptionalDeps:` only changes load order, but it does change it: the listed AddOn loads first, so its load errors happen before ours. That is why Lightning Bug lists no OptionalDeps at all (ADR-0020, ADR-0022). Our own custom fields start with `## X-` (for example `## X-VaultUI-Plugin: 1`).
- Every listed file must exist; the list order is the load order.

## XML

Prefer frames built in Lua with mixins. Use XML only where a template is needed, for example a template that secure code or other AddOns inherit. Every rule above applies to XML scripts too.

## Before calling it done

The Claude Code hook checks each Lua file you edit. Run `bun run check` before a commit. What only the game can show (looks, taint, combat behaviour, real secret values) goes into an in-game checklist for the owner (the `in-game-smoke-test` skill).
