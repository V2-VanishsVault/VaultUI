-- VaultUI's minimap button: a thin layer over LibDBIcon-1.0 (ADR-0091). Loads after
-- Core/Launcher.lua.
--
-- LibDBIcon is embedded unmodified in Libs/LibDBIcon-1.0/ and draws, places and drags the button.
-- We register the LibDataBroker launcher object that Core/Launcher.lua makes (its icon, OnClick
-- and OnTooltipShow) under the name "VaultUI", at PLAYER_LOGIN. LibDBIcon names the button
-- LibDBIcon10_VaultUI, which is how minimap button collectors find it. We do not use LibDBIcon's
-- AddOn compartment functions: Core/Launcher.lua registers with the compartment itself, and a
-- second entry would be a duplicate.
--
-- Saved account-wide in VaultUIDB.global.minimap, LibDBIcon's own format: { minimapPos, hide,
-- lock }. minimapPos is degrees around the minimap (0 is right, 90 is top). LibDBIcon keeps a
-- reference to this table and writes minimapPos while the player drags, so the table stays once
-- made. The keys of VaultUI's earlier own button (ADR-0089: angle, hide, lock) never shipped, so
-- nothing migrates them.
--
-- Guarded: with LibDBIcon or the launcher object missing, or Register erroring (inside pcall; the
-- error goes to the error handler), there is no button, and the settings below still save.
local _, ns = ...
local L = ns.L

local MinimapButton = {}

local NAME = "VaultUI"
-- LibDBIcon's default is 225 degrees, which is where Forever puts the group finder eye. 150 (top
-- left) keeps clear of it, of the zoom buttons (about 315) and of the day and night frame (about 57).
local DEFAULT_POSITION = 150

local registered = false

local function library()
    return LibStub and LibStub("LibDBIcon-1.0", true) or nil
end

-- VaultUIDB.global.minimap, made when missing, with minimapPos set when absent; nil before the
-- saved variables load.
local function settings()
    if not ns.DB.IsLoaded() then
        return nil
    end
    local global = ns.DB.Global()
    if type(global.minimap) ~= "table" then
        global.minimap = {}
    end
    local db = global.minimap
    local position = db.minimapPos
    if type(position) ~= "number" or position ~= position then
        db.minimapPos = DEFAULT_POSITION
    end
    return db
end

-- LibDBIcon, while our button is registered with it; nil otherwise. When the saved table was
-- replaced (a reset of the saved variables), LibDBIcon is pointed at the new one.
local function registeredLibrary(db)
    local lib = registered and library() or nil
    if not lib or not lib:IsRegistered(NAME) then
        return nil
    end
    local button = lib:GetMinimapButton(NAME)
    if db and button and button.db ~= db then
        lib:Refresh(NAME, db)
    end
    return lib
end

--- Registers the launcher object with LibDBIcon. Runs at PLAYER_LOGIN; returns true when the
--- button exists afterwards.
function MinimapButton.Register()
    if registered then
        return true
    end
    local lib = library()
    local object = ns.Launcher and ns.Launcher.broker
    local db = settings()
    if not lib or type(object) ~= "table" or not db then
        return false
    end
    local ok, err = pcall(lib.Register, lib, NAME, object, db)
    if not ok then
        ns.Errors.Report(err)
    end
    registered = lib:IsRegistered(NAME) and lib:GetMinimapButton(NAME) ~= nil
    return registered
end

--- The button LibDBIcon made, or nil before PLAYER_LOGIN or without LibDBIcon.
function MinimapButton.Button()
    local lib = registeredLibrary(nil)
    return lib and lib:GetMinimapButton(NAME) or nil
end

--- The saved position in degrees (150 by default).
function MinimapButton.Angle()
    local db = settings()
    return db and db.minimapPos or DEFAULT_POSITION
end

--- True while the player has turned the button off.
function MinimapButton.IsHidden()
    local db = settings()
    return db ~= nil and db.hide == true
end

--- True while the button cannot be dragged.
function MinimapButton.IsLocked()
    local db = settings()
    return db ~= nil and db.lock == true
end

--- Shows (true) or hides (false) the button, and saves the choice.
function MinimapButton.SetShown(shown)
    local db = settings()
    if not db then
        return
    end
    db.hide = (not shown) or nil
    local lib = registeredLibrary(db)
    if lib then
        if shown then
            lib:Show(NAME)
        else
            lib:Hide(NAME)
        end
    end
end

--- Locks (true) or unlocks (false) the button's position, and saves the choice.
function MinimapButton.SetLocked(locked)
    local db = settings()
    if not db then
        return
    end
    db.lock = locked and true or nil
    local lib = registeredLibrary(db)
    if lib then
        if locked then
            lib:Lock(NAME)
        else
            lib:Unlock(NAME)
        end
    end
end

--- Puts the button back at 150 degrees.
function MinimapButton.Reset()
    local db = settings()
    if not db then
        return
    end
    db.minimapPos = DEFAULT_POSITION
    local lib = registeredLibrary(db)
    if lib then
        lib:Refresh(NAME, db)
    end
end

--- One line for the About page and /vui minimap: "Minimap button: shown at 150 degrees".
function MinimapButton.Describe()
    if not MinimapButton.Button() then
        return L["Minimap button: not available"]
    end
    if MinimapButton.IsHidden() then
        return L["Minimap button: hidden"]
    end
    local degrees = math.floor(MinimapButton.Angle() + 0.5) % 360
    if MinimapButton.IsLocked() then
        return string.format(L["Minimap button: shown at %d degrees, locked"], degrees)
    end
    return string.format(L["Minimap button: shown at %d degrees"], degrees)
end

local owner = { name = "VaultUI minimap button", id = "vaultui", guard = ns.Errors.NewGuard("VaultUI minimap button") }

ns.Events.Register(owner, "PLAYER_LOGIN", function()
    MinimapButton.Register()
end)

ns.MinimapButton = MinimapButton
