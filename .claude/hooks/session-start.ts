#!/usr/bin/env bun
/**
 * Claude Code SessionStart hook: prints facts about this checkout. Claude Code adds the output
 * to the session's context, so it states facts only and gives no instructions.
 *
 *   - the Blizzard UI source pin (tools/forever-api/pin.json) and whether the cache matches it
 *   - which lint and test tools are installed
 *   - the newest "Next:" line of docs/WORKLOG.md
 *
 * It never fails a session: anything it cannot read is reported as missing.
 */
import { existsSync, readFileSync } from "node:fs";
import { resolve } from "node:path";

const ROOT = resolve(import.meta.dir, "..", "..");
const PIN_FILE = "tools/forever-api/pin.json";
/** Written by tools/forever-api/fetch.ts: the commit the cache was downloaded at. */
const CACHE_MARKER = ".cache/wow-ui-source/.pin";
const WORKLOG = "docs/WORKLOG.md";
/** Longest "Next:" text printed; the WORKLOG has the rest. */
const MAX_NEXT_LENGTH = 400;

export type Pin = {
  repository?: string;
  branch?: string;
  commit: string;
  build?: string;
  date?: string;
};

export type Tool = {
  /** Name shown in the report. */
  label: string;
  /** True when it is installed. */
  found: boolean;
  /** What is lost without it, shown only when it is missing. */
  without?: string;
};

export type Facts = {
  pin: Pin | null;
  /** Commit the Blizzard source cache holds, or null when there is no cache. */
  cachedCommit: string | null;
  nodeModules: boolean;
  tools: Tool[];
  next: string | null;
};

/** Reads pin.json's fields, or returns null when they are not there. */
export function parsePin(raw: unknown): Pin | null {
  if (!raw || typeof raw !== "object") return null;
  const record = raw as Record<string, unknown>;
  const commit = record.commit ?? record.sha;
  if (typeof commit !== "string" || commit.length === 0) return null;
  const text = (value: unknown) => (typeof value === "string" && value ? value : undefined);
  return {
    repository: text(record.repository ?? record.repo),
    branch: text(record.branch),
    commit,
    build: text(record.build),
    date: text(record.date),
  };
}

/** One line describing the pin, with the commit shortened as Git shows it. */
export function describePin(pin: Pin): string {
  const source = [pin.repository, pin.branch].filter(Boolean).join(" ");
  const where = `${source ? `${source} @ ` : ""}${pin.commit.slice(0, 7)}`;
  const details = [pin.build && `build ${pin.build}`, pin.date].filter(Boolean).join(", ");
  return details ? `${where} (${details})` : where;
}

/** One line on the cache compared with the pin. */
export function describeCache(pin: Pin | null, cachedCommit: string | null): string {
  if (!cachedCommit) return "missing (`bun run api:fetch` downloads it)";
  if (!pin) return `present at ${cachedCommit.slice(0, 7)}; no pin to compare with`;
  return cachedCommit === pin.commit
    ? "present and matches the pin"
    : `present at ${cachedCommit.slice(0, 7)}, which is not the pinned commit (\`bun run api:fetch\` updates it)`;
}

/**
 * The newest "Next:" line in the work log, which is written newest first. Matches list items
 * ("- Next: ...") and plain lines ("Next: ..."), with or without bold.
 */
export function nextLine(worklog: string): string | null {
  for (const line of worklog.split("\n")) {
    const match = /^\s*(?:[-*]\s+)?(?:\*\*)?Next:(?:\*\*)?\s*(.+)$/.exec(line);
    if (match?.[1]) {
      const text = match[1].trim();
      return text.length > MAX_NEXT_LENGTH ? `${text.slice(0, MAX_NEXT_LENGTH - 3)}...` : text;
    }
  }
  return null;
}

/** The report, one fact per line. */
export function render(facts: Facts): string {
  const found = facts.tools.filter((tool) => tool.found).map((tool) => tool.label);
  const missing = facts.tools
    .filter((tool) => !tool.found)
    .map((tool) => (tool.without ? `${tool.label} (${tool.without})` : tool.label));
  const lines = [
    "VaultUI session facts (from .claude/hooks/session-start.ts):",
    `- Blizzard API pin: ${facts.pin ? describePin(facts.pin) : `none (${PIN_FILE} is missing or unreadable)`}`,
    `- Blizzard source cache (.cache/wow-ui-source): ${describeCache(facts.pin, facts.cachedCommit)}`,
    `- node_modules: ${facts.nodeModules ? "installed" : "missing (`bun install` has not run)"}`,
    `- Tools found: ${found.length > 0 ? found.join(", ") : "none"}`,
  ];
  if (missing.length > 0) lines.push(`- Tools missing: ${missing.join("; ")}`);
  lines.push(`- WORKLOG next step: ${facts.next ?? "no Next: line found in docs/WORKLOG.md"}`);
  return lines.join("\n");
}

function readText(path: string): string | null {
  try {
    return readFileSync(resolve(ROOT, path), "utf8");
  } catch {
    return null;
  }
}

function gatherFacts(): Facts {
  let pin: Pin | null = null;
  const pinText = readText(PIN_FILE);
  if (pinText) {
    try {
      pin = parsePin(JSON.parse(pinText));
    } catch {
      pin = null;
    }
  }
  const has = (name: string) => Bun.which(name) !== null;
  const local = (name: string) => existsSync(resolve(ROOT, "node_modules/.bin", name));
  const lua51 = has("lua5.1") || has("luac5.1");
  return {
    pin,
    cachedCommit: readText(CACHE_MARKER)?.trim() || null,
    nodeModules: existsSync(resolve(ROOT, "node_modules")),
    tools: [
      { label: "luacheck", found: has("luacheck"), without: "no Lua lint" },
      { label: "luajit", found: has("luajit"), without: "no Lua tests" },
      {
        label: "lua5.1/luac5.1",
        found: lua51,
        without: "the Lua 5.1 parse only warns",
      },
      { label: "stylua (node_modules/.bin)", found: local("stylua"), without: "no Lua formatting" },
      { label: "rumdl", found: local("rumdl") || has("rumdl"), without: "no Markdown lint" },
    ],
    next: nextLine(readText(WORKLOG) ?? ""),
  };
}

if (import.meta.main) {
  try {
    console.log(render(gatherFacts()));
  } catch (error) {
    console.log(`VaultUI session facts unavailable: ${String(error)}`);
  }
}
