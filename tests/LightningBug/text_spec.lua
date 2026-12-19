-- Lightning Bug's Text module: pure functions, tested without frames.

local function text()
    local session = Harness.new()
    session:load("!LightningBug")
    return session.ns["!LightningBug"].Text
end

describe("signatures", function()
    it("replace addresses, quoted values and numbers in the words, but keep the place", function()
        local Text = text()
        assert.are.equal(
            "bad '?' at #, table: <addr>, <addr>",
            Text.Normalise("bad 'foo' at 12.5, table: 0000020F8A3C1B40, 0x7ff00a")
        )
        local a = Text.Signature({ kind = "error", message = "Interface/AddOns/Foo/A.lua:3: x 1" })
        local b = Text.Signature({ kind = "error", message = "Interface/AddOns/Foo/A.lua:3: x 2" })
        local c = Text.Signature({ kind = "error", message = "Interface/AddOns/Foo/A.lua:4: x 2" })
        local d = Text.Signature({ kind = "blocked", message = "Interface/AddOns/Foo/A.lua:3: x 2" })
        assert.are.equal(a, b)
        assert.are_not.equal(b, c)
        assert.are_not.equal(b, d)
    end)

    it("include the top stack frames but not Lightning Bug's own", function()
        local Text = text()
        local stack = table.concat({
            '[string "@Interface/AddOns/!LightningBug/Capture.lua"]:90: in function <x>',
            "Interface/AddOns/Foo/A.lua:3: in function 'Run'",
            "[C]: in ?",
            "Interface/AddOns/Foo/B.lua:9: in main chunk",
        }, "\n")
        local signature = Text.Signature({ kind = "error", message = "boom", stack = stack })
        assert.matches("Foo/A.lua:3 < Interface/AddOns/Foo/B.lua:9$", signature)
        assert.is_nil(string.find(signature, "LightningBug", 1, true))
    end)
end)

describe("blame", function()
    it("names the AddOn where the error was raised", function()
        local Text = text()
        assert.are.same({ "Foo", true }, { Text.Blame("Interface/AddOns/Foo/A.lua:1: x", nil) })
    end)

    it("skips Blizzard's code to the first AddOn on the stack, and finds libraries", function()
        local Text = text()
        local addon, sure, lib = Text.Blame(
            "Interface/AddOns/Blizzard_UnitFrame/UnitFrame.lua:1: x",
            "Interface/AddOns/Blizzard_UnitFrame/UnitFrame.lua:1: in f\nInterface/AddOns/Bar/Libs/LibThing/Thing.lua:5: in g"
        )
        assert.are.same({ "Bar", false, "LibThing" }, { addon, sure, lib })
    end)

    it("accepts secrets without reading them", function()
        local Text = text()
        assert.are.same({}, { (Text.Blame(Harness.secret("x"), Harness.secret("y"))) })
        assert.are.equal("", Text.Words(Harness.secret("x")))
        assert.is_nil(Text.Meaning(Harness.secret("x")))
    end)
end)

describe("plain words and copies", function()
    it("explain common errors", function()
        local Text = text()
        assert.matches("wasn't there", Text.Meaning("Interface/AddOns/Foo/A.lua:1: attempt to index a nil value"))
        assert.is_nil(Text.Meaning("something new"))
    end)

    it("report a problem with the character's name swapped for <me>", function()
        local Text = text()
        local problem = {
            kind = "error",
            message = "Interface/AddOns/Foo/A.lua:1: Tester broke it",
            stack = "Interface/AddOns/Foo/A.lua:1: in main chunk",
            addon = "Foo",
            sure = true,
            count = 2,
            first = 0,
            last = 60,
        }
        local short = Text.Report(problem, false, { names = { "Tester" } })
        assert.matches("<me> broke it", short)
        assert.matches("Lua error from Foo%. Seen 2 times", short)
        local full = Text.Report(problem, true, { game = "WoW x" })
        assert.matches("^```text\n", full)
        assert.matches("Stack:\nInterface/AddOns/Foo/A.lua:1: in main chunk\n```$", full)
    end)

    it("double every | so text shows and copies as written", function()
        local Text = text()
        assert.are.equal("a||b", Text.Display("a|b"))
        assert.are.equal("", Text.Display(Harness.secret("a|b")))
    end)

    it("place an error by its first line, else the stack", function()
        local Text = text()
        assert.are.same({ "Foo/A.lua", 7 }, { Text.Place("Interface/AddOns/Foo/A.lua:7: x") })
        assert.are.same({ "Bar/B.lua", 2 }, { Text.Place("no place", "[C]: ?\nInterface/AddOns/Bar/B.lua:2: in f") })
    end)
end)
