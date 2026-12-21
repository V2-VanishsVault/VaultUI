-- Small stand-ins for the parts of the WoW API our AddOns use, so their files load and run under
-- LuaJIT. They model behaviour we rely on (events, scripts, combat lockdown, secret values), not
-- the whole game. Calling a widget method the stubs lack is an error: add it here when the game
-- has it (check with `bun run api <name>`), so a typo in AddOn code fails a test instead of passing.
--
-- install(env, world) fills `env` (the AddOn's global table) and returns nothing. `world` is the
-- test-visible state: world.combat, world.errors, world.chat, world.timers, ...

local Stubs = {}

-- ---------------------------------------------------------------------------------------------
-- Secret values. A test secret is an object that refuses every operation the game refuses, so a
-- rule-8 violation (ADR-0016) fails the test. type() reports "table", not "string" or "number".
-- ---------------------------------------------------------------------------------------------

local SecretMT = {}
local function refuse(what)
    return function()
        error("secret value: " .. what .. " is not allowed", 2)
    end
end
SecretMT.__index = refuse("indexing")
SecretMT.__newindex = refuse("assignment")
SecretMT.__concat = refuse("concatenation")
SecretMT.__add = refuse("arithmetic")
SecretMT.__sub = refuse("arithmetic")
SecretMT.__mul = refuse("arithmetic")
SecretMT.__div = refuse("arithmetic")
SecretMT.__mod = refuse("arithmetic")
SecretMT.__pow = refuse("arithmetic")
SecretMT.__unm = refuse("arithmetic")
SecretMT.__len = refuse("length")
SecretMT.__lt = refuse("comparison")
SecretMT.__le = refuse("comparison")
SecretMT.__eq = refuse("comparison")
SecretMT.__call = refuse("calling")
SecretMT.__tostring = refuse("tostring")
SecretMT.__metatable = "secret"

local secretValues = setmetatable({}, { __mode = "k" })

--- A secret wrapping `value`. Tests read the value back with Stubs.reveal.
function Stubs.secret(value)
    local s = setmetatable({}, SecretMT)
    secretValues[s] = { value }
    return s
end

function Stubs.isSecret(value)
    return type(value) == "table" and secretValues[value] ~= nil
end

function Stubs.reveal(value)
    local box = secretValues[value]
    return box and box[1]
end

--- What C_StringUtil.EscapeDecimalNonPrintables does to control bytes: each one except \n, \r and
--- \t becomes a decimal escape such as \1 (StringUtilDocumentation.lua at the pin). Invalid UTF-8
--- is left alone here; no spec needs it.
function Stubs.escapeNonPrintables(text)
    return (
        string.gsub(text, "[%z\1-\8\11\12\14-\31\127]", function(byte)
            return "\\" .. string.byte(byte)
        end)
    )
end

-- ---------------------------------------------------------------------------------------------
-- Widgets
-- ---------------------------------------------------------------------------------------------

local Methods = {}

-- Where an anchor point sits on a rectangle, as fractions of its width and height from the
-- bottom-left corner.
local ANCHORS = {
    TOPLEFT = { 0, 1 },
    TOP = { 0.5, 1 },
    TOPRIGHT = { 1, 1 },
    LEFT = { 0, 0.5 },
    CENTER = { 0.5, 0.5 },
    RIGHT = { 1, 0.5 },
    BOTTOMLEFT = { 0, 0 },
    BOTTOM = { 0.5, 0 },
    BOTTOMRIGHT = { 1, 0 },
}

--- left, bottom, width, height of a region anchored by one point (or SetAllPoints) to UIParent,
--- in UIParent's coordinates; nil for anything else. SetPoint(point, x, y) and a nil relativeTo
--- anchor to the parent, as in the game; a string relativeTo names a global frame.
function Stubs.rectOf(region)
    local world = region._world
    local ui = world and world.globals and world.globals.UIParent
    local points = region._points
    if not ui or not points or #points ~= 1 then
        return nil
    end
    local p = points[1]
    local point, relativeTo, relativePoint, x, y = p[1], p[2], p[3], p[4], p[5]
    if type(relativeTo) == "number" then
        relativeTo, relativePoint, x, y = nil, nil, relativeTo, relativePoint
    end
    if type(relativeTo) == "string" then
        relativeTo = world.globals[relativeTo]
    end
    relativeTo = relativeTo or region._parent
    if relativeTo ~= ui then
        return nil
    end
    local uw, uh = ui:GetWidth(), ui:GetHeight()
    if point == "ALL" then
        return 0, 0, uw, uh
    end
    local own, other = ANCHORS[point], ANCHORS[relativePoint or point]
    if not own or not other then
        return nil
    end
    local w, h = region:GetWidth(), region:GetHeight()
    local ax, ay = other[1] * uw + (x or 0), other[2] * uh + (y or 0)
    return ax - own[1] * w, ay - own[2] * h, w, h
end

-- Secret aspects (Enum.SecretAspect bits) an object has gained, in object._aspects.
local ASPECTS = { Alpha = 128, VertexColor = 2048, BarValue = 16384 }

function Stubs.addAspect(object, name)
    object._aspects = bit.bor(object._aspects or 0, ASPECTS[name])
end

function Stubs.checkInterpolation(interpolation)
    assert(not Stubs.isSecret(interpolation), "secret value: the interpolation argument is never secret")
    assert(
        interpolation == nil or interpolation == 0 or interpolation == 1,
        "stub: unknown Enum.StatusBarInterpolation " .. tostring(interpolation)
    )
end

Methods.Region = {
    GetName = function(self)
        return self._name
    end,
    GetObjectType = function(self)
        return self._type
    end,
    IsObjectType = function(self, kind)
        return self._type == kind or (kind == "Frame" and self._isFrame) or false
    end,
    GetParent = function(self)
        return self._parent
    end,
    SetParent = function(self, parent)
        Stubs.adopt(self, parent)
    end,
    -- As the game does: OnShow and OnHide (scripts and HookScript hooks) run only when the call
    -- changes visibility, on the frame and on each descendant frame whose visibility it changes,
    -- parent first. Show on a frame whose parent is hidden runs nothing; showing the parent does.
    Show = function(self)
        if self._shown then
            return
        end
        self._shown = true
        if self:IsVisible() then
            Stubs.runVisibility(self, "OnShow")
        end
    end,
    Hide = function(self)
        if not self._shown then
            return
        end
        local visible = self:IsVisible()
        self._shown = false
        if visible then
            Stubs.runVisibility(self, "OnHide")
        end
    end,
    SetShown = function(self, shown)
        if shown then
            self:Show()
        else
            self:Hide()
        end
    end,
    IsShown = function(self)
        return self._shown
    end,
    IsVisible = function(self)
        if not self._shown then
            return false
        end
        return self._parent == nil or self._parent:IsVisible()
    end,
    -- As in the game, setting a point that is already set replaces it (LibDBIcon moves its buttons
    -- with SetPoint alone, no ClearAllPoints).
    SetPoint = function(self, point, relativeTo, relativePoint, x, y)
        self._points = self._points or {}
        for i, p in ipairs(self._points) do
            if p[1] == point then
                self._points[i] = { point, relativeTo, relativePoint, x, y }
                return
            end
        end
        table.insert(self._points, { point, relativeTo, relativePoint, x, y })
    end,
    ClearAllPoints = function(self)
        self._points = {}
    end,
    SetAllPoints = function(self, relativeTo)
        self._points = { { "ALL", relativeTo } }
    end,
    GetPoint = function(self, index)
        local p = self._points and self._points[index or 1]
        if p then
            return p[1], p[2], p[3], p[4], p[5]
        end
    end,
    GetNumPoints = function(self)
        return self._points and #self._points or 0
    end,
    SetSize = function(self, w, h)
        self._width, self._height = w, h
    end,
    SetWidth = function(self, w)
        self._width = w
    end,
    SetHeight = function(self, h)
        self._height = h
    end,
    -- A region with no size of its own and SetAllPoints(other) takes the other's size, as the game
    -- lays it out.
    GetWidth = function(self)
        local p = self._points and self._points[1]
        if self._width == nil and p and p[1] == "ALL" and p[2] then
            return p[2]:GetWidth()
        end
        return self._width or 0
    end,
    GetHeight = function(self)
        local p = self._points and self._points[1]
        if self._height == nil and p and p[1] == "ALL" and p[2] then
            return p[2]:GetHeight()
        end
        return self._height or 0
    end,
    GetSize = function(self)
        return self._width or 0, self._height or 0
    end,
    -- A secret alpha gives the region the secret aspect Alpha, as the game does
    -- (SecretArgumentsAddAspect); GetAlpha then returns the secret.
    SetAlpha = function(self, a)
        if Stubs.isSecret(a) then
            Stubs.addAspect(self, "Alpha")
        end
        self._alpha = a
    end,
    GetAlpha = function(self)
        return self._alpha or 1
    end,
    -- SetAlphaFromBoolean(value, alphaIfTrue, alphaIfFalse): the docs give the defaults as 255 and
    -- 0 (typed SingleColorValue; probe G5 asks whether the game reads 0..1 or 0..255). The stub
    -- stores the chosen number as given. A secret value makes the alpha a secret of the chosen
    -- number and adds the secret aspect Alpha. The last call is in self._alphaFromBoolean.
    SetAlphaFromBoolean = function(self, value, alphaIfTrue, alphaIfFalse)
        local ifTrue = alphaIfTrue == nil and 255 or alphaIfTrue
        local ifFalse = alphaIfFalse == nil and 0 or alphaIfFalse
        self._alphaFromBoolean = { value = value, ifTrue = ifTrue, ifFalse = ifFalse }
        if Stubs.isSecret(value) then
            local plain = Stubs.reveal(value)
            assert(type(plain) == "boolean", "stub SetAlphaFromBoolean: value must be a boolean")
            self._alpha = Stubs.secret(plain and ifTrue or ifFalse)
            Stubs.addAspect(self, "Alpha")
        else
            assert(type(value) == "boolean", "stub SetAlphaFromBoolean: value must be a boolean")
            self._alpha = value and ifTrue or ifFalse
        end
    end,
    -- FrameScriptObject:HasSecretAspect(aspect): refuses a secret argument (AllowedWhenUntainted).
    -- world.secretAspectAnswers = "secret" makes the answer itself a secret (the docs: secret while
    -- the object has the aspect ObjectSecrets).
    HasSecretAspect = function(self, aspect)
        assert(not Stubs.isSecret(aspect), "secret value: HasSecretAspect refuses secret arguments")
        assert(type(aspect) == "number", "stub HasSecretAspect: aspect must be an Enum.SecretAspect value")
        local has = bit.band(self._aspects or 0, aspect) ~= 0
        if self._world.secretAspectAnswers == "secret" then
            return Stubs.secret(has)
        end
        return has
    end,
    SetScale = function(self, s)
        self._scale = s
    end,
    GetScale = function(self)
        return self._scale or 1
    end,
    -- The scale times every parent's, as the client computes it.
    GetEffectiveScale = function(self)
        local scale = self._scale or 1
        local parent = self._parent
        local depth = 0
        while parent and depth < 64 do
            scale = scale * (parent._scale or 1)
            parent = parent._parent
            depth = depth + 1
        end
        return scale
    end,
    IsForbidden = function(self)
        return self._forbidden == true
    end,
    IsProtected = function(self)
        return self._protected == true, self._protected == true
    end,
    SetDrawLayer = function(self, layer, subLevel)
        self._layer = layer
        self._subLevel = subLevel
    end,
    GetDrawLayer = function(self)
        return self._layer or "ARTWORK", self._subLevel or 0
    end,
    IsAnchoringSecret = function()
        return false
    end,
    -- GetLeft, GetTop, GetRight, GetBottom and GetCenter: computed from the recorded points when
    -- the region has one point (or SetAllPoints) on UIParent, nil otherwise. UIParent's own
    -- bottom-left corner is (0, 0). Scale is not modelled.
    GetLeft = function(self)
        local l = Stubs.rectOf(self)
        return l
    end,
    GetBottom = function(self)
        local _, b = Stubs.rectOf(self)
        return b
    end,
    GetRight = function(self)
        local l, _, w = Stubs.rectOf(self)
        return l and l + w
    end,
    GetTop = function(self)
        local _, b, _, h = Stubs.rectOf(self)
        return b and b + h
    end,
    GetCenter = function(self)
        local l, b, w, h = Stubs.rectOf(self)
        if l then
            return l + w / 2, b + h / 2
        end
    end,
}

Methods.Texture = {
    -- SetTexture(path, wrapH, wrapV) records the path and the wrap modes; SetColorTexture clears the
    -- path, as a solid color replaces the file.
    SetTexture = function(self, texture, wrapH, wrapV)
        self._texture = texture
        self._atlas = nil
        self._wrap = { wrapH, wrapV }
        self._color = nil
        return true
    end,
    GetTexture = function(self)
        return self._texture
    end,
    SetColorTexture = function(self, r, g, b, a)
        self._color = { r, g, b, a or 1 }
        self._texture = nil
        self._gradient = nil
    end,
    SetVertexColor = function(self, r, g, b, a)
        self._vertex = { r, g, b, a or 1 }
        self._gradient = nil
    end,
    GetVertexColor = function(self)
        local c = self._vertex or { 1, 1, 1, 1 }
        return c[1], c[2], c[3], c[4]
    end,
    -- SetVertexOffset(vertexIndex 1..4, x, y): records the corner offsets (UPPER_LEFT_VERTEX 1,
    -- LOWER_LEFT 2, UPPER_RIGHT 3, LOWER_RIGHT 4).
    SetVertexOffset = function(self, index, x, y)
        assert(index >= 1 and index <= 4, "stub: SetVertexOffset index")
        self._vertexOffset = self._vertexOffset or {}
        self._vertexOffset[index] = { x, y }
    end,
    GetAtlas = function(self)
        return self._atlas
    end,
    GetDesaturation = function(self)
        return self._desaturation or 0
    end,
    SetTexCoord = function(self, ...)
        self._texCoord = { ... }
    end,
    SetAtlas = function(self, atlas)
        self._atlas = atlas
        self._texture = nil
    end,
    SetBlendMode = function(self, mode)
        assert(
            mode == "BLEND" or mode == "ADD" or mode == "MOD" or mode == "ALPHAKEY" or mode == "DISABLE",
            "stub: unknown blend mode " .. tostring(mode)
        )
        self._blend = mode
    end,
    GetBlendMode = function(self)
        return self._blend or "BLEND"
    end,
    -- SetGradient(orientation, minColor, maxColor): ColorMixin objects (CreateColor), two only.
    SetGradient = function(self, orientation, minColor, maxColor)
        assert(orientation == "HORIZONTAL" or orientation == "VERTICAL", "stub: SetGradient orientation")
        assert(type(minColor) == "table" and minColor.GetRGBA, "stub: SetGradient needs ColorMixin colors")
        assert(type(maxColor) == "table" and maxColor.GetRGBA, "stub: SetGradient needs ColorMixin colors")
        self._gradient = { orientation, { minColor:GetRGBA() }, { maxColor:GetRGBA() } }
    end,
    SetTextureSliceMargins = function(self, l, t, r, b)
        self._slice = { l, t, r, b }
    end,
    SetTextureSliceMode = function(self, mode)
        self._sliceMode = mode
    end,
    SetHorizTile = function(self, on)
        self._tileH = on
    end,
    SetVertTile = function(self, on)
        self._tileV = on
    end,
    SetDesaturated = function() end,
    SetDesaturation = function(self, v)
        self._desaturation = v
    end,
    SetRotation = function(self, radians)
        self._rotation = radians
    end,
    SetSnapToPixelGrid = function() end,
    SetTexelSnappingBias = function() end,
    AddMaskTexture = function(self, mask)
        self._masks = self._masks or {}
        table.insert(self._masks, mask)
    end,
    RemoveMaskTexture = function(self, mask)
        for i, m in ipairs(self._masks or {}) do
            if m == mask then
                table.remove(self._masks, i)
                return
            end
        end
    end,
    GetNumMaskTextures = function(self)
        return self._masks and #self._masks or 0
    end,
    GetMaskTexture = function(self, index)
        return self._masks and self._masks[index] or nil
    end,
    -- ClearTextureSlice: turns nine-slice drawing off, so the margins are forgotten.
    ClearTextureSlice = function(self)
        self._slice = nil
        self._sliceMode = nil
    end,
    -- Read-backs for VaultLab's shape probes. GetTexCoord and GetTextureSliceMargins stay out on
    -- purpose: other specs give single textures their own, and test the paths where they are missing.
    GetVertexOffset = function(self, index)
        local o = self._vertexOffset and self._vertexOffset[index]
        if o then
            return o[1], o[2]
        end
        return 0, 0
    end,
    GetRotation = function(self)
        return self._rotation or 0
    end,
    -- The snapping setters above record nothing, so these report the defaults.
    IsSnappingToPixelGrid = function()
        return false
    end,
    GetTexelSnappingBias = function()
        return 0
    end,
    GetTextureFilePath = function(self)
        return self._texture
    end,
    -- SetSVG(path): true unless a spec lists the path in world.unknownFiles.
    SetSVG = function(self, path)
        self._texture = path
        self._svg = path
        return not (self._world.unknownFiles and self._world.unknownFiles[path])
    end,
}

Methods.FontString = {
    -- The client refuses text until the font string has a font: from a template, SetFont or
    -- SetFontObject (seen on Forever 2026-12-18: "FontString:SetText(): Font not set").
    SetText = function(self, text)
        if not self._font and not self._fontObject and not self._template then
            error("FontString:SetText(): Font not set", 2)
        end
        self._text = text
    end,
    GetText = function(self)
        return self._text
    end,
    SetFormattedText = function(self, fmt, ...)
        if not self._font and not self._fontObject and not self._template then
            error("FontString:SetFormattedText(): Font not set", 2)
        end
        self._text = string.format(fmt, ...)
    end,
    -- world.fontResults[path] = false makes SetFont return false for that path, and "error" makes
    -- it raise; either way the font string keeps its old font. Which one the client does for a file
    -- it does not know is probe S4 (research 22).
    SetFont = function(self, font, size, flags)
        local results = self._world and self._world.fontResults
        local result = results and results[font]
        if result == "error" then
            error("FontString:SetFont(): could not load " .. tostring(font), 2)
        elseif result == false then
            return false
        end
        self._font = { font, size, flags }
        return true
    end,
    GetFont = function(self)
        local f = self._font or {}
        return f[1], f[2], f[3]
    end,
    SetFontObject = function(self, object)
        self._fontObject = object
    end,
    SetTextColor = function(self, r, g, b, a)
        self._textColor = { r, g, b, a or 1 }
    end,
    GetTextColor = function(self)
        local c = self._textColor or { 1, 1, 1, 1 }
        return c[1], c[2], c[3], c[4]
    end,
    SetJustifyH = function(self, j)
        self._justifyH = j
    end,
    SetJustifyV = function(self, j)
        self._justifyV = j
    end,
    SetWordWrap = function() end,
    SetNonSpaceWrap = function() end,
    SetMaxLines = function() end,
    SetSpacing = function(self, spacing)
        self._spacing = spacing
    end,
    GetSpacing = function(self)
        return self._spacing or 0
    end,
    SetShadowOffset = function(self, x, y)
        self._shadowOffset = { x, y }
    end,
    GetShadowOffset = function(self)
        local o = self._shadowOffset or { 0, 0 }
        return o[1], o[2]
    end,
    SetShadowColor = function(self, r, g, b, a)
        self._shadowColor = { r, g, b, a or 1 }
    end,
    GetShadowColor = function(self)
        local c = self._shadowColor or { 0, 0, 0, 0 }
        return c[1], c[2], c[3], c[4]
    end,
    GetStringWidth = function(self)
        if Stubs.isSecret(self._text) then
            error("secret value: measuring a FontString that shows a secret is not allowed", 2)
        end
        return #(tostring(self._text or "")) * 6
    end,
    GetStringHeight = function(self)
        if Stubs.isSecret(self._text) then
            error("secret value: measuring a FontString that shows a secret is not allowed", 2)
        end
        return 12
    end,
    IsAnchoringSecret = function(self)
        return Stubs.isSecret(self._text)
    end,
}

Methods.Frame = {
    SetScript = function(self, name, fn)
        self._scripts[name] = fn
        self._hooks[name] = nil
    end,
    GetScript = function(self, name)
        return self._scripts[name]
    end,
    HookScript = function(self, name, fn)
        self._hooks[name] = self._hooks[name] or {}
        table.insert(self._hooks[name], fn)
    end,
    HasScript = function()
        return true
    end,
    RegisterEvent = function(self, event)
        self._world.events[event] = self._world.events[event] or {}
        self._world.events[event][self] = true
        return true
    end,
    RegisterUnitEvent = function(self, event)
        return Methods.Frame.RegisterEvent(self, event)
    end,
    UnregisterEvent = function(self, event)
        if self._world.events[event] then
            self._world.events[event][self] = nil
        end
    end,
    UnregisterAllEvents = function(self)
        for _, frames in pairs(self._world.events) do
            frames[self] = nil
        end
    end,
    IsEventRegistered = function(self, event)
        return self._world.events[event] ~= nil and self._world.events[event][self] == true
    end,
    CreateTexture = function(self, name, layer)
        local t = Stubs.newObject(self._world, "Texture", name, self)
        t._layer = layer
        return t
    end,
    CreateMaskTexture = function(self, name, layer)
        local t = Stubs.newObject(self._world, "MaskTexture", name, self)
        t._layer = layer
        return t
    end,
    CreateFontString = function(self, name, layer, template)
        local f = Stubs.newObject(self._world, "FontString", name, self)
        f._layer = layer
        f._template = template
        -- The game's GameFont* templates draw a black shadow one pixel down and right
        -- (SystemFont_Shadow_* in Blizzard_Fonts_Shared at the pin).
        if type(template) == "string" and string.match(template, "^GameFont") then
            f._shadowOffset, f._shadowColor = { 1, -1 }, { 0, 0, 0, 1 }
        end
        return f
    end,
    CreateLine = function(self, name, layer, template, subLevel)
        local line = Stubs.newObject(self._world, "Line", name, self)
        line._layer = layer
        line._template = template
        line._subLevel = subLevel
        return line
    end,
    EnableMouse = function(self, on)
        self._mouse = on
    end,
    IsMouseEnabled = function(self)
        return self._mouse == true
    end,
    -- ScriptRegion:IsMouseOver: true when a spec set frame._mouseOver (the stubs have no pointer).
    IsMouseOver = function(self)
        return self._mouseOver == true
    end,
    EnableMouseWheel = function(self, on)
        self._mouseWheel = on
    end,
    IsMouseWheelEnabled = function(self)
        return self._mouseWheel == true
    end,
    -- The keyboard. Every call to the four methods is appended to self._keyboardLog as
    -- { method, value } (value: the argument, or what a getter returned; ignored = true when the
    -- game would ignore it). SetPropagateKeyboardInput in combat or under any restriction but
    -- Chat does nothing and appends "SetPropagateKeyboardInput" to world.restrictedCalls.
    EnableKeyboard = function(self, on)
        self._keyboard = on and true or false
        Stubs.logKeyboard(self, "EnableKeyboard", self._keyboard)
    end,
    IsKeyboardEnabled = function(self)
        local on = self._keyboard == true
        Stubs.logKeyboard(self, "IsKeyboardEnabled", on)
        return on
    end,
    SetPropagateKeyboardInput = function(self, on)
        local world = self._world
        if Stubs.keyboardRestricted(world) then
            table.insert(world.restrictedCalls, "SetPropagateKeyboardInput")
            Stubs.logKeyboard(self, "SetPropagateKeyboardInput", on and true or false, true)
            return
        end
        self._propagate = on and true or false
        Stubs.logKeyboard(self, "SetPropagateKeyboardInput", self._propagate)
    end,
    GetPropagateKeyboardInput = function(self)
        local on = self._propagate == true
        Stubs.logKeyboard(self, "GetPropagateKeyboardInput", on)
        return on
    end,
    SetMovable = function(self, on)
        self._movable = on
    end,
    IsMovable = function(self)
        return self._movable == true
    end,
    SetResizable = function() end,
    RegisterForDrag = function(self, ...)
        self._drag = { ... }
    end,
    SetClampedToScreen = function(self, on)
        self._clamped = on
    end,
    StartMoving = function(self)
        self._moving = true
    end,
    StopMovingOrSizing = function(self)
        self._moving = false
    end,
    SetUserPlaced = function() end,
    SetDontSavePosition = function() end,
    SetFrameStrata = function(self, strata)
        self._strata = strata
    end,
    GetFrameStrata = function(self)
        return self._strata or "MEDIUM"
    end,
    SetFrameLevel = function(self, level)
        self._level = level
    end,
    GetFrameLevel = function(self)
        return self._level or 1
    end,
    -- SetFixedFrameStrata and SetFixedFrameLevel: recorded in self._fixedStrata and self._fixedLevel.
    SetFixedFrameStrata = function(self, on)
        self._fixedStrata = on and true or false
    end,
    SetFixedFrameLevel = function(self, on)
        self._fixedLevel = on and true or false
    end,
    SetToplevel = function(self, on)
        self._toplevel = on and true or false
    end,
    IsToplevel = function(self)
        return self._toplevel == true
    end,
    Raise = function() end,
    Lower = function() end,
    SetID = function(self, id)
        self._id = id
    end,
    GetID = function(self)
        return self._id or 0
    end,
    SetAttribute = function(self, key, value)
        self._attributes[key] = value
    end,
    GetAttribute = function(self, key)
        return self._attributes[key]
    end,
    SetClipsChildren = function(self, on)
        self._clipsChildren = on and true or false
    end,
    SetHitRectInsets = function() end,
    GetChildren = function() end,
}

Methods.Button = {
    SetEnabled = function(self, on)
        self._enabled = on and true or false
    end,
    Enable = function(self)
        self._enabled = true
    end,
    Disable = function(self)
        self._enabled = false
    end,
    IsEnabled = function(self)
        return self._enabled ~= false
    end,
    RegisterForClicks = function(self, ...)
        self._clicks = { ... }
    end,
    Click = function(self, mouseButton)
        if self._enabled ~= false then
            Stubs.runScript(self, "OnClick", mouseButton or "LeftButton", false)
        end
    end,
    SetText = function(self, text)
        if Stubs.isSecret(text) then
            error("secret value: Button:SetText refuses secrets (use a FontString)", 2)
        end
        self._text = text
    end,
    GetText = function(self)
        return self._text
    end,
    SetNormalTexture = function() end,
    SetHighlightTexture = function() end,
    -- LockHighlight and UnlockHighlight: recorded in self._highlightLocked (LibDBIcon calls them
    -- while a button is dragged).
    LockHighlight = function(self)
        self._highlightLocked = true
    end,
    UnlockHighlight = function(self)
        self._highlightLocked = false
    end,
    SetPushedTexture = function() end,
    SetDisabledTexture = function() end,
    SetMotionScriptsWhileDisabled = function(self, on)
        self._motionWhileDisabled = on and true or false
    end,
}

-- SetValue(value, interpolation) and SetMinMaxValues(min, max, interpolation): a secret value
-- adds the secret aspect BarValue. The interpolation (an Enum.StatusBarInterpolation value, never
-- secret) is recorded in self._interpolation (SetValue) and self._minMaxInterpolation
-- (SetMinMaxValues).
Methods.StatusBar = {
    SetMinMaxValues = function(self, low, high, interpolation)
        if Stubs.isSecret(low) or Stubs.isSecret(high) then
            Stubs.addAspect(self, "BarValue")
        end
        Stubs.checkInterpolation(interpolation)
        self._min, self._max = low, high
        self._minMaxInterpolation = interpolation
    end,
    GetMinMaxValues = function(self)
        return self._min or 0, self._max or 0
    end,
    SetValue = function(self, value, interpolation)
        if Stubs.isSecret(value) then
            Stubs.addAspect(self, "BarValue")
        end
        Stubs.checkInterpolation(interpolation)
        self._value = value
        self._interpolation = interpolation
    end,
    GetValue = function(self)
        return self._value
    end,
    SetStatusBarTexture = function() end,
    SetStatusBarColor = function() end,
    SetOrientation = function() end,
}

-- EditBox: SetText fires OnTextChanged(self, false); Harness session:type fires it with true.
-- One EditBox has the focus at a time (world.focus); a change of focus fires OnEditFocusLost and
-- OnEditFocusGained.
Methods.EditBox = {
    SetText = function(self, text)
        self._text = text
        Stubs.runScript(self, "OnTextChanged", false)
    end,
    GetText = function(self)
        return self._text or ""
    end,
    -- HighlightText(start, stop): records the range in _highlight (nil, nil = all).
    HighlightText = function(self, start, stop)
        self._highlighted = true
        self._highlight = { start, stop }
    end,
    SetFocus = function(self)
        if self._focus then
            return
        end
        local world = self._world
        local other = world.focus
        if other and other ~= self and other._focus then
            other:ClearFocus()
        end
        self._focus = true
        world.focus = self
        Stubs.runScript(self, "OnEditFocusGained")
    end,
    ClearFocus = function(self)
        if not self._focus then
            return
        end
        self._focus = false
        if self._world.focus == self then
            self._world.focus = nil
        end
        Stubs.runScript(self, "OnEditFocusLost")
    end,
    HasFocus = function(self)
        return self._focus == true
    end,
    SetAutoFocus = function() end,
    SetMultiLine = function() end,
    SetFontObject = function() end,
    SetMaxLetters = function() end,
    SetCursorPosition = function() end,
    SetTextInsets = function() end,
    SetFont = function(self, font, size, flags)
        self._font = { font, size, flags }
        return true
    end,
    SetTextColor = function(self, r, g, b, a)
        self._textColor = { r, g, b, a }
    end,
    SetJustifyH = function(self, j)
        self._justifyH = j
    end,
    SetSpacing = function(self, spacing)
        self._spacing = spacing
    end,
    SetShadowColor = function(self, r, g, b, a)
        self._shadowColor = { r, g, b, a or 1 }
    end,
    SetShadowOffset = function(self, x, y)
        self._shadowOffset = { x, y }
    end,
    Enable = function(self)
        self._enabled = true
    end,
    Disable = function(self)
        self._enabled = false
    end,
    IsEnabled = function(self)
        return self._enabled ~= false
    end,
}

-- ScrollFrame: the range is how far the scroll child's height exceeds the frame's.
Methods.ScrollFrame = {
    SetScrollChild = function(self, child)
        self._child = child
    end,
    GetScrollChild = function(self)
        return self._child
    end,
    SetVerticalScroll = function(self, v)
        self._scroll = math.max(0, math.min(v, self:GetVerticalScrollRange()))
    end,
    GetVerticalScroll = function(self)
        return self._scroll or 0
    end,
    GetVerticalScrollRange = function(self)
        local child = self._child
        if not child then
            return 0
        end
        return math.max(0, child:GetHeight() - self:GetHeight())
    end,
    UpdateScrollChildRect = function(self)
        Stubs.runScript(self, "OnScrollRangeChanged", 0, self:GetVerticalScrollRange())
    end,
}

-- Line (Frame:CreateLine): a Texture drawn between two anchors. Every setter is recorded.
Methods.Line = {
    SetStartPoint = function(self, relativePoint, relativeTo, x, y)
        self._startPoint = { relativePoint, relativeTo, x or 0, y or 0 }
    end,
    GetStartPoint = function(self)
        local p = self._startPoint
        if p then
            return p[1], p[2], p[3], p[4]
        end
    end,
    SetEndPoint = function(self, relativePoint, relativeTo, x, y)
        self._endPoint = { relativePoint, relativeTo, x or 0, y or 0 }
    end,
    GetEndPoint = function(self)
        local p = self._endPoint
        if p then
            return p[1], p[2], p[3], p[4]
        end
    end,
    SetThickness = function(self, thickness)
        self._thickness = thickness
    end,
    GetThickness = function(self)
        return self._thickness or 1
    end,
}

-- Slider: SetValue clamps to the range (once one is set), then fires
-- OnValueChanged(self, value, userInput) when the value changed. userInput is true for
-- SetValue(value, true) and for Harness session:drag.
Methods.Slider = {
    SetOrientation = function(self, orientation)
        assert(orientation == "HORIZONTAL" or orientation == "VERTICAL", "stub: Slider orientation")
        self._orientation = orientation
    end,
    GetOrientation = function(self)
        return self._orientation or "VERTICAL"
    end,
    SetMinMaxValues = function(self, low, high)
        self._min, self._max = low, high
        if self._value ~= nil then
            Methods.Slider.SetValue(self, self._value)
        end
    end,
    GetMinMaxValues = function(self)
        return self._min or 0, self._max or 0
    end,
    SetValueStep = function(self, step)
        self._step = step
    end,
    GetValueStep = function(self)
        return self._step or 0
    end,
    SetObeyStepOnDrag = function(self, on)
        self._obeyStep = on and true or false
    end,
    SetStepsPerPage = function(self, steps)
        self._stepsPerPage = steps
    end,
    SetValue = function(self, value, treatAsMouseEvent)
        if self._min ~= nil and self._max ~= nil then
            value = math.max(self._min, math.min(self._max, value))
        end
        local old = self._value or 0
        self._value = value
        if value ~= old then
            Stubs.runScript(self, "OnValueChanged", value, treatAsMouseEvent == true)
        end
    end,
    GetValue = function(self)
        return self._value or 0
    end,
    -- SetThumbTexture(path or Texture): a path creates (or reuses) the thumb Texture region.
    SetThumbTexture = function(self, texture)
        if type(texture) == "table" then
            self._thumb = texture
            return
        end
        self._thumb = self._thumb or Stubs.newObject(self._world, "Texture", nil, self)
        self._thumb:SetTexture(texture)
    end,
    GetThumbTexture = function(self)
        return self._thumb
    end,
    SetEnabled = function(self, on)
        self._enabled = on and true or false
    end,
    Enable = function(self)
        self._enabled = true
    end,
    Disable = function(self)
        self._enabled = false
    end,
    IsEnabled = function(self)
        return self._enabled ~= false
    end,
    IsDraggingThumb = function(self)
        return self._dragging == true
    end,
}

-- Animations: AnimatableObject:CreateAnimationGroup, then AnimGroup:CreateAnimation(type). They
-- record what was asked; tests read _playing, _plays, _looping and each animation's fields.
-- group:Finish() ends the group at once and runs its OnFinished script, as the game does.
local ANIMATION_TYPES = {
    Alpha = true,
    Scale = true,
    Translation = true,
    Rotation = true,
    VertexColor = true,
    FlipBook = true,
    Path = true,
    TextureCoordTranslation = true,
}
Methods.Animatable = {
    CreateAnimationGroup = function(self, name)
        local group = Stubs.newObject(self._world, "AnimationGroup", name, self)
        group._animations = {}
        group._plays = 0
        return group
    end,
}
Methods.AnimationGroup = {
    CreateAnimation = function(self, kind, name)
        assert(ANIMATION_TYPES[kind], "stub: unknown animation type " .. tostring(kind))
        local animation = Stubs.newObject(self._world, kind == "Path" and "PathAnimation" or "Animation", name, self)
        animation._kind = kind
        table.insert(self._animations, animation)
        return animation
    end,
    GetAnimations = function(self)
        return unpack(self._animations)
    end,
    Play = function(self)
        self._playing = true
        self._plays = (self._plays or 0) + 1
    end,
    Stop = function(self)
        self._playing = false
        self._stops = (self._stops or 0) + 1
    end,
    Finish = function(self)
        self._playing = false
        if self._scripts and self._scripts.OnFinished then
            self._scripts.OnFinished(self, false)
        end
    end,
    Restart = function(self)
        self._playing = true
    end,
    IsPlaying = function(self)
        return self._playing == true
    end,
    SetLooping = function(self, loop)
        assert(loop == "NONE" or loop == "REPEAT" or loop == "BOUNCE", "stub: unknown loop type " .. tostring(loop))
        self._looping = loop
    end,
    SetToFinalAlpha = function(self, on)
        self._toFinalAlpha = on
    end,
    SetScript = function(self, name, fn)
        self._scripts = self._scripts or {}
        self._scripts[name] = fn
    end,
}
Methods.Animation = {
    SetFromAlpha = function(self, a)
        self._from = a
    end,
    SetToAlpha = function(self, a)
        self._to = a
    end,
    SetScaleFrom = function(self, x, y)
        self._scaleFrom = { x, y }
    end,
    SetScaleTo = function(self, x, y)
        self._scaleTo = { x, y }
    end,
    SetOrigin = function(self, point, x, y)
        self._origin = { point, x, y }
    end,
    SetOffset = function(self, x, y)
        self._offset = { x, y }
    end,
    SetDegrees = function(self, d)
        self._degrees = d
    end,
    SetStartColor = function(self, color)
        self._startColor = { color:GetRGBA() }
    end,
    SetEndColor = function(self, color)
        self._endColor = { color:GetRGBA() }
    end,
    SetFlipBookRows = function(self, n)
        self._rows = n
    end,
    SetFlipBookColumns = function(self, n)
        self._columns = n
    end,
    SetFlipBookFrames = function(self, n)
        self._frames = n
    end,
    SetFlipBookFrameWidth = function(self, n)
        self._frameWidth = n
    end,
    SetFlipBookFrameHeight = function(self, n)
        self._frameHeight = n
    end,
    SetDuration = function(self, d)
        self._duration = d
    end,
    SetStartDelay = function(self, d)
        self._delay = d
    end,
    SetEndDelay = function(self, d)
        self._endDelay = d
    end,
    SetOrder = function() end,
    SetSmoothing = function(self, smoothing)
        assert(
            smoothing == "NONE" or smoothing == "IN" or smoothing == "OUT" or smoothing == "IN_OUT",
            "stub: unknown smoothing " .. tostring(smoothing)
        )
        self._smoothing = smoothing
    end,
}
Methods.PathAnimation = {
    SetCurveType = function(self, curve)
        self._curve = curve
    end,
    CreateControlPoint = function(self, name, _, order)
        local point = Stubs.newObject(self._world, "ControlPoint", name, self)
        point._order = order
        self._points = self._points or {}
        table.insert(self._points, point)
        return point
    end,
}
Methods.ControlPoint = {
    SetOffset = function(self, x, y)
        self._offset = { x, y }
    end,
}

-- A GameTooltip made with CreateFrame("GameTooltip", ...), as LibDBIcon makes its own: the same
-- recording as the env.GameTooltip stub (owner, lines; Hide clears the owner).
Methods.GameTooltip = {
    SetOwner = function(self, owner, anchor)
        self._owner = owner
        self._anchor = anchor
        self._lines = {}
    end,
    AddLine = function(self, text)
        self._lines = self._lines or {}
        table.insert(self._lines, text)
    end,
    SetText = function(self, text)
        self._lines = { text }
    end,
    IsOwned = function(self, frame)
        return frame ~= nil and self._owner == frame
    end,
    Hide = function(self)
        Methods.Region.Hide(self)
        self._owner = nil
    end,
}

local INHERITS = {
    Texture = { "Texture", "Animatable", "Region" },
    MaskTexture = { "Texture", "Region" },
    FontString = { "FontString", "Animatable", "Region" },
    Line = { "Line", "Texture", "Animatable", "Region" },
    Frame = { "Frame", "Animatable", "Region" },
    Button = { "Button", "Frame", "Animatable", "Region" },
    CheckButton = { "Button", "Frame", "Animatable", "Region" },
    StatusBar = { "StatusBar", "Frame", "Animatable", "Region" },
    EditBox = { "EditBox", "Frame", "Animatable", "Region" },
    ScrollFrame = { "ScrollFrame", "Frame", "Animatable", "Region" },
    Slider = { "Slider", "Frame", "Animatable", "Region" },
    GameTooltip = { "GameTooltip", "Frame", "Animatable", "Region" },
    AnimationGroup = { "AnimationGroup" },
    Animation = { "Animation" },
    PathAnimation = { "PathAnimation", "Animation" },
    ControlPoint = { "ControlPoint" },
}

local metatables = {}

local function metatableFor(kind)
    local mt = metatables[kind]
    if mt then
        return mt
    end
    local chain = INHERITS[kind] or error("stub: CreateFrame does not know the widget type " .. tostring(kind), 3)
    mt = {
        __index = function(_, key)
            for _, group in ipairs(chain) do
                local fn = Methods[group][key]
                if fn then
                    return fn
                end
            end
            if type(key) == "string" and string.match(key, "^%u") then
                error(
                    "stub: "
                        .. kind
                        .. " has no method "
                        .. key
                        .. " (add it to tests/stubs/wow.lua if the game has it)",
                    2
                )
            end
            return nil
        end,
    }
    metatables[kind] = mt
    return mt
end

function Stubs.newObject(world, kind, name, parent)
    local object = setmetatable({
        _world = world,
        _type = kind,
        _name = name,
        _parent = parent,
        _shown = true,
        _isFrame = kind ~= "Texture"
            and kind ~= "MaskTexture"
            and kind ~= "Line"
            and kind ~= "FontString"
            and kind ~= "AnimationGroup"
            and kind ~= "Animation"
            and kind ~= "PathAnimation"
            and kind ~= "ControlPoint",
    }, metatableFor(kind))
    if object._isFrame then
        object._scripts, object._hooks, object._attributes, object._children = {}, {}, {}, {}
        table.insert(world.frames, object)
    end
    if parent then
        Stubs.adopt(object, parent)
    end
    if name then
        world.globals[name] = object
    end
    return object
end

--- True when the game would ignore SetPropagateKeyboardInput: in combat, or while any addon
--- restriction other than Chat (5) is on. Reads world.restrictions itself, not
--- C_RestrictedActions, which reads false while ADDON_RESTRICTION_STATE_CHANGED is dispatched.
function Stubs.keyboardRestricted(world)
    if world.combat then
        return true
    end
    for kind, on in pairs(world.restrictions) do
        if on == true and kind ~= 5 then
            return true
        end
    end
    return false
end

function Stubs.logKeyboard(frame, method, value, ignored)
    frame._keyboardLog = frame._keyboardLog or {}
    table.insert(frame._keyboardLog, { method, value, ignored = ignored })
end

--- Sets a region's parent and keeps the parents' child-frame lists (used by Show and Hide).
function Stubs.adopt(region, parent)
    local old = region._parent
    if old and old._children and region._isFrame then
        for i, child in ipairs(old._children) do
            if child == region then
                table.remove(old._children, i)
                break
            end
        end
    end
    region._parent = parent
    if parent and parent._children and region._isFrame then
        table.insert(parent._children, region)
    end
end

--- Runs `name` (OnShow or OnHide) on a frame whose visibility just changed, then on each shown
--- descendant frame, parent first: their visibility changed with it.
function Stubs.runVisibility(frame, name)
    if frame._scripts then
        Stubs.runScript(frame, name)
    end
    local children = {}
    for i, child in ipairs(frame._children or {}) do
        children[i] = child
    end
    for _, child in ipairs(children) do
        if child._shown then
            Stubs.runVisibility(child, name)
        end
    end
end

--- Runs a frame's script and its HookScript hooks, as the game does.
function Stubs.runScript(frame, name, ...)
    local script = frame._scripts[name]
    if script then
        script(frame, ...)
    end
    for _, hook in ipairs(frame._hooks[name] or {}) do
        hook(frame, ...)
    end
end

-- ---------------------------------------------------------------------------------------------
-- Globals
-- ---------------------------------------------------------------------------------------------

local function strsplit(sep, text, limit)
    local parts, start = {}, 1
    while true do
        if limit and #parts == limit - 1 then
            break
        end
        local i, j = string.find(text, sep, start, true)
        if not i then
            break
        end
        parts[#parts + 1] = string.sub(text, start, i - 1)
        start = j + 1
    end
    parts[#parts + 1] = string.sub(text, start)
    return unpack(parts)
end

--- What Blizzard_ScriptErrorsFrame does with an error it receives: a new errorData entry, or
--- count + 1 for a message and stack it has seen. Secret messages are never keys. Like Blizzard,
--- the key is the raw message and stack, and the stored message, stack and locals are escaped.
function Stubs.recordBlizzardError(world, message)
    local frame = world.globals.ScriptErrorsFrame
    if not frame then
        return
    end
    local stack = world.globals.debugstack()
    -- Only plain strings make a key: this stub never runs a table's __tostring.
    local key = type(message) == "string" and (message .. "\n" .. stack) or nil
    local index = key and world.scriptErrorsSeen[key]
    if index then
        frame.errorData[index].count = frame.errorData[index].count + 1
        return
    end
    table.insert(frame.errorData, {
        count = 1,
        message = type(message) == "string" and Stubs.escapeNonPrintables(message) or message,
        messageType = 0,
        time = "Thu Jan  1 00:00:00 2026",
        stack = Stubs.escapeNonPrintables(stack),
        locals = Stubs.escapeNonPrintables("<none>"),
    })
    if key then
        world.scriptErrorsSeen[key] = #frame.errorData
    end
end

function Stubs.install(env, world)
    world.events = world.events or {}
    world.frames = world.frames or {}
    world.timers = world.timers or {}
    world.errors = world.errors or {}
    world.chat = world.chat or {}
    world.metadata = world.metadata or {}
    world.loaded = world.loaded or {}
    world.restrictions = world.restrictions or {}
    world.hooks = world.hooks or {}
    world.now = world.now or 1000
    world.clock = world.clock or 1767225600
    world.combat = world.combat or false
    world.globals = env

    -- Lua and WoW's extra string and table helpers.
    for _, name in ipairs({
        "assert",
        "error",
        "ipairs",
        "next",
        "pairs",
        "pcall",
        "print",
        "rawequal",
        "rawget",
        "rawset",
        "select",
        "setmetatable",
        "getmetatable",
        "tonumber",
        "tostring",
        "type",
        "unpack",
        "xpcall",
        "newproxy",
        "string",
        "table",
        "math",
        "coroutine",
        "bit",
    }) do
        env[name] = _G[name]
    end
    env.bit = env.bit or require("bit")
    env._G = env
    env.date, env.time = os.date, function()
        return world.clock
    end
    env.strmatch, env.strfind, env.strsub, env.strlower, env.strupper =
        string.match, string.find, string.sub, string.lower, string.upper
    env.strlen, env.strrep, env.strbyte, env.strchar, env.gsub, env.format =
        string.len, string.rep, string.byte, string.char, string.gsub, string.format
    env.tinsert, env.tremove, env.sort = table.insert, table.remove, table.sort
    env.floor, env.ceil, env.abs, env.min, env.max = math.floor, math.ceil, math.abs, math.min, math.max
    env.strsplit = strsplit
    env.strtrim = function(s)
        return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
    end
    env.strjoin = function(sep, ...)
        return table.concat({ ... }, sep)
    end
    env.wipe = function(t)
        for k in pairs(t) do
            t[k] = nil
        end
        return t
    end
    env.tContains = function(t, v)
        for _, x in ipairs(t) do
            if x == v then
                return true
            end
        end
        return false
    end
    env.CopyTable = function(t)
        local function copy(v)
            if type(v) ~= "table" then
                return v
            end
            local out = {}
            for k, x in pairs(v) do
                out[k] = copy(x)
            end
            return out
        end
        return copy(t)
    end
    env.Mixin = function(object, ...)
        for i = 1, select("#", ...) do
            for k, v in pairs((select(i, ...))) do
                object[k] = v
            end
        end
        return object
    end
    env.CreateFromMixins = function(...)
        return env.Mixin({}, ...)
    end

    -- Client and project.
    env.WOW_PROJECT_MAINLINE, env.WOW_PROJECT_CAMELOT, env.WOW_PROJECT_ID = 1, 18, 18
    env.GetBuildInfo = function()
        return "1.60.1", "71427", "Dec 1 2026", 16001, "", "Release"
    end
    -- Console variables. world.cvars maps a CVar name to its string value; a name not in it is a
    -- CVar the client does not know, so GetCVar and GetCVarBool give nil, as C_CVar does.
    -- GetCVarBool reads "0" as false and any other value as true. The globals GetCVar and
    -- GetCVarBool are FrameXML's thin wrappers over C_CVar (Blizzard_SharedXMLBase/CvarUtil.lua).
    -- Session:setCVar changes one and fires CVAR_UPDATE.
    world.cvars = world.cvars or {}
    env.C_CVar = {
        GetCVar = function(name)
            return world.cvars[name]
        end,
        GetCVarBool = function(name)
            local value = world.cvars[name]
            if value == nil then
                return nil
            end
            return value ~= "0"
        end,
    }
    env.GetCVar = function(name)
        return env.C_CVar.GetCVar(name)
    end
    env.GetCVarBool = function(name)
        return env.C_CVar.GetCVarBool(name)
    end
    -- world.mac = true makes this a Mac client.
    env.IsMacClient = function()
        return world.mac == true
    end
    -- world.locale sets the client language; default enUS.
    env.GetLocale = function()
        return world.locale or "enUS"
    end
    -- world.playerName and world.realmName replace the character's and realm's names. The
    -- normalized realm name is the realm's without spaces (or hyphens), as in "Name-TestRealm".
    env.GetRealmName = function()
        return world.realmName or "Test Realm"
    end
    env.GetNormalizedRealmName = function()
        return (string.gsub(world.realmName or "Test Realm", "[%s%-]", ""))
    end
    env.UnitName = function()
        return world.playerName or "Tester"
    end
    env.UnitGUID = function(unit)
        return unit == "player" and "Player-1-00000001" or nil
    end
    env.UnitClass = function()
        return "Warrior", "WARRIOR", 1
    end
    -- Class info as Forever's Classic content has it: ids 1 to 11, no class 10 (the client's ids
    -- are not contiguous). world.classes may replace it.
    local classInfo = world.classes
        or {
            [1] = { "Warrior", "WARRIOR", { 0.78, 0.61, 0.43 } },
            [2] = { "Paladin", "PALADIN", { 0.96, 0.55, 0.73 } },
            [3] = { "Hunter", "HUNTER", { 0.67, 0.83, 0.45 } },
            [4] = { "Rogue", "ROGUE", { 1, 0.96, 0.41 } },
            [5] = { "Priest", "PRIEST", { 1, 1, 1 } },
            [7] = { "Shaman", "SHAMAN", { 0, 0.44, 0.87 } },
            [8] = { "Mage", "MAGE", { 0.25, 0.78, 0.92 } },
            [9] = { "Warlock", "WARLOCK", { 0.53, 0.53, 0.93 } },
            [11] = { "Druid", "DRUID", { 1, 0.49, 0.04 } },
        }
    world.classInfo = classInfo
    env.GetNumClasses = function()
        return 11
    end
    env.GetClassInfo = function(id)
        local c = classInfo[id]
        if c then
            return c[1], c[2], id
        end
    end
    env.C_CreatureInfo = {
        GetClassInfo = function(id)
            local c = classInfo[id]
            if c then
                return { className = c[1], classFile = c[2], classID = id }
            end
        end,
    }
    env.C_ClassColor = {
        GetClassColor = function(file)
            for _, c in pairs(classInfo) do
                if c[2] == file then
                    return env.CreateColor(c[3][1], c[3][2], c[3][3], 1)
                end
            end
        end,
    }

    -- Time.
    env.GetTime = function()
        return world.now
    end
    env.GetTimePreciseSec = env.GetTime
    env.debugprofilestop = function()
        return os.clock() * 1000
    end
    env.C_Timer = {
        After = function(_, fn)
            table.insert(world.timers, fn)
        end,
        NewTimer = function(_, fn)
            local handle = { cancelled = false }
            function handle:Cancel()
                self.cancelled = true
            end
            function handle:IsCancelled()
                return self.cancelled
            end
            table.insert(world.timers, function()
                if not handle.cancelled then
                    fn(handle)
                end
            end)
            return handle
        end,
        NewTicker = function(_, fn)
            local handle = { cancelled = false, fn = fn }
            function handle:Cancel()
                self.cancelled = true
            end
            function handle:IsCancelled()
                return self.cancelled
            end
            world.tickers = world.tickers or {}
            table.insert(world.tickers, handle)
            return handle
        end,
    }

    -- Combat and restrictions.
    env.InCombatLockdown = function()
        return world.combat
    end
    env.Enum = env.Enum or {}
    env.Enum.AddOnRestrictionType = { Combat = 0, Encounter = 1, ChallengeMode = 2, PvPMatch = 3, Map = 4, Chat = 5 }
    env.Enum.AddOnRestrictionState = env.Enum.AddOnRestrictionState or { Inactive = 0, Activating = 1, Active = 2 }
    -- While ADDON_RESTRICTION_STATE_CHANGED is dispatched (world.restrictionDispatch, set by the
    -- harness), the check reads false for every kind, as the client reports it then.
    world.restrictedCalls = world.restrictedCalls or {}
    env.C_RestrictedActions = {
        IsAddOnRestrictionActive = function(kind)
            if world.restrictionDispatch then
                return false
            end
            return world.restrictions[kind] == true
        end,
    }

    -- What a casting, targeting, menu or popup check reads. Idle by default; a spec sets
    -- world.casting / world.channeling (a value, a list of values, or a secret), world.targeting,
    -- world.menuOpen and world.popups (a list of dialogs).
    local function castValues(v)
        if type(v) == "table" and not Stubs.isSecret(v) then
            return unpack(v)
        end
        return v
    end
    env.UnitCastingInfo = function()
        return castValues(world.casting)
    end
    env.UnitChannelInfo = function()
        return castValues(world.channeling)
    end
    env.SpellIsTargeting = function()
        return world.targeting == true
    end
    local menuManager = {
        IsAnyMenuOpen = function()
            return world.menuOpen == true
        end,
    }
    env.Menu = {
        GetManager = function()
            return menuManager
        end,
    }
    env.StaticPopup_ForEachShownDialog = function(fn)
        for _, dialog in ipairs(world.popups or {}) do
            fn(dialog)
        end
    end

    -- Secrets.
    env.issecretvalue = Stubs.isSecret
    env.canaccessvalue = function(v)
        return not Stubs.isSecret(v)
    end
    -- canaccesstable: false for a table AddOn code may not index. A spec puts a table in
    -- world.lockedTables to make it one. Like the real one, it refuses a secret argument.
    world.lockedTables = world.lockedTables or setmetatable({}, { __mode = "k" })
    env.canaccesstable = function(t)
        if Stubs.isSecret(t) then
            error("canaccesstable: secret argument", 2)
        end
        return not world.lockedTables[t]
    end
    -- In the game, type() on a secret reports the type of the value inside, so a type check does
    -- not stand in for issecretvalue. Test secrets are tables, so by default type() says "table".
    -- world.secretTypes = true (Harness.new{ secretTypes = true }) makes type() behave as in game.
    if world.secretTypes then
        env.type = function(v)
            if Stubs.isSecret(v) then
                return type(Stubs.reveal(v))
            end
            return type(v)
        end
    end

    -- Errors. The default handler stands in for Blizzard's HandleLuaError: it records what it
    -- receives in world.errors and, like Blizzard_ScriptErrorsFrame, in ScriptErrorsFrame.errorData
    -- (one entry per message and stack, count +1 on repeats; secret messages are never keys).
    -- world.handlerLocked = true makes seterrorhandler do nothing, as BugGrabber leaves it.
    world.errorhandler = world.errorhandler
        or function(message)
            table.insert(world.errors, message)
            Stubs.recordBlizzardError(world, message)
        end
    env.geterrorhandler = function()
        return world.errorhandler
    end
    env.seterrorhandler = function(fn)
        assert(type(fn) == "function", "seterrorhandler needs a function")
        if not world.handlerLocked then
            world.errorhandler = fn
        end
    end
    env.CallErrorHandler = function(...)
        return world.errorhandler(...)
    end
    -- world.stack sets what debugstack returns, so a test can say which AddOn's code is calling.
    env.debugstack = function()
        return world.stack or '[string "@Interface/AddOns/Test/Test.lua"]:1: in function <Test.lua:1>\n[C]: in ?\n'
    end
    env.debuglocals = function()
        return "self = <table>\n"
    end
    env.GetCallstackHeight = function()
        return world.callstackHeight or 8
    end
    env.GetErrorCallstackHeight = function()
        return world.errorCallstackHeight
    end
    env.SetErrorCallstackHeight = function() end

    -- AddOns. world.metadata holds loaded AddOns; world.installed holds AddOns that exist but were
    -- not loaded (name -> metadata). world.addonCalls logs DisableAddOn, SaveAddOns and Reload in
    -- order; DisableAddOn records how many arguments it got, since no character means every one.
    world.installed = world.installed or {}
    world.addonCalls = world.addonCalls or {}
    env.C_AddOns = {
        GetAddOnMetadata = function(name, field)
            local meta = world.metadata[name]
            if not meta then
                error("stub: unknown AddOn " .. tostring(name), 2)
            end
            return meta[field]
        end,
        IsAddOnLoaded = function(name)
            return world.loaded[name] == true, world.loaded[name] == true
        end,
        GetNumAddOns = function()
            local n = 0
            for _ in pairs(world.metadata) do
                n = n + 1
            end
            return n
        end,
        -- A missing AddOn reports reason "MISSING" (warcraft.wiki.gg, API_C_AddOns.GetAddOnInfo).
        -- An installed one reports meta.reason (nil, or for example "DISABLED").
        GetAddOnInfo = function(name)
            local meta = world.metadata[name] or world.installed[name]
            if not meta then
                return name, "", "", false, "MISSING", "INSECURE"
            end
            return name, meta.Title or name, meta.Notes or "", meta.reason == nil, meta.reason, "INSECURE"
        end,
        DoesAddOnExist = function(name)
            return (world.metadata[name] or world.installed[name]) ~= nil
        end,
        -- The .toc title; the folder name when the AddOn has no Title, nil when it is missing.
        GetAddOnTitle = function(name)
            local meta = world.metadata[name] or world.installed[name]
            if not meta then
                return nil
            end
            return meta.Title or name
        end,
        DisableAddOn = function(...)
            local name, character = ...
            table.insert(world.addonCalls, { "DisableAddOn", name, select("#", ...), character })
        end,
        SaveAddOns = function()
            table.insert(world.addonCalls, { "SaveAddOns" })
        end,
    }
    -- world.reloadBlocked = "blocked" or "forbidden" makes C_UI.Reload do nothing but fire
    -- ADDON_ACTION_BLOCKED (or _FORBIDDEN) naming world.reloadCaller, as the game does when it
    -- refuses a protected call from AddOn code (research 10, section 9).
    env.C_UI = {
        Reload = function()
            table.insert(world.addonCalls, { "Reload" })
            if world.reloadBlocked then
                local event = world.reloadBlocked == "forbidden" and "ADDON_ACTION_FORBIDDEN" or "ADDON_ACTION_BLOCKED"
                for frame in pairs(world.events[event] or {}) do
                    Stubs.runScript(frame, "OnEvent", event, world.reloadCaller, "Reload()")
                end
                return
            end
            world.reloadRequested = true
        end,
    }
    env.C_StringUtil = {
        EscapeDecimalNonPrintables = function(text)
            assert(type(text) == "string", "EscapeDecimalNonPrintables needs a string")
            return Stubs.escapeNonPrintables(text)
        end,
    }

    -- Hooks.
    env.hooksecurefunc = function(target, method, hook)
        if type(target) == "string" then
            target, method, hook = env, target, method
        end
        local original = target[method]
        assert(type(original) == "function", "hooksecurefunc: " .. tostring(method) .. " is not a function")
        target[method] = function(...)
            local results = { original(...) }
            hook(...)
            return unpack(results)
        end
        table.insert(world.hooks, { target = target, method = method })
    end

    -- Frames.
    -- A frame made from BackdropTemplate (alone or in a comma list) gains SetBackdrop,
    -- SetBackdropColor and SetBackdropBorderColor, which record their arguments.
    env.CreateFrame = function(kind, name, parent, template)
        local frame = Stubs.newObject(world, kind, name, parent)
        frame._template = template
        if type(template) == "string" then
            for part in string.gmatch(template, "[^,%s]+") do
                if part == "BackdropTemplate" then
                    frame.SetBackdrop = function(self, info)
                        self._backdrop = info
                    end
                    frame.SetBackdropColor = function(self, r, g, b, a)
                        self._backdropColor = { r, g, b, a or 1 }
                    end
                    frame.SetBackdropBorderColor = function(self, r, g, b, a)
                        self._backdropBorderColor = { r, g, b, a or 1 }
                    end
                end
            end
        end
        return frame
    end
    env.UIParent = Stubs.newObject(world, "Frame", "UIParent", nil)
    env.UIParent:SetSize(1920, 1080)
    -- Blizzard panels an Escape check reads, hidden. Specs add the others they need to env.
    for _, name in ipairs({ "GameMenuFrame", "SettingsPanel", "EditModeManagerFrame" }) do
        Stubs.newObject(world, "Frame", name, env.UIParent)._shown = false
    end
    env.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, message)
            table.insert(world.chat, message)
        end,
    }
    env.SlashCmdList = {}
    env.STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"
    -- world.pixelsPerUnit: physical pixels per UI unit (default 1, so a pixel is a unit). A spec
    -- sets it (0.64, 1.5, ...) to check widths snapped to whole pixels at another UI scale.
    env.PixelUtil = {
        -- One physical pixel is 1 / (pixelsPerUnit * the region's effective scale) of its units.
        ConvertPixelsToUIForRegion = function(px, region)
            local scale = region and region.GetEffectiveScale and region:GetEffectiveScale() or 1
            return px / ((world.pixelsPerUnit or 1) * scale)
        end,
        -- The same for a layout scale already read (PixelUtil.ConvertPixelsToUI(px, layoutScale)).
        ConvertPixelsToUI = function(px, scale)
            return px / ((world.pixelsPerUnit or 1) * (scale or 1))
        end,
    }
    -- CreateColor (Blizzard_SharedXMLBase/Color.lua): a ColorMixin object; only GetRGBA is used.
    env.CreateColor = function(r, g, b, a)
        local color = { r = r, g = g, b = b, a = a or 1 }
        function color:GetRGBA()
            return self.r, self.g, self.b, self.a
        end
        function color:GetRGB()
            return self.r, self.g, self.b
        end
        return color
    end
    env.PlaySound = function() end
    env.SOUNDKIT = setmetatable({}, {
        __index = function()
            return 0
        end,
    })
    -- EventRegistry: Blizzard's CallbackRegistryMixin (Blizzard_SharedXMLBase/CallbackRegistry.lua).
    -- Only what we use: RegisterCallback(event, fn, owner) calls fn(owner, ...) on TriggerEvent.
    world.callbacks = world.callbacks or {}
    env.EventRegistry = {
        RegisterCallback = function(_, event, fn, owner)
            world.callbacks[event] = world.callbacks[event] or {}
            table.insert(world.callbacks[event], { fn = fn, owner = owner })
        end,
        UnregisterCallback = function(_, event, owner)
            local list = world.callbacks[event] or {}
            for i = #list, 1, -1 do
                if list[i].owner == owner then
                    table.remove(list, i)
                end
            end
        end,
        TriggerEvent = function(_, event, ...)
            world.triggered = world.triggered or {}
            table.insert(world.triggered, event)
            for _, entry in ipairs(world.callbacks[event] or {}) do
                entry.fn(entry.owner, ...)
            end
        end,
    }
    -- Blizzard's error frame and its queue (Blizzard_ScriptErrorsFrame, Blizzard_ScriptErrors):
    -- only the fields Lightning Bug's back-fill reads. Tests add entries before loading it.
    env.ScriptErrorsFrame = Stubs.newObject(world, "Frame", "ScriptErrorsFrame", env.UIParent)
    env.ScriptErrorsFrame:Hide()
    env.ScriptErrorsFrame.errorData = {}
    env.ScriptErrors = { unhandledErrors = {} }
    world.scriptErrorsSeen = {}
    -- Minimap (Blizzard_Minimap): the game always has it, 198 by 198 by default, top right. LibDBIcon
    -- reads it at load (VaultUI embeds LibDBIcon, ADR-0091). A spec replaces GetCenter or the size
    -- on this frame, or sets env.Minimap before boot.
    env.Minimap = Stubs.newObject(world, "Frame", "Minimap", env.UIParent)
    env.Minimap:SetSize(198, 198)
    env.Minimap:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", -30, -30)
    env.GameTooltip = Stubs.newObject(world, "Frame", "GameTooltip", env.UIParent)
    env.GameTooltip.SetOwner = function(self, owner)
        self._owner = owner
        self._lines = {}
    end
    env.GameTooltip.AddLine = function(self, text)
        table.insert(self._lines, text)
    end
    env.GameTooltip.SetText = function(self, text)
        self._lines = { text }
    end
    -- GameTooltip:IsOwned(frame): true when frame set the tooltip's owner last (the client also
    -- clears the owner when the tooltip hides).
    env.GameTooltip.IsOwned = function(self, frame)
        return frame ~= nil and self._owner == frame
    end
    env.GameTooltip.Hide = function(self)
        Methods.Region.Hide(self)
        self._owner = nil
    end
    -- world.cursor = { x, y } (or { x = , y = }); 0, 0 by default.
    env.GetCursorPosition = function()
        local c = world.cursor
        if not c then
            return 0, 0
        end
        return c.x or c[1] or 0, c.y or c[2] or 0
    end
    -- PlaySoundFile(path, channel): appended to world.sounds as { path, channel }. The harness
    -- removes it when world.noPlaySoundFile is set before the first AddOn loads.
    world.sounds = world.sounds or {}
    env.PlaySoundFile = function(path, channel)
        table.insert(world.sounds, { path, channel })
        return true
    end
    env.LOCALIZED_CLASS_NAMES_MALE = {}
    for _, c in pairs(classInfo) do
        env.LOCALIZED_CLASS_NAMES_MALE[c[2]] = c[1]
    end
    env.ReloadUI = function()
        world.reloadRequested = true
    end

    -- What the embedded libraries in Libs/ call (ADR-0028). CallbackHandler dispatches through
    -- securecallfunction, which calls the function and sends an error to the error handler
    -- instead of to the caller. LibSharedMedia reads the global table with getfenv(0); only level 0
    -- is stubbed, and our own code may never call getfenv (ADR-0008, the forbidden-API scan).
    env.securecallfunction = function(fn, ...)
        local args, n = { ... }, select("#", ...)
        local results = {
            xpcall(function()
                return fn(unpack(args, 1, n))
            end, function(message)
                world.errorhandler(message)
            end),
        }
        if results[1] then
            return unpack(results, 2)
        end
    end
    env.getfenv = function(level)
        assert(level == 0, "stub getfenv: only getfenv(0) is stubbed, for Libs/")
        return env
    end
    -- C_UIFileAsset.IsKnownFile: every file is known unless a spec lists it in world.unknownFiles.
    world.unknownFiles = world.unknownFiles or {}
    -- UnitExists and UnitCanAttack: a unit exists when world.units has it; world.units[unit].hostile
    -- makes UnitCanAttack("player", unit) true.
    env.UnitExists = function(unit)
        return unit ~= nil and world.units[unit] ~= nil
    end
    env.UnitCanAttack = function(_, unit)
        local u = world.units[unit]
        return u ~= nil and u.hostile == true
    end
    env.C_UIFileAsset = {
        IsKnownFile = function(path)
            assert(not Stubs.isSecret(path), "secret value: IsKnownFile refuses secret arguments")
            return not world.unknownFiles[path]
        end,
    }

    Stubs.installUnits(env, world)
end

-- ---------------------------------------------------------------------------------------------
-- Units and curves (contract 0.8: bar effects and glows).
-- world.units[unit] = { health, healthMax, powerType, power = { [powerType] = n },
-- powerMax = { [powerType] = n }, playerControlled, refused }. "player" exists by default: 100 of
-- 100 health, 50 of 100 mana (power type 0), player-controlled. A unit with refused = true makes
-- every unit call error, as the client does for a UnitTokenPvPRestrictedForAddOns token it
-- refuses. Health is always secret (SecretReturns); UnitHealthMax and UnitPowerMax are secret
-- unless the unit is player-controlled; power is secret (Forever flags nearly every power type).
-- Every call refuses secret arguments (AllowedWhenUntainted). world.unitCalls records
-- { name, unit } for each call.
-- ---------------------------------------------------------------------------------------------

local function noSecretArgs(name, ...)
    for i = 1, select("#", ...) do
        if Stubs.isSecret((select(i, ...))) then
            error("secret value: " .. name .. " refuses secret arguments from AddOn code", 3)
        end
    end
end

-- Enum.LuaCurveType: Linear 0, Step 1, Cosine 2, Cubic 3. The stub evaluates Cosine and Cubic as
-- Linear; specs only need the points. Outside the points the end values hold.
local function evaluateCurve(curve, x)
    local points = curve._points
    if #points == 0 then
        return 0
    end
    if x <= points[1][1] then
        return points[1][2]
    end
    for i = 2, #points do
        local a, b = points[i - 1], points[i]
        if x < b[1] then
            if curve._type == 1 then
                return a[2]
            end
            return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1])
        end
    end
    return points[#points][2]
end

local Curve = {}
Curve.__index = Curve

function Curve:AddPoint(x, y)
    noSecretArgs("LuaCurveObject:AddPoint", x, y)
    assert(type(x) == "number" and type(y) == "number", "stub AddPoint: numbers expected")
    local points = self._points
    local at = #points + 1
    for i, p in ipairs(points) do
        if x < p[1] then
            at = i
            break
        end
    end
    table.insert(points, at, { x, y })
end

function Curve:ClearPoints()
    self._points = {}
end

function Curve:GetPointCount()
    return #self._points
end

function Curve:SetType(kind)
    noSecretArgs("LuaCurveObjectBase:SetType", kind)
    assert(kind == 0 or kind == 1 or kind == 2 or kind == 3, "stub SetType: unknown Enum.LuaCurveType")
    self._type = kind
end

function Curve:GetType()
    return self._type
end

function Curve:Evaluate(x)
    noSecretArgs("LuaCurveObject:Evaluate", x)
    assert(type(x) == "number", "stub Evaluate: a number expected")
    return evaluateCurve(self, x)
end

function Stubs.installUnits(env, world)
    env.Enum.SecretAspect = {
        ObjectDebug = 1,
        ObjectName = 1,
        ObjectType = 1,
        ObjectSecrets = 1,
        ObjectSecurity = 1,
        Attributes = 1,
        Hierarchy = 1,
        ID = 2,
        Toplevel = 4,
        Text = 8,
        SecureText = 16,
        Shown = 32,
        Scale = 64,
        Alpha = 128,
        FrameLevel = 256,
        ScrollRange = 512,
        Cursor = 1024,
        VertexColor = 2048,
        Desaturation = 4096,
        TexCoords = 8192,
        BarValue = 16384,
        Cooldown = 32768,
        Rotation = 65536,
        MinimumWidth = 131072,
        Padding = 262144,
        CooldownStyle = 524288,
        TooltipTexture = 1048576,
        ButtonState = 2097152,
        ScrollOffset = 4194304,
        RadialProgress = 8388608,
        FrameStrata = 16777216,
    }
    env.Enum.StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 }
    env.Enum.LuaCurveType = { Linear = 0, Step = 1, Cosine = 2, Cubic = 3 }

    world.units = world.units or {}
    if world.units.player == nil then
        world.units.player = {
            health = 100,
            healthMax = 100,
            powerType = 0,
            power = { [0] = 50 },
            powerMax = { [0] = 100 },
            playerControlled = true,
        }
    end
    world.unitCalls = world.unitCalls or {}

    local function unitOf(name, unit, ...)
        noSecretArgs(name, unit, ...)
        table.insert(world.unitCalls, { name, unit })
        local u = world.units[unit]
        if u and u.refused then
            error(name .. ": unit token " .. tostring(unit) .. " is restricted for AddOns", 3)
        end
        return u
    end
    local function powerOf(u, powerType, field)
        if not u then
            return 0
        end
        local p = powerType == nil and u.powerType or powerType
        return (u[field] and u[field][p]) or 0
    end
    local function fraction(value, max)
        if max == 0 then
            return 0
        end
        return value / max
    end
    local function maybeSecret(u, value)
        if u and u.playerControlled then
            return value
        end
        return Stubs.secret(value)
    end

    env.UnitHealth = function(unit, ...)
        local u = unitOf("UnitHealth", unit, ...)
        return Stubs.secret(u and u.health or 0)
    end
    env.UnitHealthMax = function(unit, ...)
        local u = unitOf("UnitHealthMax", unit, ...)
        return maybeSecret(u, u and u.healthMax or 0)
    end
    env.UnitPower = function(unit, powerType, ...)
        local u = unitOf("UnitPower", unit, powerType, ...)
        return Stubs.secret(powerOf(u, powerType, "power"))
    end
    env.UnitPowerMax = function(unit, powerType, ...)
        local u = unitOf("UnitPowerMax", unit, powerType, ...)
        return maybeSecret(u, powerOf(u, powerType, "powerMax"))
    end
    -- UnitHealthPercent(unit, usePredicted, curve): the 0..1 fraction, or the curve evaluated at
    -- it; always secret.
    env.UnitHealthPercent = function(unit, usePredicted, curve)
        local u = unitOf("UnitHealthPercent", unit, usePredicted, curve)
        local pct = u and fraction(u.health or 0, u.healthMax or 0) or 0
        return Stubs.secret(curve and evaluateCurve(curve, pct) or pct)
    end
    -- UnitPowerPercent(unit, powerType, unmodified, curve): the same for power; always secret.
    env.UnitPowerPercent = function(unit, powerType, unmodified, curve)
        local u = unitOf("UnitPowerPercent", unit, powerType, unmodified, curve)
        local pct = fraction(powerOf(u, powerType, "power"), powerOf(u, powerType, "powerMax"))
        return Stubs.secret(curve and evaluateCurve(curve, pct) or pct)
    end

    -- C_CurveUtil.CreateCurve(): a LuaCurveObject (Linear by default) with AddPoint, ClearPoints,
    -- GetPointCount, SetType, GetType and Evaluate. Points stay sorted by x. Every method refuses
    -- secret arguments (AllowedWhenUntainted), so AddOn code cannot evaluate a secret here.
    env.C_CurveUtil = {
        CreateCurve = function()
            return setmetatable({ _points = {}, _type = 0 }, Curve)
        end,
    }
end

return Stubs
