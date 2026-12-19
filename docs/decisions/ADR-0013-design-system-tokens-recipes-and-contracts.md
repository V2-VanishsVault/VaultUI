# ADR-0013: VaultComponentsLib's design system: Tailwind-style tokens, cva-style recipes, StandardUI contracts

- **Status:** Superseded by ADR-0023
- **Date:** 2026-12-17
- **Decided by:** Agent, within the owner's brief (reversible until contract 1.0)
- **Related:** ADR-0006, ADR-0008, ADR-0016, [research 05](../research/05-shadcn-base-ui.md), [research 07](../research/07-tailwind-design-tokens.md), [research 08](../research/08-wow-rendering-capabilities.md), [research 15](../research/15-standardui-prior-art-review.md)

## Context

The brief: VaultComponentsLib provides every Blizzard UI component and more, designed like shadcn/ui on Base UI, with Tailwind-style color, component and action systems; components take props that let a styling AddOn set their look.

WoW has no CSS, no cascade and no classes. A "style" must be a Lua table that code applies with widget calls (`SetColorTexture`, `SetGradient`, `SetVertexColor`, `SetTextureSliceMargins`, animation groups). Tailwind has no "action system"; its nearest idea is state variants such as `hover:` and `data-[state=open]:`.

The owner's StandardUI draft (SPEC plus LuaLS contracts) already has this model: tokens, scales, parts, slots, states, recipes, renderers and a lock policy. Research 15 found it fits the brief, needs re-aiming rather than rewriting, and has two ordering bugs.

## Decision

**Evolve StandardUI into VaultComponentsLib.** Import its contracts as contract 0.1, renamed: LibStub `VaultComponentsLib-1.0`, types `VCL.*`, slash command `/vcl`. Forever only (ADR-0004). The library ships one built-in style, **Base** (neutral); VaultUI's look ships in VaultUI.

**Contracts first.** LuaLS `---@meta` files (Lua's equivalent of TypeScript `.d.ts` files) are the source of truth for the public API. A change starts with the contract; a breaking change needs an ADR.

**Tokens (Tailwind-style namespaces):**

- `color`: a palette with Tailwind's 50 to 950 steps, defined in OKLCH and converted to sRGB once at load (or at build time), plus shadcn-style semantic tokens: `background`, `foreground`, `card`, `popover`, `primary`, `secondary`, `muted`, `accent`, `destructive`, `border`, `input`, `ring`, each with a `-foreground` pair. References look like `$primary` and `$primary/50` (alpha).
- `space`, `size`, `radius`, `borderWidth`, `fontSize`, `fontWeight`, `shadow`, `opacity`, `duration`, `ease`, `z` (frame strata and levels).
- `radius` uses fixed steps (`none`, `xs`, `sm`, `md`, `lg`, `xl`, `2xl`, `full`), not arbitrary values. Steps make one-texture rounded surfaces possible, with art generated at build time per step.
- Modes: `dark` is the default; `light` is optional.

**Recipes (cva names, so they read like shadcn code):**

```lua
recipe = {
  base = { root = { bg = "$primary", fg = "$primary-foreground", radius = "md" } },
  variants = {
    variant = { outline = { root = { bg = "transparent", border = { color = "$border" } } } },
    size = { sm = { root = { height = 28 } }, lg = { root = { height = 40 } } },
  },
  defaultVariants = { variant = "default", size = "md" },
  compoundVariants = { { when = { variant = "outline", size = "sm" }, root = { borderWidth = 1 } } },
  states = { hover = { root = { bg = "$primary/90" } }, disabled = { root = { opacity = 0.5 } } },
}
```

State names follow Base UI's state flags: `hover`, `pressed`, `focused`, `disabled`, `open`, `checked`, `selected`, `invalid`, `readonly`, `highlighted`.

**Resolution order** (research 15, section 4.3, with both bugs fixed):

1. Library defaults (the Base recipe).
2. Inherited styles, outermost first.
3. This style's `base`.
4. Variants, one axis at a time, in declared order.
5. Compound variants that mention only props.
6. Host shape props on the surface part (normalised to table form), unless locked.
7. Single states, in a fixed order.
8. State combinations and compound variants that mention states, fewer conditions first.
9. Instance `parts` overrides, unless locked.

Shorthand values are normalised to table form before merging (`border = "thick"` becomes `{ width = "thick" }`), so every merge is field by field.

**Styles.** A style is tokens plus recipes plus renderers. VaultUI registers the global style. A host AddOn may register a fallback style that applies only when no global style exists. Locks (`open`, `scale`, `fixed`) let a component author limit what styles may change.

**Performance.** Recipes compile once per (style, mode, component, variant set); states are cached by bitmask; unchanged setters are skipped; restyles are coalesced to one per frame.

**Rendering.** Renderers run in `pcall`, forward errors to `geterrorhandler()`, and a renderer that fails 3 times is disabled for the session. Rounded surfaces use one sliced texture per radius step by default, with the quarter-disc pieces technique as a fallback, after the Lab confirms both in game (ADR-0017).

**Scope of the library.** Generic components (Surface, Text, Icon, Button, Input, Select, Checkbox, Switch, Slider, Tabs, Dialog, Popover, Tooltip, Menu, Toast, VirtualList, DataTable, ...) plus game kits (SecureButton, ItemSlot, AuraIcon, unit-frame parts) that VaultUI's replaced HUD needs. Components wrap Blizzard's engines (ScrollBox and DataProvider, the Menu system, LayoutFrame, pools) rather than re-implementing them. v1 layout is row and column stacks only. The library never hooks Blizzard code; VaultUI paints Blizzard frames through a `VCL:Decorate(frame, recipe)` helper.

## Consequences

- The owner can read recipes as cva code and tokens as a Tailwind config.
- Radius and shadow are token steps, not free values. A 0 to 48 radius slider is not offered.
- Diagonal or radial gradients, blur and shaders are not possible (research 08); only two-color horizontal or vertical gradients, multi-stop by segments.
- The resolver is the hottest code in the suite and needs benchmarks from the first version.

## Alternatives considered

- **StandardUI's own key names (`compound`, `defaults`):** fine, but less familiar to a shadcn developer than cva's names.
- **Free radius values:** need the quarter-disc technique everywhere (28 regions per card).
- **A new design from scratch:** throws away a model that already fits.
