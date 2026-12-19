-- Input: a one-line text field (since contract 0.7).
--
--   VCL.Input(parent, {
--       value = "",                                    -- the current text (it owns it)
--       placeholder = "Search",                        -- shown while the field is empty
--       width = 160,
--       size = "sm" | "md",                            -- heights 26 or 32
--       maxLetters = 64,
--       disabled = false,
--       invalid = false,                               -- draws the field as wrong
--       selectOnFocus = true,                          -- selects all text on focus
--       onValueChange = function(input, details) end,  -- each change the player types
--       onSubmit = function(input, details) end,       -- Enter
--   })
--
-- The field owns `value`: when the player types, it stores the text in the props table, then calls
-- onValueChange with { value = <string> }. SetValue and SetProps change it with no callback. These
-- are not React-style controlled props: to refuse a change, set the old value back in the callback.
--
-- The root is our EditBox and the root box (Paint.Box): Paint.ApplyText paints its text and leaves
-- its alpha to the box. Since contract 0.8 the root has a frame (ADR-0057), and the text and the
-- placeholder sit paddingX plus the frame's width (Paint.FrameWidth) in from each side. It gets
-- a font (a first paint) before its first SetText. Escape and Tab clear the focus; Enter calls
-- onSubmit, then clears the focus.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style, Widget, Paint = ns.Style, ns.Widget, ns.Paint

local DEFAULT_WIDTH, DEFAULT_MAX_LETTERS = 160, 64
local BEHAVIOURS = { "onValueChange", "onSubmit" }

local function isDisabled(input)
    local state = input.vcl
    return state.props.disabled == true or next(state.blocked) ~= nil
end

local function syncEnabled(input)
    local disabled = isDisabled(input)
    if disabled then
        input:ClearFocus()
        input:Disable()
        Widget.SetState(input, "hover", false)
    else
        input:Enable()
    end
    Widget.SetState(input, "disabled", disabled)
end

-- Checks one behaviour prop. A wrong kind of value, or a command nobody has registered yet, leaves
-- the field disabled (ADR-0008). A command registered later enables it.
local function checkBehaviour(input, key)
    local state = input.vcl
    local prop = state.props[key]
    local kind, reason = ns.Commands.Kind(prop)
    state.blocked[key] = nil
    if prop ~= nil and not kind then
        state.blocked[key] = true
        ns.Report("VCL.Input: " .. key .. " " .. reason)
    elseif kind == "command" and not ns.Commands.Has(prop.command) then
        state.blocked[key] = true
        ns.Commands.Watch(prop.command, function()
            if input.vcl.props[key] == prop then
                input.vcl.blocked[key] = nil
                syncEnabled(input)
            end
        end)
    end
end

local function syncPlaceholder(input)
    local state = input.vcl
    local placeholder = state.props.placeholder
    -- The placeholder may be secret: never compare it with nil (ADR-0016, rule 8).
    local hasPlaceholder = ns.Secrets.IsSecret(placeholder) or placeholder ~= nil
    if state.painted and hasPlaceholder and input:GetText() == "" then
        ns.Secrets.ShowText(state.placeholder, placeholder)
        state.placeholder:Show()
    else
        state.placeholder:Hide()
    end
end

-- Sets the edit box's text without calling onValueChange. The stored value is what the field then
-- holds: the edit box cuts text longer than maxLetters, and GetValue and onSubmit must match it.
local function setText(input, text)
    local state = input.vcl
    state.quiet = true
    local ok, err = pcall(input.SetText, input, text)
    state.quiet = false
    if not ok then
        error(err, 0)
    end
    state.props.value = input:GetText()
    syncPlaceholder(input)
end

local function apply(input, resolved)
    local state = input.vcl
    local tokens, parts = resolved.tokens, resolved.parts
    local root = parts.root or {}
    input:SetSize(state.props.width or DEFAULT_WIDTH, Style.Scale(tokens, "size", root.height) or 32)
    Paint.ApplyBox(state.box, root, tokens)
    -- The text starts inside the frame (since contract 0.8): paddingX plus the frame's width.
    local paddingX = (Style.Scale(tokens, "space", root.paddingX) or 12) + (state.box.frameWidth or 0)
    input:SetTextInsets(paddingX, paddingX, 0, 0)

    Paint.ApplyText(input, parts.text or {}, tokens)
    local placeholder = state.placeholder
    Paint.ApplyText(placeholder, parts.placeholder or {}, tokens)
    placeholder:ClearAllPoints()
    placeholder:SetPoint("LEFT", input, "LEFT", paddingX, 0)
    placeholder:SetPoint("RIGHT", input, "RIGHT", -paddingX, 0)
    state.painted = true
    syncPlaceholder(input)
end

local methods = {}

--- Sets the text. Never calls onValueChange.
function methods:SetValue(text)
    setText(self, text or "")
end

function methods:GetValue()
    return self.vcl.props.value
end

function methods:SetInvalid(invalid)
    self.vcl.props.invalid = invalid and true or false
    Widget.SetState(self, "invalid", self.vcl.props.invalid)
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
    checkBehaviour(self, "onValueChange")
    syncEnabled(self)
end

function methods:SetOnSubmit(action)
    self.vcl.props.onSubmit = action
    checkBehaviour(self, "onSubmit")
    syncEnabled(self)
end

--- Creates an Input widget. See the header comment for props.
function VCL.Input(parent, props)
    props = props or {}
    if props.value == nil then
        props.value = ""
    end
    local input = CreateFrame("EditBox", nil, parent)
    local state = Widget.Init(input, "Input", props, apply)
    state.blocked = {}
    state.box = Paint.Box(input)
    state.placeholder = input:CreateFontString(nil, "OVERLAY")
    state.placeholder:SetWordWrap(false)
    state.placeholder:Hide()
    input:SetAutoFocus(false)
    input:SetMultiLine(false)
    input:SetMaxLetters(props.maxLetters or DEFAULT_MAX_LETTERS)

    state.onProps = function(self, changes)
        local behaviour = false
        for _, key in ipairs(BEHAVIOURS) do
            if changes[key] ~= nil then
                checkBehaviour(self, key)
                behaviour = true
            end
        end
        if changes.maxLetters ~= nil then
            self:SetMaxLetters(changes.maxLetters)
        end
        if changes.value ~= nil then
            setText(self, changes.value)
        elseif changes.maxLetters ~= nil then
            -- A lower limit can cut the text the field holds.
            setText(self, self.vcl.props.value)
        end
        if changes.invalid ~= nil then
            Widget.SetState(self, "invalid", changes.invalid == true)
        end
        if behaviour or changes.disabled ~= nil then
            syncEnabled(self)
        end
    end
    for name, fn in pairs(methods) do
        input[name] = fn
    end

    input:SetScript("OnTextChanged", function(self, userInput)
        syncPlaceholder(self)
        local st = self.vcl
        if not userInput or st.quiet then
            return
        end
        local text = self:GetText()
        st.props.value = text
        ns.Commands.Invoke(st.props.onValueChange, self, { value = text })
    end)
    input:SetScript("OnEnterPressed", function(self)
        if not isDisabled(self) then
            ns.Commands.Invoke(self.vcl.props.onSubmit, self, { value = self.vcl.props.value })
        end
        self:ClearFocus()
    end)
    input:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    input:SetScript("OnTabPressed", function(self)
        self:ClearFocus()
    end)
    input:SetScript("OnEditFocusGained", function(self)
        Widget.SetState(self, "focused", true)
        if self.vcl.props.selectOnFocus ~= false then
            self:HighlightText()
        end
    end)
    input:SetScript("OnEditFocusLost", function(self)
        Widget.SetState(self, "focused", false)
        self:HighlightText(0, 0)
    end)
    input:SetScript("OnEnter", function(self)
        if not isDisabled(self) then
            Widget.SetState(self, "hover", true)
        end
    end)
    input:SetScript("OnLeave", function(self)
        Widget.SetState(self, "hover", false)
    end)
    -- A hide can come before OnLeave; clear hover, as IconButton does.
    input:SetScript("OnHide", function(self)
        Widget.SetState(self, "hover", false)
    end)

    for _, key in ipairs(BEHAVIOURS) do
        checkBehaviour(input, key)
    end
    Widget.SetState(input, "invalid", props.invalid == true)
    syncEnabled(input)
    -- The first paint gives the edit box its font; only then may it take text.
    Widget.Refresh(input)
    setText(input, props.value)
    return input
end
