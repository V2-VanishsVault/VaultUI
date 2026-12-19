-- The Gradients page (Pages/Gradients.lua; window spec section 4.6): packs, groups, the preview,
-- the strips, the check tiles and the theme gradients.

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

-- Boots, records VCL.Paint (region -> last spec) and VCL.Unpaint calls, lets `before(VCL)` change
-- the library first, turns developer mode on and opens the page.
local function open(before)
    local session, ns, VCL = boot()
    local painted, unpainted = {}, {}
    local paint, unpaint = VCL.Paint, VCL.Unpaint
    VCL.Paint = function(region, spec, opts)
        painted[region] = spec
        return paint(region, spec, opts)
    end
    VCL.Unpaint = function(region)
        unpainted[#unpainted + 1] = region
        painted[region] = nil
        return unpaint(region)
    end
    if before then
        before(VCL)
    end
    ns.Window.SetDeveloperMode(true)
    ns.Window.Open("gradients")
    return session, ns, VCL, ns.Window.Page("gradients"), painted, unpainted
end

local function specOf(ns)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == "gradients" then
            return spec
        end
    end
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t.vcl.item and t.vcl.item.value == value then
            return t
        end
    end
end

local function click(session, widget)
    session:script(widget, "OnClick", "LeftButton")
end

local function groupLine(VCL, pack, index)
    local groups = VCL.Gradient.Groups(pack)
    return string.format("%s (%d of %d)", groups[index].name, index, #groups)
end

describe("the Gradients page", function()
    it("registers as gradients, a developer page with order 130 and three control rows", function()
        local _, ns = boot()
        local spec = specOf(ns)
        assert.is_not_nil(spec)
        assert.are.equal("developer", spec.group)
        assert.are.equal(130, spec.order)
        assert.are.equal(116, spec.controlsHeight)
        assert.are.equal("Gradients", spec.title)
    end)

    it("builds and refreshes with no error in developer mode", function()
        local session, ns, _, page = open()
        assert.are.equal("gradients", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        assert.same({}, session:errors())
    end)

    it("lists the packs without class, with the short labels", function()
        local session, _, VCL, page = open()
        local short = {
            color = "Color",
            synthwave = "Synthwave",
            cyberpunk = "Cyberpunk",
            pastel = "Pastel",
            pop = "Pop",
            ["rare-earth"] = "Rare earth",
        }
        local expected = {}
        for _, pack in ipairs(VCL.Gradient.Packs()) do
            if pack.id ~= "class" then
                expected[#expected + 1] = { value = pack.id, label = short[pack.id] or pack.label }
            end
        end
        local items = page.state.packTabs:GetProp("items")
        assert.same(expected, items)
        assert.are.equal(expected[1].value, page.state.packTabs:GetValue())
        assert.same({}, session:errors())
    end)

    it("gives an unknown pack id its own label", function()
        local _, ns, VCL = boot()
        local packs = VCL.Gradient.Packs
        VCL.Gradient.Packs = function()
            local list = packs()
            list[#list + 1] = { id = "newpack", label = "New pack", count = 0 }
            return list
        end
        local items = specOf(ns).PackItems()
        assert.same({ value = "newpack", label = "New pack" }, items[#items])
    end)

    it("steps the groups with the arrows and wraps around", function()
        local session, _, VCL, page = open()
        local st = page.state
        local pack = st.pack
        local count = #VCL.Gradient.Groups(pack)
        assert.is_true(count > 1)
        assert.are.equal(groupLine(VCL, pack, 1), st.groupText:GetText())
        click(session, st.nextGroup)
        assert.are.equal(groupLine(VCL, pack, 2), st.groupText:GetText())
        click(session, st.previousGroup)
        click(session, st.previousGroup)
        assert.are.equal(groupLine(VCL, pack, count), st.groupText:GetText())
        click(session, st.nextGroup)
        assert.are.equal(groupLine(VCL, pack, 1), st.groupText:GetText())
        assert.same({}, session:errors())
    end)

    it("shows the group's strips, and a new pack starts at its first group", function()
        local session, _, VCL, page, painted = open()
        local st = page.state
        click(session, st.nextGroup)
        click(session, trigger(st.packTabs, "pop"))
        assert.are.equal("pop", st.pack)
        assert.are.equal(groupLine(VCL, "pop", 1), st.groupText:GetText())
        local ids = VCL.Gradient.List("pop", VCL.Gradient.Groups("pop")[1].name)
        assert.are.equal(math.min(6, #ids), st.stripCount)
        for i = 1, st.stripCount do
            local strip = st.strips.used[i]
            assert.are.equal(ids[i], strip.gradientId)
            assert.are.equal(ids[i], strip.idText:GetText())
            assert.are.equal(ids[i], painted[strip.texture])
            assert.are.equal(640, strip.texture:GetWidth())
            assert.are.equal(24, strip.texture:GetHeight())
        end
        assert.are.equal(ids[1], st.selected)
        assert.are.equal(ids[1], painted[st.preview])
        assert.same({}, session:errors())
    end)

    it("paints the preview with a strip's gradient when the strip is clicked", function()
        local session, _, VCL, page, painted = open()
        local st = page.state
        local strip = st.strips.used[3]
        assert.is_not_nil(strip)
        click(session, strip.button)
        local id = strip.gradientId
        assert.are.equal(id, st.selected)
        assert.are.equal(id, painted[st.preview])
        assert.are.equal(id, st.idText:GetText())
        assert.are.equal(
            "Technique: " .. tostring(VCL.Gradient.Technique(VCL.Gradient.Get(id))),
            st.techniqueText:GetText()
        )
        assert.same({}, session:errors())
    end)

    it("Unpaint returns the preview to plain white until the next selection", function()
        local session, _, _, page, painted, unpainted = open()
        local st = page.state
        click(session, st.unpaintButton)
        assert.are.equal(st.preview, unpainted[#unpainted])
        assert.is_nil(painted[st.preview])
        assert.are.equal("Unpainted: plain white, with no tint left.", st.techniqueText:GetText())
        click(session, st.strips.used[2].button)
        assert.are.equal(st.strips.used[2].gradientId, painted[st.preview])
        assert.is_not_nil(string.find(st.techniqueText:GetText(), "^Technique: "))
        assert.same({}, session:errors())
    end)

    it("resizes the preview with the Width and Height sliders", function()
        local session, _, _, page = open()
        local st = page.state
        assert.are.equal(400, st.preview:GetWidth())
        assert.are.equal(80, st.preview:GetHeight())
        session:drag(st.widthSlider.vcl.native, 560)
        session:drag(st.heightSlider.vcl.native, 120)
        assert.are.equal(560, st.preview:GetWidth())
        assert.are.equal(120, st.preview:GetHeight())
        assert.are.equal("560", st.widthValue:GetText())
        assert.are.equal("120", st.heightValue:GetText())
        session:drag(st.widthSlider.vcl.native, 2000)
        assert.are.equal(640, st.preview:GetWidth())
        assert.same({}, session:errors())
    end)

    it("draws every check tile, the sublevel-6 one at ARTWORK 6", function()
        local session, ns, _, page, painted = open()
        local st = page.state
        local checks = specOf(ns).CHECKS
        assert.are.equal(9, #checks)
        assert.are.equal(9, #st.checkTiles)
        for i, tile in ipairs(st.checkTiles) do
            assert.are.equal(checks[i].caption, tile.caption:GetText())
            assert.are.equal(checks[i].id or checks[i].paint, painted[tile.texture])
            assert.are.equal(200, tile.texture:GetWidth())
            assert.are.equal(50, tile.texture:GetHeight())
            local layer, sublevel = tile.texture:GetDrawLayer()
            assert.are.equal("ARTWORK", layer)
            if checks[i].sublevel then
                assert.are.equal(6, sublevel)
            else
                assert.are_not.equal(6, sublevel)
            end
        end
        assert.are.equal("$primary", painted[st.checkTiles[3].texture])
        assert.are.equal(6, select(2, st.checkTiles[7].texture:GetDrawLayer()))
        assert.are.equal("synthwave/black-hole", painted[st.checkTiles[7].texture])
        assert.same({}, session:errors())
    end)

    it("shows Not in this sampler for an id the sampler does not have", function()
        local session, _, _, page, painted = open(function(VCL)
            local has = VCL.Gradient.Has
            VCL.Gradient.Has = function(id)
                if id == "pop/carnival" then
                    return false
                end
                return has(id)
            end
        end)
        local tile = page.state.checkTiles[4]
        assert.are.equal("Not in this sampler: pop/carnival", tile.caption:GetText())
        assert.is_nil(painted[tile.texture])
        assert.is_false(tile.texture:IsShown())
        assert.same({}, session:errors())
    end)

    it("draws the theme gradients 6 per row, 96 x 40, named under each", function()
        local session, _, _, page, painted = open()
        local tiles = page.state.themeTiles
        local tokens = { "$primary", "$secondary", "$tertiary", "$accent", "$destructive", "$success", "$warning" }
        tokens[8] = "$info"
        local names = { "Primary", "Secondary", "Tertiary", "Accent", "Destructive", "Success", "Warning", "Info" }
        assert.are.equal(8, #tiles)
        for i, tile in ipairs(tiles) do
            assert.same({ gradient = tokens[i] }, painted[tile.texture])
            assert.are.equal(names[i], tile.label:GetText())
            assert.are.equal(96, tile.texture:GetWidth())
            assert.are.equal(40, tile.texture:GetHeight())
        end
        -- Cell 7 starts the second row: same x as cell 1, lower y.
        local _, _, _, x1, y1 = tiles[1].cell:GetPoint(1)
        local _, _, _, _, y6 = tiles[6].cell:GetPoint(1)
        local _, _, _, x7, y7 = tiles[7].cell:GetPoint(1)
        assert.are.equal(y1, y6)
        assert.are.equal(x1, x7)
        assert.is_true(y7 < y1)
        assert.same({}, session:errors())
    end)
end)
