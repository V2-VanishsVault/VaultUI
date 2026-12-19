# Plugin architecture in Lua for VaultUI

Status: complete (research of 2026-12-17). Topic: how to build VaultUI as a small core with an
internal API, a plugin system, hook points everywhere, and private APIs that third-party plugins
cannot reach, in Lua 5.1 on the WoW: Forever client (Interface `16001`).

How each claim is backed is marked in brackets:

- **[Forever docs]**: verified in Blizzard's API documentation for the Forever client (`luajit
  tools/api.lua <name>` in the DaylightUI checkout, or the files in its `tests/blizzard/api/`).
- **[Forever source]**: verified in Blizzard's UI source for Forever
  (`Gethe/wow-ui-source`, branch `forever`, commit "1.60.1 (71427)" of 2026-12-14).
- **[wiki]**: community documentation on warcraft.wiki.gg (URL in Sources).
- **[read source]**: verified by reading another project's code (path or URL given). Summarized
  in my own words; nothing copied.
- **[measured]**: a measurement I ran myself; conditions stated.
- **[unverified]**: from memory or inference. Needs an in-game test before anything depends on it.

## Summary

- **Privacy in Lua is about references, not keywords.** Keep VaultUI's internals in locals,
  upvalues and the AddOn namespace (`local _, ns = ...`), never set `AllowAddOnTableAccess`, and
  expose exactly one global: a sealed, read-only `VaultUI` object. Upvalues are truly private only
  because WoW disables the `debug` library (community sources; one in-game check outstanding).
- **"Closed to third parties" is hygiene, not security.** All AddOns share one Lua state with equal
  rights; widget metatables, frames, saved-variable globals and caller identity stay reachable or
  spoofable by deliberate code. Say so in the docs; design for accidents, not attackers.
- **Give every plugin its own capability handle** from `VaultUI.Register(name, { needs = {1, 0} })`.
  The handle carries identity (for error blame and cleanup), a scoped settings slice, and the
  plugin's hooks; first-party features use the same handle type.
- **Declare hook points; do not let plugins hook arbitrary functions.** Events, WordPress-style
  filters with priorities, UI slots and style claims cover a styling suite. Run each callback in
  `xpcall` with a per-plugin handler that reports through `geterrorhandler()`, rate-limits repeats
  and trips a circuit breaker. Avoid allocation per dispatch.
- **Accept functions, never Lua strings, as component actions.** For players, use declarative
  commands from an allowlisted registry. WeakAuras-style sandboxes rely on leaky blocklists and
  have led to real gold theft.
- **Copy what works in prior art:** DaylightUI's API levels (`major`, `minor`, `needs`), handles and
  profile protection; ElvUI's late-registration replay; BigWigs' `X-` fields in the `.toc` as a
  plugin manifest. Avoid ElvUI's and DaylightUI's open internals, and AceGUI for options.

## 1. Lua building blocks for privacy

### 1.1 The addon private namespace: `local addonName, ns = ...`

When the client loads an AddOn it runs each file listed in the `.toc` as a Lua chunk and passes it
two values through the vararg `...`: the AddOn's folder name (a string) and a table that is shared
by every file of that AddOn and by no one else [wiki: "Using the AddOn namespace"].

```lua
-- Any file of VaultUI
local addonName, ns = ...   -- "VaultUI", and VaultUI's private table
ns.Kernel = ns.Kernel or {}
```

Web mapping: `ns` is the closest thing Lua in WoW has to **module scope** in an ES module bundle.
Files of one AddOn share it; other AddOns never see it. Globals (`_G`, see 1.2) are the WoW
equivalent of `window`.

One documented way out exists, and it is opt-in. `C_AddOns.GetAddOnLocalTable(name)` returns
another AddOn's namespace table, but only for an AddOn whose `.toc` sets
`## AllowAddOnTableAccess: 1`; insecure (AddOn) code can never read a Blizzard AddOn's table this
way [Forever docs: `AddOnsDocumentation.lua`, `GetAddOnLocalTable`; wiki: TOC format]. The
directive exists on Forever: Blizzard's own `Blizzard_CombatAudioAlerts.toc` on the `forever`
branch sets it [Forever source].

Rules for VaultUI:

- **Never** put `AllowAddOnTableAccess` in VaultUI's `.toc`. With it, every AddOn could read the
  whole private namespace.
- The namespace is an ordinary table. The moment VaultUI hands `ns`, or any table stored inside
  it, to a plugin (as an argument, a return value or a field of a public table), that table is no
  longer private. Privacy is about which **references** escape, nothing else.

### 1.2 Globals versus locals

A global in WoW Lua is a key in the one table `_G` that Blizzard's UI and every AddOn share. A
`local` exists only in its block or file.

Why globals are discouraged:

| Problem | What happens | Basis |
|---|---|---|
| Name collisions | Two AddOns that both define `Print` or `Config` overwrite each other; whichever loads last wins. | Lua semantics |
| Taint | Every value an AddOn writes is tainted. Overwriting or creating a global Blizzard code later reads spreads taint into Blizzard's execution and can make protected actions fail ("blocked" errors), mostly in combat. | [wiki: Secure Execution and Tainting] |
| Speed | A global is a hash lookup in `_G` on every use; a local is a register or an upvalue. Hot code caches globals in locals (`local pairs = pairs`). | Lua 5.1 design; see "Lua Performance Tips" in Sources |
| No privacy | Anything global is readable and writable by every AddOn. | Lua semantics |

What VaultUI must still expose globally, because the client finds these by name:

- one public entry point (for example `VaultUI`), holding only the read-only public API (1.4);
- the SavedVariables tables named in the `.toc` (see section 10 for the new `PrivateSavedVariables`
  directive and why Forever support for it is still unconfirmed) (corrected in verification);
- names the client looks up: the `AddonCompartmentFunc` function, slash command globals
  (`SLASH_VAULTUI1`, `SlashCmdList.VAULTUI`), binding handlers in `Bindings.xml`, and frames that
  must close on Escape (listed by name in `UISpecialFrames`).

Everything else stays `local` or in `ns`.

### 1.3 Closures and upvalues: the only real privacy

A function remembers the local variables around it when it was created; those remembered
variables are its **upvalues**. Code outside the function cannot name them.

```lua
local function NewCounter()
  local count = 0                       -- an upvalue of the two functions below
  local function bump() count = count + 1 end
  local function read() return count end
  return { Bump = bump, Read = read }
end
```

Web mapping: the same as a JavaScript closure, or a class's `#private` field. The returned table
can be handed to anyone; nobody can reach `count` except through `Bump` and `Read`.

In standard Lua this privacy is not absolute, because the `debug` library has `debug.getupvalue`
and `debug.setupvalue`, which read and write any function's upvalues. In WoW that library is
**disabled**:

- warcraft.wiki.gg's "Lua functions" page lists the standard libraries WoW provides and has no
  `debug` section; it says the OS and file I/O libraries are absent [wiki].
- A long-time WoW UI author on WoWInterface (2022) states the `debug` library was disabled, that
  only `getfenv`, `setfenv` and `debugstack` remain of that family, and that `string.dump` was
  removed too [community source].
- Neither the partial copy of Blizzard's Forever UI code in `DaylightUI/tests/blizzard/` nor any
  installed AddOn calls `debug.getupvalue`; the two installed AddOns that touch `debug.getinfo`
  first check that it exists (`MacroVaultPro/Core.lua:250`, `Polestar/Core/Perf.lua:821`)
  [read source].

**Status: not verified in the Forever client.** Before relying on it, run
`/run print(debug, debug and debug.getupvalue, string.dump)` in game. If anything prints other
than `nil nil nil`, upvalue privacy is weaker than this document assumes.

What still leaks, even with no `debug` library:

| Leak | What a plugin can learn or change | Defence |
|---|---|---|
| `debuglocals(level)` | A **text** dump of the locals and upvalues of a function on the current call stack (one table level deep). Returns strings, never references. The wiki's patch notes say that since 10.1.0 it may be called outside the error handler; the same page's Details line still says it returns nothing there, so the page contradicts itself (corrected in verification). Assume it works anywhere. [wiki] | Never keep secrets in a UI (there are none worth stealing). Accept that state is observable as text. |
| `getfenv(fn)` | The function's **environment** table (normally `_G`), not its upvalues. WoW addition: if the environment's metatable has an `__environment` field, `getfenv` returns that field's value instead of the table [wiki: `getfenv`]. (corrected in verification) | Never make `ns` a file's environment (`setfenv(1, ns)`): `getfenv` on any VaultUI function would hand it out. A private environment is only safe when its metatable sets `__environment` (for example to `false`), as Blizzard's own restricted environment does [Forever source: `Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua`]. (corrected in verification) |
| `setfenv(fn, env)` | Re-points the **global** lookups inside one of VaultUI's functions to a table the attacker controls. Since 10.1.0, `setfenv` and `pcallwithenv` raise an error on a function whose environment's metatable sets `__environment`; `setfenv` also errors on a function hooked with `hooksecurefunc` [wiki: `setfenv`, `pcallwithenv`, `hooksecurefunc`]. (corrected in verification) | Cache every global a public function uses in a file-level `local` (`local CreateFrame = CreateFrame`); upvalues are not affected by `setfenv`. To close this leak fully, VaultUI's files can run in an environment whose metatable has `__index = _G` and `__environment = false`, so `setfenv` on their functions fails; globals the client must find (`VaultUI`, `SLASH_*`, saved variables) are then written through `_G` explicitly. [wiki; unverified in game] (corrected in verification) |
| Returned tables | Any table VaultUI returns can be mutated by the receiver. | Return copies or read-only views (1.4). |
| Error text and `debugstack` | File paths and line numbers. | Harmless. |

### 1.4 Proxy tables with metatables, and their limits

A **metatable** changes how a table behaves (web mapping: a JavaScript `Proxy` handler).
`__index` answers reads of missing keys, `__newindex` intercepts writes of new keys, and a
`__metatable` field makes `getmetatable` return that value and makes `setmetatable` raise an
error, so nobody can swap or read the handler [Lua 5.1 manual].

A read-only view, in VaultUI's own words:

```lua
local function ReadOnly(target, label)
  return setmetatable({}, {
    __index = target,
    __newindex = function(_, key)
      error(("%s is read-only (tried to set %s)"):format(label, tostring(key)), 2)
    end,
    __metatable = false,
  })
end
```

Limits in Lua 5.1 that matter for an API:

| Limit | Effect | Basis |
|---|---|---|
| `rawset(proxy, k, v)` skips `__newindex` | A plugin can write a key onto the empty proxy itself. That key then **shadows** the real one for everyone who reads the proxy. On a shared public API object this is a poisoning attack: one plugin replaces `VaultUI.GetTheme` for all others. | Lua 5.1 manual |
| `rawget(proxy, k)` returns `nil` | Code that uses raw access sees nothing. | Lua 5.1 manual |
| `pairs`, `next`, `ipairs` and `#` see an empty table | Lua 5.1 has no `__pairs` or `__ipairs`, ignores `__len` on tables, and `ipairs` uses raw access. Plugins cannot enumerate a proxy. | Lua 5.1 manual |
| `table.insert`, `table.sort`, `table.concat` use raw access | They do not work on a proxy. | Lua 5.1 manual |
| Nested tables are the real ones | `__index = target` hands out `target.colors` itself, which is writable. | Lua semantics |

Two upgrades:

- **Per-plugin handles** (section 2): each plugin gets its own proxy, so a `rawset` only damages
  the plugin that did it.
- **Userdata proxies**: `newproxy(true)` creates an empty userdata with its own metatable; WoW
  provides it [wiki: Lua functions]. `rawset` raises an error on userdata, so the poisoning above
  is impossible. The cost: `type()` reports `"userdata"`, `pairs` cannot iterate it, and
  `tostring` shows an address unless `__tostring` is set. [unverified in game; behaviour is
  standard Lua 5.1.]

```lua
local function Sealed(target)
  local proxy = newproxy(true)
  local mt = getmetatable(proxy)
  mt.__index = target
  mt.__newindex = function() error("read-only", 2) end
  mt.__metatable = false
  return proxy
end
```

Recommendation: the single global `VaultUI` is a sealed userdata proxy exposing a handful of
functions (`Register`, `Version`, `Has`). Everything else a plugin uses comes from its own handle.
Provide explicit listing functions (`API.Each()`) since proxies cannot be iterated.

### 1.5 What cannot be made private (honest list)

All AddOns run in **one Lua state with equal privileges**. There is no sandbox between them, so
"closed to third parties" can mean "not reachable through any reference we hand out" and "hard to
reach by accident", never "safe against a hostile AddOn". Things no design can close:

- **Shared widget methods.** Every frame of a type shares one method table
  (`GetFrameMetatable()` and siblings are on the wiki's API list [wiki]). Any AddOn can
  `hooksecurefunc` a method such as `SetPoint` on that table and see every call VaultUI makes.
- **Frames are discoverable.** `EnumerateFrames()` walks every frame [wiki], named frames are
  globals, and `GetMouseFoci()` returns what is under the cursor [Forever docs]. Unnamed frames
  are harder to find, not hidden.
- **SavedVariables are globals** (until `PrivateSavedVariables` is confirmed on Forever, section
  10). Any AddOn can read and write `VaultUIDB` after login.
- **Globals VaultUI reads at call time.** An AddOn that loads earlier can replace a global
  function before VaultUI caches it. Caching in locals at file load narrows this window; it cannot
  close it against an AddOn that loads first.
- **Identity can be spoofed** by deliberate code (section 2.2).

So the goal is: a stable, documented public surface; private internals that are unreachable by
reference; and accident-proofing (handles, read-only views, refusals with a clear message). This
is the same bar every WoW UI suite works to. Sold as "security", it would be a false promise.

## 2. Plugin identity: per-plugin capability handles

### 2.1 The pattern

Instead of one shared API object, each plugin asks the core for a **handle** that knows who it
belongs to:

```lua
-- In a plugin's first file
local addonName = ...
local vault = VaultUI.Register(addonName, { needs = { 1, 0 } })
if not vault then return end           -- the core refused (wrong version, bad name, ...)

vault.On("ThemeChanged", function(theme) ... end)   -- the core knows this is addonName's
```

Web mapping: this is the **object-capability** idea, close to how a browser extension gets a
`chrome.*` object filtered by its manifest permissions, or a scoped API token instead of an admin
key. The handle *is* the permission.

What the handle buys:

- **Attribution.** Every listener, hook and error is labelled with the plugin's name, so the
  error catcher can blame the right AddOn and a "Plugins" page can list what each one changed.
- **Cleanup.** Disabling a plugin at runtime removes everything registered through its handle.
- **Scoped data.** `vault.db` is that plugin's own slice of settings (section 10), with no path to
  other plugins' slices.
- **Per-version behaviour.** The core can return a handle shaped for the API level the plugin
  asked for (section 8).
- **Tamper containment.** A plugin that writes to or `rawset`s its handle only breaks itself.

Prior art: DaylightUI's `API.For(name)` returns such a handle (`me`) with `me.Paint`, `me.Hook`,
`me.Wrap` and settings calls; each plugin's errors carry its name (`DaylightUI/API.lua`, function
`API.For`; `DaylightUI/API.md`, "A plugin of your own") [read source]. One weakness there:
`API.For` accepts any name a caller passes.

### 2.2 Knowing who is calling

Lua has no built-in "caller identity". Options, weakest first:

| Method | How | Spoofable? |
|---|---|---|
| Self-declared name | The plugin passes a string. | Trivially. |
| Stack inspection | Parse `debugstack()` for `AddOns/<Folder>/` paths. DaylightUI does this (`Plugins.Caller` and `Plugins.Starter` in `DaylightUI/Plugins.lua`) to refuse profile deletion by plugins [read source]. | By deliberate code: `loadstring(code, "@Interface/AddOns/VaultUI/x.lua")` should make stack lines show a VaultUI path (standard Lua 5.1 chunk-name rule) [unverified in game]. Also costs a stack walk per check. |
| Taint attribution | `issecurevariable(tbl, key)` returns two values, `isSecure` and `taint`; the second names the AddOn that tainted `tbl[key]`. It only takes string (or number) keys, and for a key that is `nil` it reports the `__index` table's entry instead [wiki]. (corrected in verification) A table the plugin builds would carry its name. | Unknown; taint of an execution path can change hands as it touches other AddOns' values. Experimental only [unverified]. |
| Load-window binding | Accept `Register(name)` only while that AddOn's own files are running and only once per name (first claim wins). `C_AddOns.IsAddOnLoaded(name)` returns two booleans, `loadedOrLoading` and `loaded` [Forever docs]; during the AddOn's own main chunk they should be `true, false`. | Only by code that runs inside that AddOn's load window, which takes deliberate effort. [the `true, false` reading is unverified in game] |

Recommendation: load-window binding, plus a check that the AddOn declares the
`X-VaultUI-Plugin` field in its `.toc` (section 9), plus a cheap stack check for the error label.
Treat identity as **accountability** (who to blame, what to clean up), not as a security boundary.

## 3. Libraries: LibStub, CallbackHandler-1.0 and Ace3

### 3.1 LibStub: versioned embedded libraries

WoW has no package manager at runtime. AddOns **embed** copies of shared libraries in their own
folders, so a player can have ten copies of the same library on disk. LibStub decides which copy
runs [read source: `DaylightUI/Libs/LibStub/LibStub.lua`, public domain]:

- A library file calls `LibStub:NewLibrary("Name-1.0", minor)`. If a copy with the **same or
  higher minor** already registered, it returns `nil` and the file stops. Otherwise it returns the
  existing library table (or a new one) and the file **upgrades it in place**.
- Consumers call `LibStub("Name-1.0")` and get the single shared instance.
- The major version lives in the name (`-1.0`, `-3.0`); a breaking change means a new name.

Consequences: newest minor wins, whichever AddOn shipped it; a library must be written so a newer
file can upgrade an older live instance (state kept on the library table, functions replaced);
and everything in LibStub is **public** by design (`LibStub:IterateLibraries()` lists it all).

Web mapping: like npm deduplicating one package to a single hoisted copy per major version,
except the deduplication happens at runtime, in load order, and the newer copy patches the older
one's object in place.

Fit for VaultUI: right for VaultComponentsLib's embeddable parts and for third-party libraries
(LibSharedMedia-3.0 and so on). Wrong for VaultUI's private core, which must not be public.

### 3.2 CallbackHandler-1.0: the standard event emitter

[read source: `DaylightUI/Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua`, minor 8,
BSD-style licence by the Ace3 Development Team]

- `CallbackHandler:New(target)` adds `RegisterCallback`, `UnregisterCallback` and
  `UnregisterAllCallbacks` to `target` and returns a registry with `Fire(event, ...)`.
- Each listener is keyed by its owner (`self` or an "addonId" string): one callback per owner per
  event.
- Dispatch calls each listener through `securecallfunction`, so one failing listener does not
  stop the others. The wiki documents for `securecall` that an error goes to the global error
  handler and the call returns nothing. The wiki's `securecallfunction` page redirects to that same
  page, and the example on its `newproxy` page states that errors inside `securecallfunction` are
  forwarded to the global error handler [wiki: `securecall`, `newproxy`; not tested in game].
  (corrected in verification)
- `OnUsed` and `OnUnused` fire when an event gets its first listener or loses its last, so the
  owner can register the underlying game event lazily.
- Listeners added while `Fire` runs are queued until it finishes.
- No priorities, no return values, no cancellation, no filters.

Web mapping: Node's `EventEmitter` with one listener per owner. Good for an **event bus**; not
enough for filters or cancellable hooks (section 5).

### 3.3 Ace3

[read source: AceAddon-3.0 minor 13 in `Manners/Libs/`, AceDB-3.0 in `BigWigs/Libs/`, both
installed AddOns]

| Library | What it gives | Notes for VaultUI |
|---|---|---|
| AceAddon-3.0 | `NewAddon(name, mixins...)`, `:NewModule(name, ...)`, lifecycle methods `OnInitialize` (after the AddOn's files and saved variables load) and `OnEnable` (at `PLAYER_LOGIN`), runtime enable and disable of modules, mixins by "embedding" other libraries (AceEvent, AceHook, AceTimer). | Every AddOn and module is registered in a public table: `LibStub("AceAddon-3.0"):GetAddon(name)` returns it. Ace3 modules are therefore **public by construction**, the opposite of the brief's private core. |
| AceDB-3.0 | SavedVariables with profiles; data scopes `char`, `realm`, `class`, `race`, `faction`, `factionrealm`, `factionrealmregion` (in the code, missing from its header comment; corrected in verification), `locale`, `global`, `profile`; defaults that are not written to disk; `RegisterNamespace(name, defaults)` gives a module its own slice under `namespaces[name]`; callbacks `OnNewProfile`, `OnProfileChanged`, `OnProfileCopied`, `OnProfileReset`, `OnDatabaseShutdown`. | Battle-tested and a fine model for per-plugin settings. The returned database object is a plain mutable table. |
| AceConfig-3.0 | Declarative options tables (a schema of groups, toggles, ranges, selects) rendered by AceConfigDialog. | Web mapping: a JSON-schema form generator. |
| AceGUI-3.0 | The widget toolkit AceConfigDialog draws with. | Its look is Blizzard-like and hard to restyle. VaultUI must draw everything through VaultComponentsLib, so AceGUI and AceConfigDialog do not fit. |

When to use versus build your own:

| Need | Use Ace3 | Build own |
|---|---|---|
| Lifecycle and modules | Only if internals may be public. | Yes: a small kernel (section 12) keeps modules private and gives plugins handles. |
| Settings and profiles | AceDB-3.0 is a reasonable choice for storage, wrapped so plugins only see their slice. | DaylightUI and ElvUI both wrote their own profile layers on top of plain tables; owning it allows profile protection rules (section 10). |
| Options UI | No. | Yes, with VaultComponentsLib, possibly reading an AceConfig-style declarative table so authors have a familiar format. |
| Event bus | CallbackHandler-1.0 is enough for plain events. | A small own bus (an estimated 60 to 100 lines) can add priorities, attribution and error labels. |

Licensing: Ace3 and CallbackHandler-1.0 carry a BSD-style licence (the `LICENSE.txt` shipped in
`DaylightUI/Libs/CallbackHandler-1.0/`), so embedding them is allowed with the notice kept.

## 4. Prior art: how other suites do plugins

### 4.1 ElvUI

> **Source policy (ADR-0019):** ElvUI is off-limits to agents under its own terms. The ElvUI-derived facts in this section must be re-sourced (Blizzard's code, BlizzMove, MoveAny or DaylightUI) before any design relies on them.

[read source: `tukui-org/ElvUI` on GitHub, branch `main`: `ElvUI/Game/Shared/General/Initialize.lua`,
`.../General/Core.lua`, `ElvUI_Libraries/Game/Shared/LibElvUIPlugin-1.0/LibElvUIPlugin-1.0.lua`.
ElvUI's `.toc` lists Interface `16001` and a Forever title, so it ships for this client.]

- The core is an AceAddon. Its "engine" (core object, locales, private, profile and global
  defaults) is exported as the global `ElvUI`; plugins start with
  `local E, L, V, P, G = unpack(ElvUI)`. Everything, including every module, is public.
- Plugins create their own `E:NewModule(...)` and call `E:RegisterModule(name, initFn)`. If ElvUI
  has already initialized, the call runs at once; otherwise it is queued. (A "late registration
  replays" rule worth copying.)
- `LibElvUIPlugin-1.0`'s `RegisterPlugin(name, optionsCallback, isLib, version)` lists the plugin
  on a Plugins page and calls `optionsCallback` when the load-on-demand `ElvUI_Options` AddOn
  loads, so the plugin inserts its AceConfig tables into `E.Options.args`. It also exchanges
  plugin versions with group members over addon messages to flag outdated copies.
- Load functions run through `xpcall` with ElvUI's error handler.
- Cost of the model: plugins build on internals, and nothing marks which internals are stable,
  so any internal change can break a plugin. There is no promised API surface.

### 4.2 DaylightUI

[read source: `DaylightUI/API.md`, `API.lua`, `Plugins.lua`, `Core.lua` in the local fork]

- A promised API, `DaylightUI.API`, with `API.major` and `API.minor`. Minor goes up when calls are
  added; major only when a promise changes. A plugin declares `needs = { major, minor }` and is
  switched off with one chat line if the installed core is too old.
- `API.For(name)` handles (2.1); `me.Paint(kind, fn, { owns = {...} })` lets a plugin restyle a
  part of a frame and "claim" sub-parts so the core stops styling them (a style-claim design
  worth studying for VaultUI's styling hooks).
- `me.Hook` (after) and `me.Wrap` (around) work only on DaylightUI's own tables, never on frames
  or Blizzard tables; a wrap that errors falls back to the original function; errors carry the
  plugin's name.
- Internals are **open but unpromised**: any plugin may call or hook the core's tables, warned
  that they can change in any update. One area is closed: a plugin may add a profile but never
  replace or delete one, enforced by stack inspection.
- Naming rules (Title suffix "(DaylightUI Plugin)"), a Plugins page with a per-plugin switch, and
  `/dui plugintime` timing of every plugin call.
- The error path (`DUI.SafeCall`, `SafeCallAs`) uses `xpcall`, appends `debugstack` only the first
  time an error is seen, rate-limits repeats (1st, 10th, 100th, 1000th), keeps a session log, and
  passes secret error values through without calling `tostring` on them.

Lessons: copy the promise (API levels, `needs`), the handles, the fallback-on-error wrap, the
error labelling and rate limiting, the replay of past events to late listeners, and the profile
protection. Do **not** copy "internals are open": the brief wants them closed, and open internals
turn every function into an API that plugins depend on (Hyrum's law).

### 4.3 BigWigs: a manifest in the `.toc`

[read source: installed `BigWigs/Loader.lua` lines 990 to 1027, `BigWigs_Forever/BigWigs_Forever.toc`
(Interface `16001`). (corrected in verification: the `BigWigs_MidnightLairs.toc` cited before is a
retail module, Interface `120200, 120105, 120107`, not a Forever one.)]

Boss modules are separate `LoadOnDemand` AddOns. Each declares custom `.toc` fields such as
`X-BigWigs-LoadOn-InstanceId`, `X-BigWigs-LoadOn-CoreEnabled` and `X-BigWigs-Minimum`. At login the
loader walks every installed AddOn by index, reads those fields with
`C_AddOns.GetAddOnMetadata`, and so knows which module to load when its instance is entered.
This proves that
custom `X-` fields of AddOns that are **not loaded yet** are readable, which is what a VaultUI
plugin manifest needs (section 9).

### 4.4 WeakAuras: user code in a sandbox

Covered in section 11.

## 5. Hook system designs

### 5.1 Two different things are both called "hooks"

1. **Hooking Blizzard's code**: `hooksecurefunc(tbl, "Name", fn)` and `frame:HookScript("OnShow",
   fn)`. These are post-hooks: they run after the original with the same arguments, their return
   values are discarded, they cannot be removed until a reload, and they are the only safe way to
   follow Blizzard functions that do protected work [wiki: `hooksecurefunc`]. `hooksecurefunc`
   also replaces the function reference, so code that saved the old reference earlier (an XML
   `function="..."` handler, for example) never calls the hook [wiki].
2. **VaultUI's own hook points**: named places in VaultUI's code where plugins may add behaviour.
   This is an application-level design, like WordPress's hooks.

Rule: only the VaultUI kernel touches Blizzard functions (once, centrally) and republishes what it
learns as VaultUI events. Plugins never need `hooksecurefunc` on Blizzard code for anything VaultUI
already follows, so the same Blizzard function is not hooked thirty times.

### 5.2 A menu of hook kinds

| Kind | What it does | Web or other analogue | Example hook point in VaultUI |
|---|---|---|---|
| Event (action) | Tells listeners something happened. No return value. | DOM `dispatchEvent`, Node `EventEmitter`, WordPress `do_action` | `ThemeChanged`, `FrameCreated`, `ProfileChanged` |
| Filter | Passes a value through every listener; each may return a changed value. | WordPress `apply_filters`, a reducer chain | `theme.tokens`, `tooltip.lines`, `unitframe.nameText` |
| Cancellable pre-hook | Runs before an operation; any listener may veto it. | DOM `preventDefault()` | `mover.beforeReset` (use rarely) |
| Post-hook | Runs after an operation with its inputs and result. | `addEventListener` on a "done" event | `frame.afterStyle` |
| Around (middleware) | Receives the original as `next` and decides whether and how to call it. | Express or Koa middleware | `layout.position` (rare, powerful, risky) |
| Slot | The core creates a container at a named place; plugins draw inside it. | Vue named slots, React `children` or portals, WordPress widget areas | `unitframe.player.overlay`, `options.page.<id>.footer` |
| Stand-in (replace) | A plugin takes over drawing a whole piece; the core's version turns off. | Dependency injection | DaylightUI's `me.StandIn("player")` |
| Style claim | A plugin claims sub-parts of a frame; the core stops styling those parts. | CSS specificity or `!important`, but explicit | DaylightUI's `Paint(..., { owns = {...} })` |

For a styling-first suite, **filters, slots and style claims** carry most of the weight: the
theme is a filtered value, extra visuals go in slots, and a plugin that restyles a part claims it.

### 5.3 Ordering: priorities

WordPress's model is a good default: an integer priority, **lower runs earlier**, default 10, and
callbacks with the same priority run in the order they were added [official docs:
developer.wordpress.org `add_filter`]. Keep the list sorted at registration time (rare), never at
dispatch time (frequent). For VaultUI: first-party features register at the default; a plugin
that must run after them picks a higher number.

### 5.4 Cancellation

Let a pre-hook return `false` (or call `event:Cancel()`) to veto. Guard it:

- Only hook points declared `cancellable = true` accept a veto; others ignore the return value.
- Never cancellable: anything about saving or deleting the player's data, combat-safety queues,
  error reporting, and the kernel's own lifecycle.
- Log who cancelled, so "my reset button does nothing" is debuggable.

### 5.5 Declared hook points, not "hook any function"

DaylightUI lets plugins wrap any function in its own tables. That makes every internal function a
de facto public API: renaming one breaks plugins (Hyrum's law). For VaultUI, whose brief asks for
closed private APIs, hook points are **declared** by their owner through its handle:

```lua
-- In the first-party unit frame feature, registered internally under the reserved name "unitframe"
local nameText = vault.DefineHook("nameText", { kind = "filter", since = "1.0",
  args = "text (may be secret), unit, frame" })        -- full name: "unitframe.nameText"
```

Each declared point has a name (prefixed with its owner's name, so `NeonBars.barColor` can never
clash with `unitframe.nameText`), a kind, the API version it appeared in, documented arguments
and which of them may hold **secret values**. A plugin can only attach to a declared name; an
unknown name is refused with a clear message. Third-party plugins can declare hook points of their
own the same way, so plugins can extend each other. The list of points is generated into the
plugin author docs, and removing one is a breaking change (section 8).

### 5.6 Rules that keep hooks safe in WoW

- **Combat lockdown.** Protected frames cannot be moved, shown, hidden or resized from AddOn code
  in combat [wiki: Secure Execution and Tainting]. A hook point that lets plugins change layout
  must run its listeners out of combat, or the kernel must queue the change until
  `PLAYER_REGEN_ENABLED`.
- **Secret values.** In Midnight-era clients many combat values are secret. AddOn (tainted) code
  may store them, pass them to functions, concatenate them and use them in `string.format`, but
  may not compare them, test them as booleans (except for non-boolean types), do arithmetic, use
  `#`, index them or use them as table keys; a forbidden operation is an immediate Lua error
  [wiki: Secret Values]. `issecretvalue(v)` tests one [Forever docs]. Hook payloads must say which
  fields can be secret, and filters should pass such values through untouched unless they only
  concatenate or format them.
- **Hot paths.** No per-frame (`OnUpdate`) hook points. Hooks fire on change, not on every tick
  (section 7).
- **Re-entrancy.** A listener may fire another event. Iterate over a snapshot of the listener
  list, as Blizzard's `CallbackRegistryMixin` does by deferring changes while an event runs
  [Forever source: `Blizzard_SharedXMLBase/CallbackRegistry.lua`].

## 6. Error isolation

Goal: a bug in one plugin never stops VaultUI or other plugins, and the error reaches the error
catcher labelled with the right plugin.

### 6.1 The tools

| Tool | Behaviour | Basis |
|---|---|---|
| `pcall(fn, ...)` | Calls `fn`; returns `false, err` on error. The stack is lost by the time you see `err`. | Lua 5.1 |
| `xpcall(fn, handler, ...)` | Same, but `handler(err)` runs **at the point of the error**, where `debugstack()` still shows the real stack. WoW's `xpcall` accepts extra arguments for `fn` (stock Lua 5.1's does not), so no wrapper closure is needed. | [wiki: `xpcall`] |
| `geterrorhandler()` | Returns the current global error handler (Blizzard's error frame, or whatever an error-catcher AddOn installed). | [wiki] |
| `securecall(fn, ...)` | Calls without spreading taint to the caller; an error triggers the default error handler and the call returns nothing. | [wiki: `securecall`] |
| `securecallfunction(fn, ...)` | As `securecall`, without the global-name lookup. Used by CallbackHandler-1.0 and Blizzard's `CallbackRegistryMixin` for each listener. | [wiki], [read source] |
| `secureexecuterange(tbl, fn, ...)` | Calls `fn(key, value, ...)` for each pair; per the wiki, errors inside are **discarded** and do not stop the loop. Blizzard's `CallbackRegistryMixin` calls `securecallfunction` inside it for each listener, presumably so errors still get reported. | [wiki], [Forever source] |
| `securecallmethod(obj, "Method", ...)` | Calls a method looked up with raw access behind a "secure call barrier": neither errors nor taint propagate to the caller. | [Forever docs: `FrameScriptDocumentation.lua`] |

The secure variants exist to keep **Blizzard's** execution clean. VaultUI's code is always tainted
(it is an AddOn), so their taint barrier buys little between VaultUI and its plugins. What VaultUI
needs is attribution, which is `xpcall` with its own handler.

### 6.2 The recommended wrapper

```lua
-- Kernel/Errors.lua (private). One handler per plugin, built once at registration.
local _, ns = ...
local Errors = {}
ns.Errors = Errors
local geterrorhandler, debugstack, tostring = geterrorhandler, debugstack, tostring
local REPORT_AT = { [1] = true, [10] = true, [100] = true, [1000] = true }

function Errors.HandlerFor(record)            -- record: the plugin's private record
  return function(err)
    record.errors = record.errors + 1
    ns.Kernel.NoteFailure(record)             -- circuit breaker, see below
    if issecretvalue(err) then return err end -- never call tostring on a secret
    if REPORT_AT[record.errors] then
      local text = record.name .. ": " .. tostring(err)
      if record.errors == 1 then text = text .. "\n" .. debugstack(2) end
      geterrorhandler()(text)                 -- looked up now: the catcher may load after us
    end
    return err
  end
end

-- Calling a plugin's listener (no closure created per call):
local ok, result = xpcall(entry.fn, entry.onError, a, b, c)
```

This sketch counts all of a plugin's errors together; a real version counts per message, as
DaylightUI does, so a second, different bug is still reported the first time it happens.

Behaviour rules:

- **Rate-limit repeats.** An error in a handler that runs every event can fire thousands of times
  a minute. Report the first, then the 10th, 100th and 1000th (DaylightUI's rule), and capture
  `debugstack` only the first time, because walking the stack is slow [read source:
  `DaylightUI/Core.lua`, `withStack` and `report`].
- **Circuit breaker.** After N errors in M seconds from one plugin, detach that plugin's hooks for
  the session and say so once in chat and in the error catcher. The player keeps a working UI.
- **Filters fail closed to the previous value.** If a filter errors, pass the value it received
  through unchanged.
- **Around hooks fall back to the original.** If a wrapper errors before calling `next`, call the
  original so the frame still works (DaylightUI's `me.Wrap` does this).
- **Errors in VaultUI's own original function are VaultUI's**, never blamed on the wrapper around
  it.
- **Secret error values.** An error value can itself be secret; calling `tostring` on it may
  error, so pass it through as is (DaylightUI does this) [read source]. [unverified in Forever
  docs which errors produce secret messages]
- **Measure while you are at it.** The same wrapper is the natural place to time plugin calls with
  `debugprofilestop()` when a profiling mode is on, as DaylightUI's `/dui plugintime` does.
  `C_AddOnProfiler.MeasureCall(fn, ...)` and `GetAddOnMetric` also exist in Forever [Forever docs].

### 6.3 Link to the error catcher

The error catcher (deliverable 3) installs the global handler with `seterrorhandler`. Because
VaultUI calls `geterrorhandler()` at error time, it needs no direct dependency on the catcher, and
the catcher keeps working with or without VaultUI. The plugin-name prefix ("MyPlugin: ...") lets
the catcher group errors by plugin; a structured side channel (for example an event the catcher
listens to) can carry the plugin name and API version too. Details belong in the error-catcher
research.

## 7. Performance of hook dispatch in Lua 5.1

### 7.1 What costs what

A rough micro-benchmark I ran locally [measured: LuaJIT 2.1 with the JIT off, `luajit -joff`, 2
million calls each; WoW's VM is a modified PUC Lua 5.1 interpreter, so absolute numbers do not
carry over, only the ratios]:

| Operation | ns per call |
|---|---|
| direct call `fn(v, 1, 2)` | 7.7 |
| `pcall(fn, v, 1, 2)` | 8.4 |
| `xpcall(fn, handler, v, 1, 2)` | 9.5 |
| `xpcall(function() return fn(v, 1, 2) end, handler)` (closure per call) | 33.0 |
| packing varargs into a table, `{...}`, per call | 55.9 |
| `select("#", ...)` per call | 12.5 |
| empty hook point: one table lookup and a `nil` check | 4.1 |

Lessons:

- Protected calls are cheap. Wrapping each listener in `xpcall` costs little.
- **Allocation is what hurts**: creating a closure or a table per dispatch costs 4 to 7 times a
  call and leaves garbage for the collector, which shows up as frame-time spikes. Build error
  handlers once per listener, pass arguments through as explicit parameters or `...`, and never
  pack them.
- A hook point nobody listens to must cost one table lookup.

### 7.2 Dispatch rules

- Store listeners in **arrays** and loop with a numeric `for i = 1, #list`; avoid `pairs` on hash
  tables in hot code.
- **Copy-on-write lists**: adding or removing a listener builds a new array and swaps it in; a
  dispatch in progress keeps iterating the old one. Registration is rare, dispatch is frequent.
- Cache globals in file-level locals (`local xpcall = xpcall`).
- Fire on **change**, not per frame. No hook points inside `OnUpdate`, per-pixel animation steps,
  or per-aura loops; offer "after update" events with the whole changed set instead.
- Coalesce bursts: `UNIT_AURA`, nameplate and roster events can arrive many times a frame. Batch
  them to the next frame (`C_Timer.After(0, ...)`) and fire one VaultUI event.

### 7.3 Budgets and measurement

- Forever's API documentation includes `GetScriptBucketThrottleLimits()`, whose fields
  (`luaScriptBucketThrottleMaxMsPerSecondNormal`, `...Restricted`, `...MaxMsBurstNormal`,
  `...BurstRestricted`) suggest the client limits AddOn script time per second, more tightly under
  restrictions [Forever docs]. What happens when the limit is hit is **unverified**. Treat it as a
  real budget: a suite with "hooks everywhere" must stay lean in combat.
- `C_AddOnProfiler` (`GetAddOnMetric`, `GetTopKAddOnsForMetric`, `MeasureCall`) exists in Forever
  [Forever docs]. It measures per AddOn, so a plugin that is its own AddOn is measured on its own;
  code VaultUI runs on a plugin's behalf is billed to VaultUI unless VaultUI times it itself.
- Build a `/vault perf` mode that times each plugin's callbacks with `debugprofilestop()` only
  while it is on, as DaylightUI's `/dui plugintime` does.

## 8. API versioning and deprecation

### 8.1 API levels

Use two numbers for the **plugin API**, separate from the AddOn's release version:

- `major`: goes up only when something promised changes or disappears.
- `minor`: goes up when something is added (a call, a hook point, a payload field).

A plugin states what it was written against: `VaultUI.Register(name, { needs = { 1, 4 } })`. The
kernel accepts it when `major` is equal and the installed `minor` is at least 4; otherwise it
refuses with one chat line ("MyPlugin needs VaultUI API 1.4; you have 1.2. Update VaultUI.") and
the plugin's code stops at `if not vault then return end`. This is DaylightUI's scheme
(`API.major`, `API.minor`, `needs`) [read source: `DaylightUI/API.md`, "The promise"], and it maps
onto semantic versioning's major and minor rules (semver.org). Patch-level fixes do not change the
API level.

Web mapping: `needs` is a `peerDependencies` range (`^1.4.0`) checked at runtime instead of at
install time.

### 8.2 Feature detection

Also offer `VaultUI.Has("hook:unitframe.nameText")` or `VaultUI.Has("slot:options.footer")`, so a
plugin can use something optional without raising its `needs`. Web mapping: feature detection
(`"IntersectionObserver" in window`) rather than browser sniffing.

### 8.3 Deprecation

- A deprecated call keeps working until the next major.
- Each deprecated entry is recorded in one table (`since`, `replacement`, `removeIn`). The first
  time a plugin uses it in a session, developer mode prints one line naming the plugin and the
  replacement; the Plugins page shows "uses 2 deprecated calls".
- Because every plugin has its own handle, the kernel can give an old plugin an **adapter**: a
  handle built for the API level it asked for, translating old payload shapes to new ones. This
  is how web APIs pin behaviour to a version per client (Stripe's dated API versions are the
  well-known example). It keeps old plugins working through internal changes without keeping old
  code paths everywhere.
- Generate the plugin author documentation from the same tables (hook point definitions, public
  functions with `since`), so docs and code cannot drift.

### 8.4 Manifest-level version

Put the API level in the plugin's `.toc` as well (`## X-VaultUI-API: 1.4`, section 9). The kernel
can then warn about an incompatible **load-on-demand** plugin before loading it, and list it on the
Plugins page with the reason.

## 9. Plugin manifests, load order and lifecycle

### 9.1 What the `.toc` can say

[wiki: TOC format; Forever docs: `C_AddOns`]

| Directive | Meaning | Use for VaultUI plugins |
|---|---|---|
| `## Dependencies: VaultUI` (aliases `RequiredDeps`, any word starting `Dep`) | Must load first; without it the plugin does not load. | Plugins that cannot work without VaultUI. |
| `## OptionalDeps: VaultUI` | Load first if present. | AddOns that only add VaultUI support (they work alone too). |
| `## LoadOnDemand: 1` | Loads only when `C_AddOns.LoadAddOn(name)` is called. | Heavy or situational plugins; the kernel decides when. |
| `## LoadWith: VaultUI` | Load right after VaultUI loads; also implies load-on-demand. | A plugin that should never load without VaultUI and never error about it. |
| `## LoadManagers: ...` | Becomes load-on-demand if one of these AddOns is present. | Rarely needed. |
| `## SavedVariables`, `## SavedVariablesPerCharacter` | The plugin's own saved globals. | Section 10. |
| `## Category`, `## Group` | Heading and grouping in the AddOn List. | One "VaultUI" heading; DaylightUI found the game only reads `Category` from the AddOn at the top of a group [read source: `DaylightUI/API.md`]. |
| `## X-Anything: value` | Custom metadata, readable with `C_AddOns.GetAddOnMetadata(nameOrIndex, "X-Anything")`. The wiki lists `Title`, `Notes`, `Author`, `Version` and `X-` fields as readable, but that list is incomplete: Forever's own AddOn List reads `Group` and `Category`, and its AddOn compartment reads `AddonCompartmentFunc`, with the same call [Forever source: `Blizzard_AddOnList/AddonList.lua`, `Blizzard_Minimap/Mainline/AddonCompartment.lua`], and DaylightUI's Plugins page (AddOn code) reads `Category` and `Group` [read source: `DaylightUI/Plugins.lua`]. (corrected in verification) | The VaultUI plugin manifest. |
| `## AllowAddOnTableAccess: 1` | Exposes the AddOn's namespace to everyone. | Never for VaultUI's core (1.1). |

A proposed manifest (the field names are suggestions for an ADR):

```text
## Interface: 16001
## Title: Neon Bars (VaultUI plugin)
## Dependencies: VaultUI
## Category: VaultUI
## X-VaultUI-Plugin: 1
## X-VaultUI-API: 1.4
## X-VaultUI-Load: login
## X-VaultUI-Hooks: unitframe.nameText, slot:unitframe.player.overlay
```

- `X-VaultUI-Plugin` marks the AddOn as a plugin, so the kernel can list every installed plugin,
  enabled or not, by walking `C_AddOns.GetNumAddOns()` and reading the field. BigWigs does exactly
  this with its `X-BigWigs-LoadOn-*` fields, which proves the fields of not-yet-loaded AddOns are
  readable [read source: `BigWigs/Loader.lua`].
- `X-VaultUI-Load` lets the kernel load load-on-demand plugins at the right moment: `login`,
  `options` (when the options window opens), or a feature name.
- `X-VaultUI-Hooks` is optional documentation for a Plugins page ("changes the player frame's
  name text"); the real list comes from what the handle registers.

### 9.2 Load order facts

[wiki: AddOn loading process, Saving variables between game sessions]

- Blizzard's AddOns load first, then other AddOns in alphabetical order, unless dependencies or
  load-on-demand change that.
- Inside an AddOn, files run in `.toc` order. Saved variables load **after the last file** (unless
  `LoadSavedVariablesFirst: 1`), then `ADDON_LOADED(name)` fires. That event is the earliest
  moment an AddOn may read its saved variables.
- `PLAYER_LOGIN` fires once all non-load-on-demand AddOns have loaded; then
  `PLAYER_ENTERING_WORLD(isInitialLogin, isReloadingUi)` [Forever docs] on every loading screen.
- A load-on-demand AddOn can load at any time, **after** `PLAYER_LOGIN` has already fired, so it
  must never wait for that event.
- On logout or reload: `PLAYER_LOGOUT`, then `ADDONS_UNLOADING(closingClient)` [Forever docs]
  once for all AddOns; saved variables are written after that. A crash or Alt-F4 writes nothing.
  (The wiki states this order but flags those lines as needing a citation [wiki].)
- `SAVED_VARIABLES_TOO_LARGE(addOnName)` exists [Forever docs]: the client ran out of memory
  loading that AddOn's saved variables.

### 9.3 Plugin lifecycle

```text
 file load ──► Register(...)           handle issued (load window only)
     │
 ADDON_LOADED(plugin) and kernel DB ready ──► OnInit(handle)      settings readable
     │
 kernel ready (after PLAYER_LOGIN, services built) ──► OnEnable(handle)
     │                                         a plugin that registers later gets OnEnable at once
     ├──► OnProfileChanged(handle)
     ├──► OnDisable(handle)    runtime switch-off: kernel removes every hook, listener and slot
     │                          the handle registered; plugin hides its own frames
     └──► Failed               circuit breaker tripped (section 6)
```

Rules:

- **Replay for late arrivals.** "Ready" is a state, not only an event: anything that registers
  after it runs immediately (ElvUI's `E:RegisterModule`, DaylightUI's `FrameMade` replay)
  [read source]. Web mapping: jQuery's `$(fn)` runs `fn` even after the DOM is ready, unlike a
  plain `DOMContentLoaded` listener.
- **Lua cannot unload code.** "Disable" means unregister everything and hide frames. A full off
  needs `C_AddOns.DisableAddOn(name)` and a reload; say so in the UI.
- **Combat.** Enabling or disabling something that touches protected frames during combat
  (`InCombatLockdown()` is true [Forever docs]) waits for `PLAYER_REGEN_ENABLED`.
- **Each lifecycle call runs in the error wrapper** (section 6), so a broken `OnEnable` marks that
  plugin failed and the rest of the UI still builds.

## 10. Saved variables per plugin

### 10.1 Who owns the data

| Model | How | Pros | Cons |
|---|---|---|---|
| A. Plugin's own SavedVariables | The plugin lists `## SavedVariables: NeonBarsDB` and manages it. | The client owns the separation; data survives VaultUI updates; no coordination. | VaultUI profiles, export and import do not include it unless the plugin cooperates; every plugin re-implements profiles. |
| B. A slice of VaultUI's database | `vault.db` is `VaultUIDB.profiles[current].plugins["NeonBars"]` (plus `global` and per-character slices), created from defaults the plugin declares. Like AceDB-3.0's `RegisterNamespace` or DaylightUI's `me.AddDefaults` [read source]. | One profile system; profile switch, copy, reset, export and import cover plugins automatically; the handle only ever sees its own slice. | Data stays behind when a plugin is uninstalled (show orphans with a "clean up" button); a plugin bug can bloat VaultUI's file. |

Recommendation: **B for settings that are part of the player's look** (they belong in profiles
and in shared profile strings), **A for a plugin's own bulk data** (caches, logs, history), which
should never travel inside a profile string.

### 10.2 Rules worth adopting

- The handle exposes `vault.db.profile`, `vault.db.char`, `vault.db.global`, all scoped to that
  plugin. No API returns the whole `VaultUIDB` or another plugin's slice.
- **Profiles belong to the player.** A plugin may add a profile, never replace or delete one
  (DaylightUI's rule [read source: `DaylightUI/API.md`, "Daylight UI's internals"]).
- Each slice carries a `schema` number and the plugin supplies migrations, run once at `OnInit`.
- Defaults are not written to disk (AceDB-style metatable fall-through), which keeps files small
  and lets changed defaults reach players who never touched a setting.

### 10.3 Can the database itself be private?

Today: **no, not fully.** Saved variables are globals, so any AddOn can read and write `VaultUIDB`
after `ADDON_LOADED` [wiki: Saving variables].

- **`## PrivateSavedVariables: 1`** loads an AddOn's saved variables into its namespace table
  instead of `_G`. warcraft.wiki.gg marks it as supported from retail patch 12.2.0 [wiki: TOC
  format]. Forever is its own branch (build 1.60.1); none of Forever's Blizzard `.toc` files use
  the directive [Forever source], so **whether Forever honours it is unverified**. Worth a
  ten-minute test (a test AddOn with the directive, then `/dump TestDB` and a look at `ns`); if it
  works, it is the clean answer and belongs in an ADR.
- **The "take it local" trick.** The wiki notes saved variables live in `_G`, and that an AddOn can
  move a value into a local at `ADDON_LOADED` and put it back before logout [wiki]. Moving
  `VaultUIDB` into a local and clearing the global hides it from other AddOns for the session.
  **Risky:** if the restore at `PLAYER_LOGOUT`/`ADDONS_UNLOADING` fails for any reason, the client
  saves `nil` and the player loses every profile. Not recommended unless backed by a second
  restore path and a backup slot; the gain (stopping casual reads) is small.

## 11. User-supplied Lua (actions as strings)

The brief floats letting a styling AddOn pass "raw Lua" as a component's action. This section
explains why to accept **functions**, not strings.

### 11.1 How WeakAuras runs user code

[read source: `WeakAuras2/WeakAuras/AuraEnvironment.lua` on GitHub, GPL-2.0, summarized only]

- User code is compiled with `loadstring(code, chunkName)` and the result is given a custom
  environment with `setfenv(fn, env)`, so its global reads and writes go to `env`, not `_G`.
  Compiled functions are cached by their source text.
- `env` is a table whose `__index` forwards to `_G` **except** for a blocklist: functions that
  could escape the sandbox (`getfenv`, `setfenv`, `loadstring`, `pcall`, `xpcall`, `securecall`),
  money, mail and trade functions, macro editing, guild disbanding, `RunScript`, slash command
  tables, the chat frame, widget metatable getters, and WeakAuras' own saved variables. Writes to
  existing globals are warned about. `__metatable = false` hides the environment's metatable.
- WeakAuras' own API is handed to user code through a read-only wrapper.

### 11.2 Why raw Lua strings through an API are a bad idea for VaultUI

| Risk | Detail |
|---|---|
| Code execution from shared strings | Imported profiles are shared as text. A string that becomes code runs with full AddOn powers. Real incidents: players lost gold to malicious WeakAuras imports, in one case through a loophole in the mail block (Kaspersky, Wowhead and Mein-MMO reports in Sources). |
| Blocklists leak | A blocklist must name every dangerous thing; one miss is an escape. Any reachable object can lead to others (a frame's parent, a library's internals), and functions keep their original environment, so handing user code any VaultUI function hands it that function's reach [wiki: `loadstring`, "Protecting the global environment"]. |
| Blame lands on VaultUI | Compiled code runs in VaultUI's call stack: its errors, its taint and its slowness show as VaultUI's, not the author's. |
| Taint | `setfenv` called by AddOn code permanently taints the function it changes [wiki: `setfenv`]. Harmless for VaultUI's own code (already tainted) but one more reason it must never touch Blizzard functions. |
| Secret values | User code that compares a secret combat value errors in combat; VaultUI cannot fix that code for the user. |
| Support and review | Nobody can review what players paste. |

There is no gain to weigh against this for AddOn authors: an AddOn **already is** Lua. A styling
AddOn passes a function, which is safer, faster (compiled once with the AddOn), debuggable (real
file and line in errors) and attributable:

```lua
-- Illustrative props only; the component API itself is designed in the components research.
Vault.Button(parent, {
  label = "Open notes",
  trigger = "click",                    -- which script handler fires the action
  action = function(button) myNotesWindow:Show() end,
})
```

Web mapping: `addEventListener("click", fn)` instead of the HTML attribute string
`onclick="..."`, and the same reason `eval` is avoided.

### 11.3 What to offer players instead

Players who click options, not write code, need **declarative actions**: data that names a
command from a registry VaultUI and plugins fill.

```lua
action = { command = "vault.toggle", args = { "bags" } }   -- saved in a profile as plain data
```

- The command registry is an **allowlist**: only registered commands run, each with checked
  arguments. The opposite of WeakAuras' blocklist.
- Plugins add commands through their handle (`vault.Command("neon.pulse", fn)`), so a profile
  string can refer to them without carrying code.
- This matches the brief's "action system" in the Tailwind spirit: small named building blocks
  combined in data.

If a "custom code" box is ever wanted for power users, make it a separate, opt-in feature:
off by default, an allowlist environment rather than a blocklist, imported code never runs until
the player has seen it and switched it on, and errors labelled as "custom code in profile X".
Verdict: **not for version 1**.

## 12. Recommended architecture for VaultUI

A sketch for the plan and the ADRs, not a final design. All code below is original illustration.

### 12.1 Layers

```text
VaultUI (one AddOn folder; private namespace ns)
├── Kernel      small, no UI: plugin registry, handles, error boundary, API level, lifecycle
├── Services    built on the kernel; each has a private side and a thin public face on handles
│   ├── Events      event bus: VaultUI events, game events republished once, plugin events
│   ├── Hooks       declared hook points: filters, actions, slots, style claims
│   ├── DB          profiles, per-plugin slices, migrations, profile protection
│   ├── Commands    allowlisted actions for profiles and components (section 11)
│   ├── Theme       design tokens (colors, gradients, textures, motion) as filtered values
│   ├── Movers      move and lock any frame, with a combat-safe queue
│   └── UI          the bridge to VaultComponentsLib
├── Features    first-party plugins (unit frames, bars, skins...) that use handles only
└── Public      the one global, VaultUI: a sealed proxy with Register, Version, Has, Each

VaultUI_Options (load-on-demand AddOn, same release package)   uses the public API only
Third-party plugins (separate AddOns)                          use the public API only
```

Where first-party features live is a trade-off for an ADR:

| Option | Pros | Cons |
|---|---|---|
| Inside the VaultUI folder, each feature registering through `Kernel.RegisterInternal(name)` and getting the same handle type as third parties | One AddOn; simple load order; features can be switched off in VaultUI's own settings. | A feature file *could* reach into `ns`; needs a lint rule ("feature files only call the handle"). All code is loaded even when a feature is off (it just is not built). |
| Separate AddOns in the same release (`VaultUI_UnitFrames`...), like DaylightUI's modules or ElvUI's `ElvUI_Options` | True dogfooding: they cannot see `ns`, so the public API must be good enough; can be load-on-demand and switched off in the AddOn list. | More folders; anything a feature needs privately must become a kernel service with a public-safe face. |

Recommendation: services and small features inside VaultUI; the options UI and large optional
features as load-on-demand AddOns in the same package. Either way, **features use only handles**.
When a first-party feature needs something the handle does not offer, that is a signal to add a
service or a hook point, not to open a back door. No plugin, first-party included, gets the
powers that stay in the kernel (replacing or deleting profiles, the raw database, hooking
Blizzard code, other plugins' records).

### 12.2 Public and private surfaces

| Surface | Reachable by | Contents | Stability |
|---|---|---|---|
| Global `VaultUI` | Every AddOn | `Register`, `Version`, `Has`, `Each` | Promised (API level) |
| A plugin's handle | The plugin that registered | `On`, `Fire` (own `PluginName:*` events only), `DefineHook` (own `PluginName.*` points only), `AddFilter`, `AddAction`, `Slot`, `Claim`, `Command`, `db`, mover and UI helpers | Promised per API level; adapters for old levels |
| Declared hook points and events | Through handles | Names, payloads, which fields can be secret | Promised; generated into the author docs |
| Kernel and service internals | VaultUI's own files through `ns` | Plugin records, database root, profile replace and delete, Blizzard hooks, error records | Private; may change in any release |
| VaultComponentsLib | Every AddOn | Components and their props | Its own versioning |

Plugins may fire events only under their own name (`"NeonBars:PulseStarted"`), so other plugins
can listen to them, but no plugin can fake a VaultUI event such as `ProfileChanged`.

### 12.3 Kernel: registration and handles

```lua
-- VaultUI/Kernel/Kernel.lua (first kernel file; private)
local _, ns = ...
local Kernel = { API_MAJOR = 1, API_MINOR = 0, Public = {} }
ns.Kernel = Kernel

local plugins = {}                       -- name -> private record; never handed out

local function refuse(name, why)
  print(("VaultUI: %s is not loaded as a plugin: %s"):format(tostring(name), why))
end

local function compatible(needs)
  return type(needs) == "table" and needs[1] == Kernel.API_MAJOR
    and (needs[2] or 0) <= Kernel.API_MINOR
end

function Kernel.Public.Register(name, opts)
  opts = opts or {}
  if type(name) ~= "string" or not C_AddOns.DoesAddOnExist(name) then
    return refuse(name, "pass your AddOn's folder name: local name = ...")
  end
  if plugins[name] then return refuse(name, "that name is already registered") end
  local loading, loaded = C_AddOns.IsAddOnLoaded(name)
  if not loading or loaded then return refuse(name, "register while your files load") end
  if not C_AddOns.GetAddOnMetadata(name, "X-VaultUI-Plugin") then
    return refuse(name, "add ## X-VaultUI-Plugin: 1 to your .toc")
  end
  if not compatible(opts.needs) then return refuse(name, "needs another VaultUI API level") end
  local record = { name = name, owned = {}, errors = 0 }
  plugins[name] = record
  return Kernel.NewHandle(record)
end
```

`refuse` prints and returns nothing, so `Register` returns `nil` and the plugin stops at
`if not vault then return end`. The `IsAddOnLoaded` reading of `true, false` during the plugin's
own load is the assumption flagged in 2.2.

`Kernel.RegisterInternal(name, opts)` (not shown) issues the same handle type to first-party
features inside the VaultUI folder, skipping the load-window and manifest checks. Its names
(`unitframe`, `actionbar`, ...) are reserved, so `Register` refuses them.

```lua
-- VaultUI/Kernel/Handle.lua (private; loaded after Errors, Hooks, Events)
local _, ns = ...
local Kernel, Hooks, Events, Errors = ns.Kernel, ns.Hooks, ns.Events, ns.Errors

function Kernel.NewHandle(record)
  record.onError = Errors.HandlerFor(record)   -- built once, reused for every call
  local h = { name = record.name }
  function h.On(event, fn) return Events.Listen(record, event, fn) end
  function h.Fire(event, ...) return Events.FireAs(record, event, ...) end
  function h.AddFilter(point, fn, priority) return Hooks.Add(record, point, "filter", fn, priority) end
  function h.AddAction(point, fn, priority) return Hooks.Add(record, point, "action", fn, priority) end
  function h.Slot(point, build) return Hooks.Add(record, point, "slot", build) end
  function h.DefineHook(short, def) return Hooks.Define(record, short, def) end
  function h.Off(token) return Hooks.Remove(record, token) end
  record.handle = h                     -- the kernel fills h.db before calling OnInit
  return ns.Sealed(h)                   -- read-only view (section 1.4)
end
```

Lua note for a JavaScript developer: `h.On(...)` with a dot is a plain function call. The colon
form `obj:Method(...)` is shorthand for `obj.Method(obj, ...)` (it passes `self`). Handles use
dots, so a plugin never has to think about `self`.

### 12.4 Hook registry with priorities and error isolation

```lua
-- VaultUI/Kernel/Hooks.lua (private)
local _, ns = ...
local Hooks = {}
ns.Hooks = Hooks
local xpcall, sort = xpcall, table.sort

local points = {}       -- name -> { kind = "filter"|"action"|"slot", list = {} }
local tokens = {}       -- opaque token -> entry; entries point at private records
local order = 0

function Hooks.Define(record, short, def)       -- reached through handle.DefineHook only
  local name = record.name .. "." .. short      -- owner prefix: no one defines in another's name
  if points[name] then return nil, "hook point already defined: " .. name end
  points[name] = { kind = def.kind, def = def, list = {} }
  if def.kind == "filter" then
    return function(value, ...) return Hooks.Filter(name, value, ...) end   -- the owner's "apply"
  end
  return true
end

local function byPriority(a, b)
  if a.priority ~= b.priority then return a.priority < b.priority end
  return a.order < b.order                      -- same priority: first come, first run
end

function Hooks.Add(record, name, kind, fn, priority)
  local p = points[name]
  if not p or p.kind ~= kind or type(fn) ~= "function" then
    return nil, ("no %s hook point called %s"):format(kind, tostring(name))
  end
  order = order + 1
  local entry = { fn = fn, record = record, onError = record.onError,
                  priority = priority or 10, order = order, point = p }
  local copy = {}                               -- copy-on-write: running dispatches keep the old list
  for i = 1, #p.list do copy[i] = p.list[i] end
  copy[#copy + 1] = entry
  sort(copy, byPriority)
  p.list = copy
  local token = {}                              -- what the plugin gets; reveals nothing
  tokens[token] = entry
  record.owned[token] = true
  return token
end

function Hooks.Filter(name, value, ...)
  local p = points[name]
  local list = p and p.list
  if not list or list[1] == nil then return value end        -- fast path: no listeners
  for i = 1, #list do
    local e = list[i]
    if not e.record.disabled then
      local ok, result = xpcall(e.fn, e.onError, value, ...)
      if ok and result ~= nil then value = result end          -- an error keeps the old value
    end
  end
  return value
end
```

The plugin receives an empty table as its token, never the `entry`: the entry points at the
plugin's private record, and handing it out would leak private state (section 1.1). `Hooks.Remove`
looks the token up, checks it belongs to the calling record, and rebuilds the list without it.

### 12.5 Using it from VaultUI's own code and from a plugin

```lua
-- Features/UnitFrames/UnitFrames.lua (first-party; touches ns only to get its handle)
local vault = select(2, ...).Kernel.RegisterInternal("unitframe", { needs = { 1, 0 } })
local nameText = vault.DefineHook("nameText", { kind = "filter", since = "1.0",
  args = "text (may be secret), unit, frame" })
-- ... later, wherever the name is drawn:
nameString:SetText(nameText(UnitName(unit), unit, frame))   -- runs every filter in order
```

```lua
-- NeonBars/NeonBars.lua (a third-party plugin)
local addonName = ...
local vault = VaultUI and VaultUI.Register(addonName, { needs = { 1, 0 } })
if not vault then return end

vault.AddFilter("unitframe.nameText", function(text, unit)
  if issecretvalue(text) then return text end   -- names can be secret in PvP: pass through
  if text == UnitName("player") then return "Me" end
  return text
end)

vault.Slot("unitframe.player.overlay", function(holder, unit)
  local glow = holder:CreateTexture(nil, "OVERLAY")
  glow:SetAllPoints()
  glow:SetColorTexture(0.2, 1, 0.8, 0.15)
end)
```

The secret check is not decoration: `UnitName` carries the flag
`SecretWhenUnitNameIdentityRestricted` [Forever docs]. The wiki defines that flag as the usual
unit-identity secrecy plus secret player names in PvP; in short, names can come back secret in a
PvP match or on an addon-restricted map [wiki: Secret Values; that short form is DaylightUI's
`tools/api.lua` gloss, not Blizzard's wording] (corrected in verification). Comparing a secret
(`text == ...`) raises an immediate Lua error [wiki: Secret Values]. Concatenation and `string.format` with secrets are allowed, so a
filter that only wraps the text in a color code would not need the check.

In a slot, the kernel creates `holder` as a plain (non-protected) child frame of the slot's
container, calls the builder inside `xpcall`, and owns the holder's lifetime: when the plugin is
disabled, the kernel hides it (WoW has no way to delete a frame; hidden frames are kept and reused
[wiki: `CreateFrame`, which says frames are never deleted or garbage collected] (corrected in
verification: was from memory)). Plugins draw inside holders; they never re-parent, move or resize
VaultUI's frames (which may be protected in combat).

### 12.6 Event bus

The same shape as the hook registry, with three differences: listeners return nothing, events
are fired by the kernel or by a plugin under its own prefix, and game events reach plugins through
one kernel frame (`RegisterEvent` on a single hidden frame, then `Events.Fire`), so fifty plugins
listening to `PLAYER_TARGET_CHANGED` cost one game event dispatch plus a cheap Lua loop.
CallbackHandler-1.0 could serve as the storage underneath (section 3.2); an own version adds
priorities, labelled errors and per-plugin cleanup in about the same amount of code. Forever also
documents a frameless `RegisterEventCallback(eventName, callback)` [Forever docs]; whether it
suits a bus is untested.

### 12.7 `.toc` and file order

```text
## Interface: 16001
## Title: VaultUI
## SavedVariables: VaultUIDB
## X-VaultUI-API: 1.0
## Category: VaultUI

Kernel\Kernel.lua
Kernel\Sealed.lua
Kernel\Errors.lua
Kernel\Hooks.lua
Kernel\Events.lua
Kernel\DB.lua
Kernel\Handle.lua
Services\Theme.lua
Services\Movers.lua
Features\UnitFrames\UnitFrames.lua
Kernel\Public.lua
```

`Kernel\Public.lua` comes last and creates the global:

```lua
local _, ns = ...
local K = ns.Kernel
VaultUI = ns.Sealed({
  Register = K.Public.Register,
  Version = function() return K.API_MAJOR, K.API_MINOR end,
  Has = function(feature) return ns.Features.Has(feature) end,
  Each = K.Public.Each,          -- lists registered plugins (names and API levels only)
})
```

## 13. Terms in the brief

Terms from `docs/plan/BRIEF.md` that are imprecise or mean something else in Lua or WoW:

| Brief says | Proper term | Why |
|---|---|---|
| "internal API, also used by plugin authors" | **public plugin API** (promised) versus **internals** (private) | If plugin authors use it, it is public by definition. Keep the two words apart: the brief's own goal is that internals stay closed. |
| "hooks" (for VaultUI's own extension points) | **hook points**: events (actions), filters, slots, style claims | In WoW, "hooking" normally means `hooksecurefunc` or `HookScript` on Blizzard's functions and frames (5.1). |
| "inject their own code and calls" | **register callbacks** at hook points | No AddOn can put code into another AddOn's scope; a plugin hands VaultUI a function, and VaultUI decides when to call it. |
| "private APIs ... closed to them" | **unreachable references** (locals, upvalues, the AddOn namespace) | Lua has no `private` keyword or `#private` fields. Something is private exactly when no reference to it is handed out (section 1), and that is hygiene, not a security boundary. |
| "plugin" | a plugin is **its own AddOn** (folder plus `.toc`) that depends on VaultUI; a part of one AddOn is a **module** or **feature** | Matters for loading, saved variables and the AddOn list. "Internal plugins" are modules that use the plugin API. |
| "props" | an **options table** passed to a constructor (Lua has named arguments only by convention: one table argument) | Do not call them "attributes": in WoW, frame attributes (`SetAttribute`) belong to the secure template system and have combat rules. |
| "action ... (or raw Lua)" | a **function value** (closure); "raw Lua" means a code **string** compiled with `loadstring` | `loadstring` is Lua's `eval`. Section 11. |
| "trigger (for example a click)" | a **script handler** (`OnClick`, `OnEnter`) set with `SetScript` or `HookScript` | In WoW an **event** is a game event (`frame:RegisterEvent("PLAYER_LOGIN")`), not a DOM-style UI event. Web DOM events map to script handlers. |
| "windows, frames" | **frames** (the `Frame` widget and its subtypes), parented under `UIParent` | "Window" is not a WoW type; any frame can look like a window. |
| "Blizzard's FrameXML API" (Context) | the **game API** (C functions, `C_*` namespaces, widget methods) plus **FrameXML**, Blizzard's own Lua and XML UI code | FrameXML is Blizzard's UI written on top of the API, not the API itself. AddOns call both. |

## Feasibility verdicts

| Goal or idea | Verdict | Reason |
|---|---|---|
| An internal API that plugin authors also use | Doable | Handles from `VaultUI.Register` (sections 2, 12). Call it the public plugin API. |
| First-party features built as plugins on the same API | Doable | Internal registration that issues the same handle type, or separate load-on-demand AddOns (12.1). |
| "Hooks everywhere" | Partly | Doable as **declared** hook points. Making every internal function hookable turns all internals into API (Hyrum's law), costs time on hot paths, and collides with combat restrictions. |
| Private APIs closed to third parties | Partly | Closed by reference (locals, upvalues, namespace, no `AllowAddOnTableAccess`): yes. Against a deliberately hostile AddOn: no. Shared widget metatables, discoverable frames, global saved variables and spoofable identity remain (1.5). |
| Upvalue privacy (no `debug.getupvalue`) | Doable, pending one test | Community sources say the `debug` library is disabled; verify in game (1.3). `debuglocals` still shows locals as text. |
| Read-only public API | Doable | Sealed `newproxy` userdata or per-plugin proxy tables; cannot be iterated with `pairs` (1.4). |
| Per-plugin identity | Partly | Good for attribution and cleanup; spoofable by deliberate code (2.2). |
| Plugins get as much framework tooling as possible | Doable | Through the handle: events, filters, slots, claims, commands, settings slice, movers, UI helpers. |
| Raw Lua strings as component actions | Not doable (as a recommended design) | Technically possible (`loadstring` + `setfenv`) but a security risk for shared profiles, blames VaultUI for others' errors, and gives AddOn authors nothing a function does not. Use functions for authors and declarative commands for players (11). |
| A WeakAuras-style sandbox for player code | Risky | Blocklists leak; real gold-theft incidents happened through such code. Not for v1. |
| Error isolation with the right plugin blamed | Doable | `xpcall` per callback with a per-plugin handler, rate limiting and a circuit breaker; reported through `geterrorhandler()` to the error catcher (6). |
| Plugin manifest in the `.toc` and load-on-demand plugins | Doable | `X-` fields are readable for unloaded AddOns (BigWigs does it) (9). |
| API versioning and deprecation | Doable | Major and minor levels, `needs`, feature detection, per-level adapters (8). |
| Switching a plugin off without a reload | Partly | Its hooks, listeners and slots can be removed; its code stays loaded; protected frames wait for combat to end. |
| Per-plugin settings inside VaultUI profiles | Doable | Scoped `db` slices on handles (10). |
| Saved variables invisible to other AddOns | Risky / unverified | `PrivateSavedVariables` is documented for retail 12.2.0, unverified on Forever; the "take it local" trick can wipe profiles if the restore fails (10.3). |
| Hook dispatch fast enough for a full UI suite | Doable with rules | No allocation per dispatch, arrays, fast path for empty points, no per-frame hook points. The client has a script-time budget (`GetScriptBucketThrottleLimits`) whose exact behaviour is unverified (7). |
| Ace3's AceGUI and AceConfigDialog for VaultUI's options | Bad fit | Their widgets are not drawn by VaultComponentsLib. AceDB-3.0 and CallbackHandler-1.0 remain reasonable choices (3.3). |

## Open questions

For the owner:

1. First-party features: inside the VaultUI folder, or separate (load-on-demand) AddOns in the
   same release? (12.1)
2. Which hook kinds should third-party plugins get in version 1: events, filters, slots and style
   claims only, or also around-hooks (wrap) and stand-ins (replace a whole piece)?
3. Is "private" meant as API hygiene (what this document recommends) or is there a threat model
   beyond accidents, for example untrusted plugins from unknown authors?
4. Plugin settings: accept the hybrid (look settings in VaultUI profiles, bulk data in the
   plugin's own saved variables)? (10.1)
5. Should VaultUI enforce plugin naming in the AddOn list as DaylightUI does (a Title suffix and a
   shared `Category`)?
6. Is a power-user "custom Lua" box ever wanted? This document recommends not for version 1. (11.3)
7. Should plugins exchange versions with group members (ElvUI does, over addon messages) so
   players see outdated copies? It adds network chatter.
8. Does the API start at `0.x` (free to break) during early development and move to `1.0` at the
   first public release?

To verify in game before decisions depend on them:

1. `/run print(debug, debug and debug.getupvalue, string.dump)` prints `nil nil nil` (1.3).
2. `C_AddOns.IsAddOnLoaded(name)` returns `true, false` while that AddOn's own files run (2.2).
3. `newproxy(true)` exists and `rawset` on it raises an error (1.4).
4. `loadstring(code, "@Interface/AddOns/VaultUI/x.lua")` makes `debugstack` show that path (2.2).
5. `## PrivateSavedVariables: 1` works on Forever (10.3).
6. The values returned by `GetScriptBucketThrottleLimits()` and what happens past them (7.3).
7. Whether `RegisterEventCallback` suits the kernel's game-event bridge (12.6).
8. A file environment whose metatable sets `__environment = false` makes `getfenv` on that file's
   functions return `false` and `setfenv` on them raise an error (1.3). (added in verification)

## Sources

Primary (Blizzard, Forever client):

- Forever API documentation as shipped in the DaylightUI checkout:
  `DaylightUI/tests/blizzard/api/AddOnsDocumentation.lua` (`GetAddOnLocalTable`,
  `GetAddOnMetadata`, `IsAddOnLoaded`, `ADDONS_UNLOADING`, `SAVED_VARIABLES_TOO_LARGE`),
  `FrameScriptDocumentation.lua` (`securecallmethod`, `RegisterEventCallback`,
  `GetScriptBucketThrottleLimits`, `settablesecurity`), `AddOnProfilerDocumentation.lua`; queried
  with `luajit tools/api.lua <name>`.
- Blizzard UI source, branch `forever`: <https://github.com/Gethe/wow-ui-source/tree/forever>,
  in particular `Interface/AddOns/Blizzard_SharedXMLBase/CallbackRegistry.lua` and
  `Interface/AddOns/Blizzard_CombatAudioAlerts/Blizzard_CombatAudioAlerts.toc`; added in
  verification: `Interface/AddOns/Blizzard_RestrictedAddOnEnvironment/RestrictedExecution.lua`,
  `Interface/AddOns/Blizzard_AddOnList/AddonList.lua`,
  `Interface/AddOns/Blizzard_Minimap/Mainline/AddonCompartment.lua`, and all 350 `.toc` files of
  commit `28a0b3411e`.

Community documentation (warcraft.wiki.gg):

- Lua functions: <https://warcraft.wiki.gg/wiki/Lua_functions>
- World of Warcraft API (full list): <https://warcraft.wiki.gg/wiki/World_of_Warcraft_API>
- Using the AddOn namespace: <https://warcraft.wiki.gg/wiki/Using_the_AddOn_namespace>
- TOC format: <https://warcraft.wiki.gg/wiki/TOC_format>
- AddOn loading process: <https://warcraft.wiki.gg/wiki/AddOn_loading_process>
- Saving variables between game sessions:
  <https://warcraft.wiki.gg/wiki/Saving_variables_between_game_sessions>
- Secure Execution and Tainting: <https://warcraft.wiki.gg/wiki/Secure_Execution_and_Tainting>
- Secret Values: <https://warcraft.wiki.gg/wiki/Secret_Values>
- API pages: `C_AddOns.GetAddOnLocalTable`, `C_AddOns.GetAddOnMetadata`,
  `C_AddOns.IsAddOnLoaded`, `hooksecurefunc`, `securecall`, `securecallfunction`,
  `secureexecuterange`, `xpcall`, `geterrorhandler`, `seterrorhandler`, `debugstack`,
  `debuglocals`, `issecurevariable`, `setfenv`, `loadstring`, `pcallwithenv`, and (added in
  verification) `getfenv`, `newproxy`, `CreateFrame`, each at
  `https://warcraft.wiki.gg/wiki/API_<name>`

Community discussion:

- WoWInterface, "Equivalent of Lua's debug Global in WoW?" (2022):
  <https://www.wowinterface.com/forums/showthread.php?t=59102>

Code read for prior art (summarized, not copied):

- DaylightUI local fork: `API.md`, `API.lua` (`API.For`, `API.On`, named hooks), `Plugins.lua`
  (`Caller`, `Starter`, `KeepsProfiles`), `Core.lua` (`SafeCall`, `SafeCallAs`),
  `Libs/LibStub/LibStub.lua`, `Libs/CallbackHandler-1.0/` (with `LICENSE.txt`).
- Installed AddOns under `/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns`:
  `BigWigs/Loader.lua`, `BigWigs_Forever/BigWigs_Forever.toc` (corrected in verification; was
  the retail `BigWigs_MidnightLairs.toc`),
  `Manners/Libs/AceAddon-3.0/AceAddon-3.0.lua`, `BigWigs/Libs/AceDB-3.0/AceDB-3.0.lua`,
  `MacroVaultPro/Core.lua`, `Polestar/Core/Perf.lua`.
- ElvUI: <https://github.com/tukui-org/ElvUI> (`ElvUI/ElvUI.toc`,
  `ElvUI/Game/Shared/General/Initialize.lua`, `ElvUI/Game/Shared/General/Core.lua`,
  `ElvUI_Libraries/Game/Shared/LibElvUIPlugin-1.0/LibElvUIPlugin-1.0.lua`).
- WeakAuras: <https://github.com/WeakAuras/WeakAuras2/blob/main/WeakAuras/AuraEnvironment.lua>
  (GPL-2.0).

Incidents with user-supplied code:

- Kaspersky, "A trick auction to steal gold in World of Warcraft":
  <https://www.kaspersky.com/blog/wow-weakauras-auction-scam/40280/>
- Wowhead, "PSA: Don't accept code from untrusted sources":
  <https://classic.wowhead.com/news=320244.3/psa-dont-accept-code-from-untrusted-sources-player-loses-30k-from-weakaura>
- Mein-MMO, "WoW Classic: Streamer loses 30,000 gold due to an addon gap":
  <https://mein-mmo.de/en/wow-classic-streamer-loses-30000-gold-due-to-an-addon-gap,634083>

General references:

- Lua 5.1 Reference Manual (metatables, `rawset`, `pairs`, chunk names):
  <https://www.lua.org/manual/5.1/manual.html>
- Roberto Ierusalimschy, "Lua Performance Tips": <https://www.lua.org/gems/sample.pdf>
- WordPress `add_filter` (priorities): <https://developer.wordpress.org/reference/functions/add_filter/>
- Semantic Versioning: <https://semver.org/>
- Stripe API versioning (per-client version pinning): <https://docs.stripe.com/api/versioning>
- Hyrum's law: <https://www.hyrumslaw.com/>

## Verification

Adversarial fact-check of 2026-12-17. Load-bearing claims were tested against Forever's own API
documentation (`luajit tools/api.lua` in the DaylightUI checkout, build 70205, and the live
`Blizzard_APIDocumentationGenerated` files of commit `28a0b3411e`, "1.60.1 (71427)"), Blizzard's
Forever UI source, the installed AddOns, warcraft.wiki.gg page sources, and LuaJIT 2.1 for plain
Lua 5.1 semantics.

### Checked and confirmed

- **Forever API facts.** `C_AddOns.GetAddOnLocalTable`, `IsAddOnLoaded` (returns
  `loadedOrLoading, loaded`), `DoesAddOnExist`, `GetAddOnMetadata`, `DisableAddOn`;
  `GetMouseFoci`, `issecretvalue`, `InCombatLockdown`, `securecallmethod` (raw method lookup,
  results empty on error), frameless `RegisterEventCallback`, `GetScriptBucketThrottleLimits`
  with the four field names given in 7.3, `C_AddOnProfiler.MeasureCall`, `GetAddOnMetric`,
  `GetTopKAddOnsForMetric`, `debugprofilestop`; events `PLAYER_ENTERING_WORLD(isInitialLogin,
  isReloadingUi)`, `ADDONS_UNLOADING(closingClient)`, `SAVED_VARIABLES_TOO_LARGE(addOnName)`. All
  are in both the pinned docs and the live 71427 docs.
- **Forever source.** The latest `forever` commit is "1.60.1 (71427)" of 2026-12-14.
  `Blizzard_CombatAudioAlerts.toc` sets `AllowAddOnTableAccess: 1`. `CallbackRegistry.lua` defers
  registrations while an event runs and dispatches through `secureexecuterange` plus
  `securecallfunction`. None of the 350 `.toc` files on that commit uses `PrivateSavedVariables`;
  three use `LoadSavedVariablesFirst`, so that directive does exist on Forever.
- **Wiki claims.** `PrivateSavedVariables` is marked as supported from 12.2.0; `LoadWith` implies
  load-on-demand; `Dependencies` aliases; the Lua functions page has no `debug` library and no
  `string.dump`, and lists `newproxy` and a WoW `xpcall` that takes extra arguments;
  `secureexecuterange` discards errors and keeps looping; `securecall` sends errors to the global
  handler; `hooksecurefunc` details; `setfenv` taints irrevocably; the Secret Values operation
  rules; AddOn loading order; the "take it local" saved-variables note; `GetAddOnLocalTable`'s
  opt-in and the block on reading Blizzard AddOns' tables.
- **Community source.** The WoWInterface thread (t=59102, April 2022) states the `debug` library
  is disabled, that only `getfenv`, `setfenv` and `debugstack` remain, and that `string.dump` is
  gone.
- **Installed AddOns.** `MacroVaultPro/Core.lua:250` and `Polestar/Core/Perf.lua:821` guard
  `debug.getinfo`. Nothing installed and nothing in `DaylightUI/tests/blizzard/` calls
  `debug.getupvalue`. AceAddon-3.0 is minor 13; AceDB-3.0's scopes and callbacks are as described.
  BigWigs' loader reads `X-BigWigs-*` fields by AddOn index for AddOns that have not loaded.
- **Prior-art code.** DaylightUI's `API.For` accepts any non-empty name, and `Plugins.Caller`
  and `Starter` parse `debugstack`. Its error path matches the description: the 1/10/100/1000
  reporting rule, `withStack`, and secret errors passed through. So do the profile-protection
  rule, the Title-suffix naming rule, the `Category`-per-group note and `/dui plugintime`.
  LibStub is public domain and returns `nil` for the same or a higher minor;
  CallbackHandler-1.0 is minor 8, BSD-style, with `OnUsed`, `OnUnused` and the insert queue.
  ElvUI's `ElvUI.toc` lists `16001` and a Forever title, exports `_G.ElvUI`, queues
  `RegisterModule` until it has initialized, runs load functions through `xpcall`, and
  `LibElvUIPlugin` exchanges versions over addon messages. WeakAuras (GPL-2.0) blocks `getfenv`,
  `setfenv`, `loadstring`, `pcall`, `xpcall` and `securecall`, plus mail, trade and macro
  functions and `GetFrameMetatable`, warns when user code overwrites a global, and sets
  `__metatable = false`.
- **Lua 5.1 semantics** (run under LuaJIT): `__metatable` hides the metatable and blocks
  `setmetatable`; `rawset` on a table proxy shadows the API for every reader; `#` and `ipairs`
  see an empty proxy even with `__len`; `rawset` and `pairs` on a `newproxy` userdata raise
  errors; a `loadstring` chunk name starting with `@` shows up as the file path in errors.
- **Benchmark re-run** (`luajit -joff`, 2 million calls, this machine): direct call 7.2 ns, `pcall`
  7.9 ns, `xpcall` with arguments 9.5 ns, `xpcall` with a closure per call 51 ns (the original
  run measured 33 ns), `{...}` 54 ns, `select("#")` 13 ns, empty lookup 5 ns. The lesson holds:
  allocating per dispatch costs several times a call.
- **Sources.** All incident URLs resolve. The Kaspersky page loops on redirects for scripts, but a
  search confirms the article exists.

### Corrected

1. **1.3 leak table, `getfenv` and `setfenv` rows.** WoW adds an `__environment` metafield. When
   it is set, `getfenv` returns its value, and since 10.1.0 `setfenv` and `pcallwithenv` raise an
   error. Forever's own `RestrictedExecution.lua` uses `__environment = false`. So "never use a
   private environment" was too absolute: a protected environment closes the `setfenv` leak. The
   new in-game check is item 8 in the list of things to verify.
2. **1.3, `debuglocals`.** The wiki page contradicts itself about calls outside the error
   handler. The row now says so.
3. **2.2, `issecurevariable`.** It returns `isSecure, taint`; the AddOn name is the second
   value, only string keys are accepted, and a `nil` key reports the `__index` table's entry.
4. **3.2, `securecallfunction`.** Moved from an assumption to a wiki-backed claim (the redirect to
   `securecall` and the `newproxy` page's example); it is still not tested in game.
5. **4.3 and Sources, BigWigs.** `BigWigs_MidnightLairs.toc` is a retail module (Interface
   `120200, 120105, 120107`). The citation is now `BigWigs_Forever.toc` (Interface `16001`),
   and the line range is 990 to 1027.
6. **9.1, `GetAddOnMetadata`.** "Only Title, Notes, Author, Version and X- fields" was wrong for
   Forever. Blizzard's AddOn List reads `Group` and `Category`, the AddOn compartment reads
   `AddonCompartmentFunc`, and DaylightUI (AddOn code) reads `Category` and `Group`.
7. **12.5, `UnitName`.** The Forever docs only carry the flag
   `SecretWhenUnitNameIdentityRestricted`; the "PvP match or restricted map" wording is
   DaylightUI's tool gloss and the wiki's definition. The attribution now says so.
8. **12.5, frames cannot be deleted.** Now cited to the wiki's `CreateFrame` page instead of
   memory.
9. **3.3, AceDB scopes.** Added `factionrealmregion`, which is in the code but not in the header
   comment.
10. **1.2, `PrivateSavedVariables`.** Changed "not yet usable" to "still unconfirmed" to match
    10.3.

### Still unverified (needs the game client)

- Whether the `debug` library and `string.dump` are absent on Forever; the
  `/run print(debug, ...)` test is still outstanding.
- `IsAddOnLoaded` returning `true, false` during an AddOn's own load, which the load-window
  binding depends on.
- `newproxy` and `rawset` behaviour in the WoW VM, and how `loadstring` chunk names appear in
  `debugstack`.
- Whether `PrivateSavedVariables` works on Forever. The directive is documented for retail 12.2.0
  and is unused by every Forever Blizzard `.toc`.
- What happens when the `GetScriptBucketThrottleLimits` budgets are exceeded.
- `RegisterEventCallback`'s fitness for the event bridge.
- The `__environment` protection from correction 1 on Forever. The evidence is the wiki plus
  Blizzard's own use of it, not a test.
- `securecallfunction` error routing in game; `issecurevariable` as a means of identifying the
  caller.
- Absolute timings in WoW's own (non-LuaJIT) VM; no PUC Lua 5.1 interpreter was available here.
- `settablesecurity` (in Forever's `FrameScriptDocumentation.lua`, flagged `HasRestrictions`) is
  listed in Sources but never discussed; it is most likely Blizzard-only and was not
  investigated.
