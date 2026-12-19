# ADR-0057: VaultComponentsLib's default look follows the vanishs-vault web components

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19, for the request and the four answers below (sizes, fonts, the button effect, scope) and for removing the title bar's `< >` accent arrows; an agent, on its own proposal, for the technical choices (how each effect is drawn, token names, textures, budget, build order)
- **Related:** ADR-0013, ADR-0016, ADR-0023, ADR-0025, ADR-0029, ADR-0034, ADR-0039 (amended), ADR-0040 (amended: the title bar), ADR-0041, ADR-0042 (amended), ADR-0043 (amended), ADR-0048 (amended: the VCL texture budget), ADR-0054, ADR-0056, [the build spec](../plan/web-look.md)

## Context

The owner asked on 2026-12-19: "are you able to look at my vanishs-vault repo and see how all of the components are styled in there? I would like to replicate that as the default style for these AddOns."

The vanishs-vault web components are Astryx (`@astryxdesign/core`) themed by V2's tokens (`packages/tokens`, `packages/themes/src/astryx.ts`) and V2's own wrappers (`packages/design-system/src/astryx/*.tsx`, `surface-gradient.ts`, `field-look.ts`). A read-only survey of that code found these differences from VaultComponentsLib (VCL) today:

- Every border is 2 CSS px (1.5 UI units at 12 units per rem) and follows the corner radius. VCL draws 1 physical pixel, square, and none on buttons. VCL's painter cannot round a border: it masks fills, not edges.
- Filled buttons have a radial-gradient face per tone, a 2 px frame in the tone's step 50, a brighter face that crossfades in on hover over 0.32 s, `brightness(0.9)` and `scale(0.98)` on press, and a ripple. VCL buttons are flat.
- The web has more button variants (tertiary, success, info, warning, tinted outlines, outline-neutral, link). Its outline and ghost buttons tint with the primary color; VCL's hover them in the purple `$accent`.
- Fields have a transparent or `input`-tinted fill, a 2 px `input` frame and a 3 px focus ring at half strength. The switch is a recessed azure well with a silver dome thumb. The select list is a popover with a hairline ring and the purple highlight on hover.
- Translucent fills (`color-mix(..., transparent)`) are everywhere on the web; VCL's rule is opaque fills (ADR-0025).

Two names collide: the web's (Astryx's) "accent" is azure, VCL's `$primary` and `$ring`. VCL's `$accent` is the shadcn purple highlight for menu and option hover. This ADR keeps both as they are.

The owner answered four questions on 2026-12-19:

1. **Sizes:** "Web look, game sizes." Copy shapes, colors, borders, radii and effects; keep VCL's control heights (xs 22, sm 26, md 32, lg 38, xl 44 units) and its 12-unit labels.
2. **Fonts:** "Keep Atkinson." No new font downloads; the font tokens stay as they are.
3. **Buttons:** "Full effect." Gradient faces per tone, drawn as our own generated textures; the 2 px frame in the tone's step 50; the hover face crossfading in over 0.32 s; on press, vertex color 0.9 and a scale of 0.98; and the ripple (a round texture scaled from 0 to 1 and faded from 0.58 to 0 over 0.62 s, clipped to the button's rounded shape).
4. **Scope:** "Replace the default." The web look becomes the Base style. Nothing is released, and contract 0.8 is unreleased, so token and styling changes amend 0.8 in place.

The owner also disliked `< >` choosers for colors (ADR-0054). The VaultUI window's title bar still has previous and next accent arrows; the Select spec's section 10 proposed removing them and making the swatch open the Appearance page. That is done here.

## Decision

### The look

We will make VCL's Base style follow the web components, at VCL's own sizes, as [the build spec](../plan/web-look.md) lays out component by component. Colors still come from the V2 palette through `VCL.Theme` (ADR-0023): every new color is a theme role built from a slot's family, so any family in any slot still works and custom families follow.

### How it is drawn (agent's proposal)

- **Rounded frames by layering, not by edge art.** A box part gets a `frame` field. The painter fills the whole part in the frame color under the outer rounded mask, then draws the part's own fill on a rectangle inset by the frame width under a second, inner mask (the largest `round-<r>` at or below the outer radius minus the width, or a second pair of pill caps). This rounds any frame at any width with no new edge textures. It needs an opaque fill inside the frame, which ADR-0025 already requires.
- **Border widths in UI units, snapped to pixels.** A `borderWidth` token may be `{ units = n }`: the painter rounds `n` UI units to whole physical pixels (at least one) for the region's scale, so a 1.5-unit frame is crisp and the same on every side. Plain numbers keep meaning physical pixels. `DEFAULT` becomes `{ units = 1.5 }` (the web's 2 px).
- **Translucent web colors become opaque theme roles.** Each `color-mix(X p%, transparent)` is composited over the mode's `$background` in gamma sRGB, as a browser does; each `color-mix(in oklch, A, B p%)` is mixed in OKLCH. The new roles are listed in the spec (section 3). Over a card instead of the background the result is slightly off; we accept that.
- **Gradient faces from white ramp textures.** A radial gradient with four stops is exactly a base fill plus three white alpha ramps tinted per stop and blended in order, because CSS interpolates in the same sRGB space that BLEND mixes in. The ellipse is sized in percentages of the box, so one texture stretched over any button draws it exactly. Six ramps (three for the resting face, three for the hover face) follow ADR-0029: white, tinted at run time.
- **The hover face** is its own frame whose alpha `VCL.Animate.Fade` moves over the `emphasis` duration (320 ms). **Press** is a `brightness` part field (the painter multiplies every color it sets by it, which is what vertex color 0.9 does) and a scale animation that holds at 0.98 while the button is down (`SetEndDelay`). **The ripple** is the existing `round-full` disc on its own frame, clipped by that frame's inner mask, scaled and faded by one AnimationGroup.
- **Focus rings** around rounded parts are nine-sliced outline textures (`focus-ring`, `field-ring`), drawn outside the part.
- **Motion** follows reduced motion (ADR-0056): the hover face switches at once, and the scale, ripple and thumb slide are skipped.
- **Combat and secrets:** every new part is our own unprotected frame. Ripple position and the link underline read the cursor and the label's width only when they are not secret, and fall back to the centre or to no underline. Animations keep `VCL.Animate`'s rule: never on a protected frame in combat.

### Variants

We will keep every existing Button variant name working and add the web's: `tertiary`, `success`, `info`, `warning`, `outline-primary`, `outline-secondary`, `outline-tertiary`, `outline-neutral` and `link`. `outline` now draws as the web's outline (a primary tint), and `neutral` (ADR-0039) draws as `outline-neutral`. Ghost hovers in a primary tint with primary text. `$accent` (purple) stays the Select option hover.

### Amendments

- **ADR-0048:** VCL's texture budget rises from 256 KB to **320 KiB (327,680 bytes)**. The default look must not depend on the optional VaultUI Media AddOn, and PNG has not passed probe T1. The new component textures come to 51,434 bytes as TGA (spec section 7); the set is then 304,508 bytes.
- **ADR-0043:** the Switch's default off state is the web's recessed well in the primary family, not the `track` role. The `track` role stays in the theme and is the Slider's track. On and off no longer differ by 3:1 in fill; the thumb's side and the brighter on-state frame show the state, as on the web.
- **ADR-0039:** `neutral` draws as `outline-neutral`; outline and ghost no longer hover in `$accent`. Every variant still has its own distinct pressed look.
- **ADR-0042:** shadow presets keep their per-mode colors, but a component may name its own shadow color: filled buttons cast a shadow in their own tone at 15%, and the switch thumb in black at 32%, in both modes.
- **ADR-0040:** the title bar's previous and next accent arrows are removed. The accent swatch becomes a 20 x 20 button, with the tooltip "Change colors", that opens the Appearance page. `Kit.StepFamily` goes with its last caller.

### Contract 0.8, amended in place

The new tokens, the `frame`, `brightness` and textured `ring` part fields, the `{ units = n }` border width, the `hold` field of `VCL.Animate`, the new Button variants and parts, and the new textures are added to contract 0.8 in place, each marked "since contract 0.8". No bump: 0.8 has not been released (ADR-0052, ADR-0054).

### Not in this change

Tooltip, Popover, Dialog, Toast, Checkbox and Badge are not built here; they get the web look when they are built. Lightning Bug's own window is not restyled: it does not use VCL. Letter spacing has no WoW equivalent and is dropped. Font weights stay as the font tokens give them (no medium weight).

### Open for the owner

VaultUI's own accent setting defaults to amber (ADR-0023), so the VaultUI window shows amber faces where the web shows azure. The library's own default (no VaultUI) is azure. This ADR does not change VaultUI's default; the owner can.

## Consequences

- Every VCL widget, other authors' too, looks like the website at VCL's sizes, in both modes and with any accent.
- The painter gains a second mask per framed part and a few textures per button: more regions per widget (a Button has four frames instead of one). The gallery page should be checked for frame rate in game.
- 51 KB more textures for every player of every AddOn that depends on VCL; 23,172 bytes of the new budget remain.
- Over cards, translucent web tints are approximated with background-based opaque colors.
- The Switch's on and off fills are close in color; ADR-0043's 3:1 rule no longer holds for the default look.
- Gallery pages and callers that used `outline` for a neutral action must move to `outline-neutral`.
- New in-game probes: the nine-slice texel-to-unit mapping of the outline textures, the inner mask on an inset rectangle, `SetEndDelay` holding a scale, and pixel-snapped frames at two UI scales (spec section 10).

## Alternatives considered

- **Nine-sliced outline textures for every frame:** one texture per radius and width, blurry at 1.5 texels, and none for pills of any size. Layering works for every radius and pill with existing masks.
- **Translucent fills drawn as translucent:** truer over cards, but a frame layered under a see-through fill shows through it, and ADR-0025 forbids see-through state fills.
- **Pre-rendered colored face textures per tone:** breaks ADR-0029 (colors baked in), does not follow custom families, and costs a texture per tone and mode.
- **A two-stop `SetGradient` for the face:** cannot draw a radial glow.
- **Face textures in VaultUI Media:** the default look would change when an optional AddOn is missing.
- **Keep the 256 KB budget with 16-pixel ramps:** the bottom glow sits in the lowest 8% of the face and would span one texel row.
- **Brightness as a black 10% overlay:** the same on opaque pixels, but one more frame above the label; the `brightness` field reaches the label's color directly.
- **The web's sizes:** the owner chose VCL's.
