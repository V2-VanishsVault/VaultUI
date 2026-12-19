---
name: secret-values-check
description: "Review a diff or Lua files for secret-value misuse in WoW Forever AddOn code: comparisons, arithmetic, concatenation, length, table keys, boolean tests or measurements on values from combat APIs (UnitHealth, UnitPower, auras, cooldowns, casts, unit identity, error messages), and secrets passed to setters that refuse them. Use when writing or reviewing code that reads unit, aura, cooldown, cast, threat or error data, before committing such code, or when a Lua error mentions a secret value."
---

# Check code for secret-value misuse

A **secret value** is combat data the game lets AddOn code hold and display but not read (ADR-0016). Misusing one raises a Lua error, usually only in combat or inside an instance, so it slips past tests and casual play. This check follows the data.

## 1. Collect the code

- Changes: `git diff`, `git diff --staged`, or `git diff main...HEAD` for a branch. List the changed `.lua` files.
- Read each changed function in full, not only the changed lines: a value can come from an unchanged line.

## 2. Find where possibly-secret values come from

Search the changed files for calls and events that can return secrets, for example:

- `UnitHealth`, `UnitHealthMax`, `UnitHealthPercent`, `UnitGetIncomingHeals`, `UnitGetTotalAbsorbs`, `UnitPower`, `UnitPowerMax`, `GetComboPoints`
- `C_UnitAuras.*`, `C_Spell.GetSpellCooldown`, `C_Spell.GetSpellCharges`, `C_ActionBar` cooldown calls, `C_SpellBook` cooldown calls
- `UnitCastingInfo`, `UnitChannelInfo`, `UnitName`, `UnitGUID`, `UnitClass`, threat calls, `C_TooltipInfo.*`, `C_DamageMeter.*`
- Event payloads such as `UNIT_AURA`, and the message, stack and locals an error handler receives

Run `bun run api <name>` for each one (the `wow-api-lookup` skill) and note its secret flags. Do not rely on this list alone: check anything that reads unit, combat or instance data.

## 3. Follow each value

For every possibly-secret value, follow where it is stored, passed and used. Flag:

| Misuse | Example |
| --- | --- |
| Comparison | `if hp < max`, `hp == 0`, `name ~= nil` (comparing with `nil` is disputed; flag it) |
| Arithmetic | `hp / max * 100`, `-value`, `math.floor(hp)` |
| Concatenation or hand-built strings | `"HP: " .. hp` (repo rule, ADR-0016) |
| Length, indexing, calling | `#name`, `aura.spellId` on a secret table, `t[1]` |
| Table key | `cache[name] = true`, `counts[message]` |
| Boolean test | `if isHarmful then` when the flag can be secret |
| Measuring | `GetStringWidth`, `GetTextHeight`, `GetWidth` on a part that may show a secret, without an `IsAnchoringSecret` or `issecretvalue` check |
| Wrong setter | Passing a secret to a method whose `SecretArguments` is `AllowedWhenUntainted` or `NotAllowed` for that widget type |
| Unsafe helpers | `table.contains`, `table.count` and other helpers that refuse secret arguments |
| Saving | Writing a secret into SavedVariables (it becomes `nil`) |
| Structure | `issecretvalue` checks or secret helpers outside `VaultComponentsLib/Core/Secrets.lua` (rule 7). Lightning Bug is the exception: it keeps its own checks (ADR-0014) |

## 4. What good code does

- Pass the value straight to a setter that accepts secrets: `bar:SetValue(UnitHealth(unit))`, `fontString:SetText(...)`, `cooldown:SetCooldownFromDurationObject(...)`, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`.
- Color by value with a curve object; time bars with duration objects; numbers with `AbbreviateNumbers` or Blizzard's formatter objects.
- Ask first where a predicate exists (`C_Secrets.ShouldAurasBeSecret()` and its siblings), and check `issecretvalue(v)` through the `Secrets` helpers before any logic, with a fallback for the secret case.

## 5. Report

List each finding with `file:line`, where the value came from, the misuse, why it fails, and the fix. Separate "will error" from "may error under restrictions". End with what only the game can confirm, as in-game steps: repeat the action in combat and inside an instance. The client is said to have console variables that force restriction states for testing (`addonCombatRestrictionsForced` and siblings); they are unverified on Forever, so mark them as such if you suggest them.
