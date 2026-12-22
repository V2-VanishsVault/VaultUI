# VaultUI Media

Extra fonts, textures and icons for VaultUI, and for any AddOn that picks fonts and textures from LibSharedMedia. It is optional: VaultUI and Vault Components Lib work without it, with a smaller set.

Status: early development (0.x).

## What it adds

- **Fonts:** 15 font files from 10 families, among them Overpass, Public Sans and Fira Code, for clean text, condensed numbers, code, futuristic and fantasy headings. They are open-licensed fonts, shipped unchanged, each with its own licence beside it (`Fonts/<Family>/`).
- **Textures:** bar textures, overlays, backgrounds, effect sprites, masks and flipbook sheets, all drawn by our own code.
- **Icons:** two sets of 20 icons for the game's windows (character, bags, spellbook, talents, quest log, map, and more), drawn by our own code: Vault Mono, plain white so it can take any color, and Vault Color, with a light and shade for a 3D look. Nothing in the game uses them yet; VaultUI's Icons developer page shows them all.

Everything shows up by name in other AddOns' font and texture menus as soon as you log in. VaultUI's Font Manager page can hide fonts you don't want.

## What you need

- Vault Components Lib (required). VaultUI ships it.

## What it does not do

- It runs no code of its own beyond handing its list of files to Vault Components Lib. It adds no settings, no slash commands and no window.
- New font, texture or icon files are only seen after you restart the game, not after `/reload`.
- Korean and Chinese clients keep the game's fonts: none of these fonts has their characters.

## Licences

The code is MIT. Each font keeps its own licence (the SIL Open Font License), in its folder under `Fonts/`. The textures and icons are our own work, under MIT.
