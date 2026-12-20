-- Texture packs and the 0.8 additions to Core/Textures.lua (unit M5 of docs/plan/vcl-media.md,
-- section 7.3): VCL.Textures.AddPack with its contract check, VCL.TextureList's pack, ext and
-- lsmName, the extension from the manifest, kind "bar" registered as statusbar after
-- C_UIFileAsset.IsKnownFile, and a missing pack texture resolving to "white", reported once.

local FOLDER = "Interface\\AddOns\\VaultUI_Media\\Textures"

local function newSession()
    local session = Harness.new()
    return session, session.world
end

local function boot(session)
    session:boot({ "VaultComponentsLib" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    return VCL, session.ns.VaultComponentsLib, session.env.LibStub("LibSharedMedia-3.0")
end

-- A small pack in the shape VaultUI Media's generated manifest has.
local function pack(overrides)
    local p = {
        name = "VaultUI Media",
        version = "1.2.3",
        contract = "0.8",
        folder = FOLDER,
        manifest = {
            ["bar-flat"] = { width = 8, height = 64, kind = "bar", tile = true, lsm = { "statusbar" }, ext = "tga" },
            ["cloud-noise"] = {
                width = 128,
                height = 128,
                kind = "fill",
                tile = true,
                lsm = { "background" },
                ext = "tga",
            },
            ["halo"] = { width = 64, height = 64, kind = "highlight", ext = "png" },
            ["mask-hex"] = { width = 64, height = 64, kind = "mask", ext = "tga" },
        },
    }
    for k, v in pairs(overrides or {}) do
        p[k] = v
    end
    return p
end

local function find(list, name)
    for _, entry in ipairs(list) do
        if entry.name == name then
            return entry
        end
    end
end

-- Records every LSM Register call, still registering.
local function spyRegister(lsm)
    local calls = {}
    local original = lsm.Register
    lsm.Register = function(self, mediatype, key, path, ...)
        calls[#calls + 1] = { mediatype, key, path }
        return original(self, mediatype, key, path, ...)
    end
    return calls
end

local function restartLines(world)
    local n = 0
    for _, line in ipairs(world.chat) do
        if string.find(line, "Restart the game to load new files", 1, true) then
            n = n + 1
        end
    end
    return n
end

describe("VCL.Textures.AddPack", function()
    it("is public and the only member of VCL.Textures", function()
        local VCL = boot(newSession())
        assert.are.equal("function", type(VCL.Textures.AddPack))
        local count = 0
        for _ in pairs(VCL.Textures) do
            count = count + 1
        end
        assert.are.equal(1, count)
    end)

    it("adds a pack built for this contract, and later contracts of the same major", function()
        local VCL, ns = boot(newSession())
        assert.is_true(VCL.Textures.AddPack(pack()))
        assert.is_not_nil(ns.Textures.Info("bar-flat"))
        assert.is_true(
            VCL.Textures.AddPack(
                pack({ contract = "0.9", manifest = { ["dots"] = { width = 32, height = 32, kind = "fill" } } })
            )
        )
        assert.is_not_nil(ns.Textures.Info("dots"))
    end)

    it("refuses a pack for a newer contract major, or with no contract, and adds nothing", function()
        local VCL, ns, lsm = boot(newSession())
        local calls = spyRegister(lsm)
        local ok, reason = VCL.Textures.AddPack(pack({ contract = "1.0" }))
        assert.is_false(ok)
        assert.are.equal("contract", reason)
        local unversioned = pack()
        unversioned.contract = nil
        ok, reason = VCL.Textures.AddPack(unversioned)
        assert.is_false(ok)
        assert.are.equal("contract", reason)
        assert.is_nil(ns.Textures.Info("bar-flat"))
        assert.is_nil(find(VCL.TextureList(), "bar-flat"))
        assert.are.equal(0, #calls)
    end)

    it("errors on a pack with no name, folder or manifest", function()
        local VCL = boot(newSession())
        assert.has_error(function()
            VCL.Textures.AddPack(nil)
        end)
        assert.has_error(function()
            VCL.Textures.AddPack(pack({ folder = 3 }))
        end)
        assert.has_error(function()
            VCL.Textures.AddPack({ name = "X", contract = "0.8", folder = FOLDER })
        end)
    end)

    it("takes the path's extension from the manifest, default tga", function()
        local VCL, ns = boot(newSession())
        local p = pack()
        p.manifest["no-ext"] = { width = 8, height = 8, kind = "fill" }
        VCL.Textures.AddPack(p)
        assert.are.equal(FOLDER .. "\\bar-flat.tga", ns.Textures.Path("bar-flat"))
        assert.are.equal(FOLDER .. "\\halo.png", ns.Textures.Path("halo"))
        assert.are.equal(FOLDER .. "\\no-ext.tga", ns.Textures.Path("no-ext"))
        assert.are.equal(FOLDER .. "\\halo.png", ns.Textures.Resolve("halo"))
        -- A trailing separator on the folder is not doubled.
        VCL.Textures.AddPack(pack({
            name = "Other",
            folder = "Interface\\AddOns\\Other\\",
            manifest = {
                ["other-one"] = { width = 8, height = 8, kind = "fill" },
            },
        }))
        assert.are.equal("Interface\\AddOns\\Other\\other-one.tga", ns.Textures.Path("other-one"))
    end)

    it("registers kind bar as statusbar and the others as their manifest says", function()
        local VCL, _, lsm = boot(newSession())
        VCL.Textures.AddPack(pack())
        assert.are.equal(FOLDER .. "\\bar-flat.tga", lsm:Fetch("statusbar", "Vault Bar Flat", true))
        assert.is_nil(lsm:Fetch("background", "Vault Bar Flat", true))
        assert.are.equal(FOLDER .. "\\cloud-noise.tga", lsm:Fetch("background", "Vault Cloud Noise", true))
        assert.is_nil(lsm:Fetch("background", "Vault Halo", true))
        assert.is_nil(lsm:Fetch("background", "Vault Mask Hex", true))
        -- A bar entry whose manifest forgot its lsm list is still a statusbar.
        VCL.Textures.AddPack(
            pack({ name = "Bars", manifest = { ["bar-bare"] = { width = 8, height = 64, kind = "bar" } } })
        )
        assert.are.equal(FOLDER .. "\\bar-bare.tga", lsm:Fetch("statusbar", "Vault Bar Bare", true))
        assert.are.equal("BLEND", find(VCL.TextureList("bar"), "bar-bare").blend)
    end)

    it("checks IsKnownFile first: an unknown file never reaches LSM, and one line says to restart", function()
        local session, world = newSession()
        world.unknownFiles[FOLDER .. "\\bar-flat.tga"] = true
        world.unknownFiles[FOLDER .. "\\cloud-noise.tga"] = true
        local VCL, _, lsm = boot(session)
        local calls = spyRegister(lsm)
        assert.is_true(VCL.Textures.AddPack(pack()))
        for _, call in ipairs(calls) do
            assert.is_true(call[3] ~= FOLDER .. "\\bar-flat.tga", "LSM was handed an unknown file")
            assert.is_true(call[3] ~= FOLDER .. "\\cloud-noise.tga", "LSM was handed an unknown file")
        end
        assert.is_nil(lsm:Fetch("statusbar", "Vault Bar Flat", true))
        assert.are.equal(1, restartLines(world))
        assert.is_nil(find(VCL.TextureList(), "bar-flat").lsmName)
        assert.are.equal(0, #session:errors())
    end)

    it("skips a name that is already taken, keeping the first", function()
        local VCL, ns = boot(newSession())
        local own = ns.Textures.Path("gloss")
        VCL.Textures.AddPack(pack({ manifest = { gloss = { width = 8, height = 8, kind = "fill" } } }))
        assert.are.equal(own, ns.Textures.Path("gloss"))
        assert.is_nil(find(VCL.TextureList(), "gloss").pack)
        VCL.Textures.AddPack(pack())
        VCL.Textures.AddPack(pack({ name = "Second", folder = "Interface\\AddOns\\Second" }))
        assert.are.equal("VaultUI Media", find(VCL.TextureList(), "bar-flat").pack)
        assert.are.equal(FOLDER .. "\\bar-flat.tga", ns.Textures.Path("bar-flat"))
    end)

    it("skips entries with an unknown kind", function()
        local VCL, ns = boot(newSession())
        VCL.Textures.AddPack(pack({ manifest = { odd = { width = 8, height = 8, kind = "sparkly" } } }))
        assert.is_nil(ns.Textures.Info("odd"))
    end)
end)

describe("VCL.TextureList with packs", function()
    it("lists pack textures with pack, ext and lsmName, sorted with the library's own", function()
        local VCL = boot(newSession())
        VCL.Textures.AddPack(pack())
        local list = VCL.TextureList()
        for i = 2, #list do
            assert.is_true(list[i - 1].name < list[i].name, "sorted at " .. i)
        end
        local bar = find(list, "bar-flat")
        assert.are.same({
            name = "bar-flat",
            label = "Vault Bar Flat",
            path = FOLDER .. "\\bar-flat.tga",
            width = 8,
            height = 64,
            kind = "bar",
            blend = "BLEND",
            tile = true,
            ext = "tga",
            pack = "VaultUI Media",
            lsmName = "Vault Bar Flat",
        }, bar)
        assert.are.equal("png", find(list, "halo").ext)
        assert.is_nil(find(list, "halo").lsmName)
        assert.is_nil(find(list, "mask-hex").lsmName)
        assert.are.equal("Vault Cloud Noise", find(list, "cloud-noise").lsmName)
    end)

    it("gives the library's own textures no pack, and lsmName only when registered", function()
        local VCL = boot(newSession())
        local gloss = find(VCL.TextureList(), "gloss")
        assert.is_nil(gloss.pack)
        assert.are.equal("Vault Gloss", gloss.lsmName)
        assert.are.equal("tga", gloss.ext)
        assert.is_nil(find(VCL.TextureList(), "round-6").lsmName)
        assert.is_nil(find(VCL.TextureList(), "dot-glow").lsmName)
    end)

    it("filters pack textures by kind, including bar", function()
        local VCL = boot(newSession())
        assert.are.equal(0, #VCL.TextureList("bar"))
        VCL.Textures.AddPack(pack())
        local bars = VCL.TextureList("bar")
        assert.are.equal(1, #bars)
        assert.are.equal("bar-flat", bars[1].name)
    end)
end)

describe("the library's own textures and IsKnownFile", function()
    it("skips LSM for an unknown file of our own, and still knows its path", function()
        local session, world = newSession()
        local path = "Interface\\AddOns\\VaultComponentsLib\\Media\\Textures\\gloss.tga"
        world.unknownFiles[path] = true
        local VCL, ns, lsm = boot(session)
        assert.is_nil(lsm:Fetch("statusbar", "Vault Gloss", true))
        assert.is_nil(find(VCL.TextureList(), "gloss").lsmName)
        assert.are.equal(path, ns.Textures.Path("gloss"))
        assert.are.equal(1, restartLines(world))
        assert.is_true(lsm:Fetch("statusbar", "Vault White", true) ~= nil)
    end)

    it("ships the structural sprites bar effects and glows need (section 7.2)", function()
        local _, ns = boot(newSession())
        for _, name in ipairs({
            "dot-glow",
            "glow-core",
            "sheen-band",
            "edge-glow",
            "fade-h",
            "wave-edge",
            "flow-noise",
            "dash",
            "ring-soft",
            "twinkle",
            "bracket-corner",
            "teardrop",
        }) do
            assert.is_not_nil(ns.Textures.Info(name), name)
            assert.are.equal(
                "Interface\\AddOns\\VaultComponentsLib\\Media\\Textures\\" .. name .. ".tga",
                ns.Textures.Path(name)
            )
        end
        assert.is_true(ns.Textures.Info("dash").tile)
        assert.is_true(ns.Textures.Info("flow-noise").tile)
    end)
end)

describe("a missing pack texture", function()
    it("resolves to white and is reported once", function()
        local session, world = newSession()
        world.unknownFiles[FOLDER .. "\\bar-flat.tga"] = true
        local VCL, ns = boot(session)
        VCL.Textures.AddPack(pack())
        local white = ns.Textures.Path("white")
        assert.are.equal(white, ns.Textures.Path("bar-flat"))
        assert.are.equal(white, ns.Textures.Resolve("bar-flat"))
        assert.are.equal(white, find(VCL.TextureList(), "bar-flat").path)
        assert.are.equal(1, restartLines(world))
        assert.are.equal(0, #session:errors())
        -- A known file of the same pack is unaffected.
        assert.are.equal(FOLDER .. "\\cloud-noise.tga", ns.Textures.Path("cloud-noise"))
    end)

    it("resolves to white for a texture that registers with no LSM type", function()
        local session, world = newSession()
        world.unknownFiles[FOLDER .. "\\mask-hex.tga"] = true
        local VCL, ns = boot(session)
        VCL.Textures.AddPack(pack())
        assert.are.equal(ns.Textures.Path("white"), ns.Textures.Path("mask-hex"))
        assert.is_nil(find(VCL.TextureList(), "mask-hex").lsmName)
        assert.are.equal(1, restartLines(world))
        assert.are.equal(FOLDER .. "\\halo.png", ns.Textures.Path("halo"))
    end)
end)

describe("VaultUI Media's generated manifest", function()
    it("adds every texture through AddPack, bars as statusbar", function()
        local session = newSession()
        local VCL, ns, lsm = boot(session)
        -- Run the generated file as the media AddOn would: its own namespace.
        local mediaNs = {}
        local chunk = assert(loadfile("addons/VaultUI_Media/Textures/Manifest.lua"))
        chunk("VaultUI_Media", mediaNs)
        local count = 0
        for _ in pairs(mediaNs.TextureManifest) do
            count = count + 1
        end
        assert.are.equal(65, count)
        assert.is_true(VCL.Textures.AddPack({
            name = "VaultUI Media",
            version = "0.0.0",
            contract = "0.8",
            folder = FOLDER,
            manifest = mediaNs.TextureManifest,
        }))
        assert.are.equal(18, #VCL.TextureList("bar"))
        for _, bar in ipairs(VCL.TextureList("bar")) do
            assert.are.equal(bar.path, lsm:Fetch("statusbar", bar.lsmName, true))
        end
        assert.are.equal(24, ns.Textures.Info("fx-bloom-sheet").frames)
        assert.are.equal(0, #session:errors())
    end)
end)

describe("Textures helpers for the web look (since contract 0.8, ADR-0057)", function()
    local function bootWeb()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        return session, session.ns.VaultComponentsLib
    end

    it("finds the largest round texture at or below a radius", function()
        local _, ns = bootWeb()
        assert.are.equal("round-6", ns.Textures.RoundAtOrBelow(6.5))
        assert.are.equal("round-6", ns.Textures.RoundAtOrBelow(6))
        assert.are.equal("round-10", ns.Textures.RoundAtOrBelow(10.5))
        assert.are.equal("round-4", ns.Textures.RoundAtOrBelow(4.5))
        assert.are.equal("round-2", ns.Textures.RoundAtOrBelow(2.5))
        assert.are.equal("round-16", ns.Textures.RoundAtOrBelow(100))
        assert.are.equal("round-full", ns.Textures.RoundAtOrBelow(9999))
        assert.is_nil(ns.Textures.RoundAtOrBelow(1.9))
        assert.is_nil(ns.Textures.RoundAtOrBelow(0))
        assert.is_nil(ns.Textures.RoundAtOrBelow(nil))
    end)

    it("reads an outline's stroke from the manifest, and lists it", function()
        local session, ns = bootWeb()
        assert.are.equal(1.5, ns.Textures.Stroke("focus-ring"))
        assert.are.equal(2.25, ns.Textures.Stroke("field-ring"))
        assert.are.equal(12, ns.Textures.Info("focus-ring").slice)
        assert.are.equal(10, ns.Textures.Info("field-ring").slice)
        assert.is_nil(ns.Textures.Stroke("round-8"))
        assert.is_nil(ns.Textures.Stroke("nope"))
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        local seen = {}
        for _, t in ipairs(VCL.TextureList()) do
            seen[t.name] = t
        end
        assert.are.equal(1.5, seen["focus-ring"].stroke)
        assert.is_nil(seen["round-8"].stroke)
    end)

    it("ships the web look's textures in the library", function()
        local _, ns = bootWeb()
        for _, name in ipairs({
            "face-a",
            "face-b",
            "face-c",
            "face-hover-a",
            "face-hover-b",
            "face-hover-c",
            "thumb-brushed",
            "thumb-sheen",
            "thumb-bevel-light",
            "thumb-bevel-shade",
            "well-shade",
            "focus-ring",
            "field-ring",
            "round-10",
        }) do
            assert.is_true(ns.Textures.Path(name) ~= nil, name)
        end
        assert.are.equal("shade", ns.Textures.Info("well-shade").kind)
    end)

    it("ships the aluminium thumb's four textures, and not the old dome", function()
        local _, ns = bootWeb()
        local want = {
            ["thumb-brushed"] = { 64, 64, "fill" },
            ["thumb-sheen"] = { 32, 32, "fill" },
            ["thumb-bevel-light"] = { 32, 32, "highlight" },
            ["thumb-bevel-shade"] = { 32, 32, "shade" },
        }
        for name, w in pairs(want) do
            local info = ns.TextureManifest[name]
            assert.is_not_nil(info, name)
            assert.are.same(w, { info.width, info.height, info.kind }, name)
        end
        for _, gone in ipairs({ "thumb-body-inner", "thumb-body-outer", "thumb-dome" }) do
            assert.is_nil(ns.TextureManifest[gone], gone)
        end
    end)

    -- Only the hard budget here: the exact total and file count are pinned once, in
    -- scripts/textures.test.ts's planning check, which sums the same sizes before drawing.
    it("keeps the library's own textures within 320 KiB (ADR-0057)", function()
        local _, ns = bootWeb()
        local bytes = 0
        for _, info in pairs(ns.TextureManifest) do
            bytes = bytes + 18 + 4 * info.width * info.height
        end
        assert.is_true(bytes > 0, "the manifest lists textures")
        assert.is_true(bytes <= 327680, bytes .. " bytes")
    end)
end)
