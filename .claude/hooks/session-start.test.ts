import { describe, expect, test } from "bun:test";
import {
  describeCache,
  describePin,
  type Facts,
  nextLine,
  parsePin,
  render,
} from "./session-start.ts";

const PIN = {
  repository: "Gethe/wow-ui-source",
  branch: "forever",
  commit: "28a0b3411eda620d36866662e04400b8d27cdd2f",
  build: "1.60.1.71427",
  date: "2026-12-14",
};

describe("parsePin", () => {
  test("reads pin.json's fields", () => {
    expect(parsePin(PIN)).toEqual(PIN);
  });

  test("accepts a pin with only a commit", () => {
    expect(parsePin({ commit: "abc1234" })).toEqual({
      repository: undefined,
      branch: undefined,
      commit: "abc1234",
      build: undefined,
      date: undefined,
    });
  });

  test("returns null without a commit", () => {
    expect(parsePin(null)).toBeNull();
    expect(parsePin({ build: "1" })).toBeNull();
    expect(parsePin({ commit: "" })).toBeNull();
  });
});

describe("describePin", () => {
  test("shortens the commit and lists build and date", () => {
    expect(describePin(PIN)).toBe(
      "Gethe/wow-ui-source forever @ 28a0b34 (build 1.60.1.71427, 2026-12-14)",
    );
  });

  test("works with a bare commit", () => {
    expect(describePin({ commit: "abcdef0123" })).toBe("abcdef0");
  });
});

describe("describeCache", () => {
  test("reports a missing cache", () => {
    expect(describeCache(PIN, null)).toContain("missing");
  });

  test("reports a cache at the pinned commit", () => {
    expect(describeCache(PIN, PIN.commit)).toBe("present and matches the pin");
  });

  test("reports a cache at another commit", () => {
    expect(describeCache(PIN, "1111111aaaa")).toContain("not the pinned commit");
  });
});

describe("nextLine", () => {
  test("finds the newest Next: line in a newest-first work log", () => {
    const worklog = [
      "# Work log",
      "",
      "## 2026-12-17",
      "",
      "- Did a thing.",
      "- Next: Phase 0 scaffold, then AddOn skeletons.",
      "",
      "## 2026-12-16",
      "",
      "- Next: parallel research sweep.",
    ].join("\n");
    expect(nextLine(worklog)).toBe("Phase 0 scaffold, then AddOn skeletons.");
  });

  test("accepts bold and plain forms", () => {
    expect(nextLine("**Next:** write tests")).toBe("write tests");
    expect(nextLine("Next: ship it")).toBe("ship it");
  });

  test("returns null when there is no Next: line", () => {
    expect(nextLine("# Work log\n\nNothing yet.")).toBeNull();
  });

  test("shortens a very long line", () => {
    const line = nextLine(`- Next: ${"x".repeat(1000)}`);
    expect(line?.length).toBe(400);
    expect(line?.endsWith("...")).toBe(true);
  });
});

describe("render", () => {
  const facts: Facts = {
    pin: PIN,
    cachedCommit: null,
    nodeModules: false,
    tools: [
      { label: "luacheck", found: true },
      { label: "lua5.1/luac5.1", found: false, without: "the Lua 5.1 parse only warns" },
    ],
    next: "Phase 0 scaffold",
  };

  test("prints one fact per line", () => {
    const text = render(facts);
    expect(text).toContain("Blizzard API pin: Gethe/wow-ui-source forever @ 28a0b34");
    expect(text).toContain("Blizzard source cache (.cache/wow-ui-source): missing");
    expect(text).toContain("node_modules: missing");
    expect(text).toContain("Tools found: luacheck");
    expect(text).toContain("Tools missing: lua5.1/luac5.1 (the Lua 5.1 parse only warns)");
    expect(text).toContain("WORKLOG next step: Phase 0 scaffold");
  });

  test("says when there is no pin", () => {
    expect(render({ ...facts, pin: null })).toContain("Blizzard API pin: none");
  });
});
