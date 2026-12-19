-- Icons drawn as line strokes (since contract 0.7). No texture files: each icon is a few line
-- regions (Frame:CreateLine), so it costs nothing from the texture budget, shows after /reload, and
-- follows the theme like text.
--
--   ns.Icons.Create(parent)                             a holder frame, mouse off, no lines yet
--   ns.Icons.Apply(holder, name, part, tokens, inherited) draws `name`; false for an unknown name
--   ns.Icons.Names()                                    the names, sorted
--   VCL.IconNames()                                     a sorted copy, a new table each call
--
-- The strokes are on a 24-unit design grid, y downward. A stroke is a list of points; each pair of
-- neighbours is one line. Where two lines of a stroke meet, each is extended past the joint by half
-- the thickness along its own direction, so the outer corner has no notch.
--
-- The holder is our own frame; its state lives in its vcl table (never on Blizzard frames).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local max, sqrt = math.max, math.sqrt

local Icons = {}

local GRID = 24

Icons.STROKES = {
    ["x"] = { { 6, 6, 18, 18 }, { 18, 6, 6, 18 } },
    ["plus"] = { { 12, 5, 12, 19 }, { 5, 12, 19, 12 } },
    ["minus"] = { { 5, 12, 19, 12 } },
    ["check"] = { { 5, 12.5, 9.5, 17, 19, 7 } },
    ["chevron-up"] = { { 6, 15, 12, 9, 18, 15 } },
    ["chevron-down"] = { { 6, 9, 12, 15, 18, 9 } },
    ["chevron-left"] = { { 15, 6, 9, 12, 15, 18 } },
    ["chevron-right"] = { { 9, 6, 15, 12, 9, 18 } },
}

-- "command" (the macOS ⌘ key, since contract 0.8): one closed stroke. The four sides of a centre
-- square (9..15) run on to 6 and 18, and each corner ends in a loop of radius 3 around (6, 6),
-- (18, 6), (18, 18) or (6, 18), drawn as a 270-degree arc in 45-degree steps on the outer side.
local function commandStroke()
    local points = {}
    local function add(x, y)
        points[#points + 1] = x
        points[#points + 1] = y
    end
    -- Each arc: its centre, and its start and end angles in degrees (y down, 0 = +x).
    local arcs = {
        { 18, 6, 90, -180 }, -- top right, from (18, 9) to (15, 6)
        { 18, 18, 180, -90 }, -- bottom right, from (15, 18) to (18, 15)
        { 6, 18, -90, -360 }, -- bottom left, from (6, 15) to (9, 18)
        { 6, 6, 0, -270 }, -- top left, from (9, 6) to (6, 9)
    }
    add(6, 9)
    for _, arc in ipairs(arcs) do
        local cx, cy, from, to = arc[1], arc[2], arc[3], arc[4]
        local step = to < from and -45 or 45
        for angle = from, to, step do
            local rad = math.rad(angle)
            add(cx + 3 * math.cos(rad), cy + 3 * math.sin(rad))
        end
    end
    return points
end

Icons.STROKES["command"] = { commandStroke() }

local names = {}
for name in pairs(Icons.STROKES) do
    names[#names + 1] = name
end
table.sort(names)

--- The icon names, sorted (the module's own table: do not change it).
function Icons.Names()
    return names
end

--- The icon names, sorted, in a new table each call.
function VCL.IconNames()
    local out = {}
    for i, name in ipairs(names) do
        out[i] = name
    end
    return out
end

--- A holder frame for an icon on `parent`, with the mouse off and no lines yet. The caller
--- anchors it; Apply sizes it.
function Icons.Create(parent)
    local holder = CreateFrame("Frame", nil, parent)
    holder:EnableMouse(false)
    holder.vcl = { lines = {} }
    return holder
end

local function opacityOf(value, tokens)
    if type(value) == "string" then
        return tokens.opacity and tokens.opacity[value]
    end
    return value
end

local function lineAt(holder, index)
    local lines = holder.vcl.lines
    local line = lines[index]
    if not line then
        line = holder:CreateLine(nil, "ARTWORK")
        lines[index] = line
    end
    return line
end

--- Draws icon `name` on a holder from Icons.Create. `part` gives size (an iconSize token or UI
--- units; default "md"), color and opacity; `inherited` is the parent part's fg color. Returns
--- false and hides the holder for an unknown name, true otherwise.
function Icons.Apply(holder, name, part, tokens, inherited)
    local state = holder.vcl
    local strokes = Icons.STROKES[name]
    if not strokes then
        holder:Hide()
        return false
    end
    part = part or {}
    tokens = tokens or {}
    local size = ns.Style.Scale(tokens, "iconSize", part.size or "md") or (tokens.iconSize and tokens.iconSize.md) or 16
    holder:SetSize(size, size)
    local k = size / GRID
    local onePixel = 1
    if PixelUtil and PixelUtil.ConvertPixelsToUIForRegion then
        onePixel = PixelUtil.ConvertPixelsToUIForRegion(1, holder)
    end
    local thickness = max(size / 12, onePixel)
    local half = thickness / 2

    local r, g, b, a = ns.Color.Resolve(part.color or inherited or "$foreground", tokens)
    if not r then
        r, g, b, a = ns.Color.Resolve("$foreground", tokens)
    end

    local used = 0
    for _, stroke in ipairs(strokes) do
        local points = #stroke / 2
        for i = 1, points - 1 do
            local x1, y1 = stroke[2 * i - 1] * k, stroke[2 * i] * k
            local x2, y2 = stroke[2 * i + 1] * k, stroke[2 * i + 2] * k
            local dx, dy = x2 - x1, y2 - y1
            local length = sqrt(dx * dx + dy * dy)
            if length > 0 then
                dx, dy = dx / length, dy / length
            end
            -- Extend past a joint (a point shared with the stroke's previous or next segment).
            if i > 1 then
                x1, y1 = x1 - dx * half, y1 - dy * half
            end
            if i < points - 1 then
                x2, y2 = x2 + dx * half, y2 + dy * half
            end
            used = used + 1
            local line = lineAt(holder, used)
            line:SetStartPoint("TOPLEFT", holder, x1, -y1)
            line:SetEndPoint("TOPLEFT", holder, x2, -y2)
            line:SetThickness(thickness)
            if r then
                line:SetColorTexture(r, g, b, a)
            end
            line:Show()
        end
    end
    for i = used + 1, #state.lines do
        state.lines[i]:Hide()
    end
    state.name = name
    holder:SetAlpha(opacityOf(part.opacity, tokens) or 1)
    holder:Show()
    return true
end

ns.Icons = Icons
