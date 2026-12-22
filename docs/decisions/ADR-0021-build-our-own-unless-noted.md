# ADR-0021: Build our own solution for everything players run, unless an ADR notes an exception

- **Status:** Superseded by ADR-0092
- **Date:** 2026-12-17
- **Decided by:** Owner (the rule and the LibStub exception); agent (the scope wording)
- **Related:** ADR-0006, ADR-0013, ADR-0015, ADR-0019, ADR-0022, ADR-0023, ADR-0024

## Context

The owner, on 2026-12-17: "Everything we build should use our own solution unless otherwise noted." Until then, several decisions leaned on other people's work:

- Lightning Bug became a display over BugGrabber whenever BugGrabber was installed (ADR-0014, ADR-0020).
- VaultComponentsLib's palette used Tailwind's color names and step numbers (ADR-0013).
- ADR-0015 left room to embed LibEditMode later, and the plan's last phase revisits it.
- VaultComponentsLib registers itself through LibStub (ADR-0006, ADR-0013).

## Decision

We will build our own solution for everything that ships in our AddOns, and for anything a player would otherwise have to install to use them. An exception exists only when an ADR notes it.

- **In scope:** code, data and art in `addons/`, and third-party AddOns or libraries our AddOns would depend on, embed or read at run time.
- **Our own includes the owner's own products:** the V2 Color Palette (ADR-0023, ADR-0024) and the art from the owner's `!BugVault` prototype.
- **Out of scope:**
  - Blizzard's UI code and APIs. They are the platform: we still build on the Menu API, ScrollBox, pools and the Settings API, as ADR-0013 says.
  - Developer tooling: Bun, Biome, rumdl, luacheck, StyLua, husky, release-please, GitHub Actions, and the store-upload step the plan lists for Phase 8. None of it reaches a player.
  - Reading other AddOns to learn how they work. ADR-0019 still governs what we may read and reuse.
- **Noted exceptions** are listed in `docs/THIRD-PARTY.md`, each with the ADR that approved it. The first one:
  - **LibStub** (public domain), approved by the owner here. It is the convention every WoW library uses to be found by version. Other authors already know `LibStub("VaultComponentsLib-1.0", true)`, and it adds no global of our own.
- **Consequences for earlier decisions:**
  - Lightning Bug replaces BugGrabber instead of displaying it (ADR-0022).
  - The palette is the V2 Color Palette (ADR-0023).
  - LibEditMode is no longer planned. If VaultUI's frames ever join Edit Mode, we will build our own way or write an exception ADR first.

## Consequences

- Fewer moving parts we don't control: no other author's update can break our AddOns.
- More to build: anything a common library would have given us (media registries, configuration frameworks, Edit Mode integration) is our own work.
- Every new third-party piece needs an ADR first, so `docs/THIRD-PARTY.md` stays complete.

## Alternatives considered

- **Use well-known community libraries where they are the norm** (Ace3, LibSharedMedia, LibEditMode): less to build, but the owner chose our own solutions.
- **Replace LibStub too:** our own lookup through a new global. Rejected by the owner: other authors would have to learn our way, and embedding the library later (ADR-0006) would need our own version negotiation.
