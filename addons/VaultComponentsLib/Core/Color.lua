-- Colors: conversions between OKLCH, sRGB and hex, WCAG contrast, and color references.
--
-- OKLCH (perceptual lightness, chroma, hue) is how the V2 Color Palette defines its colors
-- (ADR-0023). WoW's setters take sRGB numbers from 0 to 1, so colors are converted once, at load.
-- The matrices are CSS Color 4's, the ones V2's own converter (colorjs.io) uses.
--
-- A color reference is one of:
--   "$primary"        a semantic token of the active style      "$primary/50"   at 50% alpha
--   "azure-50"        a palette color: family, dash, two-digit step ("neutral-05", never "neutral-5")
--   "white", "black"  V2's two standalone colors               "azure-50/80"   at 80% alpha
--   "#3b82f6"         hex (also "#rgb" and "#rrggbbaa")          "transparent"
--   { r, g, b, a }    numbers from 0 to 1 (a optional)
--   "class:MAGE"      a class color, read from the client (Core/ClassColor.lua); "class:player"
--   "$class.MAGE"     the same as a token: tokens.color["class.MAGE"] when a style sets it,
--                     else the client's class color
-- Anything else resolves to nil.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local floor, max, min, cos, sin, rad, deg, atan2, sqrt =
    math.floor, math.max, math.min, math.cos, math.sin, math.rad, math.deg, math.atan2, math.sqrt

local Color = {}

local function clamp01(x)
    return max(0, min(1, x))
end

-- Lua 5.1 gives NaN for a negative number raised to 1/3, so keep the sign apart.
local function cbrt(x)
    if x < 0 then
        return -((-x) ^ (1 / 3))
    end
    return x ^ (1 / 3)
end

-- sRGB transfer function, linear light to gamma-encoded, for 0..1.
local function toGamma(x)
    if x <= 0.0031308 then
        return 12.92 * x
    end
    return 1.055 * x ^ (1 / 2.4) - 0.055
end

-- Gamma-encoded sRGB to linear light, for 0..1.
local function toLinear(x)
    if x <= 0.04045 then
        return x / 12.92
    end
    return ((x + 0.055) / 1.055) ^ 2.4
end

-- OKLab to linear sRGB: OKLab -> LMS (cubed) -> XYZ (D65) -> linear sRGB.
local function oklabToLinear(L, a, b)
    local l = (L + 0.3963377773761749 * a + 0.2158037573099136 * b) ^ 3
    local m = (L - 0.1055613458156586 * a - 0.0638541728258133 * b) ^ 3
    local s = (L - 0.0894841775298119 * a - 1.2914855480194092 * b) ^ 3
    local x = 1.2268798758459243 * l - 0.5578149944602171 * m + 0.2813910456659647 * s
    local y = -0.0405757452148008 * l + 1.112286803280317 * m - 0.0717110580655164 * s
    local z = -0.0763729366746601 * l - 0.4214933324022432 * m + 1.5869240198367816 * s
    return 3.2409699419045226 * x - 1.537383177570094 * y - 0.4986107602930034 * z,
        -0.9692436362808796 * x + 1.8759675015077202 * y + 0.04155505740717559 * z,
        0.05563007969699366 * x - 0.20397695888897652 * y + 1.0569715142428786 * z
end

-- Linear sRGB to OKLab: the same steps in reverse.
local function linearToOklab(r, g, b)
    local x = 0.41239079926595934 * r + 0.357584339383878 * g + 0.1804807884018343 * b
    local y = 0.21263900587151027 * r + 0.715168678767756 * g + 0.07219231536073371 * b
    local z = 0.01933081871559182 * r + 0.11919477979462598 * g + 0.9505321522496607 * b
    local l = cbrt(0.819022437996703 * x + 0.3619062600528904 * y - 0.1288737815209879 * z)
    local m = cbrt(0.0329836539323885 * x + 0.9292868615863434 * y + 0.0361446663506424 * z)
    local s = cbrt(0.0481771893596242 * x + 0.2642395317527308 * y + 0.6335478284694309 * z)
    return 0.210454268309314 * l + 0.7936177747023054 * m - 0.0040720430116193 * s,
        1.9779985324311684 * l - 2.42859224204858 * m + 0.450593709617411 * s,
        0.0259040424655478 * l + 0.7827717124575296 * m - 0.8086757549230774 * s
end

local function linearFromOKLCH(L, C, H)
    local h = rad(H or 0)
    return oklabToLinear(L, C * cos(h), C * sin(h))
end

local GAMUT_EPSILON = 0.00001

local function inGamut(r, g, b)
    local low, high = -GAMUT_EPSILON, 1 + GAMUT_EPSILON
    return r >= low and r <= high and g >= low and g <= high and b >= low and b <= high
end

--- OKLCH (L 0..1, C 0 and up, H degrees) to sRGB (0..1 each), the way V2 converts its palette:
--- each channel outside 0..1 is clipped on its own. Use this for V2's colors, which it matches.
function Color.FromOKLCH(L, C, H)
    local r, g, b = linearFromOKLCH(L, C, H)
    return toGamma(clamp01(r)), toGamma(clamp01(g)), toGamma(clamp01(b))
end

--- The largest chroma, no more than C, at which OKLCH (L, C, H) fits in sRGB. Lightness and hue
--- stay as they are, as browsers do when they map a color into a smaller gamut.
function Color.FitChroma(L, C, H)
    if inGamut(linearFromOKLCH(L, C, H)) then
        return C
    end
    local low, high = 0, C
    for _ = 1, 24 do
        local mid = (low + high) / 2
        if inGamut(linearFromOKLCH(L, mid, H)) then
            low = mid
        else
            high = mid
        end
    end
    return low
end

--- OKLCH to sRGB, lowering chroma until the color fits (custom families use this).
function Color.FromOKLCHFit(L, C, H)
    return Color.FromOKLCH(L, Color.FitChroma(L, C, H), H)
end

--- sRGB (0..1 each) to OKLCH: L 0..1, C 0 and up, H 0..360. A gray has chroma 0 and hue 0.
function Color.ToOKLCH(r, g, b)
    local L, a, bb = linearToOklab(toLinear(clamp01(r)), toLinear(clamp01(g)), toLinear(clamp01(b)))
    local C = sqrt(a * a + bb * bb)
    if C < 0.000001 then
        return L, 0, 0
    end
    local H = deg(atan2(bb, a))
    if H < 0 then
        H = H + 360
    end
    return L, C, H
end

--- Two sRGB colors mixed channel by channel, gamma-encoded as they are: `p` of the first and
--- `1 - p` of the second. This is how a browser draws a color at `p` alpha over another, so it
--- stands in for CSS `color-mix(in oklch, X p%, transparent)` on a known backdrop. Since contract
--- 0.8 (ADR-0057).
function Color.MixSRGB(r1, g1, b1, r2, g2, b2, p)
    local q = 1 - p
    return r1 * p + r2 * q, g1 * p + g2 * q, b1 * p + b2 * q
end

-- Below this chroma a color has no hue worth keeping (white, black, near-grays).
local ACHROMATIC = 0.0001

--- CSS `color-mix(in oklch, A p%, B)`: both colors to OKLCH, lightness and chroma mixed linearly
--- with `p` on the first, hue along the shorter arc. A color with (almost) no chroma takes the
--- other color's hue, so mixing with white or black keeps the hue. Back to sRGB with each channel
--- clipped to 0..1, as Color.FromOKLCH does. Since contract 0.8 (ADR-0057).
function Color.MixOKLCH(r1, g1, b1, r2, g2, b2, p)
    local L1, C1, H1 = Color.ToOKLCH(r1, g1, b1)
    local L2, C2, H2 = Color.ToOKLCH(r2, g2, b2)
    if C1 < ACHROMATIC then
        H1 = H2
    end
    if C2 < ACHROMATIC then
        H2 = H1
    end
    local q = 1 - p
    local d = H2 - H1
    if d > 180 then
        d = d - 360
    elseif d < -180 then
        d = d + 360
    end
    local H = (H1 + d * q) % 360
    return Color.FromOKLCH(L1 * p + L2 * q, C1 * p + C2 * q, H)
end

--- "#rgb", "#rrggbb" or "#rrggbbaa" to r, g, b, a (0..1), or nil.
function Color.FromHex(hex)
    if type(hex) ~= "string" then
        return nil
    end
    local digits = string.match(hex, "^#(%x+)$")
    if not digits then
        return nil
    end
    if #digits == 3 then
        digits = string.gsub(digits, "%x", "%0%0")
    end
    if #digits ~= 6 and #digits ~= 8 then
        return nil
    end
    local function byte(i)
        return tonumber(string.sub(digits, i, i + 1), 16) / 255
    end
    return byte(1), byte(3), byte(5), #digits == 8 and byte(7) or 1
end

--- r, g, b (0..1) to "#rrggbb".
function Color.ToHex(r, g, b)
    return string.format("#%02x%02x%02x", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

--- WCAG 2 relative luminance of an sRGB color: 0 for black, 1 for white.
function Color.Luminance(r, g, b)
    return 0.2126 * toLinear(clamp01(r)) + 0.7152 * toLinear(clamp01(g)) + 0.0722 * toLinear(clamp01(b))
end

--- WCAG 2 contrast ratio between two sRGB colors: 1 (none) to 21 (black on white).
function Color.Contrast(r1, g1, b1, r2, g2, b2)
    local a, b = Color.Luminance(r1, g1, b1), Color.Luminance(r2, g2, b2)
    if a < b then
        a, b = b, a
    end
    return (a + 0.05) / (b + 0.05)
end

--- Resolves a color reference against a token set ({ palette = ..., color = ... }).
--- Returns r, g, b, a, or nil when the reference does not resolve. Follows "$token" chains up to
--- 8 deep, so a semantic token may point at another semantic token or a palette color. Palette
--- colors come from tokens.palette when it has them, else from the library's palette.
function Color.Resolve(ref, tokens, depth)
    depth = depth or 0
    if depth > 8 then
        return nil
    end
    local kind = type(ref)
    if kind == "table" then
        return ref[1] or ref.r or 0, ref[2] or ref.g or 0, ref[3] or ref.b or 0, ref[4] or ref.a or 1
    end
    if kind ~= "string" then
        return nil
    end
    if ref == "transparent" then
        return 0, 0, 0, 0
    end
    local name, alpha = string.match(ref, "^(.-)/(%d+)$")
    if name then
        local r, g, b, a = Color.Resolve(name, tokens, depth + 1)
        if not r then
            return nil
        end
        return r, g, b, a * min(100, tonumber(alpha)) / 100
    end
    local first = string.sub(ref, 1, 1)
    if first == "#" then
        return Color.FromHex(ref)
    end
    if first == "$" then
        local key = string.sub(ref, 2)
        local value = tokens and tokens.color and tokens.color[key]
        if value == nil then
            local class = string.match(key, "^class%.(.+)$")
            if class and ns.ClassColor then
                return ns.ClassColor.Get(class)
            end
            return nil
        end
        return Color.Resolve(value, tokens, depth + 1)
    end
    if string.sub(ref, 1, 6) == "class:" then
        if ns.ClassColor then
            return ns.ClassColor.Get(string.sub(ref, 7))
        end
        return nil
    end
    local rgb = tokens and tokens.palette and tokens.palette[ref]
    if not rgb and ns.Palette then
        rgb = ns.Palette.colors[ref]
    end
    if rgb then
        return rgb[1], rgb[2], rgb[3], 1
    end
    return nil
end

VCL.Color = Color
ns.Color = Color
