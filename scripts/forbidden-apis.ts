#!/usr/bin/env bun
/**
 * Forbidden-API scan (ADR-0008, ADR-0016):
 * - `loadstring`, `RunScript`, `setfenv`, `getfenv` are never called outside the allowlist.
 * - A post-hook on a frame's method (`hooksecurefunc(frame, "Method", fn)`) carries a
 *   `hook-reason:` comment on the same line or the line above.
 *
 *   bun scripts/forbidden-apis.ts addons
 *
 * The allowlist is scripts/forbidden-apis.allow.json: [{ "file", "api", "reason" }].
 */
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { luaFiles } from "./lua-files.ts";
import { type Lexed, lex } from "./lua-lex.ts";

export const FORBIDDEN_CALLS = ["loadstring", "RunScript", "setfenv", "getfenv"] as const;

export type Allowed = { file: string; api: string; reason: string };
export type Finding = { file: string; line: number; message: string };

function allowed(allowlist: readonly Allowed[], file: string, api: string): boolean {
  return allowlist.some((entry) => entry.api === api && file.endsWith(entry.file));
}

function hasReason(lexed: Lexed, line: number): boolean {
  return lexed.comments.some(
    (comment) =>
      (comment.line === line || comment.line === line - 1) && /hook-reason:/.test(comment.text),
  );
}

/** Findings for one file's source. */
export function scan(file: string, source: string, allowlist: readonly Allowed[] = []): Finding[] {
  const lexed = lex(source);
  const { tokens } = lexed;
  const findings: Finding[] = [];

  tokens.forEach((token, i) => {
    if (token.kind !== "name") return;
    const next = tokens[i + 1];
    const prev = tokens[i - 1];
    // A call or a reference (passing the function around counts too), not a field like t.loadstring
    const isField = prev?.text === "." || prev?.text === ":";
    if ((FORBIDDEN_CALLS as readonly string[]).includes(token.text) && !isField) {
      if (!allowed(allowlist, file, token.text)) {
        findings.push({
          file,
          line: token.line,
          message: `\`${token.text}\` is forbidden (ADR-0008); add an allowlist entry with a reason if it is truly needed`,
        });
      }
      return;
    }
    // hooksecurefunc(obj, "Method", fn): three arguments means a method hook
    if (token.text === "hooksecurefunc" && next?.text === "(") {
      let depth = 0;
      let commas = 0;
      for (let j = i + 1; j < tokens.length; j++) {
        const t = tokens[j] as (typeof tokens)[number];
        if (t.text === "(" || t.text === "{" || t.text === "[") depth++;
        else if (t.text === ")" || t.text === "}" || t.text === "]") {
          depth--;
          if (depth === 0) break;
        } else if (t.text === "," && depth === 1) commas++;
      }
      if (commas >= 2 && !hasReason(lexed, token.line)) {
        findings.push({
          file,
          line: token.line,
          message:
            "frame-method post-hook needs a `-- hook-reason: ...` comment and an in-game check (ADR-0016)",
        });
      }
    }
  });
  return findings;
}

function loadAllowlist(): Allowed[] {
  const path = join(import.meta.dir, "forbidden-apis.allow.json");
  return existsSync(path) ? (JSON.parse(readFileSync(path, "utf8")) as Allowed[]) : [];
}

if (import.meta.main) {
  const args = process.argv.slice(2);
  const allowlist = loadAllowlist();
  const findings = luaFiles(args.length > 0 ? args : ["addons"]).flatMap((file) =>
    scan(file, readFileSync(file, "utf8"), allowlist),
  );
  for (const finding of findings) {
    console.error(`${finding.file}:${finding.line}: ${finding.message}`);
  }
  if (findings.length > 0) process.exit(1);
  console.log("forbidden-apis: OK");
}
