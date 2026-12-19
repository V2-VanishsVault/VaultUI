# Tailwind CSS v4 principles for VaultUI tokens, colors and "actions"

Status: complete (first pass). Research date: 2026-12-17, against Tailwind CSS v4.3.5 (latest release, published 2026-11-06, per the GitHub releases API) and shadcn/ui `main`. Sections 1 to 11 describe what Tailwind and shadcn/ui do; sections 12 to 15 say what VaultComponentsLib and VaultUI should do in Lua.

> **Note, 2026-12-17:** the palette proposals below (the Tailwind palette, the 50 to 950 step sketch, and the open question about which palette to use) are superseded by [ADR-0023](../decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md). VaultComponentsLib uses the owner's V2 Color Palette, with themes from any family, and its data keeps V2's own license ([ADR-0024](../decisions/ADR-0024-v2-palette-data-keeps-its-own-license.md)). The findings about token namespaces, recipes and state variants still stand.

## Summary

- **Tailwind's real lessons are structural, not syntactic:** a small set of token namespaces, an open and overridable token set, semantic tokens layered over a palette (shadcn), and state variants that map a component's state flags to looks. The owner's StandardUI draft already has this structure; shadcn's 2026 per-style sheets confirm it. Keep it as the base for VaultComponentsLib.
- **Recipes and tokens should be Lua tables; utility strings at most optional sugar.** Parsing strings in Lua is cheap (about 5 microseconds per string in LuaJIT's interpreter, cached by the string itself), but strings in host code would put looks back into other addons, which defeats VaultUI's restyling. They also cannot be typed in LuaLS and only fail at run time. Recommended: tables canonical, strings compiled to tables (at build time for VaultUI's own styles), never called "classes" (in WoW, class means character class).
- **OKLCH works in Lua 5.1.** A tested, original sketch converts OKLCH to sRGB with CSS Color 4 binary-search gamut mapping. Its results match the hex values commonly quoted for v4 colors (from memory); Tailwind itself publishes no sRGB values for the v4 palette, and its website's hex table holds the older v3 values (corrected in verification, see section 13.3). It takes microseconds per color and about 0.6 ms for a whole 286-color palette (LuaJIT interpreter and PUC-Rio Lua 5.4 alike; slower in game, unmeasured). Precompute built-ins at build time, compute player customisations on change, never per frame.
- **WoW primitives cover most tokens, with honest gaps.** Two-stop axis-aligned gradients, layered shadows (pre-blurred sliced textures), rounded corners, rings, opacity and timed animations map well. Conic gradients, backdrop blur and drop-shadow filters do not exist. Easing has only four built-in curves; custom curves need script tweens. Combat-data-driven states must use Blizzard's secret-safe `...FromBoolean` methods.
- **"Action system" is not a Tailwind concept.** Split it into states and variants (looks, owned by the style), events and handlers (code, owned by the host), a command registry (behaviour that data and profiles can bind), and secure attributes (spells, items). Do not accept "raw Lua" strings as actions, and avoid the word "action", which WoW already uses for action bars and secure buttons.

## Scope and method

- **Question:** which Tailwind CSS v4 ideas should VaultComponentsLib (the component library) and VaultUI (the suite that styles it) borrow for colors, design tokens and interaction states, and how do they map onto WoW's Lua 5.1 and widget API?
- **Tailwind sources:** the official docs at <https://tailwindcss.com/docs> (theme, colors, states, responsive design, dark mode, custom styles, transitions, animation, upgrade guide), the v4.0 release post, and Tailwind's own default theme file (`packages/tailwindcss/theme.css` on `main`, read directly from GitHub). Values quoted below come from that file.
- **shadcn/ui and Base UI sources:** the theming docs, the Base UI flavour's component source and one of its style sheets (`apps/v4/registry/bases/base/ui/button.tsx`, `apps/v4/registry/styles/style-vega.css`), and Base UI's styling and animation handbook pages.
- **WoW sources:** Blizzard's API documentation for the Forever client (DaylightUI checkout, `tools/api.lua` and `tests/blizzard/`), Blizzard's UI source for Forever (Gethe/wow-ui-source, branch `forever`), and warcraft.wiki.gg.
- **Prior art of the owner's own:** the StandardUI draft (`~/Developer/Game Mods/StandardUI`: `docs/SPEC.md`, `contracts/Tokens.lua`, `contracts/Style.lua`), which already chose tokens, recipes and state flags. This document checks that design against Tailwind and recommends what to keep and change.
- **Code:** the Lua in this document is original and small. Nothing from Tailwind, shadcn, Blizzard or DaylightUI is copied; CSS shown is minimal illustrative syntax written for this document.

## Terms in the brief that need correcting

The brief (`docs/plan/BRIEF.md`) uses web vocabulary, which is fine as long as everyone knows what it maps to. These terms, from the brief and from the web concepts it points to, are wrong or ambiguous in Lua and WoW:

| Brief says | Problem | Use instead |
|---|---|---|
| "action system" taken from Tailwind | Tailwind has **no** actions. It styles states (`hover:`, `disabled:`, `data-[state=open]:`); it never runs code. Behaviour in shadcn/ui comes from the headless primitives (Base UI), not from Tailwind. In WoW, "action" is already a heavily used word: action bars, action slots, `SecureActionButtonTemplate` and its `type = "action"` attribute. | **State variants** for "looks different when hovered, pressed, open" and **event handlers** (`onClick`, `onOpenChange` props) for "runs code when". See section 15. |
| "trigger (for example a click)" | In Base UI, `Trigger` is a **part** (the button that opens a popover or dialog), not an event. In WeakAuras culture a "trigger" is a condition. A click is an **event**; in WoW terms the component's frame runs a **script handler** (`OnClick`, `OnEnter`), set with `SetScript` / `HookScript`. | **Event** (component-level, e.g. `"Click"`, `"OpenChange"`) and **script handler** (WoW widget level). Keep "trigger" only for the Base UI part. |
| "pass a function (or raw Lua)" | A function value (a closure) is safe and normal. "Raw Lua" means a **code string compiled at runtime** with `loadstring`. That works in WoW's Lua 5.1, but code from saved variables or another addon is an injection and taint risk, and it cannot be type-checked. | **Callback** (function value). Code strings only for an explicit "custom code" feature behind a sandbox (see section 15). |
| "props" | Correct as a design word, but there is no JSX and no re-render. A Lua "props table" is a plain table passed to a constructor; changes later go through setter methods (`button:SetText()`), and nothing re-renders by itself. | **Props table** (constructor options) plus **setters**. |
| "class strings" / "utility classes" (Tailwind's word, and this research task's; not in the brief itself) | In WoW, **class** means character class (Mage, Warrior), and "class colors" (`RAID_CLASS_COLORS`) are a token family VaultUI must offer. Calling style strings "classes" will confuse players and plugin authors. | **Utility string** or **style string**. |
| "color system ... from Tailwind" plus "component system" | Tailwind has no component system. shadcn/ui's component model comes from `cva` (class-variance-authority) recipes and Base UI primitives; the owner's StandardUI draft already models it as recipes, parts and states. | Colors and tokens: Tailwind. Variants and recipes: shadcn/`cva`. Behaviour and states: Base UI. |
| "responsive" / "dark mode" (implied by Tailwind) | WoW has no media queries, no OS color-scheme signal for addons, and frames do not reflow. | **UI scale** and **screen size** events; **token modes** (named overlays). See sections 7 and 8. |
| "gradients" (implied CSS `linear-gradient`) | WoW draws gradients per texture with two colors, vertical or horizontal only. | `Texture:SetGradient(orientation, minColor, maxColor)`. See section 14. |

## 1. Tailwind v4 theme variables

### 1.1 What a theme variable is

In v4, design tokens are CSS custom properties declared inside an `@theme { }` block. Each variable does two jobs: it becomes a normal CSS variable on `:root`, and its **namespace** (the name prefix) tells Tailwind which utility classes to generate. Declaring `--color-mint-500` makes `bg-mint-500`, `text-mint-500`, `border-mint-500` and so on exist. A variable declared in plain `:root` instead is just a CSS variable with no utilities. (Official docs, <https://tailwindcss.com/docs/theme>.)

Web-to-Lua mapping: a theme variable is a **key in a Lua token table** (`tokens.color["mint-500"]`); the namespace is the **sub-table** it lives in (`tokens.color`, `tokens.radius`). There is no cascade in WoW, so "emitted as a CSS variable on `:root`" has no direct analog; the nearest thing is a library function every component calls to resolve a token (`Lib:Color("$primary")`).

### 1.2 Namespaces

Verified in the docs page above and in the default theme file:

| Namespace | Generates | Default contents (v4.3.5 `theme.css`) |
|---|---|---|
| `--color-*` | `bg-*`, `text-*`, `border-*`, `fill-*`, `ring-*`... | 26 hues x 11 shades, plus `black`, `white` |
| `--font-*` | `font-sans`, `font-serif`, `font-mono` | system font stacks |
| `--text-*` (+ `--text-*--line-height`) | `text-xs` ... `text-9xl` | 0.75rem ... 8rem, each with a paired line height |
| `--font-weight-*` | `font-thin` ... `font-black` | 100 ... 900 |
| `--tracking-*`, `--leading-*` | letter spacing, line height | `tighter` ... `widest`, `tight` ... `loose` |
| `--breakpoint-*` | responsive variants `sm:` ... `2xl:` | 40, 48, 64, 80, 96 rem |
| `--container-*` | container query variants `@sm:`, max-width sizes | `3xs` (16rem) ... `7xl` (80rem) |
| `--spacing` | every spacing and sizing utility (`p-4`, `w-17`, `gap-2`) | one value: `0.25rem` |
| `--radius-*` | `rounded-xs` ... `rounded-4xl` | 0.125rem ... 2rem |
| `--shadow-*`, `--inset-shadow-*`, `--drop-shadow-*`, `--text-shadow-*` | `shadow-md`, `inset-shadow-sm`, `drop-shadow-lg`, `text-shadow-xs` | layered black shadows at 5 to 25 % alpha |
| `--blur-*`, `--perspective-*`, `--aspect-*` | filters, 3D, aspect ratio | `blur-xs` 4px ... `3xl` 64px; `aspect-video` 16/9 |
| `--ease-*` | `ease-in`, `ease-out`, `ease-in-out` | three cubic-bezier curves |
| `--animate-*` (+ `@keyframes`) | `animate-spin`, `animate-ping`, `animate-pulse`, `animate-bounce` | with their keyframes |
| `--default-transition-duration`, `--default-transition-timing-function` | defaults used by `transition*` utilities | 150 ms, `cubic-bezier(0.4, 0, 0.2, 1)` |

Utilities that do not depend on a token (`flex`, `pointer-events-none`) are hard-coded in the framework.

### 1.3 Extending, overriding, resetting

- **Extend:** declare a new variable in a namespace (`--font-script: ...` creates `font-script`).
- **Override:** redeclare an existing one (`--breakpoint-sm: 30rem`).
- **Reset a namespace:** `--color-*: initial;` removes every default color so only yours remain; `--*: initial;` removes the whole default theme.
- **`@theme inline`:** when a theme variable points at another variable (`--color-primary: var(--primary)`), `inline` makes utilities use the referenced value directly instead of resolving it where the theme variable is defined. shadcn/ui relies on this (section 11).
- **`@theme static`:** emit every variable, not just the ones used.
- **Keyframes inside `@theme`:** an `--animate-*` variable and its `@keyframes` are declared together.
- **Sharing:** theme files are plain CSS and can be imported from another package in a monorepo.

(All official docs, <https://tailwindcss.com/docs/theme>.)

**Lesson for VaultUI:** the token set is **open** (anyone can add a key to a namespace), **overridable** (a style replaces values) and **resettable** (a style can drop the defaults). The namespaces are fixed and few; that is what keeps the system learnable. StandardUI's `SUI.Tokens` already has this shape (`color`, `space`, `radius`, `border`, `shadow`, `text`, `font`, `motion`, plus `custom`).

## 2. The default palette and OKLCH

### 2.1 Shape

- **26 hues** in v4.3.5: red, orange, amber, yellow, lime, green, emerald, teal, cyan, sky, blue, indigo, violet, purple, fuchsia, pink, rose, and nine neutrals or near-neutrals: slate, gray, zinc, neutral, stone, taupe, mauve, mist, olive. Verified by listing the `--color-*-500` variables in `theme.css`. v4.0.0 and v4.1.0 had 22; taupe, mauve, mist and olive arrived in v4.2.0 (counted in `theme.css` at each tag). The theme and colors docs pages both list all 26; no page saying 22 was found (corrected in verification).
- **11 shades** per hue: 50, 100, 200 ... 900, 950. 50 is lightest, 950 darkest.
- Every value is written as `oklch(L C H)`, for example red-500 is `oklch(63.7% 0.237 25.331)` and neutral-950 is `oklch(14.5% 0 none)`.

### 2.2 Why OKLCH

OKLCH is the polar form of OKLab: **L** is perceived lightness (0 to 1), **C** is chroma (colorfulness, 0 to about 0.4), **H** is hue angle in degrees.

- **Perceptual uniformity.** In HSL, equal steps of hue or lightness do not look equal: CSS Color 4 gives the example of two 30-degree HSL hue pairs, one barely distinguishable and one very different, and shows OKLCH reporting 6.3 vs 35.7 degrees for the same pairs. The spec describes OKLab as having improved hue linearity, hue uniformity and chroma uniformity over CIE LCH. (W3C CSS Color 4, its HSL section and section 9.2 "Oklab and OkLCh", <https://www.w3.org/TR/css-color-4/>.) Practical result: change only L and the color keeps looking like the same hue; change only H and it keeps looking equally light. That is what makes a palette **generatable**.
- **Wider gamut.** The v4.0 post says the move from RGB to OKLCH was to use the Display P3 gamut, giving more vivid colors where sRGB had limited them, while keeping v3's balance between colors. (Official, <https://tailwindcss.com/blog/tailwindcss-v4>.) The post does not use the phrase "perceptual uniformity"; that rationale comes from the CSS spec and from OKLab's design.
- **Better gradients and mixing.** v4 interpolates gradients in OKLab by default and implements opacity with `color-mix(in oklab, ...)` (section 3).

### 2.3 What the palette is not

Tailwind's 500 shades are **not** at one fixed lightness. From `theme.css`: blue-500 has L = 62.3 %, red-500 63.7 %, amber-500 76.9 %; chroma peaks at 500 to 700 and falls toward both ends. The palette is hand-tuned per hue (it descends from v3's hand-picked hex values), not computed from a formula. (Confirmed in verification: for all 242 colors of the 22 original hues, converting v3's hex value to OKLCH gives the v4 value's hue exactly and its lightness within 0.01; v4 raised chroma by a per-color factor of 0.99 to 1.16, median 1.10. v3's hex values ship in the MIT-licensed tailwindcss v3 repository, `src/public/colors.js`.) A generator can approximate its shape (fixed L ramp, chroma curve peaking mid-ramp, per-hue tweaks), but it will not reproduce Tailwind exactly, and it should not try to.

### 2.4 Gamut: what happens in an sRGB world

Many Tailwind colors are outside sRGB (they need P3): 95 of the 286 in v4.3.5, by converting each to linear sRGB (counted in verification). Browsers on sRGB screens **gamut-map** them. CSS Color 4 does not define one default: the current draft lets implementations choose any of three algorithms, binary search with local MINDE, EdgeSeeker or ray trace (corrected in verification). The binary-search one converts to OKLCH, keeps L and H, and binary-searches the chroma down until clipping the color into the gamut changes it by less than a "just noticeable difference" (deltaEOK < 0.02). (CSS Color 4, section 14.2, "CSS Gamut Mapping to an RGB Destination", and 14.2.1, "Binary Search Gamut Mapping with Local MINDE".) This matters for WoW in section 13.

## 3. Opacity modifiers

- **Syntax:** a slash after any color utility sets its alpha: `bg-black/75`, `bg-sky-500/10`. Arbitrary values work (`bg-pink-500/[71.37%]`) and so do variables (`bg-cyan-400/(--my-alpha)`). (Official, <https://tailwindcss.com/docs/colors>.)
- **Implementation:** v4 compiles `bg-blue-500/50` to `background-color: color-mix(in oklab, var(--color-blue-500) 50%, transparent)`, which is why the modifier works on any color, including CSS variables and `currentColor`. (Official, v4.0 post.) The old `bg-opacity-*` utilities were removed. (Official, upgrade guide.)
- **In CSS:** `--alpha(var(--color-gray-950) / 10%)` does the same in hand-written CSS.

**WoW mapping:** every color setter takes an alpha (`SetColorTexture(r, g, b, a)`, `SetVertexColor(r, g, b, a)`, `SetTextColor(r, g, b, a)`; verified in Forever API docs). Mixing a color with transparent at 50 % is just "same RGB, alpha x 0.5". So `"$primary/50"` resolves to the primary token's r, g, b and `a * 0.5`. Cheap, and StandardUI already specifies exactly this syntax (`"$primary/40"`, `SUI.ColorRef`).

One real difference: `color-mix(in oklab, X 50%, Y)` with a non-transparent Y blends two colors. If VaultUI wants a "mix" token operation (for example hover = primary mixed 10 % toward white), do the blend in OKLab at token-resolve time (section 13), not per frame.

## 4. Spacing, radius, type and shadow scales

### 4.1 Spacing: one variable, many utilities

v4 has a single `--spacing: 0.25rem` and computes every spacing utility as a multiple: `mt-8` is `calc(var(--spacing) * 8)`, and any integer works (`w-17`, `pr-29`) without configuration. (Official, v4.0 post and theme docs.) Changing `--spacing` rescales the whole UI's rhythm at once.

**WoW mapping:** WoW layout is in **UI units** (scaled by the frame's effective scale), not rem. A single `space` base (say 4 UI units) with integer multiples is the simplest faithful port: `padding = 3` means 12 units. StandardUI instead chose **named steps** (`none xxs xs sm md lg xl 2xl 3xl` = 0 2 4 6 8 12 16 24 32). Both are defensible:

| | Multiplier (Tailwind v4) | Named steps (StandardUI, Tailwind v3 style) |
|---|---|---|
| Expressiveness | any integer | only the defined steps |
| Restyling | change one base value | style can retune each step (non-linear scales) |
| Fits StandardUI's "lock" idea (raw values snap to scale) | awkward: every integer is "on scale" | natural |
| Typo safety with LuaLS | numbers, nothing to misspell | string keys, can be typed as an alias |

Recommendation: keep named steps for component props (`padding = "md"`) because they let a style say "compact" or "roomy" non-linearly, and **also** accept numbers as multiples of a `space.unit` token for one-offs. That is both systems, and costs one `type(v) == "number"` check.

### 4.2 Radius, type, shadow

- **Radius:** `xs` 0.125rem to `4xl` 2rem, plus `rounded-full`. shadcn derives its whole radius scale from one `--radius` by multiplication (`sm = radius x 0.6`, `lg = radius`, `xl = radius x 1.4` ... `4xl = radius x 2.6`; official, <https://ui.shadcn.com/docs/theming>). One knob for "how round is this theme" is a good idea to copy.
- **Type:** each `--text-*` size carries its own line height (`--text-sm--line-height`). The pairing (size plus leading as one token) is worth copying: WoW FontStrings take `SetFont(file, size, flags)` and `SetSpacing(lineSpacing)` separately, so a `text.sm = { size = 11, lineSpacing = 2 }` token keeps them together. StandardUI's `SUI.TextSizeDef` already does this.
- **Shadow:** each step is a **list** of shadows (for example `md` is a 4px/6px blur at 10 % plus a 2px/4px blur at 10 %). Layered shadows read as more natural than one. v4 renamed the scale (`shadow-sm` became `shadow-xs`, bare `shadow` became `shadow-sm`; upgrade guide) so names line up across shadow, radius and blur. VaultUI should keep one consistent step vocabulary across all scales from day one.

## 5. Utility composition

- **Utility-first:** an element's look is a list of single-purpose classes (`flex items-center gap-4 rounded-xl bg-white p-6 shadow-lg`). The docs' argument: no names to invent, changes stay local, CSS stops growing with features, and unlike inline styles, utilities are constrained to the design system and can target states and media queries. (Official, <https://tailwindcss.com/docs/styling-with-utility-classes>.)
- **Composable properties:** several utilities can feed one CSS property. `blur-sm grayscale` both apply because each sets its own private variable (`--tw-blur`, `--tw-grayscale`) and the shared `filter` reads them all. Same trick for transforms, gradients and shadow colors.
- **Conflicts:** when two utilities set the same property, the one **later in the generated stylesheet** wins, not the one later in the `class` attribute. The docs say: don't write conflicting classes. `bg-red-500!` forces `!important`.
- **Duplication:** handled by loops, components and partials, or (rarely) a `@layer components` class. In shadcn the answer is components plus `cva` recipes.
- **Compile time, not run time.** Tailwind scans source files as plain text for complete class names and only generates CSS for those. It never runs your code, so `` `bg-${color}-600` `` does not work; the docs' fix is a lookup table of complete strings. Extra classes can be force-generated with `@source inline(...)`. (Official, <https://tailwindcss.com/docs/detecting-classes-in-source-files>.) **This is the single most important fact for the Lua design question in section 12:** Tailwind's class strings cost nothing at run time because a build step turned them into a static stylesheet. A Lua port that parses strings in game moves that cost into the game.

## 6. State variants

A **variant** is a prefix that makes a utility conditional: `hover:bg-sky-700` applies only while hovered. Each state is a separate generated rule. (Official, <https://tailwindcss.com/docs/hover-focus-and-other-states>.)

| Family | Variants | Notes |
|---|---|---|
| Interaction | `hover:`, `focus:`, `focus-visible:`, `focus-within:`, `active:`, `visited:` | v4's `hover:` only fires on devices that can hover (`@media (hover: hover)`) |
| Form state | `disabled:`, `enabled:`, `checked:`, `indeterminate:`, `invalid:`, `required:`, `read-only:` ... | |
| Open state | `open:` | `<details>`, `<dialog>`, popovers |
| Attributes | `aria-expanded:`, `aria-selected:`, `data-active:` (presence), `data-[state=open]:` (value) | shadcn and Base UI expose component state this way |
| Parent state | `group` on the parent, `group-hover:` on a child; named groups `group/item` + `group-hover/item:`; `in-*` for any ancestor | |
| Sibling state | `peer` on an earlier sibling, `peer-checked:` on later siblings; named peers | peers only see **earlier** siblings |
| Relational | `has-*` (descendant matches), `not-*` (negation, also negates media queries) | |
| Children | `*:` (direct children), `**:` (all descendants) | |
| Media | `sm:` ... `2xl:`, `max-md:`, `dark:`, `motion-reduce:`, `motion-safe:`, `contrast-more:`, `forced-colors:`, `print:` | |
| Enter animations | `starting:` (`@starting-style`) | |
| Custom | `@custom-variant name (selector)`; arbitrary `[&.is-dragging]:` | |

**Stacking:** variants chain, `dark:md:hover:bg-fuchsia-600`. In v4 they apply **left to right**, like CSS nesting; v3 was right to left (official, upgrade guide).

**What Base UI adds:** components set data attributes for their own state (`data-pressed`, `data-checked`, `data-highlighted`, `data-open`/`data-closed`, `data-starting-style`/`data-ending-style`), and also accept `className` and `style` as **functions of state**. Tailwind then styles them with `data-pressed:bg-neutral-100` and so on. (Official, <https://base-ui.com/react/handbook/styling>.) This is the cleanest model for VaultComponentsLib: **the component owns the state flags; the style only maps flags to looks.** StandardUI's §7 states (`hover`, `pressed`, `focused`, `disabled`, `checked`, `selected`, `open`, `invalid`, `loading`, `active`, `dragging`, `empty`) are exactly this.

**WoW mapping of the families:**

| Tailwind | WoW equivalent | How it is detected |
|---|---|---|
| `hover:` | `OnEnter` / `OnLeave` scripts; or a texture on the `HIGHLIGHT` draw layer, which the client shows while the cursor is over a mouse-enabled frame, with no Lua at all (community source: <https://warcraft.wiki.gg/wiki/Layer>) | script handlers |
| `active:` (pressed) | `OnMouseDown` / `OnMouseUp`; Buttons have a pushed texture and `GetButtonState()` | script handlers |
| `focus:` / `focus-visible:` | `OnEditFocusGained` / `OnEditFocusLost` (EditBox only); keyboard focus for other widgets is the library's own concept (gamepad and keyboard navigation) | script handlers or library state |
| `disabled:` | `Button:Disable()` / `IsEnabled()`; for non-buttons, a library flag | method calls |
| `checked:` | `CheckButton:GetChecked()`; or library state | |
| `data-[state=open]:` | library state flag `open` | |
| `group-hover:` | parent's `OnEnter` sets a flag that children read; the library propagates it | library |
| `peer-*` | rarely needed; a library "linked widget" flag | library |
| `motion-reduce:` | a token (`motion.reduce`) set from the player's VaultUI options; WoW gives addons no OS reduced-motion signal (unverified that none exists; none found in Forever API docs) | settings |

**A WoW-only wrinkle: secret states.** In Midnight-era clients, some booleans an addon receives in combat are **secret values**: the addon may pass them to the client but may not branch on them (`if secret then` errors). Blizzard added widget methods that take a secret boolean and pick between two looks inside the client: `Region:SetAlphaFromBoolean(value, alphaIfTrue, alphaIfFalse)`, `Region:SetVertexColorFromBoolean(value, colorIfTrue, colorIfFalse)`, and `C_CurveUtil.EvaluateColorFromBoolean(...)`, plus color curves (`C_CurveUtil.CreateColorCurve()`) that map a possibly secret number to a color. (Verified in Forever API docs: the three `...FromBoolean` functions take secret arguments from addon code. A color curve is different: `CreateColorCurve` takes no arguments, and the curve's own `Evaluate` refuses secret arguments from addon code, so a curve is applied to a secret number only by passing it to a Blizzard API that accepts a curve, such as `UnitHealthPercent(unit, usePredicted, curve)`, which returns a secret color that `SetVertexColor` or `SetStatusBarColor` accept. Corrected in verification.) So a VaultComponentsLib "state" may be either an ordinary Lua boolean (style resolved in Lua) or a **secret** one (style can only be one of two precomputed looks, applied with the `...FromBoolean` methods). The state system has to know which kind it holds. StandardUI's §16 already says recipes may branch on states, not on values; secret states are the exception that needs this two-look path.

## 7. Responsive breakpoints and the WoW analog

**Tailwind:** mobile-first. Unprefixed utilities apply at every width; `md:` means "at 48rem **and wider**". Defaults: `sm` 40rem, `md` 48rem, `lg` 64rem, `xl` 80rem, `2xl` 96rem. `max-*` variants and stacked ranges (`md:max-xl:`) target bands. Container queries (`@container` on a parent, `@md:` on children) respond to the **parent's** width, not the viewport's. (Official, <https://tailwindcss.com/docs/responsive-design>.)

**WoW has no media queries and no reflow.** The equivalent inputs are:

| Web concept | WoW concept | API (verified in Forever API docs unless noted) |
|---|---|---|
| Viewport size in CSS px | `UIParent` size in UI units (`UIParent:GetWidth()`) | changes with UI scale and resolution |
| Device pixels | physical screen size | `GetPhysicalScreenSize()` |
| `devicePixelRatio` | effective scale | `frame:GetEffectiveScale()` |
| `resize` event | `UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED` | both events exist, no payload. DaylightUI's source notes that setting `UIParent`'s scale from code does not fire `UI_SCALE_CHANGED` (community source: DaylightUI `Core.lua` comment). |
| Root font size (`rem`) | the player's UI scale (game option, CVar `uiScale`; unverified exact CVar behaviour) | |
| Container queries | a frame's own size, which the player may resize | `OnSizeChanged` script |

Recommendations:

1. **Do not port breakpoints as a general variant.** At 1080p and above, `UIParent` is roughly 1000 to 2000 units wide depending on scale; designing windows that change layout at "sm/md/lg" adds code paths few players would ever see.
2. **Do port the container-query idea for resizable windows.** A window that the player can resize (bags, a settings window) may switch a layout (`columns = 1` below 400 units, `2` above). That is a size **state** on the component, set from `OnSizeChanged`, styled like any other state.
3. **Pixel-perfect borders need physical pixels, not UI units.** StandardUI's §4.2 rule (border widths in physical pixels, everything else in UI units) is correct and is the WoW analog of `1px` borders on high-DPI screens. Blizzard ships `PixelUtil` in its shared code for this (verified: `Blizzard_SharedXML/PixelUtil.lua` exists on the `forever` branch).

## 8. Dark mode

**Tailwind:** `dark:` follows the OS (`prefers-color-scheme`) by default. To toggle manually, redefine the variant to match a `.dark` class or `data-theme` attribute on an ancestor; a three-way light/dark/system toggle stores the choice and falls back to the OS. (Official, <https://tailwindcss.com/docs/dark-mode>.) In practice shadcn does not write `dark:` on every element; it swaps **token values** under `.dark` (section 11), so components never mention dark mode.

**WoW:** no OS color-scheme signal for addons and almost every WoW UI is dark. The useful generalisation is **token modes**: named overlays of token values (`dark`, `light`, `highContrast`, `compact`, `parchment`) that a style defines and the player or a subtree selects. StandardUI §5.4 already has `modes`. Recommendation: keep it, and follow shadcn's lesson: **modes change token values, never recipes**, so a component never needs a `dark:`-style variant.

## 9. Arbitrary values

`top-[117px]`, `bg-[#bada55]`, `fill-(--brand)` (shorthand for `[var(--brand)]`), arbitrary properties (`[mask-type:luminance]`), arbitrary variants (`[&.is-dragging]:`), type hints for ambiguous ones (`text-(length:--x)` vs `text-(color:--x)`). The docs say to build from theme values and use arbitrary values only for precise one-offs, promoting repeated ones into the theme. (Official, <https://tailwindcss.com/docs/adding-custom-styles>.)

**VaultUI mapping:** a recipe field takes either a token reference or a literal: `fill = "$primary"` or `fill = "#3FA9F5"` or `fill = { r = 0.2, g = 0.6, b = 1 }`; `padding = "md"` or `padding = 10`. StandardUI's `SUI.ColorRef` and `SUI.SpaceValue` already allow both, and its **lock policy** (`open`, `scale`, `fixed`) lets a style decide whether hosts may use literals at all. That is a WoW-appropriate improvement on Tailwind, where nothing stops arbitrary values.

## 10. Transitions, animation and easing

**Tailwind:**

- `transition` (colors, opacity, shadow, transforms, filters and a few more), `transition-colors`, `transition-opacity`, `transition-shadow`, `transition-transform`, `transition-all`, `transition-none`. All default to **150 ms** and `cubic-bezier(0.4, 0, 0.2, 1)` from `--default-transition-duration` / `--default-transition-timing-function`. (Official, <https://tailwindcss.com/docs/transition-property>.)
- Easing tokens: `--ease-in` `cubic-bezier(0.4, 0, 1, 1)`, `--ease-out` `cubic-bezier(0, 0, 0.2, 1)`, `--ease-in-out` `cubic-bezier(0.4, 0, 0.2, 1)` (`theme.css`).
- Animation tokens: `animate-spin` (1 s linear, infinite), `animate-ping` (scale to 2x and fade out), `animate-pulse` (opacity to 0.5 and back, 2 s), `animate-bounce`; custom ones are an `--animate-*` variable plus `@keyframes`. (Official, <https://tailwindcss.com/docs/animation>.)
- `motion-safe:` / `motion-reduce:` gate motion on the user's preference.
- **Enter and exit:** shadcn's Base UI styles use `data-open:animate-in data-closed:animate-out fade-in-0 zoom-in-95` (fade plus 95 % scale) with `duration-100` (from `style-vega.css`). Base UI keeps a closing popup on screen until its exit animation has finished, then unmounts it (official, <https://base-ui.com/react/handbook/animation>).

**WoW mapping** is in section 14.3.

## 11. How shadcn/ui layers semantic tokens over the palette

shadcn adds a **semantic layer** between components and the raw palette (official, <https://ui.shadcn.com/docs/theming>):

1. **Semantic variables** in plain CSS, one set under `:root` (light) and one under `.dark`: `--background`, `--foreground`, `--card`, `--popover`, `--primary`, `--secondary`, `--muted`, `--accent`, `--destructive`, `--border`, `--input`, `--ring`, `--chart-1..5`, `--sidebar-*`, and `--radius`. Values are OKLCH, for example `--primary: oklch(0.205 0 0)` in light and `oklch(0.922 0 0)` in dark for the neutral base.
2. **Pairs:** each surface has a `-foreground` for text and icons on it (`primary` / `primary-foreground`).
3. **Bridge:** `@theme inline { --color-primary: var(--primary); }` turns each semantic variable into a Tailwind color, so `bg-primary`, `text-primary-foreground` and `bg-primary/80` all work.
4. **Base colors:** the generator seeds the semantic values from one neutral palette (the docs list Neutral, Stone, Zinc, Mauve, Olive, Mist, Taupe).
5. **New intents** follow the same recipe: define `--warning` and `--warning-foreground` in both modes, bridge them, use `bg-warning`.

**And a newer layer (2026):** in the Base UI flavour, components no longer carry their look. `button.tsx` maps each variant to a **semantic hook class** (`cn-button-variant-default`, `cn-button-size-sm`); named style sheets (`style-vega.css`, `style-nova.css`, `style-luma.css` and others) define those hooks with `@apply` and utility strings, for example the default variant as primary background, primary-foreground text, and primary at 80 % on hover. (Verified in shadcn-ui/ui `main`: `apps/v4/registry/bases/base/ui/button.tsx`, `apps/v4/registry/styles/style-vega.css`.)

That is three layers:

| Layer | shadcn | VaultUI equivalent |
|---|---|---|
| Palette | Tailwind `--color-blue-500` | `palette.blue[500]` (optional; a style may use it or not) |
| Semantic tokens | `--primary`, `--primary-foreground`, `--radius` | `tokens.color.primary`, `tokens.radius.base` (StandardUI `SUI.ColorTokens`) |
| Component hooks to looks | `cn-button-variant-default` defined per style sheet | a style's **recipe** for `Button`, variant `solid` (StandardUI `SUI.Recipe`) |

This is exactly the split the brief asks for ("a styling AddOn sets how components look; other addons' components pick up VaultUI's styling"). The owner's StandardUI draft arrived at the same structure independently; shadcn's 2026 "styles" confirm it.

## 12. Design direction for Lua: tokens vs class strings vs hybrid

### 12.1 First, where styling lives

Before choosing a syntax, decide **who writes styles**. The brief says components "take props that let a styling AddOn set how they look", and that other addons' components "automatically pick up VaultUI's styling". That means:

- **Host addons** (anyone building UI with VaultComponentsLib) should express **intent**: `variant = "outline"`, `size = "sm"`, `tone = "destructive"`. They should not hard-code looks.
- **Styles** (VaultUI, or another suite) decide what each intent looks like.

In shadcn/ui the user copies the component source into their app and edits its utility classes directly, because they own the app's look. In VaultComponentsLib the host does **not** own the look; the active style does. If hosts wrote `"bg-blue-500 rounded-md"` into their buttons, VaultUI could not restyle them without fighting those strings. shadcn's own 2026 "styles" (section 11) moved the utilities out of the components into per-style sheets for the same reason.

So the real question is narrower: **in what syntax does a style author write recipes, and what may a host override?**

### 12.2 The three options

**(a) Token tables and recipe tables** (StandardUI's current design). A recipe is a nested Lua table:

```lua
-- style author writes (illustrative, StandardUI-shaped)
Button = {
  base     = { root = { fill = "$primary", radius = "md", padding = { x = "md", y = "sm" } },
               label = { color = "$primaryForeground", size = "sm" } },
  variants = { variant = { outline = { root = { fill = false, border = { color = "$border" } } } } },
  states   = { hover = { root = { fill = "$primary/80" } }, disabled = { root = { opacity = "disabled" } } },
}
```

**(b) Utility strings parsed at run time.** The same thing as a Tailwind-like string per part:

```lua
Button = {
  root  = "bg-primary rounded-md px-md py-sm hover:bg-primary/80 disabled:opacity-disabled",
  label = "text-primary-foreground text-sm",
  outline = { root = "bg-none border border-border" },
}
```

**(c) Hybrid.** Tables are the one canonical form the library resolves. Utility strings are an optional **authoring shorthand** that a small compiler turns into the same tables, once, either at load time (cached) or at build time (a Bun script in the repo).

### 12.3 Measured cost of parsing

I wrote a minimal parser (original, scratch only) that turns a 9-utility string with variants (`bg-primary/50 rounded-md p-md text-primary-foreground shadow-sm hover:bg-accent pressed:bg-accent/80 disabled:opacity-disabled hover:checked:bg-primary`) into `{ base = {...}, hover = {...}, ["hover+checked"] = {...} }` and timed it with LuaJIT on this Mac:

| Measurement | LuaJIT, JIT off (interpreter) | LuaJIT, JIT on |
|---|---|---|
| Parse one 9-utility string, uncached | about 4.9 microseconds | about 4.6 microseconds |
| Cached lookup (string is the table key) | about 0.007 microseconds | below timer resolution |
| Memory per parsed string, including temporary garbage | about 1.9 KB | same |

WoW runs a modified PUC-Rio Lua 5.1, not LuaJIT (community source: <https://warcraft.wiki.gg/wiki/Lua_functions>), and LuaJIT's interpreter is generally faster than PUC-Rio's, so expect a few times these numbers in game (unverified; not measured in game). Re-run in verification on PUC-Rio Lua 5.4.9 on the same Mac: about 7.9 microseconds per uncached parse, 0.017 microseconds per cached lookup, 2.3 KB per parsed string. Lua 5.4 is not WoW's 5.1, but this suggests the in-game factor is small. Even at 25 microseconds per string, a style with 500 distinct strings parses in about 12 ms at load, once. **Parse cost is not the deciding factor.** Because Lua interns strings, the parsed result can be cached by the string itself, and repeat uses cost one table lookup. The things that do decide it are below.

### 12.4 Comparison

| Criterion | (a) Tables | (b) Utility strings at run time | (c) Hybrid |
|---|---|---|---|
| Load cost | none | small (12.3), once per unique string | none if compiled at build time; small if at load |
| Per-frame cost | none (resolve once per state change, cache) | none if cached; **bad** if a string is built by concatenation at run time, because each new string is a new parse and new garbage | as (a) |
| Memory | one table per recipe | parsed tables plus the source strings; per-widget strings defeat sharing | as (a) |
| Typos | an unknown key is visible in LuaLS (field not in class) and the resolver can warn in dev mode | silent until that string is parsed, then a run-time error or warning; `hovr:bg-accent` fails only when the code runs | build-time lint for VaultUI's own styles; dev-mode warnings for third parties |
| LuaLS typing | full: classes, fields, string-literal unions for scale keys, completion | none: LuaLS has string-literal union aliases and `@enum`, but nothing like TypeScript template literal types, so a space-separated utility list is just `string` (verified in the LuaLS annotations docs) | tables typed; strings untyped |
| Ambiguity | none: `size = "sm"` vs `color = "$primary"` are different fields | real: `text-sm` (size) vs `text-primary` (color) needs rules or type hints, as Tailwind itself does (`text-(length:--x)`) | parser must solve it, once |
| Discoverability | fields are listed in the contract files; completion in the editor | needs a reference page; nothing in the editor | both |
| Composition and merging | deep merge, `false` removes, `nil` inherits (StandardUI §8.1) | "last utility wins" must be defined (Tailwind's rule is stylesheet order, which does not exist in Lua), so a `tailwind-merge`-like resolver is needed | merge happens on tables |
| Familiarity for web developers | moderate | high | high for those who want it |
| Locks (StandardUI §9.3: style limits host overrides) | natural: check per field | possible, after parsing | natural |
| Serialisable in SavedVariables / profile export | yes | yes, and compact | yes |
| A player editing looks in an options UI | edits fields | edits text; error-prone | edits fields; advanced box accepts strings |

### 12.5 Recommendation: (c), with tables canonical

1. **Recipes and tokens are Lua tables.** This is what the resolver, LuaLS contracts, locks, merging and the `/inspect` tool work on. Keep StandardUI's `SUI.Recipe` shape: `defaults`, `base`, `variants`, `compound`, `states`, `transitions`.
2. **Utility strings are sugar, allowed only where a table is allowed,** and compile to exactly the table a hand-written recipe would be. Ship the compiler as a small module (`VaultComponentsLib.Utility`) so third-party styles can use it at load time with caching. Never accept them from hosts as a styling channel that bypasses locks.
3. **VaultUI's own styles:** either write tables directly, or write strings and compile them with a Bun script at build time into a generated `.lua` file. Build-time compile gives Tailwind's real advantage (no run-time cost, errors at build) and lets the repo lint every string, which is the Lua equivalent of Tailwind's class scanner plus its editor IntelliSense. Third parties without that tooling still get dev-mode warnings at load.
4. **Never build utility strings by concatenation at run time** (`"bg-" .. tone`). Tailwind forbids the same thing for a different reason (its scanner cannot see them). In Lua it defeats the cache and makes garbage. Use the `tone` prop and `$tone` tokens instead (StandardUI §9.2).
5. **Call them utility strings or style strings, never "classes"** (see the terms table).
6. **Resolve once, apply many times.** For each widget the resolved recipe depends on (style, mode, component, variant, size, tone, state set). Cache resolved recipes by that key, so a hover does a table lookup and a handful of `SetVertexColor` calls, not a merge.
7. **There is no cascade, so restyling is the library's job.** CSS updates every element when a variable changes. WoW does not: whatever was painted stays painted. The library needs a weak-keyed registry of live widgets and a `Restyle()` that re-applies cached recipes after a style or mode change (StandardUI §11 already says this). DaylightUI's palette solves the same problem by mutating its color tables in place and repainting a weak-keyed list of painted regions, skipping any region whose color something else has changed since, and never storing a secret alpha (community source: DaylightUI `Palette.lua`; read for the idea, not copied).

A sketch of the hybrid surface (original, illustrative only):

```lua
local V = LibStub("VaultComponentsLib-1.0")
local u = V.Utility  -- compiles a utility string to a part recipe table, cached by string

V:RegisterStyle("MyStyle", {
  tokens = { color = { primary = "oklch(0.62 0.21 260)" }, radius = { md = 6 } },
  components = {
    Button = {
      base = {
        root  = u"bg-primary rounded-md px-md py-sm",      -- same as { fill = "$primary", radius = "md", ... }
        label = { color = "$primaryForeground", size = "sm" }, -- tables and strings mix freely
      },
      states = { hover = { root = u"bg-primary/80" } },
    },
  },
})
```

## 13. OKLCH in Lua 5.1

### 13.1 Verdict

**Feasible, cheap, and worth doing, as long as it runs when tokens are resolved, not every frame.** WoW's color setters take gamma-encoded sRGB components in 0..1 (`SetColorTexture`, `SetVertexColor`, `SetTextColor`, `CreateColor`; verified in Forever API docs and Blizzard's `Blizzard_SharedXMLBase/Color.lua`). The client has HSV and HSL helpers (`C_ColorUtil.ConvertHSVToRGB` and friends; verified in Forever API docs) but nothing for OKLab or OKLCH, so VaultUI does the math itself. It needs only `+ - * /`, `^`, `math.cos`, `math.sin`, `math.sqrt`, all in Lua 5.1.

### 13.2 The conversion

`oklch(L C H)` becomes OKLab (`a = C cos H`, `b = C sin H`), then LMS (a 3x3 matrix and a cube), then linear-light sRGB (another 3x3 matrix), then gamma-encoded sRGB (the sRGB transfer curve). If any channel lands outside 0..1 the color is out of the sRGB gamut, and needs **gamut mapping**: the CSS Color 4 binary-search algorithm (one of the three the spec allows; corrected in verification) keeps L and H and binary-searches C (section 2.4). Plain clamping of each channel shifts hue and lightness visibly for saturated colors; chroma reduction does not.

WoW renders addon UI colors as sRGB 0..1 values; I found no API for wide-gamut (P3) UI colors (unverified beyond the Forever API docs and Blizzard's color code). So Tailwind's P3 colors must be mapped down, exactly as a browser on an sRGB screen does.

### 13.3 Sketch (original, tested)

Tested with LuaJIT in both JIT and interpreter mode (no LuaJIT-only features used; it should run unchanged in WoW's Lua 5.1, but it has not been run in game).

```lua
-- VaultComponentsLib sketch: OKLCH -> sRGB 0..1 for WoW setters. Lua 5.1 only.
local Color = {}
local cos, sin, rad, sqrt = math.cos, math.sin, math.rad, math.sqrt

local function labToLinear(L, a, b)          -- OKLab -> linear-light sRGB
  local l = (L + 0.3963377774 * a + 0.2158037573 * b) ^ 3
  local m = (L - 0.1055613458 * a - 0.0638541728 * b) ^ 3
  local s = (L - 0.0894841775 * a - 1.2914855480 * b) ^ 3
  return  4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
         -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
         -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
end

local function cbrt(x) return x < 0 and -(-x) ^ (1 / 3) or x ^ (1 / 3) end
local function linearToLab(r, g, b)          -- linear-light sRGB -> OKLab
  local l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
  local m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
  local s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
  return 0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
         1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
         0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s
end

local function encode(x) return x <= 0.0031308 and 12.92 * x or 1.055 * x ^ (1 / 2.4) - 0.055 end
local function clamp(x) return x < 0 and 0 or (x > 1 and 1 or x) end
local function inside(r, g, b)
  return r >= -1e-6 and r <= 1.000001 and g >= -1e-6 and g <= 1.000001 and b >= -1e-6 and b <= 1.000001
end

-- Clip at chroma c; return the clipped linear color and its OKLab distance from the unclipped one.
local function clipAt(L, c, ca, sb)
  local a, b = c * ca, c * sb
  local r, g, bl = labToLinear(L, a, b)
  r, g, bl = clamp(r), clamp(g), clamp(bl)
  local L2, a2, b2 = linearToLab(r, g, bl)
  return r, g, bl, sqrt((L - L2) ^ 2 + (a - a2) ^ 2 + (b - b2) ^ 2)
end

--- L in 0..1, C >= 0, H in degrees -> r, g, b in 0..1.
--- Out-of-gamut colors: CSS Color 4 binary-search gamut mapping (keep L and H, lower C).
function Color.FromOKLCH(L, C, H)
  if L >= 1 then return 1, 1, 1 elseif L <= 0 then return 0, 0, 0 end
  local ca, sb = cos(rad(H or 0)), sin(rad(H or 0))
  local r, g, b = labToLinear(L, C * ca, C * sb)
  if not inside(r, g, b) then
    local JND, EPS, e = 0.02, 0.0001, nil
    r, g, b, e = clipAt(L, C, ca, sb)
    if e >= JND then
      local lo, hi, loInside = 0, C, true
      while hi - lo > EPS do
        local c = (lo + hi) / 2
        local tr, tg, tb = labToLinear(L, c * ca, c * sb)
        if loInside and inside(tr, tg, tb) then
          lo = c
        else
          r, g, b, e = clipAt(L, c, ca, sb)
          if e < JND then
            if JND - e < EPS then break end
            loInside, lo = false, c
          else
            hi = c
          end
        end
      end
    end
  end
  return encode(clamp(r)), encode(clamp(g)), encode(clamp(b))
end

--- An 11-step ramp (50..950) for one hue. The lightness ramp and chroma curve are
--- illustrative, shaped like Tailwind's (chroma peaks around 600), not Tailwind's values.
local STEPS   = { 50, 100, 200, 300, 400, 500, 600, 700, 800, 900, 950 }
local L_RAMP  = { 0.97, 0.93, 0.88, 0.81, 0.71, 0.63, 0.55, 0.49, 0.43, 0.38, 0.28 }
local C_SHAPE = { 0.06, 0.14, 0.26, 0.46, 0.75, 0.94, 1.00, 0.96, 0.80, 0.62, 0.40 }
function Color.Ramp(hue, peakChroma)
  local ramp = {}
  for i, step in ipairs(STEPS) do
    local r, g, b = Color.FromOKLCH(L_RAMP[i], peakChroma * C_SHAPE[i], hue)
    ramp[step] = { r = r, g = g, b = b, a = 1 }
  end
  return ramp
end
```

**Checks:** with Tailwind's OKLCH values from `theme.css`, the sketch gives red-500 `#fb2c36`, blue-500 `#2b7fff`, blue-600 `#155dfc`, green-500 `#00c950`, neutral-500 `#737373` (reproduced in verification, in LuaJIT and PUC-Rio Lua 5.4). These match the hex values commonly quoted for v4 colors (from memory). They are **not** what tailwindcss.com shows (corrected in verification): the colors page does not compute hex in the browser. It ships a static hex table for its "shift+click to copy the nearest hex value" feature, and for the 22 original hues that table holds the v3 hex values (red-500 `#ef4444`, blue-500 `#3b82f6`, green-500 `#22c55e`), which are less saturated than the v4 colors (section 2.3). So no official Tailwind source confirms the sketch's numbers; what is confirmed is that the sketch follows the CSS Color 4 binary-search pseudocode step by step. A simpler "binary search until in gamut" variant gave blue-500 `#3280ff` instead, which is why the sketch follows the CSS algorithm exactly. For an sRGB-only client, VaultUI can choose between the gamut-mapped v4 values (more vivid) and v3's hex values (Tailwind's own "nearest hex"); both are MIT-licensed sources.

### 13.4 Cost and when to compute

| Work | Measured (LuaJIT, interpreter mode) | In WoW (estimate) | When |
|---|---|---|---|
| One in-gamut conversion | about 0.5 microseconds | a few microseconds | token resolve |
| One out-of-gamut conversion with gamut mapping | about 0.4 to 6 microseconds, depending on how far out of gamut (re-measured; corrected in verification) | roughly 10 to 20 microseconds | token resolve |
| Whole default-sized palette, 26 hues x 11 shades | about 0.6 ms (0.5 ms re-measured; 0.57 ms on PUC-Rio Lua 5.4) | a few ms | once, or never (precompute) |

- **Precompute at build time** everything that is fixed: VaultUI's built-in palette and built-in styles' semantic tokens. A Bun script can run the same algorithm (or a JS color library) and write a generated `Palette.lua` of plain `{ r, g, b }` numbers. Zero load cost, and the generated file is easy to diff. Keep the OKLCH source values next to it for tools and the options UI.
- **Compute at run time, on change,** what the player customises: "pick an accent hue" can regenerate an 11-step ramp and the semantic tokens that depend on it in about a millisecond, then `Restyle()`.
- **Never per frame.** Animated color changes should use WoW's `VertexColor` animation or a precomputed list of steps (section 14.3), not OKLCH math in `OnUpdate`.
- **Mixing:** `color-mix`-style operations (hover = primary mixed 10 % toward white) belong in the resolver, done in OKLab, cached with the resolved recipe.
- **Contrast checks** (does `primaryForeground` read on `primary`?) are cheap from the same math and fit StandardUI's dev-mode warnings (§18).

### 13.5 Should VaultUI expose OKLCH to players and style authors?

Yes for **style authors** (tokens may be written as `"oklch(0.62 0.21 260)"`, `"#3FA9F5"` or `{ r, g, b }`, and the resolver converts once). For **players**, an options UI that edits lightness, chroma and hue separately is the main payoff: "make every surface a bit lighter" becomes one L offset that keeps hues intact, which HSV cannot do. Blizzard's `ColorPickerFrame` is RGB/HSV based (confirmed in verification: on the `forever` branch it is built on a `ColorSelect` widget, whose API offers only `SetColorRGB`/`GetColorRGB`, `SetColorHSV`/`GetColorHSV` and alpha), so an OKLCH picker would be a VaultComponentsLib component of its own.

## 14. Mapping gradient, shadow and animation tokens to WoW primitives

WoW draws UI with **regions** (Textures, MaskTextures, FontStrings, Lines) on **frames**, in five draw layers (`BACKGROUND`, `BORDER`, `ARTWORK`, `OVERLAY`, `HIGHLIGHT`, back to front) with sublevels -8 to 7 (community source: <https://warcraft.wiki.gg/wiki/Layer>). There is no box model, no `border-radius`, no `box-shadow`, no filter. Every CSS effect becomes "which textures, tinted how, in which layer". StandardUI §4 already plans most of this; this section checks it against the current API and adds what changed recently.

### 14.1 Gradients

| Tailwind | WoW | Verdict |
|---|---|---|
| `bg-linear-to-t/b/l/r from-X to-Y` (two stops, axis-aligned) | `Texture:SetGradient("VERTICAL" or "HORIZONTAL", minColor, maxColor)` with `CreateColor(r, g, b, a)` colors; `minColor` is the bottom or left edge (verified in Forever API docs; edge meaning from <https://warcraft.wiki.gg/wiki/API_TextureBase_SetGradient>) | Doable, direct |
| alpha gradients (`from-black/60 to-transparent`, scrims) | the same call, colors carry alpha | Doable |
| `via-Y` (three or more stops) | two or more textures side by side, each with its own two-stop gradient | Doable, more regions |
| `bg-linear-45`, angles | no angle argument. Options: a gradient texture file tinted and rotated (`SetRotation`, verified), or a pre-made diagonal gradient asset | Partly; StandardUI correctly lists diagonals as unsupported in contract 1.0 |
| `bg-radial-*`, `bg-conic-*` | no API. Ship a radial glow texture and tint it, or ship an SVG with a `radialGradient` (the community wiki says only its first and last stops render; untested). Conic has no direct equivalent: the radial progress mask on textures (`SetRadialProgressBarPercent`, `...StartOffset`, `...EndOffset`, `...Feather`, verified in Forever API docs) draws a pie sweep, not a color sweep. Several such textures, each a solid color masked to its own wedge with start and end offsets, would give a **stepped** conic gradient (untested; corrected in verification) | Radial: partly, via assets or SVG. Conic: partly, stepped wedges only; a smooth conic gradient is not doable |
| interpolation in OKLab (v4 default) | the client interpolates vertex colors itself, in a space I could not confirm (probably encoded RGB; unverified) | For far-apart hues, split into 2 to 4 segments with OKLab-computed midpoints |
| gradient on a textured fill | `SetGradient` "acts as a filter" over the texture image (community source above) | Doable |

Gotchas: `SetGradient` refuses secret arguments from addon code, while `SetVertexColor` accepts them (verified in Forever API docs). A `SetGradient` call whose colors come from combat data is therefore not possible. Workarounds exist (corrected in verification; untested): tint a texture **file** that already holds a gradient (for example white to transparent) with `SetVertexColor` and a secret color, or prepare two gradient textures out of combat and switch between them with `SetAlphaFromBoolean`. A flat color driven by a secret value works directly (via `SetVertexColorFromBoolean` or a curve passed to a Blizzard API, section 6).

Token shape: `gradient = { orientation = "VERTICAL", from = "$card", to = "$card/0" }` (StandardUI `SUI.Gradient`). Add an optional `stops = { ... }` later if multi-stop is wanted; the renderer splits it into segments.

### 14.2 Shadows, rings, radius and blur

| Tailwind token | WoW construction | Verdict |
|---|---|---|
| `shadow-*` (list of offset, blur, spread, color) | each layer is one **sliced texture** of a pre-blurred soft rectangle, drawn behind the fill, sized to the frame plus blur plus spread, offset by x and y, tinted with the shadow color and alpha. `Texture:SetTextureSliceMargins(l, t, r, b)` with slice mode Stretched or Tiled (verified in Forever API docs) makes one texture behave as a nine-slice, so a shadow layer is **one region**, not nine. | Doable. Blur is approximated: the asset has a fixed falloff, and changing the slice margins scales it. Good enough for UI shadows. |
| `inset-shadow-*`, `shadow-inner` | same with an inner-shadow asset, on the `BORDER` layer above the fill | Doable |
| `drop-shadow-*` (follows the alpha shape of an image) | no filter API. For icons: a pre-blurred copy of the icon shape as a second texture. For text: see next row | Not doable in general; doable per asset |
| `text-shadow-*` | `FontString:SetShadowOffset(x, y)` and `SetShadowColor(r, g, b, a)`: one hard shadow, no blur, no list (verified signatures in Forever API docs); plus font flags `OUTLINE`, `THICKOUTLINE` | Partly: only the first, unblurred layer of a Tailwind text shadow |
| `ring-*`, `ring-offset-*` (focus ring) | an outset border texture on a high `OVERLAY` sublevel, optionally with a gap | Doable |
| `rounded-*` | rounded-rect assets with slice margins, or quarter-circle corner textures (StandardUI §4.1), or MaskTextures for images (verified: `Texture:AddMaskTexture`). **New:** Midnight patch 12.1.0 added SVG textures (`TextureBase:SetSVG(file)` and a `VectorGraphics` region, `Frame:CreateVectorGraphics`; verified in Forever API docs; patch from <https://warcraft.wiki.gg/wiki/API:TextureBase_SetSVG>), and Blizzard's notes say an addon-blocking bug in it was fixed during testing (<https://warcraft.wiki.gg/wiki/Patch_12.1.0/API_changes/notes>). The same notes say `VectorGraphics` regions lack some Texture APIs (rotation, masking, tex coords). The supported features are documented by the community, though not by Blizzard's API docs (corrected in verification): the wiki page <https://warcraft.wiki.gg/wiki/UIOBJECT_VectorGraphics> lists an SVG 1.1 subset rendered by the Slug library (`rect` with rounded corners, `circle`, `ellipse`, `line`, `polygon`, `polyline`, `path` without elliptical arcs, `g`, linear and radial gradients with only the first and last stops, fill, stroke, dashes, opacity, `transform`; no `use`, `defs` or `style`), and its examples load files from `Interface/AddOns/<AddOn>/`. None of this has been tested on Forever. | Doable with textures today. SVG is **promising but untested on Forever**: test in game before designing around it. An SVG file is a static asset, so radius would still come from a small set of shipped shapes, not a run-time number. |
| `blur-*`, `backdrop-blur-*` (frosted glass) | no API blurs what is behind a frame (none found in Forever API docs; the only "blur" there is the radial progress feather) | **Not doable.** Fake it with a semi-transparent fill plus a noise or frost overlay texture. |
| `opacity-*` | `Region:SetAlpha`, `Frame:SetAlpha` (frame alpha multiplies into children) | Doable |
| mix-blend modes | `Texture:SetBlendMode(mode)` (method verified in Forever API docs; the values `BLEND`, `ADD`, `MOD`, `ALPHAKEY`, `DISABLE` are listed on <https://warcraft.wiki.gg/wiki/API_TextureBase_SetBlendMode>, as the pinned docs do not list the `BlendMode` enum; confirmed in verification) | Partly: additive glows and multiply, not the full CSS set |

Token shape: keep Tailwind's idea that a shadow step is a **list** of layers, but cap it (two layers per part is plenty) because each layer is a texture region on every widget that uses it.

### 14.3 Transitions, animation and easing

WoW has two animation mechanisms:

1. **AnimationGroups** (`region:CreateAnimationGroup()`, `group:CreateAnimation(type)`): played by the client, no Lua per frame. Types available on Forever (verified from the `SimpleAnim*` API documentation files): `Alpha`, `Scale`, `LineScale`, `Translation`, `LineTranslation`, `Rotation`, `Path`, `FlipBook`, `VertexColor`, `TextureCoordTranslation`, `RadialProgress`. Each animation has `SetDuration`, `SetStartDelay`, `SetOrder` (sequence vs parallel) and `SetSmoothing`; groups have `SetLooping` (methods verified; the loop values `NONE`, `REPEAT`, `BOUNCE` are listed on <https://warcraft.wiki.gg/wiki/API_AnimationGroup_SetLooping>, as the pinned docs do not spell out the `LoopType` enum; confirmed in verification). Groups also have `Play(reverse, offset)`, `Restart(reverse, offset)`, `GetProgress`, `GetElapsed` and `SetAnimationSpeedMultiplier` (verified in Forever API docs during verification).
2. **Script tweens:** an `OnUpdate` handler that advances a value with an easing function. Blizzard ships easing functions (quadratic, cubic, quartic, quintic, exponential, back) in `Blizzard_SharedXML/EasingUtil.lua` and an interpolator in `Interpolator.lua` (verified on the `forever` branch). Patch 12.1.0 added `Frame:SetOnUpdateMode` to control when `OnUpdate` runs (verified in Forever API docs).

| Tailwind token | WoW mapping | Verdict |
|---|---|---|
| `--default-transition-duration`, `duration-*` | `motion.duration.fast/normal/slow` tokens in seconds, fed to `Animation:SetDuration` | Doable, direct |
| `--ease-in`, `--ease-out`, `--ease-in-out` | `Animation:SetSmoothing("IN" / "OUT" / "IN_OUT" / "NONE")` (signature verified in Forever API docs; values from <https://warcraft.wiki.gg/wiki/API_Animation_SetSmoothing>, which also says `OUT_IN` is now an alias of `IN_OUT`) | Doable, but only **four fixed curves**; the exact curve shapes are undocumented |
| custom `cubic-bezier(...)`, springs, overshoot (`OutBack`) | script tween with an easing function; or sample the curve once into a `C_CurveUtil.CreateCurve()` object (types Linear, Step, Cosine, Cubic; verified in Forever API docs) and evaluate it per frame | Doable, costs Lua per frame; use for a few widgets at a time, not for lists |
| `transition-colors` (state change fades the fill) | `VertexColor` animation with `SetStartColor` / `SetEndColor` (verified); or `Alpha` cross-fade between two textures (one per state), which also works for textures that are not flat colors | Doable |
| `transition-opacity` | `Alpha` animation | Doable |
| `transition-transform` (`scale-95`, `translate-y-px` on press) | `Scale` and `Translation` animations. A pressed "nudge" can also be a 1-unit offset of the content, as Blizzard buttons do | Doable |
| `animate-spin` | `Rotation` animation, `SetLooping("REPEAT")` | Doable |
| `animate-pulse` | `Alpha` 1 to 0.5, `SetLooping("BOUNCE")` | Doable |
| `animate-ping` | `Scale` to 2 plus `Alpha` to 0 in parallel, repeating, on a copy of the badge texture | Doable |
| `animate-bounce` | `Translation` with `BOUNCE` looping and `IN`/`OUT` smoothing | Doable, approximate curve |
| sprite or frame-by-frame effects | `FlipBook` animation over a sprite sheet | Doable (WoW-only extra) |
| enter/exit (`data-open:fade-in zoom-in-95`, `data-closed:fade-out zoom-out-95`) | play an `Alpha` + `Scale` group on show; on close, play the reverse group and call `Hide()` in its `OnFinished` script, which is Base UI's "keep mounted until the exit animation ends" pattern | Doable. **Gotcha:** protected frames cannot be shown or hidden by addon code in combat, so exit animations on secure widgets must not depend on hiding them in combat |
| interrupted transitions reverse smoothly (CSS) | AnimationGroups cannot change their end value mid-flight. Reversing is different (corrected in verification): `AnimationGroup:Play(reverse, offset)` and `GetElapsed()` exist in the Forever API docs, so a group can probably be played backwards from the point it had reached, instead of jumping. How `offset` counts in reverse is not documented; test in game | Partly: reversal of the same transition is probably doable with AnimationGroups (untested); retargeting to a new value needs script tweens |
| `motion-reduce:` / `motion-safe:` | a `motion.reduce` token from VaultUI settings that sets every duration to 0 (StandardUI `SUI.MotionTokens.reduce`; DaylightUI has a similar global motion switch) | Doable |
| `@keyframes` with many steps | several animations in one group with `SetOrder` | Doable, verbose; give style authors a helper that builds a group from a keyframe-like table |

Token shape recommendation: keep StandardUI's `motion = { duration = {...}, easing = {...}, reduce = bool }`, map easing names to the four smoothing values by default, and add an optional `easing.curves` table of named custom curves (sampled once into `CreateCurve` objects) for script tweens. Name animations as tokens too (`animation.spin`, `animation.pulse`, `animation.enter`, `animation.exit`), each a small table describing an AnimationGroup, so a style can change "how popovers enter" in one place, like Tailwind's `--animate-*`.

## 15. What "action system" should mean for VaultUI

### 15.1 What the sources actually have

- **Tailwind** has no actions, events or behaviour. Everything "interactive" in Tailwind is a **state variant**: a style that applies while a condition holds (`hover:`, `disabled:`, `aria-expanded:`, `data-[state=open]:`, `group-hover:`), plus **transitions** that animate between those styles. (Section 6, official docs.)
- **shadcn/ui and Base UI** put behaviour in the headless primitives. A component exposes **event handler props** (`onClick`, `onOpenChange`, `onValueChange`), **controlled or uncontrolled state** (`open` with `onOpenChange`, or `defaultOpen`), and sets **data attributes** for its state so styles can react. Base UI also has an `actionsRef` for imperative calls such as unmounting after a custom exit animation (official, <https://base-ui.com/react/handbook/animation>): "actions" there means **methods you call on the component**, not code the component runs for you.
- **WoW** already uses "action" for action bars and secure buttons (`SecureActionButtonTemplate` with `type = "action"`, `"spell"`, `"macro"` and others; community source: <https://warcraft.wiki.gg/wiki/SecureActionButtonTemplate>).

So the brief's "action system" most likely means two things at once: **how a component looks in each interaction state** (Tailwind's state variants) and **what code runs when the player interacts** (the brief's "action prop" with a "trigger"). Those are different jobs owned by different people, and should be two systems.

### 15.2 Proposal: four parts, each with an owner

| Part | Owner | What it is | Tailwind / web analog | WoW mechanism |
|---|---|---|---|---|
| **States** | component (library) | boolean flags the component sets: `hover`, `pressed`, `focused`, `disabled`, `checked`, `selected`, `open`, `invalid`, `loading`, `active`, `dragging`, `empty` (StandardUI §7) | Base UI's `data-*` state attributes | script handlers (`OnEnter`, `OnMouseDown`...) update flags |
| **State variants and transitions** | style (VaultUI or another suite) | recipe entries per state and per combination (`["checked+hover"]`), and how changes animate | `hover:bg-accent`, `data-open:animate-in`, `transition-colors` | resolved recipe tables; AnimationGroups (section 14.3) |
| **Events and handlers** | host addon (and plugins through hooks) | named events per component (`Click`, `OpenChange`, `ValueChange`); handlers passed as `on<Event>` props or added with `widget:On(event, fn)` | `onClick`, `onOpenChange` props; `addEventListener` | the library's own dispatcher, called from WoW script handlers |
| **Commands** (optional) | anyone registers; players and profiles bind | named, registered functions that data can refer to: `{ on = "Click", command = "vaultui.openBags" }` | VS Code commands, a router's named actions | a registry table; the handler is a normal Lua function |

Secure work stays outside all four: casting spells, using items and targeting must go through secure buttons whose attributes are set outside combat (StandardUI's `secure = true` and `attributes` props). An insecure Lua callback cannot do these things.

### 15.3 How the brief's "action prop with a trigger" fits

The brief imagines `action = { trigger = "click", run = function ... }`. That is a valid shape for **data-driven binding** (commands), but for code written in an editor, one prop per event is better:

- **Discoverable and typed:** LuaLS can type `onClick: fun(button: Vault.Button, mouseButton: string)` and `onValueChange: fun(slider: Vault.Slider, value: number)`. A generic `trigger` string plus `run` function loses the per-event signature.
- **Validated:** the component knows which events it has. An unknown `onClik` key can be flagged in dev mode; an unknown `trigger = "clik"` can too, but only at run time.

Recommended surface (original, illustrative):

```lua
local V = LibStub("VaultComponentsLib-1.0")

-- 1. Code written by an addon author: event-handler props, typed in the LuaLS contracts.
local settings = V:Button(parent, {
  text = "Settings",
  variant = "outline",                             -- intent; the style decides the look
  onClick = function(self, mouseButton) MyAddon:ToggleSettings() end,
})
settings:On("Click", function(self) MyAddon.stats.clicks = MyAddon.stats.clicks + 1 end) -- extra listener

-- 2. Data written by a player or stored in a profile: a command reference, no code.
V:RegisterCommand("myaddon.settings", function(ctx) MyAddon:ToggleSettings() end, { label = "Toggle settings" })
local layout = { component = "Button", props = { text = "Settings", action = { on = "Click", command = "myaddon.settings" } } }
```

Rules for the dispatcher:

1. Handlers run through an error-isolating call (`xpcall` with a handler that reports to the error catcher), so one plugin's broken handler does not stop the component or the other handlers.
2. Change handlers receive the new value (`onCheckedChange(self, checked)`), so a host never has to read the widget back inside its own handler. (A design rule proposed here, not a claim about Base UI internals.)
3. Controlled and uncontrolled state, following the React and Base UI convention: if the host passes `checked`, the host owns it and must update it from `onCheckedChange`; if it passes `defaultChecked` or nothing, the component owns it.
4. Plugins reach the same events through VaultUI's hook system, but cannot replace a component's built-in behaviour (that is what keeps "behaviour is mostly fixed by the component", as the brief asks).

### 15.4 "Raw Lua" as an action

**Verdict: risky; do not ship it as a general prop.**

- `loadstring` exists in WoW's Lua (community source: <https://warcraft.wiki.gg/wiki/Lua_functions>), so it is technically possible.
- A code string in saved variables or a shared profile is **arbitrary code execution from data**. Profile sharing (export strings) is a core feature of UI suites, so a malicious profile could carry code. Function values passed by an addon at run time do not have this problem: the addon is already running code.
- Code compiled by an addon is tainted like that addon's own code, so it gains nothing (it still cannot cast spells or touch protected frames in combat) while adding risk.
- Errors surface only when the string runs; LuaLS cannot check it; each string must be compiled and cached.

If power users later want custom code (WeakAuras-style custom triggers), make it a separate, explicit feature: a sandboxed environment via `setfenv` with a small allow-list of functions, the code shown to the player in full before any imported profile can enable it, and off by default. Until then, **commands** cover the "bind a UI element to behaviour without writing an addon" need safely.

### 15.5 Name

Avoid "action" in the API: it collides with action bars, action slots and the secure `type = "action"` attribute, which VaultUI's action-bar features will also use. Suggested names: **states** and **variants** (looks), **events** and **handlers** (code), **commands** (data-bound behaviour). The brief's word "trigger" should be reserved for the Base UI-style **part** that opens a popover, menu or dialog (`Popover.Trigger` becomes a `trigger` part or slot).

## Feasibility verdicts

| Idea | Verdict | Why |
|---|---|---|
| Tailwind-style token namespaces (`color`, `space`, `radius`, `shadow`, `text`, `font`, `motion`, `animation`) as Lua tables | **Doable, recommended** | Plain tables; already the StandardUI shape |
| Semantic tokens over a palette, with `-foreground` pairs (shadcn) | **Doable, recommended** | The core of "suite restyles everyone's components" |
| Opacity modifier `$primary/50` | **Doable, recommended** | Every WoW color setter takes alpha; resolve once |
| OKLCH tokens, OKLCH to sRGB with CSS gamut mapping in Lua 5.1 | **Doable** | Tested sketch; microseconds per color; run at resolve time, precompute built-ins at build time |
| Generating palettes from a hue at run time (player accent color) | **Doable** | About 0.6 ms per 286 colors in LuaJIT's interpreter; a few ms in game (estimate) |
| Reproducing Tailwind's exact palette by formula | **Not doable (and not needed)** | Tailwind's palette is hand-tuned per hue (v4 is v3's hand-picked colors with chroma raised by a per-color factor; section 2.3); either bundle the published OKLCH values (the tailwindcss repository is MIT-licensed, verified via the GitHub licence API and in verification via the npm registry and `LICENSE` file, so bundling needs the MIT notice kept) or design VaultUI's own |
| Utility strings parsed at run time as the **main** host API | **Bad idea** | Puts looks in host code, which defeats restyling and locks; untyped in LuaLS; typos at run time; ambiguity (`text-sm` vs `text-primary`) |
| Utility strings as optional sugar inside style definitions, compiled to tables | **Doable** | Cheap with caching; build-time compile and lint for VaultUI's own styles |
| State variants (`hover`, `pressed`, `checked+hover`...) | **Doable, recommended** | Component owns flags, style maps flags to looks; StandardUI §7 and §8 |
| State variants driven by **secret** combat booleans | **Partly** | Only two precomputed looks, applied with `SetAlphaFromBoolean` / `SetVertexColorFromBoolean`; no Lua branching. Color curves serve secret **numbers**, and only through Blizzard APIs that accept a curve (corrected in verification) |
| `group-*` (parent state) | **Doable** | Library propagates the parent's flags to child parts |
| `peer-*` (sibling state) | **Doable but rarely worth it** | Library-level "linked widget"; defer |
| Responsive breakpoints | **Not worth it** | No reflow in WoW; use size states from `OnSizeChanged` for resizable windows instead (container-query idea) |
| Dark mode | **Replace with token modes** | No OS signal; modes overlay token values |
| Arbitrary values (`p-[13px]`, `bg-[#hex]`) | **Doable** | Literals in recipe fields, gated by the style's lock policy |
| Two-stop vertical or horizontal gradients | **Doable** | `Texture:SetGradient` |
| Multi-stop, angled, radial gradients | **Partly** | Segments, rotated or pre-made assets, tinted radial textures |
| Conic gradients | **Partly** (corrected in verification; was "not doable") | No API for a smooth one; a stepped approximation from solid-color radial-progress wedges is possible in principle (untested) |
| Box shadows (layered) | **Doable, approximate blur** | Pre-blurred sliced textures |
| `drop-shadow` filter on arbitrary shapes | **Not doable** in general | No filter API; per-asset pre-blurred copies only |
| Text shadows with blur or several layers | **Partly** | One hard shadow per FontString, plus outline flags |
| `backdrop-blur` (frosted glass) | **Not doable** | No API blurs what is behind a frame; fake with overlays |
| Rounded corners | **Doable** | Sliced or quarter-circle textures, masks for images |
| SVG-based shapes (new in 12.1.0) | **Risky / unverified** | API exists on Forever; the community wiki documents an SVG 1.1 subset and addon-folder loading (corrected in verification), but none of it has been tested on Forever |
| Duration, easing (in, out, in-out) and keyframe-like animation tokens | **Doable** | AnimationGroups; four smoothing curves only |
| Arbitrary cubic-bezier or spring easing | **Doable, costs Lua per frame** | Script tweens or sampled curve objects; keep to a few widgets |
| Smoothly reversing interrupted transitions | **Partly** | Reversal is probably doable with `AnimationGroup:Play(reverse, offset)` (API verified, behaviour untested; corrected in verification); changing the target mid-flight needs script tweens |
| Event handler props and command registry ("actions") | **Doable, recommended** | Plain Lua functions, error-isolated dispatch |
| "Raw Lua" strings as actions | **Risky, not recommended** | Code execution from shared profiles; no gain in capability; untyped |
| Insecure callbacks that cast spells or use items | **Not doable** | Must be secure buttons with attributes set out of combat |

## Recommendations

1. **Adopt three token layers:** an optional palette (OKLCH source, sRGB at run time), semantic tokens with `-foreground` pairs (StandardUI `SUI.ColorTokens`), and per-component recipes. Hosts pass intent (`variant`, `size`, `tone`); styles own values.
2. **Keep StandardUI's token and recipe model** as the canonical form. It already matches Tailwind v4 plus shadcn in every place that matters. Changes worth making: add `space.unit` so numeric spacing means "multiples of the base"; add a single `radius.base` that the other radius steps derive from (shadcn's one-knob radius); allow token values written as `"oklch(L C H)"`; add `animation.*` tokens for enter, exit, spin and pulse; add optional `easing.curves`.
3. **Make utility strings optional sugar** compiled to recipe tables (section 12.5). Write a Bun build step for VaultUI's own styles that compiles and lints them; ship a load-time compiler with caching and dev-mode warnings for third-party styles. Never accept them as a host styling channel, never concatenate them at run time, and never call them "classes".
4. **Color math:** ship the OKLCH conversion with CSS Color 4 gamut mapping (section 13.3). Precompute built-in palettes and styles at build time; run it at resolve time for player customisation; never per frame.
5. **Resolve once, cache, restyle explicitly.** Cache resolved recipes by (style, mode, component, variant, size, tone, states). Keep a weak registry of live widgets and a `Restyle()` for style or mode changes, because WoW has no cascade.
6. **States:** components own the flags; styles map them; combinations use a fixed precedence order. Support a second, secret-safe path for states derived from combat data (two-look `...FromBoolean` methods).
7. **Rename and split "actions":** states and variants for looks; events and handlers (`on<Event>` props, `widget:On`) for code; a command registry for data-bound behaviour; secure attributes for anything protected. Do not support "raw Lua" strings in v1.
8. **Motion:** map duration and easing tokens to AnimationGroups; use script tweens only for custom curves or interruptible transitions; honour a global reduced-motion token; play exit animations before `Hide()`, except on protected frames in combat.
9. **Effects budget:** cap shadow layers per part (two), prefer sliced single textures over nine separate regions, and treat blur, conic gradients and drop-shadow filters as out of scope.
10. **Test SVG in game early** (Forever client): if `SetSVG` renders addon-shipped files with fills and gradients as the community wiki describes (two-stop gradients only, no arcs), it could replace some texture assets for shapes and icons.

## Open questions

1. **Palette:** does VaultUI ship Tailwind's 26-hue palette (MIT: keep the notice), its own palette, or only semantic tokens with no general palette?
2. **Utility strings at all?** Does the owner want them for their own styling work, or would typed tables with good LuaLS completion be enough? This decides whether the compiler and Bun lint step get built.
3. **Player-facing color editing:** should VaultUI's options offer an OKLCH picker (lightness, chroma, hue sliders) or stay with Blizzard's RGB/HSV picker?
4. **Commands:** should the command registry be part of VaultComponentsLib (usable without VaultUI) or VaultUI's internal API?
5. **Custom code:** is a WeakAuras-style sandboxed custom-code feature ever wanted? If yes, it needs its own decision record with the import-warning rules.
6. **SVG:** run an in-game test on Forever of `TextureBase:SetSVG` with an addon-shipped file (fills, strokes, gradients, rounded rects) before the renderer design is fixed, checking it against the feature list on the community wiki.
7. **Gradient interpolation:** confirm in game how the client interpolates `SetGradient` colors (encoded or linear RGB), to decide whether OKLab midpoints are needed.
8. **Animation smoothing curves:** measure the actual shapes of `IN`, `OUT`, `IN_OUT` in game, to map Tailwind's three `--ease-*` tokens honestly.
9. **Performance in game:** time the OKLCH conversion and the utility-string compiler in the Forever client with `debugprofilestop`, to replace the LuaJIT-based estimates here.
10. **Reversing animations:** test whether `AnimationGroup:Play(true, offset)` reverses a half-finished hover transition without a jump, and how `offset` counts in reverse (added in verification).

## Sources

### Tailwind CSS (official)

- Theme variables: <https://tailwindcss.com/docs/theme>
- Colors and opacity modifiers: <https://tailwindcss.com/docs/colors>
- States and variants: <https://tailwindcss.com/docs/hover-focus-and-other-states>
- Responsive design: <https://tailwindcss.com/docs/responsive-design>
- Dark mode: <https://tailwindcss.com/docs/dark-mode>
- Adding custom styles (arbitrary values, `@utility`, `@custom-variant`): <https://tailwindcss.com/docs/adding-custom-styles>
- Styling with utility classes (composition, conflicts): <https://tailwindcss.com/docs/styling-with-utility-classes>
- Detecting classes in source files: <https://tailwindcss.com/docs/detecting-classes-in-source-files>
- Transition property: <https://tailwindcss.com/docs/transition-property>
- Animation: <https://tailwindcss.com/docs/animation>
- Upgrade guide (v3 to v4 changes): <https://tailwindcss.com/docs/upgrade-guide>
- Tailwind CSS v4.0 release post: <https://tailwindcss.com/blog/tailwindcss-v4>
- Default theme file, read directly: <https://github.com/tailwindlabs/tailwindcss/blob/main/packages/tailwindcss/theme.css>; latest release v4.3.5 via the GitHub releases API

### shadcn/ui and Base UI (official)

- Theming: <https://ui.shadcn.com/docs/theming>
- Base UI flavour button: <https://github.com/shadcn-ui/ui/blob/main/apps/v4/registry/bases/base/ui/button.tsx>
- A named style sheet: <https://github.com/shadcn-ui/ui/blob/main/apps/v4/registry/styles/style-vega.css>
- Base UI styling: <https://base-ui.com/react/handbook/styling>
- Base UI animation: <https://base-ui.com/react/handbook/animation>

### Color science (standards)

- W3C CSS Color Module Level 4 (Oklab and OkLCh section 9.2; gamut mapping section 14.2.1): <https://www.w3.org/TR/css-color-4/>

### WoW: Forever API (verified locally)

- Blizzard API documentation for the Forever client, queried with `luajit tools/api.lua` in `~/Developer/Game Mods/DaylightUI` and read in its `tests/blizzard/` (pinned Gethe/wow-ui-source, branch `forever`): `SetGradient`, `SetColorTexture`, `SetVertexColor`, `SetTextColor`, `SetShadowColor`, `SetShadowOffset`, `SetBlendMode`, `AddMaskTexture`, `SetTextureSliceMargins`, `SetSnapToPixelGrid`, `SetSVG`, `CreateVectorGraphics`, `SetRadialProgressBar*`, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`, `C_CurveUtil` (`CreateCurve`, `CreateColorCurve`, `EvaluateColorFromBoolean`), `C_ColorUtil`, `CreateAnimation`, `SetSmoothing`, `SetFromAlpha`, `SetScaleFrom`, `SetStartColor` (AnimVertexColor), `SetLooping`, `SetOnUpdateMode`, `GetPhysicalScreenSize`, `GetEffectiveScale`, `UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED`, `GetButtonState`
- Blizzard UI source, branch `forever`: `Interface/AddOns/Blizzard_SharedXMLBase/Color.lua`, `Blizzard_SharedXML/ColorUtil.lua`, `Blizzard_SharedXML/EasingUtil.lua`, `Blizzard_SharedXML/Interpolator.lua`, `Blizzard_SharedXML/PixelUtil.lua` (<https://github.com/Gethe/wow-ui-source/tree/forever>)

### WoW (community)

- Draw layers: <https://warcraft.wiki.gg/wiki/Layer>
- `SetGradient`: <https://warcraft.wiki.gg/wiki/API_TextureBase_SetGradient>
- `SetSmoothing`: <https://warcraft.wiki.gg/wiki/API_Animation_SetSmoothing>
- `SetSVG`: <https://warcraft.wiki.gg/wiki/API:TextureBase_SetSVG>
- Patch 12.1.0 API notes (SVG, radial progress, `SetOnUpdateMode`): <https://warcraft.wiki.gg/wiki/Patch_12.1.0/API_changes/notes>
- Lua functions available in WoW: <https://warcraft.wiki.gg/wiki/Lua_functions>
- `SecureActionButtonTemplate`: <https://warcraft.wiki.gg/wiki/SecureActionButtonTemplate>
- LuaLS annotations: <https://luals.github.io/wiki/annotations/>

### Prior art read for ideas (not copied)

- The owner's StandardUI draft: `~/Developer/Game Mods/StandardUI/docs/SPEC.md`, `contracts/Tokens.lua`, `contracts/Style.lua`, `contracts/components/Actions.lua`
- DaylightUI (source-available, read only): `Palette.lua` (named color roles, in-place repaint), `Motion.lua` (speed tokens, global motion switch), `Core.lua` (UI scale note)

### Scratch measurements

Not in the repo: `/private/tmp/claude-501/s/019093896678/scratchpad/sketch.lua`, `gamut.lua`, `parse.lua`, run with LuaJIT 2.1 on macOS, JIT on and off.

## Verification

Adversarial fact-check, 2026-12-17. Changed text is marked "(corrected in verification)"; claims whose evidence was upgraded without a change in meaning are marked "(confirmed in verification)".

### What was checked, and how

| Claim | How | Result |
|---|---|---|
| Tailwind v4.3.5 is the latest release, published 2026-11-06; MIT licence | npm registry metadata for `tailwindcss`; `LICENSE` and `package.json` at tag `v4.3.5` (the GitHub REST API was rate-limited) | Confirmed |
| 26 hues x 11 shades = 286 colors, plus black and white; red-500, blue-500, amber-500, neutral-950 values; text, radius, breakpoint, container, blur, ease, animate and default-transition values; shadows at 5 to 25 % alpha | `theme.css` at tag `v4.3.5`, read directly | Confirmed |
| "Earlier versions had 22; the docs page still says 22 in one place" | Counted `--color-*-500` in `theme.css` at `v4.0.0`, `v4.1.0`, `v4.2.0`, `v4.3.0`; searched the theme and colors docs pages | 22 until v4.1, 26 from v4.2.0 confirmed; no "22" on the docs pages. **Corrected** |
| v4 opacity modifier compiles to `color-mix(in oklab, ...)`; `--spacing` multiples; OKLCH for the P3 gamut; v3 to v4 renames; left-to-right variant stacking; `hover:` behind `@media (hover: hover)` | v4.0 blog post and upgrade guide pages | Confirmed |
| Palette is hand-tuned and descends from v3 | Converted the site's hex table (v3 values) to OKLCH and compared with v4 `theme.css` | Confirmed: same hue, lightness within 0.01, chroma x0.99 to x1.16 |
| Sketch output hex (`#fb2c36`, `#2b7fff`, `#155dfc`, `#00c950`, `#737373`) "matches what tailwindcss.com shows; the site computes hex in the browser" | Extracted the sketch from this file and ran it in LuaJIT (JIT on and off) and PUC-Rio Lua 5.4.9; read the colors page's JavaScript bundle | Sketch output reproduced exactly. The site ships a static hex table holding the **v3** values (red-500 `#ef4444`). **Corrected** |
| Sketch follows CSS Color 4 gamut mapping; JND 0.02, epsilon 0.0001; HSL hue example (6.3 vs 35.7 degrees) | Current W3C CSS Color 4 draft, sections 7, 9.2, 14.2, 14.2.2 | Sketch matches the binary-search pseudocode step by step. The spec now allows **three** algorithms, not one default. **Corrected** |
| OKLCH timings (0.5 / 3.5 microseconds, 0.6 ms per palette) | Re-timed the extracted sketch | In-gamut 0.3 microseconds; out-of-gamut 0.4 to 6 microseconds depending on chroma; palette 0.5 ms (LuaJIT interpreter), 0.57 ms (PUC-Rio 5.4). Table **corrected** for the out-of-gamut range |
| Utility parser timings (4.9 microseconds, 0.007 cached, 1.9 KB) | Re-ran the scratch `parse.lua` in LuaJIT and PUC-Rio Lua 5.4.9 | Reproduced; PUC-Rio 5.4: 7.9 microseconds, 2.3 KB. Added |
| shadcn: `cn-button-variant-*` hooks in Base UI `button.tsx`; `style-vega.css` defines them with `@apply`; nova, luma (also maia, lyra, mira) exist; `duration-100` and zoom-95 enter/exit; theming radius multipliers, base colors, primary values | Raw files on shadcn-ui/ui `main`; ui.shadcn.com theming page | Confirmed |
| Base UI `actionsRef` and keep-mounted-until-exit | base-ui.com animation handbook | Confirmed |
| Forever API: `SetGradient` (refuses secrets), `SetVertexColor`, `SetColorTexture`, `SetTextColor` on FontString (take secrets), `SetTextureSliceMargins` and slice modes Stretched/Tiled, `SetSmoothing`, `SetLooping`, `CreateAnimation`, `SetStartColor`, `SetAlphaFromBoolean`, `SetVertexColorFromBoolean`, `C_CurveUtil.*`, curve types, `SetSVG` (TextureBase and VectorGraphics), `CreateVectorGraphics`, `SetRadialProgressBar*`, `SetOnUpdateMode` and its modes, `SetShadowOffset`/`SetShadowColor`, `SetBlendMode`, `AddMaskTexture`, `SetRotation`, `GetButtonState`, `GetPhysicalScreenSize`, `UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED`, `C_ColorUtil.ConvertHSVToRGB` | `luajit tools/api.lua <Name>` in the DaylightUI checkout and the `tests/blizzard/` files (pinned Gethe/wow-ui-source `e3ecc27b64`, branch `forever`) | Confirmed, except the color-curve claim below |
| "All four [`...FromBoolean` and color curves] take secret arguments from addon code" | Same docs: `CreateColorCurve` has no arguments; `LuaColorCurveObject:Evaluate` is `AllowedWhenUntainted` (refuses secrets from addon code); `UnitHealthPercent` takes a curve | **Corrected** (section 6 and feasibility table) |
| Animation types | `SimpleAnim*APIDocumentation.lua` files | Confirmed (type strings `LineScale` and `LineTranslation` are inferred from the file names `ScaleLine` and `TranslationLine`) |
| Animation groups cannot reverse smoothly | `SimpleAnimGroupAPIDocumentation.lua`: `Play(reverse, offset)`, `Restart(reverse, offset)`, `GetProgress`, `GetElapsed` | **Corrected**: reversal probably possible; semantics untested |
| No blur or filter API | Searched all pinned API doc files for "blur" and "feather" | Confirmed: only `SetRadialProgressBarFeather` |
| `EasingUtil.lua`, `Interpolator.lua`, `PixelUtil.lua`, `Color.lua`, `ColorUtil.lua` on the `forever` branch; easing families | Fetched from raw.githubusercontent.com; listed `EasingUtil` functions | Confirmed (quadratic, cubic, quartic, quintic, exponential in/out/in-out; back in and out only) |
| `SetSmoothing` values and `OUT_IN` alias; `SetGradient` edge meaning; draw layers and sublevels -8 to 7; `HIGHLIGHT` shown on mouse-over; SVG added in 12.1.0; addon SVG bug fixed; `SetOnUpdateMode` in 12.1.0; loop and blend values | warcraft.wiki.gg pages cited in this document, plus `API_AnimationGroup_SetLooping` and `API_TextureBase_SetBlendMode` | Confirmed |
| "Which SVG features render ... is undocumented" | warcraft.wiki.gg `UIOBJECT_VectorGraphics` and the 12.1.0 API notes | Documented by the community (feature subset, addon-folder examples, `VectorGraphics` lacks rotation, masking and tex coords). **Corrected**; still untested on Forever |
| `ColorPickerFrame` is RGB/HSV | `Blizzard_ColorPickerFrame/Mainline/ColorPickerFrame.xml` on `forever`; `SimpleColorSelectAPIDocumentation.lua` | Confirmed |
| DaylightUI `Palette.lua` weak-keyed repaint, skip changed regions, never keep a secret alpha; `Motion.lua` speeds and switch; `Core.lua` UI-scale note | Read the files | Confirmed |
| StandardUI `SUI.Tokens` namespaces (including `custom`), `SUI.ColorRef` `"$primary/40"`, spacing steps 0 to 32, lock values, `SUI.Gradient`, `motion.reduce`, `TextSizeDef.lineSpacing`, SPEC sections 4.2, 5.4, 7, 8.1, 9.3, 11, 16, 18, secure props in `Actions.lua` | Read `contracts/` and `docs/SPEC.md` | Confirmed |
| Brief wording ("action", "trigger", "raw Lua", Tailwind) | `docs/plan/BRIEF.md` | Confirmed |
| LuaLS has no template-literal types | LuaLS annotations page | Confirmed (string-literal aliases and `@enum` only) |

### Corrections made

1. Summary and section 13.3: the sketch's hex values are not what tailwindcss.com shows. The site ships a static table of v3 hex values; no official source confirms the v4 sRGB values.
2. Section 2.1: the 22-hue history is now verified per tag; the claim that a docs page still says 22 was removed.
3. Section 2.3: added the verified v3-to-v4 relation (same hue and lightness, raised chroma).
4. Section 2.4 and 13.2: CSS Color 4 allows three gamut-mapping algorithms; binary search is one of them, not "the default". Added the count of out-of-gamut colors (95 of 286).
5. Section 6 and the feasibility table: color curves do not take secret arguments from addon code; they reach secret numbers only through Blizzard APIs that accept a curve.
6. Section 12.3 and 13.4: added PUC-Rio Lua 5.4 timings; widened the out-of-gamut conversion cost to 0.4 to 6 microseconds.
7. Section 14.1: a gradient driven by combat data has workarounds (a gradient texture file tinted with a secret color, or two textures switched by `SetAlphaFromBoolean`); conic gradients can be approximated in steps; SVG radial gradients noted.
8. Section 14.2 and the feasibility table: SVG features are documented by the community wiki (not by Blizzard), including addon-folder loading and `VectorGraphics` limits.
9. Section 14.3 and the feasibility table: `AnimationGroup:Play(reverse, offset)` exists, so smooth reversal is probably possible; added open question 10.
10. Section 13.5, 14.2, 14.3: `ColorPickerFrame`, blend-mode values and loop values moved from "from memory" to confirmed.

### Still unverified

- The hex values commonly quoted for v4 colors (`#fb2c36` and so on): no official Tailwind source was found; the match rests on memory.
- In-game behaviour on Forever: SVG rendering and file loading, `SetGradient` interpolation space, the exact curves of `IN`/`OUT`/`IN_OUT`, `Play(reverse, offset)` semantics, stepped conic wedges, tinting a gradient file with a secret color, and all timings (only LuaJIT and PUC-Rio 5.4 on macOS were measured, not WoW's Lua 5.1).
- The `uiScale` CVar behaviour, and whether WoW offers any reduced-motion signal (none found in the pinned API docs).
- That shadcn's per-style sheets date from 2026 (the files exist on `main`; their history was not checked because the GitHub API was rate-limited).
- That gradient utilities default to OKLab interpolation in every form (the docs show `in oklab` for angled gradients; the `to-*` forms were not traced).
