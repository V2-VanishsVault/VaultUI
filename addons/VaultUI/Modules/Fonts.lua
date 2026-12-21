-- ns.Fonts: what the Font Manager page (Pages/Fonts.lua, id "fonts"; build spec vcl-media.md
-- section 5) needs from VCL.Fonts and LibSharedMedia, and the one font setting VaultUI keeps
-- itself.
--
--   Fonts.Families()                     VCL.Fonts.Families(): core and packs
--   Fonts.Others()                       the fonts other AddOns registered with LibSharedMedia
--   Fonts.IsHidden(name)                 another AddOn's font hidden from our choosers
--   Fonts.SetHidden(name, hidden)
--   Fonts.Choices(role, showAll)         a role's choices: "game", then the families that suit it
--   Fonts.Label(value)                   a chooser value's label
--
-- Saved: only VaultUIDB.global.fonts.hidden = { [LibSharedMedia name] = true } (account-wide).
-- Which of our families are on is VCL's (VaultComponentsLibDB, ADR-0047). There is no import of
-- the player's own font files (ADR-0052): a player's font comes in through any LibSharedMedia
-- AddOn and is listed in Others().
local _, ns = ...
local VCL = ns.VCL

local Fonts = {}

-- Which groups each chooser lists without "Show all" (section 5.2). Body also leaves out the
-- families marked headings-only. Headings lists every group, a pack's new group included.
local ROLE_GROUPS = {
    sans = { clean = true, futuristic = true, fantasy = true },
    mono = { mono = true },
    condensed = { condensed = true, mono = true },
}
Fonts.ROLES = { "sans", "display", "mono", "condensed" }

-- The folders our own font files live in; a LibSharedMedia font whose path starts with one is
-- ours, not another AddOn's.
local OUR_FOLDERS = {
    "interface\\addons\\vaultcomponentslib\\",
    "interface\\addons\\vaultui_media\\",
}

local function hiddenTable(create)
    if not (ns.DB and ns.DB.IsLoaded and ns.DB.IsLoaded()) then
        return nil
    end
    local global = ns.DB.Global()
    if type(global.fonts) ~= "table" then
        if not create then
            return nil
        end
        global.fonts = {}
    end
    if type(global.fonts.hidden) ~= "table" then
        if not create then
            return nil
        end
        global.fonts.hidden = {}
    end
    return global.fonts.hidden
end

--- Every family VCL.Fonts knows (core and packs), as VCL.Fonts.Families() gives them.
function Fonts.Families()
    if not VCL.Fonts then
        return {}
    end
    return VCL.Fonts.Families()
end

-- The paths our families resolve to now (lower case), so Others() can leave them out.
local function ourPaths()
    local out = {}
    if not VCL.Fonts then
        return out
    end
    for _, family in ipairs(VCL.Fonts.Families()) do
        for _, bold in ipairs({ false, true }) do
            local path, _, ok = VCL.Fonts.Path(family.key, bold)
            if ok and type(path) == "string" then
                out[string.lower(path)] = true
            end
        end
    end
    return out
end

local function isOurs(path, ours)
    if type(path) ~= "string" then
        return false
    end
    local lower = string.lower(path)
    if ours[lower] then
        return true
    end
    for _, folder in ipairs(OUR_FOLDERS) do
        if string.sub(lower, 1, #folder) == folder then
            return true
        end
    end
    return false
end

--- True when another AddOn's font `name` is hidden from our choosers.
function Fonts.IsHidden(name)
    local hidden = hiddenTable(false)
    return hidden ~= nil and hidden[name] == true
end

--- Hides another AddOn's font from our choosers, or shows it again. Saved account-wide.
function Fonts.SetHidden(name, hidden)
    if type(name) ~= "string" then
        return
    end
    local saved = hiddenTable(hidden == true)
    if saved then
        saved[name] = hidden == true or nil
    end
end

--- The fonts other AddOns (and LibSharedMedia's own defaults) registered, sorted by name without
--- regard to case: { name, path, hidden }. Ours (VCL, the media AddOn) are left out.
--- Paths come from LibSharedMedia's own table, not VCL.Media.Fetch: Fetch follows a player's
--- global font override, which would give every name the same path.
function Fonts.Others()
    local ours = ourPaths()
    local lsm = LibStub and LibStub("LibSharedMedia-3.0", true)
    local raw = lsm and lsm.HashTable and lsm:HashTable("font")
    local out = {}
    for _, name in ipairs(VCL.Media.List("font")) do
        local path
        if raw then
            path = raw[name]
        else
            path = VCL.Media.Fetch("font", name)
        end
        if not isOurs(path, ours) then
            out[#out + 1] = { name = name, path = path, hidden = Fonts.IsHidden(name) }
        end
    end
    table.sort(out, function(a, b)
        local la, lb = string.lower(a.name), string.lower(b.name)
        if la ~= lb then
            return la < lb
        end
        return a.name < b.name
    end)
    return out
end

local function suits(role, family)
    if role == "display" then
        return true
    end
    local groups = ROLE_GROUPS[role]
    if not groups or not groups[family.group] then
        return false
    end
    if role == "sans" and family.headingsOnly then
        return false
    end
    return true
end

--- The values a role's Select offers, in order: { value, label, font, groupKey } (build spec
--- select-and-swatch-picker.md section 7.1). First "game" (font "game", no group), then the
--- enabled, usable families of the groups that suit `role` ("sans", "display", "mono",
--- "condensed"; font = the family key, groupKey = its group). With `showAll`, every enabled,
--- usable family, then other AddOns' fonts that are not hidden ("lsm:<name>"; font = its file
--- path, groupKey "other").
function Fonts.Choices(role, showAll)
    local L = ns.L
    local out = { { value = "game", label = L["Game default"], font = "game" } }
    for _, family in ipairs(Fonts.Families()) do
        if family.enabled and family.usable and (showAll or suits(role, family)) then
            out[#out + 1] = { value = family.key, label = family.label, font = family.key, groupKey = family.group }
        end
    end
    if showAll then
        for _, other in ipairs(Fonts.Others()) do
            if not other.hidden then
                out[#out + 1] = {
                    value = "lsm:" .. other.name,
                    label = other.name,
                    font = type(other.path) == "string" and other.path or nil,
                    groupKey = "other",
                }
            end
        end
    end
    return out
end

--- The label of a chooser value: "Game default", a family's label, another AddOn's font name,
--- or the value itself for a family this session does not know.
function Fonts.Label(value)
    local L = ns.L
    if value == "game" then
        return L["Game default"]
    end
    if type(value) == "string" and string.sub(value, 1, 4) == "lsm:" then
        return string.sub(value, 5)
    end
    for _, family in ipairs(Fonts.Families()) do
        if family.key == value then
            return family.label
        end
    end
    return tostring(value)
end

ns.Fonts = Fonts
