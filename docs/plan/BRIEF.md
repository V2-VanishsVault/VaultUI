# VaultUI: project brief

This is the owner's request, restated so that every contributor (human or AI agent) works from the same goals. When a decision changes one of these goals, the decision record in [`../decisions/`](../decisions/) wins and this brief gets a note pointing to it.

Date of brief: 2026-12-16.

## Context

- **Platform:** World of Warcraft: Forever (WoW: Forever). AddOns are written in Lua 5.1 against Blizzard's FrameXML API. Forever runs the modern client (Interface `16001`, Midnight-era addon rules).
- **Why:** the owner previously built plugins for DaylightUI (a third-party UI suite). They are abandoning DaylightUI to build their own suite. DaylightUI, its plugin monorepo (DaylightVault) and the StandardUI component-library draft are now **prior art**:
  - DaylightVault's tooling (build script, per-plugin workflows, husky hooks) and the StandardUI draft spec are the owner's own work and may be reused.
  - DaylightUI and EllesmereUI are other people's code: read them to learn, never copy their code, art or text.

## The deliverables

One public monorepo on GitHub under the `V2-VanishsVault` organization holding three AddOns. Each one is built, tagged and released on its own: releasing the component library must not touch VaultUI or the error catcher.

### 1. VaultComponentsLib (shared library)

- Provides **every component found in the standard Blizzard interface**, then goes beyond it with components WoW players have never seen.
- Designed **from a front-end web developer's perspective**: the model is [shadcn/ui](https://ui.shadcn.com/) on its **Base UI** primitives, judged as a Blizzard UI customization and enhancement tool (not its copy/paste delivery model).
- Components take **props** that let a styling AddOn set how they look. Behaviour is mostly fixed by the component; some components take behaviour props such as an **action**: the styling AddOn passes a function (or, the owner suggested, raw Lua) that runs when the component's **trigger** (for example a click) fires. The trigger is passed as part of the prop.
- Other AddOn developers may use it as an **optional dependency**. When VaultUI is installed, their components automatically pick up VaultUI's styling; without VaultUI they style the components themselves.
- Color, component and "action" systems take their principles from [Tailwind CSS](https://tailwindcss.com/) (which shadcn/ui is built on).

### 2. VaultUI (the UI suite)

- Lets the user **completely customize the WoW: Forever UI**: move any and all windows; set styles of windows, frames and anything else on screen, including colors, gradients, textures, animations and more.
- Inspiration: **DaylightUI** (the owner likes its look and much of what it provides) and **EllesmereUI** (more features; supports all versions of WoW).
- Has an **internal API**, also used by plugin authors.
- Has a **plugin system**, used internally to provide features beyond styling. All internal code offers **hooks** so plugin developers can inject their own code and calls. Plugins get as much of the framework tooling as possible, but **private APIs not intended for third parties are closed to them**.
- Displays everything on screen through VaultComponentsLib.

### 3. Error catcher (name to be chosen)

- Catches a Lua error thrown by **any** AddOn and shows a **button on screen**: movable, lockable, with a **glowing bug icon**.
- Clicking the button opens a **window with the error information**.
- Later: **performance metrics and trends**, and a **Divide and Conquer mode** that enables and disables AddOns to find the source of a conflict.
- Name: "Bug Grabber" and "Bug Catcher" are taken. Wanted: something clever.

## Process requirements

- Research first, guided by these goals; write findings to [`docs/research/`](../research/).
- Then a plan to implement the goals ([`docs/plan/`](./)).
- Every decision, the owner's or the agent's, is an **Architecture Decision Record** in [`docs/decisions/`](../decisions/), numbered in sequence.
- Interview the owner when something is unclear.
- Use established monorepo and workflow patterns; workflows for build, deployment and tagging per AddOn.
- **Agentic-first development**: the AI prompts from wowforeverguides.com are brought into the project and set up for agent discovery and use.
- Follow the owner's tooling standard: Bun, husky hooks written in Bun TypeScript, lint-staged, rumdl for Markdown, Biome, Conventional Commits.
- Document as you go: work can be paused at any time.

## How the owner wants to work

- They are fluent in JavaScript, HTML and CSS, not in Lua. When they use a term that is wrong for Lua or WoW development, say so and teach the right term.
- If something is not doable, say so and explain why. If an idea is not best practice, or there is a much better way, say so with the details of why.

## Sources the owner named

- DaylightUI (local fork: `~/Developer/Game Mods/DaylightUI`, source-available, read only)
- EllesmereUI
- <https://ui.shadcn.com/> (Base UI flavour)
- <https://tailwindcss.com/>
- <https://wowforeverguides.com/addons> (addon development for WoW: Forever, with links to other resources and a "System Prompt for AI Models"), and its AI prompt library <https://wowforeverguides.com/addons/ai-prompts> (API cheatsheet, Forever patterns, code templates).
- A summary of Blizzard's Midnight-era addon restrictions:
  - **Secret values:** combat state data lives in a "black box": addons can display it but not read it. Cooldowns, buffs and debuffs, and the combat log are locked during encounters.
  - **Still allowed:** nameplate styling, cast bar appearance, quest helpers, gathering assistants, bag mods, and repositioning Blizzard-provided UI elements.
  - **Partial rollback:** after backlash (including WeakAuras ending retail support), Blizzard whitelisted select spells such as Maelstrom Weapon and added new heal-prediction APIs (December 2025).
