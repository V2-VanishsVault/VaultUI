-- No visual change in phase F0 (ADR-0071): every Base component, in every variant combination, a
-- fixed list of state sets and host props, resolves exactly as contract 0.8's resolver did, under
-- Base and under the VaultUI style, and the tokens are unchanged apart from the new empty scales.
-- The fixture (tests/lib/resolve_snapshot_fixture.lua) was written before F0 changed the merges.
local Snapshot = dofile("tests/lib/resolve_snapshot.lua")

describe("Resolver snapshot (contract 0.8 looks under contract 0.9)", function()
    local fixture = Snapshot.ReadFixture()
    local values = Snapshot.Library(Harness)

    it("covers every component in both styles", function()
        for key in pairs(fixture) do
            if not string.find(key, "^window|") then
                assert.is_not_nil(values[key], "no digest for " .. key)
            end
        end
    end)

    local keys = {}
    for key in pairs(values) do
        keys[#keys + 1] = key
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        it("resolves " .. key .. " exactly as before", function()
            assert.are.equal(fixture[key], values[key])
        end)
    end
end)
