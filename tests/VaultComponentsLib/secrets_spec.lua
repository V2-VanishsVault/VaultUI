-- The secret-value helpers added in contract 0.8 (Core/Secrets.lua; spec docs/plan/vcl-media.md,
-- sections 6.2 and 8): GateAlpha shows or hides a container by a boolean that may be secret, and
-- HasSecretAlpha tells whether a region's alpha is secret, answering true when it cannot tell.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    return session, VCL, session.env
end

describe("VCL.Secrets.GateAlpha", function()
    it("is public", function()
        local _, VCL = boot()
        assert.are.equal("function", type(VCL.Secrets.GateAlpha))
        assert.are.equal("function", type(VCL.Secrets.HasSecretAlpha))
    end)

    it("sets a plain alpha for a plain boolean, without SetAlphaFromBoolean", function()
        local _, VCL, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        VCL.Secrets.GateAlpha(frame, true)
        assert.are.equal(1, frame:GetAlpha())
        VCL.Secrets.GateAlpha(frame, false)
        assert.are.equal(0, frame:GetAlpha())
        VCL.Secrets.GateAlpha(frame, nil)
        assert.are.equal(0, frame:GetAlpha())
        assert.is_nil(frame._alphaFromBoolean)
        assert.is_false(VCL.Secrets.HasSecretAlpha(frame))
    end)

    it("hands a secret boolean to SetAlphaFromBoolean with 1 and 0, never reading it", function()
        local _, VCL, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        local secret = Harness.secret(true)
        VCL.Secrets.GateAlpha(frame, secret)
        assert.are.equal(secret, frame._alphaFromBoolean.value)
        assert.are.equal(1, frame._alphaFromBoolean.ifTrue)
        assert.are.equal(0, frame._alphaFromBoolean.ifFalse)
        assert.are.equal(1, Harness.reveal(frame._alpha))
        VCL.Secrets.GateAlpha(frame, Harness.secret(false))
        assert.are.equal(0, Harness.reveal(frame._alpha))
    end)
end)

describe("VCL.Secrets.HasSecretAlpha", function()
    it("is false for a plain alpha and true after a secret alpha", function()
        local _, VCL, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        frame:SetAlpha(0.5)
        assert.is_false(VCL.Secrets.HasSecretAlpha(frame))
        frame:SetAlpha(Harness.secret(0.5))
        assert.is_true(VCL.Secrets.HasSecretAlpha(frame))
    end)

    it("is true after GateAlpha with a secret", function()
        local _, VCL, env = boot()
        local texture = env.CreateFrame("Frame", nil, env.UIParent):CreateTexture()
        VCL.Secrets.GateAlpha(texture, Harness.secret(false))
        assert.is_true(VCL.Secrets.HasSecretAlpha(texture))
    end)

    it("is true when the answer is itself secret, the call fails or the method is missing", function()
        local session, VCL, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        session.world.secretAspectAnswers = "secret"
        assert.is_true(VCL.Secrets.HasSecretAlpha(frame))
        session.world.secretAspectAnswers = nil
        frame.HasSecretAspect = function()
            error("refused")
        end
        assert.is_true(VCL.Secrets.HasSecretAlpha(frame))
        assert.is_true(VCL.Secrets.HasSecretAlpha({}))
        assert.is_true(VCL.Secrets.HasSecretAlpha(nil))
    end)

    it("is true without Enum.SecretAspect", function()
        local _, VCL, env = boot()
        local frame = env.CreateFrame("Frame", nil, env.UIParent)
        env.Enum.SecretAspect = nil
        assert.is_true(VCL.Secrets.HasSecretAlpha(frame))
    end)
end)

describe("VCL.Secrets", function()
    it("keeps the library-only feed helpers off the public table", function()
        local session, VCL = boot()
        local ns = session.ns.VaultComponentsLib
        for _, name in ipairs({ "FeedValue", "FeedRange", "FeedAlpha" }) do
            assert.are.equal("function", type(ns.Secrets[name]), name)
            assert.is_nil(VCL.Secrets[name], name)
        end
    end)
end)
