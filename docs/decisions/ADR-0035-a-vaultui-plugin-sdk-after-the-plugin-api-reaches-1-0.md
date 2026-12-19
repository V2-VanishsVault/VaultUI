# ADR-0035: A VaultUI plugin SDK after the plugin API reaches 1.0

- **Status:** Proposed
- **Date:** 2026-12-17
- **Decided by:** Agent, at the owner's request; the owner approved planning it. Waiting for the owner to accept the shape
- **Related:** ADR-0012, ADR-0017, ADR-0018, ADR-0021, ADR-0029, ADR-0034, ADR-0036

## Context

The owner wants third-party plugin developers to have an easy start. Writing a WoW AddOn has traps a web developer does not expect: Lua 5.1 only, a `.toc` file instead of a package manifest, no test runner, no types for the game's API, and a game client that must be restarted to see new files.

This repository already solved each of those for itself:

- `.toc`, folder layout, `.luacheckrc` and `.stylua.toml` that pass our checks;
- contracts as LuaLS types (`contracts/*.lua`, `types/forever.lua`);
- a headless test harness and WoW stubs run by LuaJIT (`tests/lib/`, `tests/stubs/`, ADR-0017);
- the Forever API lookup over Blizzard's pinned docs (`tools/forever-api/`, ADR-0018);
- `dev:link`, which links an AddOn folder into the game (`scripts/dev-link.ts`);
- a TGA writer that checks power-of-two sizes (`encodeTga` in `scripts/textures.ts`);
- the Lua 5.1 parse and the forbidden-API scan.

Handing these out before the plugin API is stable would teach authors an API that may still break (ADR-0034 exempts 0.x).

## Decision

We will build a VaultUI plugin SDK after the plugin API reaches 1.0, from the tools this repository already uses. It is extracted, not rewritten: the repository and the SDK use the same code.

### What it holds

- **`create-vaultui-plugin`, a starter project generator.** It writes a `.toc` (`## Interface: 16001`, `## Dependencies: VaultUI`, the plugin `X-` fields from ADR-0034), the folders, `.luacheckrc` and `.stylua.toml`, a sample plugin that calls `VaultUI.Register` with an explicit API major, a sample spec, and a short README linking the developer docs (ADR-0036).
- **Published contracts as LuaLS types.** The `contracts/*.lua` files of each supported major and `types/forever.lua`, so the author's editor checks calls and shows `---@deprecated` items struck through.
- **The headless test harness and WoW stubs,** with a runner, so authors can test plugin logic without the game.
- **The Forever API lookup.** The SDK carries the tool, not Blizzard's source: the author's own machine downloads the pinned source into its cache, as ours does (ADR-0018).
- **`dev-link`,** generalized to link the author's plugin folder.
- **A PNG-to-TGA converter, first.** It checks that both sides are a power of two, reports whether the image has alpha, and writes a correct uncompressed 32-bit TGA header. It reuses `encodeTga`.
- **Also worth extracting:** the Lua 5.1 parse and the forbidden-API scan, as checks in the generated project.

### What it does not hold yet

- **BLP output is deferred.** Writing BLP needs DXT compression, which is real work to get right, and the game loads TGA fine. A later ADR can add it if file size becomes a problem.

### Rules for authors and for us

- **Plugin authors are not bound by ADR-0021.** That rule covers what our AddOns ship. Authors may use any library they like, under its own license.
- **Gate:** work starts when the plugin API reaches 1.0 and ADR-0034 is in force. Extracting shared code earlier is fine where it helps this repository.
- **Versioned like any public surface (ADR-0034).** The SDK has its own semantic version. Each generator release targets a named plugin API major, and the contract types ship for every supported major.
- The SDK is MIT like the rest of our code (ADR-0024). It must not contain the V2 palette data, the gradient packs or Blizzard's source.

## Consequences

- A new author gets a project that loads, lints and tests on the first run, with the same gates we use.
- Shared code moves into one place both this repository and the SDK import. Our scripts get a small refactor first.
- The SDK becomes a public surface to keep stable, with its own changelog and notices.
- Still open for the owner: where it is published (npm under an organization scope, or GitHub releases run with `bunx`), and whether it lives in this monorepo or its own repository.

## Alternatives considered

- **No SDK, only docs:** authors would copy our config by hand and miss the Lua 5.1 and stub traps.
- **Build it now, before 1.0:** authors would learn an API that can still break.
- **Write a fresh SDK:** two copies of every tool would drift apart.
- **BLP converter first:** costs more and gains little, since TGA loads fine.
- **Recommend an existing community template:** none knows our plugin API or Forever's rules, and its upkeep is out of our hands.
