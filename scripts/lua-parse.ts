#!/usr/bin/env bun
/**
 * Lua 5.1 syntax gate. WoW: Forever runs Lua 5.1; LuaJIT and luacheck both accept newer syntax
 * (goto, number suffixes), so a real Lua 5.1 parser is the only reliable check.
 *
 *   bun scripts/lua-parse.ts addons tests
 *
 * 1. With luac5.1 (or a luac that reports 5.1) on PATH: `luac -p` on every file.
 * 2. Without one: LuaJIT's parser, with a warning. In CI (CI=true) a missing Lua 5.1 is an error.
 * Either way, a token scan flags Lua 5.2+ syntax.
 */
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { luaFiles } from "./lua-files.ts";
import { newerSyntax } from "./lua-lex.ts";

function onPath(command: string): boolean {
  return spawnSync("sh", ["-c", `command -v ${command}`], { stdio: "ignore" }).status === 0;
}

/** The name of a Lua 5.1 compiler on PATH, or null. */
export function findLuac51(): string | null {
  for (const candidate of ["luac5.1", "luac51", "luac"]) {
    if (!onPath(candidate)) continue;
    const version = spawnSync(candidate, ["-v"], { encoding: "utf8" });
    if (`${version.stdout}${version.stderr}`.includes("Lua 5.1")) return candidate;
  }
  return null;
}

function parseWithLuac(luac: string, file: string): string | null {
  const result = spawnSync(luac, ["-p", file], { encoding: "utf8" });
  return result.status === 0 ? null : result.stderr.trim() || `${file}: failed to parse`;
}

function parseWithLuaJIT(file: string): string | null {
  const script = `local f, err = loadfile(${JSON.stringify(file)}) if not f then io.stderr:write(err) os.exit(1) end`;
  const result = spawnSync("luajit", ["-e", script], { encoding: "utf8" });
  return result.status === 0 ? null : result.stderr.trim() || `${file}: failed to parse`;
}

if (import.meta.main) {
  const args = process.argv.slice(2);
  const files = luaFiles(args.length > 0 ? args : ["addons", "tests"]);
  const problems: string[] = [];
  const luac = findLuac51();

  if (!luac) {
    if (process.env.CI) {
      console.error("lua-parse: no Lua 5.1 compiler (luac5.1) found; CI must install lua5.1");
      process.exit(1);
    }
    console.warn(
      "lua-parse: no Lua 5.1 compiler found; using LuaJIT plus a Lua 5.2+ syntax scan. CI runs the real check.",
    );
  }

  for (const file of files) {
    const error = luac ? parseWithLuac(luac, file) : parseWithLuaJIT(file);
    if (error) problems.push(error);
    for (const issue of newerSyntax(readFileSync(file, "utf8"))) {
      problems.push(`${file}:${issue.line}: ${issue.message}`);
    }
  }

  if (problems.length > 0) {
    for (const problem of problems) console.error(problem);
    process.exit(1);
  }
  console.log(`lua-parse: ${files.length} file(s) OK (${luac ?? "LuaJIT + scan"})`);
}
