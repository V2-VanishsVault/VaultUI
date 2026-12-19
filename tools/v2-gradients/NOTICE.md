# Notice: V2 gradient packs

The owner's six commercial **V2 gradient packs** are not in this repository (ADR-0037). The full packs stay in the owner's private catalog. This folder holds only the sampler that VaultComponentsLib ships (ADR-0033):

- `sampler.json`: the CSS values of the 668 picked gradients, and each pack's gradient count. Generated from the catalog by `bun run gradients:build`.
- `LICENSE.<pack>.md`: each pack's Standard Commercial License, copied unchanged from the catalog, one per pack: V2 Color Gradients, V2 '80s Synthwave Gradients, V2 Cyberpunk Gradients, V2 Pastel Gradients, V2 Pop Gradients and V2 Rare Earth Gradients.

The gradient values in `sampler.json` are licensed under their pack's license, not the repository's MIT license. They are the same gradients the AddOn ships in `addons/VaultComponentsLib/Palettes/V2/Gradients/`.

In short (each LICENSE file is the license, and it governs where this summary falls short):

- You may use the gradients in personal and commercial End Products.
- You may not resell or redistribute a pack, or anything derived from it, as it is or with its source files.
- End users of an End Product must not be able to extract the pack from it.

`README.md`, this `NOTICE.md` and `picks.json` (a list of gradient names, our selection) are part of the repository and are MIT. So is the code that reads the catalog and these files (`scripts/gradients.ts`, `scripts/gradient-picks.ts`, `scripts/color.ts`).
