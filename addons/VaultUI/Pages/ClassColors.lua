-- The Class colors page (developer; window spec section 4.7): each class color as the client
-- gives it, and the gradient derived from it.
--
-- LOCALIZED_CLASS_NAMES_MALE (Blizzard's table) and CUSTOM_CLASS_COLORS (another AddOn's) are only
-- read. The paints ("class:<file>", "class/<file>") repaint themselves when a class color
-- changes; refresh only updates the texts.
--
-- Internal (ADR-0034). Our own frames only: nothing here writes to a Blizzard frame or table.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L
local Kit = ns.WindowKit

local ROW_HEIGHT = 24
local ROW_WIDTH = 630
local NAME_WIDTH, FILE_WIDTH, CHIP_WIDTH, HEX_WIDTH, STRIP_WIDTH = 110, 90, 64, 64, 240

-- The source line's text.
local function sourceText()
    if type(CUSTOM_CLASS_COLORS) == "table" then
        return L["CUSTOM_CLASS_COLORS from another AddOn"]
    end
    return L["The game's class colors"]
end

-- The localized class name, or the file when the client has none we may read.
local function localizedName(file)
    local names = LOCALIZED_CLASS_NAMES_MALE
    if type(names) == "table" then
        local name = names[file]
        if type(name) == "string" and not VCL.Secrets.IsSecret(name) then
            return name
        end
    end
    return file
end

-- The player's class file, or nil when it cannot be read.
local function playerClass()
    local ok, _, file = pcall(UnitClass, "player")
    -- Secrecy first (ADR-0016): even comparing a secret with nil may raise an error.
    if not ok or VCL.Secrets.IsSecret(file) or type(file) ~= "string" then
        return nil
    end
    return file
end

local function hexFor(file)
    local r, g, b = VCL.ClassColor(file)
    if r == nil then
        return ""
    end
    return VCL.Color.ToHex(r, g, b)
end

local spec = {
    id = "classcolors",
    title = L["Class colors"],
    description = L["Each class color as the client gives it, and the gradient derived from it."],
    group = "developer",
    order = 140,
    controlsHeight = 32,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "your-class", title = L["Your class"] },
        { id = "every-class", title = L["Every class"] },
    },
}

local function buildYourClass(page, ui, stack)
    Kit.Section(stack, L["Your class"], nil, "your-class")
    local frame = CreateFrame("Frame", nil, page.content)
    frame:SetSize(ROW_WIDTH, ROW_HEIGHT)
    local row = Kit.Stack(frame, { direction = "horizontal", height = ROW_HEIGHT })
    ui.playerChip = Kit.Texture(frame, CHIP_WIDTH, ROW_HEIGHT)
    VCL.Paint(ui.playerChip, "class:player")
    row:Add(ui.playerChip, CHIP_WIDTH)
    ui.playerStrip = Kit.Texture(frame, STRIP_WIDTH, ROW_HEIGHT)
    VCL.Paint(ui.playerStrip, "class/player")
    row:Add(ui.playerStrip, STRIP_WIDTH)
    ui.playerName = VCL.Text(frame, { text = "", size = "base" })
    row:Add(ui.playerName, NAME_WIDTH)
    stack:Add(frame, ROW_HEIGHT)
end

local function buildEveryClass(page, ui, stack)
    Kit.Section(stack, L["Every class"], nil, "every-class")
    ui.rows = {}
    for _, file in ipairs(VCL.ClassFiles()) do
        local frame = CreateFrame("Frame", nil, page.content)
        frame:SetSize(ROW_WIDTH, ROW_HEIGHT)
        local row = Kit.Stack(frame, { direction = "horizontal", height = ROW_HEIGHT })
        local entry = { file = file, frame = frame }

        entry.name = VCL.Text(frame, { text = localizedName(file), size = "base", width = NAME_WIDTH, maxLines = 1 })
        row:Add(entry.name, NAME_WIDTH)
        entry.fileText = VCL.Text(frame, { text = file, size = "sm", tone = "muted", width = FILE_WIDTH, maxLines = 1 })
        row:Add(entry.fileText, FILE_WIDTH)
        entry.chip = Kit.Texture(frame, CHIP_WIDTH, ROW_HEIGHT)
        VCL.Paint(entry.chip, "class:" .. file)
        row:Add(entry.chip, CHIP_WIDTH)
        entry.hex = VCL.Text(frame, { text = "", size = "base", width = HEX_WIDTH, maxLines = 1 })
        row:Add(entry.hex, HEX_WIDTH)
        entry.strip = Kit.Texture(frame, STRIP_WIDTH, ROW_HEIGHT)
        VCL.Paint(entry.strip, "class/" .. file)
        row:Add(entry.strip, STRIP_WIDTH)
        entry.you = VCL.Text(frame, { text = "", size = "base" })
        row:Add(entry.you)

        stack:Add(frame, ROW_HEIGHT)
        ui.rows[#ui.rows + 1] = entry
    end
end

function spec.build(page)
    local ui = {}
    page.state.ui = ui

    local controls = Kit.ControlRow(page.controls, 1, L["Source"])
    ui.source = VCL.Text(page.controls, { text = sourceText(), size = "base" })
    controls:Add(ui.source)

    local stack = Kit.Stack(page.content, { width = Kit.CONTENT_WIDTH })
    buildYourClass(page, ui, stack)
    buildEveryClass(page, ui, stack)
    page.body:SetContentHeight(stack:Extent())
end

function spec.refresh(page)
    local ui = page.state.ui
    if not ui then
        return
    end
    ui.source:SetProps({ text = sourceText() })
    local player = playerClass()
    ui.playerName:SetProps({ text = player and localizedName(player) or "" })
    for _, entry in ipairs(ui.rows) do
        entry.hex:SetProps({ text = hexFor(entry.file) })
        entry.you:SetProps({ text = (player ~= nil and entry.file == player) and L["You"] or "" })
    end
end

ns.Window.AddPage(spec)
