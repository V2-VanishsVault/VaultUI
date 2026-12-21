-- Themes built from color families (ADR-0023). VCL.Theme(options) returns the semantic color
-- tokens of V2's dark and light themes with any family in any slot:
--
--   slot          roles                                                         V2 default
--   surface       background, foreground, card, popover, muted, border, and     neutral
--                 their foregrounds
--   primary       primary, primary-foreground, input, ring                      azure
--   highlight     accent, accent-foreground                                     purple
--   secondary     secondary, secondary-foreground                               strawberry
--   tertiary      tertiary, tertiary-foreground                                 purple
--   destructive   destructive, destructive-foreground (error mirrors them)      crimson
--   success, warning, info: the role and its foreground                         forest, amber, sky
--
-- Each role keeps V2's step for its mode; only the family changes. The tint-*, syntax-* and
-- chart-* roles keep V2's own families. Then three contrast rules (WCAG 2 ratios) fix what fails:
--   1. Every role and its "-foreground" reach 4.5:1. A failing foreground moves further from its
--      fill within its family: lighter text ends at white, darker text at black. If nothing on
--      that side passes, it tries the other side: steps 10, 05, then black, or 95, then white.
--      Either white or black always passes 4.5:1 against any color, so this always ends.
--   2. foreground and muted-foreground reach 4.5:1 on background, card and popover. The step moves
--      away from the background until it does, with the same search as rule 1.
--   3. ring reaches 3:1 on background, moving the same way.
-- Every change is listed in the result's `adjustments`, so tests and the owner can see where a
-- theme differs from V2's.
--
-- Our own addition, not V2's: hover and pressed fills (ADR-0025, ADR-0039). For each fill role
-- in STATE_FILLS the theme adds "<role>-hover" and "<role>-pressed", further from the role's
-- foreground than the fill: the nearest step that looks different enough on screen
-- (STATE_DISTANCE, measured in OKLab on the colors as drawn), ending at white or black. Steps
-- are not enough on their own: two steps outside what a screen can show are clipped to nearly
-- the same color (strawberry 50 and 55 both draw as almost pure red). Moving away from the text
-- only raises the contrast, so the text stays readable in every state. They are opaque on
-- purpose: a see-through fill would blend with whatever is behind the button, even the game world.
--
-- Also our own (ADR-0043): "track", the fill of an off control (an unchecked Switch's track), with
-- "track-foreground" (its thumb) and its own hover and pressed fills. V2 has no such role, and
-- none of its roles works for every accent: muted is the card's own color (1:1 on a muted
-- surface), and V2's input is a primary-family color, so on and off would share a hue. The track is
-- a surface-family step between the background and the text, chosen per mode in this order:
--   1. the step nearest muted where on and off differ by NON_TEXT_RATIO (3:1, WCAG 1.4.11) in
--      every state (track on primary, track-hover on primary-hover, track-pressed on
--      primary-pressed) and that reaches 3:1 on background, card, popover and muted;
--   2. else, of the steps where on and off differ by 3:1, the one that shows most on the surfaces;
--   3. else the step that does best on the weaker of the two.
-- A dark-mode accent is light and the surfaces dark, so both rarely fit: on against off goes
-- first, and the track is then as visible as that allows. For each step tried, track-foreground
-- (the thumb) starts at muted-foreground and moves like rule 1 until it reaches 4.5:1 on the
-- track, and the hover and pressed fills move away from it as for any fill. The track's choice
-- is not an adjustment: V2 has no value for it to adjust.
--
-- Also our own, since contract 0.8 (ADR-0057, docs/plan/web-look.md section 3): the web look's
-- roles, built last by Theme.Derive and listed in Theme.DERIVED: the gradient button faces of
-- seven tones, tinted fills, field, ring and wash colors, and the switch's well and thumb. They
-- copy the vanishs-vault web components' colors, worked out with two mixes:
--   over(X, p)      X at p alpha drawn on the mode's background, mixed in sRGB (Color.MixSRGB);
--   oklch(A, B, p)  CSS color-mix(in oklch, A p%, B) (Color.MixOKLCH).
-- They are opaque { r, g, b, 1 } tables, not palette references: most are mixes no step holds.
-- `ripple` is the one exception, a "white/NN" reference.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local V2, Palette, Color = ns.V2Palette, ns.Palette, ns.Color
local min = math.min

local Theme = {}

Theme.SLOTS =
    { "surface", "primary", "highlight", "secondary", "tertiary", "destructive", "success", "warning", "info" }
Theme.MODES = { "dark", "light" }
Theme.TEXT_RATIO = 4.5
Theme.RING_RATIO = 3

local STEPS = V2.steps
local STEP_INDEX = {}
for i, step in ipairs(STEPS) do
    STEP_INDEX[step] = i
end
local WHITE_INDEX = #STEPS + 1

-- Where a color sits on a family's scale: black 0, the steps 1 to 19, white 20.
local function position(ref)
    if ref == "black" then
        return 0
    end
    if ref == "white" then
        return WHITE_INDEX
    end
    return STEP_INDEX[string.match(ref, "%-(%d%d)$")]
end

local function luminance(ref)
    return Color.Luminance(Palette.Get(ref))
end

local function ratio(a, b)
    local la, lb = luminance(a), luminance(b)
    if la < lb then
        la, lb = lb, la
    end
    return (la + 0.05) / (lb + 0.05)
end

-- True when `ref` is lighter than `against`. On a tie, lighter text suits a dark color: below a
-- luminance of about 0.18, white contrasts more than black.
local function isLighter(ref, against)
    local a, b = luminance(ref), luminance(against)
    if a ~= b then
        return a > b
    end
    return b < 0.179
end

-- The colors of `family` further from the other color than `ref` is, on the lighter or darker
-- side, ending at white or black.
local function further(family, ref, lighter)
    local out = {}
    local at = position(ref)
    if lighter then
        if family then
            for i = at + 1, #STEPS do
                out[#out + 1] = family .. "-" .. STEPS[i]
            end
        end
        if ref ~= "white" then
            out[#out + 1] = "white"
        end
    else
        if family then
            for i = at - 1, 1, -1 do
                out[#out + 1] = family .. "-" .. STEPS[i]
            end
        end
        if ref ~= "black" then
            out[#out + 1] = "black"
        end
    end
    return out
end

-- The other side, when nothing further on this side passes: 10, 05, black, or 95, white.
local function otherSide(family, wasLighter)
    if wasLighter then
        if family then
            return { family .. "-10", family .. "-05", "black" }
        end
        return { "black" }
    end
    if family then
        return { family .. "-95", "white" }
    end
    return { "white" }
end

local function append(list, more)
    for _, item in ipairs(more) do
        list[#list + 1] = item
    end
    return list
end

-- The first candidate whose score reaches `need`, its score and true. When none does, whichever
-- comes closest of the candidates and the starting color `start`, its score and false; so a rule
-- that cannot pass never makes a color worse. Rules 1 and 3 always find one, because white and
-- black are both candidates and one of them reaches at least 4.58:1 against any color. Only
-- rule 2 can fail, when background, card and popover are so far apart that no text color reaches
-- 4.5:1 on all three; V2's role map never does that.
local function pick(candidates, score, need, start, startScore)
    local best, bestScore = start, startScore
    for _, ref in ipairs(candidates) do
        local s = score(ref)
        if s >= need then
            return ref, s, true
        end
        if not bestScore or s > bestScore then
            best, bestScore = ref, s
        end
    end
    return best, bestScore, false
end

-- The family a role's color comes from: its slot's family, its fixed family, or nil.
local function familyOf(entry, slots)
    if entry.slot then
        return slots[entry.slot]
    end
    return entry.family
end

local function startValue(entry, slots)
    if entry.slot then
        if entry.step then
            return slots[entry.slot] .. "-" .. entry.step
        end
        return entry.color
    end
    if entry.family then
        return entry.family .. "-" .. entry.step
    end
    return entry.color
end

local SURFACES = { "background", "card", "popover" }

-- The fill roles that get "-hover" and "-pressed" fills, and how many steps each state moves.
Theme.STATE_FILLS = {
    "primary",
    "secondary",
    "tertiary",
    "accent",
    "destructive",
    "error",
    "success",
    "warning",
    "info",
    "muted",
    "track",
}
-- WCAG 2.1 SC 1.4.11: a control's parts and states reach 3:1 against what is next to them.
Theme.NON_TEXT_RATIO = 3
-- How far each state must look from the resting fill: OKLab distance between the drawn colors.
-- 0.05 is about one step of azure, which reads clearly as a hover; pressed is twice that.
Theme.STATE_DISTANCE = { hover = 0.05, pressed = 0.10 }
local STATE_ORDER = { "hover", "pressed" }

local function lab(ref)
    local L, C, H = Color.ToOKLCH(Palette.Get(ref))
    local h = math.rad(H)
    return L, C * math.cos(h), C * math.sin(h)
end

--- How different two colors look on screen: their OKLab distance after both are drawn in sRGB.
function Theme.Distance(a, b)
    local L1, a1, b1 = lab(a)
    local L2, a2, b2 = lab(b)
    return math.sqrt((L1 - L2) ^ 2 + (a1 - a2) ^ 2 + (b1 - b2) ^ 2)
end

-- The role another role mirrors in the end (error -> destructive), or nil.
local function mirrorOf(map, role)
    local target = map[role].role
    local depth = 0
    while target and map[target].role and depth < 8 do
        target = map[target].role
        depth = depth + 1
    end
    return target
end

-- Hover and pressed for a fill: the nearest steps further from its foreground `fg` that look
-- different enough (STATE_DISTANCE), else the last one (white or black).
local function stateFills(fill, fg, family)
    local away = further(family, fill, not isLighter(fg, fill))
    local out, from = {}, 1
    for _, state in ipairs(STATE_ORDER) do
        local ref = away[#away] or fill
        for i = from, #away do
            if Theme.Distance(fill, away[i]) >= Theme.STATE_DISTANCE[state] then
                ref, from = away[i], i + 1
                break
            end
        end
        -- A safety net: keep the fill itself if a step ever reads worse than it.
        if ratio(ref, fg) < Theme.TEXT_RATIO then
            ref = fill
        end
        out[state] = ref
    end
    return out
end

local TRACK_SURFACES = { "background", "card", "popover", "muted" }

-- A track candidate's thumb: muted-foreground, moved like rule 1 until it reads at 4.5:1.
local function trackThumb(values, family, track)
    local fg = values["muted-foreground"]
    local before = ratio(track, fg)
    if before >= Theme.TEXT_RATIO then
        return fg
    end
    local lighter = isLighter(fg, track)
    local list = append(further(family, fg, lighter), otherSide(family, lighter))
    return (pick(list, function(ref)
        return ratio(track, ref)
    end, Theme.TEXT_RATIO, fg, before))
end

-- Our own "track" role (see the header): an off control's fill, its thumb and its state fills.
local function pickTrack(values, family)
    local function vsSurfaces(ref)
        local s = ratio(ref, values[TRACK_SURFACES[1]])
        for i = 2, #TRACK_SURFACES do
            s = min(s, ratio(ref, values[TRACK_SURFACES[i]]))
        end
        return s
    end
    -- The family's steps from the background toward the text (never past the background), nearest
    -- to muted first; on a tie, the one further from the background.
    local at = position(values.muted) or 1
    local bg = position(values.background) or 1
    local towardText = isLighter(values.foreground, values.background) and 1 or -1
    local candidates = {}
    for i = 1, #STEPS do
        if (i - bg) * towardText >= 0 then
            local distance = math.abs(i - at) * 2
            if (i - at) * towardText < 0 then
                distance = distance + 1
            end
            candidates[#candidates + 1] = { ref = family .. "-" .. STEPS[i], distance = distance }
        end
    end
    table.sort(candidates, function(a, b)
        return a.distance < b.distance
    end)
    local need = Theme.NON_TEXT_RATIO
    local chosen, bestSurface, bestEither
    for _, c in ipairs(candidates) do
        -- On against off in each state, as the switch shows them.
        c.thumb = trackThumb(values, family, c.ref)
        c.states = stateFills(c.ref, c.thumb, family)
        local p = min(
            ratio(c.ref, values.primary),
            ratio(c.states.hover, values["primary-hover"]),
            ratio(c.states.pressed, values["primary-pressed"])
        )
        local s = vsSurfaces(c.ref)
        if p >= need and s >= need then
            chosen = c
            break
        end
        if p >= need and (not bestSurface or s > bestSurface.score) then
            bestSurface = { c = c, score = s }
        end
        if not bestEither or min(p, s) > bestEither.score then
            bestEither = { c = c, score = min(p, s) }
        end
    end
    chosen = chosen or (bestSurface or bestEither).c
    values.track = chosen.ref
    values["track-foreground"] = chosen.thumb
    values["track-hover"] = chosen.states.hover
    values["track-pressed"] = chosen.states.pressed
end

-- The web look's roles (ADR-0057, docs/plan/web-look.md section 3), since contract 0.8. --------

-- The seven gradient tones and their white amounts (a, b, c): the resting glow, the hover glow
-- and the hover middle stop, as percent of white mixed into the tone's gradient color. That color
-- (`-face-tone`) is the role itself, except for warning: the web draws its gradient from the
-- warning family's step 40 in both modes (v2Colors.warning is `var(--amber-40)`), not from the
-- warning role (step 55 dark, 45 light). The fifth field is that step.
local TONES = {
    { "primary", 18, 48, 24 },
    { "secondary", 16, 46, 22 },
    { "tertiary", 18, 48, 24 },
    { "success", 18, 48, 24 },
    { "info", 18, 48, 24 },
    { "warning", 16, 46, 22, "40" },
    { "destructive", 16, 44, 20 },
}
local TONE_SUFFIXES = {
    "-edge",
    "-face",
    "-face-shade",
    "-face-glow",
    "-face-hover-glow",
    "-face-hover-mid",
    "-face-foreground",
    "-face-tone",
}
local TINTS = { "primary", "secondary", "tertiary" }
local TINT_SUFFIXES = { "-tint", "-tint-hover", "-tint-pressed", "-tint-border", "-tint-foreground" }
-- How much of the role each tint lays over the background, per mode.
local TINT_AMOUNT = {
    dark = { tint = 0.10, hover = 0.20, pressed = 0.25, border = 0.45 },
    light = { tint = 0.10, hover = 0.15, pressed = 0.20, border = 0.45 },
}
local GHOST_AMOUNT = { dark = { 0.15, 0.20 }, light = { 0.10, 0.15 } }
-- The web's --color-accent-muted (the toggle group's selected fill): the primary at 18% over the
-- page; hover and pressed go 6 and 12 points further.
local MUTED_ROLES = { "primary-muted", "primary-muted-hover", "primary-muted-pressed" }
local MUTED_AMOUNT = { 0.18, 0.24, 0.30 }
-- The switch well: step pairs of the primary slot's family and the weight on the first.
local SWITCH = {
    dark = {
        ["switch-well"] = { "30", "15", 0.58 },
        ["switch-well-border"] = { "40", "25", 0.55 },
        ["switch-well-on"] = { "40", "20", 0.60 },
        ["switch-well-on-border"] = { "45", "35", 0.60 },
    },
    light = {
        ["switch-well"] = { "35", "15", 0.52 },
        ["switch-well-border"] = { "45", "30", 0.48 },
        ["switch-well-on"] = { "45", "25", 0.55 },
        ["switch-well-on-border"] = { "50", "40", 0.55 },
    },
}
local SWITCH_WELLS = { "switch-well", "switch-well-border", "switch-well-on", "switch-well-on-border" }
local OTHER_ROLES = {
    "ghost-hover",
    "ghost-pressed",
    "field",
    "field-hover",
    "field-pressed",
    "field-disabled",
    "field-ring",
    "outline-border",
    "destructive-field-border",
    "destructive-ring",
    "popover-ring",
    "hover-wash",
    "press-wash",
    "ripple",
}
local THUMB_ROLES = {
    "switch-thumb-border",
    "switch-thumb-dark",
    "switch-thumb",
    "switch-thumb-light",
    -- The aluminium thumb's sheen and narrow bevel (lit rim, shaded rim).
    "switch-thumb-sheen",
    "switch-thumb-bevel-light",
    "switch-thumb-bevel-shade",
}
-- The icon switch (since contract 0.8): the vanishs-vault icon switch's colors. The secondary
-- tone's well, from the secondary slot's family, the same in both modes (step pairs and the weight
-- on the first, as SWITCH); the icon in the well, neutral-95 at WELL_ICON_ALPHA over the well it
-- sits on, for each tone (opaque, so the strokes' overlaps never show); the dome thumb
-- (neutral-90), its border (white 72% over the dome darkened 8%) and its icon (neutral-35).
local SWITCH_SECONDARY = {
    ["switch-well-secondary"] = { "45", "25", 0.55 },
    ["switch-well-secondary-border"] = { "50", "40", 0.55 },
    ["switch-well-secondary-on"] = { "40", "20", 0.60 },
    ["switch-well-secondary-on-border"] = { "45", "35", 0.60 },
}
local WELL_ICON_ALPHA = 0.58
local ICON_SWITCH_ROLES = {
    "switch-well-secondary",
    "switch-well-secondary-border",
    "switch-well-secondary-on",
    "switch-well-secondary-on-border",
    "switch-well-icon",
    "switch-well-icon-on",
    "switch-well-icon-secondary",
    "switch-well-icon-secondary-on",
    "switch-icon-thumb",
    "switch-icon-thumb-border",
    "switch-thumb-icon",
}
-- Where the label sits on the resting face: r = 0.806 on the face's ellipse, between its 58%
-- stop (F-35) and its 100% stop (F-25), (0.806 - 0.58) / 0.42 of the way to F-25.
local LABEL_BACKDROP = 0.538

--- The derived role names, in the order Theme.Derive builds them: every one is in both modes of
--- every theme. All are opaque { r, g, b, 1 } tables except `ripple`, a "white/NN" reference.
Theme.DERIVED = {}
for _, tone in ipairs(TONES) do
    for _, suffix in ipairs(TONE_SUFFIXES) do
        Theme.DERIVED[#Theme.DERIVED + 1] = tone[1] .. suffix
    end
end
for _, tint in ipairs(TINTS) do
    for _, suffix in ipairs(TINT_SUFFIXES) do
        Theme.DERIVED[#Theme.DERIVED + 1] = tint .. suffix
    end
end
append(Theme.DERIVED, MUTED_ROLES)
append(Theme.DERIVED, OTHER_ROLES)
append(Theme.DERIVED, SWITCH_WELLS)
append(Theme.DERIVED, THUMB_ROLES)
append(Theme.DERIVED, ICON_SWITCH_ROLES)

-- r, g, b of a palette reference or an { r, g, b } table.
local function rgb(ref)
    if type(ref) == "table" then
        return ref[1], ref[2], ref[3]
    end
    return Palette.Get(ref)
end

local function opaque(r, g, b)
    return { r, g, b, 1 }
end

local function contrast(a, b)
    local r1, g1, b1 = rgb(a)
    local r2, g2, b2 = rgb(b)
    return Color.Contrast(r1, g1, b1, r2, g2, b2)
end

-- color-mix(in oklch, A p%, B).
local function mixOKLCH(a, b, p)
    local r1, g1, b1 = rgb(a)
    local r2, g2, b2 = rgb(b)
    return opaque(Color.MixOKLCH(r1, g1, b1, r2, g2, b2, p))
end

-- A in sRGB, p of it over B: color-mix(..., A p%, transparent) drawn on B.
local function mixSRGB(a, b, p)
    local r1, g1, b1 = rgb(a)
    local r2, g2, b2 = rgb(b)
    return opaque(Color.MixSRGB(r1, g1, b1, r2, g2, b2, p))
end

-- A tint's text: the role's own color, moved like rule 1 until it reads at 4.5:1 on `fill` (a
-- table). Returns a palette reference.
local function tintText(start, fill, family)
    local before = contrast(start, fill)
    if before >= Theme.TEXT_RATIO then
        return start
    end
    local lighter = Color.Luminance(rgb(start)) > Color.Luminance(rgb(fill))
    local list = append(further(family, start, lighter), otherSide(family, lighter))
    return (pick(list, function(ref)
        return contrast(ref, fill)
    end, Theme.TEXT_RATIO, start, before))
end

local function asTable(ref)
    return opaque(rgb(ref))
end

--- Adds the web look's roles (Theme.DERIVED) to one mode's `values`, after the contrast rules,
--- the state fills and the track. `slots` maps slots to families; `mode` is "dark" or "light".
function Theme.Derive(values, slots, mode)
    local light = mode == "light"
    local bg = values.background
    local function over(x, p)
        return mixSRGB(x, bg, p)
    end

    -- Gradient tones (section 3.2).
    for _, tone in ipairs(TONES) do
        local T, a, b, c = tone[1], tone[2], tone[3], tone[4]
        local family = slots[T]
        local R = tone[5] and asTable(family .. "-" .. tone[5]) or asTable(values[T])
        values[T .. "-face-tone"] = R
        local face, shade = family .. "-25", family .. "-35"
        values[T .. "-edge"] = asTable(family .. "-50")
        values[T .. "-face"] = asTable(face)
        values[T .. "-face-shade"] = asTable(shade)
        values[T .. "-face-glow"] = mixOKLCH(R, "white", 1 - a / 100)
        values[T .. "-face-hover-glow"] = mixOKLCH(R, "white", 1 - b / 100)
        values[T .. "-face-hover-mid"] = mixOKLCH(R, "white", 1 - c / 100)
        local backdrop = mixSRGB(face, shade, LABEL_BACKDROP)
        if contrast("white", backdrop) >= Theme.TEXT_RATIO then
            values[T .. "-face-foreground"] = opaque(1, 1, 1)
        else
            values[T .. "-face-foreground"] = opaque(0, 0, 0)
        end
    end

    -- Tints (section 3.3).
    local amount = TINT_AMOUNT[mode]
    for _, T in ipairs(TINTS) do
        local R = values[T]
        values[T .. "-tint"] = over(R, amount.tint)
        values[T .. "-tint-hover"] = over(R, amount.hover)
        values[T .. "-tint-pressed"] = over(R, amount.pressed)
        values[T .. "-tint-border"] = over(R, amount.border)
        values[T .. "-tint-foreground"] = asTable(tintText(R, values[T .. "-tint-pressed"], slots[T]))
    end

    -- The primary's muted fill (the web's accent-muted, for segmented tabs).
    for i, role in ipairs(MUTED_ROLES) do
        values[role] = over(values.primary, MUTED_AMOUNT[i])
    end

    -- Ghost, fields, rings and washes.
    local ghost = GHOST_AMOUNT[mode]
    values["ghost-hover"] = over(values.primary, ghost[1])
    values["ghost-pressed"] = over(values.primary, ghost[2])
    local input, ring, destructive = values.input, values.ring, values.destructive
    if light then
        values.field = asTable(bg)
        values["field-hover"] = asTable(values.muted)
        -- One step darker than hover (muted's own pressed fill moves away from the text, which
        -- in light mode is lighter than the rest fill).
        local family = type(values.muted) == "string" and string.match(values.muted, "^(.-)%-%d%d$")
        local darker = family and further(family, values.muted, false)[1]
        if darker and contrast(values.foreground, darker) >= Theme.TEXT_RATIO then
            values["field-pressed"] = asTable(darker)
        else
            values["field-pressed"] = mixSRGB(values.foreground, values.muted, 0.06)
        end
        values["field-disabled"] = over(input, 0.50)
        values["outline-border"] = asTable(values.border)
        values["destructive-field-border"] = asTable(destructive)
        values["destructive-ring"] = over(destructive, 0.20)
        values.ripple = "white/50"
    else
        values.field = over(input, 0.30)
        values["field-hover"] = over(input, 0.50)
        -- 60% of the input over the page, stepped back toward hover until $foreground reads at
        -- 4.5:1 on it (a light input family, such as gold or turquoise, would not).
        local p = 0.60
        values["field-pressed"] = over(input, p)
        while p > 0.30 and contrast(values.foreground, values["field-pressed"]) < Theme.TEXT_RATIO do
            p = p - 0.02
            values["field-pressed"] = over(input, p)
        end
        values["field-disabled"] = over(input, 0.80)
        values["outline-border"] = asTable(input)
        values["destructive-field-border"] = over(destructive, 0.50)
        values["destructive-ring"] = over(destructive, 0.40)
        values.ripple = "white/36"
    end
    values["field-ring"] = over(ring, 0.50)
    values["popover-ring"] = mixSRGB(values.foreground, values.popover, 0.10)
    values["hover-wash"] = over(values.foreground, 0.05)
    values["press-wash"] = over(values.foreground, 0.10)

    -- The switch (section 3.4): the well from the primary slot's family, the thumb from V2's
    -- neutral family whatever the surface slot holds (the web hard-codes it).
    local F = slots.primary
    for _, role in ipairs(SWITCH_WELLS) do
        local def = SWITCH[mode][role]
        values[role] = mixOKLCH(F .. "-" .. def[1], F .. "-" .. def[2], def[3])
    end
    -- The aluminium thumb, lit from the top left, every role a step of V2's neutral family. The
    -- face is a mid-light gray (base 65, rings 80 in dark mode), not the web's near-white thumb,
    -- so the lit rim (90) reads as a light tone of the same metal and not as a white edge (the
    -- owner: a white rim is "too washed out and not part of the object"). The sheen (85) stays
    -- below the rim, so the rim shows where the sheen's wedge meets it. The frame (55) is darker
    -- than the rings, so the lit rim inside it shows; the shaded rim (45) is a darker tone of the
    -- metal, never black. Light mode is a step lighter (base 70, frame 60, shaded rim 50), as a
    -- light page shades more softly.
    values["switch-thumb-border"] = asTable(light and "neutral-60" or "neutral-55")
    values["switch-thumb-dark"] = asTable(light and "neutral-70" or "neutral-65")
    values["switch-thumb"] = asTable("neutral-80")
    values["switch-thumb-light"] = asTable(light and "neutral-90" or "neutral-85")
    values["switch-thumb-sheen"] = asTable("neutral-85")
    values["switch-thumb-bevel-light"] = asTable("neutral-90")
    values["switch-thumb-bevel-shade"] = asTable(light and "neutral-50" or "neutral-45")

    -- The icon switch (since contract 0.8).
    local S = slots.secondary
    for _, role in ipairs(ICON_SWITCH_ROLES) do
        local def = SWITCH_SECONDARY[role]
        if def then
            values[role] = mixOKLCH(S .. "-" .. def[1], S .. "-" .. def[2], def[3])
        end
    end
    values["switch-well-icon"] = mixSRGB("neutral-95", values["switch-well"], WELL_ICON_ALPHA)
    values["switch-well-icon-on"] = mixSRGB("neutral-95", values["switch-well-on"], WELL_ICON_ALPHA)
    values["switch-well-icon-secondary"] = mixSRGB("neutral-95", values["switch-well-secondary"], WELL_ICON_ALPHA)
    values["switch-well-icon-secondary-on"] = mixSRGB("neutral-95", values["switch-well-secondary-on"], WELL_ICON_ALPHA)
    values["switch-icon-thumb"] = asTable("neutral-90")
    values["switch-icon-thumb-border"] = mixOKLCH("white", mixOKLCH("neutral-90", "black", 0.92), 0.72)
    values["switch-thumb-icon"] = asTable("neutral-35")
    return values
end

-- One mode: V2's role map with the chosen families, then the three rules.
local function buildMode(mode, slots, adjustments)
    local map = V2.themes[mode]
    local values = {}
    for _, role in ipairs(V2.roles) do
        local entry = map[role]
        if not entry.role then
            values[role] = startValue(entry, slots)
        end
    end

    local function adjust(rule, role, against, from, to, before, after, passed)
        values[role] = to
        adjustments[#adjustments + 1] = {
            mode = mode,
            rule = rule,
            role = role,
            against = against,
            from = from,
            to = to,
            before = before,
            after = after,
            passed = passed,
        }
    end

    -- Rule 1: every role and its foreground.
    for _, role in ipairs(V2.roles) do
        local fgRole = role .. "-foreground"
        local entry, fgEntry = map[role], map[fgRole]
        if fgEntry and not entry.role and not fgEntry.role then
            local fill, fg = values[role], values[fgRole]
            local before = ratio(fill, fg)
            if before < Theme.TEXT_RATIO then
                local family = familyOf(fgEntry, slots)
                local lighter = isLighter(fg, fill)
                local candidates = append(further(family, fg, lighter), otherSide(family, lighter))
                local to, after, passed = pick(candidates, function(ref)
                    return ratio(fill, ref)
                end, Theme.TEXT_RATIO, fg, before)
                adjust(1, fgRole, role, fg, to, before, after, passed)
            end
        end
    end

    -- Rule 2: text on the page's surfaces.
    local function onSurfaces(ref)
        local s = ratio(values[SURFACES[1]], ref)
        for i = 2, #SURFACES do
            s = min(s, ratio(values[SURFACES[i]], ref))
        end
        return s
    end
    for _, fgRole in ipairs({ "foreground", "muted-foreground" }) do
        local fg = values[fgRole]
        local before = onSurfaces(fg)
        if before < Theme.TEXT_RATIO then
            local family = familyOf(map[fgRole], slots)
            local lighter = isLighter(fg, values.background)
            local candidates = append(further(family, fg, lighter), otherSide(family, lighter))
            local to, after, passed = pick(candidates, onSurfaces, Theme.TEXT_RATIO, fg, before)
            adjust(2, fgRole, "background, card, popover", fg, to, before, after, passed)
        end
    end

    -- Rule 3: the focus ring on the background.
    local ring, background = values.ring, values.background
    local before = ratio(background, ring)
    if before < Theme.RING_RATIO then
        local family = familyOf(map.ring, slots)
        local lighter = isLighter(ring, background)
        local candidates = append(further(family, ring, lighter), otherSide(family, lighter))
        local to, after, passed = pick(candidates, function(ref)
            return ratio(background, ref)
        end, Theme.RING_RATIO, ring, before)
        adjust(3, "ring", "background", ring, to, before, after, passed)
    end

    -- Roles that mirror another role (error mirrors destructive) take its final color.
    for _, role in ipairs(V2.roles) do
        local target = mirrorOf(map, role)
        if target then
            values[role] = values[target]
        end
    end

    -- Hover and pressed fills: further from the role's foreground than the fill itself.
    for _, role in ipairs(Theme.STATE_FILLS) do
        if role ~= "track" then
            local family = familyOf(map[mirrorOf(map, role) or role], slots)
            local fills = stateFills(values[role], values[role .. "-foreground"], family)
            values[role .. "-hover"] = fills.hover
            values[role .. "-pressed"] = fills.pressed
        end
    end
    -- The track needs primary's hover and pressed fills, so it comes last.
    pickTrack(values, slots.surface)
    Theme.Derive(values, slots, mode)
    return values
end

--- Builds a theme. `slots` maps every slot to a family name. Callers check the names first.
function Theme.Build(slots)
    local adjustments = {}
    local result = { slots = {}, adjustments = adjustments }
    for _, slot in ipairs(Theme.SLOTS) do
        result.slots[slot] = slots[slot]
    end
    for _, mode in ipairs(Theme.MODES) do
        result[mode] = buildMode(mode, result.slots, adjustments)
    end
    return result
end

--- VCL.Theme(options): `options` maps slots to family names ({ primary = "amber" }); missing slots
--- use V2's families. Returns { dark = { role = ref }, light = { role = ref }, slots = { ... },
--- adjustments = { ... } }. Each mode holds every V2 role plus the hover and pressed fills, the
--- track role (ADR-0043) and, since contract 0.8, the web look's roles (Theme.DERIVED, ADR-0057).
--- Errors on an unknown slot or family. The result is a snapshot of the palette as it is now: a
--- style that should follow a custom family's changes passes the options to VCL.RegisterStyle's
--- `theme` field instead.
function VCL.Theme(options)
    if options ~= nil and type(options) ~= "table" then
        error("VCL.Theme: options must be a table of slot = family", 2)
    end
    local slots = {}
    for _, slot in ipairs(Theme.SLOTS) do
        slots[slot] = V2.slots[slot]
    end
    for key, family in pairs(options or {}) do
        if V2.slots[key] == nil then
            error('VCL.Theme: unknown slot "' .. tostring(key) .. '"', 2)
        end
        if type(family) ~= "string" or not Palette.Has(family) then
            error('VCL.Theme: no color family named "' .. tostring(family) .. '"', 2)
        end
        slots[key] = family
    end
    return Theme.Build(slots)
end

--- The slot names, in the order the docs list them. A new table each call.
function VCL.ThemeSlots()
    local out = {}
    for i, slot in ipairs(Theme.SLOTS) do
        out[i] = slot
    end
    return out
end

ns.Theme = Theme
