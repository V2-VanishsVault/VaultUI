import { describe, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { ADDONS, type AddOn } from "./addons.ts";
import {
  addonInputs,
  findProblems,
  hasJobNamed,
  type ReleasePleaseConfig,
  type RepoState,
  readRepo,
  refersTo,
  testFolderName,
} from "./check-repo.ts";

const ALPHA: AddOn = {
  name: "Alpha",
  dir: "addons/Alpha",
  component: "Alpha",
  scope: "alpha",
  workflow: "alpha.yml",
  check: "Alpha CI",
};

const BRAVO: AddOn = {
  name: "!Bravo",
  dir: "addons/!Bravo",
  component: "Bravo",
  scope: "bravo",
  workflow: "bravo.yml",
  check: "Bravo CI",
};

function workflowFor(addon: AddOn): string {
  return [
    `name: ${addon.component}`,
    "jobs:",
    "  check:",
    "    uses: ./.github/workflows/_check.yml",
    "    with:",
    `      addon: ${addon.component}`,
    "  ci:",
    `    name: ${addon.check}`,
    "    runs-on: ubuntu-latest",
    "",
  ].join("\n");
}

function configFor(addons: AddOn[]): ReleasePleaseConfig {
  return {
    packages: Object.fromEntries(
      addons.map((addon) => [
        addon.dir,
        {
          component: addon.component,
          "extra-files": [
            { type: "generic", path: `${addon.name}.toc` },
            { type: "generic", path: "Core/Version.lua" },
          ],
        },
      ]),
    ),
  };
}

/** A repository where everything agrees. */
function goodState(addons: AddOn[] = [ALPHA, BRAVO]): RepoState {
  return {
    tocFolders: addons.map((addon) => addon.dir),
    addons,
    workflows: new Map(addons.map((addon) => [addon.workflow, workflowFor(addon)])),
    config: configFor(addons),
    manifest: Object.fromEntries(addons.map((addon) => [addon.dir, "0.0.0"])),
    testFolders: new Set(addons.map(testFolderName)),
  };
}

describe("helpers", () => {
  test("testFolderName drops the leading !", () => {
    expect(testFolderName(BRAVO)).toBe("Bravo");
    expect(testFolderName(ALPHA)).toBe("Alpha");
  });

  test("refersTo accepts the folder name, component or scope", () => {
    for (const key of ["!Bravo", "Bravo", "bravo", "BRAVO"]) {
      expect(refersTo(BRAVO, key)).toBe(true);
    }
    expect(refersTo(BRAVO, "Alpha")).toBe(false);
  });

  test("hasJobNamed finds a job name, quoted or not, and nothing looser", () => {
    expect(hasJobNamed(workflowFor(ALPHA), "Alpha CI")).toBe(true);
    expect(hasJobNamed('    name: "Alpha CI" # required\n', "Alpha CI")).toBe(true);
    expect(hasJobNamed("    name: Alpha CI extra\n", "Alpha CI")).toBe(false);
    expect(hasJobNamed("# Alpha CI always reports\n", "Alpha CI")).toBe(false);
  });

  test("addonInputs reads every addon: input", () => {
    expect(addonInputs(workflowFor(BRAVO))).toEqual(["Bravo"]);
    expect(addonInputs("      addon: 'lbug' # scope\n      addon: \"Two\"\n")).toEqual([
      "lbug",
      "Two",
    ]);
  });
});

describe("findProblems", () => {
  test("passes a repository whose lists agree", () => {
    expect(findProblems(goodState())).toEqual([]);
  });

  test("reports an AddOn folder that scripts/addons.ts does not list", () => {
    const state = goodState();
    const problems = findProblems({
      ...state,
      tocFolders: [...state.tocFolders, "addons/Charlie"],
    });
    expect(problems).toEqual(["addons/Charlie has a .toc but scripts/addons.ts does not list it"]);
  });

  test("reports a listed AddOn without a .toc", () => {
    const problems = findProblems({ ...goodState(), tocFolders: [ALPHA.dir] });
    expect(problems).toEqual([
      "!Bravo: scripts/addons.ts lists addons/!Bravo, but it holds no .toc",
    ]);
  });

  test("reports a missing workflow", () => {
    const problems = findProblems({
      ...goodState(),
      workflows: new Map([["alpha.yml", workflowFor(ALPHA)]]),
    });
    expect(problems).toEqual(["!Bravo: no workflow .github/workflows/bravo.yml"]);
  });

  test("reports a workflow copied from another AddOn and not renamed", () => {
    const workflows = new Map([
      ["alpha.yml", workflowFor(ALPHA)],
      ["bravo.yml", workflowFor(ALPHA)],
    ]);
    expect(findProblems({ ...goodState(), workflows })).toEqual([
      '!Bravo: .github/workflows/bravo.yml has no job named "Bravo CI" (the branch rules require it)',
      '!Bravo: .github/workflows/bravo.yml does not call _check.yml with "addon: Bravo"',
    ]);
  });

  test("reports a missing release-please package and a wrong component", () => {
    const config = configFor([BRAVO]);
    const bravo = config.packages?.[BRAVO.dir];
    if (bravo) bravo.component = "!Bravo";
    expect(findProblems({ ...goodState(), config })).toEqual([
      'Alpha: release-please-config.json has no package "addons/Alpha"',
      '!Bravo: release-please-config.json gives "addons/!Bravo" the component "!Bravo"; scripts/addons.ts says "Bravo"',
    ]);
  });

  test("reports extra-files that would leave the .toc or Version.lua unbumped", () => {
    const config: ReleasePleaseConfig = {
      packages: {
        [ALPHA.dir]: { component: "Alpha", "extra-files": ["Core/Version.lua"] },
        [BRAVO.dir]: { component: "Bravo", "extra-files": ["!Bravo.toc"] },
      },
    };
    expect(findProblems({ ...goodState(), config })).toEqual([
      "Alpha: release-please-config.json extra-files must list Alpha.toc",
      "!Bravo: release-please-config.json extra-files must list the AddOn's Version.lua",
    ]);
  });

  test("reports a missing or malformed manifest entry", () => {
    const manifest = { [BRAVO.dir]: "v1" };
    expect(findProblems({ ...goodState(), manifest })).toEqual([
      'Alpha: .release-please-manifest.json has no entry for "addons/Alpha"',
      '!Bravo: .release-please-manifest.json gives "addons/!Bravo" the version "v1", not MAJOR.MINOR.PATCH',
    ]);
  });

  test("reports a missing test folder, looked up without the !", () => {
    const problems = findProblems({ ...goodState(), testFolders: new Set(["Alpha", "!Bravo"]) });
    expect(problems).toEqual(["!Bravo: no tests/Bravo folder"]);
  });

  test("reports release-please entries for AddOns that are not listed", () => {
    const state = goodState([ALPHA]);
    const problems = findProblems({
      ...state,
      config: configFor([ALPHA, BRAVO]),
      manifest: { ...state.manifest, "addons/!Bravo": "0.1.0" },
    });
    expect(problems).toEqual([
      'release-please-config.json has a package "addons/!Bravo" that scripts/addons.ts does not list',
      '.release-please-manifest.json has an entry "addons/!Bravo" that scripts/addons.ts does not list',
    ]);
  });

  test("reports missing or unreadable release-please files once each", () => {
    expect(findProblems({ ...goodState(), config: null, manifest: null })).toEqual([
      "release-please-config.json is missing or is not valid JSON",
      ".release-please-manifest.json is missing or is not valid JSON",
    ]);
  });
});

describe("readRepo", () => {
  test("gathers folders, workflows and release-please files from disk", () => {
    const root = mkdtempSync(join(tmpdir(), "vaultui-check-repo-"));
    mkdirSync(join(root, "addons", "!Bravo"), { recursive: true });
    writeFileSync(join(root, "addons", "!Bravo", "!Bravo.toc"), "## Interface: 16001\n");
    mkdirSync(join(root, "addons", "NoToc"), { recursive: true });
    mkdirSync(join(root, ".github", "workflows"), { recursive: true });
    writeFileSync(join(root, ".github", "workflows", "bravo.yml"), workflowFor(BRAVO));
    writeFileSync(join(root, ".github", "workflows", "notes.txt"), "not a workflow");
    mkdirSync(join(root, "tests", "Bravo"), { recursive: true });
    writeFileSync(join(root, "release-please-config.json"), JSON.stringify(configFor([BRAVO])));
    writeFileSync(join(root, ".release-please-manifest.json"), "{ not json");

    const state = readRepo(root, [BRAVO]);
    expect(state.tocFolders).toEqual(["addons/!Bravo"]);
    expect([...state.workflows.keys()]).toEqual(["bravo.yml"]);
    expect(state.testFolders).toEqual(new Set(["Bravo"]));
    expect(state.manifest).toBeNull();
    expect(findProblems(state)).toEqual([
      ".release-please-manifest.json is missing or is not valid JSON",
    ]);
  });
});

describe("this repository", () => {
  test("its workflows and release-please files match scripts/addons.ts", () => {
    const state = readRepo(resolve(import.meta.dir, ".."));
    // The AddOn and test folders are checked by `bun run check:repo` in CI; here only the files
    // this script's checks are written against.
    const problems = findProblems({
      ...state,
      tocFolders: ADDONS.map((addon) => addon.dir),
      testFolders: new Set(ADDONS.map(testFolderName)),
    });
    expect(problems).toEqual([]);
  });
});
