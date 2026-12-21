-- The Appearance page (Pages/Appearance.lua; window spec section 4.1, controls from build spec
-- select-and-swatch-picker.md sections 5 and 6; ADR-0088): the Colors section, four color rows
-- (Accent, Secondary, Tertiary, Background) with their swatch pickers, hex Inputs and Resets and
-- the status line; then the Motion section, the Reduce motion row moved from the old Motion page
-- (its specs, the Motion Sickness ones included, moved here from motion_spec.lua). The Mode row is
-- gone (the owner's request of 2026-12-19: the window header's Switch sets the mode). Settings
-- only since ADR-0088: the Buttons, Sizes, Text and Surfaces examples are on the Components page.

-- The color rows in the order the page shows them: the Style setting and the label.
local ROWS = {
    { key = "accent", label = "Accent" },
    { key = "secondary", label = "Secondary" },
    { key = "tertiary", label = "Tertiary" },
    { key = "surface", label = "Background" },
}
-- The colors block at the top of the body: four 54-unit rows, then the one-line status line.
local COLORS_HEIGHT = 232
-- The page frame below its 60-unit title and description (Core/Window.lua).
local PAGE_HEIGHT, HEADER_HEIGHT = 512, 60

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

-- The cell the selection glow is on, or nil (SwatchPicker's state.glow).
local function glowCell(picker)
    local glow = picker.vcl.glow
    return glow and glow.cell or nil
end

-- Wraps VCL.Glow.Start and Stop: calls.Start and calls.Stop list { args... } in order.
local function spyGlow(VCL)
    local calls = { Start = {}, Stop = {} }
    for _, name in ipairs({ "Start", "Stop" }) do
        local original = VCL.Glow[name]
        VCL.Glow[name] = function(...)
            local list = calls[name]
            list[#list + 1] = { ... }
            return original(...)
        end
    end
    return calls
end

local function clearCalls(calls)
    for _, list in pairs(calls) do
        for i = #list, 1, -1 do
            list[i] = nil
        end
    end
end

-- A session with the glow spied on before the window opens at Appearance.
local function bootSpied()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    local calls = spyGlow(VCL)
    ns.Window.Open("appearance")
    return session, ns, VCL, ns.Window.Page("appearance"), calls
end

-- The Start calls on `cell`.
local function startsOn(calls, cell)
    local out = {}
    for _, call in ipairs(calls.Start) do
        if call[1] == cell then
            out[#out + 1] = call
        end
    end
    return out
end

local function status(page)
    return page.state.statusLine:GetProp("text")
end

describe("the Appearance page", function()
    it("registers as appearance, a settings page at order 10 with no controls band", function()
        local _, ns = boot()
        local spec = specOf(ns, "appearance")
        assert.is_not_nil(spec)
        assert.are.equal("settings", spec.group)
        assert.are.equal(10, spec.order)
        assert.are.equal(0, tonumber(spec.controlsHeight) or 0)
        assert.are.equal("Appearance", spec.title)
        assert.same({ { id = "colors", title = "Colors" }, { id = "motion", title = "Motion" } }, spec.sections)
        assert.are.equal(
            "Your colors, and whether VaultUI animates. Every change shows at once in every VaultUI window. "
                .. "The switch in the title bar sets light or dark mode.",
            spec.description
        )
    end)

    it("the body takes the page's full height below the header, with no band separator", function()
        local _, _, _, page = boot()
        local _, relative, _, x, y = page.body:GetPoint(1)
        assert.are.equal(page.frame, relative)
        assert.same({ 0, -HEADER_HEIGHT }, { x, y })
        assert.are.equal(PAGE_HEIGHT - HEADER_HEIGHT, page.body:GetHeight())
        assert.are.equal(0, page.controls:GetHeight())
    end)

    it("the colors sit in the scrolling body, under the Colors heading", function()
        local session, _, _, page = boot()
        local colors = page.state.colors
        assert.is_not_nil(colors)
        local heading = session.ns.VaultUI.WindowKit.SectionFrame(page.content, "colors")
        assert.is_not_nil(heading)
        assert.are.equal("Colors", heading:GetProp("text"))
        local _, headingParent, _, headingX, headingY = heading:GetPoint(1)
        assert.same({ page.content, 0, 0 }, { headingParent, headingX, headingY }, "the heading is first")
        local point, relative, relativePoint, x, y = colors:GetPoint(1)
        assert.same({ "TOPLEFT", page.content, "TOPLEFT", 0 }, { point, relative, relativePoint, x })
        assert.is_true(-y >= heading:GetStringHeight(), "below the heading")
        assert.are.equal(COLORS_HEIGHT, colors:GetHeight())
        for _, info in ipairs(ROWS) do
            local row = page.state.rows[info.key]
            for _, region in ipairs({ row.label, row.name, row.picker, row.input, row.reset }) do
                assert.are.equal(colors, region:GetParent(), info.key)
            end
        end
        assert.are.equal(colors, page.state.statusLine:GetParent())
        assert.is_nil(page.state.mode, "no Mode row")
        assert.is_nil(page.state.modeLabel, "no Mode label")
    end)

    it("has no examples and no glow break: the Motion row ends the content", function()
        local session, _, _, page = boot()
        assert.is_nil(page.state.colorsBreak)
        assert.is_nil(page.state.matrix)
        assert.is_nil(page.state.matrixHeads)
        assert.is_nil(page.state.samples)
        assert.is_nil(page.state.surfaces)
        local Kit = session.ns.VaultUI.WindowKit
        for _, id in ipairs({ "buttons", "sizes", "text", "surfaces" }) do
            assert.is_nil(Kit.SectionFrame(page.content, id), id)
        end
        -- The Motion heading sits below the colors; the row sits below the heading.
        local _, _, _, _, colorsY = page.state.colors:GetPoint(1)
        local heading = Kit.SectionFrame(page.content, "motion")
        assert.are.equal("Motion", heading:GetProp("text"))
        local _, _, _, _, headingY = heading:GetPoint(1)
        assert.is_true(-headingY >= -colorsY + COLORS_HEIGHT)
        local row = page.state.motionRow
        local _, relative, _, rowX, rowY = row:GetPoint(1)
        assert.are.equal(page.content, relative)
        assert.are.equal(0, rowX)
        assert.is_true(-rowY > -headingY)
        assert.are.equal(32, row:GetHeight())
        assert.are.equal(-rowY + 32, page.content:GetHeight())
        assert.are.equal(row, page.state.switch:GetParent())
        assert.are.equal(row, page.state.switchCaption:GetParent())
        assert.are.equal(row, page.state.followButton:GetParent())
        assert.same({}, session:errors())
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
        assert.are.equal("Azure", page.state.rows.accent.name:GetProp("text"))
        assert.are.equal("Neutral", page.state.rows.surface.name:GetProp("text"))
        assert.are.equal("azure", page.state.rows.accent.picker:GetSelected())
        assert.are.equal("neutral", page.state.rows.surface.picker:GetSelected())
        assert.are.equal("Strawberry", page.state.rows.secondary.name:GetProp("text"))
        assert.are.equal("Purple", page.state.rows.tertiary.name:GetProp("text"))
        assert.are.equal("strawberry", page.state.rows.secondary.picker:GetSelected())
        assert.are.equal("purple", page.state.rows.tertiary.picker:GetSelected())
    end)

    it("shows four color rows, Accent, Secondary, Tertiary and Background, 54 apart, then the status", function()
        local _, _, _, page = boot()
        local colors = page.state.colors
        for i, info in ipairs(ROWS) do
            local row = page.state.rows[info.key]
            assert.is_not_nil(row, info.key)
            assert.are.equal(info.label, row.label:GetProp("text"))
            local _, relative, _, x, y = row.picker:GetPoint(1)
            assert.are.equal(colors, relative)
            assert.same({ 104, -(i - 1) * 54 }, { x, y }, info.key)
            local _, _, _, ix = row.input:GetPoint(1)
            local _, _, _, rx = row.reset:GetPoint(1)
            assert.same({ 468, 580 }, { ix, rx })
        end
        assert.are.equal(4, #page.state.order)
        for i, info in ipairs(ROWS) do
            assert.are.equal(info.key, page.state.order[i].key)
        end
        -- The player never reads "Surface" on this page.
        assert.are.equal("Background", page.state.rows.surface.label:GetProp("text"))
        -- The status line takes the Mode row's place, from the pickers' column to the column's end.
        local _, relative, _, statusX, statusY = page.state.statusLine:GetPoint(1)
        assert.are.equal(colors, relative)
        assert.same({ 104, -216 }, { statusX, statusY })
        assert.are.equal(548, page.state.statusLine:GetProp("width"))
    end)

    it("lays out the colors: nothing passes the 652-unit content column or y 232", function()
        local _, ns, _, page = boot()
        local colors = page.state.colors
        local right = ns.WindowKit.CONTENT_WIDTH
        assert.are.equal(652, right)
        local function check(region, width, height)
            local point, relative, relativePoint, x, y = region:GetPoint(1)
            assert.are.equal(colors, relative)
            assert.are.equal("TOPLEFT", relativePoint)
            local w = width or region:GetWidth()
            local h = height or region:GetHeight()
            local left = x
            local top = -y
            if point == "LEFT" then
                top = top - h / 2
            end
            assert.is_true(left >= 0 and left + w <= right, "x " .. tostring(left) .. " + " .. tostring(w))
            assert.is_true(top >= 0 and top + h <= COLORS_HEIGHT, "y " .. tostring(top) .. " + " .. tostring(h))
        end
        for _, info in ipairs(ROWS) do
            local row = page.state.rows[info.key]
            assert.same({ 356, 44 }, { row.picker:GetWidth(), row.picker:GetHeight() })
            check(row.picker)
            check(row.input)
            check(row.reset, math.min(72, row.reset:GetWidth()))
            assert.is_true(row.reset:GetWidth() <= 72)
        end
        check(page.state.statusLine, 548, 16)
        -- Rows do not overlap: each starts below the last one's picker.
        for i = 2, #ROWS do
            local _, _, _, _, above = page.state.rows[ROWS[i - 1].key].picker:GetPoint(1)
            local _, _, _, _, below = page.state.rows[ROWS[i].key].picker:GetPoint(1)
            assert.is_true(-below >= -above + 44)
        end
    end)

    it("each picker has the 30 V2 families in order, each painted with its step 50", function()
        local session, _, VCL, page = boot()
        local names = families(VCL)
        assert.are.equal(30, #names)
        for _, info in ipairs(ROWS) do
            local cells = page.state.rows[info.key].picker.vcl.cells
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

    it("a swatch click sets the family, refreshes, and moves the selection glow", function()
        local session, ns, _, page = boot()
        local Style = ns.Modules.Style
        local row = page.state.rows.accent
        local azure = cellOf(row.picker, "azure")
        assert.are.equal(azure, glowCell(row.picker))
        assert.is_nil(outlineBox(row.picker), "the glow replaces the outline")
        click(session, cellOf(row.picker, "forest"))
        assert.are.equal("forest", Style.Get("accent"))
        assert.are.equal("forest", row.picker:GetSelected())
        assert.are.equal("Forest", row.name:GetProp("text"))
        assert.are.equal(cellOf(row.picker, "forest"), glowCell(row.picker))
        assert.is_nil(outlineBox(row.picker))
        click(session, cellOf(page.state.rows.surface.picker, "slate"))
        assert.are.equal("slate", Style.Get("surface"))
        assert.are.equal("slate", page.state.rows.surface.picker:GetSelected())
        -- A right click does nothing.
        session:script(cellOf(row.picker, "azure"), "OnClick", "RightButton")
        assert.are.equal("forest", Style.Get("accent"))
        assert.same({}, session:errors())
    end)

    it("the selection glow follows a change made elsewhere, like /vui accent", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.Set("accent", "forest")
        ns.Window.Refresh()
        local row = page.state.rows.accent
        assert.are.equal("forest", row.picker:GetSelected())
        assert.are.equal("Forest", row.name:GetProp("text"))
        assert.are.equal(cellOf(row.picker, "forest"), glowCell(row.picker))
        assert.same({}, session:errors())
    end)

    it("a hex value shows Custom #rrggbb, no glow or outline, and the hex in the Input", function()
        local session, ns, _, page = boot()
        local Style = ns.Modules.Style
        Style.Set("accent", "#ff8800")
        ns.Window.Refresh()
        local row = page.state.rows.accent
        assert.is_nil(row.picker:GetSelected())
        assert.is_nil(glowCell(row.picker))
        assert.is_nil(outlineBox(row.picker))
        assert.are.equal("#ff8800", row.input:GetValue())
        assert.are.equal("Custom " .. Style.Swatch("accent"), row.name:GetProp("text"))
        -- Back to a family: the Input empties and the glow returns.
        click(session, cellOf(row.picker, "teal"))
        assert.are.equal("", row.input:GetValue())
        assert.are.equal("teal", row.picker:GetSelected())
        assert.are.equal(cellOf(row.picker, "teal"), glowCell(row.picker))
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
        assert.are.equal("azure", ns.Modules.Style.Get("accent"))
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
        assert.are.equal("azure", ns.Modules.Style.Get("accent"))
        assert.are.equal("", status(page))
        assert.is_false(input:HasState("invalid"))
        assert.same({}, session:errors())
    end)

    it("submitting an unknown color shows the unknown-color text and keeps the accent", function()
        local session, ns, _, page = boot()
        local input = page.state.rows.accent.input
        session:type(input, "zinc")
        session:script(input, "OnEnterPressed")
        assert.are.equal("azure", ns.Modules.Style.Get("accent"))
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
        assert.are.equal("azure", Style.Get("accent"))
        assert.are.equal("neutral", Style.Get("surface"))
        assert.same({}, session:errors())
    end)

    -- The owner: "There is no need for the Mode setting. We provide that same feature in the window
    -- header." The page has no Mode row or label; the header's Switch changes the mode, and the page
    -- follows it on refresh.
    it("has no Mode row: the window header's Switch sets the mode and the page follows", function()
        local session, ns, VCL, page = boot()
        assert.is_nil(page.state.mode)
        assert.is_nil(page.state.modeLabel)
        local mode = ns.Window.ThemeBar().mode
        assert.is_true(mode:GetChecked())
        session:script(mode, "OnClick", "LeftButton")
        session:flush()
        assert.are.equal("light", ns.Modules.Style.Get("mode"))
        assert.are.equal("light", VCL.GetMode())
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

    it("the Secondary and Tertiary rows work like Accent: swatch, typing, Enter, invalid, Reset", function()
        local session, ns, _, page = boot()
        local Style = ns.Modules.Style
        for _, key in ipairs({ "secondary", "tertiary" }) do
            local row = page.state.rows[key]
            click(session, cellOf(row.picker, "teal"))
            assert.are.equal("teal", Style.Get(key))
            assert.are.equal("Teal", row.name:GetProp("text"))
            session:type(row.input, "forest")
            assert.are.equal("forest", Style.Get(key))
            session:type(row.input, "#336699")
            assert.are.equal("#336699", Style.Get(key))
            session:type(row.input, "#ff8")
            assert.are.equal("#336699", Style.Get(key))
            session:script(row.input, "OnEnterPressed")
            assert.are.equal("#ffff88", Style.Get(key))
            assert.are.equal("Custom " .. Style.Swatch(key), row.name:GetProp("text"))
            session:type(row.input, "zinc")
            session:script(row.input, "OnEnterPressed")
            assert.are.equal("#ffff88", Style.Get(key))
            assert.is_true(row.input:HasState("invalid"))
            assert.are.equal(Style.UnknownColorText("zinc"), status(page))
            session:type(row.input, "zin")
            assert.is_false(row.input:HasState("invalid"))
            assert.are.equal("", status(page))
            row.input:ClearFocus()
            click(session, row.reset)
            assert.are.equal(Style.DEFAULTS[key], Style.Get(key))
            assert.are.equal("outline-neutral", row.reset:GetProp("variant"))
        end
        -- Accent is untouched.
        assert.are.equal("azure", Style.Get("accent"))
        assert.same({}, session:errors())
    end)

    it("refresh leaves a focused Secondary or Tertiary Input alone", function()
        local _, ns, _, page = boot()
        for _, key in ipairs({ "secondary", "tertiary" }) do
            local input = page.state.rows[key].input
            input:SetFocus()
            input:SetValue("half typed")
            ns.Modules.Style.Set(key, "#123456")
            ns.Window.Refresh()
            assert.are.equal("half typed", input:GetValue())
            input:ClearFocus()
            ns.Window.Refresh()
            assert.are.equal("#123456", input:GetValue())
        end
    end)

    it("the Reset buttons are neutral actions", function()
        local _, _, _, page = boot()
        assert.are.equal("outline-neutral", page.state.rows.accent.reset:GetProp("variant"))
    end)

    it("the Switch saves reducedMotion", function()
        local session, ns, VCL, page = boot()
        click(session, page.state.switch)
        assert.is_true(ns.Modules.Style.Get("reducedMotion"))
        assert.is_true(VCL.Animate.IsReducedMotion())
        click(session, page.state.switch)
        assert.is_false(ns.Modules.Style.Get("reducedMotion"))
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.same({}, session:errors())
    end)

    it("disables the Switch and explains while the Style module is off", function()
        local _, ns, _, page = boot()
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        assert.is_true(page.state.switch:IsDisabled())
        assert.are.equal(
            "The Style module is turned off, so this setting cannot change.",
            page.state.switchCaption:GetProp("text")
        )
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

    it("with the Style module off, the pickers, Inputs, Resets and Reduce motion are disabled", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        for _, info in ipairs(ROWS) do
            local row = page.state.rows[info.key]
            assert.is_true(row.input:IsDisabled())
            assert.is_true(row.picker:IsDisabled())
            assert.is_true(row.picker:GetAlpha() < 1)
            assert.is_true(row.reset:IsDisabled())
        end
        -- A disabled swatch ignores clicks.
        click(session, cellOf(page.state.rows.accent.picker, "forest"))
        assert.are.equal("azure", ns.Modules.Style.Get("accent"))
        assert.are.equal("The Style module is turned off, so its colors cannot change.", status(page))
        -- A click that slips through is refused and explained the same way.
        page.state.rows.accent.reset:SetDisabled(false)
        click(session, page.state.rows.accent.reset)
        assert.are.equal("The Style module is turned off, so its colors cannot change.", status(page))
        assert.is_true(page.state.switch:IsDisabled())
        assert.is_false(page.state.followButton:IsShown())
        assert.same({}, session:errors())
    end)
end)

-- The owner's request of 2026-12-19: the selected swatch shows the Corner Lock glow instead of the
-- plain outline. Its color reads on the swatch it sits on; it stops when the selection moves, when
-- the page hides and when the window hides, and starts again on show. The outline stays as the
-- fallback when VCL.Glow is missing or Start fails.
describe("the Appearance page's selection glow", function()
    it("starts a Corner Lock glow on each selected swatch, with its own key and owner", function()
        local session, _, _, page, calls = bootSpied()
        for _, info in ipairs(ROWS) do
            local row = page.state.rows[info.key]
            local cell = glowCell(row.picker)
            assert.is_not_nil(cell, info.key)
            assert.are.equal(row.picker:GetSelected(), cell.vclName)
            local started = startsOn(calls, cell)
            assert.are.equal(1, #started, info.key)
            assert.are.equal("corner-lock", started[1][2])
            local opts = started[1][3]
            assert.are.equal("vaultui-swatch-selected", opts.key)
            assert.are.equal("VaultUI swatches", opts.owner)
            assert.is_true(opts.color == "$foreground" or opts.color == "$background", tostring(opts.color))
            assert.is_nil(outlineBox(row.picker), info.key .. ": no outline beside the glow")
        end
        assert.same({}, session:errors())
    end)

    it("stops the old glow when the selection moves, and leaves a steady selection alone", function()
        local session, ns, _, page, calls = bootSpied()
        local row = page.state.rows.accent
        local azure = cellOf(row.picker, "azure")
        clearCalls(calls)
        ns.Window.Refresh()
        assert.are.equal(0, #calls.Start, "a refresh with nothing changed starts nothing")
        assert.are.equal(0, #calls.Stop)
        click(session, cellOf(row.picker, "forest"))
        assert.same({ azure, "vaultui-swatch-selected" }, calls.Stop[1])
        local forest = cellOf(row.picker, "forest")
        assert.are.equal(1, #startsOn(calls, forest))
        assert.are.equal(forest, glowCell(row.picker))
        assert.same({}, session:errors())
    end)

    -- Review of 2026-12-19: a disabled control does not move. With the Style module off the
    -- pickers are disabled, so the selection shows as the still outline, not the Corner Lock glow.
    it("a disabled picker (Style module off) runs no glow: its selection shows as the outline", function()
        local session, ns, _, page, calls = bootSpied()
        clearCalls(calls)
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        assert.are.equal(0, #calls.Start, "no glow starts on a disabled picker")
        assert.are.equal(#ROWS, #calls.Stop, "each running glow stops")
        for _, info in ipairs(ROWS) do
            local picker = page.state.rows[info.key].picker
            assert.is_true(picker:IsDisabled())
            assert.is_nil(glowCell(picker), info.key)
            assert.is_not_nil(picker:GetSelected(), info.key .. " keeps its selection")
            assert.is_not_nil(outlineBox(picker), info.key .. " shows the outline")
        end
        clearCalls(calls)
        ns.Window.Refresh()
        assert.are.equal(0, #calls.Start, "a refresh while disabled starts nothing")
        -- Enabled again (as SetDisabled(false) does when the module turns back on): the glow returns.
        local picker = page.state.rows.accent.picker
        picker:SetDisabled(false)
        assert.are.equal(1, #calls.Start)
        assert.is_not_nil(glowCell(picker))
        assert.is_nil(outlineBox(picker))
        assert.same({}, session:errors())
    end)

    it("a hex color selects no swatch: its glow stops and none starts", function()
        local session, ns, _, page, calls = bootSpied()
        local row = page.state.rows.secondary
        local before = glowCell(row.picker)
        clearCalls(calls)
        ns.Modules.Style.Set("secondary", "#ff8800")
        ns.Window.Refresh()
        assert.same({ before, "vaultui-swatch-selected" }, calls.Stop[1])
        assert.are.equal(0, #calls.Start)
        assert.is_nil(glowCell(row.picker))
        assert.is_nil(outlineBox(row.picker))
        assert.same({}, session:errors())
    end)

    it("stops every glow when the page hides or the window hides, and starts them on show", function()
        local session, ns, _, page, calls = bootSpied()
        local cells = {}
        for _, info in ipairs(ROWS) do
            cells[info.key] = glowCell(page.state.rows[info.key].picker)
        end
        clearCalls(calls)
        ns.Window.ShowPage("about")
        assert.are.equal(#ROWS, #calls.Stop, "one Stop per picker as the page hides")
        for _, info in ipairs(ROWS) do
            assert.is_nil(glowCell(page.state.rows[info.key].picker))
        end
        clearCalls(calls)
        ns.Window.ShowPage("appearance")
        for _, info in ipairs(ROWS) do
            assert.are.equal(1, #startsOn(calls, cells[info.key]), info.key .. " starts again")
        end
        clearCalls(calls)
        ns.Window.Close()
        assert.are.equal(#ROWS, #calls.Stop, "the window hiding hides the page")
        clearCalls(calls)
        ns.Window.Open()
        assert.are.equal(#ROWS, #calls.Start)
        assert.same({}, session:errors())
    end)

    -- Corner Lock's brackets sit on the cell's edge, 1.5 units out (size 0.75): their strokes lie
    -- almost wholly on the page's $card around the cell, not on the cell. Every family's step 50 in
    -- both modes: the color reads at 3:1 on that $card (WCAG's non-text contrast), and it is the end
    -- that contrasts more with the card.
    it("colors the glow so it reads at 3:1 on the $card around every family's swatch in both modes", function()
        local session, ns, VCL, page, calls = bootSpied()
        local row = page.state.rows.tertiary
        local checked = 0
        for _, mode in ipairs({ "dark", "light" }) do
            ns.Modules.Style.Set("mode", mode)
            for _, family in ipairs(VCL.Palette.Families()) do
                clearCalls(calls)
                ns.Modules.Style.Set("tertiary", family.name)
                ns.Window.Refresh()
                local cell = cellOf(row.picker, family.name)
                assert.are.equal(cell, glowCell(row.picker), family.name)
                local started = startsOn(calls, cell)
                local color = started[#started] and started[#started][3].color or row.picker.vcl.glow.color
                local tokens = VCL.ResolveStyle(VCL.GetGlobalStyle(), "Surface", {}).tokens
                local cr, cg, cb = VCL.Color.Resolve("$card", tokens)
                local function onCardOf(ref)
                    local r, g, b = VCL.Color.Resolve(ref, tokens)
                    return VCL.Color.Contrast(r, g, b, cr, cg, cb)
                end
                local r, g, b = VCL.Color.Resolve(color, tokens)
                local onCard = VCL.Color.Contrast(r, g, b, cr, cg, cb)
                assert.is_true(onCard >= 3, family.name .. " " .. mode .. ": " .. color .. " at " .. onCard .. ":1")
                for _, other in ipairs({ "$foreground", "$background" }) do
                    assert.is_true(onCardOf(color) >= onCardOf(other), family.name .. " " .. mode)
                end
                checked = checked + 1
            end
        end
        assert.are.equal(#VCL.Palette.Families() * 2, checked)
        assert.same({}, session:errors())
    end)

    -- The library reads the color once at Start, so a mode change, which changes what $foreground
    -- resolves to, starts the glow again even though its reference is the same.
    it("a mode change starts the glow again in the new mode's color", function()
        local session, ns, VCL, page, calls = bootSpied()
        local row = page.state.rows.accent
        ns.Modules.Style.Set("accent", "wheat")
        ns.Modules.Style.Set("mode", "dark")
        ns.Window.Refresh()
        local dark = row.picker.vcl.glow.rgb
        clearCalls(calls)
        ns.Modules.Style.Set("mode", "light")
        ns.Window.Refresh()
        local light = row.picker.vcl.glow.rgb
        assert.are_not.same(dark, light)
        assert.are.equal("wheat", row.picker:GetSelected())
        local cell = cellOf(row.picker, "wheat")
        assert.are.equal(1, #startsOn(calls, cell))
        local tokens = VCL.ResolveStyle(VCL.GetGlobalStyle(), "Surface", {}).tokens
        local r, g, b = VCL.Color.Resolve(startsOn(calls, cell)[1][3].color, tokens)
        assert.same({ r, g, b }, light)
        assert.same({}, session:errors())
    end)

    -- The owner's report of 2026-12-19: "The glow is not displaying on the secondary and background
    -- colors that are selected" (it showed on Accent and Tertiary). The glow ran on all four; on
    -- strawberry and neutral it was colored $background, chosen against the cell's fill, while its
    -- brackets are drawn on the $card around the cell: 1.14:1 in dark mode, so it could not be seen.
    -- Every picker must show a running Corner Lock that reads on the $card, after each of these.
    it("all four pickers show a visible Corner Lock on their selection, whatever happened before", function()
        local session, ns, VCL, page, calls = bootSpied()
        local function check(how)
            local tokens = VCL.ResolveStyle(VCL.GetGlobalStyle(), "Surface", {}).tokens
            local cr, cg, cb = VCL.Color.Resolve("$card", tokens)
            for _, info in ipairs(ROWS) do
                local picker = page.state.rows[info.key].picker
                local name = ns.Modules.Style.Get(info.key)
                local cell = cellOf(picker, name)
                local label = how .. ", " .. info.key .. " " .. tostring(name)
                assert.are.equal(cell, glowCell(picker), label .. ": the glow is on the selection")
                assert.is_nil(outlineBox(picker), label .. ": no outline")
                -- Running: the last Start or Stop on that cell was a Start.
                local last
                for _, call in ipairs(calls.Start) do
                    if call[1] == cell then
                        last = call
                    end
                end
                assert.is_not_nil(last, label .. ": started")
                assert.are.equal("corner-lock", last[2], label)
                local r, g, b = VCL.Color.Resolve(last[3].color, tokens)
                local c = VCL.Color.Contrast(r, g, b, cr, cg, cb)
                assert.is_true(c >= 3, label .. ": " .. last[3].color .. " at " .. c .. ":1 on $card")
            end
        end
        for _, mode in ipairs({ "dark", "light" }) do
            ns.Modules.Style.Set("mode", mode)
            ns.Window.Refresh()
            check(mode .. " after Open")
            for _, info in ipairs(ROWS) do
                click(session, cellOf(page.state.rows[info.key].picker, "forest"))
                check(mode .. " after a pick in " .. info.key)
                click(session, page.state.rows[info.key].reset)
                check(mode .. " after a reset in " .. info.key)
            end
            ns.Window.Refresh()
            check(mode .. " after Refresh")
            ns.Window.ShowPage("fonts")
            ns.Window.ShowPage("appearance")
            check(mode .. " after the page hid and showed")
            ns.Window.Close()
            ns.Window.Open()
            check(mode .. " after the window hid and showed")
        end
        assert.same({}, session:errors())
    end)

    -- Under reduced motion VCL.Glow builds every glow as a still border-glow: the selection still
    -- shows, without movement. The page starts it again when reduced motion turns on or off.
    it("under reduced motion the selection still shows, as the library's still glow", function()
        local session, ns, VCL, page, calls = bootSpied()
        local row = page.state.rows.accent
        clearCalls(calls)
        ns.Modules.Style.Set("reducedMotion", true)
        ns.Window.Refresh()
        assert.is_true(VCL.Animate.IsReducedMotion())
        local cell = cellOf(row.picker, "azure")
        assert.are.equal(1, #startsOn(calls, cell), "started again, now still")
        assert.are.equal(cell, glowCell(row.picker))
        assert.is_true(row.picker.vcl.glow.still)
        assert.is_nil(outlineBox(row.picker))
        clearCalls(calls)
        ns.Modules.Style.Set("reducedMotion", false)
        ns.Window.Refresh()
        assert.are.equal(1, #startsOn(calls, cell), "and moving again")
        assert.is_false(row.picker.vcl.glow.still)
        assert.same({}, session:errors())
    end)

    it("falls back to the outline when VCL.Glow is missing", function()
        local session = Harness.new()
        session:boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultUI
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        local glow = VCL.Glow
        VCL.Glow = nil
        ns.Window.Open("appearance")
        local row = ns.Window.Page("appearance").state.rows.accent
        local azure = cellOf(row.picker, "azure")
        assert.is_nil(glowCell(row.picker))
        assert.same({ azure.vclX - 3, azure.vclY - 3, 26, 26 }, outlineBox(row.picker))
        click(session, cellOf(row.picker, "forest"))
        local forest = cellOf(row.picker, "forest")
        assert.same({ forest.vclX - 3, forest.vclY - 3, 26, 26 }, outlineBox(row.picker))
        VCL.Glow = glow
        assert.same({}, session:errors())
    end)

    it("falls back to the outline when Start refuses (nil) or raises (reported)", function()
        local session, _, VCL, page = bootSpied()
        local row = page.state.rows.accent
        local start = VCL.Glow.Start
        VCL.Glow.Start = function()
            return nil, "cap"
        end
        click(session, cellOf(row.picker, "forest"))
        local forest = cellOf(row.picker, "forest")
        assert.is_nil(glowCell(row.picker))
        assert.same({ forest.vclX - 3, forest.vclY - 3, 26, 26 }, outlineBox(row.picker))
        assert.same({}, session:errors())
        VCL.Glow.Start = function()
            error("glow broke")
        end
        click(session, cellOf(row.picker, "teal"))
        local teal = cellOf(row.picker, "teal")
        assert.is_nil(glowCell(row.picker))
        assert.same({ teal.vclX - 3, teal.vclY - 3, 26, 26 }, outlineBox(row.picker))
        assert.are.equal(1, #session:errors(), "the error is reported, not hidden")
        -- Once Start works again, the glow replaces the outline.
        VCL.Glow.Start = start
        click(session, cellOf(row.picker, "azure"))
        assert.are.equal(cellOf(row.picker, "azure"), glowCell(row.picker))
        assert.is_nil(outlineBox(row.picker))
    end)
end)

-- ADR-0056 (moved from the Motion page by ADR-0088): the Reduce motion Switch follows the game's Motion Sickness setting until the player
-- sets it; "Follow the game" goes back to following.
describe("the Appearance page's Reduce motion and the game's Motion Sickness setting", function()
    local KEEP, REDUCE = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
    local FOLLOWING = "Following the game's Motion Sickness setting."
    local PLAYER = "Animations end at once instead of playing."

    local function bootGame(sick)
        local session = Harness.new({ cvars = { [KEEP] = sick and "0" or "1", [REDUCE] = sick and "1" or "0" } })
        session:boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultUI
        ns.Window.Open("appearance")
        return session, ns, session.env.LibStub("VaultComponentsLib-1.0"), ns.Window.Page("appearance")
    end

    it("shows the game's value and says it follows the game, with no button", function()
        for _, sick in ipairs({ true, false }) do
            local session, _, VCL, page = bootGame(sick)
            assert.are.equal(sick, page.state.switch:GetChecked())
            assert.are.equal(sick, VCL.Animate.IsReducedMotion())
            assert.are.equal(FOLLOWING, page.state.switchCaption:GetProp("text"))
            assert.is_false(page.state.followButton:IsShown())
            assert.same({}, session:errors())
        end
    end)

    it("makes a Follow the game button, ghost and small, right of the caption", function()
        local session, _, _, page = bootGame(false)
        local button = page.state.followButton
        assert.are.equal("Follow the game", button.vcl.props.label)
        assert.are.equal("ghost", button.vcl.props.variant)
        assert.are.equal("sm", button.vcl.props.size)
        local point, relativeTo, relativePoint = button:GetPoint(1)
        assert.are.equal("LEFT", point)
        assert.are.equal(page.state.switchCaption, relativeTo)
        assert.are.equal("RIGHT", relativePoint)
        assert.same({}, session:errors())
    end)

    it("after a Switch click, the player's caption and the button show", function()
        local session, ns, VCL, page = bootGame(true)
        click(session, page.state.switch)
        assert.are.equal("player", ns.Modules.Style.ReducedMotionSource())
        assert.is_false(page.state.switch:GetChecked())
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.equal(PLAYER, page.state.switchCaption:GetProp("text"))
        assert.is_true(page.state.followButton:IsShown())
        -- The player's choice wins over the game's setting.
        session:setCVar(REDUCE, "1")
        assert.is_false(page.state.switch:GetChecked())
        assert.same({}, session:errors())
    end)

    it("Follow the game goes back to the game's value", function()
        local session, ns, VCL, page = bootGame(true)
        click(session, page.state.switch)
        click(session, page.state.followButton)
        assert.are.equal("game", ns.Modules.Style.ReducedMotionSource())
        assert.is_true(page.state.switch:GetChecked())
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.are.equal(FOLLOWING, page.state.switchCaption:GetProp("text"))
        assert.is_false(page.state.followButton:IsShown())
        assert.same({}, session:errors())
    end)

    it("a Motion Sickness change while the page is shown refreshes the Switch", function()
        local session, _, VCL, page = bootGame(false)
        session:setCVar(KEEP, "0")
        session:setCVar(REDUCE, "1")
        assert.is_true(page.state.switch:GetChecked())
        assert.is_true(VCL.Animate.IsReducedMotion())
        session:setCVar(REDUCE, "0")
        assert.is_false(page.state.switch:GetChecked())
        assert.same({}, session:errors())
    end)

    it("while the Style module is off, shows what the library does, not the CVars", function()
        local session, ns, VCL, page = bootGame(false)
        ns.Modules.Style.handle:Disable("test")
        -- The player ticks Motion Sickness while the module is off: the library keeps its value.
        session:setCVar(KEEP, "0")
        session:setCVar(REDUCE, "1")
        ns.Window.Refresh()
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.equal(VCL.Animate.IsReducedMotion(), page.state.switch:GetChecked())
        assert.same({}, session:errors())
    end)

    it("while the Style module is off, disables the Switch and hides the button", function()
        local session, ns, _, page = bootGame(true)
        click(session, page.state.switch)
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        assert.is_true(page.state.switch:IsDisabled())
        assert.is_false(page.state.followButton:IsShown())
        assert.are.equal(
            "The Style module is turned off, so this setting cannot change.",
            page.state.switchCaption:GetProp("text")
        )
        assert.same({}, session:errors())
    end)
end)
