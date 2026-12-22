-- ns.ButtonFace (internal, since contract 0.8, ADR-0057): the web look's button effects, shared by
-- Button and IconButton (docs/plan/web-look.md, sections 5.1, 5.2 and 6).
--
-- A button's frames, all our own, by frame level relative to the button (n):
--   n    the button: its root box (shadow, frame, resting face, focus ring)
--   n+1  `hover`: a container the hover face fades in and out on; its box frame sits inside it,
--        so the box's opacity and the fade never share a region (one alpha source per region)
--   n+2  `ripple`: a box frame that paints only geometry (a framed part's inner mask, no fills)
--        and the two ripple textures clipped to it
--   n+3  `content`: the label (Button) or the icon (IconButton), above every face
--
-- Parts it reads from the resolved style: `hoverFace` (a box part; none means no hover face),
-- `ripple` ({ color }; none means no ripple) and the root's `pressScale` (a plain number; none
-- or 1 means no press scale). Effects:
--   hover face  Fade on the container from its current alpha to 1 or 0 over `emphasis` (IN_OUT);
--               a forced hover (forceStates) sets alpha 1 at once
--   press scale Scale 1 -> pressScale, held (hold = true) until release; release plays
--               pressScale -> 1; both `fast`. Reduced motion skips both (VCL.Animate)
--   ripple      round-full scaled 0.001 -> 1 and faded .58 -> 0 together over 0.62 s (OUT),
--               2.45 x the longer side, centred on the cursor (the centre when the cursor is
--               secret, unknown or outside), only for a left-button press on an enabled button,
--               never under reduced motion; two textures used in turn
-- The last groups played are kept on the face (fadeGroup, pressGroup, releaseGroup, rippleGroup)
-- for specs and the Testing page's probes.
-- Nothing here reads a secret: cursor and frame numbers go through ns.Secrets.Number first.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Paint, Animate, Secrets = ns.Paint, ns.Animate, ns.Secrets
local max = math.max

local ButtonFace = {}

ButtonFace.RIPPLE_SIZE = 2.45
ButtonFace.RIPPLE_DURATION = 0.62
ButtonFace.RIPPLE_ALPHA = 0.58
ButtonFace.RIPPLE_FROM = 0.001
ButtonFace.HOVER_DURATION = "emphasis"
ButtonFace.PRESS_DURATION = "fast"

-- The gradient variants and the theme tone each one paints (web-look.md section 3.2), in the
-- order the Components page shows them.
ButtonFace.TONES = {
    { "default", "primary" },
    { "secondary", "secondary" },
    { "tertiary", "tertiary" },
    { "success", "success" },
    { "info", "info" },
    { "warning", "warning" },
    { "destructive", "destructive" },
}

-- The other variants, in the order of web-look.md section 5.1's table. "neutral" is the old
-- name of outline-neutral (ADR-0039); "outline" is the primary tint, as "outline-primary".
ButtonFace.OTHER_VARIANTS = {
    "outline",
    "outline-primary",
    "outline-secondary",
    "outline-tertiary",
    "outline-neutral",
    "neutral",
    "ghost",
    "link",
}

-- Every Button and IconButton variant name, gradient tones first.
ButtonFace.VARIANTS = {}
for _, tone in ipairs(ButtonFace.TONES) do
    ButtonFace.VARIANTS[#ButtonFace.VARIANTS + 1] = tone[1]
end
for _, name in ipairs(ButtonFace.OTHER_VARIANTS) do
    ButtonFace.VARIANTS[#ButtonFace.VARIANTS + 1] = name
end

-- The ripple box's part for a root: the root's shape and frame width, no fills (color = false).
-- Since contract 0.9 the shape includes `shape` (ADR-0071), beside radius and mask; the frame
-- width is the ripple's inset. Cached per resolved root table, so the painter's skip-unchanged
-- checks hold.
local geometry = setmetatable({}, { __mode = "k" })

local function rippleGeometry(root)
    local part = geometry[root]
    if not part then
        local frame
        if type(root.frame) == "table" then
            frame = { width = root.frame.width or "DEFAULT", color = false }
        end
        part = { radius = root.radius, mask = root.mask, shape = root.shape, frame = frame }
        geometry[root] = part
    end
    return part
end

-- The hover face's part for a root: the hover face's own fields in the root's shape (radius and
-- mask; since contract 0.9 also `shape`, ADR-0071), as the web's ::after face inherits the
-- button's border radius. Since contract 0.9 the hover face's frame also takes the root frame's
-- width (its inset), keeping its own color, so it lines up inside a root frame of any width (Base's
-- hover face width is the root's, so Base looks the same). A host's `radius` prop or a
-- `parts.root.radius` therefore reshapes the hover face too. Cached per resolved hover table and
-- root, so the painter's skip-unchanged checks hold.
local shaped = setmetatable({}, { __mode = "k" })

local function hoverGeometry(hoverFace, root)
    local entry = shaped[hoverFace]
    if entry and entry.root == root then
        return entry.part
    end
    local part = {}
    for k, v in pairs(hoverFace) do
        part[k] = v
    end
    part.radius, part.mask, part.shape = root.radius, root.mask, root.shape
    if type(hoverFace.frame) == "table" and type(root.frame) == "table" then
        local frame = {}
        for k, v in pairs(hoverFace.frame) do
            frame[k] = v
        end
        frame.width = root.frame.width or "DEFAULT"
        part.frame = frame
    end
    shaped[hoverFace] = { root = root, part = part }
    return part
end

local function child(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(parent)
    return frame
end

-- Keeps the face frames at n+1, n+2 and n+3 above the button.
local function syncLevels(button, face)
    local level = Secrets.Number(button:GetFrameLevel(), 0)
    if face.level == level then
        return
    end
    face.level = level
    face.hover:SetFrameLevel(level + 1)
    face.ripple:SetFrameLevel(level + 2)
    face.content:SetFrameLevel(level + 3)
end

--- Creates a button's face frames and stores them as state.face. Call once, after Widget.Init and
--- before the first paint. Returns the face; its `content` frame is where the label or icon goes.
function ButtonFace.Attach(button, state)
    local face = { waves = {} }
    face.hover = child(button)
    face.hover:SetAlpha(0)
    face.hover:Hide()
    face.hoverBox = Paint.Box(child(face.hover))
    face.ripple = child(button)
    face.rippleBox = Paint.Box(face.ripple)
    face.content = child(button)
    state.face = face
    syncLevels(button, face)
    return face
end

-- The hover face's alpha right now: the running fade's estimate (GetAlpha still holds the fade's
-- start value until the group finishes), else the container's alpha.
local function currentAlpha(face)
    local fade = face.fade
    if fade then
        local elapsed = GetTime() - fade.start
        if fade.duration > 0 and elapsed >= 0 and elapsed < fade.duration then
            return fade.from + (fade.to - fade.from) * elapsed / fade.duration
        end
    end
    return Secrets.Number(face.hover:GetAlpha(), 0)
end

--- Fades the hover face in (on) or out. `instant` sets the alpha at once (a forced hover). A
--- button with no hover face keeps it hidden.
function ButtonFace.SetHover(button, on, instant)
    local face = button.vcl.face
    on = (on and face.hasHover) and true or false
    if face.hoverOn == on and not instant then
        return
    end
    face.hoverOn = on
    local target = on and 1 or 0
    local from = currentAlpha(face)
    if instant or from == target then
        Animate.Stop(face.hover, "hoverFace")
        face.fade = nil
        face.hover:SetAlpha(target)
        return
    end
    face.fade = {
        from = from,
        to = target,
        start = GetTime(),
        duration = Animate.Duration(ButtonFace.HOVER_DURATION, button.vcl.props.host),
    }
    face.fadeGroup = Animate.Fade(face.hover, from, target, {
        duration = ButtonFace.HOVER_DURATION,
        smoothing = "IN_OUT",
        key = "hoverFace",
        host = button.vcl.props.host,
        onFinished = function()
            face.fade = nil
            -- The group keeps its final alpha already; this makes it plain for every path.
            face.hover:SetAlpha(target)
        end,
    })
end

local function hideWaves(face)
    for _, wave in ipairs(face.waves) do
        Animate.Stop(wave, "ripple")
        wave:SetAlpha(0)
        wave:Hide()
    end
end

--- Paints the faces for a resolved style: the hover face box, the ripple geometry, the press
--- scale, and the hover face's target alpha for the painted states (forceStates included).
function ButtonFace.Apply(button, resolved)
    local state = button.vcl
    local face = state.face
    local parts, tokens = resolved.parts, resolved.tokens
    local root = parts.root or {}
    syncLevels(button, face)
    face.tokens = tokens

    local hoverFace = parts.hoverFace
    if type(hoverFace) == "table" then
        face.hasHover = true
        face.hover:Show()
        Paint.ApplyBox(face.hoverBox, hoverGeometry(hoverFace, root), tokens)
    elseif face.hasHover ~= false then
        face.hasHover = false
        face.hoverOn = false
        face.fade = nil
        Animate.Stop(face.hover, "hoverFace")
        face.hover:SetAlpha(0)
        face.hover:Hide()
    end

    local ripple = parts.ripple
    if type(ripple) == "table" and ripple.color ~= nil and ripple.color ~= false then
        face.rippleColor = ripple.color
        Paint.ApplyBox(face.rippleBox, rippleGeometry(root), tokens)
        for _, wave in ipairs(face.waves) do
            Paint.ClipTo(face.rippleBox, wave)
        end
    elseif face.rippleColor ~= nil then
        face.rippleColor = nil
        hideWaves(face)
    end

    local scale = Secrets.Number(root.pressScale)
    face.pressScale = (scale and scale > 0 and scale ~= 1) and scale or nil

    local forced = state.props.forceStates
    forced = type(forced) == "table" and forced or nil
    local forcedHover = forced ~= nil and forced.hover == true
    local hover = state.states.hover == true or forcedHover
    local disabled = state.states.disabled == true or (forced ~= nil and forced.disabled == true)
    ButtonFace.SetHover(button, hover and not disabled, forcedHover and not disabled)
end

-- The ripple's centre in the button's own units, from its bottom-left corner: the cursor when
-- every number is plain and the point is on the button, else the centre.
local function rippleCentre(button, w, h)
    local x, y = GetCursorPosition()
    x, y = Secrets.Number(x), Secrets.Number(y)
    local scale = Secrets.Number(button:GetEffectiveScale())
    local left, bottom = Secrets.Number(button:GetLeft()), Secrets.Number(button:GetBottom())
    if x and y and scale and scale > 0 and left and bottom then
        local px, py = x / scale - left, y / scale - bottom
        if px >= 0 and px <= w and py >= 0 and py <= h then
            return px, py
        end
    end
    return w / 2, h / 2
end

-- The next of the two ripple textures, made on first use and clipped to the ripple box.
local function nextWave(face)
    face.nextWave = (face.nextWave or 0) % 2 + 1
    local wave = face.waves[face.nextWave]
    if not wave then
        wave = face.ripple:CreateTexture(nil, "ARTWORK")
        wave:SetTexture(ns.Textures.Path("round-full"))
        wave:SetBlendMode("BLEND")
        wave:SetAlpha(0)
        face.waves[face.nextWave] = wave
    end
    Paint.ClipTo(face.rippleBox, wave)
    return wave
end

local function playRipple(button, face)
    if Animate.IsReducedMotion() then
        return
    end
    if button.IsAnchoringSecret then
        local secret = button:IsAnchoringSecret()
        if Secrets.IsSecret(secret) or secret == true then
            return
        end
    end
    local w, h = Secrets.Number(button:GetWidth()), Secrets.Number(button:GetHeight())
    if not w or not h or w <= 0 or h <= 0 then
        return
    end
    local r, g, b, a = ns.Color.Resolve(face.rippleColor, face.tokens)
    if not r then
        return
    end
    local cx, cy = rippleCentre(button, w, h)
    local size = ButtonFace.RIPPLE_SIZE * max(w, h)
    local wave = nextWave(face)
    wave:ClearAllPoints()
    wave:SetPoint("CENTER", face.ripple, "BOTTOMLEFT", cx, cy)
    wave:SetSize(size, size)
    wave:SetVertexColor(r, g, b, a)
    wave:Show()
    face.ripples = (face.ripples or 0) + 1
    face.rippleGroup = Animate.Group(wave, {
        {
            kind = "scale",
            from = ButtonFace.RIPPLE_FROM,
            to = 1,
            duration = ButtonFace.RIPPLE_DURATION,
            smoothing = "OUT",
        },
        {
            kind = "fade",
            from = ButtonFace.RIPPLE_ALPHA,
            to = 0,
            duration = ButtonFace.RIPPLE_DURATION,
            smoothing = "OUT",
        },
    }, { key = "ripple" })
end

--- A press (down) or its release. Down, on an enabled button: the held press scale, and for a
--- left-button press on a variant with a ripple, one ripple. Release: the scale back to 1.
--- `mouseButton` is the OnMouseDown argument (nil counts as the left button).
function ButtonFace.Press(button, down, mouseButton)
    local state = button.vcl
    local face = state.face
    if not down then
        if face.scaled then
            local scale = face.scaled
            face.scaled = nil
            Animate.Stop(button, "press")
            face.releaseGroup =
                Animate.Scale(button, scale, 1, { duration = ButtonFace.PRESS_DURATION, key = "release" })
        end
        return
    end
    if state.states.disabled == true or state.props.disabled == true or state.blocked == true then
        return
    end
    local scale = face.pressScale
    if scale and not Animate.IsReducedMotion() then
        Animate.Stop(button, "release")
        local group = Animate.Scale(button, 1, scale, {
            duration = ButtonFace.PRESS_DURATION,
            smoothing = "OUT",
            hold = true,
            key = "press",
        })
        face.scaled = group and scale or nil
        face.pressGroup = group
    end
    if face.rippleColor ~= nil and (mouseButton == nil or mouseButton == "LeftButton") then
        playRipple(button, face)
    end
end

ns.ButtonFace = ButtonFace
