import { describe, expect, test } from "bun:test";
import { join } from "node:path";
import type { Item } from "./cli.ts";
import {
  describeFlags,
  diffIndexes,
  formatDiff,
  formatField,
  formatHit,
  formatLookup,
  formatSignature,
  formatValue,
  grepWithBun,
  groupMethods,
  itemsOf,
  lookup,
  normalizeQuery,
  parseArgs,
  parseRgLine,
  predicateMap,
} from "./cli.ts";
import type { ApiIndex, Pin, RawDoc } from "./fetch.ts";
import { buildIndex } from "./fetch.ts";

const PIN: Pin = {
  repository: "Example/ui-source",
  branch: "forever",
  commit: "0123456789abcdef0123456789abcdef01234567",
  build: "1.0.0.1",
  date: "2026-01-01",
};

/** A tiny hand-written index: the shapes of Blizzard's docs, none of their text. */
function fixtureRaw(): RawDoc[] {
  return [
    {
      file: "UnitDocumentation.lua",
      table: {
        Name: "Unit",
        Type: "System",
        Functions: [
          {
            Name: "UnitHealth",
            Type: "Function",
            SecretReturns: true,
            SecretArguments: "AllowedWhenUntainted",
            Arguments: [
              { Name: "unit", Type: "UnitToken", Nilable: false },
              { Name: "usePredicted", Type: "bool", Nilable: false, Default: true },
            ],
            Returns: [{ Name: "result", Type: "number", Nilable: false }],
          },
          {
            Name: "UnitPowerType",
            Type: "Function",
            Arguments: [{ Name: "unit", Type: "UnitToken", Nilable: false }],
            Returns: [{ Name: "powerType", Type: "PowerType", Nilable: false, NeverSecret: true }],
          },
        ],
        Events: [
          {
            Name: "UnitAura",
            Type: "Event",
            LiteralName: "UNIT_AURA",
            SecretWhenAurasRestricted: true,
            Payload: [{ Name: "unitTarget", Type: "UnitToken", Nilable: false }],
          },
        ],
        Predicates: [
          { Name: "SecretWhenAurasRestricted", Type: "Secret", Documentation: ["Fixture text."] },
          { Name: "HasRestrictions", Type: "Precondition", FailureMode: "ReturnNothing" },
        ],
      },
    },
    {
      file: "TimerDocumentation.lua",
      table: {
        Name: "Timer",
        Type: "System",
        Namespace: "C_Timer",
        Functions: [
          {
            Name: "After",
            Type: "Function",
            Arguments: [
              { Name: "seconds", Type: "number", Nilable: false },
              { Name: "callback", Type: "TimerCallback", Nilable: false },
            ],
          },
        ],
      },
    },
    {
      file: "EditModeDocumentation.lua",
      table: {
        Tables: [
          {
            Name: "EditModeSystem",
            Type: "Enumeration",
            Fields: [
              { Name: "ActionBar", Type: "EditModeSystem", EnumValue: 0 },
              { Name: "CastBar", Type: "EditModeSystem", EnumValue: 1 },
            ],
          },
        ],
      },
    },
    ...["FontString", "Button", "Tooltip"].map((type) => ({
      file: `Simple${type}APIDocumentation.lua`,
      table: {
        Name: `Simple${type}API`,
        Type: "ScriptObject",
        Functions: [
          {
            Name: "SetText",
            Type: "Function",
            SecretArguments: type === "Button" ? "AllowedWhenUntainted" : "AllowedWhenTainted",
            Arguments: [{ Name: "text", Type: "cstring", Nilable: false }],
          },
        ],
      },
    })),
  ];
}

function fixtureIndex(): ApiIndex {
  return buildIndex(fixtureRaw(), PIN, "2026-01-01T00:00:00.000Z");
}

describe("lookup", () => {
  const items = itemsOf(fixtureIndex());
  const names = (list: Item[]) => list.map((item) => `${item.kind} ${item.qualified}`);

  test("normalizes case, spaces and a trailing ()", () => {
    expect(normalizeQuery("  UnitHealth() ")).toBe("unithealth");
  });

  test("finds functions by bare or namespaced name, ignoring case", () => {
    expect(names(lookup(items, "unithealth").exact)).toEqual(["function UnitHealth"]);
    expect(names(lookup(items, "C_TIMER.AFTER").exact)).toEqual(["function C_Timer.After"]);
    expect(names(lookup(items, "After").exact)).toEqual(["function C_Timer.After"]);
  });

  test("finds events, enums, widget methods and systems", () => {
    expect(names(lookup(items, "UNIT_AURA").exact)).toEqual(["event UNIT_AURA"]);
    expect(names(lookup(items, "Enum.EditModeSystem").exact)).toEqual(["enum Enum.EditModeSystem"]);
    expect(names(lookup(items, "FontString:SetText").exact)).toEqual(["method FontString:SetText"]);
    expect(lookup(items, "SetText").exact).toHaveLength(3);
    expect(names(lookup(items, "C_Timer").exact)).toEqual(["system C_Timer"]);
  });

  test("--kind narrows the search", () => {
    expect(names(lookup(items, "UnitAura", { kind: "event" }).exact)).toEqual(["event UNIT_AURA"]);
    expect(lookup(items, "UnitHealth", { kind: "event" }).exact).toEqual([]);
  });

  test("falls back to names containing the query, starts first, capped", () => {
    const result = lookup(items, "uni");
    expect(result.exact).toEqual([]);
    expect(names(result.partial).slice(0, 3)).toEqual([
      "system Unit",
      "event UNIT_AURA",
      "function UnitHealth",
    ]);
    const capped = lookup(items, "e", { limit: 2 });
    expect(capped.partial).toHaveLength(2);
    expect(capped.partialTotal).toBeGreaterThan(2);
  });

  test("finds nothing for an unknown name", () => {
    const result = lookup(items, "NoSuchThing");
    expect(result.exact.length + result.partial.length).toBe(0);
  });
});

describe("formatting", () => {
  test("formats fields with nilable, defaults, inner types and extra flags", () => {
    expect(formatField({ Name: "unit", Type: "UnitToken", Nilable: false })).toBe(
      "unit: UnitToken",
    );
    expect(formatField({ Name: "on", Type: "bool", Nilable: true, Default: false })).toBe(
      "on?: bool = false",
    );
    expect(formatField({ Name: "list", Type: "table", InnerType: "number", Nilable: false })).toBe(
      "list: table<number>",
    );
    expect(
      formatField({ Name: "c", Type: "colorRGBA", Mixin: "ColorMixin", NeverSecret: true }),
    ).toBe("c: colorRGBA [Mixin=ColorMixin, NeverSecret]");
    expect(
      formatField({ Name: "m", Type: "Mode", Default: { $expr: "Enum.Mode.Fast", value: 1 } }),
    ).toBe("m: Mode = Enum.Mode.Fast");
  });

  test("formats values as Lua-ish text", () => {
    expect(formatValue("AllowedWhenUntainted")).toBe('"AllowedWhenUntainted"');
    expect(formatValue([{ $expr: "Enum.SecretAspect.Text" }])).toBe("[Enum.SecretAspect.Text]");
    expect(formatValue({ Argument: "self" })).toBe('{ Argument = "self" }');
  });

  test("a short signature fits on one line", () => {
    expect(
      formatSignature(
        "UnitHealth",
        [{ Name: "unit", Type: "UnitToken" }],
        [{ Name: "result", Type: "number" }],
      ),
    ).toEqual(["UnitHealth(unit: UnitToken) -> result: number"]);
    expect(formatSignature("C_Timer.After", [], [])).toEqual(["C_Timer.After()"]);
  });

  test("a long or documented signature gets one parameter per line", () => {
    expect(
      formatSignature(
        "Frame:Do",
        [
          { Name: "a", Type: "number", Documentation: ["How many."] },
          { Name: "b", Type: "string", Nilable: true },
        ],
        [{ Name: "ok", Type: "bool" }],
      ),
    ).toEqual(["Frame:Do(", "  a: number,  -- How many.", "  b?: string,", ") ->", "  ok: bool"]);
  });

  test("puts secret and restriction flags first, explained", () => {
    const index = fixtureIndex();
    const groups = describeFlags(
      { SecretReturns: true, HasRestrictions: true, SynchronousEvent: true },
      predicateMap(index),
    );
    expect(groups.secret[0]).toBe("! SecretReturns = true");
    expect(groups.secret[1]).toContain("no condition");
    expect(groups.restriction[0]).toBe("! HasRestrictions = true");
    expect(groups.restriction.join("\n")).toContain("when not met it returns nothing");
    expect(groups.other).toEqual(["  SynchronousEvent = true"]);
  });

  test("the predicate's own documentation explains a secret flag", () => {
    const groups = describeFlags({ SecretWhenAurasRestricted: true }, predicateMap(fixtureIndex()));
    expect(groups.secret.join("\n")).toContain("Fixture text.");
  });

  test("methods that differ by widget type stay apart; identical ones merge", () => {
    const index = fixtureIndex();
    const exact = lookup(itemsOf(index), "SetText").exact;
    const groups = groupMethods(exact);
    expect(groups.map((g) => g.map((item) => item.qualified))).toEqual([
      ["Button:SetText"],
      ["FontString:SetText", "Tooltip:SetText"],
    ]);
  });

  test("a lookup answer names the build and flags secrets prominently", () => {
    const index = fixtureIndex();
    const text = formatLookup(index, "UnitHealth", lookup(itemsOf(index), "UnitHealth")).join("\n");
    expect(text).toContain("build 1.0.0.1");
    expect(text).toContain(
      "UnitHealth(unit: UnitToken, usePredicted: bool = true) -> result: number",
    );
    expect(text).toContain("SECRET VALUES:");
    expect(text).toContain('! SecretArguments = "AllowedWhenUntainted"');
  });

  test("a miss suggests the source search", () => {
    const index = fixtureIndex();
    const text = formatLookup(index, "Zzz", lookup(itemsOf(index), "Zzz")).join("\n");
    expect(text).toContain("bun run api:grep");
  });
});

describe("diffIndexes", () => {
  test("reports added, removed and changed entries, and what turned secret", () => {
    const before = fixtureIndex();
    const raw = fixtureRaw();
    const unit = raw[0]?.table as { Functions: Record<string, unknown>[] };
    unit.Functions[1] = { ...unit.Functions[1], SecretReturns: true };
    unit.Functions.push({ Name: "UnitNew", Type: "Function" });
    (raw[1]?.table as { Functions: unknown[] }).Functions = [];
    const after = buildIndex(raw, { ...PIN, build: "1.0.0.2" }, "2026-01-02T00:00:00.000Z");

    const diff = diffIndexes(before, after);
    expect(diff.added).toEqual([{ kind: "function", name: "UnitNew" }]);
    expect(diff.removed).toEqual([{ kind: "function", name: "C_Timer.After" }]);
    expect(diff.changed).toEqual([
      {
        kind: "function",
        name: "UnitPowerType",
        flags: [{ key: "SecretReturns", after: true }],
        shape: [],
      },
    ]);
    expect(diff.newlySecret).toEqual(["UnitPowerType"]);
    const text = formatDiff(diff).join("\n");
    expect(text).toContain("1.0.0.1 (0123456) -> 1.0.0.2 (0123456)");
    expect(text).toContain("+ SecretReturns = true");
  });

  test("notices a changed signature", () => {
    const before = fixtureIndex();
    const raw = fixtureRaw();
    const timer = raw[1]?.table as { Functions: { Arguments: unknown[] }[] };
    timer.Functions[0]?.Arguments.pop();
    const diff = diffIndexes(before, buildIndex(raw, PIN, "now"));
    expect(diff.changed.map((c) => [c.name, c.shape])).toEqual([["C_Timer.After", ["arguments"]]]);
  });
});

describe("grep", () => {
  test("parses and prints ripgrep's lines", () => {
    const hit = parseRgLine("Interface/AddOns/A/B.lua:12:    seterrorhandler(fn)");
    expect(hit).toEqual({
      path: "Interface/AddOns/A/B.lua",
      line: 12,
      text: "    seterrorhandler(fn)",
    });
    expect(formatHit(hit as NonNullable<typeof hit>)).toBe(
      "Interface/AddOns/A/B.lua:12: seterrorhandler(fn)",
    );
    expect(parseRgLine("no line number here")).toBeNull();
  });

  test("the Bun fallback searches the fixture source, capped", async () => {
    const root = join(import.meta.dir, "fixtures", "source");
    const exact = await grepWithBun(root, "seterrorhandler", 50, false);
    expect(exact.total).toBe(1);
    expect(exact.hits[0]?.path).toBe("Interface/AddOns/Blizzard_Test/Test.lua");
    const loose = await grepWithBun(root, "seterrorhandler", 1, true);
    expect(loose.total).toBe(2);
    expect(loose.hits).toHaveLength(1);
  });
});

describe("parseArgs", () => {
  test("reads flags anywhere on the line", () => {
    const opts = parseArgs(["SetText", "--kind", "method", "--json"]);
    expect(opts).toMatchObject({ positional: ["SetText"], kind: "method", json: true });
    expect(parseArgs(["grep", "x", "--max=5", "-i"])).toMatchObject({ max: 5, ignoreCase: true });
    expect(() => parseArgs(["x", "--kind", "widget"])).toThrow(/--kind/);
  });
});
