-- Contract 0.8 groundwork (unit M2 of docs/plan/vcl-media.md): the .toc's SavedVariables, load
-- order and licence line, and the WoW stubs the 0.8 code units rely on (spec section 10.2).

local function readToc()
    local file = assert(io.open("addons/VaultComponentsLib/VaultComponentsLib.toc", "r"))
    local meta, files = {}, {}
    for line in file:lines() do
        local key, value = string.match(line, "^## ([^:]+):%s*(.*)$")
        if key then
            meta[key] = value
        elseif line ~= "" and string.sub(line, 1, 1) ~= "#" then
            files[#files + 1] = line
        end
    end
    file:close()
    return meta, files
end

local function indexOf(list, value)
    for i, v in ipairs(list) do
        if v == value then
            return i
        end
    end
end

local function newSession(opts)
    local session = Harness.new(opts)
    return session, session.env, session.world
end

describe("VaultComponentsLib.toc (contract 0.8)", function()
    it("declares VaultComponentsLibDB, loaded before the files run", function()
        local meta = readToc()
        assert.are.equal("VaultComponentsLibDB", meta.SavedVariables)
        assert.are.equal("1", meta.LoadSavedVariablesFirst)
    end)

    it("gets its saved table back in the next session", function()
        local session = Harness.new({ saved = { VaultComponentsLibDB = { fonts = { disabled = { x = true } } } } })
        session:boot({ "VaultComponentsLib" })
        assert.is_true(session.env.VaultComponentsLibDB.fonts.disabled.x)
        assert.is_true(session:logout().VaultComponentsLibDB.fonts.disabled.x)
    end)

    it("names the fonts' own licences in X-License", function()
        local meta = readToc()
        assert.truthy(string.find(meta["X-License"], "Media\\Fonts (each font's own licence", 1, true))
        assert.truthy(string.find(meta["X-License"], "Libs (each library's own license", 1, true))
    end)

    it("loads the font catalog and Fonts after Media, BarEffects and Glow after Animate", function()
        local _, files = readToc()
        local media = indexOf(files, "Core\\Media.lua")
        assert.are.equal(media + 1, indexOf(files, "Media\\Fonts\\Catalog.lua"))
        assert.are.equal(media + 2, indexOf(files, "Core\\Fonts.lua"))
        local animate = indexOf(files, "Core\\Animate.lua")
        assert.are.equal(animate + 1, indexOf(files, "Core\\BarEffects.lua"))
        assert.are.equal(animate + 2, indexOf(files, "Core\\Glow.lua"))
        assert.is_true(indexOf(files, "Core\\Secrets.lua") < media)
        assert.is_true(indexOf(files, "Core\\Textures.lua") < animate)
    end)
end)

describe("Select in contract 0.8 (ADR-0054, amended in place)", function()
    local function read(path)
        local file = assert(io.open(path, "r"))
        local text = file:read("*a")
        file:close()
        return text
    end

    it("loads the popup after Icons, the recipe before Base and the component after ScrollArea", function()
        local _, files = readToc()
        assert.are.equal(indexOf(files, "Core\\Icons.lua") + 1, indexOf(files, "Core\\Popup.lua"))
        local recipe = indexOf(files, "Styles\\Base\\Select.lua")
        assert.are.equal(indexOf(files, "Styles\\Base\\ScrollArea.lua") + 1, recipe)
        assert.is_true(recipe < indexOf(files, "Styles\\Base.lua"))
        assert.are.equal(indexOf(files, "Components\\ScrollArea.lua") + 1, indexOf(files, "Components\\Select.lua"))
    end)

    it("documents Select, the popup functions and Fonts.Status as since contract 0.8", function()
        local select = read("addons/VaultComponentsLib/contracts/Components/Select.lua")
        assert.truthy(string.find(select, "function VCL.Select(parent, props) end", 1, true))
        assert.truthy(string.find(select, "@class VCL.SelectItem: VCL.Widget, Button", 1, true))
        assert.truthy(string.find(select, "since contract 0.8", 1, true))
        local lib = read("addons/VaultComponentsLib/contracts/VaultComponentsLib.lua")
        assert.truthy(string.find(lib, "function VCL.IsPopupOpen() end", 1, true))
        assert.truthy(string.find(lib, "function VCL.ClosePopups() end", 1, true))
        local fonts = read("addons/VaultComponentsLib/contracts/Fonts.lua")
        assert.truthy(string.find(fonts, "function Fonts.Status(family) end", 1, true))
    end)

    it("exposes them at run time", function()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        assert.are.equal("function", type(VCL.Select))
        assert.are.equal("function", type(VCL.IsPopupOpen))
        assert.are.equal("function", type(VCL.ClosePopups))
        assert.are.equal("function", type(VCL.Fonts.Status))
    end)
end)

describe("contracts/Fonts.lua (contract 0.8, amended by ADR-0052)", function()
    it("has no font import", function()
        local file = assert(io.open("addons/VaultComponentsLib/contracts/Fonts.lua", "r"))
        local text = file:read("*a")
        file:close()
        assert.is_nil(string.find(text, "function Fonts.Import", 1, true))
        assert.is_nil(string.find(text, "function Fonts.RemoveImport", 1, true))
        assert.is_nil(string.find(text, "VCL.FontImport", 1, true))
        assert.is_nil(string.find(text, '"import"', 1, true))
        assert.truthy(string.find(text, "@field fonts { disabled: table<string, true> }", 1, true))
    end)

    -- It pinned 0.8 while 0.8 was amended in place; ADR-0071 moves the contract to 0.9.
    it("moves contracts/VaultComponentsLib.lua to contract 0.9 (ADR-0071)", function()
        local file = assert(io.open("addons/VaultComponentsLib/contracts/VaultComponentsLib.lua", "r"))
        local text = file:read("*a")
        file:close()
        assert.truthy(string.find(text, "public API, contract 0.9 ", 1, true))
    end)
end)

describe("Stubs for contract 0.8", function()
    it("reports world.locale from GetLocale, enUS by default", function()
        local _, env = newSession()
        assert.are.equal("enUS", env.GetLocale())
        local _, env2, world2 = newSession()
        world2.locale = "ruRU"
        assert.are.equal("ruRU", env2.GetLocale())
    end)

    it("gives secret health, refuses secret arguments and refused units", function()
        local _, env, world = newSession()
        assert.is_true(Harness.isSecret(env.UnitHealth("player")))
        assert.are.equal(100, Harness.reveal(env.UnitHealth("player")))
        assert.are.equal(100, env.UnitHealthMax("player"))
        assert.is_true(Harness.isSecret(env.UnitPower("player")))
        assert.are.equal(50, Harness.reveal(env.UnitPower("player", 0)))
        assert.are.equal(100, env.UnitPowerMax("player"))
        world.units.target = { health = 30, healthMax = 120, refused = false }
        assert.is_true(Harness.isSecret(env.UnitHealthMax("target")))
        assert.has_error(function()
            env.UnitHealth(Harness.secret("player"))
        end, "refuses secret arguments")
        world.units.arena1 = { health = 1, healthMax = 1, refused = true }
        assert.has_error(function()
            env.UnitHealthPercent("arena1", true)
        end, "restricted")
        assert.are.equal("UnitHealthPercent", world.unitCalls[#world.unitCalls][1])
    end)

    it("evaluates curves and the percent calls through them, secret", function()
        local _, env, world = newSession()
        local curve = env.C_CurveUtil.CreateCurve()
        curve:AddPoint(1, 1)
        curve:AddPoint(0, 0)
        assert.are.equal(2, curve:GetPointCount())
        assert.near(0.25, curve:Evaluate(0.25), 1e-9)
        assert.are.equal(1, curve:Evaluate(5))
        curve:SetType(env.Enum.LuaCurveType.Step)
        assert.are.equal(0, curve:Evaluate(0.99))
        assert.has_error(function()
            curve:Evaluate(Harness.secret(0.5))
        end, "refuses secret arguments")

        world.units.player.health = 30
        local gate = env.C_CurveUtil.CreateCurve()
        gate:SetType(env.Enum.LuaCurveType.Step)
        gate:AddPoint(0, 1)
        gate:AddPoint(0.35, 0)
        local pct = env.UnitHealthPercent("player", true)
        assert.is_true(Harness.isSecret(pct))
        assert.near(0.3, Harness.reveal(pct), 1e-9)
        assert.are.equal(1, Harness.reveal(env.UnitHealthPercent("player", true, gate)))
        assert.are.equal(0.5, Harness.reveal(env.UnitPowerPercent("player", 0, false)))
    end)

    it("gates alpha from a boolean and records the secret aspect", function()
        local _, env = newSession()
        local frame = env.CreateFrame("Frame")
        local Alpha = env.Enum.SecretAspect.Alpha
        assert.are.equal(128, Alpha)
        frame:SetAlphaFromBoolean(false, 1, 0)
        assert.are.equal(0, frame:GetAlpha())
        assert.is_false(frame:HasSecretAspect(Alpha))
        frame:SetAlphaFromBoolean(Harness.secret(true), 1, 0)
        assert.is_true(Harness.isSecret(frame:GetAlpha()))
        assert.are.equal(1, Harness.reveal(frame:GetAlpha()))
        assert.is_true(frame:HasSecretAspect(Alpha))
        local texture = frame:CreateTexture()
        texture:SetAlpha(Harness.secret(0.5))
        assert.is_true(texture:HasSecretAspect(Alpha))
        assert.has_error(function()
            frame:HasSecretAspect(Harness.secret(Alpha))
        end, "refuses secret arguments")
        assert.are.equal(
            255,
            (function()
                local f = env.CreateFrame("Frame")
                f:SetAlphaFromBoolean(true)
                return f:GetAlpha()
            end)()
        )
    end)

    it("can answer HasSecretAspect with a secret", function()
        local _, env, world = newSession()
        world.secretAspectAnswers = "secret"
        local frame = env.CreateFrame("Frame")
        assert.is_true(Harness.isSecret(frame:HasSecretAspect(env.Enum.SecretAspect.Alpha)))
    end)

    it("records StatusBar interpolation and the BarValue aspect", function()
        local _, env = newSession()
        local bar = env.CreateFrame("StatusBar")
        bar:SetMinMaxValues(0, Harness.secret(100), env.Enum.StatusBarInterpolation.ExponentialEaseOut)
        assert.is_true(bar:HasSecretAspect(env.Enum.SecretAspect.BarValue))
        assert.are.equal(1, bar._minMaxInterpolation)
        bar:SetValue(Harness.secret(40), env.Enum.StatusBarInterpolation.ExponentialEaseOut)
        assert.are.equal(1, bar._interpolation)
        assert.has_error(function()
            bar:SetValue(1, 7)
        end, "StatusBarInterpolation")
    end)

    it("records SetClipsChildren, scroll animations and known files", function()
        local _, env, world = newSession()
        local frame = env.CreateFrame("Frame")
        frame:SetClipsChildren(true)
        assert.is_true(frame._clipsChildren)
        local group = frame:CreateTexture():CreateAnimationGroup()
        local scroll = group:CreateAnimation("TextureCoordTranslation")
        scroll:SetOffset(1, 0)
        assert.are.same({ 1, 0 }, scroll._offset)
        world.unknownFiles["Interface\\AddOns\\X\\a.ttf"] = true
        assert.is_false(env.C_UIFileAsset.IsKnownFile("Interface\\AddOns\\X\\a.ttf"))
        assert.has_error(function()
            env.C_UIFileAsset.IsKnownFile(Harness.secret("x"))
        end, "refuses secret arguments")
        local fired = false
        local timer = env.C_Timer.NewTimer(1, function()
            fired = true
        end)
        timer:Cancel()
        assert.is_true(timer:IsCancelled())
        assert.is_false(fired)
    end)
end)

describe("The web look in contract 0.8 (ADR-0057)", function()
    local function read(path)
        local file = assert(io.open(path, "r"))
        local text = file:read("*a")
        file:close()
        return text
    end

    it("documents the shared additions in contracts/VaultComponentsLib.lua", function()
        local lib = read("addons/VaultComponentsLib/contracts/VaultComponentsLib.lua")
        for _, needle in ipairs({
            "function ColorApi.MixSRGB(r1, g1, b1, r2, g2, b2, p) end",
            "function ColorApi.MixOKLCH(r1, g1, b1, r2, g2, b2, p) end",
            "---@class VCL.FrameSpec",
            "---@class VCL.RingSpec",
            "---@field frame? VCL.FrameSpec|false",
            "---@field brightness? number",
            '---@field area? "outer"|"inner"',
            "---@field hold? number|true",
            "---@field stroke? number",
            "DEFAULT { units = 1.5 }",
            "switch-thumb-light",
            -- The aluminium thumb's roles and textures (thumb-body-* and thumb-dome are gone).
            "switch-thumb-sheen",
            "switch-thumb-bevel-light",
            "switch-thumb-bevel-shade",
            "thumb-brushed",
            "thumb-sheen",
            "thumb-bevel-light",
            "thumb-bevel-shade",
        }) do
            assert.truthy(string.find(lib, needle, 1, true), needle)
        end
        for _, gone in ipairs({ "thumb-body-inner", "thumb-body-outer", "thumb-dome" }) do
            assert.falsy(string.find(lib, gone, 1, true), gone)
        end
    end)

    it("exposes the color mixes and the painter's helpers at run time", function()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        local ns = session.ns.VaultComponentsLib
        assert.are.equal("function", type(VCL.Color.MixSRGB))
        assert.are.equal("function", type(VCL.Color.MixOKLCH))
        assert.are.equal("function", type(ns.Paint.FrameWidth))
        assert.are.equal("function", type(ns.Paint.ClipTo))
        assert.are.equal("function", type(ns.Textures.RoundAtOrBelow))
        assert.are.equal("function", type(ns.Textures.Stroke))
        -- Internal helpers stay off VCL.
        assert.is_nil(VCL.FrameWidth)
        assert.is_nil(VCL.ClipTo)
    end)

    it("has the stubs the web look needs: end delays, pixel scale, the cursor, two masks per frame", function()
        local _, env, world = newSession()
        local frame = env.CreateFrame("Frame")
        local anim = frame:CreateAnimationGroup():CreateAnimation("Scale")
        anim:SetEndDelay(3600)
        assert.are.equal(3600, anim._endDelay)
        assert.are.equal(3, env.PixelUtil.ConvertPixelsToUIForRegion(3, frame))
        world.pixelsPerUnit = 0.5
        assert.are.equal(6, env.PixelUtil.ConvertPixelsToUIForRegion(3, frame))
        world.cursor = { 120, 40 }
        assert.are.same({ 120, 40 }, { env.GetCursorPosition() })
        local texture = frame:CreateTexture()
        local a, b = frame:CreateMaskTexture(), frame:CreateMaskTexture()
        texture:AddMaskTexture(a)
        texture:AddMaskTexture(b)
        assert.are.equal(2, texture:GetNumMaskTextures())
    end)
end)
