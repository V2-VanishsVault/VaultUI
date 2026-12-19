# ADR-0028: Embed LibSharedMedia-3.0, CallbackHandler-1.0 and LibDataBroker-1.1 unmodified

- **Status:** Accepted
- **Date:** 2026-12-17
- **Decided by:** Owner (embed the three libraries unmodified; Blizzard's AddOn compartment instead of LibDBIcon); agent (where each lives, the wiring and the license handling)
- **Related:** ADR-0006, ADR-0008, ADR-0016, ADR-0019, ADR-0021, ADR-0024, [research 03](../research/03-daylightui-study.md), [research 16](../research/16-textures-gradients-animation.md)

## Context

ADR-0021 says we build our own solution for everything players run, unless an ADR notes an exception. LibStub is the only exception so far.

Three community libraries are conventions other AddOns expect:

- **LibSharedMedia-3.0 (LSM)** is the shared registry of textures, fonts, borders, backgrounds and sounds. Players pick a status bar texture or font in one AddOn from what every other AddOn registered. Without it, our textures are invisible to other AddOns, and theirs to us.
- **CallbackHandler-1.0** is the event helper LSM needs. LSM uses it to announce new media.
- **LibDataBroker-1.1 (LDB)** is the shared format for launchers and data feeds. Broker displays (minimap button bars, info bars) show any AddOn's LDB objects.

The owner asked for them to be embedded unmodified, and asked whether newer alternatives exist. None replaces them as the convention: other AddOns still read and write these three. A fourth, LibDBIcon (minimap buttons), was also considered. The owner chose Blizzard's AddOn compartment instead: the menu behind the minimap's AddOns button, which Forever has (verified (Blizzard source): `Blizzard_Minimap/Camelot/AddonCompartment.xml` defines `AddonCompartmentFrame`).

The three licenses differ, and ADR-0021's wording assumed MIT, BSD or public domain:

- CallbackHandler-1.0 ships a BSD-style `LICENSE.txt`.
- LSM states LGPL-2.1 in its file header and ships no license file.
- LDB states no license at all: no license file and no header.

LSM also calls `getfenv(0)` to find the global table. ADR-0008 and our forbidden-API scan ban `getfenv`.

## Decision

We will embed the three libraries unmodified, as exceptions to ADR-0021.

- **Where each lives.**
  - `addons/VaultComponentsLib/Libs/CallbackHandler-1.0/` (Lua, XML and `LICENSE.txt`) and `addons/VaultComponentsLib/Libs/LibSharedMedia-3.0/` (`LibSharedMedia-3.0.lua`, `lib.xml`, `NOTICE.md` and `LICENSE.txt`). VaultComponentsLib owns textures and fonts, so it owns the media registry.
  - `addons/VaultUI/Libs/LibDataBroker-1.1/` (Lua and `NOTICE.md`). Only VaultUI has a launcher.
  - Each copy is byte for byte the upstream file. The LibStub and CallbackHandler copies bundled inside the LSM download are not used; VaultComponentsLib's own copies load instead.
- **Load order.** `VaultComponentsLib.toc` loads LibStub, then `CallbackHandler-1.0.xml`, then `LibSharedMedia-3.0/lib.xml`, before any Core file. `VaultUI.toc` loads LibDataBroker first. That is safe because `## Dependencies: VaultComponentsLib` loads LibStub before VaultUI.
- **Licenses, as stated upstream.**
  - CallbackHandler-1.0: BSD-style, `LICENSE.txt` beside it.
  - LSM: LGPL-2.1, as its header says. LGPL section 1 asks for the license text with the code. `LICENSE.txt` beside it is the standard FSF LGPL-2.1 text, copied from a local copy on the development machine (nothing was downloaded). `NOTICE.md` says where it came from.
    - *Erratum, 2026-12-17:* the local copy was later replaced by the official text downloaded from <https://www.gnu.org/licenses/old-licenses/lgpl-2.1.txt> (26,419 bytes; SHA-256 `20e50fe7aae3e56378ebf0417d9de904f55a0e61e4df315333e632a4d3555d95`), as `NOTICE.md` records. The same applies to the Consequences bullet about the local copy. The decision is unchanged.
  - LDB: no license stated. We embed it anyway, by the owner's choice. `NOTICE.md` says so.
  - The package build lists every license and notice file under `Libs/` in the packaged `LICENSE`.
  - `docs/THIRD-PARTY.md` has a row for each.
- **`getfenv` stays banned in our code.** LSM's `getfenv(0)` is allowed only inside `Libs/`, which the linters, the Lua parse and the forbidden-API scan skip. ADR-0008 does not change.
- **How we use them.**
  - `VCL.Media` (`Core/Media.lua`) wraps LSM: `Register`, `Fetch`, `List`, `HasShared` and `TYPES`. It keeps its own list too, so it works if LSM is missing. When LSM announces new media or a new global override that a widget uses, styles are invalidated and widgets repaint.
  - VaultUI's LDB object "VaultUI" is a launcher. The same actions are registered with `AddonCompartmentFrame:RegisterAddon`, guarded by existence and `IsForbidden` checks and `pcall`. We add no global function and no `AddonCompartmentFunc` `.toc` field.
- **Not embedded:** LibDBIcon (the compartment replaces it) and the rest of Ace3. A further library needs its own ADR.

## Consequences

- Our textures and fonts show up in other AddOns' pickers, and theirs in ours.
- A newer copy of LSM or CallbackHandler in another AddOn wins through LibStub. Our code must work with any version that keeps the public API.
- The repository now carries three more licenses. LDB has none, so its legal status is unclear. A release is blocked until the owner is satisfied with that risk; THIRD-PARTY.md and the NOTICE file record it.
- The LGPL text came from a local copy, not from upstream. If the owner wants it fetched from the FSF instead, it can be replaced; the text is the same.
- `AddonCompartmentFrame:RegisterAddon` puts our table into Blizzard's list of compartment entries. The compartment menu is not protected, so we judged it safe; the in-game checklist includes a taint check.
- The root `CLAUDE.md` Sources table still speaks of "MIT, BSD or public-domain libraries". It should name this ADR for the LGPL and unlicensed cases.

## Alternatives considered

- **Our own media registry and launcher format:** other AddOns would not see our media, and broker displays would not show VaultUI. The owner chose the conventions.
- **Newer alternatives:** none has replaced these three as what other AddOns read and write.
- **LibDBIcon for a minimap button:** another library, and Forever already has the AddOn compartment. The owner chose the compartment.
- **A `.toc` `AddonCompartmentFunc` entry:** needs a new global function, which our rules avoid.
- **Patch out LSM's `getfenv(0)`:** the copy would no longer be unmodified, and a newer copy elsewhere would load anyway.
- **Leave LDB out until its author states a license:** the owner chose to embed it.
