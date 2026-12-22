-- Design tokens (ADR-0013). Styles override any of these; the Base style uses them as they are.
--
-- Colors come from the V2 Color Palette (ADR-0023): the palette is Core/Palette.lua's, and the
-- semantic colors of both modes are VCL.Theme() with V2's own families, after its contrast rules.
-- The `shadow` color token is our own, not V2's, and so are the per-mode shadow preset colors
-- (`shadow-surface`, `shadow-floating`; ADR-0042).
--
-- Spacing, radius, font sizes, line spacing, durations, opacity and shadows come from V2's
-- primitives (Palettes/V2/Primitives.lua, generated from V2's token files). WoW has no rem and no
-- viewport, so:
--   * one rem is V2.remUnits UI units (12, WoW's standard body text). Every size below is derived
--     from it when Defaults() runs, so changing that one number rescales them all;
--   * results are rounded to whole UI units (half a unit rounds up);
--   * the type scale is V2's fluid scale at its minimum end (base 1 rem, ratio 1.2), because there
--     is no viewport to grow with: size(step) = remUnits * baseMin * scaleMin ^ step.
-- `size`, `iconSize` and `borderWidth` are ours: V2 has nothing like them, and so are the font
-- tokens (`font`, `fontNormalize`, since contract 0.8): V2's font stacks name web fonts.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local floor, max = math.floor, math.max

local Tokens = {}

-- The color of each V2 elevation, per mode (ADR-0042). Light keeps V2's own color, a dark blue at
-- 18% (surface) or 24% (floating), as { r, g, b, a }: V2's OKLCH through Color.FromOKLCH, each
-- channel clipped, V2's alpha kept. That blue barely changes a dark background (it tints it blue
-- and leaves its luminance where it was), so in dark mode every preset is the mode's `$shadow`.
-- The shadow presets name these tokens ("$shadow-surface"), so the colors follow the mode.
local function presetColors(mode)
    local v2 = ns.V2Primitives
    local out = {}
    for name, def in pairs(v2 and v2.elevation or {}) do
        if mode == "light" then
            local r, g, b = ns.Color.FromOKLCH(def.color[1], def.color[2], def.color[3])
            out["shadow-" .. name] = { r, g, b, def.alpha }
        else
            out["shadow-" .. name] = "$shadow"
        end
    end
    return out
end

local function withShadow(colors, shadow, mode)
    local out = presetColors(mode)
    for role, ref in pairs(colors) do
        out[role] = ref
    end
    out.shadow = shadow
    return out
end

local base = VCL.Theme()

-- Semantic colors per mode. Dark is the default; Style.Tokens lays the light mode over it.
Tokens.modes = {
    dark = withShadow(base.dark, "black/60", "dark"),
    light = withShadow(base.light, "black/20", "light"),
}

-- Where the library's default colors differ from V2's own themes (see VCL.Theme).
Tokens.adjustments = base.adjustments

-- Whole UI units, half a unit rounding up.
local function round(x)
    return floor(x + 0.5)
end

-- A V2 length ({ value, unit }, unit "rem" or "px") in UI units, unrounded. A CSS px is 1/remRoot
-- of a rem (1/16), so it scales with remUnits too.
local function length(v2, value, unit)
    if unit == "px" then
        return value * v2.remUnits / v2.type.remRoot
    end
    return value * v2.remUnits
end

-- Spacing: V2's steps (Tailwind's names, "1" to "16") in rem, plus "0".
local function spacing(v2)
    local space = { ["0"] = 0 }
    for key, rem in pairs(v2.spacing) do
        space[key] = round(length(v2, rem, "rem"))
    end
    return space
end

-- Radius: shadcn/ui derives its steps from one base radius r. Ours is V2's layout.radius
-- (0.625 rem, 7.5 units at 12 units per rem): sm = r - 4, md = r - 2, lg = r, xl = r + 4, in
-- units, rounded. Steps stay fixed names so each can have its own rounded-corner art (ADR-0013).
local function radii(v2)
    local r = length(v2, v2.radius, "rem")
    return {
        none = 0,
        sm = max(0, round(r - 4)),
        md = max(0, round(r - 2)),
        lg = round(r),
        xl = round(r + 4),
        full = 9999,
    }
end

-- Font sizes by V2's Tailwind names, and the extra space between lines for each.
-- WoW's FontString:SetSpacing takes the extra UI units between lines, not a line height, so
-- lineHeight[name] = round(size * (lineHeight - 1)) from V2's line height for that step.
-- V2's letter spacing (letterSpacingEm) has no WoW equivalent: it stays in Primitives.lua, unused.
local function typeScale(v2)
    local t = v2.type
    local fontSize, lineHeight = {}, {}
    for name, step in pairs(t.names) do
        local size = v2.remUnits * t.baseMin * t.scaleMin ^ step
        fontSize[name] = round(size)
        local stepData = t.steps[tostring(step)]
        lineHeight[name] = round(size * ((stepData and stepData.lineHeight or 1) - 1))
    end
    return fontSize, lineHeight
end

-- Seconds, from V2's milliseconds, plus instant.
local function durations(v2)
    local duration = { instant = 0 }
    for name, ms in pairs(v2.motion) do
        duration[name] = ms / 1000
    end
    return duration
end

local function opacities(v2)
    local opacity = {}
    for name, value in pairs(v2.opacity) do
        opacity[name] = value
    end
    return opacity
end

-- Shadows: V2's geometry in UI units, and as color the mode's preset color token
-- ("$shadow-surface", see presetColors), so one preset reads in both modes (ADR-0042). A recipe's
-- `shadow = "surface"` names one; Core/Paint.lua draws it with the soft-shadow texture.
local function shadows(v2)
    local shadow = {}
    for name, def in pairs(v2.elevation) do
        local out = { color = "$shadow-" .. name }
        for _, key in ipairs({ "offsetX", "offsetY", "blur", "spread" }) do
            out[key] = round(length(v2, def[key].value, def[key].unit))
        end
        shadow[name] = out
    end
    return shadow
end

-- Gradient tokens: each a gradient reference (Core/Gradient.lua) a style can swap for a pack id
-- ("synthwave/black-hole") or any other reference. The defaults derive a two-stop gradient
-- from the role's own color, so they follow the theme's families (and VCL.Gradient.SetDerive).
local GRADIENT_ROLES = { "primary", "secondary", "tertiary", "accent", "destructive", "success", "warning", "info" }

local function gradients()
    local out = {}
    for _, role in ipairs(GRADIENT_ROLES) do
        out[role] = { derive = "$" .. role }
    end
    return out
end

--- The library's default tokens. Values are in UI units unless noted. Built fresh on each call
--- from ns.V2Primitives, so a changed remUnits shows in the next call.
function Tokens.Defaults()
    local v2 = ns.V2Primitives
    if not v2 then
        error("VaultComponentsLib: Palettes/V2/Primitives.lua is not loaded", 2)
    end
    local fontSize, lineHeight = typeScale(v2)
    return {
        -- The live palette: custom families registered later appear here too.
        palette = ns.Palette.colors,
        color = Tokens.modes.dark,
        space = spacing(v2),
        radius = radii(v2),
        -- Since contract 0.9 (ADR-0071): named shape presets per role (card, window, button,
        -- field, tab, bar, castbar), the sizes of cut corners and the depths of points, notches
        -- and slants, in UI units. Empty until the shape engines ship (frames-and-windows.md
        -- section 3.7); a style may fill them now, and `shape = "<name>"` resolves against them.
        shape = {},
        cut = {},
        depth = {},
        -- Ours: V2 has no border widths. A number is physical pixels; a { units = n } table is UI
        -- units that the painter snaps to whole physical pixels, at least one (Paint.FrameWidth).
        -- DEFAULT is the web's 2 px frame (1.5 units), thick its 3 px field ring (2.25 units);
        -- hairline and thin are its 1 px rings. Since contract 0.8 (ADR-0057): hairline is new,
        -- DEFAULT and thick were 1 and 2 physical pixels.
        borderWidth = { none = 0, hairline = 1, thin = 1, DEFAULT = { units = 1.5 }, thick = { units = 2.25 } },
        fontSize = fontSize,
        -- Extra UI units between lines, for FontString:SetSpacing.
        lineHeight = lineHeight,
        opacity = opacities(v2),
        -- Seconds.
        duration = durations(v2),
        shadow = shadows(v2),
        -- Gradient references by name: recipe `gradient = "$primary"`, VCL.Paint { gradient = "$primary" }.
        gradient = gradients(),
        -- Control heights. Ours: V2 has no control sizes.
        size = { xs = 22, sm = 26, md = 32, lg = 38, xl = 44 },
        -- Icon sizes (Core/Icons.lua), since contract 0.7. Ours, like `size`.
        iconSize = { xs = 12, sm = 14, md = 16, lg = 20, xl = 24 },
        -- Font tokens (since contract 0.8, ADR-0046): a family key (VCL.Fonts), "game"
        -- (STANDARD_TEXT_FONT) or a file path. Every default is "game", so the library's look does
        -- not change; VaultUI sets its own. Bold text parts use sansBold.
        font = { sans = "game", sansBold = "game", mono = "game", condensed = "game", display = "game" },
        -- Multiply text sizes by the chosen family's scale (VCL.Fonts.Path), so swapping fonts keeps
        -- text about the same apparent size. Since contract 0.8.
        fontNormalize = true,
    }
end

ns.Tokens = Tokens
