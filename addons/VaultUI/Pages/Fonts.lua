-- The Font Manager page, id "fonts" (build spec vcl-media.md section 5.2, ADR-0047; titled "Font
-- Manager" since ADR-0088, the id and section ids unchanged). A settings page, right after
-- Appearance.
--
-- Controls band (2 rows, not saved, shared by every row of the list). ADR-0088 keeps it on this
-- settings page: the samples are how a player judges the fonts in the list before turning one off,
-- so the band is part of managing fonts, not a component example.
--   1. Preview  the sample text Input and the size Slider (10 to 24, default 14)
--   2. Outline  Tabs None, Outline, Thick; then the fixed numbers line
-- Body, laid out again on each refresh (rows and group headings come from pools):
--   Use for VaultUI   four dropdowns (VCL.Select: Body, Headings, Monospace, Condensed) listing
--                     ns.Fonts.Choices by group, each font's name drawn in that font, and a
--                     "Show all" Switch. A pick calls Style.Set (build spec
--                     select-and-swatch-picker.md section 7.2, ADR-0054).
--   the Korean and Chinese line (those clients only; it replaces the rows' tags)
--   the font list     one row per family by group, then other AddOns' fonts; a font that cannot
--                     be previewed says why in two lines (section 7.3)
--   the reload line   after any change on this page
-- There is no import of the player's own font files (ADR-0052).
--
-- Turning our family on or off goes through VCL.Fonts (VaultComponentsLibDB); hiding another
-- AddOn's font goes through ns.Fonts (VaultUIDB.global.fonts.hidden). Both then re-apply the
-- VaultUI style, so every widget repaints with the files the families resolve to now.
-- .luacheckrc does not list GetLocale yet (not this unit's file).
-- luacheck: read globals GetLocale
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

local DESCRIPTION = "The fonts VaultUI uses, and which fonts other AddOns can use. "
    .. "Turn a font off to hide it everywhere after a /reload."
local SAMPLE = "The quick brown fox jumps over the lazy dog"
local NUMBERS = "12,345  0:59  1lI|0O"
local RELOAD_TEXT = "VaultUI uses this at once. Other AddOns see the change after /reload."
local CJK_TEXT = "Your game language uses the game's own fonts. The fonts here cover Latin letters only."

local OUTLINES = {
    { value = "", label = "None" },
    { value = "OUTLINE", label = "Outline" },
    { value = "THICKOUTLINE", label = "Thick" },
}

local CHOOSERS = {
    { role = "sans", key = "fontSans", label = "Body" },
    { role = "display", key = "fontDisplay", label = "Headings" },
    { role = "mono", key = "fontMono", label = "Monospace" },
    { role = "condensed", key = "fontCondensed", label = "Condensed" },
}

local SELECT_X = 104
local SELECT_WIDTH = 320
local STATUS_WIDTH = 372

-- The two lines a row shows instead of its sample, by VCL.Fonts.Status (section 7.3).
local STATUS_LINES = {
    unknown = {
        "Not loaded yet: quit and restart the game",
        "The game finds new font files only when it starts.",
    },
    refused = {
        "The game could not read this font file",
        "The file is there, but the game would not load it as a font.",
    },
    disabled = { "Turned off", "Turn it on to preview it." },
    unusable = { "Not available in your game language", "Its letters do not cover your game language." },
    nofile = { "No font file", "Its AddOn gave this font a name but no file." },
}

local GROUPS = {
    { value = "clean", label = "Clean" },
    { value = "condensed", label = "Condensed" },
    { value = "mono", label = "Mono" },
    { value = "futuristic", label = "Futuristic" },
    { value = "fantasy", label = "Fantasy" },
    { value = "other", label = "From other AddOns" },
}

local CJK = { koKR = true, zhCN = true, zhTW = true }

local ROW_HEIGHT = 56
local NAME_WIDTH = 224
local SAMPLE_X = 232
local SWITCH_WIDTH = 40

local function isCJK()
    return CJK[GetLocale and GetLocale() or "enUS"] == true
end

local function styleModule()
    return ns.Modules and ns.Modules.Style
end

-- Something on the page changed what other AddOns see: show the reload line, re-apply the style
-- (a family's files changed) and refresh.
local function changed(page)
    page.state.changed = true
    local Style = styleModule()
    if Style then
        Style.Apply()
    end
    ns.Window.Refresh()
end

-- Sets a raw font string's font under pcall; on failure the game font. Returns true when the
-- requested font loaded.
local function setFont(fontString, path, size, flags)
    local ok, result = pcall(fontString.SetFont, fontString, path, size, flags)
    if ok and result ~= false then
        return true
    end
    pcall(fontString.SetFont, fontString, STANDARD_TEXT_FONT, size, flags)
    return false
end

local function sourceText(source)
    if source == "core" then
        return "VaultComponentsLib"
    end
    return tostring(source)
end

local function tagsText(family)
    if isCJK() then
        return ""
    end
    local tags = {}
    if not family.cyrillic then
        tags[#tags + 1] = L["No Russian letters"]
    end
    if family.headingsOnly then
        tags[#tags + 1] = L["Headings only"]
    end
    if family.command then
        tags[#tags + 1] = L["Has ⌘"]
    end
    return table.concat(tags, ", ")
end

local function createRow(page)
    local kit = page.kit
    local row = CreateFrame("Frame", nil, page.content)
    row:SetSize(kit.CONTENT_WIDTH, ROW_HEIGHT)

    row.nameText = VCL.Text(row, { text = "", size = "base", width = NAME_WIDTH, maxLines = 1 })
    row.nameText:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -2)
    row.sourceText = VCL.Text(row, { text = "", size = "sm", tone = "muted", width = NAME_WIDTH, maxLines = 1 })
    row.sourceText:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -20)
    row.tagsText = VCL.Text(row, { text = "", size = "sm", tone = "muted", width = NAME_WIDTH, maxLines = 1 })
    row.tagsText:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -36)

    local sampleWidth = kit.CONTENT_WIDTH - SAMPLE_X - SWITCH_WIDTH - kit.GAP
    row.sample = row:CreateFontString(nil, "ARTWORK")
    row.sample:SetPoint("TOPLEFT", row, "TOPLEFT", SAMPLE_X, -2)
    row.sample:SetWidth(sampleWidth)
    row.sample:SetWordWrap(false)
    row.sample:SetJustifyH("LEFT")
    row.numbers = row:CreateFontString(nil, "ARTWORK")
    row.numbers:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", SAMPLE_X, 4)
    row.numbers:SetWidth(sampleWidth)
    row.numbers:SetWordWrap(false)
    row.numbers:SetJustifyH("LEFT")

    row.statusText = VCL.Text(row, {
        text = "",
        size = "base",
        tone = "default",
        width = STATUS_WIDTH,
        maxLines = 1,
    })
    row.statusText:SetPoint("TOPLEFT", row, "TOPLEFT", SAMPLE_X, -12)
    row.statusHint = VCL.Text(row, {
        text = "",
        size = "base",
        tone = "muted",
        width = STATUS_WIDTH,
        maxLines = 1,
    })
    row.statusHint:SetPoint("TOPLEFT", row, "TOPLEFT", SAMPLE_X, -30)

    row.switch = VCL.Switch(row, {
        checked = false,
        onCheckedChange = function(_, details)
            local checked = details and details.checked == true
            if row.other then
                ns.Fonts.SetHidden(row.other, not checked)
            elseif row.familyKey then
                if checked then
                    VCL.Fonts.Enable(row.familyKey)
                else
                    VCL.Fonts.Disable(row.familyKey)
                end
            end
            changed(page)
        end,
    })
    row.switch:SetPoint("RIGHT", row, "RIGHT", 0, 0)

    return row
end

-- Draws the sample and the numbers line in `path`, or, when `status` names a case in
-- STATUS_LINES, that case's two lines instead. A font SetFont refuses here shows "refused".
local function drawSample(page, row, path, status)
    local s = page.state
    local size, flags = s.size, s.outline
    if path and not status then
        local loaded = setFont(row.sample, path, size, flags)
        setFont(row.numbers, path, size, flags)
        if not loaded then
            status = "refused"
        end
    else
        setFont(row.sample, STANDARD_TEXT_FONT, size, flags)
        setFont(row.numbers, STANDARD_TEXT_FONT, size, flags)
    end
    row.sample:SetText(s.sample)
    row.numbers:SetText(L[NUMBERS])
    local lines = status and STATUS_LINES[status]
    row.status = lines and status or nil
    row.failure = lines and L[lines[1]] or nil
    row.sample:SetShown(lines == nil)
    row.numbers:SetShown(lines == nil)
    row.statusText:SetProps({ text = lines and L[lines[1]] or "" })
    row.statusHint:SetProps({ text = lines and L[lines[2]] or "" })
    row.statusText:SetShown(lines ~= nil)
    row.statusHint:SetShown(lines ~= nil)
end

local function fillFamily(page, row, family)
    row.familyKey, row.other = family.key, nil
    row.nameText:SetProps({ text = family.label })
    row.sourceText:SetProps({ text = sourceText(family.source) })
    row.tagsText:SetProps({ text = tagsText(family) })
    row.switch:SetChecked(family.enabled == true)
    local status = VCL.Fonts.Status and VCL.Fonts.Status(family.key) or "ok"
    local path, _, ok = VCL.Fonts.Path(family.key)
    if status == "ok" and not ok then
        status = "refused"
    end
    drawSample(page, row, ok and path or nil, status ~= "ok" and status or nil)
end

local function fillOther(page, row, other)
    row.familyKey, row.other = nil, other.name
    row.nameText:SetProps({ text = other.name })
    row.sourceText:SetProps({ text = other.path ~= nil and tostring(other.path) or "" })
    row.tagsText:SetProps({ text = "" })
    row.switch:SetChecked(not other.hidden)
    local status
    if type(other.path) ~= "string" or other.path == "" then
        status = "nofile"
    elseif VCL.Fonts.Validate then
        local valid, reason = VCL.Fonts.Validate(other.path)
        if not valid then
            status = reason == "unknown" and "unknown" or "refused"
        end
    end
    drawSample(page, row, other.path, status)
end

local function choose(info, value)
    local Style = styleModule()
    if not Style or value == nil then
        return
    end
    Style.Set(info.key, value)
    ns.Window.Refresh()
end

-- The localized label of a Choices group key: the GROUPS label, else the key itself (a pack's own
-- group).
local function groupLabel(groupKey)
    if groupKey == nil then
        return nil
    end
    for _, group in ipairs(GROUPS) do
        if group.value == groupKey then
            return L[group.label]
        end
    end
    return L[tostring(groupKey)]
end

local function toOption(choice)
    return {
        value = choice.value,
        label = choice.label,
        font = choice.font,
        group = groupLabel(choice.groupKey),
    }
end

-- The font a current value that no choice list has is drawn in: an "lsm:" value goes through
-- Style.FontValue (the other AddOn's path, or "game"), never the raw key.
local function missingFont(current)
    local Style = styleModule()
    if Style and type(current) == "string" and string.sub(current, 1, 4) == "lsm:" then
        return Style.FontValue(current)
    end
    return current
end

-- A role's Select options from ns.Fonts.Choices. A current value the role's own list leaves out
-- but the full list (Show all) has, such as a family picked for another role or another AddOn's
-- font, is added as it is, enabled and in its real font: it is in use. Only a value in neither
-- list is added as a disabled "Not available" option, so the trigger can still name it.
local function selectOptions(info, showAll, current)
    local options = {}
    local found = false
    for i, choice in ipairs(ns.Fonts.Choices(info.role, showAll)) do
        options[i] = toOption(choice)
        if choice.value == current then
            found = true
        end
    end
    if current ~= nil and not found and not showAll then
        for _, choice in ipairs(ns.Fonts.Choices(info.role, true)) do
            if choice.value == current then
                options[#options + 1] = toOption(choice)
                found = true
                break
            end
        end
    end
    if current ~= nil and not found then
        options[#options + 1] = {
            value = current,
            label = ns.Fonts.Label(current),
            font = missingFont(current),
            disabled = true,
            group = L["Not available"],
        }
    end
    return options
end

local function buildChoosers(page)
    local kit = page.kit
    local s = page.state
    local block = CreateFrame("Frame", nil, page.content)
    block:SetSize(kit.CONTENT_WIDTH, 10)
    local stack = kit.Stack(block, { width = kit.CONTENT_WIDTH })
    kit.Section(stack, L["Use for VaultUI"], nil, "use")
    s.choosers = {}
    for _, info in ipairs(CHOOSERS) do
        local line = CreateFrame("Frame", nil, block)
        line:SetSize(kit.CONTENT_WIDTH, kit.ROW_HEIGHT)
        local label = kit.Label(line, L[info.label], kit.LABEL_WIDTH)
        label:SetPoint("LEFT", line, "LEFT", 0, 0)
        local chooser = { info = info, options = {} }
        chooser.select = VCL.Select(line, {
            width = SELECT_WIDTH,
            size = "md",
            maxVisible = 10,
            placeholder = L["Choose a font"],
            notLoadedText = L["(not loaded)"],
            onValueChange = function(_, details)
                choose(info, details and details.value)
            end,
        })
        chooser.select:SetPoint("LEFT", line, "LEFT", SELECT_X, 0)
        stack:Add(line, kit.ROW_HEIGHT)
        s.choosers[info.role] = chooser
    end
    s.showAll = false
    s.showAllSwitch = VCL.Switch(block, {
        checked = false,
        label = L["Show all"],
        onCheckedChange = function(_, details)
            s.showAll = details and details.checked == true
            ns.Window.Refresh()
        end,
    })
    stack:Add(s.showAllSwitch, 20)
    block:SetHeight(stack:Extent())
    s.choosersBlock = block
end

local function buildReload(page)
    local kit = page.kit
    local s = page.state
    local block = CreateFrame("Frame", nil, page.content)
    block:SetSize(kit.CONTENT_WIDTH, kit.ROW_HEIGHT)
    s.reloadText = VCL.Text(block, { text = L[RELOAD_TEXT], size = "base", width = 520, maxLines = 2 })
    s.reloadText:SetPoint("LEFT", block, "LEFT", 0, 0)
    s.reloadButton = VCL.Button(block, {
        label = L["Reload"],
        variant = "default",
        size = "sm",
        onClick = function()
            if C_UI and C_UI.Reload then
                C_UI.Reload()
            end
        end,
    })
    s.reloadButton:SetPoint("RIGHT", block, "RIGHT", 0, 0)
    s.reloadBlock = block
end

local function buildControls(page)
    local kit = page.kit
    local s = page.state
    s.sample = L[SAMPLE]
    s.size = 14
    s.outline = ""

    local preview = kit.ControlRow(page.controls, 1, L["Preview"])
    s.sampleInput = VCL.Input(page.controls, {
        width = 300,
        size = "md",
        value = s.sample,
        onValueChange = function(_, details)
            s.sample = details and details.value or ""
            ns.Window.Refresh()
        end,
    })
    preview:Add(s.sampleInput, 300)
    s.sizeSlider = VCL.Slider(page.controls, {
        min = 10,
        max = 24,
        step = 1,
        value = s.size,
        width = 140,
        onValueChange = function(_, details)
            s.size = details and tonumber(details.value) or s.size
            s.sizeText:SetProps({ text = tostring(s.size) })
            ns.Window.Refresh()
        end,
    })
    preview:Add(s.sizeSlider, 140)
    s.sizeText = VCL.Text(page.controls, { text = tostring(s.size), size = "base", width = 32, maxLines = 1 })
    preview:Add(s.sizeText, 32)

    local outline = kit.ControlRow(page.controls, 2, L["Outline"])
    local items = {}
    for i, entry in ipairs(OUTLINES) do
        items[i] = { value = entry.value, label = L[entry.label] }
    end
    s.outlineTabs = VCL.Tabs(page.controls, {
        variant = "segmented",
        size = "sm",
        items = items,
        value = s.outline,
        onValueChange = function(_, details)
            s.outline = details and details.value or ""
            ns.Window.Refresh()
        end,
    })
    outline:Add(s.outlineTabs)
    s.numbersLine = VCL.Text(page.controls, { text = L[NUMBERS], size = "base", tone = "muted", maxLines = 1 })
    outline:Add(s.numbersLine, 180)
end

local function build(page)
    local s = page.state
    local kit = page.kit
    buildControls(page)
    buildChoosers(page)
    s.cjkLine = kit.Label(page.content, L[CJK_TEXT], kit.CONTENT_WIDTH)
    s.listHeading = kit.Heading(page.content, L["Fonts"])
    kit.BindSection(page.content, "fonts", s.listHeading)
    buildReload(page)
    s.stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })
    s.rowPool = kit.Pool(function()
        return createRow(page)
    end)
    -- The list's group headings are Kit headings like every other (the owner's feedback of
    -- 2026-12-19; plain $foreground since 2026-12-20); the stack measures each, so its xl height is
    -- taken into account.
    s.headingPool = kit.Pool(function()
        return kit.Heading(page.content, "")
    end)
end

local function refreshChoosers(page)
    local s = page.state
    local Style = styleModule()
    local on = Style ~= nil and Style.IsOn()
    for _, info in ipairs(CHOOSERS) do
        local chooser = s.choosers[info.role]
        local current = Style and Style.Get(info.key) or "game"
        chooser.options = selectOptions(info, s.showAll, current)
        chooser.select:SetOptions(chooser.options)
        chooser.select:SetValue(current)
        chooser.select:SetDisabled(not on)
    end
end

local function refresh(page)
    local s = page.state
    local kit = page.kit
    local stack = s.stack
    stack:Reset()

    refreshChoosers(page)
    stack:Add(s.choosersBlock, s.choosersBlock:GetHeight())

    if s.changed then
        s.reloadBlock:Show()
        stack:Space(kit.GAP)
        stack:Add(s.reloadBlock, kit.ROW_HEIGHT)
    else
        s.reloadBlock:Hide()
    end

    stack:Space(math.max(0, kit.SECTION_GAP - stack.gap))
    stack:Add(s.listHeading)
    if isCJK() then
        s.cjkLine:Show()
        stack:Add(s.cjkLine)
    else
        s.cjkLine:Hide()
    end

    -- Group the families, then other AddOns' fonts.
    local byGroup = {}
    for _, family in ipairs(ns.Fonts.Families()) do
        local group = family.group
        byGroup[group] = byGroup[group] or {}
        table.insert(byGroup[group], family)
    end
    s.rowPool:ReleaseAll()
    s.headingPool:ReleaseAll()
    s.rows, s.headings = {}, {}
    local function heading(text)
        local h = s.headingPool:Acquire()
        h:SetProps({ text = text })
        h:Show()
        if #s.headings > 0 then
            stack:Space(kit.GAP)
        end
        stack:Add(h)
        s.headings[#s.headings + 1] = text
    end
    local function addRow(row)
        row:Show()
        stack:Add(row, ROW_HEIGHT)
        s.rows[#s.rows + 1] = row
    end
    for _, group in ipairs(GROUPS) do
        if group.value == "other" then
            local others = ns.Fonts.Others()
            if #others > 0 then
                heading(L[group.label])
                for _, other in ipairs(others) do
                    local row = s.rowPool:Acquire()
                    fillOther(page, row, other)
                    addRow(row)
                end
            end
        elseif byGroup[group.value] then
            heading(L[group.label])
            for _, family in ipairs(byGroup[group.value]) do
                local row = s.rowPool:Acquire()
                fillFamily(page, row, family)
                addRow(row)
            end
        end
    end

    page.body:SetContentHeight(stack:Extent())
end

ns.Window.AddPage({
    id = "fonts",
    title = L["Font Manager"],
    description = L[DESCRIPTION],
    group = "settings",
    order = 15,
    controlsHeight = 74,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "use", title = L["Use for VaultUI"] },
        { id = "fonts", title = L["Fonts"] },
    },
    build = build,
    refresh = refresh,
})
