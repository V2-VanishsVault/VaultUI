#!/usr/bin/env bun
/**
 * Checking and packaging the AddOns (ADR-0011). Lua is not compiled: "building" an AddOn means
 * checking its .toc and zipping its folder with the license.
 *
 *   bun scripts/build.ts list                    every AddOn, one per line
 *   bun scripts/build.ts check [AddOn...]        validate .toc files (default: all)
 *   bun scripts/build.ts version <AddOn>         print the .toc version
 *   bun scripts/build.ts package <AddOn>         write dist/<component>-<version>.zip
 *
 * <AddOn> is a folder name, component or commit scope: VaultUI, LightningBug, lbug, components.
 */
import { spawnSync } from "node:child_process";
import {
  cpSync,
  existsSync,
  lstatSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { join, relative, resolve } from "node:path";
import { ADDONS, type AddOn, findAddOn } from "./addons.ts";
import { parseToc, SEMVER } from "./toc.ts";

const ROOT = resolve(import.meta.dir, "..");

/** The Interface version every .toc must declare (ADR-0004). */
export const INTERFACE = "16001";

/** Required "## " fields in every .toc. */
export const REQUIRED_FIELDS = [
  "Interface",
  "Title",
  "Notes",
  "Author",
  "Version",
  "Category",
  "IconTexture",
];

/** Files and folders in an AddOn folder that never ship. */
export const DEV_ONLY = new Set(["CLAUDE.md", ".claude", "contracts", ".DS_Store"]);

/** The version string in an AddOn's Lua version file, or null. */
export function luaVersion(source: string): string | null {
  return /VERSION\s*=\s*"([^"]+)"\s*--\s*x-release-please-version/.exec(source)?.[1] ?? null;
}

function versionFile(addon: AddOn, root = ROOT): string {
  const core = join(root, addon.dir, "Core", "Version.lua");
  return existsSync(core) ? core : join(root, addon.dir, "Version.lua");
}

function symlinksUnder(dir: string): string[] {
  const found: string[] = [];
  for (const entry of readdirSync(dir)) {
    const path = join(dir, entry);
    const stat = lstatSync(path);
    if (stat.isSymbolicLink()) found.push(path);
    else if (stat.isDirectory()) found.push(...symlinksUnder(path));
  }
  return found;
}

/** A file name that holds a license or notice: NOTICE, LICENSE or COPYING, with any extension. */
const NOTICE_NAME = /^(NOTICE|LICENSE|COPYING)(\.|$)/;

/**
 * License and notice files (NOTICE.*, LICENSE.*, COPYING.*) in the folders of an AddOn, as sorted
 * "/" paths. Development files are skipped, and so is the AddOn's own top folder, whose LICENSE
 * the package writes (licenseText).
 */
export function noticesUnder(dir: string, base = dir): string[] {
  const found: string[] = [];
  for (const entry of readdirSync(dir)) {
    if (DEV_ONLY.has(entry)) continue;
    const path = join(dir, entry);
    const stat = lstatSync(path);
    if (stat.isDirectory()) found.push(...noticesUnder(path, base));
    else if (dir !== base && NOTICE_NAME.test(entry)) {
      found.push(relative(base, path).split("\\").join("/"));
    }
  }
  return found.sort();
}

/**
 * The LICENSE file packaged with an AddOn: the repository's MIT license, plus every license or
 * notice file in its folders (LibStub, the V2 palette: ADR-0024), each of which covers the files
 * in its own folder.
 */
export function licenseText(addon: AddOn, root = ROOT): string {
  const mit = readFileSync(join(root, "LICENSE"), "utf8");
  const notices = noticesUnder(join(root, addon.dir));
  if (notices.length === 0) return mit;
  return [
    mit.trimEnd(),
    "",
    "---",
    "",
    "Some files in this AddOn are not covered by the MIT license above. Each file listed",
    "below is the license or notice for the files in its own folder:",
    "",
    ...notices.map((path) => `- ${path}`),
    "",
  ].join("\n");
}

/** Every problem with one AddOn's folder and .toc; empty when it is fine. */
export function checkAddOn(addon: AddOn, root = ROOT): string[] {
  const problems: string[] = [];
  const dir = join(root, addon.dir);
  const tocPath = join(dir, `${addon.name}.toc`);
  if (!existsSync(tocPath)) return [`${addon.name}: missing ${addon.dir}/${addon.name}.toc`];

  const toc = parseToc(readFileSync(tocPath, "utf8"));
  for (const field of REQUIRED_FIELDS) {
    if (!toc.metadata.get(field)) problems.push(`${addon.name}: .toc lacks "## ${field}:"`);
  }
  const iface = toc.metadata.get("Interface");
  if (iface && iface !== INTERFACE) {
    problems.push(`${addon.name}: Interface is ${iface}; Forever is ${INTERFACE} (ADR-0004)`);
  }
  const version = toc.metadata.get("Version") ?? "";
  if (version && !SEMVER.test(version)) {
    problems.push(`${addon.name}: Version "${version}" is not MAJOR.MINOR.PATCH`);
  }
  if (version && !toc.versionMarked) {
    problems.push(
      `${addon.name}: wrap "## Version:" in "# x-release-please-start-version" / "# x-release-please-end"`,
    );
  }
  const vfile = versionFile(addon, root);
  if (!existsSync(vfile)) {
    problems.push(`${addon.name}: missing Version.lua (Core/Version.lua or Version.lua)`);
  } else {
    const lua = luaVersion(readFileSync(vfile, "utf8"));
    if (!lua)
      problems.push(`${addon.name}: ${vfile} lacks VERSION = "x.y.z" -- x-release-please-version`);
    else if (version && lua !== version) {
      problems.push(`${addon.name}: Version.lua says ${lua}, the .toc says ${version}`);
    }
  }
  if (toc.files.length === 0) problems.push(`${addon.name}: the .toc loads no files`);
  for (const file of toc.files) {
    if (!existsSync(join(dir, file)))
      problems.push(`${addon.name}: .toc lists missing file ${file}`);
  }
  for (const doc of ["README.md", "CHANGELOG.md"]) {
    if (!existsSync(join(dir, doc))) problems.push(`${addon.name}: missing ${doc}`);
  }
  for (const link of symlinksUnder(dir))
    problems.push(`${addon.name}: symlink in the AddOn: ${link}`);
  return problems;
}

export function tocVersion(addon: AddOn, root = ROOT): string {
  const toc = parseToc(readFileSync(join(root, addon.dir, `${addon.name}.toc`), "utf8"));
  return toc.metadata.get("Version") ?? "0.0.0";
}

/** Copies the AddOn (minus development files) and the license into dist/, then zips it. */
export function packageAddOn(addon: AddOn, root = ROOT): string {
  const problems = checkAddOn(addon, root);
  if (problems.length > 0) throw new Error(problems.join("\n"));
  const version = tocVersion(addon, root);
  const dist = join(root, "dist");
  const stage = join(dist, "stage");
  const target = join(stage, addon.name);
  rmSync(target, { recursive: true, force: true });
  mkdirSync(stage, { recursive: true });
  cpSync(join(root, addon.dir), target, {
    recursive: true,
    filter: (src) => !DEV_ONLY.has(src.split("/").at(-1) ?? ""),
  });
  writeFileSync(join(target, "LICENSE"), licenseText(addon, root));
  const zip = join(dist, `${addon.component}-${version}.zip`);
  rmSync(zip, { force: true });
  const result = spawnSync("zip", ["-r", "-X", "-q", zip, addon.name], {
    cwd: stage,
    stdio: "inherit",
  });
  if (result.status !== 0) throw new Error(`zip failed for ${addon.name}`);
  return zip;
}

function resolveAddOns(keys: string[]): AddOn[] {
  if (keys.length === 0) return [...ADDONS];
  return keys.map((key) => {
    const addon = findAddOn(key);
    if (!addon) {
      console.error(
        `build: no AddOn called "${key}". Known: ${ADDONS.map((a) => a.name).join(", ")}`,
      );
      process.exit(1);
    }
    return addon;
  });
}

if (import.meta.main) {
  const [command, ...rest] = process.argv.slice(2);
  switch (command) {
    case "list":
      for (const addon of ADDONS) console.log(addon.name);
      break;
    case "check": {
      const problems = resolveAddOns(rest).flatMap((addon) => checkAddOn(addon));
      for (const problem of problems) console.error(problem);
      if (problems.length > 0) process.exit(1);
      console.log("build check: OK");
      break;
    }
    case "version":
      console.log(tocVersion(resolveAddOns(rest.slice(0, 1))[0] as AddOn));
      break;
    case "package": {
      try {
        console.log(packageAddOn(resolveAddOns(rest.slice(0, 1))[0] as AddOn));
      } catch (error) {
        console.error(`build: ${(error as Error).message}`);
        process.exit(1);
      }
      break;
    }
    default:
      console.error(
        "usage: bun scripts/build.ts list | check [AddOn...] | version <AddOn> | package <AddOn>",
      );
      process.exit(1);
  }
}
