# ADR-0071: One part model, a frozen key grammar and the contract 0.9 merges

- **Status:** Accepted
- **Date:** 2026-12-21
- **Decided by:** Owner (the approved spec), agent (the details, reversible)
- **Related:** [frames-and-windows.md](../plan/frames-and-windows.md) (the spec; this is its phase F0), [ADR-0013](ADR-0013-design-system-tokens-recipes-and-contracts.md), [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md), [ADR-0070](ADR-0070-our-own-unlock-mode-first-edit-mode-overlays-after-probes.md)

## Context

The owner approved [frames-and-windows.md](../plan/frames-and-windows.md), the spec for shaped frames, windows and a theme model. Every later phase (shapes, `VCL.Window`, the theme record, the theme editor, the HUD frames) names parts of components. ADR-0070 asked for stable part keys before any styling work, because saved themes and positions will refer to them and cannot be renamed later without breaking players' saved data.

Phase F0 lays that ground and changes no look. Before it:

- A **recipe** (ADR-0013) named its parts (`root`, `label`, `hoverFace`), but nothing listed them. A theme author had to read Lua to find a part's name, kind or states.
- The resolver replaced a part's whole `frame` table at each step. A state that only wanted another frame color had to repeat the width.
- `layers` lists always replaced each other, so a theme could not change one layer of a recipe's stack.
- `mask` named a texture mask. The spec's `shape` field (section 3.7) describes the outline in words (corners, ends) instead, and takes over that job in phase F2.
- Contract 0.8 had a type alias named `VCL.Parts` (a map of part names to fields). The spec needs `VCL.Parts` as a function.

ADR-0034 sets the deprecation rules: at least 6 months or two minor versions after notice, whichever is longer, with a ledger entry.

## Decision

We will publish contract 0.9 of VaultComponentsLib with these parts, and nothing from later phases.

1. **Part declarations.** We will add `Core/Parts.lua`. Each `Styles/Base/<Name>.lua` ends with `ns.Parts.Declare(name, parts)`. Every part gets a `kind` (`box`, `text`, `icon`, `bar`, `slot` or `line`), a `label` (default: the key), the single `states` it can be themed in (in the library's state order), the `fields` a theme may set (defaults per kind), and an optional `edge` (`top`, `right`, `bottom`, `left`). We declare all 13 components, TabsTrigger and SelectItem included, with the keys today's recipes use. Slider's `thumbCenter` is declared too, though Base does not draw it.
2. **`VCL.Parts(scope)`** returns a new copy of a component's declarations. A narrowed scope (`Button[ghost]`) returns its component's parts when the value is one of the component's `variant` axis values; `Button[bogus]` and `Text[2xl]` (`2xl` is a `size`) return nil. An element key or an unknown name returns nil.
3. **The key grammar is frozen.** Part keys are lower camel case, `^[a-z][a-zA-Z0-9]*$`. Element keys are dotted camel case with at least two segments (`vaultui.window`). A path is `<scope>/<part>` with exactly one `/`. A scope is a component name (`^[A-Z][a-zA-Z0-9]*$`), optionally narrowed by one value of its `variant` axis in brackets (`Text[heading]`, `Button[outline-neutral]`), or an element key. `Declare` checks every key. A bad key, kind or non-table part is refused; an unknown state, field kind or edge is dropped. Each problem is reported once per message through the library's error handler (`ns.Report`). The library has no developer mode yet (PLAN Phase 8), so the report is not gated on one; Base's own declarations are clean, so players see nothing.
4. **Merges, changed in contract 0.9.**
   - `frame` merges field by field, like `border`. `false` still removes it, and a table after `false` starts again.
   - A `layers` list merges by key when every entry of both lists has a `key`. An entry with a known key merges field by field in place (a shallow merge of the entry), new keys go to the end in the later list's order, and the earlier list's entries are never changed. If either list has an entry without a key, the later list replaces the earlier one, as in 0.8. An empty list and `false` clear. `replace = true` on the later list replaces it even when both are keyed. `replace = false` is the same as no flag. The flag stays on the resolved list, and a keyed list merged into a list with the flag keeps it, so it still replaces at the next step (a child style's keyed tweak to a parent's replacing list does not undo the replacement); the painter reads only the array part. A merged entry is cached by its two source entries, so the same inputs give the same table and the painter's skip-unchanged check, which compares by identity, still holds.
5. **New fields, since contract 0.9.** `shape` (a preset name from `tokens.shape`, or a table with `preset`, `corners`, `ends` and `exact`), `glow` and a table `texture` merge field by field. A string `shape`, or a table that names a `preset`, replaces the earlier shape. `texture` has no shorthand: a string stays a string and replaces, which keeps the Separator's `texture = "edge-glow"` halo as it was. Sub-tables replace whole, except these, which merge one level further: `shape.corners` by corner (an earlier single value stands for all four; a later single value replaces), `shape.ends` by side and each side field by field, and `glow.inner` and `glow.outer` field by field, so a later step that changes one corner or one glow colour keeps the rest. Only a string names a shape preset; a `shape` that is a number or `true` is ignored and the earlier shape kept. These fields are resolved only; `shape` is drawn from phase F2 and `glow` from phase F3.
6. **`shape` as a host prop and a lock.** `shape` joins `radius`, `border` and `shadow` as a host prop merged into the surface part at step 6. `lock.shape` takes the same values as the other locks. Under `"scale"`, a shape is allowed only as a preset name or a table with no raw numbers in it, so a host can pick token sizes but not set its own. `lock.parts = "scale"` applies the same rule to a `shape` or `glow` table in the `parts` prop, so the two paths agree.
7. **Token scales.** `shape`, `cut` and `depth` join the default tokens as empty tables, ready for themes and later phases.
8. **ButtonFace** gives the hover face and the ripple the root's `shape`, beside `radius` and `mask`, so they will follow the outline once shapes are drawn, and the root frame's width as their inset (spec section 2.4). The hover face keeps its own frame colour and takes the root frame's width; the ripple's inset was already the root frame's width. Base's hover face width equals the root's, so nothing looks different.
9. **The contract.** `contracts/VaultComponentsLib.lua` and every `contracts/Components/*.lua` say contract 0.9 in their header, mark each addition "since contract 0.9" and each changed merge "changed in contract 0.9". The type alias `VCL.Parts` is renamed `VCL.PartMap`; it is a type name only, so no code changes for consumers.
10. **`mask` is deprecated** in favour of `shape`: the notice is in contract 0.9 and in `contracts/Deprecations.lua`, a new ledger file. ADR-0034's support window is measured from a working replacement, not from the notice: `shape` is resolved but not drawn in 0.9, so an author cannot migrate yet. The window is therefore at least two minors and six months after the contract that first draws `shape` (phase F2). The ledger holds provisional floors, 2027-12-31 and contract 0.12, and a `windowFrom` field saying so; F2 sets both to at least its own minor plus two and its release date plus six months, and may only move them later. Until F2 the contract tells authors to keep using `mask`. The run-time alias waits for F2 too: making `mask` an alias now would change what the resolver returns. The run-time notice waits for the developer mode of PLAN Phase 8. The `guide` is a placeholder until F2 writes the migration guide for vanishsvault.com/learn (ADR-0036). LuaLS cannot mark one `@field` of a class `---@deprecated`, so the contract carries a `-- @deprecated VCL.PartFields.mask` tag line beside the field list; the ADR-0034 check matches that line to the ledger's `item`.
11. **No look changes, proved by a snapshot.** `tests/lib/resolve_snapshot.lua` resolves every component, every variant combination, the single states, pairs and compound states, and a set of host props, under Base and under the VaultUI style in both modes. It also walks every widget of the VaultUI window. The fixture was written from contract 0.8's resolver before any code changed, and the specs compare against it.
12. **VaultUI stays on contract 0.8** (`ns.VCL_CONTRACT`). It uses none of the additions, and the snapshot shows its window resolves as before. It moves to 0.9 with its first use of a 0.9 addition.

## Consequences

- Theme authors, the theme editor and later phases get one list of parts, with kinds and states, from code instead of from reading recipes.
- Keys can no longer change freely. Renaming a part after 0.9 is a breaking change under ADR-0034, with an alias and a ledger entry.
- A state or theme can change one frame field or one keyed layer. Recipes that want a whole frame still write both fields.
- A new component must declare its parts; `parts_spec.lua` fails when a recipe part or a state it styles is not declared.
- Any change to how a look resolves now fails `snapshot_spec.lua` or VaultUI's `window_snapshot_spec.lua`. A change that is meant must write the fixture again (`luajit tests/lib/resolve_snapshot.lua --write`) and say why.
- Still to do: the run-time `mask` alias, the migration guide and the final window dates (F2), the developer-mode notice (Phase 8), and a CI check of the ledger's dates and its `@deprecated` tag lines (ADR-0034).
- In game: the owner runs the "Part model and contract 0.9" checklist in [in-game-smoke.md](../agents/in-game-smoke.md). Nothing should look different, and Lightning Bug should stay quiet.

## Alternatives considered

- **Declare parts in the component files.** Rejected: the recipe and its declaration would drift apart. Beside the recipe, the spec checks them against each other.
- **Keep the merges and add new field names.** Rejected: every theme would have to repeat whole frames and layer stacks, and the spec's theme record depends on keyed merges.
- **Keyed layers merged deeply.** Rejected for now: a shallow merge of each entry is easy to explain and enough for every case in the spec. A deep merge can come later without breaking this one.
- **Strip `replace` from the resolved list.** Tried first, and rejected: a style chain merges recipes before instances, so a stripped flag stopped replacing at the next step.
- **A string `texture` shorthand** (`texture = "noise"` becoming `{ name = "noise" }`). Rejected: it would change the Separator halo's resolved value and so break "no visual change".
- **Make `mask` a working alias now.** Rejected for F0: it changes resolved output before anything draws `shape`.
- **Report bad keys only in developer mode.** Not possible yet: the library has no developer mode. Reports go through the error handler, once per message.
- **Move VaultUI to contract 0.9 at once.** Rejected: it would refuse to open with a library that works for it, for no gain.
