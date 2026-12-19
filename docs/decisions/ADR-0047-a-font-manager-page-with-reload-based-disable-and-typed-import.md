# ADR-0047: A Font Manager page: disable at the next load, import by typed file name

- **Status:** Accepted
- **Date:** 2026-12-18
- **Decided by:** The owner, 2026-12-18, on an agent's proposal (see "Owner's answers")
- **Related:** ADR-0016, ADR-0028, ADR-0040, ADR-0045, ADR-0046, [research 18](../research/18-fonts-and-a-font-manager.md), [the media spec](../plan/vcl-media.md)

## Context

The owner asked for a Font Manager in VaultUI "if it makes sense": at minimum enabling and disabling each font, and import "would be cool".

Research 18 found:

- LibSharedMedia-3.0 (LSM), the shared registry of named fonts that AddOns read, has **no way to remove an entry**. The first registration of a name wins until the next load.
- An AddOn **cannot read the disk**: it cannot list folders, open a file dialog or copy files. The game only knows files that ship with an AddOn or that code names by path.
- A font path can be checked with `C_UIFileAsset.IsKnownFile` and then `FontString:SetFont`, which returns whether it worked (and may throw, so it runs under `pcall`). LSM reports an unknown font as an error, which Lightning Bug would record.
- Whether a newly copied file is known after `/reload` or only after a full client restart is unverified on Forever (probe F2). warcraft.wiki.gg says new files under `Interface/AddOns/` need only a `/reload` since 9.0.1.
- Other AddOns may look up saved LSM names in their own `ADDON_LOADED` or `PLAYER_LOGIN`, so our fonts must be registered as early as we can.
- With `## LoadSavedVariablesFirst: 1` in the `.toc`, an AddOn's SavedVariables load before its own files run. The directive exists since 11.1.5, research 10 measured it honoured on Forever, and Lightning Bug uses it (research 18, Verification).
- Replacing the font of Blizzard's whole UI looks possible, but the damage font needs a relog, Blizzard's multi-alphabet font families may lose Korean, Chinese or Cyrillic glyphs, and ADR-0016 rule 2 names global font objects. That needs probes F4 to F6 and its own ADR.

## Decision

**Where the settings live.** VCL gains one SavedVariables table, `VaultComponentsLibDB`, holding only `fonts = { disabled = {}, imports = {} }` (account-wide). Font registration is a fact about the shared LSM registry, so the library that registers owns it. VCL's `.toc` gains `## LoadSavedVariablesFirst: 1`, and VCL registers its enabled core fonts and imports at its own file load, which comes before any AddOn that depends on VCL loads. If the saved table arrives late anyway, it registers at its own `ADDON_LOADED` instead (probe F8 records which path ran); the media AddOn's fonts register when it hands over its catalog at file load. VaultUI only edits the lists through `VCL.Fonts`.

We will add a **Fonts** page to the VaultUI window (a player page, after Appearance). It does this:

- **Lists** our fonts by family (core and, when installed, the media AddOn), the player's imported fonts, and fonts other AddOns registered with LSM ("From other AddOns"). Each row shows a sample in that font, its group, its alphabets, and where it comes from.
- **Preview:** a text box with the sample sentence (editable), a numbers line ("12,345  0:59  1lI|0O"), a size slider and an outline choice, shared by every row.
- **Enable and disable** our fonts and imported fonts, per family. A disabled font is not registered at the next load. Enabling shows in our own pickers at once; other AddOns may only see it after a reload, and the page says so. Disabling says "Takes effect after /reload" and offers a Reload button. A saved choice that names a disabled font is kept, shown as "(disabled)", and drawn with the fallback.
- **Hide** fonts from other AddOns in our own pickers. We cannot stop the other AddOn registering them.
- **Use for VaultUI:** choose the family for Body, Headings, Monospace and Condensed. Each chooser lists the groups that suit it (no Cinzel for Body, only mono fonts for Monospace), with a "Show all" switch. Saved per profile by VaultUI's Style module.
- **Import, by typed file name:** the player copies a `.ttf` or `.otf` into a folder of their own, `Interface/AddOns/VaultUI_MyMedia/Fonts/`, fully restarts the client (a `/reload` may be enough; probe F2), then types the file name and a display name. VaultUI owns that folder name and builds the path; `VCL.Fonts.Import` takes a full path. We check it with `IsKnownFile`, then `SetFont` on a hidden font string, refuse a display name LSM already has, and save it only when all pass. Imports are re-checked at each load and shown as "Not found" rather than dropped. The page says plainly that there is no file picker, that a restart may be needed, and that the folder's `.toc` will show as out of date after a game patch.
- **Korean and Chinese clients:** one line explains that the game's own fonts are used, because no font we ship has those alphabets.

We will **not** build, in this round:

- **A file picker or drag-and-drop:** not doable; AddOns cannot read the disk.
- **Removing a font live:** not doable; LSM cannot unregister.
- **Replacing the whole game UI's font** (chat, nameplates, damage numbers, Blizzard windows). A separate, opt-in module with its own ADR, which must amend ADR-0016 rule 2 explicitly, written after probes F4 to F6 pass.

## Owner's answers (2026-12-18)

The owner accepted this ADR on 2026-12-18 with ADR-0045 to ADR-0051, as proposed. The page lists the fonts of ADR-0046 as accepted: Marcellus and Alegreya are not in the set (ADR-0045's foundry-only rule), so the Fonts page offers Cinzel Bold as the only fantasy face.

## Consequences

- Players get a real, honest font manager: enable, disable, preview, choose, and bring their own fonts.
- VCL gets its first SavedVariables, used only for the font lists.
- The import flow needs two steps outside the game (copy the file, restart). The text asks for a full restart, which always works; if probe F2 confirms that `/reload` is enough on Forever, the text is relaxed.
- The import folder is not one of our AddOns, so updates never delete the player's files. Whether the folder needs its own `.toc` is probe F3; whether files stay known when that `.toc` is out of date is probe F9.
- VCL gains a language-mask argument on `VCL.Media.Register`, checks `IsKnownFile` before every LSM registration, and stops keeping paths LSM refused.

## Alternatives considered

- **Register at VCL's own `ADDON_LOADED` only:** works, but later than file load, and other AddOns' files run in between.
- **Settings in VaultUI's SavedVariables, registered at VaultUI's `ADDON_LOADED`:** keeps VCL stateless, but AddOns that load before VaultUI miss our fonts, and VCL without VaultUI could never honour a disable.
- **A drop folder inside VaultUI:** simplest path, but every update would delete the player's fonts.
- **Disable by hiding only (keep registering):** live, but other AddOns would still offer a "disabled" font; not what disable means.
- **Global font replacement now:** the most visible feature, but unprobed risks would ship to every player.
- **No Font Manager; fonts chosen only on Appearance:** less work, but no enable/disable or import, which the owner asked for.
