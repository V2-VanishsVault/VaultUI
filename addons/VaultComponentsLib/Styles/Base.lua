-- Base: the library's built-in neutral style. Every other style inherits from it, so a component
-- always has a complete recipe even when a style only changes a few parts. VaultUI's own look
-- ships in VaultUI, not here (ADR-0013).
--
-- Each component's recipe lives in its own file, Styles/Base/<Name>.lua, which sets
-- ns.BaseRecipes.<Name>. This file loads after all of them and registers Base from that table.
-- See Styles/Base/Button.lua for the rules every recipe follows (opaque hover and pressed fills,
-- sizes as token names).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

ns.BaseRecipes = ns.BaseRecipes or {}

ns.Style.Register("Base", {
    label = "Base",
    inherits = false,
    components = ns.BaseRecipes,
})
