import { describe, expect, test } from "bun:test";
import {
  type Environment,
  editedFilePath,
  formatReport,
  isSkipped,
  planChecks,
  repoPath,
  trimOutput,
} from "./after-edit.ts";

/** A machine with the given commands on the PATH and the given repository paths present. */
function machine(commands: string[], paths: string[]): Environment {
  return {
    hasCommand: (name) => commands.includes(name),
    exists: (path) => paths.includes(path),
  };
}

const FULL = machine(
  ["luacheck", "rumdl"],
  ["scripts/lua-parse.ts", "node_modules/.bin/biome", "node_modules/.bin/rumdl"],
);
const BARE = machine([], []);

describe("editedFilePath", () => {
  test("reads tool_input.file_path", () => {
    expect(editedFilePath({ tool_input: { file_path: "/repo/a.lua" } })).toBe("/repo/a.lua");
  });

  test("returns null when the payload has no usable path", () => {
    expect(editedFilePath(null)).toBeNull();
    expect(editedFilePath("text")).toBeNull();
    expect(editedFilePath({})).toBeNull();
    expect(editedFilePath({ tool_input: { file_path: "" } })).toBeNull();
    expect(editedFilePath({ tool_input: { notebook_path: "/repo/a.ipynb" } })).toBeNull();
  });
});

describe("repoPath", () => {
  test("makes an absolute path inside the repository relative, with forward slashes", () => {
    expect(repoPath("/repo/addons/VaultUI/Core/Kernel.lua", "/repo")).toBe(
      "addons/VaultUI/Core/Kernel.lua",
    );
  });

  test("reads a relative path against the working directory", () => {
    expect(repoPath("Kernel.lua", "/repo", "/repo/addons/VaultUI/Core")).toBe(
      "addons/VaultUI/Core/Kernel.lua",
    );
  });

  test("returns null outside the repository and for the root itself", () => {
    expect(repoPath("/elsewhere/a.lua", "/repo")).toBeNull();
    expect(repoPath("/repo", "/repo")).toBeNull();
  });
});

describe("isSkipped", () => {
  test("skips downloads, installs, packages and third-party copies", () => {
    expect(isSkipped(".cache/wow-ui-source/Interface/x.lua")).toBe(true);
    expect(isSkipped("node_modules/a/readme.md")).toBe(true);
    expect(isSkipped("dist/VaultUI-0.1.0.zip")).toBe(true);
    expect(isSkipped("reference/Other/x.lua")).toBe(true);
    expect(isSkipped("addons/VaultComponentsLib/Libs/LibStub/LibStub.lua")).toBe(true);
  });

  test("keeps our own files", () => {
    expect(isSkipped("addons/!LightningBug/Capture.lua")).toBe(false);
    expect(isSkipped("docs/WORKLOG.md")).toBe(false);
  });
});

describe("planChecks", () => {
  test("Lua gets luacheck and the Lua 5.1 parse", () => {
    const plan = planChecks("addons/!LightningBug/Capture.lua", FULL);
    expect(plan.checks.map((check) => check.command)).toEqual([
      ["luacheck", "--no-color", "addons/!LightningBug/Capture.lua"],
      ["bun", "scripts/lua-parse.ts", "addons/!LightningBug/Capture.lua"],
    ]);
    expect(plan.notes).toEqual([]);
  });

  test("Lua without the tools gets notes and no checks", () => {
    const plan = planChecks("tests/VaultUI/kernel_spec.lua", BARE);
    expect(plan.checks).toEqual([]);
    expect(plan.notes).toHaveLength(2);
  });

  test("Markdown prefers the rumdl that bun install pinned", () => {
    expect(planChecks("docs/glossary.md", FULL).checks[0]?.command).toEqual([
      "node_modules/.bin/rumdl",
      "check",
      "docs/glossary.md",
    ]);
  });

  test("Markdown falls back to rumdl on the PATH", () => {
    const plan = planChecks("CLAUDE.md", machine(["rumdl"], []));
    expect(plan.checks[0]?.command).toEqual(["rumdl", "check", "CLAUDE.md"]);
  });

  test("Markdown without rumdl gets a note", () => {
    const plan = planChecks("CLAUDE.md", BARE);
    expect(plan.checks).toEqual([]);
    expect(plan.notes).toHaveLength(1);
  });

  test("TypeScript and JSON get Biome only when node_modules exists", () => {
    for (const path of ["scripts/build.ts", ".claude/settings.json"]) {
      const plan = planChecks(path, FULL);
      expect(plan.checks[0]?.name).toBe("Biome");
      expect(plan.checks[0]?.command.at(-1)).toBe(path);
    }
    const bare = planChecks("scripts/build.ts", BARE);
    expect(bare.checks).toEqual([]);
    expect(bare.notes).toHaveLength(1);
  });

  test("other files and skipped folders get nothing", () => {
    for (const path of [
      "addons/VaultUI/VaultUI.toc",
      "addons/VaultUI/Media/icon.png",
      ".cache/wow-ui-source/a.lua",
    ]) {
      expect(planChecks(path, FULL)).toEqual({ checks: [], notes: [] });
    }
  });
});

describe("trimOutput", () => {
  test("keeps short output as it is", () => {
    expect(trimOutput("a\nb\n", 5)).toBe("a\nb");
  });

  test("cuts long output and says how much", () => {
    expect(trimOutput("1\n2\n3\n4", 2)).toBe("1\n2\n... 2 more lines");
  });
});

describe("formatReport", () => {
  const luacheck = { name: "luacheck", command: ["luacheck"] };
  const parse = { name: "Lua 5.1 parse", command: ["bun"] };

  test("returns null when every check passed", () => {
    expect(formatReport("a.lua", [{ check: luacheck, exitCode: 0, output: "ok" }])).toBeNull();
  });

  test("names the file and each failed check with its output", () => {
    const report = formatReport("a.lua", [
      { check: luacheck, exitCode: 1, output: "a.lua:3:7: unused variable x" },
      { check: parse, exitCode: 0, output: "" },
    ]);
    expect(report).toContain("problems in a.lua");
    expect(report).toContain("luacheck (exit 1):");
    expect(report).toContain("unused variable x");
    expect(report).not.toContain("Lua 5.1 parse");
  });
});
