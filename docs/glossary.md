# Glossary: web terms to Lua and WoW terms

The owner comes from JavaScript, HTML and CSS. This table maps the words used in the brief to the proper Lua and WoW terms, so docs, code, commits and ADRs use the same words. Agents: when the owner uses a term from the left column, name the proper term once and explain why.

## Lua

| Web / brief term | Proper term | Why it matters |
| --- | --- | --- |
| props | **options table** (one table argument to a constructor); "props" is fine as the library's own word | Lua has no JSX. Never call them "attributes": in WoW that means secure-frame `SetAttribute`, which has combat rules |
| action (a function) | **callback** (a function value, a closure) | Functions are first-class, as in JavaScript: passing one is like `addEventListener(fn)` |
| raw Lua (in a prop) | **a code string compiled with `loadstring`** | That is Lua's `eval()`: full rights, late errors, no tooling. Rejected in ADR-0008 |
| wrapping `window.onerror` (keeping the old one and calling it) | a **chained error handler** (a wrapper): read `geterrorhandler()`, then `seterrorhandler` with a function that calls the old one | The slot holds one function. A later AddOn's wrapper sits in front of Lightning Bug and still passes errors on; Lightning Bug calls this mode `chained` (ADR-0038) |
| throw / catch | **raise** with `error()`; **protected call** with `pcall` / `xpcall` | `pcall(f, ...)` is the `try` around one call; `seterrorhandler` is the one global fallback, like `window.onerror` with a single slot |
| private API | **not exported**: `local` variables, upvalues, the AddOn's private namespace (`local addonName, ns = ...`) | Lua has no access modifiers; private is hygiene, not security |
| type definitions (`.d.ts`) | **LuaLS definition file** (`---@meta`) | Types live in comments the language server checks and the game ignores |
| build (an AddOn) | **package** | Lua is not compiled; the game loads the source files the `.toc` lists |
| package.json | the **`.toc` file** | Name, version, dependencies, saved variables and the file load order |
| semver, API version | a **surface version** (ADR-0034), not the LibStub minor | LibStub's minor only decides which loaded copy of a library wins. What a plugin may rely on is versioned per public surface (Plugins, Tokens, Paint, ...), each with its own major |
| `console.warn` for a deprecated call | a **developer-mode warning**, recorded by Lightning Bug | WoW has no developer console players ignore; anything printed reaches players, so deprecation warnings show only in developer mode (ADR-0034) |

## WoW UI

| Web / brief term | Proper term | Why it matters |
| --- | --- | --- |
| dropdown, `<select>` | **Select** (VCL's component, shadcn's name); in WoW a **dropdown menu**. Blizzard's own is the Menu system (`DropdownButton`, `MenuUtil`) | VCL's Select draws its own popup list, not Blizzard's Menu, so it follows the theme and can show each font in its own typeface (ADR-0054). "Menu" in Blizzard's code means that whole system, including right-click context menus |
| color picker, swatches (`<input type="color">`) | the **swatch picker** (`Kit.SwatchPicker`, a helper of the VaultUI window): a grid of our own buttons, one per V2 color family, each painted with the family's step 50; the chosen one is outlined | Blizzard's `ColorPickerFrame` picks any RGB color and is Blizzard's frame. VaultUI's accent and surface must be V2 families (or a hex color that becomes one), so the Appearance page shows the families themselves (ADR-0054) |
| window | **frame**; Blizzard's large windows are **UI panels**; HUD pieces are **Edit Mode systems** | Each kind is positioned by a different mechanism (ADR-0015) |
| component | **widget** built from **widget types** (Frame, Button, EditBox, StatusBar) and **regions** (Texture, FontString, MaskTexture), often from a **template** plus a **mixin** | Blizzard's "UI widgets" (Blizzard_UIWidgets) are a separate, server-driven system |
| trigger (a click) | **script handler** (`OnClick`, `OnEnter`), set with `SetScript` or `HookScript` | In WoW an **event** is a game event (`RegisterEvent("PLAYER_LOGIN")`): the reverse of DOM vocabulary |
| styles / CSS | **imperative widget calls** (`SetColorTexture`, `SetGradient`, `SetVertexColor`, nine-slice, `AnimationGroup`) driven by **token and recipe tables** | No cascade: code applies every style |
| set styles on Blizzard windows | **skinning** (restyle in place) versus **replacing** (park Blizzard's frame, show our own) | Different risks; ADR-0005 |
| animations | **AnimationGroup** and **Animation** objects | Close to CSS keyframes, but width, height and anchors cannot be animated |
| Tailwind "action system" | **state variants** (`hover:`, `data-[state=open]:`) | Tailwind has no action system; our recipes have `states` |
| color tree | a **color family** (V2's word; designers also say **ramp**): one hue's 19 steps, `azure-05` (darkest) to `azure-95` (lightest) | The order is the reverse of Tailwind's, where `50` is the lightest (ADR-0023) |
| `rem`, `px` (sizes) | **UI units**: WoW's own size unit, scaled by the UI scale. VaultComponentsLib takes 1 rem as 12 UI units and rounds to whole units | WoW has no rem, root font size or viewport, so V2's sizes are converted once, from one constant (`V2.remUnits`) |
| design tokens (StyleX `defineVars`, Tailwind theme) | **token tables** (`tokens.space`, `tokens.radius`, ...) that recipes name by key (`paddingX = "4"`) | Plain Lua tables resolved at paint time; no build step or CSS variables |
| `:hover { background: … }` | a **state fill**: the `<role>-hover` and `<role>-pressed` color tokens a recipe's `states` use | Opaque on purpose: a see-through fill blends with the game world behind it and can make text unreadable (ADR-0025) |
| theme color group | a **theme slot**: surface, primary, highlight, secondary, tertiary, destructive, success, warning or info. Each holds one color family | Players pick the family for the accent (primary and highlight) and surface slots (ADR-0023) |
| readable text color | **contrast ratio** (WCAG 2): 4.5:1 for text, 3:1 for focus rings | `VCL.Theme` enforces both for every family and lists each change it made (ADR-0023) |
| "accent" in the vanishs-vault web components (Astryx) | VCL's **`$primary`** (and `$ring`): the azure the web calls accent. VCL's own **`$accent`** is the purple shadcn highlight that Select rows hover in | Two meanings of one word: a web recipe's "accent" ports to `$primary`, never to `$accent` (ADR-0057) |
| "the Amber style" | the **VaultUI style** with **amber** as its **accent family**. A **style** is tokens plus recipes; a **theme** is the color tokens `VCL.Theme` builds from families | Changing the accent changes the theme, not the style (ADR-0023) |
| gradient preset, gradient library (the V2 packs) | a **gradient pack**: one of the owner's six V2 gradient products, each a set of named CSS gradients. In the library an id is `"<pack>/<name>"` (`"synthwave/black-hole"`); the library ships a sampler, at most 6 per group (ADR-0033) | The packs keep their own commercial license, not MIT. WoW has no gradient shader, so the library draws each one with several textures (`Core/Gradient.lua`) |
| `mask-image`, `clip-path` | a **mask texture** (`MaskTexture`, `CreateMaskTexture`, `AddMaskTexture`): a texture whose alpha clips other textures of the same frame | It clips by alpha, like `mask-image`; there is no vector `clip-path`. Rounded corners and the gradient renderer's edges use one |
| `mix-blend-mode` | a texture's **blend mode** (`SetBlendMode`): `BLEND`, `ADD`, `MOD`, `ALPHAKEY`, `DISABLE` | Only these five: `ADD` only lightens and `MOD` only darkens; there is no `overlay`, `screen` or `multiply` with alpha. A 3D look is a highlight texture plus a shade texture |
| tint, `filter`, colorize an image | **vertex color** (`SetVertexColor`): a color multiplied into a texture's pixels; `SetGradient` sets a different one at each edge | Multiply only: a white texture becomes any color, a colored one can only get darker. That is why our textures are white with their strength in alpha |
| `box-shadow` | a **drop shadow** built from eight pieces of the soft-shadow texture (four corners, four edges), sized from a shadow token | No blur at run time: the softness is baked into the texture, so only the offset, size and color vary (ADR-0029) |
| `box-shadow: inset` (a recessed well) | a **shade texture** inside the part: a white shape whose alpha is the inner shadow, drawn tinted black with `BLEND` (the Switch's `well-shade`) | No run-time blur, so an inset shadow is baked into a texture's alpha once (`scripts/textures.ts`) and only its tint and size vary (ADR-0057) |
| `color-mix(in oklch, A p%, B)`, `color-mix(..., transparent)` | an **opaque theme role** mixed once when the theme is built: `Color.MixOKLCH` for two colors, `Color.MixSRGB` over the mode's `$background` for a see-through one (`$primary-tint`, `$field`) | WoW blends a see-through fill with whatever is behind it, the game world included, so the web's tints become solid colors; over a card they are slightly off (ADR-0025, ADR-0057) |
| `filter: brightness(0.9)` | a part's **`brightness`** field: the painter multiplies the RGB of every color it sets (frame, fill, layer tints, text) by it | The same as a vertex color of 0.9 on opaque pixels; it is instant, with no 120 ms transition (ADR-0057) |
| `border` with `border-radius` | a part's **`frame`**: the part filled in the frame color under the outer rounded mask, with its own fill on a rectangle inset by the frame width under an inner mask | WoW's masks clip fills, not edge textures, so a rounded border is two masked fills. Its width is in UI units snapped to whole screen pixels, so it is crisp at any UI scale (ADR-0057) |
| 3D, bevel, gloss (baked into art) | **shading layers**: a white fill tinted by vertex color, plus a highlight texture (`ADD`) and a shade texture (`BLEND` tinted black, or `MOD`) | Shading kept out of the color art means one texture set works in every color (ADR-0029) |
| `line-height`, `letter-spacing` | `FontString:SetSpacing` (extra UI units between lines); letter spacing has **no equivalent** | VaultComponentsLib turns V2's line heights into spacing and leaves letter spacing unused (ADR-0027) |
| `prefers-reduced-motion` | **reduced motion**, our own switch `VCL.Animate.SetReducedMotion`: animations jump to their end state | WoW passes no system preference to AddOns. VaultUI's `reducedMotion` follows the game's Accessibility "Motion Sickness" checkbox instead (CameraKeepCharacterCentered off and CameraReduceUnexpectedMovement on, read live on `CVAR_UPDATE`) until the player sets it on the Motion page (ADR-0056) |
| asset registry, shared fonts and textures | **LibSharedMedia-3.0** (LSM), wrapped by `VCL.Media` | Other AddOns' texture and font pickers read it; it is an embedded library, not our code (ADR-0028) |
| plugin registry, data feed, launcher | a **LibDataBroker (LDB) data object**, shown by **broker display** AddOns | Not VaultUI's plugin system (hook points, ADR-0012); LDB only lists launchers and data texts (ADR-0028) |
| minimap button | an entry in Blizzard's **AddOn compartment** (the minimap's AddOns menu) | We use the compartment instead of LibDBIcon minimap buttons (ADR-0028) |
| class colors | the client's class colors: `C_ClassColor.GetClassColor`, `RAID_CLASS_COLORS`, and the community table `CUSTOM_CLASS_COLORS` | Read at run time, never hard-coded; referenced as `"class:MAGE"` or `"class:player"` (ADR-0032) |
| `paint()` a Blizzard element | `VCL.Paint(region, spec)`: color one Texture or FontString by token, restored by `VCL.Unpaint` | State is kept in our own weak table, never on Blizzard's region, to avoid taint (ADR-0030) |
| black box (combat data) | **secret values** | Displayable, not readable; comparing or doing arithmetic raises an error (ADR-0016) |
| repositioning allowed | allowed by policy, but **combat lockdown** still forbids moving **protected frames** in combat | Taint is a separate, older system |
| copy to clipboard | **highlighted EditBox** plus "press Ctrl+C" | `CopyToClipboard` is restricted to secure code |
| close on Escape | **keyboard propagation**: the frame takes keyboard input (`EnableKeyboard`) and lets keys go on to the game's bindings (`SetPropagateKeyboardInput(true)`); for Escape it turns propagation off for that one press and closes | The usual way, `UISpecialFrames`, writes into Blizzard's table and taints. The client ignores `SetPropagateKeyboardInput` in combat and during AddOn restrictions, so the VaultUI window reads the flag back and leaves Escape to the game then (ADR-0040) |
| `z-index` | **frame strata** (`SetFrameStrata`: `BACKGROUND` to `TOOLTIP`) and, within a stratum, the **frame level** (`SetFrameLevel`); regions inside a frame use **draw layers** and sublevels | Strata are coarse bands; a child frame sits above its parent by level. The VaultUI window is `HIGH` and `SetToplevel`, so a click raises it above other windows in its stratum |
| scroll container (`overflow: auto`) | a **`ScrollFrame`** with one **scroll child** (`SetScrollChild`); `VCL.ScrollArea` adds the bar and the mouse wheel | The scroll child is a frame of its own whose height you set; `UpdateScrollChildRect` recomputes the range. There is no automatic content height |
| controlled input (React `value` plus `onChange`) | here a widget **owns its value**: a player action changes it, stores it in the props table, then calls back (`onValueChange`, `onCheckedChange`); `SetProps` and setters never fire callbacks | Not React-style controlled props: nothing re-renders from state. To refuse a change, set the old value back in the callback (VaultComponentsLib contract 0.7) |
| SVG icon | **line regions** (`Frame:CreateLine`, `SetStartPoint`, `SetEndPoint`, `SetThickness`) drawn between two points, one per stroke | No texture file, so a new icon shows after `/reload` and costs nothing from the texture budget; the color follows the theme like text. `VCL.IconNames()` lists the eight icons |
| web font, `@font-face` | a **font file an AddOn ships** (`.ttf` or `.otf` in its folder), registered by path with LibSharedMedia (`VCL.Fonts`) | Nothing is downloaded at run time: the game reads only files that were on disk when it started, so a new font needs a restart. An AddOn cannot list, pick or copy files, so VaultUI has no font import; a player's own font comes through another AddOn that registers it with LibSharedMedia (ADR-0045, ADR-0047, ADR-0052) |
| CSS animation, `@keyframes` | an **AnimationGroup** holding **Animation** objects (Alpha, Scale, Translation, Rotation, TextureCoordTranslation, FlipBook); `VCL.Animate` and `VCL.Animate.Group` build them | The engine plays them without Lua each frame, so they cost little. They cannot animate width, height or anchors, and an Alpha animation and a curve-set alpha must not share a region (ADR-0049) |
| `requestAnimationFrame` | the **`OnUpdate`** script handler, which runs Lua on every frame | We avoid it: one per widget costs frame time and cannot react to secret values anyway. Effects are AnimationGroups, anchors and the game's curves instead (ADR-0049) |

## Project

| Web / brief term | Proper term | Why it matters |
| --- | --- | --- |
| plugin | a **separate AddOn** with `## Dependencies: VaultUI`; a part of VaultUI is a **module** | The game has no other plugin mechanism |
| hooks (for plugin authors) | **hook points**: events, filters, slots, style claims | In WoW "hook" means `hooksecurefunc` / `HookScript` (post-hooking Blizzard code) |
| inject code | **register a callback at a hook point** | No AddOn can put code into another's scope |
| optional dependency | `## OptionalDeps:` (load order only) vs `## Dependencies:` (required) vs an **embedded library** (a LibStub copy) | Three different mechanisms (ADR-0006) |
| Divide and Conquer | **AddOn bisect** (as in `git bisect`); delta debugging for two-AddOn conflicts | Each step changes enabled AddOns and needs a UI reload |
| deploy | **release** (GitHub) and **publish** (CurseForge, Wago, WoWInterface) | There is no server; players' AddOn managers download zips |
| hooks (tooling) | say which: **Git hooks** (husky), **Claude Code hooks** (`.claude/settings.json`), or **WoW hooks** | Three unrelated systems share the word in this project |
| workflows | **GitHub Actions workflows** (CI) | Not Claude Code workflows |
| slash commands (agent) | **skills** (`.claude/skills/<name>/SKILL.md`) | Every user-invocable skill is also `/name` |
| slot | a **child container part** of a component | In WoW "slot" usually means an equipment, bag or action slot |
