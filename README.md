# VaultUI

Three AddOns for World of Warcraft: Forever, developed together and released separately.

| AddOn | What it is | Status |
| --- | --- | --- |
| [VaultComponentsLib](addons/VaultComponentsLib/README.md) | A component library for AddOn authors, modelled on shadcn/ui: the V2 Color Palette, themes built from any of its families, styles, and components that take their look from the active style | Early development |
| [VaultUI](addons/VaultUI/README.md) | A user interface suite: replaced HUD, restyled windows, movable frames, and plugins from other authors | Early development: the plugin kernel and the VaultUI style |
| [Lightning Bug](addons/!LightningBug/README.md) | An error catcher: a glowing bug button and a window with every Lua error, in plain words | Early development: catching, grouping, the button and the window work |

Each AddOn has its own version, changelog and releases (tags `VaultComponentsLib/v…`, `VaultUI/v…`, `LightningBug/v…`). VaultUI needs VaultComponentsLib. Lightning Bug needs nothing: it replaces BugGrabber, and offers to turn BugGrabber off when both are installed.

## For contributors

- [CONTRIBUTING.md](CONTRIBUTING.md): set-up, checks and the commit style.
- [docs/plan/BRIEF.md](docs/plan/BRIEF.md) and [docs/plan/PLAN.md](docs/plan/PLAN.md): goals and phases.
- [docs/decisions/](docs/decisions/README.md): every decision, as Architecture Decision Records.
- [docs/research/](docs/research/README.md): what we found out about the Forever client, with sources.
- [docs/RELEASING.md](docs/RELEASING.md): how releases work.

`bun install` once, then `bun run check` runs everything CI runs.

## License

MIT, copyright DreamScape Visionery, LLC. See [LICENSE](LICENSE). One exception: the V2 Color Palette data in `addons/VaultComponentsLib/Palettes/V2/` and `tools/v2-palette/` is © 2026 Vanish's Vault under the license beside it ([ADR-0024](docs/decisions/ADR-0024-v2-palette-data-keeps-its-own-license.md)). Third-party code and data are listed in [docs/THIRD-PARTY.md](docs/THIRD-PARTY.md).
