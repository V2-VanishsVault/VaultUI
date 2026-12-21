-- The library's own textures: white or neutral shapes, tinted at run time (scripts/textures.ts),
-- and the texture packs other AddOns add (VaultUI Media is one; ADR-0048, contract 0.8).
--
-- Media/Textures/Manifest.lua (generated) lists ours; a pack hands its own manifest to AddPack.
-- This file turns names into paths, registers textures with LibSharedMedia through VCL.Media as
-- "Vault <Title>", and resolves the texture names recipes use in layers.
--
--   ns.Textures.Path(name)       a texture's file path (ours or a pack's), or nil
--   ns.Textures.Info(name)       its manifest entry (width, height, kind, slice, tile, ext), or nil
--   ns.Textures.IsMissing(name)  true for a pack texture whose file the client does not know yet
--   ns.Textures.Resolve(name)    a path for a recipe's texture name (ours, an LSM key, or a path)
--   ns.Textures.Round(px)        the rounded-rectangle texture name nearest a corner radius
--   ns.Textures.RoundAtOrBelow(px) the largest rounded texture at or below a radius (since 0.8)
--   ns.Textures.Stroke(name)     an outline texture's stroke width in texels, or nil (since 0.8)
--   ns.Textures.FULL             radii at or above it are "full": a pill or a circle (ADR-0041)
--   ns.Textures.SwapMask(t, a, b) take mask (or mask group) `a` off texture `t`, put `b` on
--   VCL.TextureList(kind)        the textures as new tables, sorted by name (since contract 0.7;
--                                pack textures, `pack`, `ext` and `lsmName` since contract 0.8)
--   VCL.Textures.AddPack(pack)   adds another AddOn's textures (since contract 0.8)
--
-- Every LibSharedMedia registration checks C_UIFileAsset.IsKnownFile first (spec section 2). A
-- file added while the game is running is unknown until the client restarts, and LSM refuses
-- files the client does not know, so an unknown file is skipped and one chat line per session
-- says to restart. A pack texture whose file is unknown resolves to "white".
-- luacheck: read globals C_UIFileAsset
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local Textures = {}

Textures.FOLDER = "Interface\\AddOns\\VaultComponentsLib\\Media\\Textures\\"

-- The contract major this library speaks; a pack built for a newer major is refused.
Textures.CONTRACT_MAJOR = 0

-- The default blend mode for each kind of texture.
Textures.BLEND = { fill = "BLEND", highlight = "ADD", shade = "BLEND", mask = "BLEND", bar = "BLEND" }

local manifest = ns.TextureManifest or {}

-- entries[name] = { info = manifest entry, folder = "...\\", pack = name or nil, lsmName, missing }
local entries = {}
local names = {} -- every entry's name, sorted

local function sortNames()
    table.sort(names)
end

-- The restart line: one per session. Core/Media.lua prints the same line for its own refusals;
-- when it exposes ns.Media.TellRestart (or the font code ns.NoteRestart), that one is used so the
-- library prints the line once in all.
local restartNoted = false
local function noteRestart()
    local shared = (ns.Media and ns.Media.TellRestart) or ns.NoteRestart
    if shared and shared ~= noteRestart then
        return shared()
    end
    if restartNoted then
        return
    end
    restartNoted = true
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("VaultComponentsLib: Restart the game to load new files.")
    end
end

--- True when the client knows the file (or cannot say: no C_UIFileAsset).
local function isKnown(path)
    if C_UIFileAsset and C_UIFileAsset.IsKnownFile then
        local ok, known = pcall(C_UIFileAsset.IsKnownFile, path)
        return ok and known and true or false
    end
    return true
end

local function pathOf(entry, name)
    return entry.folder .. name .. "." .. (entry.info.ext or "tga")
end

--- The manifest entry for a texture (ours or a pack's), or nil.
function Textures.Info(name)
    local entry = entries[name]
    return entry and entry.info or nil
end

--- True for a pack texture whose file the client does not know (Path resolves it to "white").
function Textures.IsMissing(name)
    local entry = entries[name]
    return entry ~= nil and entry.missing == true
end

-- Pack textures already reported as missing, so each is reported once.
local reportedMissing = {}

--- The file path of a texture, or nil when there is none by that name. A pack texture whose file
--- the client does not know resolves to the "white" texture and is reported once.
function Textures.Path(name)
    local entry = entries[name]
    if not entry then
        return nil
    end
    if entry.missing then
        if not reportedMissing[name] then
            reportedMissing[name] = true
            noteRestart()
        end
        local white = entries.white
        return white and pathOf(white, "white") or "Interface\\Buttons\\WHITE8X8"
    end
    return pathOf(entry, name)
end

--- "bevel-highlight" -> "Vault Bevel Highlight".
function Textures.Label(name)
    local words = {}
    for word in string.gmatch(name, "[^%-]+") do
        words[#words + 1] = string.upper(string.sub(word, 1, 1)) .. string.sub(word, 2)
    end
    return "Vault " .. table.concat(words, " ")
end

--- A path for a texture name in a recipe: one of ours or a pack's ("gloss"), else a LibSharedMedia
--- background or statusbar key ("Vault Gloss", another AddOn's "Smooth"), else a file path
--- (anything with a backslash or slash). nil when nothing matches.
function Textures.Resolve(name)
    if type(name) ~= "string" then
        return name
    end
    local own = Textures.Path(name)
    if own then
        return own
    end
    if string.find(name, "[\\/]") then
        return name
    end
    local path = ns.Media.Fetch("background", name, false) or ns.Media.Fetch("statusbar", name, false)
    return path or nil
end

-- The LSM types a manifest entry registers under: its own list; kind "bar" is always statusbar.
local function lsmTypes(info)
    local types = info.lsm or {}
    if info.kind == "bar" then
        local has = false
        for _, t in ipairs(types) do
            has = has or t == "statusbar"
        end
        if not has then
            local copy = { "statusbar" }
            for _, t in ipairs(types) do
                copy[#copy + 1] = t
            end
            types = copy
        end
    end
    return types
end

-- Adds one texture and registers it with LSM when its manifest asks. Returns false for a name
-- that is already taken.
local function add(name, info, folder, pack)
    if entries[name] then
        return false
    end
    local entry = { info = info, folder = folder, pack = pack }
    entries[name] = entry
    names[#names + 1] = name
    local types = lsmTypes(info)
    -- Every pack texture's file is checked, LSM types or not (sprites, masks and sheets have
    -- none), so any of them that the client does not know yet resolves to "white".
    if #types == 0 and pack == nil then
        return true
    end
    local path = pathOf(entry, name)
    if not isKnown(path) then
        entry.missing = pack ~= nil
        noteRestart()
        return true
    end
    if #types == 0 then
        return true
    end
    local label = Textures.Label(name)
    local taken = false
    for _, mediatype in ipairs(types) do
        if ns.Media.Register(mediatype, label, path) then
            taken = true
        end
    end
    if taken then
        entry.lsmName = label
    end
    return true
end

-- Our own textures, in name order (so LSM sees a stable order).
local own = {}
for name in pairs(manifest) do
    own[#own + 1] = name
end
table.sort(own)
for _, name in ipairs(own) do
    add(name, manifest[name], Textures.FOLDER, nil)
end
sortNames()

-- Corner radii with a "round-<r>" texture, smallest first (the library's own only).
local radii = {}
for name in pairs(manifest) do
    local r = tonumber(string.match(name, "^round%-(%d+)$"))
    if r then
        radii[#radii + 1] = r
    end
end
table.sort(radii)

-- A radius at or above this is "full" (the radius token full is 9999).
Textures.FULL = 9999

--- The rounded-rectangle texture nearest a corner radius in UI units ("round-6"), "round-full"
--- for "full" sized radii (>= 9999), nil for 0 or less. A radius halfway between two textures
--- takes the smaller one (11 gives "round-10"). The painter draws "full" masks with the pill caps
--- instead (ADR-0041); "round-full" is a plain disc.
function Textures.Round(px)
    if type(px) ~= "number" or px <= 0 then
        return nil
    end
    if px >= Textures.FULL or #radii == 0 then
        return manifest["round-full"] and "round-full" or nil
    end
    local best = radii[1]
    for _, r in ipairs(radii) do
        if math.abs(r - px) < math.abs(best - px) then
            best = r
        end
    end
    return "round-" .. best
end

--- The largest rounded-rectangle texture at or below a corner radius in UI units ("round-6" for
--- 6.5), nil when the radius is below the smallest one. A framed part's inner mask uses it: the
--- inner corner is the outer radius less the frame width (since contract 0.8, ADR-0057).
function Textures.RoundAtOrBelow(px)
    if type(px) ~= "number" or px <= 0 then
        return nil
    end
    if px >= Textures.FULL then
        return manifest["round-full"] and "round-full" or nil
    end
    local best
    for _, r in ipairs(radii) do
        if r <= px + 1e-6 then
            best = r
        end
    end
    return best and ("round-" .. best) or nil
end

--- An outline texture's stroke width in texels (the manifest's `stroke`: "focus-ring",
--- "field-ring"), or nil. A textured ring is placed its offset plus this outside its part
--- (since contract 0.8).
function Textures.Stroke(name)
    local info = Textures.Info(name)
    return info and info.stroke or nil
end

-- Calls fn for each MaskTexture in `mask`: one MaskTexture, or a group (a list with vclGroup set).
local function eachMask(mask, fn)
    if not mask then
        return
    end
    if mask.vclGroup then
        for i = 1, #mask do
            fn(mask[i])
        end
    else
        fn(mask)
    end
end

--- Takes mask `old` off `texture` and puts mask `new` on. Each is nil, one MaskTexture, or a group:
--- a list of MaskTextures with vclGroup = true, all of which clip (the pill's two caps, ADR-0041).
--- The caller skips the call when nothing changed.
function Textures.SwapMask(texture, old, new)
    eachMask(old, function(m)
        texture:RemoveMaskTexture(m)
    end)
    eachMask(new, function(m)
        texture:AddMaskTexture(m)
    end)
end

local KINDS = { fill = true, highlight = true, shade = true, mask = true, bar = true }

--- Adds a texture pack: pack = { name, version, contract, folder, manifest }. Its textures join
--- VCL.TextureList with `pack` set and register with LSM after IsKnownFile, as ours do. A name
--- that is already taken (ours or an earlier pack's) and an entry with an unknown kind are
--- skipped. Returns true, or false and "contract" for a pack built for a newer contract major.
function Textures.AddPack(pack)
    if
        type(pack) ~= "table"
        or type(pack.name) ~= "string"
        or type(pack.folder) ~= "string"
        or type(pack.manifest) ~= "table"
    then
        error("VCL.Textures.AddPack(pack): pack needs a name, a folder and a manifest", 2)
    end
    local major = tonumber(string.match(tostring(pack.contract or ""), "^(%d+)%.%d+"))
    if not major or major > Textures.CONTRACT_MAJOR then
        return false, "contract"
    end
    local folder = string.gsub(pack.folder, "[\\/]+$", "") .. "\\"
    local list = {}
    for name, info in pairs(pack.manifest) do
        if type(name) == "string" and type(info) == "table" and KINDS[info.kind] then
            list[#list + 1] = name
        end
    end
    table.sort(list)
    for _, name in ipairs(list) do
        add(name, pack.manifest[name], folder, pack.name)
    end
    sortNames()
    return true
end

--- The textures as new tables, sorted by name: { name, label, path, width, height, kind, blend,
--- slice, stroke, tile, ext, pack, lsmName } (stroke since contract 0.8). `label` is the
--- LibSharedMedia-style name, `lsmName` the name it is registered under (nil when it is not
--- registered), `pack` the pack's name (nil for ours), `blend` the kind's default blend mode.
--- Only the textures of `kind` when it is given.
function Textures.List(kind)
    local out = {}
    for _, name in ipairs(names) do
        local entry = entries[name]
        local info = entry.info
        if kind == nil or info.kind == kind then
            out[#out + 1] = {
                name = name,
                label = Textures.Label(name),
                path = Textures.Path(name),
                width = info.width,
                height = info.height,
                kind = info.kind,
                blend = Textures.BLEND[info.kind],
                slice = info.slice,
                stroke = info.stroke,
                tile = info.tile,
                ext = info.ext or "tga",
                pack = entry.pack,
                lsmName = entry.lsmName,
            }
        end
    end
    return out
end

-- The IsKnownFile gate and the restart note, shared with Core/IconSets.lua (internal, since 0.9).
Textures.IsKnown = isKnown
Textures.NoteRestart = noteRestart

VCL.TextureList = Textures.List
VCL.Textures = { AddPack = Textures.AddPack }
ns.Textures = Textures
