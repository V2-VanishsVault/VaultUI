-- The plugin kernel (ADR-0012): the registry of plugins and first-party modules, their capability
-- handles, and their lifecycle.
--
-- A plugin is a separate AddOn whose .toc declares `## X-VaultUI-Plugin: 1` and
-- `## Dependencies: VaultUI`. While its files load it calls
--     local vault = VaultUI.Register(addonName, { needs = { 0, 1 }, defaults = {...}, OnEnable = fn })
-- and gets a handle. Everything it registers goes through that handle, so turning the plugin off
-- removes all of it. First-party modules call Kernel.RegisterInternal and get the same handle.
--
-- Lifecycle, each phase once, each callback run under the owner's guard:
--   OnInit(handle)            after the owner's SavedVariables load (handle.db is ready)
--   OnEnable(handle)          at PLAYER_LOGIN, or at once for a plugin loaded later
--   OnDisable(handle, reason) when turned off; its registrations are already removed
--   OnProfileChanged(handle)  after handle.db points at the new profile
local addonName, ns = ...

local Kernel = {}

local records = {} -- name -> record
local order = {} -- names in registration order
local recordOf = setmetatable({}, { __mode = "k" }) -- handle -> record
local seenLoaded = {} -- AddOns whose ADDON_LOADED has fired
local ownLoaded = false
local loggedIn = false
-- Plugin ids in use. "vaultui" is VaultUI's own: it prefixes its commands, AfterCombat keys and
-- hook points, so no plugin may map to it, and no two plugins may share an id.
local takenIds = { vaultui = true }

local Handle = {}
Handle.__index = Handle

local function idFor(name, internal)
    if internal then
        return "vaultui"
    end
    local id = string.gsub(string.lower(name), "[^%l%d_%-]", "")
    if id == "" or not string.match(id, "^%l") then
        id = "p" .. id
    end
    return id
end

local function callPhase(record, phase, ...)
    local fn = record.spec[phase]
    if type(fn) == "function" then
        record.guard:Call(fn, record.handle, ...)
    end
end

local function enable(record)
    if record.state ~= "initialized" then
        return
    end
    record.state = "enabled"
    callPhase(record, "OnEnable")
end

local function init(record)
    if record.state ~= "registered" then
        return
    end
    if ns.DB.Global().disabledPlugins[record.name] then
        record.state = "disabled"
        record.reason = "turned off in settings"
        return
    end
    record.handle.db = ns.DB.Slice(record.name, record.spec.defaults)
    record.state = "initialized"
    callPhase(record, "OnInit")
    if loggedIn then
        enable(record)
    end
end

local function create(name, spec, internal)
    if records[name] then
        error('VaultUI: "' .. name .. '" is already registered', 3)
    end
    local id = idFor(name, internal)
    if not internal then
        if takenIds[id] then
            error(
                'VaultUI.Register: "'
                    .. name
                    .. '" maps to plugin id "'
                    .. id
                    .. '", which is reserved or already taken; rename the AddOn folder',
                3
            )
        end
        takenIds[id] = true
    end
    local record = {
        name = name,
        id = id,
        internal = internal,
        spec = spec,
        state = "registered",
    }
    record.guard = ns.Errors.NewGuard(name, function()
        Kernel.Disable(name, "too many errors")
    end)
    local handle = setmetatable({ name = name, id = record.id }, Handle)
    record.handle = handle
    recordOf[handle] = record
    records[name] = record
    order[#order + 1] = name
    if (internal and ownLoaded) or (not internal and seenLoaded[name]) then
        init(record)
    end
    return handle
end

local function checkNeeds(needs)
    if needs == nil then
        return true
    end
    if type(needs) ~= "table" or type(needs[1]) ~= "number" then
        return false, "needs must look like { major, minor }"
    end
    local major, minor = needs[1], needs[2] or 0
    if major ~= ns.API_MAJOR or minor > ns.API_MINOR then
        return false,
            string.format("needs plugin API %d.%d; this VaultUI has %d.%d", major, minor, ns.API_MAJOR, ns.API_MINOR)
    end
    return true
end

-- The AddOn folder of the code that called VaultUI.Register: the first stack frame outside
-- VaultUI's own folder. Counting levels would break on Lua's tail calls, so scan instead.
local function callerAddOn()
    local stack = debugstack(2, 12, 0)
    if type(stack) ~= "string" then
        return nil
    end
    for folder in string.gmatch(stack, "AddOns[/\\]([^/\\]+)[/\\]") do
        if folder ~= addonName then
            return folder
        end
    end
    return nil
end

--- VaultUI.Register: for plugins. Accepted once per name, only while that AddOn is loading, only
--- from that AddOn's own files, and only when its .toc declares `## X-VaultUI-Plugin: 1`.
function Kernel.Register(name, spec)
    if type(name) ~= "string" or name == "" then
        error("VaultUI.Register: pass your AddOn's folder name (the first value of `...`)", 2)
    end
    spec = spec or {}
    if type(spec) ~= "table" then
        error("VaultUI.Register: spec must be a table", 2)
    end
    if name == addonName then
        error("VaultUI.Register: VaultUI's own modules use Kernel.RegisterInternal", 2)
    end
    if seenLoaded[name] then
        error("VaultUI.Register: " .. name .. " must register while its files load, before its ADDON_LOADED", 2)
    end
    local ok, flag = pcall(C_AddOns.GetAddOnMetadata, name, "X-VaultUI-Plugin")
    if not ok or flag ~= "1" then
        error("VaultUI.Register: the .toc of " .. name .. " must declare ## X-VaultUI-Plugin: 1", 2)
    end
    local caller = callerAddOn()
    if caller and caller ~= name then
        error("VaultUI.Register: " .. caller .. " cannot register as " .. name, 2)
    end
    local fits, why = checkNeeds(spec.needs)
    if not fits then
        error("VaultUI.Register: " .. name .. " " .. why, 2)
    end
    return create(name, spec, false)
end

--- For VaultUI's own modules: the same handle a plugin gets.
function Kernel.RegisterInternal(name, spec)
    return create(name, spec or {}, true)
end

--- Turns a plugin or module off until reload (or until turned on in settings and reloaded).
--- Everything it registered is removed first, then its OnDisable runs.
function Kernel.Disable(name, reason)
    local record = records[name]
    if not record or record.state == "disabled" then
        return false
    end
    local wasRunning = record.state == "enabled" or record.state == "initialized"
    record.state = "disabled"
    record.reason = reason
    ns.Events.UnregisterOwner(record)
    ns.HookPoints.RemoveOwner(record)
    if wasRunning then
        local fn = record.spec.OnDisable
        if type(fn) == "function" then
            -- Run even when the guard has tripped, so the plugin can clean up once.
            xpcall(fn, ns.Errors.Report, record.handle, reason)
        end
    end
    return true
end

--- Switches the active profile and tells every running plugin.
function Kernel.SetProfile(profileName)
    if not ns.DB.SetProfile(profileName) then
        return false
    end
    for _, name in ipairs(order) do
        local record = records[name]
        if record.state == "initialized" or record.state == "enabled" then
            record.handle.db = ns.DB.Slice(name, record.spec.defaults)
            callPhase(record, "OnProfileChanged")
        end
    end
    return true
end

--- Name, state and kind of every plugin and module, in registration order. Copies only.
function Kernel.List()
    local out = {}
    for i, name in ipairs(order) do
        local record = records[name]
        out[i] = { name = name, state = record.state, internal = record.internal, reason = record.reason }
    end
    return out
end

function Kernel.State(name)
    local record = records[name]
    return record and record.state or nil
end

-- ---------------------------------------------------------------------------------------------
-- Handle methods: the whole capability surface a plugin gets.
-- ---------------------------------------------------------------------------------------------

local function own(handle)
    local record = recordOf[handle]
    if not record then
        error("VaultUI: call this on the handle VaultUI.Register returned (handle:Method(), with a colon)", 3)
    end
    return record
end

--- Calls fn(event, ...) for a game event. opts.coalesce = true runs fn(event) at most once per frame.
function Handle:RegisterEvent(event, fn, opts)
    ns.Events.Register(own(self), event, fn, opts)
end

function Handle:UnregisterEvent(event)
    ns.Events.Unregister(own(self), event)
end

--- Declares a hook point this plugin owns: kind "event", "filter" or "slot".
function Handle:DefineHook(name, kind)
    ns.HookPoints.Define(own(self), name, kind)
end

--- Listens to an event hook point.
function Handle:Listen(name, fn)
    ns.HookPoints.Add(own(self), name, "event", fn)
end

--- Adds a filter: fn(value, ...) returns the new value (nil keeps it). Lower priority runs first.
function Handle:Filter(name, fn, priority)
    ns.HookPoints.Add(own(self), name, "filter", fn, priority)
end

--- Adds a builder to a slot: fn(container, ...) adds UI to the owner's container.
function Handle:AddToSlot(name, fn, priority)
    ns.HookPoints.Add(own(self), name, "slot", fn, priority)
end

--- Owner only: tells the listeners of an event hook point.
function Handle:Fire(name, ...)
    ns.HookPoints.Fire(own(self), name, ...)
end

--- Owner only: passes a value through a filter hook point.
function Handle:ApplyFilters(name, value, ...)
    return ns.HookPoints.Apply(own(self), name, value, ...)
end

--- Owner only: calls every builder of a slot with (container, ...).
function Handle:BuildSlot(name, container, ...)
    ns.HookPoints.Build(own(self), name, container, ...)
end

--- Listens after a Blizzard global function runs: fn(...) gets that call's arguments. Returns
--- false when the function does not exist on this client.
function Handle:ListenBlizzard(functionName, fn)
    local record = own(self)
    local hookName = ns.Hooks.Global(functionName)
    if not hookName then
        return false
    end
    ns.HookPoints.Add(record, hookName, "event", fn)
    return true
end

--- Registers the named command "<id>.<name>" (ADR-0008). It does nothing while the plugin is off.
function Handle:RegisterCommand(name, def)
    local record = own(self)
    if type(def) ~= "table" or type(def.run) ~= "function" then
        error("RegisterCommand: def.run must be a function", 2)
    end
    local run = def.run
    return ns.VCL.RegisterCommand(record.id .. "." .. name, {
        label = def.label,
        description = def.description,
        run = function(...)
            if record.state ~= "enabled" then
                return
            end
            local _, a, b, c = record.guard:Call(run, ...)
            return a, b, c
        end,
    })
end

--- Runs fn now when out of combat, otherwise when combat ends (VaultComponentsLib's queue). A
--- later call with the same key replaces the queued one; keys are per plugin.
function Handle:AfterCombat(fn, key)
    local record = own(self)
    if key ~= nil then
        key = record.id .. ":" .. tostring(key)
    end
    return ns.VCL.AfterCombat(function()
        if record.state ~= "disabled" then
            record.guard:Call(fn)
        end
    end, key)
end

--- "registered", "initialized", "enabled" or "disabled".
function Handle:GetState()
    return own(self).state
end

--- Turns this plugin off until reload.
function Handle:Disable(reason)
    return Kernel.Disable(own(self).name, reason or "turned itself off")
end

-- ---------------------------------------------------------------------------------------------
-- Wiring: the kernel listens to the game through the same event frame as everyone else.
-- ---------------------------------------------------------------------------------------------

local kernelOwner = { name = "VaultUI kernel", id = "vaultui", guard = ns.Errors.NewGuard("VaultUI kernel") }

--- The kernel's own owner record, for hook points the kernel declares (Core/Hooks.lua).
function Kernel.KernelOwner()
    return kernelOwner
end

ns.Events.Register(kernelOwner, "ADDON_LOADED", function(_, loaded)
    if loaded == addonName then
        ns.DB.Load()
        ownLoaded = true
        for _, name in ipairs(order) do
            if records[name].internal then
                init(records[name])
            end
        end
    else
        local record = records[loaded]
        if record and not record.internal then
            init(record)
        end
    end
    seenLoaded[loaded] = true
end)

ns.Events.Register(kernelOwner, "PLAYER_LOGIN", function()
    loggedIn = true
    for _, name in ipairs(order) do
        enable(records[name])
    end
end)

ns.Events.Register(kernelOwner, "PLAYER_LOGOUT", function()
    ns.DB.Strip()
end)

ns.Kernel = Kernel
