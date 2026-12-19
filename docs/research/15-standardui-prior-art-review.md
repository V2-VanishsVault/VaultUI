# StandardUI prior-art review for VaultComponentsLib

Research note 15. Status: complete (first pass). Date: 2026-12-17.

Goals come from [`../plan/BRIEF.md`](../plan/BRIEF.md). [ADR-0002](../decisions/ADR-0002-build-our-own-suite-instead-of-daylightui.md) already records that VaultComponentsLib "evolves from" the owner's StandardUI draft; this note says what to keep, what to change, what is missing and how to get from one to the other.

## Summary

- **StandardUI is a sound base, and most of it should carry over unchanged.** Its core split (a host builds with components and props; a styler supplies tokens, recipes and renderers; behaviour belongs to the library, looks to the style) is the brief's VaultComponentsLib/VaultUI split, and it matches shadcn/ui plus cva closely. Tokens, scales, parts, slots, states, recipes, the lock policy, the renderer rules and the LuaLS contract files are worth keeping.
- **The Lab has not been run in game.** There is no `StandardUI_Lab` SavedVariables file in the Forever `WTF` folder, and the AddOns symlink was created after the client last wrote saved variables. What is proven is that its code is valid against a stubbed API: I re-ran `luajit tools/headless_check.lua .` and got 168 setting combinations, 0 problems. Every visual question in SPEC section 20 is still open.
- **The draft needs re-aiming, not rewriting:** from "suite-neutral library for Retail, Classic and Forever, styled by any suite" to "Forever-only library whose primary styler is VaultUI, open to other authors". That means a new LibStub name, dropping the Blizzard Retail and Classic styles, a fallback style for third-party hosts that yields to VaultUI, and Forever-native drawing (one-texture nine-slice, native radial status bars, native pixel rounding).
- **Gaps against the brief:** named actions and input bindings (behaviour props), motion and keyframe animation tokens, richer gradients, keyboard focus and accessibility, data components (virtual lists, tables, trees) and most game components. Two ordering bugs in the resolution rules defeat hover styling when a host passes shape props or a compound rule mentions a state.
- **Main risks:** region cost of the rounded-corner technique (28 regions for one card with shadow and border), resolver work and garbage on every hover, a flex layout engine that must measure text which may be secret (Forever returns secret sizes and `SetWidth` errors on them), and LibStub's upgrade-in-place model for a library that holds live widgets and ships its own textures.
- **Recommendation: evolve, in this order.** Run the Lab in game and add the tiles it lacks; copy the contracts into the monorepo under new names as contract 0.x; build the resolver and Box renderer with three components end to end and measure them; then grow the catalog. Six ADRs are needed (listed under [Recommendation](#8-recommendation)).

## How this was checked

| Label | Meaning |
|---|---|
| **[read]** | Read in the owner's `StandardUI` or `StandardUI_Lab` folders (path given). This is the owner's own work. |
| **[ran]** | I ran it on this machine (command given). |
| **[client]** | Checked in the installed Forever client folder (`/Volumes/FTL/Gaming/World of Warcraft/_forever_`). |
| **[api]** | Verified in Blizzard's API documentation for Forever, with `luajit tools/api.lua <Name>` in the DaylightUI checkout or in `Blizzard_APIDocumentationGenerated` on the `forever` branch of Gethe/wow-ui-source. Proves that a method exists and gives its secret-value rules; does not prove runtime behaviour. |
| **[src]** | Read in Blizzard's Forever UI source (Gethe/wow-ui-source, branch `forever`, fetched 2026-12-17). |
| **[daylight]** | Seen in DaylightUI code that has shipped and run in game. Read to learn; nothing copied. |
| **[wiki]** | warcraft.wiki.gg (URL in [Sources](#sources)). |
| **[note NN]** | Established in another research note in this folder. |
| **[unverified]** | Inference or memory. Needs an in-game test before anything depends on it. |

Read in full: `StandardUI/README.md`, `.luarc.json`, `docs/SPEC.md` (674 lines), `contracts/Core.lua`, `contracts/Style.lua`, `contracts/Tokens.lua`, the nine files in `contracts/components/` (corrected in verification: the folder holds nine, as the Sources list shows), both files in `examples/`; `StandardUI_Lab/README.md`, `StandardUI_Lab.toc`, `Render.lua`, `Lab.lua`, `tools/headless_check.lua`, `tools/make_assets.py`, and the `Media/` file list. Nothing from third-party code is reproduced here; the small code blocks are written for this note.

## 1. The StandardUI model

StandardUI's README gives its status as a draft spec and contracts with no implementation [read]. It has three parts:

1. `docs/SPEC.md`: the model in prose, 20 sections.
2. `contracts/*.lua`: LuaLS definition files (`---@meta`) with types and signatures only; the game never loads them. `.luarc.json` sets `runtime.version` to Lua 5.1 and puts `contracts` on the language server's library path, so editors get completion and type checks [read]. Web analogy: a `.d.ts` file written before the library.
3. `examples/`: a made-up suite, "Lumen", registering a style (`RegisterStyle.lua`), and an AddOn building a "Group Finder" window (`UsingComponents.lua`).

### 1.1 Roles and terms

| StandardUI term | Meaning | Web analogy |
|---|---|---|
| Host | An AddOn that builds its UI from components | An app that uses a component library |
| Styler | An AddOn (usually a suite) that registers a style | A theme package |
| Component / widget | A kind (`Card`) / one live instance of it | A React component / a mounted instance |
| Part | A named piece of a component (`root`, `title`); the unit of styling | shadcn's `data-slot` |
| Slot | A part that takes children | `children` and named slots |
| State | A boolean flag (`hover`, `checked`) | `data-state`, `:hover` |
| Prop | A value the host passes | props |
| Token / scale | A named design value / an ordered set of keys (`none sm md lg`) | CSS custom properties / a Tailwind scale |
| Recipe | How one component looks, per part, variant and state | a `cva()` definition |
| Renderer | Code that draws a part from its resolved recipe | a paint routine (no direct web equivalent) |
| Style | Tokens + recipes + renderers under one name | a shadcn theme plus its component CSS |

### 1.2 The split everything rests on

The library owns frames, scripts, events, behaviour, position, size, show and hide, strata, layout, parts, slots, states, combat lockdown, pooling, focus and sound hooks. A style owns every texture, color, font and border, plus the geometry *values* the library reads (padding, gap, sizes, border widths, the insets its renderers report). A renderer never calls `SetPoint`, `SetSize`, `Show`, `Hide` or `SetParent` on a part frame (SPEC section 3) [read]. The reason given: visual changes are allowed on protected frames in combat, geometry changes are not.

This is the Base UI / shadcn split (behaviour primitives under, looks over) [note 05] and the brief's "behaviour is mostly fixed by the component" in one rule. **Keep.**

### 1.3 Primitives and how they are drawn (SPEC section 4)

Five primitives: **Box** (fill, border, radius, shadows, ring, overlay), **Text** (a FontString), **Icon**, **Image**, and **Art** (Blizzard-style nine-slice chrome inside a Box) [read].

| CSS idea | StandardUI technique |
|---|---|
| `border-radius` on a fill | Nine-slice: four corners from one antialiased white quarter-disc texture, tinted; edges and center are plain white textures. "One asset gives any radius." |
| `border` with radius | Two stacked rounded rects (outer in the border color, inner inset by the border width with radius `max(0, r - w)`). For transparent fills, quarter-ring textures at a few width-to-radius ratios. |
| `border` without radius | Four edge textures, so per-side widths and textured or gradient borders work. |
| `box-shadow` | A nine-slice of pre-blurred corner and edge art, offset, spread and tinted; lists of shadows; `inset = true` for inner shadows. Drawn outside the frame, never changing its hit area. |
| `outline` / focus ring | `ring`: a line outside the border, optional gap. |
| `linear-gradient` | Vertical or horizontal only; on rounded fills each nine-slice piece gets the slice of the gradient it covers. No diagonals. |
| `z-index` inside a component | A fixed map from logical layers (`shadow`, `border`, `fill`, `overlay`, `content`, `decoration`, `highlight`, `ring`) to WoW draw layers and sublevels. |
| `border-radius` on an image | The image split into a nine-slice by texture coordinates, a quarter-circle mask on each corner piece; `fit = cover` crops by texture coordinates. |

Units: border widths are **physical pixels** (`thin = 1` is one screen pixel at any UI scale); everything else is **UI units** and scales with the player's UI scale. Limits are stated plainly: radius is clamped to half the shorter side, child frames clip only to rectangles, per-side borders need radius `none`, solid borders only.

### 1.4 Tokens, scales and color references (SPEC section 5, `Tokens.lua`)

**Color tokens** are shadcn-style semantic pairs: `background`/`foreground`, `card`, `popover`, `primary`, `secondary`, `muted`, `accent`, `destructive`, `success`, `warning`, `info` (each with a `...Foreground`), plus `border`, `input`, `ring`, `overlay`, `shadow`, `highlight`, `selection`, `link`. The table is open: styles may add names. **Game tokens** default to the client's own colors and can be restyled: `game.quality[0..8]`, `game.class`, `game.faction`, `game.reaction`, `game.power` [read].

**Color references**, accepted anywhere a recipe takes a color: `"$primary"`, `"$primary/40"` (40 % alpha, like Tailwind's `bg-primary/40`), `"$tone"` and `"$toneForeground"` (the widget's current tone pair), `"$game.quality.4"`, `"#RRGGBB"` or `"#RRGGBBAA"`, and literal `{ r, g, b, a }` tables.

**Scales** (Base values):

| Scale | Keys | Base values |
|---|---|---|
| `space` (UI units) | `none xxs xs sm md lg xl 2xl 3xl` | 0 2 4 6 8 12 16 24 32 |
| `radius` (UI units) | `none xs sm md lg xl 2xl full` | 0 2 4 6 8 12 16, `full` = pill |
| `border` (physical px) | `none hairline thin medium thick` | 0 1 1 2 3 |
| `shadow` | `none xs sm md lg xl inner` | soft, low-alpha black |
| `text` | `xs sm base lg xl 2xl 3xl` | 10 11 12 14 16 20 24 |
| `size.control` | `xs sm md lg xl` | 18 22 26 32 40 |
| `size.icon` | `xs sm md lg xl 2xl` | 12 14 16 20 24 32 |
| `opacity` | `disabled muted scrim` | 0.45 0.7 0.6 |
| `motion.duration` | `instant fast normal slow` | 0 0.1 0.18 0.3 s |

Also in `Tokens.lua`: `size.avatar`, `size.itemSlot`, `size.scrollbar`; `motion.easing` (named easings mapped to WoW's four smoothing values `NONE IN OUT IN_OUT`) and `motion.reduce`; `layer` (a frame strata per overlay kind: window, popover, menu, tooltip, toast, modal); `sound` (SoundKit IDs per interaction, or `false` for silence); `tones` (tone to token-pair map); `custom` (free space). **Fonts** are families (`body`, `strong`, `heading`, `mono`, `number`), each a file (or `lsm:Name` for LibSharedMedia), flags, shadow, a size multiplier and the locales its glyphs cover, with fallback to the client font for other locales. **Modes** are named token overlays (`compact`, `light`, `highContrast`) applied to a subtree by the `mode` prop.

### 1.5 Parts, slots and states (SPEC sections 6, 7)

- Each component declares a **fixed, versioned list of parts**. Adding a part is a minor contract bump; renaming or removing one is a major bump. Parts are **lazy**: a part with no content and nothing visible in its resolved recipe is never created, "so a Card without a footer costs nothing for its footer".
- Hosts may read a part (`widget:Part("title")`) but change its look only through props or `parts` overrides, because the next restyle would undo direct edits.
- **13 states:** `hover`, `pressed`, `focused`, `disabled`, `checked`, `indeterminate`, `selected`, `open`, `invalid`, `loading`, `active`, `dragging`, `empty`. Hosts may set `disabled`, `checked`, `indeterminate`, `selected`, `invalid`, `loading`; the component sets the rest. Combinations are styled with `+`: `states = { ["checked+hover"] = ... }`.

### 1.6 Recipes, variants and compound variants (SPEC section 8, `Style.lua`)

A recipe (`SUI.Recipe`) has `defaults` (default props), `base` (per-part recipes), `variants` (axis, then value, then per-part recipes), `compound` (rules `{ when = {...}, set = {...} }` whose `when` can list several values and can name states), `states`, `transitions` (per part: duration, easing, and which properties animate, limited to fill, border, opacity, color, shadow and ring) and `extend` (decoration after every part is drawn). Variant axes default to `variant`, `size`, `tone`; components add their own (Card adds `mediaPlacement`). A style may invent axis values (Lumen's `variant = "glass"`); a host asking for an unknown value gets the axis default. In recipes, `false` means "remove" and `nil` means "inherit" [read].

**Tokens-only styles work** because the Base recipes reference only tokens: a suite is on-brand everywhere with one small table, and a component added later is on-brand in every existing style the day it ships (SPEC section 8.2). For a library other authors use, this is the most valuable property in the spec.

### 1.7 Resolution order (SPEC section 8.1)

For each part the resolver merges, later winning: (1) library defaults (the Base recipe), (2) inherited styles, outermost first, (3) this style's `base`, (4) variants, one axis at a time in declared order, (5) matching `compound` rules in order, (6) states (single states in a fixed order, then `+` combinations, more specific last), (7) host shape props (`radius`, `border`, `shadow`, `padding`) on the component's surface part unless the style locks them, (8) instance `parts` overrides unless locked. Prop defaults resolve separately: library default, then style `defaults`, then host prop. Section [4.3](#43-two-bugs-in-the-resolution-order) shows two problems with steps 5 to 7.

### 1.8 Props, tones and the lock policy (SPEC section 9)

Every component accepts common props: `variant`, `size`, `tone`, `radius`, `border`, `shadow`, `padding`, `width`/`height` (number, `"auto"`, `"fill"`), `disabled`, `style` (pin a subtree to a style), `mode`, `parts` (per-part overrides, the `className` analog), `tooltip`, `name` (global frame name), `onShow`, `onHide`. A `tone` picks a color pair, so recipes written with `$tone` work for every tone at once.

Hosts express **intent** with scale keys; stylers decide **values** (`radius = "lg"` means "large, as this suite defines large"). A style limits host overrides per family (`radius`, `border`, `shadow`, `padding`, `color`, `font`, `parts`) with a lock: `open` (default: keys and raw values used), `scale` (raw values snap to the nearest key), `fixed` (the recipe always wins). Tailwind has no such idea; it is what lets a suite keep its look consistent across other people's AddOns.

### 1.9 Composition and layout (SPEC section 10)

Content can be passed **declaratively** (props such as `title`, `media`, `footer.actions`) or **compositionally** (`card:Slot("content"):Add(widget, opts)`), and both mix. Every slot is a **flex-like container**: `direction` (column or row), `gap`, `padding`, `align` (cross axis), `justify` (`start center end between`), `wrap`; children take `width`/`height` (number, `auto`, `fill`), `grow`, `align`, `order`. Text height is measured after width is known, so wrapped text sizes cards correctly. Layout runs batched on the next frame and never in a protected path during combat for secure widgets. `Stack`, `Row` and `Column` expose the container as a component.

### 1.10 Styles: registration, choice and scope (SPEC section 11)

`Lib:RegisterStyle(name, def)` takes `api` (contract version), `label`, `inherits` (default `"Base"`), `priority`, `available()`, `tokens`, `modes`, `components` (recipes), `renderers`, `assets`, `lock`, `OnActivate`/`OnDeactivate`, and returns a handle with `SetTokens` and `SetRecipes` for live changes (a suite's accent color changes and every widget restyles). **One active style applies globally**; the styler activates it from its own settings; with no explicit choice the highest-priority available style wins, else the Blizzard style for the client. A host may pin a subtree to a style or mode for deliberate design choices. Switching restyles every live widget; geometry changes on secure widgets wait for `PLAYER_REGEN_ENABLED`. Events go through CallbackHandler (`StyleRegistered`, `StyleActivated`, `Restyled`, `StyleError`). An optional `StandardUI_Options` AddOn would save the choice for players with no suite or two suites.

### 1.11 Renderers (SPEC section 12)

A custom renderer has `Build` (create regions once), `Apply` (draw for the current recipe and states), optional `Insets` (chrome the layout must keep content clear of) and `Release`. Rules: draw only on `ctx.frame` with pooled regions from `ctx:Texture`, `ctx:Mask`, `ctx:FontString`; never move, size, show, hide, reparent or re-script frames; read values through `ctx:Color` and `ctx:Token` so modes and scopes work; run in `pcall`, and after 3 errors for one part the renderer is disabled for the session, the part falls back to the Base renderer and `StyleError` fires. `ctx:DrawBox(recipe)` lets a renderer compose with the built-in Box instead of re-implementing it.

### 1.12 Extension, assets, built-in styles, combat, versioning, tools

- **Third-party components:** `Lib:RegisterComponent(kind, def)` with parts, a surface part, variant axes, states, default props, a tokens-only Base recipe, the root frame type or template, a `secure` flag, `Construct`/`Update`/`Layout`/`Measure`/`Release`, and the component's own `version`. Names carry a prefix (`"MyAddon.LootCard"`). A registered component is styled exactly like a built-in.
- **Assets** (all original): white, a 256 px quarter disc, quarter rings, shadow corner and edge, masks, and white tintable glyphs (chevron, check, dash, close, dot, spinner). Styles register their own as `"asset:name"`.
- **Built-in styles:** Base (neutral, flat, dark, sharp corners, thin borders, no shadows; the reference every style inherits), Blizzard-Retail, Blizzard-Classic and Blizzard-Forever, each offered only when `available()` finds its art (`C_Texture.GetAtlasInfo`, file IDs). Default with no styler: the Blizzard style matching `WOW_PROJECT_ID`.
- **Combat, taint, secrets** (SPEC section 16): never hooks or modifies Blizzard frames; secure-capable components (`Button` with `secure = true`, `ItemSlot`) come from secure templates and are created and reconfigured only out of combat, but stay stylable in combat; combat values go straight to `StatusBar:SetValue` and `FontString:SetText`, never compared, so secret values display. Recipes branch on states, never on values.
- **Versioning** (SPEC section 17): LibStub `LibStandardUI-1.0`, newest minor wins; `Lib.contract = { major, minor }`; minor bumps add, major bumps remove or rename (a new LibStub major would ship alongside); styles declare `api`, a different major is refused with one chat line, an older minor works and unknown parts and tokens fall back; unknown recipe keys are ignored (with a dev-mode warning) so newer styles load on older libraries; `@since` tags in the contracts.
- **Developer tools** (SPEC section 18): dev mode (warnings for unknown keys, ignored locked overrides, missing fonts, low text contrast, renderers that touch geometry), `/sui gallery` (every component, variant, size, tone and state, side by side across styles), `/sui inspect` (hover a widget to see its parts, states and resolved recipe, with the resolution layer that set each value).

### 1.13 Catalog (contract 1.0)

38 component kinds (36 if `Stack`, `Row` and `Column` count as one container) [read, `Core.lua` `SUI.ComponentKind`]:

| Family | Components |
|---|---|
| Primitives | Box, Text, Icon, Image, Stack/Row/Column, Spacer, Separator, ScrollArea, Kbd |
| Containers | Card (the reference component: 20 parts, 5 slots, 4 variant axes) |
| Actions | Button, Toggle, ToggleGroup, Badge |
| Forms | Label, Field, Input, Textarea, Checkbox, Switch, RadioGroup, Slider, Select |
| Overlays | Window, Popover, Tooltip, Menu, Toast |
| Navigation | Tabs, Accordion |
| Feedback | Progress, Alert, Spinner, Skeleton |
| Game | ItemSlot, Avatar |

Each contract lists parts, states, variant axes, events and methods. The contracts are consistent with the SPEC and detailed enough to implement from; the Card, Select, Slider and Window contracts in particular already show the level of versatility the brief asks for.

## 2. What the Lab proved and what it left open

### 2.1 What it is

`StandardUI_Lab` is a test AddOn for what its README calls the riskiest part of the spec: rounded corners, borders, shadows and rounded images, in a game with no CSS [read]. Its TOC lists `## Interface: 16001, 120001, 11508` (Forever, retail 12.0.1 and Classic Era 1.15.8), saves `StandardUILabDB`, and opens with `/suilab`.

The window has 12 tiles, each drawing the same shape with a different technique; sliders (radius 0 to 48, border 0 to 8 px, shadow blur, spread and y offset, fill alpha) and toggles (checkerboard, gradient fill, shadow, mask wrap mode, pixel snapping); a verdict button per tile that saves "looks right" or "broken" together with the settings used; an environment line (client build, UI scale, size of one pixel in UI units, whether the gradient, mask and snapping APIs exist); and stress tests that draw 300 widgets and record build time, Lua memory, FPS before and after, and the time of a full re-layout.

| Tile (`Render.lua` technique) | Regions | Question it answers |
|---|---|---|
| Fill: nine-slice of tinted quarter discs, quarter size picked per radius (16 to 256 px) | 7 textures | Does picking the asset size per radius beat the SPEC's single 256 px quarter? |
| Fill: same, always the 256 px quarter | 7 | Is a scaled-down 256 px quarter jaggy at small radii? |
| Fill: one texture + 4 clamped corner masks | 1 + 4 masks | Do clamped masks round corners, and do all four masks apply to one texture? |
| Border: stacked rects | 14 | The SPEC's opaque-fill border |
| Border: annulus (quarter disc + concentric inverse mask) | 7 + 8 + 4 masks | An alternative not in the SPEC: exact, even arcs over transparent fills |
| Border: ring textures (nearest of 5 width/radius ratios) | 7 + 8 | SPEC section 20 question 3 |
| Card: shadow + fill + annulus border | 9 + 7 + 8 + 4 = 28 | The full surface |
| Image: nine-slice + exact per-corner masks | 9 + 4 masks | SPEC section 4.3 |
| Image: one texture + 4 masks | 1 + 4 | The cheap alternative |
| Pill (radius full) | 28 | Are the ends true half circles? |
| Sharp: per-side widths 1, 2, 3, 4 px | 1 + 4 | Physical-pixel borders |
| Hairlines at 0, 1/3, 1/2 and 3/4 px offsets | 4 frames of 8 | Pixel snapping on and off |

The textures come from `tools/make_assets.py`, the owner's own generator: white-with-alpha TGA files antialiased by 4x4 supersampling (quarter discs at five sizes, quarter and inverse-quarter masks per corner at 64 and 256 px, five rings, four shadow falloff profiles, a checkerboard and a test card), 32 files in all [read].

### 2.2 What it proves

- **The code is valid against a stubbed API.** [ran] `luajit tools/headless_check.lua .` in `StandardUI_Lab`: "OK: 168 setting combos, 24 buttons clicked twice, 6 sliders swept; created 2776 frames, 30798 textures, 10852 masks, 85641 SetTexture calls; problems: 0". The stub checks that every texture path exists, sizes and offsets are finite numbers, texture coordinates and colors are in range, wrap modes and draw layers are valid, sublevels are within -8..7 and no mask is added twice. It cannot judge looks. This harness is a pattern worth keeping: VaultComponentsLib can run its renderers in CI the same way.
- **Every API it uses exists on Forever:** `CreateMaskTexture`, `AddMaskTexture`, `SetGradient(orientation, colorRGBA, colorRGBA)`, `SetSnapToPixelGrid`, `SetTexelSnappingBias` [api]. `SetClipsChildren`, which the SPEC (section 4.1), not the Lab, relies on for rectangular child clipping, exists too [api] (corrected in verification: the Lab's code never calls it). Its pixel maths uses `PixelUtil.GetPixelToUIUnitFactor()`, which is in Forever's `Blizzard_SharedXML/PixelUtil.lua` [src]. Its fallback to `SetGradientAlpha` is dead code on Forever: that method is not in Forever's API documentation [api].
- **It puts a number on cost:** one card with shadow, fill and border is 28 regions; the 300-card stress test is 8,400 regions. That figure is the main input to the performance risk in [section 6](#6-risks).

### 2.3 Was it tested in game? No evidence that it was

- [client] `Interface/AddOns/StandardUI_Lab` is a symlink to the development folder, created 2026-12-16 at 23:01.
- [client] There is no `StandardUI_Lab.lua` in `WTF/Account/<account>/SavedVariables/`, and the string `StandardUILabDB` occurs nowhere under `WTF`. The newest SavedVariables files were written 2026-12-16 at 18:30, before the symlink existed. The BugGrabber error store (last written 2026-12-15) contains nothing from StandardUI.
- **Conclusion:** the Lab has not run in the client since it was linked, or it ran without a `/reload` or logout that would save results. No verdicts, stress numbers or environment data exist. Every visual claim in SPEC section 4 (smooth corners, even borders, banding-free shadows, rounded images, crisp hairlines) is **unverified**.

### 2.4 What it leaves open

1. Every tile's verdict, the mask wrap mode that works, and whether several masks on one texture all apply.
2. SPEC section 20 questions 3 (ring set size) and 4 (mask cost in item grids): the stress numbers.
3. **Techniques no tile covers**, all available on Forever and all candidates to replace the SPEC's many-texture approach:
   - one-texture nine-slice with `SetTextureSliceMargins` and `SetTextureSliceMode` [api]. Blizzard's own doc string calls it preferable to nine separate textures [note 08], and DaylightUI draws its rounded option panels this way with one small texture and 10-texel margins [daylight, `Options/Widgets.lua`]. How the corner size on screen relates to the margins and the UI scale is not documented [wiki] and must be measured;
   - SVG textures (`SetSVG`) for glyphs and fixed-size shapes [note 08];
   - native radial status bars (`StatusBar:SetRenderMode(Enum.StatusBarRenderMode.Radial)`) for the Progress `ring` variant, which the SPEC builds with masks [api];
   - native pixel rounding with `SetRoundLayoutToNearestPixel` [api], which Blizzard prefers over its Lua `PixelUtil` setters [note 08]. The API docs mark it a protected function that refuses secret arguments, the same flag `Show` and `SetParent` carry, so on secure widgets set it at build time, out of combat [api] (corrected in verification);
   - `VertexColor` animations (`SetStartColor`/`SetEndColor`, [api]) for color transitions.
4. **Combat:** whether texture regions owned by a protected frame may be re-anchored or resized during combat. The renderers re-place regions on every apply, and SPEC section 3 assumes only frame geometry is restricted [unverified].
5. Anything beyond drawing: the resolver, layout, events, pools, text, and the true cost of a restyle. The Lab's "re-layout all" re-places the same textures with the same values; a real restyle also resolves recipes and sets textures and colors.

## 3. Evaluation against the brief

| Brief goal | What StandardUI already has | Gap | Verdict |
|---|---|---|---|
| VaultComponentsLib is the shared library; VaultUI is the primary styler and "displays everything through VaultComponentsLib" | The host/styler split, `RegisterStyle`, live `SetTokens`/`SetRecipes`, `Restyle()` | Written as suite-neutral (EllesmereUI, DaylightUI, ElvUI as stylers), with priority-based auto-pick and an extra Options AddOn. Its non-goal "never touches Blizzard's frames" is right for the library, but VaultUI still needs a way to paint Blizzard windows with the same renderers. | **Fits.** Re-aim the framing; add a decorate-any-frame helper (section 5.7). |
| Behaviour props: an **action** passed by the styler, run when its **trigger** fires | `onClick`, `onChange`, `onSubmit`, `onClose`, `widget:On(event, fn)`; secure attributes on `Button` and `ItemSlot` | No named-action registry, no declarative input bindings (modifier + mouse button), no common `details` argument; callback signatures differ between components (`Button` gets `(button, mouseButton, down)`, `Card` gets `(card, button)`). | **Partly.** Add per section 5.1. "Raw Lua" as a prop: **not doable well** (a bad idea, see [note 05](05-shadcn-base-ui.md) section 11). |
| Tailwind-like tokens and color system | Semantic tokens, `/alpha` modifier, scales, modes, tones, game tokens | No palette layer (Tailwind's 50 to 950 steps per hue), no derived colors, no `space` multiplier, gradients are not tokens | **Mostly.** Extend per [note 07](07-tailwind-design-tokens.md). |
| "Every component in the standard Blizzard interface, and beyond" | 38 kinds | The Blizzard inventory ([note 06](06-blizzard-ui-component-inventory.md)) proposes many more: VirtualList, DataTable, TreeView, ColorPicker, KeybindInput, MoneyInput, Dialog/AlertDialog, DropdownMenu, ContextMenu, Menubar, NumberField, Combobox, Command palette, HoverCard, Collapsible, Sidebar, Toolbar, Pagination, Breadcrumb, Grid, model viewer, unit bars, cast bar, aura and cooldown icons | **Partly.** The model scales to them; the catalog must roughly double. |
| Other authors may use it as an **optional dependency**; with VaultUI installed their components pick up VaultUI's look, without it they style them themselves | Embedded LibStub library, one global style, style scopes | A host that registers its own style makes it global for every AddOn's widgets when VaultUI is absent; a `style` scope pins a subtree and ignores VaultUI even when present. Neither matches "use mine unless VaultUI is here". Media paths for embedded copies are not addressed. | **Partly.** Needs a yielding fallback style (section 4.2) and a distribution ADR (section 6.5). |
| Platform: WoW: Forever | Targets Retail, Classic and Forever; one Blizzard style per flavour; the Lab TOC lists three interface numbers | Three flavours triple the test matrix for no brief goal | **Change:** Forever only (section 4.2). |
| VaultUI styles "colors, gradients, textures, animations and more" | Colors, vertical and horizontal gradients, textures, atlases, blend modes, transitions for colors and alpha | No animation presets, no enter and exit animations, no keyframes, no gradient borders on rounded parts, no diagonal gradients | **Partly.** Add a motion system (section 5.2). |
| Error catcher sees errors from any AddOn | Renderers run in `pcall`; `StyleError` callback; `Lib:GetErrors()` | `pcall` swallows the error, so the error catcher never sees it ([note 10](10-error-catcher-technical.md)) | **Change:** forward to `geterrorhandler()` (section 4.2). |

## 4. Keep, change, add

### 4.1 Keep as is

| Keep | Why |
|---|---|
| The host/styler split and the "renderers never touch geometry" rule | Matches Base UI/shadcn; makes restyling combat-safe for looks |
| Tokens referenced by intent (scale keys), values owned by the style | Tailwind's and shadcn's core idea; lets VaultUI change the look of other authors' AddOns |
| Tokens-only styles get every component through the Base recipes | New components are on-brand on day one |
| Semantic color pairs, `$token/alpha`, `$tone`, game tokens, modes | Already Tailwind v4 plus shadcn in substance [note 07] |
| Physical-pixel border widths, UI units for everything else | Correct WoW analog of `1px` on high-DPI screens [note 07, note 08] |
| Parts as a versioned contract, lazy parts, `widget:Part()` read-only | Cheap widgets, stable styling surface |
| The 13 states and `+` combinations | Base UI's data attributes, natively |
| The recipe shape (`base`, `variants`, compound rules, `states`, `transitions`, `extend`), `false` removes, `nil` inherits | cva in Lua tables; mergeable, inspectable, lockable |
| The lock policy | Unique to this design and needed when one styler restyles many authors' AddOns |
| Declarative and compositional filling of slots | shadcn's composition model |
| Renderer contract: `Build`/`Apply`/`Insets`/`Release`, pooled regions from the context, `ctx:DrawBox` composition | Extensible without giving styles access to geometry |
| `RegisterComponent` with a per-component `version` and prefixed names | Mirrors AceGUI-3.0's per-widget-type versions: its `RegisterWidgetType(name, constructor, version)` keeps a constructor only if its version is higher (read in an installed AddOn's embedded copy, `BigWigs_Options/Libs/AceGUI-3.0/AceGUI-3.0.lua`) |
| Secure components created and reconfigured out of combat only; values passed straight to the client | Correct for taint and for secret values [note 01] |
| Contract versioning, `@since` tags, unknown keys ignored with a dev warning | Lets VaultUI and the library ship on separate release trains, as the brief requires |
| LuaLS `---@meta` contract files and `.luarc.json` | Typed authoring for a JavaScript developer learning Lua; a natural home for docs generation |
| Dev mode, `/gallery`, `/inspect` | The shadcn docs-page equivalent; essential for stylers |
| The Lab's headless stub harness and asset generator | CI-testable renderers; original art generated from code |

### 4.2 Change

| What | StandardUI | VaultComponentsLib | Why |
|---|---|---|---|
| Name and identifiers | `LibStandardUI-1.0`, `SUI.*` types, `/sui` | AddOn folder `VaultComponentsLib`; LibStub key `VaultComponentsLib-1.0`; types `VCL.*`; slash command `/vcl` | The brief names it. Keep the `-1.0` suffix: LibStub puts the **major** version in the name so a breaking `-2.0` can load beside `-1.0` [note 12]. |
| Positioning | Suite-neutral, any suite may style | VaultUI first; other stylers allowed but not designed around | Brief: VaultUI is the styler |
| Built-in styles | Base, Blizzard-Retail, Blizzard-Classic, Blizzard-Forever | **Base** only in v1 (neutral, tokens-only, the reference). A Blizzard-look style is optional and later. VaultUI's style ships in the VaultUI AddOn, not in the library. | Fewer assets and probes; library releases stay independent of VaultUI's look |
| Style choice | Highest `priority` wins; optional `StandardUI_Options` AddOn | VaultUI calls `SetActiveStyle`. No Options AddOn. Add a **fallback style** per host: `Lib:SetFallbackStyle(hostName, styleName)` (name illustrative) applies to that host's widgets only and yields when a global style is active. | Implements the brief's "VaultUI's look if present, the author's own otherwise" without one author's style leaking onto another's widgets |
| Flavours | Retail, Classic and Forever; `available()` probes per flavour; Lab TOC `16001, 120001, 11508` | **Forever only**: `## Interface: 16001`; detect with `WOW_PROJECT_ID == WOW_PROJECT_CAMELOT` (18) [note 01]. Keep all client checks in one capability module so a later port stays possible. | The brief's platform; one test matrix; Forever is the modern client, so modern APIs can be used without fallbacks |
| Drawing techniques | Quarter-disc nine-slices (7 to 9 textures per layer), ring sets, per-corner image masks | Decide from Lab results, with Forever-native candidates first: `SetTextureSliceMargins` one-texture surfaces; native radial `StatusBar` for ring progress; `SetRoundLayoutToNearestPixel` for crisp edges; `VertexColor` animations for color transitions [api] | Fewer regions (section 6.3); Blizzard-maintained code paths |
| Progress smoothing | `smooth` prop, "off for secret values" | Use `StatusBar:SetValue(value, Enum.StatusBarInterpolation.ExponentialEaseOut)`: the interpolation argument is never secret and `StatusBar:SetValue` accepts secret values [api] | The SPEC's caveat is outdated on Forever |
| Resolution order | Section 1.7 | Fix the two ordering bugs in section 4.3 and define shorthand merging | Hover styling otherwise breaks |
| Recipe key names | `defaults`, `compound` | Owner's choice. [Note 05](05-shadcn-base-ui.md) recommends cva's `defaultVariants` / `compoundVariants`. My lean: rename `compound` to `compoundVariants` (same meaning as cva) but keep `defaults`, because it also holds non-variant props (`radius`, `border`, `shadow`, `tone`) that cva's `defaultVariants` does not. | Familiar names where meanings match; no false friends where they don't |
| Error policy | `pcall`, disable after 3 errors, `StyleError` | Same, but also report each first error through `geterrorhandler()` (rate-limited) so the error catcher sees it | The brief's error catcher must see every AddOn's errors |
| Callback signatures | Differ per component | Always `(widget, details)`; `details` carries the mouse button, modifiers, value and a `reason` (`"user"` or `"api"`) | One mental model; matches Base UI's change details [note 05] |
| Transitions | Only colors and alpha; per-part duration and easing | Part of a motion system (section 5.2) | The brief asks for animations |
| `name` prop (global frame name) | Any widget | Internal use only (for example `UISpecialFrames`, which needs a global name) | Globals pollute `_G` and collide between AddOns |

### 4.3 Two bugs in the resolution order

**Bug 1: host shape props run after states.** In SPEC section 8.1, host `radius`, `border`, `shadow` and `padding` (step 7) are merged after states (step 6). The Lumen example's Card recipe lifts a card on hover with `states.hover = { root = { shadow = "lg" } }`. A host that passes `shadow = "sm"` gets `sm` merged after the hover state, so the card never lifts. In Tailwind, `shadow-sm hover:shadow-lg` lifts on hover because state variants are applied after base utilities. Fix: treat host shape props as part of the base (after compound rules, before states), still subject to locks. The SPEC's own architecture diagram (section 3) already draws host props before variants, compound rules and states, so section 8.1 also contradicts the SPEC itself (added in verification).

A related gap: **shorthand merge semantics are undefined.** A host passing `border = "thick"` (a key) onto a recipe whose border is `{ color = "$border" }` (a table) could either replace the whole table, losing the color, or set only the width. Fix: normalise every shorthand into its table form before merging (`"thick"` becomes `{ width = "thick" }`; a radius key becomes four corner fields), so every merge is field by field.

**Bug 2: compound rules that mention states run before single states.** `SUI.CompoundRule.when` may contain states (`{ variant = "outline", hover = true }`), but compound rules are merged at step 5, before single states at step 6. A plain `hover` rule therefore overrides the more specific "outline and hovered" rule. Fix: compound rules that mention only props stay at step 5; compound rules that mention any state run after single states, ordered by how many conditions they have, like `+` combinations.

Corrected order:

1. Library defaults (Base recipe).
2. Inherited styles, outermost first.
3. This style's `base`.
4. Variants, one axis at a time in declared order.
5. Compound rules that mention only props, in order.
6. Host shape props on the surface part (normalised to table form), unless locked.
7. Single states in the fixed order.
8. State combinations (`+`) and compound rules that mention states, fewer conditions first.
9. Instance `parts` overrides, unless locked.

### 4.4 Add

The gaps are large enough to get their own section: see [section 5](#5-what-is-missing).

## 5. What is missing

### 5.1 Behaviour props: callbacks, triggers, named actions, secure actions

StandardUI has callbacks but not the brief's "action with a trigger". [Note 05](05-shadcn-base-ui.md) section 11 covers the design in depth; this note agrees with it and adds what StandardUI's contracts need:

- **One callback prop per trigger** (`onClick`, `onDoubleClick`, `onEnter`, `onLeave`, `onOpenChange`, `onValueChange`), with the specifics in a `details` table. In WoW terms a trigger is a **script handler** (`OnClick`, `OnEnter`) on the widget's frame.
- **Named actions** for anything saved in a profile or shared: a registry maps an ID such as `"vault.toggleBags"` to a function, and props or bindings refer to the ID. Profiles then hold data, never code.
- **Input bindings** as data: `bindings = { ["shift-RightButton"] = "vault.openMenu" }` on a widget. This is the form of "the trigger is part of the prop" that stays serialisable.
- **Secure actions** for anything that casts, uses an item or targets: a `secureAction` prop whose keys become attributes on a `SecureActionButtonTemplate` button, set out of combat only. Blizzard's attribute names already encode the trigger (`shift-type1`, `type2`) [note 05]. StandardUI's `secure` + `attributes` props are the start of this; rename and document them as the secure form of an action.
- **No raw Lua strings** in the public API. If VaultUI ever lets players type code, that is a sandboxed VaultUI feature, not a component prop [note 05].

An illustration of the three forms on one component (written for this note; names are not decisions):

```lua
-- Illustration only.
VCL:Button(parent, {
  text = "Bags",
  onClick = function(widget, details)          -- 1. a callback: code written by the AddOn author
    if details.modifiers.shift then return end
    MyAddon:ToggleBags()
  end,
  bindings = { ["shift-LeftButton"] = "vault.sortBags" },   -- 2. data: a trigger mapped to a named action
})

VCL:Button(parent, {
  text = "Hearthstone",
  secureAction = { type = "item", item = "item:6948" },     -- 3. a secure action: attributes, out of combat only
})
```

### 5.2 Motion and animation tokens

StandardUI has `motion.duration`, `motion.easing`, `motion.reduce` and per-part color transitions. The brief asks VaultUI to style animations. Add:

- **Enter and exit transitions** for overlays and lists (fade, slide, scale, pop), the analog of Base UI's starting and ending styles, played when a widget shows or hides.
- **Named animation presets** (`pulse`, `glow`, `shake`, `shimmer`, `spin`) as tokens a style can redefine, built on engine-run `AnimationGroup`s (Alpha, Translation, Scale, Rotation, VertexColor, TextureCoordTranslation, FlipBook) rather than per-frame Lua [api, note 08].
- **Color transitions with `VertexColor` animations.** These tween one region at a time, so a seven-piece rounded fill needs seven animations; a one-texture surface needs one. Another reason to prefer one-texture surfaces.
- **Geometry motion** (a switch thumb sliding, an accordion opening) stays the library's job, because animations cannot change size or anchors [note 08]; use one shared ticker, never an `OnUpdate` per widget.
- **`reduce`** honoured everywhere, driven by a VaultUI setting (no reduced-motion setting that AddOns can read is known; note 08 marks this [unverified]) (corrected in verification: was stated as fact).

### 5.3 Gradients

StandardUI supports two-stop vertical and horizontal gradients on fills, per piece of a nine-slice. Missing, and doable with known costs [note 07, note 08]:

- **Gradient tokens** (`gradient.surface`, `gradient.accent`) so a style can name gradients like colors.
- **Gradient borders with radius**: the SPEC allows `paint` on borders only without radius.
- **Multi-stop gradients**: split into segments, one region per stop pair.
- **Diagonal and radial gradients**: only with pre-drawn art (a tinted gradient texture, possibly rotated with `SetRotation` and clipped), or SVG gradients (two stops only) [note 08].
- **Unverified:** whether `SetGradient` on a one-texture nine-slice (`SetTextureSliceMargins`) still interpolates across the whole surface. Add a Lab tile.

### 5.4 Keyboard and accessibility

StandardUI has a `focused` state and `escapeCloses`, nothing more. WoW gives little here: only EditBoxes hold keyboard focus [note 05]; capturing keys on other frames is restricted (Forever's docs mark `Frame:EnableKeyboard` as a protected function and `Frame:SetPropagateKeyboardInput` as having restrictions [api, `SimpleFrameAPIDocumentation.lua`]; the same "protected function" flag is on `Show`, `Hide`, `SetParent` and `EnableMouse`, which AddOns call freely on their own frames, so it most likely means "restricted on protected frames in combat", not a blanket ban (corrected in verification: reasoned from the docs; still needs the in-game test)); and there is no screen-reader tree for AddOn frames. Doable and worth specifying:

- A **focus manager**: Tab order inside forms and dialogs, arrow keys in menus, selects, tabs and lists, Escape stack for overlays. Switched off in combat unless the in-game test shows key capture still works there.
- A **focus ring** drawn from the existing `ring` recipe field.
- **Contrast checks** in dev mode (already planned in SPEC section 18) plus a `highContrast` mode in Base.
- **Text scale**: honour a VaultUI text-scale setting through the `text` scale, not per widget.
- **Color-blind safety**: tones must never be the only signal (icon plus color for `destructive`, `success`); game quality colors keep Blizzard's names on hover.
- **Sounds as tokens** already exist; keep them, they are WoW's main non-visual feedback.

### 5.5 Data components

StandardUI's `ScrollArea` lays out all children, which does not scale to bags, auction results or logs. Missing:

- **VirtualList / VirtualGrid**: only the visible rows exist; rows are recycled from a pool and re-bound to data. Blizzard's `ScrollBox` with `DataProvider` does exactly this and is present on Forever [note 06]; wrap or learn from it.
- **DataTable**: columns, sorting, resizable columns, selection, sticky header.
- **TreeView**: nested data (quest log, settings tree), built on the virtual list.
- A **row-styling contract**: per-row states (`selected`, `hover`, `striped`, `active`) resolved from a cached per-state recipe, never per row instance (section 6.1).

### 5.6 Game components and the "beyond" list

StandardUI has `ItemSlot` and `Avatar`. The brief's "every component in the standard Blizzard interface" needs at least unit health and power bars (with secret-safe values), cast bar, aura and cooldown icons, money display and input, minimap and compartment button, model viewer, item and spell tooltips bridged to `GameTooltip`, and Blizzard-style bottom tabs (already a `Tabs` variant). [Note 06](06-blizzard-ui-component-inventory.md) has the full inventory.

### 5.7 Painting frames the library does not own

VaultUI must restyle Blizzard windows and move them ([note 09](09-blizzard-frame-customization.md)). The library should keep its rule of never editing other frames' regions, but expose its renderers for that job: for example `VCL:Decorate(frame, recipe)` creates a non-interactive overlay frame inside `frame` and draws a Box recipe on it, restyled with everything else. VaultUI decides when it is safe to call (out of combat for protected frames); the library never hooks Blizzard code.

### 5.8 Smaller gaps

- **A Grid container** (CSS grid analog) beside Stack, Row and Column.
- **Localization** of built-in strings (`"99+"`, empty-list text, `Close`), and right-to-left handling decided explicitly.
- **Font registry**: LibSharedMedia integration is mentioned (`lsm:Name`) but not specified.
- **Instance-level hooks** for plugin authors (decorate a part after it is drawn) beyond the style-level `extend`.
- **Performance budgets** per component in the contracts (regions, Lua memory), checked by the headless harness.

## 6. Risks

### 6.1 Resolver performance

The resolver merges up to nine layers per part (section 4.3) whenever props, states, tokens or the style change. One widget changing state at human speed (hover, press) is cheap whatever the design. The expensive cases are:

- **Restyle storms:** VaultUI's color picker or a radius slider calls `SetTokens` many times a second, and each call restyles every live widget.
- **Big lists:** hundreds of rows or item slots changing `selected`, `hover` or a search-dimmed state at once.
- **Garbage:** a naive deep merge allocates new tables on every resolve; Lua's garbage collector then causes frame-time spikes.

Mitigations, all standard and all needed from the first version:

1. **Compile, don't merge at run time.** For each (style, mode, component, variant tuple, host shape props) compile frozen per-part tables once; color references are resolved to numbers at compile time.
2. **States as a bitmask.** A component uses 4 to 6 of the 13 states, so at most 64 combinations per compiled recipe; cache the merged result per mask.
3. **Instance overrides as a thin layer** applied only for widgets that have `parts` overrides.
4. **Skip unchanged setters:** remember the last value applied to each region and do not call `SetVertexColor` or `SetTexture` again with the same value.
5. **Coalesce restyles** to at most one per frame, and invalidate only the caches whose tokens changed.
6. **No string-concatenated cache keys in hot paths** (they create garbage); use nested tables or integers.

Measure with `debugprofilestop` and `C_AddOnProfiler` [note 01] in the gallery and the Lab's stress tests.

### 6.2 Memory

WoW never destroys frames or regions; they can only be hidden and reused, so every region a widget ever creates stays for the session [note 08]. StandardUI's lazy parts and pooled renderer regions are the right answer; the Lab's stress test measures only the Lua heap (`collectgarbage("count")`), not the engine-side memory of the regions themselves [unverified] (corrected in verification: the label was `[reasoned]`, which this note does not define). Resolved recipe tables must be shared between widgets, never copied per widget. Set per-component budgets (regions and Lua memory) in the contracts and check them in the headless harness.

### 6.3 Cost of rounded corners

| Technique | Regions per layer | Card (shadow + fill + border) | Radius freedom | Notes |
|---|---|---|---|---|
| Quarter-disc nine-slice (SPEC, Lab technique A) | fill 7, border 8 (+4 masks for annulus), shadow 9 | 28 | Any value | Proven valid only against the stub; gradients per piece work; color transitions need one animation per piece |
| One texture + 4 corner masks (Lab technique B) | 1 + 4 masks | about 15 with border and shadow | Any value | Depends on clamped mask wrap and on several masks applying to one texture (both untested) |
| One-texture nine-slice, `SetTextureSliceMargins` | 1 | 3 | One radius per shipped texture (unless the corner size can be scaled; undocumented) | Blizzard's preferred method [api doc string, note 08]; shipped in DaylightUI [daylight]; not in the Lab yet |
| SVG (`SetSVG`) | 1 | not suited | Fixed: stretching squashes the corners [note 08] | For glyphs and fixed-size badges |

[Note 08](08-wow-rendering-capabilities.md) suggests a budget of about 8 regions for a button and 12 for a panel. A rounded, bordered, shadowed button built with the SPEC's technique uses about 24 regions before its icon, label and highlight, three times the budget. A bag of 100 item slots with rounded masked icons multiplies that again.

**Recommendation:** a Box renderer with two back ends chosen per part. The **sliced** back end (one texture per layer) is the default, with textures generated at build time for every step of the radius, border and shadow scales, as note 08 proposes. The **pieces** back end (the SPEC's quarter discs) is the fallback for raw radius values, per-corner radii and gradient maps that slicing cannot express. Base locks radius to scale steps (`lock = { radius = "scale" }`) so the cheap path is the common path. Item-slot grids default to square icons with a one-region border. Final choice after the Lab runs.

### 6.4 Layout engine complexity

The SPEC asks for a flexbox subset: row and column, gap, padding, align, justify, wrap, `auto` and `fill` sizes, `grow`, text measured after width is known, nested slots, batched on the next frame, never touching protected geometry in combat. That is a small Yoga, and the largest single piece of code in the library. Specific hazards:

- **Secret values break measuring.** `FontString:SetText` accepts secret text, while `FontString:GetStringWidth`, `GetStringHeight` and `Region:GetWidth` return **secret** values when the region's anchoring is secret, and `SetWidth` **errors** when passed a secret [api]. A layout pass that measures a part showing a secret and feeds the result to `SetWidth` will throw. Rules: parts that can show secrets get fixed sizes from tokens and are never measured; check `issecretvalue()` on the measured number before doing arithmetic on it [api]. `IsAnchoringSecret()` is a weaker guard: the docs mark its own return as secret when the region has the `ObjectSecrets` aspect, so branching on it can itself hit a secret [api] (corrected in verification).
- **Layout thrash:** a child's size change re-measures its parent, which re-lays out siblings. Dirty flags must stop at the nearest fixed-size ancestor, and one shared ticker flushes all dirty containers once per frame.
- **Prior art exists:** Blizzard ships `LayoutFrame.lua` on Forever with vertical, horizontal, grid and resize layouts, padding, spacing, fixed sizes and a mark-dirty, clean-on-next-update cycle [src]. It has per-child cross-axis `align` (left, center, right) and `expand` (stretch across), and its grid layouts wrap after a fixed `stride` of children; it has no main-axis grow, no justify and no wrap by available width (corrected in verification: "no wrap" was too strong). Learn from it; whether to build on Blizzard's mixins (patch churn, shared global code) or write our own is a decision for the plan.

**Recommendation:** v1 layout is row and column stacks with gap, padding, align, justify (`start center end between`) and children sized `fixed`, `auto` or `fill`. No wrap, no general `grow`; a Grid container comes later.

### 6.5 Distribution: embedded LibStub copy or standalone AddOn

The SPEC embeds the library with LibStub, newest minor wins [note 12]. For a library that holds live widgets and ships textures this has real costs:

- **Upgrade in place with live widgets.** If AddOn A's older copy loads first and builds widgets at load time, then AddOn B's newer copy replaces the library's functions, the existing widgets must keep working with new code. This is solvable (AceGUI-3.0 versions each widget type separately, and `RegisterComponent` already mirrors that), but only new widgets get the new constructor; widgets that already exist keep the old one's structure, so every internal data structure must stay compatible across minors.
- **Media paths.** An embedded copy's textures live under the host's folder (`Interface\AddOns\<Host>\Libs\...\Media`). The running copy must find its own folder; the usual community trick is parsing `debugstack()`. It is not in Forever's API docs, but Blizzard's Forever code references it [src, `CooldownViewer.lua`, commented debug lines] and a library installed in the Forever client parses the calling AddOn's folder from its output [client, `GloweyLib/Clash.lua`, embedded in several Daylight AddOns]; using it for a media path is still untested (corrected in verification).
- **Several copies on disk and in load order**, all with their own assets.

A **standalone AddOn** (`VaultComponentsLib` folder, one copy) avoids all three: fixed media path, a single version visible to players, and its own release train, which the brief already asks for. The cost: players must install it; AddOns that use it declare `## Dependencies: VaultComponentsLib`, or `## OptionalDeps: VaultComponentsLib` plus their own fallback UI. Download sites can install declared dependencies automatically [unverified for Forever listings].

**Recommendation:** ship it standalone in v1, still registered with LibStub so `LibStub("VaultComponentsLib-1.0", true)` is the way to detect it; revisit embedding after contract 1.0 is stable. This needs its own ADR.

### 6.6 Combat and taint

- Restyling in combat sets colors and textures (allowed) but the renderers also re-anchor and resize **regions**. Whether that is allowed for regions owned by a protected frame during combat is untested [unverified]. Until the Lab proves it, renderers should defer region geometry on secure widgets until `PLAYER_REGEN_ENABLED`, like frame geometry.
- Building menus, tooltips and popups on the library's own frames (not `StaticPopup` or Blizzard's menu internals) keeps taint out of Blizzard code paths [note 01, note 05].

### 6.7 Scope

38 kinds today; the brief and note 06 point to 80 or more, plus a resolver, two renderer back ends, a layout engine, a motion system and tooling, built by one developer learning Lua. The risk is never shipping. Order the catalog by what VaultUI needs first (Window, Button, Tabs, form controls for the options UI, Toast) and treat "beyond Blizzard" components as later minors. A related point for the plan: the **error catcher should not depend on VaultComponentsLib**; an error catcher that breaks when the library throws cannot report the library's errors.

## 7. Recommended answers to SPEC section 20

| # | SPEC question | Recommended answer |
|---|---|---|
| 1 | Name ("StandardUI" is a placeholder) | **VaultComponentsLib** (from the brief). LibStub key `VaultComponentsLib-1.0`, type prefix `VCL.`, slash command `/vcl`. |
| 2 | Menus: build on Blizzard's Menu API or draw our own? | **Draw our own** for `Menu`, `Select` and `DropdownMenu`: tokens, parts and states must apply, and own frames keep taint out. Separately, VaultUI restyles **Blizzard's** menus through the Menu API's extension points: `Menu.ModifyMenu(tag, callback)` for menus Blizzard tags, and callbacks on a menu description such as `AddMenuAcquiredCallback` [src, `Blizzard_Menu/Menu.lua`]. There is no global menu-style setter (the `MenuStyleMixin` is chosen by the code that opens each menu), so untagged menus may need other means (corrected in verification: was "the Menu API's own style hooks"). That is VaultUI's job, not the library's. Note 06 leans the other way (build on `Blizzard_Menu` rather than re-implement it); the Menus ADR must settle this. Confirm with the in-game spike note 05 asks for. |
| 3 | How many ring textures before borders on transparent rounded parts look wrong? | Probably none: if one-texture slicing works, ship one generated outline texture per (radius step, border width), and use the Lab's annulus technique for raw radii. Keep rings only if both fail. Needs the Lab run. |
| 4 | Do per-corner image masks perform in lists of many images? | Do not use four masks per icon in grids. Default: square icons with a one-region border; rounded icons use **one** rounded-square mask per icon (Blizzard's own icon masks are single masks [note 08]; confirmed in verification: the Forever action button has one `IconMask` per icon, an atlas mask with `CLAMPTOBLACKADDITIVE` wrap [src, `Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml`], which is also a hint for the Lab's wrap-mode question). Confirm with the Lab's 300-image stress test, raised to 1,000. |
| 5 | Two suites, one player: priority plus an Options AddOn, or a prompt? | Moot for VaultUI. One active style; VaultUI activates its own; the last `SetActiveStyle` wins. No Options AddOn and no prompt. Third-party hosts get a yielding fallback style (section 4.2). |
| 6 | Confirm gradient, mask and pixel-snapping APIs on every flavour | **Out of scope:** Forever only. All of them exist on Forever [api]; behaviour still needs the Lab run. Keep client checks in one capability module. |

## 8. Recommendation

**Yes: VaultComponentsLib should evolve from StandardUI.** The model is right, matches the brief and the owner's web background, and is already more thought-through than most WoW UI libraries. What it lacks is evidence (nothing has been drawn in the client) and a few designs the brief adds (behaviour props, motion, data components, third-party fallback styling). Suggested path:

1. **Run the Lab in game first.** One session at UI scales such as 0.64 and 1.0: mark every tile, run the three stress tests and the re-layout, `/reload`, and keep `WTF/Account/<account>/SavedVariables/StandardUI_Lab.lua`. Then extend it with tiles for: one-texture slicing (fill, outline, shadow; how corners scale with margins and UI scale; `SetGradient` on a sliced texture), an SVG glyph, a native radial `StatusBar`, `SetRoundLayoutToNearestPixel` hairlines, a `VertexColor` transition on a 7-piece versus a 1-piece fill, region re-placement on a secure button in combat, and a 1,000-widget stress run with `C_AddOnProfiler` numbers. Move the Lab into the monorepo as a development-only AddOn that is never released.
2. **Import the contracts as contract 0.1.** Copy `contracts/` into the VaultComponentsLib package, apply section 4.2 (names, Forever only, Base only, fallback styles, error forwarding, unified callbacks) and section 4.3 (resolution order). Keep `0.x` until the first component set has shipped; then declare `1.0` and start the minor/major rules.
3. **Build a vertical slice and measure it:** resolver with compiled caches, Box and Text renderers (both back ends), pools, events, the gallery and inspector, and four components (Box, Button, Card, Window). Run the headless harness in CI.
4. **Grow the catalog in the order VaultUI needs it:** form controls and overlays for the options UI, then data components (virtual list, table, tree), then game components, then the "beyond Blizzard" set.

ADRs this implies:

| ADR topic | Decision to record |
|---|---|
| VaultComponentsLib adopts the StandardUI contracts | Renames, Forever only, Base as the only built-in style, VaultUI ships its own style |
| Distribution | Standalone AddOn in v1 versus an embedded LibStub copy (section 6.5) |
| Surface drawing technique | Sliced default plus pieces fallback, after the Lab results (section 6.3) |
| Recipe naming and resolution order | cva names or not; the corrected order of section 4.3 |
| Behaviour props | Callbacks per trigger with `details`, named actions, bindings, secure actions, no raw Lua (section 5.1, note 05) |
| Menus | Own menus in the library; Blizzard menus restyled by VaultUI (section 7, row 2) |

## 9. Term corrections

Terms in `BRIEF.md` that are imprecise for Lua or WoW (several are also in [note 05](05-shadcn-base-ui.md) section 12; repeated here where they affect this design):

| Owner's term | Proper term | Explanation |
|---|---|---|
| "props" | An **options table** (fine to keep "props" as the library's own word) | Lua has no props concept; a component constructor takes a plain table. StandardUI already says "props"; document "props table" so WoW developers follow. |
| "components" | **Widgets** built from **widget types** (Frame, Button, EditBox, StatusBar), **regions** (Texture, FontString, MaskTexture) and **templates** | A VaultComponentsLib component is a Lua constructor that assembles frames and regions. |
| "action" (a function the styler passes) | **Callback** or **handler** for Lua functions; **secure action** for casting, using and targeting | In WoW, "action" means action-bar slots and secure action attributes (`type = "spell"`). Also, behaviour props are passed by the **host** that builds the widget, not by the styling AddOn: in StandardUI's model the styler controls looks only. |
| "trigger" | **Script handler** (`OnClick`, `OnEnter`) for input on a frame; **game event** (`RegisterEvent`) for game state changes | On the web both are "events". |
| "raw Lua" | A **Lua source string** (a chunk compiled with `loadstring`) versus a **function value** (a closure) | Only the second keeps access to locals and is checked by tooling. |
| "optional dependency" | `## OptionalDeps:` in the TOC only controls **load order**. A library is either **embedded** (each AddOn ships a copy, LibStub picks the newest) or a **required dependency** (`## Dependencies:`, installed separately). | "Optional" means the other AddOn must still work without it, which implies its own fallback UI. In the brief, the optional part is really **VaultUI** (styling present or not); see section 6.5. |
| "action system" from Tailwind | Tailwind has no action or component system. The nearest ideas are **state variants** (`hover:`, `data-[state=open]:`) | StandardUI's state recipes are the WoW form of Tailwind's state variants. |
| "styles" a styling AddOn sets | A **style** (tokens + recipes + renderers) applied to library widgets, versus **skinning** (editing regions of frames another AddOn or Blizzard owns) | StandardUI never skins; VaultUI skinning Blizzard windows is a separate, taint-sensitive job (note 09). |
| "animations" | **AnimationGroup** and **Animation** objects run by the engine | CSS keyframes map to them closely; layout properties cannot be animated (note 08). |
| "hooks" (for plugin developers) | In WoW, a hook is a post-hook on an existing function or script (`hooksecurefunc`, `HookScript`) | For extension points, say callbacks, events or filters (note 12). |

One naming risk inside StandardUI itself: **"slot"** means a child container in StandardUI (as in shadcn's `data-slot`), but in WoW it usually means an equipment, bag or action slot, and the catalog has an `ItemSlot` component. Keep the word, but define it once in the docs.

## Open questions

1. **Will you run the Lab now?** One session plus the SavedVariables file settles SPEC questions 3 and 4 and the drawing technique.
2. **Distribution:** standalone AddOn (recommended for v1) or an embedded LibStub copy that other AddOns ship?
3. **What "optional dependency" means for you:** other authors depend on VaultComponentsLib and VaultUI is optional (assumed in this note), or other authors' AddOns must also work with VaultComponentsLib absent?
4. **Runtime radius freedom:** do players need any radius value (a 0 to 48 slider), or are the scale steps enough? Steps make the cheap one-texture technique possible.
5. **A Blizzard-look built-in style:** wanted at all, or is neutral Base enough until VaultUI's own style exists?
6. **Recipe key names:** cva's `compoundVariants` and `defaultVariants`, StandardUI's `compound` and `defaults`, or the mix proposed in section 4.2?
7. **Other stylers:** may another suite register a style that replaces VaultUI's look on VaultComponentsLib widgets, or is VaultUI the only global styler by design?
8. **Keyboard navigation in v1:** menus, tabs and forms out of combat, or mouse plus EditBoxes only?

## Sources

Owner's prior art (read only; reusable per ADR-0002):

- `~/Developer/Game Mods/StandardUI/README.md`, `.luarc.json`, `docs/SPEC.md`
- `~/Developer/Game Mods/StandardUI/contracts/Core.lua`, `Style.lua`, `Tokens.lua`, `components/{Common,Card,Actions,Primitives,Forms,Overlays,Navigation,Feedback,Game}.lua`
- `~/Developer/Game Mods/StandardUI/examples/RegisterStyle.lua`, `examples/UsingComponents.lua`
- `~/Developer/Game Mods/StandardUI_Lab/README.md`, `StandardUI_Lab.toc`, `Render.lua`, `Lab.lua`, `tools/headless_check.lua`, `tools/make_assets.py`, `Media/`

Checks run on this machine:

- `luajit tools/headless_check.lua .` in `StandardUI_Lab` (result quoted in section 2.2)
- `luajit tools/api.lua <Name>` in `~/Developer/Game Mods/DaylightUI` for `SetTextureSliceMargins`, `SetTextureSliceMode`, `SetClipsChildren`, `AddMaskTexture`, `CreateMaskTexture`, `SetGradient`, `SetGradientAlpha` (absent), `SetSnapToPixelGrid`, `SetRoundLayoutToNearestPixel`, `SetRenderMode`, `SetValue`, `SetText`, `SetWidth`, `GetWidth`, `GetStringWidth`, `GetStringHeight`, `IsAnchoringSecret`, `HasSecretValues`, `issecretvalue`, `SetVertexColor`, `SetStartColor`, `SetPropagateKeyboardInput`, `EnableKeyboard`
- Forever client folder: `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns/StandardUI_Lab` (symlink) and `WTF/Account/*/SavedVariables/` (no Lab results)

Blizzard Forever UI source (Gethe/wow-ui-source, branch `forever`):

- <https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXML/PixelUtil.lua>
- <https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_SharedXML/LayoutFrame.lua>
- <https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleStatusBarConstantsDocumentation.lua> (`StatusBarInterpolation`, `StatusBarRenderMode`)
- <https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SimpleFrameAPIDocumentation.lua> (`EnableKeyboard`, `SetPropagateKeyboardInput`)

Read to learn, not copied:

- DaylightUI `Options/Widgets.lua` (rounded rectangles from one sliced texture), in `~/Developer/Game Mods/DaylightUI`

Community:

- warcraft.wiki.gg, `TextureBase:SetTextureSliceMargins`: <https://warcraft.wiki.gg/wiki/API_TextureBase_SetTextureSliceMargins> (added in 10.2.0; margins in pixels; corner scaling not documented)

Related VaultUI research notes:

- [01 WoW: Forever platform](01-wow-forever-platform.md): `WOW_PROJECT_CAMELOT`, secret values, taint
- [05 shadcn/ui and Base UI](05-shadcn-base-ui.md): behaviour props, actions, menus, term corrections
- [06 Blizzard component inventory](06-blizzard-ui-component-inventory.md): the full component list
- [07 Tailwind design tokens](07-tailwind-design-tokens.md): token model checked against StandardUI
- [08 Rendering capabilities](08-wow-rendering-capabilities.md): slicing, SVG, masks, animations, budgets, pixel rounding
- [09 Blizzard frame customization](09-blizzard-frame-customization.md): skinning and moving Blizzard frames
- [10 Error catcher technical](10-error-catcher-technical.md): error handler chain
- [12 Plugin architecture](12-plugin-architecture-lua.md): LibStub, CallbackHandler, TOC fields

## Verification

Adversarial fact-check, 2026-12-17. Goal: try to refute the claims that decisions rest on. Nothing was run in the game client. API facts came from `luajit tools/api.lua <Name>` in DaylightUI (its `tests/blizzard` pin is build 70205); every API file that a correction or a feasibility claim depends on was also fetched from the head of Gethe/wow-ui-source branch `forever` on 2026-12-17 (live client 71427) and matched.

### What was checked and how

| # | Claim | Method | Result |
|---|---|---|---|
| 1 | Files read: SPEC 674 lines, "ten" component contract files | `wc -l`, `find` in `StandardUI` | SPEC confirmed. The folder holds **nine** files (corrected). |
| 2 | 38 component kinds; Card has 20 parts, 5 slots, 4 variant axes | `SUI.ComponentKind` in `Core.lua`; header of `components/Card.lua` | Confirmed (36 if Stack/Row/Column count as one). |
| 3 | 13 states, six host-settable; scale values in section 1.4 | SPEC sections 5.3 and 7 | Confirmed. |
| 4 | Resolution order and both ordering bugs | SPEC section 8.1; `SUI.CompoundRule.when` in `Style.lua` (allows `hover = true`); Lumen Card `states.hover` sets `shadow = "lg"` in `examples/RegisterStyle.lua` | Confirmed. Added: SPEC section 3's diagram puts host props before variants, contradicting section 8.1. |
| 5 | Callback signatures differ (`Button` vs `Card`) | `components/Actions.lua`, `Card.lua` | Confirmed. |
| 6 | Headless result "168 setting combos ... problems: 0" | Re-ran `luajit tools/headless_check.lua .` in `StandardUI_Lab` | Identical output. |
| 7 | Region counts: card 9 + 7 + 8 + 4 = 28; 300 cards = 8,400 | Constructors in `Render.lua` (7 / 8 + 4 masks / 9 pieces); `REGIONS` table in `Lab.lua`; `STRESS_N = 300` | Confirmed. |
| 8 | 32 generated assets, 4x4 supersampling | `Media/` listing; `tools/make_assets.py` | Confirmed. |
| 9 | Lab TOC `16001, 120001, 11508`; `StandardUILabDB` | `StandardUI_Lab.toc`; installed Forever TOCs (86 declare `16001`) | Confirmed. `120001` is already an old retail number (installed retail-capable TOCs list `120200`); moot under Forever only. |
| 10 | Lab never ran: symlink 2026-12-16 23:01, no `StandardUILabDB` under `WTF`, newest SavedVariables 18:30, BugGrabber store has nothing from StandardUI | `stat`, `find`, `grep` in the client folder | Confirmed (BugGrabber store last written 2026-12-15 00:05). |
| 11 | APIs the Lab uses exist; `SetGradientAlpha` absent | `api.lua`; grep of `Render.lua`/`Lab.lua` | Confirmed, except the Lab never calls `SetClipsChildren` (the SPEC does) (corrected). |
| 12 | `PixelUtil.GetPixelToUIUnitFactor`; Blizzard prefers `SetRoundLayoutToNearestPixel` | `forever` `Blizzard_SharedXML/PixelUtil.lua` (four "DEPRECATED: Use SetRoundLayoutToNearestPixel" comments) | Confirmed. Added: the docs flag `SetRoundLayoutToNearestPixel` as a protected function. |
| 13 | `SetTextureSliceMargins`/`SetTextureSliceMode`, doc string preferring them over nine textures; wiki: added 10.2.0, pixel margins, corner scaling undocumented | `SimpleTextureBaseAPIDocumentation.lua` (pin and `forever`); warcraft.wiki.gg page | Confirmed. |
| 14 | DaylightUI draws rounded panels from one sliced texture, 10-texel margins | `DaylightUI/Options/Widgets.lua` `W.Round` (`SLICE = 10`) | Confirmed (one texture per region: a fill or an outline file). |
| 15 | `StatusBar:SetRenderMode(Enum.StatusBarRenderMode.Radial)`; `SetValue(value, interpolation)` with a never-secret interpolation; `SetValue` takes secrets | `forever` `SimpleStatusBarAPIDocumentation.lua` and `SimpleStatusBarConstantsDocumentation.lua` | Confirmed (`AllowedWhenTainted`, `NeverSecret = true`, `ExponentialEaseOut` = 1, `Radial` = 1). |
| 16 | Secret measurements: `GetStringWidth`/`GetStringHeight`/`GetWidth` secret when anchoring is secret; `SetWidth` errors on secrets from AddOn code; `SetText` takes secrets | `forever` `SimpleFontStringAPIDocumentation.lua`, `SimpleScriptRegionAPIDocumentation.lua`; `api.lua SetWidth` | Confirmed. Added: `IsAnchoringSecret` has `SecretReturnsForAspect = ObjectSecrets`, so `issecretvalue` on the number is the safer guard. |
| 17 | `EnableKeyboard` protected; `SetPropagateKeyboardInput` restricted | `forever` `SimpleFrameAPIDocumentation.lua` | Confirmed (`IsProtectedFunction`, `HasRestrictions`). Added: the same flag is on `Show`, `Hide`, `SetParent`, `EnableMouse`, `SetScale`. |
| 18 | `WOW_PROJECT_CAMELOT` = 18 | `forever` `Blizzard_ProjectConstants/Camelot/ProjectConstants.lua` | Confirmed. |
| 19 | `LayoutFrame.lua`: vertical, horizontal, grid, resize; dirty/clean cycle; "no grow, justify or wrap" | `forever` `Blizzard_SharedXML/LayoutFrame.lua` | Mostly. It has per-child `align` and `expand`, and grid layouts wrap by `stride` (corrected). |
| 20 | AceGUI-3.0 keeps a widget constructor only for a higher version | `RegisterWidgetType` in the installed `BigWigs_Options/Libs/AceGUI-3.0/AceGUI-3.0.lua` | Confirmed. |
| 21 | Animation types incl. VertexColor `SetStartColor`/`SetEndColor`, TextureCoordTranslation, FlipBook | `api.lua`; `SimpleAnim*APIDocumentation.lua` file list | Confirmed. |
| 22 | `ScrollBox` + `DataProvider` present on Forever | `forever` `Blizzard_SharedXML/Shared/Scroll/ScrollBox.lua`, `Blizzard_SharedXML/DataProvider.lua` (HTTP 200) | Confirmed. |
| 23 | VaultUI can restyle Blizzard menus through "the Menu API's own style hooks" | `forever` `Blizzard_Menu/Menu.lua`, `MenuTemplates.lua` | Imprecise: the extension points are `Menu.ModifyMenu(tag, callback)` and description callbacks; style is a per-menu `MenuStyleMixin` with no global setter (corrected). |
| 24 | Blizzard icon masks are single masks | `forever` `Blizzard_ActionBar/Mainline/ActionButtonTemplate.xml` | Confirmed: one `IconMask`, wrap `CLAMPTOBLACKADDITIVE`. |
| 25 | `debugstack()` for media paths, "unverified on Forever" | `api.lua` (absent from docs); `forever` `Blizzard_CooldownViewer/CooldownViewer.lua`; installed `GloweyLib/Clash.lua` | Exists in practice (Blizzard references it; an installed library parses AddOn folders from it). Media-path use still untested. |
| 26 | `C_AddOnProfiler`, `debugprofilestop`, `PLAYER_REGEN_ENABLED`, `SetSVG`, `issecretvalue`, `HasSecretValues` exist | `api.lua` | Confirmed. |
| 27 | "No OS reduced-motion signal in WoW [note 08]" | Note 08 line on `prefers-reduced-motion`; grep of the pinned Blizzard files | Note 08 marks it unverified; nothing found either way (relabelled). |
| 28 | Components note 06 proposes (VirtualList ... Breadcrumb) | grep of note 06 | All present. |

### What was corrected

1. Section "How this was checked": nine contract files in `contracts/components/`, not ten.
2. Section 2.2: `SetClipsChildren` is used by the SPEC, not the Lab.
3. Section 2.4: `SetRoundLayoutToNearestPixel` is a protected function per the docs; set it out of combat on secure widgets.
4. Section 4.3: added that the SPEC's architecture diagram already orders host props before variants (supports the Bug 1 fix).
5. Section 5.2: the reduced-motion statement is now marked unverified, matching note 08.
6. Section 5.4: added the evidence that the "protected function" flag also covers `Show`/`Hide`, so it most likely means combat restrictions on protected frames.
7. Section 6.2: undefined label `[reasoned]` replaced by `[unverified]`.
8. Section 6.4: `IsAnchoringSecret` can itself return a secret; use `issecretvalue` on the measurement. `LayoutFrame.lua` has cross-axis align/expand and stride-based grid wrapping.
9. Section 6.5: `debugstack()` evidence on Forever added; the media-path use stays untested.
10. Section 7, row 2: Blizzard menus are extended through `Menu.ModifyMenu` and description callbacks, not "style hooks"; flagged the disagreement with note 06. Row 4: Blizzard's single icon mask confirmed in source, with its wrap mode.

No verdict or recommendation in the note changed. The Menus ADR now has an explicit open conflict to settle (this note: draw own menus; note 06: build on `Blizzard_Menu`).

### Still unverified

- Everything visual: every Lab tile, mask wrap behaviour, several masks on one texture, hairline crispness, shadow banding. The Lab has still not run in the client.
- Whether texture regions owned by a protected frame may be re-anchored or resized in combat (sections 2.4, 6.6).
- Whether `EnableKeyboard`, `SetPropagateKeyboardInput` and `SetRoundLayoutToNearestPixel` are restricted only in combat on protected frames (reasoned from the docs' flags, not tested).
- How one-texture slice corners scale with margins and UI scale, and whether `SetGradient` spans a sliced texture.
- Region counts for the alternatives ("about 15", "about 24", "3") are arithmetic from the techniques, not measured; engine-side memory per region is unmeasured.
- Using `debugstack()` to find an embedded copy's media folder on Forever.
- Automatic installation of declared dependencies by Forever download sites.
- Whether any reduced-motion setting exists that AddOns can read.
- The web analogies (shadcn/ui, Base UI, cva, Tailwind) were not re-checked here; they rest on notes 05 and 07.
