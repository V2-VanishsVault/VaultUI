-- /vlab: open the lab window, run a probe, list probes, copy the report, undo probe changes.
--   /vlab             open or close the window
--   /vlab run <id>    run one probe (SH1, HD3, ...)
--   /vlab list        list the probes and their status letters in chat
--   /vlab report      open the report box, selected for copying
--   /vlab reset       undo everything a probe changed (results stay)
--   /vlab clear       forget every stored result
local _, ns = ...

local Lab, Window = ns.Lab, ns.Window
local say = Lab.Say

local handlers = {}

function handlers.run(arg)
    if arg == "" then
        say("Type /vlab run and a probe id, such as /vlab run SH1.")
        return
    end
    local ok, why = Lab.Run(arg)
    if not ok then
        say(why)
        return
    end
    local record = Lab.Result(Lab.Get(arg).id)
    say(string.format("%s: %s%s", Lab.Get(arg).id, record.status, record.detail and (". " .. record.detail) or ""))
end

function handlers.list()
    local any = false
    for _, group in ipairs(Lab.GROUPS) do
        local specs = Lab.List(group)
        if #specs > 0 then
            any = true
            say(group .. ":")
            for _, spec in ipairs(specs) do
                say(string.format("  [%s] %s %s", Lab.Letter(spec.id), spec.id, spec.title))
            end
        end
    end
    if not any then
        say("No probes are registered yet.")
    end
end

function handlers.report()
    Window.OpenReport()
end

function handlers.reset()
    Lab.Reset()
    say("Every probe change is undone. Results are kept.")
end

function handlers.clear()
    Lab.Clear()
    say("All stored results are gone.")
end

function handlers.help()
    say("/vlab: open or close the window. /vlab run <id>, list, report, reset, clear.")
end

SLASH_VAULTLAB1 = "/vlab"
SlashCmdList.VAULTLAB = function(input)
    local command, arg = string.match(input or "", "^%s*(%S*)%s*(.-)%s*$")
    command = string.lower(command or "")
    if command == "" then
        return Window.Toggle()
    end
    local handler = handlers[command] or handlers.help
    handler(arg or "")
end
