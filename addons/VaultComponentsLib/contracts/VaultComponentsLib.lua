---@meta
-- VaultComponentsLib public API, contract 0.9 (ADR-0013; colors and themes ADR-0023; the part
-- model ADR-0071). This file is
-- the source of truth for what other AddOns may call. It is read by the Lua language server and
-- never loaded by the game.
-- Change it first, in the same change as the code. A breaking change needs an ADR.
--
-- Get the library with:  local VCL = LibStub("VaultComponentsLib-1.0", true)
--
-- Each component's props, class and methods are in contracts/Components/<Name>.lua (since
-- contract 0.7; Button's moved there unchanged). The language server reads the whole folder.
--
-- Surfaces (ADR-0034; the list can grow). Until 1.0 they share this one contract number, so a
-- surface's first version is the contract that added it:
--   Commands (VCL), Components, Tokens, Paint   before contract 0.8
--   Media    since contract 0.8: VCL.Fonts (contracts/Fonts.lua), VCL.Textures.AddPack, font family
--            keys, texture keys, and the LibSharedMedia names of both, which other AddOns save
--   Effects  since contract 0.8: VCL.BarEffects (contracts/BarEffects.lua), VCL.Glow
--            (contracts/Glow.lua), and their effect and preset ids
-- Animate's 0.8 additions (the scroll kind, VCL.Animate.Group, the new AnimSpec fields) stay where
-- VCL.Animate already was; they are not part of the two new surfaces.
--
-- Contract 0.8 also adds (ADR-0054, amended in place before any release): the Select component
-- (contracts/Components/Select.lua), VCL.IsPopupOpen, VCL.ClosePopups and VCL.Fonts.Status.
--
-- Contract 0.8 also takes the look of the vanishs-vault web components (ADR-0057, amended in place
-- before any release; docs/plan/web-look.md): the derived theme roles (VCL.ThemeResult),
-- Color.MixSRGB and Color.MixOKLCH, the part fields `frame` and `brightness`, textured rings, the
-- layer field `area`, the manifest's `stroke`, the AnimSpec field `hold`, and borderWidth values
-- in UI units. Its one change to an earlier meaning: the borderWidth tokens DEFAULT and thick are
-- now { units = n } (1.5 and 2.25 UI units snapped to whole pixels), not 1 and 2 pixels.
--
-- Contract 0.8 adds only (ADR-0034). Every addition is marked "since contract 0.8". Its one fix:
-- VCL.Media.Register no longer keeps a path that LibSharedMedia refused (a patch-level fix, so the
-- code matches what this contract always said).
--
-- Contract 0.9 also adds, amended in place before any release (ADR-0090): VCL.IconSets on the
-- Media surface, a registry of icon sets other AddOns ship (VaultUI Media's "vault-mono" and
-- "vault-color"), with VCL.IconSet, VCL.IconSetIcon, VCL.IconSetInfo, VCL.IconRef and
-- VCL.IconApplyOpts. Code only: no texture files in the library. Each is marked "since contract 0.9".
--
-- Contract 0.9 (ADR-0071, docs/plan/frames-and-windows.md phase F0) starts the part model. It adds
-- (each marked "since contract 0.9"): VCL.Parts and every component's part declarations
-- (VCL.PartDecl), the frozen key grammar (VCL.PartKey, VCL.ElementKey, VCL.ThemeScope,
-- VCL.ThemePath), the part fields `shape`, `glow` and the box `texture`, the layer field `key`
-- and `layers.replace`, the host shape prop and lock `shape`, and the token scales `shape`, `cut`
-- and `depth` (empty in 0.9). The painter does not draw shape, glow or a box texture yet (later
-- phases); 0.9 only resolves and merges them. Two existing behaviours change, each marked
-- "changed in contract 0.9": a part's `frame` merges field by field instead of replacing, and a
-- `layers` list whose entries all have a `key` merges by key (`layers.replace = true` restores
-- replacement). No Base look changes: tests/VaultComponentsLib/snapshot_spec.lua proves every
-- component resolves as under 0.8. One deprecation notice: `mask` (VCL.PartFields.mask), which
-- becomes an alias of `shape` when shapes are drawn (phase F2). Its support window is measured from
-- then: at least two minors and six months after that contract, and no earlier than 2027-12-31 and
-- contract 0.12 (contracts/Deprecations.lua). Keep using `mask` until then. The type
-- alias that was named VCL.Parts (part name -> fields) is VCL.PartMap since 0.9, because VCL.Parts
-- is now a function; the shape of the table is unchanged.
--
-- No slash command: the library registers none. The /vcl command was removed in contract 0.7
-- (ADR-0044) before any release. Its jobs are these functions (VCL.VERSION, VCL.GetGlobalStyle,
-- VCL.SetMode, VCL.GetMode) and, for players, VaultUI's /vui (version, mode, gallery).

---@class VCL
---@field VERSION string                 # release version, "x.y.z"
---@field MAJOR string                   # LibStub major, "VaultComponentsLib-1.0"
---@field MINOR integer                  # LibStub minor, derived from VERSION
---@field Client VCL.Client
---@field Secrets VCL.Secrets
---@field Color VCL.ColorApi
---@field Palette VCL.PaletteApi
---@field Media VCL.MediaApi
---@field Animate VCL.AnimateApi
---@field Gradient VCL.GradientApi
---@field Gradients VCL.GradientApi       # the same table as VCL.Gradient
---@field Textures VCL.TexturesApi        # since contract 0.8 (Media surface)
---@field Fonts VCL.FontsApi              # since contract 0.8 (Media surface; contracts/Fonts.lua)
---@field BarEffects VCL.BarEffectsApi    # since contract 0.8 (Effects surface; contracts/BarEffects.lua)
---@field Glow VCL.GlowApi                # since contract 0.8 (Effects surface; contracts/Glow.lua)
---@field IconSets VCL.IconSetsApi      # since contract 0.9 (Media surface; ADR-0090)
local VCL = {}

---True when the loaded library is at least `version`. Check it at load and show one clear message
---when the library is too old.
---@param version string "x.y.z"
---@return boolean
function VCL.AtLeast(version) end

-- ===========================================================================================
-- Client seam (ADR-0004)
-- ===========================================================================================

---@class VCL.Client
---@field version string                 # client version, e.g. "1.60.1"
---@field build integer
---@field interface integer              # 16001 on Forever
---@field projectId integer
---@field isForever boolean
---@field hasSecrets boolean
---@field hasRestrictions boolean
local Client = {}

---A dotted global path ("C_AddOns.GetAddOnMetadata"), or nil when any part is missing.
---@param path string
---@return any
function Client.Get(path) end

---True when the dotted global path names a function.
---@param path string
---@return boolean
function Client.Has(path) end

-- ===========================================================================================
-- Secret values (ADR-0016)
-- ===========================================================================================

---@class VCL.Secrets
local Secrets = {}

---@param value any
---@return boolean
function Secrets.IsSecret(value) end

---`value` when readable, otherwise nil.
---@param value any
---@return any
function Secrets.Plain(value) end

---@param value any
---@param fallback? string
---@return string|nil
function Secrets.String(value, fallback) end

---@param value any
---@param fallback? number
---@return number|nil
function Secrets.Number(value, fallback) end

---True when `value` may be a table key: not nil, not NaN, not secret.
---@param value any
---@return boolean
function Secrets.CanKey(value) end

---Shows any value on a FontString without reading it.
---@param fontString FontString
---@param value any
function Secrets.ShowText(fontString, value) end

---Shows any value on a StatusBar without reading it.
---@param statusBar StatusBar
---@param value any
function Secrets.ShowValue(statusBar, value) end

---True when a FontString may be measured (its text and anchoring are not secret).
---@param fontString FontString
---@return boolean
function Secrets.CanMeasure(fontString) end

---Shows or hides a container by a boolean that may be secret, without reading it. A value that may
---be secret goes to `container:SetAlphaFromBoolean(value, 1, 0)`, which accepts secrets from AddOn
---code and gives the container a secret alpha (Enum.SecretAspect.Alpha); a plain value sets
---`SetAlpha(1)` when true and `SetAlpha(0)` otherwise. Whether SetAlphaFromBoolean takes 0..1 or
---0..255 is probe G5; this helper hides the answer. Use it on a container frame whose alpha you
---never read, never on a region that has an alpha animation. Since contract 0.8.
---@param container Frame|Region
---@param value boolean|any                # a boolean, possibly secret
function Secrets.GateAlpha(container, value) end

---True when the region's alpha is secret: `region:HasSecretAspect(Enum.SecretAspect.Alpha)` under
---pcall. Also true when that cannot be told (the call fails or is missing, or its answer is itself
---secret), so a caller that checks it never reads a secret alpha. Since contract 0.8.
---@param region Frame|Region
---@return boolean
function Secrets.HasSecretAlpha(region) end

-- ===========================================================================================
-- Combat queue (ADR-0016, rule 5)
-- ===========================================================================================

---Runs fn now when out of combat, otherwise when combat ends. A `key` replaces an earlier queued
---call with the same key. Returns true when fn ran now.
---@param fn fun()
---@param key? any
---@return boolean
function VCL.AfterCombat(fn, key) end

---Runs fn now when out of combat and no addon restriction is active, otherwise when both end.
---Queued calls run one frame after combat or a restriction ends, when nothing is restricted then.
---@param fn fun()
---@param key? any
---@return boolean
function VCL.AfterRestrictions(fn, key) end

---@return boolean
function VCL.InCombat() end

---True in combat lockdown or while any addon restriction other than Chat is active: what
---VCL.AfterRestrictions waits for. It reads false inside an ADDON_RESTRICTION_STATE_CHANGED
---handler, because the client's own check does; call it from a later frame. Since contract 0.7.
---@return boolean
function VCL.IsRestricted() end

-- ===========================================================================================
-- The shared popup (since contract 0.8, ADR-0054): one frame the library's popups open in (today
-- a Select's list). Opening one closes any other.
-- ===========================================================================================

---True while a VCL popup (a Select's list) is open. Since contract 0.8.
---@return boolean
function VCL.IsPopupOpen() end

---Closes an open VCL popup; its owner gets the reason "closeAll" (a Select's onOpenChange). Returns
---true when one was open. A window's Escape handler calls this first and keeps the window open
---when it returns true. Since contract 0.8.
---@return boolean
function VCL.ClosePopups() end

-- ===========================================================================================
-- Commands and behaviour props (ADR-0008)
-- ===========================================================================================

---A behaviour prop: a callback, or a named command stored as data. Never a string of code.
---@alias VCL.Action fun(widget: Frame, details: table)|VCL.CommandRef

---@class VCL.CommandRef
---@field command string                 # "owner.name", e.g. "vaultui.openSettings"
---@field args? table                    # plain data passed to the command

---@class VCL.CommandDef
---@field run fun(args: table|nil, widget: Frame|nil, details: table|nil)
---@field label? string
---@field description? string

---Registers a command. The id is "owner.name" with a lower-case owner. The first registration of
---an id wins. Returns true when registered.
---@param id string
---@param def VCL.CommandDef
---@return boolean
function VCL.RegisterCommand(id, def) end

---@param id string
---@return boolean
function VCL.HasCommand(id) end

---Runs a command. Returns true when it ran without error.
---@param id string
---@param args? table
---@param widget? Frame
---@param details? table
---@return boolean
function VCL.RunCommand(id, args, widget, details) end

-- ===========================================================================================
-- Colors (ADR-0023)
-- ===========================================================================================

---A color reference:
---  "$token", "$token/50"          a semantic token of the active style, optionally at 50% alpha
---  "azure-50", "azure-50/80"      a palette color: family, dash, two-digit step (05 to 95, darkest
---                                 first; "neutral-05", never "neutral-5"), optionally with alpha
---  "white", "black"               V2's standalone colors (alpha works too: "black/60")
---  "#rrggbb", "#rgb", "#rrggbbaa" hex
---  "transparent"
---  { r, g, b, a }                 numbers from 0 to 1 (a optional)
---  "class:MAGE", "class:player"   a class color, read from the client (CUSTOM_CLASS_COLORS first)
---  "$class.MAGE"                  the same as a token: a style's tokens.color["class.MAGE"] when it
---                                 sets one, else the client's class color
---Anything else resolves to nil. Custom families (VCL.RegisterColorFamily) work like V2's.
---@alias VCL.ColorRef string|number[]

---@class VCL.ColorApi
local ColorApi = {}

---OKLCH to sRGB the way V2 converts its palette: each channel outside 0..1 is clipped on its own.
---@param L number 0..1
---@param C number 0 and up
---@param H number degrees
---@return number r, number g, number b
function ColorApi.FromOKLCH(L, C, H) end

---The largest chroma, no more than C, at which OKLCH (L, C, H) fits in sRGB.
---@param L number
---@param C number
---@param H number
---@return number chroma
function ColorApi.FitChroma(L, C, H) end

---OKLCH to sRGB, lowering chroma (keeping lightness and hue) until the color fits.
---@param L number
---@param C number
---@param H number
---@return number r, number g, number b
function ColorApi.FromOKLCHFit(L, C, H) end

---sRGB (0..1) to OKLCH. A gray has chroma 0 and hue 0.
---@param r number
---@param g number
---@param b number
---@return number L, number C, number H  # H in 0..360
function ColorApi.ToOKLCH(r, g, b) end

---@param hex string
---@return number|nil r, number g, number b, number a
function ColorApi.FromHex(hex) end

---@return string
function ColorApi.ToHex(r, g, b) end

---WCAG 2 relative luminance: 0 for black, 1 for white.
---@return number
function ColorApi.Luminance(r, g, b) end

---WCAG 2 contrast ratio between two sRGB colors: 1 to 21.
---@return number
function ColorApi.Contrast(r1, g1, b1, r2, g2, b2) end

---@param ref VCL.ColorRef
---@param tokens? table                 # { palette = ..., color = ... }; palette colors resolve without it
---@return number|nil r, number g, number b, number a
function ColorApi.Resolve(ref, tokens) end

---Two sRGB colors (0..1) mixed channel by channel as they are (gamma-encoded): `p` of the first,
---`1 - p` of the second. This is how a browser draws a color at `p` alpha over another, so it
---stands in for CSS `color-mix(in oklch, X p%, transparent)` on a known backdrop. Since contract
---0.8 (ADR-0057).
---@param p number 0..1, the share of the first color
---@return number r, number g, number b
function ColorApi.MixSRGB(r1, g1, b1, r2, g2, b2, p) end

---CSS `color-mix(in oklch, A p%, B)`: both colors to OKLCH, lightness and chroma mixed linearly
---with `p` on the first, hue along the shorter arc; a color with chroma below 0.0001 (white,
---black, grays) takes the other's hue. Each channel is clipped to 0..1. Since contract 0.8
---(ADR-0057).
---@param p number 0..1, the share of the first color
---@return number r, number g, number b
function ColorApi.MixOKLCH(r1, g1, b1, r2, g2, b2, p) end

-- ===========================================================================================
-- The palette (ADR-0023). V2's color data is under V2's own license, not MIT (ADR-0024).
-- ===========================================================================================

---@class VCL.Family
---@field name string                    # "azure": what color references use
---@field label string                   # "Azure": the display name

---@class VCL.PaletteApi
local PaletteApi = {}

---The 19 steps, darkest first: "05", "10", ..., "95". A new table each call.
---@return string[]
function PaletteApi.Steps() end

---V2's 30 families in V2's display order. A new table each call; custom families are not listed.
---@return VCL.Family[]
function PaletteApi.Families() end

---True for a V2 family or a registered custom family.
---@param name string
---@return boolean
function PaletteApi.Has(name) end

---@param name string
---@return boolean
function PaletteApi.IsV2(name) end

---@param name string
---@return boolean
function PaletteApi.IsCustom(name) end

---A family's display name, or nil when there is no such family.
---@param name string
---@return string|nil
function PaletteApi.Label(name) end

---r, g, b (0..1) of a palette color ("azure-50", "white"), or nil.
---@param name string
---@return number|nil r, number g, number b
function PaletteApi.Get(name) end

---L, C, H of a palette color, or nil.
---@param name string
---@return number|nil L, number C, number H
function PaletteApi.OKLCH(name) end

---@type VCL.PaletteApi
VCL.Palette = PaletteApi

---Builds a 19-step custom family from one color and adds it to the palette. Each step has V2's
---average lightness for that step; chroma follows V2's average chroma curve, scaled so the peak
---step has the seed's chroma; the hue is the seed's. So the seed sets the hue, and the palette
---sets each step's lightness: a very light or very dark seed is not itself one of the steps.
---Steps outside sRGB lose chroma until they fit.
---Registering a name again replaces the family, and every widget restyles on the next frame.
---Styles registered with `theme` options (VCL.StyleDef) rebuild their colors then, contrast rules
---included. A VCL.Theme result you keep yourself does not: its contrast was checked against the
---old colors, so build it again and register your style again. Families share one namespace
---across AddOns: start the name with your AddOn's name ("myaddonbrand").
---Errors when the name is not lower-case letters and digits starting with a letter, is a V2
---family, or is "white", "black" or "transparent", and when the color is not "#rrggbb", "#rgb" or
---{ L, C, H } with L from 0 to 1 and C of 0 or more.
---@param name string
---@param color string|number[]           # "#ff8800" or { L, C, H }
---@return true
function VCL.RegisterColorFamily(name, color) end

-- ===========================================================================================
-- Themes (ADR-0023)
-- ===========================================================================================

---A theme slot and the roles it colors (V2's default family in brackets):
---  surface      background, foreground, card, popover, muted, border and their foregrounds (neutral)
---  primary      primary, primary-foreground, input, ring (azure)
---  highlight    accent, accent-foreground: hover and selection backgrounds (purple)
---  secondary, tertiary (strawberry, purple)
---  destructive  destructive and its foreground; error mirrors them (crimson)
---  success, warning, info (forest, amber, sky)
---@alias VCL.ThemeSlot "surface"|"primary"|"highlight"|"secondary"|"tertiary"|"destructive"|"success"|"warning"|"info"

---One change the contrast rules made to V2's map.
---@class VCL.ThemeAdjustment
---@field mode "dark"|"light"
---@field rule 1|2|3                     # 1: role and its foreground 4.5:1; 2: text on surfaces 4.5:1; 3: ring 3:1
---@field role string                    # the role that changed
---@field against string                 # what it was measured against
---@field from string                    # V2's color (with the chosen family)
---@field to string                      # the color the theme uses
---@field before number                  # contrast ratio before
---@field after number                   # contrast ratio after
---@field passed boolean                 # false when no color reached the target: `to` is then the
---                                       # closest one, possibly `from` itself (rule 2 alone can fail)

---@class VCL.ThemeResult
---@field dark table<string, string|number[]> # role -> palette color reference: every V2 role, plus
---                                       # the hover and pressed fills ("primary-hover", ...), and
---                                       # track, track-foreground, track-hover, track-pressed
---                                       # (ADR-0043, since contract 0.7). Since contract 0.8
---                                       # (ADR-0057) also the web look's derived roles, which are
---                                       # opaque { r, g, b, 1 } tables, not references (`ripple`
---                                       # is "white/NN"): for each tone T of primary, secondary,
---                                       # tertiary, success, info, warning and destructive,
---                                       # T-edge, T-face, T-face-shade, T-face-glow,
---                                       # T-face-hover-glow, T-face-hover-mid, T-face-foreground,
---                                       # T-face-tone (the gradient's color: the role, except
---                                       # warning, which is its family's step 40 in both modes);
---                                       # for primary, secondary and tertiary, T-tint, -tint-hover,
---                                       # -tint-pressed, -tint-border, -tint-foreground;
---                                       # primary-muted, -hover, -pressed (the primary at 18%,
---                                       # 24% and 30% over the page); ghost-hover, ghost-pressed, field, field-hover,
---                                       # field-pressed, field-disabled, field-ring, outline-border,
---                                       # destructive-field-border, destructive-ring, popover-ring,
---                                       # hover-wash, press-wash, ripple; switch-well,
---                                       # switch-well-border, switch-well-on,
---                                       # switch-well-on-border, switch-thumb-border,
---                                       # switch-thumb-dark, switch-thumb, switch-thumb-light,
---                                       # switch-thumb-sheen, switch-thumb-bevel-light,
---                                       # switch-thumb-bevel-shade (the aluminium thumb: steps
---                                       # of V2's neutral family, a mid-light face, a lit rim
---                                       # lighter than the face but not white, a darker rim);
---                                       # the icon switch (since contract 0.8):
---                                       # switch-well-secondary, -border, -on, -on-border (the
---                                       # secondary slot's family, the same in both modes),
---                                       # switch-well-icon, -on, switch-well-icon-secondary, -on
---                                       # (neutral-95 at 58% over that well), switch-icon-thumb
---                                       # (neutral-90), switch-icon-thumb-border,
---                                       # switch-thumb-icon (neutral-35).
---                                       # Do not assume every value is a string
---@field light table<string, string|number[]>
---@field slots table<VCL.ThemeSlot, string>
---@field adjustments VCL.ThemeAdjustment[]

---Builds V2's dark and light themes with the given family in each slot (V2's families elsewhere).
---Each role keeps V2's step; tint-*, syntax-* and chart-* keep V2's families. Then the contrast
---rules: (1) every role and its "-foreground" reach 4.5:1: the foreground moves further from the
---fill within its family, ending at white or black, then tries steps 10, 05, black or 95, white;
---(2) foreground and muted-foreground reach 4.5:1 on background, card and popover, moving away
---from the background with the same search; (3) ring reaches 3:1 on the background, moving the
---same way.
---Then our own hover and pressed fills, for primary, secondary, tertiary, accent, destructive,
---error, success, warning, info and muted (muted since contract 0.6): "<role>-hover" is the nearest step further from the
---role's foreground that looks different from the fill on screen (OKLab distance 0.05 between
---the drawn colors), "<role>-pressed" the nearest after it at 0.10 (ending at white or black,
---ADR-0039). They are
---opaque and only ever raise the contrast with the foreground. A style that sets a fill token by
---hand should set its "-hover" and "-pressed" tokens too.
---Then our own "track" role (ADR-0043, since contract 0.7): the fill of an off control (an
---unchecked Switch), a surface-family step that differs from primary by 3:1 in every state and
---shows on background, card, popover and muted as far as the palette allows; "track-foreground"
---(its thumb) reaches 4.5:1 on it, and "track-hover" and "track-pressed" follow the fill rule above.
---It is not listed in `adjustments`.
---The result is a snapshot of the palette now; to follow a custom family's changes, pass the
---options as VCL.StyleDef.theme instead. Errors on an unknown slot or family.
---@param options? table<VCL.ThemeSlot, string>
---@return VCL.ThemeResult
function VCL.Theme(options) end

---The slot names, in the order above. A new table each call.
---@return VCL.ThemeSlot[]
function VCL.ThemeSlots() end

-- ===========================================================================================
-- Media (ADR-0028): a thin wrapper over LibSharedMedia-3.0, embedded unmodified in Libs/
-- ===========================================================================================

---@alias VCL.MediaType "background"|"border"|"font"|"statusbar"|"sound"

---@class VCL.MediaApi
---@field TYPES { BACKGROUND: "background", BORDER: "border", FONT: "font", STATUSBAR: "statusbar", SOUND: "sound" }
local MediaApi = {}

---Registers media with LibSharedMedia (and with the library's own list, used when LibSharedMedia is
---missing). Returns true when it was taken; a key already registered or a file the client does not
---know is refused.
---Since contract 0.8: `langmask` goes to LibSharedMedia (its language mask: Western 128, ruRU 2,
---koKR 1, zhCN 4, zhTW 8; LibSharedMedia refuses a font whose mask lacks the client's bit). For
---fonts and statusbar textures, `C_UIFileAsset.IsKnownFile` is checked first and an unknown file
---is refused without calling LibSharedMedia. When LibSharedMedia refuses, the path is not kept in
---the library's own list either, and the result is false (the 0.8 fix).
---@param mediatype VCL.MediaType|string
---@param key string
---@param path string|number
---@param langmask? integer              # since contract 0.8; default LibSharedMedia's own
---@return boolean
function MediaApi.Register(mediatype, key, path, langmask) end

---The path for a key: LibSharedMedia's (with its global override), else the library's own list's,
---else `fallback`, else the type's default (WHITE8X8 for background and statusbar,
---STANDARD_TEXT_FONT for font). Nil only for border and sound with no match. Widgets repaint on the
---next frame when a key fetched here is registered later, or a global override is set for its type.
---@param mediatype VCL.MediaType|string
---@param key string|nil
---@param fallback? string|number
---@return string|number|nil
function MediaApi.Fetch(mediatype, key, fallback) end

---The sorted keys of a type (a new table).
---@param mediatype VCL.MediaType|string
---@return string[]
function MediaApi.List(mediatype) end

---True when LibSharedMedia is loaded and attached.
---@return boolean
function MediaApi.HasShared() end

---"bar" (since contract 0.8, ADR-0048): an opaque bar strip, blend BLEND, registered with
---LibSharedMedia as "statusbar".
---@alias VCL.TextureKind "fill"|"highlight"|"shade"|"mask"|"bar"

---One of the library's textures, or a pack's (VCL.TextureList). Since contract 0.7.
---@class VCL.TextureInfo
---@field name string                     # "gloss": the name recipes and layers use
---@field label string                    # the LibSharedMedia name, "Vault Gloss"
---@field path string                     # the file path
---@field width integer                   # texels
---@field height integer
---@field kind VCL.TextureKind
---@field blend string                    # the kind's default blend mode: "BLEND" or "ADD"
---@field slice? integer                  # nine-slice margin in texels, when it has one
---@field stroke? number                  # an outline's stroke width in texels ("focus-ring" 1.5,
---                                       # "field-ring" 2.25). Since contract 0.8
---@field tile? boolean                   # true when it repeats seamlessly
---@field pack? string                    # the pack's name; nil for the library's own. Since 0.8
---@field ext? string                     # the file extension from the manifest, default "tga". Since 0.8
---@field lsmName? string                 # the name it is registered under in LibSharedMedia, nil when
---                                       # it is not registered. Since contract 0.8

---The library's textures and every added pack's, as new tables, sorted by name; only those of
---`kind` when it is given. Since contract 0.7; pack textures since contract 0.8.
---@param kind? VCL.TextureKind
---@return VCL.TextureInfo[]
function VCL.TextureList(kind) end

---One manifest entry, as `bun run textures:build` writes it (`Manifest.lua`). Since contract 0.8.
---@class VCL.TextureManifestEntry
---@field width integer
---@field height integer
---@field kind VCL.TextureKind
---@field slice? integer
---@field stroke? number                  # an outline's stroke width in texels. Since contract 0.8
---@field tile? boolean
---@field lsm? VCL.MediaType[]            # the LibSharedMedia types it is registered under
---@field ext? string                     # default "tga"

---A texture pack another AddOn adds (VaultUI Media is one). Since contract 0.8.
---@class VCL.TexturePack
---@field name string                     # the pack's name, shown on the Textures page
---@field version string                  # the adding AddOn's version
---@field contract string                 # the contract it was built for, e.g. "0.8"
---@field folder string                   # the full path of the folder holding the files, e.g.
---                                       # "Interface\\AddOns\\VaultUI_Media\\Textures"
---@field manifest table<string, VCL.TextureManifestEntry> # texture key -> entry

---Texture packs (Media surface). Since contract 0.8.
---@class VCL.TexturesApi
local TexturesApi = {}

---Adds a texture pack. Its textures join VCL.TextureList with `pack` set, and each is registered
---with LibSharedMedia after `C_UIFileAsset.IsKnownFile`, as the library's own are; an unknown file
---is skipped. A pack texture that is missing later resolves to "white" and is reported once.
---Returns true, or false and "contract" when the pack was built for a newer contract major.
---Since contract 0.8.
---@param pack VCL.TexturePack
---@return boolean ok, string|nil reason
function TexturesApi.AddPack(pack) end

---@type VCL.TexturesApi
VCL.Textures = TexturesApi

-- ===========================================================================================
-- Icon sets (since contract 0.9, Media surface, ADR-0090): icons drawn from files another AddOn
-- ships, every file white with its strength in alpha, tinted at run time. Code only.
-- ===========================================================================================

---An icon reference: "<set id>:<icon name>", e.g. "vault-color:bags". Since contract 0.9.
---@alias VCL.IconRef string

---One icon of a set. Since contract 0.9.
---@class VCL.IconSetIcon
---@field layers table<string, string>    # layer name -> file stem under the set's folder; the file
---                                       # is "<folder>\<stem>-<size>.<ext>". `base` is required:
---                                       # it is the mono icon, and a color icon's fallback
---@field recipe? VCL.Layer[]             # how a color icon is drawn, bottom first: each entry's
---                                       # `texture` names one of the icon's layers (default "base");
---                                       # `inset` is in the icon's 64-unit design square. `key` is
---                                       # optional ("base" marks the layer a texture shows). Copied
---                                       # whole when added. Required for style "color"

---An icon set another AddOn adds (VaultUI Media adds two). Since contract 0.9.
---@class VCL.IconSet
---@field id string                       # lower case with hyphens, e.g. "vault-mono"; the first set
---                                       # with an id wins
---@field name? string                    # shown to players; default the id
---@field version? string                 # the adding AddOn's version
---@field style "mono"|"color"            # mono: one white layer tinted at run time; color: a recipe
---@field contract string                 # the contract it was built for, e.g. "0.9"
---@field folder string                   # the full path of the folder holding the files, e.g.
---                                       # "Interface\AddOns\VaultUI_Media\Icons"
---@field sizes integer[]                 # the pixel size of every file, e.g. { 32, 64 }
---@field ext? string                     # the file extension, default "tga"
---@field icons table<string, VCL.IconSetIcon> # icon name (lower case with hyphens) -> icon

---A registered set, as VCL.IconSets.List and Get return it (a new table). Since contract 0.9.
---@class VCL.IconSetInfo
---@field id string
---@field name string
---@field version? string
---@field style "mono"|"color"
---@field contract string
---@field folder string
---@field sizes integer[]                 # smallest first
---@field count integer                   # how many icons were kept

---Options for VCL.IconSets.Apply. Since contract 0.9.
---@class VCL.IconApplyOpts
---@field size? number                    # the icon's size in UI units; sets the target's size.
---                                       # Default the target's current width
---@field color? VCL.ColorRef             # a mono icon's tint; default "$foreground"
---@field desaturate? boolean|number      # true or 0..1: greys every layer

---Icon sets (Media surface). Since contract 0.9.
---@class VCL.IconSetsApi
local IconSetsApi = {}

---Adds an icon set. Every file passes `C_UIFileAsset.IsKnownFile`; an unknown file is noted (one
---"restart the game" line per session, shared with texture packs) and the icon falls back as
---VCL.IconSets.Layers says. A bad icon is left out. Each problem is reported once through the
---error handler. Returns true, or false and "invalid", "contract" (built for a newer contract
---than 0.9) or "taken" (the id is registered: the first wins). Since contract 0.9.
---@param set VCL.IconSet
---@return boolean ok, string|nil reason
function IconSetsApi.Add(set) end

---Every registered set, sorted by id. Since contract 0.9.
---@return VCL.IconSetInfo[]
function IconSetsApi.List() end

---One set, or nil. Since contract 0.9.
---@param id string
---@return VCL.IconSetInfo|nil
function IconSetsApi.Get(id) end

---A set's icon names, sorted, in a new table (empty for an unknown set). Since contract 0.9.
---@param id string
---@return string[]
function IconSetsApi.Names(id) end

---True when `ref` names an icon of a registered set (its files may still need a restart).
---Since contract 0.9.
---@param ref VCL.IconRef
---@return boolean
function IconSetsApi.Has(ref) end

---The layers that paint an icon, bottom first, as new tables, or nil when the icon is unknown or
---its base file is missing. `physicalPixels` picks the file: the smallest size at or above it,
---else the largest (with sizes 32 and 64: 32 for 32 pixels or less, else 64). `size` (UI units,
---default physicalPixels) scales recipe insets from the 64-unit design square. A mono icon is
---{ key = "base", source = "base", texture = path, color = "$foreground" }; a color icon follows
---its recipe with each texture a file path, or, when one of its files is missing, falls back to
---that mono layer. Every layer carries `source`, the icon layer it draws (the entry's `texture`,
---default "base"). Nested tables (gradient, inset) are new too: nothing is shared with the
---registry. Since contract 0.9.
---@param ref VCL.IconRef
---@param physicalPixels? number
---@param size? number
---@return VCL.Layer[]|nil
function IconSetsApi.Layers(ref, physicalPixels, size) end

---Draws an icon onto one of your own frames (every layer, painted as a recipe's layers are, in its
---BACKGROUND draw layer) or textures (the base layer only: one texture shows one file; that is
---the recipe entry keyed "base" that draws the base file, else the first that draws it). The
---physical size (opts.size times the effective scale) picks the file. Repaint after a scale
---change. Returns true when drawn, false (and the target emptied) otherwise. Since contract 0.9.
---@param target Frame|Texture
---@param ref VCL.IconRef
---@param opts? VCL.IconApplyOpts
---@return boolean
function IconSetsApi.Apply(target, ref, opts) end

---@type VCL.IconSetsApi
VCL.IconSets = IconSetsApi

-- ===========================================================================================
-- Icons (since contract 0.7): drawn as line strokes, no texture files. Components draw them
-- (IconButton); the drawing itself is internal.
-- ===========================================================================================

---"command" (the macOS ⌘ key) since contract 0.8, so text can show "⌘ + C" whatever the font.
---"sun" (a disc that reads as filled, and 8 rays) and "moon" (a crescent) since contract 0.8, for
---the light and dark mode switch; drawn to read at 12 to 14 units.
---@alias VCL.IconName "x"|"check"|"minus"|"plus"|"chevron-up"|"chevron-down"|"chevron-left"|"chevron-right"|"command"|"sun"|"moon"

---The icon names, sorted, in a new table each call. Since contract 0.7.
---@return VCL.IconName[]
function VCL.IconNames() end

-- ===========================================================================================
-- Animation: AnimationGroups with durations from motion tokens
-- ===========================================================================================

---"scroll" (since contract 0.8): a TextureCoordTranslation animation that moves a texture's
---coordinates by `u` and `v` each cycle. The texture must use wrap mode "REPEAT". It is created
---under pcall; when the client refuses it, or makes one without SetOffset (Forever 1.60.1 build
---71542), Play returns nil without an error, and so does every scroll after it. Probe A1 on
---VaultUI's Testing page shows the client's answer.
---@alias VCL.AnimKind "fade"|"scale"|"slide"|"rotate"|"color"|"flipbook"|"path"|"scroll"

---@class VCL.AnimSpec
---@field kind VCL.AnimKind
---@field duration? string|number        # a duration token (fast, standard, emphasis, instant) or seconds
---@field delay? number                  # seconds
---@field smoothing? "NONE"|"IN"|"OUT"|"IN_OUT" # default OUT
---@field loop? "NONE"|"REPEAT"|"BOUNCE"
---@field key? string                    # one reused group per region and key; default the kind
---@field host? string                   # the style whose tokens give durations
---@field onFinished? fun(region: table)
---@field from? number|number[]|VCL.ColorRef # fade: alpha; scale: number or { x, y }; color: a color
---@field to? number|number[]|VCL.ColorRef
---@field x? number                      # slide offset, UI units
---@field y? number
---@field degrees? number                # rotate; default 360
---@field origin? string                 # scale and rotate origin point; default CENTER
---@field rows? integer                  # flipbook
---@field columns? integer
---@field frames? integer
---@field frameWidth? number
---@field frameHeight? number
---@field points? number[][]             # path control points { { x, y }, ... }
---@field curve? "SMOOTH"|"NONE"          # path curve; default SMOOTH
---@field u? number                      # scroll: texture-coordinate offset per cycle; default 1. Since 0.8
---@field v? number                      # scroll: default 0. Since contract 0.8
---@field ambient? boolean               # a background loop: under reduced motion it stops and the
---                                       # region is left still (at `rest` alpha when given). Since 0.8
---@field rest? number                   # ambient: the alpha left on the region when it stops. Since 0.8
---@field startDelay? number             # seconds to wait once before the first cycle (a cancellable
---                                       # C_Timer.NewTimer; Stop and releasing the region cancel it).
---                                       # Unlike `delay`, it does not repeat each cycle. Since 0.8
---@field speed? number                  # a plain number, never a secret; divides every duration,
---                                       # `delay` and `startDelay` when the group is built; default 1.
---                                       # Since contract 0.8
---@field hold? number|true              # seconds (true: 3600) the group's last animation keeps its
---                                       # end state (SetEndDelay) before the group ends, so a
---                                       # pressed scale stays until Stop. Not divided by speed.
---                                       # Under reduced motion nothing is held (scale is skipped).
---                                       # Since contract 0.8 (ADR-0057)

---The options of VCL.Animate.Group: the group-wide fields of VCL.AnimSpec. Since contract 0.8.
---@class VCL.AnimGroupOpts
---@field key? string                    # one reused group per region and key
---@field loop? "NONE"|"REPEAT"|"BOUNCE"
---@field ambient? boolean
---@field rest? number
---@field startDelay? number
---@field speed? number
---@field hold? number|true              # the last animation's end delay, as VCL.AnimSpec.hold. Since 0.8
---@field onFinished? fun(region: table)

---@class VCL.AnimateApi
local AnimateApi = {}

---Plays several animations in one AnimationGroup on one of your own regions (for example a
---translate and a fade together). `specs` is a list of VCL.AnimSpec without `key` or `loop`; the
---group-wide fields come from `opts`. A flipbook is allowed once per group. Returns the
---AnimationGroup, or nil as Play does (reduced motion, refused, a wrong spec reported to the error
---handler, or a refused scroll). Since contract 0.8.
---@param region table
---@param specs VCL.AnimSpec[]
---@param opts? VCL.AnimGroupOpts
---@return table|nil
function AnimateApi.Group(region, specs, opts) end

---Plays an animation on one of your own regions. Returns the AnimationGroup, or nil when it
---jumped to the end (reduced motion), was refused (a forbidden region; a protected frame, or a
---region of one, in combat; a secret or failing IsProtected counts as protected), or the spec was
---wrong (reported to the error handler). Under reduced motion a running group for the same key is
---stopped, a fade sets the final alpha (1 when `to` is nil) and a color the final vertex color;
---the other kinds are passing effects and are skipped. onFinished runs either way (not when
---refused). Since contract 0.8, an `ambient` spec under reduced motion stops and leaves the region
---still at its `rest` alpha, and returns nil.
---@param region table
---@param spec VCL.AnimSpec
---@return table|nil
function AnimateApi.Play(region, spec) end

---@param region table
---@param fromAlpha number
---@param toAlpha number
---@param opts? VCL.AnimSpec
---@return table|nil
function AnimateApi.Fade(region, fromAlpha, toAlpha, opts) end

---@param region table
---@param from number|number[]
---@param to number|number[]
---@param opts? VCL.AnimSpec
---@return table|nil
function AnimateApi.Scale(region, from, to, opts) end

---@param region table
---@param x number
---@param y number
---@param opts? VCL.AnimSpec
---@return table|nil
function AnimateApi.Slide(region, x, y, opts) end

---@param region table
---@param degrees number
---@param opts? VCL.AnimSpec
---@return table|nil
function AnimateApi.Rotate(region, degrees, opts) end

---Animates a texture's vertex color.
---@param region table
---@param from VCL.ColorRef
---@param to VCL.ColorRef
---@param opts? VCL.AnimSpec
---@return table|nil
function AnimateApi.Color(region, from, to, opts) end

---@param region table                   # a texture showing a sprite sheet
---@param rows integer
---@param columns integer
---@param frames? integer                # default rows * columns
---@param opts? VCL.AnimSpec
---@return table|nil
function AnimateApi.Flipbook(region, rows, columns, frames, opts) end

---@param region table
---@param points number[][]
---@param opts? VCL.AnimSpec
---@return table|nil
function AnimateApi.Path(region, points, opts) end

---Stops a region's animation for `key`, or all of them when key is nil. Since contract 0.8 it also
---cancels a pending `startDelay`.
---@param region table
---@param key? string
function AnimateApi.Stop(region, key) end

---Seconds for a duration token (unknown names give "standard") or a number.
---@param value string|number|nil
---@param host? string
---@return number
function AnimateApi.Duration(value, host) end

---One switch for every library animation. VaultUI saves it; the library does not.
---@param on boolean
function AnimateApi.SetReducedMotion(on) end

---@return boolean
function AnimateApi.IsReducedMotion() end

-- ===========================================================================================
-- Styles and recipes (ADR-0013)
-- ===========================================================================================

---@alias VCL.State "highlighted"|"hover"|"focused"|"pressed"|"open"|"selected"|"checked"|"readonly"|"invalid"|"disabled"
---@alias VCL.Lock "open"|"scale"|"fixed"

---part name -> fields. A part set to false is removed. Named VCL.PartMap since contract 0.9 (it
---was the alias VCL.Parts, a name VCL.Parts the function now has); the table is unchanged.
---@alias VCL.PartMap table<string, VCL.PartFields|false>

-- How a later resolution step's fields combine with an earlier step's (Core/Style.lua). A field
-- replaces the earlier value, except these, which merge field by field: `border`, `ring`,
-- `shadow`, `padding`; since contract 0.9 `shape`, `glow` and a table `texture`; and, changed in
-- contract 0.9, `frame` (it replaced the whole table in 0.8). These merge one level deep: a
-- sub-table (a frame's `width = { units = 2 }`) replaces whole, except, since contract 0.9:
-- `shape.corners` merges by corner (an earlier single value stands for all four; a later single
-- value replaces), `shape.ends` by side and each side field by field, and `glow.inner` and
-- `glow.outer` field by field. A shorthand is normalised first (`border = 2` is `{ width = 2 }`).
-- A preset name replaces the whole table: `shadow = "floating"` (since 0.8) and `shape = "card"`
-- (since 0.9). Only a string names a shape preset: a `shape` that is not a string, a table or
-- false (`shape = 8`, `shape = true`) is ignored and the earlier shape kept. `false` removes a
-- field. A `layers` list merges by key when every entry of both lists has a `key` (changed in
-- contract 0.9; VCL.Layer.key); any other list, and any list with `replace = true`, replaces the
-- earlier list whole (`replace = false` is the same as no flag).
--
-- @deprecated VCL.PartFields.mask since contract 0.9 (contracts/Deprecations.lua). LuaLS cannot
-- mark one @field of a class deprecated, so this tag line is the marker the ADR-0034 check
-- matches to the ledger's `item` (ADR-0071).

---@class VCL.PartFields
---@field bg? VCL.ColorRef|false         # fill
---@field fg? VCL.ColorRef               # default text color for the part's text
---@field color? VCL.ColorRef            # text color (text parts)
---@field border? string|number|{ width?: string|number, color?: VCL.ColorRef }|false # square
---                                       # edges, hidden while `frame` is set
---@field ring? string|number|VCL.RingSpec|false # an outline outside the part: four square edges,
---                                       # or (since contract 0.8) one rounded outline texture
---@field frame? VCL.FrameSpec|false      # a rounded border drawn inside the part's mask (since
---                                       # contract 0.8, ADR-0057). Changed in contract 0.9: a
---                                       # later step's frame table merges field by field (a state
---                                       # that sets only `color` keeps the earlier `width`); in
---                                       # 0.8 it replaced the whole table. `false` still removes it
---@field brightness? number             # multiplies the RGB of every color painted for the part:
---                                       # frame, fill, gradient stops, layer tints; a text part's
---                                       # color. Default 1. Since contract 0.8 (the web's
---                                       # `filter: brightness()`)
---@field radius? string                 # a radius step: none, sm, md, lg, xl, full
---@field shadow? string|VCL.ShadowSpec|false # a shadow token ("surface", "floating") or a spec; drawn
---                                       # with the soft-shadow texture outside the frame
---@field gradient? VCL.GradientRef|false # a fill gradient: a pack id, "$token" or a spec. A two-stop
---                                       # one at 0/90/180/270 degrees replaces bg; any other is
---                                       # drawn above bg with extra textures (VCL.Gradient)
---@field layers? VCL.Layer[]|VCL.LayerList|false # textures drawn above the fill, in order. A
---                                       # later step's unkeyed list replaces the whole list (as in
---                                       # 0.8). Changed in contract 0.9: when every entry of both
---                                       # the earlier and the later list has a `key`, they merge by
---                                       # key: an entry with a known key merges into that entry
---                                       # field by field, in its place; a new key is added at the
---                                       # end, in the later list's order. `replace = true` on the
---                                       # later list replaces the whole list even when keyed; the
---                                       # flag stays on the resolved list (the painter reads only
---                                       # the array part)
---@field mask? boolean|string|number    # DEPRECATED since contract 0.9; becomes an alias of
---                                       # `shape` when shapes are drawn (phase F2). Until then
---                                       # keep using `mask`: `shape` is not drawn in 0.9. It works
---                                       # as before until two minors and six months after F2's
---                                       # contract, and not before 2027-12-31 and contract 0.12
---                                       # (ADR-0071, ADR-0034, contracts/Deprecations.lua).
---                                       # Clip fill and layers to rounded corners: true uses the
---                                       # part's radius; or a radius token or UI units. "full"
---                                       # gives a pill (a circle on a square frame) that follows
---                                       # the frame's size (ADR-0041). Borders and edge rings are
---                                       # not masked (they stay square). With `frame`, the inner
---                                       # fill and the layers take an inner mask (VCL.FrameSpec)
---@field opacity? number|string         # number, or an opacity token ("disabled")
---@field height? number|string          # number, or a size token
---@field minWidth? number
---@field paddingX? number|string        # number, or a space token ("4")
---@field fontSize? number|string        # number, or a fontSize token ("sm"); default "base"
---@field lineHeight? number|string      # extra UI units between wrapped lines, or a lineHeight token;
---                                      # defaults to the one paired with a fontSize token, and to 0
---                                      # for a numeric fontSize or a name the tokens lack
---@field font? string                   # a font token ("sans") or a font file path; since contract
---                                       # 0.8 the tokens are VCL.FontTokens' names, resolved
---                                       # through VCL.Fonts.Path
---@field flags? string                  # "", "OUTLINE", "THICKOUTLINE", "MONOCHROME"
---@field justifyH? "LEFT"|"CENTER"|"RIGHT"
---@field size? number|string            # icon parts: an iconSize token or UI units (since contract 0.7)
---@field thickness? number|string       # Separator: a borderWidth token or physical pixels (since 0.7)
---@field texture? string|VCL.TextureFill|false # Separator's halo: the glow texture, a string,
---                                       # "edge-glow" in Base; false or nil draws no halo (since
---                                       # contract 0.8). Since contract 0.9 a box part may take a
---                                       # VCL.TextureFill table (a textured fill; not drawn yet); a
---                                       # table merges field by field, a string replaces
---@field spread? number|string           # Separator's halo: how far it reaches past each side of
---                                       # the line, a space token or UI units (since contract 0.8)
---@field alpha? number|string            # Separator's halo: its strength, a number or an opacity
---                                       # token, times the root's opacity (since contract 0.8)
---@field blend? "BLEND"|"ADD"|"MOD"|"ALPHAKEY"|"DISABLE" # Separator's halo: a blend mode; nil
---                                       # is ADD in dark mode, BLEND in light (since contract 0.8)
---@field inset? number|string           # container parts: a space token or UI units (since 0.7)
---@field gap? number|string             # container parts: a space token or UI units (since 0.7)
---@field shape? string|VCL.ShapeSpec|false # since contract 0.9: the box's outline (corners, cuts,
---                                       # points). A string names a tokens.shape preset and
---                                       # replaces the whole table (it becomes { preset = name }),
---                                       # as does a table with `preset`; any other table merges
---                                       # field by field, `corners` and `ends` one level deeper.
---                                       # Any other value (a number, true) is ignored.
---                                       # Resolved and merged in 0.9, not drawn yet (a later phase
---                                       # draws it; docs/plan/frames-and-windows.md section 3). It
---                                       # never changes the hit area
---@field glow? VCL.GlowSpec|false        # since contract 0.9: inner and outer glows of a box;
---                                       # merges field by field, `inner` and `outer` too. Not
---                                       # drawn yet (a later phase)

---A box's shape (since contract 0.9, ADR-0071; docs/plan/frames-and-windows.md sections 2.3, 3).
---Resolved and merged in contract 0.9; later phases draw it. Sizes are numbers (UI units) or
---token names: corners from `tokens.radius`, cuts from `tokens.cut`, depths from `tokens.depth`.
---@class VCL.ShapeSpec
---@field preset? string                  # a tokens.shape name; what `shape = "card"` becomes
---@field corners? number|string|VCL.ShapeCorners # one corner for all four, or each on its own
---@field ends? { left?: VCL.ShapeEnd, right?: VCL.ShapeEnd, top?: VCL.ShapeEnd, bottom?: VCL.ShapeEnd }
---@field exact? boolean                  # a uniform radius: snap to the shipped set (false, the
---                                       # default) or draw it exactly

---Each corner: a number or radius token (round), `{ cut = n }` (a chamfer) or
---`{ round = n, y = m }` (elliptical). Since contract 0.9.
---@class VCL.ShapeCorners
---@field tl? number|string|table
---@field tr? number|string|table
---@field br? number|string|table
---@field bl? number|string|table

---One end of a box: a point, a notch or a slant. Since contract 0.9.
---@class VCL.ShapeEnd
---@field kind "point"|"notch"|"slant"
---@field depth? number|string            # UI units or a tokens.depth name
---@field lean? "in"|"out"

---Inner and outer glows of a box. Since contract 0.9; not drawn yet.
---@class VCL.GlowSpec
---@field inner? { color?: VCL.ColorRef, size?: number|string, alpha?: number|string }
---@field outer? { color?: VCL.ColorRef, size?: number|string, alpha?: number|string }

---A textured fill of a box. Since contract 0.9; not drawn yet.
---@class VCL.TextureFill
---@field name? string                    # a texture name (VCL.TextureList)
---@field tile? boolean
---@field alpha? number|string

---A layers list with the escape hatch (since contract 0.9): `replace = true` makes the list
---replace the earlier one whole, even when both lists are keyed. Its array part is the layers.
---@class VCL.LayerList
---@field replace? boolean
---@field [integer] VCL.Layer

---A part's frame (since contract 0.8, ADR-0057): the web's `border` drawn inside a rounded box.
---The part's fill shows the frame's color under the part's mask, and a second, inner fill inset
---by the width shows `bg` (or the gradient) under an inner mask: the largest round-<r> texture at
---or below the radius less the width, or a second pair of pill caps for a "full" radius. Layers
---take the inner mask. The square `border` is hidden while a frame is set. Without a radius the
---two fills are square. Widths are snapped to whole physical pixels (at least one), so a frame
---is even on every side at any UI scale; widgets repaint when the UI scale changes.
---@class VCL.FrameSpec
---@field width? string|number|{ units: number } # a borderWidth token (default "DEFAULT"), physical
---                                       # pixels, or UI units snapped to pixels
---@field color? VCL.ColorRef|false       # default "$border"; false hides the frame and keeps the
---                                       # inner geometry (a button's hover face)

---A ring: an outline outside a part, never masked.
---@class VCL.RingSpec
---@field width? string|number            # edge rings: a borderWidth token or physical pixels; default 2
---@field color? VCL.ColorRef             # default "$ring"
---@field offset? number                  # UI units between the part and the ring; default 0
---@field texture? "focus-ring"|"field-ring"|string # since contract 0.8: one nine-sliced outline
---                                       # texture instead of four edges, placed offset + the
---                                       # texture's stroke (VCL.TextureInfo.stroke) outside the part.
---                                       # "focus-ring" has 12-unit corners and a 1.5-unit stroke,
---                                       # "field-ring" 10 and 2.25

---The older two-color gradient form. Still accepted anywhere a VCL.GradientRef is.
---@class VCL.GradientSpec
---@field orientation? "VERTICAL"|"HORIZONTAL" # default VERTICAL
---@field from VCL.ColorRef               # bottom (VERTICAL) or left (HORIZONTAL)
---@field to VCL.ColorRef                 # top or right

---A gradient reference:
---  "color/crimson-light"         a V2 gradient pack id, "<pack>/<name>" (VCL.Gradient.List)
---  "class/MAGE", "class/player"  a gradient derived from a class color (VCL.Gradient.SetDerive)
---  "$primary"                    a gradient token: the style's tokens.gradient.primary
---  { id = ref, angle = 45 }      another reference with its linear angle or conic start changed
---  { derive = colorRef, angle? } VCL.Gradient.Derive applied to one color
---  VCL.GradientStops             a gradient written out
---  VCL.GradientSpec              the older two-color form
---@alias VCL.GradientRef string|VCL.GradientSpec|VCL.GradientStops|{ id: VCL.GradientRef, angle?: number }|{ derive: VCL.ColorRef, angle?: number }

---A gradient written out, CSS-style. Angles are CSS degrees: 0 points up, 90 right, 180 down.
---@class VCL.GradientStops
---@field kind? "linear"|"radial"|"conic" # default linear
---@field angle? number                   # linear; default 180 (top to bottom)
---@field from? number                    # conic start angle; default 0
---@field shape? "circle"|"ellipse"       # radial, always sized to the farthest corner; default ellipse
---@field x? number                       # radial and conic centre, 0..1 from the left; default 0.5
---@field y? number                       # 0..1 from the top; default 0.5
---@field stops (VCL.ColorRef|{ [1]: VCL.ColorRef, [2]?: number }|{ color: VCL.ColorRef, pos?: number })[]
---                                       # at least two; positions 0..1, missing ones spread as in CSS

---A resolved gradient (read only). Colors are sRGB 0..1.
---@class VCL.GradientModel
---@field kind "linear"|"radial"|"conic"|"mesh"
---@field angle? number
---@field corner? "tr"|"tl"|"br"|"bl"     # linear "to top right" and friends: the angle follows the shape
---@field shape? "circle"|"ellipse"
---@field from? number
---@field x? number
---@field y? number
---@field stops? number[][]               # { r, g, b, a, pos }
---@field layers? VCL.GradientModel[]     # mesh: radial layers, the first on top

---@alias VCL.GradientTechnique "single"|"strip"|"rotated"|"sectors"|"wedges"|"mesh"

---Gradients: a sampler of the six V2 gradient packs (at most 6 per group; the owner's commercial
---license, not MIT), class gradients, and a texture renderer. WoW has no gradient shader: one texture blends two colors across a quad,
---so other gradients are drawn with several textures (VCL.GradientTechnique).
---@class VCL.GradientApi
local GradientApi = {}

---The model for a gradient id, or nil. Parsed on first use, then cached.
---@param id string
---@return VCL.GradientModel|nil
function GradientApi.Get(id) end

---@param id string
---@return boolean
function GradientApi.Has(id) end

---Every gradient id of a pack, in the pack's order; every pack's when `pack` is nil. With `group`,
---only that group's ids (VCL.Gradient.Groups); empty when the pack has no such group. "class" lists
---the client's classes.
---@param pack? string "color", "synthwave", "cyberpunk", "pastel", "pop", "rare-earth", "class"
---@param group? string a group name from VCL.Gradient.Groups(pack), e.g. "Crimson"
---@return string[]
function GradientApi.List(pack, group) end

---The groups of a pack (sections of the pack's stylesheet), in order. Empty for "class" and for an
---unknown pack. Since contract 0.5.
---@param pack string
---@return { name: string, count: integer }[]
function GradientApi.Groups(pack) end

---@return { id: string, label: string, count: integer }[]
function GradientApi.Packs() end

---Resolves any gradient reference against a style's tokens (from VCL.ResolveStyle).
---@param ref VCL.GradientRef
---@param tokens? VCL.Tokens
---@return VCL.GradientModel|nil
function GradientApi.Resolve(ref, tokens) end

---How a model is drawn: "single" (one texture), "strip" (a texture per stop-to-stop segment),
---"rotated" (segments turned with vertex offsets and masked), "sectors" (radial), "wedges" (conic),
---"mesh" (tinted radial-cone textures).
---@param model VCL.GradientModel
---@return VCL.GradientTechnique|nil
function GradientApi.Technique(model) end

---The gradient derived from one color (r, g, b, a: 0..1). Class gradients and { derive = } use it.
---@return VCL.GradientRef
function GradientApi.Derive(r, g, b, a) end

---The default derivation: OKLCH lightness +0.08 at the top to -0.12 at the bottom, angle 180.
---@return VCL.GradientRef
function GradientApi.DefaultDerive(r, g, b, a) end

---Replaces the derivation (nil restores the default) and repaints everything.
---@param fn fun(r: number, g: number, b: number, a: number): VCL.GradientRef|nil
function GradientApi.SetDerive(fn) end

-- ===========================================================================================
-- Painting any region (VaultUI skins, our own regions)
-- ===========================================================================================

---What VCL.Paint applies. A string is a color reference, or a gradient id when it names one.
---@class VCL.PaintSpec
---@field color? VCL.ColorRef             # vertex color (textures) or text color (font strings)
---@field class? string                   # a class file ("MAGE") or "player": color = "class:<it>"
---@field gradient? VCL.GradientRef|false # replaces color on textures; a font string takes its first color
---@field angle? number                   # turns `gradient`
---@field texture? string                 # ours ("gloss"), a LibSharedMedia key, or a file path
---@field blend? "BLEND"|"ADD"|"MOD"|"ALPHAKEY"|"DISABLE"
---@field desaturate? number              # 0..1
---@field alpha? number|string            # 0..1 or an opacity token

---Paints any Texture or FontString by token, Blizzard's included, and repaints it whenever the
---style, mode, accent, tokens or class colors change. Writes nothing onto the region or its frame.
---Returns false for a forbidden region or one that is not a texture or font string. A gradient
---that needs extra textures puts them on the region's parent; for a protected parent in combat,
---they wait until combat ends and the region shows a two-color stand-in. The region also shows the
---stand-in when the extra textures would need sublevels above 7 (a region at a high sublevel).
---@param region Texture|FontString
---@param spec string|VCL.PaintSpec
---@param opts? { host?: string }         # the host whose fallback style applies
---@return boolean
function VCL.Paint(region, spec, opts) end

---Stops painting a region and puts back what Paint changed (white or the default where the
---original could not be read). Returns true when the region was painted.
---@param region Texture|FontString
---@return boolean
function VCL.Unpaint(region) end

---@param region Texture|FontString
---@return boolean
function VCL.IsPainted(region) end

-- ===========================================================================================
-- Class colors
-- ===========================================================================================

---A class color, read from the client: CUSTOM_CLASS_COLORS (read only), then C_ClassColor, then
---RAID_CLASS_COLORS. Returns r, g, b, a, or nothing for an unknown class.
---@param classFile string "MAGE", or "player"
---@return number|nil, number|nil, number|nil, number|nil
function VCL.ClassColor(classFile) end

---The client's class files in class id order, from its class info API (a fresh copy).
---@return string[]
function VCL.ClassFiles() end

---A drop shadow: a token preset with any field overridden. Lengths are UI units or space tokens.
---@class VCL.ShadowSpec
---@field preset? string                  # a tokens.shadow name: "surface", "floating"
---@field offsetX? number|string
---@field offsetY? number|string          # down is positive, as in CSS
---@field blur? number|string             # the falloff reaches `blur` outside the shadow box
---@field spread? number|string
---@field color? VCL.ColorRef             # default the preset's color ("$shadow-<preset>"), else "$shadow"

---One texture layer above a part's fill. Textures are white shapes tinted at run time, so one
---set serves every color. The library's own names: white, gloss, bevel-highlight, bevel-shade,
---inner-shadow, soft-radial, radial-cone, soft-shadow, noise, stripes, round-2/4/6/8/10/12/16,
---round-full (a disc), pill-left/right/top/bottom (the pill caps a "full" mask uses). Since
---contract 0.8 (ADR-0057): face-a/b/c and face-hover-a/b/c (a gradient button's radial face
---ramps), thumb-brushed, thumb-sheen, thumb-bevel-light and thumb-bevel-shade (the switch's
---spun-aluminium thumb: its rings, sheen, lit rim and shaded rim), well-shade (the
---switch well's inset shade), focus-ring and field-ring (ring outlines), round-10. VCL.TextureList
---lists them all.
---@class VCL.Layer
---@field texture? string                 # ours ("gloss"), a LibSharedMedia key, or a file path;
---                                       # default plain white
---@field blend? "BLEND"|"ADD"|"MOD"|"ALPHAKEY"|"DISABLE" # default by texture kind: ADD for
---                                       # highlights, BLEND otherwise. No overlay blend exists:
---                                       # ADD only lightens, MOD only darkens
---@field color? VCL.ColorRef             # vertex color tint; default white, black for shade
---                                       # textures (unless blend is MOD)
---@field gradient? VCL.GradientRef       # a gradient instead of a flat tint. A layer is one texture,
---                                       # so a gradient one SetGradient cannot draw shows its first
---                                       # and last colors along the nearest axis
---@field alpha? number|string            # 0..1 or an opacity token; default 1
---@field slice? number|number[]|false    # nine-slice margins in texels (left, top, right, bottom);
---                                       # default the texture's own
---@field sliceMode? "stretched"|"tiled"
---@field tile? boolean|"H"|"V"           # repeat the texture instead of stretching it
---@field inset? number|string|(number|string)[] # from the frame's edges: one value or { l, t, r, b };
---                                       # negative grows past the frame (glows)
---@field coords? number[]                # SetTexCoord(left, right, top, bottom)
---@field rotation? number                # radians
---@field desaturate? number              # 0..1
---@field drawLayer? "BACKGROUND"|"BORDER"|"ARTWORK"|"OVERLAY" # default BACKGROUND
---@field subLevel? integer               # default the layer's index (1..7), above the fill
---@field masked? boolean                 # false keeps this layer out of the part's mask
---@field key? string                    # since contract 0.9: a camelCase name (VCL.PartKey's
---                                       # grammar) that lets a later step's keyed list merge into
---                                       # this entry (VCL.PartFields.layers). Unused by the painter
---@field area? "outer"|"inner"           # with a `frame`: "outer" (default) anchors the layer to
---                                       # the part's edges, "inner" to the rectangle inside the
---                                       # frame. Since contract 0.8

---A compound variant: conditions on variant axes and states, plus the parts to apply.
---A list value in `when` means "any of these". Conditions may name variant axes and states only.
---@class VCL.CompoundVariant
---@field when table<string, any>
---@field [string] VCL.PartFields

---@class VCL.Recipe
---@field base? VCL.PartMap
---@field variants? table<string, table<string, VCL.PartMap>>   # axis -> value -> parts
---@field defaultVariants? table<string, any>
---@field compoundVariants? VCL.CompoundVariant[]
---@field states? table<string, VCL.PartMap>                    # "hover", or combinations "checked+hover"
---@field variantOrder? string[]                              # axis order; alphabetical when absent
---@field surface? string                                     # part that takes host shape props; "root"

---@class VCL.StyleDef
---@field label? string
---@field inherits? string|false          # default "Base"
---@field theme? table<VCL.ThemeSlot, string> # VCL.Theme options. Their colors, both modes, are laid
---                                       # over the parent's tokens and rebuilt whenever the palette
---                                       # changes (VCL.RegisterColorFamily). Checked at registration:
---                                       # an unknown slot or family is an error
---@field tokens? table                   # deep-merged over the parent's tokens (and this theme)
---@field modes? table<string, table>     # { light = { color = { ... } } }
---@field components? table<string, VCL.Recipe>
---@field lock? { radius?: VCL.Lock, border?: VCL.Lock, shadow?: VCL.Lock, shape?: VCL.Lock, parts?: VCL.Lock }
---                                       # `shape` since contract 0.9: "scale" keeps a preset name
---                                       # or a shape table with no raw numbers in it. Since 0.9,
---                                       # `parts = "scale"` also drops a `shape` or `glow` table
---                                       # with a raw number at any depth

---Registers or replaces a style. Widgets repaint on the next frame.
---@param name string
---@param def VCL.StyleDef
function VCL.RegisterStyle(name, def) end

---@param name string
---@return boolean
function VCL.HasStyle(name) end

---Sets the global style every widget uses. VaultUI calls this; other AddOns should not.
---@param name string|nil
function VCL.SetGlobalStyle(name) end

---@return string|nil
function VCL.GetGlobalStyle() end

---Sets the style a host AddOn's widgets (props.host = host) use when no global style is set.
---@param host string
---@param name string
function VCL.SetFallbackStyle(host, name) end

---@param mode "dark"|"light"
function VCL.SetMode(mode) end

---@return string
function VCL.GetMode() end

---Resolves a component's parts for a style, props and states (the nine steps).
---@param styleName string
---@param component string
---@param props? table
---@param states? table<VCL.State, boolean>
---@return { parts: VCL.PartMap, tokens: VCL.Tokens }|nil
function VCL.ResolveStyle(styleName, component, props, states) end

---A style's resolved tokens. A style's `tokens` overrides any of these by name. Sizes are UI units.
---Spacing, radius, fontSize, lineHeight, opacity, duration and shadow come from V2's primitives
---(Palettes/V2/Primitives.lua) at 12 UI units per rem; borderWidth and size are the library's own.
---@class VCL.Tokens
---@field palette table<string, number[]>       # every palette color as { r, g, b }
---@field color table<string, VCL.ColorRef>     # semantic colors ("primary", "shadow", ...), and one
---                                       # "shadow-<preset>" per shadow token: V2's own color in light
---                                       # mode, "$shadow" in dark mode (ADR-0042, since contract 0.7)
---@field space table<string, number>           # "0" 0, "1" 3, "2" 6, "3" 9, "4" 12, "6" 18, "8" 24, "12" 36, "16" 48
---@field radius table<string, number>          # none 0, sm 4, md 6, lg 8, xl 12, full 9999
---@field shape table<string, VCL.ShapeSpec>  # named shape presets per role (card, window, button,
---                                       # field, tab, bar, castbar). Since contract 0.9; empty
---                                       # until the shape engines ship (a later phase)
---@field cut table<string, number>             # sizes of cut corners, UI units. Since 0.9; empty
---@field depth table<string, number>           # depths of points, notches and slants, UI units.
---                                       # Since contract 0.9; empty
---@field fontSize table<string, number>        # xs 8, sm 10, base 12, lg 14, xl 17, 2xl 21, 3xl 25, 4xl 30
---@field lineHeight table<string, number>      # per fontSize name: extra UI units between lines (SetSpacing)
---@field opacity table<string, number>         # disabled 0.5, muted 0.72, overlay 0.88
---@field duration table<string, number>        # seconds: instant 0, fast 0.12, standard 0.2, emphasis 0.32
---@field shadow table<string, VCL.ShadowToken> # surface, floating
---@field gradient table<string, VCL.GradientRef> # primary, secondary, tertiary, accent, destructive,
---                                       # success, warning, info: { derive = "$<role>" } by default
---@field borderWidth table<string, number|{ units: number }> # a number is physical pixels, a table
---                                       # UI units snapped to whole pixels (at least one): none 0,
---                                       # hairline 1, thin 1, DEFAULT { units = 1.5 }, thick
---                                       # { units = 2.25 }. Tables, hairline and the new DEFAULT and
---                                       # thick since contract 0.8 (ADR-0057); they were 1 and 2 pixels
---@field size table<string, number>            # control heights: xs 22, sm 26, md 32, lg 38, xl 44
---@field iconSize table<string, number>        # icon sizes in UI units (the library's own, like size):
---                                       # xs 12, sm 14, md 16, lg 20, xl 24. Since contract 0.7
---@field font VCL.FontTokens               # since contract 0.8 (ADR-0046)
---@field fontNormalize boolean             # true: text sizes are multiplied by the chosen family's
---                                       # `scale` (VCL.Fonts.Path), so swapping fonts keeps text
---                                       # about the same apparent size. Default true. Since 0.8

---The font tokens. Each value is a font family key ("atkinson-next", VCL.Fonts), "game"
---(STANDARD_TEXT_FONT) or a font file path. Every default is "game", so the library's default look
---does not change; VaultUI sets its own. Bold text parts use `sansBold`. Since contract 0.8.
---@class VCL.FontTokens
---@field sans string                      # body text
---@field sansBold string                  # bold body text
---@field mono string                      # monospace
---@field condensed string                 # numbers on bars
---@field display string                   # headings

---A shadow token: V2's elevation geometry in UI units. Its color is a reference to the mode's
---"shadow-<preset>" color token, so one preset reads in both modes and follows VCL.SetMode
---(ADR-0042). It was V2's color as { r, g, b, a } before contract 0.7.
---@class VCL.ShadowToken
---@field color VCL.ColorRef  # "$shadow-surface", "$shadow-floating"
---@field offsetX number
---@field offsetY number
---@field blur number
---@field spread number

-- ===========================================================================================
-- The part model (since contract 0.9, ADR-0071; docs/plan/frames-and-windows.md section 2)
-- ===========================================================================================

-- The key grammar, frozen in contract 0.9. Keys are public names under ADR-0034: a rename keeps
-- the old key as an alias with an end-of-support date.

---A part key: lower camel case, a lower-case letter then letters and digits
---(`^[a-z][a-zA-Z0-9]*$`), unique within its component or element: `root`, `hoverFace`,
---`healthBg`. No dots or other separators. Since contract 0.9.
---@alias VCL.PartKey string

---An element key: two or more dotted part-key-shaped segments, owner first: `vaultui.window`,
---`vaultui.hud.targetCast`, `myaddon.panel`. Registered from a later contract (VCL.RegisterElement);
---the grammar is fixed now. Since contract 0.9.
---@alias VCL.ElementKey string

---A theme scope: a component name (`Button`: an upper-case letter, then letters and digits),
---optionally narrowed to one value of its `variant` axis (`Button[ghost]`, `Button[outline-neutral]`:
---letters, digits and hyphens), or an element key. Since contract 0.9.
---@alias VCL.ThemeScope string

---A theme path: `<scope>/<part>` with exactly one `/`: `Button/root`, `Button[ghost]/label`,
---`vaultui.hud.target/healthBg`. Since contract 0.9.
---@alias VCL.ThemePath string

---What a part is, and so which field groups a theme may set on it. Since contract 0.9.
---  box   a frame painted as a box: shape, fill, frame, effects, spacing
---  text  a FontString: font, size, color, alignment, spacing
---  icon  an icon texture or atlas: size, tint, desaturate, a masked shape
---  bar   a StatusBar fill and its background (HUD, later)
---  slot  a child VCL widget (`component` names it); only its props are themed
---  line  a separator, divider, underline or indicator: color, thickness, variant
---@alias VCL.PartKind "box"|"text"|"icon"|"bar"|"slot"|"line"

---A field kind a part accepts (the catalogue VCL.ThemeFields arrives in a later contract with
---validation and limits; 0.9 fixes the names). Since contract 0.9.
---@alias VCL.FieldKind "corners"|"ends"|"frame"|"fill"|"texture"|"shadow"|"glow"|"space"|"size"|"fontSize"|"font"|"color"

---One declared part, as VCL.Parts returns it. Since contract 0.9.
---@class VCL.PartDecl
---@field kind VCL.PartKind
---@field label string                    # the name an editor shows (English; VaultUI localises)
---@field states VCL.State[]              # the single states it can be themed in, in
---                                       # Style.STATE_ORDER (weakest first); may be empty
---@field fields VCL.FieldKind[]          # the field kinds it accepts; by default those of its kind
---@field edge? "top"|"right"|"bottom"|"left" # the edge it sits on, when it sits on one
---@field component? string               # slot parts: the child's component name

---The declared parts of a component, read-only: a new copy on each call, so changing it changes
---nothing. `scope` is a component name, or a component scope narrowed to a variant
---(`"Button[ghost]"`, which gives Button's parts). nil for a component with no declaration, and
---for a narrowed scope whose value is not one of the component's `variant` axis (`Button[bogus]`,
---`Text[2xl]`: `2xl` is a `size`).
---Every library component declares its parts (keys match its recipe's parts): Button,
---IconButton, Input, Select, SelectItem, Slider, Switch, Tabs, TabsTrigger, Text, Separator,
---Surface and ScrollArea. A declaration's bad key (outside VCL.PartKey's grammar), unknown kind,
---state, field kind or edge is refused when it is declared and reported once through the error
---handler; the rest of the declaration is kept. A player theme (a later contract) can theme only
---declared parts; recipes, styles and the `parts` prop are unaffected in 0.9. No
---kind is ever guessed from a key's name. Since contract 0.9.
---@param scope VCL.ThemeScope
---@return table<VCL.PartKey, VCL.PartDecl>|nil
function VCL.Parts(scope) end

-- ===========================================================================================
-- Components
-- ===========================================================================================

---Props every component takes.
---@class VCL.CommonProps
---@field host? string                    # the creating AddOn, for its fallback style
---@field radius? string                  # host shape props (resolution step 6)
---@field shape? string|VCL.ShapeSpec      # a host shape prop too, since contract 0.9 (merged into
---                                       # the surface part like radius; not drawn yet)
---@field border? string|number|table
---@field shadow? string|table
---@field parts? VCL.PartMap              # instance overrides (resolution step 9)
---@field forceStates? table<VCL.State, boolean> # states shown as always on, for galleries and
---                                       # previews. It changes the look only: a forced disabled
---                                       # still clicks (use disabled). Unknown names are reported
---                                       # once and ignored. Since contract 0.7

---What every widget has, frame or region. Since contract 0.7 (VCL.Widget's methods, unchanged).
---@class VCL.WidgetBase
local WidgetBase = {}

---Merges `changes` into the widget's props and repaints.
---@param changes table
function WidgetBase:SetProps(changes) end

---@param key string
---@return any
function WidgetBase:GetProp(key) end

---True when the widget is in `state`. Reports the real states, never forceStates.
---@param state VCL.State
---@return boolean
function WidgetBase:HasState(state) end

---A widget whose root is a frame. Since contract 0.7 it extends VCL.WidgetBase (same methods).
---Text and Separator extend VCL.WidgetBase and their region type instead.
---@class VCL.Widget: VCL.WidgetBase, Frame
local Widget = {}
