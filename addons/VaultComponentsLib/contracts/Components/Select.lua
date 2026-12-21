---@meta
-- VaultComponentsLib public API, contract 0.9: Select and SelectItem (since contract 0.8;
-- ADR-0054). Read by the Lua language server, never loaded by the game.
--
-- A Select is a trigger that shows the chosen option and a chevron, and a popup list of options.
-- The web calls it a select or dropdown; WoW calls it a dropdown menu. It does not use Blizzard's
-- Menu system: it draws its own list in the library's shared popup frame, so each option can be
-- drawn in its own font and in the theme's colors (research 22).
--
-- The widget owns its value. A player's pick changes it, stores it in the props table, and then
-- runs onValueChange. SetValue, SetOptions, SetProps, Open and Close never call back. For web
-- developers: this is not a React-style controlled prop; to refuse a change, set the old value
-- back in the callback.
--
-- The list closes on a pick, a press outside it and the trigger, Escape (not in combat or under a
-- restriction: a click outside still works there), the trigger hiding or being disabled, another
-- popup opening, and VCL.ClosePopups(). It has no keyboard navigation in this version.
--
-- Parts of Select: root (the trigger, a box; the surface part), value (text), placeholder (text),
-- icon (chevron-down), popup (the list's box), groupLabel (text), separator (a line: color and
-- thickness). States: hover, pressed, open, disabled; focused exists and Base draws nothing for it.
-- Parts of SelectItem: root (a box), label (text), indicator (the check icon, shown on the selected
-- row), note (text, shown when the option's font is not loaded). States: hover, pressed, selected,
-- disabled. A disabled row never takes hover or pressed.
--
-- Base's look (since contract 0.8, ADR-0057): the trigger has Input's field look (a frame in
-- `$input` over `$field`, no hover change) and, while open, Input's focused look (frame `$ring`,
-- the `field-ring` ring in `$field-ring`). The value and the chevron sit the root's paddingX plus
-- its frame width in from each side. The popup is a rounded popover with a `thin` frame in
-- `$popover-ring` and the surface shadow. Rows are rounded (`md`); hover and pressed fill with
-- VCL's `$accent` and `$accent-pressed` (the purple highlight, not the web's azure "accent"); the
-- check indicator is `$muted-foreground` at rest. The separator's thickness is a borderWidth token,
-- measured with Paint.FrameWidth (a `{ units = n }` value is snapped to whole pixels).

-- Since contract 0.9 (ADR-0071), VCL.Parts("Select") declares its parts: `root` (box; hover,
-- focused, pressed, open, disabled), `groupLabel` (text), `icon` (icon; hover, open, disabled),
-- `placeholder` (text; open, disabled), `popup` (box), `separator` (line), `value` (text; open,
-- disabled). Kinds and states are VCL.PartDecl's; a theme may set only the field kinds in a part's
-- `fields`. Changed in contract 0.9 for every component: a part's `frame` merges field by field
-- and keyed `layers` merge by key (contracts/VaultComponentsLib.lua, VCL.PartFields).
--
-- Since contract 0.9 (ADR-0071), VCL.Parts("SelectItem") declares its parts: `root` (box; hover,
-- pressed, selected, disabled), `indicator` (icon; hover, pressed, selected), `label` (text;
-- hover, pressed, selected, disabled), `note` (text; hover, pressed, disabled).

---@class VCL
local VCL = {}

--- One option of a Select. Since contract 0.8.
---
--- Options keep their order. A heading row is drawn before an option whose `group` differs from
--- the previous option's (and is not nil); a separator is drawn before every heading but a first
--- one, and before an option with no group that follows a group.
---
--- `font` is drawn on the option's label, and on the trigger while it is selected: nil (the theme's
--- font), "game" (STANDARD_TEXT_FONT), a file path (any string with a slash or backslash), or a
--- VCL font family key (VCL.Fonts.Path; its size scale applies when the tokens' fontNormalize is
--- on). When the font cannot be loaded (Path is not ok, or SetFont raises or returns false), the
--- label keeps the theme's font and shows `notLoadedText`. Nothing is reported for that.
---@class VCL.SelectOption
---@field value string|number             # required; unique in the list (a repeated value is skipped and reported)
---@field label string                    # required; shown in the list and, when selected, on the trigger
---@field disabled? boolean               # shown dimmed; cannot be picked
---@field group? string                   # a section heading
---@field font? string                    # a font file path, a VCL font family key, or "game"

--- Since contract 0.8.
---@class VCL.SelectProps: VCL.CommonProps
---@field options? VCL.SelectOption[]     # default {}; validated and copied (shallow) when set
---@field value? string|number            # the selected value; default nil. A value no option has is kept and the placeholder shows
---@field placeholder? string             # default "Select"; shown when no option has the value
---@field width? number                   # the trigger's width; default 200
---@field size? "sm"|"md"                 # trigger 26 or 32 tall, rows 22 or 26; default "md"
---@field popupWidth? number              # the list's width; default the trigger's width
---@field maxVisible? number              # option rows shown before the list scrolls; default 8
---@field notLoadedText? string           # the note for an option whose font is not loaded; default "(not loaded)"
---@field disabled? boolean               # disables the trigger and closes the list; default false
---@field onValueChange? VCL.Action       # details = { value = <new>, previous = <old or nil>, label = <string> }; only when the player picks an option that is not already selected
---@field onOpenChange? VCL.Action        # details = { open = boolean, reason = VCL.SelectOpenReason }; never for Open(), Close() or SetProps called by code

--- Why a Select's list opened or closed (onOpenChange). Since contract 0.8.
---@alias VCL.SelectOpenReason "trigger"|"pick"|"outside"|"escape"|"hidden"|"disabled"|"replaced"|"closeAll"

--- A Select (since contract 0.8). Its option rows are SelectItem widgets, made while the list is
--- open; `select.vcl.items` lists them, in order, for tests.
---@class VCL.Select: VCL.Widget, Button
local Select = {}

--- Selects a value without running onValueChange. A value no option has is kept.
---@param value string|number|nil
function Select:SetValue(value) end

---@return string|number|nil
function Select:GetValue() end

--- Replaces the options (validated and copied). Keeps the value. No callback. An open list is
--- rebuilt in place.
---@param options VCL.SelectOption[]
function Select:SetOptions(options) end

--- The options as a new list of new tables.
---@return VCL.SelectOption[]
function Select:GetOptions() end

--- Opens the list. Does nothing while disabled, hidden or already open. No callback.
function Select:Open() end

--- Closes the list. No callback.
function Select:Close() end

--- True while this Select's list is shown.
---@return boolean
function Select:IsOpen() end

---@param disabled boolean
function Select:SetDisabled(disabled) end

--- True while `disabled` is set or a behaviour prop is blocked (a wrong value, or a command not yet
--- registered).
---@return boolean
function Select:IsDisabled() end

---@param action VCL.Action|nil
function Select:SetOnValueChange(action) end

---@param action VCL.Action|nil
function Select:SetOnOpenChange(action) end

--- One option row of a Select's list (since contract 0.8). Made by Select, never created directly;
--- styles restyle it under the component name "SelectItem".
---@class VCL.SelectItem: VCL.Widget, Button

--- Creates a Select. Since contract 0.8.
---@param parent Frame
---@param props? VCL.SelectProps
---@return VCL.Select
function VCL.Select(parent, props) end
