-- Button: a clickable surface with a label (shadcn's Button).
--
--   VCL.Button(parent, {
--       label = "Bags",
--       variant = "default" | "secondary" | "tertiary" | "success" | "info" | "warning"
--               | "destructive" | "outline" | "outline-primary" | "outline-secondary"
--               | "outline-tertiary" | "outline-neutral" | "neutral" | "ghost" | "link",
--       size = "xs" | "sm" | "md" | "lg" | "xl",
--       disabled = false,
--       onClick = function(button, details) end,      -- or { command = "owner.name", args = {...} }
--       width = 120,                                   -- optional; otherwise label width + padding
--       radius = "lg", border = "thin",                -- host shape props (step 6)
--       parts = { label = { color = "$primary" } },    -- instance overrides (step 9)
--       host = "MyAddOn",                              -- picks the host's fallback style
--   })
--
-- Not a secure button: it cannot cast spells or use items in combat. That is VCL.SecureButton.
--
-- Since contract 0.8 (ADR-0057) the label sits on the face's content frame above the hover face
-- and the ripple (Core/ButtonFace.lua: hover face fade, press scale, ripple). The link variant's
-- `underline` part is a texture under the label, as wide as the label's text; a secret label is
-- never measured, so it gets no underline.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style, Widget, Paint, ButtonFace = ns.Style, ns.Widget, ns.Paint, ns.ButtonFace
local max = math.max

local function isDisabled(button)
    local state = button.vcl
    return state.props.disabled == true or state.blocked == true
end

local function syncEnabled(button)
    local disabled = isDisabled(button)
    button:SetEnabled(not disabled)
    if disabled then
        Widget.SetState(button, "hover", false)
        Widget.SetState(button, "pressed", false)
        ButtonFace.Press(button, false)
    end
    Widget.SetState(button, "disabled", disabled)
end

-- Checks onClick. A wrong kind of value, or a command nobody has registered yet, leaves the
-- button disabled (ADR-0008). A command registered later enables it.
local function checkBehaviour(button)
    local state = button.vcl
    local prop = state.props.onClick
    local kind, reason = ns.Commands.Kind(prop)
    state.blocked = nil
    if prop ~= nil and not kind then
        state.blocked = true
        ns.Report("VCL.Button: onClick " .. reason)
    elseif kind == "command" and not ns.Commands.Has(prop.command) then
        state.blocked = true
        ns.Commands.Watch(prop.command, function()
            if button.vcl.props.onClick == prop then
                button.vcl.blocked = nil
                syncEnabled(button)
            end
        end)
    end
end

-- The link underline: `offset` units below the label, as wide as its text, `thickness` a
-- borderWidth token (snapped by Paint.FrameWidth). Hidden without the part, without a shown
-- label, or when the label cannot be measured (secret text).
local function paintUnderline(state, part, tokens, fg)
    local line = state.underline
    local label = state.label
    local width = 0
    if type(part) == "table" and label:IsShown() and ns.Secrets.CanMeasure(label) then
        width = ns.Secrets.Number(label:GetStringWidth(), 0)
    end
    if width <= 0 then
        if line then
            line:Hide()
        end
        return
    end
    if not line then
        line = state.face.content:CreateTexture(nil, "ARTWORK")
        state.underline = line
    end
    local thickness = Paint.FrameWidth(line, tokens, part.thickness or "thin")
    local r, g, b, a = ns.Color.Resolve(part.color or fg or "$foreground", tokens)
    if thickness <= 0 or not r then
        line:Hide()
        return
    end
    local offset = Style.Scale(tokens, "space", part.offset) or 0
    line:ClearAllPoints()
    line:SetPoint("TOP", label, "BOTTOM", 0, -offset)
    line:SetSize(width, thickness)
    line:SetColorTexture(r, g, b, a)
    line:Show()
end

local function apply(button, resolved)
    local state = button.vcl
    local tokens = resolved.tokens
    local root = resolved.parts.root or {}
    Paint.ApplyBox(state.box, root, tokens)
    ButtonFace.Apply(button, resolved)
    button:SetHeight(Style.Scale(tokens, "size", root.height) or 32)

    local labelPart = resolved.parts.label
    if labelPart then
        Paint.ApplyText(state.label, labelPart, tokens, root.fg)
        state.label:Show()
    else
        state.label:Hide()
    end

    local width = state.props.width
    if not width then
        local paddingX = Style.Scale(tokens, "space", root.paddingX) or 12
        local textWidth = 0
        if labelPart and ns.Secrets.CanMeasure(state.label) then
            textWidth = state.label:GetStringWidth()
        end
        width = max(root.minWidth or 0, textWidth + 2 * paddingX)
    end
    button:SetWidth(width)
    paintUnderline(state, resolved.parts.underline, tokens, root.fg)
end

local methods = {}

--- Sets the label text. Secret text is shown but never measured: the button keeps its minWidth.
function methods:SetLabel(text)
    self.vcl.props.label = text
    ns.Secrets.ShowText(self.vcl.label, text)
    Widget.Refresh(self)
end

function methods:GetLabel()
    return self.vcl.props.label
end

function methods:SetDisabled(disabled)
    self.vcl.props.disabled = disabled and true or false
    syncEnabled(self)
end

function methods:IsDisabled()
    return isDisabled(self)
end

function methods:SetOnClick(onClick)
    self.vcl.props.onClick = onClick
    checkBehaviour(self)
    syncEnabled(self)
end

--- Creates a Button widget. See the header comment for props.
function VCL.Button(parent, props)
    props = props or {}
    local button = CreateFrame("Button", nil, parent)
    local state = Widget.Init(button, "Button", props, apply)
    state.box = Paint.Box(button)
    local face = ButtonFace.Attach(button, state)
    -- A template gives the label a font before Paint applies the recipe's: the client refuses
    -- SetText on a font string with no font ("Font not set").
    state.label = face.content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    state.label:SetPoint("CENTER", face.content, "CENTER")
    state.label:SetWordWrap(false)
    state.onProps = function(self, changes)
        if changes.onClick ~= nil then
            checkBehaviour(self)
        end
        -- A label may be secret: never compare it with nil (ADR-0016, rule 8).
        if ns.Secrets.IsSecret(changes.label) or changes.label ~= nil then
            ns.Secrets.ShowText(self.vcl.label, changes.label)
        end
        if changes.onClick ~= nil or changes.disabled ~= nil then
            syncEnabled(self)
        end
    end
    for name, fn in pairs(methods) do
        button[name] = fn
    end

    button:SetScript("OnEnter", function(self)
        if not isDisabled(self) then
            Widget.SetState(self, "hover", true)
        end
    end)
    button:SetScript("OnLeave", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
        ButtonFace.Press(self, false)
    end)
    button:SetScript("OnHide", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
        ButtonFace.Press(self, false)
    end)
    button:SetScript("OnMouseDown", function(self, mouseButton)
        if not isDisabled(self) then
            Widget.SetState(self, "pressed", true)
            ButtonFace.Press(self, true, mouseButton)
        end
    end)
    button:SetScript("OnMouseUp", function(self)
        Widget.SetState(self, "pressed", false)
        ButtonFace.Press(self, false)
    end)
    button:SetScript("OnClick", function(self, mouseButton)
        if isDisabled(self) then
            return
        end
        ns.Commands.Invoke(self.vcl.props.onClick, self, { button = mouseButton })
    end)

    if ns.Secrets.IsSecret(props.label) or props.label ~= nil then
        ns.Secrets.ShowText(state.label, props.label)
    end
    checkBehaviour(button)
    syncEnabled(button)
    Widget.Refresh(button)
    return button
end
