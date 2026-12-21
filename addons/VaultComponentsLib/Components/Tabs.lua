-- Tabs: a row or column of choices with one selected (shadcn's TabsList and TabsTrigger), since
-- contract 0.7. Tabs draws the list only; the caller shows the content for the selected value.
--
--   VCL.Tabs(parent, {
--       items = { { value = "a", label = "General" }, { heading = "More" }, { value = "b", label = "Bags" } },
--       value = "a",                                   -- default: the first enabled item
--       orientation = "horizontal" | "vertical",
--       variant = "segmented" | "nav",
--       size = "sm" | "md",
--       width = 300, itemWidth = 80,                   -- optional (see the contract)
--       disabled = false,
--       marked = nil,                                  -- since 0.8: the marked value (SetMarked)
--       selectedGradient = { { "$primary", 0 }, { "#000000", 1 } }, -- since 0.8: behind the selected item
--       selectedForeground = nil,                      -- since 0.8: its label color (default: chosen)
--       onValueChange = function(tabs, details) end,   -- details = { value, previous }
--   })
--
-- The widget owns its value: a player's click changes props.value, then calls back. SetValue,
-- SetItems and SetProps never call back. Each choice is a TabsTrigger widget (its own component
-- name, so styles restyle it), kept in a pool and reused by SetItems; tabs.vcl.triggers lists the
-- ones in use, in item order. Headings (vertical lists only) are pooled font strings.
--
-- Since contract 0.8 a framed list (Base's segmented list) lays its triggers out inside the
-- frame: the inset is the root's `inset` plus the frame's width (Paint.FrameWidth). A trigger's
-- `indicator` part ({ color, thickness }, Base's selected nav trigger) is a bar on its leading
-- edge: the left edge of a vertical list's trigger, 6 units in from top and bottom; the bottom
-- edge of a horizontal one, in by its paddingX.
--
-- Since contract 0.8, sub-items and the mark (the window's section links):
-- - An item's `indent` (1 = one level in, default 0; above 1 is 1; not a number is reported and
--   is 0) goes to its trigger as the `indent` prop, in vertical lists only (a horizontal list
--   gives every trigger 0). The layout moves a trigger in by its root part's `indent` (a space
--   token) and narrows it by the same.
-- - Tabs:SetMarked(value) marks one item, a second, quieter selection independent of the value.
--   The marked trigger gets `marked = true` (the others false) as a prop, so recipes style it
--   with `when = { marked = true }`. The mark is props.marked; it never calls back.
--
-- Since contract 0.8, a gradient behind the selected item (the window's sidebar):
-- - `selectedGradient`, a list of { color, position } (VCL.Separator's stops), fills the selected
--   trigger left to right, under its label, in place of the recipe's selected fill and its
--   indicator (the trigger's root part gets the gradient as its `gradient`, so its mask rounds it
--   and Paint draws it). Any variant and orientation. false or nil: today's look.
-- - The label: `selectedForeground` (a color reference) when given, used as it is; else
--   VCL.ReadableGradient chooses white or a near-black that reads 4.5:1 on every point of the
--   gradient, and darkens the gradient's stops in OKLCH until white does when neither reads. The
--   choice is made once per stops list and token set (mode, palette, style).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style, Widget, Paint = ns.Style, ns.Widget, ns.Paint
local max, min = math.max, math.min

local VERTICAL_WIDTH = 160
local HEADING_HEIGHT = 24
-- How far a vertical trigger's indicator stops short of its top and bottom.
local INDICATOR_INSET = 6

local function isDisabled(tabs)
    local state = tabs.vcl
    return state.props.disabled == true or state.blocked == true
end

local function isVertical(tabs)
    return tabs.vcl.props.orientation == "vertical"
end

-- A trigger can be clicked when neither its item nor the whole list is disabled.
local function triggerEnabled(trigger)
    local item = trigger.vcl.item
    return not isDisabled(trigger.vcl.tabs) and not (item and item.disabled == true)
end

-- The trigger's indent level for its item: 0 or 1, and 0 in a horizontal list. Reports a value that
-- is not a number (once per build, with the item's index).
local function indentOf(tabs, item, index)
    local raw = item.indent
    if raw == nil then
        return 0
    end
    local n = ns.Secrets.Number(raw)
    if type(n) ~= "number" then
        ns.Report("VCL.Tabs: item " .. index .. " indent must be a number")
        return 0
    end
    if not isVertical(tabs) or n < 1 then
        return 0
    end
    return 1
end

-- Copies the mark onto each trigger's `marked` prop. A change clears that trigger's cache; the
-- caller repaints.
local function syncMarks(tabs)
    local marked = tabs.vcl.props.marked
    for _, trigger in ipairs(tabs.vcl.triggers) do
        local on = marked ~= nil and trigger.vcl.item.value == marked
        if trigger.vcl.props.marked ~= on then
            trigger.vcl.props.marked = on
            trigger.vcl.cache = {}
        end
    end
end

-- Enables or disables each trigger. A disabled item shows the trigger's disabled state; a disabled
-- list dims through its own root (the triggers inherit its alpha), so the two never dim twice.
local function syncTriggers(tabs)
    for _, trigger in ipairs(tabs.vcl.triggers) do
        local enabled = triggerEnabled(trigger)
        trigger:SetEnabled(enabled)
        if not enabled then
            Widget.SetState(trigger, "hover", false)
            Widget.SetState(trigger, "pressed", false)
        end
        Widget.SetState(trigger, "disabled", trigger.vcl.item.disabled == true)
        Widget.SetState(trigger, "selected", trigger.vcl.item.value == tabs.vcl.props.value)
    end
end

local function syncEnabled(tabs)
    Widget.SetState(tabs, "disabled", isDisabled(tabs))
    syncTriggers(tabs)
end

-- Checks onValueChange as Button checks onClick (ADR-0008): a wrong value is reported and leaves the
-- list disabled; a command nobody has registered yet leaves it disabled until it is registered.
-- Reports a selectedGradient that is not a list of { color, position } (since contract 0.8).
local function checkGradient(props)
    local stops = props.selectedGradient
    if stops ~= nil and stops ~= false and not ns.GradientStops(stops) then
        ns.Report("VCL.Tabs: selectedGradient must be a list of { color, position } (positions 0 to 1)")
    end
end

local function checkBehaviour(tabs)
    local state = tabs.vcl
    local prop = state.props.onValueChange
    local kind, reason = ns.Commands.Kind(prop)
    state.blocked = nil
    if prop ~= nil and not kind then
        state.blocked = true
        ns.Report("VCL.Tabs: onValueChange " .. reason)
    elseif kind == "command" and not ns.Commands.Has(prop.command) then
        state.blocked = true
        ns.Commands.Watch(prop.command, function()
            if tabs.vcl.props.onValueChange == prop then
                tabs.vcl.blocked = nil
                syncEnabled(tabs)
            end
        end)
    end
end

-- True when a choice in use (not a heading) has this value.
local function hasValue(tabs, value)
    if value == nil then
        return false
    end
    for _, trigger in ipairs(tabs.vcl.triggers) do
        if trigger.vcl.item.value == value then
            return true
        end
    end
    return false
end

local function firstEnabled(tabs)
    for _, trigger in ipairs(tabs.vcl.triggers) do
        if trigger.vcl.item.disabled ~= true then
            return trigger.vcl.item.value
        end
    end
    return nil
end

-- Keeps props.value when an item has it, else picks the first enabled item. Drops a mark no item
-- has (since contract 0.8). No callback.
local function settleValue(tabs)
    local props = tabs.vcl.props
    if not hasValue(tabs, props.value) then
        props.value = firstEnabled(tabs)
    end
    -- A secret mark cannot be compared, so it is dropped like an unknown one (ADR-0016).
    if ns.Secrets.IsSecret(props.marked) or (props.marked ~= nil and not hasValue(tabs, props.marked)) then
        props.marked = nil
    end
    syncMarks(tabs)
end

-- The indicator bar (since contract 0.8): a texture on the trigger, created on first use, at
-- ARTWORK so it sits over the trigger's fill. Hidden when the part is missing, its color does not
-- resolve or its thickness is 0.
local function paintIndicator(trigger, part, tokens, paddingX)
    local state = trigger.vcl
    local bar = state.indicator
    if type(part) ~= "table" then
        if bar then
            bar:Hide()
        end
        return
    end
    local thickness = Paint.FrameWidth(trigger, tokens, part.thickness or "DEFAULT")
    local r, g, b, a = ns.Color.Resolve(part.color or "$primary", tokens)
    if thickness <= 0 or not r then
        if bar then
            bar:Hide()
        end
        return
    end
    if not bar then
        bar = trigger:CreateTexture(nil, "ARTWORK")
        state.indicator = bar
    end
    bar:SetColorTexture(r, g, b, a)
    bar:ClearAllPoints()
    if state.props.orientation == "vertical" then
        bar:SetPoint("TOPLEFT", trigger, "TOPLEFT", 0, -INDICATOR_INSET)
        bar:SetPoint("BOTTOMLEFT", trigger, "BOTTOMLEFT", 0, INDICATOR_INSET)
        bar:SetWidth(thickness)
    else
        bar:SetPoint("BOTTOMLEFT", trigger, "BOTTOMLEFT", paddingX, 0)
        bar:SetPoint("BOTTOMRIGHT", trigger, "BOTTOMRIGHT", -paddingX, 0)
        bar:SetHeight(thickness)
    end
    bar:Show()
end

-- The selected gradient for a trigger's list and tokens (since contract 0.8): { ref, fg } with a
-- gradient reference for the box and the label color, or nil when the list has none or its stops
-- do not resolve. Cached per stops list, foreground and token set, so the gradient model (cached
-- by Gradient.Resolve on the reference) stays the same and the canvas skips unchanged paints.
local function selectedPaint(tabs, tokens)
    local props = tabs.vcl.props
    local stops = props.selectedGradient
    if type(stops) ~= "table" then
        return nil
    end
    local fgRef = props.selectedForeground
    local cache = tabs.vcl.selectedCache
    if not cache or cache.stops ~= stops or cache.fgRef ~= fgRef then
        cache = { stops = stops, fgRef = fgRef, byTokens = setmetatable({}, { __mode = "k" }) }
        tabs.vcl.selectedCache = cache
    end
    local entry = cache.byTokens[tokens]
    if entry == nil then
        entry = false
        local fr, fg, fb
        if fgRef ~= nil then
            fr, fg, fb = ns.Color.Resolve(fgRef, tokens)
        end
        local result
        if fr then
            -- The caller's color: the stops are drawn as given.
            result = ns.ReadableGradient(stops, tokens, 0)
        else
            result = ns.ReadableGradient(stops, tokens)
            if result then
                fr, fg, fb = result.foreground[1], result.foreground[2], result.foreground[3]
            end
        end
        if result then
            local list = {}
            for i, st in ipairs(result.stops) do
                list[i] = { color = { st[1], st[2], st[3], st[4] }, pos = st[5] }
            end
            entry = { ref = { kind = "linear", angle = 90, stops = list }, fg = { fr, fg, fb } }
        end
        cache.byTokens[tokens] = entry
    end
    return entry or nil
end

-- A copy of a resolved root part with the selected gradient as its fill (the resolved part is
-- cached and shared, so it is never changed in place).
local function withGradient(root, ref)
    local out = {}
    for k, v in pairs(root) do
        out[k] = v
    end
    out.gradient = ref
    return out
end

-- Paints one trigger: its box, height and label. Its width is the list's to set (layout); the
-- trigger records its natural width (label plus padding) for that.
local function applyTrigger(trigger, resolved)
    local state = trigger.vcl
    local tokens = resolved.tokens
    local root = resolved.parts.root or {}
    -- The selected gradient (since contract 0.8) replaces the selected fill and the indicator.
    local gradient = trigger:HasState("selected") and selectedPaint(state.tabs, tokens) or nil
    if gradient then
        root = withGradient(root, gradient.ref)
    end
    Paint.ApplyBox(state.box, root, tokens)
    trigger:SetHeight(Style.Scale(tokens, "size", root.height) or 26)
    local paddingX = Style.Scale(tokens, "space", root.paddingX) or 0
    state.paddingX = paddingX
    state.indentX = Style.Scale(tokens, "space", root.indent) or 0

    local label = state.label
    -- Measured with its left anchor only: anchored to both sides, the label would be as wide as
    -- the trigger, whose width comes from this measurement, and GetStringWidth would give the
    -- clipped width (a new trigger could never grow past its padding). The right anchor is set
    -- after measuring, so a label longer than its trigger is cut off.
    label:ClearAllPoints()
    label:SetPoint("LEFT", trigger, "LEFT", paddingX, 0)
    local labelPart = resolved.parts.label
    local textWidth = 0
    if labelPart then
        Paint.ApplyText(label, labelPart, tokens, root.fg)
        label:Show()
        if ns.Secrets.CanMeasure(label) then
            textWidth = label:GetStringWidth()
        end
    else
        label:Hide()
    end
    label:SetPoint("RIGHT", trigger, "RIGHT", -paddingX, 0)
    state.naturalWidth = textWidth + 2 * paddingX
    if gradient then
        label:SetTextColor(gradient.fg[1], gradient.fg[2], gradient.fg[3], 1)
        paintIndicator(trigger, nil, tokens, paddingX)
    else
        paintIndicator(trigger, resolved.parts.indicator, tokens, paddingX)
    end
    -- A gradient canvas drawn before the list gave the trigger its width waits for one: the list
    -- paints the trigger again after its layout.
    local canvas = state.box.gradientCanvas
    state.gradientWaits = gradient ~= nil and canvas ~= nil and canvas.size == nil or nil
end

local function onTriggerClick(trigger)
    if not triggerEnabled(trigger) then
        return
    end
    local tabs = trigger.vcl.tabs
    local props = tabs.vcl.props
    local value = trigger.vcl.item.value
    if value == props.value then
        return
    end
    local previous = props.value
    props.value = value
    syncTriggers(tabs)
    ns.Commands.Invoke(props.onValueChange, tabs, { value = value, previous = previous })
end

local function newTrigger(tabs)
    local trigger = CreateFrame("Button", nil, tabs)
    local state = Widget.Init(trigger, "TabsTrigger", {}, applyTrigger)
    state.tabs = tabs
    state.box = Paint.Box(trigger)
    -- A template gives the label a font before Paint applies the recipe's ("Font not set").
    state.label = trigger:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    state.label:SetWordWrap(false)
    trigger:SetScript("OnEnter", function(self)
        if triggerEnabled(self) then
            Widget.SetState(self, "hover", true)
        end
    end)
    trigger:SetScript("OnLeave", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
    end)
    -- A hide can come before OnMouseUp or OnLeave: closing the window, or buildItems hiding a
    -- pooled trigger it later reuses for another item. Clear both, as IconButton does.
    trigger:SetScript("OnHide", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
    end)
    trigger:SetScript("OnMouseDown", function(self)
        if triggerEnabled(self) then
            Widget.SetState(self, "pressed", true)
        end
    end)
    trigger:SetScript("OnMouseUp", function(self)
        Widget.SetState(self, "pressed", false)
    end)
    trigger:SetScript("OnClick", onTriggerClick)
    return trigger
end

-- Copies the props a trigger takes from its list and item. Set field by field (SetProps cannot
-- clear a field), then the cache is cleared so the next paint resolves again. `marked` is
-- syncMarks's.
local function syncTriggerProps(tabs, trigger, indent)
    local from, to = tabs.vcl.props, trigger.vcl.props
    to.variant = from.variant
    to.size = from.size
    to.orientation = from.orientation
    to.host = from.host
    if indent ~= nil then
        to.indent = indent
    end
    if to.marked == nil then
        to.marked = false
    end
    trigger.vcl.cache = {}
end

-- Builds the triggers and headings for props.items, reusing pooled ones.
local function buildItems(tabs)
    local state = tabs.vcl
    local items = state.props.items
    if type(items) ~= "table" then
        if items ~= nil then
            ns.Report("VCL.Tabs: items must be a list")
        end
        items = {}
    end
    for _, trigger in ipairs(state.triggers) do
        trigger:Hide()
        trigger.vcl.item = nil
    end
    for _, heading in ipairs(state.headings) do
        heading:Hide()
    end
    state.triggers, state.headings, state.order = {}, {}, {}
    local vertical = isVertical(tabs)
    for index, item in ipairs(items) do
        if type(item) ~= "table" then
            ns.Report("VCL.Tabs: item " .. index .. " must be a table")
        elseif ns.Secrets.IsSecret(item.heading) or item.heading ~= nil then
            if vertical then
                local n = #state.headings + 1
                local heading = state.headingPool[n]
                if not heading then
                    heading = tabs:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
                    heading:SetWordWrap(false)
                    state.headingPool[n] = heading
                end
                ns.Secrets.ShowText(heading, item.heading)
                heading:Show()
                state.headings[n] = heading
                state.order[#state.order + 1] = heading
            end
        elseif ns.Secrets.String(item.value) == nil then
            -- Values are compared, so a secret one is refused like a missing one (ADR-0016).
            ns.Report("VCL.Tabs: item " .. index .. " needs a string value or a heading")
        else
            local n = #state.triggers + 1
            local trigger = state.pool[n]
            if not trigger then
                trigger = newTrigger(tabs)
                state.pool[n] = trigger
            end
            trigger.vcl.item = item
            syncTriggerProps(tabs, trigger, indentOf(tabs, item, index))
            local label = item.label
            if not ns.Secrets.IsSecret(label) and label == nil then
                label = item.value
            end
            ns.Secrets.ShowText(trigger.vcl.label, label)
            trigger:Show()
            state.triggers[n] = trigger
            state.order[#state.order + 1] = trigger
        end
    end
    settleValue(tabs)
    syncTriggers(tabs)
end

local function layoutHorizontal(tabs, inset, gap)
    local state, props = tabs.vcl, tabs.vcl.props
    local triggers = state.triggers
    local n = #triggers
    local height = 0
    for _, trigger in ipairs(triggers) do
        height = max(height, trigger:GetHeight())
    end
    local shared
    if props.width and n > 0 then
        shared = max(0, (props.width - 2 * inset - gap * (n - 1)) / n)
    end
    local x = inset
    for i, trigger in ipairs(triggers) do
        local width = shared or props.itemWidth or trigger.vcl.naturalWidth or 0
        trigger:SetWidth(width)
        trigger:ClearAllPoints()
        trigger:SetPoint("TOPLEFT", tabs, "TOPLEFT", x, -inset)
        x = x + width
        if i < n then
            x = x + gap
        end
    end
    tabs:SetWidth(props.width or (x + inset))
    tabs:SetHeight(height + 2 * inset)
end

local function layoutVertical(tabs, inset, gap, headingPart, tokens)
    local state, props = tabs.vcl, tabs.vcl.props
    local width = props.width or VERTICAL_WIDTH
    local inner = max(0, width - 2 * inset)
    -- Headings line up with the top-level triggers' label padding (a sub-item's is its own).
    local first = state.triggers[1]
    for _, trigger in ipairs(state.triggers) do
        if (trigger.vcl.props.indent or 0) == 0 then
            first = trigger
            break
        end
    end
    local paddingX = first and first.vcl.paddingX or 0
    local y = inset
    for i, entry in ipairs(state.order) do
        if entry.vcl then
            -- A sub-item (since contract 0.8) moves in by its indent and narrows by the same.
            local indentX = min(entry.vcl.indentX or 0, inner)
            entry:SetWidth(inner - indentX)
            entry:ClearAllPoints()
            entry:SetPoint("TOPLEFT", tabs, "TOPLEFT", inset + indentX, -y)
            y = y + entry:GetHeight()
        else
            if headingPart then
                Paint.ApplyText(entry, headingPart, tokens)
                entry:Show()
            else
                entry:Hide()
            end
            entry:ClearAllPoints()
            entry:SetPoint("TOPLEFT", tabs, "TOPLEFT", inset + paddingX, -y)
            entry:SetWidth(max(0, inner - 2 * paddingX))
            entry:SetHeight(HEADING_HEIGHT)
            y = y + HEADING_HEIGHT
        end
        if i < #state.order then
            y = y + gap
        end
    end
    tabs:SetWidth(width)
    tabs:SetHeight(y + inset)
end

local function apply(tabs, resolved)
    local state = tabs.vcl
    local tokens = resolved.tokens
    local root = resolved.parts.root or {}
    Paint.ApplyBox(state.box, root, tokens)
    -- A framed list keeps its triggers inside the frame.
    local inset = (Style.Scale(tokens, "space", root.inset) or 0) + (state.box.frameWidth or 0)
    local gap = Style.Scale(tokens, "space", root.gap) or 0
    -- Triggers first: the layout reads their heights and natural widths.
    for _, trigger in ipairs(state.triggers) do
        Widget.Refresh(trigger)
    end
    if isVertical(tabs) then
        layoutVertical(tabs, inset, gap, resolved.parts.heading, tokens)
    else
        layoutHorizontal(tabs, inset, gap)
    end
    -- Now that the triggers have their sizes, a selected gradient that could not be measured
    -- before is drawn (since contract 0.8).
    for _, trigger in ipairs(state.triggers) do
        if trigger.vcl.gradientWaits then
            Widget.Refresh(trigger)
        end
    end
end

local methods = {}

--- Selects a value without running onValueChange. A value no item has is ignored.
function methods:SetValue(value)
    if hasValue(self, value) then
        self.vcl.props.value = value
        syncTriggers(self)
    end
end

function methods:GetValue()
    return self.vcl.props.value
end

--- Replaces the items, keeping the value when it is still there. No callback.
function methods:SetItems(items)
    self.vcl.props.items = items
    buildItems(self)
    Widget.Refresh(self)
end

function methods:SetDisabled(disabled)
    self.vcl.props.disabled = disabled and true or false
    syncEnabled(self)
end

function methods:IsDisabled()
    return isDisabled(self)
end

function methods:SetOnValueChange(action)
    self.vcl.props.onValueChange = action
    checkBehaviour(self)
    syncEnabled(self)
end

--- Marks one item, or clears the mark with nil (since contract 0.8). A value no item has is
--- ignored. Never calls back.
function methods:SetMarked(value)
    local props = self.vcl.props
    if ns.Secrets.IsSecret(value) or (value ~= nil and not hasValue(self, value)) then
        return
    end
    if props.marked == value then
        return
    end
    props.marked = value
    syncMarks(self)
    Widget.Refresh(self)
end

function methods:GetMarked()
    return self.vcl.props.marked
end

--- Creates a Tabs widget. See the header comment for props.
function VCL.Tabs(parent, props)
    props = props or {}
    local tabs = CreateFrame("Frame", nil, parent)
    local state = Widget.Init(tabs, "Tabs", props, apply)
    state.box = Paint.Box(tabs)
    state.pool, state.triggers = {}, {}
    state.headingPool, state.headings, state.order = {}, {}, {}
    state.onProps = function(self, changes)
        if changes.onValueChange ~= nil then
            checkBehaviour(self)
        end
        if changes.items ~= nil or changes.orientation ~= nil then
            buildItems(self)
        elseif changes.variant ~= nil or changes.size ~= nil or changes.host ~= nil then
            for _, trigger in ipairs(self.vcl.triggers) do
                syncTriggerProps(self, trigger)
            end
        end
        if changes.value ~= nil or ns.Secrets.IsSecret(changes.marked) or changes.marked ~= nil then
            settleValue(self)
        end
        if changes.selectedGradient ~= nil or changes.selectedForeground ~= nil then
            checkGradient(self.vcl.props)
            -- The triggers' cached looks do not know the list's gradient: paint them again.
            for _, trigger in ipairs(self.vcl.triggers) do
                trigger.vcl.cache = {}
            end
        end
        syncEnabled(self)
    end
    for name, fn in pairs(methods) do
        tabs[name] = fn
    end

    checkBehaviour(tabs)
    checkGradient(props)
    buildItems(tabs)
    syncEnabled(tabs)
    Widget.Refresh(tabs)
    return tabs
end
