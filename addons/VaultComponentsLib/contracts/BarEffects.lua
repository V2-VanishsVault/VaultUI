---@meta
-- VaultComponentsLib public API: VCL.BarEffects (since contract 0.8, the Effects surface; ADR-0049).
-- Read by the Lua language server, never loaded by the game.
--
-- Effects built from the engine's own AnimationGroups, anchors and curves, on any StatusBar the
-- caller owns. Effect and preset ids are part of the Effects surface. Nothing here reads, compares
-- or measures a bar's value: health and power are secret (ADR-0016). A secret is only passed on to
-- SetValue, SetMinMaxValues, SetAlpha, SetVertexColor or SetAlphaFromBoolean, through ns.Secrets.
-- A curve result goes to a container frame's SetAlpha, never to a region with an alpha animation.
--
-- Unit sources: one frame per unit uses RegisterUnitEvent for UNIT_HEALTH and UNIT_MAXHEALTH (or
-- UNIT_POWER_UPDATE and UNIT_MAXPOWER); events mark the unit dirty and one shared C_Timer.After(0)
-- flushes every dirty unit. The flush feeds our effect bars with UnitHealth and UnitHealthMax (or
-- the power calls) and evaluates each curve with UnitHealthPercent or UnitPowerPercent, all under
-- pcall: on a unit the client refuses, the effect shows its still look.
--
-- Caps: at most 3 effects per bar and 200 running AnimationGroups across all bars (until probe A6).
-- Ambient groups stop while the bar is hidden. Reduced motion (VCL.Animate.IsReducedMotion):
-- ambient loops stop and stay still, one-shots become a short fade or are skipped, and the effects
-- that carry information (wake, spectrum, redline) stay.

---@class VCL
local VCL = {}

---The effects (labels in brackets). Since contract 0.8.
---  wake (Wake)            an eased loss bar under an instant gain bar
---  current (Current)      a noise texture scrolled along the fill
---  undertow (Undertow)    two current layers, opposite directions
---  updraft (Updraft)      sprites rising from the fill
---  edge-lamp (Edge lamp)  a glow on the fill edge, pulsing
---  wavefront (Wavefront)  a wave strip on the fill edge, scrolled
---  sheen (Sheen)          a band of light across the bar
---  ping (Ping)            a one-shot flash on the fill edge
---  redline (Redline)      a pulse shown below the low threshold
---  throb (Throb)          slow and fast pulses crossfaded by the level
---  brim (Brim)            sparkles shown near full (the high threshold)
---  spectrum (Spectrum)    three tinted fills crossfaded by the level
---  barber (Barber)        diagonal stripes scrolled along the fill
---  breathe (Breathe)      an additive copy of the fill, breathing
---@alias VCL.BarEffectId "wake"|"current"|"undertow"|"updraft"|"edge-lamp"|"wavefront"|"sheen"|"ping"|"redline"|"throb"|"brim"|"spectrum"|"barber"|"breathe"

---The presets: a bar texture from the media AddOn, a tint and effects. Since contract 0.8.
---  molten   bar-fire, current + edge-lamp, warning
---  frost    bar-frost, sheen + wavefront, info
---  arcane   bar-arcane, undertow + updraft, primary
---  verdant  bar-nature, breathe + updraft, success
---  void     bar-shadow, current + throb, tertiary
---  holy     bar-holy, sheen + brim, highlight
---  class    bar-soft, sheen, the player's class color
---@alias VCL.BarPresetId "molten"|"frost"|"arcane"|"verdant"|"void"|"holy"|"class"

---Where an effect's level comes from. Since contract 0.8.
---  { unit = "player", power = nil }   health of a unit; with `power` (an Enum.PowerType value),
---                                     that power. Values stay secret
---  { level = 0.5 }                    a plain 0..1 level, for previews (VCL.BarEffects.SetLevel)
---Without a source, the caller feeds the bars with VCL.BarEffects.SetValue.
---@class VCL.BarEffectSource
---@field unit? string
---@field power? integer
---@field level? number

---Since contract 0.8.
---@class VCL.BarEffectOpts
---@field key? string                      # one effect per bar and key; default the effect id
---@field color? VCL.ColorRef              # the effect's tint
---@field lossColor? VCL.ColorRef          # wake: the eased loss bar
---@field gainColor? VCL.ColorRef          # wake: the instant bar
---@field intensity? number                # plain 0..1; default 1
---@field speed? number                    # plain multiplier of every loop's rate; default 1
---@field source? VCL.BarEffectSource
---@field thresholds? { low?: number, high?: number } # plain 0..1 levels: redline and throb use
---                                         # `low`, brim uses `high`; default each effect's own

---What Attach returns. Opaque: pass the bar and the key to Detach. Since contract 0.8.
---@class VCL.BarEffectHandle
---@field id VCL.BarEffectId               # read only
---@field key string                       # read only

---Since contract 0.8.
---@class VCL.BarEffectInfo
---@field id VCL.BarEffectId
---@field label string
---@field needs? "media"                   # set when the media AddOn is missing

---Since contract 0.8.
---@class VCL.BarPresetInfo
---@field id VCL.BarPresetId
---@field label string
---@field texture string                   # the bar texture key, e.g. "bar-fire"
---@field effects VCL.BarEffectId[]
---@field color VCL.ColorRef               # the tint
---@field needs? "media"                   # set when the media AddOn is missing

---@class VCL.BarEffectsApi
local BarEffects = {}

---Builds an effect on a StatusBar you own. Returns a handle, or nil and "cap" (3 per bar, 200
---running groups), "needs-media" (it needs the media AddOn's textures) or "unknown" (no such
---effect). When a probe-dependent part is refused, the effect uses its fallback. Since 0.8.
---@param statusBar StatusBar
---@param id VCL.BarEffectId
---@param opts? VCL.BarEffectOpts
---@return VCL.BarEffectHandle|nil handle, "cap"|"needs-media"|"unknown"|nil reason
function BarEffects.Attach(statusBar, id, opts) end

---Stops and releases one effect (by key), or every effect on the bar when key is nil. Since 0.8.
---@param statusBar StatusBar
---@param key? string
function BarEffects.Detach(statusBar, key) end

---Passes a value (secret or not) and its range to your bar and to every effect bar of ours on it,
---without reading them. `smooth` uses Enum.StatusBarInterpolation.ExponentialEaseOut. For callers
---that feed their own bars. Since contract 0.8.
---@param statusBar StatusBar
---@param value number|any
---@param min number|any
---@param max number|any
---@param smooth? boolean
function BarEffects.SetValue(statusBar, value, min, max, smooth) end

---Sets the level of a bar whose effects use a `{ level }` source: a plain 0..1 number. Curves are
---evaluated in Lua, because the value is plain. Since contract 0.8.
---@param statusBar StatusBar
---@param level number
function BarEffects.SetLevel(statusBar, level) end

---Plays the bar's one-shot effects now (ping). Since contract 0.8.
---@param statusBar StatusBar
function BarEffects.Ping(statusBar) end

---Sets the bar texture and tint of a preset and attaches its effects. Without the media AddOn it
---uses VCL's "white" texture with the same effects. Returns the handles attached (fewer than the
---preset's effects when a cap refuses one), or nil and "unknown". Since contract 0.8.
---@param statusBar StatusBar
---@param presetId VCL.BarPresetId
---@param opts? VCL.BarEffectOpts          # applied to each of the preset's effects
---@return VCL.BarEffectHandle[]|nil handles, "unknown"|nil reason
function BarEffects.ApplyPreset(statusBar, presetId, opts) end

---The effects that are built, as new tables. Since contract 0.8.
---@return VCL.BarEffectInfo[]
function BarEffects.Effects() end

---The presets, as new tables. Since contract 0.8.
---@return VCL.BarPresetInfo[]
function BarEffects.Presets() end

---@type VCL.BarEffectsApi
VCL.BarEffects = BarEffects
