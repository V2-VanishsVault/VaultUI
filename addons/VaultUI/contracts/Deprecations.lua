-- VaultUI's deprecation ledger (ADR-0034): one machine-readable entry per deprecated or removed
-- item of the plugin API, in the shape of VaultComponentsLib's (its contracts/Deprecations.lua).
-- Started by ADR-0088, which moved the Motion page's setting to Appearance and its examples to the
-- Animation developer page. The CI check ADR-0034 describes reads it once it is built (PLAN Phase
-- 8); until then tests/VaultUI/deprecations_spec.lua checks every entry's fields and that every
-- alias still opens where it says. Never loaded by the game; packaging leaves `contracts` out.
--
-- An item may be removed only when both hold: `removableAfter` has passed and the plugin API's
-- current minor is at or above `removableFromMinor`. VaultUI is unreleased, so these ids changed
-- within plugin API 0.3 (the contract's precedent for the section ids): `since` is "0.3".
--
-- `replacement` is always a string. For an `alias` entry it is the id the old one opens now,
-- through Core/Window.lua's alias table. For an id removed with no alias (`removed = true`) it is
-- a note for people that starts "none: " and names no id: an unknown section opens its page
-- alone, as contracts/VaultUI.lua has always said. A reader checks `alias` or `removed` before it
-- treats `replacement` as an id.
local SURFACE = "Commands (VaultUI): vaultui.openWindow page and section ids"
-- Placeholder until the migration guide on vanishsvault.com/learn exists (ADR-0036).
local GUIDE = "placeholder: docs/decisions/ADR-0088-settings-pages-hold-settings-examples-live-on-developer-pages.md"
local SINCE = "0.3"
local REMOVABLE_AFTER = "2027-06-30"
local REMOVABLE_FROM_MINOR = "0.5"

local function alias(item, replacement, note)
    return {
        item = item,
        surface = SURFACE,
        since = SINCE,
        replacement = replacement,
        guide = GUIDE,
        removableAfter = REMOVABLE_AFTER,
        removableFromMinor = REMOVABLE_FROM_MINOR,
        alias = true,
        note = note,
    }
end

local function removed(item, note)
    return {
        item = item,
        surface = SURFACE,
        since = SINCE,
        replacement = "none: opens the appearance page alone",
        guide = GUIDE,
        removableAfter = REMOVABLE_AFTER,
        removableFromMinor = REMOVABLE_FROM_MINOR,
        removed = true,
        note = note,
    }
end

local MOVED = "The Motion page's examples moved to the Animation developer page (developer mode only)."
local EXAMPLES = "Settings pages hold settings only; the examples are on the components page."

return {
    alias("motion", "appearance#motion", "Reduce motion moved to the Appearance page's Motion section."),
    alias("motion#bars", "animation#bars", MOVED),
    alias("motion#presets", "animation#presets", MOVED),
    alias("motion#bar-textures", "animation#bar-textures", MOVED),
    alias("motion#glows", "animation#glows", MOVED),
    removed("appearance#buttons", EXAMPLES),
    removed("appearance#sizes", EXAMPLES),
    removed("appearance#text", EXAMPLES),
    removed("appearance#surfaces", EXAMPLES),
}
