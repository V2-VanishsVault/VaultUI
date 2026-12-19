#!/usr/bin/env bun
/**
 * Puts this checkout into the game, so /reload plays what is on disk.
 *
 *   bun run dev:link --addons <path>      link every AddOn (and the dev-only VaultLab) into AddOns
 *   bun run dev:unlink --addons <path>    remove those links again
 *
 * The game's AddOns folder: --addons <path>, else $WOW_ADDONS. For WoW: Forever on this machine:
 *   set -x WOW_ADDONS "/Volumes/FTL/Gaming/World of Warcraft/_forever_/Interface/AddOns"
 *
 * Each AddOn is linked as AddOns/<Name> -> addons/<Name>. A real folder of the same name is never
 * touched: move it away first. Whatever branch is checked out is what the game loads.
 */
import {
  existsSync,
  lstatSync,
  readdirSync,
  readFileSync,
  readlinkSync,
  symlinkSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import { basename, dirname, join, resolve } from "node:path";
import { ADDONS } from "./addons.ts";

const ROOT = resolve(import.meta.dir, "..");
export const STATE_NAME = ".vaultui-dev-links.json";

function isLink(path: string): boolean {
  try {
    return lstatSync(path).isSymbolicLink();
  } catch {
    return false;
  }
}

function statePath(addons: string): string {
  return join(dirname(addons), STATE_NAME);
}

function readState(addons: string): string[] {
  const file = statePath(addons);
  return existsSync(file) ? (JSON.parse(readFileSync(file, "utf8")) as string[]) : [];
}

/** Name -> absolute folder for every AddOn this checkout can link. */
export function linkTargets(root = ROOT): Map<string, string> {
  const targets = new Map<string, string>();
  for (const addon of ADDONS) targets.set(addon.name, join(root, addon.dir));
  const toolsDir = join(root, "tools");
  if (existsSync(toolsDir)) {
    for (const name of readdirSync(toolsDir)) {
      if (existsSync(join(toolsDir, name, `${name}.toc`))) targets.set(name, join(toolsDir, name));
    }
  }
  return targets;
}

export function linkAll(addons: string, root = ROOT): string[] {
  const log: string[] = [];
  const state = new Set(readState(addons));
  for (const [name, target] of linkTargets(root)) {
    const at = join(addons, name);
    if (isLink(at)) {
      if (readlinkSync(at) === target) {
        log.push(`already linked: ${name}`);
        state.add(name);
        continue;
      }
      unlinkSync(at);
    } else if (existsSync(at)) {
      throw new Error(
        `${at} is a real folder, not a link. Move it out of AddOns, then run this again.`,
      );
    }
    symlinkSync(target, at);
    state.add(name);
    log.push(`linked: ${name} -> ${target}`);
  }
  writeFileSync(statePath(addons), `${JSON.stringify([...state].sort(), null, 2)}\n`);
  return log;
}

export function unlinkAll(addons: string): string[] {
  const log: string[] = [];
  for (const name of readState(addons)) {
    const at = join(addons, name);
    if (isLink(at)) {
      unlinkSync(at);
      log.push(`unlinked: ${name}`);
    }
  }
  if (existsSync(statePath(addons))) unlinkSync(statePath(addons));
  return log;
}

function arg(args: string[], flag: string): string | undefined {
  const i = args.indexOf(flag);
  return i >= 0 ? args[i + 1] : undefined;
}

if (import.meta.main) {
  const args = process.argv.slice(2);
  const addons = arg(args, "--addons") ?? process.env.WOW_ADDONS;
  if (!addons || basename(addons) !== "AddOns" || !existsSync(addons)) {
    console.error(
      "dev-link: give the game's Interface/AddOns folder: --addons <path>, or set WOW_ADDONS.",
    );
    process.exit(1);
  }
  try {
    const log = args[0] === "unlink" ? unlinkAll(addons) : linkAll(addons);
    for (const line of log) console.log(line);
    console.log("\nIn the game: /reload (or log in again if the list of AddOns changed).");
  } catch (error) {
    console.error(`dev-link: ${(error as Error).message}`);
    process.exit(1);
  }
}
