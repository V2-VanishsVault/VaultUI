---
name: new-component
description: "Add a new component (widget) to VaultComponentsLib the repo's way: LuaLS contract first in contracts/Components/, then its recipe in Styles/Base/, the component file, a headless spec test, and an example on the VaultUI window's Components page (the gallery), then checks. Use when asked to create, add or build a VaultComponentsLib component such as a Checkbox, Select, Dialog, Tooltip or a game kit like AuraIcon, or when porting a component from the StandardUI draft."
argument-hint: "[ComponentName]"
---

# Add a VaultComponentsLib component

Component to add: **$ARGUMENTS**

A **component** is a widget made of Blizzard frames and regions plus a recipe that says how each part looks in each state. Props are an **options table** passed to the constructor. Read [ADR-0013](../../../docs/decisions/ADR-0013-design-system-tokens-recipes-and-contracts.md) (tokens, recipes, contracts), [ADR-0023](../../../docs/decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md) (the V2 palette and themes, which replace ADR-0013's palette parts), [ADR-0025](../../../docs/decisions/ADR-0025-opaque-state-fills-and-styles-that-follow-their-theme.md) (opaque hover and pressed fills) and [ADR-0008](../../../docs/decisions/ADR-0008-actions-are-functions-and-named-commands.md) (behaviour props) before you start.

## 0. Before writing code

- Check `docs/plan/PLAN.md` (Phase 2 lists the component order) and that the component is not already there: `ls addons/VaultComponentsLib/Components addons/VaultComponentsLib/contracts/Components`. Read section 5.1 of `docs/plan/vaultui-window.md` (the rules every contract 0.7 component follows) and one finished component of the same kind: `Switch.lua` for a control, `Text.lua` for display, `Tabs.lua` for a pooled list.
- Find the Blizzard pattern it mirrors or wraps in research note 06, and its Base UI parts and state names in research note 05. Wrap Blizzard's engines where they exist (ScrollBox and DataProvider for lists, the Menu API for context menus on Blizzard's objects, frame pools) instead of rebuilding them. Selects and dropdowns are the exception: they use `VCL.Select`, which draws its own popup (`Core/Popup.lua`) so each option can have its own font and our theme (ADR-0054); never `UIDropDownMenu`.
- Check every Blizzard API you plan to call with the `wow-api-lookup` skill.
- If the component is secure (casts, targets, uses items), it is a secure wrapper such as `SecureButton`: attributes set out of combat only.

## 1. Contract first

Write `addons/VaultComponentsLib/contracts/Components/<Name>.lua`, one file per component (contract 0.7 moved them there; ADR-0040). It starts with `---@meta` and is the public API: the Lua version of a `.d.ts` file. Copy the layout of a sibling such as `contracts/Components/Switch.lua`: the `---@class VCL.<Name>Props: VCL.CommonProps`, a comment naming the parts, states and the surface part, then the constructor and methods. The language server reads the whole folder; the game never loads it.

- Mark every new prop, method and component "Since contract X.Y". A new component raises the contract's minor version: update the version line and the summary at the top of `contracts/VaultComponentsLib.lua`, and say so in your report. Shared types (`VCL.CommonProps`, `VCL.Action`, part fields) stay in `contracts/VaultComponentsLib.lua`.
- `---@class VCL.<Name>Props` with one `---@field` per prop, marked optional with `?` where it has a default.
- Parts (the named regions and child frames a style can target), variants with their allowed values, and states. State names come from ADR-0013's list: `hover`, `pressed`, `focused`, `disabled`, `open`, `checked`, `selected`, `invalid`, `readonly`, `highlighted`.
- Behaviour props follow ADR-0008: `on<Trigger>` names (`onClick`, `onValueChange`, `onOpenChange`). Each takes a callback receiving `(widget, details)`, or a named command table `{ command = "owner.name", args = { ... } }`. Secure components take `secureAction` instead.
- The widget owns its value (ADR-0040): a player action changes the value, stores it, then calls back. Setters (`SetChecked`, `SetValue`, `SetProps`) never fire callbacks. These are not React-style controlled props; to refuse a change, set the old value back in the callback.
- Changing an existing contract in a way that breaks callers needs an ADR (the `record-decision` skill).

## 2. Recipe in the Base style

Create `addons/VaultComponentsLib/Styles/Base/<Name>.lua`. It sets `ns.BaseRecipes.<Name>`; `Styles/Base.lua` registers the Base style from that table after every recipe file has loaded, so list the new file in `VaultComponentsLib.toc` with the other `Styles\Base\*.lua` lines, before `Styles\Base.lua`. Start it with a comment on the recipe's choices and copy the guard and layout of `Styles/Base/Button.lua`, which states the rules every recipe follows. Use cva names: `base`, `variants`, `defaultVariants`, `compoundVariants` and `states`, each keyed by part. Use token references (`$primary`, `$primary-foreground`, `$border`) and token steps (`radius = "md"`), never raw colors or free radius values. Hover and pressed fills use the opaque `<role>-hover` and `<role>-pressed` tokens (`$primary-hover`, `$primary-pressed`), never a see-through fill such as `$primary/90`, which would blend with whatever is behind the widget (ADR-0025). Keep `/NN` alpha for overlays, shadows and borders. Keep it neutral: VaultUI's look ships in VaultUI.

## 3. The component file

Create `addons/VaultComponentsLib/Components/<Name>.lua` and add it to `VaultComponentsLib.toc` with the other `Components\*.lua` lines, after the components it builds on.

- Start with a short comment, then `local _, ns = ...`, `local VCL = ns.VCL`, `if not VCL then return end`.
- Validate the options table; build the parts; hand state changes to the style resolver in `Core/Style.lua` rather than calling setters for looks directly.
- Behaviour: call callbacks with `(widget, details)`; look named commands up in the registry (`Core/Commands.lua`). An unknown command leaves the control disabled and logs one warning.
- No `OnUpdate` script. Animation uses AnimationGroups or the shared ticker.
- Values that may be secret go through `Core/Secrets.lua` helpers and secret-safe setters only.
- Secure parts are created and configured out of combat; requests in combat go through `Core/Combat.lua`.
- Never hook Blizzard code from the library.
- Every font string gets a font at creation (a template such as `GameFontHighlight`, or `SetFont`); `Paint.ApplyText` then sets or clears its shadow.
- Every box part (a part with a fill, border or radius) has its own frame.
- Clear `hover` and `pressed` in `OnHide`, and reset them when a pooled frame is reused, so a widget never reopens stuck hovered or pressed.
- Icons come from `Core/Icons.lua` (line strokes, no texture files) and are sized with the `iconSize` tokens.
- Check a value that may be secret with `ns.Secrets.IsSecret(x) or x ~= nil`, never `x ~= nil` alone (`.claude/rules/forever-lua.md`).

## 4. Spec test

Add `tests/VaultComponentsLib/<name>_spec.lua` (lower case, like `switch_spec.lua`). Cover option validation, default variants, state changes (including hover and pressed cleared on hide), callbacks and named commands (including the unknown-command case), that setters fire no callback, secret labels shown without errors, and, for secure parts, that changes in combat wait for the queue. Each case must fail when the code it covers is broken: revert the fix once to prove it. The harness drives widgets with `session:drag`, `session:type` and `session:key`. Run:

```sh
luajit tests/run.lua VaultComponentsLib
```

## 5. Gallery entry

The gallery is the Components page of the VaultUI window, `addons/VaultUI/Pages/Components.lua`; `/vui gallery` opens it. Add an example of the component there with every variant, and every state through `forceStates`. Add interactive examples to `page.state.examples` so "Disable all" covers them, and report their callbacks to the "Last event" line. Extend `tests/VaultUI/pages/components_spec.lua` to match, and add any new label to the window spec's locale keys (`docs/plan/vaultui-window.md` section 8). This page is in VaultUI, so it is its own commit with the `vaultui` scope.

## 6. Finish

- Run `bun run check`, or at least `bun run lint` and `bun run test:lua`.
- Write the in-game checklist for the new component (the `in-game-smoke-test` skill).
- Update `docs/WORKLOG.md`. Record any decision you made as an ADR.
- Update the components table in `addons/VaultComponentsLib/README.md` and the layout notes in its `CLAUDE.md`.
- Suggested commits, when the owner asks for them: `feat(components): add the <Name> component`, then `feat(vaultui): show <Name> on the Components page`.
