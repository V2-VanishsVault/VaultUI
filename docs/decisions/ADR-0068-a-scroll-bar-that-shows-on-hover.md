# ADR-0068: A scroll bar that shows on hover, for the sidebar navigation

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Owner (the request), agent (the details, reversible)
- **Related:** [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0040](ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md), [ADR-0049](ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md), [ADR-0052](ADR-0052-remove-font-import-from-the-font-manager.md), [ADR-0056](ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md), [ADR-0065](ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md) (amended), [ADR-0066](ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md), [the in-game checklists](../agents/in-game-smoke.md)

## Context

On 2026-12-19 the owner wrote:

> Hide the sidebar scroll bar unless hovering.

Where things stood:

- ADR-0065 put the VaultUI window's sidebar navigation in a `VCL.ScrollArea` 180 x 512, so the list scrolls when developer pages and a page's section links make it taller than the sidebar. The bar used the default `scrollbar = "auto"`: it shows whenever the content is taller than the area, and its 12-unit gutter is always kept.
- `VCL.ScrollArea` (since contract 0.7) offered only `"auto"` and `"never"`. `"never"` drops the bar and the gutter, so the list would have no visible way to drag and would widen by 12 units.
- A scroll bar is a WoW `Slider` frame. A frame that takes the mouse catches clicks even at alpha 0, so an invisible bar must also stop taking the mouse.
- ADR-0049 keeps per-frame Lua (`OnUpdate`, a script the game runs every frame) out of the library, apart from ADR-0065's internal ticker for refused texture scrolls.

## Decision

### 1. `scrollbar = "hover"` in VCL.ScrollArea (VaultComponentsLib; since contract 0.8)

We will add a third value to ScrollArea's `scrollbar` prop. It is an addition to the unreleased contract 0.8, marked "since contract 0.8" in `contracts/Components/ScrollArea.lua`, amended in place as ADR-0065 and ADR-0066 did.

- **Layout.** `"hover"` lays the bar out as `"auto"` does: the same 12-unit gutter, and the bar frame shows only when the content is taller than the area. The content's width never changes when the bar appears, so text does not re-wrap.
- **Hidden until wanted.** The bar sits on an unpainted layer the area's size. In hover mode that layer rests at alpha 0, and the bar's Slider does not take the mouse (`EnableMouse(false)`), so clicks in the gutter reach nothing.
- **What reveals it.** The pointer entering the area (the root, the ScrollFrame or the bar), or the mouse wheel scrolling it. The root is made motion-enabled (`SetMouseMotionEnabled`: `OnEnter` and `OnLeave` without taking clicks), so the pointer over the empty gutter counts. Content that grows under a resting pointer reveals the bar too.
- **The fade.** In over the `fast` duration (120 ms), out over `standard` (200 ms), both with `IN_OUT` smoothing, through `VCL.Animate.Fade`. Under reduced motion (ADR-0056) VCL.Animate jumps, so the bar shows and hides with no fade.
- **When it leaves.** While the bar shows, a `C_Timer` checks every 0.1 s whether the pointer is still inside the area's rectangle (`IsMouseOver`, which counts the content's own children, such as the navigation's buttons) or the thumb is being dragged. When neither has been true for 0.6 s (`HIDE_DELAY`), the bar fades out and the timer stops. A secret or failed `IsMouseOver` answer counts as "inside", so the bar stays.
- **No per-frame Lua.** There is no `OnUpdate`. The timer runs only while the bar shows, one per area.
- **Hiding.** When the area hides, the timer stops and the bar is set to alpha 0 at once.
- **Switching modes.** `SetProps({ scrollbar = ... })` moves between `"hover"`, `"auto"` and `"never"`. Leaving hover puts the bar back at alpha 1, taking the mouse, with the root no longer motion-enabled.
- `"auto"` stays the default, and `"auto"` and `"never"` behave exactly as before. A value other than the three is reported and treated as `"auto"`.

### 2. The sidebar uses it (VaultUI)

- The navigation's ScrollArea in `Core/Window.lua` passes `scrollbar = "hover"`.
- **This amends ADR-0065**, where the navigation's bar "only shows when the list is taller than 512". That rule stands, and the bar now also stays hidden until the pointer is over the sidebar or the wheel scrolls it. The gutter, the list's 168-unit width and the scroll-into-view after a page change do not change.
- The page bodies keep `"auto"`. The owner asked only about the sidebar.

## Consequences

- The sidebar looks clean at rest, including with developer mode on, when the list is taller than 512.
- The gutter is still reserved, so the navigation does not widen when the bar is hidden; the 12 units stay empty.
- A player who never moves the pointer over the sidebar does not see that the list scrolls. The wheel still works, and the list scrolls the current page's item and links into view on each page change, as before.
- Any VCL user can ask for the same behaviour. The ScrollArea contract gains one value, with no new method or callback.
- One more timer while a hover bar shows: a closure every 0.1 s, with no per-frame work.
- **What only the game can show:**
  - That the bar is hidden at rest and reveals when the pointer enters the sidebar, including the empty gutter.
  - That the wheel reveals it even when the pointer arrived before the content grew tall.
  - That it fades out about 0.6 s after the pointer leaves, and stays while the thumb is dragged outside the area.
  - That under reduced motion it shows and hides without a fade.
  - That an invisible bar does not catch clicks.

## Alternatives considered

- **`scrollbar = "never"` on the sidebar.** Lost: no bar to drag at all, and the list would widen by 12 units.
- **Hide the bar with `Hide()` and show it on enter.** Lost: a fade needs the frame shown, and showing and hiding the bar would race with ScrollArea's own rule (the bar frame shows only when the content is tall).
- **Track the pointer with `OnUpdate` or `OnLeave` alone.** `OnUpdate` is per-frame Lua that ADR-0049 keeps out. `OnLeave` fires when a navigation button takes the pointer while it is still inside the sidebar, so the bar would flicker. A short poll with `IsMouseOver` only while the bar shows avoids both.
- **Build the hover logic in VaultUI around an `"auto"` ScrollArea.** Lost: VaultUI would reach into the ScrollArea's bar frames, which are library internals, and no other VCL user would get it.
- **Hide the page bodies' bars too.** Not asked for. A body's bar is the visible cue that a long settings page continues.
