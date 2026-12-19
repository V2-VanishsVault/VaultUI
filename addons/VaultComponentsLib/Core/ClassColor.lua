-- Class colors, read from the client at run time.
--
-- The class list comes from the client's own class info (GetNumClasses with C_CreatureInfo.
-- GetClassInfo or GetClassInfo), so nothing here names a class. Each color comes from, in order:
--   1. CUSTOM_CLASS_COLORS, the community convention other AddOns (ClassColors and friends) fill
--      in so players can pick their own class colors. Read only; when it offers RegisterCallback,
--      a change there repaints everything (ns.Style.Invalidate).
--   2. C_ClassColor.GetClassColor(classFile), the client's color.
--   3. RAID_CLASS_COLORS[classFile], Blizzard_SharedXML's table built from (2).
-- Every call is guarded: a missing API gives nil, never an error. Colors are copied as plain
-- numbers; a secret number is never read (Secrets.Number turns it into nil).
--
--   ns.ClassColor.Get(classFile)   r, g, b, 1 or nil; "player" is the player's class
--   ns.ClassColor.Classes()        the client's class files, in its order
--   ns.ClassColor.Generation()     bumps whenever the colors may have changed
--
-- Color references use it: "class:MAGE", "class:player" and the token "$class.MAGE" (a style may
-- override that token in tokens.color["class.MAGE"]). Gradient ids "class/MAGE" derive a gradient.
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local ClassColor = {}

local cache = {}
local classes = nil
local generation = 0
-- CUSTOM_CLASS_COLORS tables we registered a callback with (weak: never keep another AddOn's table).
local watched = setmetatable({}, { __mode = "k" })

local function plain(value)
    return ns.Secrets.Number(value)
end

-- A class file string from an API result, or nil when missing or secret.
local function classFile(value)
    if type(value) ~= "string" or ns.Secrets.IsSecret(value) or value == "" then
        return nil
    end
    return value
end

local function changed()
    cache = {}
    classes = nil
    generation = generation + 1
    if ns.Style then
        ns.Style.Invalidate()
    end
end

--- Registers with CUSTOM_CLASS_COLORS when it exists and offers RegisterCallback. Returns true
--- when a table was newly found, so the caller can repaint.
function ClassColor.Watch()
    local custom = CUSTOM_CLASS_COLORS
    if type(custom) ~= "table" or watched[custom] then
        return false
    end
    watched[custom] = true
    if type(custom.RegisterCallback) == "function" then
        pcall(custom.RegisterCallback, custom, changed)
    end
    return true
end

--- The client's class files ("WARRIOR", ...), in the order its class info gives them.
function ClassColor.Classes()
    if classes then
        return classes
    end
    local list, seen = {}, {}
    local count = type(GetNumClasses) == "function" and plain(GetNumClasses()) or 0
    for id = 1, count do
        local file
        if C_CreatureInfo and type(C_CreatureInfo.GetClassInfo) == "function" then
            local ok, info = pcall(C_CreatureInfo.GetClassInfo, id)
            file = ok and type(info) == "table" and classFile(info.classFile) or nil
        end
        if not file and type(GetClassInfo) == "function" then
            local ok, _, tag = pcall(GetClassInfo, id)
            file = ok and classFile(tag) or nil
        end
        if file and not seen[file] then
            seen[file] = true
            list[#list + 1] = file
        end
    end
    if #list == 0 then
        return list
    end
    classes = list
    return classes
end

-- The player's class file, or nil.
local function playerClass()
    if type(UnitClass) ~= "function" then
        return nil
    end
    local ok, _, file = pcall(UnitClass, "player")
    return ok and classFile(file) or nil
end

-- r, g, b from a table with r, g, b fields (CUSTOM_CLASS_COLORS, RAID_CLASS_COLORS), or nil.
local function fromFields(color)
    if type(color) ~= "table" then
        return nil
    end
    local r, g, b = plain(color.r), plain(color.g), plain(color.b)
    if r and g and b then
        return r, g, b
    end
    return nil
end

local function lookup(file)
    -- A table first seen here (an AddOn that loaded after ClassColors resolved a color in its main
    -- chunk) makes every color cached so far stale: drop them. changed() swaps the cache table,
    -- so the color computed now is still stored by Get.
    if ClassColor.Watch() then
        changed()
    end
    local custom = CUSTOM_CLASS_COLORS
    if type(custom) == "table" then
        local r, g, b = fromFields(custom[file])
        if r then
            return r, g, b
        end
    end
    if C_ClassColor and type(C_ClassColor.GetClassColor) == "function" then
        local ok, color = pcall(C_ClassColor.GetClassColor, file)
        if ok and type(color) == "table" and type(color.GetRGB) == "function" then
            local r, g, b = color:GetRGB()
            r, g, b = plain(r), plain(g), plain(b)
            if r and g and b then
                return r, g, b
            end
        end
    end
    if type(RAID_CLASS_COLORS) == "table" then
        return fromFields(RAID_CLASS_COLORS[file])
    end
    return nil
end

--- A class color as r, g, b, 1, or nil when the client does not know the class. "player" is the
--- player's own class.
function ClassColor.Get(file)
    if file == "player" then
        file = playerClass()
    end
    if type(file) ~= "string" then
        return nil
    end
    local hit = cache[file]
    if hit == nil then
        local r, g, b = lookup(file)
        hit = r and { r, g, b } or false
        cache[file] = hit
    end
    if not hit then
        return nil
    end
    return hit[1], hit[2], hit[3], 1
end

--- Resolves "player" to the player's class file; other names come back as they are.
function ClassColor.File(file)
    if file == "player" then
        return playerClass()
    end
    return file
end

function ClassColor.Generation()
    return generation
end

--- Forgets every cached color and repaints (tests, and when CUSTOM_CLASS_COLORS changes).
ClassColor.Refresh = changed

-- CUSTOM_CLASS_COLORS may come from an AddOn that loads after this one.
local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function()
    if ClassColor.Watch() then
        changed()
    end
end)

--- VCL.ClassColor(classFile): r, g, b, 1, or nil. "player" is the player's class.
function VCL.ClassColor(file)
    return ClassColor.Get(file)
end

--- VCL.ClassFiles(): the client's class files, in its order (a new table each call).
function VCL.ClassFiles()
    local out = {}
    for i, file in ipairs(ClassColor.Classes()) do
        out[i] = file
    end
    return out
end

ns.ClassColor = ClassColor
