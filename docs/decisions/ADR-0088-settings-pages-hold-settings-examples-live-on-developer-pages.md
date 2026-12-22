# ADR-0088: Settings pages hold settings; examples live on developer pages

- **Status:** Accepted
- **Date:** 2026-12-21
- **Decided by:** Owner (the rule, the merged page, the rename, moving the animation examples, the future dropdowns and the live example), agent (the details, reversible)
- **Related:** [ADR-0034](ADR-0034-public-api-versioning-and-deprecation-policy.md), [ADR-0040](ADR-0040-the-vaultui-window-for-settings-the-gallery-and-testing.md) (amended), [ADR-0047](ADR-0047-a-font-manager-page-with-reload-based-disable-and-typed-import.md), [ADR-0048](ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md), [ADR-0049](ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md) (amended), [ADR-0050](ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md) (amended), [ADR-0056](ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md) (amended), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md) (amended), [ADR-0060](ADR-0060-review-fixes-to-the-report-link-and-the-motion-sickness-default.md) (amended), [ADR-0063](ADR-0063-the-vaultui-window-as-a-card.md), [ADR-0065](ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md) (amended), [ADR-0089](ADR-0089-our-own-minimap-button.md), [ADR-0090](ADR-0090-icon-sets-for-the-game-windows.md), [the build spec](../plan/settings-minimap-icons.md), [vcl-media.md](../plan/vcl-media.md) (amended), [research 26](../research/26-minimap-game-windows-and-icon-sets.md)

## Context

On 2026-12-21 the owner asked for six changes to VaultUI. Four of them are about the window's pages:

- Combine Appearance and Motion into one page, without the Buttons, Sizes, Text and Surfaces examples.
- Rename the Fonts page to Font Manager.
- Remove the animation examples. Animation and Duration become choices later, as dropdowns on the settings that need them.
- Settings pages hold settings only. Examples are for developers and live only on developer pages. A future unit-frame or window settings page shows a live example at its top.

Where things stood (research 26, section 7):

- The settings group ("for every player", ADR-0040) had Appearance, Fonts, Motion and About.
- Appearance held one setting block (four color rows and a status line), then a glow break and four example sections: a 15 by 5 Button matrix, Sizes, Text and Surfaces.
- Motion held one setting, Reduce motion (ADR-0056, ADR-0060), in its controls band. Everything else on it was an example: Duration, Smoothing and Loop choices kept only for the session, an effect stage, and the Bars, Presets, Bar textures and Glows stages (ADR-0049, ADR-0050, vcl-media.md section 6.4).
- Fonts held settings (the font choices and the per-font switches) and a Preview band (sample text, size, outline) that is not saved.
- Components (developer) already showed almost everything Appearance's examples showed. Three things were only on Appearance: a forced Focused state on a Button, the resolved font size of each text size, and a 420-unit paragraph that shows line spacing.
- Page and section ids are public: `vaultui.openWindow` takes them, and ADR-0065 lists them as plugin API 0.3. There was no alias mechanism.
- VaultUI is unreleased (version 0.0.0), so ADR-0034's "0.x is exempt" rule applies: a break is allowed, with a migration note.

## Decision

### 1. The rule

We will keep settings pages (group `settings`) for things the player sets. A component, effect or style example goes on a developer page (group `developer`, shown only with developer mode on).

- A **live example** is allowed at the top of a future settings page for a unit frame or a window. It is not a gallery: it is the frame the page configures, drawn with the page's current settings, so every change shows on it at once.
- A **viewing aid** that the player needs to make a choice on the page counts as part of the setting. The Font Manager's Preview band is one (section 3).

### 2. Appearance (settings, id `appearance`, order 10)

- Title "Appearance". Sections, in order: `colors` ("Colors") and `motion` ("Motion"), each with a `Kit.Section` heading.
- `colors`: the color block as it was (Accent, Secondary, Tertiary, Background, the status line).
- `motion`: one 32-unit body row with the "Reduce motion" label, the Switch bound to Style `reducedMotion`, its caption, and the "Follow the game" button right of the caption. This is Motion's controls row 1, moved into the body. The page's `refresh` calls `Style.SyncGame(true)`, as the Motion page did.
- Removed: the glow break and the Buttons, Sizes, Text and Surfaces examples. Each heading has its own gradient divider, so the break had nothing left to separate.
- Description: "Your colors, and whether VaultUI animates. Every change shows at once in every VaultUI window. The switch in the title bar sets light or dark mode."
- The title stays "Appearance". The heading "Motion" already says what the second section is.

### 3. Font Manager (settings, id `fonts`, order 15)

- The title becomes "Font Manager". The id, the order and the sections (`use`, `fonts`) do not change, so nothing needs an alias.
- **The Preview band stays.** Our reading of the owner's rule: the band's sample text, size and outline are how a player judges the fonts in the list before turning one off. It is part of managing fonts, not a component example. The owner can overturn this reading; the band would then go, and the list would draw its samples at a fixed size with no outline.

### 4. Animation (developer, id `animation`, order 165)

- `Pages/Animation.lua` replaces `Pages/Motion.lua`. It holds everything the Motion page showed except Reduce motion: the Duration, Smoothing and Loop choices (a two-row controls band, 74 units), the effect stage, and the Bars, Presets, Bar textures and Glows stages.
- Sections: `effects` ("Effects", a new heading above the stage), `bars`, `presets`, `bar-textures`, `glows`. The last four keep their ids, so each old `motion#<id>` maps one to one.
- The reduced-motion line stays as read-only state and adds "Reduce motion is set on the Appearance page."
- Order 165 puts it after Components (160) and before Testing (170).

### 5. Components gets what only Appearance showed

- A Button row at `md` with the focused state forced (`forceStates = { focused = true }`), labelled "Focused".
- In the Text section, each size as "%s: %d units. The quick brown fox jumps over the lazy dog." with the resolved size, and the 420-unit line-spacing paragraph.
- Disabled stays covered by the page's "Disable all" switch. The one-screen Rest, Hover, Pressed, Focused, Disabled comparison is gone; the rows on Components cover each state.

### 6. Animation and Duration later

- No setting chooses an animation today, so no dropdown is added now.
- When a setting first needs one (for example, how a window opens), its own page gets two `VCL.Select` dropdowns beside it: "Animation" (the effects the library offers) and "Duration" (the motion tokens, Instant, Fast, Standard and Emphasis). They are saved with that setting. Reduce motion still wins over both.

### 7. Old ids keep working (plugin API stays 0.3)

One alias table in `Core/Window.lua` resolves old ids. `Window.Open`, `ShowPage`, `ShowSection`, `Toggle`, the `vaultui.openWindow` command and the saved page all use it.

| Old | Now |
| --- | --- |
| `motion` | `appearance#motion` |
| `motion#bars`, `motion#presets`, `motion#bar-textures`, `motion#glows` | `animation#<same>` |
| `appearance#buttons`, `#sizes`, `#text`, `#surfaces` | Removed, no alias |

- The four removed Appearance sections get no alias. The contract already says a section the page does not have opens the page alone. Pointing them at Components would send a player without developer mode to About with a refusal line.
- A `motion#<stage>` link with developer mode off is refused as any developer section is, and About shows. `Refused()` returns the new id, `animation`.
- `AddPage` refuses an id that is an alias key, so no later page can hide an alias.
- The saved page only ever holds a resolved id; a saved `motion` from an older build opens Appearance.
- **The plugin API stays 0.3.** VaultUI is unreleased, and `contracts/VaultUI.lua` already added section ids before release with no new number. `contracts/VaultUI.lua` lists the new page and section ids and the aliases.
- **A ledger.** A new `addons/VaultUI/contracts/Deprecations.lua`, in the shape of VaultComponentsLib's, lists the aliases and the removed sections. Each entry has `since = "0.3"`, `removableAfter = "2027-06-30"` and `removableFromMinor = "0.5"`. These floors follow ADR-0034's window (six months and two minors), although 0.x does not require one.
- There is no run-time deprecation warning yet. It arrives with the developer-mode warnings of PLAN Phase 8.
- The commits that remove or move ids carry a `!` and a `BREAKING CHANGE:` footer, as ADR-0034 asks of a 0.x break.

### 8. What this amends

- **ADR-0040:** the player pages are now Appearance, Font Manager and About. Motion is no longer a page. Animation joins the developer pages.
- **ADR-0049:** the Bars preview stage is on the Animation developer page, not the Motion page.
- **ADR-0050:** the Glows preview stage is on the Animation developer page.
- **ADR-0056:** the Reduce motion Switch, its caption, "Follow the game" and the `SyncGame` call in `refresh` are on Appearance's `motion` section.
- **ADR-0057:** the Appearance Button matrix is gone. Components shows every Button variant and gains the Focused row.
- **ADR-0060:** its fixes for "the Motion page" (the library's own value while the Style module is off) now apply to Appearance's motion row.
- **ADR-0065:** the section table becomes `appearance`: colors, motion; `fonts`: use, fonts (unchanged); `animation`: effects, bars, presets, bar-textures, glows. `motion` is no longer a page. The `appearance#buttons` example in its "Opening at a section" rule is out of date; `appearance#motion` replaces it.
- **vcl-media.md:** its recorded choice that the bar texture gallery lives on the Motion page, because "Motion is already a player page", is reversed. The gallery is on the Animation developer page.

## Consequences

- Each settings page is short and only about the player's own choices. A player no longer scrolls past a gallery to find a setting.
- **Players lose the only player-visible bar texture gallery.** They see bar textures again where a future setting chooses one (a health bar's texture, for example), on that setting's page. Until then the strips are for developers.
- Players also lose the effect and glow stages. The library keeps every effect; only the preview moves.
- Old links and saved pages keep working until the ledger's floors. Links to the four removed Appearance sections open Appearance at the top.
- More to test: the alias resolution, the new pages, and the moved specs (appearance, animation, sections, window). The resolver snapshot fixture's window keys change because the window's widget counts change; the library keys must not.
- The in-game checklists that named the Motion page or Appearance's examples point at their new pages.
- The owner can overturn the Preview band reading (section 3) or the "no alias" choice for the removed sections; both are agent calls.

## Alternatives considered

- **Keep Motion as its own settings page with only Reduce motion.** Lost: a page for one switch, and the owner asked to combine them.
- **Title the merged page "Appearance and motion".** Lost: longer in the navigation, and the Motion heading already names the section.
- **Drop the Font Manager's Preview band.** Possible, and the owner may choose it. Lost for now: without size and outline the player judges a font at one fixed size only.
- **Alias the removed Appearance sections to Components.** Lost: Components is a developer page, so a player without developer mode would land on About with a refusal instead of on Appearance.
- **Bump the plugin API to 0.4.** Lost: VaultUI is unreleased and the contract already took section ids at 0.3 without a bump. It would also touch the kernel specs for no user-visible gain.
- **A run-time warning now when an alias is used.** Lost: VaultUI has no developer-mode warning helper yet. The ledger and the contract are the notice until Phase 8.
- **Remove the animation examples outright.** Lost: developers still need to see every bar effect, preset, bar texture and glow, and nothing else in the window shows them.
