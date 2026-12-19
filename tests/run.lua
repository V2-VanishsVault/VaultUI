-- Runs the headless Lua specs (ADR-0017). From the repository root:
--   luajit tests/run.lua                  every AddOn's specs
--   luajit tests/run.lua VaultUI          one AddOn ("LightningBug" or "!LightningBug" both work)
-- Spec files are tests/<AddOn>/**/*_spec.lua. They get describe/it/assert and `Harness`.
local Spec = dofile("tests/lib/spec.lua")
local Harness = dofile("tests/lib/harness.lua")

local SKIP = { lib = true, stubs = true }

local function listDirs()
    local dirs = {}
    local pipe = assert(io.popen("find tests -mindepth 1 -maxdepth 1 -type d | sort"))
    for line in pipe:lines() do
        local name = string.match(line, "^tests/(.+)$")
        if name and not SKIP[name] then
            dirs[#dirs + 1] = name
        end
    end
    pipe:close()
    return dirs
end

local function specFiles(dir)
    local files = {}
    local pipe = assert(io.popen('find "tests/' .. dir .. '" -name "*_spec.lua" | sort'))
    for line in pipe:lines() do
        files[#files + 1] = line
    end
    pipe:close()
    return files
end

local dirs = {}
-- Accepts an AddOn name ("LightningBug", "!LightningBug") or its test folder ("tests/LightningBug/"),
-- which is what CI passes.
for _, a in ipairs(arg) do
    local name = string.gsub(a, "^%./", "")
    name = string.gsub(name, "^tests/", "")
    name = string.gsub(name, "/+$", "")
    name = string.gsub(name, "^!", "")
    dirs[#dirs + 1] = name
end
if #dirs == 0 then
    dirs = listDirs()
end

local count = 0
for _, dir in ipairs(dirs) do
    local files = specFiles(dir)
    if #files == 0 then
        io.stderr:write("run.lua: no specs in tests/" .. dir .. "\n")
        os.exit(1)
    end
    for _, file in ipairs(files) do
        count = count + 1
        local chunk = assert(loadfile(file))
        local env = setmetatable({
            describe = Spec.describe,
            it = Spec.it,
            pending = Spec.pending,
            before_each = Spec.before_each,
            after_each = Spec.after_each,
            assert = Spec.assert,
            Harness = Harness,
        }, { __index = _G })
        setfenv(chunk, env)
        Spec.runFile(file, chunk)
    end
end

local results = Spec.results()
for _, failure in ipairs(results.failures) do
    print(string.format("FAIL %s: %s\n  %s\n", failure.file, failure.name, tostring(failure.err)))
end
print(
    string.format(
        "%d passed, %d failed, %d pending (%d spec files)",
        results.passed,
        results.failed,
        results.pending,
        count
    )
)
os.exit(results.failed == 0 and 0 or 1)
