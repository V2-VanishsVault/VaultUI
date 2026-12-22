# ADR-0093: Visual elements stay our own unless a common library offers more

- **Status:** Accepted
- **Date:** 2026-12-21
- **Decided by:** Owner (the rule); agent (what counts as a visual element and what "offers more" means)
- **Related:** [ADR-0092](ADR-0092-use-common-community-libraries.md) (amended), [ADR-0029](ADR-0029-white-textures-tinted-at-runtime-with-blend-mode-shading.md), [ADR-0049](ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md), [ADR-0050](ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md), [ADR-0056](ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md), [ADR-0057](ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md), [ADR-0071](ADR-0071-one-part-model-key-grammar-and-contract-0-9-merges.md)

## Context

ADR-0092 made common community libraries the default over building our own. Right after, the owner narrowed it on 2026-12-21: for elements like glows and animations we should still make our own, unless a common library provides more than ours and has an acceptable license.

The look is what VaultComponentsLib is for. Our glows (`VCL.Glow`, ADR-0050), bar effects (`VCL.BarEffects`, ADR-0049), textures (ADR-0029) and the part model (ADR-0071) follow the V2 themes, the palette, the reduced-motion setting (ADR-0056) and the web look (ADR-0057). A generic library would bring its own colors, timing and art, and would not follow those.

## Decision

We will keep building visual elements ourselves. A common library replaces or joins one of ours only when it offers more than ours does and passes ADR-0092's license and source conditions.

- **Visual elements** are anything a player sees as part of the look or the motion: glows, animations and their durations and easing, bar effects, textures, shapes and masks, icons, and the components' looks.
- **"Offers more"** means something concrete that ours lacks: a feature, coverage of frames or cases ours does not reach, or measurably better performance. Being common is not enough by itself here.
- **The comparison goes in an ADR** before we adopt the library, and says how the library will follow our themes, colors and reduced-motion setting. If it cannot follow them, that cost is stated there.
- **Everything else follows ADR-0092 unchanged.** Plumbing has no look of its own, and common libraries stay the default for it: registries (LibSharedMedia), launchers and minimap buttons (LibDataBroker, LibDBIcon), callbacks, configuration, serialisation and the like.

## Consequences

- VaultComponentsLib keeps one consistent look and one motion setting across everything it draws.
- We keep the work of building and maintaining our own visual pieces.
- An area with a strong common library (for example glows) gets a fair comparison when it next changes, not an automatic switch.

## Alternatives considered

- **ADR-0092 as written, for everything:** less to build, but common visual libraries would bring looks and motion that ignore our themes and reduced-motion setting. The owner chose to keep the look our own.
- **Never use a visual library:** simpler, but it would rule out a library that really does more than ours. The owner kept that door open.
