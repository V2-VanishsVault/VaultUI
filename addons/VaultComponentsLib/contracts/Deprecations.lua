-- VaultComponentsLib's deprecation ledger (ADR-0034): one machine-readable entry per deprecated
-- item of the contract. Started in contract 0.9 (ADR-0071). The CI check ADR-0034 describes reads
-- it once it is built (PLAN Phase 8); until then tests/VaultComponentsLib/parts_spec.lua checks
-- that every entry has its fields. Never loaded by the game; packaging leaves `contracts` out.
--
-- An item may be removed only when both hold: `removableAfter` has passed and the surface's
-- current minor is at or above `removableFromMinor`.
return {
    {
        item = "VCL.PartFields.mask",
        surface = "Components",
        since = "0.9",
        replacement = "VCL.PartFields.shape (a uniform round shape: shape = { corners = <radius> })",
        -- Placeholder until the migration guide on vanishsvault.com/learn exists (ADR-0036); phase
        -- F2 writes it, when `shape` is drawn and the migration can be made.
        guide = "placeholder: docs/plan/frames-and-windows.md#37-the-shape-field-in-the-contract",
        -- The window is measured from a working replacement, not from the notice (ADR-0071):
        -- `shape` is resolved but not drawn in 0.9. These are provisional floors. Phase F2, which
        -- draws `shape`, sets them to at least its own minor + 2 and its release date + 6 months,
        -- and may only move them later.
        windowFrom = "the contract minor that first draws shape (phase F2)",
        removableAfter = "2027-12-31",
        removableFromMinor = "0.12",
        note = "Keep using mask until F2: shape is not drawn in 0.9. mask becomes an alias of shape "
            .. "in F2; the run-time notice waits for the developer-mode setting (PLAN Phase 8).",
    },
}
