-- IconButton: a square button that shows an icon instead of a label (since contract 0.7).
--
--   VCL.IconButton(parent, {
--       icon = "x",                                    -- a VCL.IconName (VCL.IconNames())
--       label = "Close",                               -- what it does; the tooltip text
--       variant = any Button variant (ns.ButtonFace.VARIANTS),
--       size = "xs" | "sm" | "md" | "lg" | "xl",       -- squares of 22, 26, 32, 38, 44
--       disabled = false,
--       tooltip = true,                                -- shows label in GameTooltip on hover
--       onClick = function(button, details) end,       -- or { command = "owner.name", args = {...} }
--   })
--
-- The icon is drawn with line strokes (Core/Icons.lua) in the root's fg color, as Button's label
-- is. An unknown icon is reported; the button shows no icon and still works. A disabled button
-- still shows its tooltip (SetMotionScriptsWhileDisabled) but never takes the hover state.
-- GameTooltip is only called, never written to (ADR-0016).
--
-- Since contract 0.8 (ADR-0057) it has Button's faces (Core/ButtonFace.lua): the icon sits on the
-- content frame above the hover face and ripple, and the icon part's `brightness` dims its color
-- (pressed gradient variants).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Style, Widget, Paint, Icons, ButtonFace = ns.Style, ns.Widget, ns.Paint, ns.Icons, ns.ButtonFace

local ALLOWED = {
    variant = {},
    size = { xs = true, sm = true, md = true, lg = true, xl = true },
}
for _, name in ipairs(ButtonFace.VARIANTS) do
    ALLOWED.variant[name] = true
end

local function checkProps(changes)
    for key, allowed in pairs(ALLOWED) do
        local value = changes[key]
        if value ~= nil and not allowed[value] then
            ns.Report("VCL.IconButton: unknown " .. key .. " " .. tostring(value))
        end
    end
end

local function checkIcon(button)
    local name = button.vcl.props.icon
    if not Icons.STROKES[name] then
        ns.Report("VCL.IconButton: unknown icon " .. tostring(name))
    end
end

local function checkLabel(button)
    if type(button.vcl.props.label) ~= "string" then
        ns.Report("VCL.IconButton: label is required (a string; it is the tooltip text)")
    end
end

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

-- Checks onClick as Button does: a wrong kind of value, or a command nobody has registered yet,
-- leaves the button disabled (ADR-0008). A command registered later enables it.
local function checkBehaviour(button)
    local state = button.vcl
    local prop = state.props.onClick
    local kind, reason = ns.Commands.Kind(prop)
    state.blocked = nil
    if prop ~= nil and not kind then
        state.blocked = true
        ns.Report("VCL.IconButton: onClick " .. reason)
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

local hideTooltip

local function showTooltip(button)
    local state = button.vcl
    if state.props.tooltip == false or type(state.props.label) ~= "string" then
        -- A label taken away while this button's tooltip is open would leave the old text up.
        hideTooltip(button)
        return
    end
    GameTooltip:SetOwner(button, "ANCHOR_TOP")
    GameTooltip:SetText(state.props.label)
    GameTooltip:Show()
    state.tooltipShown = true
end

function hideTooltip(button)
    local state = button.vcl
    if not state.tooltipShown then
        return
    end
    state.tooltipShown = nil
    -- GameTooltip:IsOwned is a tooltip method the API docs leave out (Blizzard_MailFrame calls
    -- it): guarded, and when it cannot answer the tooltip is hidden as before.
    if type(GameTooltip.IsOwned) == "function" then
        local ok, owned = pcall(GameTooltip.IsOwned, GameTooltip, button)
        if ok and not owned then
            return
        end
    end
    GameTooltip:Hide()
end

local function apply(button, resolved)
    local state = button.vcl
    local tokens = resolved.tokens
    local root = resolved.parts.root or {}
    Paint.ApplyBox(state.box, root, tokens)
    ButtonFace.Apply(button, resolved)
    local size = Style.Scale(tokens, "size", root.height) or 32
    button:SetSize(size, size)
    local icon = resolved.parts.icon or {}
    local color = icon.color or root.fg
    local k = icon.brightness
    if type(k) == "number" and k > 0 and k ~= 1 then
        -- A dimmed copy of the color: Icons.Apply takes a color reference or an { r, g, b, a }.
        local r, g, b, a = ns.Color.Resolve(color or "$foreground", tokens)
        if r then
            color = { r * k, g * k, b * k, a }
        end
    end
    -- An unknown icon name hides the holder (Icons.Apply returns false).
    Icons.Apply(state.icon, state.props.icon, icon, tokens, color)
end

local methods = {}

--- Shows another icon. An unknown name is reported and shows no icon.
function methods:SetIcon(name)
    self.vcl.props.icon = name
    checkIcon(self)
    Widget.Refresh(self)
end

function methods:GetIcon()
    return self.vcl.props.icon
end

--- Sets what the button does: the tooltip text. An open tooltip of this button shows it at once.
function methods:SetLabel(text)
    self.vcl.props.label = text
    checkLabel(self)
    if self.vcl.tooltipShown then
        showTooltip(self)
    end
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

--- Creates an IconButton widget. See the header comment for props.
function VCL.IconButton(parent, props)
    props = props or {}
    local button = CreateFrame("Button", nil, parent)
    local state = Widget.Init(button, "IconButton", props, apply)
    state.box = Paint.Box(button)
    local face = ButtonFace.Attach(button, state)
    state.icon = Icons.Create(face.content)
    state.icon:SetPoint("CENTER", face.content, "CENTER")
    button:SetMotionScriptsWhileDisabled(true)
    state.onProps = function(self, changes)
        checkProps(changes)
        if changes.icon ~= nil then
            checkIcon(self)
        end
        -- A label may be secret: never compare it with nil (ADR-0016, rule 8).
        if ns.Secrets.IsSecret(changes.label) or changes.label ~= nil then
            checkLabel(self)
            if self.vcl.tooltipShown then
                showTooltip(self)
            end
        end
        if changes.tooltip == false then
            hideTooltip(self)
        end
        if changes.onClick ~= nil then
            checkBehaviour(self)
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
        showTooltip(self)
    end)
    button:SetScript("OnLeave", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
        ButtonFace.Press(self, false)
        hideTooltip(self)
    end)
    button:SetScript("OnHide", function(self)
        Widget.SetState(self, "hover", false)
        Widget.SetState(self, "pressed", false)
        ButtonFace.Press(self, false)
        hideTooltip(self)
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

    checkProps(props)
    checkIcon(button)
    checkLabel(button)
    checkBehaviour(button)
    syncEnabled(button)
    Widget.Refresh(button)
    return button
end
