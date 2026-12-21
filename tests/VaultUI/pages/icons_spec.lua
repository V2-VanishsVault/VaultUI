-- The Icons developer page (Pages/Icons.lua; docs/plan/settings-minimap-icons.md section 3.5,
-- ADR-0090): the set Select, the size Tabs and the mono tint, a grid of every icon of the chosen
-- set with its key, the registered sets, and what it says with VaultUI Media off.

local MONO, COLOR = "vault-mono", "vault-color"

local function boot(opts)
    opts = opts or {}
    local session = Harness.new({ saved = { VaultUIDB = { schema = 1, global = { developerMode = true } } } })
    local addons = { "VaultComponentsLib", "VaultUI" }
    if opts.media ~= false then
        addons = { "VaultComponentsLib", "VaultUI_Media", "VaultUI" }
    end
    session:boot(addons)
    local VCL = session.env.LibStub("VaultComponentsLib-1.0")
    local ns = session.ns.VaultUI
    local calls = {}
    if opts.spy ~= false then
        local apply = VCL.IconSets.Apply
        VCL.IconSets.Apply = function(target, ref, o)
            calls[#calls + 1] = { target = target, ref = ref, opts = o }
            return apply(target, ref, o)
        end
    end
    return session, ns, VCL, calls
end

local function openIcons(ns)
    ns.Window.Open("icons")
    return ns.Window.Page("icons")
end

local function click(session, widget)
    session:script(widget, "OnClick", "LeftButton")
end

local function trigger(tabs, value)
    for _, t in ipairs(tabs.vcl.triggers) do
        if t:IsShown() and t.vcl.item and t.vcl.item.value == value then
            return t
        end
    end
    error("no tab " .. tostring(value))
end

local function item(select, value)
    for _, r in ipairs(select.vcl.items) do
        if r.vcl.item.value == value then
            return r
        end
    end
    return nil
end

local function cellOf(picker, name)
    for _, cell in ipairs(picker.vcl.cells) do
        if cell.vclName == name then
            return cell
        end
    end
    error("no cell " .. name)
end

local function keys(page)
    local out = {}
    for i, tile in ipairs(page.state.shown) do
        out[i] = tile.key:GetText()
    end
    return out
end

-- The Apply calls since `from`, by ref.
local function appliedSince(calls, from)
    local out = {}
    for i = from + 1, #calls do
        out[calls[i].ref] = calls[i]
    end
    return out
end

local function count(map)
    local n = 0
    for _ in pairs(map) do
        n = n + 1
    end
    return n
end

describe("Icons page", function()
    it("is a developer page at order 168, after Animation and before Testing, with two sections", function()
        local session, ns = boot()
        local spec
        for _, s in ipairs(ns.Window.Pages()) do
            if s.id == "icons" then
                spec = s
            end
        end
        assert.is_not_nil(spec)
        assert.are.equal("Icons", spec.title)
        assert.are.equal("developer", spec.group)
        assert.are.equal(168, spec.order)
        assert.are.equal(116, spec.controlsHeight)
        assert.same({ { id = "icons", title = "Icons" }, { id = "sets", title = "Icon sets" } }, spec.sections)
        local ids = {}
        for i, s in ipairs(ns.Window.Pages()) do
            ids[s.id] = i
        end
        assert.is_true(ids.animation < ids.icons and ids.icons < ids.testing)
        assert.same({}, session:errors())
    end)

    it("is refused while developer mode is off", function()
        local session, ns = boot()
        ns.Window.SetDeveloperMode(false)
        ns.Window.Open("icons")
        assert.are.equal("about", ns.Window.Current())
        assert.same({}, session:errors())
    end)

    it("shows every icon of vault-mono by default, with its key, at 32 units in $foreground", function()
        local session, ns, VCL, calls = boot()
        local page = openIcons(ns)
        local s = page.state
        assert.are.equal(MONO, s.setId)
        assert.are.equal(MONO, s.setSelect:GetValue())
        assert.same(VCL.IconSets.Names(MONO), keys(page))
        assert.are.equal(20, #s.shown)
        local applied = appliedSince(calls, 0)
        for _, tile in ipairs(s.shown) do
            local call = applied[MONO .. ":" .. tile.key:GetText()]
            assert.is_not_nil(call, tile.key:GetText())
            assert.are.equal(tile.icon, call.target)
            assert.are.equal(32, call.opts.size)
            assert.are.equal("$foreground", call.opts.color)
            assert.is_true(tile.drawn, tile.key:GetText())
            assert.are.equal(32, tile.icon:GetWidth())
        end
        assert.are.equal(
            "Vault Mono: 20 icons, one white layer each, tinted with the color you choose.",
            s.iconsCaption:GetText()
        )
        assert.are.equal("mono, 20 icons", s.summary:GetText())
        assert.is_false(s.tintPicker:IsDisabled())
        assert.is_true(s.foregroundButton:IsDisabled())
        assert.same({}, session:errors())
    end)

    it("lists every registered set in the Select and in the Icon sets section", function()
        local session, ns = boot()
        local s = openIcons(ns).state
        local options = s.setSelect:GetOptions()
        assert.are.equal(2, #options)
        assert.are.equal(COLOR, options[1].value)
        assert.are.equal("Vault Color", options[1].label)
        assert.are.equal(MONO, options[2].value)
        assert.are.equal("Vault Mono", options[2].label)
        assert.same({
            "Vault Color (vault-color): color, 20 icons, 32, 64 px files",
            "Vault Mono (vault-mono): mono, 20 icons, 32, 64 px files",
        }, s.setTexts)
        assert.is_not_nil(ns.WindowKit.SectionFrame(openIcons(ns).content, "icons"))
        assert.is_not_nil(ns.WindowKit.SectionFrame(openIcons(ns).content, "sets"))
        assert.same({}, session:errors())
    end)

    it("the size Tabs redraw every icon at the chosen size", function()
        local session, ns, _, calls = boot()
        local page = openIcons(ns)
        local s = page.state
        local items = {}
        for i, it in ipairs(s.sizeTabs:GetProp("items")) do
            items[i] = it.value
        end
        assert.same({ "16", "24", "32", "48", "64" }, items)
        for _, size in ipairs({ 64, 16 }) do
            local from = #calls
            click(session, trigger(s.sizeTabs, tostring(size)))
            local applied = appliedSince(calls, from)
            assert.are.equal(20, count(applied))
            for _, call in pairs(applied) do
                assert.are.equal(size, call.opts.size)
            end
            assert.are.equal(size, s.shown[1].icon:GetWidth())
        end
        assert.same({}, session:errors())
    end)

    it("tints a mono set with the picked family's step 50; Foreground goes back", function()
        local session, ns, _, calls = boot()
        local s = openIcons(ns).state
        local from = #calls
        click(session, cellOf(s.tintPicker, "amber"))
        assert.are.equal("amber", s.tintPicker:GetSelected())
        assert.is_false(s.foregroundButton:IsDisabled())
        for _, call in pairs(appliedSince(calls, from)) do
            assert.are.equal("amber-50", call.opts.color)
        end
        from = #calls
        click(session, s.foregroundButton)
        assert.is_nil(s.tintPicker:GetSelected())
        assert.is_true(s.foregroundButton:IsDisabled())
        for _, call in pairs(appliedSince(calls, from)) do
            assert.are.equal("$foreground", call.opts.color)
        end
        assert.same({}, session:errors())
    end)

    it("picking the color set draws its icons in their own colors, with the tint off", function()
        local session, ns, VCL, calls = boot()
        local page = openIcons(ns)
        local s = page.state
        click(session, cellOf(s.tintPicker, "amber"))
        click(session, s.setSelect)
        local row = item(s.setSelect, COLOR)
        assert.is_not_nil(row)
        local from = #calls
        click(session, row)
        assert.are.equal(COLOR, s.setId)
        assert.are.equal(COLOR, s.setSelect:GetValue())
        assert.same(VCL.IconSets.Names(COLOR), keys(page))
        local applied = appliedSince(calls, from)
        assert.are.equal(20, count(applied))
        for ref, call in pairs(applied) do
            assert.are.equal(COLOR, string.match(ref, "^([^:]+):"))
            assert.is_nil(call.opts.color)
        end
        assert.is_true(s.tintPicker:IsDisabled())
        assert.is_true(s.foregroundButton:IsDisabled())
        assert.are.equal("color, 20 icons", s.summary:GetText())
        assert.are.equal(
            "Vault Color: 20 icons, each a white base with highlight and shade layers, colored by its recipe. "
                .. "The tint does not apply.",
            s.iconsCaption:GetText()
        )
        -- The color icons paint several layers on their frame.
        assert.is_true(s.shown[1].drawn)
        assert.same({}, session:errors())
    end)

    it("with VaultUI Media off says where the sets come from and shows no icons", function()
        local session, ns = boot({ media = false })
        local page = openIcons(ns)
        local s = page.state
        local NO_SETS = "No icon set is loaded. The sets come from VaultUI Media: turn it on and reload."
        assert.is_nil(s.setId)
        assert.are.equal(NO_SETS, s.iconsCaption:GetText())
        assert.are.equal(NO_SETS, s.setsCaption:GetText())
        assert.are.equal(0, #s.shown)
        assert.same({}, s.setTexts)
        assert.is_true(s.setSelect:IsDisabled())
        assert.is_true(s.sizeTabs:IsDisabled())
        assert.is_true(s.tintPicker:IsDisabled())
        assert.are.equal("", s.summary:GetText())
        assert.same({}, session:errors())
    end)

    it("with a VaultComponentsLib that has no icon-set registry says the library is too old", function()
        local session, ns, VCL = boot({ media = false })
        VCL.IconSets = nil
        local page = openIcons(ns)
        local s = page.state
        local NO_REGISTRY = "This VaultComponentsLib has no icon-set registry (it needs contract 0.9). "
            .. "Update VaultComponentsLib and reload."
        assert.is_nil(s.setId)
        assert.are.equal(NO_REGISTRY, s.iconsCaption:GetText())
        assert.are.equal(NO_REGISTRY, s.setsCaption:GetText())
        assert.are.equal(0, #s.shown)
        assert.same({}, session:errors())
    end)

    it("refresh lists a set added later and creates no frames once the lists have been as long", function()
        local session, ns, VCL = boot({ media = false })
        local page = openIcons(ns)
        local s = page.state
        assert.is_true(VCL.IconSets.Add({
            id = "spec-set",
            name = "Spec Set",
            style = "mono",
            contract = "0.9",
            folder = "Interface\\AddOns\\Spec",
            sizes = { 32 },
            icons = { one = { layers = { base = "one" } }, two = { layers = { base = "two" } } },
        }))
        ns.Window.Refresh()
        assert.are.equal("spec-set", s.setId)
        assert.same({ "one", "two" }, keys(page))
        assert.same({ "Spec Set (spec-set): mono, 2 icons, 32 px files" }, s.setTexts)
        assert.is_false(s.setSelect:IsDisabled())

        local tiles = { s.shown[1], s.shown[2] }
        -- The first pick starts the selection glow, which builds its own frames: pick before counting.
        click(session, cellOf(s.tintPicker, "azure"))
        local frames = #session.world.frames
        ns.Window.Refresh()
        click(session, cellOf(s.tintPicker, "amber"))
        assert.are.equal(frames, #session.world.frames)
        -- The same two pooled tiles (the pool hands them back in either order).
        local reused = { [s.shown[1]] = true, [s.shown[2]] = true }
        assert.is_true(reused[tiles[1]] and reused[tiles[2]])
        assert.same({}, session:errors())
    end)

    it("Refresh (a mode, accent or style change) draws every icon again", function()
        local session, ns, _, calls = boot()
        openIcons(ns)
        local from = #calls
        ns.Window.Refresh()
        assert.are.equal(20, count(appliedSince(calls, from)))
        assert.same({}, session:errors())
    end)

    it("hide stops the tint picker's selection glow", function()
        local session, ns = boot()
        local s = openIcons(ns).state
        click(session, cellOf(s.tintPicker, "amber"))
        local stopped = 0
        local stop = s.tintPicker.StopGlow
        s.tintPicker.StopGlow = function(self)
            stopped = stopped + 1
            return stop(self)
        end
        ns.Window.ShowPage("about")
        assert.are.equal(1, stopped)
        assert.same({}, session:errors())
    end)
end)
