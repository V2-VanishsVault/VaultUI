-- The Select component and its SelectItem rows (since contract 0.8; spec
-- docs/plan/select-and-swatch-picker.md section 2.8): the trigger, the popup list, picks and
-- callbacks, groups, option fonts, closing (outside, Escape, hidden, disabled, replaced), scrolling,
-- position, option validation, behaviour props, forceStates and pooled rows; the web look (since
-- contract 0.8, ADR-0057): the field trigger, the popover list and the purple accent rows.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env, session.ns.VaultComponentsLib
end

local function options()
    return {
        { value = "a", label = "Alpha" },
        { value = "b", label = "Bravo" },
        { value = "c", label = "Charlie" },
        { value = "d", label = "Delta", disabled = true },
    }
end

-- A Select anchored by one point to UIParent, so the stubs can compute its bottom edge.
local function new(VCL, env, props, y)
    props = props or {}
    if props.options == nil then
        props.options = options()
    end
    local sel = VCL.Select(env.UIParent, props)
    sel:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 100, y or -100)
    return sel
end

local function fillOf(ns, ref)
    local r, g, b, a = ns.Color.Resolve(ref, ns.Style.Tokens("Base"))
    return { r, g, b, a }
end

local function row(sel, value)
    for _, r in ipairs(sel.vcl.items) do
        if r.vcl.item.value == value then
            return r
        end
    end
end

local function recorder()
    local calls = {}
    return calls, function(widget, details)
        calls[#calls + 1] = { widget = widget, details = details }
    end
end

local function fontPath(fontString)
    return (fontString:GetFont())
end

local function fontSize(fontString)
    return select(2, fontString:GetFont())
end

local function popupOf(ns)
    return ns.Popup.Frame()
end

describe("Select", function()
    it("has its defaults: 200 x 32, the placeholder in muted-foreground, closed, a chevron", function()
        local session, VCL, env, ns = boot()
        local sel = new(VCL, env)
        assert.are.same({ 200, 32 }, { sel:GetWidth(), sel:GetHeight() })
        assert.is_true(sel.vcl.placeholder:IsShown())
        assert.are.equal("Select", sel.vcl.placeholder:GetText())
        assert.is_false(sel.vcl.value:IsShown())
        assert.are.same(fillOf(ns, "$muted-foreground"), { sel.vcl.placeholder:GetTextColor() })
        assert.is_false(sel:IsOpen())
        assert.is_false(VCL.IsPopupOpen())
        assert.are.equal("chevron-down", sel.vcl.icon.vcl.name)
        assert.are.equal(16, sel.vcl.icon:GetWidth())
        assert.are.same(fillOf(ns, "$input"), sel.vcl.box.fill._color)
        assert.are.same(fillOf(ns, "$field"), sel.vcl.box.inner._color)
        assert.are.same({}, session:errors())
    end)

    it("has Input's field look, its text inset by the frame, and no hover change", function()
        local session, VCL, env, ns = boot()
        local sel = new(VCL, env, { value = "a" })
        local root = VCL.ResolveStyle("Base", "Select", {}).parts.root
        local input = VCL.ResolveStyle("Base", "Input", {}).parts.root
        for _, key in ipairs({ "bg", "radius", "mask", "height", "paddingX" }) do
            assert.are.same(input[key], root[key])
        end
        assert.are.same(input.frame, root.frame)
        assert.is_nil(root.border)
        local tokens = ns.Style.Tokens("Base")
        local width = sel.vcl.box.frameWidth
        assert.is_true(width > 0)
        assert.are.equal(ns.Paint.FrameWidth(sel, tokens, "DEFAULT"), width)
        local padding = ns.Style.Scale(tokens, "space", "3") + width
        assert.are.same({ "LEFT", sel, "LEFT", padding, 0 }, sel.vcl.value._points[1])
        assert.are.same({ "RIGHT", sel, "RIGHT", -padding, 0 }, sel.vcl.icon._points[1])
        session:script(sel, "OnEnter")
        assert.is_true(sel:HasState("hover"))
        assert.are.same(fillOf(ns, "$input"), sel.vcl.box.fill._color)
        assert.are.same(fillOf(ns, "$field"), sel.vcl.box.inner._color)
        session:script(sel, "OnLeave")
        sel:SetDisabled(true)
        assert.are.same(fillOf(ns, "$field-disabled"), sel.vcl.box.inner._color)
        assert.are.same({}, session:errors())
    end)

    it("shows Input's focused look while open, and a popover list with a thin ring", function()
        local session, VCL, env, ns = boot()
        local sel = new(VCL, env, { value = "a" })
        sel:Open()
        assert.are.same(fillOf(ns, "$ring"), sel.vcl.box.fill._color)
        local ring = sel.vcl.box.ringTexture
        assert.is_true(ring:IsShown())
        assert.are.equal("field-ring", ring.vclName)
        assert.are.same(fillOf(ns, "$field-ring"), ring._vertex)
        assert.are.same(fillOf(ns, "$foreground"), sel.vcl.icon.vcl.lines[1]._color)
        local popup = VCL.ResolveStyle("Base", "Select", {}).parts.popup
        assert.are.same({ "thin", "$popover-ring" }, { popup.frame.width, popup.frame.color })
        assert.are.same(
            { "lg", true, "surface", "$popover" },
            { popup.radius, popup.mask, popup.shadow.preset, popup.bg }
        )
        -- The popup's own box: the frame in popover-ring, one pixel wide, over the popover fill.
        local box = sel.vcl.popupBox
        assert.are.equal(ns.Popup.BoxFrame(), box.frame)
        assert.are.equal(1, box.frameWidth)
        assert.are.same(fillOf(ns, "$popover-ring"), box.fill._color)
        assert.are.same(fillOf(ns, "$popover"), box.inner._color)
        assert.is_true(box.shadow.TOPLEFT:IsShown())
        sel:Close()
        assert.is_false(ring:IsShown())
        assert.are.same(fillOf(ns, "$input"), sel.vcl.box.fill._color)
        assert.are.same({}, session:errors())
    end)

    it("measures the popup frame and separators at the popup's final scale under a scaled parent", function()
        local session, VCL, env, ns = boot()
        local parent = env.CreateFrame("Frame", nil, env.UIParent)
        parent:SetScale(0.5)
        local sel = VCL.Select(parent, {
            options = {
                { value = "apple", label = "Apple", group = "Fruit" },
                { value = "leek", label = "Leek", group = "Vegetables" },
            },
        })
        sel:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 100, -100)
        sel:Open()
        local box = sel.vcl.popupBox
        local tokens = ns.Style.Tokens("Base")
        assert.are.equal(0.5, box.frame:GetEffectiveScale())
        -- One physical pixel at the popup's own scale (2 units at 0.5), not at the scale before.
        assert.are.equal(ns.Paint.FrameWidth(box.frame, tokens, "thin"), box.frameWidth)
        assert.are.equal(2, box.frameWidth)
        local line
        for _, entry in ipairs(sel.vcl.entries) do
            if entry.kind == "separator" then
                line = entry.extra.line
            end
        end
        assert.are.equal(ns.Paint.FrameWidth(line, tokens, "thin"), line:GetHeight())
        assert.are.equal(2, line:GetHeight())
        sel:Close()
        assert.are.same({}, session:errors())
    end)

    it("is 26 tall with 22-unit rows and small text at size sm", function()
        local _, VCL, env = boot()
        local sel = new(VCL, env, { size = "sm", value = "a" })
        assert.are.equal(26, sel:GetHeight())
        assert.are.equal(10, fontSize(sel.vcl.value))
        assert.are.equal(14, sel.vcl.icon:GetWidth())
        sel:Open()
        assert.are.equal(22, sel.vcl.items[1]:GetHeight())
        assert.are.equal(10, fontSize(sel.vcl.items[1].vcl.label))
        local md = new(VCL, env, { value = "a" })
        md:Open()
        assert.are.equal(26, md.vcl.items[1]:GetHeight())
    end)

    it("shows the selected label; an unknown value shows the placeholder and is kept", function()
        local _, VCL, env, ns = boot()
        local sel = new(VCL, env, { value = "b" })
        assert.is_true(sel.vcl.value:IsShown())
        assert.is_false(sel.vcl.placeholder:IsShown())
        assert.are.equal("Bravo", sel.vcl.value:GetText())
        assert.are.same(fillOf(ns, "$foreground"), { sel.vcl.value:GetTextColor() })
        sel:SetValue("zzz")
        assert.are.equal("zzz", sel:GetValue())
        assert.is_true(sel.vcl.placeholder:IsShown())
        assert.is_false(sel.vcl.value:IsShown())
        local custom = new(VCL, env, { placeholder = "Choose" })
        assert.are.equal("Choose", custom.vcl.placeholder:GetText())
    end)

    it("opens on a trigger click and closes on a second, calling onOpenChange both times", function()
        local session, VCL, env, ns = boot()
        local calls, fn = recorder()
        local sel = new(VCL, env, { onOpenChange = fn })
        sel:Click()
        assert.is_true(sel:IsOpen())
        assert.is_true(VCL.IsPopupOpen())
        assert.is_true(popupOf(ns):IsShown())
        assert.is_true(sel:HasState("open"))
        assert.are.equal(4, #sel.vcl.items)
        assert.are.equal("SelectItem", sel.vcl.items[1].vcl.component)
        assert.are.same({ open = true, reason = "trigger" }, calls[1].details)
        assert.are.equal(sel, calls[1].widget)
        sel:Click()
        assert.is_false(sel:IsOpen())
        assert.is_false(popupOf(ns):IsShown())
        assert.is_false(sel:HasState("open"))
        assert.are.same({ open = false, reason = "trigger" }, calls[2].details)
        assert.are.equal(2, #calls)
        -- A right click does nothing.
        sel:Click("RightButton")
        assert.is_false(sel:IsOpen())
        assert.are.same({}, session:errors())
    end)

    it("picks a row: closes, stores the value, calls onValueChange and shows the new label", function()
        local _, VCL, env, ns = boot()
        local changes, onChange = recorder()
        local opens, onOpen = recorder()
        local props = { value = "a", onValueChange = onChange, onOpenChange = onOpen }
        local sel = new(VCL, env, props)
        sel:Click()
        local bravo = row(sel, "b")
        bravo:Click()
        assert.is_false(sel:IsOpen())
        assert.is_false(popupOf(ns):IsShown())
        assert.are.equal("b", props.value)
        assert.are.equal("b", sel:GetValue())
        assert.are.equal(1, #changes)
        assert.are.same({ value = "b", previous = "a", label = "Bravo" }, changes[1].details)
        assert.are.equal("Bravo", sel.vcl.value:GetText())
        assert.are.same({ open = false, reason = "pick" }, opens[2].details)
    end)

    it("closes without onValueChange on the selected row; a disabled row neither picks nor closes", function()
        local _, VCL, env = boot()
        local changes, onChange = recorder()
        local sel = new(VCL, env, { value = "a", onValueChange = onChange })
        sel:Open()
        assert.is_true(row(sel, "a"):HasState("selected"))
        assert.is_true(row(sel, "a").vcl.indicator:IsShown())
        assert.is_false(row(sel, "b").vcl.indicator:IsShown())
        row(sel, "a"):Click()
        assert.is_false(sel:IsOpen())
        assert.are.equal(0, #changes)
        sel:Open()
        local delta = row(sel, "d")
        assert.is_true(delta:HasState("disabled"))
        -- Calling the script directly: a disabled Button would not even get the click.
        delta:GetScript("OnClick")(delta, "LeftButton")
        assert.is_true(sel:IsOpen())
        assert.are.equal("a", sel:GetValue())
        assert.are.equal(0, #changes)
    end)

    it("never calls back from SetValue, SetOptions, SetProps, Open or Close", function()
        local _, VCL, env = boot()
        local calls = 0
        local function count()
            calls = calls + 1
        end
        local sel = new(VCL, env, { onValueChange = count, onOpenChange = count })
        sel:SetValue("c")
        assert.are.equal("Charlie", sel.vcl.value:GetText())
        sel:Open()
        assert.is_true(sel:IsOpen())
        assert.is_true(row(sel, "c"):HasState("selected"))
        sel:SetValue("b")
        assert.is_true(row(sel, "b"):HasState("selected"))
        assert.is_false(row(sel, "c"):HasState("selected"))
        sel:SetOptions({ { value = "x", label = "X-ray" }, { value = "b", label = "Bravo" } })
        assert.are.equal(2, #sel.vcl.items)
        sel:SetProps({ value = "x" })
        assert.are.equal("X-ray", sel.vcl.value:GetText())
        sel:SetProps({ disabled = true })
        assert.is_false(sel:IsOpen())
        sel:SetProps({ disabled = false })
        sel:Open()
        sel:Close()
        assert.is_false(sel:IsOpen())
        assert.are.equal(0, calls)
    end)

    it("draws group headings, and separators before the second and later groups only", function()
        local _, VCL, env, ns = boot()
        local sel = new(VCL, env, {
            options = {
                { value = "apple", label = "Apple", group = "Fruit" },
                { value = "pear", label = "Pear", group = "Fruit" },
                { value = "leek", label = "Leek", group = "Vegetables" },
                { value = "rock", label = "Rock" },
            },
        })
        sel:Open()
        local kinds = {}
        for i, entry in ipairs(sel.vcl.entries) do
            kinds[i] = entry.kind
        end
        assert.are.same({ "heading", "row", "row", "separator", "heading", "row", "separator", "row" }, kinds)
        assert.are.equal("Fruit", sel.vcl.entries[1].extra.text:GetText())
        assert.are.equal("Vegetables", sel.vcl.entries[5].extra.text:GetText())
        assert.are.equal(22, sel.vcl.entries[1].extra.frame:GetHeight())
        assert.are.equal(9, sel.vcl.entries[4].extra.frame:GetHeight())
        assert.is_true(sel.vcl.entries[4].extra.line:IsShown())
        -- The separator's thickness is measured with Paint.FrameWidth ("thin": one pixel).
        local line = sel.vcl.entries[4].extra.line
        assert.are.equal(ns.Paint.FrameWidth(line, ns.Style.Tokens("Base"), "thin"), line:GetHeight())
        assert.is_false(sel.vcl.entries[4].extra.text:IsShown())
        -- 4 rows of 26, 2 headings of 22, 2 separators of 9, and the inset (3) twice.
        assert.are.equal(4 * 26 + 2 * 22 + 2 * 9 + 2 * 3, popupOf(ns):GetHeight())
        assert.are.equal(200, popupOf(ns):GetWidth())
    end)

    it("draws each option in its own font, and falls back with a note when it is not loaded", function()
        local session, VCL, env = boot()
        local good = "Interface\\AddOns\\Test\\good.ttf"
        local refused = "Interface\\AddOns\\Test\\refused.ttf"
        local raises = "Interface\\AddOns\\Test\\raises.ttf"
        session.world.fontResults = { [refused] = false, [raises] = "error" }
        local plexPath = VCL.Fonts.Path("plex-condensed")
        local setFonts = {}
        local sel = new(VCL, env, {
            value = "missing",
            options = {
                { value = "plain", label = "Plain" },
                { value = "game", label = "Game", font = "game" },
                { value = "good", label = "Good", font = good },
                { value = "refused", label = "Refused", font = refused },
                { value = "raises", label = "Raises", font = raises },
                { value = "plex", label = "Plex", font = "plex-condensed" },
                { value = "missing", label = "Missing", font = "vcl-missing-family" },
            },
        })
        local themeFont = fontPath(sel.vcl.value)
        -- The trigger names the selected option with the note.
        assert.are.equal("Missing (not loaded)", sel.vcl.value:GetText())
        sel:Open()
        for _, r in ipairs(sel.vcl.items) do
            local original = r.vcl.label.SetFont
            r.vcl.label.SetFont = function(self, path, ...)
                setFonts[#setFonts + 1] = path
                return original(self, path, ...)
            end
        end
        VCL.SetMode(VCL.GetMode())
        sel:SetProps({ notLoadedText = "(not loaded)" })
        local function note(value)
            local r = row(sel, value)
            return r.vcl.note:IsShown() and r.vcl.note:GetText() or nil
        end
        assert.are.equal(themeFont, fontPath(row(sel, "plain").vcl.label))
        assert.is_nil(note("plain"))
        assert.are.equal(env.STANDARD_TEXT_FONT, fontPath(row(sel, "game").vcl.label))
        assert.is_nil(note("game"))
        assert.are.equal(good, fontPath(row(sel, "good").vcl.label))
        assert.are.equal(12, fontSize(row(sel, "good").vcl.label))
        assert.is_nil(note("good"))
        assert.are.equal(themeFont, fontPath(row(sel, "refused").vcl.label))
        assert.are.equal("(not loaded)", note("refused"))
        assert.are.equal(themeFont, fontPath(row(sel, "raises").vcl.label))
        assert.are.equal("(not loaded)", note("raises"))
        -- A family key: its path, its size scaled by the family's scale.
        assert.are.equal(plexPath, fontPath(row(sel, "plex").vcl.label))
        assert.near(12 * 0.961, fontSize(row(sel, "plex").vcl.label), 1e-9)
        assert.are.equal(themeFont, fontPath(row(sel, "missing").vcl.label))
        assert.are.equal("(not loaded)", note("missing"))
        -- A family Path says is not ok is never tried.
        for _, path in ipairs(setFonts) do
            assert.are_not.equal("vcl-missing-family", path)
        end
        -- Nothing is reported for a font that is not loaded.
        assert.are.same({}, session:errors())
        sel:SetProps({ notLoadedText = "(missing)" })
        assert.are.equal("(missing)", note("refused"))
        assert.are.equal("Missing (missing)", sel.vcl.value:GetText())
        sel:SetValue("good")
        assert.are.equal("Good", sel.vcl.value:GetText())
        assert.are.equal(good, fontPath(sel.vcl.value))
        sel:SetValue("refused")
        assert.are.equal("Refused (missing)", sel.vcl.value:GetText())
        assert.are.equal(themeFont, fontPath(sel.vcl.value))
        assert.are.same({}, session:errors())
    end)

    it("keeps each option's font after the mode changes, and repaints the open list", function()
        local session, VCL, env, ns = boot()
        local path = "Interface\\AddOns\\Test\\good.ttf"
        local sel = new(VCL, env, { value = "good", options = { { value = "good", label = "Good", font = path } } })
        sel:Open()
        VCL.SetMode("light")
        session:flush()
        assert.are.equal(path, fontPath(sel.vcl.items[1].vcl.label))
        assert.are.equal(path, fontPath(sel.vcl.value))
        local tokens = ns.Style.Tokens("Base", "light")
        local r, g, b, a = ns.Color.Resolve("$foreground", tokens)
        assert.are.same({ r, g, b, a }, { sel.vcl.value:GetTextColor() })
        assert.is_true(sel:IsOpen())
    end)

    it("closes on a press outside the list and the trigger, and listens only while open", function()
        local session, VCL, env, ns = boot()
        local calls, fn = recorder()
        local sel = new(VCL, env, { onOpenChange = fn })
        local popup = popupOf(ns)
        assert.is_false(popup:IsEventRegistered("GLOBAL_MOUSE_DOWN"))
        sel:Click()
        assert.is_true(popup:IsEventRegistered("GLOBAL_MOUSE_DOWN"))
        popup._mouseOver = true
        session:fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        assert.is_true(sel:IsOpen())
        popup._mouseOver = false
        sel._mouseOver = true
        session:fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        assert.is_true(sel:IsOpen())
        sel._mouseOver = false
        session:fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        assert.is_false(sel:IsOpen())
        assert.are.same({ open = false, reason = "outside" }, calls[2].details)
        assert.is_false(popup:IsEventRegistered("GLOBAL_MOUSE_DOWN"))
    end)

    it("closes when the trigger hides, when disabled, and when another Select opens", function()
        local _, VCL, env = boot()
        local calls, fn = recorder()
        local sel = new(VCL, env, { onOpenChange = fn })
        sel:Click()
        sel:Hide()
        assert.is_false(sel:IsOpen())
        assert.are.equal("hidden", calls[2].details.reason)
        sel:Show()
        sel:Click()
        sel:SetDisabled(true)
        assert.is_false(sel:IsOpen())
        assert.are.equal("disabled", calls[4].details.reason)
        sel:Click()
        assert.is_false(sel:IsOpen())
        sel:Open()
        assert.is_false(sel:IsOpen())
        sel:SetDisabled(false)
        sel:Click()
        local other = new(VCL, env, {}, -300)
        other:Click()
        assert.is_false(sel:IsOpen())
        assert.is_true(other:IsOpen())
        assert.are.same({ open = false, reason = "replaced" }, calls[#calls].details)
        assert.is_true(VCL.ClosePopups())
        assert.is_false(other:IsOpen())
        assert.is_false(VCL.ClosePopups())
    end)

    it("closes on Escape and consumes it while unrestricted; restricted, the keyboard is off", function()
        local session, VCL, env, ns = boot()
        local calls, fn = recorder()
        local sel = new(VCL, env, { onOpenChange = fn })
        local popup = popupOf(ns)
        sel:Click()
        assert.is_true(popup:IsKeyboardEnabled())
        assert.is_true(session:key(popup, "A"))
        assert.is_true(sel:IsOpen())
        assert.is_false(session:key(popup, "ESCAPE"))
        assert.is_false(sel:IsOpen())
        assert.are.same({ open = false, reason = "escape" }, calls[2].details)
        assert.is_false(popup:IsKeyboardEnabled())
        session:flush()
        assert.is_true(popup:GetPropagateKeyboardInput())
        -- In combat: the keyboard goes off at once and the list stays.
        sel:Click()
        session:setCombat(true)
        assert.is_false(popup:IsKeyboardEnabled())
        assert.is_true(session:key(popup, "ESCAPE"))
        assert.is_true(sel:IsOpen())
        sel:Close()
        -- Opened in combat: no keyboard at all, but it works.
        sel:Click()
        assert.is_true(sel:IsOpen())
        assert.is_false(popup:IsKeyboardEnabled())
        session:fire("GLOBAL_MOUSE_DOWN", "LeftButton")
        assert.is_false(sel:IsOpen())
        session:setCombat(false)
        -- A restriction other than Chat turns it off; Chat does not.
        session:flush()
        sel:Click()
        session:setRestriction(env.Enum.AddOnRestrictionType.Chat, true)
        assert.is_true(popup:IsKeyboardEnabled())
        session:setRestriction(env.Enum.AddOnRestrictionType.Encounter, true)
        assert.is_false(popup:IsKeyboardEnabled())
        assert.are.same({}, session:errors())
    end)

    it("scrolls when there are more options than maxVisible, showing the selected row", function()
        local _, VCL, env, ns = boot()
        local list = {}
        for i = 1, 20 do
            list[i] = { value = "v" .. i, label = "Option " .. i }
        end
        local sel = new(VCL, env, { options = list, value = "v15", maxVisible = 5 })
        sel:Open()
        -- Rows sit in the ScrollArea's content, a child of its scroll frame.
        local area = sel.vcl.items[1]:GetParent():GetParent():GetParent()
        assert.is_true(sel.vcl.scrolling)
        assert.is_true(area:IsShown())
        assert.are.equal(5 * 26, area:GetHeight())
        assert.are.equal(5 * 26 + 2 * 3, popupOf(ns):GetHeight())
        assert.are.equal(20 * 26, area:GetContent():GetHeight())
        -- The selected row (top 14 * 26) in the middle: 14 * 26 - (5 * 26 - 26) / 2.
        assert.are.equal(14 * 26 - 2 * 26, area:GetScroll())
        assert.are.equal(3 * 26, area:GetProp("scrollStep"))
        -- A short list after it has no scroll area.
        local short = new(VCL, env, {}, -300)
        short:Open()
        assert.is_false(short.vcl.scrolling)
        assert.is_false(area:IsShown())
        assert.are.equal(ns.Popup.BoxFrame(), short.vcl.items[1]:GetParent())
    end)

    it("opens below the trigger, or above it when there is no room below", function()
        local _, VCL, env, ns = boot()
        local sel = new(VCL, env, { width = 160, popupWidth = 240 })
        sel:Open()
        local point, relativeTo, relativePoint, x, y = popupOf(ns):GetPoint(1)
        assert.are.same({ "TOPLEFT", sel, "BOTTOMLEFT", 0, -4 }, { point, relativeTo, relativePoint, x, y })
        assert.are.equal(240, popupOf(ns):GetWidth())
        assert.are.equal("FULLSCREEN_DIALOG", popupOf(ns):GetFrameStrata())
        sel:Close()
        -- Its bottom 20 above the screen's bottom: the list (4 rows, 110 tall) goes above.
        local low = new(VCL, env, {}, -(1080 - 52))
        low:Open()
        point, relativeTo, relativePoint, x, y = popupOf(ns):GetPoint(1)
        assert.are.same({ "BOTTOMLEFT", low, "TOPLEFT", 0, 4 }, { point, relativeTo, relativePoint, x, y })
        assert.are.equal("above", low.vcl.placement)
    end)

    it("skips bad options and repeated values, reporting once per call", function()
        local session, VCL, env = boot()
        local sel = new(VCL, env, {
            options = {
                { value = "a", label = "Alpha" },
                "nope",
                { value = true, label = "Bool" },
                { value = "b" },
                { value = "a", label = "Again" },
                { value = 2, label = "Two" },
            },
        })
        local got = sel:GetOptions()
        assert.are.equal(2, #got)
        assert.are.same({ "a", 2 }, { got[1].value, got[2].value })
        assert.are.equal(1, #session:errors())
        assert.matches("VCL.Select: option 2 needs a string or number value and a string label", session:errors()[1])
        sel:SetOptions({ { value = "x", label = "X" }, { value = "x", label = "Y" } })
        assert.are.equal(2, #session:errors())
        assert.matches("option 2 repeats the value x", session:errors()[2])
        -- GetOptions gives new tables.
        local first = sel:GetOptions()
        first[1].label = "changed"
        assert.are.equal("X", sel:GetOptions()[1].label)
        sel:SetOptions("bad")
        assert.matches("options must be a list", session:errors()[3])
        assert.are.same({}, sel:GetOptions())
    end)

    it("runs registered commands, waits for unregistered ones and refuses wrong values", function()
        local session, VCL, env = boot()
        local got
        VCL.RegisterCommand("test.pick", {
            run = function(args, widget, details)
                got = { args.which, widget, details.value }
            end,
        })
        local sel = new(VCL, env, { onValueChange = { command = "test.pick", args = { which = "w" } } })
        sel:Open()
        row(sel, "b"):Click()
        assert.are.same({ "w", sel, "b" }, got)

        local late = new(VCL, env, { onOpenChange = { command = "late.open" } })
        assert.is_true(late:IsDisabled())
        late:Click()
        assert.is_false(late:IsOpen())
        VCL.RegisterCommand("late.open", { run = function() end })
        assert.is_false(late:IsDisabled())
        late:Click()
        assert.is_true(late:IsOpen())
        late:Close()

        local wrong = new(VCL, env, { onValueChange = "Pick()" })
        assert.is_true(wrong:IsDisabled())
        assert.matches("VCL.Select: onValueChange", session:errors()[#session:errors()])
        wrong:SetOnValueChange(function() end)
        assert.is_false(wrong:IsDisabled())
        wrong:SetOnOpenChange(42)
        assert.is_true(wrong:IsDisabled())
        assert.are.equal(0.5, wrong:GetAlpha())
    end)

    it("styles the trigger as open with forceStates and shows no list", function()
        local session, VCL, env, ns = boot()
        local sel = new(VCL, env, { forceStates = { open = true } })
        assert.is_false(sel:IsOpen())
        assert.is_false(sel:HasState("open"))
        assert.is_false(popupOf(ns):IsShown())
        assert.are.same(fillOf(ns, "$ring"), sel.vcl.box.fill._color)
        assert.is_true(sel.vcl.box.ringTexture:IsShown())
        sel:SetProps({ forceStates = {} })
        assert.are.same(fillOf(ns, "$input"), sel.vcl.box.fill._color)
        assert.is_false(sel.vcl.box.ringTexture:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("paints rows with opaque accent fills and clears hover and pressed on hide and reuse", function()
        local session, VCL, env, ns = boot()
        local sel = new(VCL, env, { value = "a" })
        sel:Open()
        local bravo = row(sel, "b")
        assert.are.same(fillOf(ns, "$popover-foreground"), { bravo.vcl.label:GetTextColor() })
        local item = VCL.ResolveStyle("Base", "SelectItem", {}).parts
        assert.are.same({ "md", true, "sans" }, { item.root.radius, item.root.mask, item.label.font })
        assert.are.equal("$muted-foreground", item.indicator.color)
        local hovered = VCL.ResolveStyle("Base", "SelectItem", {}, { hover = true }).parts
        assert.are.equal("$accent-foreground", hovered.indicator.color)
        session:script(bravo, "OnEnter")
        assert.is_true(bravo:HasState("hover"))
        assert.are.same(fillOf(ns, "$accent"), bravo.vcl.box.fill._color)
        assert.are.same(fillOf(ns, "$accent-foreground"), { bravo.vcl.label:GetTextColor() })
        session:script(bravo, "OnMouseDown")
        assert.are.same(fillOf(ns, "$accent-pressed"), bravo.vcl.box.fill._color)
        assert.are.equal(1, fillOf(ns, "$accent-pressed")[4])
        -- A disabled row never takes hover or pressed.
        local delta = row(sel, "d")
        session:script(delta, "OnEnter")
        session:script(delta, "OnMouseDown")
        assert.is_false(delta:HasState("hover"))
        assert.is_false(delta:HasState("pressed"))
        sel:Close()
        assert.is_false(bravo:HasState("hover"))
        assert.is_false(bravo:HasState("pressed"))
        -- The trigger, hidden mid-press.
        session:script(sel, "OnEnter")
        session:script(sel, "OnMouseDown")
        assert.is_true(sel:HasState("hover"))
        sel:Hide()
        sel:Show()
        assert.is_false(sel:HasState("hover"))
        assert.is_false(sel:HasState("pressed"))
        -- Reopening reuses the pooled rows: no new frames.
        local before = ns.Widget.Count()
        sel:Open()
        assert.are.equal(before, ns.Widget.Count())
        assert.are.equal(bravo, row(sel, "b"))
        assert.is_false(bravo:HasState("hover"))
        assert.are.same({}, session:errors())
    end)
end)

describe("VCL.IsPopupOpen and VCL.ClosePopups", function()
    it("track the shared popup before, during and after", function()
        local _, VCL, env = boot()
        assert.is_false(VCL.IsPopupOpen())
        assert.is_false(VCL.ClosePopups())
        local calls, fn = recorder()
        local sel = new(VCL, env, { onOpenChange = fn })
        sel:Click()
        assert.is_true(VCL.IsPopupOpen())
        assert.is_true(VCL.ClosePopups())
        assert.is_false(VCL.IsPopupOpen())
        assert.is_false(sel:IsOpen())
        assert.are.same({ open = false, reason = "closeAll" }, calls[2].details)
    end)
end)

describe("the shared popup and the mouse wheel", function()
    it("takes the wheel over a short list so it never reaches the frames below", function()
        local session, VCL, env, ns = boot()
        local sel = new(VCL, env, { maxVisible = 8 })
        sel:Click()
        assert.is_true(sel:IsOpen())
        local popup = popupOf(ns)
        assert.is_true(popup:IsMouseWheelEnabled())
        assert.are.equal("function", type(popup:GetScript("OnMouseWheel")))
        session:script(popup, "OnMouseWheel", -1)
        assert.is_true(sel:IsOpen())
        sel:Close()
        assert.are.same({}, session:errors())
    end)
end)
