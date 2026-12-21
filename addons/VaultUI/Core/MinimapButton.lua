-- VaultUI's own minimap button (ADR-0089). Loads after Core/Launcher.lua; no LibDBIcon.
--
-- An unnamed Button parented to Minimap, strata MEDIUM, fixed level 8, 31 by 31. Its art is our
-- own: a ring and a dark disc (VaultComponentsLib's "round-full" texture, painted with VCL.Paint so
-- the ring follows the theme), VaultUI's .toc icon masked round (Launcher.Icon), and a light
-- overlay while the pointer is over it. No Blizzard border art.
--
-- Clicks run Launcher.Open: left opens or closes the window, right lists modules and plugins.
--
-- Position: an angle in degrees around Minimap's centre (0 is right, 90 is top), at radius
-- Minimap:GetWidth() / 2 + 10, read each time. The default, 150 (top left), keeps clear of the
-- group finder eye (225), the zoom buttons (about 315) and the day and night frame (about 57).
-- The shape comes from the community GetMinimapShape global when another AddOn defines it (read
-- in pcall; anything odd means "ROUND"); in a square quadrant the button sits on the square's
-- edge. VaultUI defines no GetMinimapShape.
--
-- Drag: an OnUpdate runs only between OnDragStart and OnDragStop (the one exception to "no
-- OnUpdate per widget", ADR-0089). Each step reads GetCursorPosition, Minimap's centre and its
-- effective scale; a secret or missing value skips the step. The shape is read once when the drag
-- starts, and a step whose whole-degree angle has not changed does nothing. A forbidden Minimap
-- (IsForbidden, read in pcall) counts as missing: no button, no offset, no drag.
--
-- Saved account-wide in VaultUIDB.global.minimap = { hide, angle, lock }. Each key is absent
-- while it has its default (shown, 150, unlocked), and the table goes when all three are.
--
-- Created at PLAYER_LOGIN, after any AddOn that defines GetMinimapShape has loaded. Show, Hide and
-- SetPoint on our own unprotected button are allowed in combat; nothing protected is anchored to it.
local _, ns = ...
local L = ns.L
local VCL = ns.VCL

local MinimapButton = {}

local DEFAULT_ANGLE = 150
local SIZE = 31
local RING_INSET = 2
local ICON_SIZE = 18
local RADIUS_EXTRA = 10

local button
local owner = { name = "VaultUI minimap button", id = "vaultui", guard = ns.Errors.NewGuard("VaultUI minimap button") }

local function isSecret(value)
    return VCL.Secrets.IsSecret(value)
end

-- A plain number, or nil for a secret, a missing value or anything else.
local function number(value)
    if isSecret(value) or type(value) ~= "number" or value ~= value then
        return nil
    end
    return value
end

-- Minimap, or nil when it is missing or forbidden. IsForbidden is read in pcall, and a secret
-- answer counts as forbidden: Minimap is a Blizzard frame we did not create.
local function minimapFrame()
    local minimap = Minimap
    if type(minimap) ~= "table" then
        return nil
    end
    if type(minimap.IsForbidden) == "function" then
        local ok, forbidden = pcall(minimap.IsForbidden, minimap)
        if not ok or isSecret(forbidden) or forbidden == true then
            return nil
        end
    end
    return minimap
end

-- ---------------------------------------------------------------------------------------------
-- Saved state
-- ---------------------------------------------------------------------------------------------

local function saved(create)
    if not ns.DB.IsLoaded() then
        return nil
    end
    local global = ns.DB.Global()
    if type(global.minimap) ~= "table" then
        if not create then
            return nil
        end
        global.minimap = {}
    end
    return global.minimap
end

-- Sets one saved key; nil removes it. The table goes when it is empty.
local function store(key, value)
    local db = saved(value ~= nil)
    if not db then
        return
    end
    db[key] = value
    if next(db) == nil then
        ns.DB.Global().minimap = nil
    end
end

--- The saved angle in degrees, 0 to 360 (150 by default).
function MinimapButton.Angle()
    local db = saved(false)
    local angle = db and number(db.angle)
    return angle or DEFAULT_ANGLE
end

--- True while the player has turned the button off.
function MinimapButton.IsHidden()
    local db = saved(false)
    return db ~= nil and db.hide == true
end

--- True while the button cannot be dragged.
function MinimapButton.IsLocked()
    local db = saved(false)
    return db ~= nil and db.lock == true
end

--- The button, or nil before PLAYER_LOGIN or when the client has no Minimap.
function MinimapButton.Button()
    return button
end

-- ---------------------------------------------------------------------------------------------
-- Shape and position
-- ---------------------------------------------------------------------------------------------

-- The round quadrants of each community shape name ("tl" is top left). A quadrant left out is
-- square. CORNER names the one round corner, SIDE the round side, TRICORNER the corner whose
-- opposite is the only square one.
local ROUND_QUADRANTS = {
    ROUND = { tl = true, tr = true, bl = true, br = true },
    SQUARE = {},
    ["CORNER-TOPLEFT"] = { tl = true },
    ["CORNER-TOPRIGHT"] = { tr = true },
    ["CORNER-BOTTOMLEFT"] = { bl = true },
    ["CORNER-BOTTOMRIGHT"] = { br = true },
    ["SIDE-LEFT"] = { tl = true, bl = true },
    ["SIDE-RIGHT"] = { tr = true, br = true },
    ["SIDE-TOP"] = { tl = true, tr = true },
    ["SIDE-BOTTOM"] = { bl = true, br = true },
    ["TRICORNER-TOPLEFT"] = { tl = true, tr = true, bl = true },
    ["TRICORNER-TOPRIGHT"] = { tl = true, tr = true, br = true },
    ["TRICORNER-BOTTOMLEFT"] = { tl = true, bl = true, br = true },
    ["TRICORNER-BOTTOMRIGHT"] = { tr = true, bl = true, br = true },
}

--- The minimap's shape: what GetMinimapShape returns when another AddOn defines it and the
--- answer is a shape we know, else "ROUND".
function MinimapButton.Shape()
    local read = GetMinimapShape
    if type(read) ~= "function" then
        return "ROUND"
    end
    local ok, shape = pcall(read)
    if not ok or isSecret(shape) or type(shape) ~= "string" or not ROUND_QUADRANTS[shape] then
        return "ROUND"
    end
    return shape
end

--- The button's offset from Minimap's centre for `angle` degrees, or nil when Minimap is missing
--- or forbidden or its width cannot be read. `shape` (optional) is a shape already read with
--- MinimapButton.Shape, so a drag reads GetMinimapShape once.
function MinimapButton.Offset(angle, shape)
    local minimap = minimapFrame()
    if not minimap then
        return nil
    end
    local width = number(minimap:GetWidth())
    if not width then
        return nil
    end
    local radius = width / 2 + RADIUS_EXTRA
    local rad = math.rad(angle)
    local dx, dy = math.cos(rad), math.sin(rad)
    local quadrant = (dy >= 0 and "t" or "b") .. (dx < 0 and "l" or "r")
    local quadrants = ROUND_QUADRANTS[shape] or ROUND_QUADRANTS[MinimapButton.Shape()]
    if not quadrants[quadrant] then
        -- On the square's edge: stretch the direction until its longer axis reaches the radius.
        local longer = math.max(math.abs(dx), math.abs(dy))
        dx, dy = dx / longer, dy / longer
    end
    return dx * radius, dy * radius
end

-- Puts the button at the saved angle, for `shape` when given. Returns true when it moved.
local function place(shape)
    local minimap = minimapFrame()
    if not button or not minimap then
        return false
    end
    local x, y = MinimapButton.Offset(MinimapButton.Angle(), shape)
    if not x then
        return false
    end
    button:ClearAllPoints()
    button:SetPoint("CENTER", minimap, "CENTER", x, y)
    return true
end

-- The angle of the cursor around Minimap's centre, or nil when a value is secret or missing.
local function cursorAngle()
    local minimap = minimapFrame()
    if not minimap then
        return nil
    end
    local cx, cy = minimap:GetCenter()
    cx, cy = number(cx), number(cy)
    local scale = number(minimap:GetEffectiveScale())
    local px, py = GetCursorPosition()
    px, py = number(px), number(py)
    if not (cx and cy and scale and px and py) or scale <= 0 then
        return nil
    end
    local dx, dy = px / scale - cx, py / scale - cy
    if dx == 0 and dy == 0 then
        return nil
    end
    return math.deg(math.atan2(dy, dx)) % 360
end

-- The drag in progress: the minimap shape read when it started, and the last whole-degree angle
-- applied (a frame whose angle has not changed does nothing).
local dragShape, dragAngle

-- One drag step: follow the cursor around the rim. Whole degrees, so a drag back to 150 clears the
-- saved angle.
local function dragStep()
    local angle = cursorAngle()
    if not angle then
        return
    end
    angle = math.floor(angle + 0.5) % 360
    if angle == dragAngle then
        return
    end
    dragAngle = angle
    store("angle", angle ~= DEFAULT_ANGLE and angle or nil)
    place(dragShape)
end

local function startDrag(self)
    dragShape, dragAngle = MinimapButton.Shape(), nil
    self:SetScript("OnUpdate", dragStep)
end

local function stopDrag(self)
    self:SetScript("OnUpdate", nil)
    dragShape, dragAngle = nil, nil
end

-- ---------------------------------------------------------------------------------------------
-- The button
-- ---------------------------------------------------------------------------------------------

-- The file path of one of VaultComponentsLib's textures, or nil.
local function texturePath(name)
    for _, info in ipairs(VCL.TextureList()) do
        if info.name == name then
            return info.path
        end
    end
    return nil
end

local function disc(parent, layer, subLevel, size, spec)
    local texture = parent:CreateTexture(nil, layer, nil, subLevel)
    texture:SetSize(size, size)
    texture:SetPoint("CENTER")
    VCL.Paint(texture, spec)
    return texture
end

local function showTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    ns.Launcher.FillTooltip(GameTooltip)
    if not MinimapButton.IsLocked() then
        GameTooltip:AddLine(L["Drag: move around the minimap"])
    end
    GameTooltip:Show()
end

local function create()
    local minimap = minimapFrame()
    if button or not minimap or not ns.Launcher then
        return button
    end
    local b = CreateFrame("Button", nil, minimap)
    b:SetFrameStrata("MEDIUM")
    b:SetFixedFrameStrata(true)
    b:SetFrameLevel(8)
    b:SetFixedFrameLevel(true)
    b:SetSize(SIZE, SIZE)
    b:RegisterForClicks("AnyUp")
    b:RegisterForDrag("LeftButton")

    b.ring = disc(b, "BACKGROUND", 0, SIZE, { texture = "round-full", color = "$primary" })
    b.disc = disc(b, "BACKGROUND", 1, SIZE - RING_INSET * 2, { texture = "round-full", color = "black/85" })

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ICON_SIZE, ICON_SIZE)
    b.icon:SetPoint("CENTER")
    b.icon:SetTexture(ns.Launcher.Icon())
    local maskPath = texturePath("round-full")
    if maskPath then
        b.mask = b:CreateMaskTexture(nil, "ARTWORK")
        b.mask:SetAllPoints(b.icon)
        b.mask:SetTexture(maskPath, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        b.icon:AddMaskTexture(b.mask)
    end

    b.hover = disc(b, "OVERLAY", 0, SIZE - RING_INSET * 2, { texture = "round-full", color = "white/15" })
    b.hover:SetBlendMode("ADD")
    b.hover:Hide()

    b:SetScript("OnClick", function(_, mouseButton)
        ns.Launcher.Open(mouseButton)
    end)
    b:SetScript("OnEnter", function(self)
        self.hover:Show()
        showTooltip(self)
    end)
    b:SetScript("OnLeave", function(self)
        self.hover:Hide()
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStart", function(self)
        if MinimapButton.IsLocked() then
            return
        end
        GameTooltip:Hide()
        startDrag(self)
    end)
    b:SetScript("OnDragStop", function(self)
        if self:GetScript("OnUpdate") then
            dragStep()
        end
        stopDrag(self)
    end)
    b:SetScript("OnHide", stopDrag)

    button = b
    place()
    b:SetShown(not MinimapButton.IsHidden())
    return b
end

-- ---------------------------------------------------------------------------------------------
-- Settings
-- ---------------------------------------------------------------------------------------------

--- Shows (true) or hides (false) the button, and saves the choice.
function MinimapButton.SetShown(shown)
    store("hide", not shown or nil)
    if button then
        button:SetShown(shown and true or false)
    end
end

--- Locks (true) or unlocks (false) the button's position, and saves the choice. Locking ends a
--- drag in progress.
function MinimapButton.SetLocked(locked)
    store("lock", locked and true or nil)
    if button and locked then
        stopDrag(button)
    end
end

--- Puts the button back at 150 degrees.
function MinimapButton.Reset()
    store("angle", nil)
    place()
end

--- One line for the About page and /vui minimap: "Minimap button: shown at 150 degrees".
function MinimapButton.Describe()
    if not button then
        return L["Minimap button: not available"]
    end
    if MinimapButton.IsHidden() then
        return L["Minimap button: hidden"]
    end
    local degrees = math.floor(MinimapButton.Angle() + 0.5)
    if MinimapButton.IsLocked() then
        return string.format(L["Minimap button: shown at %d degrees, locked"], degrees)
    end
    return string.format(L["Minimap button: shown at %d degrees"], degrees)
end

ns.Events.Register(owner, "PLAYER_LOGIN", function()
    create()
end)

ns.MinimapButton = MinimapButton
