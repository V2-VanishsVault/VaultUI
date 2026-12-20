---@meta
-- VaultComponentsLib public API: VCL.Glow (since contract 0.8, the Effects surface; ADR-0050).
-- Read by the Lua language server, never loaded by the game.
--
-- Glows on a frame or region: engine effects from AnimationGroups, no OnUpdate per glow. Where the
-- client refuses a texture scroll (Forever 1.60.1: marching-ants, light-pillar's noise), the
-- library's one shared ticker moves the texture coordinates instead. Effect ids are
-- part of the Effects surface. The glow frame is ours, parented to the host frame (a texture host's
-- parent), anchored around it, one frame level above it; it hides, scales and fades with the host.
-- A gate shows or hides the glow by a boolean that may be secret, through
-- VCL.Secrets.GateAlpha: a plain false also stops the animations; a secret gate keeps them running
-- behind alpha 0. Caps: 40 glows per owner (default owner "?") and 120 in all (probe G6 may change
-- them). Under reduced motion every glow shows as a still border-glow.

---@class VCL
local VCL = {}

---The effects. Engine only, with VCL's own textures (13): border-glow, marching-ants, corner-lock,
---shine-sweep, pulse-ring, double-thump, flash, star-scatter, satellites, cinders, light-pillar,
---ground-rings, firefly. With the media AddOn (4): rune-circle, whirl, bloom, candle.
---charge-ring is added after probe G3. Since contract 0.8.
---@alias VCL.GlowId "border-glow"|"marching-ants"|"corner-lock"|"shine-sweep"|"pulse-ring"|"double-thump"|"flash"|"star-scatter"|"satellites"|"cinders"|"light-pillar"|"ground-rings"|"firefly"|"rune-circle"|"whirl"|"bloom"|"candle"

---"icon": drawn around an icon or button. "world": anchored to a point, for a scene (light-pillar,
---ground-rings, rune-circle, firefly, whirl, candle). Since contract 0.8.
---@alias VCL.GlowGroup "icon"|"world"

---Since contract 0.8.
---@class VCL.GlowOpts
---@field owner? string                    # the caller's name, for the per-owner cap; default "?"
---@field key? string                      # one glow per host and key; default the effect id
---@field color? VCL.ColorRef             # default the effect's own color, else $primary
---@field intensity? number                # plain 0..1; default 1
---@field speed? number                    # plain multiplier, set at start; default 1
---@field size? number                     # relative to the host; default 1
---@field gate? boolean|any                # a boolean that may be secret; default shown
---@field replay? number                  # flash only: repeat every `replay` seconds (plain, above 0.25) while shown, for previews; default once

---What Start returns. Opaque: pass the host and the key to Stop and SetGate. Since contract 0.8.
---@class VCL.GlowHandle
---@field id VCL.GlowId                    # read only
---@field key string                       # read only

---Since contract 0.8.
---@class VCL.GlowInfo
---@field id VCL.GlowId
---@field label string
---@field group VCL.GlowGroup
---@field needs? "media"                   # set when the media AddOn is missing

---@class VCL.GlowApi
local Glow = {}

---Starts a glow on a frame or region. Returns a handle, or nil and "cap", "needs-media" or
---"unknown". Since contract 0.8.
---@param host Frame|Region
---@param id VCL.GlowId
---@param opts? VCL.GlowOpts
---@return VCL.GlowHandle|nil handle, "cap"|"needs-media"|"unknown"|nil reason
function Glow.Start(host, id, opts) end

---Stops a glow (by key), or every glow on the host when key is nil: cancels its timers and returns
---its pieces to the pool. Since contract 0.8.
---@param host Frame|Region
---@param key? string
function Glow.Stop(host, key) end

---Applies a new gate value (a boolean that may be secret). Since contract 0.8.
---@param host Frame|Region
---@param key string
---@param value boolean|any
function Glow.SetGate(host, key, value) end

---The effects that are built, as new tables. Since contract 0.8.
---@return VCL.GlowInfo[]
function Glow.Effects() end

---@type VCL.GlowApi
VCL.Glow = Glow
