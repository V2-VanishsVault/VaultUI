-- The ScrollArea component (since contract 0.7): the gutter, the range, the thumb, the wheel, the
-- bar's drag, and the highlighted and pressed thumb fills. Since contract 0.8: scrollbar "hover".

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env
end

-- The color a token reference paints with the Base style's current tokens.
local function color(session, ref)
    local ns = session.ns.VaultComponentsLib
    local r, g, b, a = ns.Color.Resolve(ref, ns.Style.Tokens("Base"))
    return { r, g, b, a or 1 }
end

local function thumbFill(area)
    return area.vcl.thumbBox.fill._color
end

describe("ScrollArea", function()
    it("has its defaults: auto bar, a step of 40, a 12-unit gutter and no scroll", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        assert.are.equal(300, area:GetWidth())
        assert.are.equal(200, area:GetHeight())
        assert.are.equal(area.vcl.content, area:GetContent())
        assert.are.equal(area.vcl.content, area.vcl.scroll:GetScrollChild())
        assert.are.equal(288, area:GetContent():GetWidth())
        assert.are.equal(0, area:GetScroll())
        assert.are.equal(0, area:GetScrollRange())
        local _, _, _, x = area.vcl.scroll:GetPoint(2)
        assert.are.equal(-12, x)
        assert.are.equal(8, area.vcl.bar:GetWidth())
        assert.are.equal("VERTICAL", area.vcl.native:GetOrientation())
        assert.are.same({}, session:errors())
    end)

    it("makes the content as wide as the area with scrollbar never, and never shows a bar", function()
        local _, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200, scrollbar = "never" })
        assert.are.equal(300, area:GetContent():GetWidth())
        local _, _, _, x = area.vcl.scroll:GetPoint(2)
        assert.are.equal(0, x)
        area:SetContentHeight(1000)
        assert.is_false(area.vcl.bar:IsShown())
        assert.are.equal(800, area:GetScrollRange())
    end)

    it("shows no bar and a range of 0 for short content", function()
        local _, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:SetContentHeight(150)
        assert.are.equal(0, area:GetScrollRange())
        assert.is_false(area.vcl.bar:IsShown())
        -- The gutter stays, so the content does not re-wrap when the bar appears.
        assert.are.equal(288, area:GetContent():GetWidth())
    end)

    it("shows the bar for tall content, with the range and a thumb in proportion", function()
        local _, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:SetContentHeight(800)
        assert.is_true(area.vcl.bar:IsShown())
        assert.are.equal(600, area:GetScrollRange())
        assert.are.same({ 0, 600 }, { area.vcl.native:GetMinMaxValues() })
        -- 200 * 200 / 800 = 50.
        assert.are.equal(50, area.vcl.thumb:GetHeight())
        assert.are.equal(6, area.vcl.thumb:GetWidth())
        assert.are.equal(50, area.vcl.thumbTexture:GetHeight())
        assert.are.equal(8, area.vcl.thumbTexture:GetWidth())
        -- Very tall content: never shorter than 24.
        area:SetContentHeight(100000)
        assert.are.equal(24, area.vcl.thumb:GetHeight())
        -- Short again: the bar hides and the scroll is clamped to the new range.
        area:SetScroll(500)
        area:SetContentHeight(250)
        assert.are.equal(50, area:GetScrollRange())
        assert.are.equal(50, area:GetScroll())
        area:SetContentHeight(100)
        assert.is_false(area.vcl.bar:IsShown())
        assert.are.equal(0, area:GetScroll())
    end)

    it("updates when the game reports a new scroll range", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:GetContent():SetHeight(500)
        session:script(area.vcl.scroll, "OnScrollRangeChanged", 0, 300)
        assert.are.equal(300, area:GetScrollRange())
        assert.is_true(area.vcl.bar:IsShown())
    end)

    it("scrolls by scrollStep per wheel notch and stops at both ends", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:SetContentHeight(300)
        session:script(area.vcl.scroll, "OnMouseWheel", -1)
        assert.are.equal(40, area:GetScroll())
        assert.are.equal(40, area.vcl.native:GetValue())
        session:script(area.vcl.scroll, "OnMouseWheel", -1)
        session:script(area.vcl.scroll, "OnMouseWheel", -1)
        assert.are.equal(100, area:GetScroll())
        session:script(area.vcl.scroll, "OnMouseWheel", 1)
        assert.are.equal(60, area:GetScroll())
        session:script(area.vcl.scroll, "OnMouseWheel", 5)
        assert.are.equal(0, area:GetScroll())

        local custom = VCL.ScrollArea(env.UIParent, { width = 300, height = 200, scrollStep = 15 })
        custom:SetContentHeight(1000)
        session:script(custom.vcl.scroll, "OnMouseWheel", -2)
        assert.are.equal(30, custom:GetScroll())
    end)

    it("clamps SetScroll, and ScrollToTop goes back to 0", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:SetContentHeight(500)
        area:SetScroll(120)
        assert.are.equal(120, area:GetScroll())
        assert.are.equal(120, area.vcl.native:GetValue())
        area:SetScroll(9999)
        assert.are.equal(300, area:GetScroll())
        area:SetScroll(-50)
        assert.are.equal(0, area:GetScroll())
        -- Wrong values are reported and change nothing.
        area:SetScroll("down")
        area:SetContentHeight(1 / 0)
        area:SetContentHeight("tall")
        assert.are.equal(3, #session:errors())
        assert.are.equal(300, area:GetScrollRange())
        area:SetScroll(200)
        area:ScrollToTop()
        assert.are.equal(0, area:GetScroll())
        assert.are.equal(0, area.vcl.native:GetValue())
    end)

    it("scrolls when the player drags the bar", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:SetContentHeight(600)
        session:drag(area.vcl.native, 250)
        assert.are.equal(250, area:GetScroll())
        session:drag(area.vcl.native, 9999)
        assert.are.equal(400, area:GetScroll())
    end)

    it("anchors the thumb frame to the invisible native thumb texture", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        local texture = area.vcl.native:GetThumbTexture()
        assert.are.equal(area.vcl.thumbTexture, texture)
        assert.are.equal(session.ns.VaultComponentsLib.Textures.Path("white"), texture:GetTexture())
        assert.are.equal(0, select(4, texture:GetVertexColor()))
        local point, relativeTo, relativePoint = area.vcl.thumb:GetPoint(1)
        assert.are.same({ "CENTER", texture, "CENTER" }, { point, relativeTo, relativePoint })
    end)

    it("fills the thumb for highlighted and pressed, and back", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:SetContentHeight(600)
        local native = area.vcl.native
        assert.are.same(color(session, "$border"), thumbFill(area))
        session:script(native, "OnEnter")
        assert.is_true(area:HasState("highlighted"))
        assert.are.same(color(session, "$muted-foreground"), thumbFill(area))
        session:script(native, "OnMouseDown")
        assert.is_true(area:HasState("pressed"))
        assert.are.same(color(session, "$foreground"), thumbFill(area))
        session:script(native, "OnMouseUp")
        assert.is_false(area:HasState("pressed"))
        assert.are.same(color(session, "$muted-foreground"), thumbFill(area))
        session:script(native, "OnLeave")
        assert.is_false(area:HasState("highlighted"))
        assert.are.same(color(session, "$border"), thumbFill(area))
    end)

    it("resolves the Base recipe", function()
        local _, VCL = boot()
        local parts = VCL.ResolveStyle("Base", "ScrollArea", {}).parts
        assert.are.same(
            { "transparent", "transparent", "$border", "full", true },
            { parts.root.bg, parts.scrollbar.bg, parts.thumb.bg, parts.thumb.radius, parts.thumb.mask }
        )
        local pressed = VCL.ResolveStyle("Base", "ScrollArea", {}, { highlighted = true, pressed = true })
        assert.are.equal("$foreground", pressed.parts.thumb.bg)
    end)

    it("shows forced states without changing its real states", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, {
            width = 300,
            height = 200,
            forceStates = { pressed = true },
        })
        assert.are.same(color(session, "$foreground"), thumbFill(area))
        assert.is_false(area:HasState("pressed"))
        area:SetProps({ forceStates = { highlighted = true } })
        assert.are.same(color(session, "$muted-foreground"), thumbFill(area))
        assert.are.same({}, session:errors())
    end)

    it("repaints the thumb after VCL.SetMode", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        local before = color(session, "$border")
        VCL.SetMode(VCL.GetMode() == "dark" and "light" or "dark")
        session:flush()
        local after = color(session, "$border")
        assert.are_not.same(before, after)
        assert.are.same(after, thumbFill(area))
    end)

    it("follows SetProps for size and scrollbar, and reports wrong values", function()
        local session, VCL, env = boot()
        local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200 })
        area:SetContentHeight(500)
        area:SetProps({ height = 400 })
        assert.are.equal(100, area:GetScrollRange())
        area:SetProps({ scrollbar = "never" })
        assert.are.equal(300, area:GetContent():GetWidth())
        assert.is_false(area.vcl.bar:IsShown())
        area:SetProps({ scrollbar = "sometimes", scrollStep = -3 })
        assert.are.equal(2, #session:errors())
        -- Falls back to auto and the default step.
        assert.are.equal(288, area:GetContent():GetWidth())
        session:script(area.vcl.scroll, "OnMouseWheel", -1)
        assert.are.equal(40, area:GetScroll())
    end)
    describe('scrollbar "hover" (since contract 0.8)', function()
        -- A tall hover area: the bar is laid out (shown, the gutter kept) but invisible.
        local function hoverArea(env, VCL, extra)
            local props = { width = 300, height = 200, scrollbar = "hover" }
            for k, v in pairs(extra or {}) do
                props[k] = v
            end
            local area = VCL.ScrollArea(env.UIParent, props)
            area:SetContentHeight(800)
            return area
        end

        -- Ends the running fade, as the game does when its duration has passed.
        local function finishFade(area)
            local group = area.vcl.barFade
            if group and group:IsPlaying() then
                group:Finish()
            end
        end

        it("keeps the gutter and lays the bar out, invisible and not taking the mouse", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            assert.are.equal(288, area:GetContent():GetWidth())
            local _, _, _, x = area.vcl.scroll:GetPoint(2)
            assert.are.equal(-12, x)
            assert.is_true(area.vcl.bar:IsShown())
            assert.are.equal(0, area.vcl.barLayer:GetAlpha())
            assert.is_false(area.vcl.native:IsMouseEnabled())
            assert.is_false(area.vcl.revealed)
            assert.are.same({}, session:errors())
        end)

        it("fades the bar in when the pointer enters the area, and takes the mouse", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            area._mouseOver = true
            session:script(area, "OnEnter")
            assert.is_true(area.vcl.revealed)
            assert.is_true(area.vcl.native:IsMouseEnabled())
            local group = area.vcl.barFade
            assert.is_true(group:IsPlaying())
            local fade = group:GetAnimations()
            assert.are.same({ 0, 1 }, { fade._from, fade._to })
            finishFade(area)
            assert.are.equal(1, area.vcl.barLayer:GetAlpha())
        end)

        it("stays while the pointer is over a child, and fades out about 0.6 s after it leaves", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            area._mouseOver = true
            session:script(area, "OnEnter")
            finishFade(area)
            -- A child (a list trigger) takes the pointer: the area gets OnLeave, but the pointer is
            -- still inside its rectangle.
            session:script(area, "OnLeave")
            session.world.now = session.world.now + 5
            session:flush()
            assert.is_true(area.vcl.revealed)
            assert.are.equal(1, area.vcl.barLayer:GetAlpha())
            -- The pointer leaves: nothing changes before the delay ...
            area._mouseOver = false
            session:flush()
            session.world.now = session.world.now + 0.3
            session:flush()
            assert.is_true(area.vcl.revealed)
            -- ... then it fades out and lets go of the mouse.
            session.world.now = session.world.now + 0.4
            session:flush()
            assert.is_false(area.vcl.revealed)
            assert.is_false(area.vcl.native:IsMouseEnabled())
            local fade = area.vcl.barFade:GetAnimations()
            assert.are.same({ 1, 0 }, { fade._from, fade._to })
            finishFade(area)
            assert.are.equal(0, area.vcl.barLayer:GetAlpha())
            -- The poll stopped with the bar hidden.
            assert.are.equal(nil, area.vcl.poll)
        end)

        it("cancels the fade out when the pointer comes back before the delay", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            area._mouseOver = true
            session:script(area, "OnEnter")
            area._mouseOver = false
            session:flush()
            session.world.now = session.world.now + 0.4
            area._mouseOver = true
            session:flush()
            session.world.now = session.world.now + 0.4
            area._mouseOver = false
            session:flush()
            assert.is_true(area.vcl.revealed)
            session.world.now = session.world.now + 0.7
            session:flush()
            assert.is_false(area.vcl.revealed)
        end)

        it("stays while the thumb is dragged with the pointer outside the area", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            area._mouseOver = true
            session:script(area, "OnEnter")
            session:script(area.vcl.native, "OnMouseDown")
            area._mouseOver = false
            session.world.now = session.world.now + 2
            session:flush()
            assert.is_true(area.vcl.revealed)
            session:script(area.vcl.native, "OnMouseUp")
            session:flush()
            session.world.now = session.world.now + 0.7
            session:flush()
            assert.is_false(area.vcl.revealed)
        end)

        it("shows the bar when the wheel scrolls, then hides it once the pointer is away", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            session:script(area.vcl.scroll, "OnMouseWheel", -1)
            assert.are.equal(40, area:GetScroll())
            assert.is_true(area.vcl.revealed)
            session:flush()
            session.world.now = session.world.now + 0.7
            session:flush()
            assert.is_false(area.vcl.revealed)
            -- The wheel over the bar's gutter shows it too.
            session:script(area.vcl.native, "OnMouseWheel", -1)
            assert.is_true(area.vcl.revealed)
        end)

        it("shows the bar when the pointer enters the scroll frame or the bar", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            session:script(area.vcl.scroll, "OnEnter")
            assert.is_true(area.vcl.revealed)
            local other = hoverArea(env, VCL)
            session:script(other.vcl.native, "OnEnter")
            assert.is_true(other.vcl.revealed)
            assert.is_true(other:HasState("highlighted"))
        end)

        it("does not show the bar for short content", function()
            local session, VCL, env = boot()
            local area = VCL.ScrollArea(env.UIParent, { width = 300, height = 200, scrollbar = "hover" })
            area:SetContentHeight(150)
            area._mouseOver = true
            session:script(area, "OnEnter")
            session:script(area.vcl.scroll, "OnMouseWheel", -1)
            assert.is_false(area.vcl.bar:IsShown())
            assert.is_false(area.vcl.revealed)
            assert.are.equal(nil, area.vcl.poll)
            -- Shown, then short again: hidden at once.
            area:SetContentHeight(800)
            session:script(area, "OnEnter")
            assert.is_true(area.vcl.revealed)
            area:SetContentHeight(100)
            assert.is_false(area.vcl.bar:IsShown())
            assert.is_false(area.vcl.revealed)
            assert.are.equal(0, area.vcl.barLayer:GetAlpha())
            assert.are.equal(nil, area.vcl.poll)
        end)

        it("shows and hides at once under reduced motion", function()
            local session, VCL, env = boot()
            VCL.Animate.SetReducedMotion(true)
            local area = hoverArea(env, VCL)
            area._mouseOver = true
            session:script(area, "OnEnter")
            assert.are.equal(1, area.vcl.barLayer:GetAlpha())
            area._mouseOver = false
            session:flush()
            session.world.now = session.world.now + 0.7
            session:flush()
            assert.is_false(area.vcl.revealed)
            assert.are.equal(0, area.vcl.barLayer:GetAlpha())
            VCL.Animate.SetReducedMotion(false)
        end)

        it("hides at once and stops polling when the area hides", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            area._mouseOver = true
            session:script(area, "OnEnter")
            finishFade(area)
            area:Hide()
            assert.is_false(area.vcl.revealed)
            assert.are.equal(0, area.vcl.barLayer:GetAlpha())
            assert.are.equal(nil, area.vcl.poll)
            session:flush()
            assert.are.same({}, session:errors())
        end)

        it("counts a secret IsMouseOver as over, and keeps the bar", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            session:script(area, "OnEnter")
            area.IsMouseOver = function()
                return Harness.secret(false)
            end
            session.world.now = session.world.now + 2
            session:flush()
            assert.is_true(area.vcl.revealed)
        end)

        it("switches between hover and auto with SetProps", function()
            local session, VCL, env = boot()
            local area = hoverArea(env, VCL)
            area._mouseOver = true
            session:script(area, "OnEnter")
            area:SetProps({ scrollbar = "auto" })
            assert.are.equal(1, area.vcl.barLayer:GetAlpha())
            assert.is_true(area.vcl.native:IsMouseEnabled())
            assert.are.equal(nil, area.vcl.poll)
            -- auto ignores the pointer.
            area._mouseOver = false
            session:script(area, "OnLeave")
            session.world.now = session.world.now + 2
            session:flush()
            assert.are.equal(1, area.vcl.barLayer:GetAlpha())
            area:SetProps({ scrollbar = "hover" })
            assert.are.equal(0, area.vcl.barLayer:GetAlpha())
            assert.is_false(area.vcl.native:IsMouseEnabled())
            assert.are.equal(288, area:GetContent():GetWidth())
            assert.are.same({}, session:errors())
        end)
    end)
end)
