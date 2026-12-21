-- ns.Fonts (Modules/Fonts.lua; build spec vcl-media.md section 5.1): the chooser lists by group,
-- other AddOns' fonts and the hidden list in VaultUIDB.global.fonts.hidden. There is no font
-- import (ADR-0052).

local MEDIA = "Interface\\AddOns\\VaultUI_Media\\Fonts"
local OTHER_PATH = "Interface\\AddOns\\OtherAddOn\\Other.ttf"

-- A pack like VaultUI Media's, with one family in each group (data only, no real files).
local function pack()
    local function file(key, name, family, cyrillic, command, path)
        return {
            key = key,
            name = name,
            family = family,
            weight = 400,
            file = path,
            cyrillic = cyrillic,
            command = command,
            tabular = false,
            bytes = 1,
            licence = "OFL-1.1",
        }
    end
    return {
        name = "VaultUI Media",
        version = "1.0.0",
        contract = "0.8",
        folder = MEDIA,
        files = {
            file("source-sans-3-regular", "Vault Source Sans 3", "source-sans-3", true, true, "S\\S-Regular.ttf"),
            file("lexend-regular", "Vault Lexend", "lexend", false, false, "L\\L-Regular.ttf"),
            file("fira-code-regular", "Vault Fira Code", "fira-code", true, true, "F\\F.ttf"),
            file("exo-2-regular", "Vault Exo 2", "exo-2", true, false, "E\\E.ttf"),
            file("cinzel-bold", "Vault Cinzel Bold", "cinzel", false, false, "C\\C-Bold.ttf"),
        },
        families = {
            ["source-sans-3"] = { label = "Source Sans 3", group = "clean", regular = "source-sans-3-regular" },
            lexend = { label = "Lexend", group = "clean", regular = "lexend-regular" },
            ["fira-code"] = { label = "Fira Code", group = "mono", regular = "fira-code-regular" },
            ["exo-2"] = { label = "Exo 2", group = "futuristic", regular = "exo-2-regular" },
            cinzel = { label = "Cinzel", group = "fantasy", bold = "cinzel-bold", headingsOnly = true },
        },
    }
end

local function boot(opts)
    opts = opts or {}
    local session = Harness.new({ saved = opts.saved })
    session.world.locale = opts.locale
    for _, path in ipairs(opts.unknown or {}) do
        session.world.unknownFiles[path] = true
    end
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    if not opts.noPack then
        assert(VCL.Fonts.AddCatalog(pack()))
    end
    VCL.Media.Register("font", "Spec Other Font", OTHER_PATH)
    return session, VCL, session.ns.VaultUI
end

local function values(list)
    local out = {}
    for i, item in ipairs(list) do
        out[i] = item.value
    end
    return out
end

local function has(list, value)
    for _, item in ipairs(list) do
        if item.value == value or item == value then
            return true
        end
    end
    return false
end

local function otherNames(Fonts)
    local out = {}
    for i, other in ipairs(Fonts.Others()) do
        out[i] = other.name
    end
    return out
end

describe("ns.Fonts", function()
    it("lists each chooser's groups only, game default first", function()
        local _, _, ns = boot()
        local Fonts = ns.Fonts
        assert.same({ "game", "atkinson-next", "lexend", "source-sans-3", "exo-2" }, values(Fonts.Choices("sans")))
        assert.same({ "game", "atkinson-mono", "fira-code" }, values(Fonts.Choices("mono")))
        assert.same({ "game", "plex-condensed", "atkinson-mono", "fira-code" }, values(Fonts.Choices("condensed")))
        local headings = values(Fonts.Choices("display"))
        assert.is_true(has(headings, "cinzel"))
        assert.is_true(has(headings, "fira-code"))
        assert.are.equal("Game default", Fonts.Choices("mono")[1].label)
        -- Cinzel and the core Fredoka (VaultUI's headings default) are headings only: never in
        -- Body without Show all.
        assert.is_true(has(headings, "fredoka"))
        assert.is_false(has(Fonts.Choices("sans"), "cinzel"))
        assert.is_false(has(values(Fonts.Choices("sans")), "fredoka"))
        assert.is_true(has(values(Fonts.Choices("sans", true)), "fredoka"))
        assert.is_false(has(headings, "lsm:Spec Other Font"))
    end)

    it("lists every family and other AddOns' fonts with Show all", function()
        local _, _, ns = boot()
        local all = ns.Fonts.Choices("mono", true)
        for _, key in ipairs({ "atkinson-next", "source-sans-3", "cinzel", "exo-2", "plex-condensed" }) do
            assert.is_true(has(all, key), key)
        end
        assert.is_true(has(all, "lsm:Spec Other Font"))
        assert.is_true(has(ns.Fonts.Choices("sans", true), "cinzel"))
    end)

    it("gives each choice the font it is drawn in and its group key", function()
        local _, _, ns = boot()
        local function find(list, value)
            for _, entry in ipairs(list) do
                if entry.value == value then
                    return entry
                end
            end
            return nil
        end
        local all = ns.Fonts.Choices("sans", true)
        local game = find(all, "game")
        assert.are.equal("game", game.font)
        assert.is_nil(game.groupKey)
        local lexend = find(all, "lexend")
        assert.are.equal("lexend", lexend.font)
        assert.are.equal("clean", lexend.groupKey)
        assert.are.equal("mono", find(all, "fira-code").groupKey)
        local other = find(all, "lsm:Spec Other Font")
        assert.are.equal(OTHER_PATH, other.font)
        assert.are.equal("other", other.groupKey)
    end)

    it("leaves out disabled and unusable families", function()
        local _, VCL, ns = boot()
        VCL.Fonts.Disable("lexend")
        assert.is_false(has(ns.Fonts.Choices("sans"), "lexend"))
        assert.is_false(has(ns.Fonts.Choices("sans", true), "lexend"))
        VCL.Fonts.Enable("lexend")
        assert.is_true(has(ns.Fonts.Choices("sans"), "lexend"))
        -- ruRU: only Cyrillic families are usable.
        local _, _, ruNs = boot({ locale = "ruRU" })
        assert.same({ "game", "source-sans-3", "exo-2" }, values(ruNs.Fonts.Choices("sans")))
        -- Fredoka has no Russian letters: not offered for headings on ruRU.
        assert.is_false(has(values(ruNs.Fonts.Choices("display", true)), "fredoka"))
        -- koKR: none.
        local _, _, koNs = boot({ locale = "koKR" })
        assert.same({ "game" }, values(koNs.Fonts.Choices("sans")))
    end)

    it("tells other AddOns' fonts from ours", function()
        local _, VCL, ns = boot()
        local names = otherNames(ns.Fonts)
        assert.is_true(has(names, "Spec Other Font"))
        for _, ours in ipairs({ "Vault Atkinson Next", "Vault Source Sans 3", "Vault Cinzel Bold" }) do
            assert.is_true(has(VCL.Media.List("font"), ours), ours)
            assert.is_false(has(names, ours), ours)
        end
    end)

    it("lists other AddOns' fonts with their own paths under an LSM global font override", function()
        local session, _, ns = boot()
        local LSM = session.env.LibStub("LibSharedMedia-3.0")
        LSM:SetGlobal("font", "Vault Atkinson Next")
        local found
        for _, other in ipairs(ns.Fonts.Others()) do
            if other.name == "Spec Other Font" then
                found = other
            end
        end
        assert.is_not_nil(found)
        assert.are.equal(OTHER_PATH, found.path)
        LSM:SetGlobal("font", nil)
    end)

    it("hides another AddOn's font from the choosers and saves it account-wide", function()
        local session, _, ns = boot()
        ns.Fonts.SetHidden("Spec Other Font", true)
        assert.is_true(ns.Fonts.IsHidden("Spec Other Font"))
        assert.is_false(has(ns.Fonts.Choices("sans", true), "lsm:Spec Other Font"))
        assert.is_true(has(otherNames(ns.Fonts), "Spec Other Font"))
        local saved = session:logout()
        assert.same({ ["Spec Other Font"] = true }, saved.VaultUIDB.global.fonts.hidden)
        local _, _, again = boot({ saved = saved })
        assert.is_true(again.Fonts.IsHidden("Spec Other Font"))
        again.Fonts.SetHidden("Spec Other Font", false)
        assert.is_false(again.Fonts.IsHidden("Spec Other Font"))
        assert.is_true(has(again.Fonts.Choices("sans", true), "lsm:Spec Other Font"))
    end)

    it("has no import: a font another AddOn registers from VaultUI_MyMedia is one of the others", function()
        local _, VCL, ns = boot()
        for _, name in ipairs({ "Import", "Remove", "CheckFileName", "ImportPath", "ImportKey" }) do
            assert.is_nil(ns.Fonts[name], name)
        end
        assert.is_nil(ns.Fonts.FOLDER)
        assert.is_nil(ns.Fonts.IMPORT_PREFIX)
        -- The folder is no longer ours, so its font is listed and can be chosen.
        VCL.Media.Register("font", "Spec Player Font", "Interface\\AddOns\\VaultUI_MyMedia\\Fonts\\Mine.ttf")
        assert.is_true(has(otherNames(ns.Fonts), "Spec Player Font"))
        assert.is_true(has(ns.Fonts.Choices("sans", true), "lsm:Spec Player Font"))
    end)
end)
