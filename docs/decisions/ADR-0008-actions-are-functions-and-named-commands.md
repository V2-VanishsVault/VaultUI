# ADR-0008: Component actions are functions and named commands, never code strings

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner
- **Related:** ADR-0012, ADR-0013, [research 05](../research/05-shadcn-base-ui.md), [research 12](../research/12-plugin-architecture-lua.md), [research 15](../research/15-standardui-prior-art-review.md)

## Context

The brief's example: a button takes an "action" prop; the styling AddOn passes `goHere()` "or even raw Lua", and it runs on click, with the trigger passed as part of the prop.

In Lua terms:

- A **function value** (a closure) is the same as passing a function to `addEventListener` in JavaScript. It keeps access to its local variables, tooling can check it, and its errors point at real code.
- **Raw Lua** means a code string compiled at runtime with `loadstring`, the equivalent of `eval()`. It runs with the full rights of the AddOn that compiles it, errors only when clicked, and is invisible to luacheck and the language server. Worse, profiles are shared as import strings, so code strings in profiles become a way to ship code to other players. WeakAuras-style code boxes have been used to steal gold this way.
- The **trigger** is a script handler: `OnClick`, `OnEnter`, `OnValueChanged`. In WoW, a game "event" is something else (`RegisterEvent("PLAYER_LOGIN")`).
- Casting a spell, using an item or targeting cannot run from addon Lua at all. Those must be **secure actions**: attributes on a secure button, set out of combat.

## Decision

Behaviour props take one of three forms, and nothing else:

1. **A callback (function).** Prop names follow Base UI: `on` plus the trigger, for example `onClick`, `onValueChange`, `onOpenChange`. Every callback receives `(widget, details)`. Controlled and uncontrolled state follow Base UI: `value` / `defaultValue` / `onValueChange`.

   ```lua
   VCL.Button(parent, { label = "Bags", onClick = function(button, details) ToggleAllBags() end })
   ```

2. **A named command (data).** A table naming a registered command plus arguments. Safe to store in profiles and import strings, because it contains no code. The prop name is still the trigger, so "the trigger is part of the prop":

   ```lua
   VCL.Button(parent, { label = "Settings", onClick = { command = "vaultui.openSettings", args = { page = "unitframes" } } })
   ```

   Commands live in a registry in VaultComponentsLib. VaultUI and plugins register them with ids prefixed by their owner (`vaultui.`, `myplugin.`). An unknown command leaves the control disabled and logs one warning.

3. **A secure action (attributes).** Only on secure components (`VCL.SecureButton`): `secureAction = { type = "spell", spell = "Fireball" }` and the other secure types (`item`, `macro`, `target`, ...). Validated at creation, set out of combat, locked in combat.

No shipped code calls `loadstring`, `RunScript` or `setfenv`. CI fails if any appears outside a reviewed allowlist.

## Consequences

- Styling AddOns and plugins get the same power as before (any function), with real errors and tooling support.
- Players and shared profiles can only trigger commands someone deliberately registered.
- An opt-in power-user snippet box (a restricted environment with an import warning) remains possible later; it needs its own ADR and is not planned for v1.

## Alternatives considered

- **Opt-in Lua snippets later:** same v1, plus a sandboxed snippet feature planned. Deferred; it can still come back through a new ADR.
- **Raw Lua strings as described in the brief:** rejected for the safety and debugging reasons above.
