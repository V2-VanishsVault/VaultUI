-- VaultComponentsLib registers no slash command (ADR-0044). /vcl was removed in contract 0.7;
-- players use /vui, which VaultUI owns, and other AddOns use the library's functions.

describe("VaultComponentsLib's slash commands", function()
    it("registers none", function()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        assert.is_nil(rawget(session.env, "SLASH_VAULTCOMPONENTSLIB1"))
        for key in pairs(session.env.SlashCmdList) do
            assert.is_nil(string.find(key, "VAULTCOMPONENTSLIB", 1, true), key)
        end
        for key, value in pairs(session.env) do
            if type(key) == "string" and string.find(key, "^SLASH_") then
                error("the library set " .. key .. " = " .. tostring(value))
            end
        end
        assert.same({}, session:errors())
    end)
end)
