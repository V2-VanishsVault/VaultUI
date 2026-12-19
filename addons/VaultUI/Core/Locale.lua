-- Player-facing strings. Code writes L["English text"]; a missing translation falls back to the
-- English key, so the English table can stay empty. Other locales fill their own table here.
-- ns.Say prints one line to chat with VaultUI's prefix, for the slash commands and modules.
local _, ns = ...

local L = setmetatable({}, {
    __index = function(_, key)
        return key
    end,
})

--- Prints a line to the default chat frame, after a gold "VaultUI".
function ns.Say(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cffffc857VaultUI|r " .. text)
end

ns.L = L
