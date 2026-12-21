-- VaultUI Media (docs/plan/vcl-media.md, sections 3.1 and 10.2, unit M8): the AddOn loads after
-- VaultComponentsLib, hands its font catalog and texture pack to VCL with name, version and contract
-- "0.8", adds nothing else, and records for probe F8 whether VCL's own fonts were registered when
-- Media.lua ran.

local TOC = "addons/VaultUI_Media/VaultUI_Media.toc"
local FONTS = "Interface\\AddOns\\VaultUI_Media\\Fonts"
local TEXTURES = "Interface\\AddOns\\VaultUI_Media\\Textures\\"

-- The files the .toc loads, in order, with "/" separators.
local function tocFiles()
    local file = assert(io.open(TOC, "r"))
    local files = {}
    for raw in file:lines() do
        local line = string.gsub(raw, "^%s*(.-)%s*$", "%1")
        if line ~= "" and string.sub(line, 1, 1) ~= "#" then
            files[#files + 1] = string.gsub(line, "\\", "/")
        end
    end
    file:close()
    return files
end

-- A session with VCL loaded. opts.saved: VaultComponentsLibDB (nil: none, so VCL registers at its
-- ADDON_LOADED); opts.holdVCLLoaded: VCL's ADDON_LOADED never fires, as if the game had not sent it
-- before VaultUI Media's files ran; opts.spy(VCL): runs after VCL loads, before the media AddOn.
local function boot(opts)
    opts = opts or {}
    local session = Harness.new({ saved = opts.saved and { VaultComponentsLibDB = opts.saved } or nil })
    session.world.locale = opts.locale
    if opts.holdVCLLoaded then
        local fire = session.fire
        session.fire = function(self, event, name, ...)
            if event == "ADDON_LOADED" and name == "VaultComponentsLib" then
                self.world.loaded.VaultComponentsLib = nil
                return
            end
            return fire(self, event, name, ...)
        end
    end
    session:load("VaultComponentsLib")
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    if opts.spy then
        opts.spy(VCL, session)
    end
    local ns = session:load("VaultUI_Media")
    return session, ns, VCL, session.env.LibStub("LibSharedMedia-3.0")
end

local function savedTable()
    return { fonts = { disabled = {} } }
end

-- Records every AddCatalog and AddPack call, then calls the real function.
local function recorder(calls)
    return function(VCL)
        local addCatalog, addPack = VCL.Fonts.AddCatalog, VCL.Textures.AddPack
        VCL.Fonts.AddCatalog = function(pack)
            calls[#calls + 1] = { kind = "fonts", pack = pack }
            return addCatalog(pack)
        end
        VCL.Textures.AddPack = function(pack)
            calls[#calls + 1] = { kind = "textures", pack = pack }
            return addPack(pack)
        end
    end
end

describe("VaultUI Media: loading", function()
    it("loads after VaultComponentsLib without errors", function()
        local session = boot({ saved = savedTable() })
        assert.are.equal(0, #session:errors())
        assert.is_true(session.world.loaded.VaultUI_Media)
    end)

    it("names itself VaultUI Media and depends on the library", function()
        local session = boot()
        local meta = session.world.metadata.VaultUI_Media
        assert.are.equal("VaultUI Media", meta.Title)
        assert.are.equal("VaultComponentsLib", meta.Dependencies)
        assert.are.equal("16001", meta.Interface)
    end)

    it("puts the .toc's version in its namespace", function()
        local session, ns = boot()
        assert.are.equal(session.world.metadata.VaultUI_Media.Version, ns.VERSION)
        assert.is_true(string.match(ns.VERSION, "^%d+%.%d+%.%d+$") ~= nil)
    end)

    it("loads the version, the catalog and the manifests before Media.lua", function()
        assert.are.same({
            "Core/Version.lua",
            "Fonts/Catalog.lua",
            "Textures/Manifest.lua",
            "Icons/mono/Manifest.lua",
            "Icons/color/Manifest.lua",
            "Media.lua",
        }, tocFiles())
    end)
end)

describe("VaultUI Media: the packs it adds", function()
    it("adds one font catalog and one texture pack, each with name, version and contract 0.8", function()
        local calls = {}
        local _, ns = boot({ saved = savedTable(), spy = recorder(calls) })
        assert.are.equal(2, #calls)
        local fonts, textures = calls[1], calls[2]
        assert.are.equal("fonts", fonts.kind)
        assert.are.equal("textures", textures.kind)
        for _, call in ipairs(calls) do
            assert.are.equal("VaultUI Media", call.pack.name)
            assert.are.equal(ns.VERSION, call.pack.version)
            assert.are.equal("0.8", call.pack.contract)
        end
        assert.are.equal(FONTS, fonts.pack.folder)
        assert.are.equal(ns.FontCatalog.files, fonts.pack.files)
        assert.are.equal(ns.FontCatalog.families, fonts.pack.families)
        assert.are.equal("Interface\\AddOns\\VaultUI_Media\\Textures", textures.pack.folder)
        assert.are.equal(ns.TextureManifest, textures.pack.manifest)
    end)

    it("its font families join VCL under the pack's name and every file registers with LibSharedMedia", function()
        local _, ns, VCL, LSM = boot({ saved = savedTable() })
        local all = {}
        for _, family in ipairs(VCL.Fonts.Families()) do
            all[family.key] = family
        end
        -- A family split across the two AddOns (IBM Plex Sans Condensed) keeps VCL's "core" source.
        local count = 0
        for key in pairs(ns.FontCatalog.families) do
            assert.truthy(all[key], key)
            if all[key].source == "VaultUI Media" then
                count = count + 1
            end
        end
        assert.is_true(count > 0)
        for _, file in ipairs(ns.FontCatalog.files) do
            assert.are.equal(FONTS .. "\\" .. file.file, LSM:Fetch("font", file.name, true), file.key)
        end
    end)

    it("its textures join VCL.TextureList under the pack's name; bar strips register as statusbar", function()
        local _, ns, VCL, LSM = boot({ saved = savedTable() })
        local listed = {}
        for _, entry in ipairs(VCL.TextureList()) do
            if entry.pack == "VaultUI Media" then
                listed[entry.name] = entry
            end
        end
        for name, info in pairs(ns.TextureManifest) do
            assert.truthy(listed[name], name)
            assert.are.equal(TEXTURES .. name .. "." .. info.ext, listed[name].path)
        end
        local bar = listed["bar-flat"]
        assert.truthy(bar.lsmName)
        assert.are.equal(TEXTURES .. "bar-flat.tga", LSM:Fetch("statusbar", bar.lsmName, true))
    end)

    it("adds nothing else: no globals, no frames, no events", function()
        local session = Harness.new({ saved = { VaultComponentsLibDB = savedTable() } })
        session:load("VaultComponentsLib")
        local env, world = session.env, session.world
        local globals = {}
        for key in pairs(env) do
            globals[key] = true
        end
        local frames = #world.frames
        local events = 0
        for _, registered in pairs(world.events) do
            for _ in pairs(registered) do
                events = events + 1
            end
        end
        session:load("VaultUI_Media")
        for key in pairs(env) do
            assert.is_true(globals[key] == true, "new global " .. tostring(key))
        end
        assert.are.equal(frames, #world.frames)
        local after = 0
        for _, registered in pairs(world.events) do
            for _ in pairs(registered) do
                after = after + 1
            end
        end
        assert.are.equal(events, after)
    end)

    it("skips a library without VCL.Fonts or VCL.Textures.AddPack, without an error", function()
        local session = boot({
            saved = savedTable(),
            spy = function(VCL)
                VCL.Fonts = nil
                VCL.Textures = nil
            end,
        })
        assert.are.equal(0, #session:errors())
        assert.is_true(session.world.loaded.VaultUI_Media)
    end)
end)

describe("VaultUI Media: probe F8", function()
    it("records that VCL's fonts were registered at file load", function()
        local _, ns = boot({ saved = savedTable() })
        assert.is_true(ns.F8.vclLoaded)
        assert.is_true(ns.F8.coreFamilies > 0)
        assert.are.equal(ns.F8.coreFamilies, ns.F8.coreRegistered)
        assert.is_true(ns.F8.coreFontsReady)
    end)

    it("records that they were not when VCL's ADDON_LOADED fallback had not run yet", function()
        -- No saved table at VCL's file load, and its ADDON_LOADED not sent before our files run.
        local _, ns = boot({ holdVCLLoaded = true })
        assert.is_false(ns.F8.vclLoaded)
        assert.is_true(ns.F8.coreFamilies > 0)
        assert.are.equal(0, ns.F8.coreRegistered)
        assert.is_false(ns.F8.coreFontsReady)
    end)

    it("counts only VCL's own families, not the pack's", function()
        local _, ns, VCL = boot({ saved = savedTable() })
        local core = 0
        for _, family in ipairs(VCL.Fonts.Families()) do
            if family.source == "core" and family.enabled and family.usable then
                core = core + 1
            end
        end
        assert.are.equal(core, ns.F8.coreFamilies)
    end)

    it("counts no families on a client whose alphabet no font covers", function()
        local _, ns = boot({ saved = savedTable(), locale = "koKR" })
        assert.are.equal(0, ns.F8.coreFamilies)
        assert.is_true(ns.F8.coreFontsReady)
    end)
end)
