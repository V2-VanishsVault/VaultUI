#!/usr/bin/env bun
/**
 * Did a change touch an AddOn? CI runs an AddOn's checks only when this prints "true".
 *
 *   bun scripts/affected.ts <AddOn> <base-sha> <head-sha>
 *
 * True when a file under the AddOn's folder, its test folder, its workflow, one of its extra paths
 * (scripts/addons.ts extraPaths) or any shared path (SHARED_PATHS) changed between the two commits. A missing or all-zero base
 * (a new branch's first push) counts as affected.
 */
import { spawnSync } from "node:child_process";
import { type AddOn, findAddOn, SHARED_PATHS } from "./addons.ts";

export function testDir(addon: AddOn): string {
  return `tests/${addon.name.replace(/^!/, "")}/`;
}

export function isAffected(addon: AddOn, changed: readonly string[]): boolean {
  const own = [
    `${addon.dir}/`,
    testDir(addon),
    `.github/workflows/${addon.workflow}`,
    ...(addon.extraPaths ?? []),
  ];
  return changed.some(
    (file) =>
      own.some((path) => (path.endsWith("/") ? file.startsWith(path) : file === path)) ||
      SHARED_PATHS.some((path) => (path.endsWith("/") ? file.startsWith(path) : file === path)),
  );
}

if (import.meta.main) {
  const [key, base, head] = process.argv.slice(2);
  const addon = key ? findAddOn(key) : undefined;
  if (!addon || !head) {
    console.error("usage: bun scripts/affected.ts <AddOn> <base-sha> <head-sha>");
    process.exit(1);
  }
  if (!base || /^0+$/.test(base)) {
    console.log("true");
    process.exit(0);
  }
  const diff = spawnSync("git", ["diff", "--name-only", base, head], { encoding: "utf8" });
  if (diff.status !== 0) {
    // Unknown base (for example a force-push): check rather than skip.
    console.log("true");
    process.exit(0);
  }
  console.log(isAffected(addon, diff.stdout.split("\n").filter(Boolean)) ? "true" : "false");
}
