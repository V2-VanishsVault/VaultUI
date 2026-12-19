-- Select: a trigger that shows the chosen option and a chevron, and a popup list of options (since
-- contract 0.8; ADR-0054, spec docs/plan/select-and-swatch-picker.md section 2). The web calls it
-- a select or dropdown; WoW calls it a dropdown menu. It does not use Blizzard's Menu system:
-- drawing each option in its own font and in our theme would mean writing onto Blizzard's pooled
-- menu frames (research 22, ADR-0016).
--
--   VCL.Select(parent, {
--       options = {                                    -- copied when set
--           { value = "a", label = "Atkinson", group = "Clean", font = "atkinson-next" },
--           { value = "b", label = "Game font", font = "game", disabled = false },
--       },
--       value = "a",                                   -- the widget owns it
--       placeholder = "Select",                        -- shown when no option has the value
--       width = 200, size = "sm" | "md", popupWidth = nil, maxVisible = 8,
--       notLoadedText = "(not loaded)",
--       disabled = false,
--       onValueChange = function(select, details) end, -- details = { value, previous, label }
--       onOpenChange = function(select, details) end,  -- details = { open, reason }
--   })
--
-- The widget owns `value`: a pick stores it in the props table, then calls back. SetValue,
-- SetOptions, SetProps, Open and Close never call back. An option's `font` is a font file path, a
-- VCL font family key (VCL.Fonts.Path) or "game"; when it cannot be loaded, the label falls back to
-- the theme's font and shows notLoadedText. Nothing is reported for that: a font missing from a
-- list of fonts is expected.
--
-- The list opens in the library's one shared popup frame (Core/Popup.lua), which closes on a press
-- outside, on Escape (out of combat), when the trigger hides or is disabled, and when another popup
-- opens. Its rows are SelectItem widgets (their own component name, so styles restyle them) kept in
-- one pool parented to the popup; select.vcl.items lists the ones in use while open, in order.
-- Everything is our own unprotected frames, so it works the same in combat.
--
-- Since contract 0.8 (ADR-0057) the trigger has a frame: the value and the chevron sit paddingX
-- plus the frame's width in from each side, and separators are measured with Paint.FrameWidth.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style, Widget, Paint, Icons, Popup = ns.Style, ns.Widget, ns.Paint, ns.Icons, ns.Popup
local max = math.max

local DEFAULT_WIDTH = 200
local DEFAULT_MAX_VISIBLE = 8
local DEFAULT_PLACEHOLDER = "Select"
local DEFAULT_NOTE = "(not loaded)"
-- Between the value text and the chevron, and between a row's label and its note.
local TEXT_GAP = 8
-- Between a row's check indicator and its label.
local INDICATOR_GAP = 6
local HEADING_HEIGHT = 22
local SEPARATOR_HEIGHT = 9
local SEPARATOR_INSET = 4
-- Between the trigger and the list.
local POPUP_GAP = 4
-- The ScrollArea's gutter (Components/ScrollArea.lua).
local SCROLL_GUTTER = 12
local SCROLL_ROWS = 3
local BEHAVIOURS = { "onValueChange", "onOpenChange" }
local SIZES = { sm = true, md = true }

-- The pools, shared by every Select (one list is open at a time).
local rowPool = {} -- SelectItem widgets
local extraPool = {} -- { frame, text, line }: group headings and separators
local popupBox -- Paint.Box of the popup's box frame
local scrollArea -- the shared ScrollArea, made the first time a list is taller than maxVisible

local function numberOr(value, fallback)
    if type(value) == "number" and value > 0 then
        return value
    end
    return fallback
end

local function isDisabled(select)
    local state = select.vcl
    return state.props.disabled == true or next(state.blocked) ~= nil
end

local function noteText(select)
    local text = select.vcl.props.notLoadedText
    if type(text) == "string" then
        return text
    end
    return DEFAULT_NOTE
end

local function findOption(state, value)
    if value == nil or ns.Secrets.IsSecret(value) then
        return nil
    end
    for _, option in ipairs(state.options) do
        if option.value == value then
            return option
        end
    end
    return nil
end

-- Validates and copies a list of options. Bad entries and repeated values are skipped; the first
-- problem is reported once per call.
local function normalizeOptions(list)
    local out, seen, problem = {}, {}, nil
    if list ~= nil and type(list) ~= "table" then
        problem = "VCL.Select: options must be a list"
        list = nil
    end
    for i, entry in ipairs(list or {}) do
        local value = type(entry) == "table" and entry.value or nil
        local label = type(entry) == "table" and entry.label or nil
        -- Values are compared and used as keys, so a secret one is refused (ADR-0016).
        local plainValue = value ~= nil
            and not ns.Secrets.IsSecret(value)
            and (type(value) == "string" or type(value) == "number")
        if type(entry) ~= "table" or not plainValue or type(label) ~= "string" then
            problem = problem or ("VCL.Select: option " .. i .. " needs a string or number value and a string label")
        elseif seen[value] then
            problem = problem or ("VCL.Select: option " .. i .. " repeats the value " .. tostring(value))
        else
            seen[value] = true
            local group, font = entry.group, entry.font
            if ns.Secrets.IsSecret(group) or type(group) ~= "string" then
                group = nil
            end
            if ns.Secrets.IsSecret(font) or type(font) ~= "string" or font == "" then
                font = nil
            end
            out[#out + 1] = {
                value = value,
                label = label,
                disabled = entry.disabled == true or nil,
                group = group,
                font = font,
            }
        end
    end
    if problem then
        ns.Report(problem)
    end
    return out
end

local function copyOptions(options)
    local out = {}
    for i, option in ipairs(options) do
        out[i] = {
            value = option.value,
            label = option.label,
            disabled = option.disabled,
            group = option.group,
            font = option.font,
        }
    end
    return out
end

-- The file and size scale an option's font names, or nil when it is not loaded (a family key whose
-- VCL.Fonts.Path is not ok). "game" is the game's font; a string with a slash is a path.
local function resolveOptionFont(font)
    if font == "game" then
        return STANDARD_TEXT_FONT, 1
    end
    if string.find(font, "[\\/]") then
        return font, 1
    end
    if not ns.Fonts then
        return nil
    end
    local path, scale, ok = ns.Fonts.Path(font)
    if not ok then
        return nil
    end
    return path, scale or 1
end

-- Paints a text part, then sets the option's font on it. Returns false when the font is not loaded:
-- the text then keeps the theme's font. Runs on every paint, so a mode or style change keeps it.
local function paintText(fontString, part, tokens, inherited, font)
    Paint.ApplyText(fontString, part, tokens, inherited)
    if font == nil then
        return true
    end
    local path, scale = resolveOptionFont(font)
    if not path then
        return false
    end
    local size = Style.Scale(tokens, "fontSize", part.fontSize or "base") or 12
    if tokens.fontNormalize ~= false then
        size = size * scale
    end
    local ok, result = pcall(fontString.SetFont, fontString, path, size, part.flags or "")
    if ok and result ~= false then
        return true
    end
    -- Paint the theme's font again: a refused SetFont may have left the font string in any state.
    Paint.ApplyText(fontString, part, tokens, inherited)
    return false
end

-- ---------------------------------------------------------------------------------------------
-- Rows (SelectItem widgets)
-- ---------------------------------------------------------------------------------------------

local function rowEnabled(row)
    local state = row.vcl
    local item, select = state.item, state.select
    if not item or not select then
        return false
    end
    return item.disabled ~= true and not isDisabled(select)
end

local function applyRow(row, resolved)
    local state = row.vcl
    local tokens, parts = resolved.tokens, resolved.parts
    local root = parts.root or {}
    Paint.ApplyBox(state.box, root, tokens)
    row:SetHeight(Style.Scale(tokens, "size", root.height) or 26)
    local paddingX = Style.Scale(tokens, "space", root.paddingX) or 8
    state.paddingX = paddingX

    local indicator = state.indicator
    Icons.Apply(indicator, "check", parts.indicator or {}, tokens, root.fg)
    indicator:ClearAllPoints()
    indicator:SetPoint("LEFT", row, "LEFT", paddingX, 0)
    indicator:SetShown(state.states.selected == true)
    local indicatorSize = indicator:GetWidth() or 0

    local item = state.item
    local label, note = state.label, state.note
    if not item then
        label:Hide()
        note:Hide()
        return
    end
    local loaded = paintText(label, parts.label or {}, tokens, root.fg, item.font)
    ns.Secrets.ShowText(label, item.label)
    label:Show()
    label:ClearAllPoints()
    label:SetPoint("LEFT", row, "LEFT", paddingX + indicatorSize + INDICATOR_GAP, 0)
    if loaded then
        note:Hide()
        label:SetPoint("RIGHT", row, "RIGHT", -paddingX, 0)
    else
        Paint.ApplyText(note, parts.note or {}, tokens, root.fg)
        ns.Secrets.ShowText(note, noteText(state.select))
        note:ClearAllPoints()
        note:SetPoint("RIGHT", row, "RIGHT", -paddingX, 0)
        note:Show()
        label:SetPoint("RIGHT", note, "LEFT", -TEXT_GAP, 0)
    end
    state.loaded = loaded
end

local closeList

local function onRowClick(row)
    if not rowEnabled(row) then
        return
    end
    local select, option = row.vcl.select, row.vcl.item
    local props = select.vcl.props
    local previous = props.value
    closeList(select, "pick")
    if option.value == previous then
        return
    end
    props.value = option.value
    Widget.Refresh(select)
    ns.Commands.Invoke(props.onValueChange, select, { value = option.value, previous = previous, label = option.label })
end

local function clearPointer(row)
    Widget.SetState(row, "hover", false)
    Widget.SetState(row, "pressed", false)
end

local function newRow(parent)
    local row = CreateFrame("Button", nil, parent)
    local state = Widget.Init(row, "SelectItem", {}, applyRow)
    state.box = Paint.Box(row)
    state.indicator = Icons.Create(row)
    -- Templates give the font strings a font before Paint applies the recipe's ("Font not set").
    state.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    state.label:SetWordWrap(false)
    state.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    state.note:SetWordWrap(false)
    state.note:Hide()
    row:SetScript("OnEnter", function(self)
        if rowEnabled(self) then
            Widget.SetState(self, "hover", true)
        end
    end)
    row:SetScript("OnLeave", clearPointer)
    -- A hide can come before OnMouseUp or OnLeave (the list closing mid-press): clear both.
    row:SetScript("OnHide", clearPointer)
    row:SetScript("OnMouseDown", function(self)
        if rowEnabled(self) then
            Widget.SetState(self, "pressed", true)
        end
    end)
    row:SetScript("OnMouseUp", function(self)
        Widget.SetState(self, "pressed", false)
    end)
    row:SetScript("OnClick", function(self, mouseButton)
        if mouseButton ~= nil and mouseButton ~= "LeftButton" then
            return
        end
        onRowClick(self)
    end)
    return row
end

local function newExtra(parent)
    local frame = CreateFrame("Frame", nil, parent)
    local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetWordWrap(false)
    local line = frame:CreateTexture(nil, "ARTWORK")
    return { frame = frame, text = text, line = line }
end

-- Marks each row in use selected or not, and enabled or not, for the current value.
local function syncRows(select)
    local state = select.vcl
    local value = state.props.value
    for _, row in ipairs(state.items) do
        local item = row.vcl.item
        local enabled = rowEnabled(row)
        row:SetEnabled(enabled)
        if not enabled then
            clearPointer(row)
        end
        Widget.SetState(row, "disabled", item.disabled == true)
        Widget.SetState(row, "selected", value ~= nil and not ns.Secrets.IsSecret(value) and item.value == value)
    end
end

local function releaseEntries(select)
    local state = select.vcl
    for _, entry in ipairs(state.entries or {}) do
        local frame = entry.row or entry.extra.frame
        frame:Hide()
        if entry.row then
            entry.row.vcl.item = nil
            entry.row.vcl.select = nil
        end
    end
    state.entries, state.items = {}, {}
end

-- Takes rows, headings and separators from the pools for the current options. Never creates a
-- frame once the pools are as long.
local function buildEntries(select)
    releaseEntries(select)
    local state, props = select.vcl, select.vcl.props
    local parent = Popup.BoxFrame()
    local entries, items = {}, {}
    local rows, extras = 0, 0
    local function extra(kind, text)
        extras = extras + 1
        local e = extraPool[extras]
        if not e then
            e = newExtra(parent)
            extraPool[extras] = e
        end
        e.text:SetShown(kind == "heading")
        e.line:SetShown(kind == "separator")
        if kind == "heading" then
            ns.Secrets.ShowText(e.text, text)
        end
        e.frame:Show()
        entries[#entries + 1] = { kind = kind, extra = e }
    end
    local previousGroup
    for _, option in ipairs(state.options) do
        local group = option.group
        if group ~= nil and group ~= previousGroup then
            if #entries > 0 then
                extra("separator")
            end
            extra("heading", group)
        elseif group == nil and previousGroup ~= nil then
            extra("separator")
        end
        previousGroup = group
        rows = rows + 1
        local row = rowPool[rows]
        if not row then
            row = newRow(parent)
            rowPool[rows] = row
        end
        local rs = row.vcl
        rs.item, rs.select = option, select
        -- Props the row takes from its Select, field by field (SetProps cannot clear a field).
        rs.props.size = props.size
        rs.props.host = props.host
        rs.cache = {}
        clearPointer(row)
        row:Show()
        entries[#entries + 1] = { kind = "row", row = row }
        items[#items + 1] = row
    end
    state.entries, state.items = entries, items
    syncRows(select)
end

local function getScrollArea()
    if not scrollArea then
        scrollArea = VCL.ScrollArea(Popup.BoxFrame(), { scrollbar = "auto" })
    end
    return scrollArea
end

-- Paints the popup, lays out its entries, and places it by the trigger. Runs on every paint of an
-- open Select, so a mode or style change repaints the list.
local function layoutPopup(select, resolved)
    local state, props = select.vcl, select.vcl.props
    local tokens, parts = resolved.tokens, resolved.parts
    local popup, boxFrame = Popup.Frame(), Popup.BoxFrame()
    local popupPart = parts.popup or {}
    -- The popup takes the Select's effective scale first: Paint.FrameWidth snaps the frame and
    -- the separators to physical pixels at the region's current scale.
    local uiScale = UIParent:GetEffectiveScale()
    local scale = select:GetEffectiveScale()
    if uiScale and uiScale > 0 and scale and scale > 0 then
        popup:SetScale(scale / uiScale)
    end
    popupBox = popupBox or Paint.Box(boxFrame)
    Paint.ApplyBox(popupBox, popupPart, tokens)
    -- For specs: the shared box, as this Select last painted it.
    state.popupBox = popupBox
    local inset = Style.Scale(tokens, "space", popupPart.inset) or 4
    local width = numberOr(props.popupWidth, numberOr(props.width, DEFAULT_WIDTH))

    -- Rows first: the layout reads their heights.
    local rowHeight, paddingX = nil, 8
    local total = 0
    for _, entry in ipairs(state.entries) do
        if entry.row then
            Widget.Refresh(entry.row)
            local h = entry.row:GetHeight()
            rowHeight = rowHeight or h
            paddingX = entry.row.vcl.paddingX or paddingX
            total = total + h
        elseif entry.kind == "heading" then
            total = total + HEADING_HEIGHT
        else
            total = total + SEPARATOR_HEIGHT
        end
    end
    rowHeight = rowHeight or 26
    local limit = numberOr(props.maxVisible, DEFAULT_MAX_VISIBLE) * rowHeight

    local container, x, y, inner, height
    if total > limit then
        local area = getScrollArea()
        area:SetProps({ width = width - 2 * inset, height = limit, scrollStep = SCROLL_ROWS * rowHeight })
        area:ClearAllPoints()
        area:SetPoint("TOPLEFT", boxFrame, "TOPLEFT", inset, -inset)
        area:Show()
        area:SetContentHeight(total)
        container, x, y = area:GetContent(), 0, 0
        inner = max(0, width - 2 * inset - SCROLL_GUTTER)
        height = limit + 2 * inset
        state.scrolling = true
    else
        if scrollArea then
            scrollArea:Hide()
        end
        container, x, y = boxFrame, inset, inset
        inner = max(0, width - 2 * inset)
        height = total + 2 * inset
        state.scrolling = false
    end

    local headingPart = parts.groupLabel or {}
    local separatorPart = parts.separator or {}
    local selectedTop
    for _, entry in ipairs(state.entries) do
        local frame = entry.row or entry.extra.frame
        -- Parented before measuring, so a separator's width is snapped at the popup's scale.
        if frame:GetParent() ~= container then
            frame:SetParent(container)
        end
        local h
        if entry.row then
            h = entry.row:GetHeight()
            if entry.row.vcl.states.selected then
                selectedTop = y
            end
        elseif entry.kind == "heading" then
            h = HEADING_HEIGHT
            local text = entry.extra.text
            Paint.ApplyText(text, headingPart, tokens)
            text:ClearAllPoints()
            text:SetPoint("LEFT", frame, "LEFT", paddingX, 0)
            text:SetPoint("RIGHT", frame, "RIGHT", -paddingX, 0)
        else
            h = SEPARATOR_HEIGHT
            local line = entry.extra.line
            local r, g, b, a = ns.Color.Resolve(separatorPart.color or "$border", tokens)
            if r then
                line:SetColorTexture(r, g, b, a)
            end
            -- A borderWidth token: physical pixels or { units = n } snapped (Paint.FrameWidth).
            local thickness = Paint.FrameWidth(line, tokens, separatorPart.thickness or "thin")
            line:ClearAllPoints()
            line:SetPoint("LEFT", frame, "LEFT", SEPARATOR_INSET, 0)
            line:SetPoint("RIGHT", frame, "RIGHT", -SEPARATOR_INSET, 0)
            line:SetHeight(thickness)
            line:SetShown(thickness > 0)
        end
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", container, "TOPLEFT", x, -y)
        frame:SetWidth(inner)
        frame:SetHeight(h)
        y = y + h
    end

    popup:SetSize(width, height)
    popup:ClearAllPoints()
    local bottom = select:GetBottom()
    if bottom and (bottom * scale) - (height + POPUP_GAP) * scale < 0 then
        popup:SetPoint("BOTTOMLEFT", select, "TOPLEFT", 0, POPUP_GAP)
        state.placement = "above"
    else
        popup:SetPoint("TOPLEFT", select, "BOTTOMLEFT", 0, -POPUP_GAP)
        state.placement = "below"
    end

    if state.scrollPending then
        state.scrollPending = nil
        if state.scrolling and selectedTop then
            scrollArea:SetScroll(selectedTop - (limit - rowHeight) / 2)
        elseif state.scrolling then
            scrollArea:ScrollToTop()
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- The trigger
-- ---------------------------------------------------------------------------------------------

local function apply(select, resolved)
    local state, props = select.vcl, select.vcl.props
    local tokens, parts = resolved.tokens, resolved.parts
    local root = parts.root or {}
    select:SetSize(numberOr(props.width, DEFAULT_WIDTH), Style.Scale(tokens, "size", root.height) or 32)
    Paint.ApplyBox(state.box, root, tokens)
    -- The value and the chevron sit inside the frame (since contract 0.8), as Input's text does.
    local paddingX = (Style.Scale(tokens, "space", root.paddingX) or 12) + (state.box.frameWidth or 0)

    local icon = state.icon
    Icons.Apply(icon, "chevron-down", parts.icon or {}, tokens, root.fg)
    icon:ClearAllPoints()
    icon:SetPoint("RIGHT", select, "RIGHT", -paddingX, 0)
    for _, fontString in ipairs({ state.value, state.placeholder }) do
        fontString:ClearAllPoints()
        fontString:SetPoint("LEFT", select, "LEFT", paddingX, 0)
        fontString:SetPoint("RIGHT", icon, "LEFT", -TEXT_GAP, 0)
    end

    local option = findOption(state, props.value)
    if option then
        local loaded = paintText(state.value, parts.value or {}, tokens, root.fg, option.font)
        local text = option.label
        if not loaded and not ns.Secrets.IsSecret(text) then
            text = text .. " " .. noteText(select)
        end
        ns.Secrets.ShowText(state.value, text)
        state.value:Show()
        state.placeholder:Hide()
        state.valueLoaded = loaded
    else
        Paint.ApplyText(state.placeholder, parts.placeholder or {}, tokens)
        local placeholder = props.placeholder
        if not ns.Secrets.IsSecret(placeholder) and type(placeholder) ~= "string" then
            placeholder = DEFAULT_PLACEHOLDER
        end
        ns.Secrets.ShowText(state.placeholder, placeholder)
        state.placeholder:Show()
        state.value:Hide()
        state.valueLoaded = nil
    end

    if state.open then
        layoutPopup(select, resolved)
    end
end

-- Runs when the shared popup closes for this Select, for any reason.
local function onClosed(select, reason)
    local state = select.vcl
    state.open = false
    state.scrollPending = nil
    releaseEntries(select)
    if scrollArea then
        scrollArea:Hide()
    end
    Widget.SetState(select, "open", false)
    if not state.quiet then
        ns.Commands.Invoke(state.props.onOpenChange, select, { open = false, reason = reason })
    end
end

function closeList(select, reason)
    return Popup.Close(select, reason)
end

-- Opens the list; true when it opened. No callback.
local function openList(select)
    local state = select.vcl
    if state.open or isDisabled(select) or not select:IsVisible() then
        return false
    end
    Popup.Open(select, {
        onClose = function(reason)
            onClosed(select, reason)
        end,
        isOwnPress = function()
            return select:IsMouseOver()
        end,
    })
    state.open = true
    state.scrollPending = true
    buildEntries(select)
    Widget.SetState(select, "open", true)
    return true
end

-- Closes the list without a callback (code asked for it).
local function closeQuietly(select, reason)
    local state = select.vcl
    local was = state.quiet
    state.quiet = true
    closeList(select, reason)
    state.quiet = was
end

local function syncEnabled(select)
    local disabled = isDisabled(select)
    select:SetEnabled(not disabled)
    if disabled then
        Widget.SetState(select, "hover", false)
        Widget.SetState(select, "pressed", false)
        if select.vcl.open then
            closeList(select, "disabled")
        end
    end
    Widget.SetState(select, "disabled", disabled)
    if select.vcl.open then
        syncRows(select)
    end
end

-- Checks one behaviour prop. A wrong kind of value, or a command nobody has registered yet, leaves
-- the Select disabled (ADR-0008). A command registered later enables it.
local function checkBehaviour(select, key)
    local state = select.vcl
    local prop = state.props[key]
    local kind, reason = ns.Commands.Kind(prop)
    state.blocked[key] = nil
    if prop ~= nil and not kind then
        state.blocked[key] = true
        ns.Report("VCL.Select: " .. key .. " " .. reason)
    elseif kind == "command" and not ns.Commands.Has(prop.command) then
        state.blocked[key] = true
        ns.Commands.Watch(prop.command, function()
            if select.vcl.props[key] == prop then
                select.vcl.blocked[key] = nil
                syncEnabled(select)
            end
        end)
    end
end

local function checkSize(changes)
    local size = changes.size
    if size ~= nil and not SIZES[size] then
        ns.Report("VCL.Select: unknown size " .. tostring(size))
    end
end

local function setOptions(select, options)
    local state = select.vcl
    state.options = normalizeOptions(options)
    state.props.options = copyOptions(state.options)
    if state.open then
        buildEntries(select)
    end
end

local methods = {}

--- Selects a value. Never calls onValueChange. A value no option has is kept (the placeholder shows).
function methods:SetValue(value)
    self.vcl.props.value = value
    if self.vcl.open then
        syncRows(self)
    end
    Widget.Refresh(self)
end

function methods:GetValue()
    return self.vcl.props.value
end

--- Replaces the options (validated and copied). Keeps the value. No callback.
function methods:SetOptions(options)
    setOptions(self, options)
    Widget.Refresh(self)
end

--- The options as a new list of new tables.
function methods:GetOptions()
    return copyOptions(self.vcl.options)
end

--- Opens the list (not while disabled, hidden or open). No callback.
function methods:Open()
    openList(self)
end

--- Closes the list. No callback.
function methods:Close()
    closeQuietly(self, "closeAll")
end

function methods:IsOpen()
    return self.vcl.open == true and Popup.Owner() == self
end

function methods:SetDisabled(disabled)
    self.vcl.props.disabled = disabled and true or false
    syncEnabled(self)
end

function methods:IsDisabled()
    return isDisabled(self)
end

function methods:SetOnValueChange(action)
    self.vcl.props.onValueChange = action
    checkBehaviour(self, "onValueChange")
    syncEnabled(self)
end

function methods:SetOnOpenChange(action)
    self.vcl.props.onOpenChange = action
    checkBehaviour(self, "onOpenChange")
    syncEnabled(self)
end

--- Creates a Select widget. See the header comment for props.
function VCL.Select(parent, props)
    props = props or {}
    local select = CreateFrame("Button", nil, parent)
    local state = Widget.Init(select, "Select", props, apply)
    state.blocked = {}
    state.options, state.entries, state.items = {}, {}, {}
    state.box = Paint.Box(select)
    state.icon = Icons.Create(select)
    -- Templates give the font strings a font before Paint applies the recipe's ("Font not set").
    state.value = select:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    state.value:SetWordWrap(false)
    state.value:Hide()
    state.placeholder = select:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    state.placeholder:SetWordWrap(false)

    state.onProps = function(self, changes)
        local st = self.vcl
        local was = st.quiet
        st.quiet = true
        checkSize(changes)
        local behaviour = false
        for _, key in ipairs(BEHAVIOURS) do
            if changes[key] ~= nil then
                checkBehaviour(self, key)
                behaviour = true
            end
        end
        if changes.options ~= nil then
            setOptions(self, changes.options)
        elseif st.open and (changes.size ~= nil or changes.host ~= nil) then
            buildEntries(self)
        end
        if changes.value ~= nil and st.open then
            syncRows(self)
        end
        if behaviour or changes.disabled ~= nil then
            syncEnabled(self)
        end
        st.quiet = was
    end
    for name, fn in pairs(methods) do
        select[name] = fn
    end

    select:SetScript("OnEnter", function(self)
        if not isDisabled(self) then
            Widget.SetState(self, "hover", true)
        end
    end)
    select:SetScript("OnLeave", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
    end)
    -- A hide can come before OnMouseUp or OnLeave: clear both, and close the list (the window
    -- holding this Select closed).
    select:SetScript("OnHide", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
        if self.vcl.open then
            closeList(self, "hidden")
        end
    end)
    select:SetScript("OnMouseDown", function(self)
        if not isDisabled(self) then
            Widget.SetState(self, "pressed", true)
        end
    end)
    select:SetScript("OnMouseUp", function(self)
        Widget.SetState(self, "pressed", false)
    end)
    select:SetScript("OnClick", function(self, mouseButton)
        if mouseButton ~= nil and mouseButton ~= "LeftButton" then
            return
        end
        if isDisabled(self) then
            return
        end
        if self.vcl.open then
            closeList(self, "trigger")
        elseif openList(self) then
            ns.Commands.Invoke(self.vcl.props.onOpenChange, self, { open = true, reason = "trigger" })
        end
    end)

    checkSize(props)
    state.options = normalizeOptions(props.options)
    props.options = copyOptions(state.options)
    for _, key in ipairs(BEHAVIOURS) do
        checkBehaviour(select, key)
    end
    syncEnabled(select)
    Widget.Refresh(select)
    return select
end
