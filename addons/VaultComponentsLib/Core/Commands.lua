-- Named commands (ADR-0008): behaviour stored as data. A behaviour prop such as onClick takes
--   a function:        onClick = function(widget, details) ... end
--   a named command:   onClick = { command = "vaultui.openSettings", args = { page = "unitframes" } }
-- and nothing else. A command table holds no code, so it is safe to keep in profiles and import
-- strings. There is no way to run code from a string.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Commands = {}

local registry = {}
local watchers = {}
local warned = {}

-- "owner.name": a lower-case owner prefix, a dot, then the command's own name.
local ID_PATTERN = "^%l[%l%d_%-]*%.[%w_%.%-]+$"

--- True when `id` has the owner-prefixed form "owner.name".
function Commands.IsValidId(id)
    return type(id) == "string" and string.match(id, ID_PATTERN) ~= nil
end

local function warnOnce(key, message)
    if warned[key] then
        return
    end
    warned[key] = true
    ns.Report("VaultComponentsLib: " .. message)
end

--- Registers a command. `def.run(args, widget, details)` does the work; `def.label` and
--- `def.description` are shown in settings. The first registration of an id wins.
--- Returns true when registered.
function Commands.Register(id, def)
    if not Commands.IsValidId(id) then
        error('VCL.RegisterCommand: id must look like "owner.name", got ' .. tostring(id), 2)
    end
    if type(def) ~= "table" or type(def.run) ~= "function" then
        error("VCL.RegisterCommand: def.run must be a function", 2)
    end
    if registry[id] then
        warnOnce("dup:" .. id, 'command "' .. id .. '" is already registered; the first one stays')
        return false
    end
    registry[id] = { id = id, run = def.run, label = def.label, description = def.description }
    local waiting = watchers[id]
    if waiting then
        watchers[id] = nil
        for i = 1, #waiting do
            ns.Safe.Call(waiting[i], id)
        end
    end
    return true
end

--- True when a command with this id is registered.
function Commands.Has(id)
    return registry[id] ~= nil
end

--- Label and description of a registered command, or nil.
function Commands.Info(id)
    local entry = registry[id]
    if not entry then
        return nil
    end
    return { id = entry.id, label = entry.label, description = entry.description }
end

--- Runs a registered command. Returns true when it ran without error.
function Commands.Run(id, args, widget, details)
    local entry = registry[id]
    if not entry then
        warnOnce("unknown:" .. tostring(id), 'unknown command "' .. tostring(id) .. '"')
        return false
    end
    return (ns.Safe.Call(entry.run, args, widget, details))
end

-- Commands may register after a widget that uses them (another AddOn loads later), so the
-- "unknown command" warning waits until login, or one frame when the widget is created later.
local loggedIn = false

local function warnUnresolved()
    for id in pairs(watchers) do
        warnOnce("unknown:" .. id, 'unknown command "' .. id .. '"; the control stays disabled until it is registered')
    end
end

--- Calls fn(id) once when `id` is registered (at once if it already is).
function Commands.Watch(id, fn)
    if registry[id] then
        ns.Safe.Call(fn, id)
        return
    end
    watchers[id] = watchers[id] or {}
    table.insert(watchers[id], fn)
    if loggedIn then
        C_Timer.After(0, warnUnresolved)
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_LOGIN")
    loggedIn = true
    warnUnresolved()
end)

--- Checks a behaviour prop. Returns "function", "command" or nil, plus a reason when nil.
--- nil props are fine: the widget simply has no behaviour for that trigger.
function Commands.Kind(prop)
    if prop == nil then
        return nil
    end
    if type(prop) == "function" then
        return "function"
    end
    if type(prop) == "table" and Commands.IsValidId(prop.command) then
        if prop.args ~= nil and type(prop.args) ~= "table" then
            return nil, "args must be a table"
        end
        return "command"
    end
    if type(prop) == "string" then
        return nil, "a behaviour prop cannot be a string; use a function or { command = ... }"
    end
    return nil, 'expected a function or { command = "owner.name", args = { ... } }'
end

--- Runs a behaviour prop for a widget's trigger. Returns true when something ran.
function Commands.Invoke(prop, widget, details)
    local kind = Commands.Kind(prop)
    if kind == "function" then
        return (ns.Safe.Call(prop, widget, details))
    elseif kind == "command" then
        return Commands.Run(prop.command, prop.args, widget, details)
    end
    return false
end

VCL.RegisterCommand = Commands.Register
VCL.HasCommand = Commands.Has
VCL.RunCommand = Commands.Run
ns.Commands = Commands
