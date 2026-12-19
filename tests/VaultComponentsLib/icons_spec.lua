-- Core/Icons.lua (since contract 0.7): icons drawn as line strokes. End points, joint extension,
-- thickness, color, opacity, unknown names, line reuse and VCL.IconNames.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local ns = session.ns.VaultComponentsLib
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    return session, VCL, ns, ns.Style.Tokens("Base")
end

-- The strokes as section 5.3 of the build spec documents them (24-unit grid, y down).
local STROKES = {
    ["x"] = { { 6, 6, 18, 18 }, { 18, 6, 6, 18 } },
    ["plus"] = { { 12, 5, 12, 19 }, { 5, 12, 19, 12 } },
    ["minus"] = { { 5, 12, 19, 12 } },
    ["check"] = { { 5, 12.5, 9.5, 17, 19, 7 } },
    ["chevron-up"] = { { 6, 15, 12, 9, 18, 15 } },
    ["chevron-down"] = { { 6, 9, 12, 15, 18, 9 } },
    ["chevron-left"] = { { 15, 6, 9, 12, 15, 18 } },
    ["chevron-right"] = { { 9, 6, 15, 12, 9, 18 } },
}

-- "command" (the ⌘ key, since contract 0.8): one closed stroke, the centre square's sides run on
-- into four loops of radius 3, each a 270-degree arc in 45-degree steps (d = 3 / sqrt 2).
local D = 3 * math.sqrt(0.5)
STROKES["command"] = {
    {
        6,
        9, -- start, on the top-left loop; the top side runs right
        18,
        9,
        18 + D,
        6 + D,
        21,
        6,
        18 + D,
        6 - D,
        18,
        3,
        18 - D,
        6 - D,
        15,
        6, -- top-right loop
        15,
        18,
        18 - D,
        18 + D,
        18,
        21,
        18 + D,
        18 + D,
        21,
        18,
        18 + D,
        18 - D,
        18,
        15, -- bottom right
        6,
        15,
        6 - D,
        18 - D,
        3,
        18,
        6 - D,
        18 + D,
        6,
        21,
        6 + D,
        18 + D,
        9,
        18, -- bottom left
        9,
        6,
        6 + D,
        6 - D,
        6,
        3,
        6 - D,
        6 - D,
        3,
        6,
        6 - D,
        6 + D,
        6,
        9, -- top left, back to the start
    },
}

-- The expected segments at `size` with `thickness`: { x1, y1, x2, y2 } as TOPLEFT offsets.
local function expectedSegments(name, size, thickness)
    local k, half = size / 24, thickness / 2
    local out = {}
    for _, stroke in ipairs(STROKES[name]) do
        local n = #stroke / 2
        for i = 1, n - 1 do
            local ax, ay = stroke[2 * i - 1] * k, stroke[2 * i] * k
            local bx, by = stroke[2 * i + 1] * k, stroke[2 * i + 2] * k
            local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
            local dx, dy = (bx - ax) / len, (by - ay) / len
            if i > 1 then
                ax, ay = ax - dx * half, ay - dy * half
            end
            if i < n - 1 then
                bx, by = bx + dx * half, by + dy * half
            end
            out[#out + 1] = { ax, -ay, bx, -by }
        end
    end
    return out
end

local function near(a, b)
    return math.abs(a - b) < 1e-9
end

describe("the command icon (since contract 0.8)", function()
    it("is listed and draws 28 lines, every one shown, at its documented points", function()
        local session, VCL, ns, tokens = boot()
        local listed = {}
        for _, name in ipairs(VCL.IconNames()) do
            listed[name] = true
        end
        assert.is_true(listed["command"])
        local holder = ns.Icons.Create(session.env.UIParent)
        assert.is_true(ns.Icons.Apply(holder, "command", { size = "lg" }, tokens))
        local size = tokens.iconSize.lg
        local want = expectedSegments("command", size, size / 12)
        assert.are.equal(28, #want)
        local shown = 0
        for i, line in ipairs(holder.vcl.lines) do
            if line:IsShown() then
                shown = shown + 1
                local _, _, x1, y1 = line:GetStartPoint()
                local _, _, x2, y2 = line:GetEndPoint()
                for j, got in ipairs({ x1, y1, x2, y2 }) do
                    assert.is_true(near(want[i][j], got), "line " .. i .. " value " .. j)
                end
            end
        end
        assert.are.equal(28, shown)
    end)
end)

local function shownLines(holder)
    local out = {}
    for _, line in ipairs(holder.vcl.lines) do
        if line:IsShown() then
            out[#out + 1] = line
        end
    end
    return out
end

describe("Icons", function()
    it("Create makes a holder with the mouse off and no lines", function()
        local session, _, ns = boot()
        local parent = session.env.UIParent
        local holder = ns.Icons.Create(parent)
        assert.are.equal(parent, holder:GetParent())
        assert.is_false(holder:IsMouseEnabled())
        assert.are.equal(0, #holder.vcl.lines)
    end)

    it("draws each icon's documented segments at size 16, joints extended", function()
        local session, _, ns, tokens = boot()
        for name in pairs(STROKES) do
            local holder = ns.Icons.Create(session.env.UIParent)
            assert.is_true(ns.Icons.Apply(holder, name, {}, tokens), name)
            assert.are.same({ 16, 16 }, { holder:GetWidth(), holder:GetHeight() }, name)
            local want = expectedSegments(name, 16, 16 / 12)
            local lines = shownLines(holder)
            assert.are.equal(#want, #lines, name)
            for i, seg in ipairs(want) do
                local line = lines[i]
                local sp, srel, sx, sy = line:GetStartPoint()
                local ep, erel, ex, ey = line:GetEndPoint()
                assert.are.same({ "TOPLEFT", holder, "TOPLEFT", holder }, { sp, srel, ep, erel }, name)
                assert.is_true(near(seg[1], sx) and near(seg[2], sy), name .. " start " .. i)
                assert.is_true(near(seg[3], ex) and near(seg[4], ey), name .. " end " .. i)
                assert.are.equal("ARTWORK", line._layer)
            end
        end
    end)

    it("extends a chevron's two lines past their shared joint by half the thickness", function()
        local session, _, ns, tokens = boot()
        local holder = ns.Icons.Create(session.env.UIParent)
        ns.Icons.Apply(holder, "chevron-down", { size = 24 }, tokens)
        local lines = shownLines(holder)
        -- k = 1, thickness 2: the joint (12, 15) moves 1 unit along each line's own direction.
        local d = 1 / math.sqrt(2)
        local _, _, ex, ey = lines[1]:GetEndPoint()
        local _, _, sx, sy = lines[2]:GetStartPoint()
        assert.is_true(near(12 + d, ex) and near(-(15 + d), ey))
        assert.is_true(near(12 - d, sx) and near(-(15 + d), sy))
        -- The outer ends are not extended.
        local _, _, x0, y0 = lines[1]:GetStartPoint()
        assert.are.same({ 6, -9 }, { x0, y0 })
    end)

    it("sets the thickness from the size at every iconSize, never under one pixel", function()
        local session, _, ns, tokens = boot()
        local holder = ns.Icons.Create(session.env.UIParent)
        for name, size in pairs({ xs = 12, sm = 14, md = 16, lg = 20, xl = 24 }) do
            ns.Icons.Apply(holder, "plus", { size = name }, tokens)
            assert.are.equal(size, holder:GetWidth(), name)
            for _, line in ipairs(shownLines(holder)) do
                assert.are.equal(size / 12, line:GetThickness(), name)
            end
        end
        -- One physical pixel is 2 UI units here: a 12-unit icon's 1-unit stroke grows to 2.
        session.env.PixelUtil.ConvertPixelsToUIForRegion = function(px)
            return px * 2
        end
        ns.Icons.Apply(holder, "minus", { size = "xs" }, tokens)
        assert.are.equal(2, shownLines(holder)[1]:GetThickness())
        ns.Icons.Apply(holder, "minus", { size = 30 }, tokens)
        assert.are.equal(30, holder:GetWidth())
        assert.are.equal(2.5, shownLines(holder)[1]:GetThickness())
    end)

    it("colors from the part, then the inherited color, then $foreground", function()
        local session, VCL, ns, tokens = boot()
        local holder = ns.Icons.Create(session.env.UIParent)
        local function color()
            return shownLines(holder)[1]._color
        end
        ns.Icons.Apply(holder, "x", { color = "#ff0000" }, tokens, "$destructive")
        assert.are.same({ 1, 0, 0, 1 }, color())
        ns.Icons.Apply(holder, "x", {}, tokens, "$destructive")
        assert.are.same({ VCL.Color.Resolve("$destructive", tokens) }, color())
        ns.Icons.Apply(holder, "x", {}, tokens)
        assert.are.same({ VCL.Color.Resolve("$foreground", tokens) }, color())
        for _, line in ipairs(shownLines(holder)) do
            assert.are.same(color(), line._color)
        end
    end)

    it("sets the holder's alpha from the part's opacity, and back to 1", function()
        local session, _, ns, tokens = boot()
        local holder = ns.Icons.Create(session.env.UIParent)
        ns.Icons.Apply(holder, "check", { opacity = "disabled" }, tokens)
        assert.are.equal(tokens.opacity.disabled, holder:GetAlpha())
        ns.Icons.Apply(holder, "check", { opacity = 0.25 }, tokens)
        assert.are.equal(0.25, holder:GetAlpha())
        ns.Icons.Apply(holder, "check", {}, tokens)
        assert.are.equal(1, holder:GetAlpha())
    end)

    it("returns false and hides the holder for an unknown name", function()
        local session, _, ns, tokens = boot()
        local holder = ns.Icons.Create(session.env.UIParent)
        assert.is_true(ns.Icons.Apply(holder, "x", {}, tokens))
        assert.is_true(holder:IsShown())
        assert.is_false(ns.Icons.Apply(holder, "star", {}, tokens))
        assert.is_false(holder:IsShown())
        assert.is_false(ns.Icons.Apply(holder, nil, {}, tokens))
        assert.is_true(ns.Icons.Apply(holder, "minus", {}, tokens))
        assert.is_true(holder:IsShown())
    end)

    it("reuses the lines for another icon and hides the extras", function()
        local session, _, ns, tokens = boot()
        local holder = ns.Icons.Create(session.env.UIParent)
        ns.Icons.Apply(holder, "check", {}, tokens)
        local first = { holder.vcl.lines[1], holder.vcl.lines[2] }
        assert.are.equal(2, #holder.vcl.lines)
        ns.Icons.Apply(holder, "minus", {}, tokens)
        assert.are.equal(2, #holder.vcl.lines)
        assert.are.equal(first[1], holder.vcl.lines[1])
        assert.is_true(holder.vcl.lines[1]:IsShown())
        assert.is_false(holder.vcl.lines[2]:IsShown())
        ns.Icons.Apply(holder, "x", {}, tokens)
        assert.are.equal(2, #holder.vcl.lines)
        assert.are.equal(first[2], holder.vcl.lines[2])
        assert.is_true(holder.vcl.lines[2]:IsShown())
    end)

    it("VCL.IconNames is a sorted copy, a new table each call", function()
        local _, VCL, ns = boot()
        local want = {}
        for name in pairs(STROKES) do
            want[#want + 1] = name
        end
        table.sort(want)
        local names = VCL.IconNames()
        assert.are.same(want, names)
        assert.are.same(want, ns.Icons.Names())
        assert.are_not.equal(names, VCL.IconNames())
        names[1] = "changed"
        assert.are.same(want, VCL.IconNames())
    end)
end)
