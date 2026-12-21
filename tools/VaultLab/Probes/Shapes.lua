-- The shape probes SH1 to SH10 (research 25, "Probes"; frames-and-windows.md sections 3 and 12,
-- phase F1). Each probe draws only on ctx.stage, with pooled objects from ctx, so the next run and
-- /vlab reset undo it. Nothing here touches a Blizzard frame, reads a secret value or needs combat.
-- A missing API is a finding: the probe records it with ctx:Result("missing", ...) or a logged
-- ctx:Try failure, never a Lua error.
--
-- Masks come from tools/VaultLab/Media/Masks (scripts/lab-masks.ts). A corner mask is a quarter
-- disc or a chamfer with its curve at the named corner and solid inner edges, so with CLAMP wrap
-- everything outside its own rectangle stays visible. SH4 also reads VaultComponentsLib's round-8.
-- Vertex indices for SetVertexOffset: 1 upper left, 2 lower left, 3 upper right, 4 lower right.
local _, ns = ...
local Lab = ns.Lab

local MASKS = "Interface\\AddOns\\VaultLab\\Media\\Masks\\"
local VCL_ROUND_8 = "Interface\\AddOns\\VaultComponentsLib\\Media\\Textures\\round-8"
local SVG = "Interface\\AddOns\\VaultLab\\Media\\probe.svg"
local NO_SVG = "Interface\\AddOns\\VaultLab\\Media\\no-such-file.svg"
local ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local HALF_PI, PI = math.pi / 2, math.pi

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

--- A plain number, or nil for a secret or anything else.
local function number(value)
    if isSecret(value) or type(value) ~= "number" then
        return nil
    end
    return value
end

--- A value that is safe to log: a stand-in for a secret.
local function plainOr(value)
    if isSecret(value) then
        return "a secret value"
    end
    return value
end

local function close(value, want)
    local n = number(value)
    return n ~= nil and math.abs(n - want) < 0.01
end

local function lookup(object, name)
    return object[name]
end

--- True when object has the method. Indexing is guarded: the test stubs raise on a missing method.
local function has(object, name)
    local ok, fn = pcall(lookup, object, name)
    return ok and type(fn) == "function"
end

local function invoke(object, name, ...)
    return object[name](object, ...)
end

--- object:name(...) under pcall, with no log. For cleanups and restores.
local function quiet(object, name, ...)
    return pcall(invoke, object, name, ...)
end

--- object:name(...) under ctx:Try: a failure is logged. A missing method logs "missing" and
--- returns false.
local function call(ctx, label, object, name, ...)
    if not has(object, name) then
        ctx:Log("missing: %s, so %s was skipped", name, label)
        return false
    end
    return ctx:Try(label, invoke, object, name, ...)
end

local function pack(...)
    return { n = select("#", ...), ... }
end

local function collect(object, name, ...)
    return pack(invoke(object, name, ...))
end

--- Every return of object:name(...) as a list, or nil when it is missing, fails or is secret.
local function readAll(ctx, label, object, name, ...)
    if not has(object, name) then
        ctx:Log("missing: %s, so %s was not read", name, label)
        return nil
    end
    local ok, out = ctx:Try(label, collect, object, name, ...)
    if not ok then
        return nil
    end
    for i = 1, out.n do
        if isSecret(out[i]) then
            ctx:Log("%s returned a secret value, so it is not judged", label)
            return nil
        end
    end
    return out
end

--- The value of object:name(), or nil when it is missing, fails or is secret.
local function readOne(ctx, label, object, name, ...)
    local out = readAll(ctx, label, object, name, ...)
    return out and out[1]
end

local function maskCount(ctx, texture)
    return number(readOne(ctx, "GetNumMaskTextures", texture, "GetNumMaskTextures"))
end

local function place(ctx, region, x, y, w, h)
    region:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", x, -y)
    if w then
        region:SetSize(w, h)
    end
end

local function label(ctx, x, y, text, size)
    local fs = ctx:Text(ctx.stage, size or 10)
    fs:SetPoint("TOPLEFT", ctx.stage, "TOPLEFT", x, -y)
    fs:SetText(text)
    return fs
end

local function solid(ctx, x, y, w, h, r, g, b, a, layer, subLevel)
    local texture = ctx:Texture(ctx.stage, layer or "ARTWORK", subLevel)
    place(ctx, texture, x, y, w, h)
    texture:SetColorTexture(r, g, b, a or 1)
    return texture
end

--- Grey stripes behind (x, y, w, h), so holes, seams and translucency show.
local function stripes(ctx, x, y, w, h, step)
    step = step or 8
    solid(ctx, x, y, w, h, 0.1, 0.1, 0.12, 1, "BORDER", 0)
    for sx = 0, w - step, step * 2 do
        solid(ctx, x + sx, y, step, h, 0.34, 0.34, 0.38, 1, "BORDER", 1)
    end
end

local POINTS = { tl = "TOPLEFT", tr = "TOPRIGHT", bl = "BOTTOMLEFT", br = "BOTTOMRIGHT" }

--- A lab mask file name: the plain name is the top-left orientation.
local function oriented(base, corner)
    if corner == "tl" then
        return base
    end
    return base .. "-" .. corner
end

--- A lab mask of w x h anchored in one corner of target and added to it. wrap = false keeps the
--- default wrap mode; otherwise both axes take wrap (default "CLAMP"). turn is SetRotation radians.
--- Returns the mask and whether every call worked.
local function cornerMask(ctx, target, corner, file, w, h, wrap, turn)
    local mask = ctx:Mask(ctx.stage)
    mask:SetPoint(POINTS[corner], target, POINTS[corner], 0, 0)
    mask:SetSize(w, h or w)
    local ok, success
    if wrap == false then
        ok, success = call(ctx, "SetTexture " .. file, mask, "SetTexture", MASKS .. file)
    else
        ok, success =
            call(ctx, "SetTexture " .. file, mask, "SetTexture", MASKS .. file, wrap or "CLAMP", wrap or "CLAMP")
    end
    local good = ok and success ~= false
    if turn and not call(ctx, "SetRotation", mask, "SetRotation", turn) then
        good = false
    end
    if not call(ctx, "AddMaskTexture", target, "AddMaskTexture", mask) then
        good = false
    end
    return mask, good
end

--- Moves the corners of a texture laid on a w x h box to ul, ll, ur and lr, each { x, y } in the
--- box with y down. SetVertexOffset takes UI units with y up. True when every call worked.
local function shapeQuad(ctx, texture, w, h, q)
    local defaults = { { 0, 0 }, { 0, h }, { w, 0 }, { w, h } }
    local ok = true
    for i = 1, 4 do
        local dx = q[i][1] - defaults[i][1]
        local dy = defaults[i][2] - q[i][2]
        if not call(ctx, "SetVertexOffset " .. i, texture, "SetVertexOffset", i, dx, dy) then
            ok = false
        end
    end
    return ok
end

--- The 8-value texture coordinates that put each corner of q at its place in the w x h box,
--- times sx and sy (above 1 tiles with REPEAT).
local function coordsOf(w, h, q, sx, sy)
    sx, sy = sx or 1, sy or 1
    local out = {}
    for i = 1, 4 do
        out[#out + 1] = q[i][1] / w * sx
        out[#out + 1] = q[i][2] / h * sy
    end
    return out
end

-- Shapes as quads in a w x h box: each quad is { ul, ll, ur, lr }.
local function octagon(w, h)
    local c = math.floor(math.min(w, h) * 0.3)
    return {
        { { 0, c }, { 0, h - c }, { c, 0 }, { c, h } },
        { { c, 0 }, { c, h }, { w - c, 0 }, { w - c, h } },
        { { w - c, 0 }, { w - c, h }, { w, c }, { w, h - c } },
    }
end

local function tag(w, h)
    local p = math.floor(w * 0.25)
    return {
        { { 0, 0 }, { 0, h }, { w - p, 0 }, { w - p, h } },
        { { w - p, 0 }, { w - p, h }, { w, h / 2 }, { w, h / 2 } },
    }
end

local function parallelogram(w, h)
    local lean = math.floor(w * 0.25)
    return { { { lean, 0 }, { 0, h }, { w, 0 }, { w - lean, h } } }
end

local function triangle(w, h)
    return { { { w / 2, 0 }, { 0, h }, { w / 2, 0 }, { w, h } } }
end

--- Draws quads on a w x h box at (x, y). paint(texture, quad, index) colours or textures each one
--- before its corners move. Returns the textures and whether every corner call worked.
local function drawQuads(ctx, quads, x, y, w, h, paint, layer)
    local made, ok = {}, true
    for i, q in ipairs(quads) do
        local texture = ctx:Texture(ctx.stage, layer or "ARTWORK", 1)
        place(ctx, texture, x, y, w, h)
        paint(texture, q, i)
        if not shapeQuad(ctx, texture, w, h, q) then
            ok = false
        end
        made[#made + 1] = texture
    end
    return made, ok
end

--- Logs this probe's previous run in this session (UI scale, status, the owner's verdict and note),
--- then keeps the current record for the next run. Not saved: a /reload forgets it.
local previous = {}
local function remember(ctx)
    local before = previous[ctx.id]
    if before then
        ctx:Log(
            "Last run this session: UI scale %s, status %s, verdict %s, note: %s",
            tostring(before.uiScale or "unknown"),
            tostring(before.status),
            tostring(before.verdict or "none"),
            tostring(before.note or "none")
        )
    end
    previous[ctx.id] = Lab.Result(ctx.id)
end

local function scaleNow(ctx)
    local record = Lab.Result(ctx.id)
    return record and record.uiScale or "unknown"
end

-- ---------------------------------------------------------------------------------------------
-- SH1: how many masks one texture takes
-- ---------------------------------------------------------------------------------------------

local SH1_MASKS = {
    { file = "corner-round-32", corner = "tl", size = 20, what = "top-left round" },
    { file = "corner-round-32-tr", corner = "tr", size = 20, what = "top-right round" },
    { file = "corner-round-32-bl", corner = "bl", size = 20, what = "bottom-left round" },
    { file = "corner-round-32-br", corner = "br", size = 20, what = "bottom-right round" },
    { file = "corner-cut-32", corner = "tl", size = 36, what = "a big top-left cut" },
    { file = "corner-cut-32-br", corner = "br", size = 36, what = "a big bottom-right cut" },
}

Lab.Register({
    id = "SH1",
    group = "Shapes",
    title = "Masks per texture",
    question = "How many masks does one texture take? Does going over fail loudly "
        .. "or silently? What do 200 masked textures cost?",
    gates = "Mask budget, split fallback",
    steps = {
        "Press Run. Six tiles appear in a row; tile N has masks 1 to N.",
        "Masks 1 to 4 round the corners (top-left, top-right, bottom-left, bottom-right).",
        "Mask 5 turns the top-left into a big cut. Mask 6 does the same at the bottom-right.",
        "Find the first tile that stops changing. Below them, 200 small tiles with 3 masks each are timed.",
        "Press Pass if every tile shows its masks, Fail if some do not. Write the last tile that changed in the note.",
    },
    expected = "A hard limit, likely 3 masks. Learn whether going over fails silently.",
    run = function(ctx)
        local probe = ctx:Texture()
        probe:Hide()
        if not has(probe, "AddMaskTexture") then
            ctx:Result("missing", "Textures have no AddMaskTexture on this client.")
            return
        end
        local counts, errors = {}, 0
        for k = 1, #SH1_MASKS do
            local x = 10 + (k - 1) * 90
            label(ctx, x, 6, string.format("%d mask%s", k, k == 1 and "" or "s"))
            label(ctx, x, 92, "+ " .. SH1_MASKS[k].what, 9)
            local tile = solid(ctx, x, 24, 80, 56, 0.95, 0.78, 0.3, 1)
            for i = 1, k do
                local m = SH1_MASKS[i]
                local _, good = cornerMask(ctx, tile, m.corner, m.file, m.size)
                if not good then
                    errors = errors + 1
                end
            end
            local count = maskCount(ctx, tile)
            counts[k] = count and tostring(count) or "?"
            if k <= 3 then
                ctx:Check(string.format("%d masks read back", k), count == k, "count " .. counts[k])
            end
        end
        ctx:Log(
            "GetNumMaskTextures after adding 1 to 6 masks: %s. Failed calls: %d.",
            table.concat(counts, ", "),
            errors
        )

        -- 200 small textures with three masks each.
        label(ctx, 10, 116, "200 textures, 3 masks each (timed)")
        local grid = {}
        ctx:Measure("Create 200 textures with 3 masks each", function()
            for i = 0, 199 do
                local col, row = i % 20, math.floor(i / 20)
                local t = ctx:Texture()
                place(ctx, t, 10 + col * 18, 134 + row * 18, 14, 14)
                t:SetColorTexture(0.4, 0.8, 1, 1)
                for _, corner in ipairs({ "tl", "tr", "bl" }) do
                    local m = ctx:Mask(ctx.stage)
                    m:SetPoint(POINTS[corner], t, POINTS[corner], 0, 0)
                    m:SetSize(7, 7)
                    m:SetTexture(MASKS .. oriented("corner-round-32", corner), "CLAMP", "CLAMP")
                    t:AddMaskTexture(m)
                end
                grid[#grid + 1] = t
            end
        end)
        ctx:Measure("Recolour the 200 masked textures", function()
            for _, t in ipairs(grid) do
                t:SetColorTexture(0.5, 1, 0.6, 1)
            end
        end)
        ctx:Ask("Which is the last tile that still changed? Do the 200 small tiles each show 3 round corners?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH2: rotating masks in radians
-- ---------------------------------------------------------------------------------------------

local TURNS = { 0, HALF_PI, PI, 3 * HALF_PI }
-- What a counter-clockwise turn of the top-left file gives at 0, pi/2, pi and 3pi/2.
local REFERENCE = { "tl", "bl", "br", "tr" }

--- One sample: a backing, a fill and a full-size mask of base (turned, or a pre-turned file).
--- Returns the mask.
local function rotationSample(ctx, x, y, w, h, file, turn)
    solid(ctx, x, y, w, h, 0.3, 0.3, 0.34, 1, "BORDER")
    local fill = solid(ctx, x, y, w, h, 0.95, 0.78, 0.3, 1)
    local mask = ctx:Mask(ctx.stage)
    mask:SetAllPoints(fill)
    call(ctx, "SetTexture " .. file, mask, "SetTexture", MASKS .. file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    if turn then
        call(ctx, "SetRotation", mask, "SetRotation", turn)
    end
    call(ctx, "AddMaskTexture", fill, "AddMaskTexture", mask)
    return mask
end

--- A block: the turned masks in one row, the pre-turned files below. Returns readback counts.
local function rotationBlock(ctx, x, y, w, h, step, base, caption)
    label(ctx, x, y, caption, 9)
    local matched, read = 0, 0
    for i, turn in ipairs(TURNS) do
        local mask = rotationSample(ctx, x + (i - 1) * step, y + 14, w, h, base, turn)
        local back = readOne(ctx, "GetRotation", mask, "GetRotation")
        if back ~= nil then
            read = read + 1
            if close(back, turn) then
                matched = matched + 1
            end
        end
        rotationSample(ctx, x + (i - 1) * step, y + 20 + h, w, h, oriented(base, REFERENCE[i]))
    end
    return matched, read
end

Lab.Register({
    id = "SH2",
    group = "Shapes",
    title = "Mask rotation",
    question = "Does MaskTexture:SetRotation turn masks exactly by pi / 2, pi "
        .. "and 3 pi / 2, on square and on stretched masks?",
    gates = "Which texture set ships (decision 1)",
    steps = {
        "Press Run. Each block has two rows. Top: one mask turned by 0, "
            .. "pi/2, pi and 3pi/2. Bottom: the pre-turned files.",
        "The bottom order (tl, bl, br, tr) is what a counter-clockwise turn "
            .. "gives. If pi/2 and 3pi/2 are swapped, turns are clockwise.",
        "Square blocks (32 x 32): do the rows match exactly, with no shrink?",
        "Wide blocks (120 x 32): quarter turns are expected to swap the axes; is the half turn (pi) exact?",
        "Press Pass or Fail, and write 'clockwise' or 'counter-clockwise' and what you saw in the note.",
    },
    expected = "Square: exact orientation. Non-square: the axes swap on quarter "
        .. "turns and the aspect is kept on a half turn.",
    run = function(ctx)
        local probe = ctx:Mask()
        probe:Hide()
        if not has(probe, "SetRotation") then
            ctx:Result("missing", "MaskTextures have no SetRotation on this client.")
            return
        end
        local matched, read = 0, 0
        local function add(m, r)
            matched, read = matched + m, read + r
        end
        add(rotationBlock(ctx, 10, 2, 32, 32, 44, "corner-round-32", "corner-round-32, 32 x 32"))
        add(rotationBlock(ctx, 300, 2, 32, 32, 44, "corner-cut-32", "corner-cut-32, 32 x 32"))
        add(rotationBlock(ctx, 10, 100, 120, 32, 136, "corner-round-32", "corner-round-32 on 120 x 32"))
        add(rotationBlock(ctx, 10, 196, 120, 32, 136, "corner-cut-32", "corner-cut-32 on 120 x 32"))
        if read > 0 then
            ctx:Check(
                "GetRotation reads back the radians set",
                matched == read,
                string.format("%d of %d", matched, read)
            )
        end
        ctx:Ask("Do the square rows match exactly? On the wide rows, is the pi turn exact? Which way do turns go?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH3: corner-round masks with CLAMP, per corner
-- ---------------------------------------------------------------------------------------------

--- A box split into a top and a bottom piece, so each piece takes at most two corner masks.
--- corners[corner] = { file, w, h, turn }; a corner left out stays square. Returns the pieces and
--- whether every call worked.
local function splitBox(ctx, x, y, w, h, corners, wrap)
    local top = math.floor(h / 2)
    local pieces = {
        top = solid(ctx, x, y, w, top, 0.55, 0.85, 1, 1),
        bottom = solid(ctx, x, y + top, w, h - top, 0.55, 0.85, 1, 1),
    }
    local good = true
    for _, corner in ipairs({ "tl", "tr", "bl", "br" }) do
        local c = corners[corner]
        if c then
            local piece = (corner == "tl" or corner == "tr") and pieces.top or pieces.bottom
            local _, ok = cornerMask(ctx, piece, corner, c.file, c.w, c.h, wrap, c.turn)
            good = good and ok
        end
    end
    return pieces, good
end

local function roundCorners(r)
    local out = {}
    for _, corner in ipairs({ "tl", "tr", "bl", "br" }) do
        out[corner] = { file = oriented("corner-round-32", corner), w = r, h = r }
    end
    return out
end

Lab.Register({
    id = "SH3",
    group = "Shapes",
    title = "Round corners with CLAMP",
    question = "With CLAMP wrap on both axes, does a corner-round mask clip "
        .. "only its corner and keep everything else solid?",
    gates = "Corner-mask engine",
    steps = {
        "Set the UI scale in the game's settings to 0.64, press Run, look, press Pass or Fail. Repeat at 1.0 and 1.15.",
        "The scale is saved with each run. Copy the report after each scale, or note the scale in the note box.",
        "Boxes: radius 4, 12, 40, and 12 x 24 (top-left file, bottom-right "
            .. "turned by pi; the other two corners stay square).",
        "Each box is two pieces (top and bottom). Is everything solid "
            .. "except the round corners? Any seam between pieces?",
        "The last box uses the default wrap mode as a control; it is expected to look wrong.",
    },
    expected = "Outside the mask stays solid.",
    run = function(ctx)
        remember(ctx)
        ctx:Log("UI scale for this run: %s.", tostring(scaleNow(ctx)))
        stripes(ctx, 0, 0, Lab.STAGE_WIDTH, 220)
        local boxes = {
            { x = 10, w = 100, h = 70, name = "radius 4", corners = roundCorners(4) },
            { x = 120, w = 100, h = 70, name = "radius 12", corners = roundCorners(12) },
            { x = 230, w = 120, h = 110, name = "radius 40", corners = roundCorners(40) },
            {
                x = 360,
                w = 100,
                h = 80,
                name = "12 x 24",
                corners = {
                    tl = { file = "corner-round-32x64", w = 12, h = 24 },
                    br = { file = "corner-round-32x64", w = 12, h = 24, turn = PI },
                },
            },
            { x = 470, w = 80, h = 70, name = "control", corners = roundCorners(12), wrap = false },
        }
        local good, counted, right = true, 0, 0
        for _, box in ipairs(boxes) do
            label(ctx, box.x, 14, box.name)
            local pieces, ok = splitBox(ctx, box.x, 30, box.w, box.h, box.corners, box.wrap)
            good = good and ok
            local want = { top = 0, bottom = 0 }
            for corner in pairs(box.corners) do
                local key = (corner == "tl" or corner == "tr") and "top" or "bottom"
                want[key] = want[key] + 1
            end
            for key, piece in pairs(pieces) do
                local count = maskCount(ctx, piece)
                if count ~= nil then
                    counted = counted + 1
                    if count == want[key] then
                        right = right + 1
                    end
                end
            end
        end
        ctx:Check("Every mask call worked", good)
        if counted > 0 then
            ctx:Check("Each piece holds its corner masks", right == counted, string.format("%d of %d", right, counted))
        end
        ctx:Ask("At this UI scale, is everything solid except the round corners, with no seam between the pieces?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH4: sliced round-8 mask corners
-- ---------------------------------------------------------------------------------------------

--- A fill with VCL's round-8 mask. order: "after" sets the margins after SetTexture, "before"
--- before it, "none" never. Returns the mask.
local function slicedSample(ctx, x, y, w, h, order)
    local fill = solid(ctx, x, y, w, h, 0.95, 0.78, 0.3, 1)
    local mask = ctx:Mask(ctx.stage)
    mask:SetAllPoints(fill)
    if order == "before" then
        call(ctx, "SetTextureSliceMargins before", mask, "SetTextureSliceMargins", 8, 8, 8, 8)
    end
    call(ctx, "SetTexture round-8", mask, "SetTexture", VCL_ROUND_8, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    if order == "after" then
        call(ctx, "SetTextureSliceMargins after", mask, "SetTextureSliceMargins", 8, 8, 8, 8)
    end
    call(ctx, "AddMaskTexture", fill, "AddMaskTexture", mask)
    return mask
end

local function marginsKept(ctx, mask, order)
    local margins = readAll(ctx, "GetTextureSliceMargins (" .. order .. ")", mask, "GetTextureSliceMargins")
    if not margins then
        return nil
    end
    if margins.n == 0 then
        ctx:Log("Margins set %s SetTexture: GetTextureSliceMargins returns nothing.", order)
        return false
    end
    local kept = close(margins[1], 8) and close(margins[2], 8) and close(margins[3], 8) and close(margins[4], 8)
    ctx:Log(
        "Margins set %s SetTexture read back as %s, %s, %s, %s.",
        order,
        tostring(margins[1]),
        tostring(margins[2]),
        tostring(margins[3]),
        tostring(margins[4])
    )
    return kept
end

Lab.Register({
    id = "SH4",
    group = "Shapes",
    title = "Sliced round-8 mask",
    question = "Does a nine-sliced round-8 mask keep its corner size on big and small "
        .. "frames, with margins set before or after SetTexture?",
    gates = "Today's uniform path (open since ADR-0041)",
    steps = {
        "Needs VaultComponentsLib installed (it ships round-8). Press Run.",
        "Top: two 270 x 180 boxes (margins after SetTexture, then "
            .. "before). They are smaller than 300 x 200 so both fit.",
        "Bottom: 30 x 20 boxes (after, before, and no slicing as a control).",
        "Do the corners of the big and the small boxes look the same size "
            .. "(radius 8)? The control's corners are expected to differ.",
        "Press Pass or Fail, and note which order worked.",
    },
    expected = "Corners keep their size (closes ADR-0041:33).",
    run = function(ctx)
        -- Asked with and without the extension: which form IsKnownFile wants is not documented.
        local known = ctx:File(VCL_ROUND_8 .. ".tga")
        if known == false then
            known = ctx:File(VCL_ROUND_8)
        end
        if known == false then
            ctx:Result(
                "missing",
                "VaultComponentsLib's round-8 mask is not installed. Install VaultComponentsLib and run SH4 again."
            )
            return
        end
        local probe = ctx:Mask()
        probe:Hide()
        if not has(probe, "SetTextureSliceMargins") then
            ctx:Result("missing", "MaskTextures have no SetTextureSliceMargins on this client.")
            return
        end
        label(ctx, 6, 6, "270 x 180, margins after SetTexture")
        label(ctx, 284, 6, "270 x 180, margins before SetTexture")
        local afterBig = slicedSample(ctx, 6, 22, 270, 180, "after")
        local beforeBig = slicedSample(ctx, 284, 22, 270, 180, "before")
        label(ctx, 6, 216, "30 x 20: after, before, no slicing")
        slicedSample(ctx, 10, 234, 30, 20, "after")
        slicedSample(ctx, 60, 234, 30, 20, "before")
        slicedSample(ctx, 110, 234, 30, 20, "none")
        local after = marginsKept(ctx, afterBig, "after")
        if after ~= nil then
            ctx:Check("Margins set after SetTexture are kept", after)
        end
        local before = marginsKept(ctx, beforeBig, "before")
        if before ~= nil then
            ctx:Log("Margins set before SetTexture %s.", before and "are kept" or "are lost: SetTexture clears them")
        end
        ctx:Ask("Are the corners the same size on the big and small boxes, for each order?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH5: vertex-offset quads (the polygon engine)
-- ---------------------------------------------------------------------------------------------

local SH5_SHAPES = {
    { name = "octagon (3 quads)", build = octagon },
    { name = "tag (2 quads)", build = tag },
    { name = "parallelogram", build = parallelogram },
    { name = "triangle (collapsed)", build = triangle },
}

Lab.Register({
    id = "SH5",
    group = "Shapes",
    title = "Vertex-offset quads",
    question = "Do quads moved with SetVertexOffset give smooth diagonals, no "
        .. "seams, a continuous image and continuous tiling?",
    gates = "Polygon engine",
    steps = {
        "Press Run. Rows 1 and 2 draw an octagon, a tag, a parallelogram "
            .. "and a triangle, half see-through, over stripes.",
        "Row 1 snaps to the pixel grid; row 2 does not. Are the diagonals smooth in row 2? Jagged in row 1?",
        "Look for bright or dark lines where quads meet (the octagon has 3 quads, the tag 2).",
        "Row 3: a question-mark icon on an octagon and a parallelogram (one "
            .. "picture?), and tiles that should line up across quads.",
        "Try it at UI scale 0.64 and 1.15 too. Press Pass or Fail and note what you saw.",
    },
    expected = "Smooth diagonals, no seams, a continuous image.",
    run = function(ctx)
        local probe = ctx:Texture()
        probe:Hide()
        if not has(probe, "SetVertexOffset") then
            ctx:Result("missing", "Textures have no SetVertexOffset on this client.")
            return
        end
        local snapDefault = readOne(ctx, "IsSnappingToPixelGrid", probe, "IsSnappingToPixelGrid")
        local biasDefault = number(readOne(ctx, "GetTexelSnappingBias", probe, "GetTexelSnappingBias"))
        ctx:Log(
            "A new texture: snaps to the pixel grid %s, texel snapping bias %s.",
            tostring(snapDefault),
            tostring(biasDefault)
        )
        local touched = {}
        ctx:Cleanup(function()
            for _, t in ipairs(touched) do
                if snapDefault ~= nil then
                    quiet(t, "SetSnapToPixelGrid", snapDefault)
                end
                if biasDefault ~= nil then
                    quiet(t, "SetTexelSnappingBias", biasDefault)
                end
            end
        end)
        local function snap(t, on)
            touched[#touched + 1] = t
            quiet(t, "SetSnapToPixelGrid", on)
            if not on then
                quiet(t, "SetTexelSnappingBias", 0)
            end
        end

        stripes(ctx, 0, 0, Lab.STAGE_WIDTH, 196)
        local good, firstQuad, firstShape = true, nil, nil
        for row, on in ipairs({ true, false }) do
            local y = (row - 1) * 96
            label(ctx, 10, y + 4, on and "Snapping to the pixel grid on" or "Snapping off, bias 0")
            for i, shape in ipairs(SH5_SHAPES) do
                local x = 10 + (i - 1) * 136
                local quads = shape.build(110, 70)
                local made, ok = drawQuads(ctx, quads, x, y + 20, 110, 70, function(t)
                    t:SetColorTexture(0.3, 0.75, 1, 0.55)
                    snap(t, on)
                end)
                good = good and ok
                if row == 1 then
                    label(ctx, x, 186, shape.name, 9)
                    if i == 1 then
                        firstQuad, firstShape = made[1], quads[1]
                    end
                end
            end
        end

        label(ctx, 10, 200, "Icon with 8-value coords, and REPEAT tiles (3 x 3), smoothing off")
        local coordsQuad, coordsWant
        local function textured(build, x, tiled)
            local quads = build(110, 110)
            local _, ok = drawQuads(ctx, quads, x, 216, 110, 110, function(t, q)
                local file = tiled and (MASKS .. "corner-round-32") or ICON
                if tiled then
                    call(ctx, "SetTexture REPEAT", t, "SetTexture", file, "REPEAT", "REPEAT")
                    t:SetVertexColor(1, 0.7, 0.3, 1)
                else
                    t:SetTexture(file)
                end
                local coords = coordsOf(110, 110, q, tiled and 3 or 1, tiled and 3 or 1)
                call(ctx, "SetTexCoord with 8 values", t, "SetTexCoord", unpack(coords))
                snap(t, false)
                if not coordsQuad and not tiled then
                    coordsQuad, coordsWant = t, coords
                end
            end)
            good = good and ok
        end
        textured(octagon, 10, false)
        textured(octagon, 146, true)
        textured(parallelogram, 282, false)
        textured(parallelogram, 418, true)

        ctx:Check("Every SetVertexOffset call worked", good)
        local offsets = 0
        for i = 1, 4 do
            local back = readAll(ctx, "GetVertexOffset", firstQuad, "GetVertexOffset", i)
            local defaults = { { 0, 0 }, { 0, 70 }, { 110, 0 }, { 110, 70 } }
            local wantX = firstShape[i][1] - defaults[i][1]
            local wantY = defaults[i][2] - firstShape[i][2]
            if back and close(back[1], wantX) and close(back[2], wantY) then
                offsets = offsets + 1
            end
        end
        ctx:Check("GetVertexOffset reads back the octagon's offsets", offsets == 4, string.format("%d of 4", offsets))
        local coords = coordsQuad and readAll(ctx, "GetTexCoord", coordsQuad, "GetTexCoord")
        if coords then
            local same = coords.n >= 8
            for i = 1, 8 do
                same = same and close(coords[i], coordsWant[i])
            end
            ctx:Check("GetTexCoord reads back all 8 values", same)
        end
        ctx:Ask(
            "Smooth diagonals with snapping off? No seams in the see-through shapes? One continuous icon and tiling?"
        )
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH6: a mask over an offset quad; vertex offsets on a mask
-- ---------------------------------------------------------------------------------------------

Lab.Register({
    id = "SH6",
    group = "Shapes",
    title = "Masks and offset quads",
    question = "Does a mask over a vertex-offset quad clip in its own rectangle? "
        .. "Does SetVertexOffset on a MaskTexture skew the mask?",
    gates = "Mixed shapes",
    steps = {
        "Press Run. Top left: a parallelogram. Top right: the same with a round top-right corner mask.",
        "Is the corner cut by an upright quarter circle at the box's corner (the mask's own rectangle)?",
        "Bottom left: a box with a big cut mask. Bottom right: the same, "
            .. "with the mask's corners moved by SetVertexOffset.",
        "Does the bottom-right cut lean (the mask skewed), or look the same as the left (offsets ignored)?",
        "Press Pass or Fail and note what each pair did.",
    },
    expected = "The mask clips in its own rectangle. Learn whether masks skew.",
    run = function(ctx)
        local probe = ctx:Texture()
        probe:Hide()
        if not has(probe, "SetVertexOffset") then
            ctx:Result("missing", "Textures have no SetVertexOffset on this client.")
            return
        end
        stripes(ctx, 0, 0, Lab.STAGE_WIDTH, 300)
        local quads = parallelogram(200, 100)
        label(ctx, 20, 6, "Offset quad, no mask")
        drawQuads(ctx, quads, 20, 22, 200, 100, function(t)
            t:SetColorTexture(0.95, 0.78, 0.3, 1)
        end)
        label(ctx, 300, 6, "Offset quad, round top-right mask (40)")
        local masked = drawQuads(ctx, quads, 300, 22, 200, 100, function(t)
            t:SetColorTexture(0.95, 0.78, 0.3, 1)
        end)
        local _, good = cornerMask(ctx, masked[1], "tr", "corner-round-32-tr", 40)
        ctx:Check("The mask attaches to an offset quad", good)

        label(ctx, 20, 150, "Cut mask, no offsets")
        local plain = solid(ctx, 20, 166, 200, 100, 0.55, 0.85, 1, 1)
        cornerMask(ctx, plain, "tl", "corner-cut-32", 80)
        label(ctx, 300, 150, "Cut mask, mask corners moved")
        local moved = solid(ctx, 300, 166, 200, 100, 0.55, 0.85, 1, 1)
        local mask = cornerMask(ctx, moved, "tl", "corner-cut-32", 80)
        -- Lean the mask's top edge 30 units right, like a parallelogram.
        local ok1 = call(ctx, "SetVertexOffset on a mask (1)", mask, "SetVertexOffset", 1, 30, 0)
        local ok3 = call(ctx, "SetVertexOffset on a mask (3)", mask, "SetVertexOffset", 3, 30, 0)
        ctx:Log("SetVertexOffset on a MaskTexture %s.", (ok1 and ok3) and "ran without an error" or "failed")
        local back = readAll(ctx, "GetVertexOffset on a mask", mask, "GetVertexOffset", 1)
        if back then
            ctx:Log("The mask's vertex 1 offset reads back as %s, %s.", tostring(back[1]), tostring(back[2]))
        end
        ctx:Ask("Top: is the corner cut upright in the box's corner? Bottom: does the moved mask lean?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH7: gradients on offset quads
-- ---------------------------------------------------------------------------------------------

--- A colour from stops { { at, r, g, b, a }, ... } at t (0 to 1), linear between stops.
local function colourAt(stops, t)
    for i = 2, #stops do
        local a, b = stops[i - 1], stops[i]
        if t <= b[1] then
            local f = (b[1] == a[1]) and 0 or (t - a[1]) / (b[1] - a[1])
            return a[2] + (b[2] - a[2]) * f,
                a[3] + (b[3] - a[3]) * f,
                a[4] + (b[4] - a[4]) * f,
                a[5] + (b[5] - a[5]) * f
        end
    end
    local last = stops[#stops]
    return last[2], last[3], last[4], last[5]
end

local TWO_STOPS = { { 0, 1, 0.3, 0.2, 1 }, { 1, 0.2, 0.5, 1, 1 } }
local THREE_STOPS = { { 0, 1, 0.3, 0.2, 1 }, { 0.5, 0.3, 1, 0.3, 1 }, { 1, 0.2, 0.5, 1, 1 } }

Lab.Register({
    id = "SH7",
    group = "Shapes",
    title = "Gradients on offset quads",
    question = "Does SetGradient keep its colours at the moved corners of a vertex-offset quad?",
    gates = "Polygon gradients, glows",
    steps = {
        "Press Run. Top: an octagon (3 quads, each given its part of one "
            .. "gradient), a parallelogram, a tag (top to bottom).",
        "Is the octagon's gradient smooth across its quads, like the plain box below it?",
        "Does the parallelogram's colour follow its slanted sides (colours at the moved corners)?",
        "Bottom right: a 3-stop gradient on the octagon; the middle stop is expected to be approximate.",
        "A faint glow strip runs along the parallelogram's left edge. Press Pass or Fail and note what you saw.",
    },
    expected = "Colours stay at the moved corners.",
    run = function(ctx)
        local probe = ctx:Texture()
        probe:Hide()
        if not has(probe, "SetVertexOffset") or not has(probe, "SetGradient") then
            ctx:Result("missing", "Textures lack SetVertexOffset or SetGradient on this client.")
            return
        end
        if type(CreateColor) ~= "function" then
            ctx:Result("missing", "CreateColor is missing, so SetGradient has no colours.")
            return
        end
        local painted, failures = {}, 0
        ctx:Cleanup(function()
            local white = CreateColor(1, 1, 1, 1)
            for _, t in ipairs(painted) do
                quiet(t, "SetGradient", "HORIZONTAL", white, white)
            end
        end)
        local function gradient(t, orientation, r1, g1, b1, a1, r2, g2, b2, a2)
            painted[#painted + 1] = t
            local ok = call(
                ctx,
                "SetGradient",
                t,
                "SetGradient",
                orientation,
                CreateColor(r1, g1, b1, a1),
                CreateColor(r2, g2, b2, a2)
            )
            if not ok then
                failures = failures + 1
            end
        end
        --- Each quad takes the colours of its own left and right x in the box.
        local function across(stops, w)
            return function(t, q)
                t:SetColorTexture(1, 1, 1, 1)
                local left = math.min(q[1][1], q[2][1]) / w
                local right = math.max(q[3][1], q[4][1]) / w
                local r1, g1, b1, a1 = colourAt(stops, left)
                local r2, g2, b2, a2 = colourAt(stops, right)
                gradient(t, "HORIZONTAL", r1, g1, b1, a1, r2, g2, b2, a2)
            end
        end

        label(ctx, 10, 6, "Octagon, 2 stops")
        drawQuads(ctx, octagon(160, 100), 10, 22, 160, 100, across(TWO_STOPS, 160))
        label(ctx, 200, 6, "Parallelogram, left to right")
        drawQuads(ctx, parallelogram(160, 100), 200, 22, 160, 100, function(t)
            t:SetColorTexture(1, 1, 1, 1)
            gradient(t, "HORIZONTAL", 1, 0.3, 0.2, 1, 0.2, 0.5, 1, 1)
        end)
        -- The glow: a thin strip along the parallelogram's left edge, fading to the right.
        drawQuads(ctx, { { { 40, 0 }, { 0, 100 }, { 60, 0 }, { 20, 100 } } }, 200, 22, 160, 100, function(t)
            t:SetColorTexture(1, 1, 1, 1)
            gradient(t, "HORIZONTAL", 1, 1, 1, 0.8, 1, 1, 1, 0)
        end, "OVERLAY")
        label(ctx, 390, 6, "Tag, top to bottom")
        drawQuads(ctx, tag(160, 100), 390, 22, 160, 100, function(t)
            t:SetColorTexture(1, 1, 1, 1)
            -- VERTICAL runs from the bottom (min) to the top (max).
            gradient(t, "VERTICAL", 0.2, 0.5, 1, 1, 1, 0.3, 0.2, 1)
        end)

        label(ctx, 10, 150, "Plain box, 2 stops (reference)")
        local box = solid(ctx, 10, 166, 160, 100, 1, 1, 1, 1)
        gradient(box, "HORIZONTAL", 1, 0.3, 0.2, 1, 0.2, 0.5, 1, 1)
        label(ctx, 200, 150, "Octagon, 3 stops (approximate)")
        drawQuads(ctx, octagon(160, 100), 200, 166, 160, 100, across(THREE_STOPS, 160))

        ctx:Check("Every SetGradient call worked", failures == 0, string.format("%d failed", failures))
        ctx:Ask("Is the octagon smooth like the plain box? Do the parallelogram's colours follow its slant?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH8: SVG files
-- ---------------------------------------------------------------------------------------------

Lab.Register({
    id = "SH8",
    group = "Shapes",
    title = "SVG textures",
    question = "Does SetSVG load an AddOn's SVG file, tint, scale crisply, slice, and work on a mask?",
    gates = "Optional ornaments",
    steps = {
        "Press Run. The shape is a rounded box with a notch in its top edge.",
        "Top row: native size 64 x 32, tinted orange, scaled to 256 x 128, "
            .. "and small (16 x 8, 32 x 16). Crisp at every size?",
        "Bottom left: 220 x 60 with slice margins of 8. Do the corners keep their size?",
        "Bottom right: a blue box masked by the SVG. Does it take the shape?",
        "Press Pass or Fail and note which parts worked.",
    },
    expected = "Unknown.",
    run = function(ctx)
        local probe = ctx:Texture()
        probe:Hide()
        if not has(probe, "SetSVG") then
            ctx:Result("missing", "Textures have no SetSVG on this client.")
            return
        end
        local known = ctx:File(SVG)
        ctx:Log(
            "C_UIFileAsset.IsKnownFile says the SVG file is %s.",
            known == nil and "unknown" or (known and "known" or "not known")
        )
        local function load(t, what)
            local ok, success = call(ctx, "SetSVG " .. what, t, "SetSVG", SVG)
            local loaded = ok and not isSecret(success) and success == true
            ctx:Check(
                "SetSVG loads the file (" .. what .. ")",
                loaded,
                ok and ("returned " .. tostring(plainOr(success))) or "an error"
            )
            return loaded
        end
        local function svg(x, y, w, h, what)
            local t = ctx:Texture()
            place(ctx, t, x, y, w, h)
            load(t, what)
            return t
        end
        label(ctx, 10, 6, "64 x 32")
        local native = svg(10, 22, 64, 32, "native")
        local path = readOne(ctx, "GetTextureFilePath", native, "GetTextureFilePath")
        ctx:Log("GetTextureFilePath after SetSVG: %s.", tostring(path))
        label(ctx, 90, 6, "Tinted")
        local tinted = svg(90, 22, 64, 32, "tinted")
        tinted:SetVertexColor(1, 0.55, 0.2, 1)
        label(ctx, 170, 6, "256 x 128")
        svg(170, 22, 256, 128, "scaled up")
        label(ctx, 440, 6, "16 x 8 and 32 x 16")
        svg(440, 22, 16, 8, "small")
        svg(470, 22, 32, 16, "half")

        label(ctx, 10, 170, "220 x 60, slice margins 8")
        local sliced = svg(10, 186, 220, 60, "sliced")
        call(ctx, "SetTextureSliceMargins on an SVG", sliced, "SetTextureSliceMargins", 8, 8, 8, 8)

        label(ctx, 260, 170, "Blue box masked by the SVG")
        local fill = solid(ctx, 260, 186, 200, 100, 0.4, 0.7, 1, 1)
        local mask = ctx:Mask(ctx.stage)
        mask:SetAllPoints(fill)
        local maskOk, maskLoaded = call(ctx, "SetSVG on a mask", mask, "SetSVG", SVG)
        ctx:Log("SetSVG on a MaskTexture %s.", maskOk and ("returned " .. tostring(plainOr(maskLoaded))) or "failed")
        call(ctx, "AddMaskTexture (SVG mask)", fill, "AddMaskTexture", mask)

        local hidden = ctx:Texture()
        hidden:Hide()
        local missOk, missResult = call(ctx, "SetSVG with a missing file", hidden, "SetSVG", NO_SVG)
        ctx:Log(
            "SetSVG with a file that does not exist %s.",
            missOk and ("returned " .. tostring(plainOr(missResult))) or "raised an error"
        )
        ctx:Ask("Is the SVG crisp at every size, tinted, sliced well and usable as a mask?")
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH9: the worst case, measured
-- ---------------------------------------------------------------------------------------------

local SH9_BOXES, SH9_LAYERS = 40, 6
local SH9_RADII = { tl = 4, tr = 8, bl = 12, br = 16 }
local SH9_COLOURS = {
    { 0.2, 0.2, 0.25, 1 },
    { 0.35, 0.55, 0.9, 0.9 },
    { 0.9, 0.75, 0.3, 0.8 },
    { 0.3, 0.8, 0.5, 0.7 },
    { 0.9, 0.4, 0.5, 0.6 },
    { 1, 1, 1, 0.5 },
}

--- Average of a list of plain numbers, or nil.
local function average(list)
    if #list == 0 then
        return nil
    end
    local sum = 0
    for _, v in ipairs(list) do
        sum = sum + v
    end
    return sum / #list
end

local function fmt(value, pattern)
    if value == nil then
        return "unknown"
    end
    return string.format(pattern or "%.2f", value)
end

--- Builds the 40 boxes: per box, 6 layers x 2 pieces = 12 textures, 2 corner masks each.
local function buildBoxes(ctx, store)
    for b = 0, SH9_BOXES - 1 do
        local bx, by = 8 + (b % 8) * 69, 8 + math.floor(b / 8) * 74
        for layer = 1, SH9_LAYERS do
            local inset = (layer - 1) * 3
            local x, y, w, h = bx + inset, by + inset, 62 - 2 * inset, 66 - 2 * inset
            local top = math.floor(h / 2)
            local c = SH9_COLOURS[layer]
            for _, piece in ipairs({ { y, top, "tl", "tr" }, { y + top, h - top, "bl", "br" } }) do
                local t = ctx:Texture(ctx.stage, "ARTWORK", layer)
                place(ctx, t, x, piece[1], w, piece[2])
                t:SetColorTexture(c[1], c[2], c[3], c[4])
                local entry = { texture = t, masks = {}, x = x, y = piece[1], w = w, h = piece[2] }
                for k = 3, 4 do
                    local corner = piece[k]
                    local r = SH9_RADII[corner]
                    local m = ctx:Mask(ctx.stage)
                    m:SetPoint(POINTS[corner], t, POINTS[corner], 0, 0)
                    m:SetSize(r, r)
                    m:SetTexture(MASKS .. oriented("corner-round-32", corner), "CLAMP", "CLAMP")
                    t:AddMaskTexture(m)
                    entry.masks[#entry.masks + 1] = { mask = m, corner = corner, r = r }
                end
                store[#store + 1] = entry
            end
        end
    end
end

--- One restyle: new colours, re-anchored textures, masks re-set and re-attached.
local function restyle(ctx, store)
    for i, e in ipairs(store) do
        local t = e.texture
        t:SetColorTexture(0.2 + (i % 5) * 0.15, 0.5, 0.9 - (i % 3) * 0.2, 0.85)
        t:ClearAllPoints()
        place(ctx, t, e.x, e.y, e.w, e.h)
        for _, m in ipairs(e.masks) do
            t:RemoveMaskTexture(m.mask)
            m.mask:SetTexture(MASKS .. oriented("corner-round-32", m.corner), "CLAMP", "CLAMP")
            m.mask:SetSize(m.r, m.r)
            t:AddMaskTexture(m.mask)
        end
    end
end

local function teardown(store)
    for _, e in ipairs(store) do
        for _, m in ipairs(e.masks) do
            e.texture:RemoveMaskTexture(m.mask)
            m.mask:Hide()
        end
        e.texture:Hide()
    end
end

Lab.Register({
    id = "SH9",
    group = "Shapes",
    title = "Worst-case cost",
    question = "What do 40 boxes with 4 different round corners and 6 layers (12 "
        .. "textures, 24 masks each) cost to build, restyle and draw?",
    gates = "Layer cap, HUD scale",
    steps = {
        "Leave combat. Press Run and do not move for 4 seconds.",
        "For 1 second it reads the frame rate with nothing drawn, then builds the 40 boxes and restyles them once.",
        "For 2 more seconds it reads the frame rate with the boxes shown, then removes them and reports the times.",
        "Run it twice: the first run creates the objects, the second reuses them from the pool.",
        "Did the boxes show four different round corners while they were up? Press Pass or Fail.",
    },
    expected = "Within budget, or a lower layer cap.",
    needs = { outOfCombat = true },
    run = function(ctx)
        remember(ctx)
        local probe = ctx:Texture()
        probe:Hide()
        if not has(probe, "AddMaskTexture") then
            ctx:Result("missing", "Textures have no AddMaskTexture on this client.")
            return
        end
        local getFramerate = ctx:Api("GetFramerate")
        local profiler = ctx:Api("C_AddOnProfiler")
        local metrics = ctx:Api("Enum.AddOnProfilerMetric")
        local function profilerEnabled()
            if not (profiler and type(profiler.IsEnabled) == "function") then
                return nil
            end
            local ok, on = pcall(profiler.IsEnabled)
            if ok and not isSecret(on) then
                return on == true
            end
            return nil
        end
        local enabled = profilerEnabled()
        ctx:Log("C_AddOnProfiler enabled: %s.", tostring(enabled))

        local function fps()
            if type(getFramerate) ~= "function" then
                return nil
            end
            local ok, value = pcall(getFramerate)
            return ok and number(value) or nil
        end
        local function metric(fn, ...)
            if not (enabled and metrics and type(profiler[fn]) == "function") then
                return nil
            end
            local ok, value = pcall(profiler[fn], ...)
            return ok and number(value) or nil
        end
        local function snapshot()
            return {
                app = metric("GetApplicationMetric", metrics and metrics.RecentAverageTime),
                overall = metric("GetOverallMetric", metrics and metrics.RecentAverageTime),
                lab = metric("GetAddOnMetric", Lab.ADDON, metrics and metrics.RecentAverageTime),
                peak = metric("GetAddOnMetric", Lab.ADDON, metrics and metrics.PeakTime),
            }
        end

        local store, before, during = {}, {}, {}
        local created, restyled, removed
        local base, shown

        local function finish()
            shown = snapshot()
            removed = ctx:Measure("Remove all 480 textures and 960 masks", function()
                teardown(store)
            end)
            local frameBefore = average(before)
            local frameDuring = average(during)
            frameBefore = frameBefore and 1000 / frameBefore
            frameDuring = frameDuring and 1000 / frameDuring
            ctx:Log(
                "Frame time by GetFramerate: %s ms before, %s ms with the boxes.",
                fmt(frameBefore),
                fmt(frameDuring)
            )
            ctx:Log(
                "Profiler, recent average ms (application, all AddOns, VaultLab): before "
                    .. "%s, %s, %s; with boxes %s, %s, %s. VaultLab peak %s.",
                fmt(base.app),
                fmt(base.overall),
                fmt(base.lab),
                fmt(shown.app),
                fmt(shown.overall),
                fmt(shown.lab),
                fmt(shown.peak)
            )
            ctx:Result(
                "info",
                string.format(
                    "Build %s ms, restyle %s ms, remove %s ms; frame %s ms before, %s ms with the boxes.",
                    fmt(created, "%.1f"),
                    fmt(restyled, "%.1f"),
                    fmt(removed, "%.1f"),
                    fmt(frameBefore),
                    fmt(frameDuring)
                )
            )
        end

        local function sample(list, count, done)
            local taken = 0
            local function tick()
                taken = taken + 1
                list[#list + 1] = fps()
                if taken < count then
                    ctx:After(0.25, tick)
                else
                    done()
                end
            end
            ctx:After(0.25, tick)
        end

        local function build()
            base = snapshot()
            local ok
            created, ok = ctx:Measure("Build 40 boxes (480 textures, 960 masks)", function()
                buildBoxes(ctx, store)
            end)
            if not ok then
                ctx:Result("fail", "Building the boxes raised an error; see the log.")
                return
            end
            local masks = 0
            for _, e in ipairs(store) do
                masks = masks + #e.masks
            end
            ctx:Check(
                "Built 480 textures and 960 masks",
                #store == 480 and masks == 960,
                string.format("%d, %d", #store, masks)
            )
            local count = maskCount(ctx, store[1].texture)
            if count ~= nil then
                ctx:Check("A piece holds 2 masks", count == 2, "count " .. tostring(count))
            end
            restyled = ctx:Measure("One restyle of all 40 boxes", function()
                restyle(ctx, store)
            end)
            ctx:Ask("Did the 40 boxes show four different round corners while they were up?")
            sample(during, 8, finish)
        end

        sample(before, 4, build)
    end,
})

-- ---------------------------------------------------------------------------------------------
-- SH10: 16 against 32 texel masks
-- ---------------------------------------------------------------------------------------------

local function tgaBytes(size)
    return 18 + 4 * size * size
end

Lab.Register({
    id = "SH10",
    group = "Shapes",
    title = "Mask texel size",
    question = "Are 16 x 16 texel corner masks good enough at radii and cuts "
        .. "of 24 and 48 units, or do we need 32 x 32?",
    gates = "File sizes",
    steps = {
        "Press Run. Top row: round corners. Bottom row: cut corners.",
        "Each row: size 24 with the 16 and the 32 texel file, then size 48 with each.",
        "Compare each pair: is the 16 texel edge as smooth as the 32 texel one?",
        "Press Pass if 16 texels is good enough everywhere, Fail if not; note at which size it breaks down.",
    },
    expected = "Pick file sizes.",
    run = function(ctx)
        stripes(ctx, 0, 0, Lab.STAGE_WIDTH, 300)
        local good = true
        for row, kind in ipairs({ "round", "cut" }) do
            local y = 10 + (row - 1) * 140
            for col, case in ipairs({ { 24, 16 }, { 24, 32 }, { 48, 16 }, { 48, 32 } }) do
                local x = 10 + (col - 1) * 136
                local size, texels = case[1], case[2]
                label(ctx, x, y, string.format("%s %d, %d texels", kind, size, texels), 9)
                local fill = solid(ctx, x, y + 16, 120, 100, 0.95, 0.78, 0.3, 1)
                local _, ok = cornerMask(ctx, fill, "tl", string.format("corner-%s-%d", kind, texels), size)
                good = good and ok
            end
        end
        ctx:Check("Every mask call worked", good)
        ctx:Log("TGA bytes: 16 x 16 is %d, 32 x 32 is %d.", tgaBytes(16), tgaBytes(32))
        ctx:Ask("Is the 16 texel edge as good as the 32 texel one at 24? At 48?")
    end,
})
