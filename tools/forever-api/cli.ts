#!/usr/bin/env bun
/**
 * What Blizzard's own docs say about a WoW: Forever API, at the pinned build.
 *
 *   bun run api <name>               UnitHealth, C_Timer.After, issecretvalue, UNIT_AURA,
 *                                    Enum.EditModeSystem, SetGradient, Texture:SetGradient
 *   bun run api <name> --kind <k>    only one kind: function, method, event, enum, table,
 *                                    predicate or system
 *   bun run api <name> --json        the index entries as JSON, for hooks and scripts
 *   bun run api:grep <pattern>       search the cached UI source (a regex; -i, --max N)
 *   bun run api diff <old> <new>     what changed between two index files (after a pin bump)
 *
 * Names match whole and ignoring case. With no whole match it lists up to 20 names that
 * contain the query. Needs `bun run api:fetch` once (tools/forever-api/README.md).
 *
 * Flags are printed exactly as the docs spell them, with a plain reading beside the ones we
 * understand. The docs have known oddities, so in-game checks decide disputed cases.
 */
import { spawn } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { extname, join } from "node:path";
import { createInterface } from "node:readline";
import type {
  ApiIndex,
  DocField,
  Entry,
  EventEntry,
  FunctionEntry,
  MethodEntry,
  PredicateEntry,
  SystemEntry,
  TableEntry,
} from "./fetch.ts";
import { INDEX_FILE, readPin, SOURCE_DIR } from "./fetch.ts";

export const KINDS = [
  "function",
  "method",
  "event",
  "enum",
  "table",
  "predicate",
  "system",
] as const;
export type Kind = (typeof KINDS)[number];

export type SystemItem = SystemEntry & { kind: "system"; qualified: string };
export type Item = Entry | SystemItem;

const FETCH_HINT = "Run `bun run api:fetch` first (it needs the network once).";
const CAUTION =
  "Flags are as the docs give them. The docs have known oddities (issecretvalue's SecretArguments), so test disputed cases in game.";
const NOT_DOCUMENTED =
  "Not documented doesn't mean missing: Blizzard's UI code (mixins, templates, Edit Mode) isn't in the docs. Try `bun run api:grep <name>`.";

// ---------------------------------------------------------------------------------------
// Matching
// ---------------------------------------------------------------------------------------

/** Lower-cased, trimmed, without a trailing "()". */
export function normalizeQuery(query: string): string {
  return query.trim().replace(/\(\)$/, "").toLowerCase();
}

/** Every name an item answers to. */
export function keysOf(item: Item): string[] {
  switch (item.kind) {
    case "function":
      return [item.qualified, item.name];
    case "method":
      return [item.qualified, item.name, `${item.objectType}.${item.name}`];
    case "event":
      return [item.name, item.docName];
    case "enum":
      return [item.qualified, item.name];
    case "system":
      return item.namespace ? [item.name, item.namespace] : [item.name];
    default:
      return [item.name];
  }
}

/** Everything in the index that can be looked up, in the order results are shown. */
export function itemsOf(index: ApiIndex): Item[] {
  const systems: SystemItem[] = index.systems.map((s) => ({
    ...s,
    kind: "system",
    qualified: s.namespace ?? s.name,
  }));
  return [
    ...index.functions,
    ...index.methods,
    ...index.events,
    ...index.tables,
    ...(index.predicates ?? []),
    ...systems,
  ];
}

export type LookupResult = {
  /** Items with a name equal to the query, ignoring case. */
  exact: Item[];
  /** With no exact match: items with a name containing the query, best first. */
  partial: Item[];
  /** How many partial matches there were before the limit. */
  partialTotal: number;
};

export function lookup(
  items: Item[],
  query: string,
  opts: { kind?: Kind; limit?: number } = {},
): LookupResult {
  const q = normalizeQuery(query);
  const limit = opts.limit ?? 20;
  const pool = opts.kind ? items.filter((item) => item.kind === opts.kind) : items;
  if (!q) return { exact: [], partial: [], partialTotal: 0 };
  const exact = pool.filter((item) => keysOf(item).some((key) => key.toLowerCase() === q));
  if (exact.length > 0) return { exact, partial: [], partialTotal: 0 };
  const scored: { item: Item; score: number }[] = [];
  for (const item of pool) {
    const keys = keysOf(item).map((key) => key.toLowerCase());
    if (!keys.some((key) => key.includes(q))) continue;
    // Names that start with the query first, then shorter names.
    const starts = keys.some((key) => key.startsWith(q) || key.includes(`.${q}`)) ? 0 : 1;
    scored.push({ item, score: starts * 10_000 + item.qualified.length });
  }
  scored.sort((a, b) => a.score - b.score || a.item.qualified.localeCompare(b.item.qualified));
  return {
    exact: [],
    partial: scored.slice(0, limit).map((s) => s.item),
    partialTotal: scored.length,
  };
}

// ---------------------------------------------------------------------------------------
// Formatting
// ---------------------------------------------------------------------------------------

function isExpr(value: unknown): value is { $expr: string; value?: unknown } {
  return typeof value === "object" && value !== null && "$expr" in value;
}

/** A doc value as Lua-ish text: true, 3, "text", Enum.SecretAspect.Text, [a, b], {k = v}. */
export function formatValue(value: unknown): string {
  if (isExpr(value)) return value.$expr;
  if (typeof value === "string") return JSON.stringify(value);
  if (Array.isArray(value)) return `[${value.map(formatValue).join(", ")}]`;
  if (typeof value === "object" && value !== null) {
    const parts = Object.entries(value).map(([k, v]) => `${k} = ${formatValue(v)}`);
    return `{ ${parts.join(", ")} }`;
  }
  return String(value);
}

const FIELD_KEYS = new Set([
  "Name",
  "Type",
  "Nilable",
  "Default",
  "InnerType",
  "KeyType",
  "Documentation",
  "EnumValue",
  "Value",
]);

/** One argument, return, payload value or field: `name?: Type<Inner> = default [Extra]`. */
export function formatField(field: DocField): string {
  let type = String(field.Type ?? "?");
  if (field.KeyType !== undefined && field.InnerType !== undefined) {
    type += `<${String(field.KeyType)}, ${String(field.InnerType)}>`;
  } else if (field.InnerType !== undefined) {
    type += `<${String(field.InnerType)}>`;
  }
  let text = `${field.Name ?? "?"}${field.Nilable === true ? "?" : ""}: ${type}`;
  if (field.Default !== undefined) text += ` = ${formatValue(field.Default)}`;
  if (field.Value !== undefined) text += ` = ${formatValue(field.Value)}`;
  const extras = Object.entries(field)
    .filter(([key]) => !FIELD_KEYS.has(key))
    .map(([key, value]) => {
      if (value === true) return key;
      return `${key}=${typeof value === "string" ? value : formatValue(value)}`;
    });
  if (extras.length > 0) text += ` [${extras.join(", ")}]`;
  return text;
}

function fieldDoc(field: DocField): string {
  const doc = field.Documentation;
  if (Array.isArray(doc)) return doc.join(" ");
  return typeof doc === "string" ? doc : "";
}

/**
 * A call signature. One line when it fits in `width` and no parameter carries notes;
 * otherwise one parameter per line, with its notes after `--`.
 */
export function formatSignature(
  callee: string,
  args: DocField[],
  returns: DocField[],
  width = 100,
): string[] {
  const argText = args.map(formatField);
  const retText = returns.map(formatField);
  const oneLine = `${callee}(${argText.join(", ")})${retText.length ? ` -> ${retText.join(", ")}` : ""}`;
  const hasDocs = [...args, ...returns].some((field) => fieldDoc(field) !== "");
  if (oneLine.length <= width && !hasDocs) return [oneLine];
  const withDoc = (field: DocField, text: string) => {
    const doc = fieldDoc(field);
    return doc ? `${text}  -- ${doc}` : text;
  };
  const lines = args.length === 0 ? [`${callee}()`] : [`${callee}(`];
  args.forEach((field, i) => {
    lines.push(withDoc(field, `  ${argText[i]},`));
  });
  if (args.length > 0) lines.push(")");
  if (returns.length > 0) {
    lines[lines.length - 1] += " ->";
    returns.forEach((field, i) => {
      lines.push(withDoc(field, `  ${retText[i]}`));
    });
  }
  return lines;
}

type FlagGroup = "secret" | "restriction" | "other";

/** Which heading a flag goes under. A predicate the docs define decides it; else the name. */
export function flagGroup(key: string, predicate?: PredicateEntry): FlagGroup {
  if (predicate) return predicate.predicateType === "Secret" ? "secret" : "restriction";
  if (/secret/i.test(key)) return "secret";
  if (
    /aspect|protected|restrict|^requires?|^check|hooks|^environment$|transliterator|focus/i.test(
      key,
    )
  ) {
    return "restriction";
  }
  return "other";
}

function aspectNames(value: unknown): string {
  const list = Array.isArray(value) ? value : [value];
  return list.map(formatValue).join(", ");
}

function argumentAspects(value: unknown): string {
  const list = Array.isArray(value) ? value : [value];
  return list
    .map((item) => {
      if (typeof item !== "object" || item === null) return formatValue(item);
      const { Argument, Aspect } = item as { Argument?: unknown; Aspect?: unknown };
      return `${String(Argument ?? "?")} (${formatValue(Aspect)})`;
    })
    .join(", ");
}

/** Plain readings of the flags the docs don't define themselves, in our own words. */
const READINGS: Record<string, (value: unknown) => string | null> = {
  SecretArguments: (value) =>
    ({
      AllowedWhenUntainted:
        "Takes secret arguments only from untainted (Blizzard) code. AddOn code is tainted, so passing a secret here fails.",
      AllowedWhenTainted: "Takes secret arguments, AddOn (tainted) code included.",
      NotAllowed: "Never takes secret arguments.",
    })[String(value)] ?? null,
  SecretReturns: (value) =>
    value === true
      ? "Its returns are flagged secret with no condition attached: expect secrets every time, in combat or not."
      : null,
  ReturnsNeverSecret: (value) => (value === true ? "Its returns are never secret." : null),
  SecretPayloads: (value) => (value === true ? "Some payload values arrive as secrets." : null),
  SecretReturnsForAspect: (value) =>
    `Returns are secret while the object has the secret aspect ${aspectNames(value)}.`,
  SecretArgumentsAddAspect: (value) =>
    `Passing a secret gives the object the secret aspect ${aspectNames(value)}.`,
  ChecksForbiddenAspects: (value) =>
    `Refused when this is forbidden on the argument: ${argumentAspects(value)}.`,
  AddsForbiddenAspects: (value) =>
    `Afterwards this is forbidden on the argument: ${argumentAspects(value)}.`,
  HasRestrictions: (value) =>
    value === true
      ? "Limited while the client's AddOn restrictions are on (combat, encounters, keystones, PvP)."
      : null,
  IsProtectedFunction: (value) =>
    value === true
      ? "Protected: calls from AddOn (tainted) code can be blocked, as in combat lockdown."
      : null,
  MayReturnNothing: (value) =>
    value === true ? "May return no values at all: check before using the result." : null,
  SecureHooksAllowed: (value) => (value === false ? "hooksecurefunc can't hook it." : null),
  Environment: (value) =>
    value === "SecureOnly" ? "Only Blizzard's secure code can call it; AddOns can't." : null,
};

const FAILURE_WORDS: Record<string, string> = {
  ReturnNothing: "returns nothing",
  Error: "raises an error",
  ReturnWithError: "returns with an error",
};

/** The flags of an entry, grouped, each with its reading when there is one. */
export function describeFlags(
  flags: Record<string, unknown>,
  predicates: Map<string, PredicateEntry>,
): Record<FlagGroup, string[]> {
  const out: Record<FlagGroup, string[]> = { secret: [], restriction: [], other: [] };
  for (const key of Object.keys(flags).sort()) {
    const value = flags[key];
    const predicate = predicates.get(key);
    const group = flagGroup(key, predicate);
    const mark = group === "other" ? " " : "!";
    out[group].push(`${mark} ${key} = ${formatValue(value)}`);
    const reading = READINGS[key]?.(value);
    if (reading) out[group].push(`      ${reading}`);
    if (predicate) {
      const failure = predicate.failureMode
        ? `; when not met it ${FAILURE_WORDS[predicate.failureMode] ?? predicate.failureMode}`
        : "";
      out[group].push(`      (${predicate.predicateType} predicate${failure})`);
      if (predicate.documentation.length > 0) {
        out[group].push(`      ${predicate.documentation.join(" ")}`);
      }
    }
  }
  return out;
}

function header(item: Item, title: string): string {
  const where = item.kind === "system" ? item.file : `system ${item.system}, ${item.file}`;
  return `${title}  [${item.kind}; ${where}]`;
}

function flagLines(
  flags: Record<string, unknown>,
  predicates: Map<string, PredicateEntry>,
): string[] {
  const groups = describeFlags(flags, predicates);
  const lines: string[] = [];
  const add = (title: string, list: string[]) => {
    if (list.length === 0) return;
    lines.push(`  ${title}:`);
    for (const line of list) lines.push(`    ${line}`);
  };
  add("SECRET VALUES", groups.secret);
  add("RESTRICTIONS", groups.restriction);
  add("Other flags", groups.other);
  return lines;
}

function docLines(documentation: string[]): string[] {
  return documentation.length > 0 ? [`  Docs: ${documentation.join(" ")}`] : [];
}

const MAX_FIELDS = 80;

function tableLines(entry: TableEntry): string[] {
  const lines: string[] = [];
  const { flags } = entry;
  if (entry.kind === "enum") {
    const range =
      flags.MinValue !== undefined
        ? `, ${formatValue(flags.MinValue)}..${formatValue(flags.MaxValue)}`
        : "";
    lines.push(`  ${entry.qualified}  (${entry.fields.length} values${range})`);
    for (const field of entry.fields.slice(0, MAX_FIELDS)) {
      lines.push(`    ${field.Name} = ${formatValue(field.EnumValue)}`);
    }
  } else {
    lines.push(`  ${entry.tableType} ${entry.name}`);
    const values = Array.isArray(flags.Values) ? (flags.Values as DocField[]) : [];
    for (const field of [...entry.fields, ...values].slice(0, MAX_FIELDS)) {
      const doc = fieldDoc(field);
      lines.push(`    ${formatField(field)}${doc ? `  -- ${doc}` : ""}`);
    }
  }
  const total = entry.fields.length + (Array.isArray(flags.Values) ? flags.Values.length : 0);
  if (total > MAX_FIELDS) lines.push(`    ... ${total - MAX_FIELDS} more (--json shows all)`);
  return lines;
}

const TABLE_SHOWN = new Set(["NumValues", "MinValue", "MaxValue", "Values"]);

/** Readable text for one item. */
export function formatItem(
  item: Item,
  predicates: Map<string, PredicateEntry>,
  index?: ApiIndex,
): string[] {
  switch (item.kind) {
    case "function":
    case "method": {
      const fn = item as FunctionEntry | MethodEntry;
      return [
        header(item, fn.qualified),
        ...formatSignature(fn.qualified, fn.arguments, fn.returns).map((line) => `  ${line}`),
        ...flagLines(fn.flags, predicates),
        ...docLines(fn.documentation),
      ];
    }
    case "event": {
      const ev = item as EventEntry;
      return [
        header(item, ev.name),
        ...formatSignature(ev.name, ev.payload, []).map((line) => `  ${line}`),
        ...flagLines(ev.flags, predicates),
        ...docLines(ev.documentation),
      ];
    }
    case "enum":
    case "table": {
      const t = item as TableEntry;
      const rest = Object.fromEntries(
        Object.entries(t.flags).filter(([key]) => !TABLE_SHOWN.has(key)),
      );
      return [
        header(item, t.qualified),
        ...tableLines(t),
        ...flagLines(rest, predicates),
        ...docLines(t.documentation),
      ];
    }
    case "predicate": {
      const p = item as PredicateEntry;
      const failure = p.failureMode ? `, when not met: ${p.failureMode}` : "";
      const users = index
        ? [...index.functions, ...index.methods, ...index.events].filter((e) => p.name in e.flags)
        : [];
      return [
        header(item, p.name),
        `  ${p.predicateType} predicate${failure}`,
        ...docLines(p.documentation),
        ...(users.length > 0
          ? [
              `  Flagged on ${users.length}: ${users
                .slice(0, 15)
                .map((e) => e.qualified)
                .join(", ")}${users.length > 15 ? ", ..." : ""}`,
            ]
          : []),
      ];
    }
    case "system": {
      const s = item as SystemItem;
      const lines = [header(item, s.namespace ? `${s.name} (${s.namespace})` : s.name)];
      lines.push(`  Type: ${s.type ?? "none (tables only)"}`);
      for (const [key, value] of Object.entries(s.fields)) {
        lines.push(`  ${key}: ${formatValue(value)}`);
      }
      if (index) {
        const of = <T extends { system: string; file: string; qualified: string }>(list: T[]) =>
          list.filter((e) => e.file === s.file).map((e) => e.qualified);
        const groups: [string, string[]][] = [
          ["Functions", of(index.functions)],
          ["Methods", of(index.methods)],
          ["Events", of(index.events)],
          ["Tables", of(index.tables)],
        ];
        for (const [title, names] of groups) {
          if (names.length > 0) lines.push(`  ${title} (${names.length}): ${names.join(", ")}`);
        }
      }
      return lines;
    }
  }
}

/**
 * Methods with the same name on several widget types are shown once per distinct shape:
 * SetText takes secrets on a FontString and refuses them on a Button, so those differ.
 */
export function groupMethods(items: Item[]): Item[][] {
  const groups: Item[][] = [];
  const byShape = new Map<string, Item[]>();
  for (const item of items) {
    if (item.kind !== "method") {
      groups.push([item]);
      continue;
    }
    const shape = JSON.stringify([
      item.name,
      item.arguments,
      item.returns,
      item.flags,
      item.documentation,
    ]);
    const group = byShape.get(shape);
    if (group) {
      group.push(item);
    } else {
      const fresh = [item];
      byShape.set(shape, fresh);
      groups.push(fresh);
    }
  }
  return groups;
}

function formatGroup(
  group: Item[],
  predicates: Map<string, PredicateEntry>,
  index?: ApiIndex,
): string[] {
  const lines = formatItem(group[0] as Item, predicates, index);
  if (group.length > 1) {
    const types = group.map((item) => (item as MethodEntry).objectType).join(", ");
    lines.splice(1, 0, `  Same on: ${types}`);
  }
  return lines;
}

export function predicateMap(index: ApiIndex): Map<string, PredicateEntry> {
  return new Map((index.predicates ?? []).map((p) => [p.name, p]));
}

const MAX_EXACT = 12;

/** The whole text answer for a lookup. */
export function formatLookup(index: ApiIndex, query: string, result: LookupResult): string[] {
  const predicates = predicateMap(index);
  const short = index.pin.commit.slice(0, 7);
  const lines = [
    `Forever API docs, build ${index.pin.build} (${index.pin.repository}@${short})`,
    "",
  ];
  if (result.exact.length > 0) {
    const groups = groupMethods(result.exact);
    for (const group of groups.slice(0, MAX_EXACT)) {
      lines.push(...formatGroup(group, predicates, index), "");
    }
    if (groups.length > MAX_EXACT) {
      const rest = groups.slice(MAX_EXACT).map((group) => (group[0] as Item).qualified);
      lines.push(`${rest.length} more with this name: ${rest.join(", ")}`, "");
    }
    const flagged = result.exact.some(
      (item) => "flags" in item && Object.keys(item.flags).some((key) => /secret/i.test(key)),
    );
    if (flagged) lines.push(CAUTION);
    return lines;
  }
  if (result.partial.length > 0) {
    const shown =
      result.partialTotal > result.partial.length
        ? ` (the first ${result.partial.length} shown)`
        : "";
    lines.push(`No exact match for "${query}". ${result.partialTotal} names contain it${shown}:`);
    for (const item of result.partial) lines.push(`  ${item.kind.padEnd(9)} ${item.qualified}`);
    lines.push("", "Ask again with one of these names for its details.");
    return lines;
  }
  lines.push(`Nothing in the docs is called or contains "${query}".`, NOT_DOCUMENTED);
  return lines;
}

// ---------------------------------------------------------------------------------------
// Diff
// ---------------------------------------------------------------------------------------

export type FlagChange = { key: string; before?: unknown; after?: unknown };

export type EntryChange = {
  kind: string;
  name: string;
  flags: FlagChange[];
  /** Which parts of the shape changed: arguments, returns, payload, fields. */
  shape: string[];
};

export type IndexDiff = {
  from: { commit: string; build: string };
  to: { commit: string; build: string };
  added: { kind: string; name: string }[];
  removed: { kind: string; name: string }[];
  changed: EntryChange[];
  /** Entries whose secret flags were added or changed: the ones most likely to break code. */
  newlySecret: string[];
};

function same(a: unknown, b: unknown): boolean {
  return JSON.stringify(a) === JSON.stringify(b);
}

export function diffFlags(before: Record<string, unknown>, after: Record<string, unknown>) {
  const changes: FlagChange[] = [];
  const keys = [...new Set([...Object.keys(before), ...Object.keys(after)])].sort();
  for (const key of keys) {
    const inBefore = key in before;
    const inAfter = key in after;
    if (inBefore && !inAfter) changes.push({ key, before: before[key] });
    else if (!inBefore && inAfter) changes.push({ key, after: after[key] });
    else if (!same(before[key], after[key])) {
      changes.push({ key, before: before[key], after: after[key] });
    }
  }
  return changes;
}

type Comparable = { kind: string; qualified: string; flags: Record<string, unknown> } & Record<
  string,
  unknown
>;

const SHAPE_KEYS = ["arguments", "returns", "payload", "fields"];

export function diffIndexes(before: ApiIndex, after: ApiIndex): IndexDiff {
  const diff: IndexDiff = {
    from: { commit: before.pin.commit, build: before.pin.build },
    to: { commit: after.pin.commit, build: after.pin.build },
    added: [],
    removed: [],
    changed: [],
    newlySecret: [],
  };
  const all = (index: ApiIndex): Comparable[] =>
    [...index.functions, ...index.methods, ...index.events, ...index.tables] as Comparable[];
  const keyOf = (e: Comparable) => `${e.kind}\u0000${e.qualified}`;
  const old = new Map(all(before).map((e) => [keyOf(e), e]));
  const now = new Map(all(after).map((e) => [keyOf(e), e]));
  for (const [key, entry] of now) {
    const was = old.get(key);
    if (!was) {
      diff.added.push({ kind: entry.kind, name: entry.qualified });
      if (Object.keys(entry.flags).some((flag) => /secret/i.test(flag))) {
        diff.newlySecret.push(entry.qualified);
      }
      continue;
    }
    const flags = diffFlags(was.flags, entry.flags);
    const shape = SHAPE_KEYS.filter((k) => k in entry && !same(was[k], entry[k]));
    if (flags.length > 0 || shape.length > 0) {
      diff.changed.push({ kind: entry.kind, name: entry.qualified, flags, shape });
      if (flags.some((f) => /secret/i.test(f.key) && f.after !== undefined)) {
        diff.newlySecret.push(entry.qualified);
      }
    }
  }
  for (const [key, entry] of old) {
    if (!now.has(key)) diff.removed.push({ kind: entry.kind, name: entry.qualified });
  }
  return diff;
}

export function formatFlagChange(change: FlagChange): string {
  if (change.before === undefined) return `+ ${change.key} = ${formatValue(change.after)}`;
  if (change.after === undefined) return `- ${change.key} = ${formatValue(change.before)}`;
  return `~ ${change.key}: ${formatValue(change.before)} -> ${formatValue(change.after)}`;
}

export function formatDiff(diff: IndexDiff): string[] {
  const lines = [
    `Forever API diff: ${diff.from.build} (${diff.from.commit.slice(0, 7)}) -> ${diff.to.build} (${diff.to.commit.slice(0, 7)})`,
    `${diff.added.length} added, ${diff.removed.length} removed, ${diff.changed.length} changed`,
  ];
  const section = (title: string, list: string[]) => {
    if (list.length === 0) return;
    lines.push("", `${title} (${list.length}):`, ...list.map((line) => `  ${line}`));
  };
  section("Newly secret or secret rules changed", diff.newlySecret);
  section(
    "Added",
    diff.added.map((e) => `+ ${e.kind.padEnd(9)} ${e.name}`),
  );
  section(
    "Removed",
    diff.removed.map((e) => `- ${e.kind.padEnd(9)} ${e.name}`),
  );
  section(
    "Changed",
    diff.changed.flatMap((c) => [
      `~ ${c.kind.padEnd(9)} ${c.name}${c.shape.length ? ` (${c.shape.join(", ")} changed)` : ""}`,
      ...c.flags.map((f) => `    ${formatFlagChange(f)}`),
    ]),
  );
  return lines;
}

// ---------------------------------------------------------------------------------------
// Grep
// ---------------------------------------------------------------------------------------

export type GrepHit = { path: string; line: number; text: string };

const MAX_LINE = 200;

/** `path:line: text`, the text trimmed and cut to a readable length. */
export function formatHit(hit: GrepHit): string {
  let text = hit.text.trim();
  if (text.length > MAX_LINE) text = `${text.slice(0, MAX_LINE)}...`;
  return `${hit.path}:${hit.line}: ${text}`;
}

/** One line of ripgrep's `path:line:text` output. */
export function parseRgLine(line: string): GrepHit | null {
  const match = /^(.*?):(\d+):(.*)$/.exec(line);
  if (!match) return null;
  return { path: match[1] as string, line: Number(match[2]), text: match[3] as string };
}

export type GrepResult = { hits: GrepHit[]; total: number };

/** Searches with ripgrep, keeping the first `max` hits and counting the rest. */
async function grepWithRipgrep(
  rg: string,
  pattern: string,
  max: number,
  ignoreCase: boolean,
): Promise<GrepResult> {
  const args = [
    "--no-config",
    "--no-ignore",
    "--line-number",
    "--no-heading",
    "--with-filename",
    "--color",
    "never",
    "--sort",
    "path",
    ...(ignoreCase ? ["--ignore-case"] : ["--case-sensitive"]),
    "-e",
    pattern,
    "Interface",
  ];
  const child = spawn(rg, args, { cwd: SOURCE_DIR, stdio: ["ignore", "pipe", "pipe"] });
  const hits: GrepHit[] = [];
  let total = 0;
  let stderr = "";
  child.stderr.on("data", (chunk) => {
    stderr += String(chunk);
  });
  const lines = createInterface({ input: child.stdout });
  for await (const line of lines) {
    const hit = parseRgLine(line);
    if (!hit) continue;
    total += 1;
    if (hits.length < max) hits.push(hit);
  }
  const code: number = await new Promise((done) => child.on("close", (c) => done(c ?? 0)));
  if (code > 1) throw new Error(`rg failed: ${stderr.trim()}`);
  return { hits, total };
}

const TEXT_FILES = new Set([".lua", ".xml", ".toc", ".txt", ".html", ".htm", ".json", ".md"]);

/** The same search without ripgrep, in Bun. Slower; used only when rg isn't installed. */
export async function grepWithBun(
  root: string,
  pattern: string,
  max: number,
  ignoreCase: boolean,
): Promise<GrepResult> {
  const regex = new RegExp(pattern, ignoreCase ? "i" : "");
  const files: string[] = [];
  for await (const path of new Bun.Glob("Interface/**/*").scan({ cwd: root, onlyFiles: true })) {
    if (TEXT_FILES.has(extname(path).toLowerCase())) files.push(path);
  }
  files.sort();
  const hits: GrepHit[] = [];
  let total = 0;
  for (const path of files) {
    const lines = (await Bun.file(join(root, path)).text()).split(/\r?\n/);
    lines.forEach((text, i) => {
      if (!regex.test(text)) return;
      total += 1;
      if (hits.length < max) hits.push({ path, line: i + 1, text });
    });
  }
  return { hits, total };
}

export async function grep(pattern: string, max: number, ignoreCase: boolean) {
  const rg = Bun.which("rg");
  return rg
    ? grepWithRipgrep(rg, pattern, max, ignoreCase)
    : grepWithBun(SOURCE_DIR, pattern, max, ignoreCase);
}

// ---------------------------------------------------------------------------------------
// Entry point
// ---------------------------------------------------------------------------------------

export type Options = {
  positional: string[];
  json: boolean;
  kind?: Kind;
  max: number;
  ignoreCase: boolean;
  help: boolean;
};

export function parseArgs(argv: string[]): Options {
  const opts: Options = { positional: [], json: false, max: 50, ignoreCase: false, help: false };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i] as string;
    if (arg === "--json") opts.json = true;
    else if (arg === "-i" || arg === "--ignore-case") opts.ignoreCase = true;
    else if (arg === "-h" || arg === "--help") opts.help = true;
    else if (arg === "--kind" || arg.startsWith("--kind=")) {
      const value = arg.includes("=") ? arg.slice("--kind=".length) : argv[++i];
      if (!KINDS.includes(value as Kind)) {
        throw new Error(`--kind must be one of ${KINDS.join(", ")}`);
      }
      opts.kind = value as Kind;
    } else if (arg === "--max" || arg.startsWith("--max=")) {
      const value = Number(arg.includes("=") ? arg.slice("--max=".length) : argv[++i]);
      if (!Number.isInteger(value) || value < 1) throw new Error("--max takes a whole number");
      opts.max = value;
    } else {
      opts.positional.push(arg);
    }
  }
  return opts;
}

function loadIndex(file: string): ApiIndex {
  if (!existsSync(file)) throw new Error(`No API index at ${file}. ${FETCH_HINT}`);
  return JSON.parse(readFileSync(file, "utf8")) as ApiIndex;
}

const USAGE = `usage:
  bun run api <name> [--kind ${KINDS.join("|")}] [--json]
  bun run api:grep <pattern> [-i] [--max N]
  bun run api diff <old index.json> <new index.json> [--json]`;

async function main(argv: string[]): Promise<number> {
  const opts = parseArgs(argv);
  const [command, ...rest] = opts.positional;
  if (opts.help || !command) {
    console.log(USAGE);
    return opts.help ? 0 : 1;
  }

  if (command === "grep") {
    const pattern = rest.join(" ");
    if (!pattern) throw new Error("grep needs a pattern");
    if (!existsSync(join(SOURCE_DIR, "Interface"))) {
      throw new Error(`No UI source at ${SOURCE_DIR}. ${FETCH_HINT}`);
    }
    const { hits, total } = await grep(pattern, opts.max, opts.ignoreCase);
    for (const hit of hits) console.log(formatHit(hit));
    if (total === 0) console.log(`No match for /${pattern}/ in the UI source.`);
    else if (total > hits.length) {
      console.log(`... ${total - hits.length} more (${total} hits; --max N shows more)`);
    }
    return total === 0 ? 1 : 0;
  }

  if (command === "diff") {
    const [oldFile, newFile] = rest;
    if (!oldFile || !newFile) throw new Error("diff needs two index files: <old> <new>");
    const diff = diffIndexes(loadIndex(oldFile), loadIndex(newFile));
    console.log(opts.json ? JSON.stringify(diff, null, 2) : formatDiff(diff).join("\n"));
    return 0;
  }

  const query = opts.positional.join(" ");
  const index = loadIndex(INDEX_FILE);
  const pin = readPin();
  if (pin.commit !== index.pin.commit) {
    console.error(
      `Note: the index is from ${index.pin.commit.slice(0, 7)} but pin.json says ${pin.commit.slice(0, 7)}. Run \`bun run api:fetch\`.`,
    );
  }
  const result = lookup(itemsOf(index), query, { kind: opts.kind });
  if (opts.json) {
    const found = result.exact.length > 0;
    const entries = found ? result.exact : result.partial;
    console.log(JSON.stringify({ query, exact: found, entries }, null, 2));
  } else {
    console.log(formatLookup(index, query, result).join("\n").trimEnd());
  }
  return result.exact.length + result.partial.length > 0 ? 0 : 1;
}

if (import.meta.main) {
  try {
    process.exit(await main(process.argv.slice(2)));
  } catch (error) {
    console.error(`api: ${(error as Error).message}`);
    process.exit(1);
  }
}
