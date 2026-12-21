-- Loads our AddOns into a fresh, stubbed WoW global table the way the game does: each file of an
-- AddOn runs in its .toc order with (addonName, ns), SavedVariables appear before ADDON_LOADED,
-- then PLAYER_LOGIN. Every Harness.new() is a clean game session, so specs do not leak state.
local Stubs = dofile("tests/stubs/wow.lua")

local Harness = {}
Harness.secret = Stubs.secret
Harness.reveal = Stubs.reveal
Harness.isSecret = Stubs.isSecret

local Session = {}
Session.__index = Session

local function exists(path)
    local file = io.open(path, "r")
    if file then
        file:close()
        return true
    end
    return false
end

-- An AddOn's folder: addons/<name>, or tools/<name> for a dev-only AddOn such as VaultLab when
-- addons/<name>/<name>.toc does not exist.
local function folderOf(name)
    local addon = "addons/" .. name
    if exists(addon .. "/" .. name .. ".toc") then
        return addon
    end
    if exists("tools/" .. name .. "/" .. name .. ".toc") then
        return "tools/" .. name
    end
    return addon
end

local function readToc(name)
    local path = folderOf(name) .. "/" .. name .. ".toc"
    local file = assert(io.open(path, "r"), "harness: no .toc at " .. path)
    local meta, files = {}, {}
    for raw in file:lines() do
        local line = string.gsub(raw, "^%s*(.-)%s*$", "%1")
        local key, value = string.match(line, "^## ([^:]+):%s*(.*)$")
        if key then
            meta[key] = value
        elseif line ~= "" and string.sub(line, 1, 1) ~= "#" then
            files[#files + 1] = string.gsub(line, "\\", "/")
        end
    end
    file:close()
    return meta, files
end

-- The Lua files an XML file loads, in order: its <Script file="..."/> entries and, recursively, the
-- files its <Include file="..."/> entries load. Paths are relative to the XML file's folder, as in
-- the game. Only what the embedded libraries' XML uses is read; frames defined in XML are not.
local function xmlScripts(path, out)
    local file = assert(io.open(path, "r"), "harness: no XML at " .. path)
    local text = file:read("*a")
    file:close()
    local dir = string.match(path, "^(.*)/[^/]*$") or "."
    for tag, target in string.gmatch(text, '<(%a+)%s+file%s*=%s*"([^"]+)"') do
        local full = dir .. "/" .. string.gsub(target, "\\", "/")
        if tag == "Script" then
            out[#out + 1] = full
        elseif tag == "Include" then
            xmlScripts(full, out)
        end
    end
    return out
end

--- A new game session. `opts.saved` = { LightningBugDB = {...} } seeds SavedVariables.
--- `opts.secretTypes` makes type() on a test secret report the type inside it, as in game.
--- `opts.cvars` = { Name = "1" } seeds the console variables (world.cvars).
--- `opts.skipFiles` = { pattern, ... } leaves out the .toc files whose path matches a pattern, so a
--- spec can load an AddOn's core without its other files (VaultLab's core specs skip Probes/).
function Harness.new(opts)
    opts = opts or {}
    local world = {
        saved = opts.saved or {},
        secretTypes = opts.secretTypes,
        cvars = opts.cvars,
        skipFiles = opts.skipFiles,
    }
    local env = {}
    Stubs.install(env, world)
    return setmetatable({ env = env, world = world, ns = {} }, Session)
end

--- Loads one AddOn: its files in .toc order, then its SavedVariables, then ADDON_LOADED.
--- A file the .toc lists that does not exist is skipped, as the game does: its path goes in
--- world.missingFiles and one line is printed. world.noPlaySoundFile, set before the first load,
--- removes PlaySoundFile. Returns the AddOn's private namespace table (`ns` in its files).
function Session:load(name)
    local meta, files = readToc(name)
    local env, world = self.env, self.world
    if world.noPlaySoundFile then
        env.PlaySoundFile = nil
    end
    world.missingFiles = world.missingFiles or {}
    local function missing(path)
        table.insert(world.missingFiles, path)
        print("harness: " .. name .. ".toc lists missing file " .. path .. " (skipped, as the game does)")
    end
    world.metadata[name] = meta
    local ns = {}
    self.ns[name] = ns
    local saved = {}
    for sv in string.gmatch(meta.SavedVariables or "", "[^,%s]+") do
        saved[#saved + 1] = sv
    end
    local function loadSaved()
        for _, sv in ipairs(saved) do
            env[sv] = world.saved[sv]
        end
    end
    if meta.LoadSavedVariablesFirst == "1" then
        loadSaved()
    end
    local paths = {}
    for _, file in ipairs(files) do
        local path = folderOf(name) .. "/" .. file
        local skipped = false
        for _, pattern in ipairs(world.skipFiles or {}) do
            skipped = skipped or string.find(path, pattern) ~= nil
        end
        if skipped then
            world.skippedFiles = world.skippedFiles or {}
            table.insert(world.skippedFiles, path)
        elseif not exists(path) then
            missing(path)
        elseif string.match(path, "%.xml$") then
            xmlScripts(path, paths)
        else
            paths[#paths + 1] = path
        end
    end
    for _, path in ipairs(paths) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        chunk(name, ns)
    end
    if meta.LoadSavedVariablesFirst ~= "1" then
        loadSaved()
    end
    world.loaded[name] = true
    self:fire("ADDON_LOADED", name)
    return ns
end

--- Simulates a plugin AddOn loading without files: `meta` is its .toc metadata, `body(env)` runs
--- as its files would (debugstack reports its folder meanwhile), then ADDON_LOADED fires.
--- Returns whatever body returns.
function Session:plugin(name, meta, body)
    local world = self.world
    world.metadata[name] = meta or { ["X-VaultUI-Plugin"] = "1" }
    local previous = world.stack
    world.stack = '[string "@Interface/AddOns/VaultUI/Core/Public.lua"]:1: in function <Public.lua:1>\n'
        .. '[string "@Interface/AddOns/'
        .. name
        .. '/Init.lua"]:3: in main chunk\n'
    local results = { body(self.env) }
    world.stack = previous
    world.loaded[name] = true
    self:fire("ADDON_LOADED", name)
    return unpack(results)
end

--- Simulates an AddOn that loads before ours, takes the error handler slot and then leaves
--- seterrorhandler doing nothing, the way BugGrabber does (research 10, section 3). Written for
--- the specs; nothing is copied from BugGrabber. opts.global names a global table to create: a
--- proxy that records every key read from it, so a spec can prove nobody reads it.
--- Returns { handler = fn, received = { messages }, reads = { keys } }.
function Session:takeHandlerSlot(name, opts)
    opts = opts or {}
    local thief = { received = {}, reads = {} }
    function thief.handler(message)
        table.insert(thief.received, message)
    end
    self:plugin(name, { Title = name }, function(env)
        env.seterrorhandler(thief.handler)
        self.world.handlerLocked = true
        if opts.global then
            env[opts.global] = setmetatable({}, {
                __index = function(_, key)
                    table.insert(thief.reads, key)
                end,
                __newindex = function() end,
                __metatable = false,
            })
        end
    end)
    return thief
end

--- Loads AddOns in order, then fires the login events.
function Session:boot(names)
    for _, name in ipairs(names) do
        self:load(name)
    end
    self:fire("PLAYER_LOGIN")
    self:fire("PLAYER_ENTERING_WORLD", true, false)
    self:flush()
    return self
end

--- Fires a game event at every frame registered for it. While ADDON_RESTRICTION_STATE_CHANGED
--- is dispatched, world.restrictionDispatch is true and the restriction check reads false.
function Session:fire(event, ...)
    local world = self.world
    if event == "ADDON_RESTRICTION_STATE_CHANGED" and not world.restrictionDispatch then
        world.restrictionDispatch = true
        local ok, err = pcall(self.fire, self, event, ...)
        world.restrictionDispatch = false
        if not ok then
            error(err, 0)
        end
        return
    end
    local frames = world.events[event]
    if not frames then
        return
    end
    local list = {}
    for frame in pairs(frames) do
        list[#list + 1] = frame
    end
    for _, frame in ipairs(list) do
        if frames[frame] then
            Stubs.runScript(frame, "OnEvent", event, ...)
        end
    end
end

--- Runs a widget script (OnClick, OnEnter, ...) on a frame.
function Session:script(frame, name, ...)
    Stubs.runScript(frame, name, ...)
end

--- Runs queued C_Timer callbacks, including ones queued while running, up to `rounds` passes.
--- An error in a callback fails the spec, unless `world.timerErrors` is true: then it goes to the
--- current error handler, as the client does with an error in a timer.
function Session:flush(rounds)
    local env, world = self.env, self.world
    local function toHandler(message)
        env.geterrorhandler()(message)
    end
    for _ = 1, rounds or 10 do
        local timers = world.timers
        if #timers == 0 then
            return
        end
        world.timers = {}
        for _, fn in ipairs(timers) do
            if world.timerErrors then
                xpcall(fn, toHandler)
            else
                fn()
            end
        end
    end
end

--- Simulates /reload or logout: PLAYER_LOGOUT, then returns the SavedVariables the game would
--- write, deep-copied so the next session cannot share tables with this one.
function Session:logout()
    self:fire("PLAYER_LOGOUT")
    local out = {}
    for _, meta in pairs(self.world.metadata) do
        for sv in string.gmatch(meta.SavedVariables or "", "[^,%s]+") do
            out[sv] = self.env.CopyTable(self.env[sv])
        end
    end
    return out
end

--- Sets a console variable (a string, or nil for one the client does not know), then fires
--- CVAR_UPDATE(name, value) as the client does.
function Session:setCVar(name, value)
    self.world.cvars[name] = value
    self:fire("CVAR_UPDATE", name, value)
end

--- Enters or leaves combat in the game's order. PLAYER_REGEN_DISABLED fires before lockdown
--- starts, so InCombatLockdown() is still false inside it. PLAYER_REGEN_ENABLED fires after
--- lockdown ends, so it is false there too.
function Session:setCombat(on)
    if on then
        self:fire("PLAYER_REGEN_DISABLED")
        self.world.combat = true
    else
        self.world.combat = false
        self:fire("PLAYER_REGEN_ENABLED")
    end
end

--- Turns an addon restriction on or off as the client does: on fires
--- ADDON_RESTRICTION_STATE_CHANGED with Activating, then marks it active; off marks it inactive,
--- then fires the event with Inactive.
function Session:setRestriction(kind, on)
    local world, states = self.world, self.env.Enum.AddOnRestrictionState
    if on then
        self:fire("ADDON_RESTRICTION_STATE_CHANGED", kind, states.Activating)
        world.restrictions[kind] = true
    else
        world.restrictions[kind] = false
        self:fire("ADDON_RESTRICTION_STATE_CHANGED", kind, states.Inactive)
    end
end

--- Presses a key on a frame: runs OnKeyDown(frame, key) when the frame is visible with the
--- keyboard on. Returns whether the key propagated to the game: true when the keyboard is off,
--- or when propagation is on after the script.
function Session:key(frame, key)
    if not frame:IsVisible() or frame._keyboard ~= true then
        return true
    end
    Stubs.runScript(frame, "OnKeyDown", key)
    return frame._propagate == true
end

--- Drags a Slider to `value` as the player would: snapped to the step when SetObeyStepOnDrag is
--- on, clamped, then OnValueChanged with userInput true when the value changed. A disabled
--- Slider does not move.
function Session:drag(slider, value)
    if slider._enabled == false then
        return
    end
    local step = slider._step or 0
    if slider._obeyStep and step > 0 then
        local low = slider._min or 0
        value = low + math.floor((value - low) / step + 0.5) * step
    end
    slider._dragging = true
    local ok, err = pcall(slider.SetValue, slider, value, true)
    slider._dragging = false
    if not ok then
        error(err, 0)
    end
end

--- Types into an EditBox as the player would: sets the text, then OnTextChanged(self, true).
--- A disabled EditBox takes no text.
function Session:type(editBox, text)
    if editBox._enabled == false then
        return
    end
    editBox._text = text
    Stubs.runScript(editBox, "OnTextChanged", true)
end

--- Errors the error handler received.
function Session:errors()
    return self.world.errors
end

--- Chat lines printed to DEFAULT_CHAT_FRAME.
function Session:chat()
    return self.world.chat
end

return Harness
