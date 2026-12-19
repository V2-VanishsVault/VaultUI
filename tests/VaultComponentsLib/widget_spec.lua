-- Core/Widget.lua: forceStates (since contract 0.7). The union of real and forced states, the
-- union's bitmask as the cache key, unknown names reported once, and HasState unchanged.

local PROBE = {
    surface = "root",
    base = { root = { bg = "$primary" } },
    states = {
        hover = { root = { bg = "$secondary" } },
        pressed = { root = { opacity = 0.3 } },
        selected = { root = { radius = "lg" } },
    },
}

-- A test component "Probe" painted by a recorder. Every Style.Resolve call is counted, with the
-- states table it was given.
local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    local ns = session.ns.VaultComponentsLib
    VCL.RegisterStyle("WidgetSpec", { components = { Probe = PROBE } })
    VCL.SetFallbackStyle("WidgetSpec", "WidgetSpec")
    session:flush()
    local calls = {}
    local resolve = ns.Style.Resolve
    ns.Style.Resolve = function(name, component, props, states)
        if component == "Probe" then
            calls[#calls + 1] = states
        end
        return resolve(name, component, props, states)
    end
    local function probe(props)
        props = props or {}
        props.host = "WidgetSpec"
        local frame = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        frame.painted = {}
        ns.Widget.Init(frame, "Probe", props, function(f, resolved)
            f.painted[#f.painted + 1] = resolved.parts.root
        end)
        ns.Widget.Refresh(frame)
        return frame
    end
    return session, VCL, ns, probe, calls
end

local function last(frame)
    return frame.painted[#frame.painted]
end

describe("forceStates", function()
    it("paints the union of the real and the forced states", function()
        local _, _, ns, probe, calls = boot()
        local frame = probe({ forceStates = { pressed = true } })
        ns.Widget.SetState(frame, "hover", true)
        local root = last(frame)
        assert.are.equal("$secondary", root.bg)
        assert.are.equal(0.3, root.opacity)
        assert.are.same({ hover = true, pressed = true }, calls[#calls])
        -- The widget's own states table is not changed.
        assert.are.same({ hover = true }, frame.vcl.states)
    end)

    it("keys the cache by the union's bitmask, counting a state that is both real and forced once", function()
        local _, _, ns, probe, calls = boot()
        local bit = ns.Style.STATE_BIT
        local frame = probe({ forceStates = { pressed = true } })
        assert.are.equal(1, #calls)
        assert.is_not_nil(frame.vcl.cache[bit.pressed])
        assert.is_nil(frame.vcl.cache[0])
        -- Real pressed on top of forced pressed: the same union, so the cache answers.
        ns.Widget.SetState(frame, "pressed", true)
        assert.are.equal(1, #calls)
        assert.are.equal(0.3, last(frame).opacity)
        ns.Widget.SetState(frame, "hover", true)
        assert.are.equal(2, #calls)
        assert.is_not_nil(frame.vcl.cache[bit.pressed + bit.hover])
        -- Real pressed off again: still forced, same union as before the press.
        ns.Widget.SetState(frame, "pressed", false)
        assert.are.equal(2, #calls)
        ns.Widget.SetState(frame, "hover", false)
        assert.are.equal(2, #calls)
        assert.are.equal("$primary", last(frame).bg)
    end)

    it("leaves HasState reporting the real states", function()
        local _, _, ns, probe = boot()
        local frame = probe({ forceStates = { hover = true, selected = true } })
        assert.are.equal("$secondary", last(frame).bg)
        assert.are.equal("lg", last(frame).radius)
        assert.is_false(frame:HasState("hover"))
        assert.is_false(frame:HasState("selected"))
        ns.Widget.SetState(frame, "hover", true)
        assert.is_true(frame:HasState("hover"))
    end)

    it("resolves as before with no known state forced on", function()
        local _, _, _, probe, calls = boot()
        for _, forced in ipairs({ {}, { hover = false }, "hover" }) do
            local frame = probe({ forceStates = forced })
            assert.are.equal(frame.vcl.states, calls[#calls])
            assert.is_not_nil(frame.vcl.cache[0])
            assert.are.equal("$primary", last(frame).bg)
        end
    end)

    it("reports an unknown name once and ignores it", function()
        local session, _, _, probe = boot()
        local frame = probe({ forceStates = { glowing = true, hover = true } })
        assert.are.equal("$secondary", last(frame).bg)
        assert.are.equal(1, #session:errors())
        assert.matches("forceStates has an unknown state glowing", session:errors()[1])
        frame:SetProps({ label = "again" })
        probe({ forceStates = { glowing = true } })
        assert.are.equal(1, #session:errors())
        probe({ forceStates = { sparkling = true } })
        assert.are.equal(2, #session:errors())
    end)

    it("repaints at once when forceStates changes", function()
        local _, _, _, probe = boot()
        local frame = probe({})
        assert.are.equal("$primary", last(frame).bg)
        frame:SetProps({ forceStates = { hover = true } })
        assert.are.equal("$secondary", last(frame).bg)
        frame:SetProps({ forceStates = false })
        assert.are.equal("$primary", last(frame).bg)
    end)

    it("is read again after a style change", function()
        local session, VCL, _, probe = boot()
        local frame = probe({ forceStates = { hover = true } })
        VCL.RegisterStyle("WidgetSpec", {
            components = { Probe = { states = { hover = { root = { bg = "$accent" } } } } },
        })
        session:flush()
        assert.are.equal("$accent", last(frame).bg)
    end)
end)

describe("Widget and the UI scale (since contract 0.8, ADR-0057)", function()
    it("restyles every widget once when the UI scale or display size changes", function()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        local ns = session.ns.VaultComponentsLib
        session:flush()
        local count = 0
        local original = ns.Widget.ScheduleRestyleAll
        ns.Widget.ScheduleRestyleAll = function()
            count = count + 1
            return original()
        end
        session:fire("UI_SCALE_CHANGED")
        session:fire("DISPLAY_SIZE_CHANGED")
        assert.are.equal(2, count)
        assert.is_true(ns.Widget.scaleEvents:IsEventRegistered("UI_SCALE_CHANGED"))
        assert.is_true(ns.Widget.scaleEvents:IsEventRegistered("DISPLAY_SIZE_CHANGED"))
    end)

    it("repaints a framed part with the width snapped at the new scale", function()
        local session = Harness.new():boot({ "VaultComponentsLib" })
        local VCL = session.env.LibStub("VaultComponentsLib-1.0")
        local ns = session.ns.VaultComponentsLib
        VCL.RegisterStyle("FrameSpec", {
            components = { Framed = { base = { root = { bg = "$card", radius = "lg", mask = true, frame = {} } } } },
        })
        VCL.SetFallbackStyle("FrameSpec", "FrameSpec")
        session:flush()
        local frame = session.env.CreateFrame("Frame", nil, session.env.UIParent)
        frame:SetSize(100, 32)
        local box = ns.Paint.Box(frame)
        ns.Widget.Init(frame, "Framed", { host = "FrameSpec" }, function(_, resolved)
            ns.Paint.ApplyBox(box, resolved.parts.root, resolved.tokens)
        end)
        ns.Widget.Refresh(frame)
        assert.are.equal(2, box.frameWidth)
        session.world.pixelsPerUnit = 0.64
        session:fire("UI_SCALE_CHANGED")
        session:flush()
        assert.are.near(1 / 0.64, box.frameWidth, 1e-9)
        assert.are.near(1 / 0.64, box.inner._points[1][4], 1e-9)
    end)
end)
