# ADR-0055: A Report link in Lightning Bug for a prefilled GitHub issue

- **Status:** Accepted
- **Date:** 2026-12-19
- **Decided by:** The owner, 2026-12-19, on an agent's proposal
- **Related:** [ADR-0004](ADR-0004-target-wow-forever-only-with-a-client-seam.md), [ADR-0014](ADR-0014-lightning-bug-architecture.md), [ADR-0016](ADR-0016-combat-taint-and-secret-value-rules.md), [ADR-0022](ADR-0022-lightning-bug-replaces-buggrabber.md), [ADR-0038](ADR-0038-lightning-bug-trusts-wrappers-that-pass-errors-on.md), [research 06](../research/06-blizzard-ui-component-inventory.md), [research 10](../research/10-error-catcher-technical.md), `.github/ISSUE_TEMPLATE/bug.yml`

## Context

Lightning Bug's window shows a problem (a group of repeats of one Lua error) and a Copy button. Copy highlights the report in a read-only EditBox (a text box) and asks the player to press Command+C on a Mac or Ctrl+C elsewhere. The owner asked on 2026-12-19 whether Lightning Bug could put the text on the clipboard by itself, "I'm pretty sure that's how BugSack works", and said: "Even better would be a button to report the bug, and have it create an issue in GitHub for them."

What AddOn code can do:

- **No clipboard.** `CopyToClipboard(text, removeMarkup)` has `HasRestrictions = true` and takes secret arguments only from untainted code (verified (Blizzard source), `bun run api CopyToClipboard`, build 1.60.1.71427). Community docs mark it protected, for secure code only ([research 06](../research/06-blizzard-ui-component-inventory.md)); ADR-0014 records the same. BugSack also highlights text in an EditBox and leaves the key press to the player (prior art, read to learn only). AddOn code is tainted (not Blizzard's own), so this stays closed to us.
- **No browser, no network.** AddOn Lua has no call that opens a URL or sends a request. It can only show text.
- **What it can do:** build a line of text, put it in the same highlighted EditBox, and ask for one key press. The player then pastes it into a browser.

GitHub can fill in a new issue from its address. `issues/new?template=bug.yml` opens the repository's issue form (a template written in YAML with typed fields), and each form field can be filled from a query parameter named after the field's `id`. The `title` parameter fills the title. Official per GitHub Docs ("Syntax for issue forms", "Creating an issue from a URL query"), recalled and not re-read in this session; how a dropdown and a `render: text` textarea take a prefilled value is unverified until the first in-game test. Our form, `.github/ISSUE_TEMPLATE/bug.yml`, has the ids `addon` (a dropdown with the options "VaultUI", "VaultComponentsLib", "Lightning Bug", "VaultUI Media" and "More than one, or not sure"), `addon-version`, `client`, `steps`, `what`, `lightning-bug` (a textarea rendered as text) and `other-addons`, and adds the `bug` label itself. verified (local)

Lightning Bug catches every AddOn's errors. Most are not ours, and a report on our tracker about another author's AddOn wastes the player's time.

## Decision

We will add a **Report** button to Lightning Bug's window that puts a prefilled GitHub new-issue link in the report box, for the player to copy and open.

### When it shows

- The button shows only while the selected problem is blamed on one of our four AddOns: its `addon` (the folder `Text.Blame` names) is `VaultUI`, `VaultComponentsLib`, `VaultUI_Media` or `!LightningBug`. A "(likely)" blame counts. It hides for every other AddOn, for problems with no AddOn, and while no problem is selected.
- A copy of VaultComponentsLib embedded in another AddOn's `Libs` folder does not show it: that AddOn's author should see the report first.

### What it does

- It sits at the bottom right, left of Copy; "Full / short" moves left of it while it shows. It is a `neutral` button (the window's buttons all have a fill of their own), made through the window's existing `makeButton`, so it is VaultComponentsLib's Button when the library is loaded and a plain `UIPanelButtonTemplate` button otherwise.
- A click puts **one line**, the link, into the read-only report EditBox, focuses it, highlights it and shows the copy hint at the bottom, exactly as Copy does. The plain-words heading above the box says it is a link to report the problem on GitHub, and the line below it says: press Command+C (on a Mac client, `IsMacClient`) or Ctrl+C, paste the link into the browser's address bar, check the form, add the steps, and submit; nothing is sent until the player submits. Selecting a problem, or "Full / short", puts the normal report back.
- Nothing is sent by Lightning Bug. The player reads the whole form on GitHub before submitting.

### The link

- `https://github.com/V2-VanishsVault/VaultUI/issues/new?` followed by, in this order: `template=bug.yml`, `title`, `addon`, `addon-version`, `client`, `lightning-bug`. Labels come from the template.
- `title`: the AddOn's dropdown label, a colon and the error's words (`Text.Words`), cut to 120 bytes.
- `addon`: the dropdown option label, exactly: `VaultUI`, `VaultComponentsLib`, `VaultUI Media` or `Lightning Bug`.
- `addon-version`: `ns.VERSION` for Lightning Bug; for the others `C_AddOns.GetAddOnMetadata(folder, "Version")` under `pcall`, kept only if it is readable text; else `unknown`.
- `client`: the game version and build as the form's placeholder writes them, `1.60.1 (71427)`, from Lightning Bug's own `Client` (`GetBuildInfo`).
- `lightning-bug`: the error message, a blank line, `Stack:` and the stack's lines (at most 30). Never the locals, never the session or report counts, never the date of first and last sight. The character and realm names are replaced with `<me>` (`Text.Scrub`), as in a copy. No code fences: the form renders this field as text.
- Every value passes Lightning Bug's `readable()` check (no secrets, strings and numbers only) again before use, even though stored problems already passed it.
- **Encoding:** every byte except `A`-`Z`, `a`-`z`, `0`-`9`, `-`, `.`, `_` and `~` becomes `%XX` in upper-case hex. Lua 5.1 strings are bytes, so UTF-8 text is encoded byte by byte, as URLs expect. A space becomes `%20` and a newline `%0A`; carriage returns are dropped. The result has no `|`, so the EditBox shows it as it is.
- **Length:** the whole link stays under 8,000 characters. When it would be longer, stack lines go first, from the bottom, and a `(trimmed)` line takes their place; when no stack line is left, the message is cut at a UTF-8 character boundary and ends with a space and `(trimmed)`. The title is cut the same way.

### Where the code lives

- A new file, `Report.lua`, listed in the `.toc` after `Text.lua`. It holds the link builder as pure functions, like `Text.lua`: WoW API only, no VaultComponentsLib, no frames, no saved data. `Window.lua` only adds the button and shows the result.
- `Capture.lua`, `Store.lua`, `Text.lua` and `Button.lua` do not change: the capture path keeps its rules (ADR-0014, ADR-0022).

## Consequences

- Players can report one of our bugs in a few steps: Report, the copy key, paste, check, submit. The issue arrives with the AddOn, version, client build and stack already in the right fields.
- They still press the copy key and paste themselves; the game gives us no other way. Submitting needs a GitHub account and a browser.
- The link carries the error text and the stack, which name files inside the player's `Interface/AddOns` folder but no account, character or realm names. The player sees everything before sending it.
- The link builder is pure and has its own spec (`tests/LightningBug/report_spec.lua`); the window spec checks the button with and without the library.
- In-game checks (Lightning Bug's in-game checklist): the Report button shows and hides with the selected problem; Ctrl+C or Command+C copies the whole link from the EditBox (a single line of several thousand characters, wrapped by the box); pasted into a browser, GitHub opens the bug form with the AddOn dropdown, version, client and Lightning Bug output filled in; a signed-out player is returned to the filled form after signing in. Each of these is unverified until then. If the dropdown does not take its prefill, the title still names the AddOn.
- If the form's field ids or dropdown labels change, `Report.lua` and its spec must change in the same pull request. `bug.yml` gains a comment saying so.

## Alternatives considered

- **Copy to the clipboard with `CopyToClipboard`.** Restricted to secure code (above). Lost: AddOn code cannot use it.
- **Create the issue directly through GitHub's API.** AddOn Lua has no network access, and a token in an AddOn would be public. Lost.
- **A Report button for every AddOn's errors.** Most errors belong to other authors, whom our tracker cannot help. Lost.
- **Put the whole report in the issue body (`body=`).** Issue forms ignore `body`; the form's own fields are where the text belongs. Lost.
- **A short link through a link shortener or our own site.** Needs a network service and sends the player's error text through it. Lost.
- **The full report, locals included.** Locals can hold player data, and the link would often pass the length limit. Lost: the player can still paste the full copy into the form by hand.
