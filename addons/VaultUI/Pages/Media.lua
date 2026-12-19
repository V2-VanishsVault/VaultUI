-- The Media page (window spec section 4.8): what LibSharedMedia offers, drawn or played: status
-- bars, backgrounds, borders, fonts and sounds. Developer page.
--
-- One row per name in VCL.Media.List(type), sorted without regard to case, at most MAX_ROWS.
-- Rows come from a pool and each row holds every kind of preview, showing the one its type needs,
-- so refresh creates no frames once the list has been as long. refresh lists again, since other
-- AddOns can register more media at any time.
--
-- The border preview is a frame made from BackdropTemplate (the one Blizzard template this
-- window uses, on a frame we create); SetBackdrop runs in pcall (probe P12). PlaySoundFile is not
-- in the API docs at the pin: it is checked with type() and called in pcall (probe P13).
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

local MAX_ROWS = 100
local ROW_HEIGHT = 40
local NAME_WIDTH = 220
local PREVIEW_X = 280
local OURS_X = NAME_WIDTH + 8
local OUR_PREFIX = string.lower("Interface\\AddOns\\VaultComponentsLib\\")
local DESCRIPTION =
    L["What LibSharedMedia offers: status bars, backgrounds, borders, fonts and sounds, drawn or played."]
local SAMPLE = "The quick brown fox jumps over the lazy dog 0123456789"

local TYPES = {
    { value = "statusbar", label = L["Status bars"] },
    { value = "background", label = L["Backgrounds"] },
    { value = "border", label = L["Borders"] },
    { value = "font", label = L["Fonts"] },
    { value = "sound", label = L["Sounds"] },
}

local function canPlay()
    return type(PlaySoundFile) == "function"
end

local function isOurs(path)
    return type(path) == "string" and string.sub(string.lower(path), 1, #OUR_PREFIX) == OUR_PREFIX
end

local function sortedNames(mediatype)
    local names = {}
    for i, name in ipairs(VCL.Media.List(mediatype)) do
        names[i] = name
    end
    table.sort(names, function(a, b)
        local la, lb = string.lower(tostring(a)), string.lower(tostring(b))
        if la ~= lb then
            return la < lb
        end
        return tostring(a) < tostring(b)
    end)
    return names
end

-- One pooled row: every preview kind, hidden until a type needs it.
local function createRow(page)
    local kit = page.kit
    local row = CreateFrame("Frame", nil, page.content)
    row:SetSize(kit.CONTENT_WIDTH, ROW_HEIGHT)

    row.nameText = VCL.Text(row, { text = "", size = "base", width = NAME_WIDTH, maxLines = 1 })
    row.nameText:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
    row.pathText = VCL.Text(row, { text = "", size = "sm", tone = "muted", width = NAME_WIDTH, maxLines = 1 })
    row.pathText:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -22)
    row.oursText = VCL.Text(row, { text = L["Ours"], size = "sm", tone = "muted" })
    row.oursText:SetPoint("LEFT", row, "LEFT", OURS_X, 0)

    row.statusbar = kit.Texture(row, 300, 16)
    row.statusbar:SetPoint("LEFT", row, "LEFT", PREVIEW_X, 0)
    row.background = kit.Texture(row, 120, 28)
    row.background:SetPoint("LEFT", row, "LEFT", PREVIEW_X, 0)

    row.border = CreateFrame("Frame", nil, row, "BackdropTemplate")
    row.border:SetSize(120, 28)
    row.border:SetPoint("LEFT", row, "LEFT", PREVIEW_X, 0)

    -- Held to the content width: a wide font's sample is cut off, never run under the scroll bar.
    row.font = row:CreateFontString(nil, "ARTWORK")
    row.font:SetPoint("LEFT", row, "LEFT", PREVIEW_X, 0)
    row.font:SetWidth(kit.CONTENT_WIDTH - PREVIEW_X)
    row.font:SetWordWrap(false)
    row.font:SetJustifyH("LEFT")

    row.failText = VCL.Text(row, { text = "", size = "base", tone = "muted" })
    row.failText:SetPoint("LEFT", row, "LEFT", PREVIEW_X, 0)

    row.play = VCL.Button(row, {
        label = L["Play"],
        variant = "neutral",
        size = "sm",
        disabled = not canPlay(),
        onClick = function()
            if canPlay() and row.mediaPath ~= nil then
                pcall(PlaySoundFile, row.mediaPath, "Master")
            end
        end,
    })
    row.play:SetPoint("LEFT", row, "LEFT", PREVIEW_X, 0)
    return row
end

local function showFailure(row, text)
    row.failText:SetProps({ text = text })
    row.failText:Show()
end

local function fillRow(row, mediatype, name)
    local path = VCL.Media.Fetch(mediatype, name)
    row.mediaPath = path
    row.nameText:SetProps({ text = tostring(name) })
    row.pathText:SetProps({ text = path ~= nil and tostring(path) or "" })
    row.oursText:SetShown(isOurs(path))

    row.statusbar:Hide()
    row.background:Hide()
    row.border:Hide()
    row.font:Hide()
    row.failText:Hide()
    row.play:Hide()

    if mediatype == "statusbar" then
        VCL.Paint(row.statusbar, { texture = path, color = "$primary" })
        row.statusbar:Show()
    elseif mediatype == "background" then
        VCL.Paint(row.background, { texture = path })
        row.background:Show()
    elseif mediatype == "border" then
        local border = row.border
        local ok = type(border.SetBackdrop) == "function"
            and pcall(border.SetBackdrop, border, { edgeFile = path, edgeSize = 12 })
        if ok then
            border:Show()
        else
            showFailure(row, L["could not draw"])
        end
    elseif mediatype == "font" then
        local font = row.font
        local ok, result = pcall(font.SetFont, font, path, 14, "")
        if ok and result ~= false then
            font:SetText(L[SAMPLE])
            font:Show()
        else
            showFailure(row, L["missing"])
        end
    elseif mediatype == "sound" then
        row.play:SetDisabled(not canPlay())
        row.play:Show()
    end
end

-- Lists the chosen type again: the registry lines, the rows and the "and %d more" line.
local function list(page)
    local s = page.state
    local stack = s.stack
    local mediatype = s.type
    stack:Reset()

    s.registryLine:SetProps({
        text = VCL.Media.HasShared() and L["Shared registry: LibSharedMedia-3.0"]
            or L["VaultComponentsLib's own list: no LibSharedMedia-3.0 found"],
    })
    stack:Add(s.registryLine, 16)

    local names = sortedNames(mediatype)
    local ours = 0
    for _, name in ipairs(names) do
        if isOurs(VCL.Media.Fetch(mediatype, name)) then
            ours = ours + 1
        end
    end
    s.countLine:SetProps({ text = string.format(L["%d entries, %d from VaultComponentsLib"], #names, ours) })
    stack:Add(s.countLine, 16)

    if mediatype == "sound" and not canPlay() then
        s.soundLine:Show()
        stack:Add(s.soundLine, 16)
    else
        s.soundLine:Hide()
    end

    s.pool:ReleaseAll()
    s.rows = {}
    for i = 1, math.min(#names, MAX_ROWS) do
        local row = s.pool:Acquire()
        fillRow(row, mediatype, names[i])
        row:Show()
        stack:Add(row, ROW_HEIGHT)
        s.rows[i] = row
    end

    if #names > MAX_ROWS then
        s.moreLine:SetProps({ text = string.format(L["and %d more"], #names - MAX_ROWS) })
        s.moreLine:Show()
        stack:Add(s.moreLine, 16)
    else
        s.moreLine:Hide()
    end

    page.body:SetContentHeight(stack:Extent())
end

local function build(page)
    local s = page.state
    local kit = page.kit
    local content = page.content
    s.type = s.type or "statusbar"

    local items = {}
    for i, entry in ipairs(TYPES) do
        items[i] = { value = entry.value, label = entry.label }
    end
    local row = kit.ControlRow(page.controls, 1, L["Type"])
    s.typeTabs = VCL.Tabs(page.controls, {
        variant = "segmented",
        size = "sm",
        items = items,
        value = s.type,
        onValueChange = function(_, details)
            if details and type(details.value) == "string" then
                s.type = details.value
                list(page)
            end
        end,
    })
    row:Add(s.typeTabs)

    s.stack = kit.Stack(content, { width = kit.CONTENT_WIDTH })
    s.registryLine = kit.Label(content, "")
    s.countLine = kit.Caption(content, "")
    s.soundLine = kit.Label(content, L["Sounds cannot play: this client has no PlaySoundFile."])
    s.moreLine = kit.Caption(content, "")
    s.pool = kit.Pool(function()
        return createRow(page)
    end)
end

ns.Window.AddPage({
    id = "media",
    title = L["Media"],
    description = DESCRIPTION,
    group = "developer",
    order = 150,
    controlsHeight = 32,
    build = build,
    refresh = list,
})
