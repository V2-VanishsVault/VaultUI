---@meta
-- LuaLS annotations for WoW: Forever globals that our editor setup does not know. Annotations
-- only: this file is never loaded by the game or the tests. Check each entry with
-- `bun run api <name>` (or `bun run api:grep <name>` for Lua globals the docs leave out).

--- True when `value` is a secret value: combat data AddOn code may display but not read
--- (ADR-0016). Its docs say it refuses secret arguments from AddOn code, so call it under pcall.
---@param value any
---@return boolean
function issecretvalue(value) end

--- False when AddOn code may not read `value`.
---@param value any
---@return boolean
function canaccessvalue(value) end

--- The stack height at the moment of the error being handled, or nil (a direct call to the
--- handler, or inside xpcall). 0 for an error in a file's main chunk.
---@return number?
function GetErrorCallstackHeight() end

--- The current stack height.
---@return number
function GetCallstackHeight() end

--- A traceback string, starting `level` frames up.
---@param level? number
---@param top? number
---@param bottom? number
---@return string
function debugstack(level, top, bottom) end

--- A text dump of the locals at `level`.
---@param level? number
---@return string?
function debuglocals(level) end

--- WOW_PROJECT_ID on WoW: Forever. Detect the client with WOW_PROJECT_ID == WOW_PROJECT_CAMELOT.
---@type number
WOW_PROJECT_CAMELOT = 18
