import { describe, expect, test } from "bun:test";
import { join } from "node:path";
import type { Pin, RawDoc } from "./fetch.ts";
import {
  archiveUrl,
  buildIndex,
  extractDocs,
  isScriptObjectDoc,
  needsFetch,
  objectTypeOf,
  parsePin,
  readPin,
} from "./fetch.ts";

const PIN: Pin = {
  repository: "Example/ui-source",
  branch: "forever",
  commit: "0123456789abcdef0123456789abcdef01234567",
  build: "1.0.0.1",
  date: "2026-01-01",
};
const FIXTURES = join(import.meta.dir, "fixtures", "docs");

describe("pin", () => {
  test("the committed pin is a full SHA on the forever branch", () => {
    const pin = readPin();
    expect(pin.commit).toMatch(/^[0-9a-f]{40}$/);
    expect(pin.branch).toBe("forever");
  });

  test("refuses a short SHA and missing fields", () => {
    expect(() => parsePin(JSON.stringify({ ...PIN, commit: "28a0b34" }))).toThrow(/40-character/);
    expect(() => parsePin(JSON.stringify({ ...PIN, build: "" }))).toThrow(/build/);
  });

  test("fetches only when the cache holds another commit, or when forced", () => {
    expect(needsFetch(null, PIN, false)).toBe(true);
    expect(needsFetch(PIN.commit, PIN, false)).toBe(false);
    expect(needsFetch(PIN.commit, PIN, true)).toBe(true);
    expect(needsFetch("ffff", PIN, false)).toBe(true);
  });

  test("downloads the archive of exactly the pinned commit", () => {
    expect(archiveUrl(PIN)).toBe(
      `https://codeload.github.com/Example/ui-source/tar.gz/${PIN.commit}`,
    );
  });
});

describe("objectTypeOf", () => {
  test("names the widget type a script-object doc describes", () => {
    expect(objectTypeOf("SimpleFontStringAPI")).toBe("FontString");
    expect(objectTypeOf("SimpleTextureBaseAPI")).toBe("TextureBase");
    expect(objectTypeOf("FrameAPICooldown")).toBe("Cooldown");
    expect(objectTypeOf("FrameAPISimpleCheckout")).toBe("SimpleCheckout");
    expect(objectTypeOf("LuaCurveObjectAPI")).toBe("LuaCurveObject");
    expect(objectTypeOf("MinimapFrameAPI")).toBe("MinimapFrame");
  });
});

describe("buildIndex", () => {
  const raw: RawDoc[] = [
    {
      file: "TimerDocumentation.lua",
      table: {
        Name: "Timer",
        Type: "System",
        Namespace: "C_Timer",
        Environment: "All",
        Functions: [
          {
            Name: "After",
            Type: "Function",
            SecretArguments: "AllowedWhenUntainted",
            Arguments: [{ Name: "seconds", Type: "number", Nilable: false }],
          },
          { Name: "InLockdown", Type: "Function", Namespace: "", Returns: [] },
        ],
        Events: [{ Name: "TimerDone", Type: "Event", LiteralName: "TIMER_DONE", Payload: [] }],
        Tables: [
          {
            Name: "TimerKind",
            Type: "Enumeration",
            NumValues: 1,
            Fields: [{ Name: "Once", Type: "TimerKind", EnumValue: 0 }],
          },
        ],
        Predicates: [{ Name: "SecretWhenTimed", Type: "Secret", Documentation: ["When timed."] }],
      },
    },
    {
      file: "SimpleBarAPIDocumentation.lua",
      table: {
        Name: "SimpleBarAPI",
        Type: "ScriptObject",
        Functions: [{ Name: "SetValue", Type: "Function", NewFlag: { kept: true } }],
      },
    },
  ];
  const index = buildIndex(raw, PIN, "2026-01-01T00:00:00.000Z");

  test("sorts entries by kind, with namespaces and widget types", () => {
    expect(index.functions.map((f) => f.qualified)).toEqual(["C_Timer.After", "InLockdown"]);
    expect(index.methods.map((m) => m.qualified)).toEqual(["Bar:SetValue"]);
    expect(index.events.map((e) => [e.name, e.docName])).toEqual([["TIMER_DONE", "TimerDone"]]);
    expect(index.tables.map((t) => [t.kind, t.qualified])).toEqual([["enum", "Enum.TimerKind"]]);
    expect(index.predicates.map((p) => [p.name, p.predicateType])).toEqual([
      ["SecretWhenTimed", "Secret"],
    ]);
    expect(index.counts.functions).toBe(2);
  });

  test("keeps every flag, including ones it has never seen", () => {
    expect(index.functions[0]?.flags).toEqual({ SecretArguments: "AllowedWhenUntainted" });
    expect(index.methods[0]?.flags).toEqual({ NewFlag: { kept: true } });
    expect(index.tables[0]?.flags).toEqual({ NumValues: 1 });
    expect(index.systems.find((s) => s.name === "Timer")?.fields).toEqual({ Environment: "All" });
  });

  test('a function\'s Namespace = "" makes it a global', () => {
    expect(index.functions[1]?.namespace).toBeNull();
  });

  test("tells widget docs from system docs", () => {
    expect(isScriptObjectDoc({ Type: "ScriptObject" })).toBe(true);
    expect(isScriptObjectDoc({ Type: "System" })).toBe(false);
  });
});

describe.skipIf(!Bun.which("luajit"))("extract.lua on the fixture docs", () => {
  const index = buildIndex(extractDocs(FIXTURES), PIN, "2026-01-01T00:00:00.000Z");

  test("reads functions, methods, events, tables and predicates", () => {
    expect(index.functions.map((f) => f.qualified)).toEqual([
      "C_TestUnit.GetHealth",
      "C_TestUnit.GetMode",
      "IsTestLocked",
    ]);
    expect(index.methods.map((m) => m.qualified)).toEqual(["TestBar:GetValue", "TestBar:SetValue"]);
    expect(index.events[0]?.name).toBe("TEST_UNIT_CHANGED");
    expect(index.predicates.map((p) => p.name)).toEqual([
      "HasRestrictions",
      "SecretWhenTestRestricted",
    ]);
  });

  test("turns game globals into expressions, resolved where the docs define them", () => {
    const mode = index.functions.find((f) => f.name === "GetMode");
    expect(mode?.arguments[0]?.Default).toEqual({ $expr: "Enum.TestMode.Fast", value: 1 });
    expect(mode?.flags).toEqual({ FutureFlag: "kept verbatim" });
    const getValue = index.methods.find((m) => m.name === "GetValue");
    expect(getValue?.flags.SecretReturnsForAspect).toEqual([
      { $expr: "Enum.TestAspect.Value", value: 8 },
    ]);
    const constants = index.tables.find((t) => t.name === "TestConstants");
    expect(constants?.flags.Values).toEqual([
      { Name: "MAX_TESTS", Type: "number", Value: 4 },
      {
        Name: "TWICE_MAX",
        Type: "number",
        Value: { $expr: "Constants.TestConstants.MAX_TESTS * 2", value: 8 },
      },
      { Name: "FROM_GAME", Type: "number", Value: { $expr: "NUM_TEST_SLOTS" } },
    ]);
  });
});
