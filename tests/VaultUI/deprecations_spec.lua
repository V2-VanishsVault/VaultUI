-- VaultUI's deprecation ledger (addons/VaultUI/contracts/Deprecations.lua; ADR-0034, ADR-0088):
-- every entry has its fields and an end of support at least six months and two minors on, every
-- alias opens where the ledger says (Window.Resolve), every removed section has no alias, and no
-- page takes an old page id.

local LEDGER = "addons/VaultUI/contracts/Deprecations.lua"
local FIELDS = { "item", "surface", "since", "replacement", "guide", "removableAfter", "removableFromMinor" }

local function minor(version)
    return tonumber(string.match(version, "^0%.(%d+)$"))
end

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    return session, session.ns.VaultUI
end

describe("VaultUI's deprecation ledger", function()
    it("gives every entry its fields, and a window of six months and two minors", function()
        local ledger = dofile(LEDGER)
        assert.is_true(#ledger > 0)
        local seen = {}
        for _, entry in ipairs(ledger) do
            for _, field in ipairs(FIELDS) do
                assert.are.equal("string", type(entry[field]), tostring(entry.item) .. ": " .. field)
            end
            assert.is_nil(seen[entry.item], "listed twice: " .. entry.item)
            seen[entry.item] = true
            assert.is_true((entry.alias == true) ~= (entry.removed == true), entry.item .. ": alias or removed")
            assert.are.equal("0.3", entry.since)
            assert.is_true(entry.removableAfter >= "2027-06-30", entry.item)
            assert.is_not_nil(string.match(entry.removableAfter, "^%d%d%d%d%-%d%d%-%d%d$"), entry.item)
            assert.is_true(minor(entry.removableFromMinor) >= minor(entry.since) + 2, entry.item)
        end
        -- ADR-0088's ids: the Motion page and its four sections, Appearance's four example sections.
        for _, item in ipairs({
            "motion",
            "motion#bars",
            "motion#presets",
            "motion#bar-textures",
            "motion#glows",
            "appearance#buttons",
            "appearance#sizes",
            "appearance#text",
            "appearance#surfaces",
        }) do
            assert.is_true(seen[item] == true, "missing " .. item)
        end
    end)

    it("matches the window's alias table: each alias opens its replacement, a removed id has none", function()
        local session, ns = boot()
        for _, entry in ipairs(dofile(LEDGER)) do
            local page, section = ns.Window.Resolve(entry.item)
            local oldPage, oldSection = ns.Window.SplitValue(entry.item)
            if entry.alias then
                local wantPage, wantSection = ns.Window.SplitValue(entry.replacement)
                assert.same({ wantPage, wantSection }, { page, section }, entry.item)
            else
                assert.same({ oldPage, oldSection }, { page, section }, entry.item .. " has no alias")
            end
        end
        -- Every replacement names a real page and one of its declared sections.
        local specs = {}
        for _, spec in ipairs(ns.Window.Pages()) do
            specs[spec.id] = spec
        end
        for _, entry in ipairs(dofile(LEDGER)) do
            local oldPage = ns.Window.SplitValue(entry.item)
            if entry.alias then
                local wantPage, wantSection = ns.Window.SplitValue(entry.replacement)
                local spec = specs[wantPage]
                assert.is_not_nil(spec, entry.replacement)
                local found = false
                for _, s in ipairs(spec.sections or {}) do
                    found = found or s.id == wantSection
                end
                assert.is_true(found, entry.replacement)
            end
            -- An old page id is no page now; a removed section is no section of its page now.
            if entry.alias and entry.item == oldPage then
                assert.is_nil(specs[oldPage], oldPage)
            end
            if entry.removed then
                local _, oldSection = ns.Window.SplitValue(entry.item)
                for _, s in ipairs(specs[oldPage].sections or {}) do
                    assert.are_not.equal(oldSection, s.id, entry.item)
                end
            end
        end
        assert.same({}, session:errors())
    end)
end)
