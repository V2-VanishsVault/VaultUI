# ADR-0036: Player and developer documentation on vanishsvault.com/learn

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (the location: vanishsvault.com/learn). Agent, within that decision: the folder, the generator and the publishing step
- **Related:** ADR-0008, ADR-0010, ADR-0011, ADR-0012, ADR-0013, ADR-0034, ADR-0035

## Context

Players need to know how to install and use the AddOns. Plugin authors need an API reference, guides and the deprecation calendar ADR-0034 promises. The owner decided all of it lives on the owner's site, in its Learn section.

`docs/` in this repository is internal: ADRs, research, the plan and the work log. It is written for the owner and for agents, not for players.

How the site's Learn section works today (read in the site repository, not changed):

- Learn content is Markdown kept in the site's repository, reviewed in pull requests and built in at build time (the site's own ADR-009).
- Articles are files in `apps/web/content/learn/articles/*.md`, bundled with Vite's `import.meta.glob`. Nothing is read from disk at run time.
- Frontmatter is plain `key: value` lines: `title` and `slug` are required, `description` and `publishedAt` optional. A duplicate slug fails the build.
- `@v2/content` parses GitHub-flavored Markdown plus a few directives (`:::callout`, `::image`, `:::steps`, `:kbd[]`) and GitHub-style `> [!TIP]` callouts. Any Markdown node it does not support fails the build, including raw HTML, footnotes and reference-style links. Unknown block and container directives (`::name`, `:::name`) fail; an unknown inline `:name` stays as literal text (so "16:9" is fine). The known directives have their own rules: `::image` needs alt text and valid `align`, `float` and `width`, `:::steps` needs step headings, and foldable callouts (`[!TIP]+`) are rejected.
- A link must start with `#`, `/`, `./`, `../` or `http(s)://`. Anything else fails the build: a bare `guide.md`, `mailto:`, or a relative path containing `:`.
- `@v2/content` is a private workspace package of the site repository, so this repository cannot import it.
- Articles appear at `/learn/a/<slug>`. `/learn/docs` is a placeholder for product docs. While Learn is gated (`LEARN_COMING_SOON`), deep links redirect to `/learn`, but `/learn/docs/...` stays open.
- There is no feed route yet.

## Decision

We will write player and developer docs in this repository, next to the code, and publish them to vanishsvault.com/learn.

### Where the source lives

- A new top-level `learn/` folder, apart from the internal `docs/`:
  - `learn/player/<AddOn>/`: install, settings, slash commands, troubleshooting, one page per topic;
  - `learn/developer/`: getting started, guides, migration guides and the SDK (ADR-0035), with pages about one AddOn's API in `learn/developer/<AddOn>/`.
- Each page uses the site's frontmatter and only the Markdown the site's parser accepts.
- **The real gate is the site's own parser.** The site repository's CI runs its parser over `content/learn/vaultui/**` in every publish pull request, and a page that fails there is not published.
- A check here is only a fast pre-check that catches the common mistakes before a publish: raw HTML, footnotes, reference-style links, unknown block or container directives, links that are not `#`, `/`, `./`, `../` or `http(s)`, and the known directives' rules listed above. It is kept in step with the site by fixtures copied from the site's parse tests. Passing it does not promise that a page builds on the site.
- A doc change ships in the same pull request as the code it describes.

### The API reference is generated

- A generator reads the contracts (`contracts/*.lua`, LuaLS annotations) and writes one reference page per surface and major.
- It shows each function's parameters, returns and description, and the surface version it arrived in.
- Deprecated items show the replacement, when they may be removed (the earliest date and surface minor) and a link to the migration guide, taken from the `---@deprecated` annotations and the deprecation ledger (ADR-0034).
- The reference is generated output, not committed. CI runs the generator so a broken annotation fails the build.

### The deprecation calendar and feed

- The calendar and its RSS or Atom feed (ADR-0034) live on Learn, built from the deprecation ledgers.

### Publishing

- `bun run learn:build` writes `dist/learn/`: the pages from `learn/`, the generated reference, and the merged deprecation ledger as JSON. It rewrites links between pages (written as relative `page.md` links, which the site would reject) into site paths under `/learn/docs/vaultui/`.
- `bun run learn:publish --site <checkout>` copies `dist/learn/` into the site checkout at `apps/web/content/learn/vaultui/` on a new branch, for a pull request in the site repository. The owner runs it, because it writes outside this repository, as `dev:link` does. A CI job with a GitHub App can open that pull request later.
- We publish from release tags, not from `main`, so the docs match what players have. Each AddOn is tagged on its own (`<AddOn>/vX.Y.Z`, ADR-0011), so each AddOn's part is built from that AddOn's latest release tag: its player pages (`learn/player/<AddOn>/`), its developer pages (`learn/developer/<AddOn>/`) and the reference for its contracts. A publish replaces only the parts of AddOns that have a new tag; the others keep what was published from their own tags. Pages outside an AddOn folder (for example the getting-started guide) come from the newest tag of any AddOn.
- The site needs its own changes, decided and made in its own repository: a glob over `content/learn/vaultui/**`, routes under `/learn/docs/vaultui/...` with nested slugs, the calendar page and the feed route. This ADR does not change the site.

### One source of truth

- Discord posts, GitHub release notes and in-game text link to the Learn page instead of repeating it.
- The game cannot open links, so in-game text shows the URL in a box the player can copy.

## Consequences

- Docs are reviewed with the code and cannot drift as easily. The API reference cannot drift from the contracts.
- Authors find the reference, guides, deprecations and the feed in one place.
- Our pages are limited to the site's Markdown subset. Anything richer needs a site directive first.
- Two repositories take part in each publish, so a publish is a pull request in the site repository, not one command.
- New work: the `learn/` folder, the subset pre-check and its fixtures, the reference generator, `learn:build` and `learn:publish`, plus the site's routes, calendar, feed and the CI job that parses `content/learn/vaultui/**` in the site repository.

## Alternatives considered

- **Write the docs in the site repository:** they would drift from the code and miss code review.
- **Put public docs under `docs/`:** mixes player pages with internal ADRs and research, and the docs rules for agents would apply to them.
- **GitHub Pages or the GitHub wiki:** a second site to run, away from where the owner sends players.
- **A hand-written API reference:** drifts from the contracts within a release.
- **Read this repository from the site at build time:** couples the site's build to this repository's `main` and to unreleased changes.
