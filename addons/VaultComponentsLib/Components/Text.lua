-- Text: a font string painted from the theme (since contract 0.7). Every label, caption and
-- heading in the VaultUI window.
--
--   VCL.Text(parent, {
--       text = "Accent",                               -- any value; secret text is shown, never measured
--       size = "xs" | "sm" | "base" | "lg" | "xl" | "2xl" | "3xl" | "4xl",
--       tone = "default" | "muted" | "destructive",
--       align = "left" | "center" | "right",
--       width = 240,                                   -- optional: wraps at this width
--       maxLines = 2,                                  -- with width only
--       layer = "ARTWORK",                             -- draw layer
--       disabled = false,                              -- dims the text
--   })
--
-- It is a font string, not a frame: it cannot take the mouse. Change the text with
-- SetProps({ text = ... }) or the font string's own SetText; a repaint never changes the text.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Widget, Paint = ns.Widget, ns.Paint

local ALLOWED = {
    size = { xs = true, sm = true, base = true, lg = true, xl = true, ["2xl"] = true, ["3xl"] = true, ["4xl"] = true },
    tone = { default = true, muted = true, destructive = true },
    align = { left = true, center = true, right = true },
}

local function checkProps(changes)
    for key, allowed in pairs(ALLOWED) do
        local value = changes[key]
        if value ~= nil and not allowed[value] then
            ns.Report("VCL.Text: unknown " .. key .. " " .. tostring(value))
        end
    end
    local maxLines = changes.maxLines
    if maxLines ~= nil and type(maxLines) ~= "number" then
        ns.Report("VCL.Text: maxLines must be a number")
    end
    local width = changes.width
    if width ~= nil and type(width) ~= "number" then
        ns.Report("VCL.Text: width must be a number")
    end
end

-- The text to show: a secret as it is (never compared or converted), "" for nil, a string or
-- number as it is, and any other value through tostring (SetText takes a cstring).
local function shown(text)
    if ns.Secrets.IsSecret(text) then
        return text
    end
    if text == nil then
        return ""
    end
    local kind = type(text)
    if kind == "string" or kind == "number" then
        return text
    end
    return tostring(text)
end

local function layout(fontString)
    local props = fontString.vcl.props
    local width = props.width
    if type(width) == "number" then
        fontString:SetWidth(width)
        fontString:SetWordWrap(true)
        if type(props.maxLines) == "number" then
            fontString:SetMaxLines(props.maxLines)
        else
            fontString:SetMaxLines(0)
        end
    else
        fontString:SetWordWrap(false)
    end
end

local function apply(fontString, resolved)
    Paint.ApplyText(fontString, resolved.parts.text or {}, resolved.tokens)
end

--- Creates a Text widget. See the header comment for props.
function VCL.Text(parent, props)
    props = props or {}
    -- A template gives the font string a font before Paint applies the recipe's: the client
    -- refuses SetText on a font string with no font ("Font not set"). ApplyText clears the
    -- template's shadow.
    local fontString = parent:CreateFontString(nil, props.layer or "ARTWORK", "GameFontHighlight")
    local state = Widget.Init(fontString, "Text", props, apply)
    state.onProps = function(self, changes)
        checkProps(changes)
        local text = changes.text
        if ns.Secrets.IsSecret(text) or text ~= nil then
            ns.Secrets.ShowText(self, shown(text))
        end
        if changes.width ~= nil or changes.maxLines ~= nil then
            layout(self)
        end
        if changes.layer ~= nil then
            self:SetDrawLayer(changes.layer)
        end
        if changes.disabled ~= nil then
            Widget.SetState(self, "disabled", self.vcl.props.disabled == true)
        end
    end
    checkProps(props)
    ns.Secrets.ShowText(fontString, shown(props.text))
    layout(fontString)
    if props.disabled == true then
        Widget.SetState(fontString, "disabled", true)
    end
    Widget.Refresh(fontString)
    return fontString
end
