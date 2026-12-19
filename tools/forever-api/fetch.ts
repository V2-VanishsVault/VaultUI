#!/usr/bin/env bun
/**
 * Downloads the pinned commit of Blizzard's UI source and builds the Forever API index.
 *
 *   bun run api:fetch            fetch when the cache is missing or holds another commit
 *   bun run api:fetch --force    fetch again even when the cache already matches the pin
 *
 * The pin is tools/forever-api/pin.json: one commit of Gethe/wow-ui-source, branch
 * `forever`. The source lands in .cache/wow-ui-source/ (the whole Interface/ tree, so
 * `bun run api:grep` can search it) and the index in .cache/forever-api/index.json.
 * Both are gitignored: it's Blizzard's code and the mirror has no license (ADR-0018).
 *
 * The index comes from Interface/AddOns/Blizzard_APIDocumentationGenerated/*.lua: each file
 * hands a table to APIDocumentation:AddDocumentationTable. extract.lua runs them under LuaJIT
 * and prints the tables as JSON; this file sorts them into functions, events, tables and
 * widget methods. Every field the docs carry is kept, known or not.
 */
import { spawnSync } from "node:child_process";
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  renameSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { join, resolve } from "node:path";

export const ROOT = resolve(import.meta.dir, "..", "..");
export const PIN_FILE = join(import.meta.dir, "pin.json");
export const EXTRACTOR = join(import.meta.dir, "extract.lua");
export const SOURCE_DIR = join(ROOT, ".cache", "wow-ui-source");
export const INDEX_DIR = join(ROOT, ".cache", "forever-api");
export const INDEX_FILE = join(INDEX_DIR, "index.json");
export const DOCS_SUBDIR = join("Interface", "AddOns", "Blizzard_APIDocumentationGenerated");
/** Marker inside SOURCE_DIR holding the commit it was fetched at. */
export const PIN_MARKER = ".pin";
export const INDEX_VERSION = 1;

export type Pin = {
  repository: string;
  branch: string;
  commit: string;
  build: string;
  date: string;
};

/** A field of an argument, return, payload or table: Name, Type, Nilable and anything else. */
export type DocField = { Name?: string; Type?: string; Nilable?: boolean } & Record<
  string,
  unknown
>;

/** One documentation table exactly as a file handed it over, plus the file's name. */
export type RawDoc = { file: string; table: Record<string, unknown> };

export type SystemEntry = {
  name: string;
  namespace: string | null;
  type: string | null;
  file: string;
  /** Every other top-level key except Functions, Events and Tables. */
  fields: Record<string, unknown>;
};

type Common = {
  system: string;
  file: string;
  documentation: string[];
  /** Every key of the entry beyond the ones lifted out (Name, Type, Arguments...). */
  flags: Record<string, unknown>;
};

export type FunctionEntry = Common & {
  kind: "function";
  name: string;
  /** Namespace.Name, or the bare name for globals. */
  qualified: string;
  namespace: string | null;
  arguments: DocField[];
  returns: DocField[];
};

export type MethodEntry = Common & {
  kind: "method";
  name: string;
  /** The widget or script object type: FontString, Texture, Frame... */
  objectType: string;
  qualified: string;
  arguments: DocField[];
  returns: DocField[];
};

export type EventEntry = Common & {
  kind: "event";
  /** The event's string, as RegisterEvent takes it: UNIT_AURA. */
  name: string;
  /** The docs' CamelCase name: UnitAura. */
  docName: string;
  qualified: string;
  payload: DocField[];
};

export type TableEntry = Common & {
  kind: "enum" | "table";
  name: string;
  /** Enum.Name for enumerations, the bare name otherwise. */
  qualified: string;
  /** Enumeration, Structure, Constants, CallbackType... */
  tableType: string;
  fields: DocField[];
};

/**
 * A flag the docs define themselves (the Predicates list): a "Secret" predicate says when
 * values turn secret, a "Precondition" what a call needs and what happens when it is not met.
 */
export type PredicateEntry = {
  kind: "predicate";
  name: string;
  qualified: string;
  /** Secret or Precondition. */
  predicateType: string;
  /** ReturnNothing, Error, ReturnWithError... null when the docs give none. */
  failureMode: string | null;
  system: string;
  file: string;
  documentation: string[];
  flags: Record<string, unknown>;
};

export type Entry = FunctionEntry | MethodEntry | EventEntry | TableEntry | PredicateEntry;

export type ApiIndex = {
  version: number;
  pin: Pin;
  generatedAt: string;
  counts: Record<string, number>;
  systems: SystemEntry[];
  functions: FunctionEntry[];
  methods: MethodEntry[];
  events: EventEntry[];
  tables: TableEntry[];
  predicates: PredicateEntry[];
};

const SHA = /^[0-9a-f]{40}$/;

export function parsePin(text: string): Pin {
  const pin = JSON.parse(text) as Partial<Pin>;
  for (const key of ["repository", "branch", "commit", "build", "date"] as const) {
    if (typeof pin[key] !== "string" || pin[key] === "") {
      throw new Error(`pin.json: "${key}" is missing or empty`);
    }
  }
  if (!SHA.test(pin.commit as string)) {
    throw new Error(`pin.json: "commit" must be a full 40-character SHA, not "${pin.commit}"`);
  }
  return pin as Pin;
}

export function readPin(file = PIN_FILE): Pin {
  return parsePin(readFileSync(file, "utf8"));
}

/** The commit the cache was fetched at, or null when there is no complete cache. */
export function cachedCommit(sourceDir = SOURCE_DIR): string | null {
  const marker = join(sourceDir, PIN_MARKER);
  if (!existsSync(marker)) return null;
  return readFileSync(marker, "utf8").trim() || null;
}

export function needsFetch(cached: string | null, pin: Pin, force: boolean): boolean {
  return force || cached !== pin.commit;
}

/** The archive of exactly the pinned commit. */
export function archiveUrl(pin: Pin): string {
  return `https://codeload.github.com/${pin.repository}/tar.gz/${pin.commit}`;
}

/** Words for a failed download: network trouble gets a plain explanation. */
export function explainFetchFailure(detail: string, pin: Pin): string {
  return [
    `Could not download ${pin.repository}@${pin.commit.slice(0, 7)} from GitHub (${detail}).`,
    "Are you offline? Connect, then run `bun run api:fetch` again. The cache was left as it was.",
  ].join("\n");
}

/**
 * Downloads the archive of exactly the pinned commit into a scratch folder beside the cache,
 * unpacks it with the system tar, and swaps it in only once it is complete, so a failed
 * download keeps the old cache. No .git folder is made: nothing here is ever committed.
 */
export async function fetchSource(pin: Pin, dest = SOURCE_DIR): Promise<void> {
  const partial = `${dest}.partial`;
  rmSync(partial, { recursive: true, force: true });
  mkdirSync(partial, { recursive: true });
  const archive = join(partial, "source.tar.gz");
  try {
    let response: Response;
    try {
      response = await fetch(archiveUrl(pin), {
        headers: { "User-Agent": "VaultUI-dev-fetch/1.0" },
      });
    } catch (error) {
      throw new Error(explainFetchFailure((error as Error).message, pin));
    }
    if (response.status === 404) {
      throw new Error(
        `GitHub has no commit ${pin.commit} in ${pin.repository}: check tools/forever-api/pin.json.`,
      );
    }
    if (!response.ok) {
      throw new Error(explainFetchFailure(`HTTP ${response.status} ${response.statusText}`, pin));
    }
    await Bun.write(archive, response);
    const untar = spawnSync("tar", ["-xzf", archive, "-C", partial, "--strip-components=1"], {
      encoding: "utf8",
      stdio: ["ignore", "ignore", "pipe"],
    });
    if (untar.error) throw new Error(`could not run tar: ${untar.error.message}`);
    if (untar.status !== 0) throw new Error(`tar could not unpack the archive:\n${untar.stderr}`);
    rmSync(archive);
    if (!existsSync(join(partial, DOCS_SUBDIR))) {
      throw new Error(`the pinned commit has no ${DOCS_SUBDIR}: is it a WoW UI source commit?`);
    }
    writeFileSync(join(partial, PIN_MARKER), `${pin.commit}\n`);
    rmSync(dest, { recursive: true, force: true });
    renameSync(partial, dest);
  } catch (error) {
    rmSync(partial, { recursive: true, force: true });
    throw error;
  }
}

/** Runs extract.lua over every .lua file in a folder of doc files and returns what it found. */
export function extractDocs(docsDir: string, extractor = EXTRACTOR): RawDoc[] {
  const files = readdirSync(docsDir)
    .filter((name) => name.endsWith(".lua"))
    .sort();
  if (files.length === 0) throw new Error(`no documentation files in ${docsDir}`);
  const run = spawnSync("luajit", [extractor, docsDir, ...files], {
    encoding: "utf8",
    maxBuffer: 512 * 1024 * 1024,
    stdio: ["ignore", "pipe", "pipe"],
  });
  if (run.error) {
    throw new Error(`could not run luajit (${run.error.message}). Install LuaJIT and try again.`);
  }
  if (run.status !== 0) throw new Error(`extract.lua failed:\n${run.stderr.trim()}`);
  if (run.stderr.trim()) console.error(run.stderr.trim());
  return JSON.parse(run.stdout) as RawDoc[];
}

function list(value: unknown): DocField[] {
  return Array.isArray(value) ? (value as DocField[]) : [];
}

function str(value: unknown): string | null {
  return typeof value === "string" && value !== "" ? value : null;
}

/** Documentation is a list of strings in the docs; a lone string is accepted too. */
function docs(value: unknown): string[] {
  if (typeof value === "string") return [value];
  if (Array.isArray(value)) return value.filter((line): line is string => typeof line === "string");
  return [];
}

function rest(entry: Record<string, unknown>, lifted: string[]): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const [key, value] of Object.entries(entry)) if (!lifted.includes(key)) out[key] = value;
  return out;
}

/**
 * The widget or object type a script-object doc describes, from its system name:
 * SimpleFontStringAPI -> FontString, FrameAPICooldown -> Cooldown,
 * FrameAPISimpleCheckout -> SimpleCheckout, LuaCurveObjectAPI -> LuaCurveObject.
 */
export function objectTypeOf(systemName: string): string {
  let name = systemName;
  if (/^FrameAPI[A-Z]/.test(name)) name = name.slice("FrameAPI".length);
  else if (/^Simple[A-Z]/.test(name)) name = name.slice("Simple".length);
  name = name.replace(/API$/, "");
  return name || systemName;
}

/** True when a doc table describes methods on a widget or script object, not global functions. */
export function isScriptObjectDoc(table: Record<string, unknown>): boolean {
  return table.Type === "ScriptObject";
}

const FUNCTION_KEYS = ["Name", "Type", "Namespace", "Arguments", "Returns", "Documentation"];
const EVENT_KEYS = ["Name", "Type", "LiteralName", "Payload", "Documentation"];
const TABLE_KEYS = ["Name", "Type", "Fields", "Documentation"];
const PREDICATE_KEYS = ["Name", "Type", "FailureMode", "Documentation"];
const SYSTEM_KEYS = ["Name", "Namespace", "Type", "Functions", "Events", "Tables", "Predicates"];

/** Sorts raw doc tables into the index. Pure: the caller supplies pin and time. */
export function buildIndex(raw: RawDoc[], pin: Pin, generatedAt: string): ApiIndex {
  const index: ApiIndex = {
    version: INDEX_VERSION,
    pin,
    generatedAt,
    counts: {},
    systems: [],
    functions: [],
    methods: [],
    events: [],
    tables: [],
    predicates: [],
  };
  for (const { file, table } of raw) {
    const system = str(table.Name) ?? file.replace(/\.lua$/, "");
    const namespace = str(table.Namespace);
    index.systems.push({
      name: system,
      namespace,
      type: str(table.Type),
      file,
      fields: rest(table, SYSTEM_KEYS),
    });
    const scriptObject = isScriptObjectDoc(table);
    const objectType = objectTypeOf(system);
    for (const fn of list(table.Functions)) {
      const name = str(fn.Name);
      if (!name) continue;
      const common = {
        name,
        system,
        file,
        arguments: list(fn.Arguments),
        returns: list(fn.Returns),
        documentation: docs(fn.Documentation),
        flags: rest(fn, FUNCTION_KEYS),
      };
      if (scriptObject) {
        index.methods.push({
          kind: "method",
          objectType,
          qualified: `${objectType}:${name}`,
          ...common,
        });
      } else {
        // A function's own Namespace overrides its system's; "" puts it in the globals.
        const ns = typeof fn.Namespace === "string" ? str(fn.Namespace) : namespace;
        index.functions.push({
          kind: "function",
          namespace: ns,
          qualified: ns ? `${ns}.${name}` : name,
          ...common,
        });
      }
    }
    for (const event of list(table.Events)) {
      const literal = str(event.LiteralName) ?? str(event.Name);
      if (!literal) continue;
      index.events.push({
        kind: "event",
        name: literal,
        docName: str(event.Name) ?? literal,
        qualified: literal,
        system,
        file,
        payload: list(event.Payload),
        documentation: docs(event.Documentation),
        flags: rest(event, EVENT_KEYS),
      });
    }
    for (const t of list(table.Tables)) {
      const name = str(t.Name);
      if (!name) continue;
      const tableType = str(t.Type) ?? "Table";
      const isEnum = tableType === "Enumeration";
      index.tables.push({
        kind: isEnum ? "enum" : "table",
        name,
        qualified: isEnum ? `Enum.${name}` : name,
        tableType,
        system,
        file,
        fields: list(t.Fields),
        documentation: docs(t.Documentation),
        flags: rest(t, TABLE_KEYS),
      });
    }
    for (const p of list(table.Predicates)) {
      const name = str(p.Name);
      if (!name) continue;
      index.predicates.push({
        kind: "predicate",
        name,
        qualified: name,
        predicateType: str(p.Type) ?? "Predicate",
        failureMode: str(p.FailureMode),
        system,
        file,
        documentation: docs(p.Documentation),
        flags: rest(p, PREDICATE_KEYS),
      });
    }
  }
  const byName = (a: { qualified: string }, b: { qualified: string }) =>
    a.qualified.localeCompare(b.qualified);
  index.functions.sort(byName);
  index.methods.sort(byName);
  index.events.sort(byName);
  index.tables.sort(byName);
  index.predicates.sort(byName);
  index.systems.sort((a, b) => a.name.localeCompare(b.name));
  index.counts = {
    files: raw.length,
    systems: index.systems.length,
    functions: index.functions.length,
    methods: index.methods.length,
    events: index.events.length,
    enums: index.tables.filter((t) => t.kind === "enum").length,
    tables: index.tables.filter((t) => t.kind === "table").length,
    predicates: index.predicates.length,
  };
  return index;
}

/**
 * Writes the index. An index built from another commit is kept beside it as
 * index.<commit>.json, so `bun run api diff` can show what a pin bump changed.
 */
export function writeIndex(index: ApiIndex, file = INDEX_FILE): string | null {
  mkdirSync(resolve(file, ".."), { recursive: true });
  let kept: string | null = null;
  if (existsSync(file)) {
    try {
      const old = JSON.parse(readFileSync(file, "utf8")) as Partial<ApiIndex>;
      const oldCommit = old.pin?.commit;
      if (oldCommit && oldCommit !== index.pin.commit) {
        kept = join(resolve(file, ".."), `index.${oldCommit.slice(0, 12)}.json`);
        renameSync(file, kept);
      }
    } catch {
      // An unreadable index is simply replaced.
    }
  }
  writeFileSync(file, `${JSON.stringify(index)}\n`);
  return kept;
}

if (import.meta.main) {
  const args = process.argv.slice(2);
  const force = args.includes("--force");
  try {
    const pin = readPin();
    const short = pin.commit.slice(0, 7);
    if (needsFetch(cachedCommit(), pin, force)) {
      console.log(`Fetching ${pin.repository}@${short} (build ${pin.build}, ${pin.date})...`);
      await fetchSource(pin);
      console.log(`Saved to ${SOURCE_DIR}`);
    } else {
      console.log(`Cache already at ${short} (build ${pin.build}). --force fetches it again.`);
    }
    const raw = extractDocs(join(SOURCE_DIR, DOCS_SUBDIR));
    const index = buildIndex(raw, pin, new Date().toISOString());
    const kept = writeIndex(index);
    const c = index.counts;
    console.log(
      `Index: ${c.functions} functions, ${c.methods} widget methods, ${c.events} events, ` +
        `${c.enums} enums, ${c.tables} other tables, ${c.predicates} predicates ` +
        `from ${c.files} files -> ${INDEX_FILE}`,
    );
    if (kept) {
      console.log(`The previous index is kept at ${kept}`);
      console.log(`See what changed: bun run api diff ${kept} ${INDEX_FILE}`);
    }
  } catch (error) {
    console.error(`api:fetch: ${(error as Error).message}`);
    process.exit(1);
  }
}
