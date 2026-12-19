import { describe, expect, test } from "bun:test";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, normalize, relative } from "node:path";
import { ADDONS, type AddOn, findAddOn, SHARED_PATHS } from "./addons.ts";
import { isAffected } from "./affected.ts";
import { checkAddOn, licenseText, luaVersion } from "./build.ts";
import { parseToc } from "./toc.ts";

const GOOD_TOC = [
  "## Interface: 16001",
  "## Title: Demo",
  "## Notes: A demo",
  "## Author: Someone",
  "## Category: Demo",
  "## IconTexture: Interface\\Icons\\INV_Misc_QuestionMark",
  "# x-release-please-start-version",
  "## Version: 0.1.0",
  "# x-release-please-end",
  "",
  "Core\\Version.lua",
  "Init.lua",
].join("\n");

function fixture(
  toc: string,
  versionLua = 'local VERSION = "0.1.0" -- x-release-please-version',
): { root: string; addon: AddOn } {
  const root = mkdtempSync(join(tmpdir(), "vaultui-build-"));
  const dir = join(root, "addons", "Demo");
  mkdirSync(join(dir, "Core"), { recursive: true });
  writeFileSync(join(dir, "Demo.toc"), toc);
  writeFileSync(join(dir, "Core", "Version.lua"), versionLua);
  writeFileSync(join(dir, "Init.lua"), "");
  writeFileSync(join(dir, "README.md"), "# Demo\n");
  writeFileSync(join(dir, "CHANGELOG.md"), "# Changelog\n");
  const addon: AddOn = {
    name: "Demo",
    dir: "addons/Demo",
    component: "Demo",
    scope: "demo",
    workflow: "demo.yml",
    check: "Demo CI",
  };
  return { root, addon };
}

describe("parseToc", () => {
  test("reads metadata, files and the version markers", () => {
    const toc = parseToc(GOOD_TOC);
    expect(toc.metadata.get("Interface")).toBe("16001");
    expect(toc.files).toEqual(["Core/Version.lua", "Init.lua"]);
    expect(toc.versionMarked).toBe(true);
  });
});

describe("checkAddOn", () => {
  test("passes a well-formed AddOn", () => {
    const { root, addon } = fixture(GOOD_TOC);
    expect(checkAddOn(addon, root)).toEqual([]);
  });

  test("reports a wrong Interface, a missing file and a version mismatch", () => {
    const toc = GOOD_TOC.replace("16001", "120001").replace("Init.lua", "Missing.lua");
    const { root, addon } = fixture(toc, 'local VERSION = "0.2.0" -- x-release-please-version');
    const problems = checkAddOn(addon, root).join("\n");
    expect(problems).toContain("Interface is 120001");
    expect(problems).toContain("missing file Missing.lua");
    expect(problems).toContain("Version.lua says 0.2.0");
  });

  test("requires the release-please markers around the version", () => {
    const toc = GOOD_TOC.replace("# x-release-please-start-version\n", "");
    const { root, addon } = fixture(toc);
    expect(checkAddOn(addon, root).join("\n")).toContain("x-release-please-start-version");
  });
});

describe("luaVersion", () => {
  test("reads the marked VERSION", () => {
    expect(luaVersion('local VERSION = "1.4.2" -- x-release-please-version')).toBe("1.4.2");
    expect(luaVersion('local VERSION = "1.4.2"')).toBeNull();
  });
});

describe("licenseText", () => {
  test("is the repository's license alone when the AddOn has no notices", () => {
    const { root, addon } = fixture(GOOD_TOC);
    writeFileSync(join(root, "LICENSE"), "MIT License\n");
    expect(licenseText(addon, root)).toBe("MIT License\n");
  });

  test("lists every license or notice file in the AddOn's folders, skipping development files", () => {
    const { root, addon } = fixture(GOOD_TOC);
    writeFileSync(join(root, "LICENSE"), "MIT License\n");
    const dir = join(root, "addons", "Demo");
    mkdirSync(join(dir, "Palettes", "V2"), { recursive: true });
    mkdirSync(join(dir, "Libs", "LibStub"), { recursive: true });
    mkdirSync(join(dir, "contracts"), { recursive: true });
    writeFileSync(join(dir, "Palettes", "V2", "NOTICE.md"), "notice");
    writeFileSync(join(dir, "Libs", "LibStub", "NOTICE.txt"), "notice");
    writeFileSync(join(dir, "Palettes", "V2", "LICENSE.md"), "license");
    mkdirSync(join(dir, "Libs", "Foo"), { recursive: true });
    writeFileSync(join(dir, "Libs", "Foo", "LICENSE"), "license");
    writeFileSync(join(dir, "contracts", "NOTICE.md"), "never shipped");
    writeFileSync(join(dir, "LICENSE"), "replaced by the packaged LICENSE");
    const text = licenseText(addon, root);
    expect(text.startsWith("MIT License\n")).toBe(true);
    expect(text).toContain(
      "Each file listed\nbelow is the license or notice for the files in its own folder:",
    );
    expect(text).toContain(
      "- Libs/Foo/LICENSE\n- Libs/LibStub/NOTICE.txt\n- Palettes/V2/LICENSE.md\n- Palettes/V2/NOTICE.md\n",
    );
    expect(text).not.toContain("contracts");
    expect(text).not.toContain("\n- LICENSE");
  });
});

describe("findAddOn and isAffected", () => {
  test("finds AddOns by name, component or scope", () => {
    expect(findAddOn("LightningBug")?.name).toBe("!LightningBug");
    expect(findAddOn("lbug")?.name).toBe("!LightningBug");
    expect(findAddOn("components")?.name).toBe("VaultComponentsLib");
    expect(findAddOn("nope")).toBeUndefined();
  });

  test("an AddOn is affected by its own files, its tests and shared paths only", () => {
    const vaultui = ADDONS.find((a) => a.name === "VaultUI") as AddOn;
    expect(isAffected(vaultui, ["addons/VaultUI/Core/Kernel.lua"])).toBe(true);
    expect(isAffected(vaultui, ["tests/VaultUI/kernel_spec.lua"])).toBe(true);
    expect(isAffected(vaultui, ["scripts/build.ts"])).toBe(true);
    expect(isAffected(vaultui, ["addons/!LightningBug/Init.lua", "docs/plan/PLAN.md"])).toBe(false);
  });

  test("the library and the V2 palette sources re-run every AddOn whose specs load them", () => {
    const byName = (name: string) => ADDONS.find((a) => a.name === name) as AddOn;
    const lib = byName("VaultComponentsLib");
    const vaultui = byName("VaultUI");
    const lbug = byName("!LightningBug");
    for (const file of ["tools/v2-palette/palette.tokens.json", "scripts/palette.ts"]) {
      expect(isAffected(lib, [file])).toBe(true);
      expect(isAffected(vaultui, [file])).toBe(true);
      expect(isAffected(lbug, [file])).toBe(true);
    }
    expect(isAffected(vaultui, ["addons/VaultComponentsLib/Core/Theme.lua"])).toBe(true);
    expect(isAffected(lbug, ["addons/VaultComponentsLib/Core/Theme.lua"])).toBe(true);
    expect(isAffected(lib, ["addons/VaultUI/Modules/Style.lua"])).toBe(false);
    expect(isAffected(lib, ["tools/forever-api/index.ts"])).toBe(false);
  });
});

describe("SHARED_PATHS and extraPaths", () => {
  const root = join(import.meta.dir, "..");

  test("name paths that exist", () => {
    const paths = [...SHARED_PATHS, ...ADDONS.flatMap((addon) => addon.extraPaths ?? [])];
    for (const path of paths) {
      expect({ path, exists: existsSync(join(root, path)) }).toEqual({ path, exists: true });
    }
  });

  test("list every local module and data file a shared script loads", () => {
    for (const path of SHARED_PATHS.filter((p) => p.startsWith("scripts/") && p.endsWith(".ts"))) {
      const source = readFileSync(join(root, path), "utf8");
      const loaded = [
        ...[...source.matchAll(/from "(\.{1,2}\/[^"]+)"/g)].map((m) => m[1]),
        ...[...source.matchAll(/join\(import\.meta\.dir, "([^"]+)"\)/g)].map((m) => `./${m[1]}`),
      ];
      for (const target of loaded) {
        const file = relative(root, normalize(join(root, dirname(path), target)));
        expect({ from: path, file, listed: SHARED_PATHS.includes(file) }).toEqual({
          from: path,
          file,
          listed: true,
        });
      }
    }
  });
});
