-- Text: a font string painted from the theme (since contract 0.7). Every label, caption and
-- heading in the VaultUI window.
--
--   VCL.Text(parent, {
--       text = "Accent",                               -- any value; secret text is shown, never measured
--       size = "xs" | "sm" | "base" | "lg" | "xl" | "2xl" | "3xl" | "4xl",
--       tone = "default" | "muted" | "destructive",
--       align = "left" | "center" | "right",
--       width = 240,                                   -- optional: wraps at this width
--       maxLines = 2,                                  -- with width only
--       layer = "ARTWORK",                             -- draw layer
--       disabled = false,                              -- dims the text
--       variant = "default" | "heading",               -- since 0.8: heading is xl, display font, gradient
--       gradient = { "$primary", "$secondary" },       -- since 0.8: color refs, letter by letter; false: none
--       on = "$card",                                  -- since 0.8: the background under it (default "$background")
--       divider = true,                                -- since 0.8: a gradient Separator under the text
--       dividerWidth = 652,                            -- since 0.8: its length (default width, else the words')
--   })
--
-- It is a font string, not a frame: it cannot take the mouse. Change the text with
-- SetProps({ text = ... }) or the font string's own SetText; a repaint never changes the text,
-- unless a gradient is on (below).
--
-- Gradient text (since contract 0.8). With a gradient (the `gradient` prop, else the recipe's
-- text-part `stops`, which the heading variant sets), every visible UTF-8 character gets its own
-- |cffrrggbb escape, the stops spaced evenly from the first character to the last and mixed in
-- OKLCH (Color.MixOKLCH). Spaces stay plain and do not count; a lone "|" is doubled so it shows as
-- itself and an escaped "||" stays one character; color escapes in the text give way, and |n,
-- textures, atlases and links pass through whole (amended 2026-12-19). When the `on` background is
-- light (luminance 0.5 or more), each stop under 3:1 against it (WCAG's large-text ratio) is
-- darkened 0.02 OKLCH lightness at a time until it reaches 3:1; on a dark background the stops
-- stay as they are. The colored string is rebuilt from props.text on every paint (mode, palette or
-- style change, state change), so with a gradient on, change the text with SetProps: a direct
-- SetText is replaced at the next paint. GetText then returns the escaped string; GetPlainText (or
-- GetProp("text")) returns the words. Secret text is never colored or read: it is shown as it is
-- (ADR-0016). A stop that does not resolve shows the plain text. VCL.GradientText(text, stops,
-- options) gives the same string for any font string.
--
-- The divider (since contract 0.8, the heading divider). With `divider = true` the Text draws a
-- Separator in its `gradient` variant under itself, on the font string's parent: its top-left
-- corner on the text's bottom-left corner, `gap` lower (the recipe's `divider` part; Base "1", 3
-- units). Its length is `dividerWidth`, else `width`, else the measured words (never a secret:
-- then 0), measured again at each paint. Its `on` is the Text's (default "$background"), so it
-- fades out to that surface in light mode, and its `host` is the Text's. It is off by default, for
-- headings too: it adds height and a texture on the parent, so the caller opts in. While it is
-- on, GetStringHeight returns the text's height plus the gap and the divider's thickness, so a
-- stack that measures the Text leaves room for it; GetDivider returns the Separator. It shows and
-- hides with the text (Show, Hide and SetShown are wrapped); `divider = false` hides it.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget, Paint, Color = ns.Widget, ns.Paint, ns.Color

local ALLOWED = {
    variant = { default = true, heading = true },
    size = { xs = true, sm = true, base = true, lg = true, xl = true, ["2xl"] = true, ["3xl"] = true, ["4xl"] = true },
    tone = { default = true, muted = true, destructive = true },
    align = { left = true, center = true, right = true },
}

local function checkProps(changes)
    for key, allowed in pairs(ALLOWED) do
        local value = changes[key]
        if value ~= nil and not allowed[value] then
            ns.Report("VCL.Text: unknown " .. key .. " " .. tostring(value))
        end
    end
    local maxLines = changes.maxLines
    if maxLines ~= nil and type(maxLines) ~= "number" then
        ns.Report("VCL.Text: maxLines must be a number")
    end
    local width = changes.width
    if width ~= nil and type(width) ~= "number" then
        ns.Report("VCL.Text: width must be a number")
    end
    local divider = changes.divider
    if divider ~= nil and type(divider) ~= "boolean" then
        ns.Report("VCL.Text: divider must be true or false")
    end
    local dividerWidth = changes.dividerWidth
    if dividerWidth ~= nil and type(dividerWidth) ~= "number" then
        ns.Report("VCL.Text: dividerWidth must be a number")
    end
    local gradient = changes.gradient
    if gradient ~= nil and gradient ~= false then
        local valid = type(gradient) == "table" and #gradient > 0
        if valid then
            for i = 1, #gradient do
                local kind = type(gradient[i])
                if kind ~= "string" and kind ~= "table" then
                    valid = false
                end
            end
        end
        if not valid then
            ns.Report("VCL.Text: gradient must be a list of color references, or false")
        end
    end
end

-- The text to show: a secret as it is (never compared or converted), "" for nil, a string or
-- number as it is, and any other value through tostring (SetText takes a cstring).
local function shown(text)
    if ns.Secrets.IsSecret(text) then
        return text
    end
    if text == nil then
        return ""
    end
    local kind = type(text)
    if kind == "string" or kind == "number" then
        return text
    end
    return tostring(text)
end

local function layout(fontString)
    local props = fontString.vcl.props
    local width = props.width
    if type(width) == "number" then
        fontString:SetWidth(width)
        fontString:SetWordWrap(true)
        if type(props.maxLines) == "number" then
            fontString:SetMaxLines(props.maxLines)
        else
            fontString:SetMaxLines(0)
        end
    else
        fontString:SetWordWrap(false)
    end
end

-- The words as a string (since contract 0.8): shown(text), with a number as its digits. A secret
-- stays as it is.
local function plainOf(text)
    local value = shown(text)
    if not ns.Secrets.IsSecret(value) and type(value) == "number" then
        return tostring(value)
    end
    return value
end

-- Gradient stops (since contract 0.8) ------------------------------------------------------------

--- A caller's gradient stops as { { color = ref, pos = number|nil }, ... }, or nil when they are not
--- a list of two or more { color, position } entries. An entry is { ref, position } or
--- { color = ref, position = p } (`pos` works too); a ref is a color reference or an { r, g, b, a }
--- table; a position is a number from 0 to 1 or nil (spread evenly, as CSS does). Internal: the
--- Separator's gradient variant, Tabs' selectedGradient and VCL.ReadableGradient read stops so.
function ns.GradientStops(stops)
    if type(stops) ~= "table" or #stops < 2 then
        return nil
    end
    local out = {}
    for i = 1, #stops do
        local entry = stops[i]
        if type(entry) ~= "table" then
            return nil
        end
        local color = entry.color
        if color == nil then
            color = entry[1]
        end
        local pos = entry.position
        if pos == nil then
            pos = entry.pos
        end
        if pos == nil then
            pos = entry[2]
        end
        local kind = type(color)
        if (kind ~= "string" and kind ~= "table") or (pos ~= nil and type(pos) ~= "number") then
            return nil
        end
        if pos ~= nil and (pos < 0 or pos > 1) then
            return nil
        end
        out[i] = { color = color, pos = pos }
    end
    return out
end

-- Text on a gradient (since contract 0.8) ----------------------------------------------------------

local function clip01(v)
    return v < 0 and 0 or (v > 1 and 1 or v)
end

-- Body text needs 4.5:1 against its background (WCAG 2, 1.4.3).
local GRADIENT_RATIO = 4.5
-- The two label colors tried: white and a near-black (#111111).
local WHITE_TEXT = { 1, 1, 1 }
local NEAR_BLACK_TEXT = { 17 / 255, 17 / 255, 17 / 255 }
-- Points sampled between two stops: the GPU blends a segment in sRGB, and the contrast of a blend
-- is not linear in its position.
local GRADIENT_SAMPLES = 32
local DARKEN_STEP = 0.02

-- The lowest contrast of (r, g, b) text over the stops { { r, g, b, a, pos }, ... } (positions
-- fixed), sampled along each stop-to-stop segment as the GPU blends it.
local function worstContrast(stops, r, g, b)
    local low = math.huge
    for i = 1, #stops do
        local s = stops[i]
        low = math.min(low, Color.Contrast(r, g, b, s[1], s[2], s[3]))
    end
    for i = 1, #stops - 1 do
        local a, z = stops[i], stops[i + 1]
        for k = 1, GRADIENT_SAMPLES - 1 do
            local p = k / GRADIENT_SAMPLES
            local c =
                Color.Contrast(r, g, b, a[1] + (z[1] - a[1]) * p, a[2] + (z[2] - a[2]) * p, a[3] + (z[3] - a[3]) * p)
            low = math.min(low, c)
        end
    end
    return low
end

-- A stop darkened in OKLCH lightness (chroma and hue kept, chroma fitted to sRGB) until white
-- reads `ratio` on it; black when nothing does. Unchanged when white already reads.
local function darkenFor(s, ratio)
    local r, g, b = s[1], s[2], s[3]
    if Color.Contrast(1, 1, 1, r, g, b) >= ratio then
        return s, false
    end
    local lightness, chroma, hue = Color.ToOKLCH(r, g, b)
    while lightness > 0 do
        lightness = math.max(0, lightness - DARKEN_STEP)
        local nr, ng, nb = Color.FromOKLCHFit(lightness, chroma, hue)
        nr, ng, nb = clip01(nr), clip01(ng), clip01(nb)
        if Color.Contrast(1, 1, 1, nr, ng, nb) >= ratio then
            return { nr, ng, nb, s[4], s[5] }, true
        end
    end
    return { 0, 0, 0, s[4], s[5] }, true
end

--- Internal: VCL.ReadableGradient against a token set. Returns the result table or nil.
function ns.ReadableGradient(stops, tokens, ratio)
    ratio = type(ratio) == "number" and ratio or GRADIENT_RATIO
    local list = ns.GradientStops(stops)
    if not list then
        return nil
    end
    local entries = {}
    for i, stop in ipairs(list) do
        local r, g, b, a = Color.Resolve(stop.color, tokens)
        if not r then
            return nil
        end
        entries[i] = { color = { r, g, b, a or 1 }, pos = stop.pos }
    end
    -- Positions fixed as a drawn gradient fixes them (first 0, last 1, missing spread evenly).
    local model = ns.Gradient.Resolve({ kind = "linear", angle = 90, stops = entries }, nil)
    if not model then
        return nil
    end
    local fixed = {}
    for i, s in ipairs(model.stops) do
        fixed[i] = { s[1], s[2], s[3], s[4], s[5] }
    end
    local best, bestContrast
    for _, candidate in ipairs({ WHITE_TEXT, NEAR_BLACK_TEXT }) do
        local c = worstContrast(fixed, candidate[1], candidate[2], candidate[3])
        if not bestContrast or c > bestContrast then
            best, bestContrast = candidate, c
        end
    end
    if bestContrast >= ratio then
        return {
            stops = fixed,
            foreground = { best[1], best[2], best[3] },
            contrast = bestContrast,
            darkened = false,
            ratio = ratio,
        }
    end
    local darkened, any = {}, false
    for i, s in ipairs(fixed) do
        local changed
        darkened[i], changed = darkenFor(s, ratio)
        any = any or changed
    end
    return {
        stops = darkened,
        foreground = { 1, 1, 1 },
        contrast = worstContrast(darkened, 1, 1, 1),
        darkened = any,
        ratio = ratio,
    }
end

--- The label color that reads on every point of a gradient, and the gradient to draw (since
--- contract 0.8). `stops` is a list of { color, position } (VCL.Separator's form). White and a
--- near-black (#111111) are tried against every point, sampled as the GPU blends the stops (in
--- sRGB); the one whose lowest contrast is higher wins when it reaches `options.ratio` (default
--- 4.5:1). When neither does, each stop white does not reach the ratio on is darkened in OKLCH
--- lightness, 0.02 at a time, chroma and hue kept, until white does, and the text is white.
--- Options: `host` (resolve with that host's active style), `mode` ("dark" or "light", default the
--- current one), `ratio`. Returns { stops = { { r, g, b, a, position }, ... } (the ones to draw),
--- foreground = { r, g, b }, contrast = the lowest ratio, darkened = boolean, ratio }, or nil when
--- the stops are not a list of two or more or a color does not resolve. Stops' alpha is ignored:
--- the gradient is taken as opaque.
function VCL.ReadableGradient(stops, options)
    options = type(options) == "table" and options or {}
    local mode = options.mode
    if mode ~= "dark" and mode ~= "light" then
        mode = nil
    end
    local tokens = ns.Style.Tokens(ns.Style.Active(options.host), mode)
    return ns.ReadableGradient(stops, tokens, options.ratio)
end

-- Gradient text (since contract 0.8) ------------------------------------------------------------

-- Large text needs 3:1 against its background (WCAG 2, 1.4.3); each darkening step lowers OKLCH
-- lightness by READABLE_STEP.
local READABLE_RATIO = 3
local READABLE_STEP = 0.02

local function clip(v)
    return v < 0 and 0 or (v > 1 and 1 or v)
end

-- A channel as the escape will carry it: clipped and rounded to 8 bits, so the contrast checked is
-- the contrast shown.
local function byte(v)
    return math.floor(clip(v) * 255 + 0.5) / 255
end

-- The stop as shown on a light background: darkened in OKLCH lightness, chroma and hue kept (chroma
-- fitted to sRGB), until it reaches READABLE_RATIO against br, bg, bb. Black when nothing does.
local function readable(r, g, b, br, bg, bb)
    r, g, b = byte(r), byte(g), byte(b)
    if Color.Contrast(r, g, b, br, bg, bb) >= READABLE_RATIO then
        return r, g, b
    end
    local lightness, chroma, hue = Color.ToOKLCH(r, g, b)
    while lightness > 0 do
        lightness = math.max(0, lightness - READABLE_STEP)
        local nr, ng, nb = Color.FromOKLCHFit(lightness, chroma, hue)
        nr, ng, nb = byte(nr), byte(ng), byte(nb)
        if Color.Contrast(nr, ng, nb, br, bg, bb) >= READABLE_RATIO then
            return nr, ng, nb
        end
    end
    return 0, 0, 0
end

-- The stops ({ ref, ... }) resolved against `tokens` to { { r, g, b }, ... }, made readable on
-- `on` when that background is light. nil when the list is empty or a stop does not resolve.
local function resolveStops(stops, on, tokens)
    if type(stops) ~= "table" or #stops == 0 then
        return nil
    end
    local br, bg, bb = Color.Resolve(on or "$background", tokens)
    local light = br ~= nil and Color.Luminance(br, bg, bb) >= 0.5
    local colors = {}
    for i = 1, #stops do
        local r, g, b = Color.Resolve(stops[i], tokens)
        if not r then
            return nil
        end
        if light then
            r, g, b = readable(r, g, b, br, bg, bb)
        end
        colors[i] = { r, g, b }
    end
    return colors
end

-- The color at t (0..1) along colors, evenly spaced, mixed in OKLCH (hue along the shorter arc).
local function colorAt(colors, t)
    local n = #colors
    if n == 1 or t <= 0 then
        return colors[1][1], colors[1][2], colors[1][3]
    end
    if t >= 1 then
        return colors[n][1], colors[n][2], colors[n][3]
    end
    local position = t * (n - 1)
    local i = math.floor(position) + 1
    local p = position - (i - 1)
    local a, b = colors[i], colors[i + 1]
    -- MixOKLCH's p weighs its first color.
    return Color.MixOKLCH(a[1], a[2], a[3], b[1], b[2], b[3], 1 - p)
end

-- Escapes that pass through whole, plain and uncounted: a texture, an atlas, a Battle.net name
-- and a link (with its shown text, which keeps the link's own look).
local WHOLE_ESCAPES = { T = "^|T.-|t", A = "^|A.-|a", K = "^|K.-|k", H = "^|H.-|h.-|h" }

-- `plain` cut into pieces: { text, visible }. A visible piece is one UTF-8 character (a lead byte
-- 194 to 244 with its continuation bytes; any other byte alone, so no byte is ever dropped) or a
-- pipe, written "||" (an escaped "||" in the text, or a lone "|", which is doubled). Whitespace
-- and the escapes above are plain pieces; color escapes (|cAARRGGBB, |cnNAME:) and |r are dropped,
-- since the gradient gives every character its color.
local function pieces(plain)
    local out, i, n = {}, 1, #plain
    while i <= n do
        local c = string.sub(plain, i, i)
        if c == "|" then
            local nextChar = string.sub(plain, i + 1, i + 1)
            local whole = WHOLE_ESCAPES[nextChar] and string.match(plain, WHOLE_ESCAPES[nextChar], i)
            local color = nextChar == "c"
                and (string.match(plain, "^|c%x%x%x%x%x%x%x%x", i) or string.match(plain, "^|cn[^:|]*:", i))
            if nextChar == "|" then
                out[#out + 1] = { "||", true }
                i = i + 2
            elseif nextChar == "r" then
                i = i + 2
            elseif nextChar == "n" then
                out[#out + 1] = { "|n", false }
                i = i + 2
            elseif color then
                i = i + #color
            elseif whole then
                out[#out + 1] = { whole, false }
                i = i + #whole
            else
                out[#out + 1] = { "||", true }
                i = i + 1
            end
        elseif string.find(c, "^%s$") then
            out[#out + 1] = { c, false }
            i = i + 1
        else
            local lead, j = string.byte(c), i + 1
            if lead >= 194 and lead <= 244 then
                while j <= n and j <= i + 3 do
                    local b = string.byte(plain, j)
                    if b < 128 or b > 191 then
                        break
                    end
                    j = j + 1
                end
            end
            out[#out + 1] = { string.sub(plain, i, j - 1), true }
            i = j
        end
    end
    return out
end

-- `plain` (a readable string) with each visible character in its own escape along `colors`.
local function colorize(plain, colors)
    local list = pieces(plain)
    local visible = 0
    for _, piece in ipairs(list) do
        if piece[2] then
            visible = visible + 1
        end
    end
    local out, index = {}, 0
    for _, piece in ipairs(list) do
        if piece[2] then
            local t = visible > 1 and index / (visible - 1) or 0
            index = index + 1
            local r, g, b = colorAt(colors, t)
            out[#out + 1] = "|cff" .. string.sub(Color.ToHex(clip(r), clip(g), clip(b)), 2) .. piece[1] .. "|r"
        else
            out[#out + 1] = piece[1]
        end
    end
    return table.concat(out)
end

-- The colored string, or nil when it cannot be colored (secret, empty, no or bad stops). The
-- secret check comes before anything reads the text (ADR-0016).
local function gradientString(text, stops, on, tokens)
    if ns.Secrets.IsSecret(text) or type(text) ~= "string" or text == "" then
        return nil
    end
    local colors = resolveStops(stops, on, tokens)
    if not colors then
        return nil
    end
    return colorize(text, colors)
end

-- The stops a widget uses: the gradient prop (false turns the recipe's off), else the recipe's.
local function stopsFor(props, part)
    local gradient = props.gradient
    if gradient == false then
        return nil
    end
    if gradient ~= nil then
        return gradient
    end
    return part.stops or nil
end

-- The divider (since contract 0.8) ---------------------------------------------------------------

-- Show, Hide and SetShown on the text also show or hide its divider (wrapped once, when the
-- divider is made). The divider shows only while the text does and `divider` is true.
local function syncDividerShown(fontString)
    local divider = fontString.vcl.divider
    if divider then
        divider:SetShown(fontString.vcl.props.divider == true and fontString:IsShown())
    end
end

local function wrapVisibility(fontString)
    local show, hide, setShown = fontString.Show, fontString.Hide, fontString.SetShown
    function fontString:Show()
        show(self)
        syncDividerShown(self)
    end
    function fontString:Hide()
        hide(self)
        syncDividerShown(self)
    end
    function fontString:SetShown(on)
        setShown(self, on)
        syncDividerShown(self)
    end
end

-- The divider's length: dividerWidth, else width, else the measured words (0 for a secret).
local function dividerLength(fontString)
    local props = fontString.vcl.props
    if type(props.dividerWidth) == "number" then
        return props.dividerWidth
    end
    if type(props.width) == "number" then
        return props.width
    end
    if ns.Secrets.CanMeasure(fontString) then
        return ns.Secrets.Number(fontString:GetStringWidth()) or 0
    end
    return 0
end

-- Makes, places and restyles the divider, or hides it. Changes only what differs.
local function syncDivider(fontString, resolved)
    local state, props = fontString.vcl, fontString.vcl.props
    if props.divider ~= true then
        state.dividerOn = nil
        syncDividerShown(fontString)
        return
    end
    local part = resolved.parts.divider or {}
    local gap = ns.Style.Scale(resolved.tokens, "space", part.gap or "1") or 0
    local length = dividerLength(fontString)
    local on = props.on or "$background"
    local divider = state.divider
    if not divider and not VCL.Separator then
        return
    end
    if not divider then
        divider = VCL.Separator(fontString:GetParent(), {
            variant = "gradient",
            orientation = "horizontal",
            length = length,
            on = on,
            host = props.host,
        })
        state.divider = divider
        wrapVisibility(fontString)
    else
        local dp = divider.vcl.props
        if dp.length ~= length or dp.on ~= on or dp.host ~= props.host then
            divider:SetProps({ length = length, on = on, host = props.host })
        end
    end
    if state.dividerGap ~= gap then
        state.dividerGap = gap
        divider:ClearAllPoints()
        divider:SetPoint("TOPLEFT", fontString, "BOTTOMLEFT", 0, -gap)
    end
    -- GetStringHeight measures the divider when it is called: a restyle may paint the divider
    -- after this text (a new UI scale changes its snapped thickness).
    state.dividerOn = true
    syncDividerShown(fontString)
end

local function apply(fontString, resolved)
    local part = resolved.parts.text or {}
    Paint.ApplyText(fontString, part, resolved.tokens)
    local props = fontString.vcl.props
    local stops = stopsFor(props, part)
    local state = fontString.vcl
    if stops == nil then
        -- The gradient was on at the last paint: show the words again.
        if state.colored then
            state.colored = nil
            ns.Secrets.ShowText(fontString, shown(props.text))
        end
    else
        local text = plainOf(props.text)
        local colored = gradientString(text, stops, props.on, resolved.tokens)
        state.colored = colored ~= nil or nil
        ns.Secrets.ShowText(fontString, colored or text)
    end
    syncDivider(fontString, resolved)
end

--- `text` colored letter by letter along `stops` (color references, or { r, g, b } tables), as a
--- Text with that gradient shows it: OKLCH mixing, spaces plain, a lone "|" doubled, escapes read
--- as in a Text, each stop darkened to 3:1 on a light `options.on` (default "$background"). Colors
--- resolve against the tokens of `options.host`'s active style in the current mode. Secret, empty
--- and non-string text, and stops that do not resolve, give `text` back unchanged. Since contract
--- 0.8.
function VCL.GradientText(text, stops, options)
    if ns.Secrets.IsSecret(text) then
        return text
    end
    options = type(options) == "table" and options or {}
    local tokens = ns.Style.Tokens(ns.Style.Active(options.host))
    return gradientString(text, stops, options.on, tokens) or text
end

--- Creates a Text widget. See the header comment for props.
function VCL.Text(parent, props)
    props = props or {}
    -- A template gives the font string a font before Paint applies the recipe's: the client
    -- refuses SetText on a font string with no font ("Font not set"). ApplyText clears the
    -- template's shadow.
    local fontString = parent:CreateFontString(nil, props.layer or "ARTWORK", "GameFontHighlight")
    local state = Widget.Init(fontString, "Text", props, apply)
    --- The words without any gradient escapes (since contract 0.8): props.text as a string (a
    --- number as its digits, "" for nil), or a secret as it is (never measure it).
    fontString.GetPlainText = function(self)
        return plainOf(self.vcl.props.text)
    end
    --- The divider Separator (since contract 0.8), or nil before `divider = true` first made it.
    fontString.GetDivider = function(self)
        return self.vcl.divider
    end
    -- While the divider is on, the text's height counts it and its gap (since contract 0.8), so a
    -- stack that measures the Text leaves room for it. Never called on secret text by the library.
    local stringHeight = fontString.GetStringHeight
    fontString.GetStringHeight = function(self)
        local height = stringHeight(self)
        local own = self.vcl
        local divider = own.dividerOn and own.divider
        if divider and not ns.Secrets.IsSecret(height) and type(height) == "number" then
            return height + (own.dividerGap or 0) + (ns.Secrets.Number(divider:GetHeight()) or 0)
        end
        return height
    end
    state.onProps = function(self, changes)
        checkProps(changes)
        local text = changes.text
        if ns.Secrets.IsSecret(text) or text ~= nil then
            ns.Secrets.ShowText(self, shown(text))
        end
        if changes.width ~= nil or changes.maxLines ~= nil then
            layout(self)
        end
        if changes.layer ~= nil then
            self:SetDrawLayer(changes.layer)
        end
        if changes.disabled ~= nil then
            Widget.SetState(self, "disabled", self.vcl.props.disabled == true)
        end
    end
    checkProps(props)
    ns.Secrets.ShowText(fontString, shown(props.text))
    layout(fontString)
    if props.disabled == true then
        Widget.SetState(fontString, "disabled", true)
    end
    Widget.Refresh(fontString)
    return fontString
end
