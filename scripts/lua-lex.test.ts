import { describe, expect, test } from "bun:test";
import { scan } from "./forbidden-apis.ts";
import { lex, newerSyntax } from "./lua-lex.ts";

describe("lex", () => {
  test("skips strings and comments and counts lines", () => {
    const { tokens, comments } = lex(
      'local a = "goto" -- goto\n--[[ goto\n]] local b = [==[\ngoto]==] c',
    );
    const names = tokens.filter((t) => t.kind === "name").map((t) => t.text);
    expect(names).toEqual(["local", "a", "local", "b", "c"]);
    expect(comments.length).toBe(2);
    expect(tokens.at(-1)?.line).toBe(4);
  });
});

describe("newerSyntax", () => {
  test("flags goto, labels, 5.3 operators and number suffixes", () => {
    const issues = newerSyntax(
      "goto done\n::done::\nlocal x = 7 // 2\nlocal y = 1LL\nlocal z = a & b",
    );
    expect(issues.map((i) => i.line)).toEqual([1, 2, 3, 4, 5]);
  });

  test("accepts plain Lua 5.1", () => {
    expect(
      newerSyntax('local s = "a // b" -- goto\nlocal t = {1, 2.5e-3, 0x1F}\nif a ~= b then end'),
    ).toEqual([]);
  });
});

describe("forbidden-apis scan", () => {
  test("flags loadstring and setfenv but not fields or strings", () => {
    const findings = scan(
      "x.lua",
      'local f = loadstring("x")\nsetfenv(1, {})\nlocal t = obj.loadstring\nprint("RunScript")',
    );
    expect(findings.map((f) => f.line)).toEqual([1, 2]);
  });

  test("honours the allowlist", () => {
    expect(
      scan("addons/A/x.lua", "loadstring('x')", [
        { file: "A/x.lua", api: "loadstring", reason: "t" },
      ]),
    ).toEqual([]);
  });

  test("requires a reason on frame-method hooks only", () => {
    const source = [
      'hooksecurefunc("ToggleAllBags", fn)',
      'hooksecurefunc(GameTooltip, "SetUnit", fn)',
      "-- hook-reason: re-apply the saved position after Blizzard moves it",
      'hooksecurefunc(PlayerFrame, "SetPoint", function(a, b) end)',
    ].join("\n");
    expect(scan("x.lua", source).map((f) => f.line)).toEqual([2]);
  });
});
