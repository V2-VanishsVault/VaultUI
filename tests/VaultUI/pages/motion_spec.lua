-- The Motion page (Pages/Motion.lua; window spec section 4.2).

local function boot()
    local session = Harness.new()
    session:boot({ "VaultComponentsLib", "VaultUI" })
    local ns = session.ns.VaultUI
    ns.Window.Open("motion")
    return session, ns, session.env.LibStub("VaultComponentsLib-1.0"), ns.Window.Page("motion")
end

local function click(session, widget)
    session:script(widget, "OnClick", "LeftButton")
end

local function specOf(ns, id)
    for _, spec in ipairs(ns.Window.Pages()) do
        if spec.id == id then
            return spec
        end
    end
    return nil
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t.vcl.item.value == value then
            return t
        end
    end
    return nil
end

-- Wraps VCL.Animate's functions to record each call: { name, region, args... }.
local function record(VCL)
    local calls = {}
    for _, name in ipairs({ "Fade", "Scale", "Slide", "Rotate", "Color", "Stop" }) do
        local original = VCL.Animate[name]
        VCL.Animate[name] = function(...)
            calls[#calls + 1] = { name, ... }
            return original(...)
        end
    end
    return calls
end

-- The calls other than Stop.
local function plays(calls)
    local out = {}
    for _, call in ipairs(calls) do
        if call[1] ~= "Stop" then
            out[#out + 1] = call
        end
    end
    return out
end

describe("the Motion page", function()
    it("registers as motion, a settings page at order 20 with three control rows", function()
        local _, ns = boot()
        local spec = specOf(ns, "motion")
        assert.is_not_nil(spec)
        assert.are.equal("settings", spec.group)
        assert.are.equal(20, spec.order)
        assert.are.equal(116, spec.controlsHeight)
        assert.are.equal("Motion", spec.title)
    end)

    it("builds and refreshes with no error", function()
        local session, ns, _, page = boot()
        assert.are.equal("motion", ns.Window.Current())
        assert.is_true(page.built)
        assert.is_false(page.failed)
        ns.Window.Refresh()
        session:flush()
        assert.same({}, session:errors())
        assert.are.equal("standard", page.state.durationTabs:GetValue())
        assert.are.equal("OUT", page.state.smoothingTabs:GetValue())
        assert.are.equal("NONE", page.state.loopTabs:GetValue())
        assert.is_false(page.state.switch:GetChecked())
    end)

    it("the Switch saves reducedMotion", function()
        local session, ns, VCL, page = boot()
        click(session, page.state.switch)
        assert.is_true(ns.Modules.Style.Get("reducedMotion"))
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.are.equal(
            "Reduced motion is on: fades and color changes jump to their end; scale, slide and rotate are skipped.",
            page.state.reducedLine:GetProp("text")
        )
        click(session, page.state.switch)
        assert.is_false(ns.Modules.Style.Get("reducedMotion"))
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.equal("", page.state.reducedLine:GetProp("text"))
        assert.same({}, session:errors())
    end)

    it("disables the Switch and explains while the Style module is off", function()
        local _, ns, _, page = boot()
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        assert.is_true(page.state.switch:IsDisabled())
        assert.are.equal(
            "The Style module is turned off, so this setting cannot change.",
            page.state.switchCaption:GetProp("text")
        )
    end)

    it("each button plays its effect with the chosen options on the documented region", function()
        local session, _, VCL, page = boot()
        local state = page.state
        click(session, trigger(state.durationTabs, "fast"))
        click(session, trigger(state.smoothingTabs, "IN_OUT"))
        click(session, trigger(state.loopTabs, "BOUNCE"))
        local calls = record(VCL)
        local expected = {
            { "Fade out", "Fade", state.tile, 1, 0 },
            { "Fade in", "Fade", state.tile, 0, 1 },
            { "Scale", "Scale", state.tile, 1, 1.25 },
            { "Slide", "Slide", state.tile, 240, 0 },
            { "Color", "Color", state.texture, "$primary", "$destructive" },
        }
        for _, case in ipairs(expected) do
            for i = #calls, 1, -1 do
                calls[i] = nil
            end
            click(session, state.buttons[case[1]])
            -- The stage resets first: both regions stop.
            assert.are.equal("Stop", calls[1][1])
            assert.are.equal(state.tile, calls[1][2])
            assert.are.equal("Stop", calls[2][1])
            assert.are.equal(state.texture, calls[2][2])
            local played = plays(calls)
            assert.are.equal(1, #played, case[1])
            local call = played[1]
            assert.are.equal(case[2], call[1])
            assert.are.equal(case[3], call[2], case[1] .. " region")
            local opts = call[#call]
            for i = 4, #case do
                assert.are.equal(case[i], call[i - 1], case[1] .. " value " .. (i - 3))
            end
            assert.same({ duration = "fast", smoothing = "IN_OUT", loop = "BOUNCE" }, opts)
            assert.is_nil(opts.key, "no key: Animate's default key reuses the group")
            assert.are.equal(
                string.format("%s: %.2f seconds, smoothing %s", case[1], VCL.Animate.Duration("fast"), "In and out"),
                state.status:GetProp("text")
            )
        end
        assert.same({}, session:errors())
    end)

    -- The owner's first in-game test: Rotate spun "way too fast". It turned 360 degrees in the
    -- duration token (0.2 s at "standard"), five turns a second, and looped that way.
    it("Rotate turns calmly: a quarter turn played once, about a turn every 1 to 3 s looped", function()
        local session, _, VCL, page = boot()
        local state = page.state
        local played = {}
        local rotate = VCL.Animate.Rotate
        VCL.Animate.Rotate = function(region, degrees, opts)
            local group = rotate(region, degrees, opts)
            local anim = group and group:GetAnimations()
            played[#played + 1] =
                { region = region, degrees = degrees, opts = opts, group = group, seconds = anim and anim._duration }
            return group
        end
        for _, duration in ipairs({ "fast", "standard", "emphasis" }) do
            click(session, trigger(state.durationTabs, duration))
            for _, loop in ipairs({ "NONE", "REPEAT", "BOUNCE" }) do
                click(session, trigger(state.loopTabs, loop))
                click(session, state.buttons.Rotate)
                local call = played[#played]
                local where = duration .. " " .. loop
                assert.are.equal(state.texture, call.region, where)
                assert.are.equal(loop, call.opts.loop, where)
                assert.are.equal("OUT", call.opts.smoothing, where)
                assert.is_nil(call.opts.key, where)
                -- The animation as the game got it.
                local anim = call.group:GetAnimations()
                assert.are.equal("Rotation", anim._kind, where)
                assert.are.equal(call.degrees, anim._degrees, where)
                local seconds = anim._duration
                if loop == "NONE" then
                    assert.are.equal(90, anim._degrees, where)
                    assert.are.equal(VCL.Animate.Duration(duration), seconds, where)
                else
                    assert.are.equal(360, anim._degrees, where)
                    assert.is_true(seconds >= 0.9 and seconds <= 3, where .. ": a turn takes " .. seconds .. " s")
                    assert.are.equal(loop, call.group._looping, where)
                end
                assert.are.equal(
                    string.format("Rotate: %.2f seconds, smoothing Out", seconds),
                    state.status:GetProp("text"),
                    where
                )
            end
        end
        assert.are.equal(1.6, played[5].seconds, "standard, looped: one turn in 1.6 s")
        assert.same({}, session:errors())
    end)

    it("Stop and hide stop the animations and restore the tile", function()
        local session, ns, VCL, page = boot()
        local state = page.state
        click(session, state.buttons["Fade out"])
        state.tile:SetAlpha(0.3)
        local calls = record(VCL)
        click(session, state.buttons.Stop)
        assert.are.equal(1, state.tile:GetAlpha())
        assert.are.equal(2, #calls)
        state.tile:SetAlpha(0.3)
        ns.Window.Close()
        assert.are.equal(4, #calls)
        assert.are.equal("Stop", calls[3][1])
        assert.are.equal(state.tile, calls[3][2])
        assert.are.equal(state.texture, calls[4][2])
        assert.are.equal(1, state.tile:GetAlpha())
        assert.same({}, session:errors())
    end)
end)

-- The Bars and Glows stages (docs/plan/vcl-media.md, sections 6.4 and 8).

-- A session with the Motion page open. opts.media loads VaultUI Media first; opts.spy(VCL, session)
-- runs before the page opens (its first refresh attaches every effect).
local function bootStages(opts)
    opts = opts or {}
    local session = Harness.new()
    local names = { "VaultComponentsLib" }
    if opts.media then
        names[#names + 1] = "VaultUI_Media"
    end
    names[#names + 1] = "VaultUI"
    session:boot(names)
    local ns = session.ns.VaultUI
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    if opts.spy then
        opts.spy(VCL, session)
    end
    ns.Window.Open("motion")
    return session, ns, VCL, ns.Window.Page("motion")
end

-- Wraps VCL.BarEffects' and VCL.Glow's functions: calls[name] = { { args... }, ... }.
local function spyEffects(VCL, calls)
    local function wrap(api, prefix, name)
        local original = api[name]
        calls[prefix .. name] = {}
        api[name] = function(...)
            local list = calls[prefix .. name]
            list[#list + 1] = { ... }
            return original(...)
        end
    end
    for _, name in ipairs({ "Attach", "Detach", "SetValue", "SetLevel", "Ping", "ApplyPreset" }) do
        wrap(VCL.BarEffects, "", name)
    end
    for _, name in ipairs({ "Start", "Stop", "SetGate" }) do
        wrap(VCL.Glow, "Glow.", name)
    end
end

local function clear(calls)
    for _, list in pairs(calls) do
        for i = #list, 1, -1 do
            list[i] = nil
        end
    end
end

-- The calls in `list` whose first argument is `first`.
local function callsOn(list, first)
    local out = {}
    for _, call in ipairs(list) do
        if call[1] == first then
            out[#out + 1] = call
        end
    end
    return out
end

local function textOf(widget)
    return widget:GetProp("text")
end

describe("the Motion page's Bars stage", function()
    it("attaches every bar effect at once, each on its own labelled bar, at the Level", function()
        local calls = {}
        local session, _, VCL, page = bootStages({
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        local effects = VCL.BarEffects.Effects()
        assert.are.equal(14, #effects)
        assert.are.equal(#effects, #state.effectCells)
        local seen = {}
        for i, info in ipairs(effects) do
            local cell = state.effectCells[i]
            assert.are.equal(info.id, cell.id)
            assert.are.equal(info.label, textOf(cell.label))
            assert.is_nil(seen[cell.bar], "each effect has its own bar")
            seen[cell.bar] = true
            assert.are.equal(200, cell.bar:GetWidth())
            assert.are.equal(14, cell.bar:GetHeight())
            local attached = callsOn(calls.Attach, cell.bar)
            assert.are.equal(1, #attached, info.id)
            assert.are.equal(info.id, attached[1][2])
            assert.same({ level = 0.6 }, attached[1][3].source)
            assert.is_not_nil(cell.handle, info.id)
            assert.are.equal("", textOf(cell.reason))
            assert.are.equal(0.6, cell.bar:GetValue(), "the caller bar shows the level too")
        end
        assert.same({}, session:errors())
    end)

    it("applies every preset on its own labelled bar", function()
        local calls = {}
        local session, _, VCL, page = bootStages({
            media = true,
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local presets = VCL.BarEffects.Presets()
        assert.are.equal(7, #presets)
        for i, info in ipairs(presets) do
            local cell = page.state.presetCells[i]
            assert.are.equal(info.label, textOf(cell.label))
            local applied = callsOn(calls.ApplyPreset, cell.bar)
            assert.are.equal(1, #applied, info.id)
            assert.are.equal(info.id, applied[1][2])
            assert.same({ level = 0.6 }, applied[1][3].source)
            assert.are.equal("", textOf(cell.reason), "the media AddOn is loaded")
        end
        assert.same({}, session:errors())
    end)

    it("Level drives SetValue and SetLevel on every effect and preset bar", function()
        local calls = {}
        local session, _, _, page = bootStages({
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        clear(calls)
        session:drag(state.levelSlider.vcl.native, 25)
        assert.are.equal("25", textOf(state.levelValue))
        local bars = {}
        for _, cell in ipairs(state.effectCells) do
            bars[#bars + 1] = cell.bar
        end
        for _, cell in ipairs(state.presetCells) do
            bars[#bars + 1] = cell.bar
        end
        assert.are.equal(21, #bars)
        for _, bar in ipairs(bars) do
            local set = callsOn(calls.SetValue, bar)
            assert.are.equal(1, #set)
            assert.are.equal(0.25, set[1][2])
            assert.are.equal(0, set[1][3])
            assert.are.equal(1, set[1][4])
            local levels = callsOn(calls.SetLevel, bar)
            assert.are.equal(1, #levels)
            assert.are.equal(0.25, levels[1][2])
            assert.are.equal(0.25, bar:GetValue())
        end
        assert.are.equal(21, #calls.SetValue, "only the effect and preset bars")
        assert.same({}, session:errors())
    end)

    it("Ping plays the one-shot effects of every effect and preset bar", function()
        local calls = {}
        local session, _, _, page = bootStages({
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        clear(calls)
        click(session, state.pingButton)
        assert.are.equal(21, #calls.Ping)
        for _, cell in ipairs(state.effectCells) do
            assert.are.equal(1, #callsOn(calls.Ping, cell.bar))
        end
        for _, cell in ipairs(state.presetCells) do
            assert.are.equal(1, #callsOn(calls.Ping, cell.bar))
        end
        assert.same({}, session:errors())
    end)

    it("Use my health attaches every bar again with the player's health and turns Level off", function()
        local calls = {}
        local session, _, _, page = bootStages({
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        clear(calls)
        click(session, state.healthSwitch)
        assert.is_true(state.levelSlider:IsDisabled())
        for _, cell in ipairs(state.effectCells) do
            local attached = callsOn(calls.Attach, cell.bar)
            assert.are.equal(1, #attached, cell.id)
            assert.same({ unit = "player" }, attached[1][3].source)
            assert.is_true(#callsOn(calls.Detach, cell.bar) >= 1, "detached first")
        end
        for _, cell in ipairs(state.presetCells) do
            local applied = callsOn(calls.ApplyPreset, cell.bar)
            assert.same({ unit = "player" }, applied[1][3].source)
        end
        assert.are.equal(0, #calls.SetLevel, "the level is the client's now")
        session:flush()

        clear(calls)
        click(session, state.healthSwitch)
        assert.is_false(state.levelSlider:IsDisabled())
        for _, cell in ipairs(state.effectCells) do
            assert.same({ level = 0.6 }, callsOn(calls.Attach, cell.bar)[1][3].source)
        end
        assert.are.equal(21, #calls.SetLevel)
        assert.same({}, session:errors())
    end)

    it("shows why an effect did not attach", function()
        local session, _, _, page = bootStages({
            spy = function(VCL)
                local attach = VCL.BarEffects.Attach
                VCL.BarEffects.Attach = function(bar, id, opts)
                    if id == "spectrum" then
                        return nil, "cap"
                    elseif id == "barber" then
                        return nil, "needs-media"
                    elseif id == "wake" then
                        return nil, "unknown"
                    end
                    return attach(bar, id, opts)
                end
            end,
        })
        local reasons = {}
        for _, cell in ipairs(page.state.effectCells) do
            reasons[cell.id] = textOf(cell.reason)
        end
        assert.are.equal("Not shown: too many effects are running", reasons.spectrum)
        assert.are.equal("Needs the media AddOn", reasons.barber)
        assert.are.equal("Not available in this version", reasons.wake)
        assert.are.equal("", reasons.current)
        assert.same({}, session:errors())
    end)

    it("shows why a preset is missing an effect the caps refused", function()
        local session, _, _, page = bootStages({
            media = true,
            spy = function(VCL)
                -- ApplyPreset returns fewer handles than the preset has effects when a cap
                -- refuses one: molten's second effect is refused here.
                local apply = VCL.BarEffects.ApplyPreset
                VCL.BarEffects.ApplyPreset = function(bar, id, opts)
                    local handles, reason = apply(bar, id, opts)
                    if id == "molten" and handles then
                        handles[#handles] = nil
                    end
                    return handles, reason
                end
            end,
        })
        local reasons = {}
        for _, cell in ipairs(page.state.presetCells) do
            reasons[cell.id] = textOf(cell.reason)
        end
        assert.are.equal("Not shown: too many effects are running", reasons.molten)
        assert.are.equal("", reasons.frost)
        assert.same({}, session:errors())
    end)

    it("without the media AddOn, presets say so and the texture gallery is empty", function()
        local session, _, _, page = bootStages()
        local state = page.state
        for _, cell in ipairs(state.presetCells) do
            assert.are.equal("Needs the media AddOn: shown on the plain texture", textOf(cell.reason), cell.id)
        end
        assert.are.equal(0, #state.stripCells)
        assert.are.equal("Needs the media AddOn", textOf(state.stripsMissing))
        assert.is_true(state.animateSwitch:IsDisabled())
        assert.same({}, session:errors())
    end)

    it("shows every bar texture as a strip with its LibSharedMedia name; Animate runs current", function()
        local calls = {}
        local session, _, VCL, page = bootStages({
            media = true,
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        local strips = VCL.TextureList("bar")
        assert.are.equal(18, #strips)
        assert.are.equal(#strips, #state.stripCells)
        local lsm = session.env.LibStub("LibSharedMedia-3.0")
        for i, info in ipairs(strips) do
            local cell = state.stripCells[i]
            assert.is_not_nil(info.lsmName, info.name)
            assert.are.equal(info.lsmName, textOf(cell.label))
            assert.is_not_nil(lsm:Fetch("statusbar", info.lsmName, true), "the name other AddOns see")
            assert.are.equal(0, #callsOn(calls.Attach, cell.bar), "still until Animate")
        end
        assert.is_nil(state.stripsMissing)
        assert.is_false(state.animateSwitch:IsDisabled())

        clear(calls)
        click(session, state.animateSwitch)
        for _, cell in ipairs(state.stripCells) do
            local attached = callsOn(calls.Attach, cell.bar)
            assert.are.equal(1, #attached)
            assert.are.equal("current", attached[1][2])
            assert.are.equal("", textOf(cell.reason))
        end
        clear(calls)
        click(session, state.animateSwitch)
        for _, cell in ipairs(state.stripCells) do
            assert.are.equal(0, #callsOn(calls.Attach, cell.bar))
            assert.are.equal(1, #callsOn(calls.Detach, cell.bar))
        end
        assert.same({}, session:errors())
    end)
end)

describe("the Motion page's Glows stage", function()
    it("starts every glow at once: icon glows on 40 px tiles, world glows on ground scenes", function()
        local calls = {}
        local session, _, VCL, page = bootStages({
            media = true,
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local effects = VCL.Glow.Effects()
        assert.are.equal(17, #effects)
        local cells = page.state.glowCells
        assert.are.equal(#effects, #cells)
        local world = {}
        for i, info in ipairs(effects) do
            local cell = cells[i]
            assert.are.equal(info.id, cell.id)
            assert.are.equal(info.label, textOf(cell.label))
            local started = callsOn(calls["Glow.Start"], cell.host)
            assert.are.equal(1, #started, info.id)
            assert.are.equal(info.id, started[1][2])
            local opts = started[1][3]
            assert.are.equal("VaultUI", opts.owner)
            assert.are.equal(1, opts.intensity)
            assert.are.equal(1, opts.speed)
            assert.is_true(opts.gate)
            assert.is_not_nil(cell.handle, info.id)
            assert.are.equal("", textOf(cell.reason))
            if info.group == "world" then
                world[#world + 1] = info.id
                assert.are.equal(160, cell.scene:GetWidth())
                assert.are.equal(90, cell.scene:GetHeight())
                assert.are.equal(cell.scene, cell.host:GetParent())
            else
                assert.are.equal(40, cell.host:GetWidth())
                assert.are.equal(40, cell.host:GetHeight())
            end
        end
        table.sort(world)
        assert.same({ "candle", "firefly", "ground-rings", "light-pillar", "rune-circle", "whirl" }, world)
        assert.same({}, session:errors())
    end)

    -- The glow fix of 2026-12-19: Flash plays once by default, so its preview would show once and
    -- then stay dark. The page asks every glow to replay every 1.5 seconds (the library uses it for
    -- Flash only), on the first start and on every restart.
    it("passes replay = 1.5 to every glow it starts, so the Flash preview repeats", function()
        local calls = {}
        local session, _, _, page = bootStages({
            media = true,
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local flash
        for _, call in ipairs(calls["Glow.Start"]) do
            assert.are.equal(1.5, call[3].replay, call[2])
            if call[2] == "flash" then
                flash = call
            end
        end
        assert.is_not_nil(flash, "the Flash preview started")
        clear(calls)
        page.spec.refresh(page)
        assert.is_true(#calls["Glow.Start"] > 0, "a refresh starts the glows again")
        for _, call in ipairs(calls["Glow.Start"]) do
            assert.are.equal(1.5, call[3].replay, call[2])
        end
        assert.same({}, session:errors())
    end)

    it("without the media AddOn, the media glows say why", function()
        local session, _, _, page = bootStages()
        local reasons = {}
        for _, cell in ipairs(page.state.glowCells) do
            reasons[cell.id] = textOf(cell.reason)
        end
        for _, id in ipairs({ "rune-circle", "whirl", "bloom", "candle" }) do
            assert.are.equal("Needs the media AddOn", reasons[id], id)
        end
        assert.are.equal("", reasons["border-glow"])
        assert.same({}, session:errors())
    end)

    it("Intensity and Speed start every glow again with the new values", function()
        local calls = {}
        local session, _, _, page = bootStages({
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        local running = 0
        for _, cell in ipairs(state.glowCells) do
            if cell.handle then
                running = running + 1
            end
        end
        clear(calls)
        session:drag(state.intensitySlider.vcl.native, 40)
        assert.are.equal(#state.glowCells, #calls["Glow.Stop"])
        assert.are.equal(#state.glowCells, #calls["Glow.Start"])
        for _, call in ipairs(calls["Glow.Start"]) do
            assert.are.equal(0.4, call[3].intensity)
        end
        clear(calls)
        session:drag(state.speedSlider.vcl.native, 2)
        assert.are.equal(#state.glowCells, #calls["Glow.Start"])
        for _, call in ipairs(calls["Glow.Start"]) do
            assert.are.equal(0.4, call[3].intensity)
            assert.are.equal(2, call[3].speed)
        end
        assert.is_true(running > 0)
        assert.same({}, session:errors())
    end)

    it("the Gate Switch calls SetGate with a plain boolean on every running glow", function()
        local calls = {}
        local session, _, _, page = bootStages({
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        clear(calls)
        click(session, state.gateSwitch)
        local running = 0
        for _, cell in ipairs(state.glowCells) do
            local gated = callsOn(calls["Glow.SetGate"], cell.host)
            if cell.handle then
                running = running + 1
                assert.are.equal(1, #gated, cell.id)
                assert.are.equal(cell.handle.key, gated[1][2])
                assert.is_false(gated[1][3])
            else
                assert.are.equal(0, #gated)
            end
        end
        assert.are.equal(running, #calls["Glow.SetGate"])
        -- A glow started again (a new intensity) keeps the gate.
        clear(calls)
        session:drag(state.intensitySlider.vcl.native, 50)
        assert.are.equal(#state.glowCells, #calls["Glow.Start"])
        for _, call in ipairs(calls["Glow.Start"]) do
            assert.is_false(call[3].gate)
        end
        clear(calls)
        click(session, state.gateSwitch)
        assert.are.equal(running, #calls["Glow.SetGate"])
        for _, call in ipairs(calls["Glow.SetGate"]) do
            assert.is_true(call[3])
        end
        assert.same({}, session:errors())
    end)
end)

describe("the Motion page's stages on hide and refresh", function()
    it("hide detaches every bar effect and stops every glow; showing again attaches them", function()
        local calls = {}
        local session, ns, _, page = bootStages({
            media = true,
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        local state = page.state
        click(session, state.animateSwitch)
        clear(calls)
        ns.Window.Close()
        local bars = {}
        for _, list in ipairs({ state.effectCells, state.presetCells, state.stripCells }) do
            for _, cell in ipairs(list) do
                bars[#bars + 1] = cell.bar
            end
        end
        assert.are.equal(14 + 7 + 18, #bars)
        for _, bar in ipairs(bars) do
            local detached = callsOn(calls.Detach, bar)
            assert.are.equal(1, #detached)
            assert.is_nil(detached[1][2], "every effect on the bar")
        end
        for _, cell in ipairs(state.glowCells) do
            local stopped = callsOn(calls["Glow.Stop"], cell.host)
            assert.are.equal(1, #stopped)
            assert.is_nil(stopped[1][2], "every glow on the host")
        end
        assert.are.equal(0, #calls.Attach)
        assert.are.equal(0, #calls["Glow.Start"])

        -- Opening again attaches everything again, with the Animate choice kept.
        clear(calls)
        ns.Window.Open("motion")
        assert.are.equal(14 + 18, #calls.Attach)
        assert.are.equal(7, #calls.ApplyPreset)
        assert.are.equal(17, #calls["Glow.Start"])
        assert.same({}, session:errors())
    end)

    it("reduced motion starts every glow again, so each shows still", function()
        local calls = {}
        local session, _, _, page = bootStages({
            spy = function(VCL)
                spyEffects(VCL, calls)
            end,
        })
        clear(calls)
        click(session, page.state.switch)
        assert.are.equal(#page.state.glowCells, #calls["Glow.Start"])
        assert.are.equal(14, #calls.Attach)
        assert.same({}, session:errors())
    end)
end)

describe("the Motion page's bar texture names", function()
    it("labels each strip with the name it is registered under, and says when it has none", function()
        local session, _, _, page = bootStages({
            media = true,
            spy = function(VCL)
                local list = VCL.TextureList
                VCL.TextureList = function(kind)
                    local out = list(kind)
                    if kind == "bar" then
                        out[1].lsmName = "Somebody's Name"
                        out[2].lsmName = nil
                    end
                    return out
                end
            end,
        })
        local cells = page.state.stripCells
        assert.are.equal("Somebody's Name", textOf(cells[1].label))
        assert.are.equal("", textOf(cells[1].reason))
        assert.are.equal("Not in other AddOns' lists until the game restarts", textOf(cells[2].reason))
        click(session, page.state.animateSwitch)
        assert.are.equal("Not in other AddOns' lists until the game restarts", textOf(cells[2].reason))
        assert.are.equal("", textOf(cells[3].reason))
        assert.same({}, session:errors())
    end)
end)

-- ADR-0056: the Reduce motion Switch follows the game's Motion Sickness setting until the player
-- sets it; "Follow the game" goes back to following.
describe("the Motion page and the game's Motion Sickness setting", function()
    local KEEP, REDUCE = "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement"
    local FOLLOWING = "Following the game's Motion Sickness setting."
    local PLAYER = "Animations end at once instead of playing."

    local function bootGame(sick)
        local session = Harness.new({ cvars = { [KEEP] = sick and "0" or "1", [REDUCE] = sick and "1" or "0" } })
        session:boot({ "VaultComponentsLib", "VaultUI" })
        local ns = session.ns.VaultUI
        ns.Window.Open("motion")
        return session, ns, session.env.LibStub("VaultComponentsLib-1.0"), ns.Window.Page("motion")
    end

    it("shows the game's value and says it follows the game, with no button", function()
        for _, sick in ipairs({ true, false }) do
            local session, _, VCL, page = bootGame(sick)
            assert.are.equal(sick, page.state.switch:GetChecked())
            assert.are.equal(sick, VCL.Animate.IsReducedMotion())
            assert.are.equal(FOLLOWING, page.state.switchCaption:GetProp("text"))
            assert.is_false(page.state.followButton:IsShown())
            assert.same({}, session:errors())
        end
    end)

    it("makes a Follow the game button, ghost and small, right of the caption", function()
        local session, _, _, page = bootGame(false)
        local button = page.state.followButton
        assert.are.equal("Follow the game", button.vcl.props.label)
        assert.are.equal("ghost", button.vcl.props.variant)
        assert.are.equal("sm", button.vcl.props.size)
        local point, relativeTo, relativePoint = button:GetPoint(1)
        assert.are.equal("LEFT", point)
        assert.are.equal(page.state.switchCaption, relativeTo)
        assert.are.equal("RIGHT", relativePoint)
        assert.same({}, session:errors())
    end)

    it("after a Switch click, the player's caption and the button show", function()
        local session, ns, VCL, page = bootGame(true)
        click(session, page.state.switch)
        assert.are.equal("player", ns.Modules.Style.ReducedMotionSource())
        assert.is_false(page.state.switch:GetChecked())
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.equal(PLAYER, page.state.switchCaption:GetProp("text"))
        assert.is_true(page.state.followButton:IsShown())
        -- The player's choice wins over the game's setting.
        session:setCVar(REDUCE, "1")
        assert.is_false(page.state.switch:GetChecked())
        assert.same({}, session:errors())
    end)

    it("Follow the game goes back to the game's value", function()
        local session, ns, VCL, page = bootGame(true)
        click(session, page.state.switch)
        click(session, page.state.followButton)
        assert.are.equal("game", ns.Modules.Style.ReducedMotionSource())
        assert.is_true(page.state.switch:GetChecked())
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.are.equal(FOLLOWING, page.state.switchCaption:GetProp("text"))
        assert.is_false(page.state.followButton:IsShown())
        assert.same({}, session:errors())
    end)

    it("a Motion Sickness change while the page is shown refreshes the Switch", function()
        local session, _, VCL, page = bootGame(false)
        session:setCVar(KEEP, "0")
        session:setCVar(REDUCE, "1")
        assert.is_true(page.state.switch:GetChecked())
        assert.is_true(VCL.Animate.IsReducedMotion())
        assert.are.equal(
            "Reduced motion is on: fades and color changes jump to their end; scale, slide and rotate are skipped.",
            page.state.reducedLine:GetProp("text")
        )
        session:setCVar(REDUCE, "0")
        assert.is_false(page.state.switch:GetChecked())
        assert.same({}, session:errors())
    end)

    it("while the Style module is off, shows what the library does, not the CVars", function()
        local session, ns, VCL, page = bootGame(false)
        ns.Modules.Style.handle:Disable("test")
        -- The player ticks Motion Sickness while the module is off: the library keeps its value.
        session:setCVar(KEEP, "0")
        session:setCVar(REDUCE, "1")
        ns.Window.Refresh()
        assert.is_false(VCL.Animate.IsReducedMotion())
        assert.are.equal(VCL.Animate.IsReducedMotion(), page.state.switch:GetChecked())
        assert.are.equal("", page.state.reducedLine:GetProp("text"))
        assert.same({}, session:errors())
    end)

    it("while the Style module is off, disables the Switch and hides the button", function()
        local session, ns, _, page = bootGame(true)
        click(session, page.state.switch)
        ns.Modules.Style.handle:Disable("test")
        ns.Window.Refresh()
        assert.is_true(page.state.switch:IsDisabled())
        assert.is_false(page.state.followButton:IsShown())
        assert.are.equal(
            "The Style module is turned off, so this setting cannot change.",
            page.state.switchCaption:GetProp("text")
        )
        assert.same({}, session:errors())
    end)
end)
