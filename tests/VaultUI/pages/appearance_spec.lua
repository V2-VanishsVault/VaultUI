-- The Appearance page (Pages/Appearance.lua; window spec section 4.1, controls from build spec
-- select-and-swatch-picker.md sections 5 and 6): the swatch pickers, the hex Inputs, Reset, the mode
-- tabs, the status line and the live preview.

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    ns.Window.Open("appearance")
    return session, ns, session.env.LibStub("VaultComponentsLib-1.0"), ns.Window.Page("appearance")
end

local function click(session, widget)
    session:script(widget, "OnClick", "LeftButton")
end

local function specOf(ns, id)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == id then
            return spec
        end
    end
    return nil
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t.vcl.item.value == value then
            return t
        end
    end
    return nil
end

local function families(VCL)
    local out = {}
    for i, family in ipairs(VCL.Palette.Families()) do
        out[i] = family.name
    end
    return out
end

local function cellOf(picker, name)
    for _, cell in ipairs(picker.vcl.cells) do
        if cell.vclName == name then
            return cell
        end
    end
    return nil
end

-- The outline's outer box as { left, top, width, height } from the picker's top-left, or nil.
local function outlineBox(picker)
    local top, left = picker.vcl.outline[1], picker.vcl.outline[3]
    if not top:IsShown() then
        return nil
    end
    local _, _, _, x, y = top:GetPoint(1)
    return { x, -y, top:GetWidth(), left:GetHeight() }
end

local function status(page)
    return page.state.statusLine:GetProp("text")
end

describe("the Appearance page", function()
    it("registers as appearance, a settings page at order 10 with a 140-tall controls band", function()
        local _, ns = boot()
        local spec = specOf(ns, "appearance")
        assert.is_not_nil(spec)
        assert.are.equal("settings", spec.group)
        assert.are.equal(10, spec.order)
        assert.are.equal(140, spec.controlsHeight)
        assert.are.equal("Appearance", spec.title)
    end)

    it("builds and refreshes with no error", function()
        local session, ns, _, page = boot()
        assert.are.equal("appearance", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        session:flush()
        assert.same({}, session:errors())
        -- A family leaves the Input empty: the picker and the name show it.
        assert.are.equal("", page.state.rows.accent.input:GetValue())
        assert.are.equal("", page.state.rows.surface.input:GetValue())
        assert.are.equal("Amber", page.state.rows.accent.name:GetProp("text"))
        assert.are.equal("Neutral", page.state.rows.surface.name:GetProp("text"))
        assert.are.equal("amber", page.state.rows.accent.picker:GetSelected())
        assert.are.equal("neutral", page.state.rows.surface.picker:GetSelected())
    end)

    it("lays out the band: nothing passes x 664 or y 140", function()
        local _, _, _, page = boot()
        local controls = page.controls
        local function check(region, width, height)
            local point, relative, relativePoint, x, y = region:GetPoint(1)
            assert.are.equal(controls, relative)
            assert.are.equal("TOPLEFT", relativePoint)
            local w = width or region:GetWidth()
            local h = height or region:GetHeight()
            local left = x
            local top = -y
            if point == "LEFT" then
                top = top - h / 2
            end
            assert.is_true(left >= 0 and left + w <= 664, "x " .. tostring(left) .. " + " .. tostring(w))
            assert.is_true(top >= 0 and top + h <= 140, "y " .. tostring(top) .. " + " .. tostring(h))
        end
        for _, key in ipairs({ "accent", "surface" }) do
            local row = page.state.rows[key]
            assert.same({ 356, 44 }, { row.picker:GetWidth(), row.picker:GetHeight() })
            check(row.picker)
            check(row.input)
            check(row.reset, math.min(72, row.reset:GetWidth()))
            assert.is_true(row.reset:GetWidth() <= 72)
        end
        check(page.state.mode, 160)
        check(page.state.statusLine, 384, 32)
    end)

    it("each picker has the 30 V2 families in order, each painted with its step 50", function()
        local session, _, VCL, page = boot()
        local names = families(VCL)
        assert.are.equal(30, #names)
        for _, key in ipairs({ "accent", "surface" }) do
            local cells = page.state.rows[key].picker.vcl.cells
            assert.are.equal(30, #cells)
            for i, cell in ipairs(cells) do
                assert.are.equal(names[i], cell.vclName)
                local r, g, b = VCL.Palette.Get(names[i] .. "-50")
                local color = cell.fill._color
                assert.same({ r, g, b, 1 }, { color[1], color[2], color[3], color[4] })
                assert.same({ 20, 20 }, { cell:GetWidth(), cell:GetHeight() })
            end
            -- 15 columns, 20-unit cells, 4-unit gaps.
            local _, _, _, x16, y16 = cells[16]:GetPoint(1)
            assert.same({ 0, -24 }, { x16, y16 })
            local _, _, _, x2 = cells[2]:GetPoint(1)
            assert.are.equal(24, x2)
        end
        assert.same({}, session:errors())
    end)

    it("a swatch click sets the family, refreshes, and moves the outline", function()
        local session, ns, _, page = boot()
        local Style = ns.Modules.Style
        local row = page.state.rows.accent
        local amber = cellOf(row.picker, "amber")
        assert.same({ amber.vclX - 3, amber.vclY - 3, 26, 26 }, outlineBox(row.picker))
        click(session, cellOf(row.picker, "forest"))
        assert.are.equal("forest", Style.Get("accent"))
        assert.are.equal("forest", row.picker:GetSelected())
        assert.are.equal("Forest", row.name:GetProp("text"))
        local cell = cellOf(row.picker, "forest")
        assert.same({ cell.vclX - 3, cell.vclY - 3, 26, 26 }, outlineBox(row.picker))
        click(session, cellOf(page.state.rows.surface.picker, "slate"))
        assert.are.equal("slate", Style.Get("surface"))
        assert.are.equal("slate", page.state.rows.surface.picker:GetSelected())
        -- A right click does nothing.
        session:script(cellOf(row.picker, "azure"), "OnClick", "RightButton")
        assert.are.equal("forest", Style.Get("accent"))
        assert.same({}, session:errors())
    end)

    it("the outline follows a change made elsewhere, like /vui accent", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.Set("accent", "azure")
        ns.Window.Refresh()
        local row = page.state.rows.accent
        assert.are.equal("azure", row.picker:GetSelected())
        assert.are.equal("Azure", row.name:GetProp("text"))
        local cell = cellOf(row.picker, "azure")
        assert.same({ cell.vclX - 3, cell.vclY - 3, 26, 26 }, outlineBox(row.picker))
        assert.same({}, session:errors())
    end)

    it("a hex value shows Custom #rrggbb, no outline, and the hex in the Input", function()
        local session, ns, _, page = boot()
        local Style = ns.Modules.Style
        Style.Set("accent", "#ff8800")
        ns.Window.Refresh()
        local row = page.state.rows.accent
        assert.is_nil(row.picker:GetSelected())
        assert.is_nil(outlineBox(row.picker))
        assert.are.equal("#ff8800", row.input:GetValue())
        assert.are.equal("Custom " .. Style.Swatch("accent"), row.name:GetProp("text"))
        -- Back to a family: the Input empties and the outline returns.
        click(session, cellOf(row.picker, "teal"))
        assert.are.equal("", row.input:GetValue())
        assert.are.equal("teal", row.picker:GetSelected())
        assert.same({}, session:errors())
    end)

    it("each swatch names its family in the GameTooltip", function()
        local session, _, _, page = boot()
        local cell = cellOf(page.state.rows.accent.picker, "forest")
        session:script(cell, "OnEnter")
        local tooltip = session.env.GameTooltip
        assert.is_true(tooltip:IsOwned(cell))
        assert.same({ "Forest" }, tooltip._lines)
        session:script(cell, "OnLeave")
        assert.is_false(tooltip:IsOwned(cell))
        assert.same({}, session:errors())
    end)

    it("typing a family name sets the accent at once", function()
        local session, ns, _, page = boot()
        session:type(page.state.rows.accent.input, "forest")
        assert.are.equal("forest", ns.Modules.Style.Get("accent"))
        assert.are.equal("Forest", page.state.rows.accent.name:GetProp("text"))
        assert.are.equal("forest", page.state.rows.accent.picker:GetSelected())
        assert.same({}, session:errors())
    end)

    it("typing a full hex sets the surface at once", function()
        local session, ns, _, page = boot()
        session:type(page.state.rows.surface.input, "#336699")
        assert.are.equal("#336699", ns.Modules.Style.Get("surface"))
        assert.same({}, session:errors())
    end)

    it("a three-digit hex changes nothing until Enter", function()
        local session, ns, _, page = boot()
        local input = page.state.rows.accent.input
        session:type(input, "#ff8")
        assert.are.equal("amber", ns.Modules.Style.Get("accent"))
        assert.are.equal("", status(page))
        session:script(input, "OnEnterPressed")
        assert.are.equal("#ffff88", ns.Modules.Style.Get("accent"))
        assert.is_false(input:HasFocus())
        assert.same({}, session:errors())
    end)

    it("an incomplete value changes nothing and shows no error", function()
        local session, ns, _, page = boot()
        local input = page.state.rows.accent.input
        session:type(input, "fore")
        session:type(input, "#ff88")
        assert.are.equal("amber", ns.Modules.Style.Get("accent"))
        assert.are.equal("", status(page))
        assert.is_false(input:HasState("invalid"))
        assert.same({}, session:errors())
    end)

    it("submitting an unknown color shows the unknown-color text and keeps the accent", function()
        local session, ns, _, page = boot()
        local input = page.state.rows.accent.input
        session:type(input, "zinc")
        session:script(input, "OnEnterPressed")
        assert.are.equal("amber", ns.Modules.Style.Get("accent"))
        assert.are.equal(ns.Modules.Style.UnknownColorText("zinc"), status(page))
        assert.is_true(input:HasState("invalid"))
        -- The next change clears the mark and the status line.
        session:type(input, "zin")
        assert.is_false(input:HasState("invalid"))
        assert.are.equal("", status(page))
        assert.same({}, session:errors())
    end)

    it("Reset sets the default color", function()
        local session, ns, _, page = boot()
        local Style = ns.Modules.Style
        Style.Set("accent", "forest")
        Style.Set("surface", "#123456")
        click(session, page.state.rows.accent.reset)
        click(session, page.state.rows.surface.reset)
        assert.are.equal("amber", Style.Get("accent"))
        assert.are.equal("neutral", Style.Get("surface"))
        assert.same({}, session:errors())
    end)

    it("the mode tabs set the mode, and refresh reads it again", function()
        local session, ns, VCL, page = boot()
        click(session, trigger(page.state.mode, "light"))
        assert.are.equal("light", ns.Modules.Style.Get("mode"))
        assert.are.equal("light", VCL.GetMode())
        VCL.SetMode("dark")
        ns.Window.Refresh()
        assert.are.equal("dark", page.state.mode:GetValue())
        assert.same({}, session:errors())
    end)

    it("refresh leaves a focused Input alone", function()
        local _, ns, _, page = boot()
        local input = page.state.rows.accent.input
        input:SetFocus()
        input:SetValue("half typed")
        ns.Modules.Style.Set("accent", "#123456")
        ns.Window.Refresh()
        assert.are.equal("half typed", input:GetValue())
        input:ClearFocus()
        ns.Window.Refresh()
        assert.are.equal("#123456", input:GetValue())
    end)

    it("draws the Button matrix: every variant in five columns with the documented forceStates", function()
        local _, ns, _, page = boot()
        local matrix = page.state.matrix
        local variants = ns.WindowKit.BUTTON_VARIANTS
        assert.are.equal(15, #variants)
        assert.are.equal(#variants * 5, #matrix)
        local forced = { false, "hover", "pressed", "focused", false }
        for row, variant in ipairs(variants) do
            for column = 1, 5 do
                local button = matrix[(row - 1) * 5 + column]
                assert.are.equal("Button", button.vcl.component)
                assert.are.equal(variant.value, button:GetProp("variant"))
                assert.are.equal(variant.short, button:GetProp("label"))
                assert.are.equal("md", button:GetProp("size"))
                assert.are.equal(100, button:GetProp("width"))
                local states = button:GetProp("forceStates")
                if forced[column] then
                    assert.same({ [forced[column]] = true }, states)
                else
                    assert.is_nil(states)
                end
                if column == 5 then
                    assert.is_true(button:IsDisabled())
                else
                    assert.is_false(button:IsDisabled())
                end
            end
        end
        -- The last column ends inside the 652-unit column.
        local last = matrix[5]
        local _, _, _, x = last:GetPoint(1)
        assert.is_true(x + 100 <= ns.WindowKit.CONTENT_WIDTH)
        -- The Reset buttons are neutral actions.
        assert.are.equal("outline-neutral", page.state.rows.accent.reset:GetProp("variant"))
    end)

    it("shows the text sizes with their font sizes", function()
        local _, _, VCL, page = boot()
        local style = VCL.GetGlobalStyle() or "Base"
        for _, size in ipairs({ "xs", "sm", "base", "lg", "xl", "2xl", "3xl", "4xl" }) do
            local px = VCL.ResolveStyle(style, "Text", { size = size }).tokens.fontSize[size]
            local text = page.state.samples[size]:GetProp("text")
            assert.are.equal(
                string.format("%s: %d units. The quick brown fox jumps over the lazy dog.", size, px),
                text
            )
        end
        assert.are.equal(4, #page.state.surfaces)
    end)

    it("a Set refused as off shows the explanation even while the module reads as on", function()
        local session, ns, _, page = boot()
        local Style = ns.Modules.Style
        local set = Style.Set
        Style.Set = function()
            return false, "off"
        end
        click(session, page.state.rows.accent.reset)
        Style.Set = set
        assert.is_true(Style.IsOn())
        assert.are.equal("The Style module is turned off, so its colors cannot change.", status(page))
        assert.same({}, session:errors())
    end)

    it("with the Style module off, the pickers, Inputs, Resets and tabs are disabled", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        for _, key in ipairs({ "accent", "surface" }) do
            local row = page.state.rows[key]
            assert.is_true(row.input:IsDisabled())
            assert.is_true(row.picker:IsDisabled())
            assert.is_true(row.picker:GetAlpha() < 1)
            assert.is_true(row.reset:IsDisabled())
        end
        -- A disabled swatch ignores clicks.
        click(session, cellOf(page.state.rows.accent.picker, "forest"))
        assert.are.equal("amber", ns.Modules.Style.Get("accent"))
        assert.is_true(page.state.mode:IsDisabled())
        assert.are.equal("The Style module is turned off, so its colors cannot change.", status(page))
        -- A click that slips through is refused and explained the same way.
        page.state.rows.accent.reset:SetDisabled(false)
        click(session, page.state.rows.accent.reset)
        assert.are.equal("The Style module is turned off, so its colors cannot change.", status(page))
        assert.same({}, session:errors())
    end)
end)
