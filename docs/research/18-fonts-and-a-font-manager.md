# Fonts in VaultComponentsLib and VaultUI, and what a Font Manager can do

Research note 18. Status: desk research, 2026-12-18; read-only pass, nothing in the repository or in `~/Downloads` was changed. Checked against the pinned Blizzard UI source (`.cache/wow-ui-source`, build 1.60.1.71427) and `bun run api`. Nothing was run in the game. Revised 2026-12-19: the drop-folder import was not pursued (see Revision 2026-12-19).

Scope: how fonts work in VaultComponentsLib (VCL) and VaultUI today, what the game's font API allows, and what a Font Manager in the VaultUI window can and cannot do: enable and disable per font, "import", replacing the whole game UI's font, and other client languages. Which fonts may ship is [research 17](17-legible-font-set-and-licences.md).

Tags: **verified (local)** = read in this repo or on this machine; **verified (Blizzard source)** = pinned source or `bun run api`; **community** = third-party site, with URL; **unverified** = still needs an in-game probe (probes F1 to F7 at the end).

## Summary

- **Today neither AddOn ships a font.** VCL has a LibSharedMedia wrapper (`VCL.Media`). LibSharedMedia-3.0 (LSM) is the shared list of named media that AddOns read and add to. VCL also has a `font` field in text parts, but the default tokens define no `font` scale, so every widget draws with `STANDARD_TEXT_FONT` or a template font.
- **Per-font enable and disable can be done**, with one limit: LSM cannot unregister. "Disabled" therefore means "not registered at the next load". Disabling takes effect after a `/reload`; enabling can take effect at once.
- **Import from disk cannot be done.** An AddOn cannot list or read files, so there can be no in-game file picker. What can be done: a drop folder plus typing the file name. The font is validated with `SetFont`'s return value. The file may need a full client restart first: the wiki says `/reload` has been enough since 9.0.1, but that is untested on Forever (probe F2). Fonts that other AddOns register through LSM can also be adopted. *(2026-12-19: the drop folder was not pursued; [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md) removed import. Adopting LSM fonts stays.)*
- **Replacing the font of the whole game UI can probably be done with low taint risk, as an opt-in module.** Two catches: the damage font only changes after a relog, and replacing Blizzard's multi-alphabet font families may break non-Latin text. Probes F4 to F6 must pass first.
- **Other client languages need a plan.** On koKR, zhCN, zhTW and ruRU clients, LSM silently refuses any font registered without a matching language mask. VCL's wrapper cannot pass one today.
- **Licensing blockers in the Downloads folder:** `Expressway.ttf` says "Do not distribute" in its own name table; `CalibriBold.ttf` and `SF-Pro.ttf` are proprietary. Expressway was one of the fonts the owner asked for, so it needs a decision ([research 17](17-legible-font-set-and-licences.md)).
- **Recommendation:** put a small core set (2 to 4 files) in VCL as typography tokens. Put the curated set in a separate optional media AddOn, with its own licence notices and an exception ADR under ADR-0021.

## 1. What exists today

| Fact | Source |
| --- | --- |
| VCL ships no font files. `Media/` holds `icon.png` and `Textures/*.tga` only. `Media.OWN` is empty ("Empty until the art lands") | verified (local): `addons/VaultComponentsLib/Media/`, `Core/Media.lua` |
| `VCL.Media` has `Register(type, key, path)`, `Fetch(type, key, fallback)`, `List(type)` and `HasShared()`. Fetch calls `lsm:Fetch(type, key, true)` (no LSM default), then VCL's own list, then the fallback, then a default per type. The font default is `STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"` | verified (local): `Core/Media.lua` lines 36-39, 113-136 |
| Fetch honours LSM's global override (`SetGlobal`) on purpose. When a fetched key is registered later, or a global override is set, VCL drops its style caches and repaints | verified (local): `Core/Media.lua` header, `onRegistered`, `onSetGlobal` |
| `Register` has **no language-mask argument**. It also stores the path in VCL's own list **even when LSM refuses it**, so `Fetch` can still return a font LSM refused while `List` (which prefers LSM's list) leaves it out | verified (local): `Core/Media.lua` lines 96-109, 139-158 |
| Text painting: `Paint.ApplyText` uses `tokens.font[part.font or "sans"]`, else `part.font` (a path), else `STANDARD_TEXT_FONT`. It **ignores `SetFont`'s return value** | verified (local): `Core/Paint.lua` lines 636-637 |
| `Tokens.Defaults()` returns `fontSize` and `lineHeight` from V2 but **no `font` scale**. The contract documents `font?` as "a font token ("sans") or a font file path" | verified (local): `Core/Tokens.lua` lines 104-118, 171-195; `contracts/VaultComponentsLib.lua` line 586 |
| Text, Button and Tabs create their font strings from `GameFontHighlight`, because the client refuses `SetText` on a font string with no font ("Font not set") | verified (local): `Components/Text.lua` lines 87-90 |
| VaultUI's Media page previews every LSM font with `pcall(font.SetFont, font, path, 14, "")`. It treats `ok and result ~= false` as success and otherwise shows "missing" | verified (local): `addons/VaultUI/Pages/Media.lua` lines 138-145 |
| VaultUI's Style module saves accent, surface, mode and reducedMotion. It has no font setting. VaultUI has `SavedVariables: VaultUIDB`. VCL has no SavedVariables | verified (local): `addons/VaultUI/Modules/Style.lua`, both `.toc` files |
| Lightning Bug calls `SetFont(STANDARD_TEXT_FONT, ...)` directly | verified (local): `addons/!LightningBug/Window.lua`, `Button.lua` |
| PLAN lists "Fonts (and their licenses)" as a Phase 2 open item and "Theme editor basics (palette, radius, fonts)" | verified (local): `docs/plan/PLAN.md` lines 95, 149 |

## 2. The game's font API on Forever

| Fact | Source |
| --- | --- |
| `FontString:SetFont(fontFile, fontHeight, flags?) -> success: bool` and `EditBox:SetFont(...) -> success: bool`. Both carry the restrictions `RequiresValidFontAsset` and `RequiresValidFontHeight` | verified (Blizzard source): `bun run api SetFont` |
| `Font:SetFont(fontFile, height, flags)` on **font objects** (and MessageFrame) documents **no return value**. To validate a path, test it on a throwaway FontString, not on a font object | verified (Blizzard source): `bun run api SetFont` |
| The wiki says EditBox `SetFont` returns true for a valid font and otherwise nil, and that `flags` has been required since 10.0.0, except that nil is allowed on FontStrings | community: <https://warcraft.wiki.gg/wiki/API_FontInstance_SetFont> |
| What a FontString shows after a failed `SetFont`: probably its earlier font | unverified (probe F1) |
| `CreateFont(name)` is a global. It is not in the generated API docs, but Blizzard calls it, and then `CopyFontObject` | verified (Blizzard source): `Blizzard_SharedXML/FontableFrameMixin.lua` lines 120, 131 |
| `CreateFontFamily(name, members)` takes members `{ alphabet, file, height, flags }`. `Font:GetFontObjectForAlphabet(alphabet)` exists. `Font:SetFontHeight` keeps the flags | verified (Blizzard source): `bun run api CreateFontFamily`, `CreateFontFamilyMemberInfo`, `GetFontObjectForAlphabet`, `SetFontHeight` |
| Blizzard's font families have five alphabets: `roman`, `korean`, `simplifiedchinese`, `traditionalchinese`, `russian`. Each appears 189 times in `Blizzard_Fonts_Shared`: 174 in-game families plus 15 in `Shared/GlueFonts.xml`, which loads only on the login screens | verified (Blizzard source): grep of `Blizzard_Fonts_Shared/*/*.xml` |
| `C_UIFileAsset.IsKnownFile(asset)` is true if the asset ships with the client or is a known loose file; the docs say existence or openability of loose files is not verified | verified (Blizzard source): `bun run api IsKnownFile` |
| A font file added while the client runs: the repository disagrees with itself. [Research 08](08-wow-rendering-capabilities.md) says `/reload` has been enough since 9.0.1 (wiki). [Research 16](16-textures-gradients-animation.md) and ADR-0029/0040 say a full restart is needed. Research 16 itself tags the restart claim unverified. The `IsKnownFile` wording suggests the client keeps an index of known loose files, but that index could be rebuilt on `/reload`. The wiki's SetTexture page, re-read on 2026-12-18, does say that since 9.0.1 new files under `Interface/AddOns/` need only a `/reload` | verified (local) for what the notes say; community for the wiki (<https://warcraft.wiki.gg/wiki/API_TextureBase_SetTexture>); the behaviour on Forever is unverified (probe F2) |

## 3. LibSharedMedia-3.0 (embedded copy, 3.0-189, minor 12000005)

| Fact | Source |
| --- | --- |
| API: `Register(type, key, data, langmask)`, `Fetch(type, key, noDefault)`, `IsValid`, `HashTable`, `List`, `GetGlobal`/`SetGlobal`, `GetDefault`/`SetDefault`. Callbacks: `LibSharedMedia_Registered`, `LibSharedMedia_SetGlobal` | verified (local): `Libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua` |
| **No unregister.** `Register` returns false for a key that already exists: the first registration wins. `SetDefault` only works when no default is set | verified (local): lines 288-291, 340-347 |
| Fonts are checked with `C_UIFileAsset.IsKnownFile`. An unknown font is **reported through `geterrorhandler()`**, which means Lightning Bug records an error, and `Register` returns false. Fonts, unlike textures, are not checked for an `Interface` prefix | verified (local): lines 251-263 |
| A font registered **without a langmask is refused on any non-western client**, and one whose mask lacks the client's bit is refused on that client. The bits are `koKR=1`, `ruRU=2`, `zhCN=4`, `zhTW=8`, `western=128` | verified (local): lines 28-35, 259-262 |
| `SetGlobal(type, key)` makes **every** `Fetch` of that type return that key, for every AddOn that uses LSM. It is the only built-in "global font", and it reaches LSM consumers only, not Blizzard's UI | verified (local): lines 298-303, 327-334 |
| `List` and `HashTable` return LSM's own internal tables. Removing entries from them by hand would break LSM's sorted-list invariant and every other AddOn's assumptions: do not do it | verified (local): lines 222-244, 309-321 |
| Fonts from other AddOns appear in `LSM:List("font")` with no owner attached. We can tell ours apart only by path prefix, which the Media page already does with `Interface\AddOns\VaultComponentsLib\`. An AddOn that registers before LSM is loaded, or without LSM in its optional dependencies, may register nothing | verified (local): `Pages/Media.lua` `isOurs`; prior art: the ForeverForge font pack registers with its own suite's media list when that is loaded, else with LSM when LSM is present. Its optional dependencies name the `SharedMedia` AddOn, not LibSharedMedia-3.0 itself |

## 4. Answers

### (a) Per-font enable and disable

Doable. The design:

1. **Catalog vs registration.** Ship a static catalog: key, file, category, glyph coverage. Register only the enabled entries with LSM. Disabled entries never enter LSM or VCL's own list. Since LSM cannot unregister, this is the only honest kind of "disable". verified (local)
2. **Timing.** SavedVariables (the per-account settings file) are readable from the owning AddOn's `ADDON_LOADED` by default. (Corrected in verification: an AddOn whose `.toc` has `## LoadSavedVariablesFirst: 1` gets them before its own files run, so it can read them at file load. The directive exists since 11.1.5, [research 10](10-error-catcher-technical.md) measured it honoured on Forever, and Lightning Bug already uses it. See the Verification section.) VCL has no SavedVariables and loads before VaultUI. So VCL should not auto-register the curated set. It should expose a call, something like `VCL.Fonts.Register(enabledSet)`, that VaultUI makes in its `ADDON_LOADED` with the list from `VaultUIDB`. Without VaultUI, a default applies. Fonts registered at that point reach other AddOns through `LibSharedMedia_Registered`. Well-behaved consumers listen for it; others only see what existed when they first looked. verified (local) for the load order; consumer behaviour is unverified
3. **Live behaviour.** Enabling can register at once and fire the callback, and VCL repaints by itself. Disabling needs a `/reload`, because the key stays in LSM until then. The UI should say "takes effect after /reload". verified (local)
4. **A setting that used a disabled font.** After the reload the key is not registered. `VCL.Media.Fetch("font", key)` then falls through to the fallback or `STANDARD_TEXT_FONT`. Do not rewrite the saved key. Show it in pickers as "Name (disabled)", draw with the fallback, and restore it when the font is enabled again. Other AddOns that saved the same key get their own fallback; LSM's default is "Friz Quadrata TT" on western clients unless they pass `noDefault`. The Font Manager could warn "used by: VaultUI text, ..." before disabling. verified (local) for the Fetch path
5. **Hide disabled fonts in our pickers.** Our pickers come from `VCL.Media.List("font")`, which then naturally lacks disabled fonts. The Font Manager itself lists the catalog plus everything in LSM. verified (local)
6. **Fix first:** `Media.Register` keeps a refused path in its own list. Either drop it from the own list when LSM refuses, or document it. Otherwise "disabled" or "wrong-language" fonts still resolve through `Fetch`. verified (local)

### (b) "Import"

*Not pursued (2026-12-19). The findings below still hold, but the owner removed import from the Font Manager in [ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md). See Revision 2026-12-19.*

- **An in-game file picker cannot be done.** AddOn Lua has no file system access: it cannot list folders, read files or copy files. The game only loads files the `.toc` lists and media paths that code names. unverified as a documented rule, but consistent with the sandbox every API in the pinned docs describes
- **What can be done:**
  1. A **drop folder** that our releases never overwrite. A CurseForge or WoWUp update replaces a released AddOn's folder, so user files inside it would be deleted. So it must not be inside VaultUI, VCL or the media AddOn. Options: a tiny user AddOn folder the player creates once (for example `Interface/AddOns/VaultUI_MyMedia/` with a two-line `.toc` we document, or one we ship once and never update), or a folder with no `.toc`. Whether the client knows loose files under a folder with no `.toc` is unverified (probe F3).
  2. The player **types the file name** in the Font Manager. We build the path `Interface\AddOns\VaultUI_MyMedia\<name>`, check it with `C_UIFileAsset.IsKnownFile`, then call `SetFont` on a hidden test FontString and keep the font only if that returns true. IsKnownFile does not prove the file opens, so the `SetFont` result is the real test. verified (Blizzard source)
  3. Store `{ key, file, langmask }` in `VaultUIDB` and register it at each load. **Never pass an unchecked path to LSM**: on failure it reports an error to the error handler, and Lightning Bug would record it. verified (local)
  4. **Tell the player a full client restart is probably needed** after copying the file, before typing the name. unverified (probe F2): if `/reload` turns out to be enough, relax this.
- **Adopting other AddOns' fonts** can be done today. List `LSM:List("font")` entries whose path is not ours, show them under "From other AddOns", and let the player pick them or hide them from our pickers (a hide list in our settings; we cannot stop the other AddOn registering them). verified (local)

### (c) Replacing the font of the whole game UI

- **Globals.** `STANDARD_TEXT_FONT`, `UNIT_NAME_FONT` and `DAMAGE_TEXT_FONT` are set per locale in a `<Script>` at the top of `Blizzard_Fonts_Shared/Shared/GameFonts.xml`. `NAMEPLATE_FONT = "GameFontWhite"` and `NAMEPLATE_SPELLCAST_FONT = "GameFontWhiteTiny"` name font objects. **No Blizzard Lua in the pinned source reads the three file globals**, so only the engine does. Overwriting them from AddOn code should therefore taint no Blizzard Lua path. That is an inference: the engine's own reads cannot be seen in the source (probe F5). verified (Blizzard source): a grep of the whole tree finds them only in `GameFonts.xml`, plus `UNIT_NAME_FONT_KOREAN/CHINESE/CYRILLIC/ROMAN` in `GameFontStyles.xml`
- **When the engine reads them.** Damage-number AddOns report that the 3D damage font is cached at login: `/reload` is not enough, and the player must log out to character select and back in. community: <https://www.curseforge.com/wow/addons/simple-combat-font>, <https://www.curseforge.com/wow/addons/floating-damage-fonts> (both say to log out to character select); only <https://www.curseforge.com/wow/addons/dmgfontchanger> says outright that `/reload` is not enough. That the last AddOn to set `DAMAGE_TEXT_FONT` before the engine reads it wins follows from it being a plain global. None of these pages says it (corrected in verification). unverified. When `UNIT_NAME_FONT` is read is unverified (probe F4).
- **Font objects** (`GameFontNormal`, `GameFontHighlight`, `SystemFont_*`, `NumberFont_*`, `ChatFontNormal`, and so on). `GameFontNormal` inherits `SystemFont_Shadow_Med1`, which is a `<FontFamily>`. There are 58+66+30+20 FontFamily definitions in Shared and Mainline `Fonts.xml` and `GameFonts.xml`. Calling `:SetFont` on them is a method call on a widget object and not a protected call. ADR-0016 rule 2 still names "global font objects" explicitly, so a game-wide font module must amend rule 2 in its own ADR rather than argue that a method call is not a field write. verified (Blizzard source) for the structure; "no taint, works in combat" is unverified (probe F5)
- **Risks:**
  1. `SetFont` on a FontFamily probably replaces the file for the client's alphabet only, or collapses the family. Either way, Korean, Chinese or Cyrillic text could lose glyphs. unverified (probe F6)
  2. Blizzard code copies fonts with `GetFont` then `SetFont` (chat: `FCF_SetChatWindowFontSize`), so size changes keep our file. verified (Blizzard source): `FloatingChatFrame.lua` lines 1097-1098
  3. Sizes, outlines and shadows must be kept: change the file only (`local _, h, f = obj:GetFont(); obj:SetFont(new, h, f)`). verified (Blizzard source) for the `GetFont` signature
  4. Some frames are forbidden, such as some nameplates. Touching them must check `IsForbidden()` first. repository rule (ADR-0016)
  5. Undoing it needs a `/reload` (we keep no copy of the old state), and `DAMAGE_TEXT_FONT` needs a relog.
- **Advice:** a separate VaultUI module, off by default. Setting the three globals and the font objects at file load is the earliest point we control, which matters for the damage font. It needs its own ADR noting the reconfiguration of Blizzard font objects, written after probes F4 to F6.

### (d) Fallback for other client languages (koKR, zhCN, zhTW, ruRU)

- LSM refuses unmasked fonts on these clients. So `VCL.Media.Register` needs a fourth `langmask` argument, and the catalog needs per-font coverage. verified (local)
- Coverage measured from the files' cmap tables (the font's table of which characters it has). None of them has Hangul or CJK. verified (local):
  - **With Cyrillic:** Expressway, Roboto, Roboto Condensed, Roboto Mono, Noto Sans, Fira Sans, PT Sans, Andika, Source Sans 3, Exo 2, Alegreya.
  - **No Cyrillic:** Atkinson Hyperlegible Next, Atkinson Hyperlegible Mono, Lexend, Cinzel, Oxanium, Marcellus.
- So on ruRU, only the Cyrillic-capable fonts should register, each with `LOCALE_BIT_western + LOCALE_BIT_ruRU`. On koKR, zhCN and zhTW, register none of the Latin-only fonts. Our typography tokens then resolve to `STANDARD_TEXT_FONT`, which Blizzard sets per locale (`2002.TTF`, `ARKai_T.ttf`, `blei00d.TTF`, `FRIZQT___CYR.TTF`). verified (Blizzard source)
- Better long-term option: make each typography token a **font family** with `CreateFontFamily`. `roman` gets our file. `korean`, `simplifiedchinese` and `traditionalchinese` get Blizzard's locale files. `russian` gets ours if it has Cyrillic, else `FRIZQT___CYR.TTF`. Widgets then use `SetFontObject`. Two things are unverified: whether a family picks the member by client locale or per glyph (which matters for Cyrillic player names on an English client), and whether `SetFontHeight` on a family scales all its members (probe F6). This also changes `Paint.ApplyText` from `SetFont(path)` to font objects, one per size and flag set, which research 08 already suggested.
- Our build script can measure coverage automatically from cmap and write the langmask into the catalog, instead of tagging fonts by hand.

## 5. Where fonts should live, and sizes

- **Measured.** The Downloads folder has 296 font files, 37.6 MB in total. The median file is 70.8 KB (corrected in verification; sizes here are decimal kilobytes and megabytes, 37.6 MB = 35.9 MiB). Noto Sans is about 556 KB, Roboto-Regular 515 KB (the full static file; the Roboto Condensed cut is 112 KB), SF-Pro 3.49 MB. Atkinson Hyperlegible Next is 46 KB, Expressway 100 KB. measured
- **Precedent.** VCL already keeps a 256 KB texture budget, enforced by `scripts/textures.test.ts`. `scripts/build.ts` zips the whole AddOn folder, so fonts would ship as they are. verified (local)
- **CurseForge's upload size cap:** files must be under 2 GB. official: <https://support.curseforge.com/support/solutions/articles/9000197241> (corrected in verification). Our sizes are far below it, so it constrains nothing.
- **Memory:** fonts are probably loaded when first used, not at registration. unverified (probe F7, using `GetAddOnMemoryUsage` before and after a picker opens). Download size and update time for every player are the real costs.
- **Recommendation.** ADR-0006 makes VCL a standalone AddOn that other authors depend on, so every byte in it ships to every user of every dependent AddOn.
  - **VCL:** a small core set as typography tokens (`sans`, `mono`, maybe `condensed`), 2 to 4 files and under about 400 KB, with a font budget test like the texture one. Prefer a Cyrillic-capable sans for `sans`, or pair Atkinson (best legibility, no Cyrillic) with a fallback.
  - **A separate optional media AddOn** (named "VaultUI Media", folder `VaultUI_Media`, by the owner on 2026-12-18) holds the curated legible set (about 15 to 25 files, about 1 to 2 MB). The Font Manager manages it. Other authors benefit through LSM without the library growing.
  - **A user drop folder** that no release ever touches (section 4b).
  - Fonts are third-party assets under OFL or Apache 2.0. They need an exception ADR under ADR-0021, each licence file beside the fonts, an `X-License` line like the Palettes one, and the OFL Reserved Font Name rule: do not rename or modify the fonts.
- **Licensing blockers found in Downloads** (verified (local), read from each font's `name` table):
  - `Expressway.ttf` (Typodermic) says "Do not distribute". **It cannot ship as it is.** The owner asked for it, so this needs a decision: buy a licence that allows bundling, or choose an OFL alternative.
  - `CalibriBold.ttf` (Microsoft) is EULA-restricted and `SF-Pro.ttf` (Apple) is licensed only under Apple's terms. Neither can ship.
  - Roboto is Apache 2.0 (v2) or OFL (v3). In Downloads, `Roboto-Regular.ttf` is v2.001 (Apache) and `Roboto-Bold.ttf` is v3.009 (OFL): a mismatched pair. Roboto Condensed is different: its v3.008 files still say Apache 2.0. Atkinson Hyperlegible Next is OFL.
  - **171 files in the folder are outside the pack's 125-font list.** Treat every one of those as unlicensed until checked (research 17 did).

## Revision after review (2026-12-18)

- **Registration timing.** Other AddOns may resolve saved LibSharedMedia keys in their own `ADDON_LOADED` or `PLAYER_LOGIN`, before VaultUI's `ADDON_LOADED`. The spec therefore gives VCL its own small SavedVariables for the font enable and import lists, so VCL registers its fonts at its own load, before any AddOn that depends on it. unverified (that a library's `ADDON_LOADED` fires before a dependent AddOn's files load: probe F8). Verification adds a simpler route: with `## LoadSavedVariablesFirst: 1`, VCL can read its saved lists and register at file load, which needs only that a `## Dependencies:` AddOn's files run first. The wiki says dependencies "must load first" (community: <https://warcraft.wiki.gg/wiki/TOC_format>), and VaultUI already relies on that.
- **Unknown files after an update.** After an AddOn update copied in while the client runs, a `/reload` makes the new files unknown until a restart (probe F2). LibSharedMedia would then report each one through `geterrorhandler()`. The spec checks `C_UIFileAsset.IsKnownFile` before every registration and reports once. verified (local) for LibSharedMedia's behaviour
- **`SetFont` may throw.** It carries `RequiresValidFontAsset`; the spec wraps validation and painting in `pcall`, as VaultUI's Media page already does. verified (Blizzard source)
- **The import folder's `.toc` goes out of date** after each client patch (`## Interface: 16001`). Whether its files stay known while the AddOn is marked out of date is a new probe (F9).

## Revision 2026-12-19

- **The owner asked for an automatic scan.** The question was whether VaultUI could scan `VaultUI_MyMedia` and add new fonts with no typing. It cannot: section 4(b) stands, AddOn Lua cannot list a folder. Two workarounds were weighed and turned down: numbered file names probed with `C_UIFileAsset.IsKnownFile`, and a desktop script that writes a Lua manifest. unverified as a documented rule (as in section 4(b))
- **Import removed.** The owner chose to remove import completely ([ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md)). The drop folder, the typed file name and the saved import list in section 4(b), items 1 to 4, are not pursued. The rest of this note's findings are unchanged.
- **What a player does instead.** Any AddOn that registers a font with LSM makes it show under "From other AddOns" (section 4(b), last bullet). That path needs no file name from the player. verified (local)
- **Probes.** F3 is dropped: it only decided where the drop folder could go. F9 is dropped: it only fed the import folder's text. F2 stays, because AddOn updates copied in while the client runs still add new font files.

## Open questions and probes

- F1: After a failed `FontString:SetFont`, which font does the string keep, and does `SetText` still work?
- F2: Is a `.ttf` added while the client runs known after `/reload`, or only after a full restart? Check both `IsKnownFile` and the `SetFont` return value.
- ~~F3: Are loose files in an `Interface/AddOns/<folder>` with no `.toc` known to the client?~~ Dropped 2026-12-19 ([ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md)).
- F4: When does the engine read `UNIT_NAME_FONT` and `STANDARD_TEXT_FONT`: at file load, at login, or live?
- F5: Does `SetFont` on Blizzard font objects in combat, or before `PLAYER_LOGIN`, cause taint or blocked actions?
- F6: Font families: is the member chosen per client locale or per glyph? What happens to the other members after `SetFont` or `SetFontHeight` on the family?
- F7: Memory cost of a registered font that is never used, compared with one that is drawn.
- F8: Does VCL's `ADDON_LOADED` fire before a dependent AddOn's files load? (Moot if VCL uses `LoadSavedVariablesFirst` and registers at file load.)
- ~~F9: Are files in an import folder whose `.toc` is out of date after a client patch still known to the client?~~ Dropped 2026-12-19 ([ADR-0052](../decisions/ADR-0052-remove-font-import-from-the-font-manager.md)).
- Decisions for the owner: Expressway (licence), and where the core set and the curated set live ([ADR-0046](../decisions/ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md)); the Font Manager's scope ([ADR-0047](../decisions/ADR-0047-a-font-manager-page-with-reload-based-disable-and-typed-import.md)).

## Sources

- verified (local): `addons/VaultComponentsLib/Core/Media.lua`, `Core/Tokens.lua`, `Core/Paint.lua`, `Components/Text.lua`, `contracts/VaultComponentsLib.lua`, `Libs/LibSharedMedia-3.0/LibSharedMedia-3.0.lua` and `NOTICE.md`, `VaultComponentsLib.toc`; `addons/VaultUI/Pages/Media.lua`, `Modules/Style.lua`, `VaultUI.toc`; [research 08](08-wow-rendering-capabilities.md), [research 16](16-textures-gradients-animation.md); ADR-0029, ADR-0040; `scripts/build.ts`, `scripts/textures.test.ts`.
- verified (Blizzard source), pinned 1.60.1.71427: `bun run api` for SetFont, GetFont, SetFontObject, CopyFontObject, SetFontHeight, CreateFontFamily, CreateFontFamilyMemberInfo, GetFontObjectForAlphabet, IsKnownFile and GetLocale; `Blizzard_Fonts_Shared/Shared/GameFonts.xml`, `GameFontStyles.xml`, `FontStyles.xml`; `Blizzard_SharedXML/FontableFrameMixin.lua`; `Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.lua`.
- prior art, read to learn only, nothing copied: `~/Downloads/ForeverForge_Fonts` (`Fonts/ForeverForge_Fonts.toc`, `Fonts/Fonts.lua`, `licenses/`), and the font files' cmap and name tables.
- community: <https://warcraft.wiki.gg/wiki/API_FontInstance_SetFont>; CurseForge damage-font AddOn pages on the relog behaviour: <https://www.curseforge.com/wow/addons/simple-combat-font>, <https://www.curseforge.com/wow/addons/floating-damage-fonts>, <https://www.curseforge.com/wow/addons/dmgfontchanger>.
- official: CurseForge's 2 GB upload limit, <https://support.curseforge.com/support/solutions/articles/9000197241>.
- community (added in verification): <https://warcraft.wiki.gg/wiki/API_TextureBase_SetTexture> (the 9.0.1 `/reload` note), <https://warcraft.wiki.gg/wiki/TOC_format> (`LoadSavedVariablesFirst`, dependencies), <https://warcraft.wiki.gg/wiki/AddOn_loading_process>.

## Verification

Adversarial fact-check, 2026-12-18. Goal: try to refute each tagged claim. Nothing was run in the game. Blizzard claims were re-checked with `bun run api` and grep of `.cache/wow-ui-source` (pin 1.60.1.71427). Local claims were re-read at the cited lines. Font numbers were recomputed with a throwaway Python script that parses each file's `cmap` and `name` tables, run from the session scratchpad. `~/Downloads` was only read; nothing from it is quoted here beyond file names, sizes and coverage facts.

### Confirmed

| Claim | Method | Result |
| --- | --- | --- |
| Section 1, every row (`Media.lua` lines 36-39, 96-109, 113-136, 139-158; `Paint.lua` 636-637; `Tokens.lua` with no `font` table; contract line 586; `Text.lua` 87-90; Media page 138-145 and `isOurs`; Style keys; SavedVariables; Lightning Bug's `SetFont(STANDARD_TEXT_FONT, ...)`; PLAN lines 95 and 149) | Re-read | All as stated. `Input` and `Switch` create font strings with no template; the row names only Text, Button and Tabs, so it stands |
| `SetFont` signatures, return values and restrictions; `Font:SetFont` and `HTML:SetFont` return nothing | `bun run api SetFont` | Confirmed. EditBox `flags` is not optional; FontString `flags` is |
| `CreateFontFamily`, `CreateFontFamilyMemberInfo`, `GetFontObjectForAlphabet`, `SetFontHeight` ("Preserves all flags"), `IsKnownFile` wording, `GetFont`, `CopyFontObject` | `bun run api` | Confirmed. `CreateFont` is not in the docs; `FontableFrameMixin.lua` lines 120, 131 and 133 call it and `CopyFontObject` |
| Five alphabets, 189 each; 58+66+30+20 FontFamily definitions | grep | Confirmed; the other 15 are glue-only (row corrected for clarity) |
| Font globals set per locale in `GameFonts.xml`; no Blizzard Lua or XML elsewhere reads them; `UNIT_NAME_FONT_*` in `GameFontStyles.xml`; `GameFontNormal` inherits the `SystemFont_Shadow_Med1` FontFamily; chat copies with `GetFont` then `SetFont` at `FloatingChatFrame.lua` 1097-1098 | grep | Confirmed |
| LibSharedMedia: revision 189, minor 12000005; no unregister; first registration wins; `IsKnownFile` check and `geterrorhandler()` report; no `Interface` prefix check for fonts; mask bits; unmasked fonts refused on non-western clients; `SetGlobal` overrides `Fetch` even with `noDefault`; `SetDefault` only once | Re-read the embedded copy | Confirmed. Cited line ranges are within one or two lines |
| Wiki: EditBox `SetFont` returns true or nil; `flags` required since 10.0.0, nil allowed on FontStrings | WebFetch | Confirmed |
| Damage font needs a logout to character select | WebFetch of the three CurseForge pages | Confirmed |
| 296 files, 37.6 MB; Noto Sans 556 KB; Roboto-Regular 515 KB; Roboto Condensed 112.6 KB; SF-Pro 3.49 MB; Atkinson Next 46.6 KB; Expressway 99.6 KB; 125 listed in the pack, all present; 171 outside the list | Recomputed | Confirmed |
| Cyrillic, Hangul and CJK coverage of the named fonts | Recomputed from `cmap` (А, Ж, Я, а, я, ё; 가, 한; 一, 中, 文) | Confirmed; none has Hangul or CJK. Roboto Mono, Atkinson Mono and Marcellus added to the lists |
| Expressway's copyright string says "Do not distribute"; Calibri and SF-Pro carry their vendors' restrictive licence text | `name` table IDs 0, 13 and 14 | Confirmed |
| 256 KB texture budget in `scripts/textures.test.ts`; `scripts/build.ts` zips the AddOn folder; ADR-0006 standalone; VaultUI `## Dependencies: VaultComponentsLib` | Re-read | Confirmed |

### Corrected

- **SavedVariables timing (section 4a step 2).** "Only readable from `ADDON_LOADED`" was too strong. `## LoadSavedVariablesFirst: 1` loads them before the AddOn's files. It exists since 11.1.5 (wiki TOC page), appears in three Blizzard `.toc` files at the pin, is measured honoured on Forever (research 10), and Lightning Bug's `.toc` already uses it. VCL can therefore read `VaultComponentsLibDB` and register fonts at file load, earlier than its own `ADDON_LOADED`. That makes probe F8 unnecessary for this purpose.
- **Restart vs `/reload` (summary, section 2).** "Probably needs a full client restart" leaned against the only external evidence: the wiki's SetTexture page, re-read now, says `/reload` has been enough since 9.0.1. The behaviour on Forever is still unknown (F2). The summary now says "may need".
- **"Last AddOn to set `DAMAGE_TEXT_FONT` wins"** is not on any cited page. Retagged as an unverified inference. Only the dmgfontchanger page says `/reload` is not enough; the other two only say to log out.
- **"Taints no Blizzard Lua path"** retagged as an inference: the source shows no Lua reader, but it cannot show what the engine does (F5).
- **ForeverForge prior art.** It registers with its own suite's media list first, and with LSM only when that is absent. Its optional dependencies name the `SharedMedia` AddOn, not LibSharedMedia-3.0. Its `.toc` is in `Fonts/`.
- **Median size** 70.8 KB, not 70.7 KB (70,826 bytes). Units stated as decimal.
- **Roboto licences.** The Downloads Roboto Regular (v2.001, Apache) and Bold (v3.009, OFL) are from different major versions. Roboto Condensed v3.008 says Apache 2.0, so "OFL (v3)" applies to Roboto only.
- **CurseForge size cap** found: under 2 GB (official). It constrains nothing.
- **Probes F8 and F9** were named in the revision section but missing from the probe list; added.

### Still unverified

- Every in-game behaviour: probes F1 to F9 (F3 and F9 dropped on 2026-12-19), including whether `/reload` picks up new files on Forever, whether font objects can be changed in combat without taint, how font families pick a member, and the memory cost of registered fonts.
- That LoadSavedVariablesFirst works for a library loaded as a dependency, and that a `## Dependencies:` AddOn's files and SavedVariables are fully loaded before the dependent's files run (the wiki says "must load first" but does not spell out the order of `ADDON_LOADED`).
- That AddOn Lua has no file-system access is consistent with every API at the pin but not stated as a rule anywhere official.
