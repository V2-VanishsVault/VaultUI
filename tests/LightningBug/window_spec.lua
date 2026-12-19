-- Lightning Bug's window when VaultComponentsLib is loaded: every button's label stays readable on
-- the window's own dark background in both modes, and the blocked notice's two-click fix button
-- works through the library's buttons (SetLabel and named commands) as it does with plain ones.
-- The close button at the top right is the library's IconButton when it has one, and Lightning
-- Bug's own drawn X otherwise.

local ADDON = "!LightningBug"
local STATES = { "none", "hover", "pressed" }
local PAD = 12
local GOLD = { 1, 0.83, 0.35, 1 }

--- Boots Lightning Bug with the library (and VaultUI when `withVaultUI`), records every button the
--- window asks the library for, and opens the window. `blocked` puts a standalone BugGrabber first.
--- `prepare(VCL)` runs before the window opens (to replace or remove VCL.IconButton).
local function boot(withVaultUI, blocked, prepare)
    local session = Harness.new()
    if blocked then
        session.world.installed.BugSack = { Title = "BugSack" }
        session:takeHandlerSlot("!BugGrabber", { global = "BugGrabber" })
    end
    local names = { ADDON, "VaultComponentsLib" }
    if withVaultUI then
        names[#names + 1] = "VaultUI"
    end
    session:boot(names)
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    local made = {}
    local original = VCL.Button
    VCL.Button = function(parent, props)
        local button = original(parent, props)
        made[#made + 1] = { label = props.label, variant = props.variant or "default", button = button }
        return button
    end
    if prepare then
        prepare(VCL, session)
    end
    local ns = session.ns[ADDON]
    ns.Window.Show()
    session:flush()
    return session, ns, VCL, made
end

--- A spec-local VCL.IconButton that records its calls and returns a plain Button frame.
local function iconButtonRecorder(calls)
    return function(VCL, session)
        VCL.IconButton = function(parent, props)
            calls[#calls + 1] = props
            return session.env.CreateFrame("Button", nil, parent)
        end
    end
end

--- Checks Lightning Bug's own X: two gold lines of thickness 2, a click that hides the window,
--- and "Close" in GameTooltip with the hover fill while the mouse is over it.
local function checkOwnClose(session, ns)
    local close = ns.Window.CloseButton()
    assert.is_not_nil(close)
    assert.is_nil(close.vcl)
    assert.are.equal(24, close:GetWidth())
    assert.are.equal(24, close:GetHeight())
    assert.are.same({ "CENTER", close:GetParent(), "TOPRIGHT", -21, -20 }, { close:GetPoint(1) })
    local ends = { { 7, -7, 17, -17 }, { 17, -7, 7, -17 } }
    assert.are.equal(2, #close.lines)
    for i, line in ipairs(close.lines) do
        assert.are.equal(2, line:GetThickness())
        assert.are.same(GOLD, line._color)
        local sp, sr, sx, sy = line:GetStartPoint()
        local ep, er, ex, ey = line:GetEndPoint()
        assert.are.same({ "TOPLEFT", close, ends[i][1], ends[i][2] }, { sp, sr, sx, sy })
        assert.are.same({ "TOPLEFT", close, ends[i][3], ends[i][4] }, { ep, er, ex, ey })
    end
    local tooltip = session.env.GameTooltip
    assert.is_false(close.hover:IsShown())
    assert.are.same({ 1, 0.83, 0.35, 0.15 }, close.hover._color)
    session:script(close, "OnEnter")
    assert.is_true(close.hover:IsShown())
    assert.is_true(tooltip:IsShown())
    assert.are.equal(close, tooltip._owner)
    assert.are.same({ "Close" }, tooltip._lines)
    session:script(close, "OnLeave")
    assert.is_false(close.hover:IsShown())
    assert.is_false(tooltip:IsShown())
    assert.is_true(ns.Window.IsShown())
    session:script(close, "OnClick", "LeftButton")
    assert.is_false(ns.Window.IsShown())
end

--- The label's contrast against what is behind it: the button's fill, laid over the window's
--- background when the fill is see-through, or the window's background when there is no fill.
local function labelContrast(VCL, ns, variant, state)
    local C = VCL.Color
    local states = state ~= "none" and { [state] = true } or nil
    local resolved =
        VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Button", { variant = variant, size = "sm" }, states)
    local root = resolved.parts.root
    local fgRef = (resolved.parts.label and resolved.parts.label.color) or root.fg
    local fr, fg, fb = C.Resolve(fgRef, resolved.tokens)
    local wr, wg, wb = ns.Window.Background()
    local br, bgr, bb, ba = C.Resolve(root.bg, resolved.tokens)
    if br and ba and ba > 0 then
        wr = br * ba + wr * (1 - ba)
        wg = bgr * ba + wg * (1 - ba)
        wb = bb * ba + wb * (1 - ba)
    end
    return C.Contrast(fr, fg, fb, wr, wg, wb)
end

describe("the window's library buttons", function()
    it("asks the library for every button, with a fill of its own", function()
        local _, ns, _, made = boot(false)
        assert.is_true(ns.Window.IsShown())
        assert.are.equal(6, #made) -- the fix button, Copy, Report, Full / short, Session / all, Clear all
        for _, entry in ipairs(made) do
            assert.is_true(entry.variant ~= "ghost" and entry.variant ~= "outline", entry.label)
            assert.are_not.equal("Close", entry.label)
        end
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("keeps every label readable on the window's background, in both modes and every state", function()
        for _, withVaultUI in ipairs({ false, true }) do
            local session, ns, VCL, made = boot(withVaultUI)
            for _, mode in ipairs({ "dark", "light" }) do
                VCL.SetMode(mode)
                session:flush()
                for _, entry in ipairs(made) do
                    for _, state in ipairs(STATES) do
                        local ratio = labelContrast(VCL, ns, entry.variant, state)
                        assert.is_true(
                            ratio >= 4.5,
                            string.format(
                                "%s (%s, %s, %s, VaultUI %s): %.2f:1",
                                entry.label,
                                entry.variant,
                                mode,
                                state,
                                tostring(withVaultUI),
                                ratio
                            )
                        )
                    end
                end
            end
            -- Restyling while the window is open breaks nothing.
            assert.is_true(ns.Window.IsShown())
            assert.are.equal(0, ns.Capture.internalErrors)
        end
    end)
end)

describe("the fix button made by the library", function()
    it("asks to confirm on the first click, then turns BugGrabber off and reloads", function()
        local session, ns = boot(false, true)
        local notice, text, fix = ns.Window.Notice()
        assert.is_true(notice:IsShown())
        assert.is_not_nil(fix.vcl)
        assert.are.equal("Turn off BugGrabber and reload", fix:GetLabel())
        session:script(fix, "OnClick", "LeftButton")
        assert.matches("again", fix:GetLabel())
        assert.are.equal(0, #session.world.addonCalls)
        session:script(fix, "OnClick", "LeftButton")
        assert.is_true(session.world.reloadRequested)
        assert.are.same({
            { "DisableAddOn", "!BugGrabber", 1 },
            { "DisableAddOn", "BugSack", 1 },
            { "SaveAddOns" },
            { "Reload" },
        }, session.world.addonCalls)
        assert.is_false(fix:IsShown())
        assert.matches("/reload", text:GetText())
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("forgets the first click after a few seconds", function()
        local session, ns = boot(false, true)
        local _, _, fix = ns.Window.Notice()
        session:script(fix, "OnClick", "LeftButton")
        assert.matches("again", fix:GetLabel())
        session:flush() -- the confirmation timer runs out
        assert.are.equal("Turn off BugGrabber and reload", fix:GetLabel())
        session:script(fix, "OnClick", "LeftButton")
        assert.are.equal(0, #session.world.addonCalls)
        assert.matches("again", fix:GetLabel())
    end)
end)

describe("when the library's Button fails", function()
    it("falls back to plain buttons and /lbug status says why", function()
        local session = Harness.new()
        session:boot({ ADDON, "VaultComponentsLib" })
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        VCL.Button = function()
            error("test failure in VCL.Button", 0)
        end
        local ns = session.ns[ADDON]
        ns.Window.Show()
        session:flush()
        assert.is_true(ns.Window.IsShown())
        assert.are.equal("test failure in VCL.Button", ns.Window.libraryError)
        local from = #session:chat()
        session.env.SlashCmdList.LIGHTNINGBUG("status")
        local found = false
        for i = from + 1, #session:chat() do
            if
                string.find(
                    session:chat()[i],
                    "plain buttons because VaultComponentsLib's Button failed: test failure",
                    1,
                    true
                )
            then
                found = true
            end
        end
        assert.is_true(found)
    end)
end)

describe("the window's library buttons", function()
    local function lab(VCL, color)
        local L, C, H = VCL.Color.ToOKLCH(color[1], color[2], color[3])
        return L, C * math.cos(math.rad(H)), C * math.sin(math.rad(H))
    end

    -- In game (2026-12-18) three buttons were near-pure red and hover did not show, and every
    -- label carried the font template's black shadow.
    it("are neutral gray for everyday actions, change visibly on hover and have no text shadow", function()
        for _, withVaultUI in ipairs({ false, true }) do
            local session, _, VCL, made = boot(withVaultUI)
            local variants = {}
            for _, m in ipairs(made) do
                variants[m.label] = m.variant
                local button = m.button
                -- The web look (ADR-0057): box.fill is the frame, which keeps its color; the face
                -- is box.inner. A neutral button's face turns $field-hover; a gradient button
                -- fades in its hover face (a brighter radial face over $T-face-shade).
                local rest = button.vcl.box.inner._color
                button:GetScript("OnEnter")(button)
                session:flush()
                local hover
                if m.variant == "neutral" then
                    hover = button.vcl.box.inner._color
                else
                    local face = button.vcl.face
                    assert.is_true(face.hoverOn, m.label .. " fades its hover face in")
                    hover = face.hoverBox.inner._color
                end
                local L1, a1, b1 = lab(VCL, rest)
                local L2, a2, b2 = lab(VCL, hover)
                local d = math.sqrt((L1 - L2) ^ 2 + (a1 - a2) ^ 2 + (b1 - b2) ^ 2)
                assert.is_true(d >= 0.05, m.label .. " hover looks the same as rest: " .. d)
                button:GetScript("OnLeave")(button)
                local x, y = button.vcl.label:GetShadowOffset()
                local _, _, _, alpha = button.vcl.label:GetShadowColor()
                assert.is_true((x == 0 and y == 0) or alpha == 0, m.label .. " label has a shadow")
            end
            assert.is_nil(variants.Close)
            assert.are.equal("neutral", variants["Full / short"])
            assert.are.equal("neutral", variants["Session / all"])
            assert.are.equal("default", variants.Copy)
            assert.are.equal("destructive", variants["Clear all"])
        end
    end)
end)

describe("the close button", function()
    it("is the library's IconButton when the library has one", function()
        local calls = {}
        local _, ns, _, made = boot(false, false, iconButtonRecorder(calls))
        assert.are.equal(1, #calls)
        local props = calls[1]
        assert.are.equal("x", props.icon)
        assert.are.equal("Close", props.label)
        assert.are.equal("neutral", props.variant)
        assert.are.equal("sm", props.size)
        local close = ns.Window.CloseButton()
        assert.is_not_nil(close)
        assert.are.same({ "CENTER", close:GetParent(), "TOPRIGHT", -21, -20 }, { close:GetPoint(1) })
        assert.are.equal(6, #made)
        for _, entry in ipairs(made) do
            assert.are_not.equal("Close", entry.label)
        end
        assert.is_true(ns.Window.IsShown())
        props.onClick()
        assert.is_false(ns.Window.IsShown())
        assert.is_nil(ns.Window.libraryError)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("leaves room for itself at the end of the status line", function()
        local _, ns = boot(false, false, iconButtonRecorder({}))
        local status = ns.Window.Status()
        local found = false
        for i = 1, status:GetNumPoints() do
            local point, _, relativePoint, x = status:GetPoint(i)
            if point == "RIGHT" then
                found = true
                assert.are.equal("RIGHT", relativePoint)
                assert.are.equal(-(PAD + 26 + 8), x)
            end
        end
        assert.is_true(found)
    end)

    it("puts Copy at the bottom right, with no Close button at the bottom", function()
        local _, _, _, made = boot(false)
        local copy
        for _, entry in ipairs(made) do
            assert.are_not.equal("Close", entry.label)
            if entry.label == "Copy" then
                copy = entry.button
            end
        end
        assert.is_not_nil(copy)
        assert.are.same({ "BOTTOMRIGHT", -PAD, PAD }, { copy:GetPoint(1) })
    end)

    it("uses the real IconButton when the library has one", function()
        local session, ns, VCL = boot(false)
        if type(VCL.IconButton) ~= "function" then
            return -- the IconButton unit has not landed yet
        end
        local close = ns.Window.CloseButton()
        assert.are.equal("x", close:GetProp("icon"))
        session:script(close, "OnClick", "LeftButton")
        assert.is_false(ns.Window.IsShown())
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("is Lightning Bug's own X when the library has no IconButton", function()
        local session, ns = boot(false, false, function(VCL)
            VCL.IconButton = nil
        end)
        checkOwnClose(session, ns)
        assert.is_nil(ns.Window.libraryError)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("is Lightning Bug's own X without the library", function()
        local session = Harness.new()
        session:boot({ ADDON })
        local ns = session.ns[ADDON]
        ns.Window.Show()
        session:flush()
        checkOwnClose(session, ns)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("is Lightning Bug's own X when VCL.IconButton raises an error", function()
        local session, ns = boot(false, false, function(VCL)
            VCL.IconButton = function()
                error("test failure in VCL.IconButton", 0)
            end
        end)
        checkOwnClose(session, ns)
        assert.are.equal("test failure in VCL.IconButton", ns.Window.libraryError)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)

    it("is Lightning Bug's own X when VCL.IconButton returns nothing", function()
        local session, ns = boot(false, false, function(VCL)
            VCL.IconButton = function() end
        end)
        checkOwnClose(session, ns)
        assert.are.equal("VCL.IconButton returned nothing", ns.Window.libraryError)
        assert.are.equal(0, ns.Capture.internalErrors)
    end)
end)

describe("Lightning Bug's copy hint", function()
    --- Opens the window (no library) with one stored error selected, sets up the client with
    --- `prepare(session)`, presses Copy, and returns the session, the report box and the hint.
    local function copy(prepare)
        local session = Harness.new()
        session:boot({ ADDON })
        local ns = session.ns[ADDON]
        session.env.geterrorhandler()("Interface/AddOns/Foo/Core.lua:12: attempt to index a nil value")
        session:flush()
        if prepare then
            prepare(session)
        end
        ns.Window.Show()
        session:flush()
        ns.Window.Copy()
        local edit, hint = ns.Window.ReportBox()
        assert.are.equal(0, ns.Capture.internalErrors)
        return session, edit, hint
    end

    it("asks for Command+C on a Mac client", function()
        local _, edit, hint = copy(function(session)
            session.world.mac = true
        end)
        assert.is_true(edit:HasFocus())
        assert.is_true(edit._highlighted)
        assert.are.equal("Press Command+C to copy, then Escape.", hint:GetText())
    end)

    it("asks for Ctrl+C on any other client", function()
        local _, edit, hint = copy()
        assert.is_true(edit:HasFocus())
        assert.are.equal("Press Ctrl+C to copy, then Escape.", hint:GetText())
    end)

    it("asks for Ctrl+C when the client has no IsMacClient", function()
        local _, _, hint = copy(function(session)
            session.env.IsMacClient = nil
        end)
        assert.are.equal("Press Ctrl+C to copy, then Escape.", hint:GetText())
    end)

    it("Escape gives the keys back to the game and takes the hint away, but leaves the window open", function()
        local session, edit, hint = copy(function(s)
            s.world.mac = true
        end)
        local ns = session.ns[ADDON]
        session:script(edit, "OnEscapePressed")
        assert.is_false(edit:HasFocus())
        assert.are.equal("", hint:GetText())
        assert.is_true(ns.Window.IsShown())
    end)
end)
