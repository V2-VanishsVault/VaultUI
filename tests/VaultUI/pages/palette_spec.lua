-- The Palette page (Pages/Palette.lua; window spec section 4.4).

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    return session, ns, session.env.LibStub("VaultComponentsLib-1.0")
end

-- Boots, turns developer mode on and opens the page. Returns the page record too.
local function open()
    local session, ns, VCL = boot()
    ns.Window.SetDeveloperMode(true)
    ns.Window.Open("palette")
    return session, ns, VCL, ns.Window.Page("palette")
end

local function specOf(ns)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == "palette" then
            return spec
        end
    end
end

-- Gives the grid a place on screen and clicks at (dx, dy) from its top-left.
local function clickGrid(session, grid, dx, dy, button)
    grid.GetLeft = function()
        return 100
    end
    grid.GetTop = function()
        return 700
    end
    grid.GetEffectiveScale = function()
        return 1
    end
    session.world.cursor = { 100 + dx, 700 - dy }
    session:script(grid, "OnMouseUp", button or "LeftButton")
end

local function shown(regions)
    local n = 0
    for _, r in ipairs(regions) do
        if r:IsShown() then
            n = n + 1
        end
    end
    return n
end

describe("the Palette page", function()
    it("registers as a developer page, palette, order 110, with two control rows", function()
        local _, ns = boot()
        local spec = specOf(ns)
        assert.is_not_nil(spec)
        assert.are.equal("developer", spec.group)
        assert.are.equal(110, spec.order)
        assert.are.equal(74, spec.controlsHeight)
        assert.are.equal("function", type(spec.CellAt))
    end)

    it("builds and refreshes with no error in developer mode", function()
        local session, ns, _, page = open()
        assert.are.equal("palette", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        assert.same({}, session:errors())
    end)

    it("holds 30 rows of 19 cells colored from the palette", function()
        local session, _, VCL, page = open()
        local ui = page.state.ui
        assert.are.equal(570, #ui.cells)
        local families, steps = VCL.Palette.Families(), VCL.Palette.Steps()
        assert.are.equal(30, #families)
        assert.are.equal(19, #steps)
        -- Row 2, column 3.
        local cell = ui.cells[19 + 3]
        local r, g, b = VCL.Palette.Get(families[2].name .. "-" .. steps[3])
        assert.same({ r, g, b, 1 }, cell._color)
        assert.is_true(ui.grid:IsMouseEnabled())
        assert.same({}, session:errors())
    end)

    it("CellAt finds a cell's corners, and nil in the gaps and outside", function()
        local _, ns = boot()
        local CellAt = specOf(ns).CellAt
        local function cell(dx, dy)
            return { CellAt(dx, dy) }
        end
        assert.same({ 1, 1 }, cell(0, 0))
        assert.same({ 1, 1 }, cell(23.9, 15.9))
        assert.same({ 2, 1 }, cell(26, 0))
        assert.same({ 2, 2 }, cell(26, 18))
        assert.same({ 19, 30 }, cell(18 * 26, 29 * 18))
        assert.same({ 19, 30 }, cell(18 * 26 + 23, 29 * 18 + 15))
        assert.same({}, cell(24, 0)) -- the gap between columns
        assert.same({}, cell(25.5, 5))
        assert.same({}, cell(5, 16)) -- the gap between rows
        assert.same({}, cell(5, 17.5))
        assert.same({}, cell(-1, 5))
        assert.same({}, cell(5, -1))
        assert.same({}, cell(19 * 26, 5)) -- right of the grid
        assert.same({}, cell(5, 30 * 18)) -- below it
        assert.same({}, cell(nil, 5))
        assert.same({}, cell(0 / 0, 5)) -- NaN
        assert.same({}, cell(math.huge, 5))
    end)

    it("a click fills the inspector, shows the outline and enables the buttons", function()
        local session, _, VCL, page = open()
        local ui = page.state.ui
        assert.are.equal("Click a swatch to inspect it.", ui.inspector:GetText())
        assert.are.equal(0, shown(ui.outline))
        assert.is_true(ui.useAccent:GetProp("disabled"))
        assert.is_true(ui.useSecondary:GetProp("disabled"))
        assert.is_true(ui.useTertiary:GetProp("disabled"))
        assert.is_true(ui.useSurface:GetProp("disabled"))

        clickGrid(session, ui.grid, 2 * 26 + 5, 1 * 18 + 5)
        local family = VCL.Palette.Families()[2].name
        local ref = family .. "-" .. VCL.Palette.Steps()[3]
        local r, g, b = VCL.Palette.Get(ref)
        local expected = string.format(
            "%s: %s, contrast %.1f:1 with white, %.1f:1 with black",
            ref,
            VCL.Color.ToHex(r, g, b),
            VCL.Color.Contrast(r, g, b, 1, 1, 1),
            VCL.Color.Contrast(r, g, b, 0, 0, 0)
        )
        assert.are.equal(expected, ui.inspector:GetText())
        assert.are.equal(4, shown(ui.outline))
        local point = ui.outline[1]._points[1]
        assert.are.equal(2 * 26 - 1, point[4])
        assert.are.equal(-(18 - 1), point[5])
        assert.is_false(ui.useAccent:GetProp("disabled"))
        assert.is_false(ui.useSecondary:GetProp("disabled"))
        assert.is_false(ui.useTertiary:GetProp("disabled"))
        assert.is_false(ui.useSurface:GetProp("disabled"))

        -- Another cell moves the outline.
        clickGrid(session, ui.grid, 0, 0)
        point = ui.outline[1]._points[1]
        assert.are.equal(-1, point[4])
        assert.are.equal(1, point[5])
        assert.same({}, session:errors())
    end)

    it("ignores gaps, other buttons and a grid with no position", function()
        local session, _, _, page = open()
        local ui = page.state.ui
        clickGrid(session, ui.grid, 24.5, 3)
        assert.is_nil(page.state.selection)
        clickGrid(session, ui.grid, 3, 3, "RightButton")
        assert.is_nil(page.state.selection)
        ui.grid.GetLeft = function()
            return nil
        end
        session:script(ui.grid, "OnMouseUp", "LeftButton")
        assert.is_nil(page.state.selection)
        -- A secret position or scale is ignored too.
        ui.grid.GetLeft = function()
            return Harness.secret(100)
        end
        session:script(ui.grid, "OnMouseUp", "LeftButton")
        assert.is_nil(page.state.selection)
        ui.grid.GetLeft = function()
            return 100
        end
        ui.grid.GetEffectiveScale = function()
            return Harness.secret(1)
        end
        session:script(ui.grid, "OnMouseUp", "LeftButton")
        assert.is_nil(page.state.selection)
        assert.same({}, session:errors())
    end)

    -- The surface setting is shown to players as "Background"; its saved key stays "surface".
    it("labels the buttons accent, secondary, tertiary and background, in that order", function()
        local session, _, _, page = open()
        local ui = page.state.ui
        assert.are.equal("Use as accent", ui.useAccent:GetProp("label"))
        assert.are.equal("Use as secondary", ui.useSecondary:GetProp("label"))
        assert.are.equal("Use as tertiary", ui.useTertiary:GetProp("label"))
        assert.are.equal("Use as background", ui.useSurface:GetProp("label"))
        local function left(button)
            return button._points[1][4]
        end
        assert.is_true(left(ui.useAccent) < left(ui.useSecondary))
        assert.is_true(left(ui.useSecondary) < left(ui.useTertiary))
        assert.is_true(left(ui.useTertiary) < left(ui.useSurface))
        assert.same({}, session:errors())
    end)

    it("Use as accent, secondary, tertiary and background set the family", function()
        local session, ns, VCL, page = open()
        local ui = page.state.ui
        local refreshed = 0
        local refresh = ns.Window.Refresh
        ns.Window.Refresh = function(...)
            refreshed = refreshed + 1
            return refresh(...)
        end
        clickGrid(session, ui.grid, 5, 4 * 18 + 2)
        local family = VCL.Palette.Families()[5].name
        session:script(ui.useAccent, "OnClick", "LeftButton")
        assert.are.equal(family, ns.Modules.Style.Get("accent"))
        session:script(ui.useSecondary, "OnClick", "LeftButton")
        assert.are.equal(family, ns.Modules.Style.Get("secondary"))
        session:script(ui.useTertiary, "OnClick", "LeftButton")
        assert.are.equal(family, ns.Modules.Style.Get("tertiary"))
        session:script(ui.useSurface, "OnClick", "LeftButton")
        assert.are.equal(family, ns.Modules.Style.Get("surface"))
        assert.are.equal(4, refreshed, "each button refreshes the window")
        assert.same({}, session:errors())
    end)

    it("keeps the buttons disabled while the Style module is off", function()
        local session, ns, _, page = open()
        local ui = page.state.ui
        clickGrid(session, ui.grid, 5, 5)
        assert.is_false(ui.useAccent:GetProp("disabled"))
        ns.Modules.Style.IsOn = function()
            return false
        end
        ns.Window.Refresh()
        assert.is_true(ui.useAccent:GetProp("disabled"))
        assert.is_true(ui.useSecondary:GetProp("disabled"))
        assert.is_true(ui.useTertiary:GetProp("disabled"))
        assert.is_true(ui.useSurface:GetProp("disabled"))
        -- A click does nothing while the module is off.
        local before = ns.Modules.Style.Get("secondary")
        session:script(ui.useSecondary, "OnClick", "LeftButton")
        assert.are.equal(before, ns.Modules.Style.Get("secondary"))
        assert.same({}, session:errors())
    end)

    it("has one row per role, with hover and pressed swatches for the state roles", function()
        local session, ns, VCL, page = open()
        local ui = page.state.ui
        assert.are.equal(16, #ui.roles)
        local theme = ns.Modules.Style.Theme()
        local mode = VCL.GetMode() == "light" and "light" or "dark"
        assert.are.equal(string.format("Theme roles, %s mode", mode), ui.rolesHeading:GetPlainText())
        local byRole = {}
        for _, entry in ipairs(ui.roles) do
            byRole[entry.role] = entry
        end
        assert.are.equal("foreground", byRole.background.foreground)
        assert.are.equal("primary-foreground", byRole.primary.foreground)
        assert.are.equal(theme[mode].primary, byRole.primary.ref:GetText())
        local r1, g1, b1 = VCL.Palette.Get(theme[mode].primary)
        local r2, g2, b2 = VCL.Palette.Get(theme[mode]["primary-foreground"])
        assert.are.equal(
            string.format("%.1f:1", VCL.Color.Contrast(r1, g1, b1, r2, g2, b2)),
            byRole.primary.contrast:GetText()
        )
        assert.is_not_nil(byRole.primary.hover)
        assert.is_not_nil(byRole.primary.pressed)
        assert.is_not_nil(byRole.muted.hover)
        assert.is_nil(byRole.border.hover)
        assert.is_nil(byRole.ring.pressed)
        assert.same({}, session:errors())
    end)

    it("follows the mode on refresh", function()
        local session, ns, _, page = open()
        local ui = page.state.ui
        ns.Modules.Style.Set("mode", "light")
        ns.Window.Refresh()
        assert.are.equal("Theme roles, light mode", ui.rolesHeading:GetPlainText())
        ns.Modules.Style.Set("mode", "dark")
        ns.Window.Refresh()
        assert.are.equal("Theme roles, dark mode", ui.rolesHeading:GetPlainText())
        assert.same({}, session:errors())
    end)

    it("lists the adjustments for the current mode, or says there are none", function()
        local session, ns, VCL, page = open()
        local ui = page.state.ui
        local theme = ns.Modules.Style.Theme()
        local mode = VCL.GetMode() == "light" and "light" or "dark"
        local expected = {}
        for _, a in ipairs(theme.adjustments) do
            if a.mode == mode then
                local line = string.format(
                    "Rule %d: %s against %s, %s to %s (%.1f:1 to %.1f:1)",
                    a.rule,
                    a.role,
                    a.against,
                    a.from,
                    a.to,
                    a.before,
                    a.after
                )
                if a.passed == false then
                    line = line .. " (did not reach the target)"
                end
                expected[#expected + 1] = line
            end
        end
        if #expected == 0 then
            expected[1] = "No adjustments: every role passes as V2 defines it."
        end
        local got = {}
        for _, line in ipairs(ui.adjustmentLines) do
            assert.is_true(line:IsShown())
            got[#got + 1] = line:GetText()
        end
        assert.same(expected, got)

        -- With no adjustments: the one line, from the pool.
        local realTheme = ns.Modules.Style.Theme
        ns.Modules.Style.Theme = function()
            local t = realTheme()
            t.adjustments = {}
            return t
        end
        ns.Window.Refresh()
        assert.are.equal(1, #ui.adjustmentLines)
        assert.are.equal("No adjustments: every role passes as V2 defines it.", ui.adjustmentLines[1]:GetText())

        -- A failed adjustment says so.
        ns.Modules.Style.Theme = function()
            local t = realTheme()
            t.adjustments = {
                {
                    mode = mode,
                    rule = 2,
                    role = "muted-foreground",
                    against = "card",
                    from = "neutral-60",
                    to = "neutral-70",
                    before = 3.21,
                    after = 4.04,
                    passed = false,
                },
                { mode = mode == "dark" and "light" or "dark", rule = 1, role = "x", against = "y" },
            }
            return t
        end
        ns.Window.Refresh()
        assert.are.equal(1, #ui.adjustmentLines)
        assert.are.equal(
            "Rule 2: muted-foreground against card, neutral-60 to neutral-70 (3.2:1 to 4.0:1) (did not reach the target)",
            ui.adjustmentLines[1]:GetText()
        )
        assert.same({}, session:errors())
    end)
end)
