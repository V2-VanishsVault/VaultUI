-- The Motion page of the VaultUI window (window spec section 4.2): the reduced-motion setting,
-- and a stage that plays each VCL.Animate effect with a chosen duration, smoothing and loop.
--
-- Controls (3 rows): Reduce motion (a Switch bound to the Style module's reducedMotion), Duration,
-- then Smoothing and Loop. The choices are this session's only (page.state), not settings.
-- The Switch shows the effective value. While it follows the game's Motion Sickness setting
-- (Style.ReducedMotionSource() is "game", ADR-0056) its caption says so; once the player sets it,
-- the caption explains the setting and a "Follow the game" button, anchored right of the caption
-- (Kit.Stack places items at Add time, so it is not added to the row), goes back to following.
--
-- Every effect button first resets the stage as Stop does, so a new effect replaces the one
-- running, then plays with no `key`: each effect keeps Animate's default key (its kind), so its
-- animation group is reused. Rotate turns the tile's texture, not the tile: a Rotation on a whole
-- frame is unverified (research 08). Rotate is the one effect that does not cover its distance in
-- the duration token as it is: a full turn in "standard" (0.2 s) is five turns a second, a blur.
-- Played once it turns a quarter turn in the chosen duration, the size of turn a control makes
-- (a chevron opening); looped it turns once every ROTATE_TURN_SCALE durations (1.6 s at
-- "standard"), a calm spinner. The status line shows the seconds it really used. The page's hide
-- stops everything and restores the tile.
--
-- Below the tile, two stages (vcl-media spec sections 6.4 and 8):
--   Bars: one 200 x 14 StatusBar per VCL.BarEffects effect, side by side, all fed by one Level
--   Slider through VCL.BarEffects.SetValue and SetLevel; a Ping button; "Use my health", which
--   attaches every effect and preset bar again with the { unit = "player" } source (the level is
--   then the client's, secret, and the Slider is off). Then one bar per preset, and every `bar`
--   texture as a strip labelled with its LibSharedMedia name, with an Animate Switch that attaches
--   `current` to each strip.
--   Glows: every VCL.Glow effect at once, icon effects on 40 px tiles and world effects on a
--   160 x 90 ground scene, with Intensity and Speed Sliders (a glow takes them at Start, so a
--   change starts every glow again) and a Gate Switch that calls VCL.Glow.SetGate with a plain
--   boolean.
-- The frames are built once, in build. refresh detaches and attaches every effect again, so a
-- change of reduced motion or accent shows at once; hide detaches every bar effect and stops every
-- glow. An effect or glow that does not attach shows why in its cell instead.
-- VCL.Animate's, VCL.BarEffects' and VCL.Glow's functions are looked up at each call, so specs
-- can wrap them.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

-- Locale keys too long for one line.
local FOLLOWING_GAME = "Following the game's Motion Sickness setting."
local REDUCED_LINE = "Reduced motion is on: fades and color changes jump to their "
    .. "end; scale, slide and rotate are skipped."
local DESCRIPTION = "Animations, and the switch that turns them off. Pick a duration "
    .. "and a smoothing, then play an effect on the tile."

local DURATIONS = {
    { value = "instant", label = "Instant" },
    { value = "fast", label = "Fast" },
    { value = "standard", label = "Standard" },
    { value = "emphasis", label = "Emphasis" },
}

local SMOOTHINGS = {
    { value = "NONE", label = "None" },
    { value = "IN", label = "In" },
    { value = "OUT", label = "Out" },
    { value = "IN_OUT", label = "In and out" },
}

local LOOPS = {
    { value = "NONE", label = "Once" },
    { value = "REPEAT", label = "Repeat" },
    { value = "BOUNCE", label = "Bounce" },
}

local STAGE_WIDTH, STAGE_HEIGHT = 640, 180

-- Rotate: a quarter turn when played once; a full turn taking this many durations when looped.
local ROTATE_ONCE_DEGREES = 90
local ROTATE_TURN_SCALE = 8
local TILE_SIZE, TEXTURE_SIZE = 72, 48

-- Tabs items with their labels through L, as new tables.
local function items(list)
    local out = {}
    for i, item in ipairs(list) do
        out[i] = { value = item.value, label = L[item.label] }
    end
    return out
end

local function labelOf(list, value)
    for _, item in ipairs(list) do
        if item.value == value then
            return L[item.label]
        end
    end
    return tostring(value)
end

-- The Style module while it is on, else nil.
local function styleOn()
    local Style = ns.Modules and ns.Modules.Style
    if Style and Style.IsOn() then
        return Style
    end
    return nil
end

-- What the library does now: the Style module's effective value while it is on (it keeps the
-- library in step), else the library's own value (a module that is off no longer follows the game).
local function reducedMotion()
    local Style = styleOn()
    if Style then
        return Style.Get("reducedMotion") == true
    end
    return VCL.Animate.IsReducedMotion() == true
end

-- Stops both animations, then puts the tile and its texture back as they were.
local function resetStage(page)
    local state = page.state
    VCL.Animate.Stop(state.tile)
    VCL.Animate.Stop(state.texture)
    state.tile:SetAlpha(1)
    VCL.Paint(state.texture, "$primary")
end

local EFFECTS = {
    {
        label = "Fade out",
        play = function(state, opts)
            VCL.Animate.Fade(state.tile, 1, 0, opts)
        end,
    },
    {
        label = "Fade in",
        play = function(state, opts)
            VCL.Animate.Fade(state.tile, 0, 1, opts)
        end,
    },
    {
        label = "Scale",
        play = function(state, opts)
            VCL.Animate.Scale(state.tile, 1, 1.25, opts)
        end,
    },
    {
        label = "Slide",
        play = function(state, opts)
            VCL.Animate.Slide(state.tile, 240, 0, opts)
        end,
    },
    {
        label = "Rotate",
        -- Returns the seconds it used: the status line shows them.
        play = function(state, opts)
            if opts.loop == "NONE" then
                VCL.Animate.Rotate(state.texture, ROTATE_ONCE_DEGREES, opts)
                return VCL.Animate.Duration(opts.duration)
            end
            local seconds = VCL.Animate.Duration(opts.duration) * ROTATE_TURN_SCALE
            local turn = {}
            for k, v in pairs(opts) do
                turn[k] = v
            end
            turn.duration = seconds
            VCL.Animate.Rotate(state.texture, 360, turn)
            return seconds
        end,
    },
    {
        label = "Color",
        play = function(state, opts)
            VCL.Animate.Color(state.texture, "$primary", "$destructive", opts)
        end,
    },
}

local function play(page, effect)
    local state = page.state
    resetStage(page)
    -- No key: Animate's default key (the kind) reuses each effect's group.
    local seconds = effect.play(state, { duration = state.duration, smoothing = state.smoothing, loop = state.loop })
    state.status:SetProps({
        text = string.format(
            L["%s: %.2f seconds, smoothing %s"],
            L[effect.label],
            seconds or VCL.Animate.Duration(state.duration),
            labelOf(SMOOTHINGS, state.smoothing)
        ),
    })
end

local function choiceTabs(page, list, field)
    return VCL.Tabs(page.controls, {
        variant = "segmented",
        size = "sm",
        items = items(list),
        value = page.state[field],
        onValueChange = function(_, details)
            if details and details.value then
                page.state[field] = details.value
            end
        end,
    })
end

local function buildControls(page)
    local kit = page.kit
    local state = page.state

    local first = kit.ControlRow(page.controls, 1, L["Reduce motion"])
    state.switch = VCL.Switch(page.controls, {
        checked = reducedMotion(),
        onCheckedChange = function(switch, details)
            local Style = ns.Modules and ns.Modules.Style
            local ok = false
            if Style then
                ok = Style.Set("reducedMotion", details and details.checked == true)
            end
            if not ok then
                -- Refused (the module is off): the switch shows the setting as it is.
                switch:SetChecked(reducedMotion())
            end
            ns.Window.Refresh()
        end,
    })
    first:Add(state.switch)
    state.switchCaption = kit.Caption(page.controls, L["Animations end at once instead of playing."])
    first:Add(state.switchCaption)
    state.followButton = VCL.Button(page.controls, {
        label = L["Follow the game"],
        variant = "ghost",
        size = "sm",
        onClick = function()
            local Style = styleOn()
            if Style then
                Style.Set("reducedMotion", "default")
            end
            ns.Window.Refresh()
        end,
    })
    state.followButton:SetPoint("LEFT", state.switchCaption, "RIGHT", kit.GAP, 0)
    state.followButton:Hide()

    local second = kit.ControlRow(page.controls, 2, L["Duration"])
    state.durationTabs = choiceTabs(page, DURATIONS, "duration")
    second:Add(state.durationTabs)

    local third = kit.ControlRow(page.controls, 3, L["Smoothing"])
    state.smoothingTabs = choiceTabs(page, SMOOTHINGS, "smoothing")
    third:Add(state.smoothingTabs)
    third:Space(kit.GAP)
    third:Add(kit.Label(page.controls, L["Loop"]))
    state.loopTabs = choiceTabs(page, LOOPS, "loop")
    third:Add(state.loopTabs)
end

local function buildBody(page)
    local kit = page.kit
    local state = page.state
    local stack = kit.Stack(page.content, { width = kit.CONTENT_WIDTH })

    local buttons = CreateFrame("Frame", nil, page.content)
    buttons:SetSize(kit.CONTENT_WIDTH, 32)
    local row = kit.Stack(buttons, { direction = "horizontal", height = 32 })
    state.buttons = {}
    for _, effect in ipairs(EFFECTS) do
        local button = VCL.Button(buttons, {
            label = L[effect.label],
            variant = "outline-neutral",
            size = "sm",
            onClick = function()
                play(page, effect)
            end,
        })
        state.buttons[effect.label] = button
        row:Add(button)
    end
    state.buttons.Stop = VCL.Button(buttons, {
        label = L["Stop"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            resetStage(page)
        end,
    })
    row:Add(state.buttons.Stop)
    stack:Add(buttons, 32)

    state.stage = VCL.Surface(page.content, { variant = "inset", width = STAGE_WIDTH, height = STAGE_HEIGHT })
    stack:Add(state.stage, STAGE_HEIGHT)
    state.tile = VCL.Surface(state.stage, { variant = "card", width = TILE_SIZE, height = TILE_SIZE })
    state.tile:SetPoint("LEFT", state.stage, "LEFT", 24, 0)
    state.texture = kit.Texture(state.tile, TEXTURE_SIZE, TEXTURE_SIZE)
    state.texture:SetPoint("CENTER", state.tile, "CENTER", 0, 0)
    VCL.Paint(state.texture, "$primary")

    state.status = VCL.Text(page.content, { text = "", size = "base", width = STAGE_WIDTH })
    stack:Add(state.status, 16)
    state.reducedLine = VCL.Text(page.content, { text = "", size = "base", width = STAGE_WIDTH })
    stack:Add(state.reducedLine, 32)
    return stack
end

-- ---------------------------------------------------------------------------------------------
-- Bars and Glows stages (vcl-media spec sections 6.4 and 8)
-- ---------------------------------------------------------------------------------------------

local OWNER = "VaultUI"
local ACCENT = "$primary"
local BAR_WIDTH, BAR_HEIGHT = 200, 14
local BAR_COLUMNS, BAR_CELL_WIDTH, BAR_CELL_HEIGHT = 3, 208, 50
local STRIP_CELL_HEIGHT = 34
local ICON_SIZE, ICON_INNER = 40, 24
local ICON_COLUMNS, ICON_CELL_WIDTH, ICON_CELL_HEIGHT = 6, 100, 96
local SCENE_WIDTH, SCENE_HEIGHT = 160, 90
-- The point a world glow stands on: a square this size, its centre this far above the bottom.
local GROUND_SIZE, GROUND_RISE = 26, 22
local WORLD_COLUMNS, WORLD_CELL_WIDTH, WORLD_CELL_HEIGHT = 3, 208, 132
local ROW_HEIGHT = 32
local SLIDER_WIDTH = 160

local DEFAULT_LEVEL = 60
local DEFAULT_INTENSITY = 100
local DEFAULT_SPEED = 1

local BARS_CAPTION = "Every bar effect at once, so you can compare them side by side. Level "
    .. "drives them all; Ping plays the one-shot effects."
local PRESETS_CAPTION = "Each preset sets a bar texture and a tint and attaches its effects."
local STRIPS_CAPTION = "Every bar texture, by the name other AddOns list it under, tinted with "
    .. "the accent. Animate runs Current on each."
local GLOWS_CAPTION = "Every glow at once: icon glows on tiles, world glows on a patch of ground."
local NEEDS_MEDIA = "Needs the media AddOn"
local NOT_REGISTERED = "Not in other AddOns' lists until the game restarts"
local PRESET_NEEDS_MEDIA = "Needs the media AddOn: shown on the plain texture"

-- Why an effect or glow did not attach, by the reason Attach or Start returned.
local REASONS = {
    ["needs-media"] = NEEDS_MEDIA,
    cap = "Not shown: too many effects are running",
    unknown = "Not available in this version",
}

local function reasonText(reason)
    return L[REASONS[reason] or REASONS.unknown]
end

-- The library's white texture, from VCL.TextureList("fill").
local function whitePath()
    for _, info in ipairs(VCL.TextureList("fill")) do
        if info.name == "white" then
            return info.path
        end
    end
    return "Interface\\Buttons\\WHITE8X8"
end

-- A labelled cell: a frame with the label at its top.
local function newCell(parent, width, height, text)
    local cell = CreateFrame("Frame", nil, parent)
    cell:SetSize(width, height)
    cell.label = VCL.Text(cell, { text = text, size = "base", width = width })
    cell.label:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, 0)
    return cell
end

-- A cell's reason line under `below`, empty while the effect runs.
local function addReason(cell, below, width)
    cell.reason = VCL.Text(cell, { text = "", size = "sm", tone = "muted", width = width })
    cell.reason:SetPoint("TOPLEFT", below, "BOTTOMLEFT", 0, -4)
end

-- A StatusBar with a track behind it, full, its fill showing `path`. A tinted fill is painted
-- with the accent (the fill texture is the bar's own; GetStatusBarTexture under pcall).
local function newBar(parent, path, tinted)
    local bar = CreateFrame("StatusBar", nil, parent)
    bar:SetSize(BAR_WIDTH, BAR_HEIGHT)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetTexture(whitePath())
    track:SetAllPoints(bar)
    VCL.Paint(track, "$muted")
    bar:SetStatusBarTexture(path)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    if tinted then
        local ok, fill = pcall(function()
            return bar:GetStatusBarTexture()
        end)
        if ok and type(fill) == "table" then
            VCL.Paint(fill, ACCENT)
        end
    end
    return bar
end

-- A holder frame for a grid, added to the column once the grid is full.
local function addGrid(stack, page, opts, cells)
    local holder = CreateFrame("Frame", nil, page.content)
    local grid = page.kit.Grid(holder, opts)
    for _, cell in ipairs(cells) do
        cell:SetParent(holder)
        grid:Add(cell)
    end
    holder:SetSize(page.kit.CONTENT_WIDTH, math.max(1, grid:Extent()))
    stack:Add(holder, grid:Extent())
    return holder
end

-- A horizontal row of controls in the page body.
local function controlRow(stack, page)
    local holder = CreateFrame("Frame", nil, page.content)
    holder:SetSize(page.kit.CONTENT_WIDTH, ROW_HEIGHT)
    stack:Add(holder, ROW_HEIGHT)
    return holder, page.kit.Stack(holder, { direction = "horizontal", height = ROW_HEIGHT })
end

local function slider(holder, row, props)
    props.width = SLIDER_WIDTH
    local s = VCL.Slider(holder, props)
    row:Add(s, SLIDER_WIDTH)
    return s
end

-- The level the Slider shows, 0..1.
local function level(state)
    return state.level / 100
end

-- The source every effect and preset bar attaches with.
local function barSource(state)
    if state.useHealth then
        return { unit = "player" }
    end
    return { level = level(state) }
end

-- Feeds the Slider's level to every effect and preset bar: our bars, the caller bar and curves.
local function feedLevel(page)
    local state = page.state
    if state.useHealth then
        return
    end
    local value = level(state)
    for _, list in ipairs({ state.effectCells, state.presetCells }) do
        for _, cell in ipairs(list) do
            VCL.BarEffects.SetValue(cell.bar, value, 0, 1)
            VCL.BarEffects.SetLevel(cell.bar, value)
        end
    end
end

local function detachBars(page)
    local state = page.state
    for _, list in ipairs({ state.effectCells, state.presetCells, state.stripCells }) do
        for _, cell in ipairs(list) do
            VCL.BarEffects.Detach(cell.bar)
        end
    end
end

local function stopGlows(page)
    for _, cell in ipairs(page.state.glowCells) do
        VCL.Glow.Stop(cell.host)
    end
end

local function attachStrips(page)
    local state = page.state
    for _, cell in ipairs(state.stripCells) do
        VCL.BarEffects.Detach(cell.bar)
        local text = cell.lsmName and "" or L[NOT_REGISTERED]
        if state.animateStrips then
            local handle, reason = VCL.BarEffects.Attach(cell.bar, "current", { color = "#ffffff" })
            if not handle then
                text = reasonText(reason)
            end
        end
        cell.reason:SetProps({ text = text })
    end
end

-- Detaches every bar effect, then attaches each again with the current source.
local function attachBars(page)
    local state = page.state
    detachBars(page)
    local source = barSource(state)
    for _, cell in ipairs(state.effectCells) do
        local handle, reason = VCL.BarEffects.Attach(cell.bar, cell.id, { source = source })
        cell.handle = handle
        cell.reason:SetProps({ text = handle and "" or reasonText(reason) })
    end
    for _, cell in ipairs(state.presetCells) do
        local handles, reason = VCL.BarEffects.ApplyPreset(cell.bar, cell.id, { source = source })
        local text = ""
        if not handles then
            text = reasonText(reason)
        elseif #handles < cell.effectCount then
            -- ApplyPreset skips an effect the caps refuse and returns the rest.
            text = reasonText("cap")
        elseif cell.needs == "media" then
            text = L[PRESET_NEEDS_MEDIA]
        end
        cell.reason:SetProps({ text = text })
    end
    attachStrips(page)
    feedLevel(page)
end

-- Seconds between Flash previews (VCL.Glow.Start's opts.replay, flash only, above 0.25).
local GLOW_REPLAY = 1.5

-- Stops every glow, then starts each again with the Sliders' intensity and speed and the gate.
local function startGlows(page)
    local state = page.state
    stopGlows(page)
    for _, cell in ipairs(state.glowCells) do
        local handle, reason = VCL.Glow.Start(cell.host, cell.id, {
            owner = OWNER,
            color = ACCENT,
            intensity = state.intensity / 100,
            speed = state.speed,
            gate = state.gate,
            -- Flash plays once; replay repeats it while the stage shows (other effects ignore it).
            replay = GLOW_REPLAY,
        })
        cell.handle = handle
        cell.reason:SetProps({ text = handle and "" or reasonText(reason) })
    end
end

local function setGate(page, on)
    local state = page.state
    state.gate = on
    for _, cell in ipairs(state.glowCells) do
        if cell.handle then
            VCL.Glow.SetGate(cell.host, cell.handle.key, on)
        end
    end
end

local function buildBarControls(page, stack)
    local state, kit = page.state, page.kit
    local holder, row = controlRow(stack, page)
    row:Add(kit.Label(holder, L["Level"]))
    state.levelSlider = slider(holder, row, {
        min = 0,
        max = 100,
        step = 1,
        value = state.level,
        onValueChange = function(_, details)
            state.level = details.value
            state.levelValue:SetProps({ text = kit.Format(state.level, 0) })
            feedLevel(page)
        end,
    })
    state.levelValue = VCL.Text(holder, { text = kit.Format(state.level, 0), size = "base" })
    row:Add(state.levelValue, 32)
    state.pingButton = VCL.Button(holder, {
        label = L["Ping"],
        variant = "outline-neutral",
        size = "sm",
        onClick = function()
            for _, list in ipairs({ state.effectCells, state.presetCells }) do
                for _, cell in ipairs(list) do
                    VCL.BarEffects.Ping(cell.bar)
                end
            end
        end,
    })
    row:Add(state.pingButton)
    state.healthSwitch = VCL.Switch(holder, {
        checked = state.useHealth,
        label = L["Use my health"],
        onCheckedChange = function(_, details)
            state.useHealth = details and details.checked == true
            state.levelSlider:SetDisabled(state.useHealth)
            attachBars(page)
        end,
    })
    row:Add(state.healthSwitch)
end

local function buildBars(page, stack)
    local state, kit = page.state, page.kit
    local white = whitePath()

    kit.Section(stack, L["Bars"], L[BARS_CAPTION], "bars")
    buildBarControls(page, stack)
    state.effectCells = {}
    for _, info in ipairs(VCL.BarEffects.Effects()) do
        local cell = newCell(page.content, BAR_CELL_WIDTH, BAR_CELL_HEIGHT, L[info.label])
        cell.id = info.id
        cell.bar = newBar(cell, white, true)
        cell.bar:SetPoint("TOPLEFT", cell.label, "BOTTOMLEFT", 0, -4)
        addReason(cell, cell.bar, BAR_CELL_WIDTH)
        state.effectCells[#state.effectCells + 1] = cell
    end
    addGrid(
        stack,
        page,
        { columns = BAR_COLUMNS, cellWidth = BAR_CELL_WIDTH, cellHeight = BAR_CELL_HEIGHT },
        state.effectCells
    )

    kit.Section(stack, L["Presets"], L[PRESETS_CAPTION], "presets")
    state.presetCells = {}
    for _, info in ipairs(VCL.BarEffects.Presets()) do
        local cell = newCell(page.content, BAR_CELL_WIDTH, BAR_CELL_HEIGHT, L[info.label])
        cell.id = info.id
        cell.needs = info.needs
        cell.effectCount = #info.effects
        cell.bar = newBar(cell, white, false)
        cell.bar:SetPoint("TOPLEFT", cell.label, "BOTTOMLEFT", 0, -4)
        addReason(cell, cell.bar, BAR_CELL_WIDTH)
        state.presetCells[#state.presetCells + 1] = cell
    end
    addGrid(
        stack,
        page,
        { columns = BAR_COLUMNS, cellWidth = BAR_CELL_WIDTH, cellHeight = BAR_CELL_HEIGHT },
        state.presetCells
    )

    kit.Section(stack, L["Bar textures"], L[STRIPS_CAPTION], "bar-textures")
    local strips = VCL.TextureList("bar")
    local holder, row = controlRow(stack, page)
    row:Add(kit.Label(holder, L["Animate"]))
    state.animateSwitch = VCL.Switch(holder, {
        checked = state.animateStrips,
        disabled = #strips == 0,
        onCheckedChange = function(_, details)
            state.animateStrips = details and details.checked == true
            attachStrips(page)
        end,
    })
    row:Add(state.animateSwitch)
    state.stripCells = {}
    if #strips == 0 then
        state.stripsMissing = kit.Caption(page.content, L[NEEDS_MEDIA], kit.CONTENT_WIDTH)
        stack:Add(state.stripsMissing)
    end
    for _, info in ipairs(strips) do
        -- The name it is registered under; one the client did not know at load has none yet.
        local cell = newCell(page.content, BAR_CELL_WIDTH, STRIP_CELL_HEIGHT, info.lsmName or info.label)
        cell.name = info.name
        cell.lsmName = info.lsmName
        cell.bar = newBar(cell, info.path, true)
        cell.bar:SetPoint("TOPLEFT", cell.label, "BOTTOMLEFT", 0, -4)
        addReason(cell, cell.bar, BAR_CELL_WIDTH)
        if not info.lsmName then
            cell.reason:SetProps({ text = L[NOT_REGISTERED] })
        end
        state.stripCells[#state.stripCells + 1] = cell
    end
    addGrid(
        stack,
        page,
        { columns = BAR_COLUMNS, cellWidth = BAR_CELL_WIDTH, cellHeight = STRIP_CELL_HEIGHT },
        state.stripCells
    )
end

-- An icon tile: a card with an accent square; the glow's host is the card.
local function iconCell(page, info)
    local cell = CreateFrame("Frame", nil, page.content)
    cell:SetSize(ICON_CELL_WIDTH, ICON_CELL_HEIGHT)
    cell.host = VCL.Surface(cell, { variant = "card", width = ICON_SIZE, height = ICON_SIZE })
    cell.host:SetPoint("TOP", cell, "TOP", 0, -16)
    local inner = page.kit.Texture(cell.host, ICON_INNER, ICON_INNER)
    inner:SetPoint("CENTER", cell.host, "CENTER", 0, 0)
    VCL.Paint(inner, ACCENT)
    cell.label = VCL.Text(cell, { text = L[info.label], size = "base", width = ICON_CELL_WIDTH })
    cell.label:SetPoint("TOP", cell.host, "BOTTOM", 0, -18)
    addReason(cell, cell.label, ICON_CELL_WIDTH)
    return cell
end

-- A ground scene: a dark panel fading up, with the glow's host a small square near its bottom.
local function worldCell(page, info)
    local cell = newCell(page.content, WORLD_CELL_WIDTH, WORLD_CELL_HEIGHT, L[info.label])
    cell.scene = VCL.Surface(cell, { variant = "inset", width = SCENE_WIDTH, height = SCENE_HEIGHT })
    cell.scene:SetPoint("TOPLEFT", cell.label, "BOTTOMLEFT", 0, -4)
    local shade = cell.scene:CreateTexture(nil, "BACKGROUND", nil, 1)
    shade:SetTexture(whitePath())
    shade:SetAllPoints(cell.scene)
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.7), CreateColor(0, 0, 0, 0.1))
    cell.host = CreateFrame("Frame", nil, cell.scene)
    cell.host:SetSize(GROUND_SIZE, GROUND_SIZE)
    cell.host:SetPoint("CENTER", cell.scene, "BOTTOM", 0, GROUND_RISE)
    addReason(cell, cell.scene, WORLD_CELL_WIDTH)
    return cell
end

local function buildGlows(page, stack)
    local state, kit = page.state, page.kit
    kit.Section(stack, L["Glows"], L[GLOWS_CAPTION], "glows")

    local holder, row = controlRow(stack, page)
    row:Add(kit.Label(holder, L["Intensity"]))
    state.intensitySlider = slider(holder, row, {
        min = 0,
        max = 100,
        step = 5,
        value = state.intensity,
        onValueChange = function(_, details)
            state.intensity = details.value
            startGlows(page)
        end,
    })
    row:Add(kit.Label(holder, L["Speed"]))
    state.speedSlider = slider(holder, row, {
        min = 0.25,
        max = 3,
        step = 0.25,
        value = state.speed,
        onValueChange = function(_, details)
            state.speed = details.value
            startGlows(page)
        end,
    })
    state.gateSwitch = VCL.Switch(holder, {
        checked = state.gate,
        label = L["Gate"],
        onCheckedChange = function(_, details)
            setGate(page, details and details.checked == true)
        end,
    })
    row:Add(state.gateSwitch)

    state.glowCells = {}
    local icons, worlds = {}, {}
    for _, info in ipairs(VCL.Glow.Effects()) do
        local cell
        if info.group == "world" then
            cell = worldCell(page, info)
            worlds[#worlds + 1] = cell
        else
            cell = iconCell(page, info)
            icons[#icons + 1] = cell
        end
        cell.id = info.id
        cell.group = info.group
        state.glowCells[#state.glowCells + 1] = cell
    end
    addGrid(stack, page, { columns = ICON_COLUMNS, cellWidth = ICON_CELL_WIDTH, cellHeight = ICON_CELL_HEIGHT }, icons)
    addGrid(
        stack,
        page,
        { columns = WORLD_COLUMNS, cellWidth = WORLD_CELL_WIDTH, cellHeight = WORLD_CELL_HEIGHT },
        worlds
    )
end

local function build(page)
    local state = page.state
    state.duration = state.duration or "standard"
    state.smoothing = state.smoothing or "OUT"
    state.loop = state.loop or "NONE"
    state.level = state.level or DEFAULT_LEVEL
    state.useHealth = state.useHealth == true
    state.animateStrips = state.animateStrips == true
    state.intensity = state.intensity or DEFAULT_INTENSITY
    state.speed = state.speed or DEFAULT_SPEED
    if state.gate == nil then
        state.gate = true
    end
    buildControls(page)
    local stack = buildBody(page)
    buildBars(page, stack)
    buildGlows(page, stack)
    page.body:SetContentHeight(stack:Extent())
end

local function refresh(page)
    local state = page.state
    local Style = styleOn()
    local on = Style ~= nil
    if Style then
        -- Picks up a Motion Sickness change the event has not delivered yet.
        Style.SyncGame(true)
    end
    local reduced = reducedMotion()
    state.switch:SetChecked(reduced)
    state.switch:SetDisabled(not on)
    local followsGame = on and Style.ReducedMotionSource() == "game"
    if not on then
        state.switchCaption:SetProps({ text = L["The Style module is turned off, so this setting cannot change."] })
    elseif followsGame then
        state.switchCaption:SetProps({ text = L[FOLLOWING_GAME] })
    else
        state.switchCaption:SetProps({ text = L["Animations end at once instead of playing."] })
    end
    state.followButton:SetShown(on and not followsGame)
    state.durationTabs:SetValue(state.duration)
    state.smoothingTabs:SetValue(state.smoothing)
    state.loopTabs:SetValue(state.loop)
    if reduced then
        state.reducedLine:SetProps({
            text = L[REDUCED_LINE],
        })
    else
        state.reducedLine:SetProps({ text = "" })
    end
    state.levelSlider:SetDisabled(state.useHealth)
    attachBars(page)
    startGlows(page)
end

local function hide(page)
    resetStage(page)
    detachBars(page)
    stopGlows(page)
end

ns.Window.AddPage({
    id = "motion",
    title = L["Motion"],
    description = L[DESCRIPTION],
    group = "settings",
    order = 20,
    controlsHeight = 116,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "bars", title = L["Bars"] },
        { id = "presets", title = L["Presets"] },
        { id = "bar-textures", title = L["Bar textures"] },
        { id = "glows", title = L["Glows"] },
    },
    build = build,
    refresh = refresh,
    hide = hide,
})
