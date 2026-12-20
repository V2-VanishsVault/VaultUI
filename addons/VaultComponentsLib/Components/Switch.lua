-- Switch: an on/off control with a track and a thumb (since contract 0.7).
--
--   VCL.Switch(parent, {
--       checked = false,                               -- the switch's current state (it owns it)
--       label = "Show minimap",                        -- optional; to the right, clicking it toggles
--       size = "sm" | "md" | "lg",                     -- track 28 x 16, 36 x 20 or 37 x 21
--       tone = "primary" | "secondary",                -- the well's family (since contract 0.8)
--       onIcon = "moon", offIcon = "sun",              -- icon names (since contract 0.8)
--       disabled = false,
--       onCheckedChange = function(switch, details) end, -- or { command = "owner.name", args = {...} }
--   })
--
-- The switch owns `checked`: a click flips it, stores it in the props table, then calls
-- onCheckedChange with { checked = <new value> }. SetChecked, Toggle and SetProps change it with no
-- callback. These are not React-style controlled props: to refuse a change, set the old value back
-- in the callback.
--
-- Every box part has its own frame: the root is our Button (opacity only, set with SetAlpha), the
-- track a child frame, the thumb a child frame of the track.
--
-- Geometry (since contract 0.8, ADR-0057, docs/plan/web-look.md section 5.4): the track is
-- floor(height * 1.8) wide; the thumb is a circle floor(height * 0.87 + 0.5) across (md 17, sm 14),
-- centred vertically, as far from the track's left (off) or right (on) end as from its top.
--
-- The icon switch (since contract 0.8, the vanishs-vault icon switch): with onIcon or offIcon
-- (VCL.IconNames), the well is twice as wide as it is high and the thumb is the `iconThumb` part,
-- a dome 2 units taller than the well, flush with the well's left end (off) or right end (on). The
-- thumb carries the current state's icon (onIcon while checked, else offIcon; the `thumbIcon`
-- part), centred on it, so the icon slides with it; the well shows the other icon (the
-- `wellIcon` part) at its empty end, height * 3 / 14 in from it (the web's 0.2143). The thumb
-- draws above the well's icon. An unknown icon name is reported and that icon is not drawn;
-- `false` or nil turns an icon off. `tone` picks the well's family: "primary" (the default) or
-- "secondary" (Styles/Base/Switch.lua). Size "lg" is a 21-unit well (1.75 rem).
--
-- Motion (since contract 0.8): when the player toggles it, the thumb slides to its new point
-- (VCL.Animate.Slide, `fast`, IN_OUT) and is anchored there when the slide ends. SetChecked,
-- Toggle, SetProps, forceStates and reduced motion move it at once. A Translation is a passing
-- effect: the thumb stays anchored at its old point while it slides, so every repaint during the
-- slide leaves the anchor alone.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style, Widget, Paint = ns.Style, ns.Widget, ns.Paint
local floor = math.floor

-- Space between the track and the label, in UI units.
local LABEL_GAP = 8
-- The animation key of the thumb's slide.
local SLIDE_KEY = "vclSwitchSlide"
-- The icon switch: the dome is this much taller than the well, and the well's icon sits
-- height * WELL_ICON_INSET in from the well's end.
local DOME_EXTRA = 2
local WELL_ICON_INSET = 3 / 14

-- An icon prop's name, or nil when it is off (nil or false).
local function iconName(value)
    if value == nil or value == false then
        return nil
    end
    return value
end

local function hasIcons(props)
    return iconName(props.onIcon) ~= nil or iconName(props.offIcon) ~= nil
end

local applyIcons

local function isDisabled(switch)
    local state = switch.vcl
    return state.props.disabled == true or state.blocked == true
end

local function syncEnabled(switch)
    local disabled = isDisabled(switch)
    switch:SetEnabled(not disabled)
    if disabled then
        Widget.SetState(switch, "hover", false)
        Widget.SetState(switch, "pressed", false)
    end
    Widget.SetState(switch, "disabled", disabled)
end

-- Checks onCheckedChange. A wrong kind of value, or a command nobody has registered yet, leaves the
-- switch disabled (ADR-0008). A command registered later enables it.
local function checkBehaviour(switch)
    local state = switch.vcl
    local prop = state.props.onCheckedChange
    local kind, reason = ns.Commands.Kind(prop)
    state.blocked = nil
    if prop ~= nil and not kind then
        state.blocked = true
        ns.Report("VCL.Switch: onCheckedChange " .. reason)
    elseif kind == "command" and not ns.Commands.Has(prop.command) then
        state.blocked = true
        ns.Commands.Watch(prop.command, function()
            if switch.vcl.props.onCheckedChange == prop then
                switch.vcl.blocked = nil
                syncEnabled(switch)
            end
        end)
    end
end

local function syncChecked(switch)
    Widget.SetState(switch, "checked", switch.vcl.props.checked == true)
end

-- The thumb sits on the right while the switch is checked, or shown as checked (forceStates).
local function showsChecked(switch)
    local props = switch.vcl.props
    if switch.vcl.states.checked then
        return true
    end
    return type(props.forceStates) == "table" and props.forceStates.checked == true
end

local function opacityOf(value, tokens)
    if type(value) == "string" then
        return tokens.opacity and tokens.opacity[value]
    end
    return value
end

-- Anchors the thumb's left edge `x` units from the track's left edge, centred vertically.
local function placeThumb(state, x)
    local thumb = state.thumb
    thumb:ClearAllPoints()
    thumb:SetPoint("LEFT", state.track, "LEFT", x, 0)
    state.thumbX = x
end

-- Ends a running slide at once: the thumb is anchored at the slide's target.
local function finishSlide(state)
    local target = state.slideTo
    if target == nil then
        return
    end
    state.slideTo = nil
    ns.Animate.Stop(state.thumb, SLIDE_KEY)
    placeThumb(state, target)
end

-- Moves the thumb to `target`: a slide when the player just toggled it and it is anchored
-- elsewhere, else at once. A slide already heading to `target` is left to finish.
local function moveThumb(switch, target)
    local state = switch.vcl
    local animate = state.slideNext
    state.slideNext = nil
    if state.slideTo ~= nil then
        if state.slideTo == target then
            return
        end
        -- Toggled again mid-slide: drop the slide. The thumb is still anchored at its start.
        state.slideTo = nil
        ns.Animate.Stop(state.thumb, SLIDE_KEY)
    end
    local from = state.thumbX
    if not animate or from == nil or from == target then
        placeThumb(state, target)
        return
    end
    state.slideTo = target
    local group = ns.Animate.Slide(state.thumb, target - from, 0, {
        key = SLIDE_KEY,
        duration = "fast",
        smoothing = "IN_OUT",
        host = state.props.host,
        onFinished = function()
            if state.slideTo == target then
                state.slideTo = nil
                placeThumb(state, target)
            end
        end,
    })
    state.slideGroup = group
    -- Refused (a forbidden region) without finishing: jump.
    if group == nil and state.slideTo == target then
        state.slideTo = nil
        placeThumb(state, target)
    end
end

-- Reports an unknown icon name once per name and switch.
local function reportIcon(state, name)
    state.reportedIcons = state.reportedIcons or {}
    if not state.reportedIcons[name] then
        state.reportedIcons[name] = true
        ns.Report('VCL.Switch: unknown icon "' .. tostring(name) .. '"')
    end
end

-- Draws `name` on `holder` with `part`, or hides it (no name, or an unknown one).
local function drawIcon(state, holder, name, part, tokens)
    if name == nil then
        holder:Hide()
        return
    end
    if not ns.Icons.Apply(holder, name, part, tokens) then
        reportIcon(state, name)
    end
end

-- The icon switch's icons: the current state's on the thumb, the other at the well's empty end.
-- The holders are made on first use, so a switch without icons has none.
applyIcons = function(switch, icons, checked, height, parts, tokens)
    local state = switch.vcl
    if not icons then
        if state.thumbIcon then
            state.thumbIcon:Hide()
            state.wellIcon:Hide()
        end
        return
    end
    if not state.thumbIcon then
        state.wellIcon = ns.Icons.Create(state.track)
        state.thumbIcon = ns.Icons.Create(state.thumb)
        state.thumbIcon:SetPoint("CENTER", state.thumb, "CENTER", 0, 0)
    end
    -- The thumb above the well's icon, and its own icon above it.
    local level = state.track:GetFrameLevel()
    state.wellIcon:SetFrameLevel(level + 1)
    state.thumb:SetFrameLevel(level + 2)
    state.thumbIcon:SetFrameLevel(level + 3)

    local onIcon, offIcon = iconName(state.props.onIcon), iconName(state.props.offIcon)
    local onThumb, inWell = offIcon, onIcon
    if checked then
        onThumb, inWell = onIcon, offIcon
    end
    drawIcon(state, state.thumbIcon, onThumb, parts.thumbIcon or {}, tokens)
    local well = state.wellIcon
    well:ClearAllPoints()
    local inset = height * WELL_ICON_INSET
    if checked then
        well:SetPoint("LEFT", state.track, "LEFT", inset, 0)
    else
        well:SetPoint("RIGHT", state.track, "RIGHT", -inset, 0)
    end
    drawIcon(state, well, inWell, parts.wellIcon or {}, tokens)
end

local function apply(switch, resolved)
    local state = switch.vcl
    local tokens, parts = resolved.tokens, resolved.parts
    local root = parts.root or {}
    switch:SetAlpha(opacityOf(root.opacity, tokens) or 1)

    local trackPart = parts.track or {}
    local height = Style.Scale(tokens, "size", trackPart.height) or 20
    local icons = hasIcons(state.props)
    local width = icons and height * 2 or floor(height * 1.8)
    state.track:SetSize(width, height)
    Paint.ApplyBox(state.trackBox, trackPart, tokens)

    local checked = showsChecked(switch)
    local thumbSize, inset
    if icons then
        thumbSize, inset = height + DOME_EXTRA, 0
    else
        thumbSize = floor(height * 0.87 + 0.5)
        inset = (height - thumbSize) / 2
    end
    state.thumb:SetSize(thumbSize, thumbSize)
    local target = inset
    if checked then
        target = width - thumbSize - inset
    end
    moveThumb(switch, target)
    Paint.ApplyBox(state.thumbBox, (icons and parts.iconThumb or parts.thumb) or {}, tokens)
    applyIcons(switch, icons, checked, height, parts, tokens)

    local total = width
    local label = state.label
    local labelPart = parts.label
    local text = state.props.label
    -- The label may be secret: never compare it with nil (ADR-0016, rule 8).
    if (ns.Secrets.IsSecret(text) or text ~= nil) and labelPart then
        -- Painted before its text: a font string refuses SetText until it has a font.
        Paint.ApplyText(label, labelPart, tokens)
        ns.Secrets.ShowText(label, text)
        label:Show()
        local textWidth = 0
        if ns.Secrets.CanMeasure(label) then
            textWidth = label:GetStringWidth()
        end
        total = width + LABEL_GAP + textWidth
    else
        label:Hide()
    end
    switch:SetSize(total, height)
end

local methods = {}

--- Turns the switch on or off at once (no slide). Never calls onCheckedChange.
function methods:SetChecked(checked)
    finishSlide(self.vcl)
    self.vcl.props.checked = checked and true or false
    self.vcl.slideNext = nil
    syncChecked(self)
    Widget.Refresh(self)
end

--- Flips the switch. Never calls onCheckedChange.
function methods:Toggle()
    self:SetChecked(not self.vcl.props.checked)
end

function methods:GetChecked()
    return self.vcl.props.checked == true
end

--- Sets the label text. Secret text is shown but never measured.
function methods:SetLabel(text)
    self.vcl.props.label = text
    Widget.Refresh(self)
end

function methods:SetDisabled(disabled)
    self.vcl.props.disabled = disabled and true or false
    syncEnabled(self)
end

function methods:IsDisabled()
    return isDisabled(self)
end

function methods:SetOnCheckedChange(action)
    self.vcl.props.onCheckedChange = action
    checkBehaviour(self)
    syncEnabled(self)
end

--- Creates a Switch widget. See the header comment for props.
function VCL.Switch(parent, props)
    props = props or {}
    props.checked = props.checked == true
    local switch = CreateFrame("Button", nil, parent)
    local state = Widget.Init(switch, "Switch", props, apply)
    state.track = CreateFrame("Frame", nil, switch)
    state.track:SetPoint("LEFT", switch, "LEFT", 0, 0)
    state.trackBox = Paint.Box(state.track)
    state.thumb = CreateFrame("Frame", nil, state.track)
    state.thumbBox = Paint.Box(state.thumb)
    state.label = switch:CreateFontString(nil, "OVERLAY")
    state.label:SetPoint("LEFT", state.track, "RIGHT", LABEL_GAP, 0)
    state.label:SetWordWrap(false)
    state.label:Hide()
    state.onProps = function(self, changes)
        if changes.onCheckedChange ~= nil then
            checkBehaviour(self)
        end
        if changes.checked ~= nil then
            finishSlide(self.vcl)
            self.vcl.slideNext = nil
            self.vcl.props.checked = changes.checked == true
            syncChecked(self)
        end
        if changes.onCheckedChange ~= nil or changes.disabled ~= nil then
            syncEnabled(self)
        end
    end
    for name, fn in pairs(methods) do
        switch[name] = fn
    end

    switch:SetScript("OnEnter", function(self)
        if not isDisabled(self) then
            Widget.SetState(self, "hover", true)
        end
    end)
    switch:SetScript("OnLeave", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
    end)
    -- A hide can come before OnMouseUp or OnLeave (Escape mid-press); clear both, as IconButton does.
    -- A slide cut short by the hide ends at its target, so a reopen shows the thumb in place.
    switch:SetScript("OnHide", function(self)
        finishSlide(self.vcl)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
    end)
    switch:SetScript("OnMouseDown", function(self)
        if not isDisabled(self) then
            Widget.SetState(self, "pressed", true)
        end
    end)
    switch:SetScript("OnMouseUp", function(self)
        Widget.SetState(self, "pressed", false)
    end)
    switch:SetScript("OnClick", function(self)
        if isDisabled(self) then
            return
        end
        local checked = not self.vcl.props.checked
        self.vcl.props.checked = checked
        -- The repaint syncChecked starts slides the thumb, unless forceStates holds it in place.
        self.vcl.slideNext = true
        syncChecked(self)
        self.vcl.slideNext = nil
        ns.Commands.Invoke(self.vcl.props.onCheckedChange, self, { checked = checked })
    end)

    checkBehaviour(switch)
    syncChecked(switch)
    syncEnabled(switch)
    Widget.Refresh(switch)
    return switch
end
