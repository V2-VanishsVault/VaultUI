import { describe, expect, test } from "bun:test";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { PRE_PUSH_COMMANDS, pushesToMain } from "./pre-push.ts";

describe("pre-push", () => {
  test("refuses a push to main only", () => {
    expect(pushesToMain("refs/heads/x abc refs/heads/main def\n")).toBe(true);
    expect(pushesToMain("refs/heads/x abc refs/heads/feature def\n")).toBe(false);
  });

  test("runs bun run check, which holds every check CI runs", () => {
    expect(PRE_PUSH_COMMANDS).toContainEqual(["bun", "run", "check"]);
    const pkg = JSON.parse(readFileSync(join(import.meta.dir, "..", "..", "package.json"), "utf8"));
    for (const script of [
      "lint",
      "test",
      "test:lua",
      "check:addons",
      "check:palette",
      "check:repo",
    ]) {
      expect(pkg.scripts.check).toContain(`bun run ${script}`);
    }
  });
});
