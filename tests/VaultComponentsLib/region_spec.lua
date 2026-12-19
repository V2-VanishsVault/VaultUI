-- VCL.Paint and VCL.Unpaint (Core/Region.lua): painting any texture or FontString by token,
-- repainting with the theme, restoring on Unpaint, and the taint and secret rules.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local ns = session.ns.VaultComponentsLib
    return session, session.env.LibStub("VaultComponentsLib-1.0"), ns, session.env
end

-- A stand-in for a Blizzard frame with one texture and one font string.
local function blizzard(env)
    local frame = env.CreateFrame("Frame", "BlizzardThing", env.UIParent)
    frame:SetSize(120, 30)
    local texture = frame:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints(frame)
    texture:SetTexture("Interface\\Blizzard\\Art")
    texture:SetVertexColor(1, 0.8, 0, 1)
    local text = frame:CreateFontString(nil, "OVERLAY")
    text:SetTextColor(1, 0.82, 0, 1)
    return frame, texture, text
end

-- Keys that are not the stub's own bookkeeping (stub fields start with "_").
local function ownKeys(object)
    local keys = {}
    for k in pairs(object) do
        if type(k) ~= "string" or string.sub(k, 1, 1) ~= "_" then
            keys[#keys + 1] = tostring(k)
        end
    end
    table.sort(keys)
    return keys
end

-- Collects every texture later created on `frame` (the gradient canvas pieces).
local function trackTextures(frame)
    local made = {}
    local create = frame.CreateTexture
    frame.CreateTexture = function(self, ...)
        local t = create(self, ...)
        made[#made + 1] = t
        return t
    end
    return made
end

local function shownCount(textures)
    local n = 0
    for _, t in ipairs(textures) do
        if t._shown then
            n = n + 1
        end
    end
    return n
end

-- The canvas's sizer: the plain frame VCL creates on the painted region's parent.
local function sizerOf(env, frame)
    for _, child in ipairs(env.UIParent._world.frames) do
        if child._parent == frame and child._type == "Frame" then
            return child
        end
    end
end

describe("VCL.Paint", function()
    it("tints a texture with a color token and keeps the art", function()
        local _, VCL, ns, env = boot()
        local _, texture = blizzard(env)
        assert.is_true(VCL.Paint(texture, "$primary"))
        local tokens = ns.Style.Tokens("Base")
        assert.are.same({ ns.Color.Resolve("$primary", tokens) }, texture._vertex)
        assert.are.equal("Interface\\Blizzard\\Art", texture._texture)
        assert.is_true(VCL.IsPainted(texture))
    end)

    it("takes table specs: color with alpha, class, texture with blend, desaturate", function()
        local _, VCL, ns, env = boot()
        local _, texture = blizzard(env)
        VCL.Paint(texture, { color = "$primary", alpha = "disabled" })
        assert.are.equal(0.5, texture._alpha)
        VCL.Paint(texture, { class = "MAGE" })
        assert.are.same({ 0.25, 0.78, 0.92, 1 }, texture._vertex)
        -- The alpha the earlier spec set goes back when this spec has none.
        assert.are.equal(1, texture._alpha)
        VCL.Paint(texture, "class:player")
        assert.are.same({ VCL.ClassColor("WARRIOR") }, texture._vertex)
        VCL.Paint(texture, { texture = "gloss", blend = "ADD", desaturate = 1, color = "white" })
        assert.are.equal(ns.Textures.Path("gloss"), texture._texture)
        assert.are.equal("ADD", texture._blend)
        assert.are.equal(1, texture._desaturation)
    end)

    it("paints gradients: two-stop on the region, others with pieces on its parent", function()
        local _, VCL, _, env = boot()
        local frame, texture = blizzard(env)
        VCL.Paint(texture, { texture = "white", gradient = { kind = "linear", stops = { "white", "black" } } })
        assert.are.equal("VERTICAL", texture._gradient[1])
        VCL.Paint(texture, { gradient = "pop/carnival" })
        local pieces = 0
        for _, child in ipairs(env.UIParent._world.frames) do
            if child._parent == frame and child._type == "Frame" then
                pieces = pieces + 1 -- the sizer frame
            end
        end
        assert.are.equal(1, pieces)
        assert.are.same({ 1, 1, 1, 1 }, texture._vertex)
    end)

    it("turns a pack gradient with angle", function()
        local _, VCL, ns, env = boot()
        local _, texture = blizzard(env)
        VCL.Paint(texture, { gradient = "pop/carnival", angle = 30 })
        assert.is_true(ns.Region.Count() == 1)
    end)

    it("paints a FontString's text color, and a gradient's first stop on text", function()
        local _, VCL, ns, env = boot()
        local _, _, text = blizzard(env)
        VCL.Paint(text, "$primary")
        local tokens = ns.Style.Tokens("Base")
        assert.are.same({ ns.Color.Resolve("$primary", tokens) }, text._textColor)
        VCL.Paint(text, "pop/carnival")
        local first = VCL.Gradient.Get("pop/carnival").stops[1]
        assert.are.same({ first[1], first[2], first[3], first[4] }, text._textColor)
    end)

    it("repaints when the mode changes, in the same pass as widgets, and skips unchanged paints", function()
        local session, VCL, ns, env = boot()
        local _, texture = blizzard(env)
        VCL.Paint(texture, "$background")
        local dark = texture._vertex
        local calls = 0
        local original = texture.SetVertexColor
        texture.SetVertexColor = function(...)
            calls = calls + 1
            return original(...)
        end
        ns.Region.RepaintAll()
        assert.are.equal(0, calls)
        VCL.SetMode("light")
        session:flush()
        assert.are.equal(1, calls)
        assert.are_not.same(dark, texture._vertex)
        texture.SetVertexColor = nil
    end)

    it("never writes fields onto the region or its frame", function()
        local _, VCL, _, env = boot()
        local frame, texture, text = blizzard(env)
        local before = { ownKeys(frame), ownKeys(texture), ownKeys(text) }
        VCL.Paint(texture, { gradient = "synthwave/black-hole", alpha = 0.9 })
        VCL.Paint(text, "$primary")
        VCL.Unpaint(texture)
        assert.are.same(before, { ownKeys(frame), ownKeys(texture), ownKeys(text) })
    end)

    it("skips forbidden regions and refuses frames", function()
        local _, VCL, _, env = boot()
        local frame, texture = blizzard(env)
        texture._forbidden = true
        assert.is_false(VCL.Paint(texture, "$primary"))
        assert.are.same({ 1, 0.8, 0, 1 }, texture._vertex)
        assert.is_false(VCL.Paint(frame, "$primary"))
        texture._forbidden = false
        texture.IsForbidden = function()
            return Harness.secret(false)
        end
        assert.is_false(VCL.Paint(texture, "$primary"))
        texture.IsForbidden = nil
        assert.has_error(function()
            VCL.Paint(texture, 42)
        end)
    end)

    it("puts back only what it changed on Unpaint", function()
        local _, VCL, _, env = boot()
        local _, texture, text = blizzard(env)
        texture:SetBlendMode("ADD")
        VCL.Paint(texture, { texture = "white", color = "$primary", alpha = 0.5 })
        VCL.Unpaint(texture)
        assert.are.same({ 1, 0.8, 0, 1 }, texture._vertex)
        assert.are.equal("Interface\\Blizzard\\Art", texture._texture)
        assert.are.equal(1, texture._alpha)
        assert.are.equal("ADD", texture._blend) -- never touched
        assert.is_false(VCL.IsPainted(texture))
        assert.is_false(VCL.Unpaint(texture))
        VCL.Paint(text, "$primary")
        VCL.Unpaint(text)
        assert.are.same({ 1, 0.82, 0, 1 }, text._textColor)
    end)

    it("does not remember a secret original: it restores white instead", function()
        local _, VCL, _, env = boot()
        local _, texture = blizzard(env)
        texture.GetVertexColor = function()
            return Harness.secret(0.2), 0.2, 0.2, 1
        end
        VCL.Paint(texture, "$primary")
        VCL.Unpaint(texture)
        assert.are.same({ 1, 1, 1, 1 }, texture._vertex)
    end)

    it("waits for the end of combat before adding pieces to a protected frame", function()
        local session, VCL, ns, env = boot()
        local frame, texture = blizzard(env)
        frame._protected = true
        session:setCombat(true)
        VCL.Paint(texture, { gradient = "pop/carnival" })
        assert.are.equal("HORIZONTAL", texture._gradient[1]) -- the two-color stand-in meanwhile
        assert.are.equal(1, ns.Combat.Pending())
        session:setCombat(false)
        assert.are.equal(0, ns.Combat.Pending())
        assert.is_nil(texture._gradient)
    end)

    it("in combat, drops an old canvas for the stand-in and draws a later simple gradient", function()
        local session, VCL, ns, env = boot()
        local frame, texture = blizzard(env)
        frame._protected = true
        local simple = { kind = "linear", stops = { "white", "black" } }
        VCL.Paint(texture, { gradient = simple })
        assert.are.equal("VERTICAL", texture._gradient[1])
        session:setCombat(true)
        VCL.Paint(texture, { gradient = "pop/carnival" })
        assert.are.equal("HORIZONTAL", texture._gradient[1])
        VCL.Paint(texture, { gradient = simple })
        assert.are.equal("VERTICAL", texture._gradient[1])
        session:setCombat(false)
        assert.are.equal("VERTICAL", texture._gradient[1])
        assert.are.equal(0, ns.Combat.Pending())
    end)

    it("in combat, hides a canvas drawn before combat while the stand-in shows", function()
        local session, VCL, _, env = boot()
        local frame, texture = blizzard(env)
        local made = trackTextures(frame)
        VCL.Paint(texture, { gradient = "pop/carnival" })
        assert.is_true(shownCount(made) > 1)
        frame._protected = true
        session:setCombat(true)
        VCL.Paint(texture, { gradient = "synthwave/black-hole" })
        assert.are.equal(0, shownCount(made))
        assert.are.equal("VERTICAL", texture._gradient[1])
        session:setCombat(false)
        assert.is_true(shownCount(made) > 1)
    end)

    it("queues a resize layout on a protected parent in combat", function()
        local session, VCL, ns, env = boot()
        local frame, texture = blizzard(env)
        local made = trackTextures(frame)
        VCL.Paint(texture, { gradient = "pop/carnival" })
        local before = #made
        local sizer = sizerOf(env, frame)
        frame._protected = true
        session:setCombat(true)
        frame:SetSize(400, 30)
        sizer._scripts.OnSizeChanged(sizer)
        sizer._scripts.OnSizeChanged(sizer)
        assert.are.equal(1, ns.Combat.Pending())
        assert.are.equal(before, #made)
        session:setCombat(false)
        assert.are.equal(0, ns.Combat.Pending())
        assert.are.same({}, session:errors())
    end)

    it("Unpaint after Paint, Paint restores the very first original", function()
        local _, VCL, _, env = boot()
        local _, texture = blizzard(env)
        VCL.Paint(texture, "$primary")
        VCL.Paint(texture, "$destructive")
        VCL.Unpaint(texture)
        assert.are.same({ 1, 0.8, 0, 1 }, texture._vertex)
    end)

    it("Unpaint hides every canvas piece", function()
        local _, VCL, _, env = boot()
        local frame, texture = blizzard(env)
        local made = trackTextures(frame)
        VCL.Paint(texture, { gradient = "synthwave/black-hole" })
        assert.is_true(shownCount(made) > 1)
        VCL.Unpaint(texture)
        assert.are.equal(0, shownCount(made))
    end)

    it("shows the two-color stand-in when the canvas would run past sublevel 7", function()
        local _, VCL, ns, env = boot()
        local frame, texture = blizzard(env)
        local made = trackTextures(frame)
        texture:SetDrawLayer("ARTWORK", 6)
        VCL.Paint(texture, { gradient = "synthwave/black-hole" }) -- sectors need 2 sublevels
        assert.are.equal(0, shownCount(made))
        assert.are.equal("VERTICAL", texture._gradient[1])
        assert.are.equal(7, ns.Gradient.LevelsNeeded(VCL.Gradient.Get("pop/aurora-dance"), "mesh"))
        texture:SetDrawLayer("ARTWORK", 1)
        VCL.Paint(texture, { gradient = "pop/aurora-dance" }) -- 7 layers need 2..8
        assert.are.equal(0, shownCount(made))
        texture:SetDrawLayer("ARTWORK", 0)
        VCL.Paint(texture, { gradient = "pop/aurora-dance" }) -- 1..7 fits
        assert.are.equal(7, shownCount(made))
        for _, t in ipairs(made) do
            if t._shown then
                assert.is_true(t._subLevel >= 1 and t._subLevel <= 7)
            end
        end
    end)
end)
