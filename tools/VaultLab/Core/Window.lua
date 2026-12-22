-- VaultLab's window: plain frames of our own, so it works when VaultComponentsLib is missing or is
-- the thing being probed. Not a named global frame. Drag the title to move it; the X closes it
-- (no Escape: that would mean writing into Blizzard's UISpecialFrames). It is built the first
-- time it is needed, never at load.
--
-- Left: the probes, grouped Shapes and HUD, each with its status letter. Right: the selected
-- probe's title, question and steps, the stage (ctx.stage), the last log lines, and a row of
-- buttons: Run, Pass, Fail, a one-line note, Report and Reset. Report opens a box with the
-- Markdown report selected, for the owner to copy.
local _, ns = ...

local Lab = ns.Lab
local Window = {}
ns.Window = Window

local PAD = 12
local LIST_WIDTH = 200
local RIGHT = PAD + LIST_WIDTH + PAD
local WIDTH = RIGHT + Lab.STAGE_WIDTH + PAD
local HEIGHT = 760
local ROW_HEIGHT = 18
local LOG_LINES = 8
local BACKGROUND = { 0.06, 0.06, 0.07, 0.97 }
local STATUS_COLORS = {
    pass = { 0.45, 0.85, 0.45 },
    fail = { 0.95, 0.4, 0.35 },
    error = { 0.95, 0.4, 0.35 },
    blocked = { 0.95, 0.65, 0.3 },
    missing = { 0.95, 0.65, 0.3 },
    ask = { 1, 0.85, 0.35 },
    waiting = { 0.6, 0.75, 1 },
    running = { 0.6, 0.75, 1 },
    info = { 0.75, 0.75, 0.75 },
}

local frame, stage
local parts = {}
Window.parts = parts
local rows, headers = {}, {}
local selected

local function font(region, size, r, g, b)
    region:SetFont(STANDARD_TEXT_FONT, size or 12, "")
    region:SetTextColor(r or 0.9, g or 0.88, b or 0.82, 1)
end

local function fill(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a)
    t:SetAllPoints(parent)
    return t
end

local function label(parent, size, r, g, b)
    local text = parent:CreateFontString(nil, "OVERLAY")
    font(text, size, r, g, b)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    text:SetWordWrap(true)
    return text
end

local function button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 22)
    b.bg = fill(b, "BACKGROUND", 0.2, 0.2, 0.23, 1)
    b.label = b:CreateFontString(nil, "OVERLAY")
    font(b.label, 12)
    b.label:SetPoint("CENTER")
    b.label:SetText(text)
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnClick", onClick)
    return b
end

local function setButtonColor(b, on, r, g, bl)
    if on then
        b.bg:SetColorTexture(r, g, bl, 1)
    else
        b.bg:SetColorTexture(0.2, 0.2, 0.23, 1)
    end
end

local function say(text)
    parts.message:SetText(text or "")
end

local function saveNote()
    if selected then
        Lab.SetNote(selected, parts.note:GetText() or "")
    end
end

-- ---------------------------------------------------------------------------------------------
-- The report box
-- ---------------------------------------------------------------------------------------------

local function buildReportBox()
    local box = CreateFrame("Frame", nil, frame)
    box:SetPoint("TOPLEFT", frame, "TOPLEFT", RIGHT, -36)
    box:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -PAD, PAD)
    box:SetFrameLevel(frame:GetFrameLevel() + 20)
    box:EnableMouse(true)
    fill(box, "BACKGROUND", 0.03, 0.03, 0.04, 1)
    local hint = label(box, 12, 1, 0.85, 0.35)
    hint:SetPoint("TOPLEFT", PAD, -PAD)
    hint:SetPoint("RIGHT", box, "RIGHT", -90, 0)
    hint:SetHeight(18)
    hint:SetText(
        (IsMacClient() and "Press Cmd+C" or "Press Ctrl+C") .. " to copy, then paste the report back to the agent."
    )
    local close = button(box, "Close", 70, function()
        box:Hide()
    end)
    close:SetPoint("TOPRIGHT", -PAD, -8)
    local scroll = CreateFrame("ScrollFrame", nil, box)
    scroll:SetPoint("TOPLEFT", PAD, -36)
    scroll:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    scroll:EnableMouseWheel(true)
    local edit = CreateFrame("EditBox", nil, scroll)
    edit:SetMultiLine(true)
    edit:SetAutoFocus(false)
    edit:SetFont(STANDARD_TEXT_FONT, 12, "")
    edit:SetTextColor(0.9, 0.9, 0.9, 1)
    edit:SetWidth(Lab.STAGE_WIDTH - 2 * PAD)
    scroll:SetScrollChild(edit)
    scroll:SetScript("OnMouseWheel", function(self, delta)
        local range = self:GetVerticalScrollRange()
        local offset = math.max(0, math.min(range, self:GetVerticalScroll() - delta * 40))
        self:SetVerticalScroll(offset)
    end)
    -- Read-only: whatever the player types is put back.
    edit:SetScript("OnTextChanged", function(self, userInput)
        if userInput then
            self:SetText(box.text or "")
            self:HighlightText()
        end
    end)
    edit:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    box.edit, box.scroll = edit, scroll
    box:Hide()
    parts.reportBox = box
    return box
end

--- Opens the report box with Lab.Report() selected for copying.
function Window.OpenReport()
    Window.Show()
    local box = parts.reportBox or buildReportBox()
    box.text = Lab.Report()
    box:Show()
    box.edit:SetText(box.text)
    box.scroll:UpdateScrollChildRect()
    box.edit:SetFocus()
    box.edit:HighlightText()
    return box.text
end

-- ---------------------------------------------------------------------------------------------
-- Building
-- ---------------------------------------------------------------------------------------------

local function build()
    frame = CreateFrame("Frame", nil, UIParent)
    frame:SetSize(WIDTH, HEIGHT)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    fill(frame, "BACKGROUND", BACKGROUND[1], BACKGROUND[2], BACKGROUND[3], BACKGROUND[4])
    parts.frame = frame

    local titleBar = CreateFrame("Frame", nil, frame)
    titleBar:SetPoint("TOPLEFT")
    titleBar:SetPoint("TOPRIGHT")
    titleBar:SetHeight(28)
    titleBar:EnableMouse(true)
    titleBar:RegisterForDrag("LeftButton")
    titleBar:SetScript("OnDragStart", function()
        frame:StartMoving()
    end)
    titleBar:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
    end)
    fill(titleBar, "BORDER", 0.12, 0.12, 0.14, 1)
    local title = label(titleBar, 14, 0.56, 0.83, 1)
    title:SetPoint("LEFT", PAD, 0)
    title:SetHeight(18)
    title:SetText("VaultLab (dev only)")
    parts.titleBar = titleBar

    local close = button(titleBar, "X", 24, function()
        Window.Hide()
    end)
    close:SetPoint("RIGHT", -4, 0)
    parts.close = close

    -- The probe list.
    local list = CreateFrame("Frame", nil, frame)
    list:SetPoint("TOPLEFT", PAD, -36)
    list:SetPoint("BOTTOMLEFT", PAD, PAD)
    list:SetWidth(LIST_WIDTH)
    fill(list, "BACKGROUND", 0.09, 0.09, 0.1, 1)
    parts.list = list

    -- The selected probe.
    local probeTitle = label(frame, 14, 1, 1, 1)
    probeTitle:SetPoint("TOPLEFT", RIGHT, -36)
    probeTitle:SetWidth(Lab.STAGE_WIDTH)
    probeTitle:SetHeight(18)
    parts.title = probeTitle

    local question = label(frame, 12)
    question:SetPoint("TOPLEFT", probeTitle, "BOTTOMLEFT", 0, -4)
    question:SetWidth(Lab.STAGE_WIDTH)
    question:SetHeight(30)
    parts.question = question

    local steps = label(frame, 11, 0.75, 0.75, 0.75)
    steps:SetPoint("TOPLEFT", question, "BOTTOMLEFT", 0, -4)
    steps:SetWidth(Lab.STAGE_WIDTH)
    steps:SetHeight(84)
    parts.steps = steps

    local ask = label(frame, 12, 1, 0.85, 0.35)
    ask:SetPoint("TOPLEFT", steps, "BOTTOMLEFT", 0, -4)
    ask:SetWidth(Lab.STAGE_WIDTH)
    ask:SetHeight(16)
    parts.ask = ask

    stage = CreateFrame("Frame", nil, frame)
    stage:SetPoint("TOPLEFT", ask, "BOTTOMLEFT", 0, -4)
    stage:SetSize(Lab.STAGE_WIDTH, Lab.STAGE_HEIGHT)
    fill(stage, "BACKGROUND", 0.16, 0.16, 0.18, 1)
    parts.stage = stage

    local log = label(frame, 11, 0.8, 0.8, 0.8)
    log:SetPoint("TOPLEFT", stage, "BOTTOMLEFT", 0, -6)
    log:SetWidth(Lab.STAGE_WIDTH)
    log:SetHeight(LOG_LINES * 13)
    parts.log = log

    -- The button row.
    local run = button(frame, "Run", 60, function()
        if not selected then
            return
        end
        local ok, why = Lab.Run(selected)
        if not ok then
            say(why)
        end
    end)
    run:SetPoint("BOTTOMLEFT", RIGHT, PAD)
    parts.run = run

    local pass = button(frame, "Pass", 50, function()
        if selected then
            saveNote()
            Lab.SetVerdict(selected, Lab.Result(selected) and Lab.Result(selected).verdict ~= "pass" and "pass" or nil)
        end
    end)
    pass:SetPoint("LEFT", run, "RIGHT", 6, 0)
    parts.pass = pass

    local fail = button(frame, "Fail", 50, function()
        if selected then
            saveNote()
            Lab.SetVerdict(selected, Lab.Result(selected) and Lab.Result(selected).verdict ~= "fail" and "fail" or nil)
        end
    end)
    fail:SetPoint("LEFT", pass, "RIGHT", 6, 0)
    parts.fail = fail

    local reset = button(frame, "Reset", 56, function()
        Lab.Reset()
        say("Every probe change is undone.")
    end)
    reset:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    parts.reset = reset

    local report = button(frame, "Report", 64, function()
        Window.OpenReport()
    end)
    report:SetPoint("RIGHT", reset, "LEFT", -6, 0)
    parts.report = report

    local note = CreateFrame("EditBox", nil, frame)
    note:SetPoint("LEFT", fail, "RIGHT", 10, 0)
    note:SetPoint("RIGHT", report, "LEFT", -10, 0)
    note:SetHeight(22)
    note:SetAutoFocus(false)
    note:SetMaxLetters(Lab.NOTE_MAX)
    note:SetFont(STANDARD_TEXT_FONT, 12, "")
    note:SetTextColor(0.95, 0.95, 0.95, 1)
    note:SetTextInsets(6, 6, 0, 0)
    fill(note, "BACKGROUND", 0.12, 0.12, 0.14, 1)
    note:SetScript("OnEnterPressed", function(self)
        saveNote()
        self:ClearFocus()
    end)
    note:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    note:SetScript("OnEditFocusLost", function()
        saveNote()
    end)
    parts.note = note

    local message = label(frame, 11, 1, 0.85, 0.35)
    message:SetPoint("BOTTOMLEFT", run, "TOPLEFT", 0, 4)
    message:SetWidth(Lab.STAGE_WIDTH)
    message:SetHeight(14)
    parts.message = message

    frame:Hide()
end

local function ensure()
    if not frame then
        build()
    end
    return frame
end

-- ---------------------------------------------------------------------------------------------
-- Refresh
-- ---------------------------------------------------------------------------------------------

local function row(index)
    local r = rows[index]
    if r then
        return r
    end
    r = CreateFrame("Button", nil, parts.list)
    r:SetSize(LIST_WIDTH - 8, ROW_HEIGHT)
    r.bg = fill(r, "BACKGROUND", 0.3, 0.45, 0.7, 0)
    r.text = r:CreateFontString(nil, "OVERLAY")
    font(r.text, 12)
    r.text:SetPoint("LEFT", 4, 0)
    r.text:SetPoint("RIGHT", -4, 0)
    r.text:SetJustifyH("LEFT")
    r.text:SetWordWrap(false)
    r:RegisterForClicks("LeftButtonUp")
    r:SetScript("OnClick", function(self)
        Window.Select(self.id)
    end)
    rows[index] = r
    return r
end

local function header(index)
    local h = headers[index]
    if not h then
        h = parts.list:CreateFontString(nil, "OVERLAY")
        font(h, 12, 0.56, 0.83, 1)
        h:SetJustifyH("LEFT")
        headers[index] = h
    end
    return h
end

local function refreshList()
    local y, used, groupsUsed = -6, 0, 0
    for _, group in ipairs(Lab.GROUPS) do
        groupsUsed = groupsUsed + 1
        local h = header(groupsUsed)
        h:ClearAllPoints()
        h:SetPoint("TOPLEFT", parts.list, "TOPLEFT", 6, y)
        h:SetText(group)
        h:Show()
        y = y - ROW_HEIGHT
        local specs = Lab.List(group)
        if #specs == 0 then
            y = y - 4
        end
        for _, spec in ipairs(specs) do
            used = used + 1
            local r = row(used)
            r.id = spec.id
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", parts.list, "TOPLEFT", 4, y)
            local letter = Lab.Letter(spec.id)
            local record = Lab.Result(spec.id)
            local color = record and STATUS_COLORS[record.status] or { 0.5, 0.5, 0.5 }
            r.text:SetText(string.format("[%s] %s %s", letter, spec.id, spec.title))
            r.text:SetTextColor(color[1], color[2], color[3], 1)
            r.bg:SetColorTexture(0.3, 0.45, 0.7, spec.id == selected and 0.45 or 0)
            r:Show()
            y = y - ROW_HEIGHT
        end
        y = y - 6
    end
    for i = used + 1, #rows do
        rows[i]:Hide()
    end
end

local function refreshProbe()
    local spec = selected and Lab.Get(selected)
    if not spec then
        parts.title:SetText("Pick a probe on the left.")
        parts.question:SetText("")
        parts.steps:SetText("")
        parts.ask:SetText("")
        parts.log:SetText("")
        return
    end
    parts.title:SetText(spec.id .. ": " .. spec.title)
    parts.question:SetText(spec.question)
    local lines = {}
    for i, step in ipairs(spec.steps) do
        lines[#lines + 1] = i .. ". " .. step
    end
    lines[#lines + 1] = "Expected: " .. spec.expected
    parts.steps:SetText(table.concat(lines, "\n"))
    local record = Lab.Result(spec.id)
    if not record then
        parts.ask:SetText("Not run yet.")
        parts.log:SetText("")
        setButtonColor(parts.pass, false)
        setButtonColor(parts.fail, false)
        if not parts.note:HasFocus() then
            parts.note:SetText("")
        end
        return
    end
    local status = record.status .. (record.detail and (": " .. record.detail) or "")
    if record.ask then
        parts.ask:SetText("Needs your eyes: " .. record.ask .. " (" .. status .. ")")
    else
        parts.ask:SetText(status)
    end
    local log, first = {}, math.max(1, #record.log - LOG_LINES + 1)
    for i = first, #record.log do
        log[#log + 1] = record.log[i]
    end
    parts.log:SetText(table.concat(log, "\n"))
    setButtonColor(parts.pass, record.verdict == "pass", 0.2, 0.5, 0.25)
    setButtonColor(parts.fail, record.verdict == "fail", 0.6, 0.2, 0.18)
    if not parts.note:HasFocus() then
        parts.note:SetText(record.note or "")
    end
end

--- Redraws the window when it is built.
function Window.Refresh()
    if not frame then
        return
    end
    refreshList()
    refreshProbe()
end

-- ---------------------------------------------------------------------------------------------
-- Public
-- ---------------------------------------------------------------------------------------------

--- The stage probes draw on, building the window (hidden) if needed.
function Window.Stage()
    ensure()
    return stage
end

function Window.Select(id)
    ensure()
    local spec = Lab.Get(id)
    if spec then
        if selected ~= spec.id then
            say("")
        end
        selected = spec.id
    end
    Window.Refresh()
end

function Window.Selected()
    return selected
end

function Window.Show()
    ensure()
    if not selected then
        local first = Lab.List()[1]
        selected = first and first.id or nil
    end
    frame:Show()
    Window.Refresh()
end

function Window.Hide()
    if frame then
        frame:Hide()
    end
end

function Window.IsShown()
    return frame ~= nil and frame:IsShown()
end

function Window.Toggle()
    if Window.IsShown() then
        Window.Hide()
    else
        Window.Show()
    end
end

--- Shows the window with a probe selected.
function Window.Open(id)
    Window.Select(id)
    Window.Show()
end
