-- VCL.Fonts (Core/Fonts.lua, since contract 0.8; build spec vcl-media.md section 4.4): when fonts
-- register, language masks, AddCatalog, Enable and Disable, Path, Validate, the saved table
-- VaultComponentsLibDB, and the removed import (ADR-0052). Most cases run the embedded LibSharedMedia; a recording stub LSM
-- (attached through ns.Media.Attach) shows exactly what reached LSM.

local CORE = "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\"
local NEXT = CORE .. "AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Regular.ttf"
local NEXT_BOLD = CORE .. "AtkinsonHyperlegibleNext\\AtkinsonHyperlegibleNext-Bold.ttf"
local PLEX_BOLD = CORE .. "IBMPlexSansCondensed\\IBMPlexSansCondensed-Bold.ttf"
local GAME = "Fonts\\FRIZQT__.TTF"

local function savedTable(disabled)
    return { fonts = { disabled = disabled or {} } }
end

-- A session with VCL loaded. opts.saved: VaultComponentsLibDB; opts.locale; opts.unknown: paths
-- the client does not know; opts.late: a table that only appears after VCL's files ran (the
-- LoadSavedVariablesFirst directive not honoured); opts.setFont(path) for the Validate probe's
-- FontString: return a value, or error.
local function boot(opts)
    opts = opts or {}
    local session = Harness.new({ saved = opts.saved and { VaultComponentsLibDB = opts.saved } or nil })
    session.world.locale = opts.locale
    for _, path in ipairs(opts.unknown or {}) do
        session.world.unknownFiles[path] = true
    end
    local env = session.env
    if opts.setFont then
        local create = env.CreateFrame
        env.CreateFrame = function(...)
            local frame = create(...)
            local createFS = frame.CreateFontString
            frame.CreateFontString = function(self, ...)
                local fs = createFS(self, ...)
                fs.SetFont = function(_, path)
                    return opts.setFont(path)
                end
                return fs
            end
            return frame
        end
    end
    if opts.late then
        -- The first read (Core/Fonts.lua at file load) sees nothing; later reads see the table.
        local reads = 0
        setmetatable(env, {
            __index = function(_, key)
                if key == "VaultComponentsLibDB" then
                    reads = reads + 1
                    if reads > 1 then
                        return opts.late
                    end
                end
            end,
        })
    end
    session:boot({ "VaultComponentsLib" })
    local ns = session.ns.VaultComponentsLib
    return session, env.LibStub("VaultComponentsLib-1.0"), ns, env.LibStub("LibSharedMedia-3.0")
end

-- A recording LSM: every Register call with its mask; refuses a taken key and applies the mask.
local function recorder(bit)
    local stub = { calls = {}, media = {} }
    function stub:Register(mediatype, key, data, langmask)
        table.insert(self.calls, { mediatype, key, data, langmask })
        self.media[mediatype] = self.media[mediatype] or {}
        if self.media[mediatype][key] then
            return false
        end
        if mediatype == "font" and langmask and math.floor(langmask / (bit or 128)) % 2 == 0 then
            return false
        end
        self.media[mediatype][key] = data
        return true
    end
    function stub:IsValid(mediatype, key)
        return self.media[mediatype] ~= nil and self.media[mediatype][key] ~= nil
    end
    function stub:Fetch(mediatype, key)
        return self.media[mediatype] and self.media[mediatype][key]
    end
    return stub
end

local function callsFor(stub, key)
    local out = {}
    for _, call in ipairs(stub.calls) do
        if call[2] == key then
            out[#out + 1] = call
        end
    end
    return out
end

local function pack(over)
    local p = {
        name = "Test Pack",
        version = "1.0.0",
        contract = "0.8",
        folder = "Interface\\AddOns\\TestPack\\Fonts",
        files = {
            {
                key = "ru-regular",
                name = "Test Ru",
                family = "ru",
                weight = 400,
                file = "Ru\\Ru-Regular.ttf",
                cyrillic = true,
                command = true,
                tabular = false,
                bytes = 1,
                licence = "OFL-1.1",
            },
            {
                key = "latin-bold",
                name = "Test Latin Bold",
                family = "latin",
                weight = 700,
                file = "Latin\\Latin-Bold.ttf",
                cyrillic = false,
                command = false,
                tabular = false,
                bytes = 1,
                licence = "OFL-1.1",
            },
        },
        families = {
            ru = { label = "Ru Sans", group = "clean", regular = "ru-regular", scale = 1.05 },
            latin = {
                label = "Latin Display",
                group = "fantasy",
                bold = "latin-bold",
                scale = 0.95,
                headingsOnly = true,
            },
        },
    }
    for k, v in pairs(over or {}) do
        p[k] = v
    end
    return p
end

local function byKey(list)
    local out = {}
    for _, info in ipairs(list) do
        out[info.key] = info
    end
    return out
end

describe("when VCL.Fonts registers", function()
    it("registers the core fonts at file load when the saved table is already there", function()
        local session, VCL, ns, LSM = boot({ saved = savedTable() })
        assert.are.equal("file", ns.Fonts.loadPath)
        assert.are.equal(NEXT, LSM:Fetch("font", "Vault Atkinson Next", true))
        assert.are.equal(NEXT_BOLD, LSM:Fetch("font", "Vault Atkinson Next Bold", true))
        assert.are.equal(PLEX_BOLD, LSM:Fetch("font", "Vault Plex Condensed Bold", true))
        assert.is_not_nil(LSM:Fetch("font", "Vault Atkinson Mono", true))
        assert.is_true(byKey(VCL.Fonts.Families())["atkinson-next"].registered)
        assert.same({}, session:errors())
    end)

    it("registers at VCL's ADDON_LOADED when there is no saved table, and creates it", function()
        local session, _, ns, LSM = boot()
        assert.are.equal("addon-loaded", ns.Fonts.loadPath)
        assert.are.equal(NEXT, LSM:Fetch("font", "Vault Atkinson Next", true))
        assert.same(savedTable(), session.env.VaultComponentsLibDB)
    end)

    it("adopts a saved table that arrives after the files ran, at ADDON_LOADED", function()
        local late = savedTable({ ["atkinson-mono"] = true })
        local _, VCL, ns, LSM = boot({ late = late })
        assert.are.equal("addon-loaded", ns.Fonts.loadPath)
        assert.is_nil(LSM:Fetch("font", "Vault Atkinson Mono", true), "disabled in the late table")
        assert.are.equal(NEXT, LSM:Fetch("font", "Vault Atkinson Next", true))
        VCL.Fonts.Disable("atkinson-next")
        assert.is_true(late.fonts.disabled["atkinson-next"], "the late table is the one written")
    end)

    it("hands LSM the Western mask, plus ruRU for a file with Cyrillic", function()
        local _, VCL, ns = boot({ saved = savedTable() })
        local stub = recorder()
        ns.Media.Attach(stub)
        assert.is_true(VCL.Fonts.AddCatalog(pack()))
        assert.are.equal(128 + 2, callsFor(stub, "Test Ru")[1][4])
        assert.are.equal(128, callsFor(stub, "Test Latin Bold")[1][4])
        -- The core fonts replayed into the new LSM keep their masks.
        assert.are.equal(128, callsFor(stub, "Vault Atkinson Next")[1][4])
    end)

    it("on ruRU registers only files with Cyrillic, and lists the others as unusable", function()
        local _, VCL, _, LSM = boot({ saved = savedTable(), locale = "ruRU" })
        assert.is_true(VCL.Fonts.AddCatalog(pack()))
        assert.are.equal("Interface\\AddOns\\TestPack\\Fonts\\Ru\\Ru-Regular.ttf", LSM:Fetch("font", "Test Ru", true))
        assert.is_nil(LSM:Fetch("font", "Test Latin Bold", true))
        assert.is_nil(LSM:Fetch("font", "Vault Atkinson Next", true))
        local families = byKey(VCL.Fonts.Families())
        assert.is_true(families.ru.usable)
        assert.is_true(families.ru.registered)
        assert.is_false(families.latin.usable)
        assert.is_false(families.latin.registered)
        assert.is_false(families["atkinson-next"].usable)
        local path, scale, ok = VCL.Fonts.Path("atkinson-next")
        assert.same({ GAME, 1, false }, { path, scale, ok })
    end)

    it("on koKR registers none and every family falls back to the game font", function()
        local _, VCL, _, LSM = boot({ saved = savedTable(), locale = "koKR" })
        VCL.Fonts.AddCatalog(pack())
        for _, name in ipairs({ "Vault Atkinson Next", "Vault Plex Condensed Bold", "Test Ru", "Test Latin Bold" }) do
            assert.is_nil(LSM:Fetch("font", name, true), name)
        end
        for _, info in ipairs(VCL.Fonts.Families()) do
            assert.is_false(info.usable, info.key)
            assert.are.equal(GAME, (VCL.Fonts.Path(info.key)))
        end
    end)

    it("skips unknown files with one chat line, and never calls LSM for them", function()
        local unknown = {
            "Interface\\AddOns\\TestPack\\Fonts\\Ru\\Ru-Regular.ttf",
            "Interface\\AddOns\\TestPack\\Fonts\\Latin\\Latin-Bold.ttf",
        }
        local session, VCL, ns = boot({ saved = savedTable(), unknown = unknown })
        local stub = recorder()
        ns.Media.Attach(stub)
        assert.is_true(VCL.Fonts.AddCatalog(pack()))
        assert.same({}, callsFor(stub, "Test Ru"))
        assert.same({}, callsFor(stub, "Test Latin Bold"))
        local lines = 0
        for _, line in ipairs(session:chat()) do
            if string.find(line, "Restart the game to load new files", 1, true) then
                lines = lines + 1
            end
        end
        assert.are.equal(1, lines)
        assert.same({}, session:errors())
        assert.is_false(byKey(VCL.Fonts.Families()).ru.registered)
    end)
end)

describe("VCL.Fonts.AddCatalog", function()
    it("registers a pack at once and lists its families with their source", function()
        local _, VCL, _, LSM = boot({ saved = savedTable() })
        assert.is_true(VCL.Fonts.AddCatalog(pack()))
        assert.is_not_nil(LSM:Fetch("font", "Test Ru", true))
        local families = byKey(VCL.Fonts.Families())
        assert.are.equal("Test Pack", families.ru.source)
        assert.are.equal("core", families["atkinson-next"].source)
        assert.is_true(families.ru.cyrillic)
        assert.is_true(families.ru.command)
        assert.is_true(families.latin.headingsOnly)
        assert.are.equal(0.95, families.latin.scale)
    end)

    it("refuses a pack built for a newer contract major", function()
        local _, VCL, _, LSM = boot({ saved = savedTable() })
        local ok, reason = VCL.Fonts.AddCatalog(pack({ contract = "1.0" }))
        assert.is_false(ok)
        assert.are.equal("contract", reason)
        assert.is_nil(LSM:Fetch("font", "Test Ru", true))
        assert.is_nil(byKey(VCL.Fonts.Families()).ru)
    end)

    it("skips a file key already added and reports it once", function()
        local session, VCL, ns = boot({ saved = savedTable() })
        local stub = recorder()
        ns.Media.Attach(stub)
        local p = pack()
        p.files[1].key = "atkinson-next-regular"
        p.families.ru.regular = "atkinson-next-regular"
        VCL.Fonts.AddCatalog(p)
        VCL.Fonts.AddCatalog(pack({ name = "Again", files = { p.files[1] }, families = {} }))
        assert.same({}, callsFor(stub, "Test Ru"))
        assert.are.equal(1, #session:errors())
        assert.is_not_nil(string.find(session:errors()[1], "atkinson-next-regular", 1, true))
    end)

    it("joins a family split across two AddOns: the missing weight resolves to the present one", function()
        local _, VCL = boot({ saved = savedTable() })
        local path, scale, ok = VCL.Fonts.Path("plex-condensed", false)
        assert.are.equal(PLEX_BOLD, path)
        assert.are.equal(0.961, scale)
        assert.is_true(ok)
        VCL.Fonts.AddCatalog(pack({
            files = {
                {
                    key = "plex-condensed-regular",
                    name = "Vault Plex Condensed",
                    family = "plex-condensed",
                    weight = 400,
                    file = "IBMPlexSansCondensed\\IBMPlexSansCondensed-Regular.ttf",
                    cyrillic = false,
                },
            },
            families = {
                ["plex-condensed"] = {
                    label = "IBM Plex Sans Condensed",
                    group = "condensed",
                    regular = "plex-condensed-regular",
                    scale = 0.961,
                },
            },
        }))
        assert.are.equal(
            "Interface\\AddOns\\TestPack\\Fonts\\IBMPlexSansCondensed\\IBMPlexSansCondensed-Regular.ttf",
            (VCL.Fonts.Path("plex-condensed"))
        )
        assert.are.equal(PLEX_BOLD, (VCL.Fonts.Path("plex-condensed", true)))
        assert.are.equal("core", byKey(VCL.Fonts.Families())["plex-condensed"].source)
    end)
end)

describe("VCL.Fonts.Families", function()
    it("returns new tables sorted by group then label, and filters by group", function()
        local _, VCL = boot({ saved = savedTable() })
        VCL.Fonts.AddCatalog(pack())
        local keys = {}
        for _, info in ipairs(VCL.Fonts.Families()) do
            keys[#keys + 1] = info.key
        end
        -- fredoka is a core family since 2026-12-19 (group clean, label "Fredoka" sorts after Atkinson).
        assert.same({ "atkinson-next", "fredoka", "ru", "plex-condensed", "atkinson-mono", "latin" }, keys)
        local mono = VCL.Fonts.Families("mono")
        assert.are.equal(1, #mono)
        mono[1].label = "changed"
        assert.are.equal("Atkinson Hyperlegible Mono", VCL.Fonts.Families("mono")[1].label)
    end)
end)

describe("VCL.Fonts.Enable, Disable and Path", function()
    it("Enable registers a disabled family at once", function()
        local saved = savedTable({ ["atkinson-mono"] = true })
        local _, VCL, _, LSM = boot({ saved = saved })
        assert.is_nil(LSM:Fetch("font", "Vault Atkinson Mono", true))
        assert.is_false(byKey(VCL.Fonts.Families())["atkinson-mono"].enabled)
        assert.is_true(VCL.Fonts.Enable("atkinson-mono"))
        assert.is_not_nil(LSM:Fetch("font", "Vault Atkinson Mono", true))
        assert.is_nil(saved.fonts.disabled["atkinson-mono"])
        assert.is_true((select(3, VCL.Fonts.Path("atkinson-mono"))))
    end)

    it("Disable returns reload, saves it, and Path falls back at once", function()
        local saved = savedTable()
        local _, VCL = boot({ saved = saved })
        assert.are.equal("reload", VCL.Fonts.Disable("atkinson-next"))
        assert.is_true(saved.fonts.disabled["atkinson-next"])
        local path, scale, ok = VCL.Fonts.Path("atkinson-next")
        assert.same({ GAME, 1, false }, { path, scale, ok })
        local info = byKey(VCL.Fonts.Families())["atkinson-next"]
        assert.is_false(info.enabled)
        assert.is_true(info.registered, "LSM has no unregister: it stays until the next load")
    end)

    it("Path gives the weight asked for, the scale, and falls back for unknown families", function()
        local _, VCL = boot({ saved = savedTable() })
        assert.same({ NEXT, 1, true }, { VCL.Fonts.Path("atkinson-next") })
        assert.same({ NEXT_BOLD, 1, true }, { VCL.Fonts.Path("atkinson-next", true) })
        assert.same({ GAME, 1, false }, { VCL.Fonts.Path("no-such-family") })
        assert.same({ GAME, 1, false }, { VCL.Fonts.Path(nil) })
    end)
end)

describe("VCL.Fonts.Validate", function()
    local PATH = "Interface\\AddOns\\SomeAddOn\\Fonts\\Mine.ttf"

    it("is true for a known file the FontString takes, and registers nothing", function()
        local _, VCL, ns = boot({ saved = savedTable() })
        local stub = recorder()
        ns.Media.Attach(stub)
        local before = #stub.calls
        assert.same({ true }, { VCL.Fonts.Validate(PATH) })
        assert.are.equal(before, #stub.calls)
    end)

    it("is false and unknown for a file the game does not know", function()
        local _, VCL = boot({ saved = savedTable(), unknown = { PATH } })
        assert.same({ false, "unknown" }, { VCL.Fonts.Validate(PATH) })
        assert.same({ false, "unknown" }, { VCL.Fonts.Validate("") })
    end)

    it("is false and refused when SetFont returns false or throws", function()
        local mode = "false"
        local session, VCL = boot({
            saved = savedTable(),
            setFont = function()
                if mode == "throw" then
                    error("not a font")
                end
                return false
            end,
        })
        assert.same({ false, "refused" }, { VCL.Fonts.Validate(PATH) })
        mode = "throw"
        assert.same({ false, "refused" }, { VCL.Fonts.Validate(PATH) })
        assert.same({}, session:errors())
    end)
end)

describe("VCL.Fonts without import (ADR-0052)", function()
    local PATH = "Interface\\AddOns\\VaultUI_MyMedia\\Fonts\\Mine.ttf"

    it("has no Import or RemoveImport", function()
        local _, VCL, ns = boot({ saved = savedTable() })
        assert.is_nil(VCL.Fonts.Import)
        assert.is_nil(VCL.Fonts.RemoveImport)
        assert.is_nil(ns.Fonts.Import)
        assert.is_nil(ns.Fonts.RemoveImport)
    end)

    it("loads a saved table with an old imports list cleanly and sets the list to nil", function()
        local saved = savedTable({ ["atkinson-mono"] = true })
        saved.fonts.imports = {
            { key = "mymedia:mine.ttf", name = "My Font", path = PATH, cyrillic = false },
            { key = "mymedia:bad.ttf" },
            "not a table",
        }
        local session, VCL, ns, LSM = boot({ saved = saved })
        assert.same({}, session:errors())
        assert.are.equal("file", ns.Fonts.loadPath)
        assert.is_nil(saved.fonts.imports)
        assert.same({ ["atkinson-mono"] = true }, saved.fonts.disabled)
        assert.is_nil(LSM:Fetch("font", "My Font", true))
        local list = byKey(VCL.Fonts.Families())
        assert.is_nil(list["mymedia:mine.ttf"])
        assert.is_true(list["atkinson-next"].registered)
        assert.is_false(list["atkinson-mono"].enabled)
        assert.is_false(ns.Fonts.Has("mymedia:mine.ttf"))
        assert.same({ GAME, 1, false }, { VCL.Fonts.Path("mymedia:mine.ttf") })
    end)

    it("sets an old imports list to nil when the saved table arrives late", function()
        local late = savedTable()
        late.fonts.imports = { { key = "mymedia:mine.ttf", name = "My Font", path = PATH } }
        local session, _, ns = boot({ late = late })
        assert.same({}, session:errors())
        assert.are.equal("addon-loaded", ns.Fonts.loadPath)
        assert.is_nil(late.fonts.imports)
    end)

    it("lists no import group and no missing field", function()
        local _, VCL = boot({ saved = savedTable() })
        assert.same({}, VCL.Fonts.Families("import"))
        for _, info in ipairs(VCL.Fonts.Families()) do
            assert.are_not.equal("import", info.group)
            assert.are_not.equal("import", info.source)
            assert.is_nil(info.missing)
        end
    end)
end)

describe("VCL.Fonts.Status (since contract 0.8, ADR-0054)", function()
    local MONO = "Interface\\AddOns\\VaultComponentsLib\\Media\\Fonts\\AtkinsonHyperlegibleMono\\"
        .. "AtkinsonHyperlegibleMono-Regular.ttf"

    it("is ok, disabled or missing from the family's state", function()
        local _, VCL = boot({ saved = { fonts = { disabled = { ["atkinson-mono"] = true } } } })
        assert.are.equal("ok", VCL.Fonts.Status("atkinson-next"))
        assert.are.equal("disabled", VCL.Fonts.Status("atkinson-mono"))
        assert.are.equal("missing", VCL.Fonts.Status("no-such-family"))
        assert.are.equal("missing", VCL.Fonts.Status(nil))
    end)

    it("is unusable when this client's alphabet is not covered", function()
        local _, VCL = boot({ saved = savedTable(), locale = "koKR" })
        assert.are.equal("unusable", VCL.Fonts.Status("atkinson-next"))
    end)

    it("is unknown for a file the game does not know, and refused for one it would not load", function()
        local answer = true
        local session, VCL = boot({
            saved = savedTable(),
            unknown = { MONO },
            setFont = function()
                return answer
            end,
        })
        assert.are.equal("unknown", VCL.Fonts.Status("atkinson-mono"))
        -- Cached for the session: the game learning the file changes nothing until Enable.
        session.world.unknownFiles[MONO] = nil
        answer = false
        assert.are.equal("unknown", VCL.Fonts.Status("atkinson-mono"))
        VCL.Fonts.Disable("atkinson-mono")
        assert.are.equal("disabled", VCL.Fonts.Status("atkinson-mono"))
        -- Enable clears the cache and registers it now that the game knows the file.
        VCL.Fonts.Enable("atkinson-mono")
        assert.are.equal("ok", VCL.Fonts.Status("atkinson-mono"))
    end)

    it("is refused when the file is known but was not registered and SetFont refuses it", function()
        local session, VCL = boot({
            saved = savedTable(),
            unknown = { MONO },
            setFont = function()
                return false
            end,
        })
        session.world.unknownFiles[MONO] = nil
        assert.are.equal("refused", VCL.Fonts.Status("atkinson-mono"))
        assert.same({}, session:errors())
    end)
end)

-- The warm-up: at PLAYER_LOGIN every registered, enabled, usable font file is set on a hidden font
-- string of the library's own, with text, so the client loads each file before a widget uses it.
describe("VCL.Fonts warm-up", function()
    -- Records every font string made after this call: the paths set on each and whether its
    -- frame is shown. A session loaded but not logged in, so the spec can fire PLAYER_LOGIN.
    local function recording(opts)
        opts = opts or {}
        local session = Harness.new({ saved = opts.saved and { VaultComponentsLibDB = opts.saved } or nil })
        local env = session.env
        local made = {}
        local create = env.CreateFrame
        env.CreateFrame = function(...)
            local frame = create(...)
            local createFS = frame.CreateFontString
            frame.CreateFontString = function(self, ...)
                local fs = createFS(self, ...)
                fs.fontCalls = {}
                fs.holder = self
                local setFont = fs.SetFont
                fs.SetFont = function(target, path, ...)
                    target.fontCalls[#target.fontCalls + 1] = path
                    return setFont(target, path, ...)
                end
                made[#made + 1] = fs
                return fs
            end
            return frame
        end
        session:load("VaultComponentsLib")
        local function counts()
            local out = {}
            for _, fs in ipairs(made) do
                for _, path in ipairs(fs.fontCalls) do
                    out[path] = (out[path] or 0) + 1
                end
            end
            return out
        end
        return session, env.LibStub("VaultComponentsLib-1.0"), made, counts
    end

    -- The paths of every registered family's files.
    local function registeredPaths(VCL)
        local out = {}
        for _, info in ipairs(VCL.Fonts.Families()) do
            if info.registered then
                for _, bold in ipairs({ false, true }) do
                    local path, _, ok = VCL.Fonts.Path(info.key, bold)
                    if ok then
                        out[path] = true
                    end
                end
            end
        end
        return out
    end

    it("sets each registered, enabled font file once at login, on a hidden font string with text", function()
        local session, VCL, made, counts = recording({ saved = savedTable() })
        assert.are.same({}, counts()) -- nothing before the login
        session:fire("PLAYER_LOGIN")
        session:flush()
        local expected = registeredPaths(VCL)
        assert.is_true(expected[NEXT])
        assert.is_true(expected[NEXT_BOLD])
        local seen = counts()
        for path in pairs(expected) do
            assert.are.equal(1, seen[path], path)
        end
        for path in pairs(seen) do
            assert.is_true(expected[path], path)
        end
        for _, fs in ipairs(made) do
            if #fs.fontCalls > 0 then
                assert.is_false(fs.holder:IsShown())
                assert.are.equal("Aa", fs:GetText())
            end
        end
        -- A second login event (or a reload of the event) warms nothing twice.
        session:fire("PLAYER_LOGIN")
        for path in pairs(expected) do
            assert.are.equal(1, counts()[path], path)
        end
    end)

    it("skips a disabled family", function()
        local session, _, _, counts = recording({ saved = savedTable({ ["atkinson-next"] = true }) })
        session:fire("PLAYER_LOGIN")
        assert.is_nil(counts()[NEXT])
        assert.is_nil(counts()[NEXT_BOLD])
        assert.are.equal(1, counts()[PLEX_BOLD])
    end)

    it("reports nothing when a file fails to load during the warm-up", function()
        local session, _, _, counts = recording({ saved = savedTable() })
        session.world.fontResults = { [NEXT] = "error", [NEXT_BOLD] = false }
        session:fire("PLAYER_LOGIN")
        session:flush()
        assert.are.equal(1, counts()[NEXT])
        assert.are.equal(1, counts()[NEXT_BOLD])
        assert.are.same({}, session:errors())
    end)

    it("warms a pack's files when the pack registers after login, and a family enabled later", function()
        local session, VCL, _, counts = recording({ saved = savedTable({ ["plex-condensed"] = true }) })
        session:fire("PLAYER_LOGIN")
        assert.is_nil(counts()[PLEX_BOLD])
        assert.is_true(VCL.Fonts.AddCatalog(pack()))
        assert.are.equal(1, counts()["Interface\\AddOns\\TestPack\\Fonts\\Ru\\Ru-Regular.ttf"])
        assert.are.equal(1, counts()["Interface\\AddOns\\TestPack\\Fonts\\Latin\\Latin-Bold.ttf"])
        VCL.Fonts.Enable("plex-condensed")
        assert.are.equal(1, counts()[PLEX_BOLD])
    end)

    it("warms at load when the library loads after the login (IsLoggedIn already true)", function()
        for _, saved in ipairs({ savedTable(), false }) do
            local session = Harness.new({ saved = saved and { VaultComponentsLibDB = saved } or nil })
            local env = session.env
            env.IsLoggedIn = function()
                return true
            end
            local seen = {}
            local create = env.CreateFrame
            env.CreateFrame = function(...)
                local frame = create(...)
                local createFS = frame.CreateFontString
                frame.CreateFontString = function(self, ...)
                    local fs = createFS(self, ...)
                    local setFont = fs.SetFont
                    fs.SetFont = function(target, path, ...)
                        seen[path] = (seen[path] or 0) + 1
                        return setFont(target, path, ...)
                    end
                    return fs
                end
                return frame
            end
            session:load("VaultComponentsLib")
            assert.are.equal(1, seen[NEXT], tostring(saved and "saved" or "no saved table"))
            assert.are.equal(1, seen[NEXT_BOLD])
            assert.are.same({}, session:errors())
        end
    end)

    it("does not warm a pack added before login until the login", function()
        local session, VCL, _, counts = recording({ saved = savedTable() })
        assert.is_true(VCL.Fonts.AddCatalog(pack()))
        assert.is_nil(counts()["Interface\\AddOns\\TestPack\\Fonts\\Ru\\Ru-Regular.ttf"])
        session:fire("PLAYER_LOGIN")
        assert.are.equal(1, counts()["Interface\\AddOns\\TestPack\\Fonts\\Ru\\Ru-Regular.ttf"])
    end)
end)
