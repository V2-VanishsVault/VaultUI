# ADR-0092: Use the community libraries AddOn developers commonly use, instead of building our own

- **Status:** Accepted
- **Date:** 2026-12-21
- **Decided by:** Owner (the rule); agent (what counts as common, and the conditions each library must meet)
- **Related:** [ADR-0019](ADR-0019-sources-policy-for-agents-and-contributors.md), [ADR-0021](ADR-0021-build-our-own-unless-noted.md) (superseded), [ADR-0022](ADR-0022-lightning-bug-replaces-buggrabber.md), [ADR-0028](ADR-0028-embed-libsharedmedia-callbackhandler-and-libdatabroker.md), [ADR-0045](ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md), [ADR-0091](ADR-0091-embed-libdbicon-for-the-minimap-button.md), [docs/THIRD-PARTY.md](../THIRD-PARTY.md)

## Context

ADR-0021 said we build our own solution for everything players run, and use another author's work only when an ADR notes an exception. Since then, five libraries have each needed their own exception: LibStub, CallbackHandler-1.0, LibSharedMedia-3.0, LibDataBroker-1.1 (ADR-0028) and LibDBIcon-1.0 (ADR-0091). The minimap button showed the cost of the rule. We first built our own button (ADR-0089), then replaced it with LibDBIcon, because button-collector AddOns and players expect the common library.

The owner, on 2026-12-21: going forward we will use third-party libraries that are common among AddOn developers, like LibDBIcon. The owner would rather not reinvent the wheel for everything, especially when players likely already have these libraries installed and running through other AddOns.

That last point is how LibStub works. Every AddOn that embeds a library ships its own copy, but LibStub loads only the newest copy once and every AddOn shares it. A player who runs BigWigs, RareScanner or another of the many AddOns that embed LibDBIcon already has it running, so ours adds no extra copy in memory.

## Decision

We will use a common community library when one does the job, instead of building our own. ADR-0021's "build our own unless noted" rule is superseded.

### What counts as a common library

- Many AddOns embed it, and AddOn developers know its API (examples: LibStub, CallbackHandler, LibSharedMedia, LibDataBroker, LibDBIcon, and Ace3 pieces).
- It loads through LibStub or a similar version check, so copies from different AddOns share the newest one.
- It is maintained, and it works on Forever (Interface 16001). We check this before we depend on it, with `bun run api` for the APIs it calls and the in-game checklist.

### What each library still needs

- **A license we can ship.** MIT, BSD, zlib, public domain and similar permissive licenses are fine. LGPL, no stated license, or conflicting statements need the owner's approval, as ADR-0028 and ADR-0091 did, and are listed as release checks in `docs/plan/PLAN.md`. A library marked All Rights Reserved and nothing else is never shipped.
- **The official source.** We take it from its own project page or repository, with the owner's permission for the download, and record the URL, version and SHA-256 in a `NOTICE.md` beside it.
- **Unmodified.** The library goes whole into the `Libs/` folder of the AddOn that uses it, with its license file or a `NOTICE.md`. We never edit its files and never copy parts of it into our own files.
- **A short ADR and a row in `docs/THIRD-PARTY.md`**, saying what it is for, where it lives, its license and its source. One ADR may cover several libraries added together.
- **Embedded, not required.** Players never have to install a library on its own: each AddOn that needs one ships it. VaultComponentsLib's own API stays usable without any of them where it can.
- **Our rules still apply to how we call it.** Taint, combat lockdown and secret values (ADR-0016) apply to our calls into a library. A library that writes onto Blizzard frames in a way our rules forbid needs that noted in its ADR before we use it.

### What stays as it was

- **ADR-0019** still governs what we may read and copy. ElvUI is still never opened. Orbit and other All Rights Reserved code is still read only to learn. Embedding a whole library under its license is not copying.
- **Our own products stay our own:** VaultComponentsLib's components, themes and looks, the V2 palette (ADR-0023), Lightning Bug (ADR-0022), and the art.
- **Blizzard's APIs stay the platform,** and developer tooling stays out of scope, as ADR-0021 said.
- **Earlier choices are not reopened by this ADR alone.** Where we built our own and a common library exists (for example Edit Mode integration, which ADR-0021 ruled LibEditMode out of, or glows), the next change in that area compares the two and records the choice in its own ADR.

## Consequences

- Less to build and maintain. Players and other developers get the behaviour and settings they already know.
- Less memory for players who already run the same libraries through other AddOns.
- Another author's update can change behaviour: LibStub runs the newest copy, which may come from another AddOn, not ours. The in-game checklist for each library should include a run with another AddOn that embeds a newer copy, when one is installed.
- More third-party licenses to track. `docs/THIRD-PARTY.md` and the packaged `LICENSE` must stay complete, and `bun run check` must keep treating `Libs/` as third-party (no lint, no format, notices in the package).
- A library may create global names (LibDBIcon makes `LibDBIcon10_<name>` and `LibDBIconTooltip`). Our "no new globals" rule covers our own code, not a library's, and each library's ADR lists what it creates.

## Alternatives considered

- **Keep ADR-0021 and write an exception per library:** the result is close to this one, but every common library had to argue against a "build our own" default. The owner chose to make common libraries the default.
- **Require players to install libraries as separate AddOns:** fewer copies in our zip, but players would have to install extra things, and a missing library would break our AddOns. Embedding with LibStub gives the shared copy anyway.
- **Use any library, common or not:** more choice, but a little-used library is more likely to be broken or abandoned on Forever. Common use is the test the owner named.
