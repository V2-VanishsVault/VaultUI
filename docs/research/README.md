# Research

Findings gathered before planning, dated December 2026, for WoW: Forever build 1.60.1.71427 (Interface 16001). Each note tags its claims by source (Forever UI source or API docs, official, community, prior art, measured, unverified) and ends with open questions and sources. Nothing in these notes is copied from third-party code.

Decisions drawn from these notes are in [`../decisions/`](../decisions/); the plan is in [`../plan/`](../plan/).

| Note | Topic | Main conclusion |
| --- | --- | --- |
| [01](01-wow-forever-platform.md) | WoW: Forever as a platform | Classic content on the modern 12.x client; game type `camelot`, Interface 16001; Midnight-era secret values and combat restrictions apply |
| [02](02-wowforeverguides-and-ai-prompts.md) | wowforeverguides.com and its AI prompts | Useful guidance, but no license: adapt in our own words and link, never copy |
| [03](03-daylightui-study.md) | DaylightUI study | What to learn from (overlay movers, idle-cost discipline, combat queues) and what to avoid (replacement windows were its main bug source) |
| [04](04-ellesmereui-and-ui-suites.md) | EllesmereUI, ElvUI and other suites | EllesmereUI supports Midnight and Forever only, not every client; ElvUI forbids AI use of its repository |
| [05](05-shadcn-base-ui.md) | shadcn/ui and Base UI as a model | Parts, state flags, cva recipes and controlled/uncontrolled state translate to Lua; portals and ARIA do not |
| [06](06-blizzard-ui-component-inventory.md) | Blizzard UI component inventory | 103 reusable patterns in Forever's UI; generic ones can be rebuilt, secure HUD pieces need secure templates |
| [07](07-tailwind-design-tokens.md) | Tailwind design tokens | Token namespaces and the OKLCH palette work in Lua; there is no cascade, so styles are applied by code. Its palette proposal is superseded by ADR-0023 (the V2 palette) |
| [08](08-wow-rendering-capabilities.md) | What WoW can draw | Two-stop gradients, nine-slice, masks, blend modes, 11 animation types; no blur, shaders or letter-spacing; SVG unproven |
| [09](09-blizzard-frame-customization.md) | Moving and styling Blizzard frames | "Move any window" is partly doable; one placement strategy per kind of frame |
| [10](10-error-catcher-technical.md) | Error catcher internals | One global handler slot; treat error text as possibly secret. Its "coexist with BugGrabber" advice is superseded by ADR-0022 (Lightning Bug replaces BugGrabber). Section 13: two popular AddOns wrap the handler and pass errors on (ADR-0038) |
| [11](11-error-catcher-naming.md) | Error catcher naming | Recommends Lightning Bug |
| [12](12-plugin-architecture-lua.md) | Plugin architecture in Lua | Private means "not exported"; a sealed global, capability handles, declared hook points, xpcall isolation |
| [13](13-monorepo-and-release-tooling.md) | Monorepo and release tooling | release-please per AddOn plus our own Bun packaging; the BigWigs packager only as uploader |
| [14](14-agentic-development-setup.md) | Agentic development setup | Rules, skills, subagents and hooks for Claude Code; our own API lookup tool |
| [15](15-standardui-prior-art-review.md) | StandardUI prior-art review | Evolve StandardUI into VaultComponentsLib; fix two resolution-order bugs; the Lab never ran in game |
| [16](16-textures-gradients-animation.md) | Textures, gradients and animation | White textures tinted at run time with light and shade layered by blend mode beat baked art; multi-stop, angled, radial, conic and mesh gradients are built from many textures; key blend, mask and orientation facts still need the game |
| [17](17-legible-font-set-and-licences.md) | A legible font set and its licences | 158 of the 296 fonts in the ForeverForge pack may ship; Expressway may not ("Do not distribute"). A 16-file legible shortlist, taken from upstream. The owner then dropped Roboto and Roboto Condensed; IBM Plex Sans Condensed is the condensed face (media spec section 4.1) |
| [18](18-fonts-and-a-font-manager.md) | Fonts and a Font Manager | Per-font disable works only at the next load (LibSharedMedia cannot unregister); no in-game file picker is possible, only a drop folder and a typed name; a game-wide font needs probes first; non-Latin clients need language masks |
| [19](19-animated-bar-effects.md) | Animated bar effects (Smooth Animated Bars studied) | Its liquid physics is per-frame Lua we do not allow; 20 original effects built from anchors, curves and engine animations, none per-frame; nothing may react to the size or direction of a secret change |
| [20](20-procedural-texture-catalogue.md) | A procedural texture catalogue (TrueTextures studied) | TrueTextures has no licence: ideas only. 49 seamless generated textures, about 1.6 MB as TGA or 240 KB as PNG; the 256 KB budget has no recorded reason; decorative art belongs in an optional media AddOn |
| [21](21-glows-alerts-and-lueur.md) | Glows, alerts and Lueur | Lueur glows the soft-interact world object, not buttons; 18 original effects, 17 engine-only; anchoring to game-object nameplates and several animation types need probes |
| [22](22-select-dropdowns.md) | Select and dropdowns: Blizzard's Menu or our own popup | Blizzard's Menu works for AddOns and handles Escape in combat, but theming it and drawing each item in its own font means writing onto or painting Blizzard's pooled frames; build VCL's Select on our own popup (ADR-0054) |
| [23](23-overpass-public-sans-fira-code-and-fredoka.md) | Overpass, Public Sans, Fira Code and Fredoka | vanishs-vault uses Public Sans, not Open Sans; Fira Code's static TTFs ship only in its release zip (pinned by zip and member hash); Fredoka's repository moved to `hafontia-zz`; Fredoka and Public Sans are Latin-only, Overpass and Fira Code have Cyrillic and ⌘ (ADR-0067) |
| [99](99-cross-check.md) | Cross-check of all notes | Coverage is good; nine gaps (most urgent: designing the replaced HUD); fourteen contradictions, most resolved; the riskiest claims are in-game behaviours nobody has tested yet |

Notes 01 to 15 were fact-checked by a second agent after writing; each note's "Verification" section lists what changed. Notes 17 to 21 were fact-checked on 2026-12-18; each ends with a "Revision after review" section (from a design review of the media spec) and a "Verification" section (the fact-check). Note 16 was written later and has not been fact-checked yet. Notes 16 to 21 have not been cross-checked in note 99.
