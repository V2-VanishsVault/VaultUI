-- The Textures page (Pages/Textures.lua; window spec section 4.5): the library's textures, blend
-- modes, lighting, masks and shadows, with the fill and size controls; and (vcl-media spec section
-- 7.3, unit M11) pack textures listed under their pack's name, every tile with its LSM name.

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

-- Boots, records every VCL.Paint call (region -> last spec), turns developer mode on and opens
-- the page. `before(session, VCL)` runs before the page opens (to add texture packs).
local function open(before)
    local session, ns, VCL = boot()
    if before then
        before(session, VCL)
    end
    local painted = {}
    local paint = VCL.Paint
    VCL.Paint = function(region, spec, opts)
        painted[region] = spec
        return paint(region, spec, opts)
    end
    ns.Window.SetDeveloperMode(true)
    ns.Window.Open("textures")
    return session, ns, VCL, ns.Window.Page("textures"), painted
end

local function specOf(ns)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == "textures" then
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

local function choose(session, tabs, value)
    local t = trigger(tabs, value)
    assert.is_not_nil(t, "no trigger for " .. tostring(value))
    session:script(t, "OnClick", "LeftButton")
end

local function entries(VCL, kinds)
    local out = {}
    for _, entry in ipairs(VCL.TextureList()) do
        if entry.pack == nil and kinds[entry.kind] then
            out[#out + 1] = entry.name
        end
    end
    return out
end

local function tileNames(tiles)
    local out = {}
    for _, tile in ipairs(tiles) do
        out[#out + 1] = tile.entry.name
    end
    return out
end

describe("the Textures page", function()
    it("registers as textures, a developer page with order 120 and three control rows", function()
        local _, ns = boot()
        local spec = specOf(ns)
        assert.is_not_nil(spec)
        assert.are.equal("developer", spec.group)
        assert.are.equal(120, spec.order)
        assert.are.equal(116, spec.controlsHeight)
        assert.are.equal("Textures", spec.title)
    end)

    it("builds and refreshes with no error in developer mode", function()
        local session, ns, _, page = open()
        assert.are.equal("textures", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        assert.same({}, session:errors())
    end)

    it("has a tile for every fill, highlight and shade texture, and one for every mask", function()
        local session, _, VCL, page, painted = open()
        local st = page.state
        assert.same(entries(VCL, { fill = true, highlight = true, shade = true }), tileNames(st.fillTiles))
        assert.same(entries(VCL, { mask = true }), tileNames(st.maskTiles))
        assert.is_true(#st.fillTiles > 0)
        assert.is_true(#st.maskTiles > 0)
        for _, tile in ipairs(st.fillTiles) do
            local spec = painted[tile.texture]
            assert.same({ texture = tile.entry.name, color = "$primary", blend = tile.entry.blend }, spec)
        end
        for _, tile in ipairs(st.maskTiles) do
            assert.same({ texture = tile.entry.name, color = "$foreground" }, painted[tile.texture])
        end
        assert.same({}, session:errors())
    end)

    it("repaints the tiles and boxes when the fill changes", function()
        local session, _, _, page, painted = open()
        local st = page.state
        choose(session, st.fillTabs, "$destructive")
        assert.are.equal("$destructive", st.fill)
        for _, tile in ipairs(st.fillTiles) do
            assert.are.equal("$destructive", painted[tile.texture].color)
        end
        assert.are.equal("$destructive", st.blendBoxes[1]:GetProp("parts").root.bg)
        assert.are.equal("$destructive", st.blendBoxes[2]:GetProp("parts").root.bg)
        assert.are.equal("$destructive", st.lightingBoxes[3]:GetProp("parts").root.bg)
        assert.are.equal("azure-50", st.lightingBoxes[1]:GetProp("parts").root.bg)
        assert.are.equal("crimson-50", st.lightingBoxes[2]:GetProp("parts").root.bg)
        for _, box in ipairs(st.maskBoxes) do
            assert.are.equal("$destructive", box:GetProp("parts").root.bg)
        end
        assert.same({}, session:errors())
    end)

    it("changes the layers' resolved alpha with the layer alpha slider", function()
        local session, _, _, page = open()
        local st = page.state
        local Widget = session.ns.VaultComponentsLib.Widget
        local function alphaOf(box)
            return Widget.Resolve(box).parts.root.layers[1].alpha
        end
        assert.are.equal(1, alphaOf(st.blendBoxes[1]))
        session:drag(st.alphaSlider.vcl.native, 0.35)
        assert.are.equal(0.35, st.alpha)
        assert.are.equal(0.35, alphaOf(st.blendBoxes[1]))
        assert.are.equal(0.35, alphaOf(st.blendBoxes[2]))
        local layers = st.blendBoxes[1]:GetProp("parts").root.layers
        assert.same({ texture = "gloss", color = "azure-50", blend = "ADD", alpha = 0.35 }, layers[1])
        assert.same(
            { texture = "bevel-shade", blend = "MOD", alpha = 0.35 },
            st.blendBoxes[2]:GetProp("parts").root.layers[1]
        )
        assert.are.equal("0.35", st.alphaValue:GetText())
        assert.same({}, session:errors())
    end)

    it("draws the lighting boxes with gloss, bevel highlight and bevel shade", function()
        local session, _, _, page = open()
        for _, box in ipairs(page.state.lightingBoxes) do
            local layers = box:GetProp("parts").root.layers
            assert.are.equal(3, #layers)
            assert.same({ texture = "gloss", blend = "ADD", alpha = 0.25 }, layers[1])
            assert.are.equal("bevel-highlight", layers[2].texture)
            assert.are.equal("bevel-shade", layers[3].texture)
        end
        assert.same({}, session:errors())
    end)

    -- The owner: pure white bevels made the lit edges look washed out and not part of the object.
    -- The highlight is now a lighter tone of the box's own fill, the shade a darker tone of it
    -- (not black), both drawn with BLEND, so the edge moves toward a color of the object instead
    -- of adding white light. They are worked out from the mode's tokens, so they follow the mode.
    describe("the bevel tints", function()
        local function check(VCL, page, where)
            local Color = VCL.Color
            local tokens = VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Surface", { variant = "card" }).tokens
            local out = {}
            for i, box in ipairs(page.state.lightingBoxes) do
                local root = box:GetProp("parts").root
                local fr, fg, fb = Color.Resolve(root.bg, tokens)
                local hl, sh = root.layers[2], root.layers[3]
                local label = where .. " box " .. i .. " (" .. tostring(root.bg) .. ")"
                assert.are.equal("table", type(hl.color), label .. ": the highlight has its own tint")
                assert.are.equal("table", type(sh.color), label .. ": the shade has its own tint")
                local hr, hg, hb = Color.Resolve(hl.color)
                local sr, sg, sb = Color.Resolve(sh.color)
                assert.is_false(hr > 0.99 and hg > 0.99 and hb > 0.99, label .. ": the highlight is not white")
                assert.is_true(
                    Color.Luminance(hr, hg, hb) > Color.Luminance(fr, fg, fb),
                    label .. ": the highlight is lighter than the fill"
                )
                assert.is_true(math.max(sr, sg, sb) > 0.02, label .. ": the shade is not black")
                assert.is_true(
                    Color.Luminance(sr, sg, sb) < Color.Luminance(fr, fg, fb),
                    label .. ": the shade is darker than the fill"
                )
                assert.are.equal("BLEND", hl.blend, label)
                assert.are.equal("BLEND", sh.blend, label)
                assert.is_true(hl.alpha > 0 and hl.alpha < 1, label .. ": the highlight is softened")
                -- What the game draws: the layer textures' vertex colors.
                local painted = box.vcl.box.layers
                local hv, sv = painted[2]._vertex, painted[3]._vertex
                assert.is_false(hv[1] > 0.99 and hv[2] > 0.99 and hv[3] > 0.99, label .. ": drawn highlight not white")
                assert.is_true(math.abs(hv[1] - hr) < 1e-6 and math.abs(hv[3] - hb) < 1e-6, label .. ": drawn tint")
                assert.is_true(math.max(sv[1], sv[2], sv[3]) > 0.02, label .. ": drawn shade not black")
                out[i] = { hl = { hr, hg, hb }, sh = { sr, sg, sb } }
            end
            return out
        end

        it("are a lighter and a darker tone of each box's fill, not white or black", function()
            local session, _, VCL, page = open()
            check(VCL, page, "default")
            assert.same({}, session:errors())
        end)

        it("follow the fill control", function()
            local session, _, VCL, page = open()
            local before = check(VCL, page, "primary")
            choose(session, page.state.fillTabs, "$destructive")
            local after = check(VCL, page, "destructive")
            assert.are_not.same(before[3].hl, after[3].hl)
            assert.are_not.same(before[3].sh, after[3].sh)
            assert.same(before[1], after[1], "the palette boxes keep their tints")
            assert.same({}, session:errors())
        end)

        it("follow a mode change", function()
            local session, ns, VCL, page = open()
            local seen = {}
            for _, mode in ipairs({ "dark", "light" }) do
                ns.Modules.Style.Set("mode", mode)
                ns.Window.Refresh()
                session:flush()
                assert.are.equal(mode, VCL.GetMode())
                seen[mode] = check(VCL, page, mode)
            end
            assert.are_not.same(seen.dark[3].hl, seen.light[3].hl, "the $primary highlight changes with the mode")
            assert.are_not.same(seen.dark[3].sh, seen.light[3].sh, "the $primary shade changes with the mode")
            assert.same({}, session:errors())
        end)

        it("hold for every fill choice in both modes", function()
            local session, ns, VCL, page = open()
            for _, mode in ipairs({ "light", "dark" }) do
                ns.Modules.Style.Set("mode", mode)
                ns.Window.Refresh()
                session:flush()
                for _, fill in ipairs({ "$primary", "$secondary", "$destructive", "$muted" }) do
                    choose(session, page.state.fillTabs, fill)
                    check(VCL, page, mode .. " " .. fill)
                end
            end
            assert.same({}, session:errors())
        end)
    end)

    it("masks muted boxes with no border, and the corners choice changes them", function()
        local session, _, _, page = open()
        local st = page.state
        local Widget = session.ns.VaultComponentsLib.Widget
        for _, box in ipairs(st.maskBoxes) do
            assert.are.equal("muted", box:GetProp("variant"))
            assert.is_true(box:GetProp("parts").root.mask)
            local border = Widget.Resolve(box).parts.root.border
            assert.is_true(border == nil or border == false or border.width == "none" or border.width == 0)
        end
        assert.are.equal("md", st.maskBoxes[1]:GetProp("parts").root.radius)
        assert.are.equal("full", st.maskBoxes[3]:GetProp("parts").root.radius)
        choose(session, st.cornersTabs, "xl")
        assert.are.equal("xl", st.maskBoxes[1]:GetProp("parts").root.radius)
        assert.are.equal("xl", st.maskBoxes[2]:GetProp("parts").root.radius)
        assert.are.equal("full", st.maskBoxes[3]:GetProp("parts").root.radius, "the pill stays a pill")
        assert.are.equal(120, st.maskBoxes[2]:GetWidth())
        assert.are.equal(32, st.maskBoxes[3]:GetHeight())
        assert.same({}, session:errors())
    end)

    it("changes the shadow on the box and the button, and None removes it", function()
        local session, _, _, page = open()
        local st = page.state
        assert.are.equal("surface", st.shadowBox:GetProp("parts").root.shadow)
        assert.are.equal("surface", st.shadowButton:GetProp("parts").root.shadow)
        choose(session, st.shadowTabs, "floating")
        assert.are.equal("floating", st.shadowBox:GetProp("parts").root.shadow)
        assert.are.equal("floating", st.shadowButton:GetProp("parts").root.shadow)
        choose(session, st.shadowTabs, "none")
        assert.is_false(st.shadowBox:GetProp("parts").root.shadow)
        assert.is_false(st.shadowButton:GetProp("parts").root.shadow)
        assert.same({}, session:errors())
    end)

    -- The owner's first in-game test: no difference between None, Surface and Floating. The
    -- shadow tokens were V2's dark blue at 18% and 24% in both modes, which left the dark
    -- background's luminance unchanged. Since ADR-0042 dark mode uses its $shadow color, so the
    -- stage is the mode's own background and every choice still shows on it.
    it("paints each shadow choice so it shows on the mode's own background, in dark and light mode", function()
        local session, ns, VCL, page = open()
        local st = page.state
        local stage = st.shadowBox:GetParent()
        assert.is_not_nil(stage.vcl, "the shadow box stands on a painted stage")
        local function luminance(r, g, b)
            local function lin(c)
                if c <= 0.04045 then
                    return c / 12.92
                end
                return ((c + 0.055) / 1.055) ^ 2.4
            end
            return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
        end
        for _, mode in ipairs({ "dark", "light" }) do
            ns.Modules.Style.Set("mode", mode)
            ns.Window.Refresh()
            session:flush()
            assert.are.equal(mode, VCL.GetMode())
            local behind = stage.vcl.box.fill._color
            local tokens = VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Surface", {}).tokens
            assert.are.same(
                { VCL.Color.Resolve("$background", tokens) },
                behind,
                mode .. ": the stage is the background"
            )
            local reach = {}
            for _, choice in ipairs({ "none", "surface", "floating" }) do
                choose(session, st.shadowTabs, choice)
                for _, widget in ipairs({ st.shadowBox, st.shadowButton }) do
                    local pieces = widget.vcl.box.shadow
                    local where = mode .. " " .. choice
                    if choice == "none" then
                        assert.is_true(pieces == nil or not pieces.TOPLEFT:IsShown(), where .. ": no shadow")
                    else
                        assert.is_true(pieces.TOPLEFT:IsShown(), where)
                        assert.is_true(pieces.BOTTOM:IsShown(), where)
                        -- The shadow at full strength over the stage takes at least a quarter of
                        -- its luminance (V2's blue in dark mode took none).
                        local c = pieces.TOPLEFT._vertex
                        local over = {}
                        for i = 1, 3 do
                            over[i] = behind[i] * (1 - c[4]) + c[i] * c[4]
                        end
                        local before = luminance(behind[1], behind[2], behind[3])
                        local after = luminance(over[1], over[2], over[3])
                        assert.is_true(after <= before * 0.75, where .. ": luminance " .. before .. " to " .. after)
                        if widget == st.shadowBox then
                            reach[choice] = pieces.TOPLEFT:GetWidth()
                        end
                    end
                end
            end
            assert.is_true(reach.floating > reach.surface, mode .. ": Floating reaches further than Surface")
        end
        assert.same({}, session:errors())
    end)

    it("keeps room for the floating shadow inside the stage as the box grows", function()
        local session, _, _, page = open()
        local st = page.state
        assert.are.equal(64 + 64, st.shadowStage:GetHeight())
        session:drag(st.heightSlider.vcl.native, 120)
        assert.are.equal(120 + 64, st.shadowStage:GetHeight())
        assert.same({}, session:errors())
    end)

    it("resizes the boxes with the size sliders, and Width stops at 208", function()
        local session, _, _, page = open()
        local st = page.state
        assert.are.equal(160, st.blendBoxes[1]:GetWidth())
        assert.are.equal(64, st.blendBoxes[1]:GetHeight())
        session:drag(st.widthSlider.vcl.native, 300)
        assert.are.equal(208, st.width)
        assert.are.equal("208", st.widthValue:GetText())
        session:drag(st.heightSlider.vcl.native, 100)
        assert.are.equal(100, st.height)
        assert.are.equal("100", st.heightValue:GetText())
        local boxes = { st.blendBoxes[1], st.blendBoxes[2], st.maskBoxes[1], st.shadowBox }
        for _, box in ipairs(st.lightingBoxes) do
            boxes[#boxes + 1] = box
        end
        for _, box in ipairs(boxes) do
            assert.are.equal(208, box:GetWidth())
            assert.are.equal(100, box:GetHeight())
        end
        assert.are.equal(120, st.maskBoxes[2]:GetWidth(), "the small boxes keep their size")
        session:drag(st.widthSlider.vcl.native, 10)
        assert.are.equal(60, st.width)
        assert.same({}, session:errors())
    end)
end)

-- Texture packs (vcl-media spec section 7.3).

local FOLDER = "Interface\\AddOns\\VaultUI_Media\\Textures"

-- Two packs in the shape VaultUI Media's generated manifest has, with kinds the library sections
-- also show (fill, mask), so a pack texture leaking into them would show.
local function addPacks(session, VCL)
    session.world.unknownFiles[FOLDER .. "\\rime.tga"] = true
    assert.is_true(VCL.Textures.AddPack({
        name = "VaultUI Media",
        version = "1.0.0",
        contract = "0.8",
        folder = FOLDER,
        manifest = {
            ["bar-flat"] = { width = 8, height = 64, kind = "bar", tile = true, lsm = { "statusbar" } },
            ["cloud-noise"] = { width = 128, height = 128, kind = "fill", tile = true, lsm = { "background" } },
            ["mask-hex"] = { width = 64, height = 64, kind = "mask" },
            ["rime"] = { width = 256, height = 32, kind = "highlight", tile = true, lsm = { "background" } },
        },
    }))
    assert.is_true(VCL.Textures.AddPack({
        name = "Another Pack",
        version = "0.1.0",
        contract = "0.8",
        folder = "Interface\\AddOns\\AnotherPack",
        manifest = {
            ["zz-glass"] = { width = 32, height = 32, kind = "fill", lsm = { "background" } },
        },
    }))
end

local function texts(page)
    local out = {}
    for _, item in ipairs(page.state.items) do
        -- A heading shows colored escapes; its words come from GetPlainText (since 2026-12-19).
        local ok, text = pcall(function()
            if item.region.GetPlainText and item.region:GetProp("variant") == "heading" then
                return item.region:GetPlainText()
            end
            return item.region:GetText()
        end)
        if ok then
            out[#out + 1] = text
        end
    end
    return out
end

local function contains(list, value)
    for _, v in ipairs(list) do
        if v == value then
            return true
        end
    end
    return false
end

describe("the Textures page's texture packs", function()
    it("lists each pack's textures under the pack's name, packs in name order", function()
        local session, _, _, page = open(addPacks)
        local st = page.state
        assert.are.equal(2, #st.packSections)
        assert.are.equal("Another Pack", st.packSections[1].name)
        assert.are.equal("VaultUI Media", st.packSections[2].name)
        assert.are.equal("Another Pack", st.packSections[1].heading:GetPlainText())
        assert.are.equal("VaultUI Media", st.packSections[2].heading:GetPlainText())
        assert.same({ "zz-glass" }, tileNames(st.packSections[1].tiles))
        assert.same({ "bar-flat", "cloud-noise", "mask-hex", "rime" }, tileNames(st.packSections[2].tiles))
        for _, tile in ipairs(st.packSections[2].tiles) do
            assert.are.equal("VaultUI Media", tile.entry.pack)
        end
        assert.is_false(contains(texts(page), "Texture packs"), "no empty-state section when packs are loaded")
        -- The section link "texture-packs" goes to the first pack's heading (sections_spec.lua).
        local kit = page.kit
        assert.are.equal(st.packSections[1].heading, kit.SectionFrame(page.content, "texture-packs"))
        assert.same({}, session:errors())
    end)

    it("keeps pack textures out of the library's own sections", function()
        local session, _, _, page = open(addPacks)
        local st = page.state
        for _, list in ipairs({ st.fillTiles, st.maskTiles }) do
            for _, tile in ipairs(list) do
                assert.is_nil(tile.entry.pack, tile.entry.name)
            end
        end
        assert.is_false(contains(tileNames(st.fillTiles), "cloud-noise"))
        assert.is_false(contains(tileNames(st.maskTiles), "mask-hex"))
        assert.is_true(#st.fillTiles > 0)
        assert.same({}, session:errors())
    end)

    it("shows each texture's LibSharedMedia name, or that it is not registered", function()
        local session, _, _, page = open(addPacks)
        local st = page.state
        local byName = {}
        for _, tile in ipairs(st.packTiles) do
            byName[tile.entry.name] = tile.lsm:GetText()
        end
        assert.are.equal("LSM: Vault Bar Flat", byName["bar-flat"])
        assert.are.equal("LSM: Vault Cloud Noise", byName["cloud-noise"])
        assert.are.equal("LSM: Vault Zz Glass", byName["zz-glass"])
        assert.are.equal("Not in LibSharedMedia", byName["mask-hex"], "masks have no LSM type")
        assert.are.equal("Not in LibSharedMedia", byName["rime"], "a file the client does not know is skipped")
        for _, tile in ipairs(st.fillTiles) do
            local expected = tile.entry.lsmName and ("LSM: " .. tile.entry.lsmName) or "Not in LibSharedMedia"
            assert.are.equal(expected, tile.lsm:GetText(), tile.entry.name)
        end
        assert.same({}, session:errors())
    end)

    it("paints pack tiles with the fill, masks in the foreground, and repaints them when the fill changes", function()
        local session, _, _, page, painted = open(addPacks)
        local st = page.state
        local function check(fill)
            for _, tile in ipairs(st.packTiles) do
                if tile.entry.kind == "mask" then
                    assert.same({ texture = tile.entry.name, color = "$foreground" }, painted[tile.texture])
                else
                    assert.same(
                        { texture = tile.entry.name, color = fill, blend = tile.entry.blend },
                        painted[tile.texture],
                        tile.entry.name
                    )
                end
            end
        end
        check("$primary")
        choose(session, st.fillTabs, "$secondary")
        check("$secondary")
        assert.same({}, session:errors())
    end)

    it("says when no texture pack is loaded", function()
        local session, _, _, page = open()
        assert.same({}, page.state.packSections)
        assert.same({}, page.state.packTiles)
        local shown = texts(page)
        assert.is_true(contains(shown, "Texture packs"))
        assert.is_true(contains(shown, "No texture pack is loaded. VaultUI Media adds one."))
        assert.same({}, session:errors())
    end)
end)
