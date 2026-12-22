-- VaultLab's shape probes SH1 to SH10 (tools/VaultLab/Probes/Shapes.lua): each registers with every
-- field, the ids are exactly SH1 to SH10, and each run finishes in the stubs without a Lua error.
-- The stubs cannot judge looks; these specs only prove the probes are safe to run.

local ADDON = "VaultLab"
local IDS = { "SH1", "SH2", "SH3", "SH4", "SH5", "SH6", "SH7", "SH8", "SH9", "SH10" }
local DONE = { pass = true, fail = true, info = true, missing = true, ask = true, blocked = true }

local function boot()
    local session = Harness.new()
    session:boot({ ADDON })
    return session, session.ns[ADDON].Lab
end

local function run(session, Lab, id)
    assert.is_true((Lab.Run(id, { force = true })))
    session:flush(40)
    return Lab.Result(id)
end

local function joined(record)
    return table.concat(record.log, "\n")
end

describe("VaultLab shape probes", function()
    it("registers exactly SH1 to SH10 in order, each with every field", function()
        local _, Lab = boot()
        local list = Lab.List("Shapes")
        local ids = {}
        for _, spec in ipairs(list) do
            ids[#ids + 1] = spec.id
        end
        assert.are.same(IDS, ids)
        for _, spec in ipairs(list) do
            assert.are.equal("Shapes", spec.group)
            for _, field in ipairs({ "title", "question", "gates", "expected" }) do
                assert.are.equal("string", type(spec[field]), spec.id .. " " .. field)
                assert.is_true(#spec[field] > 0, spec.id .. " " .. field)
            end
            assert.is_true(#spec.steps >= 3, spec.id .. " steps")
            assert.are.equal("function", type(spec.run))
        end
    end)

    for _, id in ipairs(IDS) do
        it(id .. " runs to a status without a Lua error", function()
            local session, Lab = boot()
            local record = run(session, Lab, id)
            assert.is_true(
                DONE[record.status],
                id .. " ended as " .. tostring(record.status) .. ": " .. tostring(record.detail)
            )
            assert.is_true(#record.log > 0)
            assert.are.equal(0, record.checks.failed, joined(record))
            assert.are.same({}, session:errors())
        end)
    end

    it("SH1 reads back 1 to 3 masks", function()
        local session, Lab = boot()
        local record = run(session, Lab, "SH1")
        assert.are.equal("ask", record.status)
        assert.is_true(record.checks.passed >= 3)
        assert.matches("GetNumMaskTextures after adding 1 to 6 masks: 1, 2, 3, 4, 5, 6", joined(record))
        assert.matches("Create 200 textures with 3 masks each: [%d%.]+ ms", joined(record))
    end)

    it("SH4 reports missing when VaultComponentsLib's round-8 is not installed", function()
        local session, Lab = boot()
        local round8 = "Interface\\AddOns\\VaultComponentsLib\\Media\\Textures\\round-8"
        session.world.unknownFiles[round8 .. ".tga"] = true
        session.world.unknownFiles[round8] = true
        local record = run(session, Lab, "SH4")
        assert.are.equal("missing", record.status)
        assert.matches("VaultComponentsLib", record.detail)
    end)

    it("SH5 reads back vertex offsets and skips a missing GetTexCoord", function()
        local session, Lab = boot()
        local record = run(session, Lab, "SH5")
        assert.matches("PASS GetVertexOffset reads back the octagon's offsets", joined(record))
        -- The stubs have no GetTexCoord, so the 8-value read-back is skipped with a log line.
        assert.matches("missing: GetTexCoord", joined(record))
    end)

    it("SH9 waits for its timers, then reports the times and removes the boxes", function()
        local session, Lab = boot()
        assert.is_true((Lab.Run("SH9")))
        assert.are.equal("waiting", Lab.Result("SH9").status)
        session:flush(40)
        local record = Lab.Result("SH9")
        assert.are.equal("info", record.status)
        assert.matches("^Build [%d%.]+ ms, restyle [%d%.]+ ms, remove [%d%.]+ ms", record.detail)
        assert.matches("PASS Built 480 textures and 960 masks", joined(record))
    end)

    it("SH9 does not run in combat", function()
        local session, Lab = boot()
        session:setCombat(true)
        local ok, why = Lab.Run("SH9")
        assert.is_false(ok)
        assert.matches("Leave combat", why)
    end)

    it("SH3 logs the previous run of this session", function()
        local session, Lab = boot()
        run(session, Lab, "SH3")
        Lab.SetVerdict("SH3", "pass")
        Lab.SetNote("SH3", "fine at 1.0")
        local record = run(session, Lab, "SH3")
        assert.matches(
            "Last run this session: UI scale [%d%.]+, status ask, verdict pass, note: fine at 1.0",
            joined(record)
        )
    end)

    it("runs every probe in turn, then resets, with no new globals", function()
        local session, Lab = boot()
        local before = {}
        for k in pairs(session.env) do
            before[k] = true
        end
        for _, id in ipairs(IDS) do
            run(session, Lab, id)
        end
        Lab.Reset()
        assert.is_nil(Lab.Current())
        for k in pairs(session.env) do
            assert.is_true(before[k] == true, "new global " .. tostring(k))
        end
        assert.are.same({}, session:errors())
    end)
end)
