-- The plugin kernel: registration rules, lifecycle, handles, hook points, error isolation,
-- profiles and the sealed global (ADR-0012).

local function boot(opts)
    local session = Harness.new(opts):boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.env.VaultUI, session.ns.VaultUI
end

local function plugin(session, name, spec)
    return session:plugin(name, nil, function(env)
        return env.VaultUI.Register(name, spec or { needs = { 0, 1 } })
    end)
end

describe("the VaultUI global", function()
    it("is sealed and has exactly the four members", function()
        local _, VaultUI = boot()
        assert.are.equal("userdata", type(VaultUI))
        assert.has_error(function()
            VaultUI.Register = function() end
        end, "read-only")
        assert.has_error(function()
            rawset(VaultUI, "x", 1)
        end)
        assert.are.equal("function", type(VaultUI.Register))
        assert.are.equal("function", type(VaultUI.Version))
        assert.are.equal("function", type(VaultUI.Has))
        assert.are.equal("function", type(VaultUI.Each))
        assert.is_nil(VaultUI.Kernel)
        assert.is_false(getmetatable(VaultUI))
    end)

    it("falls back to a read-only table without newproxy", function()
        local _, _, ns = boot()
        local sealed = ns.Seal({ a = 1 })
        assert.are.equal(1, sealed.a)
        local session = Harness.new()
        session.env.newproxy = nil
        session:boot({ "VaultComponentsLib", "VaultUI" })
        assert.are.equal("table", type(session.env.VaultUI))
        assert.has_error(function()
            session.env.VaultUI.x = 1
        end, "read-only")
    end)

    it("reports its version and features", function()
        local _, VaultUI = boot()
        local version, major, minor = VaultUI.Version()
        assert.matches("^%d+%.%d+%.%d+$", version)
        assert.are.same({ 0, 3 }, { major, minor })
        assert.is_true(VaultUI.Has("hooks.filter"))
        assert.is_false(VaultUI.Has("hooks.around"))
    end)
end)

describe("registration", function()
    it("accepts a plugin during its own load and runs its lifecycle", function()
        local session, VaultUI = boot()
        local log = {}
        local handle = plugin(session, "MyPlugin", {
            needs = { 0, 1 },
            defaults = { size = 10 },
            OnInit = function(h)
                log[#log + 1] = "init:" .. h.db.size
            end,
            OnEnable = function()
                log[#log + 1] = "enable"
            end,
        })
        -- Already logged in, so a late plugin is enabled at once (ready phases replayed).
        assert.are.same({ "init:10", "enable" }, log)
        assert.are.equal("enabled", handle:GetState())
        local names = {}
        for name, info in VaultUI.Each() do
            names[#names + 1] = name .. "=" .. info.state
        end
        assert.are.same({ "Style=enabled", "MyPlugin=enabled" }, names)
    end)

    it("refuses AddOns without the plugin flag, a second registration and late registration", function()
        local session, VaultUI = boot()
        assert.has_error(function()
            session:plugin("NoFlag", {}, function(env)
                env.VaultUI.Register("NoFlag", {})
            end)
        end, "X-VaultUI-Plugin: 1")
        plugin(session, "Once")
        assert.has_error(function()
            VaultUI.Register("Once", {})
        end)
        assert.has_error(function()
            VaultUI.Register("VaultUI", {})
        end, "RegisterInternal")
    end)

    it("refuses an AddOn registering under another AddOn's name", function()
        local session = boot()
        session.world.metadata.Victim = { ["X-VaultUI-Plugin"] = "1" }
        assert.has_error(function()
            session:plugin("Attacker", nil, function(env)
                env.VaultUI.Register("Victim", {})
            end)
        end, "cannot register as Victim")
    end)

    it("refuses a plugin whose id is VaultUI's own or another plugin's", function()
        local session = boot()
        for _, name in ipairs({ "!VaultUI", "Vault.UI", "Vault UI" }) do
            assert.has_error(function()
                plugin(session, name)
            end, 'maps to plugin id "vaultui"')
        end
        local first = plugin(session, "MyPlugin")
        assert.are.equal("myplugin", first.id)
        assert.has_error(function()
            plugin(session, "My.Plugin")
        end, "already taken")
        assert.is_true(first:RegisterCommand("go", { run = function() end }))
    end)

    it("refuses a plugin that needs a newer API", function()
        local session = boot()
        assert.has_error(function()
            plugin(session, "Future", { needs = { 0, 99 } })
        end, "needs plugin API 0.99")
        assert.has_error(function()
            plugin(session, "NextMajor", { needs = { 1, 0 } })
        end, "needs plugin API 1.0")
    end)

    -- Plugin API 0.3 added the secondary, tertiary and background color settings and commands.
    it("is plugin API 0.3, and takes a plugin that needs 0.3", function()
        local session, VaultUI = boot()
        local _, major, minor = VaultUI.Version()
        assert.are.equal(0, major)
        assert.are.equal(3, minor)
        local handle = plugin(session, "NeedsThree", { needs = { 0, 3 } })
        assert.are.equal("needsthree", handle.id)
        assert.has_error(function()
            plugin(session, "NeedsFour", { needs = { 0, 4 } })
        end, "needs plugin API 0.4")
    end)

    it("waits for login before enabling plugins that load at startup", function()
        local session = Harness.new()
        session:load("VaultComponentsLib")
        session:load("VaultUI")
        local enabled = false
        plugin(session, "Early", {
            OnEnable = function()
                enabled = true
            end,
        })
        assert.is_false(enabled)
        session:fire("PLAYER_LOGIN")
        assert.is_true(enabled)
    end)
end)

describe("handles", function()
    it("deliver game events through the kernel frame and remove them on disable", function()
        local session, _, ns = boot()
        local handle = plugin(session, "Events")
        local got = {}
        handle:RegisterEvent("PLAYER_TARGET_CHANGED", function(event, arg)
            got[#got + 1] = event .. ":" .. tostring(arg)
        end)
        session:fire("PLAYER_TARGET_CHANGED", "x")
        assert.are.same({ "PLAYER_TARGET_CHANGED:x" }, got)
        handle:Disable("test")
        session:fire("PLAYER_TARGET_CHANGED", "y")
        assert.are.equal(1, #got)
        assert.are.equal(0, ns.Events.Count("PLAYER_TARGET_CHANGED"))
    end)

    it("coalesce bursty events to one call per frame", function()
        local session = boot()
        local handle = plugin(session, "Bursty")
        local calls = 0
        handle:RegisterEvent("UNIT_AURA", function()
            calls = calls + 1
        end, { coalesce = true })
        for _ = 1, 20 do
            session:fire("UNIT_AURA", "player")
        end
        assert.are.equal(0, calls)
        session:flush()
        assert.are.equal(1, calls)
    end)

    it("refuse being called with a dot instead of a colon", function()
        local session = boot()
        local handle = plugin(session, "Dots")
        assert.has_error(function()
            handle.RegisterEvent("PLAYER_LOGIN", function() end)
        end, "with a colon")
    end)

    it("register owner-prefixed commands that stop while the plugin is off", function()
        local session = boot()
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        local handle = plugin(session, "My Plugin!")
        local ran = 0
        handle:RegisterCommand("greet", {
            run = function()
                ran = ran + 1
            end,
        })
        assert.is_true(VCL.HasCommand("myplugin.greet"))
        VCL.RunCommand("myplugin.greet")
        handle:Disable()
        VCL.RunCommand("myplugin.greet")
        assert.are.equal(1, ran)
    end)
end)

describe("combat", function()
    it("queues work until combat ends, with keys that never clash between plugins", function()
        local session = boot()
        local a = plugin(session, "A")
        local b = plugin(session, "B")
        local ran = {}
        session:setCombat(true)
        a:AfterCombat(function()
            ran[#ran + 1] = "a1"
        end, "layout")
        a:AfterCombat(function()
            ran[#ran + 1] = "a2"
        end, "layout")
        b:AfterCombat(function()
            ran[#ran + 1] = "b"
        end, "layout")
        assert.are.same({}, ran)
        session:setCombat(false)
        assert.are.same({ "a2", "b" }, ran)
    end)
end)

describe("hook points", function()
    it("run filters by priority, then registration order, and keep the value on error or nil", function()
        local session = boot()
        local owner = plugin(session, "Owner")
        local a = plugin(session, "A")
        local b = plugin(session, "B")
        owner:DefineHook("owner.label", "filter")
        a:Filter("owner.label", function(v)
            return v .. "+a"
        end)
        b:Filter("owner.label", function(v)
            return v .. "+b(5)"
        end, 5)
        a:Filter("owner.label", function()
            error("broken filter")
        end)
        b:Filter("owner.label", function()
            return nil
        end)
        assert.are.equal("x+b(5)+a", owner:ApplyFilters("owner.label", "x"))
        assert.matches("broken filter", session:errors()[1])
    end)

    it("let only the owner declare and fire, with its own prefix", function()
        local session = boot()
        local owner = plugin(session, "Owner")
        local other = plugin(session, "Other")
        assert.has_error(function()
            owner:DefineHook("other.thing", "event")
        end, 'must start with "owner."')
        owner:DefineHook("owner.ready", "event")
        assert.has_error(function()
            other:Fire("owner.ready")
        end, "only the owner")
        assert.has_error(function()
            owner:DefineHook("owner.ready", "event")
        end, "already declared")
    end)

    it("accept listeners before the owner declares the point, and drop the wrong kind", function()
        local session = boot()
        local early = plugin(session, "Early")
        local seen = {}
        early:Listen("owner.ready", function(v)
            seen[#seen + 1] = v
        end)
        early:Filter("owner.ready", function(v)
            return v
        end)
        local owner = plugin(session, "Owner")
        owner:DefineHook("owner.ready", "event")
        owner:Fire("owner.ready", 42)
        assert.are.same({ 42 }, seen)
        assert.matches("used owner.ready as a filter", session:errors()[1])
    end)

    it("pass slot builders the owner's container", function()
        local session = boot()
        local owner = plugin(session, "Owner")
        local other = plugin(session, "Other")
        owner:DefineHook("owner.panel", "slot")
        other:AddToSlot("owner.panel", function(container, extra)
            container.items[#container.items + 1] = extra
        end)
        local container = { items = {} }
        owner:BuildSlot("owner.panel", container, "row")
        assert.are.same({ "row" }, container.items)
    end)

    it("republish Blizzard global functions, hooking each only once", function()
        local session = boot()
        local env = session.env
        local calls = {}
        env.ToggleAllBags = function(arg)
            calls[#calls + 1] = "blizzard:" .. tostring(arg)
        end
        local a = plugin(session, "A")
        local b = plugin(session, "B")
        assert.is_true(a:ListenBlizzard("ToggleAllBags", function(arg)
            calls[#calls + 1] = "a:" .. tostring(arg)
        end))
        b:ListenBlizzard("ToggleAllBags", function()
            calls[#calls + 1] = "b"
        end)
        env.ToggleAllBags(1)
        assert.are.same({ "blizzard:1", "a:1", "b" }, calls)
        assert.are.equal(1, #session.world.hooks)
        assert.is_false(a:ListenBlizzard("NoSuchFunction", function() end))
    end)

    it("dispatch with listeners added mid-dispatch waiting for the next one", function()
        local session = boot()
        local owner = plugin(session, "Owner")
        owner:DefineHook("owner.tick", "event")
        local count = 0
        owner:Listen("owner.tick", function()
            count = count + 1
            owner:Listen("owner.tick", function()
                count = count + 100
            end)
        end)
        owner:Fire("owner.tick")
        assert.are.equal(1, count)
    end)
end)

describe("error isolation", function()
    it("rate-limits forwarded errors and trips the circuit breaker", function()
        local session, _, ns = boot()
        local handle = plugin(session, "Flaky")
        local disabledWith
        handle:RegisterEvent("BAG_UPDATE", function()
            error("flaky")
        end)
        local spec = ns.Kernel.List()
        assert.is_not_nil(spec)
        for _ = 1, ns.Errors.TRIP_PER_WINDOW + 5 do
            session:fire("BAG_UPDATE")
        end
        assert.are.equal(ns.Errors.FORWARD_PER_WINDOW, #session:errors())
        session:flush()
        assert.are.equal("disabled", handle:GetState())
        for _, info in ipairs(ns.Kernel.List()) do
            if info.name == "Flaky" then
                disabledWith = info.reason
            end
        end
        assert.are.equal("too many errors", disabledWith)
    end)

    it("keeps other plugins running when one errors", function()
        local session = boot()
        local bad = plugin(session, "Bad")
        local good = plugin(session, "Good")
        local ran = false
        bad:RegisterEvent("BAG_UPDATE", function()
            error("bad")
        end)
        good:RegisterEvent("BAG_UPDATE", function()
            ran = true
        end)
        session:fire("BAG_UPDATE")
        assert.is_true(ran)
    end)
end)

describe("settings", function()
    it("fills defaults, keeps changes across a reload and strips defaults on logout", function()
        local session = boot()
        local handle =
            plugin(session, "Settings", { defaults = { size = 10, colors = { bg = "neutral-15", fg = "white" } } })
        handle.db.colors.fg = "amber-50"
        local saved = session:logout()
        assert.are.same({ colors = { fg = "amber-50" } }, saved.VaultUIDB.profiles.Default.plugins.Settings)

        local again = Harness.new({ saved = saved })
        again:boot({ "VaultComponentsLib", "VaultUI" })
        local h2 = plugin(again, "Settings", { defaults = { size = 10, colors = { bg = "neutral-15", fg = "white" } } })
        assert.are.same({ size = 10, colors = { bg = "neutral-15", fg = "amber-50" } }, h2.db)
    end)

    it("switches profiles, re-points handle.db and tells plugins", function()
        local session, _, ns = boot()
        local changed = 0
        local handle = plugin(session, "Profiled", {
            defaults = { size = 1 },
            OnProfileChanged = function()
                changed = changed + 1
            end,
        })
        handle.db.size = 5
        ns.DB.NewProfile("Raid")
        assert.has_error(function()
            ns.DB.NewProfile("Raid")
        end, "already exists")
        assert.is_true(ns.Kernel.SetProfile("Raid"))
        assert.are.equal(1, handle.db.size)
        assert.are.equal(1, changed)
        ns.Kernel.SetProfile("Default")
        assert.are.equal(5, handle.db.size)
        assert.are.same({ "Default", "Raid" }, ns.DB.Profiles())
    end)

    it("skips plugins the player turned off", function()
        local session =
            Harness.new({ saved = { VaultUIDB = { schema = 1, global = { disabledPlugins = { Off = true } } } } })
        session:boot({ "VaultComponentsLib", "VaultUI" })
        local inited = false
        local handle = plugin(session, "Off", {
            OnInit = function()
                inited = true
            end,
        })
        assert.is_false(inited)
        assert.are.equal("disabled", handle:GetState())
    end)

    it("starts fresh from a saved table of an unknown schema", function()
        local session = Harness.new({ saved = { VaultUIDB = { schema = 99, junk = true } } })
        session:boot({ "VaultComponentsLib", "VaultUI" })
        assert.are.equal(1, session.env.VaultUIDB.schema)
        assert.is_nil(session.env.VaultUIDB.junk)
        assert.are.equal("Default", session.env.VaultUIDB.chars["Tester - Test Realm"])
    end)
end)

describe("the Style module", function()
    it("makes VaultUI's style global while enabled and clears it when disabled", function()
        local session, _, ns = boot()
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        assert.are.equal("VaultUI", VCL.GetGlobalStyle())
        local button = VCL.Button(session.env.UIParent, { label = "x" })
        -- The default accent is azure (ADR-0062), at V2's dark primary step.
        local r, g, b = VCL.Palette.Get("azure-65")
        -- The face's tone stop is the primary role (the web look, ADR-0057: box.fill is now the
        -- frame in step 50, box.inner the face in step 25).
        assert.are.same({ r, g, b, 1 }, button.vcl.box.layers[2]._vertex)
        ns.Kernel.Disable("Style", "test")
        assert.is_nil(VCL.GetGlobalStyle())
    end)
end)
