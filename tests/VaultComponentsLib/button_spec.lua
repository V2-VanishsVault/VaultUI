-- The Button component: the web look's recipe (since contract 0.8, ADR-0057), painting, states,
-- behaviour props and secret labels. The faces' motion (hover fade, press scale, ripple) is in
-- buttonface_spec.lua.

local function boot()
    local session = Harness.new():boot({ "VaultComponentsLib" })
    return session, session.env.LibStub("VaultComponentsLib-1.0"), session.env, session.ns.VaultComponentsLib
end

local function color(ns, widget, ref)
    local r, g, b, a = ns.Color.Resolve(ref, ns.Widget.Resolve(widget).tokens)
    return { r, g, b, a }
end

local GRADIENT = { "default", "secondary", "tertiary", "success", "info", "warning", "destructive" }
local TONE = {
    default = "primary",
    secondary = "secondary",
    tertiary = "tertiary",
    success = "success",
    info = "info",
    warning = "warning",
    destructive = "destructive",
}

describe("Button", function()
    it("paints the default gradient variant: frame, face, three face layers, label", function()
        local _, VCL, env, ns = boot()
        local button = VCL.Button(env.UIParent, { label = "Bags" })
        assert.are.equal(32, button:GetHeight())
        assert.are.equal(4 * 6 + 2 * 12, button:GetWidth())
        local box = button.vcl.box
        -- The outer fill is the frame's color; the inner fill the face.
        assert.are.same(color(ns, button, "$primary-edge"), box.fill._color)
        assert.are.same(color(ns, button, "$primary-face"), box.inner._color)
        assert.is_true(box.inner:IsShown())
        local want = { "face-c", "face-b", "face-a" }
        local tints = { "$primary-face-shade", "$primary", "$primary-face-glow" }
        for i = 1, 3 do
            local layer = box.layers[i]
            assert.are.equal(ns.Textures.Path(want[i]), layer._texture, want[i])
            assert.are.same(color(ns, button, tints[i]), layer._vertex, want[i])
            assert.is_true(layer:IsShown())
        end
        assert.are.same(
            { unpack(color(ns, button, "$primary-face-foreground"), 1, 3) },
            { unpack(button.vcl.label._textColor, 1, 3) }
        )
        -- The tone shadow is drawn.
        assert.is_true(box.shadow.TOP:IsShown())
    end)

    it("draws the warning face, hover face and shadow from warning-face-tone (amber-40), not the role", function()
        local session, VCL, env, ns = boot()
        for _, mode in ipairs({ "dark", "light" }) do
            VCL.SetMode(mode)
            local button = VCL.Button(env.UIParent, { label = "Careful", variant = "warning" })
            local tokens = ns.Widget.Resolve(button).tokens
            local r, g, b = VCL.Palette.Get("amber-40")
            local amber40 = { r, g, b, 1 }
            assert.are.same(amber40, color(ns, button, "$warning-face-tone"), mode)
            assert.are_not.same(amber40, color(ns, button, "$warning"), mode)
            -- face-b, the 22% stop, is the gradient color.
            assert.are.same(amber40, button.vcl.box.layers[2]._vertex, mode .. " face-b")
            -- face-hover-c, the hover face's 48% stop, too.
            local hover = button.vcl.face.hoverBox
            assert.are.same(amber40, hover.layers[1]._vertex, mode .. " face-hover-c")
            local shadow = VCL.ResolveStyle("Base", "Button", { variant = "warning" }).parts.root.shadow
            local sr, sg, sb, sa = ns.Color.Resolve(shadow.color, tokens)
            assert.are.same({ r, g, b, 0.15 }, { sr, sg, sb, sa }, mode .. " shadow")
        end
        assert.truthy(session)
    end)

    it("takes the border host prop and a parts border as its frame's width and color", function()
        local _, VCL, env, ns = boot()
        local plain = VCL.Button(env.UIParent, { label = "a" })
        local thin = VCL.Button(env.UIParent, { label = "b", border = "thin" })
        assert.is_true(thin.vcl.box.frameWidth < plain.vcl.box.frameWidth, "thin is narrower than DEFAULT")
        assert.are.same(color(ns, thin, "$primary-edge"), thin.vcl.box.fill._color)
        local red =
            VCL.Button(env.UIParent, { label = "c", parts = { root = { border = { color = "$destructive" } } } })
        assert.are.same(color(ns, red, "$destructive"), red.vcl.box.fill._color)
        assert.are.equal(plain.vcl.box.frameWidth, red.vcl.box.frameWidth)
        local icon = VCL.IconButton(env.UIParent, { icon = "x", label = "Close", border = "thin" })
        assert.are.equal(thin.vcl.box.frameWidth, icon.vcl.box.frameWidth)
    end)

    it("resolves every variant name, old and new, to its web-look recipe", function()
        local _, VCL, _, ns = boot()
        local function root(variant, states)
            return VCL.ResolveStyle("Base", "Button", { variant = variant }, states).parts.root
        end
        assert.are.equal(15, #ns.ButtonFace.VARIANTS)
        for _, name in ipairs(GRADIENT) do
            local t = "$" .. TONE[name]
            local r = root(name)
            assert.are.same({ t .. "-face", t .. "-face-foreground", t .. "-edge", "DEFAULT" }, {
                r.bg,
                r.fg,
                r.frame.color,
                r.frame.width,
            }, name)
            assert.are.equal(t .. "-face-tone/15", r.shadow.color, name)
            assert.are.same({ "lg", true, 0.98 }, { r.radius, r.mask, r.pressScale }, name)
        end
        local tints = {
            outline = "primary",
            ["outline-primary"] = "primary",
            ["outline-secondary"] = "secondary",
            ["outline-tertiary"] = "tertiary",
        }
        for name, tone in pairs(tints) do
            local t = "$" .. tone
            assert.are.same(
                { t .. "-tint", t .. "-tint-foreground", t .. "-tint-border" },
                { root(name).bg, root(name).fg, root(name).frame.color },
                name
            )
            assert.are.equal(t .. "-tint-hover", root(name, { hover = true }).bg, name)
            assert.are.equal(t .. "-tint-pressed", root(name, { pressed = true }).bg, name)
            assert.are.equal(t .. "-tint-pressed", root(name, { hover = true, pressed = true }).bg, name)
        end
        for _, name in ipairs({ "outline-neutral", "neutral" }) do
            assert.are.same(
                { "$field", "$foreground", "$outline-border" },
                { root(name).bg, root(name).fg, root(name).frame.color },
                name
            )
            assert.are.equal("$field-hover", root(name, { hover = true }).bg, name)
            assert.are.equal("$field-pressed", root(name, { pressed = true }).bg, name)
        end
        assert.are.same({ "transparent", "$foreground" }, { root("ghost").bg, root("ghost").fg })
        assert.is_nil(root("ghost").frame)
        assert.are.same(
            { "$ghost-hover", "$primary-tint-foreground" },
            { root("ghost", { hover = true }).bg, root("ghost", { hover = true }).fg }
        )
        assert.are.same(
            { "$ghost-pressed", "$primary-tint-foreground" },
            { root("ghost", { pressed = true }).bg, root("ghost", { pressed = true }).fg }
        )
        -- The web's link color is $primary; ours is moved to 4.5:1 so it reads on every page.
        assert.are.same({ "transparent", "$primary-tint-foreground" }, { root("link").bg, root("link").fg })
        assert.is_nil(root("link").frame)
        -- No variant uses the purple $accent any more.
        for _, name in ipairs(ns.ButtonFace.VARIANTS) do
            for _, states in ipairs({ {}, { hover = true }, { pressed = true } }) do
                local r = root(name, states)
                assert.are_not.equal("$accent", r.bg, name)
                assert.are_not.equal("$accent-pressed", r.bg, name)
                assert.are.equal(0.98, r.pressScale, name)
            end
        end
    end)

    it("gives only the gradient variants a hover face, a ripple and the pressed dim", function()
        local _, VCL, _, ns = boot()
        for _, name in ipairs(ns.ButtonFace.VARIANTS) do
            local rest = VCL.ResolveStyle("Base", "Button", { variant = name }).parts
            local pressed = VCL.ResolveStyle("Base", "Button", { variant = name }, { pressed = true }).parts
            local gradient = TONE[name] ~= nil
            if gradient then
                local t = "$" .. TONE[name]
                assert.are.equal(3, #rest.root.layers, name)
                assert.are.same({ "face-c", "face-b", "face-a" }, {
                    rest.root.layers[1].texture,
                    rest.root.layers[2].texture,
                    rest.root.layers[3].texture,
                }, name)
                local hf = rest.hoverFace
                -- No radius or mask of its own: Core/ButtonFace.lua paints it in the root's shape.
                assert.are.same({ nil, nil, false, t .. "-face-shade" }, {
                    hf.radius,
                    hf.mask,
                    hf.frame.color,
                    hf.bg,
                }, name)
                assert.are.same({ "face-hover-c", "face-hover-b", "face-hover-a" }, {
                    hf.layers[1].texture,
                    hf.layers[2].texture,
                    hf.layers[3].texture,
                }, name)
                assert.are.same({ t .. "-face-tone", t .. "-face-hover-mid", t .. "-face-hover-glow" }, {
                    hf.layers[1].color,
                    hf.layers[2].color,
                    hf.layers[3].color,
                }, name)
                assert.are.equal("$ripple", rest.ripple.color, name)
                assert.are.same(
                    { 0.9, 0.9, 0.9 },
                    { pressed.root.brightness, pressed.hoverFace.brightness, pressed.label.brightness },
                    name
                )
                -- Hover changes no fill: the hover face fades in instead.
                local hover = VCL.ResolveStyle("Base", "Button", { variant = name }, { hover = true }).parts
                assert.are.equal(rest.root.bg, hover.root.bg, name)
                assert.is_nil(rest.root.brightness, name)
            else
                assert.is_nil(rest.root.layers, name)
                assert.is_nil(rest.hoverFace, name)
                assert.is_nil(rest.ripple, name)
                assert.is_nil(pressed.root.brightness, name)
            end
        end
    end)

    it("sizes xs to xl with the label sizes pinned", function()
        local _, VCL, env = boot()
        local want = {
            xs = { 22, 10, "2" },
            sm = { 26, 10, "3" },
            md = { 32, 12, "4" },
            lg = { 38, 14, "6" },
            xl = { 44, 12, "6" },
        }
        for size, w in pairs(want) do
            local button = VCL.Button(env.UIParent, { label = "Bags", size = size })
            assert.are.equal(w[1], button:GetHeight(), size)
            assert.are.equal(w[2], select(2, button.vcl.label:GetFont()), size)
            local root = VCL.ResolveStyle("Base", "Button", { size = size }).parts.root
            assert.are.equal(w[3], root.paddingX, size)
        end
    end)

    it("sets the label's line spacing from the lineHeight paired with its font size", function()
        local _, VCL, env = boot()
        local md = VCL.Button(env.UIParent, { label = "Bags" })
        local lg = VCL.Button(env.UIParent, { label = "Bags", size = "lg" })
        local sm = VCL.Button(env.UIParent, { label = "Bags", size = "sm" })
        -- V2's line heights: base 12 * (1.5 - 1) = 6; lg 14.4 * (1.5 - 1) = 7.2 -> 7;
        -- sm 10 * (1.45 - 1) = 4.5 -> 5.
        assert.are.same({ 12, 6 }, { select(2, md.vcl.label:GetFont()), md.vcl.label:GetSpacing() })
        assert.are.same({ 14, 7 }, { select(2, lg.vcl.label:GetFont()), lg.vcl.label:GetSpacing() })
        assert.are.same({ 10, 5 }, { select(2, sm.vcl.label:GetFont()), sm.vcl.label:GetSpacing() })
    end)

    it("uses a part's own lineHeight, gives a numeric fontSize 0, and resets on repaint", function()
        local session, _, env = boot()
        local ns = session.ns.VaultComponentsLib
        local tokens = ns.Style.Tokens("Base")
        local fs = env.UIParent:CreateFontString(nil, "OVERLAY")
        ns.Paint.ApplyText(fs, { fontSize = "lg", lineHeight = "4xl" }, tokens)
        assert.are.equal(tokens.lineHeight["4xl"], fs:GetSpacing())
        ns.Paint.ApplyText(fs, { fontSize = 24, lineHeight = 3 }, tokens)
        assert.are.equal(3, fs:GetSpacing())
        ns.Paint.ApplyText(fs, { fontSize = 24 }, tokens)
        assert.are.equal(0, fs:GetSpacing())
        ns.Paint.ApplyText(fs, { fontSize = "lg" }, tokens)
        assert.are.equal(tokens.lineHeight.lg, fs:GetSpacing())
        -- A name the tokens lack resets the spacing instead of keeping the last paint's.
        ns.Paint.ApplyText(fs, { fontSize = "lg", lineHeight = "nope" }, tokens)
        assert.are.equal(0, fs:GetSpacing())
        -- No fontSize at all: base, WoW's body text size, with base's spacing.
        ns.Paint.ApplyText(fs, {}, tokens)
        assert.are.same({ 12, tokens.lineHeight.base }, { select(2, fs:GetFont()), fs:GetSpacing() })
    end)

    it("keeps the gradient face on hover, dims it when pressed, and undims on leave", function()
        local session, VCL, env, ns = boot()
        local button = VCL.Button(env.UIParent, { label = "Bags" })
        local box = button.vcl.box
        local face = color(ns, button, "$primary-face")
        session:script(button, "OnEnter")
        assert.is_true(button:HasState("hover"))
        assert.are.same(face, box.inner._color)
        session:script(button, "OnMouseDown", "LeftButton")
        local dim = { face[1] * 0.9, face[2] * 0.9, face[3] * 0.9, face[4] }
        assert.are.same(dim, box.inner._color)
        local fg = color(ns, button, "$primary-face-foreground")
        assert.are.same({ fg[1] * 0.9, fg[2] * 0.9, fg[3] * 0.9 }, { unpack(button.vcl.label._textColor, 1, 3) })
        session:script(button, "OnLeave")
        assert.is_false(button:HasState("hover"))
        assert.is_false(button:HasState("pressed"))
        assert.are.same(face, box.inner._color)
    end)

    it("changes outline, neutral and ghost fills on hover and press, with opaque roles", function()
        local session, VCL, env, ns = boot()
        local cases = {
            { "outline", "$primary-tint", "$primary-tint-hover", "$primary-tint-pressed", "inner" },
            { "neutral", "$field", "$field-hover", "$field-pressed", "inner" },
            { "ghost", "transparent", "$ghost-hover", "$ghost-pressed", "fill" },
        }
        for _, case in ipairs(cases) do
            local button = VCL.Button(env.UIParent, { label = "Bags", variant = case[1] })
            local target = button.vcl.box[case[5]]
            assert.are.same(color(ns, button, case[2]), target._color, case[1])
            session:script(button, "OnEnter")
            assert.are.same(color(ns, button, case[3]), target._color, case[1] .. " hover")
            session:script(button, "OnMouseDown")
            assert.are.same(color(ns, button, case[4]), target._color, case[1] .. " pressed")
            session:script(button, "OnLeave")
            assert.are.same(color(ns, button, case[2]), target._color, case[1] .. " leave")
        end
    end)

    it("keeps every variant's text readable in every state, for every family, in both modes", function()
        local _, VCL, _, ns = boot()
        local STATES = {
            {},
            { hover = true },
            { pressed = true },
            { hover = true, pressed = true },
            { focused = true },
        }
        local themes = {}
        for _, family in ipairs(VCL.Palette.Families()) do
            themes[#themes + 1] = { primary = family.name, highlight = family.name }
            themes[#themes + 1] = { surface = family.name }
        end
        for i, hex in ipairs({ "#ff0000", "#ffff00", "#00ff00", "#0000ff", "#ffffff", "#000000", "#808080" }) do
            local name = "seed" .. i
            VCL.RegisterColorFamily(name, hex)
            themes[#themes + 1] = { primary = name, highlight = name, surface = name }
        end
        local checked, failures = 0, {}
        local VARIANTS = ns.ButtonFace.VARIANTS
        for t, options in ipairs(themes) do
            VCL.RegisterStyle("T", { theme = options })
            for _, mode in ipairs({ "dark", "light" }) do
                VCL.SetMode(mode)
                for _, variant in ipairs(VARIANTS) do
                    for _, states in ipairs(STATES) do
                        local resolved = VCL.ResolveStyle("T", "Button", { variant = variant }, states)
                        local root, tokens = resolved.parts.root, resolved.tokens
                        local where = t .. " " .. mode .. " " .. variant .. " " .. tostring(root.bg)
                        local br, bg, bb, ba
                        if TONE[variant] then
                            -- The label sits on the face's centre: face and face-shade mixed in
                            -- sRGB, 0.538 on the face (web-look.md section 3.2).
                            local t1 = "$" .. TONE[variant]
                            local fr, fg, fb = VCL.Color.Resolve(t1 .. "-face", tokens)
                            local sr, sg, sb = VCL.Color.Resolve(t1 .. "-face-shade", tokens)
                            br, bg, bb = VCL.Color.MixSRGB(fr, fg, fb, sr, sg, sb, 0.538)
                            ba = 1
                        else
                            br, bg, bb, ba = VCL.Color.Resolve(root.bg, tokens)
                            if ba == 0 then
                                -- No fill: the text sits on the page.
                                br, bg, bb, ba = VCL.Color.Resolve("$background", tokens)
                            end
                        end
                        assert.are.equal(1, ba, where .. " fill must be opaque")
                        local fr, fg, fb = VCL.Color.Resolve(root.fg, tokens)
                        local ratio = VCL.Color.Contrast(br, bg, bb, fr, fg, fb)
                        if ratio < 4.5 then
                            failures[#failures + 1] = string.format("%s text is %.2f", where, ratio)
                        end
                        checked = checked + 1
                    end
                end
            end
        end
        assert.are.same({}, failures)
        assert.are.equal(#themes * 2 * #VARIANTS * #STATES, checked)
    end)

    it("puts the label on the content frame, above the hover face and the ripple", function()
        local _, VCL, env = boot()
        local parent = env.CreateFrame("Frame", nil, env.UIParent)
        local button = VCL.Button(parent, { label = "Bags" })
        local face = button.vcl.face
        assert.are.equal(face.content, button.vcl.label:GetParent())
        local n = button:GetFrameLevel()
        assert.are.same(
            { n + 1, n + 2, n + 3 },
            { face.hover:GetFrameLevel(), face.ripple:GetFrameLevel(), face.content:GetFrameLevel() }
        )
        -- A new level for the button moves the faces with it on the next paint.
        button:SetFrameLevel(10)
        button:SetProps({ size = "lg" })
        assert.are.same(
            { 11, 12, 13 },
            { face.hover:GetFrameLevel(), face.ripple:GetFrameLevel(), face.content:GetFrameLevel() }
        )
    end)

    it("draws the link's underline on hover only, as wide as the label, never under a secret", function()
        local session, VCL, env, ns = boot()
        local button = VCL.Button(env.UIParent, { label = "Read more", variant = "link" })
        assert.is_nil(button.vcl.underline)
        session:script(button, "OnEnter")
        local line = button.vcl.underline
        assert.is_true(line:IsShown())
        assert.are.equal(button.vcl.face.content, line:GetParent())
        assert.are.same({ 9 * 6, 1 }, { line:GetWidth(), line:GetHeight() })
        assert.are.same({ "TOP", button.vcl.label, "BOTTOM", 0, -3 }, { line:GetPoint(1) })
        assert.are.same(color(ns, button, "$primary-tint-foreground"), line._color)
        session:script(button, "OnMouseDown")
        assert.is_true(line:IsShown())
        session:script(button, "OnLeave")
        assert.is_false(line:IsShown())

        local secret = VCL.Button(env.UIParent, { label = Harness.secret("Arthas"), variant = "link" })
        session:script(secret, "OnEnter")
        assert.is_true(secret.vcl.underline == nil or not secret.vcl.underline:IsShown())
        assert.are.same({}, session:errors())
    end)

    it("runs an onClick function with the widget and details", function()
        local _, VCL, env = boot()
        local got
        local button = VCL.Button(env.UIParent, {
            label = "Go",
            onClick = function(widget, details)
                got = { widget, details.button }
            end,
        })
        button:Click("RightButton")
        assert.are.equal(button, got[1])
        assert.are.equal("RightButton", got[2])
    end)

    it("runs a named command with its args", function()
        local _, VCL, env = boot()
        local page
        VCL.RegisterCommand("test.open", {
            run = function(args)
                page = args.page
            end,
        })
        local button = VCL.Button(env.UIParent, { onClick = { command = "test.open", args = { page = "bags" } } })
        button:Click()
        assert.are.equal("bags", page)
    end)

    it("stays disabled until an unknown command is registered, and warns once after login", function()
        local session, VCL, env = boot()
        local button = VCL.Button(env.UIParent, { onClick = { command = "late.thing" } })
        assert.is_true(button:IsDisabled())
        assert.is_true(button:HasState("disabled"))
        session:flush()
        assert.are.equal(1, #session:errors())
        assert.matches("late.thing", session:errors()[1])
        local ran = false
        VCL.RegisterCommand("late.thing", {
            run = function()
                ran = true
            end,
        })
        assert.is_false(button:IsDisabled())
        button:Click()
        assert.is_true(ran)
    end)

    it("refuses a string of code as onClick", function()
        local session, VCL, env = boot()
        local button = VCL.Button(env.UIParent, { onClick = "ToggleAllBags()" })
        assert.is_true(button:IsDisabled())
        assert.matches("cannot be a string", session:errors()[1])
    end)

    it("does nothing when clicked while disabled, and dims", function()
        local _, VCL, env = boot()
        local clicks = 0
        local button = VCL.Button(env.UIParent, {
            disabled = true,
            onClick = function()
                clicks = clicks + 1
            end,
        })
        button:Click()
        assert.are.equal(0, clicks)
        assert.are.equal(0.5, button:GetAlpha())
        button:SetDisabled(false)
        button:Click()
        assert.are.equal(1, clicks)
        assert.are.equal(1, button:GetAlpha())
    end)

    it("shows a secret label without measuring it", function()
        local session, VCL, env = boot()
        local button = VCL.Button(env.UIParent, { label = Harness.secret("Arthas") })
        assert.are.same({}, session:errors())
        assert.are.equal(24, button:GetWidth())
    end)

    it("repaints every widget once when the global style changes", function()
        local session, VCL, env = boot()
        local button = VCL.Button(env.UIParent, { label = "Bags" })
        VCL.RegisterStyle("Tall", {
            components = { Button = { base = { root = { height = "xl" } } } },
        })
        VCL.SetGlobalStyle("Tall")
        assert.are.equal(32, button:GetHeight())
        session:flush()
        assert.are.equal(44, button:GetHeight())
    end)

    it("uses variants, sizes and instance parts", function()
        local _, VCL, env = boot()
        local button = VCL.Button(env.UIParent, {
            label = "x",
            variant = "ghost",
            size = "lg",
            parts = { label = { color = "#ff0000" } },
        })
        assert.are.equal(38, button:GetHeight())
        assert.is_false(button.vcl.box.fill:IsShown() and button.vcl.box.fill._color[4] > 0)
        assert.are.same({ 1, 0, 0, 1 }, button.vcl.label._textColor)
        -- No frame: neither the inner fill nor the square border shows.
        assert.is_true(button.vcl.box.inner == nil or not button.vcl.box.inner:IsShown())
        assert.is_false(button.vcl.box.border.TOP:IsShown())
    end)

    it("shows the focus ring as the focus-ring texture outside the frame", function()
        local _, VCL, _, ns = boot()
        local ring = VCL.ResolveStyle("Base", "Button", {}, { focused = true }).parts.root.ring
        assert.are.same({ "focus-ring", "$ring", 2.25 }, { ring.texture, ring.color, ring.offset })
        assert.is_not_nil(ns.Textures.Info("focus-ring"))
    end)

    it("keeps its Base recipe in Styles/Base/Button.lua", function()
        local session, VCL = boot()
        local ns = session.ns.VaultComponentsLib
        local recipe = ns.Style.Recipe("Base", "Button")
        assert.are.equal("table", type(ns.BaseRecipes.Button))
        assert.are.equal("root", recipe.surface)
        assert.are.same({ "variant", "size" }, recipe.variantOrder)
        assert.are.same({ variant = "default", size = "md" }, recipe.defaultVariants)
        local root = VCL.ResolveStyle("Base", "Button", {}).parts.root
        assert.are.same(
            { "$primary-face", "$primary-face-foreground", "lg", true, "md", "4" },
            { root.bg, root.fg, root.radius, root.mask, root.height, root.paddingX }
        )
        local disabled = VCL.ResolveStyle("Base", "Button", {}, { disabled = true }).parts.root
        assert.are.equal("disabled", disabled.opacity)
    end)

    it("shows forced states without changing what it does", function()
        local session, VCL, env = boot()
        local clicks = 0
        local button = VCL.Button(env.UIParent, {
            label = "Bags",
            forceStates = { disabled = true },
            onClick = function()
                clicks = clicks + 1
            end,
        })
        assert.are.equal(0.5, button:GetAlpha())
        assert.is_false(button:HasState("disabled"))
        -- A forced disabled still clicks.
        button:Click()
        assert.are.equal(1, clicks)
        button:SetProps({ forceStates = { hover = true } })
        -- A forced hover shows the hover face at once.
        assert.are.equal(1, button.vcl.face.hover:GetAlpha())
        assert.are.equal(1, button:GetAlpha())
        assert.are.same({}, session:errors())
    end)
end)
