-- Every secret-value check in the library and VaultUI lives here (ADR-0016, rule 7). When
-- Blizzard changes the rules again, this is the one file to change.
--
-- A secret value is a value from a combat API that AddOn code may display but not read: no
-- comparing, arithmetic, concatenation, string length or use as a table key. Hand secrets only to
-- setters that accept them (FontString:SetText, StatusBar:SetValue and similar).
local _, ns = ...
local VCL = ns.VCL
if not VCL then
    return
end

local issecretvalue = issecretvalue

local Secrets = {}

--- True when `value` is secret. Always false on clients without secret values.
function Secrets.IsSecret(value)
    if issecretvalue == nil then
        return false
    end
    return issecretvalue(value) == true
end

--- `value` when it is readable, otherwise nil.
function Secrets.Plain(value)
    if Secrets.IsSecret(value) then
        return nil
    end
    return value
end

--- `value` when it is a readable string, otherwise `fallback`.
function Secrets.String(value, fallback)
    if type(value) == "string" and not Secrets.IsSecret(value) then
        return value
    end
    return fallback
end

--- `value` when it is a readable number, otherwise `fallback`.
function Secrets.Number(value, fallback)
    if type(value) == "number" and not Secrets.IsSecret(value) then
        return value
    end
    return fallback
end

--- True when `value` may be used as a table key: not nil, not NaN, not secret.
function Secrets.CanKey(value)
    if value == nil or value ~= value then
        return false
    end
    return not Secrets.IsSecret(value)
end

--- Shows any value, secret or not, on a FontString. Never measures or compares it.
function Secrets.ShowText(fontString, value)
    fontString:SetText(value)
end

--- Shows any value, secret or not, on a StatusBar. Never compares it.
function Secrets.ShowValue(statusBar, value)
    statusBar:SetValue(value)
end

--- True when a FontString may be measured (GetStringWidth and friends): its text is not secret and
--- its anchoring does not depend on a secret (ADR-0016, rule 9).
function Secrets.CanMeasure(fontString)
    if fontString.IsAnchoringSecret and fontString:IsAnchoringSecret() then
        return false
    end
    return not Secrets.IsSecret(fontString:GetText())
end

-- Since contract 0.8 (spec docs/plan/vcl-media.md, sections 6.2 and 8). The alpha GateAlpha gives
-- a shown container. SetAlphaFromBoolean's alpha arguments are typed SingleColorValue, the type
-- Region:SetAlpha takes (0..1); probe G5 confirms it in game. Change this one number if it does not.
Secrets.GATE_ON = 1

--- Shows or hides a container by a boolean that may be secret, without reading it. A secret goes
--- to SetAlphaFromBoolean, which accepts secrets from AddOn code; a plain value sets the alpha.
--- Use it on a container whose alpha is never read and that has no alpha animation.
function Secrets.GateAlpha(container, value)
    if Secrets.IsSecret(value) then
        container:SetAlphaFromBoolean(value, Secrets.GATE_ON, 0)
        return
    end
    container:SetAlpha(value == true and 1 or 0)
end

--- True when the region's alpha is secret (Enum.SecretAspect.Alpha). Also true when that cannot be
--- told: no HasSecretAspect, no Enum.SecretAspect, a failed call or a secret answer.
function Secrets.HasSecretAlpha(region)
    local aspects = Enum and Enum.SecretAspect
    local aspect = aspects and aspects.Alpha
    if type(region) ~= "table" or type(aspect) ~= "number" then
        return true
    end
    local ok, has = pcall(function()
        return region:HasSecretAspect(aspect)
    end)
    if not ok or Secrets.IsSecret(has) then
        return true
    end
    return has == true
end

-- Library-only helpers for the bar effects (Core/BarEffects.lua): they hand values that may be
-- secret to setters that accept them, and never read them. Not part of VCL.Secrets.

--- Passes a value (secret or not) to a StatusBar, with an Enum.StatusBarInterpolation (never
--- secret) or nil for Immediate.
function Secrets.FeedValue(statusBar, value, interpolation)
    statusBar:SetValue(value, interpolation)
end

--- Passes a range (secret or not) to a StatusBar.
function Secrets.FeedRange(statusBar, low, high, interpolation)
    statusBar:SetMinMaxValues(low, high, interpolation)
end

--- Passes an alpha that may be secret (a curve result) to a container frame. The container gets a
--- secret alpha aspect; the library never reads its alpha again and never animates its alpha.
function Secrets.FeedAlpha(container, alpha)
    container:SetAlpha(alpha)
end

ns.Secrets = Secrets

-- The public table: the contract's names only (contracts/VaultComponentsLib.lua, VCL.Secrets).
VCL.Secrets = {
    IsSecret = Secrets.IsSecret,
    Plain = Secrets.Plain,
    String = Secrets.String,
    Number = Secrets.Number,
    CanKey = Secrets.CanKey,
    ShowText = Secrets.ShowText,
    ShowValue = Secrets.ShowValue,
    CanMeasure = Secrets.CanMeasure,
    GateAlpha = Secrets.GateAlpha,
    HasSecretAlpha = Secrets.HasSecretAlpha,
}
