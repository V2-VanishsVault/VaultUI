-- Secret labels never meet a nil comparison (ADR-0016, rule 8). In the game `secret ~= nil` is a
-- comparison and raises an error, but plain Lua never calls __eq when one side is nil, so a test
-- secret cannot refuse it. These specs load the components with every `<name> ~= nil` and
-- `<name> == nil` rewritten into a check that refuses a test secret, then drive the label props
-- with Harness.secret values.

local COMPONENTS = "addons/VaultComponentsLib/Components/"

-- Wraps each plain name or field path compared with nil, keeping its meaning:
-- `a.b ~= nil` becomes `(__strictNil(a.b) ~= nil)`.
local function strict(source)
    return (
        string.gsub(source, "%f[%a_]([%a_][%w_%.]*)%s*([~=]=)%s*nil%f[^%w_]", function(name, op)
            return "(__strictNil(" .. name .. ") " .. op .. " nil)"
        end)
    )
end

local function boot(opts)
    local session = Harness.new(opts)
    session.env.__strictNil = function(value)
        if Harness.isSecret(value) then
            error("secret value: comparison with nil is not allowed", 2)
        end
        return value
    end
    local G = _G
    local plain = G.loadfile
    G.loadfile = function(path, ...)
        if type(path) == "string" and string.sub(path, 1, #COMPONENTS) == COMPONENTS then
            local file = assert(io.open(path, "r"))
            local source = file:read("*a")
            file:close()
            return loadstring(strict(source), "@" .. path)
        end
        return plain(path, ...)
    end
    local ok, err = pcall(session.boot, session, { "VaultComponentsLib" })
    G.loadfile = plain
    if not ok then
        error(err, 0)
    end
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env
end

describe("Secret labels and nil", function()
    it("Button takes a secret label in its props and in SetProps", function()
        local session, VCL, env = boot()
        local secret = Harness.secret("Arthas")
        local button = VCL.Button(env.UIParent, { label = secret })
        assert.are.equal(secret, button.vcl.label:GetText())
        local other = Harness.secret("Jaina")
        button:SetProps({ label = other })
        assert.are.equal(other, button.vcl.label:GetText())
        assert.are.same({}, session:errors())
    end)

    it("Switch shows a secret label without measuring it", function()
        local session, VCL, env = boot()
        local secret = Harness.secret("Arthas")
        local switch = VCL.Switch(env.UIParent, { label = secret })
        assert.is_true(switch.vcl.label:IsShown())
        assert.are.equal(secret, switch.vcl.label:GetText())
        -- Track (36) and gap (8); the secret text adds no width.
        assert.are.equal(36 + 8, switch:GetWidth())
        local other = Harness.secret("Jaina")
        switch:SetLabel(other)
        session:flush()
        assert.are.equal(other, switch.vcl.label:GetText())
        assert.are.same({}, session:errors())
    end)

    it("Input shows a secret placeholder while empty", function()
        local session, VCL, env = boot()
        local secret = Harness.secret("Search")
        local input = VCL.Input(env.UIParent, { placeholder = secret })
        assert.is_true(input.vcl.placeholder:IsShown())
        assert.are.equal(secret, input.vcl.placeholder:GetText())
        assert.are.same({}, session:errors())
    end)

    it("IconButton takes a secret label in SetProps", function()
        local session, VCL, env = boot({ secretTypes = true })
        local button = VCL.IconButton(env.UIParent, { icon = "x", label = "Close" })
        local secret = Harness.secret("Close")
        button:SetProps({ label = secret })
        assert.are.equal(secret, button:GetLabel())
        assert.are.same({}, session:errors())
    end)
end)
