-- The error window. Plain WoW frames, so it opens even when VaultComponentsLib is broken; when the
-- library is loaded its buttons are VaultComponentsLib Buttons, so they take VaultUI's look. It is
-- built the first time it opens, never at load.
--
-- Left: the problems, newest first (this session, or all). Right: the selected problem in plain
-- words (what it means, which AddOn, where, how often), then the full report in a read-only
-- EditBox. "Copy" highlights that text and asks for Command+C on a Mac client (IsMacClient) and
-- Ctrl+C elsewhere: CopyToClipboard is for secure code only. Escape in that box only clears its
-- focus, so the keys go back to the game; the hint goes away with the focus.
--
-- "Report" (ADR-0055), left of Copy, shows only when the selected problem is blamed on one of our
-- four AddOns (Report.CanReport). It puts a prefilled GitHub bug-form link (Report.lua) in the
-- same read-only box, highlighted for the copy key; selecting a problem or "Full / short" brings
-- the report back. AddOn code cannot open a browser, so the player pastes the link.
--
-- While another AddOn blocks the error handler (Capture.mode "blocked", ADR-0022), a notice at the
-- top says so, and the window grows to make room. When the blocker is BugGrabber installed as its
-- own AddOn, the notice has a "Turn off BugGrabber and reload" button that takes two clicks: the
-- first asks to confirm, and the question goes away by itself after a few seconds.
--
-- No Escape-to-close yet: adding the frame to UISpecialFrames writes into Blizzard's table (taint),
-- and SetPropagateKeyboardInput is restricted during combat. Use the close button at the top right,
-- or /lbug.
local _, ns = ...

local Window = {}
ns.Window = Window

local WIDTH, HEIGHT = 780, 470
local LIST_WIDTH = 270
local ROWS, ROW_HEIGHT = 15, 24
local PAD = 12
local LIST_TOP = -PAD - 44 -- below the title and the status line
local NOTICE_HEIGHT = 72 -- the notice and the gap below it
local FIX_LABEL = "Turn off BugGrabber and reload"
local FIX_WIDTH = 220
local CONFIRM_LABEL = "Click again to confirm"
local CONFIRM_SECONDS = 4
-- The window draws its own dark background in every theme, so a button whose label assumes the
-- theme's own background behind it (VaultComponentsLib's "ghost", or "outline") would be unreadable
-- in light mode. Every button here has a fill of its own: "neutral" (gray) for everyday actions,
-- "default" (the accent) for Copy, "destructive" for the ones that delete or turn things off.
local BACKGROUND = { 0.06, 0.06, 0.07, 0.96 }

local frame, status, closeButton, rows, meaning, info, scroll, edit, hint
local copyButton, reportButton, detailButton
local body -- the list and the details hang from it, below the notice when it shows
local notice, noticeText, fixButton
local confirming, confirmTimer
local filter = "session"
local full = false
local offset = 0
local shown = {} -- the problems the list shows
local selected
local reportText = ""

local Store, Text, Capture

local function font(region, size, r, g, b)
    region:SetFont(STANDARD_TEXT_FONT, size or 12, "")
    region:SetTextColor(r or 0.9, g or 0.88, b or 0.82, 1)
end

local function texture(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetColorTexture(r, g, b, a)
    return t
end

-- VaultComponentsLib's Button when the library is loaded and works; a plain button otherwise.
local function library()
    if not (C_AddOns.IsAddOnLoaded("VaultComponentsLib") and LibStub) then
        return nil
    end
    local ok, VCL = pcall(LibStub, "VaultComponentsLib-1.0", true)
    return ok and VCL or nil
end

-- Buttons made by VaultComponentsLib: they take SetLabel, plain ones SetText.
local libraryButtons = setmetatable({}, { __mode = "k" })

local function makeButton(parent, label, onClick, variant, width)
    local VCL = library()
    if VCL then
        local ok, button = pcall(VCL.Button, parent, {
            label = label,
            variant = variant or "neutral",
            size = "sm",
            width = width,
            onClick = function()
                onClick()
            end,
        })
        if ok and button then
            libraryButtons[button] = true
            return button
        end
        -- Keep the first reason, so /lbug status can say why the window fell back to plain
        -- buttons instead of hiding it (the window still works either way).
        if not Window.libraryError then
            Window.libraryError = (ok and "VCL.Button returned nothing")
                or ns.Capture.Readable(button)
                or "VCL.Button failed"
        end
    end
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 96, 24)
    button:SetText(label)
    button:SetScript("OnClick", function()
        onClick()
    end)
    return button
end

--- Lightning Bug's own close button: a gold X drawn with two lines, a hover fill and a tooltip. No
--- Blizzard template and no texture file, so nothing can fail to load.
local function makeOwnCloseButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(24, 24)
    local lines = {}
    local ends = { { 7, -7, 17, -17 }, { 17, -7, 7, -17 } }
    for i, e in ipairs(ends) do
        local line = button:CreateLine(nil, "ARTWORK")
        line:SetThickness(2)
        line:SetColorTexture(1, 0.83, 0.35, 1) -- the title's gold
        line:SetStartPoint("TOPLEFT", button, e[1], e[2])
        line:SetEndPoint("TOPLEFT", button, e[3], e[4])
        lines[i] = line
    end
    local hover = texture(button, "BACKGROUND", 1, 0.83, 0.35, 0.15) -- the list's selected-row color
    hover:SetAllPoints()
    hover:Hide()
    -- Kept on our own frame for the specs.
    button.lines, button.hover = lines, hover
    button:SetScript("OnEnter", function(self)
        hover:Show()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Close")
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function()
        hover:Hide()
        GameTooltip:Hide()
    end)
    button:SetScript("OnClick", function()
        Window.Hide()
    end)
    return button
end

--- The close button at the top right: VaultComponentsLib's IconButton when the library has one,
--- Lightning Bug's own drawn X otherwise.
local function makeCloseButton(parent)
    local VCL = library()
    if VCL and type(VCL.IconButton) == "function" then
        local ok, button = pcall(VCL.IconButton, parent, {
            icon = "x",
            label = "Close",
            variant = "neutral",
            size = "sm",
            onClick = function()
                Window.Hide()
            end,
        })
        if ok and button then
            return button
        end
        if not Window.libraryError then
            Window.libraryError = (ok and "VCL.IconButton returned nothing")
                or ns.Capture.Readable(button)
                or "VCL.IconButton failed"
        end
    end
    return makeOwnCloseButton(parent)
end

local function setLabel(button, label)
    if libraryButtons[button] then
        pcall(button.SetLabel, button, label)
    else
        button:SetText(label)
    end
end

local function reportInfo()
    -- Every name to replace with <me>: this character and realm, and the account's other
    -- characters (Report.Names).
    return { game = ns.Client.Summary() .. ", Lightning Bug " .. ns.VERSION, names = ns.Report.Names() }
end

local function statusLine()
    local stats = Store.Stats()
    local parts = { string.format("Session %d: %d errors, %d new kinds", stats.id, stats.errors, stats.newProblems) }
    if stats.dropped > 0 then
        parts[#parts + 1] = string.format("%d not kept (too many new kinds this session)", stats.dropped)
    end
    if Capture.dropped > 0 then
        parts[#parts + 1] = string.format("%d lost in a flood", Capture.dropped)
    end
    if Capture.mode == "blocked" then
        parts[#parts + 1] = "|cffff6060not catching Lua errors|r"
    else
        -- "displaced" and "chained" (ADR-0038): plain text, no warning colour.
        local _, short = ns.Replace.Slot()
        if short then
            parts[#parts + 1] = short
        end
    end
    if Capture.maybePaused then
        parts[#parts + 1] = "|cffff6060the game may have paused error reporting: /reload|r"
    end
    return table.concat(parts, "  ·  ")
end

--- "Full / short" sits left of Report when Report shows, else left of Copy; the copy hint stops
--- short of it, wrapping if it must.
local function placeDetail()
    if not detailButton then
        return
    end
    detailButton:ClearAllPoints()
    if reportButton:IsShown() then
        detailButton:SetPoint("RIGHT", reportButton, "LEFT", -8, 0)
    else
        detailButton:SetPoint("RIGHT", copyButton, "LEFT", -8, 0)
    end
    hint:ClearAllPoints()
    hint:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", PAD + LIST_WIDTH + PAD, PAD + 6)
    hint:SetPoint("RIGHT", detailButton, "LEFT", -8, 0)
end

local function selectProblem(problem)
    selected = problem
    if reportButton then
        reportButton:SetShown(ns.Report.CanReport(problem))
        placeDetail()
    end
    if not problem then
        meaning:SetText("No problems" .. (filter == "session" and " this session." or "."))
        info:SetText("")
        reportText = ""
        edit:SetText("")
        return
    end
    meaning:SetText(Text.Display(Text.Meaning(problem.message) or "No plain-words explanation for this one yet."))
    local place, line = Text.Place(problem.message, problem.stack)
    local who = problem.addon and (problem.addon .. (problem.sure and "" or " (likely)")) or "unknown"
    info:SetText(
        Text.Display(
            string.format(
                "AddOn: %s\nWhere: %s\nSeen %d times (%d this session). First %s, last %s.%s",
                who,
                place and (place .. ", line " .. tostring(line)) or "unknown",
                problem.count or 1,
                problem.session == Store.Session() and problem.sessionCount or 0,
                Text.Date(problem.first),
                Text.Date(problem.last),
                problem.source == "blizzard" and ("\n" .. Text.FROM_BLIZZARD) or ""
            )
        )
    )
    reportText = Text.Display(Text.Report(problem, full, reportInfo()))
    edit:SetText(reportText)
    edit:SetCursorPosition(0)
    scroll:SetVerticalScroll(0)
end

local function drawList()
    for i = 1, ROWS do
        local row = rows[i]
        local problem = shown[offset + i]
        row.problem = problem
        if problem then
            local mark = Store.IsUnread(problem) and "|cffffd35a•|r " or "  "
            local who = problem.addon or "?"
            row.label:SetText(
                mark .. Text.Display(string.format("%dx %s: %s", problem.count or 1, who, Text.Words(problem.message)))
            )
            row.selectedBg:SetShown(problem == selected)
            row:Show()
        else
            row:Hide()
        end
    end
end

local function create()
    Store, Text, Capture = ns.Store, ns.Text, ns.Capture

    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)

    texture(frame, "BACKGROUND", BACKGROUND[1], BACKGROUND[2], BACKGROUND[3], BACKGROUND[4]):SetAllPoints()
    local edges = {
        { "TOPLEFT", "TOPRIGHT", nil, 1 },
        { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
        { "TOPLEFT", "BOTTOMLEFT", 1, nil },
        { "TOPRIGHT", "BOTTOMRIGHT", 1, nil },
    }
    for _, e in ipairs(edges) do
        local t = texture(frame, "BORDER", 1, 0.83, 0.35, 0.35)
        t:SetPoint(e[1])
        t:SetPoint(e[2])
        if e[3] then
            t:SetWidth(e[3])
        else
            t:SetHeight(e[4])
        end
    end

    local title = frame:CreateFontString(nil, "OVERLAY")
    font(title, 15, 1, 0.83, 0.35)
    title:SetPoint("TOPLEFT", PAD, -PAD)
    title:SetText("Lightning Bug")

    -- Its centre sits on the title line: the 26-unit IconButton ends 8 from the right edge, the
    -- 24-unit fallback 9.
    closeButton = makeCloseButton(frame)
    closeButton:SetPoint("CENTER", frame, "TOPRIGHT", -21, -20)

    status = frame:CreateFontString(nil, "OVERLAY")
    font(status, 11, 0.6, 0.58, 0.52)
    status:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    status:SetPoint("RIGHT", frame, "RIGHT", -(PAD + 26 + 8), 0) -- stops short of the close button
    status:SetJustifyH("LEFT")

    -- The notice for blocked mode (ADR-0022). layout() shows it and moves the body down.
    notice = CreateFrame("Frame", nil, frame)
    notice:SetPoint("TOPLEFT", frame, "TOPLEFT", PAD, LIST_TOP)
    notice:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
    notice:SetHeight(NOTICE_HEIGHT - 8)
    texture(notice, "BACKGROUND", 0.55, 0.1, 0.08, 0.35):SetAllPoints()
    noticeText = notice:CreateFontString(nil, "OVERLAY")
    font(noticeText, 12, 1, 0.85, 0.8)
    noticeText:SetJustifyH("LEFT")
    noticeText:SetJustifyV("TOP")
    fixButton = makeButton(notice, FIX_LABEL, Window.Fix, "destructive", FIX_WIDTH)
    fixButton:SetPoint("RIGHT", notice, "RIGHT", -8, 0)
    notice:Hide()

    -- The list and the details hang from body.
    body = CreateFrame("Frame", nil, frame)
    body:SetSize(1, 1)
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, LIST_TOP)

    -- The list.
    rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Button", nil, frame)
        row:SetSize(LIST_WIDTH, ROW_HEIGHT)
        row:SetPoint("TOPLEFT", body, "TOPLEFT", PAD, -(i - 1) * ROW_HEIGHT)
        row.selectedBg = texture(row, "BACKGROUND", 1, 0.83, 0.35, 0.15)
        row.selectedBg:SetAllPoints()
        row.label = row:CreateFontString(nil, "OVERLAY")
        font(row.label, 12)
        row.label:SetPoint("LEFT", 4, 0)
        row.label:SetPoint("RIGHT", -4, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
        row:SetScript("OnClick", function(self)
            selectProblem(self.problem)
            drawList()
        end)
        rows[i] = row
    end
    frame:EnableMouseWheel(true)
    frame:SetScript("OnMouseWheel", function(_, delta)
        offset = math.max(0, math.min(offset - delta * 3, math.max(0, #shown - ROWS)))
        drawList()
    end)

    -- The details.
    local left = PAD + LIST_WIDTH + PAD
    meaning = frame:CreateFontString(nil, "OVERLAY")
    font(meaning, 13, 1, 0.95, 0.85)
    meaning:SetPoint("TOPLEFT", body, "TOPLEFT", left, 0)
    meaning:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
    meaning:SetJustifyH("LEFT")

    info = frame:CreateFontString(nil, "OVERLAY")
    font(info, 12, 0.75, 0.73, 0.68)
    info:SetPoint("TOPLEFT", meaning, "BOTTOMLEFT", 0, -8)
    info:SetPoint("RIGHT", frame, "RIGHT", -PAD, 0)
    info:SetJustifyH("LEFT")

    scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT", body, "TOPLEFT", left, -124)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD + 36)
    texture(scroll, "BACKGROUND", 0, 0, 0, 0.35):SetAllPoints()
    edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFont(STANDARD_TEXT_FONT, 11, "")
    edit:SetTextColor(0.88, 0.86, 0.8, 1)
    edit:SetWidth(WIDTH - left - PAD - 8)
    edit:SetTextInsets(6, 6, 6, 6)
    edit:SetScript("OnEscapePressed", edit.ClearFocus)
    edit:SetScript("OnEditFocusLost", function()
        hint:SetText("") -- Escape (or a click elsewhere) ends the copy; the hint would be stale
    end)
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(reportText) -- read-only
        end
    end)
    scroll:SetScrollChild(edit)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local value = self:GetVerticalScroll() - delta * 40
        self:SetVerticalScroll(math.max(0, math.min(value, self:GetVerticalScrollRange())))
    end)

    hint = frame:CreateFontString(nil, "OVERLAY")
    font(hint, 11, 1, 0.83, 0.35)
    hint:SetPoint("BOTTOMLEFT", left, PAD + 6)
    hint:SetJustifyH("LEFT")

    -- The buttons.
    copyButton = makeButton(frame, "Copy", Window.Copy, "default")
    copyButton:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    reportButton = makeButton(frame, "Report", Window.Report, "neutral")
    reportButton:SetPoint("RIGHT", copyButton, "LEFT", -8, 0)
    reportButton:Hide()
    detailButton = makeButton(frame, "Full / short", function()
        full = not full
        selectProblem(selected)
    end)
    placeDetail()
    local which = makeButton(frame, "Session / all", function()
        filter = filter == "session" and "all" or "session"
        offset = 0
        Window.Refresh()
    end)
    which:SetPoint("BOTTOMLEFT", PAD, PAD)
    local clear = makeButton(frame, "Clear all", function()
        Store.Clear()
        Window.Refresh()
        ns.Button.Update(0)
    end, "destructive")
    clear:SetPoint("LEFT", which, "RIGHT", 8, 0)

    frame:Hide()
end

local function resetConfirm()
    confirming = false
    if confirmTimer then
        confirmTimer:Cancel()
        confirmTimer = nil
    end
    if fixButton then
        setLabel(fixButton, FIX_LABEL)
    end
end

--- Shows the notice when another AddOn blocks the error handler, and makes room for it.
local function layout()
    local problem, advice = ns.Replace.Explain()
    local blocked = problem ~= nil
    local extra = blocked and NOTICE_HEIGHT or 0
    frame:SetHeight(HEIGHT + extra)
    body:ClearAllPoints()
    body:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, LIST_TOP - extra)
    notice:SetShown(blocked)
    local canFix = blocked and ns.Replace.CanFix()
    fixButton:SetShown(canFix)
    if not canFix then
        resetConfirm()
    end
    if blocked then
        noticeText:ClearAllPoints()
        noticeText:SetPoint("TOPLEFT", notice, "TOPLEFT", 8, -6)
        noticeText:SetPoint("BOTTOMRIGHT", notice, "BOTTOMRIGHT", canFix and -(FIX_WIDTH + 16) or -8, 6)
        noticeText:SetText(problem .. " " .. advice)
    end
end

--- The notice's button. The first click asks to confirm; a second click within a few seconds
--- turns BugGrabber off for every character and reloads (Replace.Run).
function Window.Fix()
    if not ns.Replace.CanFix() then
        resetConfirm()
        return
    end
    if not confirming then
        confirming = true
        setLabel(fixButton, CONFIRM_LABEL)
        confirmTimer = C_Timer.NewTimer(CONFIRM_SECONDS, resetConfirm)
        return
    end
    resetConfirm()
    local ok, why = ns.Replace.Run()
    if not ok and ns.Say then
        ns.Say(why)
    end
end

--- Redraws the window from the store, if it is open.
function Window.Refresh()
    if not frame or not frame:IsShown() then
        return
    end
    layout()
    status:SetText(statusLine())
    shown = Store.Problems(filter)
    offset = math.min(offset, math.max(0, #shown - ROWS))
    local keep
    for _, problem in ipairs(shown) do
        if problem == selected then
            keep = problem
        end
    end
    selectProblem(keep or shown[1])
    drawList()
end

function Window.Show()
    if not frame then
        create()
    end
    local _, changed = Capture.Check()
    if changed and ns.Announce then
        ns.Announce()
    end
    frame:Show()
    hint:SetText("")
    Window.Refresh()
    Store.MarkRead()
    ns.Button.Update(0)
end

function Window.Hide()
    if frame then
        frame:Hide()
        resetConfirm()
    end
end

function Window.Toggle()
    if frame and frame:IsShown() then
        Window.Hide()
    else
        Window.Show()
    end
end

--- The copy hint for this client: Command+C on a Mac, Ctrl+C elsewhere (and when IsMacClient is
--- missing).
function Window.CopyHint()
    local isMac = type(IsMacClient) == "function" and IsMacClient()
    return isMac and "Press Command+C to copy, then Escape." or "Press Ctrl+C to copy, then Escape."
end

--- Highlights the report for the client's copy key.
function Window.Copy()
    if not frame or reportText == "" then
        return
    end
    edit:SetFocus()
    edit:HighlightText()
    hint:SetText(Window.CopyHint())
end

--- Puts the selected problem's Report link (ADR-0055) in the copy box, highlighted for the copy
--- key. Only for problems blamed on one of our four AddOns.
function Window.Report()
    if not frame or not selected or not ns.Report.CanReport(selected) then
        return
    end
    local url = ns.Report.Url(selected, reportInfo().names)
    if not url then
        return
    end
    reportText = url
    edit:SetText(url)
    edit:SetCursorPosition(0)
    scroll:SetVerticalScroll(0)
    meaning:SetText(ns.Report.HEADING)
    info:SetText(ns.Report.ClientHint())
    edit:SetFocus()
    edit:HighlightText()
    hint:SetText(Window.CopyHint())
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

--- The window's own background color (r, g, b), which every button label must be readable on.
function Window.Background()
    return BACKGROUND[1], BACKGROUND[2], BACKGROUND[3]
end

--- The notice, its text and its fix button, for the specs. Nil until the window first opens.
function Window.Notice()
    return notice, noticeText, fixButton
end

--- The status line under the title, for the specs. Nil until the window first opens.
function Window.Status()
    return status
end

--- The report EditBox and the copy hint under it, for the specs. Nil until the window first opens.
function Window.ReportBox()
    return edit, hint
end

--- The Report button, for the specs. Nil until the window first opens.
function Window.ReportButton()
    return reportButton
end

--- The close button at the top right, for the specs. Nil until the window first opens.
function Window.CloseButton()
    return closeButton
end
