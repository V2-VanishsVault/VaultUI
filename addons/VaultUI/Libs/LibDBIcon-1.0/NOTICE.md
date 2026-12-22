# LibDBIcon-1.0

- Source: the official release on CurseForge, project 15552, file 9278071, released 2026-10-21: <https://www.curseforge.com/wow/addons/libdbicon-1-0>. Downloaded from <https://mediafilez.forgecdn.net/files/9278/71/LibDBIcon-1.0-v12.1.2.zip> on 2026-12-21. Also listed at <https://www.wowace.com/projects/libdbicon-1-0>. There is no official source repository.
- Version: v12.1.2, LibStub minor 57
- Author: Funkeh. Maintainer: nebula169.
- SHA-256:
  - `LibDBIcon-1.0-v12.1.2.zip` (10,541 bytes): `390eaec313bc6ae8c81cb4ad3aa0ae53fe4fd29867311b3d85a07498de49e01c`
  - `LibDBIcon-1.0.lua` (20,532 bytes): `cafa823dfb9f216eb476af4bcd2fad4c25c718f39b7565fa1c924dbebac41f91`
  - `lib.xml` (215 bytes): `f9f8ad1829bee7f9aabb610e3a2e6e930119e4b7ea5e4acdff9524567a440356`
- Taken from the zip: only `LibDBIcon-1.0/LibDBIcon-1.0.lua` and `LibDBIcon-1.0/lib.xml`. The LibStub, CallbackHandler-1.0 and LibDataBroker-1.1 copies bundled in the zip are not used; VaultComponentsLib's and VaultUI's own embedded copies load instead.
- Changes: none. Both files are byte-for-byte copies of the release. Do not edit them; replace them with a newer release instead.
- License: the two statements upstream disagree, and the zip has no license file.
  - The CurseForge and WowAce project pages state "Ace3 Style BSD".
  - The release's own `LibDBIcon-1.0.toc` says `## X-License: All Rights Reserved`.
  - The owner's decision (2026-12-21): treat the project pages' BSD license as the one that applies, and embed the library unmodified. No license text is invented here. Whether to ask the author to settle the statement is a release check, as LibDataBroker's missing license is.
- Embedded unmodified by owner decision, as an exception to [ADR-0021](../../../../docs/decisions/ADR-0021-build-our-own-unless-noted.md) ([ADR-0091](../../../../docs/decisions/ADR-0091-embed-libdbicon-for-the-minimap-button.md)).
