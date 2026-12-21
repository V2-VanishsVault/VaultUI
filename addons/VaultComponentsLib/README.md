# Vault Components Lib

Styled UI components for World of Warcraft: Forever, modelled on [shadcn/ui](https://ui.shadcn.com), with colors from the V2 Color Palette and styles built from tokens and recipes. VaultUI uses it for everything it draws. Any AddOn may use it too; its widgets then take VaultUI's look when VaultUI is installed.

Status: early development (0.x). The API may change in any release until 1.0.

## Use it from your AddOn

Add one line to your `.toc`:

```text
## Dependencies: VaultComponentsLib
```

Or, to work without it, `## OptionalDeps: VaultComponentsLib` plus your own fallback. Then:

```lua
local VCL = LibStub("VaultComponentsLib-1.0", true)
if VCL and VCL.AtLeast("0.1.0") then
    local button = VCL.Button(UIParent, {
        label = "Open bags",
        variant = "outline-neutral",
        onClick = function(button, details)
            ToggleAllBags()
        end,
    })
    button:SetPoint("CENTER")
end
```

Behaviour props take a function or a named command (`{ command = "myaddon.doThing", args = { ... } }`), never a string of code. The full API is in [contracts/VaultComponentsLib.lua](contracts/VaultComponentsLib.lua), with one file per component in [contracts/Components/](contracts/Components/) and one file each for fonts, bar effects and glows ([Fonts.lua](contracts/Fonts.lua), [BarEffects.lua](contracts/BarEffects.lua), [Glow.lua](contracts/Glow.lua)). This is contract 0.8.

The API is grouped into **surfaces** (ADR-0034): Commands, Components, Tokens and Paint, from before 0.8, and two new in contract 0.8. **Media** is `VCL.Fonts`, `VCL.Textures.AddPack`, font family keys, texture keys and their LibSharedMedia names, which other AddOns save. **Effects** is `VCL.BarEffects`, `VCL.Glow` and their effect and preset ids. Until 1.0 every surface shares the one contract number. Contract 0.8 only adds (Select, the shared popup functions and `VCL.Fonts.Status` joined it before its release); its one fix is that `VCL.Media.Register` no longer keeps a path LibSharedMedia refused.

## Components

| Component | What it is |
| --- | --- |
| `VCL.Button` | A button with a label. Variants: the filled tones `default` (primary), `secondary`, `tertiary`, `success`, `info`, `warning` and `destructive`; the tinted outlines `outline` (primary), `outline-primary`, `outline-secondary` and `outline-tertiary`; `outline-neutral` (and its older name `neutral`); `ghost` and `link`. Sizes `xs`, `sm`, `md`, `lg` and `xl` (22 to 44 units tall) |
| `VCL.IconButton` | A square button showing one icon, with its label as a tooltip; the same variants and sizes as Button |
| `VCL.Surface` | A box with a fill, a rounded frame and corners: `card`, `muted` (no frame), `popover`, `inset` or `window` |
| `VCL.Text` | A font string with a size, tone and alignment; it shows secret text without reading it. Since 0.8, `variant = "heading"` makes a large heading in the `display` font, colored letter by letter from the primary to the secondary to the tertiary color, and `gradient` colors any text along your own colors ([ADR-0064](../../docs/decisions/ADR-0064-headings-header-gradient-and-mode-switch.md)). Since 0.8, `divider = true` draws a thin gradient line under the text, `dividerWidth` long, and its measured height includes it ([ADR-0066](../../docs/decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)) |
| `VCL.Separator` | A thin horizontal or vertical line. `variant = "glow"` (since 0.8) draws it in the primary color with a soft glow on both sides ([ADR-0063](../../docs/decisions/ADR-0063-the-vaultui-window-as-a-card.md)). `variant = "gradient"` (since 0.8) draws a 2-unit line through your `stops`, by default black, primary, secondary, tertiary and black; pass `on`, the surface under it, so that in light mode its ends fade into that surface ([ADR-0066](../../docs/decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)) |
| `VCL.Switch` | An on and off switch with an optional label. Since 0.8 it can carry icons (`onIcon`, `offIcon`), take the secondary color (`tone = "secondary"`) and come in a larger size `lg` ([ADR-0064](../../docs/decisions/ADR-0064-headings-header-gradient-and-mode-switch.md)) |
| `VCL.Slider` | A horizontal slider with a minimum, maximum and step |
| `VCL.Input` | A one-line text field, with a placeholder and an invalid look |
| `VCL.Tabs` | A list of tabs, horizontal or vertical, in the `segmented` or `nav` look. It draws the list only; showing the matching content is up to you. Each tab is a `TabsTrigger`. Since 0.8 a vertical list's item can be a sub-item (`indent = 1`), drawn smaller and a little in, and one item can carry a quieter **mark** beside the selection (`SetMarked`, `GetMarked`), for example the section in view ([ADR-0065](../../docs/decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md)). Since 0.8, `selectedGradient` fills the selected tab with a gradient instead of the wash and bar; the label is white or near-black, whichever reads 4.5:1, or set it with `selectedForeground`. `VCL.ReadableGradient(stops, { mode = "dark" })` gives the same choice for your own gradients ([ADR-0066](../../docs/decisions/ADR-0066-title-band-per-hue-selected-item-gradient-and-heading-dividers.md)) |
| `VCL.ScrollArea` | A scrolling frame with its own thin scroll bar and the mouse wheel. Since 0.8, `scrollbar = "hover"` keeps the bar hidden until the pointer is over the area or the wheel scrolls it, then fades it out after the pointer leaves ([ADR-0068](../../docs/decisions/ADR-0068-a-scroll-bar-that-shows-on-hover.md)) |
| `VCL.Select` | A dropdown (since 0.8): a trigger showing the chosen option and a chevron, and a list of options with optional groups. Each option can be drawn in its own font; one that cannot load shows "(not loaded)". Each row is a `SelectItem` |

Every component (since 0.7) takes `forceStates`, which shows states such as `hover` as always on, for previews.

Switch's `checked` and the `value` of Slider, Input, Tabs and Select belong to the widget. When the player changes one, the widget stores it and then calls you back (`onCheckedChange`, `onValueChange`, or `onSubmit` for Enter in an Input). Setting a value yourself, with `SetProps` or a setter such as `SetValue`, never calls back. These are not React-style controlled props: to refuse a change, set the old value back in the callback.

### The default look

Since contract 0.8 the built-in **Base** style looks like the components on the vanishs-vault website, at the library's own sizes ([ADR-0057](../../docs/decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md); every value is in [web-look.md](../../docs/plan/web-look.md)):

- **Frames:** buttons, fields, cards, the Select list and the switch have a rounded frame 1.5 UI units wide (the web's 2 px), rounded to whole screen pixels so it is crisp on every side at any UI scale.
- **Filled buttons** have a radial-gradient face in their tone (the warning face uses the warning family's step 40 in both modes, as the website does), a frame one shade brighter, and a soft shadow in their own color. On hover a brighter face fades in over about a third of a second. While pressed the button darkens slightly and shrinks to 98%, and a light ripple spreads from the pointer, cut to the button's rounded shape.
- **Outline and ghost buttons** tint with the primary color. **Fields** (Input, the Select trigger, `outline-neutral`) have a field fill, a frame in the `input` color and, when focused or open, a frame in the ring color with a soft ring around it.
- **The Switch** is a recessed well in the primary color with a thumb that slides. The thumb is spun aluminium, not the website's white dome ([ADR-0062](../../docs/decisions/ADR-0062-window-and-style-feedback-round.md)): fine machined rings, a sheen along the light's diagonal and a narrow bevel (a lit rim at the top left, a shaded one at the bottom right), all in steps of V2's neutral gray. **Tabs** select with a muted primary fill, the primary at 18% (segmented), or a bar on the leading edge and bold text (nav).
- An invalid **Input** has a destructive frame and a soft destructive ring, focused or not.
- A `border` host prop (or a `parts` border) sets the width and color of a framed component's frame, and a `shadow` preset name (`shadow = "floating"`) replaces a button's own tone shadow.
- Under reduced motion the hover face switches at once and there is no shrink, ripple or slide.

The web's see-through tints become opaque theme roles mixed over the background, such as `$primary-tint`, `$field` and `$primary-face`, so they follow any family in any slot. A word of warning for web developers: the web's "accent" color is our `$primary`. Our `$accent` is the purple highlight that Select rows hover in.

A Select's list opens in one shared popup frame: opening one closes any other, and a press outside it, Escape (out of combat), or hiding its trigger closes it. `VCL.IsPopupOpen()` and `VCL.ClosePopups()` (since 0.8) let a window's own Escape handler close the list first. It is the library's own list, not Blizzard's Menu system, so it never touches Blizzard's frames.

```lua
local select = VCL.Select(parent, {
    width = 240,
    value = MyAddOnDB.font,
    options = {
        { value = "game", label = "Game font", font = "game" },
        { value = "atkinson-next", label = "Atkinson Hyperlegible Next", font = "atkinson-next", group = "Clean" },
    },
    onValueChange = function(select, details)
        MyAddOnDB.font = details.value
    end,
})
```

```lua
local switch = VCL.Switch(parent, {
    label = "Show the bag bar",
    checked = true,
    onCheckedChange = function(switch, details)
        MyAddOnDB.showBags = details.checked
    end,
})
```

A light and dark mode switch, as VaultUI's title bar has (since 0.8): the thumb shows a sun in light mode and a moon in dark mode, and the well shows the other icon.

```lua
local mode = VCL.Switch(parent, {
    size = "lg",
    tone = "secondary",
    onIcon = "moon",
    offIcon = "sun",
    checked = VCL.GetMode() == "dark",
    onCheckedChange = function(switch, details)
        VCL.SetMode(details.checked and "dark" or "light")
    end,
})
```

A heading in the owner's gradient, on a card (since 0.8). Pass `on` the color the text sits on, so that in light mode each color is darkened until it reads:

```lua
local title = VCL.Text(card, { text = "Bags", variant = "heading", on = "$card" })
print(title:GetPlainText()) -- "Bags"; GetText returns the colored string
```

For a font string that is not a Text, `VCL.GradientText(text, stops, { on = "$background" })` returns the same colored string. Build it again after a mode or color change.

The same heading with a divider under it, as wide as its column (since 0.8). Pass a new stops table when you change stops: the gradients are cached by table:

```lua
local title = VCL.Text(card, { text = "Bags", variant = "heading", on = "$card", divider = true, dividerWidth = 300 })
local line = VCL.Separator(card, { variant = "gradient", length = 300, on = "$card" })
```

### Icons

Eleven icons are drawn as lines, with no texture files, so they stay sharp at any size and follow the theme's colors like text: `x`, `check`, `minus`, `plus`, `chevron-up`, `chevron-down`, `chevron-left`, `chevron-right` and (since 0.8) `command`, the macOS ⌘ key, so text can show "⌘ + C" whatever the font, and `sun` and `moon` for a mode switch. `VCL.IconNames()` lists them. Use one through IconButton:

```lua
VCL.IconButton(parent, { icon = "x", label = "Close", variant = "ghost", size = "sm", onClick = function() frame:Hide() end })
```

Icon sizes are the `iconSize` tokens: `xs` 12, `sm` 14, `md` 16, `lg` 20 and `xl` 24 UI units.

## Colors and themes

Colors come from the **V2 Color Palette**: 30 color families (crimson to neutral), each with 19 steps from `05` (darkest) to `95` (lightest), plus `white` and `black`. A color reference names a family and a step:

```lua
"azure-50"      -- a palette color
"azure-50/80"   -- the same color at 80% opacity
"$primary"      -- a semantic token of the active style
"#ff8800"       -- hex
```

Steps are always two digits: `"neutral-05"`, never `"neutral-5"`. A reference that does not exist resolves to nothing.

A style can take its colors from a theme: V2's dark and light themes with any family in any slot. The library then fixes any text that would be hard to read (see [ADR-0023](../../docs/decisions/ADR-0023-colors-from-the-v2-palette-with-themes-from-any-family.md)):

```lua
VCL.RegisterStyle("MyAddOn", {
    inherits = "Base",
    theme = { primary = "forest", highlight = "forest", surface = "slate" },
})
```

The slots are `surface`, `primary`, `highlight`, `secondary`, `tertiary`, `destructive`, `success`, `warning` and `info`. The library rebuilds the theme whenever a color family changes, so its text stays readable.

`VCL.Theme(options)` returns the same theme as a table, for reading: `theme.dark.primary` is `"forest-65"`, and `theme.adjustments` lists every color the contrast rules changed. That table is a snapshot of the palette at the time you call it.

Each fill also gets opaque hover and pressed colors, `"$primary-hover"` and `"$primary-pressed"`, one and two steps further from its text color. Recipes use them instead of a see-through fill such as `"$primary/90"`, which would blend with whatever is behind the button. If a style sets a fill token by hand, it should set the two state tokens too.

Since contract 0.8 a theme also holds the default look's own roles, built from the same slots: for each tone (`primary`, `secondary`, `tertiary`, `success`, `info`, `warning`, `destructive`) its button frame and face colors (`$primary-edge`, `$primary-face`, `$primary-face-glow` and so on, and `$primary-face-foreground` for the label), the face's gradient color (`$primary-face-tone`: the role itself, except warning's step 40), the tints (`$primary-tint`, `-hover`, `-pressed`, `-border`, `-foreground`, also for secondary and tertiary), the segmented tabs' fill (`$primary-muted`, `-hover`, `-pressed`), the field colors (`$field`, `$field-hover`, `$field-pressed`, `$field-disabled`, `$field-ring`), `$ghost-hover`, `$outline-border`, `$popover-ring`, `$hover-wash`, `$press-wash`, the switch's well and thumb colors (and, since ADR-0064, the icon switch's: the secondary well, its icons and the dome thumb), and `$ripple`. These roles are colors (`{ r, g, b, 1 }` tables) rather than palette names, so code that reads `theme.dark` must not assume every value is a string. `VCL.Color.MixSRGB` and `VCL.Color.MixOKLCH` are the two mixes that build them.

Any other color can become a family too. `VCL.RegisterColorFamily("myaddonbrand", "#ff8800")` builds 19 steps at that color's hue, with V2's lightness for each step, so `"myaddonbrand-65"` works like `"amber-65"` and the family can fill any theme slot. The hex color sets the hue, and its saturation peaks at the middle step. The palette sets the lightness, so a very light or very dark hex color looks darker or lighter on buttons than the hex itself. Start the name with your AddOn's name: every AddOn shares one list of families. `VCL.Palette` lists the families and looks up colors.

## Spacing, sizes and motion

Spacing, corner radius, font sizes, line spacing, opacity, durations and shadows also come from V2: its primitives and type scale, generated into `Palettes/V2/Primitives.lua`. WoW has no `rem`, so one rem is 12 UI units (the size of WoW's standard body text). Recipes name them like Tailwind classes:

| Token | Names (UI units) |
| --- | --- |
| `space` | `"0"` 0, `"1"` 3, `"2"` 6, `"3"` 9, `"4"` 12, `"6"` 18, `"8"` 24, `"12"` 36, `"16"` 48 |
| `radius` | `none` 0, `sm` 4, `md` 6, `lg` 8, `xl` 12, `full` |
| `fontSize` | `xs` 8, `sm` 10, `base` 12, `lg` 14, `xl` 17, `2xl` 21, `3xl` 25, `4xl` 30 |
| `opacity` | `disabled` 0.5, `muted` 0.72, `overlay` 0.88 |
| `duration` | seconds: `instant` 0, `fast` 0.12, `standard` 0.2, `emphasis` 0.32 |
| `shadow` | `surface`, `floating` (drawn outside the frame with the soft-shadow texture) |
| `borderWidth` | `none` 0, `hairline` and `thin` 1 screen pixel, `DEFAULT` 1.5 units, `thick` 2.25 units (since 0.8; units are rounded to whole screen pixels, at least one) |

Each `fontSize` name has a `lineHeight` partner: the extra space between wrapped lines, from V2's line height for that step. A part can name its own `lineHeight` (a token or a number); a numeric `fontSize` without one gets no extra space. Text with no `fontSize` is `base`, WoW's body size. Button labels use `base` (size `sm`: `sm`, size `lg`: `lg`), one step above shadcn/ui's, because V2's `sm` is only 10 units here. Control heights (`size`) and border widths are the library's own; V2 has none.

```lua
root = { paddingX = "4", radius = "md" }, label = { fontSize = "base" }
```

## Fonts

Since contract 0.8 the library ships four font families and lets other AddOns add more ([ADR-0045](../../docs/decisions/ADR-0045-ship-open-licensed-fonts-unmodified-as-an-exception.md), [ADR-0046](../../docs/decisions/ADR-0046-a-core-font-set-in-the-library-and-a-curated-set-in-a-media-addon.md), [ADR-0047](../../docs/decisions/ADR-0047-a-font-manager-page-with-reload-based-disable-and-typed-import.md), [ADR-0052](../../docs/decisions/ADR-0052-remove-font-import-from-the-font-manager.md), [ADR-0067](../../docs/decisions/ADR-0067-overpass-public-sans-fira-code-and-fredoka.md)). The files are open-licensed fonts, unchanged, from each family's own repository, with the licence beside them in `Media/Fonts/<Family>/` (see [THIRD-PARTY](../../docs/THIRD-PARTY.md)).

| Family key | Family | Weights | LibSharedMedia name | Group |
| --- | --- | --- | --- | --- |
| `atkinson-next` | Atkinson Hyperlegible Next | Regular, Bold | Vault Atkinson Next, Vault Atkinson Next Bold | clean |
| `atkinson-mono` | Atkinson Hyperlegible Mono | Regular | Vault Atkinson Mono | mono |
| `plex-condensed` | IBM Plex Sans Condensed | Bold | Vault Plex Condensed Bold | condensed |
| `fredoka` | Fredoka | Medium (in the regular slot), SemiBold (in the bold slot) | Vault Fredoka, Vault Fredoka SemiBold | clean, headings only |

Fredoka has Latin letters only, so it is not registered on Russian, Korean or Chinese clients.

The optional **VaultUI Media** AddOn adds 15 more files (Source Sans 3, Lexend, Overpass, Public Sans, Fira Code, Exo 2, Oxanium, Cinzel, and the other weights of Plex Condensed and Atkinson Mono) through `VCL.Fonts.AddCatalog`. A family split across the two AddOns is one family; without the media AddOn its missing weight uses the weight that is there.

**Font tokens.** A style's `font` tokens name a family key, `"game"` (the game's own font, `STANDARD_TEXT_FONT`) or a font file path. Every library default is `"game"`, so the library's look does not change; VaultUI sets its own.

| Token | Used for |
| --- | --- |
| `sans`, `sansBold` | body text and bold body text |
| `mono` | monospace |
| `condensed` | numbers on bars |
| `display` | headings |

A text part's `font` takes a token name or a path. With `fontNormalize` on (the default), text sizes are multiplied by the family's `scale`, so swapping fonts keeps text about the same apparent size. If the game cannot load a font, the text falls back to the game font; the font is tried again after 1, 2, 4 and 8 seconds, and only a path that still fails is reported, once per session ([ADR-0061](../../docs/decisions/ADR-0061-a-font-that-fails-to-load-is-tried-again-before-it-is-reported.md)). Because the first use of a font file after a fresh client start can draw no text, the library loads every registered font file on a hidden font string at login, and repaints the first labels that use each file half a second later ([ADR-0062](../../docs/decisions/ADR-0062-window-and-style-feedback-round.md)). Since [ADR-0064](../../docs/decisions/ADR-0064-headings-header-gradient-and-mode-switch.md) that is per file, size and outline, and a label that is hidden at that moment is repainted once it shows.

**`VCL.Fonts`** (contract: [Fonts.lua](contracts/Fonts.lua)):

| Function | Does |
| --- | --- |
| `Families(group?)` | Every family, core and packs, with `source`, `enabled`, `registered` and `usable` |
| `Path(family, bold?)` | The file path, the family's `scale` and true; the game font, 1 and false when the family is off, unknown or unusable on this client |
| `Enable(family)`, `Disable(family)` | Enable registers at once. Disable returns `"reload"`: LibSharedMedia cannot unregister, so the font leaves other AddOns' menus at the next load |
| `AddCatalog(pack)` | Adds a font pack (`name`, `version`, `contract`, `folder`, `files`, `families`). A pack built for a newer contract major is refused |
| `Validate(path)` | Whether the game knows a file and can load it as a font. Registers nothing |
| `Status(family)` | Why a family is or is not loaded (since 0.8): `"ok"`, `"disabled"`, `"unusable"`, `"unknown"` (the game finds new files only when it starts), `"refused"` or `"missing"` |

```lua
local path, scale, ok = VCL.Fonts.Path("atkinson-next", true)
myFontString:SetFont(path, 14 * scale, "")
```

Fonts register with LibSharedMedia when the library's files load, before any AddOn that depends on it, so other AddOns' font menus list them at login. Every file is checked with `C_UIFileAsset.IsKnownFile` first: a file the game does not know yet (new files need a restart) is skipped, with one chat line per session. Each font registers with a language mask (Western, plus Russian when the file has Cyrillic letters), so LibSharedMedia refuses it on a client whose letters it lacks. Korean and Chinese clients keep the game's fonts: none of these families has their characters.

**Saved settings.** The library now has SavedVariables of its own, `VaultComponentsLibDB`, account-wide, holding only the list of families that are turned off. Other AddOns use `VCL.Fonts`, never the table.

## Textures, layers and animation

The library ships its own small textures (`Media/Textures/`, drawn by `scripts/textures.ts`): white, gloss, bevel-highlight, bevel-shade, inner-shadow, soft-radial, radial-cone, soft-shadow, noise, stripes, rounded rectangles for each corner radius, pill caps, and (since 0.8) small sprites the bar effects and glows use, such as glow-core, ring-soft, sheen-band and flow-noise. Since 0.8 there are also the default look's textures: the button face ramps (`face-a`, `face-b`, `face-c` and their `face-hover-` partners), the switch thumb (`thumb-brushed`, `thumb-sheen`, `thumb-bevel-light`, `thumb-bevel-shade`) and well (`well-shade`), the outline rings `focus-ring` and `field-ring`, and `round-10`. The library's textures must stay under 320 KiB (327,680 bytes; today 47 files, 320,910 bytes), so larger art goes into an optional media AddOn ([ADR-0048](../../docs/decisions/ADR-0048-texture-budgets-a-media-addon-and-a-bar-kind.md), raised by [ADR-0057](../../docs/decisions/ADR-0057-vaultcomponentslibs-default-look-follows-the-vanishs-vault-web-components.md)). An outline texture's manifest entry, and its `VCL.TextureList` entry, has `stroke`: its stroke width in texels. Each is a white shape whose strength is in its alpha. The game tints it with a vertex color and stacks it with a blend mode, so one set serves every color and theme: there is no need to bake a 3D look into a colored texture. They are also registered with LibSharedMedia as "Vault Gloss", "Vault Noise" and so on.

A recipe part draws them as `layers` above its fill:

```lua
root = {
    bg = "$primary",
    mask = true,                       -- clip fill and layers to the part's radius
    shadow = "surface",                -- a drop shadow from the shadow tokens
    layers = {
        { texture = "gloss", blend = "ADD", alpha = 0.25 },
        { texture = "bevel-shade" },   -- shade textures darken: BLEND tinted black, or MOD
        { texture = "noise", tile = true, alpha = 0.05 },
    },
}
```

**Texture packs** (since 0.8). Another AddOn can add textures with `VCL.Textures.AddPack({ name, version, contract = "0.8", folder, manifest })`. They join `VCL.TextureList()` with `pack` set to the pack's name, and register with LibSharedMedia under their `lsmName` once the game knows the file. A pack texture whose file the game does not know resolves to `white` and is reported once. Kind `"bar"` is an opaque bar strip, registered as a LibSharedMedia `statusbar`. VaultUI Media adds 65 textures this way (18 of them bar strips), under its own 2.5 MB budget.

WoW has no overlay blend (ADD only lightens, MOD only darkens), no shaders and no run-time blur. That is all a texture can do, and it is a lot: any shape, any tint, layered, masked, blended and animated. A 3D look is a highlight texture over a shade texture, tinted at run time, so you never regenerate a texture to change its color.

## Gradients

A part's `gradient` (or a layer's) takes a gradient reference:

```lua
gradient = "synthwave/black-hole"        -- one of the 668 gradients sampled from the six V2 gradient packs
gradient = "$primary"                    -- a gradient token: derived from the accent family by default
gradient = "class/MAGE"                  -- derived from a class color ("class/player" works too)
gradient = { id = "pop/carnival", angle = 45 }
gradient = { kind = "linear", angle = 90, stops = { "azure-40", { "violet-60", 0.7 }, "black" } }
gradient = { orientation = "VERTICAL", from = "azure-40", to = "violet-60" }   -- the older form
```

The library ships a sampler of each pack, not the full packs: at most 6 gradients from each group (a section of the pack, such as "Crimson" or "Fire"), chosen by the owner's DisplayVault picker for looks and variety (`tools/v2-gradients/picks.json`). `VCL.Gradient.Packs()` lists the packs, `VCL.Gradient.Groups("pop")` a pack's groups, `VCL.Gradient.List("pop")` its ids and `VCL.Gradient.List("pop", "Fire")` one group's ids. `SetGradient` blends two colors across one texture, so the library picks a technique per gradient: one texture for a two-color gradient along an axis, one texture per segment for more stops, segments turned with `SetVertexOffset` and clipped by a mask for other angles, ring sectors for radial gradients, wedges for conic ones, and tinted radial-cone textures for mesh gradients. Radial gradients are polygons of 8 to 24 sides; mesh blobs fade in a straight line, as CSS does. The packs blend in OKLab; the build adds stops so the game's sRGB blending stays within about 3/255 of a browser, and within 8/255 next to colors that clip to the sRGB gamut. The gradient packs are the owner's commercial products: see `Palettes/V2/Gradients/NOTICE.md`.

## Painting any texture or text

`VCL.Paint(region, spec)` paints any Texture or FontString, Blizzard's included (VaultUI's skins use it), and repaints it whenever the style, mode, accent or class colors change. `VCL.Unpaint(region)` puts back what it changed.

```lua
VCL.Paint(PlayerFrameTexture, "$primary")
VCL.Paint(someTexture, { color = "$primary", alpha = 0.8 })
VCL.Paint(someTexture, { gradient = "cyberpunk/royal-grid", angle = 30 })
VCL.Paint(nameText, "class:player")
VCL.Paint(someTexture, { texture = "gloss", blend = "ADD" })
```

It writes nothing onto the region, skips forbidden regions and never reads secret values.

## Class colors

`"class:MAGE"`, `"class:player"` and `"$class.MAGE"` work anywhere a color does. They come from the client (and from a class color AddOn that sets `CUSTOM_CLASS_COLORS`), so they follow the player's settings. `VCL.ClassColor("MAGE")` returns r, g, b, a; `VCL.ClassFiles()` lists the client's classes.

`VCL.Animate` plays fades, scales, slides, rotations, color changes, flipbooks and paths on AnimationGroups, with durations from the motion tokens (`fast`, `standard`, `emphasis`). `VCL.Animate.SetReducedMotion(true)` makes every animation jump to its end. It never animates a protected frame in combat.

```lua
VCL.Animate.Fade(frame, 0, 1, { duration = "fast" })
```

Since contract 0.8, Animate also has:

- **`kind = "scroll"`**: moves a texture's coordinates by `u` and `v` each cycle, for flowing fills. The texture must use wrap mode `"REPEAT"`. If the client refuses this animation type, or makes one without `SetOffset` (Forever 1.60.1 build 71542 does), `Play` returns nil without an error, and so does every scroll after it. Probe A1 on VaultUI's Testing page shows the client's answer. The library's own glows still move on such a client: inside the library, one shared ticker moves their texture coordinates while they show ([ADR-0065](../../docs/decisions/ADR-0065-section-links-corner-lock-selection-and-glow-fixes.md)). That ticker is not public.
- **`VCL.Animate.Group(region, specs, opts)`**: several animations in one AnimationGroup, for example a slide and a fade together.
- **`ambient`** and **`rest`**: a background loop. Under reduced motion it stops and leaves the region still at its `rest` alpha.
- **`startDelay`**: seconds to wait once before the first cycle, on a timer that `Stop` cancels.
- **`speed`**: a plain number that divides every duration and delay.
- **`hold`**: seconds (or `true`, an hour) the last animation keeps its end state, until `Stop`. Buttons use it to stay small while the mouse is held down.

## Bar effects

`VCL.BarEffects` (since contract 0.8, contract: [BarEffects.lua](contracts/BarEffects.lua), [ADR-0049](../../docs/decisions/ADR-0049-bar-effects-from-engine-animations-anchors-and-curves.md)) adds animated effects to any StatusBar you own: 14 effects (`wake`, `current`, `undertow`, `updraft`, `edge-lamp`, `wavefront`, `sheen`, `ping`, `redline`, `throb`, `brim`, `spectrum`, `barber`, `breathe`) and 7 presets that set a bar texture, a tint and effects (`molten`, `frost`, `arcane`, `verdant`, `void`, `holy`, `class`).

```lua
local bar = CreateFrame("StatusBar", nil, UIParent)
VCL.BarEffects.Attach(bar, "wake", { source = { unit = "player" } })   -- the library feeds the bar
VCL.BarEffects.ApplyPreset(bar, "frost")
```

- Everything is built from the game's own AnimationGroups, anchors and curves: no `OnUpdate`.
- Health and power are **secret values**: an AddOn may show them but not read them (ADR-0016). The effects never read, compare or measure a bar's value. They pass it on to the game's setters, and effects that depend on the level use the game's curves (`UnitHealthPercent` with a curve). So no effect can react to how big or fast a change is.
- A `{ unit = ... }` source makes the library listen to that unit's health or power events and feed the bars itself. Without a source, call `VCL.BarEffects.SetValue(bar, value, min, max)` with your own values (secret or not). `{ level = 0.5 }` with `SetLevel` is for previews.
- `redline` and `throb` show below a `low` threshold (default 0.35), `brim` above a `high` one (default 0.95); `opts.thresholds` changes them.
- Caps: 3 effects per bar and 200 running AnimationGroups in all. `Attach` returns nil and `"cap"`, `"needs-media"` or `"unknown"` when it cannot attach. Loops stop while the bar is hidden.
- Under reduced motion, background loops stop and stay still; `wake`, `spectrum` and `redline`, which carry information, stay.
- The presets' bar textures come from VaultUI Media. Without it a preset uses the plain `white` texture with the same effects.

## Glows

`VCL.Glow` (since contract 0.8, contract: [Glow.lua](contracts/Glow.lua), [ADR-0050](../../docs/decisions/ADR-0050-a-glow-effects-api-now-soft-interact-features-later.md)) draws glows around a frame or region, such as an action button, or on a point in the world scene: 13 effects with the library's own textures (`border-glow`, `marching-ants`, `corner-lock`, `shine-sweep`, `pulse-ring`, `double-thump`, `flash`, `star-scatter`, `satellites`, `cinders`, `light-pillar`, `ground-rings`, `firefly`) and 4 more with VaultUI Media (`rune-circle`, `whirl`, `bloom`, `candle`).

```lua
local glow = VCL.Glow.Start(button, "border-glow", { owner = "MyAddOn", color = "$primary" })
VCL.Glow.SetGate(button, glow.key, someBooleanThatMayBeSecret)
VCL.Glow.Stop(button)
```

- The glow frame is the library's own, parented to the host, so it hides, scales and fades with it. Nothing is written onto the host.
- A **gate** shows or hides a glow by a boolean that may be secret, without reading it (`VCL.Secrets.GateAlpha`). A plain false also stops the animations.
- Caps: 40 glows per owner and 120 in all; `Start` returns nil and `"cap"`, `"needs-media"` or `"unknown"`.
- Under reduced motion every glow shows as a still border glow.
- `opts.replay` (seconds, since 0.8) repeats `flash` every `replay` seconds while shown, for previews; other effects ignore it. A glow with no color of its own uses `$primary`.

Two helpers came with them in `VCL.Secrets`: `GateAlpha(container, value)` shows or hides a container by a boolean that may be secret, and `HasSecretAlpha(region)` says whether a region's alpha has become secret, so it is never read.

## Slash command

The library registers no slash command (ADR-0044; `/vcl` was removed in contract 0.7, before any release). Other AddOns read `VCL.VERSION`, `VCL.GetGlobalStyle()` and `VCL.GetMode()`, and switch the mode for the session with `VCL.SetMode`. With VaultUI loaded, players use `/vui`: `/vui version` prints the library's version, style and mode; `/vui mode dark` or `/vui mode light` switches the color mode and saves it in the profile; `/vui gallery` opens the gallery, every component in every state. The gallery is the Components page of VaultUI's window, so it needs VaultUI's "Show developer pages" switch (on its About page) turned on.

## License

MIT. See the repository's `LICENSE`. These parts are not MIT:

- LibStub, in `Libs/LibStub/`, is public domain.
- The fonts, in `Media/Fonts/`, keep their own licence, the SIL Open Font License 1.1, in the file beside each family (ADR-0045).
- The V2 Color Palette data and V2's primitives, in `Palettes/V2/`, are (c) 2026 Vanish's Vault and keeps its own license: see `Palettes/V2/LICENSE.md` and `Palettes/V2/NOTICE.md`.
- The sampler of the V2 gradient packs, in `Palettes/V2/Gradients/`, keeps the packs' own commercial licenses: see `Palettes/V2/Gradients/NOTICE.md`.
