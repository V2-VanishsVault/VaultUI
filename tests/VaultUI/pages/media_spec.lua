-- The Media page (Pages/Media.lua; window spec section 4.8): what LibSharedMedia lists, per type,
-- drawn or played.

local function boot(opts)
    opts = opts or {}
    local session = Harness.new()
    if opts.noPlaySoundFile then
        session.world.noPlaySoundFile = true
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI, session.env.LibStub("VaultComponentsLib-1.0")
end

local function openMedia(ns)
    ns.Window.SetDeveloperMode(true)
    ns.Window.Open("media")
    return ns.Window.Page("media")
end

local function chooseType(session, page, value)
    for _, trigger in ipairs(page.state.typeTabs.vcl.triggers) do
        if trigger.vcl.item.value == value then
            session:script(trigger, "OnClick", "LeftButton")
            return
        end
    end
    error("no type " .. value)
end

local function sortedNames(VCL, mediatype)
    local names = {}
    for i, name in ipairs(VCL.Media.List(mediatype)) do
        names[i] = name
    end
    table.sort(names, function(a, b)
        local la, lb = string.lower(a), string.lower(b)
        if la ~= lb then
            return la < lb
        end
        return a < b
    end)
    return names
end

local function rowNames(page)
    local out = {}
    for i, row in ipairs(page.state.rows) do
        out[i] = row.nameText:GetText()
    end
    return out
end

local function rowNamed(page, name)
    for _, row in ipairs(page.state.rows) do
        if row.nameText:GetText() == name then
            return row
        end
    end
    return nil
end

describe("the Media page", function()
    it("registers as media, a developer page with order 150 and one controls row", function()
        local _, ns = boot()
        local found
        for _, spec in ipairs(ns.Window.Pages()) do
            if spec.id == "media" then
                found = spec
            end
        end
        assert.is_not_nil(found)
        assert.are.equal("developer", found.group)
        assert.are.equal(150, found.order)
        assert.are.equal(32, found.controlsHeight)
    end)

    it("builds and refreshes with no error, with developer mode on", function()
        local session, ns = boot()
        local page = openMedia(ns)
        assert.are.equal("media", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        assert.same({}, session:errors())
    end)

    it("has the five types, status bars first", function()
        local _, ns = boot()
        local page = openMedia(ns)
        local values, labels = {}, {}
        for i, item in ipairs(page.state.typeTabs:GetProp("items")) do
            values[i], labels[i] = item.value, item.label
        end
        assert.same({ "statusbar", "background", "border", "font", "sound" }, values)
        assert.same({ "Status bars", "Backgrounds", "Borders", "Fonts", "Sounds" }, labels)
        assert.are.equal("statusbar", page.state.typeTabs:GetValue())
    end)

    it("lists VCL.Media.List entries for each type, sorted without regard to case", function()
        local session, ns, VCL = boot()
        VCL.Media.Register("statusbar", "aaa lower first", "Interface\\Spec\\a")
        VCL.Media.Register("statusbar", "ZZZ upper last", "Interface\\Spec\\z")
        VCL.Media.Register("border", "Spec Border", "Interface\\Spec\\border")
        VCL.Media.Register("font", "Spec Font", "Fonts\\SPEC.TTF")
        VCL.Media.Register("sound", "Spec Sound", "Interface\\Spec\\sound.ogg")
        local page = openMedia(ns)
        for _, mediatype in ipairs({ "statusbar", "background", "border", "font", "sound" }) do
            chooseType(session, page, mediatype)
            local names = sortedNames(VCL, mediatype)
            assert.is_true(#names > 0, mediatype)
            assert.same(names, rowNames(page), mediatype)
            local ours = 0
            for _, name in ipairs(names) do
                local path = VCL.Media.Fetch(mediatype, name)
                if
                    type(path) == "string"
                    and string.find(path, "Interface\\AddOns\\VaultComponentsLib\\", 1, true) == 1
                then
                    ours = ours + 1
                end
            end
            assert.are.equal(
                string.format("%d entries, %d from VaultComponentsLib", #names, ours),
                page.state.countLine:GetText(),
                mediatype
            )
        end
        assert.are.equal("Shared registry: LibSharedMedia-3.0", page.state.registryLine:GetText())
        assert.same({}, session:errors())
    end)

    it("shows each row's path and previews its type", function()
        local session, ns, VCL = boot()
        VCL.Media.Register("border", "Spec Border", "Interface\\Spec\\border")
        local page = openMedia(ns)
        local row = rowNamed(page, "Vault Stripes")
        assert.is_not_nil(row)
        assert.are.equal(VCL.Media.Fetch("statusbar", "Vault Stripes"), row.pathText:GetText())
        assert.is_true(row.statusbar:IsShown())
        assert.is_false(row.background:IsShown())

        chooseType(session, page, "background")
        row = page.state.rows[1]
        assert.is_true(row.background:IsShown())
        assert.is_false(row.statusbar:IsShown())

        chooseType(session, page, "border")
        row = rowNamed(page, "Spec Border")
        assert.is_true(row.border:IsShown())
        assert.same({ edgeFile = "Interface\\Spec\\border", edgeSize = 12 }, row.border._backdrop)
        assert.are.equal("BackdropTemplate", row.border._template)
        assert.same({}, session:errors())
    end)

    it("tags our own entries Ours", function()
        local _, ns, VCL = boot()
        VCL.Media.Register("statusbar", "Spec Bar", "Interface\\Spec\\bar")
        local page = openMedia(ns)
        assert.is_true(rowNamed(page, "Vault Stripes").oursText:IsShown())
        assert.are.equal("Ours", rowNamed(page, "Vault Stripes").oursText:GetText())
        assert.is_false(rowNamed(page, "Spec Bar").oursText:IsShown())
    end)

    it("shows at most 100 rows, then and %d more", function()
        local session, ns, VCL = boot()
        for i = 1, 120 do
            VCL.Media.Register("statusbar", string.format("Spec Bar %03d", i), "Interface\\Spec\\bar" .. i)
        end
        local total = #VCL.Media.List("statusbar")
        local page = openMedia(ns)
        assert.are.equal(100, #page.state.rows)
        assert.is_true(page.state.moreLine:IsShown())
        assert.are.equal(string.format("and %d more", total - 100), page.state.moreLine:GetText())

        -- Refreshing reuses the rows: no new frames.
        local frames = #session.world.frames
        ns.Window.Refresh()
        assert.are.equal(100, #page.state.rows)
        assert.are.equal(frames, #session.world.frames)
        chooseType(session, page, "sound")
        assert.is_false(page.state.moreLine:IsShown())
        assert.same({}, session:errors())
    end)

    it("shows could not draw when a border cannot be drawn", function()
        local session, ns, VCL = boot()
        VCL.Media.Register("border", "Spec Border", "Interface\\Spec\\border")
        local page = openMedia(ns)
        chooseType(session, page, "border")
        for _, row in ipairs(page.state.rows) do
            row.border.SetBackdrop = function()
                error("no backdrop")
            end
        end
        ns.Window.Refresh()
        local row = rowNamed(page, "Spec Border")
        assert.is_false(row.border:IsShown())
        assert.is_true(row.failText:IsShown())
        assert.are.equal("could not draw", row.failText:GetText())
        assert.same({}, session:errors())
    end)

    it("draws fonts, and shows missing for a font that fails", function()
        local session, ns, VCL = boot()
        VCL.Media.Register("font", "Spec Font", "Fonts\\SPEC.TTF")
        VCL.Media.Register("font", "Spec Broken", "Fonts\\BROKEN.TTF")
        local page = openMedia(ns)
        chooseType(session, page, "font")
        local good = rowNamed(page, "Spec Font")
        assert.is_true(good.font:IsShown())
        assert.are.equal("The quick brown fox jumps over the lazy dog 0123456789", good.font:GetText())
        assert.are.equal("Fonts\\SPEC.TTF", (good.font:GetFont()))

        -- The stub's SetFont always succeeds: make it fail for one path on every row.
        for _, row in ipairs(page.state.rows) do
            local setFont = row.font.SetFont
            row.font.SetFont = function(self, path, size, flags)
                if path == "Fonts\\BROKEN.TTF" then
                    return false
                end
                return setFont(self, path, size, flags)
            end
        end
        ns.Window.Refresh()
        local broken = rowNamed(page, "Spec Broken")
        assert.is_false(broken.font:IsShown())
        assert.is_true(broken.failText:IsShown())
        assert.are.equal("missing", broken.failText:GetText())
        assert.is_true(rowNamed(page, "Spec Font").font:IsShown())
        assert.same({}, session:errors())
    end)

    it("translates the font sample and holds it to the content width", function()
        local session, ns, VCL = boot()
        rawset(ns.L, "The quick brown fox jumps over the lazy dog 0123456789", "Translated sample")
        VCL.Media.Register("font", "Spec Font", "Fonts\\SPEC.TTF")
        local page = openMedia(ns)
        chooseType(session, page, "font")
        local row = rowNamed(page, "Spec Font")
        assert.are.equal("Translated sample", row.font:GetText())
        assert.are.equal(ns.WindowKit.CONTENT_WIDTH - 280, row.font:GetWidth())
        assert.are.equal("LEFT", row.font._justifyH)
        assert.same({}, session:errors())
    end)

    it("Play calls PlaySoundFile with the path on the Master channel", function()
        local session, ns, VCL = boot()
        VCL.Media.Register("sound", "Spec Sound", "Interface\\Spec\\sound.ogg")
        local page = openMedia(ns)
        chooseType(session, page, "sound")
        assert.is_false(page.state.soundLine:IsShown())
        local row = rowNamed(page, "Spec Sound")
        assert.is_true(row.play:IsShown())
        assert.is_false(row.play:IsDisabled())
        assert.are.equal("Play", row.play:GetLabel())
        session:script(row.play, "OnClick", "LeftButton")
        assert.same({ { "Interface\\Spec\\sound.ogg", "Master" } }, session.world.sounds)
        assert.same({}, session:errors())
    end)

    it("disables Play and explains when PlaySoundFile is missing", function()
        local session, ns, VCL = boot({ noPlaySoundFile = true })
        assert.is_nil(session.env.PlaySoundFile)
        VCL.Media.Register("sound", "Spec Sound", "Interface\\Spec\\sound.ogg")
        local page = openMedia(ns)
        chooseType(session, page, "sound")
        assert.is_true(page.state.soundLine:IsShown())
        assert.are.equal("Sounds cannot play: this client has no PlaySoundFile.", page.state.soundLine:GetText())
        local row = rowNamed(page, "Spec Sound")
        assert.is_true(row.play:IsDisabled())
        session:script(row.play, "OnClick", "LeftButton")
        assert.same({}, session.world.sounds)
        assert.same({}, session:errors())
    end)

    it("lists entries other AddOns register later on refresh", function()
        local _, ns, VCL = boot()
        local page = openMedia(ns)
        assert.is_nil(rowNamed(page, "Spec Late"))
        VCL.Media.Register("statusbar", "Spec Late", "Interface\\Spec\\late")
        ns.Window.Refresh()
        assert.is_not_nil(rowNamed(page, "Spec Late"))
    end)
end)
