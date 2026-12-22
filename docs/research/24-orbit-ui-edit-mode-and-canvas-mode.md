# Orbit UI: Edit Mode integration and Canvas Mode

Research note 24. Status: desk research, 2026-12-21. Nothing was run in the game. Orbit was read at version 3.33. Blizzard facts were checked against the pinned Forever UI source in `.cache/wow-ui-source/` (build 1.60.1) and `bun run api`. Five studies were made and each was checked by a second reader; their corrections are applied here (see Verification).

Orbit UI is **All Rights Reserved**. It was read to learn its design only. No Orbit code or text is copied here or anywhere in the repository; mechanisms are described in our own words, with at most function and field names (ADR-0019, ADR-0021).

Scope: before styling frames and windows, the owner asked us to study Orbit UI and its plugins, because everything in Orbit can be moved from Blizzard's Edit Mode and its "Canvas Mode" editor is very good. This note covers how Orbit joins Edit Mode, how Canvas Mode works, its plugin and developer API, how it handles Forever, taint, combat and secret values, how it skins frames and windows, and what VaultUI should take from it, checked against our ADRs.

Tags:

- **prior art (Orbit 3.33, path:line)** = read in Orbit's code. Paths are relative to `.cache/orbit/src/Orbit`.
- **verified (Blizzard source)** = the pinned Blizzard source or `bun run api`.
- **verified (local)** = this repository.
- **unverified** = an inference or a hypothesis that needs an in-game probe (probes O1 to O12 at the end).

## Summary

- **Orbit does not register its frames with Edit Mode.** It never calls `RegisterSystemFrame`, never uses `EditModeSystemMixin` and never touches `C_EditMode` layouts. It runs a parallel overlay system on top of Blizzard's Edit Mode session: when Blizzard enters Edit Mode, Orbit shows its own selection overlays over its own frames, and does all dragging, snapping, anchoring, resizing, settings and saving itself. prior art (Orbit 3.33, `Core/EditMode/Session/EditMode.lua:71-135`)
- **But it reaches deep into Blizzard's Edit Mode to make that seamless.** It enters Edit Mode from add-on code, adds a blocker to Blizzard's "cannot enter" list in combat, closes the manager when combat starts, post-hooks the manager's selection methods, hides Blizzard's Save, Revert and Layout controls by default, re-anchors the manager window, rewrites the game menu's Edit Mode button, and deletes a Blizzard chat line. Several of these break ADR-0016. prior art (Orbit 3.33, see section 2)
- **Canvas Mode is Orbit's own dialog, not part of Edit Mode.** Right-click an Orbit overlay while Edit Mode is open and a dialog opens with a zoomable replica of that one frame. Every part inside (texts, icons, bars, aura grids) can be dragged, snapped, docked, nudged, hidden and styled, in one transaction that can be cancelled. It only works on Orbit's own frames. prior art (Orbit 3.33, `Core/CanvasMode/`)
- **The size is large.** The Edit Mode subsystem is about 15,300 lines of Lua; Canvas Mode is about 17,000 more. measured (line counts of Orbit 3.33)
- **Forever:** one code path serves Retail 12.1 and Forever 1.60.1 for Edit Mode and Canvas Mode. Every Blizzard method Orbit uses exists in the Forever mirror. Forever differences live elsewhere (action bars, group frames, saved-data keys). verified (Blizzard source); prior art (Orbit 3.33)
- **What we should learn:** the proxy overlay that moves a stand-in and applies the real move at the drop; session generation counters; a staged session that commits once; snapping with hysteresis and visible guides; parts declared by key with a validated, versioned position record; a replica-based part editor with Cancel, Reset and Copy From; a reconciler-style combat queue; a pixel module with even-snapping.
- **What we should not copy:** writes onto Blizzard's Edit Mode manager, game menu and frames; entering or closing Edit Mode from add-on code; parking Blizzard frames with `UnregisterAllEvents` and no way back; forcing `UIParent`'s scale on every login; the global `_G.Orbit` table as a plugin API; inferring a part's kind from its key name.
- **Recommendation:** keep ADR-0015's own unlock mode as the primary way to move VaultUI frames, and plan a thin, read-only link to Blizzard's Edit Mode (our overlays appear when Edit Mode opens) as a later, separate ADR after in-game taint probes. Build a Canvas-style part editor only for our own frames, after the first replaced HUD frames exist. Styling frames and windows comes first, with two small preparations: name every part of a recipe with a stable key, and keep positions in a versioned record.

## 1. What Orbit is, its licence and source

| Fact | Source |
| --- | --- |
| Orbit UI 3.33 by MoONSHO7 is one AddOn whose features are all "plugins" registered against one kernel. One TOC lists both Interface 120105 (Retail 12.1) and 16001 (Forever 1.60.1) | prior art (Orbit 3.33, TOC, `Core/Init.lua:35-50`) |
| Licence: All Rights Reserved. The embedded `LibOrbitUI-1.0` is also All Rights Reserved | prior art (Orbit 3.33, README.md) |
| Source: the CurseForge zip for 3.33 (84.4 MB, uploaded 2026-12-08), SHA-256 `cd6f126c23cd916e7dcacc77da71507d4195701a79bc85e6c8fdc69f2349c5db`, downloaded with the owner's approval into the gitignored `.cache/orbit/` and unpacked read-only. 1638 Lua files | verified (local) |
| Orbit's README says it should feel as if Blizzard wrote it; its windows deliberately reuse Blizzard art | prior art (Orbit 3.33, README.md) |
| `CONTRIBUTE.md` bans replacing Blizzard functions and asks for hooks, and lists the sanctioned read and write doors into its saved data | prior art (Orbit 3.33, `CONTRIBUTE.md:216-221`) |

Rule for us: learn only. Never copy, never commit, never ship anything from `.cache/orbit/`.

## 2. How Orbit's frames join Edit Mode

### 2.1 Session detection

| Fact | Source |
| --- | --- |
| Orbit registers with Blizzard's `EventRegistry` for `EditMode.Enter` and `EditMode.Exit`. Blizzard fires these from `EditModeManagerFrameMixin:EnterEditMode` and `ExitEditMode` | prior art (Orbit 3.33, `Core/EditMode/Session/EditMode.lua:71-121`); verified (Blizzard source): `Blizzard_EditMode/Shared/EditModeManager.lua:105, 124` |
| Blizzard's `EventRegistry` calls each AddOn callback through `secureexecuterange` / `securecallfunction`, so a callback's taint does not spread into the rest of `EnterEditMode`. What a callback writes onto Blizzard frames is still tainted | verified (Blizzard source): `Blizzard_SharedXMLBase/CallbackRegistry.lua:181-210` |
| Orbit also reads the manager's state directly: `IsEditModeActive`, `IsShown`, `CanEnterEditMode`, `IsEditModeLocked` | prior art (Orbit 3.33, `EditMode.lua:177-195`; `Core/Libs/LibOrbitUI-1.0/Movement/EditSession.lua:27-36`) |
| It listens to three more Blizzard `EventRegistry` events, `CooldownViewerSettings.OnHide`, `QuickKeybindFrame.QuickKeybindModeDisabled` and `SettingsPanel.OnHide`, because those panels lock Edit Mode while they are open | prior art (Orbit 3.33, `EditMode.lua:15-19, 505-509`) |
| On top, Orbit keeps a session state (accepted, closing, suspended) with a generation counter. Its subsystems subscribe through Orbit's own `EditMode:RegisterCallbacks`, which drops callbacks during combat, suspension or when a plugin's profile disables it | prior art (Orbit 3.33, `EditMode.lua:107`) |
| If Blizzard enters Edit Mode while Orbit refuses entry (combat-blocked), Orbit hides the manager on the next frame and queues the entry. Add-on code can thus undo Blizzard's own entry | prior art (Orbit 3.33, `EditMode.lua:383, 497`) |

### 2.2 Every touch on Blizzard's Edit Mode

| What Orbit does | Kind | Source |
| --- | --- | --- |
| Enters Edit Mode from its own UI with a protected-looking call: `securecall` on `ShowUIPanel(EditModeManagerFrame)` (`EditMode:TryEnter`) | call from add-on code. `securecall` does not clean taint, so the manager's `OnShow` and `EnterEditMode` run tainted. Blizzard's own menu path calls `ShowUIPanel` from secure code | prior art (Orbit 3.33, `EditMode.lua:386-421`, call at 404); verified (Blizzard source): `GameMenuFrame.lua:235` |
| Adds an Orbit-owned blocker frame to Blizzard's `FramesBlockingEditMode` through `BlockEnteringEditMode` / `UnblockEnteringEditMode`, via `securecallfunction` | registration with a Blizzard manager; the table write is made by add-on code and later read by `CanEnterEditMode` | prior art (Orbit 3.33, `EditMode.lua:153, 157-166`); verified (Blizzard source): `EditModeManager.lua:1730-1754` |
| On `PLAYER_REGEN_DISABLED` (Orbit's `ORBIT_COMBAT_START`), calls `securecall` on `HideUIPanel(EditModeManagerFrame)`. In the usual case the manager is not lock-stated, so Blizzard's `OnHide` runs `ExitEditMode`, which calls `RevertAllChanges`: **unsaved Blizzard layout edits are lost when combat starts.** Orbit's own positions survive because its `EditMode.Exit` handler saves them | call from add-on code | prior art (Orbit 3.33, `EditMode.lua:257-261, 440-459, 538-541`); verified (Blizzard source): `EditModeManager.lua:116-146` |
| The "suspend" path applies only when Edit Mode is still active while hidden through Blizzard's own lock (`CheckHideAndLockEditMode`, `ShowIfActive`, used by Settings, Quick Keybind and the cooldown settings). Orbit then calls `C_UnitAuras.ResetAuraDataProvider` on combat start and `SwitchAuraDataProvider` when finishing the session after combat, to keep Blizzard's enter/exit pairing balanced. Unblocking and retrying a queued entry wait 2 seconds after combat | calls of Blizzard methods through `securecallfunction`, plus a 0.1 s `OnUpdate` monitor | prior art (Orbit 3.33, `EditMode.lua:14, 262-266, 269-302, 330-352, 450-475`) |
| `hooksecurefunc` on `EditModeManagerFrame:SelectSystem` and `:ClearSelectedSystem`, to keep Orbit's and Blizzard's selections exclusive. Selecting a Blizzard system also makes it Orbit's selected frame, so Orbit's arrow-key nudge works on native frames. If the system id belongs to an Orbit plugin (Orbit ids are strings such as `Orbit_Chat`), the hook hides `EditModeSystemSettingsDialog` and opens Orbit's dialog | frame-method post-hooks | prior art (Orbit 3.33, `Core/EditMode/Frame/EditFrame.lua:28-71`) |
| A click on an Orbit overlay calls `EditModeManagerFrame:ClearSelectedSystem()` and `EditModeSystemSettingsDialog:Hide()` directly, out of combat only, with a re-entry guard. Out of combat Blizzard's `ClearSelectedSystem` uses a secure delegate | direct calls; low risk | prior art (Orbit 3.33, `Selection/SelectionClick.lua:59-71`); verified (Blizzard source): `EditModeManager.lua:770-776` |
| `ManagerChrome` writes `EditModeManagerFrame.minimumHeight`, calls `SetShown` on ten named children (Save, Revert, Layout dropdown, grid and snap checkboxes, account settings), calls `Layout()`, and re-anchors the manager (a `center` UI panel) to the bottom left. It starts **minimized by default**, and runs at file load and at login as well as on every Enter. So players do not see Blizzard's layout save flow unless they expand it | direct field and layout writes on a Blizzard frame: the clearest taint vector | prior art (Orbit 3.33, `Session/ManagerChrome.lua:7-21, 37-58, 76-99`); verified (Blizzard source): `UIPanelWindows.lua:6` (Mainline file, which Forever loads) |
| Adds its own minimize toggle (`MaximizeMinimizeButtonFrameTemplate`), parented to `UIParent` and anchored to the manager | own frame | prior art (Orbit 3.33, `ManagerChrome.lua:60-74`) |
| Post-hooks `GameMenuFrame` `Reset` and `InitButtons`. Blizzard adds the Edit Mode button only when `CanEnterEditMode()` is true, so in combat Orbit removes its own blocker inside the `Reset` hook, lets the button be built, re-blocks on the next frame, then disables and re-skins the button. It finds the button by matching its text to `HUD_EDIT_MODE_MENU`, writes `_orbitEditMode*` fields onto the pooled Blizzard button, and calls `SetShown` on `GameMenuFrame.EditModeNotification` | frame-method post-hooks plus field writes; relies on Blizzard's internal call order | prior art (Orbit 3.33, `Session/EditModeGameMenu.lua:9-76`; `EditModeGameMenuPresentation.lua:190-221`); verified (Blizzard source): `GameMenuFrame.lua:234-235` |
| Post-hooks `ChatFrameUtil.DisplaySystemMessageInPrimary`; when Blizzard prints `ERROR_SLASH_EDITMODE_CANNOT_ENTER` while Orbit blocks entry, it deletes that line from `DEFAULT_CHAT_FRAME` with `RemoveMessagesByPredicate` and queues the entry | post-hook on a table function, then a change to Blizzard chat history | prior art (Orbit 3.33, `EditMode.lua:224-255`) |
| Reads `EditModeManagerFrame.registeredSystemFrames`, `IsSnapEnabled()`, and `EditModeMagnetismManager.magnetismRange` and `magneticGridLines` | read only | prior art (Orbit 3.33, `Frame/Snap.lua:142-167`; `Selection/SelectionTargets.lua:105-119`) |
| Calls `SetAlpha` and `EnableMouse` on each Blizzard system's `.Selection` overlay (a setting to dim Blizzard's overlays; holding Left Alt sets every overlay's alpha to 0) | method calls on Blizzard frames, no `IsForbidden` check in these files | prior art (Orbit 3.33, `SelectionLifecycle.lua:64-72`; `SelectionAppearance.lua:197-212`; `PeekHide.lua:8-41`) |
| Reparents some Blizzard `.Selection` overlays to a hidden parent (`MicroMenuContainer.Selection`, `BagsBar.Selection`, a queue-status button's) | reparent of Blizzard frames | prior art (Orbit 3.33, `MicroMenu.lua:439`; `MicroMenuBags.lua:77`; `QueueStatus.lua:111`) |
| The first-run tour sets the manager's alpha to 0 and turns its mouse off, then restores them | direct calls on the manager | prior art (Orbit 3.33, `Core/Onboarding/EditModeTour.lua:557-560, 638-639`) |
| A shared, protocol-versioned global `LibOrbitUISettingsCoordinator` post-hooks `EditModeSystemSettingsDialog:Show` so only one settings dialog is open. It closes Blizzard's dialog through `securecallfunction(ClearSelectedSystem)`, which still runs tainted. A protocol mismatch is a hard assert at load, and the first library copy to load owns the global for the session | frame-method post-hook plus a `_G` table | prior art (Orbit 3.33, `Core/Libs/LibOrbitUI-1.0/Config/Dialogs/SettingsCoordinator.lua:3-13, 38-56, 81-107`) |

### 2.3 Overlays, selection and gestures

| Fact | Source |
| --- | --- |
| Each Orbit frame gets one overlay made from Blizzard's `EditModeSystemSelectionTemplate`, so it looks native. The template's `parentKey="Selection"` writes `.Selection` onto its parent, and its default `OnMouseDown` calls `EditModeManagerFrame:SelectSystem(self.parent)`. So Orbit parents overlays only to frames it owns and replaces the mouse and drag scripts on its own instances (adding `OnMouseWheel` and `OnMouseUp`, which the template lacks). Blizzard's `OnLoad` still runs on them | prior art (Orbit 3.33, `Selection/SelectionOverlays.lua:11-21, 71-133`; `LibOrbitUI-1.0/Movement/Movement.lua:263-276`); verified (Blizzard source): `EditModeSystemTemplates.xml:11-35` |
| Overlays on protected frames get a `[combat] hide` state driver | prior art (Orbit 3.33, `SelectionOverlays.lua:85-91`) |
| Click selects; Shift-click adds or removes frames in the same plugin or group; right-click opens Canvas Mode; the wheel changes anchor padding; Ctrl+wheel changes the layer; arrow keys nudge (the keys propagate back to Blizzard when a Blizzard frame is selected); Left Alt hides every overlay to peek | prior art (Orbit 3.33, `SelectionClick.lua:19`; `SelectionWheel.lua`; `Nudge.lua`; `PeekHide.lua`) |
| Dragging calls `StartMoving` on the frame, or on a stand-in for protected frames, then a 30 Hz `OnUpdate` snaps against Orbit frames and every visible Blizzard system frame (5 px to snap, 10 px to anchor). With Blizzard's "Enable Snap" on, it reuses Blizzard's magnetism range (8) and grid lines. It draws its own guides. Blizzard's magnetism cannot see Orbit frames, so snapping works one way only | prior art (Orbit 3.33, `Selection/Drag.lua:6, 309-351`; `Snap.lua:8-9, 141-211`); verified (Blizzard source): `EditModeUtil.lua:119` |
| Shift during a drag is a precision mode: other overlays hide and snapping is off. A drop resolves to precision, free or anchor. Anchoring is only allowed to Orbit frames | prior art (Orbit 3.33, `Drag.lua:309-351`) |
| An anchor graph keeps the physical anchors and the logical intent saved for restore, with cycle checks and per-edge align slots. Children's cross-axis size follows their anchor parent through `OnSizeChanged` post-hooks (always on Orbit frames), guarded for secret sizes and combat | prior art (Orbit 3.33, `Position/Anchor.lua:28-44, 118-136`; `AnchorSizeSync.lua:37-142, 486-491`). The full slot and fallback rules were not traced |
| Resize handles use the `damagemeters-scalehandle` atlas (which exists in the Forever source). Shift makes the drag finer | prior art (Orbit 3.33, `Resize.lua`); verified (Blizzard source): `EditModeSystemTemplates.xml:406` |
| Drag, nudge and resize ignore input in combat and abort a drag when combat starts. Anchoring and restoring refuse a protected frame, or one anchored to a protected frame, in combat; `IsProtected()` results are guarded with `issecretvalue` | prior art (Orbit 3.33, `Drag.lua:44, 143, 444-466`; `Anchor.lua:124-129`; `Persistence.lua:318-358`) |

### 2.4 Proxy movement and presentation stand-ins

| Fact | Source |
| --- | --- |
| LibOrbitUI's `Movement` (the API for companion AddOns) moves a proxy overlay. The target's `applyPosition` runs only at the drop, and only if the session generation still matches | prior art (Orbit 3.33, `LibOrbitUI-1.0/Movement/Movement.lua:145-188`) |
| Its `EditSession` polls every 0.1 s only while Blizzard reports Edit Mode active, because locked panels skip Enter and Exit. It also blocks during encounters with `C_InstanceEncounter.IsEncounterInProgress` | prior art (Orbit 3.33, `EditSession.lua:29, 96-134`) |
| `Geometry:BeginMove` falls back to tracking the cursor by hand when `StartMoving` leaves a frame with no points | prior art (Orbit 3.33, `Geometry.lua:68-87`) |
| During Edit Mode, unit frames, aura grids and cast bars get an unprotected "holder" on `UIParent` that shows a preview copy. Gestures move the holder; the source is set to alpha 0 during a gesture; the result is applied out of combat. Gestures are refused in combat | prior art (Orbit 3.33, `Preview/EditModePresentation.lua:109-143, 222, 274-294, 402-405`) |

### 2.5 Saving

| Fact | Source |
| --- | --- |
| Positions are **not** stored per Blizzard layout. Drops are staged in a `PositionManager` and flushed to Orbit's profile, variant or per-spec storage on `EditMode.Exit`, on `PLAYER_LOGOUT`, before every profile, variant, spec or transfer operation, and when a frame's captured context goes stale | prior art (Orbit 3.33, `PositionManager.lua:8-30, 89`; `EditMode.lua:519-544`; `Init.lua:321`) |
| Blizzard's Save and Revert do not affect Orbit frames. With ManagerChrome minimized by default, players rarely see them | prior art (Orbit 3.33) |

### 2.6 Moving Blizzard panels without Edit Mode (MoveMore)

| Fact | Source |
| --- | --- |
| Post-hooks the global functions `ShowUIPanel` and `UpdateUIPanelPositions` and re-applies saved points after Blizzard's layout. This is ADR-0015 strategy 2 | prior art (Orbit 3.33, `QoL/MoveMore/MoveMore.lua:250-285`) |
| HookScripts drag on about 70 panels' `TitleContainer` (or the panel), calls `EnableMouse`, `RegisterForDrag`, `SetMovable`, `SetClampedToScreen`, `StartMoving`, `SetScale`, adds a scale handle as a child of the Blizzard panel, and writes more than 15 `_mm*` fields onto Blizzard panels. Full-screen panels are skipped (`UIPanelWindows[name].area == "full"`, read only). Never calls `SetUserPlaced(false)` | prior art (Orbit 3.33, `MoveMore.lua:54-70, 110, 191-197`; `MoveMorePanels.lua:114-143`; `MoveMoreScaleHandle.lua:95-121`) |
| Positions are saved only if an account option is on (off by default); otherwise the panel returns to Blizzard's spot on hide | prior art (Orbit 3.33, `MoveMoreGeometry.lua:30-32`) |

### 2.7 Hiding Blizzard frames it replaces

| Fact | Source |
| --- | --- |
| `NativeFrame:Park` unregisters all events and reparents a Blizzard frame to a global `OrbitHiddenParent` (PlayerFrame, TargetFrame, FocusFrame, cast bars, boss and party frames). It post-hooks `Show`, `SetShown` and `SetParent` to park again, and writes `_orbitParkHooked` and similar fields. `Unpark` restores the parent but **never re-registers the events**, so the Blizzard frame stays dead until `/reload` | prior art (Orbit 3.33, `Core/EditMode/NativeFrame.lua:34-98, 101-161`) |
| `KeepStateHidden` / `KeepAliveHidden` do the same with field writes and a `SetParent` post-hook that has no combat check. `pcall` hides the Lua error but not an `ADDON_ACTION_BLOCKED` | prior art (Orbit 3.33, `NativeFrame.lua:105-126`) |
| `NativeFrame:Hide` can replace `OnEvent`/`OnUpdate` with nil, but every shipped caller turns that off | prior art (Orbit 3.33, `NativeFrame.lua:193-217`; `ObjectivesNativeTracker.lua:83`; `MinimapCapture.lua:60`) |
| `FrameGuard` post-hooks the minimap's `SetParent` and puts it back each time (a fight-the-writer pattern), with fields on the frame | prior art (Orbit 3.33, `Core/EditMode/Frame/Guard.lua:20-61`) |

## 3. Canvas Mode

### 3.1 What it is and how it opens

| Fact | Source |
| --- | --- |
| A per-frame editor for the parts inside one Orbit frame: texts, icons, portrait, cast and power bars, aura grids, status icons. Orbit frames only | prior art (Orbit 3.33, `Core/CanvasMode/`) |
| Opens by right-clicking an Orbit overlay during Edit Mode; the tooltip advertises it when the plugin sets `canvasMode` | prior art (Orbit 3.33, `SelectionOverlays.lua:111-116, 146-148`; `CanvasEdit.lua:208-217`) |
| Refused in combat and for frames hosted in another plugin (silently), and when the plugin lacks `canvasMode`, the frame sets `disableCanvasMode`, or the plugin's `CanEnterCanvasMode` says no (the overlay flashes red; only the last can show a message) | prior art (Orbit 3.33, `CanvasEdit.lua:34-151`) |
| Closing Edit Mode or changing profile cancels the dialog | prior art (Orbit 3.33, `Dialog.lua:391-403`) |

### 3.2 The dialog and the replica

| Fact | Source |
| --- | --- |
| One movable, resizable dialog (600 to 1000 wide): title, filter tabs (All, Text, Icons, Auras or plugin layers), a clipped viewport, a dock strip, an optional mini viewport for one aura's parts, an inline settings section, and Cancel, Reset, Copy From and Apply | prior art (Orbit 3.33, `Init.lua:113-195`; `Dialog.lua:23-111`) |
| The viewport shows a pooled **replica**, not the live frame, inside a clipped 1x1 `TransformLayer` that is scaled to zoom (0.5x to 5x in 0.25 steps; default 2x). Dragging empty space pans; drags near the edge auto-pan. A frame may build its own replica but must reuse the pooled frame it is given | prior art (Orbit 3.33, `Viewport.lua:148-170, 232, 257-329`; `Core/EditMode/Preview/PreviewFrame.lua:61-108`) |
| The replica follows the source frame's size through an `OnSizeChanged` HookScript on Orbit's own frame (permanent, gated by dialog state) | prior art (Orbit 3.33, `DialogPreviewGeometry.lua:229-285`) |
| While a session is open, plugins read positions from the draft. For plugins without their own preview path, a debounced (0.05 s) event re-runs `ApplySettings` on the **real** frame, out of combat only. Boss and group frames use their own refresh path | prior art (Orbit 3.33, `Core/Plugin/Mixin/PluginCanvasMixin.lua:12-16, 45-70`; `CanvasSession.lua:351-362`; `Core/Plugin/Lifecycle.lua:202-206`) |

### 3.3 Parts, drag, snap and dock

| Fact | Source |
| --- | --- |
| A plugin attaches each part with `ComponentDrag:Attach(part, frame, options)` using a key that must pass a catalogue check (aliases, retired keys, `UserAuraN`). Its `ApplySettings` reads `GetComponentPositions` and calls `RestoreFramePositions` | prior art (Orbit 3.33, `ComponentRegistry.lua:29-83, 313-411`; `ComponentCatalog.lua:30-71`; `Plugins/UnitFrames/Player/PlayerFrame.lua:480-489, 643-645`) |
| For a texture or font string, `Attach` creates a host frame under the part's parent and **reparents the part into it** so it can have a frame level | prior art (Orbit 3.33, `PositionUtils.lua:141-153`) |
| The editor infers each part's kind (FontString, Texture, IconFrame, CyclingAtlas, Aura, AuraBars, CastBar, Power, Portrait) from hard-coded key lists and duck typing. An unknown kind silently becomes a non-interactive 4-letter placeholder | prior art (Orbit 3.33, `CanvasModeDrag.lua:12-95, 186-194`; `Creators/Registry.lua:14-21`) |
| A short press opens settings; a press that moves becomes a drag; overlapping parts under the cursor get a menu to pick one | prior art (Orbit 3.33, `ComponentSelection.lua:129-180, 263-304`) |
| Free parts snap to the frame box (same-side lines) and to siblings (3x3 edges and centers): a 2-physical-pixel grid when nothing snapped, a 2-pixel threshold divided by zoom, a doubled center magnet, and 1.5x hysteresis before letting go. Shift turns snapping off | prior art (Orbit 3.33, `SnapEngine.lua:9-13, 258-312`; `CanvasComponentDrag.lua:24-34, 232`) |
| Width- or height-synced bars dock flush to an edge of the frame or of another docked part (6-pixel threshold), take a left, center or right slot, and stretch to fit. Corners can dock too. The wheel changes the gap by 1 px (10 with Shift) | prior art (Orbit 3.33, `SnapEngine.lua:68-100`; `CanvasComponentDrag.lua:236-300, 518-531`; `CanvasSnapTargets.lua:28-31`) |
| Guides are colored (one color for left and top, one for right and bottom, one for center), with a live anchor and offset readout | prior art (Orbit 3.33, `SmartGuides.lua:9-15`) |
| Arrow keys nudge 1 px, Shift+arrow 10 px, with key repeat; Ctrl+wheel sets the layer | prior art (Orbit 3.33, `Dialog.lua:123-159`; `DialogComponentEdits.lua:172`; `Init.lua:83-84`) |
| Dropping a part on the dock strip disables it; clicking its icon restores it; right-click deletes a user aura container. Health text and Status are a hard-coded exclusive pair | prior art (Orbit 3.33, `Dock.lua:257-383`; `DockRestore.lua:135-175`; `Init.lua:76`) |

### 3.4 Anchoring and the saved record

| Fact | Source |
| --- | --- |
| A part within 5 units of the frame's center on an axis anchors to CENTER; otherwise to the side its center lies on. Text and aura parts measure to their near edge and flip their justification when they sit outside the frame | prior art (Orbit 3.33, `Core/EditMode/Frame/Position/Components/ComponentPlacementGeometry.lua:10, 136-224`) |
| Each position is a version-3 record, checked by a validator. A free record holds the anchor box (inside or outside the border), a policy, anchor sides, and **integer physical-pixel offsets** as the canonical values, plus older float copies for compatibility. A dock record holds edge, target, slot, offsets, span and sync flags | prior art (Orbit 3.33, `ComponentPlacementRecord.lua:3-200`; `ComponentPlacementDock.lua:98-115`) |
| A 221-line compatibility layer migrates older records | prior art (Orbit 3.33, `ComponentPlacementCompatibility.lua`) |
| Records are saved per plugin and per frame index, or in a shared "global" slot when a plugin syncs text styles | prior art (Orbit 3.33, `CanvasSession.lua:61-71`) |

### 3.5 Settings, preview data and transactions

| Fact | Source |
| --- | --- |
| A keyed schema maps each part to controls (sliders, dropdowns, checkboxes, color curves, fonts, format inputs). Some write plugin settings; the rest write overrides into the part's record. Capability flags hide controls a plugin does not support | prior art (Orbit 3.33, `Settings/ComponentSettingsSchema.lua:24-649`; `ComponentSettingsEdits.lua:35-101`) |
| Text previews show the live source text when it is not secret, and sample text otherwise; aura and cast previews use sample icons and names | prior art (Orbit 3.33, `Creators/FontStringCreator.lua:13-77, 203-213`) |
| Every edit is staged in one session transaction, with a sentinel for deleted keys and a captured context that refuses writes after a profile or variant change. Cancel rolls back. Reset stages defaults and can still be cancelled. Copy From imports another frame's layout. There is no undo stack | prior art (Orbit 3.33, `CanvasSession.lua:10-72, 313-349`; `DialogActions.lua:295-549`) |
| Apply is not atomic: positions are written before pending plugin settings, and it hard-deletes removed user aura containers | prior art (Orbit 3.33, `DialogActions.lua:120-133, 318-331`) |
| On `PLAYER_REGEN_DISABLED` the dialog hides and the session goes quiet (the live frame reads saved settings again at once); the real Cancel waits for a post-combat reconciler | prior art (Orbit 3.33, `Dialog.lua:11-15, 197-240`; `CanvasSession.lua:74-76, 296-302`) |
| Secret sizes are checked everywhere; if any size is secret, the live layout takes a path that does not measure | prior art (Orbit 3.33, `ComponentRegistry.lua:101-130, 340-369`) |
| Extras: a one-time guided tour (its "done" flag is saved before it starts) and a `/canvas` diagnostics report | prior art (Orbit 3.33, `CanvasModeTour.lua`; `Dialog.lua:341-348`; `CanvasDiagnostics.lua:727-735`) |
| Escape closes the dialog through an `InsecureKeyboardInputPropagatorTemplate` child, not `UISpecialFrames`, hidden in combat. It swallows every Escape while visible, without checking spell targeting or Blizzard windows that should get the key first | prior art (Orbit 3.33, `LibOrbitUI-1.0/Core/EscapeClose.lua:4, 61-102`) |

### 3.6 Why it feels so good

A zoomable, pixel-exact replica; one transaction so Cancel is always safe; magnetic snapping with hysteresis and colored guides; bars that dock flush and stretch; drag to the dock to disable a part; a picker for overlapping parts; keyboard nudging; a live readout; Reset and Copy From; a guided tour. unverified (our judgement from the code; not used in the game)

## 4. Plugin architecture and developer API

| Fact | Source |
| --- | --- |
| The addon table is the global `_G.Orbit`; third parties get the same internals as Orbit's own plugins. `OrbitAPI` is small (state, resets, unlock, version, inspect) | prior art (Orbit 3.33, `Core/Init.lua:92`; `Core/API.lua:10-239`) |
| `Orbit:RegisterPlugin(name, systemId, mixin)` mixes a frozen base mixin with the plugin's table (defaults, `supportedClients`, `requires`, `canvasMode`, `liveToggle` and more), builds the object with `CreateFromMixins` and calls `Init` | prior art (Orbit 3.33, `Init.lua:35-50`; `Core/Plugin/Registry.lua:40-54`; `PluginMixin.lua:34-44`) |
| Lifecycle: a generation-counted state machine (unconstructed, inactive, active, failed). Hooks run through an error handler; an `OnLoad` failure latches the plugin as failed. Transitions in combat wait for a reconciler. `Cleanup` releases timers, bus subscriptions, Edit Mode callbacks and queued applies, and parks the frame | prior art (Orbit 3.33, `Core/Plugin/Lifecycle.lua:6-29, 48-119, 177-235, 406-526`) |
| An apply queue keeps one job per plugin, coalesces, rejects stale generations, runs one plugin per frame, and defers in combat (required, because many Orbit frames are secure unit buttons) | prior art (Orbit 3.33, `ApplyQueue.lua:85-280`; `TargetFrame.lua:539`) |
| Settings resolve in four layers: open Canvas draft, variant patch, stored profile value, frozen defaults. Settings pages are declarative schemas; every write checks a captured context (profile, character, spec, variant, revision) | prior art (Orbit 3.33, `PluginSettingsMixin.lua:102-185`; `Core/Config/Schema/ConfigRenderer.lua:194-219, 365-372`; `VariantService.lua:132-211`) |
| Joining Orbit's Edit Mode: own a `UIParent` frame, set `systemIndex`, `editModeName`, `anchorOptions`, then call `FramePersistence:AttachSettingsListener` and `RestorePosition` | prior art (Orbit 3.33, `Core/EditMode/Frame/Position/Persistence.lua:454-560`; `Plugins/ErrorMessages/ErrorMessages.lua:507-528`) |
| Joining Canvas Mode: `canvasMode = true` plus one `ComponentDrag:Attach` per part | prior art (Orbit 3.33, `PlayerFrame.lua:18, 480-489`) |
| Profiles: layout profiles and account profiles; a switch is refused in combat and can be vetoed by registered barriers (an open edit session, a drag). Per-spec behaviour comes from small "variant" patches chosen by spec and content type | prior art (Orbit 3.33, `ProfileManager.lua:35-155, 286-420`; `VariantAssignments.lua:2-36`; `VariantResolver.lua:101-140`) |
| Visibility: a pure priority function (Edit Mode beats everything, then reveal, mounted, out of combat, mouseover, opacity, rule caps). Fading Blizzard frames uses per-instance `SetAlpha` post-hooks and writes fields onto them | prior art (Orbit 3.33, `VisibilityPolicy.lua:5-50`; `OOCFadeMixin.lua:524-581`; `NativeVisibilitySurfaces.lua:6-50`) |
| Migrations: 124 registered, each run once. A failure turns the whole suite off for the session, with no rollback | prior art (Orbit 3.33, `Migrations.lua:185-456`; `Init.lua:114-116`) |
| Companion AddOns embed their own `LibOrbitUI` copy. With an optional six-function bridge, Orbit takes over enablement, settings and Edit Mode; without it they run alone | prior art (Orbit 3.33, `LibOrbitUI-1.0/Addon/Addon.lua:16-171`) |

## 5. Forever, taint, combat and secret values

| Fact | Source |
| --- | --- |
| Client detection reads only the version from `GetBuildInfo`: 12.x is retail, 1.60 is forever, anything else is unknown and Orbit will not boot (a Forever 1.61 or a Retail 13.x would both stop it) | prior art (Orbit 3.33, `LibOrbitUI-1.0/Core/Client.lua:6-22`; `Init.lua:96-97`) |
| Per plugin: ready, pending or unsupported, from `supportedClients` and an optional `GetClientAvailability`, re-checked on `ADDON_LOADED` and `PLAYER_ENTERING_WORLD` | prior art (Orbit 3.33, `Core/Plugin/Availability.lua:5-77`) |
| No Forever branch in the Edit Mode subsystem, LibOrbitUI movement or MoveMore. In Canvas Mode the only one is a button offset | prior art (Orbit 3.33, grep; `Core/CanvasMode/Init.lua:6, 45-48`) |
| Forever's Blizzard_EditMode is the full shared manager with Camelot overrides. `C_EditMode` has 12 functions; `Enum.EditModeSystem` has 31 values, including `TotemActionBar` 25 and `SwingTimer` 29. Every method Orbit calls exists there | verified (Blizzard source): `Blizzard_EditMode.toc`, `Camelot/EditModeManagerOverrides.lua`; `bun run api C_EditMode`, `bun run api Enum.EditModeSystem` |
| `EditModeManager.lua` has no combat handler of its own (no `PLAYER_REGEN_DISABLED`); only `ClearSelectedSystem` checks combat | verified (Blizzard source): grep of `EditModeManager.lua` |
| On Forever, Orbit adopts Blizzard's `ActionButton1-12` into its container, hides `MainActionBar` by reparent and alpha, hooks each button, writes fields onto them, and swaps secure `type` attributes in `PreClick` out of combat. Pet, stance and possess bars use Blizzard's buttons on both clients. This conflicts with ADR-0005 | prior art (Orbit 3.33, `Plugins/ActionBars/ActionBarsForever.lua:26, 58-207, 281-405`; `ActionBarsContainer.lua:32, 315-394`; `ActionBarsRegistry.lua:126-150`) |
| On Forever, party and raid frames are hidden with a `visibility=hide` state driver that is never removed | prior art (Orbit 3.33, `Plugins/GroupFrames/GroupFrame.lua:79-103`) |
| Saved data is keyed by `forever:CLASS` instead of spec id, and by player GUID per character | prior art (Orbit 3.33, `Core/Foundation/CharacterContext.lua:8-36`) |
| Combat: a registry of about 80 named, idempotent reconcilers, marked dirty in combat and flushed after `PLAYER_REGEN_ENABLED` in the order first dirtied, before Orbit's own combat-end event. `ADDON_RESTRICTION_STATE_CHANGED` is handled per module, not centrally | prior art (Orbit 3.33, `Core/Infrastructure/CombatManager.lua:39-251`) |
| Secrets: health and cast bars pass secret values straight to secret-safe setters (duration objects with `SetTimerDuration`, `UnitHealthPercent` with a native color curve, `C_CurveUtil.EvaluateColorValueFromBoolean`). Unguarded comparisons on `isTradeskill` and `castBarID` are safe because Forever marks them `NeverSecret` | prior art (Orbit 3.33, `UnitButtonHealth.lua:79-143`; `UnitCastLifecycle.lua:65-195`); verified (Blizzard source): `bun run api UnitCastingInfo` |
| `issecretvalue` appears on 342 lines in 123 files, though a small helper module is referenced about 297 times. ADR-0016 rule 7 asks for one Secrets module | prior art (Orbit 3.33, `Core/Foundation/SecretValueUtils.lua`) |
| `securecall` and `securecallfunction` called from add-on code do not remove taint; Orbit relies on them throughout (reparenting, `ClearSelectedSystem`, `ClearAllPointsBase`) | verified (Blizzard source) for the semantics; prior art (Orbit 3.33, `NativeFrame.lua:25-31`) |

## 6. Skinning and windows

| Fact | Source |
| --- | --- |
| The theme is one flat key-value table read through `Orbit:GetTheme`, memoised. Each key maps to the bus events it fires (border, colors, backdrop, font, art), and every change also fires a general event. A full refresh is a tracked transaction with a revision and a "settled" outcome | prior art (Orbit 3.33, `Core/Infrastructure/SavedData.lua:6-42`; `Core/Plugin/ThemeSettings.lua:5-50, 128-457`) |
| Font changes are also broadcast on Blizzard's `EventRegistry` as `OrbitFontChanged` | prior art (Orbit 3.33, `ThemeSettings.lua:310`) |
| Borders go through one entry point, `Skin:SkinBorder`, routed to Masque (icons), a sliced or rounded overlay, or a flat pixel `BackdropTemplate` edge. Non-Masque results publish a render descriptor that masks and merged group borders read | prior art (Orbit 3.33, `Core/Skinning/Skin.lua:401-515`; `BorderRenderState.lua:86-157`) |
| Border styles are contour (soft, round, chamfer, notch, blade) times weight (nude, hairline, thick, two material arts); `lsm:<name>` takes any LibSharedMedia border | prior art (Orbit 3.33, `Core/Foundation/BorderStyleCatalog.lua:16-246`) |
| Sliced textures turn off pixel snapping (`SetSnapToPixelGrid(false)`, `SetTexelSnappingBias(0)`) so corners stay crisp; a custom 9-piece slice crops corners on small frames | prior art (Orbit 3.33, `Skin.lua:69-76`; `MediaSliceBorder.lua:70-191`); verified (Blizzard source): `SetTexelSnappingBias` accepts plain numbers from tainted code |
| Pixel model: one pixel = `768 / physical height` divided by the scale passed in. `Snap`, `EvenSnap` (two steps for centre-anchored frames so both edges land on the grid), `Multiple(n)` (at least 1), secret values pass through. `Pixel:Enforce` swaps size methods on Orbit's own frames only | prior art (Orbit 3.33, `LibOrbitUI-1.0/Rendering/Pixel.lua:13-224`) |
| **UI scale is forced on every login**: Orbit sets the `useUiScale` and `uiScale` CVars (0.65) and calls `UIParent:SetScale(0.64)` and `UpdateUIParentPosition()` even for players who never touched the setting | prior art (Orbit 3.33, `QoL/UserInterface/UserInterface.lua:9-99`) |
| Colours are pin curves where it matters (bars, backdrops); for secret values they compile to native `C_CurveUtil` color curves, cached per class or reaction | prior art (Orbit 3.33, `Core/Color/ColorCurveEngine.lua:8-126`) |
| Frame levels inside a frame come from fixed bands (border, icon border, overlay, glow, selection); across plugins a strata engine sets a HUD layer order | prior art (Orbit 3.33, `Core/Foundation/Constants.lua:45-70`; `Plugins/PluginManifest.lua:5-38`) |
| Settings windows: a `UIParent` child at DIALOG strata, movable and clamped, hidden on combat start, with Blizzard's close button and the `housing-basic-container` atlas (falls back to flat black when the atlas is missing). Popups and the Canvas dialog use `NineSlicePanelTemplate` with Blizzard's `ButtonFrameTemplateNoPortrait` layout | prior art (Orbit 3.33, `LibOrbitUI-1.0/Config/Dialogs/ConfigWindow.lua:11-76`; `DialogChrome.lua:3-18`; `Core/CanvasMode/Init.lua:128-135`); verified (Blizzard source): the atlas is referenced by `Blizzard_HouseEditor` in the Forever mirror |
| Blizzard windows: bags replaced (Blizzard's entry points post-hooked; on Forever only bags 0-5); the character window replaced on Retail only; chat kept inside an Orbit shell with art hidden and restored; the minimap reparented; the bag bar restyled with a record-and-restore of each texture; tooltips restyled in place with fields written onto `GameTooltip` and its status bar re-anchored | prior art (Orbit 3.33, `Plugins/Bags/BagsBlizzard.lua`; `Plugins/Character/Character.lua:11`; `Plugins/Chat/Native/ChatNativeArt.lua`; `Plugins/Minimap/MinimapCapture.lua`; `Plugins/MenuItems/BagBarSkin.lua:18-190`; `QoL/Tooltips/ManagedTooltipStyle.lua:169-333`) |

## 7. What VaultUI should learn, checked against our ADRs

| Idea | Fits? | Notes |
| --- | --- | --- |
| **Proxy overlay mover.** Drag an overlay of ours; apply the saved position to the real frame only at the drop, and only if the session generation still matches | Yes: ADR-0015 strategy 1, ADR-0016 rule 5 | The core of our unlock mode. Secure frames apply after combat through `AfterCombat` |
| **Presentation stand-in** for secure or protected frames while unlocked | Yes: strengthens ADR-0016 rules 5 and 6 | Never move a protected frame during a gesture |
| **Session generation counters** on every timer and deferred callback | Yes: ADR-0012 | Also for the kernel's enable/disable |
| **Staged session, one commit at the end**, with a discard path and profile-change barriers | Yes | Our own unlock mode; ties into handle.db |
| **Snapping with hysteresis**, visible colored guides, Shift for precision, Left Alt to peek, wheel for gap, arrow nudge (Shift x10) | Yes | Pure maths: write as pure functions, unit-tested headlessly (ADR-0017) |
| **Reading** Blizzard's grid and magnetism range while Edit Mode is open, so our grid lines up | Yes, read only | No writes, no registration |
| **Anchor graph** with physical and logical edges, cycle checks and fallbacks | Yes, later | Never let a protected frame anchor to our non-protected frame (ADR-0016 rule 6) |
| **Parts declared by key** through the plugin handle, with kind, preview builder and capabilities declared by the owner | Yes: ADR-0012 | Do not infer kinds from key names as Orbit does; fail loudly on an unknown kind |
| **Versioned, validated position record**: integer physical-pixel offsets from the nearest-side anchor of a named box; floats derived at run time, not stored | Yes: ADR-0034 for versioning | Avoids Orbit's compatibility debt. Physical pixels vs UI units is an owner decision |
| **Replica-based part editor** (Canvas-style) with Cancel, Reset, Copy From, dock tray, overlap picker, live readout | Yes, for our own frames only | Close on combat start; defer the rollback with our queue |
| **Fake or non-secret preview data** behind a per-plugin hook | Yes: ADR-0016 rules 8-9 | Never measure a secret |
| **Reconciler-style combat queue**: named, idempotent "converge" callbacks marked dirty in combat | Yes, improves ADR-0016 rule 5 | Also drive it from `ADDON_RESTRICTION_STATE_CHANGED`, which Orbit does not |
| **Per-plugin availability** (ready, pending, unsupported with a reason) | Yes: ADR-0004, ADR-0012 | Detect the client once through our Client seam, not by version number alone |
| **Declarative settings schema** and a stale-context guard on every write | Yes: ADR-0040 page registry | Add a binding epoch to our renderer |
| **One border entry point with a render descriptor**, contour x weight, a "nude" weight | Yes: ADR-0029, ADR-0030 | Keep descriptors in our weak tables (ADR-0016 rule 2) |
| **Pixel module with `EvenSnap`** and a re-layout registry on display changes | Yes | Our `Paint.lua` lacks `EvenSnap` and the registry |
| **Turn off pixel snapping on sliced textures** | Yes, after a probe | Probe O9 |
| **Record and restore** every Blizzard region we restyle, in our own weak table | Yes: ADR-0005 skins, ADR-0016 rule 2 | Allows live un-skinning without a reload |
| **Choose optional art by testing the atlas**, with token fallbacks | Yes: ADR-0004 | |
| **Panel moving in the MoveMore style** (global post-hooks on `ShowUIPanel` and `UpdateUIPanelPositions`) | Yes: ADR-0015 strategy 2, ADR-0016 rule 1 | State in weak tables, not `_mm*` fields |
| **Escape propagator child** instead of `UISpecialFrames` | Partly: ADR-0040 | Orbit's version swallows every Escape; ours already checks more |
| **Joining Blizzard's Edit Mode visually**: listen to `EditMode.Enter`/`Exit` and show our own overlays at the same time | Not decided: ADR-0015 defers it | See section 9. Listening is not registering, so it does not break "never register frames"; anything more does |
| Use Blizzard's `EditModeSystemSelectionTemplate` for our overlays | No | Conflicts with our design system (ADR-0013, ADR-0057) and depends on template internals. Draw our own |

## 8. What is not doable or is risky

| Item | Why |
| --- | --- |
| Moving Blizzard's Edit Mode systems with `SetPoint` | Taints Edit Mode (ADR-0015). Orbit does not do it either; it replaces those frames instead |
| Registering our frames as Edit Mode systems | Taints Edit Mode; positions would live in Blizzard layouts (ADR-0015) |
| Entering or closing Edit Mode from add-on code (`ShowUIPanel` / `HideUIPanel` on the manager, even through `securecall`) | Runs Blizzard's enter and exit tainted; closing on combat start throws away unsaved Blizzard layout edits. Note: ADR-0015 promises a button "that opens Edit Mode", which has the same concern (probe O2) |
| Writing into `FramesBlockingEditMode` through `BlockEnteringEditMode` | A Blizzard table written by add-on code, read later by `CanEnterEditMode`. Whether ADR-0015 counts it as "registering" is an owner question; we recommend not using it |
| Minimizing, re-anchoring or re-laying-out `EditModeManagerFrame`; rewriting the game menu's Edit Mode button; deleting Blizzard chat lines | Direct writes on Blizzard frames (ADR-0016 rules 1-2) |
| Writing fields onto Blizzard frames (`_orbit*`, `_mm*`, on tooltips, buttons, panels) | ADR-0016 rule 2 |
| Parking frames with `UnregisterAllEvents` and no re-registration | The Blizzard frame stays dead until reload; ADR-0005 says turning a module off restores Blizzard's frame on reload, which is fine, but live un-parking is not possible this way |
| Adopting Blizzard's action buttons on Forever | ADR-0005 says we build our own `SecureActionButtonTemplate` buttons. Why Orbit chose otherwise on Forever is open (O10) |
| Forcing `UIParent:SetScale` and the `uiScale` CVar | Changes every AddOn's layout; offer a recommended value instead |
| Exposing the whole addon table as a global plugin API | ADR-0012 (one sealed global, capability handles) |
| Inferring part kinds from key names in the engine | ADR-0012: owners declare hook points; the kernel does not know plugin semantics |
| A global `/canvas` command | ADR-0044: everything under `/vui` |
| Editing parts inside Blizzard frames (Canvas on Blizzard frames) | Needs reparenting Blizzard regions into host frames (ADR-0016) |
| Editing in combat | Neither Orbit nor we can move protected frames in combat; the editor closes |

## 9. Edit Mode: three options for VaultUI

| Option | What it means | Cost | Risk | ADR-0015 |
| --- | --- | --- | --- | --- |
| A. Own unlock mode only | `/vui unlock` (and a window button) shows our overlays; Edit Mode systems show "managed by Edit Mode" | Lowest | Lowest | As written |
| B. A plus a read-only Edit Mode link | Also show our overlays while Blizzard's Edit Mode is open, through `EventRegistry` `EditMode.Enter`/`Exit` only. No calls into the manager, no hooks, no blocker; optionally one `hooksecurefunc` on `SelectSystem` for mutual exclusion (a frame-method hook, needing a reason comment and an in-game check under ADR-0016 rule 1) | Small on top of A (the same overlays and session code) | Low, to be confirmed by probes O1, O3, O4 | A new ADR that fills the deferred slot; it does not supersede "never register frames" |
| C. Orbit-style deep integration | B plus entering Edit Mode from our UI, closing it in combat, blocking native entry, reshaping the manager window, re-skinning the game menu button | High (Orbit's session code alone is about 950 lines, plus the game-menu and chrome parts) | High: several ADR-0016 violations, fragile to Blizzard changes | Would supersede ADR-0015 and need exceptions to ADR-0016 |

We recommend A now and B later, never C.

## Probes

| Id | Question | How |
| --- | --- | --- |
| O1 | Does a VaultUI `EventRegistry` callback for `EditMode.Enter` that only shows our own overlays leave any taint in Edit Mode (saving a layout, then using protected HUD systems)? | VaultLab, `/console taintLog 2`; enter Edit Mode, move a Blizzard system, Save, leave, fight a dummy; read `taint.log` |
| O2 | Does opening Edit Mode from our own button (`ShowUIPanel(EditModeManagerFrame)` from add-on code) taint Edit Mode or cause `ADDON_ACTION_BLOCKED` later? ADR-0015 promises such a button | Same set-up; compare with opening from the game menu |
| O3 | What does Blizzard's Edit Mode do by itself when combat starts with it open (stay open, close, lock)? | Open Edit Mode, attack a training dummy |
| O4 | Does a `hooksecurefunc` on `EditModeManagerFrame:SelectSystem` cause taint reports? | Hook with a no-op that only clears our selection; repeat O1 |
| O5 | Does `EventRegistry` fire `EditMode.Exit` when another panel (Settings, Quick Keybind) locks Edit Mode, or does it skip it as Orbit assumes? | Open Settings from inside Edit Mode; log both events |
| O6 | Do our overlays on secure frames hide correctly with a `[combat] hide` state driver, and does a drop queued in combat apply cleanly after? | Unlock, start combat mid-drag |
| O7 | Does Blizzard's grid (`EditModeMagnetismManager`) read the same spacing at UI scales 0.64 and 1.0? | Print the values with Edit Mode open |
| O8 | Does a scaled `TransformLayer` (zoom 0.5x to 5x) render our borders and text acceptably on Forever? | VaultLab prototype viewport |
| O9 | Do `SetSnapToPixelGrid(false)` and `SetTexelSnappingBias(0)` remove corner shimmer on sliced masks at non-integer scales? | VaultLab, rounded card at several scales |
| O10 | Why does Orbit adopt Blizzard's `ActionButton1-12` on Forever? Is there a Forever limit on `SecureActionButtonTemplate`, paging or bindings that ADR-0005 has not met? | Build one own action button in VaultLab and test paging, vehicle and bindings |
| O11 | Does the `housing-basic-container` atlas resolve at run time on Forever? (Only matters if we ever borrow it; we do not plan to) | `C_Texture.GetAtlasInfo` |
| O12 | Should part positions be stored in physical pixels or UI units? Check what changes when the UI scale changes | Save a part at scale 0.64, switch to 1.0 |

## Verification

Each study was checked by a second reader against the Orbit source, the Blizzard mirror and `bun run api`.

Confirmed: no `RegisterSystemFrame`, `C_EditMode` or `EditModeSystemMixin` use; the overlay template pattern; the `SelectSystem` and `ClearSelectedSystem` post-hooks; snapping thresholds and the one-way use of Blizzard's magnetism; the proxy-overlay mover; MoveMore's global post-hooks; the Canvas replica, record format, transaction, snapping and dock; the plugin lifecycle, apply queue, settings layers and variants; client detection; Forever's Edit Mode surface (12 functions, 31 systems); the pixel model; the border router.

Corrected from the first readings:

- Orbit does register with a Blizzard manager (the entry blocker) and reads several manager states; it is "not a system", not "no contact".
- `SwitchAuraDataProvider` runs only when finishing a suspended session, not at combat start. The 2-second delay covers only unblocking and the retry. Combat entry usually **ends** Blizzard's session and reverts unsaved Blizzard edits, rather than suspending it.
- ManagerChrome is minimized by default and runs at load and login, hiding Blizzard's Save and Revert.
- Live Canvas preview re-applies the **real** frame, not the replica, and not for boss and group frames.
- `ComponentDrag:Attach` reparents textures and font strings into host frames.
- Canvas Apply is not atomic; the tour flag is saved before the tour starts; Shift+arrow is 10 px.
- The "forever" portrait borders and material border weight are options on both clients, not Forever branches.
- Orbit's apply queue must defer in combat (its frames include secure unit buttons); it is not merely cautious.
- Forever's `UnitCastingInfo` fields `isTradeskill` and `castBarID` are `NeverSecret`, so Orbit's unguarded comparisons are safe.
- UI scale is forced on every login, not only when the player sets it.
- `StaticPopupDialogs` and `SlashCmdList` key additions are standard practice; the known taint vector is calling `StaticPopup_Show` from tainted code.
- Tooltip field writes rarely spread taint in practice, but still break ADR-0016 rule 2; the status-bar re-anchoring is the more practical risk.
- `Unpark` never re-registers the events `Park` removed.

Still unverified: the anchor graph's slot and fallback rules in full; how companion AddOns (Portal, Compass) build their bridge (not in the zip); everything in the Probes table.

## Open questions

Decided on 2026-12-21 in [ADR-0070](../decisions/ADR-0070-our-own-unlock-mode-first-edit-mode-overlays-after-probes.md): our own unlock mode first (option A), Edit Mode overlays (option B) only after probes O1 to O5, never option C; positions in VaultUI profiles. The questions below that are still open go to the unlock mode and part editor ADRs.

- Should VaultUI's overlays also appear when Blizzard's Edit Mode opens (option B), or only in our own unlock mode? Needs probes O1 to O5 and an ADR.
- Positions per VaultUI profile (as Orbit) or per Blizzard layout? We recommend per profile; the UI must then say that Blizzard's Save and Revert do not affect VaultUI frames.
- Should the part editor preview the draft on the live frame (as Orbit) or only on Apply, given the cost of re-laying out secure frames?
- Do we want an undo stack, or is session Cancel plus Reset enough?
- Which frames get the part editor in v1: unit frames only, or also bars, the cast bar and the VaultUI window's own parts?
- Physical pixels or UI units in saved records (O12)?

## Sources

- prior art (Orbit 3.33), `.cache/orbit/src/Orbit/` (All Rights Reserved; read only, never copied): `README.md`, `CONTRIBUTE.md`, `Core/Init.lua`, `Core/API.lua`, `Core/EditMode/` (Session, Frame/Selection, Frame/Position, Preview, PositionManager, NativeFrame, CreationDropZones), `Core/CanvasMode/`, `Core/Plugin/`, `Core/Config/`, `Core/Skinning/`, `Core/Foundation/`, `Core/Infrastructure/`, `Core/Libs/LibOrbitUI-1.0/` (Core, Movement, Addon, Config, Rendering), `Plugins/` (UnitFrames, GroupFrames, ActionBars, Bags, Chat, Minimap, MenuItems, ErrorMessages), `QoL/MoveMore/`, `QoL/UserInterface/`, `QoL/Tooltips/`.
- verified (Blizzard source), `.cache/wow-ui-source/Interface/AddOns/`: `Blizzard_EditMode/` (`Blizzard_EditMode.toc`, `Shared/EditModeManager.lua`, `Shared/EditModeSystemTemplates.xml`, `Shared/EditModeUtil.lua`, `Camelot/EditModeManagerOverrides.lua`), `Blizzard_SharedXMLBase/CallbackRegistry.lua`, `GameMenuFrame.lua`, `UIPanelWindows.lua`, `Blizzard_HouseEditor`. API docs via `bun run api`: `C_EditMode`, `Enum.EditModeSystem`, `UnitCastingInfo`, `UnitHealthPercent`, `SetTexelSnappingBias`.
- verified (local): [ADR-0005](../decisions/ADR-0005-replace-the-core-hud-with-vaultui-frames.md), [ADR-0012](../decisions/README.md), [ADR-0015](../decisions/ADR-0015-moving-frames-one-mover-per-kind-strategies.md), ADR-0016, ADR-0040, ADR-0044, [research 09](09-blizzard-frame-customization.md), [research 12](12-plugin-architecture-lua.md), `docs/plan/PLAN.md` (unlock mode not yet built).
