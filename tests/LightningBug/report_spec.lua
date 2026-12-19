-- Lightning Bug's Report link (ADR-0055): only for our four AddOns, the URL's exact shape and
-- percent-encoding, trimming under the limit without splitting a UTF-8 character, no locals or
-- names, secrets never used, and the Mac and other hints. The window's Report button is tested
-- here too, with and without VaultComponentsLib.

local ADDON = "!LightningBug"
local PREFIX = "https://github.com/V2-VanishsVault/VaultUI/issues/new?template=bug.yml&title="

local function report()
    local session = Harness.new()
    session:load(ADDON)
    return session.ns[ADDON].Report, session
end

local function param(url, name)
    return string.match(url, "[?&]" .. string.gsub(name, "%-", "%%-") .. "=([^&]*)")
end

local function decode(s)
    return (string.gsub(s, "%%(%x%x)", function(h)
        return string.char(tonumber(h, 16))
    end))
end

--- True when the bytes are whole UTF-8 characters (no cut sequence at the end).
local function wholeUtf8(s)
    local i = 1
    while i <= #s do
        local c = string.byte(s, i)
        local n = c < 0x80 and 1 or c >= 0xF0 and 4 or c >= 0xE0 and 3 or c >= 0xC0 and 2 or nil
        if not n or i + n - 1 > #s then
            return false
        end
        for j = i + 1, i + n - 1 do
            local b = string.byte(s, j)
            if b < 0x80 or b > 0xBF then
                return false
            end
        end
        i = i + n
    end
    return true
end

describe("which problems can be reported", function()
    it("is our four AddOns, surely or likely blamed", function()
        local Report = report()
        for _, folder in ipairs({ "VaultUI", "VaultComponentsLib", "VaultUI_Media", ADDON }) do
            assert.is_true(Report.CanReport({ addon = folder, sure = true }), folder)
            assert.is_true(Report.CanReport({ addon = folder, sure = false }), folder .. " (likely)")
        end
    end)

    it("is never another AddOn, an unknown one or no problem", function()
        local Report = report()
        assert.is_false(Report.CanReport({ addon = "SomeAddOn", sure = true }))
        assert.is_false(Report.CanReport({ sure = false }))
        assert.is_false(Report.CanReport(nil))
        assert.is_nil(Report.Url({ addon = "SomeAddOn", message = "x" }, {}))
        assert.is_false(Report.CanReport({ addon = Harness.secret("VaultUI") }))
    end)

    it("leaves out an error in another AddOn's embedded copy of VaultComponentsLib (ADR-0055)", function()
        local Report, session = report()
        local Text = session.ns[ADDON].Text
        local message = "Interface/AddOns/SomeAddOn/Libs/VaultComponentsLib/Core/Animate.lua:9: boom"
        local addon, sure, lib = Text.Blame(message, nil)
        assert.are.same({ "SomeAddOn", true, "VaultComponentsLib" }, { addon, sure, lib })
        local problem = { addon = addon, sure = sure, lib = lib, message = message }
        assert.is_false(Report.CanReport(problem))
        assert.is_nil(Report.Url(problem, {}))
        -- VaultUI carrying a copy is still VaultUI's.
        assert.are.equal("VaultUI", Report.Label({ addon = "VaultUI", lib = "VaultComponentsLib" }))
    end)

    it("uses the form's dropdown labels", function()
        local Report = report()
        assert.are.equal("VaultUI Media", Report.Label({ addon = "VaultUI_Media" }))
        assert.are.equal("Lightning Bug", Report.Label({ addon = ADDON }))
        local url = Report.Url({ addon = "VaultUI_Media", message = "x" }, {})
        assert.are.equal("VaultUI%20Media", param(url, "addon"))
        url = Report.Url({ addon = ADDON, message = "x" }, {})
        assert.are.equal("Lightning%20Bug", param(url, "addon"))
    end)
end)

describe("the URL", function()
    it("has the exact shape, order and encoding", function()
        local Report, session = report()
        session.world.metadata.VaultUI = { Version = "0.3.0" }
        local url = Report.Url({
            addon = "VaultUI",
            sure = true,
            message = "Interface/AddOns/VaultUI/Core.lua:12: bad é: x",
            stack = "Interface/AddOns/VaultUI/Core.lua:12: in function 'Run'\r\n[C]: in ?",
            count = 7,
            first = 1000,
            last = 2000,
        }, {})
        assert.are.equal(
            PREFIX
                .. "VaultUI%3A%20bad%20%C3%A9%3A%20x"
                .. "&addon=VaultUI"
                .. "&addon-version=0.3.0"
                .. "&client=1.60.1%20%2871427%29"
                .. "&lightning-bug="
                .. "Interface%2FAddOns%2FVaultUI%2FCore.lua%3A12%3A%20bad%20%C3%A9%3A%20x"
                .. "%0A%0AStack%3A%0A"
                .. "Interface%2FAddOns%2FVaultUI%2FCore.lua%3A12%3A%20in%20function%20%27Run%27"
                .. "%0A%5BC%5D%3A%20in%20%3F",
            url
        )
        assert.is_nil(string.find(url, "%%[a-f]") or string.find(url, "%%%x[a-f]"), "lower-case hex")
    end)

    it("encodes every reserved byte and keeps the unreserved ones", function()
        local Report = report()
        assert.are.equal("Az09-._~", Report.Encode("Az09-._~"))
        assert.are.equal("%20%0A%7C%26%3D%3F%23%25%2B", Report.Encode(" \n|&=?#%+"))
        assert.are.equal("a%0Ab", Report.Encode("a\r\nb"))
        assert.are.equal("%E2%9C%93", Report.Encode("✓"))
    end)

    it("takes the version from the .toc, or says unknown", function()
        local Report, session = report()
        session.world.metadata.VaultComponentsLib = { Version = "1.4.2" }
        assert.are.equal("1.4.2", Report.Version("VaultComponentsLib"))
        assert.are.equal("unknown", Report.Version("VaultUI")) -- the stub raises for an unknown AddOn
        session.world.metadata.VaultUI = {}
        assert.are.equal("unknown", Report.Version("VaultUI"))
        session.world.metadata.VaultUI = { Version = "" }
        assert.are.equal("unknown", Report.Version("VaultUI"))
        session.world.metadata.VaultUI = { Version = Harness.secret("9.9.9") }
        assert.are.equal("unknown", Report.Version("VaultUI"))
        assert.are.equal(session.ns[ADDON].VERSION, Report.Version(ADDON))
        local url = Report.Url({ addon = "VaultUI", message = "x" }, {})
        assert.are.equal("unknown", param(url, "addon-version"))
    end)

    it("never carries the locals, counts or dates", function()
        local Report = report()
        local url = Report.Url({
            addon = "VaultUI",
            message = "Interface/AddOns/VaultUI/A.lua:1: boom",
            stack = "Interface/AddOns/VaultUI/A.lua:1: in main chunk",
            locals = "secretPassword = 'hunter2'\nself = <table>",
            count = 4242,
            first = 1765000000,
            last = 1765000001,
        }, {})
        local text = decode(url)
        assert.is_nil(string.find(text, "hunter2", 1, true))
        assert.is_nil(string.find(text, "secretPassword", 1, true))
        assert.is_nil(string.find(text, "Locals", 1, true))
        assert.is_nil(string.find(text, "4242", 1, true))
        assert.is_nil(string.find(text, "1765000000", 1, true))
    end)

    it("replaces the character's and realm's names with <me>", function()
        local Report = report()
        local url = Report.Url({
            addon = "VaultUI",
            message = "Interface/AddOns/VaultUI/A.lua:1: Tester of Test Realm broke",
            stack = "Interface/AddOns/VaultUI/A.lua:1: in Tester",
        }, { "Tester", "Test Realm" })
        local text = decode(url)
        assert.is_nil(string.find(text, "Tester", 1, true))
        assert.is_nil(string.find(text, "Test Realm", 1, true))
        assert.is_not_nil(string.find(decode(param(url, "title")), "<me> of <me> broke", 1, true))
    end)

    it("replaces a name from another character of the account, remembered at its login", function()
        local alt = Harness.new()
        alt.world.playerName, alt.world.realmName = "Altoona", "Area 52"
        alt:boot({ ADDON })
        local saved = alt:logout()
        assert.are.same({ "Altoona", "Area 52", "Area52" }, saved.LightningBugDB.names)
        local main = Harness.new({ saved = saved })
        main:boot({ ADDON })
        local Report = main.ns[ADDON].Report
        -- Caught on Altoona, reported from Tester: Window passes only the names it has.
        local url = Report.Url({
            addon = "VaultUI",
            message = "Interface/AddOns/VaultUI/A.lua:1: no frame for Altoona",
            stack = "Interface/AddOns/VaultUI/A.lua:1: in Altoona",
        }, {})
        local text = decode(url)
        assert.is_nil(string.find(text, "Altoona", 1, true))
        assert.is_not_nil(string.find(text, "no frame for <me>", 1, true))
        -- The copy (Text.Report through the window) scrubs it too.
        assert.is_true(main.ns[ADDON].Text.Report({ message = "Altoona" }, false, {
            names = Report.Names(),
        }) == "<me>\nProblem from unknown. Seen 1 time, first ?, last ?.")
        assert.are.same({}, main:errors())
    end)

    it("remembers only readable names of 2 to 64 bytes, once each, the newest 60", function()
        local session = Harness.new()
        session:boot({ ADDON })
        local Store = session.ns[ADDON].Store
        local before = #Store.Names()
        Store.RememberNames({ "Tester", "A", string.rep("x", 65), Harness.secret("Hidden"), 5, "Zo" })
        assert.are.equal(before + 1, #Store.Names())
        assert.are.equal("Zo", Store.Names()[#Store.Names()])
        for i = 1, 70 do
            Store.RememberNames({ "Name" .. i })
        end
        local names = Store.Names()
        assert.are.equal(60, #names)
        assert.are.equal("Name70", names[60])
        assert.are.same({}, session:errors())
    end)

    it("replaces the normalized realm in Name-Realm, as the client writes it", function()
        local Report, session = report()
        session.world.realmName = "Area 52"
        local url = Report.Url({
            addon = "VaultUI",
            message = "Interface/AddOns/VaultUI/A.lua:1: no unit Tester-Area52 or Friend-Area52",
        }, {})
        local text = decode(url)
        assert.is_nil(string.find(text, "Area52", 1, true))
        assert.is_not_nil(string.find(text, "no unit <me>-<me> or Friend-<me>", 1, true))
    end)

    it("replaces a 2-letter character name, as a whole word only", function()
        local Report, session = report()
        session.world.playerName = "Bo"
        local url = Report.Url({
            addon = "VaultUI",
            message = "Interface/AddOns/VaultUI/A.lua:1: Bo has no Bonus, Bo-TestRealm",
        }, {})
        local text = decode(param(url, "lightning-bug"))
        assert.is_not_nil(string.find(text, "<me> has no Bonus, <me>-<me>", 1, true), text)
        assert.is_nil(string.find(text, "Bo ", 1, true))
    end)

    it("says (No message.) for a missing message that was not secret, in the body and the title", function()
        local Report = report()
        for _, problem in ipairs({
            { addon = "VaultUI", message = nil },
            { addon = "VaultUI", message = nil, unsupported = "table" },
        }) do
            local url = Report.Url(problem, {})
            local text = decode(url)
            assert.is_nil(string.find(text, Report.HIDDEN, 1, true))
            assert.are.equal("(No message.)", decode(param(url, "lightning-bug")))
            assert.are.equal("VaultUI: (No message.)", decode(param(url, "title")))
        end
        local hidden = Report.Url({ addon = "VaultUI", hidden = true }, {})
        assert.are.equal("VaultUI: " .. Report.HIDDEN, decode(param(hidden, "title")))
    end)

    it("never uses a secret message or stack", function()
        local Report = report()
        local url = Report.Url({
            addon = "VaultUI",
            message = Harness.secret("Interface/AddOns/VaultUI/A.lua:1: the secret words"),
            stack = Harness.secret("the secret stack"),
            hidden = true,
        }, {})
        assert.are.equal("string", type(url))
        local text = decode(url)
        assert.is_nil(string.find(text, "secret words", 1, true))
        assert.is_nil(string.find(text, "secret stack", 1, true))
        assert.is_not_nil(string.find(text, Report.HIDDEN, 1, true))
        assert.is_nil(string.find(text, "Stack:", 1, true))
    end)

    it("keeps at most STACK_LINES stack lines and says it trimmed", function()
        local Report = report()
        local lines = {}
        for i = 1, 40 do
            lines[i] = "Interface/AddOns/VaultUI/A.lua:" .. i .. ": in f"
        end
        local url = Report.Url({ addon = "VaultUI", message = "x", stack = table.concat(lines, "\n") }, {})
        local text = decode(param(url, "lightning-bug"))
        assert.is_not_nil(string.find(text, "A.lua:30:", 1, true))
        assert.is_nil(string.find(text, "A.lua:31:", 1, true))
        assert.matches("\n%(trimmed%)$", text)
    end)
end)

describe("trimming", function()
    it("drops stack lines first to stay under the limit", function()
        local Report = report()
        local lines = {}
        for i = 1, 30 do
            lines[i] = "Interface/AddOns/VaultUI/A.lua:" .. i .. ": " .. string.rep("é", 60)
        end
        local url = Report.Url({ addon = "VaultUI", message = "short message", stack = table.concat(lines, "\n") }, {})
        assert.is_true(#url <= Report.MAX_URL, tostring(#url))
        local text = decode(param(url, "lightning-bug"))
        assert.matches("^short message\n\nStack:\n", text)
        assert.matches("\n%(trimmed%)$", text)
        assert.is_true(wholeUtf8(text))
    end)

    it("then cuts the message, never inside a UTF-8 character", function()
        local Report = report()
        for _, pad in ipairs({ "", "a", "ab" }) do
            local message = pad .. string.rep("ü€", 2000)
            local url = Report.Url({
                addon = "VaultUI",
                message = message,
                stack = string.rep("Interface/AddOns/VaultUI/A.lua:1: in f\n", 30),
            }, {})
            assert.is_true(#url <= Report.MAX_URL, tostring(#url))
            local text = decode(param(url, "lightning-bug"))
            assert.matches(" %(trimmed%)\n\nStack:\n%(trimmed%)$", text)
            assert.is_true(wholeUtf8(text))
            assert.is_true(wholeUtf8(decode(param(url, "title"))))
            assert.is_true(#decode(param(url, "title")) <= Report.TITLE_MAX)
        end
    end)

    it("Cut backs off to a character boundary", function()
        local Report = report()
        assert.are.equal("a", Report.Cut("aé", 2))
        assert.are.equal("aé", Report.Cut("aé", 3))
        assert.are.equal("", Report.Cut("€", 2))
        assert.are.equal("abc", Report.Cut("abc", 10))
    end)
end)

describe("the hint", function()
    it("asks for Command+C on a Mac and Ctrl+C elsewhere", function()
        local Report, session = report()
        assert.matches(
            "^Press Command%+C to copy it, then paste it into your browser's address bar%.",
            Report.Hint(true)
        )
        assert.matches("^Press Ctrl%+C to copy it", Report.Hint(false))
        assert.matches("Nothing is sent until you submit", Report.Hint(false))
        assert.matches("^Press Ctrl%+C", Report.ClientHint())
        session.world.mac = true
        assert.matches("^Press Command%+C", Report.ClientHint())
        session.env.IsMacClient = nil
        assert.matches("^Press Ctrl%+C", Report.ClientHint())
    end)
end)

describe("the window's Report button", function()
    --- Opens the window with an error from `file` selected; with the library when `withLibrary`.
    local function open(withLibrary, file, prepare)
        local session = Harness.new()
        local made = {}
        if withLibrary then
            session:boot({ ADDON, "VaultComponentsLib" })
            local VCL = session.env.LibStub("VaultComponentsLib-1.0")
            local original = VCL.Button
            VCL.Button = function(parent, props)
                local button = original(parent, props)
                made[#made + 1] = { label = props.label, variant = props.variant, button = button }
                return button
            end
        else
            session:boot({ ADDON })
        end
        if prepare then
            prepare(session)
        end
        local ns = session.ns[ADDON]
        session.env.geterrorhandler()("Interface/AddOns/" .. file .. "/Core.lua:12: attempt to index a nil value")
        session:flush()
        ns.Window.Show()
        session:flush()
        return session, ns, made
    end

    for _, withLibrary in ipairs({ true, false }) do
        local which = withLibrary and "with the library" or "without the library"

        it("shows only for our AddOns' problems, " .. which, function()
            local _, ns = open(withLibrary, "VaultUI")
            local button = ns.Window.ReportButton()
            assert.is_not_nil(button)
            assert.is_true(button:IsShown())
            local _, ns2 = open(withLibrary, "SomeAddOn")
            assert.is_false(ns2.Window.ReportButton():IsShown())
            assert.are.equal(0, ns.Capture.internalErrors)
            assert.are.equal(0, ns2.Capture.internalErrors)
        end)

        it("puts the link in the box, highlighted, with the hint, " .. which, function()
            local session, ns = open(withLibrary, "VaultUI", function(s)
                s.world.mac = true
            end)
            session:script(ns.Window.ReportButton(), "OnClick", "LeftButton")
            local edit, hint = ns.Window.ReportBox()
            local url = edit:GetText()
            assert.are.equal(PREFIX, string.sub(url, 1, #PREFIX))
            assert.is_true(edit:HasFocus())
            assert.is_true(edit._highlighted)
            assert.are.equal("Press Command+C to copy, then Escape.", hint:GetText())
            -- Typing cannot change it (read-only), and it stays the link.
            session:type(edit, "oops")
            assert.are.equal(url, edit:GetText())
            assert.are.equal(0, ns.Capture.internalErrors)
        end)
    end

    it("is a neutral library Button with the library", function()
        local _, ns, made = open(true, "VaultUI")
        local found
        for _, entry in ipairs(made) do
            if entry.label == "Report" then
                found = entry
            end
        end
        assert.is_not_nil(found)
        assert.are.equal("neutral", found.variant)
        assert.are.equal(found.button, ns.Window.ReportButton())
        assert.is_not_nil(found.button.vcl)
    end)

    it("is a plain button without the library", function()
        local _, ns = open(false, "VaultUI")
        local button = ns.Window.ReportButton()
        assert.is_nil(button.vcl)
        assert.are.equal("Report", button:GetText())
    end)

    it("gives the report back when a problem is selected again", function()
        local session, ns = open(false, "VaultUI")
        local edit = ns.Window.ReportBox()
        local before = edit:GetText()
        ns.Window.Report()
        assert.are_not.equal(before, edit:GetText())
        ns.Window.Refresh()
        session:flush()
        assert.are.equal(before, edit:GetText())
    end)

    it("does nothing for another AddOn's problem", function()
        local _, ns = open(false, "SomeAddOn")
        local edit = ns.Window.ReportBox()
        local before = edit:GetText()
        ns.Window.Report()
        assert.are.equal(before, edit:GetText())
    end)
end)
