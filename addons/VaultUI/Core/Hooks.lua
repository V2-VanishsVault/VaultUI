-- The only place VaultUI post-hooks Blizzard code (ADR-0012, ADR-0016 rule 1). Each global
-- function is hooked at most once, with hooksecurefunc, which runs our function after Blizzard's
-- and never replaces it. What it sees is republished as the event hook point
-- "vaultui.blizzard.<FunctionName>", so any number of modules and plugins can listen.
--
-- Global functions only. Post-hooks on a frame's methods need a reason and an in-game check
-- (ADR-0016) and are added here one by one, never on request from a plugin.
local _, ns = ...

local Hooks = {}

local hooked = {}

--- The hook point name for a Blizzard global function, hooking it on first use. Returns nil when
--- the global is not a function on this client.
function Hooks.Global(functionName)
    if type(functionName) ~= "string" or not string.match(functionName, "^[%a_][%w_]*$") then
        error("ListenBlizzard: give the name of a global function", 3)
    end
    local name = "vaultui.blizzard." .. functionName
    if hooked[functionName] then
        return name
    end
    if type(_G[functionName]) ~= "function" then
        return nil
    end
    local kernel = ns.Kernel.KernelOwner()
    ns.HookPoints.Define(kernel, name, "event")
    hooksecurefunc(functionName, function(...)
        ns.HookPoints.Fire(kernel, name, ...)
    end)
    hooked[functionName] = true
    return name
end

ns.Hooks = Hooks
