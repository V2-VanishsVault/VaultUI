-- The Font Manager page, id "fonts" (Pages/Fonts.lua; build spec vcl-media.md section 5.2, with
-- select-and-swatch-picker.md section 7): the preview, the four role Selects and "Show all", the
-- font list by group with its Switches, tags and two-line statuses, the reload line, the Korean
-- and Chinese line. There is no import section (ADR-0052).

local MEDIA = "Interface\\AddOns\\VaultUI_Media\\Fonts"
local OTHER_PATH = "Interface\\AddOns\\OtherAddOn\\Other.ttf"

local RELOAD_TEXT = "VaultUI uses this at once. Other AddOns see the change after /reload."
local CJK_TEXT = "Your game language uses the game's own fonts. The fonts here cover Latin letters only."

local function pack()
    local function file(key, name, family, cyrillic, command, path)
        return {
            key = key,
            name = name,
            family = family,
            weight = 400,
            file = path,
            cyrillic = cyrillic,
            command = command,
            tabular = false,
            bytes = 1,
            licence = "OFL-1.1",
        }
    end
    return {
        name = "VaultUI Media",
        version = "1.0.0",
        contract = "0.8",
        folder = MEDIA,
        files = {
            file("source-sans-3-regular", "Vault Source Sans 3", "source-sans-3", true, true, "S\\S-Regular.ttf"),
            file("lexend-regular", "Vault Lexend", "lexend", false, false, "L\\L-Regular.ttf"),
            file("fira-code-regular", "Vault Fira Code", "fira-code", true, true, "F\\F.ttf"),
            file("exo-2-regular", "Vault Exo 2", "exo-2", true, false, "E\\E.ttf"),
            file("cinzel-bold", "Vault Cinzel Bold", "cinzel", false, false, "C\\C-Bold.ttf"),
        },
        families = {
            ["source-sans-3"] = { label = "Source Sans 3", group = "clean", regular = "source-sans-3-regular" },
            lexend = { label = "Lexend", group = "clean", regular = "lexend-regular" },
            ["fira-code"] = { label = "Fira Code", group = "mono", regular = "fira-code-regular" },
            ["exo-2"] = { label = "Exo 2", group = "futuristic", regular = "exo-2-regular" },
            cinzel = { label = "Cinzel", group = "fantasy", bold = "cinzel-bold", headingsOnly = true },
        },
    }
end

-- opts.locale; opts.unknown: paths the game does not know; opts.refuse: paths SetFont refuses
-- (every FontString's, the Validate probe's included); opts.saved.
local function boot(opts)
    opts = opts or {}
    local session = Harness.new({ saved = opts.saved })
    session.world.locale = opts.locale
    for _, path in ipairs(opts.unknown or {}) do
        session.world.unknownFiles[path] = true
    end
    if opts.refuse then
        local env = session.env
        local create = env.CreateFrame
        env.CreateFrame = function(...)
            local frame = create(...)
            local createFS = frame.CreateFontString
            frame.CreateFontString = function(self, ...)
                local fs = createFS(self, ...)
                local setFont = fs.SetFont
                fs.SetFont = function(this, path, ...)
                    if opts.refuse[path] then
                        return false
                    end
                    return setFont(this, path, ...)
                end
                return fs
            end
            return frame
        end
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    assert(VCL.Fonts.AddCatalog(pack()))
    VCL.Media.Register("font", "Spec Other Font", OTHER_PATH)
    local ns = session.ns.VaultUI
    ns.Window.Open("fonts")
    return session, ns, VCL, ns.Window.Page("fonts")
end

local function click(session, widget)
    session:script(widget, "OnClick", "LeftButton")
end

local function specOf(ns, id)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == id then
            return spec
        end
    end
    return nil
end

local function rowNamed(page, name)
    for _, row in ipairs(page.state.rows) do
        if row.nameText:GetText() == name then
            return row
        end
    end
    return nil
end

local function rowNames(page)
    local out = {}
    for i, row in ipairs(page.state.rows) do
        out[i] = row.nameText:GetText()
    end
    return out
end

local function values(options)
    local out = {}
    for i, option in ipairs(options) do
        out[i] = option.value
    end
    return out
end

local function has(list, value)
    for _, v in ipairs(list) do
        if v == value then
            return true
        end
    end
    return false
end

-- The Select row for `value` while the Select is open.
local function item(select, value)
    for _, r in ipairs(select.vcl.items) do
        if r.vcl.item.value == value then
            return r
        end
    end
    return nil
end

local function optionOf(options, value)
    for _, option in ipairs(options) do
        if option.value == value then
            return option
        end
    end
    return nil
end

-- Every text the page's rows and Selects show, for "Could not load appears nowhere".
local function allTexts(page)
    local out = {}
    for _, row in ipairs(page.state.rows) do
        out[#out + 1] = row.statusText:GetText() or ""
        out[#out + 1] = row.statusHint:GetText() or ""
    end
    for _, chooser in pairs(page.state.choosers) do
        for _, option in ipairs(chooser.options) do
            out[#out + 1] = option.label
        end
    end
    return out
end

local function family(VCL, key)
    for _, info in ipairs(VCL.Fonts.Families()) do
        if info.key == key then
            return info
        end
    end
    return nil
end

describe("the Font Manager page", function()
    it("registers as fonts, titled Font Manager, a settings page right after Appearance", function()
        local session, ns, _, page = boot()
        local spec = specOf(ns, "fonts")
        assert.are.equal("settings", spec.group)
        assert.are.equal(15, spec.order)
        assert.are.equal("Font Manager", spec.title)
        assert.are.equal(74, spec.controlsHeight)
        assert.is_true(specOf(ns, "appearance").order < spec.order)
        assert.is_true(spec.order < specOf(ns, "about").order)
        -- The id and the section ids stay (ADR-0088): only the title changed.
        assert.same({ { id = "use", title = "Use for VaultUI" }, { id = "fonts", title = "Fonts" } }, spec.sections)
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        session:flush()
        assert.same({}, session:errors())
    end)

    it("lists every group by family, then other AddOns' fonts", function()
        local _, _, _, page = boot()
        local headings = page.state.headings
        assert.same({ "Clean", "Condensed", "Mono", "Futuristic", "Fantasy", "From other AddOns" }, headings)
        local names = rowNames(page)
        -- Fredoka joined the core catalog on 2026-12-19 (group clean, headings only), so it sorts
        -- into Clean between Atkinson Hyperlegible Next and the test pack's Lexend.
        assert.same(
            { "Atkinson Hyperlegible Next", "Fredoka", "Lexend", "Source Sans 3" },
            { names[1], names[2], names[3], names[4] }
        )
        assert.are.equal("IBM Plex Sans Condensed", names[5])
        assert.same({ "Atkinson Hyperlegible Mono", "Fira Code", "Exo 2", "Cinzel" }, {
            names[6],
            names[7],
            names[8],
            names[9],
        })
        assert.is_true(has(names, "Spec Other Font"))
        assert.are.equal("VaultComponentsLib", rowNamed(page, "Atkinson Hyperlegible Next").sourceText:GetText())
        assert.are.equal("VaultUI Media", rowNamed(page, "Lexend").sourceText:GetText())
        assert.are.equal(OTHER_PATH, rowNamed(page, "Spec Other Font").sourceText:GetText())
    end)

    -- The owner's feedback of 2026-12-19: every heading is a heading Text (Kit.Heading), the list's
    -- group headings included; since 2026-12-20 plain words in $foreground ("Remove the gradient
    -- from the headings"), in both modes. Each is measured, so its first row starts below it, and a
    -- refresh reuses the pooled headings.
    it("draws the list's group headings as plain $foreground headings on $card, measured", function()
        local session, ns, VCL, page = boot()
        local used = page.state.headingPool.used
        assert.are.equal(#page.state.headings, #used)
        local content = page.content
        local function top(region)
            local _, relativeTo, _, _, y = region:GetPoint(1)
            assert.are.equal(content, relativeTo)
            return -y
        end
        local first = rowNamed(page, "Atkinson Hyperlegible Next")
        for i, heading in ipairs(used) do
            assert.are.equal("heading", heading:GetProp("variant"), page.state.headings[i])
            assert.are.equal("$card", heading:GetProp("on"))
            assert.are.equal(page.state.headings[i], heading:GetPlainText())
        end
        for _, mode in ipairs({ "light", "dark" }) do
            ns.Modules.Style.Set("mode", mode)
            ns.Window.Refresh()
            session:flush()
            local t = VCL.ResolveStyle(VCL.GetGlobalStyle() or "Base", "Text", {}).tokens
            local fr, fg, fb = VCL.Color.Resolve("$foreground", t)
            for _, heading in ipairs(page.state.headingPool.used) do
                local label = tostring(heading:GetPlainText()) .. " " .. mode
                assert.are.equal(heading:GetPlainText(), heading:GetText(), label)
                assert.is_nil(string.find(heading:GetText(), "|c", 1, true), label)
                local r, g, b = heading:GetTextColor()
                assert.is_true(math.abs(r - fr) + math.abs(g - fg) + math.abs(b - fb) < 3 / 255, label)
            end
        end
        assert.are.equal("Clean", used[1]:GetPlainText())
        assert.is_true(top(first) >= top(used[1]) + used[1]:GetStringHeight(), "the first row starts below its heading")
        local count = #used
        ns.Window.Refresh()
        session:flush()
        assert.are.equal(count, #page.state.headingPool.used)
        assert.are.equal(0, #page.state.headingPool.free, "no new heading on refresh")
        assert.same({}, session:errors())
    end)

    it("tags each row and draws its sample and numbers line in its own font", function()
        local _, _, VCL, page = boot()
        assert.are.equal("No Russian letters, Headings only", rowNamed(page, "Cinzel").tagsText:GetText())
        assert.are.equal("Has ⌘", rowNamed(page, "Source Sans 3").tagsText:GetText())
        assert.are.equal("No Russian letters", rowNamed(page, "Lexend").tagsText:GetText())
        local row = rowNamed(page, "Lexend")
        local path = VCL.Fonts.Path("lexend")
        assert.are.equal(MEDIA .. "\\L\\L-Regular.ttf", path)
        assert.same({ path, 14, "" }, { row.sample:GetFont() })
        assert.are.equal("The quick brown fox jumps over the lazy dog", row.sample:GetText())
        assert.are.equal("12,345  0:59  1lI|0O", row.numbers:GetText())
        assert.is_nil(row.failure)
        assert.are.equal(OTHER_PATH, (rowNamed(page, "Spec Other Font").sample:GetFont()))
    end)

    it("shares the preview text, size and outline with every row", function()
        local session, _, _, page = boot()
        local s = page.state
        session:type(s.sampleInput, "Hello")
        session:drag(s.sizeSlider.vcl.native, 20)
        for _, trigger in ipairs(s.outlineTabs.vcl.triggers) do
            if trigger.vcl.item.value == "THICKOUTLINE" then
                click(session, trigger)
            end
        end
        for _, row in ipairs(s.rows) do
            assert.are.equal("Hello", row.sample:GetText())
            local _, size, flags = row.sample:GetFont()
            assert.are.equal(20, size)
            assert.are.equal("THICKOUTLINE", flags)
        end
    end)

    it("says Not loaded yet in two lines for a family whose file the game does not know", function()
        local _, _, _, page = boot({ unknown = { MEDIA .. "\\E\\E.ttf" } })
        local row = rowNamed(page, "Exo 2")
        assert.are.equal("unknown", row.status)
        assert.are.equal("Not loaded yet: quit and restart the game", row.statusText:GetText())
        assert.are.equal("The game finds new font files only when it starts.", row.statusHint:GetText())
        assert.is_true(row.statusText:IsShown())
        assert.is_true(row.statusHint:IsShown())
        assert.is_false(row.sample:IsShown())
        assert.is_false(row.numbers:IsShown())
        assert.are.equal("default", row.statusText:GetProp("tone"))
        assert.are.equal("muted", row.statusHint:GetProp("tone"))
        local lexend = rowNamed(page, "Lexend")
        assert.is_nil(lexend.status)
        assert.is_false(lexend.statusText:IsShown())
        assert.is_true(lexend.sample:IsShown())
    end)

    it("says why when SetFont refuses another AddOn's font", function()
        local _, _, _, page = boot({ refuse = { [OTHER_PATH] = true } })
        local row = rowNamed(page, "Spec Other Font")
        assert.are.equal("refused", row.status)
        assert.are.equal("The game could not read this font file", row.statusText:GetText())
        assert.are.equal("The file is there, but the game would not load it as a font.", row.statusHint:GetText())
    end)

    it("says Turned off for a family that is off, and No font file for a font without a path", function()
        local session, ns, VCL, page = boot()
        VCL.Fonts.Disable("lexend")
        local others = ns.Fonts.Others
        ns.Fonts.Others = function()
            local list = others()
            list[#list + 1] = { name = "Spec No File", path = nil, hidden = false }
            return list
        end
        ns.Window.Refresh()
        local row = rowNamed(page, "Lexend")
        assert.are.equal("Turned off", row.statusText:GetText())
        assert.are.equal("Turn it on to preview it.", row.statusHint:GetText())
        local none = rowNamed(page, "Spec No File")
        assert.are.equal("No font file", none.statusText:GetText())
        assert.are.equal("Its AddOn gave this font a name but no file.", none.statusHint:GetText())
        ns.Fonts.Others = others
        assert.same({}, session:errors())
    end)

    -- Fredoka has no Russian letters: on ruRU the Headings Select still names the saved default,
    -- as a disabled "Not available" option, and the headings draw the game font.
    it("names the default Fredoka as Not available on a ruRU client", function()
        local session, _, _, page = boot({ locale = "ruRU" })
        local display = page.state.choosers.display
        assert.are.equal("fredoka", display.select:GetValue())
        local found
        for _, option in ipairs(display.options) do
            if option.value == "fredoka" then
                found = option
            end
        end
        assert.is_not_nil(found)
        assert.is_true(found.disabled)
        assert.are.equal("Not available", found.group)
        assert.are.equal("Fredoka", found.label)
        assert.same({}, session:errors())
    end)

    it("says Not available for a family this client's alphabet does not cover", function()
        local _, _, _, page = boot({ locale = "ruRU" })
        local row = rowNamed(page, "Lexend")
        assert.are.equal("Not available in your game language", row.statusText:GetText())
        assert.are.equal("Its letters do not cover your game language.", row.statusHint:GetText())
    end)

    it("shows Could not load nowhere", function()
        local _, _, _, page = boot({ unknown = { MEDIA .. "\\E\\E.ttf" }, refuse = { [OTHER_PATH] = true } })
        for _, text in ipairs(allTexts(page)) do
            assert.is_nil(string.find(text, "Could not load", 1, true), text)
        end
    end)

    it("turns a family off with its Switch and shows the reload line", function()
        local session, _, VCL, page = boot()
        local s = page.state
        assert.is_false(s.reloadBlock:IsShown())
        local row = rowNamed(page, "Lexend")
        assert.is_true(row.switch:GetChecked())
        click(session, row.switch)
        assert.is_false(family(VCL, "lexend").enabled)
        assert.is_true(s.reloadBlock:IsShown())
        assert.are.equal(RELOAD_TEXT, s.reloadText:GetText())
        assert.is_false(rowNamed(page, "Lexend").switch:GetChecked())
        assert.is_false(has(values(s.choosers.sans.options), "lexend"))
        -- Turning it back on registers it at once and lists it again.
        click(session, rowNamed(page, "Lexend").switch)
        assert.is_true(family(VCL, "lexend").enabled)
        assert.is_true(has(values(s.choosers.sans.options), "lexend"))
        click(session, s.reloadButton)
        assert.is_true(session.world.reloadRequested)
    end)

    it("hides another AddOn's font from the choosers with its Switch", function()
        local session, ns, _, page = boot()
        local s = page.state
        click(session, s.showAllSwitch)
        assert.is_true(has(values(s.choosers.sans.options), "lsm:Spec Other Font"))
        click(session, rowNamed(page, "Spec Other Font").switch)
        assert.is_true(ns.Fonts.IsHidden("Spec Other Font"))
        assert.is_true(s.reloadBlock:IsShown())
        for _, role in ipairs({ "sans", "display", "mono", "condensed" }) do
            assert.is_false(has(values(s.choosers[role].options), "lsm:Spec Other Font"), role)
        end
        -- Still listed, switched off, so it can be shown again.
        assert.is_false(rowNamed(page, "Spec Other Font").switch:GetChecked())
    end)

    it("lists only each chooser's groups unless Show all is on", function()
        local session, _, _, page = boot()
        local s = page.state
        assert.same({ "game", "atkinson-mono", "fira-code" }, values(s.choosers.mono.options))
        assert.same({ "game", "plex-condensed", "atkinson-mono", "fira-code" }, values(s.choosers.condensed.options))
        assert.is_false(has(values(s.choosers.sans.options), "cinzel"))
        assert.is_true(has(values(s.choosers.display.options), "cinzel"))
        click(session, s.showAllSwitch)
        local mono = values(s.choosers.mono.options)
        assert.is_true(has(mono, "lexend"))
        assert.is_true(has(mono, "cinzel"))
        assert.is_true(has(mono, "lsm:Spec Other Font"))
        click(session, s.showAllSwitch)
        assert.same({ "game", "atkinson-mono", "fira-code" }, values(s.choosers.mono.options))
    end)

    it("has four 320-wide Selects that show the current font in its own font", function()
        local session, _, VCL, page = boot()
        local s = page.state
        for _, role in ipairs({ "sans", "display", "mono", "condensed" }) do
            local select = s.choosers[role].select
            assert.are.equal("Select", select.vcl.component, role)
            assert.are.equal(320, select:GetWidth(), role)
            assert.are.equal(10, select:GetProp("maxVisible"))
            assert.are.equal("Choose a font", select:GetProp("placeholder"))
            assert.are.equal("(not loaded)", select:GetProp("notLoadedText"))
        end
        local body = s.choosers.sans.select
        assert.are.equal("atkinson-next", body:GetValue())
        assert.are.equal("Atkinson Hyperlegible Next", body.vcl.value:GetText())
        assert.are.equal((VCL.Fonts.Path("atkinson-next")), (body.vcl.value:GetFont()))
        -- Headings default to Fredoka (2026-12-19), a core family, listed under Clean.
        local display = s.choosers.display.select
        assert.are.equal("fredoka", display:GetValue())
        assert.are.equal("Fredoka", display.vcl.value:GetText())
        assert.are.equal((VCL.Fonts.Path("fredoka")), (display.vcl.value:GetFont()))
        assert.is_nil(s.choosers.sans.previous)
        assert.is_nil(s.choosers.sans.next)
        assert.same({}, session:errors())
    end)

    it("groups each Select's options and draws each in its own font", function()
        local session, _, VCL, page = boot()
        local s = page.state
        click(session, s.showAllSwitch)
        local options = s.choosers.sans.options
        local game = optionOf(options, "game")
        assert.are.equal("game", game.font)
        assert.is_nil(game.group)
        assert.are.equal("Clean", optionOf(options, "lexend").group)
        assert.are.equal("lexend", optionOf(options, "lexend").font)
        assert.are.equal("Mono", optionOf(options, "fira-code").group)
        assert.are.equal("Fantasy", optionOf(options, "cinzel").group)
        local other = optionOf(options, "lsm:Spec Other Font")
        assert.are.equal("From other AddOns", other.group)
        assert.are.equal(OTHER_PATH, other.font)
        local select = s.choosers.sans.select
        click(session, select)
        assert.is_true(select:IsOpen())
        local lexend = item(select, "lexend")
        assert.are.equal((VCL.Fonts.Path("lexend")), (lexend.vcl.label:GetFont()))
        assert.is_false(lexend.vcl.note:IsShown())
        assert.are.equal(OTHER_PATH, (item(select, "lsm:Spec Other Font").vcl.label:GetFont()))
        select:Close()
        assert.same({}, session:errors())
    end)

    it("a pick sets the setting, both weights, and the page", function()
        local session, ns, _, page = boot()
        local s = page.state
        local body = s.choosers.sans.select
        click(session, body)
        click(session, item(body, "lexend"))
        assert.is_false(body:IsOpen())
        assert.are.equal("lexend", ns.Modules.Style.Get("fontSans"))
        local tokens = session.ns.VaultComponentsLib.Style.Tokens("VaultUI", "dark").font
        assert.are.equal("lexend", tokens.sans)
        assert.are.equal("lexend", tokens.sansBold)
        assert.are.equal("lexend", body:GetValue())
        assert.are.equal("Lexend", body.vcl.value:GetText())
        local mono = s.choosers.mono.select
        click(session, mono)
        click(session, item(mono, "fira-code"))
        assert.are.equal("fira-code", ns.Modules.Style.Get("fontMono"))
        click(session, body)
        click(session, item(body, "game"))
        assert.are.equal("game", ns.Modules.Style.Get("fontSans"))
        assert.are.equal("Game default", body.vcl.value:GetText())
        assert.same({}, session:errors())
    end)

    it("follows a font setting changed elsewhere", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.Set("fontDisplay", "cinzel")
        ns.Window.Refresh()
        local display = page.state.choosers.display.select
        assert.are.equal("cinzel", display:GetValue())
        assert.are.equal("Cinzel", display.vcl.value:GetText())
        assert.same({}, session:errors())
    end)

    it("adds the current family as a disabled Not available option when it is off", function()
        local session, ns, VCL, page = boot()
        ns.Modules.Style.Set("fontSans", "lexend")
        VCL.Fonts.Disable("lexend")
        ns.Window.Refresh()
        local chooser = page.state.choosers.sans
        local option = optionOf(chooser.options, "lexend")
        assert.is_true(option.disabled)
        assert.are.equal("Not available", option.group)
        assert.are.equal("Lexend", option.label)
        assert.are.equal(chooser.options[#chooser.options], option)
        assert.are.equal("lexend", chooser.select:GetValue())
        assert.are.equal("Lexend (not loaded)", chooser.select.vcl.value:GetText())
        assert.same({}, session:errors())
    end)

    it("keeps another AddOn's font in use, enabled and in its own file, with Show all off", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.Set("fontSans", "lsm:Spec Other Font")
        ns.Window.Refresh()
        local chooser = page.state.choosers.sans
        assert.is_false(page.state.showAll)
        local option = optionOf(chooser.options, "lsm:Spec Other Font")
        assert.is_not_nil(option)
        assert.is_nil(option.disabled)
        assert.are.equal("From other AddOns", option.group)
        assert.are.equal(OTHER_PATH, option.font)
        assert.are.equal("Spec Other Font", chooser.select.vcl.value:GetText())
        assert.are.equal(OTHER_PATH, (chooser.select.vcl.value:GetFont()))
        -- A saved "lsm:" font no AddOn registers is Not available, drawn in the game font.
        ns.Modules.Style.Set("fontMono", "lsm:Gone Font")
        ns.Window.Refresh()
        local gone = optionOf(page.state.choosers.mono.options, "lsm:Gone Font")
        assert.is_true(gone.disabled)
        assert.are.equal("game", gone.font)
        assert.same({}, session:errors())
    end)

    it("keeps a family picked for another role enabled when Show all is off", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.Set("fontSans", "cinzel")
        ns.Window.Refresh()
        local chooser = page.state.choosers.sans
        assert.is_false(page.state.showAll)
        local option = optionOf(chooser.options, "cinzel")
        assert.is_not_nil(option)
        assert.is_nil(option.disabled)
        assert.are.equal("Fantasy", option.group)
        assert.are.equal("cinzel", option.font)
        assert.are.equal("Cinzel", chooser.select.vcl.value:GetText())
        local count = 0
        for _, o in ipairs(chooser.options) do
            if o.value == "cinzel" then
                count = count + 1
            end
        end
        assert.are.equal(1, count)
        assert.same({}, session:errors())
    end)

    it("disables the Selects while the Style module is off", function()
        local session, ns, _, page = boot()
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        for _, chooser in pairs(page.state.choosers) do
            assert.is_true(chooser.select:IsDisabled())
        end
        assert.same({}, session:errors())
    end)

    it("has no import section, Imported group or Remove button", function()
        local session, ns, _, page = boot()
        local s = page.state
        for _, field in ipairs({ "importBlock", "fileInput", "nameInput", "importButton", "cyrillicSwitch" }) do
            assert.is_nil(s[field], field)
        end
        assert.is_nil(s.resultLine)
        assert.is_false(has(s.headings, "Imported"))
        assert.is_false(has(s.headings, "Import"))
        for _, row in ipairs(s.rows) do
            assert.is_nil(row.remove)
        end
        ns.Window.Refresh()
        session:flush()
        assert.same({}, session:errors())
    end)

    it("shows the Korean and Chinese line instead of the tags on those clients", function()
        for _, locale in ipairs({ "koKR", "zhCN", "zhTW" }) do
            local _, _, _, page = boot({ locale = locale })
            assert.is_true(page.state.cjkLine:IsShown(), locale)
            assert.are.equal(CJK_TEXT, page.state.cjkLine:GetText())
            for _, row in ipairs(page.state.rows) do
                assert.are.equal("", row.tagsText:GetText(), locale)
            end
        end
        local _, _, _, page = boot()
        assert.is_false(page.state.cjkLine:IsShown())
        local _, _, _, ruPage = boot({ locale = "ruRU" })
        assert.is_false(ruPage.state.cjkLine:IsShown())
    end)
end)
