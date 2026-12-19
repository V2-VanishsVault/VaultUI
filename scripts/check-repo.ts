#!/usr/bin/env bun
/**
 * Keeps the repository's lists of AddOns in step (ADR-0011). Every folder under addons/ that has a
 * .toc must be:
 *
 *   - listed in scripts/addons.ts,
 *   - checked by its own workflow, which calls _check.yml for it and reports the job the branch
 *     rules require ("VaultUI CI"),
 *   - a release-please package with the right component, bumping its .toc and Version.lua,
 *   - in .release-please-manifest.json,
 *   - tested from tests/<Name> (the folder name without its "!").
 *
 *   bun scripts/check-repo.ts
 *
 * Prints every problem and exits 1 if there is any.
 */
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { join, resolve } from "node:path";
import { ADDONS, type AddOn } from "./addons.ts";

const ROOT = resolve(import.meta.dir, "..");

export const CONFIG_FILE = "release-please-config.json";
export const MANIFEST_FILE = ".release-please-manifest.json";
export const WORKFLOWS_DIR = ".github/workflows";

/** An `extra-files` entry: a path, or an object such as { "type": "generic", "path": "X.toc" }. */
export type ExtraFile = string | { type?: string; path?: string };

export type PackageConfig = { component?: string; "extra-files"?: ExtraFile[] };

export type ReleasePleaseConfig = { packages?: Record<string, PackageConfig> };

/** Everything the checks look at. readRepo gathers it from disk; tests build it by hand. */
export type RepoState = {
  /** Repository paths of the addons/* folders that hold a .toc file, e.g. "addons/VaultUI". */
  tocFolders: readonly string[];
  /** The AddOns scripts/addons.ts lists. */
  addons: readonly AddOn[];
  /** File name -> text, for every workflow in .github/workflows. */
  workflows: ReadonlyMap<string, string>;
  /** release-please-config.json, or null when it is missing or not JSON. */
  config: ReleasePleaseConfig | null;
  /** .release-please-manifest.json (path -> version), or null when it is missing or not JSON. */
  manifest: Record<string, unknown> | null;
  /** The folder names directly under tests/. */
  testFolders: ReadonlySet<string>;
};

const SEMVER = /^\d+\.\d+\.\d+$/;

/** The AddOn's test folder name under tests/: its folder name without the leading "!". */
export function testFolderName(addon: AddOn): string {
  return addon.name.replace(/^!/, "");
}

/** True when `key` names this AddOn the way findAddOn reads it: name, component or scope. */
export function refersTo(addon: AddOn, key: string): boolean {
  const wanted = key.replace(/^!/, "").toLowerCase();
  return [addon.name.replace(/^!/, ""), addon.component, addon.scope].some(
    (name) => name.toLowerCase() === wanted,
  );
}

function escapeRegExp(text: string): string {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

/** True when the workflow has a `name: <check>` line (quoted or not): the job branch rules need. */
export function hasJobNamed(workflow: string, check: string): boolean {
  const line = new RegExp(`^\\s*name:\\s*(["']?)${escapeRegExp(check)}\\1\\s*(#.*)?$`, "m");
  return line.test(workflow);
}

/** The values of the `addon:` inputs a workflow passes, for example to _check.yml. */
export function addonInputs(workflow: string): string[] {
  return [...workflow.matchAll(/^\s*addon:\s*(["']?)([^"'\s#]+)\1\s*(#.*)?$/gm)].map(
    (match) => match[2] ?? "",
  );
}

function extraFilePaths(config: PackageConfig): string[] {
  return (config["extra-files"] ?? []).map((file) =>
    typeof file === "string" ? file : (file.path ?? ""),
  );
}

function workflowProblems(addon: AddOn, workflows: ReadonlyMap<string, string>): string[] {
  const file = `${WORKFLOWS_DIR}/${addon.workflow}`;
  const text = workflows.get(addon.workflow);
  if (text === undefined) return [`${addon.name}: no workflow ${file}`];
  const problems: string[] = [];
  if (!hasJobNamed(text, addon.check)) {
    problems.push(
      `${addon.name}: ${file} has no job named "${addon.check}" (the branch rules require it)`,
    );
  }
  if (!text.includes("_check.yml") || !addonInputs(text).some((key) => refersTo(addon, key))) {
    problems.push(
      `${addon.name}: ${file} does not call _check.yml with "addon: ${addon.component}"`,
    );
  }
  return problems;
}

function releasePleaseProblems(addon: AddOn, config: ReleasePleaseConfig): string[] {
  const entry = config.packages?.[addon.dir];
  if (!entry) return [`${addon.name}: ${CONFIG_FILE} has no package "${addon.dir}"`];
  const problems: string[] = [];
  if (entry.component !== addon.component) {
    problems.push(
      `${addon.name}: ${CONFIG_FILE} gives "${addon.dir}" the component "${entry.component ?? ""}"; scripts/addons.ts says "${addon.component}"`,
    );
  }
  const extraFiles = extraFilePaths(entry);
  if (!extraFiles.includes(`${addon.name}.toc`)) {
    problems.push(`${addon.name}: ${CONFIG_FILE} extra-files must list ${addon.name}.toc`);
  }
  if (!extraFiles.some((path) => path === "Version.lua" || path.endsWith("/Version.lua"))) {
    problems.push(`${addon.name}: ${CONFIG_FILE} extra-files must list the AddOn's Version.lua`);
  }
  return problems;
}

function manifestProblems(addon: AddOn, manifest: Record<string, unknown>): string[] {
  if (!(addon.dir in manifest)) {
    return [`${addon.name}: ${MANIFEST_FILE} has no entry for "${addon.dir}"`];
  }
  const version = manifest[addon.dir];
  if (typeof version !== "string" || !SEMVER.test(version)) {
    return [
      `${addon.name}: ${MANIFEST_FILE} gives "${addon.dir}" the version ${JSON.stringify(version)}, not MAJOR.MINOR.PATCH`,
    ];
  }
  return [];
}

/** Every way the repository's lists of AddOns disagree; empty when they agree. */
export function findProblems(state: RepoState): string[] {
  const problems: string[] = [];
  const listed = new Set(state.addons.map((addon) => addon.dir));

  for (const folder of state.tocFolders) {
    if (!listed.has(folder)) {
      problems.push(`${folder} has a .toc but scripts/addons.ts does not list it`);
    }
  }
  if (!state.config) problems.push(`${CONFIG_FILE} is missing or is not valid JSON`);
  if (!state.manifest) problems.push(`${MANIFEST_FILE} is missing or is not valid JSON`);

  for (const addon of state.addons) {
    if (!state.tocFolders.includes(addon.dir)) {
      problems.push(`${addon.name}: scripts/addons.ts lists ${addon.dir}, but it holds no .toc`);
    }
    problems.push(...workflowProblems(addon, state.workflows));
    if (state.config) problems.push(...releasePleaseProblems(addon, state.config));
    if (state.manifest) problems.push(...manifestProblems(addon, state.manifest));
    if (!state.testFolders.has(testFolderName(addon))) {
      problems.push(`${addon.name}: no tests/${testFolderName(addon)} folder`);
    }
  }

  for (const path of Object.keys(state.config?.packages ?? {})) {
    if (!listed.has(path)) {
      problems.push(`${CONFIG_FILE} has a package "${path}" that scripts/addons.ts does not list`);
    }
  }
  for (const path of Object.keys(state.manifest ?? {})) {
    if (!listed.has(path)) {
      problems.push(`${MANIFEST_FILE} has an entry "${path}" that scripts/addons.ts does not list`);
    }
  }
  return problems;
}

function subfolders(dir: string): string[] {
  if (!existsSync(dir)) return [];
  return readdirSync(dir).filter((name) => statSync(join(dir, name)).isDirectory());
}

function readJson<T>(path: string): T | null {
  try {
    return JSON.parse(readFileSync(path, "utf8")) as T;
  } catch {
    return null;
  }
}

/** Gathers the RepoState of the repository at `root`. */
export function readRepo(root = ROOT, addons: readonly AddOn[] = ADDONS): RepoState {
  const tocFolders = subfolders(join(root, "addons"))
    .filter((name) => readdirSync(join(root, "addons", name)).some((file) => file.endsWith(".toc")))
    .map((name) => `addons/${name}`);
  const workflowsDir = join(root, WORKFLOWS_DIR);
  const workflows = new Map<string, string>();
  if (existsSync(workflowsDir)) {
    for (const file of readdirSync(workflowsDir)) {
      if (/\.ya?ml$/.test(file)) {
        workflows.set(file, readFileSync(join(workflowsDir, file), "utf8"));
      }
    }
  }
  return {
    tocFolders,
    addons,
    workflows,
    config: readJson<ReleasePleaseConfig>(join(root, CONFIG_FILE)),
    manifest: readJson<Record<string, unknown>>(join(root, MANIFEST_FILE)),
    testFolders: new Set(subfolders(join(root, "tests"))),
  };
}

if (import.meta.main) {
  const problems = findProblems(readRepo());
  for (const problem of problems) console.error(`check-repo: ${problem}`);
  if (problems.length > 0) process.exit(1);
  console.log("check-repo: OK");
}
