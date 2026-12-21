-- The Palette page (developer; window spec section 4.4): every V2 palette color, the theme roles
-- the current settings make, and the changes the contrast rules made.
--
-- The family grid is one frame with mouse input holding 570 color textures (19 steps by 30
-- families). Palette colors do not depend on the theme, so the grid never repaints. A click reads
-- the cursor and finds the cell with spec.CellAt; there is no hover outline, since finding the
-- cell under a still pointer would need a check every frame.
--
-- Internal (ADR-0034). Our own frames only: nothing here writes to a Blizzard frame or table.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L
local Kit = ns.WindowKit

local CELL_WIDTH, CELL_HEIGHT, CELL_GAP = 24, 16, 2
local PITCH_X, PITCH_Y = CELL_WIDTH + CELL_GAP, CELL_HEIGHT + CELL_GAP
local FAMILY_LABEL_WIDTH = 100
local HEAD_HEIGHT = 16 -- the step heads above the grid

-- Rows of the theme role table.
local ROLES = {
    "background",
    "foreground",
    "card",
    "popover",
    "primary",
    "secondary",
    "tertiary",
    "muted",
    "accent",
    "destructive",
    "success",
    "warning",
    "info",
    "border",
    "input",
    "ring",
}
-- Roles with hover and pressed fills.
local STATE_ROLES = {
    primary = true,
    secondary = true,
    tertiary = true,
    accent = true,
    destructive = true,
    success = true,
    warning = true,
    info = true,
    muted = true,
}
local ROLE_NAME_WIDTH, ROLE_SWATCH_WIDTH, ROLE_REF_WIDTH, ROLE_CONTRAST_WIDTH = 100, 64, 120, 64
local STATE_SWATCH_WIDTH, ROLE_ROW_HEIGHT = 40, 24

local guard = ns.Errors.NewGuard("VaultUI page palette")

local function styleModule()
    return ns.Modules and ns.Modules.Style
end

local function styleOn()
    local Style = styleModule()
    return Style ~= nil and Style.IsOn() == true
end

-- The theme the settings make now (V2's default theme without the Style module).
local function currentTheme()
    local Style = styleModule()
    if Style then
        return Style.Theme()
    end
    return VCL.Theme()
end

local function currentMode()
    return VCL.GetMode() == "light" and "light" or "dark"
end

local function contrastText(refA, refB)
    local r1, g1, b1 = VCL.Palette.Get(refA)
    local r2, g2, b2 = VCL.Palette.Get(refB)
    if not r1 or not r2 then
        return ""
    end
    return string.format(L["%.1f:1"], VCL.Color.Contrast(r1, g1, b1, r2, g2, b2))
end

-- The page description's locale key (section 8), split only to fit the line length.
local DESCRIPTION = "The V2 Color Palette: 30 color families of 19 steps each, and the theme roles they make. "
    .. "Click a swatch to inspect it."

local spec = {
    id = "palette",
    title = L["Palette"],
    description = L[DESCRIPTION],
    group = "developer",
    order = 110,
    controlsHeight = 74,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "families", title = L["Families"] },
        { id = "theme-roles", title = L["Theme roles"] },
        { id = "adjustments", title = L["Adjustments"] },
    },
}

--- The grid cell at (dx, dy) units from the grid's top-left (dy downward): its column and row,
--- or nil in a gap or outside the grid. Pure; internal, for specs.
function spec.CellAt(dx, dy)
    -- dx ~= dx is true only for NaN.
    if type(dx) ~= "number" or type(dy) ~= "number" or dx ~= dx or dy ~= dy or dx < 0 or dy < 0 then
        return nil
    end
    local column = math.floor(dx / PITCH_X) + 1
    local row = math.floor(dy / PITCH_Y) + 1
    if column > #VCL.Palette.Steps() or row > #VCL.Palette.Families() then
        return nil
    end
    if dx % PITCH_X >= CELL_WIDTH or dy % PITCH_Y >= CELL_HEIGHT then
        return nil
    end
    return column, row
end

-- The "Use it" buttons: the Style module's color setting each one sets, in row order. The surface
-- setting keeps its saved key; players see it as "Background".
local USE_BUTTONS = {
    { field = "useAccent", key = "accent", label = L["Use as accent"] },
    { field = "useSecondary", key = "secondary", label = L["Use as secondary"] },
    { field = "useTertiary", key = "tertiary", label = L["Use as tertiary"] },
    { field = "useSurface", key = "surface", label = L["Use as background"] },
}

-- The inspector line, the outline and the "Use it" buttons, from page.state.selection.
local function showSelection(page)
    local state = page.state
    local selection = state.selection
    local ui = state.ui
    if not selection then
        ui.inspector:SetProps({ text = L["Click a swatch to inspect it."] })
        for _, edge in ipairs(ui.outline) do
            edge:Hide()
        end
    else
        local r, g, b = VCL.Palette.Get(selection.ref)
        if r then
            ui.inspector:SetProps({
                text = string.format(
                    L["%s: %s, contrast %.1f:1 with white, %.1f:1 with black"],
                    selection.ref,
                    VCL.Color.ToHex(r, g, b),
                    VCL.Color.Contrast(r, g, b, 1, 1, 1),
                    VCL.Color.Contrast(r, g, b, 0, 0, 0)
                ),
            })
        end
        local x = (selection.column - 1) * PITCH_X
        local y = (selection.row - 1) * PITCH_Y
        local top, bottom, left, right = ui.outline[1], ui.outline[2], ui.outline[3], ui.outline[4]
        local grid = ui.grid
        top:ClearAllPoints()
        top:SetPoint("TOPLEFT", grid, "TOPLEFT", x - 1, -(y - 1))
        bottom:ClearAllPoints()
        bottom:SetPoint("TOPLEFT", grid, "TOPLEFT", x - 1, -(y + CELL_HEIGHT))
        left:ClearAllPoints()
        left:SetPoint("TOPLEFT", grid, "TOPLEFT", x - 1, -(y - 1))
        right:ClearAllPoints()
        right:SetPoint("TOPLEFT", grid, "TOPLEFT", x + CELL_WIDTH, -(y - 1))
        for _, edge in ipairs(ui.outline) do
            edge:Show()
        end
    end
    local disabled = selection == nil or not styleOn()
    for _, button in ipairs(USE_BUTTONS) do
        ui[button.field]:SetProps({ disabled = disabled })
    end
end

local function select(page, column, row)
    local families = VCL.Palette.Families()
    local steps = VCL.Palette.Steps()
    local family, step = families[row], steps[column]
    if not family or not step then
        return
    end
    page.state.selection = {
        column = column,
        row = row,
        family = family.name,
        ref = family.name .. "-" .. step,
    }
    showSelection(page)
end

local function onGridMouseUp(page, grid, button)
    if button ~= "LeftButton" then
        return
    end
    local x, y = GetCursorPosition()
    local scale = grid:GetEffectiveScale()
    local left, top = grid:GetLeft(), grid:GetTop()
    -- Secrecy first (ADR-0016): even comparing a secret with nil raises an error.
    local Secrets = VCL.Secrets
    for _, value in ipairs({ x, y, scale, left, top }) do
        if Secrets.IsSecret(value) then
            return
        end
    end
    if type(x) ~= "number" or type(y) ~= "number" or type(scale) ~= "number" or scale == 0 then
        return
    end
    if type(left) ~= "number" or type(top) ~= "number" then
        return
    end
    x, y = x / scale, y / scale
    local column, row = spec.CellAt(x - left, top - y)
    if column then
        select(page, column, row)
    end
end

local function use(page, key)
    local selection = page.state.selection
    local Style = styleModule()
    if not selection or not Style or not Style.IsOn() then
        return
    end
    Style.Set(key, selection.family)
    ns.Window.Refresh()
end

local function buildControls(page, ui)
    local row1 = Kit.ControlRow(page.controls, 1, L["Selected"])
    ui.inspector = VCL.Text(page.controls, {
        text = L["Click a swatch to inspect it."],
        size = "base",
        width = Kit.CONTROLS_WIDTH,
        maxLines = 1,
    })
    row1:Add(ui.inspector, Kit.CONTROLS_WIDTH)

    local row2 = Kit.ControlRow(page.controls, 2, L["Use it"])
    for _, button in ipairs(USE_BUTTONS) do
        local key = button.key
        ui[button.field] = VCL.Button(page.controls, {
            label = button.label,
            variant = "neutral",
            size = "sm",
            disabled = true,
            onClick = function()
                use(page, key)
            end,
        })
        row2:Add(ui[button.field])
    end
end

-- Step heads, family labels and the grid, in one frame added to the column.
local function buildFamilies(page, ui, stack)
    Kit.Section(stack, L["Families"], nil, "families")
    local steps = VCL.Palette.Steps()
    local families = VCL.Palette.Families()
    local gridWidth = #steps * PITCH_X - CELL_GAP
    local gridHeight = #families * PITCH_Y - CELL_GAP
    local gridX = FAMILY_LABEL_WIDTH + Kit.GAP

    local holder = CreateFrame("Frame", nil, page.content)
    holder:SetSize(gridX + gridWidth, HEAD_HEIGHT + gridHeight)

    for column, step in ipairs(steps) do
        local head = VCL.Text(holder, {
            text = step,
            size = "sm",
            tone = "muted",
            align = "center",
            width = CELL_WIDTH,
            maxLines = 1,
        })
        head:SetPoint("TOPLEFT", holder, "TOPLEFT", gridX + (column - 1) * PITCH_X, 0)
    end

    local grid = CreateFrame("Frame", nil, holder)
    grid:SetSize(gridWidth, gridHeight)
    grid:SetPoint("TOPLEFT", holder, "TOPLEFT", gridX, -HEAD_HEIGHT)
    grid:EnableMouse(true)
    ui.grid = grid
    ui.cells = {}

    for row, family in ipairs(families) do
        local label = VCL.Text(holder, {
            text = family.label,
            size = "base",
            width = FAMILY_LABEL_WIDTH,
            maxLines = 1,
        })
        label:SetPoint("LEFT", holder, "TOPLEFT", 0, -(HEAD_HEIGHT + (row - 1) * PITCH_Y + CELL_HEIGHT / 2))
        for column, step in ipairs(steps) do
            local cell = grid:CreateTexture(nil, "ARTWORK")
            cell:SetSize(CELL_WIDTH, CELL_HEIGHT)
            cell:SetPoint("TOPLEFT", grid, "TOPLEFT", (column - 1) * PITCH_X, -((row - 1) * PITCH_Y))
            local r, g, b = VCL.Palette.Get(family.name .. "-" .. step)
            if r then
                cell:SetColorTexture(r, g, b, 1)
            end
            ui.cells[#ui.cells + 1] = cell
        end
    end

    -- The selection outline: top, bottom, left, right; 1 unit wide, in the gaps around the cell.
    ui.outline = {
        Kit.Texture(grid, PITCH_X, 1, "OVERLAY"),
        Kit.Texture(grid, PITCH_X, 1, "OVERLAY"),
        Kit.Texture(grid, 1, PITCH_Y, "OVERLAY"),
        Kit.Texture(grid, 1, PITCH_Y, "OVERLAY"),
    }
    for _, edge in ipairs(ui.outline) do
        VCL.Paint(edge, "$foreground")
        edge:Hide()
    end

    grid:SetScript("OnMouseUp", function(self, button)
        guard:Call(onGridMouseUp, page, self, button)
    end)

    stack:Add(holder, HEAD_HEIGHT + gridHeight)
end

-- One row per role: name, swatch with "Aa", palette reference, contrast, hover and pressed.
local function buildRoles(page, ui, stack, theme, mode)
    ui.rolesHeading = Kit.Section(stack, string.format(L["Theme roles, %s mode"], L[mode]), nil, "theme-roles")
    local map = theme[mode] or {}
    local stateX = ROLE_NAME_WIDTH + ROLE_SWATCH_WIDTH + ROLE_REF_WIDTH + ROLE_CONTRAST_WIDTH + 4 * Kit.GAP

    local heads = CreateFrame("Frame", nil, page.content)
    heads:SetSize(stateX + 2 * STATE_SWATCH_WIDTH + Kit.GAP, 12)
    local hover = VCL.Text(heads, { text = L["Hover"], size = "sm", tone = "muted" })
    hover:SetPoint("BOTTOMLEFT", heads, "BOTTOMLEFT", stateX, 0)
    local pressed = VCL.Text(heads, { text = L["Pressed"], size = "sm", tone = "muted" })
    pressed:SetPoint("BOTTOMLEFT", heads, "BOTTOMLEFT", stateX + STATE_SWATCH_WIDTH + Kit.GAP, 0)
    stack:Add(heads, 12)

    ui.roles = {}
    for _, role in ipairs(ROLES) do
        local foreground
        if role == "background" then
            foreground = "foreground"
        elseif map[role .. "-foreground"] ~= nil then
            foreground = role .. "-foreground"
        end
        local frame = CreateFrame("Frame", nil, page.content)
        frame:SetSize(stateX + 2 * STATE_SWATCH_WIDTH + Kit.GAP, ROLE_ROW_HEIGHT)
        local row = Kit.Stack(frame, { direction = "horizontal", height = ROLE_ROW_HEIGHT })
        local entry = { role = role, foreground = foreground, frame = frame }

        entry.name = VCL.Text(frame, { text = role, size = "base", width = ROLE_NAME_WIDTH, maxLines = 1 })
        row:Add(entry.name, ROLE_NAME_WIDTH)

        entry.swatch = Kit.Swatch(frame, "$" .. role, ROLE_SWATCH_WIDTH, ROLE_ROW_HEIGHT)
        row:Add(entry.swatch, ROLE_SWATCH_WIDTH)
        if foreground then
            entry.sample = VCL.Text(entry.swatch, {
                text = L["Aa"],
                size = "base",
                align = "center",
                width = ROLE_SWATCH_WIDTH,
                maxLines = 1,
                parts = { text = { color = "$" .. foreground } },
            })
            entry.sample:SetPoint("CENTER", entry.swatch, "CENTER", 0, 0)
        end

        entry.ref = VCL.Text(frame, {
            text = "",
            size = "sm",
            tone = "muted",
            width = ROLE_REF_WIDTH,
            maxLines = 1,
        })
        row:Add(entry.ref, ROLE_REF_WIDTH)

        entry.contrast = VCL.Text(frame, { text = "", size = "base", width = ROLE_CONTRAST_WIDTH, maxLines = 1 })
        row:Add(entry.contrast, ROLE_CONTRAST_WIDTH)

        if STATE_ROLES[role] then
            entry.hover = Kit.Swatch(frame, "$" .. role .. "-hover", STATE_SWATCH_WIDTH, ROLE_ROW_HEIGHT)
            row:Add(entry.hover, STATE_SWATCH_WIDTH)
            entry.pressed = Kit.Swatch(frame, "$" .. role .. "-pressed", STATE_SWATCH_WIDTH, ROLE_ROW_HEIGHT)
            row:Add(entry.pressed, STATE_SWATCH_WIDTH)
        end

        stack:Add(frame, ROLE_ROW_HEIGHT)
        ui.roles[#ui.roles + 1] = entry
    end
end

-- The role texts and the heading, for the current theme and mode.
local function refreshRoles(ui, theme, mode)
    ui.rolesHeading:SetProps({ text = string.format(L["Theme roles, %s mode"], L[mode]) })
    local map = theme[mode] or {}
    for _, entry in ipairs(ui.roles) do
        local ref = map[entry.role]
        entry.ref:SetProps({ text = type(ref) == "string" and ref or "" })
        local text = ""
        if entry.foreground and type(ref) == "string" and type(map[entry.foreground]) == "string" then
            text = contrastText(ref, map[entry.foreground])
        end
        entry.contrast:SetProps({ text = text })
    end
end

local function adjustmentLines(theme, mode)
    local lines = {}
    for _, a in ipairs(theme.adjustments or {}) do
        if a.mode == mode then
            local line = string.format(
                L["Rule %d: %s against %s, %s to %s (%.1f:1 to %.1f:1)"],
                a.rule,
                tostring(a.role),
                tostring(a.against),
                tostring(a.from),
                tostring(a.to),
                a.before or 0,
                a.after or 0
            )
            if a.passed == false then
                line = line .. L[" (did not reach the target)"]
            end
            lines[#lines + 1] = line
        end
    end
    if #lines == 0 then
        lines[1] = L["No adjustments: every role passes as V2 defines it."]
    end
    return lines
end

-- The adjustment lines, from the pool, below the rest of the column.
local function refreshAdjustments(page, ui, theme, mode)
    ui.adjustmentPool:ReleaseAll()
    local lines = ui.adjustmentStack
    lines:Reset()
    ui.adjustmentLines = {}
    for _, text in ipairs(adjustmentLines(theme, mode)) do
        local line = ui.adjustmentPool:Acquire()
        line:SetProps({ text = text })
        line:Show()
        lines:Add(line)
        ui.adjustmentLines[#ui.adjustmentLines + 1] = line
    end
    page.body:SetContentHeight(ui.adjustmentTop + lines:Extent())
end

function spec.build(page)
    local ui = {}
    page.state.ui = ui
    buildControls(page, ui)

    local theme, mode = currentTheme(), currentMode()
    local stack = Kit.Stack(page.content, { width = Kit.CONTENT_WIDTH })
    buildFamilies(page, ui, stack)
    buildRoles(page, ui, stack, theme, mode)
    Kit.Section(stack, L["Adjustments"], nil, "adjustments")

    ui.adjustmentTop = stack:Extent() + stack.gap
    ui.adjustmentStack = Kit.Stack(page.content, { y = ui.adjustmentTop, width = Kit.CONTENT_WIDTH })
    ui.adjustmentPool = Kit.Pool(function()
        return VCL.Text(page.content, { text = "", size = "base", width = Kit.CONTENT_WIDTH })
    end)

    refreshRoles(ui, theme, mode)
    refreshAdjustments(page, ui, theme, mode)
    showSelection(page)
end

function spec.refresh(page)
    local ui = page.state.ui
    if not ui then
        return
    end
    local theme, mode = currentTheme(), currentMode()
    refreshRoles(ui, theme, mode)
    refreshAdjustments(page, ui, theme, mode)
    showSelection(page)
end

ns.Window.AddPage(spec)
