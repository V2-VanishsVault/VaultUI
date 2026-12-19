# ADR-0060: Review fixes to the Report link and the Motion Sickness default

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** Agent (reversible, low risk), from a code review of the two features; the owner asked for this amending ADR on 2026-12-19
- **Related:** [ADR-0055](ADR-0055-a-report-link-in-lightning-bug-for-a-prefilled-github-issue.md) and [ADR-0056](ADR-0056-reduced-motion-follows-the-games-motion-sickness-setting.md) (this ADR amends both), ADR-0014, ADR-0016, ADR-0022, [research 16](../research/16-textures-gradients-animation.md)

## Context

A review of the Report link (ADR-0055) and the Motion Sickness default (ADR-0056) found five problems. Four were real and were fixed in the code; one was refuted. The fixes change what the two ADRs say, and accepted ADRs are never rewritten, so this ADR records the changes.

The four real problems:

1. **Names leaked into the Report link.** ADR-0055 replaced "the character and realm names" with `<me>`. In practice that missed three cases:
   - `LightningBugDB` is account-wide, so a problem caught on one character can be reported from another. The first character's name was not replaced.
   - The realm appears in two forms: as shown ("Area 52") and normalized ("Area52", as in "Name-Area52"). Only the first was replaced.
   - WoW allows 2-letter character names. Replacing one everywhere would break other words, so these were skipped.
2. **A missing message was called secret.** The link said "The game kept this message secret" for any problem without a readable message, including ones that simply had none.
3. **Motion Sickness could be read too early.** The game can load account and character settings (CVars) that the server stores after `PLAYER_LOGIN`, without firing `CVAR_UPDATE`. Blizzard's own settings code waits for both `VARIABLES_LOADED` and `PLAYER_ENTERING_WORLD` before it reads a setting (verified (Blizzard source): `Blizzard_Settings_Shared/Blizzard_SettingsRegistrar.lua`, pin 28a0b34).
4. **The Motion page could show the wrong value.** While VaultUI's Style module is off, nothing follows the game, but the page still read the CVars.

The refuted one: the review asked that errors in a copy of VaultComponentsLib embedded in another AddOn get a Report button. ADR-0055 already excludes them on purpose: that AddOn's author should see the report first. That stays, and a spec now pins it.

## Decision

### Amendments to ADR-0055 (the Report link)

We will replace every character and realm name Lightning Bug knows with `<me>`, in the Report link and in Copy alike:

- **The names:** this character's name (`UnitName("player")`), its realm as shown (`GetRealmName`) and normalized (`GetNormalizedRealmName`), and the names of every character that logged in on this account with Lightning Bug installed. `Report.CurrentNames()` gives the first three. `Report.Names()` adds the remembered ones, and `Report.Url` always uses that full list, so a caller can't leave any out.
- **Remembering names:** at each `PLAYER_LOGIN`, `Store.RememberNames` keeps the current names in `LightningBugDB.names`. It keeps only readable strings of 2 to 64 bytes, each once, and forgets the oldest past 60. `Store.Load` cleans the list, `Store.Adopt` merges it, and `Store.Clear` (Clear all) keeps it. The list is used only for this.
- **Replacing names (`Text.Scrub`):** longer names are replaced first, so "Name-Area52" loses both parts. A 2-letter name is replaced only as a whole word (Lua's `%f` frontier pattern), so "Bo" is replaced but "Bonus" is not. A 1-letter name is skipped.
- **A missing message:** the link says "(No message.)", the same words as `Text.Report`. It says the message was kept secret only when Capture marked the problem `hidden`.

These change ADR-0055's "Where the code lives": `Store.lua`, `Text.lua` and `Init.lua` now change too. They still use only the WoW API and `ns.Capture.Readable`, so the capture path keeps its rules (ADR-0014, ADR-0022).

### Amendments to ADR-0056 (the Motion Sickness default)

- **When the game is read:** at load and when the module turns on; on `CVAR_UPDATE` for either CVar; and again at `VARIABLES_LOADED` and `PLAYER_ENTERING_WORLD`. Each read goes through `Style.SyncGame()`, which does nothing when the player has set the Switch or when the value hasn't changed. The kernel removes these event handlers when the module turns off.
- **The Motion page while the Style module is off:** the Switch shows the library's own value (`VCL.Animate.IsReducedMotion()`), not the CVars.

## Consequences

- A name that never logged in with Lightning Bug installed can still appear in a link. The player sees the whole link and the form before submitting, as ADR-0055 says.
- `LightningBugDB` now holds the account's character and realm names. It already could hold them inside error text; the new list is capped at 60 and used only for replacing names. VaultUI's rule that docs never name realms or characters is unchanged.
- The Motion Sickness default is right even when the server's CVars arrive late, at the cost of two more event handlers that do nothing when nothing changed.
- Specs cover each fix, and each was seen failing without its fix:
  - `report_spec.lua`: another character's name, the normalized realm, a 2-letter name, `RememberNames` filtering, deduplication and the cap of 60, "(No message.)", and no Report button for an embedded copy.
  - `style_spec.lua`: CVars seeded without `CVAR_UPDATE`, then picked up at `VARIABLES_LOADED` and `PLAYER_ENTERING_WORLD`, with the player's own value still winning.
  - `motion_spec.lua`: the page shows the library's value while the module is off.
- In game (the "Report link, Clear all and Motion Sickness" checklist): a problem caught on one character and reported from another shows `<me>`; ticking Motion Sickness, then `/reload`, shows a glow standing still before the Motion page is opened.

## Alternatives considered

- **Leave the gaps and rely on the player to check the form.** The player does check it, but a name in a long stack is easy to miss, and a public issue can't be fully taken back.
- **Store no names and scrub only the current character.** That keeps `LightningBugDB` smaller, but reports from a second character would leak the first one's name.
- **Read Motion Sickness only on `CVAR_UPDATE`.** Simpler, but the value would be wrong after login whenever the server's CVars load late without that event.
- **Give embedded copies of VaultComponentsLib a Report button** (the refuted finding). ADR-0055 already decided against it, for the reason above.
