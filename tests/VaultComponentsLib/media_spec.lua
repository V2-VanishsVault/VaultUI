-- VCL.Media (Core/Media.lua): the wrapper over LibSharedMedia-3.0 (ADR-0028). Most cases use a stub
-- LSM attached through ns.Media.Attach; the last ones run the embedded copies of LibStub,
-- CallbackHandler-1.0 and LibSharedMedia-3.0 from Libs/, loaded through their XML as in game.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    return session, VCL, session.ns.VaultComponentsLib
end

-- A stub LSM: Register, Fetch (with a global override per type), List, and the two callbacks the
-- wrapper listens to, fired by stub:fire(event, ...).
local function stubLSM()
    local stub = { media = {}, overrides = {}, handlers = {}, registered = {} }
    function stub:Register(mediatype, key, data)
        self.media[mediatype] = self.media[mediatype] or {}
        if self.media[mediatype][key] then
            return false
        end
        self.media[mediatype][key] = data
        table.insert(self.registered, { mediatype, key, data })
        self:fire("LibSharedMedia_Registered", mediatype, key)
        return true
    end
    function stub:Fetch(mediatype, key)
        local t = self.media[mediatype]
        if not t then
            return nil
        end
        local override = self.overrides[mediatype]
        return override and t[override] or t[key]
    end
    function stub:List(mediatype)
        local t = self.media[mediatype]
        if not t then
            return nil
        end
        local keys = {}
        for key in pairs(t) do
            keys[#keys + 1] = key
        end
        table.sort(keys)
        return keys
    end
    function stub:SetGlobal(mediatype, key)
        self.overrides[mediatype] = key
        self:fire("LibSharedMedia_SetGlobal", mediatype, key)
    end
    function stub.RegisterCallback(owner, event, fn)
        stub.handlers[event] = stub.handlers[event] or {}
        stub.handlers[event][owner] = fn
    end
    function stub.UnregisterAllCallbacks(owner)
        for _, list in pairs(stub.handlers) do
            list[owner] = nil
        end
    end
    function stub:fire(event, ...)
        for _, fn in pairs(self.handlers[event] or {}) do
            fn(event, ...)
        end
    end
    return stub
end

describe("VCL.Media with a stub LSM", function()
    it("is public with the documented members", function()
        local _, VCL = boot()
        for _, name in ipairs({ "Register", "Fetch", "List", "HasShared" }) do
            assert.are.equal("function", type(VCL.Media[name]), name)
        end
        assert.are.equal("statusbar", VCL.Media.TYPES.STATUSBAR)
        assert.is_nil(VCL.Media.RegisterOwn, "RegisterOwn stays on ns")
    end)

    it("forwards Register to LSM and fetches LSM's path", function()
        local _, VCL, ns = boot()
        local stub = stubLSM()
        ns.Media.Attach(stub)
        -- Attaching replays the library's own textures (Core/Textures.lua) into the new LSM first.
        local before = #stub.registered
        assert.is_true(VCL.Media.Register("StatusBar", "Vault Flat", "Interface\\AddOns\\X\\flat"))
        assert.same({ "statusbar", "Vault Flat", "Interface\\AddOns\\X\\flat" }, stub.registered[before + 1])
        assert.are.equal("Interface\\AddOns\\X\\flat", VCL.Media.Fetch("statusbar", "Vault Flat"))
        local listed = {}
        for _, key in ipairs(VCL.Media.List("statusbar")) do
            listed[key] = true
        end
        assert.is_true(listed["Vault Flat"])
        assert.is_true(listed["Vault Gloss"])
        assert.is_true(VCL.Media.HasShared())
    end)

    it("falls back to the caller's path, then the type's default, for a missing key", function()
        local _, VCL, ns = boot()
        ns.Media.Attach(stubLSM())
        assert.are.equal("Interface\\mine", VCL.Media.Fetch("statusbar", "Nope", "Interface\\mine"))
        assert.are.equal("Interface\\Buttons\\WHITE8X8", VCL.Media.Fetch("statusbar", "Nope"))
        assert.are.equal("Interface\\Buttons\\WHITE8X8", VCL.Media.Fetch("background", "Nope"))
        assert.are.equal("Fonts\\FRIZQT__.TTF", VCL.Media.Fetch("font", "Nope"))
        assert.is_nil(VCL.Media.Fetch("border", "Nope"))
        assert.is_nil(VCL.Media.Fetch("sound", "Nope"))
    end)

    it("works without LSM, from its own list", function()
        local _, VCL, ns = boot()
        ns.Media.Attach(nil)
        assert.is_false(VCL.Media.HasShared())
        assert.is_true(VCL.Media.Register("font", "Vault Sans", "Interface\\AddOns\\X\\sans.ttf"))
        assert.are.equal("Interface\\AddOns\\X\\sans.ttf", VCL.Media.Fetch("font", "Vault Sans"))
        -- Attaching nil keeps the library's own fonts (Core/Fonts.lua) in our list beside it.
        local listed = {}
        for _, key in ipairs(VCL.Media.List("font")) do
            listed[key] = true
        end
        assert.is_true(listed["Vault Sans"])
        assert.are.equal("Fonts\\FRIZQT__.TTF", VCL.Media.Fetch("font", "Other"))
    end)

    it("hands media registered before LSM to LSM when it attaches", function()
        local _, VCL, ns = boot()
        ns.Media.Attach(nil)
        VCL.Media.Register("statusbar", "Early", "Interface\\early")
        local stub = stubLSM()
        ns.Media.Attach(stub)
        assert.are.equal("Interface\\early", stub.media.statusbar.Early)
    end)

    it("registers Media.OWN entries once, and later entries on the next call", function()
        local _, _, ns = boot()
        local stub = stubLSM()
        ns.Media.Attach(stub)
        local before = #stub.registered
        table.insert(ns.Media.OWN, { "statusbar", "Vault A", "Interface\\a" })
        assert.are.equal(1, ns.Media.RegisterOwn())
        assert.are.equal(0, ns.Media.RegisterOwn())
        table.insert(ns.Media.OWN, { "statusbar", "Vault B", "Interface\\b" })
        assert.are.equal(1, ns.Media.RegisterOwn())
        assert.are.equal(before + 2, #stub.registered)
    end)

    it("refuses a call without a type, key or path", function()
        local _, VCL = boot()
        assert.has_error(function()
            VCL.Media.Register("statusbar", nil, "x")
        end, "VCL.Media.Register")
        assert.has_error(function()
            VCL.Media.Register("statusbar", "k")
        end, "VCL.Media.Register")
    end)
end)

describe("VCL.Media restyles when media in use changes", function()
    it("invalidates the style caches when LSM registers a key a widget fetched", function()
        local session, VCL, ns = boot()
        local stub = stubLSM()
        ns.Media.Attach(stub)
        VCL.Media.Fetch("statusbar", "Later")
        local before = ns.Style.Generation()
        stub:Register("statusbar", "Unused", "Interface\\unused")
        assert.are.equal(before, ns.Style.Generation(), "an unused key changes nothing")
        stub:Register("statusbar", "Later", "Interface\\later")
        assert.are.equal(before + 1, ns.Style.Generation())
        session:flush()
        assert.are.equal("Interface\\later", VCL.Media.Fetch("statusbar", "Later"))
    end)

    it("invalidates when a global override is set for a type in use", function()
        local _, VCL, ns = boot()
        local stub = stubLSM()
        ns.Media.Attach(stub)
        stub:Register("statusbar", "A", "Interface\\a")
        stub:Register("statusbar", "B", "Interface\\b")
        local before = ns.Style.Generation()
        stub:SetGlobal("font", "X")
        assert.are.equal(before, ns.Style.Generation(), "a type nobody fetched changes nothing")
        VCL.Media.Fetch("statusbar", "A")
        stub:SetGlobal("statusbar", "B")
        assert.are.equal(before + 1, ns.Style.Generation())
        assert.are.equal("Interface\\b", VCL.Media.Fetch("statusbar", "A"))
    end)

    it("stops listening to an LSM it was detached from", function()
        local _, VCL, ns = boot()
        local old = stubLSM()
        ns.Media.Attach(old)
        VCL.Media.Fetch("statusbar", "K")
        ns.Media.Attach(stubLSM())
        local before = ns.Style.Generation()
        old:Register("statusbar", "K", "Interface\\k")
        assert.are.equal(before, ns.Style.Generation())
    end)
end)

describe("the embedded libraries", function()
    it("load from Libs/ through their XML: CallbackHandler-1.0 and LibSharedMedia-3.0", function()
        local session = boot()
        local LibStub = session.env.LibStub
        assert.is_not_nil(LibStub("CallbackHandler-1.0", true))
        local LSM = LibStub("LibSharedMedia-3.0", true)
        assert.is_not_nil(LSM)
        assert.is_not_nil(LSM:Fetch("statusbar", "Blizzard"))
        assert.same({}, session:errors())
    end)

    it("attach the real LSM to VCL.Media, which restyles on its callbacks", function()
        local session, VCL, ns = boot()
        local LSM = session.env.LibStub("LibSharedMedia-3.0")
        assert.is_true(VCL.Media.HasShared())
        assert.is_true(VCL.Media.Register("statusbar", "Vault Test", "Interface\\AddOns\\VaultComponentsLib\\t"))
        assert.are.equal("Interface\\AddOns\\VaultComponentsLib\\t", LSM:Fetch("statusbar", "Vault Test"))
        VCL.Media.Fetch("statusbar", "Other AddOn's Bar")
        local before = ns.Style.Generation()
        LSM:Register("statusbar", "Other AddOn's Bar", "Interface\\AddOns\\Other\\bar")
        assert.are.equal(before + 1, ns.Style.Generation())
        assert.are.equal("Interface\\AddOns\\Other\\bar", VCL.Media.Fetch("statusbar", "Other AddOn's Bar"))
        assert.same({}, session:errors())
    end)
end)

describe("VCL.Media.Register since contract 0.8", function()
    -- A stub LSM that records the mask and refuses a taken key.
    local function recorder()
        local stub = { calls = {}, media = {} }
        function stub:Register(mediatype, key, data, langmask)
            table.insert(self.calls, { mediatype, key, data, langmask })
            self.media[mediatype] = self.media[mediatype] or {}
            if self.media[mediatype][key] then
                return false
            end
            self.media[mediatype][key] = data
            return true
        end
        function stub:Fetch(mediatype, key)
            return self.media[mediatype] and self.media[mediatype][key]
        end
        return stub
    end

    it("passes langmask to LSM", function()
        local _, VCL, ns = boot()
        local stub = recorder()
        ns.Media.Attach(stub)
        assert.is_true(VCL.Media.Register("font", "Masked", "Interface\\AddOns\\X\\m.ttf", 130))
        assert.same({ "font", "Masked", "Interface\\AddOns\\X\\m.ttf", 130 }, stub.calls[#stub.calls])
    end)

    it("refuses an unknown font or statusbar file before LSM, with one chat line per session", function()
        local session, VCL, ns = boot()
        local stub = recorder()
        ns.Media.Attach(stub)
        local before = #stub.calls
        session.world.unknownFiles["Interface\\AddOns\\X\\new.ttf"] = true
        session.world.unknownFiles["Interface\\AddOns\\X\\new.tga"] = true
        assert.is_false(VCL.Media.Register("font", "New", "Interface\\AddOns\\X\\new.ttf"))
        assert.is_false(VCL.Media.Register("statusbar", "New", "Interface\\AddOns\\X\\new.tga"))
        assert.are.equal(before, #stub.calls)
        assert.same({ "VaultComponentsLib: Restart the game to load new files." }, session:chat())
        assert.are.equal("Fonts\\FRIZQT__.TTF", VCL.Media.Fetch("font", "New"))
        assert.same({}, session:errors())
    end)

    it("does not check IsKnownFile for a custom type, whose data need not be a file", function()
        local session, VCL, ns = boot()
        local stub = recorder()
        ns.Media.Attach(stub)
        session.world.unknownFiles["not a file"] = true
        assert.is_true(VCL.Media.Register("mytype", "Custom", "not a file"))
        assert.same({ "mytype", "Custom", "not a file" }, stub.calls[#stub.calls])
        assert.same({}, session:chat())
    end)

    it("does not keep a path LSM refused: Fetch falls back instead", function()
        local _, VCL, ns = boot()
        local stub = recorder()
        stub.media.statusbar = { Taken = "Interface\\theirs" }
        ns.Media.Attach(stub)
        assert.is_false(VCL.Media.Register("statusbar", "Taken", "Interface\\mine"))
        stub.media.statusbar.Taken = nil
        assert.are.equal("Interface\\fallback", VCL.Media.Fetch("statusbar", "Taken", "Interface\\fallback"))
        -- And it is not replayed into the next LSM.
        local next = recorder()
        ns.Media.Attach(next)
        for _, call in ipairs(next.calls) do
            assert.are_not.equal("Taken", call[2])
        end
    end)

    it("without LSM applies the mask rule to fonts", function()
        local session = Harness.new()
        session.world.locale = "ruRU"
        session:boot({ "VaultComponentsLib" })
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        session.ns.VaultComponentsLib.Media.Attach(nil)
        assert.is_false(VCL.Media.Register("font", "Latin", "Interface\\AddOns\\X\\l.ttf", 128))
        assert.is_false(VCL.Media.Register("font", "NoMask", "Interface\\AddOns\\X\\n.ttf"))
        assert.is_true(VCL.Media.Register("font", "Cyr", "Interface\\AddOns\\X\\c.ttf", 130))
        assert.are.equal("Fonts\\FRIZQT__.TTF", VCL.Media.Fetch("font", "Latin"))
    end)

    it("the embedded LSM never reports to the error handler for an unknown file of ours", function()
        local session, VCL = boot()
        session.world.unknownFiles["Interface\\AddOns\\X\\gone.ttf"] = true
        assert.is_false(VCL.Media.Register("font", "Gone", "Interface\\AddOns\\X\\gone.ttf"))
        assert.same({}, session:errors())
    end)
end)
