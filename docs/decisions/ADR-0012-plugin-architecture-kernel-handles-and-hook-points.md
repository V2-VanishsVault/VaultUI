# ADR-0012: Plugin architecture: a small kernel, capability handles and declared hook points

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Agent, within the owner's brief (reversible until the plugin API reaches 1.0)
- **Related:** ADR-0005, ADR-0008, ADR-0014, [research 12](../research/12-plugin-architecture-lua.md), [research 03](../research/03-daylightui-study.md), [research 04](../research/04-ellesmereui-and-ui-suites.md)

## Context

The brief asks for an internal API that plugin authors also use, a plugin system that VaultUI's own features use too, "hooks" everywhere so plugins can inject code, and private APIs closed to third parties.

Lua terms first:

- WoW has no plugin mechanism of its own. A **plugin** is a separate AddOn (its own folder and `.toc`) that declares `## Dependencies: VaultUI`. A part of VaultUI itself is a **module**.
- In WoW, **hooking** means post-hooking Blizzard code with `hooksecurefunc` or `HookScript`. VaultUI's own extension points are better called **hook points**: events, filters, slots and style claims.
- Lua has no access modifiers. Something is **private** exactly when no reference to it is handed out: `local` variables, upvalues, and the AddOn's private namespace table (`local addonName, ns = ...`). That is API hygiene, not a security boundary: every AddOn runs in one Lua state with equal rights.
- No AddOn can put code into another's scope. A plugin hands VaultUI a **function**, and VaultUI decides when to call it.

## Decision

**One global.** VaultUI exposes exactly one global, `VaultUI`, a sealed object (a `newproxy` userdata if the in-game check confirms it is available, otherwise a table whose metatable rejects writes) with four members: `Register`, `Version`, `Has`, `Each`. Everything else stays in locals, upvalues and `ns`. We never set `AllowAddOnTableAccess` and never use `setfenv(1, ns)`.

**Capability handles.** `VaultUI.Register(name, { needs = { 0, 1 } })` returns a handle for that plugin. Every registration (listeners, filters, commands, slots, style claims, settings) goes through the handle, so disabling a plugin removes everything it registered. `Register` is accepted only during the plugin's own load, once per name, from AddOns whose `.toc` declares `## X-VaultUI-Plugin: 1`. First-party modules use `Kernel.RegisterInternal`, which returns the same handle type, so VaultUI's features use the same API plugins do.

**Hook points in v1:** events (notifications), filters (transform a value; priority default 10, lower runs first, ties in registration order), slots (add UI into a declared container) and style claims (a plugin claims a part's look). Only the owner of a hook point declares it, through its handle (`vault:DefineHook`), and names are prefixed with the owner (`vaultui.unitframe.created`). Wrapping or replacing internals ("around" hooks) is **not** in v1.

**Error isolation.** Every plugin callback runs through `xpcall` with a per-plugin handler built once at registration. Errors go to `geterrorhandler()` (so Lightning Bug sees them), repeats are rate-limited, and a circuit breaker turns a plugin off after repeated errors until the next reload. A failing filter keeps its input value.

**Performance rules.** No allocation per dispatch, numeric loops over arrays, an empty hook point costs one lookup, no `OnUpdate` hook points, bursty game events (for example `UNIT_AURA`) are coalesced with `C_Timer.After(0)`.

**Kernel ownership.** Only the kernel post-hooks Blizzard functions (once each) and republishes what it sees as VaultUI events. Game events reach modules through one kernel event frame.

**Lifecycle.** `OnInit`, `OnEnable`, `OnDisable`, `OnProfileChanged`; late (load-on-demand) plugins get the "ready" phases replayed.

**Settings.** A per-plugin slice of VaultUI's profiles for anything that affects the player's look (exportable), via `handle.db`. Bulk data goes in the plugin's own SavedVariables. Plugins may add profiles but never replace or delete them. VaultUI uses its own small profile store, not Ace3.

**Versioning.** The plugin API has its own version, separate from the release: minor for additions, major for breaking changes, `Has(feature)` for detection, a deprecation table with warnings in developer mode. The API starts at 0.x (free to break) and becomes 1.0 at the first public release.

## Consequences

- VaultUI's own modules prove the API, because they use the same handles plugins get.
- "Private" stops accidents and keeps the public surface small, but cannot stop a deliberately hostile AddOn. This is stated in the plugin docs.
- Turning a plugin off removes its listeners immediately, but Lua cannot unload code that has already run, and protected frames wait for the end of combat.
- **To verify in game:** `newproxy` and `rawset` behaviour, whether the `debug` library is disabled, `C_AddOns.IsAddOnLoaded` during a plugin's own load, whether custom `X-` `.toc` fields are returned by `C_AddOns.GetAddOnMetadata`.

## Alternatives considered

- **Let plugins hook any internal function:** turns every internal into API and costs time on hot paths.
- **Ace3 (AceAddon, AceDB, AceConfig):** proven, but AceGUI widgets are not drawn through VaultComponentsLib, and the dependency adds little over a small kernel.
- **Separate load-on-demand AddOns for first-party features:** possible later without API changes; one VaultUI AddOn keeps v1 releases simple.
