-- The About page (window spec section 4.3): versions, what is loaded, the launchers, the switch
-- for the developer pages and the window's position. Nothing here raises errors or simulates
-- other AddOns: those tools are on the Testing page (Pages/Testing.lua).
--
-- build creates every widget once; refresh re-reads the values and lays the column out again,
-- since the refused-page line and the module and plugin lines can come and go. The module and
-- plugin lines come from a pool, so refresh creates no frames once the list has been as long.
local _, ns = ...
local VCL = ns.VCL
local L = ns.L

local LIGHTNING_BUG = "!LightningBug"

-- The caption's locale key, split only to fit the line length (as Core/Slash.lua does).
local DEVELOPER_CAPTION_KEY = "Pages for testing VaultUI and VaultComponentsLib: the palette, textures, gradients, "
    .. "class colors, media, every component, animation, icons, and test tools. Saved for this account."

-- The Version metadata of a loaded AddOn, read in pcall; "?" when it cannot be read.
local function metadataVersion(addon)
    local ok, value = pcall(C_AddOns.GetAddOnMetadata, addon, "Version")
    if ok and type(value) == "string" and value ~= "" then
        return value
    end
    return "?"
end

local function lightningBugLine()
    local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, LIGHTNING_BUG)
    if ok and loaded then
        return string.format(L["Lightning Bug %s"], metadataVersion(LIGHTNING_BUG))
    end
    return L["Lightning Bug: not loaded"]
end

local function clientLine()
    local client = VCL.Client or {}
    return string.format(
        L["Client: %s, build %d, interface %d"],
        tostring(client.version or "?"),
        tonumber(client.build) or 0,
        tonumber(client.interface) or 0
    )
end

local function styleLine()
    local reduced = VCL.Animate and VCL.Animate.IsReducedMotion and VCL.Animate.IsReducedMotion()
    return string.format(
        L["Style: %s, mode: %s, reduced motion: %s"],
        tostring(VCL.GetGlobalStyle() or "Base"),
        tostring(VCL.GetMode()),
        reduced and L["on"] or L["off"]
    )
end

-- One line per module and plugin, as /vui plugins prints them.
local function kernelLines()
    local out = {}
    for _, info in ipairs(ns.Kernel.List()) do
        local kind = info.internal and L["module"] or L["plugin"]
        local line = string.format("%s (%s): %s", info.name, kind, info.state)
        if info.reason then
            line = line .. " - " .. info.reason
        end
        out[#out + 1] = line
    end
    return out
end

local function featuresLine()
    local names = {}
    for name, on in pairs(ns.FEATURES or {}) do
        if on then
            names[#names + 1] = name
        end
    end
    table.sort(names)
    return string.format(L["Plugin API features: %s"], table.concat(names, ", "))
end

local function launcherLines()
    local launcher = ns.Launcher or {}
    local compartment = launcher.compartment and L["AddOns menu by the minimap: registered"]
        or L["AddOns menu by the minimap: not available"]
    local broker = launcher.broker and L["Broker launcher: registered"] or L["Broker launcher: not available"]
    return compartment, broker
end

-- "Minimap button: shown at 150 degrees" (Core/MinimapButton.lua, ADR-0091).
local function minimapLine()
    local button = ns.MinimapButton
    return button and button.Describe() or L["Minimap button: not available"]
end

-- Lays the column out again from the current values.
local function layout(page)
    local s = page.state
    local kit = page.kit
    local stack = s.stack
    stack:Reset()

    local function add(region, extent)
        region:Show()
        stack:Add(region, extent)
    end
    local function section(heading)
        if stack.count > 0 then
            stack:Space(math.max(0, kit.SECTION_GAP - stack.gap))
        end
        add(heading)
    end

    local refusedId = ns.Window.Refused()
    local refusedSpec
    if refusedId then
        for _, spec in ipairs(ns.Window.Pages()) do
            if spec.id == refusedId then
                refusedSpec = spec
                break
            end
        end
    end
    if refusedId then
        local title = refusedSpec and refusedSpec.title or refusedId
        s.refusedLine:SetProps({ text = string.format(L["Turn on developer pages to see the %s page."], title) })
        add(s.refusedLine)
    else
        s.refusedLine:Hide()
    end

    section(s.versionsHeading)
    s.vaultLine:SetProps({
        text = string.format(L["VaultUI %s, plugin API %d.%d"], ns.VERSION, ns.API_MAJOR, ns.API_MINOR),
    })
    add(s.vaultLine)
    s.libraryLine:SetProps({ text = string.format(L["VaultComponentsLib %s"], tostring(VCL.VERSION)) })
    add(s.libraryLine)
    s.lightningLine:SetProps({ text = lightningBugLine() })
    add(s.lightningLine)
    s.clientLine:SetProps({ text = clientLine() })
    add(s.clientLine)
    s.styleLine:SetProps({ text = styleLine() })
    add(s.styleLine)

    section(s.modulesHeading)
    s.linePool:ReleaseAll()
    s.kernelLines = {}
    for _, text in ipairs(kernelLines()) do
        local line = s.linePool:Acquire()
        line:SetProps({ text = text })
        add(line)
        s.kernelLines[#s.kernelLines + 1] = line
    end
    s.featuresLine:SetProps({ text = featuresLine() })
    add(s.featuresLine)

    section(s.launchersHeading)
    local compartment, broker = launcherLines()
    s.compartmentLine:SetProps({ text = compartment })
    add(s.compartmentLine)
    s.brokerLine:SetProps({ text = broker })
    add(s.brokerLine)
    s.minimapLine:SetProps({ text = minimapLine() })
    add(s.minimapLine)
    local minimap = ns.MinimapButton
    s.minimapShowSwitch:SetChecked(not (minimap and minimap.IsHidden()))
    add(s.minimapShowSwitch)
    s.minimapLockSwitch:SetChecked(minimap ~= nil and minimap.IsLocked())
    add(s.minimapLockSwitch)

    section(s.developerHeading)
    s.developerSwitch:SetChecked(ns.Window.DeveloperMode())
    add(s.developerSwitch)
    add(s.developerCaption)

    section(s.windowHeading)
    add(s.resetButton)

    page.body:SetContentHeight(stack:Extent())
end

local function build(page)
    local s = page.state
    local kit = page.kit
    local content = page.content
    local width = kit.CONTENT_WIDTH
    s.stack = kit.Stack(content, { width = width })

    local function line()
        return kit.Label(content, "")
    end
    -- Section headings: the library's heading Text, plain $foreground, on the $card body (Kit.Heading).
    local function heading(text)
        return kit.Heading(content, text)
    end

    s.refusedLine = line()
    s.versionsHeading = heading(L["Versions"])
    kit.BindSection(content, "versions", s.versionsHeading)
    s.vaultLine = line()
    s.libraryLine = line()
    s.lightningLine = line()
    s.clientLine = line()
    s.styleLine = line()

    s.modulesHeading = heading(L["Modules and plugins"])
    kit.BindSection(content, "modules", s.modulesHeading)
    s.linePool = kit.Pool(line)
    s.featuresLine = kit.Label(content, "", width)

    s.launchersHeading = heading(L["Launchers"])
    kit.BindSection(content, "launchers", s.launchersHeading)
    s.compartmentLine = line()
    s.brokerLine = line()
    s.minimapLine = line()
    -- The minimap button's two settings. Each saves at once and refreshes, so the line above
    -- follows (section 3.10: a control that changes a setting refreshes).
    s.minimapShowSwitch = VCL.Switch(content, {
        size = "md",
        label = L["Show minimap button"],
        checked = not (ns.MinimapButton and ns.MinimapButton.IsHidden()),
        onCheckedChange = function(_, details)
            if ns.MinimapButton then
                ns.MinimapButton.SetShown(details and details.checked)
            end
            ns.Window.Refresh()
        end,
    })
    s.minimapLockSwitch = VCL.Switch(content, {
        size = "md",
        label = L["Lock its position"],
        checked = ns.MinimapButton ~= nil and ns.MinimapButton.IsLocked(),
        onCheckedChange = function(_, details)
            if ns.MinimapButton then
                ns.MinimapButton.SetLocked(details and details.checked)
            end
            ns.Window.Refresh()
        end,
    })

    s.developerHeading = heading(L["Developer pages"])
    kit.BindSection(content, "developer", s.developerHeading)
    s.developerSwitch = VCL.Switch(content, {
        size = "md",
        label = L["Show developer pages"],
        checked = ns.Window.DeveloperMode(),
        onCheckedChange = function(_, details)
            ns.Window.SetDeveloperMode(details and details.checked)
            -- Turning developer pages on clears Refused(): lay the page out again so the
            -- refused-page line goes (section 3.10: a control that changes a setting refreshes).
            ns.Window.Refresh()
        end,
    })
    s.developerCaption = kit.Caption(content, L[DEVELOPER_CAPTION_KEY], width)

    s.windowHeading = heading(L["Window"])
    kit.BindSection(content, "window", s.windowHeading)
    s.resetButton = VCL.Button(content, {
        label = L["Reset window position"],
        variant = "neutral",
        size = "sm",
        onClick = function()
            ns.Window.ResetPosition()
        end,
    })

    layout(page)
end

ns.Window.AddPage({
    id = "about",
    title = L["About"],
    description = L["Versions, modules and plugins, the launchers, and the developer pages."],
    group = "settings",
    order = 30,
    controlsHeight = 0,
    -- Sections, in order: links under the page's item while it is current (Core/Window.lua).
    -- Their ids are part of plugin API 0.3, like the page id.
    sections = {
        { id = "versions", title = L["Versions"] },
        { id = "modules", title = L["Modules and plugins"] },
        { id = "launchers", title = L["Launchers"] },
        { id = "developer", title = L["Developer pages"] },
        { id = "window", title = L["Window"] },
    },
    build = build,
    refresh = layout,
})
