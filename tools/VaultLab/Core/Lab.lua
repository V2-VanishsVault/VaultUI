-- VaultLab's probe runner (dev-only, never released: ADR-0011, ADR-0017). Probes register here with
-- Lab.Register; Lab.Run gives each run a ctx (see the comment above newContext) and records the
-- result in VaultLabDB.results[id]. Results never hold character, realm or account names.
--
-- Everything a probe makes through ctx (frames, textures, masks, font strings, timers, events) is
-- tracked and undone before the next run, on /vlab reset and on /reload. Objects are pooled: the
-- game cannot delete a frame or texture, so a released object is reset and kept for the next run.
-- A texture's reset covers file, color, tex coords, vertex offsets, slicing, rotation, blend mode,
-- desaturation, tiling, pixel-grid snapping, alpha and masks; SetGradient is only undone by the
-- SetVertexColor reset. A frame made from a template gets back the scripts the template gave it.
-- A frame made from a Secure template is never reused: its scripts cannot be put back safely, so
-- it is hidden and left alone until /reload.
-- Protected frames are never released in combat: they wait for PLAYER_REGEN_ENABLED.
local addonName, ns = ...

local Lab = {}
ns.Lab = Lab

Lab.ADDON = addonName
Lab.GROUPS = { "Shapes", "HUD" }
Lab.STAGE_WIDTH, Lab.STAGE_HEIGHT = 560, 380
Lab.LOG_MAX = 40
Lab.NOTE_MAX = 200

-- Statuses a probe may give with ctx:Result.
Lab.RESULTS = { pass = true, fail = true, info = true, blocked = true, missing = true }
-- Every status a record can hold, with the letter the window and /vlab list show.
Lab.LETTERS = {
    pass = "P",
    fail = "F",
    info = "I",
    blocked = "B",
    missing = "M",
    error = "E",
    ask = "?",
    waiting = "W",
    running = "R",
}

local GROUP_OK = { Shapes = true, HUD = true }
local TARGET_OK = { hostile = true, any = true }

local probes, order = {}, {}
local current -- the run in progress or last finished: { id, spec, record, ctx, token, ... }
local token = 0
local pools = {} -- key -> list of free objects
local poolKey = setmetatable({}, { __mode = "k" }) -- object -> its pool key
local deferred = {} -- protected frames waiting for the end of combat before release
local madeScripts = setmetatable({}, { __mode = "k" }) -- templated frame -> its scripts as made
local madeSnap = setmetatable({}, { __mode = "k" }) -- texture -> { snap, bias } as made
local holder, fallbackStage, events
Lab.taint = {} -- blocked or forbidden actions seen with no probe to blame, newest last

-- ---------------------------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------------------------

local function isSecret(value)
    return issecretvalue ~= nil and issecretvalue(value) == true
end

--- A string that is safe to show: nil for a secret, tostring otherwise.
local function plain(value)
    if isSecret(value) then
        return nil
    end
    if value == nil then
        return nil
    end
    return tostring(value)
end

function Lab.Say(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff8fd3ffVaultLab|r " .. text)
end

local function db()
    VaultLabDB = type(VaultLabDB) == "table" and VaultLabDB or {}
    VaultLabDB.results = type(VaultLabDB.results) == "table" and VaultLabDB.results or {}
    return VaultLabDB
end
Lab.DB = db

local function notify()
    local Window = ns.Window
    if Window and Window.Refresh then
        Window.Refresh()
    end
end

local function callMethod(object, method, ...)
    return object[method](object, ...)
end

--- Calls object:method(...) and ignores a failure (a method the client may not have).
local function try(object, method, ...)
    return pcall(callMethod, object, method, ...)
end

local function buildString()
    local version, number = GetBuildInfo()
    if number then
        return tostring(version) .. "." .. tostring(number)
    end
    return tostring(version)
end

local function uiScale()
    local ok, scale = pcall(callMethod, UIParent, "GetEffectiveScale")
    if ok and type(scale) == "number" and not isSecret(scale) then
        return math.floor(scale * 1000 + 0.5) / 1000
    end
    return nil
end

local function inCombat()
    return InCombatLockdown() == true
end

local function isProtected(object)
    local ok, protected = pcall(callMethod, object, "IsProtected")
    if not ok or isSecret(protected) then
        return true -- unknown: treat it as protected, the safe side
    end
    return protected == true
end

-- ---------------------------------------------------------------------------------------------
-- Registry
-- ---------------------------------------------------------------------------------------------

local function need(spec, field, kind)
    if type(spec[field]) ~= kind then
        error(string.format("Lab.Register: %s needs %s as a %s", tostring(spec.id), field, kind), 3)
    end
end

--- Registers a probe. spec = { id, group = "Shapes"|"HUD", title, question, gates, steps = { ... },
--- expected, needs = { combat, target = "hostile"|"any", outOfCombat }, run = function(ctx) }.
--- gates is the decision the probe settles (a string, optional). Errors on a bad spec or a
--- duplicate id.
function Lab.Register(spec)
    if type(spec) ~= "table" then
        error("Lab.Register: needs a table", 2)
    end
    if type(spec.id) ~= "string" or not string.match(spec.id, "^%w+$") then
        error("Lab.Register: id must be letters and digits, such as SH1", 2)
    end
    if probes[spec.id] then
        error("Lab.Register: a probe called " .. spec.id .. " is already registered", 2)
    end
    if not GROUP_OK[spec.group] then
        error("Lab.Register: " .. spec.id .. " needs group Shapes or HUD", 2)
    end
    need(spec, "title", "string")
    need(spec, "question", "string")
    need(spec, "expected", "string")
    need(spec, "steps", "table")
    need(spec, "run", "function")
    if spec.gates ~= nil and type(spec.gates) ~= "string" then
        error("Lab.Register: " .. spec.id .. " gates must be a string", 2)
    end
    if #spec.steps == 0 then
        error("Lab.Register: " .. spec.id .. " needs at least one step", 2)
    end
    for i, step in ipairs(spec.steps) do
        if type(step) ~= "string" then
            error(string.format("Lab.Register: %s step %d must be a string", spec.id, i), 2)
        end
    end
    local needs = spec.needs
    if needs ~= nil then
        if type(needs) ~= "table" then
            error("Lab.Register: " .. spec.id .. " needs must be a table", 2)
        end
        if needs.target ~= nil and not TARGET_OK[needs.target] then
            error("Lab.Register: " .. spec.id .. " needs.target must be hostile or any", 2)
        end
        if needs.combat and needs.outOfCombat then
            error("Lab.Register: " .. spec.id .. " cannot need combat and no combat", 2)
        end
    end
    probes[spec.id] = spec
    order[#order + 1] = spec.id
    return spec
end

function Lab.Get(id)
    if type(id) ~= "string" then
        return nil
    end
    return probes[id] or probes[string.upper(id)]
end

--- The registered probes in registration order; with a group, only that group's.
function Lab.List(group)
    local out = {}
    for _, id in ipairs(order) do
        local spec = probes[id]
        if group == nil or spec.group == group then
            out[#out + 1] = spec
        end
    end
    return out
end

--- The stored result of a probe, or nil.
function Lab.Result(id)
    return db().results[id]
end

function Lab.Letter(id)
    local record = db().results[id]
    return record and Lab.LETTERS[record.status] or "-"
end

--- The id of the run in progress or last finished (its objects are still on the stage).
function Lab.Current()
    return current and current.id or nil
end

-- ---------------------------------------------------------------------------------------------
-- Pools
-- ---------------------------------------------------------------------------------------------

local function holderFrame()
    if not holder then
        holder = CreateFrame("Frame", nil, UIParent)
        holder:Hide()
    end
    return holder
end

function Lab.Stage()
    local Window = ns.Window
    if Window and Window.Stage then
        return Window.Stage()
    end
    if not fallbackStage then
        fallbackStage = CreateFrame("Frame", nil, UIParent)
        fallbackStage:SetSize(Lab.STAGE_WIDTH, Lab.STAGE_HEIGHT)
        fallbackStage:SetPoint("CENTER")
    end
    return fallbackStage
end

local function take(key)
    local list = pools[key]
    if not list then
        return nil
    end
    for i = #list, 1, -1 do
        local object = list[i]
        -- A protected frame cannot be re-parented in combat: leave it for later.
        if not (string.sub(key, 1, 1) == "F" and inCombat() and isProtected(object)) then
            table.remove(list, i)
            return object
        end
    end
    return nil
end

local function give(key, object)
    pools[key] = pools[key] or {}
    table.insert(pools[key], object)
end

local FRAME_SCRIPTS = {
    "OnUpdate",
    "OnShow",
    "OnHide",
    "OnEnter",
    "OnLeave",
    "OnMouseDown",
    "OnMouseUp",
    "OnMouseWheel",
    "OnClick",
    "OnEvent",
    "OnSizeChanged",
    "OnValueChanged",
    "OnDragStart",
    "OnDragStop",
}

local function resetTexture(texture)
    local masks = {}
    local okCount, count = pcall(callMethod, texture, "GetNumMaskTextures")
    if okCount and type(count) == "number" and not isSecret(count) then
        for i = 1, count do
            local ok, mask = pcall(callMethod, texture, "GetMaskTexture", i)
            if ok and mask then
                masks[#masks + 1] = mask
            end
        end
    end
    for _, mask in ipairs(masks) do
        try(texture, "RemoveMaskTexture", mask)
    end
    try(texture, "SetTexture", nil)
    try(texture, "ClearTextureSlice")
    try(texture, "SetTexCoord", 0, 1, 0, 1)
    for i = 1, 4 do
        try(texture, "SetVertexOffset", i, 0, 0)
    end
    try(texture, "SetVertexColor", 1, 1, 1, 1)
    try(texture, "SetRotation", 0)
    try(texture, "SetBlendMode", "BLEND")
    try(texture, "SetDesaturated", false)
    try(texture, "SetHorizTile", false)
    try(texture, "SetVertTile", false)
    local snap = madeSnap[texture]
    if snap then
        if snap.snap ~= nil then
            try(texture, "SetSnapToPixelGrid", snap.snap)
        end
        if snap.bias ~= nil then
            try(texture, "SetTexelSnappingBias", snap.bias)
        end
    end
end

--- Remembers a new texture's pixel-grid snapping, so its reset can put it back.
local function rememberSnap(texture)
    local okSnap, snap = pcall(callMethod, texture, "IsSnappingToPixelGrid")
    local okBias, bias = pcall(callMethod, texture, "GetTexelSnappingBias")
    madeSnap[texture] = {
        snap = (okSnap and type(snap) == "boolean" and not isSecret(snap)) and snap or nil,
        bias = (okBias and type(bias) == "number" and not isSecret(bias)) and bias or nil,
    }
end

--- Remembers the scripts a template gave a new frame, so its reset can put them back.
local function rememberScripts(frame)
    local made = {}
    for _, script in ipairs(FRAME_SCRIPTS) do
        local okHas, has = pcall(callMethod, frame, "HasScript", script)
        if okHas and has then
            local ok, fn = pcall(callMethod, frame, "GetScript", script)
            if ok and type(fn) == "function" then
                made[script] = fn
            end
        end
    end
    madeScripts[frame] = made
end

local function templateOf(key)
    return string.match(key, "^F|[^|]*|(.*)$") or ""
end

--- Hides and resets one tracked object, then returns it to its pool. False when it must wait for
--- the end of combat (a protected frame).
local function release(object)
    local key = poolKey[object]
    if not key then
        return true
    end
    local kind = string.sub(key, 1, 1)
    if kind == "F" and inCombat() and isProtected(object) then
        return false
    end
    try(object, "Hide")
    try(object, "ClearAllPoints")
    try(object, "SetAlpha", 1)
    if kind == "F" and string.find(templateOf(key), "Secure", 1, true) then
        -- Never reused: setting the template's scripts back from AddOn code would taint them.
        try(object, "UnregisterAllEvents")
        poolKey[object] = nil
        return true
    end
    if kind == "F" then
        local made = madeScripts[object] or {}
        for _, script in ipairs(FRAME_SCRIPTS) do
            local ok, has = pcall(callMethod, object, "HasScript", script)
            if ok and has then
                local okGet, now = pcall(callMethod, object, "GetScript", script)
                if not okGet or now ~= made[script] then
                    try(object, "SetScript", script, made[script])
                end
            end
        end
        try(object, "UnregisterAllEvents")
        try(object, "SetScale", 1)
    elseif kind == "T" or kind == "M" then
        resetTexture(object)
    elseif kind == "S" then
        try(object, "SetText", "")
    end
    try(object, "SetParent", holderFrame())
    give(key, object)
    return true
end

local function releaseDeferred()
    local waiting = deferred
    deferred = {}
    for _, object in ipairs(waiting) do
        if not release(object) then
            deferred[#deferred + 1] = object
        end
    end
end

-- ---------------------------------------------------------------------------------------------
-- Runs
-- ---------------------------------------------------------------------------------------------

local function addLog(run, line)
    local log = run.record.log
    log[#log + 1] = line
    while #log > Lab.LOG_MAX do
        table.remove(log, 1)
    end
end

local function setError(run, message)
    local text = plain(message) or "an error with a secret message"
    run.record.status = "error"
    run.record.detail = text
    run.resulted = true
    addLog(run, "Error: " .. text)
end

local function newRecord()
    return {
        status = "running",
        detail = nil,
        verdict = nil,
        note = nil,
        ask = nil,
        blocked = 0,
        checks = { passed = 0, failed = 0 },
        log = {},
        build = buildString(),
        uiScale = uiScale(),
        at = time(),
    }
end

local function active(run)
    return current == run and run.token == token and not run.stopped
end

--- Settles the status when the probe gave none: waiting while timers are pending, else ask,
--- fail, pass or info from what it did.
local function settle(run)
    local record = run.record
    if run.resulted then
        return
    end
    if run.waitDetail and record.detail == run.waitDetail then
        record.detail = nil
    end
    if run.pending > 0 then
        record.status = "waiting"
        if not record.detail then
            run.waitDetail = "Waiting for the probe's timers to finish."
            record.detail = run.waitDetail
        end
        return
    end
    if record.ask then
        record.status = "ask"
        record.detail = record.detail or "Needs your eyes: press Pass or Fail."
    elseif record.checks.failed > 0 then
        record.status = "fail"
    elseif record.checks.passed > 0 then
        record.status = "pass"
    else
        record.status = "info"
    end
end

--- Runs fn(...) for a run; an error makes the run's status "error". Returns ok, result.
local function guarded(run, label, fn, ...)
    local args, n = { ... }, select("#", ...)
    local message
    local ok, result = xpcall(function()
        return fn(unpack(args, 1, n))
    end, function(err)
        message = err
        return err
    end)
    if not ok then
        setError(run, (label and (label .. ": ") or "") .. (plain(message) or "an error with a secret message"))
    end
    return ok, result
end

local function eventFrame()
    local frame = take("E")
    if not frame then
        frame = CreateFrame("Frame")
    end
    poolKey[frame] = "E"
    return frame
end

local function releaseEventFrame(frame)
    frame:UnregisterAllEvents()
    frame:SetScript("OnEvent", nil)
    give("E", frame)
end

--- Undoes the current run: its cleanups (newest first), its events, its objects. Its record
--- stays. Safe to call with no run.
function Lab.Stop()
    local run = current
    if not run then
        return
    end
    run.stopped = true
    for i = #run.cleanups, 1, -1 do
        local ok, err = pcall(run.cleanups[i])
        if not ok then
            addLog(run, "Cleanup failed: " .. (plain(err) or "a secret message"))
        end
    end
    run.cleanups = {}
    for _, frame in ipairs(run.eventFrames) do
        releaseEventFrame(frame)
    end
    run.eventFrames = {}
    -- Textures first, so their masks are removed before the masks go back to the pool.
    local frames = {}
    for _, object in ipairs(run.objects) do
        local key = poolKey[object]
        if key and string.sub(key, 1, 1) == "F" then
            frames[#frames + 1] = object
        else
            release(object)
        end
    end
    for i = #frames, 1, -1 do
        if not release(frames[i]) then
            deferred[#deferred + 1] = frames[i]
        end
    end
    run.objects = {}
    local record = run.record
    if record.status == "running" or record.status == "waiting" then
        -- Settle from what the probe did, ignoring timers that will now never fire.
        run.pending = 0
        if record.ask or record.checks.passed > 0 or record.checks.failed > 0 then
            settle(run)
        else
            if run.waitDetail and record.detail == run.waitDetail then
                record.detail = nil
            end
            record.status = "info"
            record.detail = record.detail or "Stopped before it finished."
        end
    end
    current = nil
    token = token + 1
end

-- ---------------------------------------------------------------------------------------------
-- The probe context
-- ---------------------------------------------------------------------------------------------
-- ctx.id, ctx.spec, ctx.stage (560 x 380, cleared between runs), ctx.token.
-- ctx:Frame(parent?, template?, kind?)    a pooled frame ("Frame" unless kind is given), shown,
--                                         no points, parent defaults to the stage
-- ctx:Texture(parent?, layer?, subLevel?) a pooled texture ("ARTWORK" unless given)
-- ctx:Mask(parent?, layer?)               a pooled MaskTexture
-- ctx:Text(parent?, size?, layer?)        a pooled FontString with the standard font
-- ctx:Log(fmt, ...)                       string.format line; a secret argument is not logged
-- ctx:Try(label, fn, ...)                 pcall; a failure logs "label: error"; returns ok, result
-- ctx:Measure(label, fn)                  milliseconds by debugprofilestop; returns ms, ok
-- ctx:Check(label, ok, detail)            logs PASS or FAIL and counts it
-- ctx:Ask(question)                       needs your eyes: the window shows Pass and Fail
-- ctx:Result(status, detail)              pass, fail, info, blocked or missing
-- ctx:Cleanup(fn)                         runs on the next Run and on /vlab reset
-- ctx:After(seconds, fn)                  C_Timer.After, dropped when another probe runs; returns
--                                         a handle whose :Cancel() drops it early (nil when inactive)
-- ctx:Blocked()                           blocked or forbidden actions logged against this run
-- ctx:On(event, fn, unit?)                fn(event, ...) for this run only
-- ctx:Api(path)                           a global or dotted path ("C_UnitAuras.GetAuraDataByIndex");
--                                         logs "missing: path" and returns nil when absent
-- ctx:File(path)                          C_UIFileAsset.IsKnownFile, or nil when it cannot tell
-- ctx:Active()                            true while this run is the current one

local Context = {}
Context.__index = Context

local function track(run, object, key)
    poolKey[object] = key
    run.objects[#run.objects + 1] = object
    return object
end

function Context:Active()
    return active(self._run)
end

function Context:Frame(parent, template, kind)
    local run = self._run
    kind = kind or "Frame"
    parent = parent or self.stage
    local key = "F|" .. kind .. "|" .. tostring(template or "")
    local frame = take(key)
    if frame then
        frame:SetParent(parent)
    else
        frame = CreateFrame(kind, nil, parent, template)
        if template then
            rememberScripts(frame)
        end
    end
    frame:ClearAllPoints()
    frame:Show()
    return track(run, frame, key)
end

function Context:Texture(parent, layer, subLevel)
    local run = self._run
    parent = parent or self.stage
    layer = layer or "ARTWORK"
    local key = "T|" .. layer
    local texture = take(key)
    if texture then
        texture:SetParent(parent)
        texture:SetDrawLayer(layer, subLevel or 0)
    else
        texture = parent:CreateTexture(nil, layer, nil, subLevel)
        rememberSnap(texture)
    end
    texture:ClearAllPoints()
    texture:Show()
    return track(run, texture, key)
end

function Context:Mask(parent, layer)
    local run = self._run
    parent = parent or self.stage
    layer = layer or "ARTWORK"
    local key = "M|" .. layer
    local mask = take(key)
    if mask then
        mask:SetParent(parent)
    else
        mask = parent:CreateMaskTexture(nil, layer)
        rememberSnap(mask)
    end
    mask:ClearAllPoints()
    mask:Show()
    return track(run, mask, key)
end

function Context:Text(parent, size, layer)
    local run = self._run
    parent = parent or self.stage
    layer = layer or "OVERLAY"
    local key = "S|" .. layer
    local text = take(key)
    if text then
        text:SetParent(parent)
    else
        text = parent:CreateFontString(nil, layer)
    end
    text:SetFont(STANDARD_TEXT_FONT, size or 12, "")
    text:SetTextColor(0.9, 0.9, 0.9, 1)
    text:ClearAllPoints()
    text:Show()
    return track(run, text, key)
end

function Context:Log(fmt, ...)
    local run = self._run
    if not active(run) then
        return
    end
    if isSecret(fmt) then
        addLog(run, "(a secret value was not logged)")
        notify()
        return
    end
    local n = select("#", ...)
    for i = 1, n do
        if isSecret((select(i, ...))) then
            addLog(run, tostring(fmt) .. " (a secret value was not logged)")
            notify()
            return
        end
    end
    local line = tostring(fmt)
    if n > 0 then
        local ok, formatted = pcall(string.format, line, ...)
        line = ok and formatted or (line .. " (format failed)")
    end
    addLog(run, line)
    notify()
end

function Context:Try(label, fn, ...)
    local ok, result = pcall(fn, ...)
    if not ok then
        self:Log("%s: %s", tostring(label), plain(result) or "a secret error message")
    end
    return ok, result
end

function Context:Measure(label, fn)
    local start = debugprofilestop()
    local ok, err = pcall(fn)
    local ms = debugprofilestop() - start
    if ok then
        self:Log("%s: %.2f ms", tostring(label), ms)
    else
        self:Log("%s: failed after %.2f ms: %s", tostring(label), ms, plain(err) or "a secret error message")
    end
    return ms, ok
end

function Context:Check(label, ok, detail)
    local run = self._run
    if not active(run) then
        return
    end
    if isSecret(ok) then
        self:Log("SECRET %s: the answer is a secret value, so it is not judged", tostring(label))
        return
    end
    local checks = run.record.checks
    local text = plain(detail)
    if ok then
        checks.passed = checks.passed + 1
        self:Log("PASS %s%s", tostring(label), text and (": " .. text) or "")
    else
        checks.failed = checks.failed + 1
        self:Log("FAIL %s%s", tostring(label), text and (": " .. text) or "")
    end
end

function Context:Ask(question)
    local run = self._run
    if not active(run) then
        return
    end
    run.record.ask = plain(question) or "Does it look right?"
    addLog(run, "Look: " .. run.record.ask)
    notify()
end

function Context:Result(status, detail)
    local run = self._run
    if not active(run) then
        return
    end
    if not Lab.RESULTS[status] then
        error("ctx:Result: status must be pass, fail, info, blocked or missing", 2)
    end
    run.record.status = status
    run.record.detail = plain(detail)
    run.resulted = true
    addLog(run, "Result: " .. status .. (run.record.detail and (": " .. run.record.detail) or ""))
    notify()
end

function Context:Cleanup(fn)
    if type(fn) ~= "function" then
        error("ctx:Cleanup needs a function", 2)
    end
    local run = self._run
    run.cleanups[#run.cleanups + 1] = fn
end

local Handle = {}
Handle.__index = Handle

--- Drops a timer that has not fired yet. Safe to call twice or after it fired.
function Handle:Cancel()
    if self.done then
        return
    end
    self.done = true
    local run = self.run
    if not active(run) then
        return
    end
    run.pending = run.pending - 1
    if run.record.status == "waiting" then
        settle(run)
    end
    notify()
end

function Context:After(seconds, fn)
    local run = self._run
    if not active(run) then
        return nil
    end
    run.pending = run.pending + 1
    local handle = setmetatable({ run = run, done = false }, Handle)
    C_Timer.After(seconds, function()
        if handle.done or not active(run) then
            return
        end
        handle.done = true
        run.pending = run.pending - 1
        guarded(run, "timer", fn)
        if run.record.status == "waiting" then
            settle(run)
        end
        notify()
    end)
    return handle
end

function Context:Blocked()
    return self._run.record.blocked or 0
end

function Context:On(event, fn, unit)
    local run = self._run
    if not active(run) then
        return false
    end
    local frame = eventFrame()
    local ok, err
    if unit then
        ok, err = pcall(callMethod, frame, "RegisterUnitEvent", event, unit)
    else
        ok, err = pcall(callMethod, frame, "RegisterEvent", event)
    end
    if not ok then
        releaseEventFrame(frame)
        self:Log("Could not listen to %s: %s", tostring(event), plain(err) or "a secret error message")
        return false
    end
    frame:SetScript("OnEvent", function(_, name, ...)
        if active(run) then
            guarded(run, name, fn, name, ...)
            notify()
        end
    end)
    run.eventFrames[#run.eventFrames + 1] = frame
    return true
end

function Context:Api(path)
    local value = _G
    for part in string.gmatch(path, "[^%.]+") do
        if type(value) ~= "table" then
            value = nil
            break
        end
        value = value[part]
    end
    if value == nil then
        self:Log("missing: %s", path)
    end
    return value
end

function Context:File(path)
    local known = C_UIFileAsset and C_UIFileAsset.IsKnownFile
    if type(known) ~= "function" then
        self:Log("C_UIFileAsset.IsKnownFile is missing, so %s is not checked", path)
        return nil
    end
    local ok, result = pcall(known, path)
    if not ok or isSecret(result) then
        return nil
    end
    return result == true
end

local function newContext(run)
    return setmetatable({ id = run.id, spec = run.spec, stage = run.stage, token = run.token, _run = run }, Context)
end

-- ---------------------------------------------------------------------------------------------
-- Run, verdicts, report, reset
-- ---------------------------------------------------------------------------------------------

--- Why a probe cannot run now, in plain words, or nil.
function Lab.Unmet(spec)
    local needs = spec.needs or {}
    if needs.outOfCombat and inCombat() then
        return "Leave combat first."
    end
    if needs.combat and not inCombat() then
        return "Enter combat first, then press Run or type /vlab run " .. spec.id .. "."
    end
    if needs.target then
        local exists = UnitExists ~= nil and UnitExists("target")
        if isSecret(exists) then
            return nil -- cannot tell: let the probe find out
        end
        if not exists then
            return needs.target == "hostile" and "Target an enemy first." or "Pick a target first."
        end
        if needs.target == "hostile" then
            local hostile = UnitCanAttack ~= nil and UnitCanAttack("player", "target")
            if not isSecret(hostile) and not hostile then
                return "Target an enemy first."
            end
        end
    end
    return nil
end

--- Runs a probe: undoes the previous run, clears the stage, then calls spec.run(ctx). Returns
--- true, or false and the reason it did not run. opts.force skips the needs check.
function Lab.Run(id, opts)
    local spec = Lab.Get(id)
    if not spec then
        return false, "No probe called " .. tostring(id) .. "."
    end
    if not (opts and opts.force) then
        local why = Lab.Unmet(spec)
        if why then
            return false, why
        end
    end
    Lab.Stop()
    releaseDeferred()
    token = token + 1
    local record = newRecord()
    db().results[spec.id] = record
    local run = {
        id = spec.id,
        spec = spec,
        record = record,
        token = token,
        stage = Lab.Stage(),
        cleanups = {},
        objects = {},
        eventFrames = {},
        pending = 0,
    }
    current = run
    run.ctx = newContext(run)
    local Window = ns.Window
    if Window and Window.Open then
        Window.Open(spec.id)
    end
    guarded(run, nil, spec.run, run.ctx)
    settle(run)
    notify()
    return true
end

--- The owner's verdict on a probe: "pass", "fail" or nil to clear it. Needs a stored result.
function Lab.SetVerdict(id, verdict)
    local record = db().results[id]
    if not record or (verdict ~= nil and verdict ~= "pass" and verdict ~= "fail") then
        return false
    end
    record.verdict = verdict
    notify()
    return true
end

--- A short note on a probe's result, trimmed to Lab.NOTE_MAX characters; "" clears it.
function Lab.SetNote(id, note)
    local record = db().results[id]
    if not record or type(note) ~= "string" then
        return false
    end
    note = string.gsub(note, "[\r\n]+", " ")
    note = string.match(note, "^%s*(.-)%s*$")
    record.note = note ~= "" and string.sub(note, 1, Lab.NOTE_MAX) or nil
    notify()
    return true
end

--- Undoes everything a probe changed (its cleanups and objects). Results stay.
function Lab.Reset()
    Lab.Stop()
    releaseDeferred()
    notify()
end

--- Forgets every stored result.
function Lab.Clear()
    Lab.Stop()
    db().results = {}
    notify()
end

local function cell(value)
    if value == nil or value == "" then
        return "-"
    end
    local text = string.gsub(tostring(value), "[\r\n]+", " ")
    text = string.gsub(text, "|", "\\|")
    return text
end

--- A Markdown report of every probe for the owner to paste back: a table, then each log.
function Lab.Report()
    local results = db().results
    local lines = {
        "# VaultLab report",
        "",
        string.format("Build %s, UI scale %s.", buildString(), tostring(uiScale() or "unknown")),
        "",
        "| Probe | Status | Verdict | Checks | Detail | Note |",
        "| --- | --- | --- | --- | --- | --- |",
    }
    for _, id in ipairs(order) do
        local record = results[id]
        if record then
            lines[#lines + 1] = string.format(
                "| %s | %s | %s | %d passed, %d failed | %s | %s |",
                id,
                cell(record.status),
                cell(record.verdict),
                record.checks and record.checks.passed or 0,
                record.checks and record.checks.failed or 0,
                cell(record.detail),
                cell(record.note)
            )
        else
            lines[#lines + 1] = string.format("| %s | not run | - | - | - | - |", id)
        end
    end
    if #Lab.taint > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = "Blocked or forbidden actions with no probe running:"
        lines[#lines + 1] = ""
        for _, line in ipairs(Lab.taint) do
            lines[#lines + 1] = "- " .. cell(line)
        end
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = "## Details"
    for _, id in ipairs(order) do
        local record = results[id]
        if record then
            lines[#lines + 1] = ""
            lines[#lines + 1] = string.format("### %s: %s", id, probes[id].title)
            lines[#lines + 1] = ""
            lines[#lines + 1] = string.format(
                "Build %s, UI scale %s, run at %s.",
                tostring(record.build),
                tostring(record.uiScale or "unknown"),
                record.at and date("%Y-%m-%d %H:%M", record.at) or "unknown"
            )
            if record.ask then
                lines[#lines + 1] = ""
                lines[#lines + 1] = "Asked: " .. record.ask
            end
            lines[#lines + 1] = ""
            lines[#lines + 1] = "```text"
            for _, line in ipairs(record.log or {}) do
                lines[#lines + 1] = line
            end
            lines[#lines + 1] = "```"
        end
    end
    return table.concat(lines, "\n") .. "\n"
end

-- ---------------------------------------------------------------------------------------------
-- Events: SavedVariables, taint evidence, deferred releases
-- ---------------------------------------------------------------------------------------------

local handlers = {}

function handlers.ADDON_LOADED(name)
    if name == addonName then
        db()
    end
end

-- The first argument is unsettled: Blizzard's handler treats it as the blamed AddOn's name, the
-- API docs call it `isTainted` (a boolean). An event naming another AddOn is not ours; anything
-- else (our name, a boolean, nil, a secret) is kept, with the argument's type in the line, so
-- the in-game run shows which reading is right (research 25, Verification).
local function blocked(event, culprit, fn)
    local name = type(culprit) == "string" and plain(culprit) or nil
    if name and name ~= addonName then
        return
    end
    local first = name and "names VaultLab" or ("first argument " .. (isSecret(culprit) and "secret" or type(culprit)))
    local line = string.format("%s (%s): %s", event, first, plain(fn) or "an unnamed function")
    local run = current
    if run then
        run.record.blocked = (run.record.blocked or 0) + 1
        addLog(run, "Blocked by the game: " .. line)
        notify()
    else
        table.insert(Lab.taint, line)
        while #Lab.taint > 20 do
            table.remove(Lab.taint, 1)
        end
    end
end

function handlers.ADDON_ACTION_BLOCKED(culprit, fn)
    blocked("ADDON_ACTION_BLOCKED", culprit, fn)
end

function handlers.ADDON_ACTION_FORBIDDEN(culprit, fn)
    blocked("ADDON_ACTION_FORBIDDEN", culprit, fn)
end

function handlers.PLAYER_REGEN_ENABLED()
    releaseDeferred()
end

events = CreateFrame("Frame")
for event in pairs(handlers) do
    events:RegisterEvent(event)
end
events:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)
