---@meta
-- VaultComponentsLib public API, contract 0.9: Text (since contract 0.7). Read by the Lua
-- language server, never loaded by the game. Since contract 0.8: gradient text (`gradient`, `on`,
-- the `heading` variant, GetPlainText, VCL.GradientText and the text part's `stops`), the divider
-- (`divider`, `dividerWidth`, GetDivider, the `divider` part) and VCL.ReadableGradient.

-- Since contract 0.9 (ADR-0071), VCL.Parts("Text") declares its parts: `divider` (line; edge
-- bottom), `text` (text; disabled). Kinds and states are VCL.PartDecl's; a theme may set only the
-- field kinds in a part's `fields`. Changed in contract 0.9 for every component: a part's `frame`
-- merges field by field and keyed `layers` merge by key (contracts/VaultComponentsLib.lua,
-- VCL.PartFields).

---@class VCL
local VCL = {}

---A font string painted from the theme. Since contract 0.7.
---Part: `text`. State: `disabled`. Variant order: `variant`, `size`, `tone`, `align` (`variant`
---since contract 0.8; it comes first so a `size` prop wins over the heading's xl).
---@class VCL.TextProps: VCL.CommonProps
---@field text? any                       # default ""; shown with VCL.Secrets.ShowText; secret text is never measured. Since contract 0.7
---@field size? "xs"|"sm"|"base"|"lg"|"xl"|"2xl"|"3xl"|"4xl" # the fontSize tokens; default "base". Since contract 0.7
---@field tone? "default"|"muted"|"destructive" # default "default". "default" and "muted" meet the theme's contrast rule on background, card and popover; "destructive" does not: use it only beside words that say the same thing, never as the only sign of an error. Since contract 0.7
---@field align? "left"|"center"|"right"  # default "left"; since contract 0.7
---@field width? number                   # none: one line, no wrapping. A number wraps at that width. Since contract 0.7
---@field maxLines? integer               # with width only; 1 keeps the text to one line, cut off at the width. Since contract 0.7
---@field layer? DrawLayer                # default "ARTWORK"; since contract 0.7
---@field disabled? boolean               # dims the text; since contract 0.7
---@field variant? "default"|"heading"    # default "default". "heading": size xl in the display font
---                                       # (the `display` font token) with the gradient
---                                       # { "$primary", "$secondary", "$tertiary" } (the text
---                                       # part's `stops` in Base). A `size` or `gradient` prop
---                                       # still wins. Since contract 0.8
---@field gradient? VCL.ColorRef[]|false  # colors the text letter by letter: each visible UTF-8
---                                       # character gets its own |cffrrggbb escape, the stops
---                                       # spaced evenly from the first character to the last and
---                                       # mixed in OKLCH; spaces stay plain and are not steps; a
---                                       # lone "|" is doubled, "||" stays one;
---                                       # color escapes give way; |n, |T, |A, |K
---                                       # and |H links pass whole. nil uses the recipe's text-part `stops`
---                                       # (none but the heading variant's); false turns any
---                                       # gradient off. Rebuilt from `text` on every paint (mode,
---                                       # palette, style or state change), so with a gradient on,
---                                       # change the text with SetProps, not SetText. A stop that
---                                       # does not resolve shows the plain text; secret text is
---                                       # never colored. Since contract 0.8
---@field on? VCL.ColorRef                # the background the text sits on, default "$background".
---                                       # When it is light (WCAG luminance 0.5 or more), each
---                                       # gradient stop under 3:1 against it is darkened, 0.02
---                                       # OKLCH lightness at a time, until it reaches 3:1; on a
---                                       # dark background the stops are kept. Since contract 0.8
---@field divider? boolean               # default false (for headings too): draws a Separator in
---                                       # its "gradient" variant under the text, on the font
---                                       # string's parent, its top-left corner on the text's
---                                       # bottom-left corner and the `divider` part's `gap` lower
---                                       # (Base "1", 3 units). Its `on` and `host` are the Text's.
---                                       # While it is on, GetStringHeight counts the gap and the
---                                       # divider's thickness, so a stack that measures the Text
---                                       # leaves room. It shows and hides with the text. Since 0.8
---@field dividerWidth? number            # the divider's length; default `width`, else the
---                                       # measured words (0 for secret text), measured again at
---                                       # each paint. Since contract 0.8

---Since contract 0.8: Text's `text` part reads one more field, its default gradient. A list, so a
---later resolution step replaces it whole; false removes it.
---@class VCL.PartFields
---@field stops? VCL.ColorRef[]|VCL.GradientStop[]|false # Text's text part: the gradient a Text
---                                       # without a `gradient` prop uses (the heading variant's),
---                                       # color references. Separator's root: the gradient
---                                       # variant's stops, VCL.GradientStop. Since 0.8
---The `divider` part (since contract 0.8): `gap`, the space between the text and its divider, a
---space token or UI units (Base "1"). Read only while the `divider` prop is true.

---A Text is a font string, not a frame: it cannot take the mouse. Change the text with
---SetProps({ text = ... }) or the font string's own SetText; a repaint never changes the text
---unless a gradient is on (then the text is rebuilt from the `text` prop and a direct SetText is
---replaced at the next paint). With a gradient, GetText returns the escaped string: read the
---words with GetPlainText or GetProp("text"). Since contract 0.7.
---@class VCL.Text: VCL.WidgetBase, FontString
local Text = {}

---The words without gradient escapes: the `text` prop as a string (a number as its digits, ""
---for nil), or a secret as it is (show it, never measure or compare it). Since contract 0.8.
---@return string|any
function Text:GetPlainText() end

---The divider Separator (since contract 0.8), or nil before `divider = true` first made it. It is
---kept, hidden, when `divider` turns false.
---@return VCL.Separator|nil
function Text:GetDivider() end

---The text's height; while the divider is on, plus its gap and thickness (since contract 0.8).
---Never call it on secret text.
---@return number
function Text:GetStringHeight() end

---Creates a Text on `parent`. Since contract 0.7.
---@param parent Frame
---@param props? VCL.TextProps
---@return VCL.Text
function VCL.Text(parent, props) end

---Options for VCL.GradientText. Since contract 0.8.
---@class VCL.GradientTextOptions
---@field on? VCL.ColorRef                # the background, default "$background" (see VCL.TextProps.on)
---@field host? string                    # resolve colors with this host's active style; default the
---                                       # global style, else Base. Always the current mode

---`text` colored letter by letter along `stops`, exactly as a Text with that `gradient` shows it,
---for a font string that is not a Text (a Tabs heading item, a title). The string is fixed: the
---caller builds it again after a mode, palette or style change (a Text with the `gradient` prop
---does that itself, so prefer one where a Text fits). Secret, empty and
---non-string text, an empty list and a stop that does not resolve give `text` back unchanged.
---Since contract 0.8.
---@param text any
---@param stops VCL.ColorRef[]
---@param options? VCL.GradientTextOptions
---@return any
function VCL.GradientText(text, stops, options) end

---Options for VCL.ReadableGradient. Since contract 0.8.
---@class VCL.ReadableGradientOptions
---@field host? string                    # resolve colors with this host's active style
---@field mode? "dark"|"light"            # default the current mode
---@field ratio? number                   # the contrast to reach, default 4.5 (WCAG body text)

---What VCL.ReadableGradient returns. Since contract 0.8.
---@class VCL.ReadableGradientResult
---@field stops number[][]                # { r, g, b, a, position } per stop, positions fixed: the
---                                       # gradient to draw (darkened when `darkened`)
---@field foreground number[]             # { r, g, b }: white or near-black (#111111)
---@field contrast number                 # the lowest contrast of the foreground over the gradient
---@field darkened boolean                # true when stops were darkened for white text
---@field ratio number                    # the ratio asked for

---The label color that reads on every point of a gradient, and the gradient to draw (since
---contract 0.8). White and a near-black (#111111) are tried against every point, sampled along
---each stop-to-stop segment as the GPU blends it (in sRGB); the one with the higher lowest
---contrast wins when it reaches `ratio` (default 4.5:1). When neither does, each stop white does
---not reach the ratio on is darkened in OKLCH lightness, 0.02 at a time, chroma and hue kept,
---until white does (black at worst), and the text is white. The stops' alpha is ignored (taken
---as opaque). nil when the stops are not a list of two or more VCL.GradientStop or a color does
---not resolve. Tabs' `selectedGradient` uses it.
---@param stops VCL.GradientStop[]
---@param options? VCL.ReadableGradientOptions
---@return VCL.ReadableGradientResult|nil
function VCL.ReadableGradient(stops, options) end
