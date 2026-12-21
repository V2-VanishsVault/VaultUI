-- No visual change in phase F0 (ADR-0071): every live widget of the VaultUI window (every page,
-- developer pages included, in both modes) resolves exactly as it did under contract 0.8. The
-- fixture (tests/lib/resolve_snapshot_fixture.lua) was written before F0 changed the merges.
local Snapshot = dofile("tests/lib/resolve_snapshot.lua")

describe("VaultUI window snapshot (contract 0.8 looks under contract 0.9)", function()
    local fixture = Snapshot.ReadFixture()
    local values = Snapshot.Window(Harness)

    for _, mode in ipairs({ "dark", "light" }) do
        it("builds the same widgets in " .. mode .. " mode", function()
            assert.are.equal(fixture["window|" .. mode .. "|widgets"], values["window|" .. mode .. "|widgets"])
        end)
        it("resolves every widget exactly as before in " .. mode .. " mode", function()
            assert.are.equal(fixture["window|" .. mode], values["window|" .. mode])
        end)
    end
end)
