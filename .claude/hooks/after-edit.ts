#!/usr/bin/env bun
/**
 * Claude Code PostToolUse hook (matcher "Edit|Write"): checks the one file Claude just wrote.
 *
 *   .lua                 luacheck, then a real Lua 5.1 parse (scripts/lua-parse.ts), because
 *                        luacheck and LuaJIT accept Lua 5.2+ syntax the game rejects (ADR-0017)
 *   .md                  rumdl with the repository's .rumdl.toml
 *   .ts, .json and kin   Biome, once `bun install` has made node_modules
 *
 * Problems go to stderr with exit code 2: Claude Code shows that to Claude, which fixes them in
 * the same turn. The edit itself is never undone. A missing tool never blocks: the hook prints
 * one line about it and exits 0. CI runs the same checks over the whole repository.
 *
 * This is a Claude Code hook. Git hooks live in .husky/ and scripts/hooks/; WoW hooks
 * (hooksecurefunc) live in the AddOns. Same word, three systems.
 */
import { existsSync } from "node:fs";
import { extname, isAbsolute, relative, resolve, sep } from "node:path";

const ROOT = resolve(import.meta.dir, "..", "..");
/** Longest output kept per check, so one noisy file cannot flood the conversation. */
const MAX_OUTPUT_LINES = 40;
/** Per check. The hook's own timeout in .claude/settings.json is longer. */
const CHECK_TIMEOUT_MS = 20_000;

/** Paths that are not ours to lint: downloads, installs, packages, third-party copies. */
const SKIPPED_PATHS: readonly RegExp[] = [
  /^\.cache\//,
  /^node_modules\//,
  /^dist\//,
  /^reference\//,
  /^addons\/[^/]+\/Libs\//,
];

const BIOME_EXTENSIONS = new Set([
  ".ts",
  ".tsx",
  ".js",
  ".jsx",
  ".mjs",
  ".cjs",
  ".json",
  ".jsonc",
  ".css",
]);

export type Check = {
  /** Short name for the report. */
  name: string;
  /** Command and arguments, run from the repository root. */
  command: string[];
};

export type Plan = {
  checks: Check[];
  /** One line per check that could not run, such as a tool that is not installed. */
  notes: string[];
};

/** What the planner may ask about the machine. Tests pass a fake. */
export type Environment = {
  /** True when an executable is on the PATH. */
  hasCommand: (name: string) => boolean;
  /** True when a repository-relative path exists. */
  exists: (path: string) => boolean;
};

export type Result = {
  check: Check;
  exitCode: number;
  output: string;
};

/** The edited file's path from the hook payload, or null when the payload has none. */
export function editedFilePath(payload: unknown): string | null {
  if (!payload || typeof payload !== "object") return null;
  const input = (payload as { tool_input?: { file_path?: unknown } }).tool_input;
  const path = input?.file_path;
  return typeof path === "string" && path.length > 0 ? path : null;
}

/**
 * The path relative to the repository root, with forward slashes, or null when the file is
 * outside the repository (or is the root itself). A relative path is read against `cwd`.
 */
export function repoPath(filePath: string, root: string, cwd: string = root): string | null {
  const absolute = isAbsolute(filePath) ? filePath : resolve(cwd, filePath);
  const rel = relative(root, absolute);
  if (!rel || rel.startsWith("..") || isAbsolute(rel)) return null;
  return rel.split(sep).join("/");
}

/** True for files under folders the repository does not lint. */
export function isSkipped(path: string): boolean {
  return SKIPPED_PATHS.some((pattern) => pattern.test(path));
}

/** Prefers the copy `bun install` pinned in node_modules, then one on the PATH. */
function localOrGlobal(name: string, env: Environment): string | null {
  const local = `node_modules/.bin/${name}`;
  if (env.exists(local)) return local;
  return env.hasCommand(name) ? name : null;
}

/** Which checks to run for one repository-relative path. */
export function planChecks(path: string, env: Environment): Plan {
  const plan: Plan = { checks: [], notes: [] };
  if (isSkipped(path)) return plan;
  const extension = extname(path).toLowerCase();

  if (extension === ".lua") {
    if (env.hasCommand("luacheck")) {
      plan.checks.push({ name: "luacheck", command: ["luacheck", "--no-color", path] });
    } else {
      plan.notes.push("luacheck is not installed, so the Lua lint was skipped.");
    }
    if (env.exists("scripts/lua-parse.ts")) {
      plan.checks.push({
        name: "Lua 5.1 parse",
        command: ["bun", "scripts/lua-parse.ts", path],
      });
    } else {
      plan.notes.push("scripts/lua-parse.ts does not exist yet, so the Lua 5.1 parse was skipped.");
    }
    return plan;
  }

  if (extension === ".md") {
    const rumdl = localOrGlobal("rumdl", env);
    if (rumdl) {
      plan.checks.push({ name: "rumdl", command: [rumdl, "check", path] });
    } else {
      plan.notes.push("rumdl is not installed, so the Markdown lint was skipped.");
    }
    return plan;
  }

  if (BIOME_EXTENSIONS.has(extension)) {
    if (env.exists("node_modules/.bin/biome")) {
      plan.checks.push({
        name: "Biome",
        command: [
          "node_modules/.bin/biome",
          "check",
          "--no-errors-on-unmatched",
          "--files-ignore-unknown=true",
          path,
        ],
      });
    } else {
      plan.notes.push(
        "node_modules is missing (run `bun install`), so the Biome check was skipped.",
      );
    }
  }

  return plan;
}

/** Keeps the first lines of a tool's output and says how many were cut. */
export function trimOutput(output: string, maxLines: number = MAX_OUTPUT_LINES): string {
  const lines = output.trimEnd().split("\n");
  if (lines.length <= maxLines) return lines.join("\n");
  const cut = lines.length - maxLines;
  return [...lines.slice(0, maxLines), `... ${cut} more line${cut === 1 ? "" : "s"}`].join("\n");
}

/** The stderr text Claude sees when at least one check failed, or null when all passed. */
export function formatReport(path: string, results: Result[], notes: string[] = []): string | null {
  const failed = results.filter((result) => result.exitCode !== 0);
  if (failed.length === 0) return null;
  const sections = failed.map((result) => {
    const body = trimOutput(result.output) || "(no output)";
    return `${result.check.name} (exit ${result.exitCode}):\n${body}`;
  });
  return [
    `after-edit checks found problems in ${path}:`,
    "",
    sections.join("\n\n"),
    ...(notes.length > 0 ? ["", ...notes] : []),
    "",
    "CI runs the same checks over the whole repository (`bun run lint`).",
  ].join("\n");
}

async function run(check: Check): Promise<Result> {
  const child = Bun.spawn(check.command, {
    cwd: ROOT,
    stdout: "pipe",
    stderr: "pipe",
    timeout: CHECK_TIMEOUT_MS,
  });
  const [stdout, stderr, exitCode] = await Promise.all([
    new Response(child.stdout).text(),
    new Response(child.stderr).text(),
    child.exited,
  ]);
  const timedOut = child.signalCode === "SIGTERM";
  const output = [stdout, stderr].filter((text) => text.trim()).join("\n");
  return {
    check,
    exitCode,
    output: timedOut ? `${output}\n(stopped after ${CHECK_TIMEOUT_MS / 1000} s)` : output,
  };
}

async function main(): Promise<number> {
  let payload: unknown;
  try {
    payload = JSON.parse(await new Response(Bun.stdin).text());
  } catch {
    return 0;
  }

  const filePath = editedFilePath(payload);
  if (!filePath) return 0;
  const cwd = (payload as { cwd?: unknown }).cwd;
  const path = repoPath(filePath, ROOT, typeof cwd === "string" ? cwd : ROOT);
  if (!path || !existsSync(resolve(ROOT, path))) return 0;

  const env: Environment = {
    hasCommand: (name) => Bun.which(name) !== null,
    exists: (relativePath) => existsSync(resolve(ROOT, relativePath)),
  };
  const plan = planChecks(path, env);
  const results = await Promise.all(plan.checks.map(run));

  const report = formatReport(path, results, plan.notes);
  if (report) {
    console.error(report);
    return 2;
  }
  if (plan.notes.length > 0) console.log(plan.notes.join("\n"));
  return 0;
}

if (import.meta.main) process.exit(await main());
