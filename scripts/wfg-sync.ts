#!/usr/bin/env bun
/**
 * Keeps a local, never-committed copy of the wowforeverguides.com AddOn pages (ADR-0009).
 *
 *   bun run wfg:sync              fetch the pages, save them, say which changed since last time
 *   bun run wfg:sync --dry-run    list what it would fetch; touches neither the network nor disk
 *
 * Fetches three start pages, plus the same-site /addons/... pages they link to (30 pages at
 * most), into .cache/wowforeverguides/: the HTML, a plain-text .txt beside it, and
 * manifest.json (url, fetchedAt, sha256). The site allows reading for personal reference
 * only, so nothing here may be committed or copied into the repository: write our own words
 * and link the page instead.
 *
 * Manners: a generic user agent with no personal data, one request a second, robots.txt
 * respected, and the first HTTP error stops the run before anything is written. A request
 * with no answer at all is tried once more, five seconds later.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, relative, resolve, sep } from "node:path";

const ROOT = resolve(import.meta.dir, "..");
export const OUT_DIR = join(ROOT, ".cache", "wowforeverguides");
export const MANIFEST = join(OUT_DIR, "manifest.json");
export const SITE = "https://wowforeverguides.com";
export const START_PAGES = [
  `${SITE}/addons`,
  `${SITE}/addons/developers`,
  `${SITE}/addons/ai-prompts`,
];
export const SECTION = "/addons";
export const MAX_PAGES = 30;
export const USER_AGENT = "VaultUI-dev-sync/1.0";
export const DELAY_MS = 1000;
const RETRY_MS = 5000;
const TIMEOUT_MS = 30_000;

export type ManifestPage = {
  url: string;
  /** The .txt path, relative to the cache folder; the .html sits beside it. */
  file: string;
  fetchedAt: string;
  /** SHA-256 of the extracted text: changes to the page's words, not to its markup. */
  sha256: string;
  /** SHA-256 of the HTML as served. */
  htmlSha256: string;
};

export type Manifest = { syncedAt: string; userAgent: string; pages: ManifestPage[] };

// ---------------------------------------------------------------------------------------
// robots.txt
// ---------------------------------------------------------------------------------------

export type RobotsRule = { allow: boolean; path: string };

/**
 * The rules that apply to `agent`: the group naming its product token if there is one,
 * else the `*` group. Sitemap and other lines are ignored.
 */
export function parseRobots(text: string, agent = USER_AGENT): RobotsRule[] {
  const token = (agent.split("/")[0] ?? agent).toLowerCase();
  const groups: { agents: string[]; rules: RobotsRule[] }[] = [];
  let current: { agents: string[]; rules: RobotsRule[] } | null = null;
  let lastWasAgent = false;
  for (const raw of text.split(/\r?\n/)) {
    const line = raw.replace(/#.*$/, "").trim();
    const match = /^([A-Za-z-]+)\s*:\s*(.*)$/.exec(line);
    if (!match) continue;
    const field = (match[1] as string).toLowerCase();
    const value = (match[2] as string).trim();
    if (field === "user-agent") {
      if (!current || !lastWasAgent) {
        current = { agents: [], rules: [] };
        groups.push(current);
      }
      current.agents.push(value.toLowerCase());
      lastWasAgent = true;
      continue;
    }
    lastWasAgent = false;
    if (!current) continue;
    if (field === "allow" || field === "disallow") {
      // An empty Disallow allows everything: it adds no rule.
      if (value === "") continue;
      current.rules.push({ allow: field === "allow", path: value });
    }
  }
  const mine = groups.filter((g) => g.agents.some((a) => a !== "*" && token.includes(a)));
  const chosen = mine.length > 0 ? mine : groups.filter((g) => g.agents.includes("*"));
  return chosen.flatMap((g) => g.rules);
}

function ruleMatches(rule: string, path: string): boolean {
  const anchored = rule.endsWith("$");
  const body = anchored ? rule.slice(0, -1) : rule;
  const pattern = body
    .split("*")
    .map((part) => part.replace(/[.+?^${}()|[\]\\]/g, "\\$&"))
    .join(".*");
  return new RegExp(`^${pattern}${anchored ? "$" : ""}`).test(path);
}

/** The longest matching rule wins; Allow wins a tie; no match means allowed. */
export function isAllowed(rules: RobotsRule[], path: string): boolean {
  let best: RobotsRule | null = null;
  for (const rule of rules) {
    if (!ruleMatches(rule.path, path)) continue;
    if (
      !best ||
      rule.path.length > best.path.length ||
      (rule.path.length === best.path.length && rule.allow)
    ) {
      best = rule;
    }
  }
  return best ? best.allow : true;
}

// ---------------------------------------------------------------------------------------
// Links and text
// ---------------------------------------------------------------------------------------

/** The URL without query, fragment or trailing slash: one name per page. */
export function canonical(url: URL): string {
  const path = url.pathname.replace(/\/+$/, "") || "/";
  return `${url.origin}${path}`;
}

/**
 * Same-site pages under /addons/ that a page links to, in the order first seen. Assets
 * (anything with a file extension), other sites and the page itself are left out.
 */
export function extractLinks(html: string, pageUrl: string, section = SECTION): string[] {
  const base = new URL(pageUrl);
  const found: string[] = [];
  for (const match of html.matchAll(/<a\b[^>]*?\bhref\s*=\s*(?:"([^"]*)"|'([^']*)')/gi)) {
    const href = decodeEntities(match[1] ?? match[2] ?? "").trim();
    if (!href || href.startsWith("#") || /^(mailto|javascript|tel):/i.test(href)) continue;
    let url: URL;
    try {
      url = new URL(href, base);
    } catch {
      continue;
    }
    if (url.origin !== base.origin) continue;
    if (!url.pathname.startsWith(`${section}/`)) continue;
    if (/\.[a-z0-9]{1,5}$/i.test(url.pathname)) continue;
    const page = canonical(url);
    if (page === canonical(base) || found.includes(page)) continue;
    found.push(page);
  }
  return found;
}

const NAMED: Record<string, string> = {
  amp: "&",
  lt: "<",
  gt: ">",
  quot: '"',
  apos: "'",
  nbsp: " ",
  ndash: "–",
  mdash: "—",
  hellip: "…",
  lsquo: "‘",
  rsquo: "’",
  ldquo: "“",
  rdquo: "”",
  middot: "·",
  rarr: "→",
  larr: "←",
  times: "×",
  copy: "©",
};

export function decodeEntities(text: string): string {
  return text.replace(/&(#x[0-9a-f]+|#\d+|[a-z]+);/gi, (whole, name: string) => {
    if (name[0] === "#") {
      const code =
        name[1] === "x" || name[1] === "X"
          ? Number.parseInt(name.slice(2), 16)
          : Number.parseInt(name.slice(1), 10);
      return Number.isFinite(code) ? String.fromCodePoint(code) : whole;
    }
    return NAMED[name.toLowerCase()] ?? whole;
  });
}

function stripTags(html: string): string {
  return decodeEntities(html.replace(/<[^>]+>/g, ""));
}

const BLOCK =
  /<\/?(p|div|section|article|header|footer|nav|aside|ul|ol|table|thead|tbody|tr|dl|dt|dd|blockquote|figure|figcaption|details|summary|form|br|hr)\b[^>]*>/gi;

/**
 * Readable plain text from a page: the <main> element when there is one, headings marked
 * with #, list items with -, code blocks kept line for line between ``` fences.
 */
export function htmlToText(html: string): string {
  const title = /<title[^>]*>([\s\S]*?)<\/title>/i.exec(html)?.[1];
  let body =
    /<main\b[^>]*>([\s\S]*?)<\/main>/i.exec(html)?.[1] ??
    /<body\b[^>]*>([\s\S]*?)<\/body>/i.exec(html)?.[1] ??
    html;
  body = body
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/<(script|style|noscript|svg|template|iframe|button)\b[\s\S]*?<\/\1>/gi, "");
  const blocks: string[] = [];
  body = body.replace(/<pre\b[^>]*>([\s\S]*?)<\/pre>/gi, (_whole, inner: string) => {
    blocks.push(stripTags(inner).replace(/^\n+|\s+$/g, ""));
    return `\n\uE000${blocks.length - 1}\uE000\n`;
  });
  body = body
    .replace(/<h([1-6])\b[^>]*>/gi, (_whole, level: string) => `\n\n${"#".repeat(Number(level))} `)
    .replace(/<\/h[1-6]>/gi, "\n\n")
    .replace(/<li\b[^>]*>/gi, "\n- ")
    .replace(/<\/(td|th)>/gi, " | ")
    .replace(BLOCK, "\n");
  const text = stripTags(body)
    .split("\n")
    .map((line) => line.replace(/[ \t ]+/g, " ").trim())
    .join("\n")
    .replace(/\n{3,}/g, "\n\n")
    // Nested markup leaves blank lines between list items; a list reads better without.
    .replace(/^(- .*)\n\n(?=- )/gm, "$1\n")
    .replace(/\uE000(\d+)\uE000/g, (_whole, i: string) => `\`\`\`\n${blocks[Number(i)]}\n\`\`\``)
    .trim();
  const heading = title ? `${stripTags(title).trim()}\n\n` : "";
  return `${heading}${text}\n`;
}

/** Where a page's files go, relative to the cache: /addons -> addons/index. */
export function pageFile(url: string): string {
  const parts = new URL(url).pathname
    .split("/")
    .filter(Boolean)
    .map((part) => decodeURIComponent(part).replace(/[^a-z0-9._-]+/gi, "-"))
    .filter((part) => part !== "." && part !== "..");
  if (parts.length === 0) return "index";
  if (parts.length === 1) return `${parts[0]}/index`;
  return parts.join("/");
}

export function sha256(text: string): string {
  return createHash("sha256").update(text).digest("hex");
}

export type SyncChanges = { added: string[]; changed: string[]; removed: string[]; same: string[] };

/** What changed between two manifests, by URL and text hash. */
export function compareManifests(before: Manifest | null, after: Manifest): SyncChanges {
  const old = new Map((before?.pages ?? []).map((p) => [p.url, p]));
  const changes: SyncChanges = { added: [], changed: [], removed: [], same: [] };
  for (const page of after.pages) {
    const was = old.get(page.url);
    if (!was) changes.added.push(page.url);
    else if (was.sha256 !== page.sha256) changes.changed.push(page.url);
    else changes.same.push(page.url);
  }
  const now = new Set(after.pages.map((p) => p.url));
  for (const url of old.keys()) if (!now.has(url)) changes.removed.push(url);
  return changes;
}

// ---------------------------------------------------------------------------------------
// Fetching
// ---------------------------------------------------------------------------------------

type Fetched = { url: string; html: string; fetchedAt: string };

class Polite {
  private last = 0;

  /**
   * GET with the generic user agent, at most one request per DELAY_MS. A request that gets
   * no answer at all (a timeout, a dropped connection) is tried once more after RETRY_MS;
   * an HTTP error is never retried.
   */
  async get(url: string): Promise<Response> {
    for (let attempt = 1; ; attempt++) {
      const wait = this.last + (attempt === 1 ? DELAY_MS : RETRY_MS) - Date.now();
      if (wait > 0) await Bun.sleep(wait);
      this.last = Date.now();
      try {
        return await fetch(url, {
          headers: { "User-Agent": USER_AGENT, Accept: "text/html,text/plain;q=0.9" },
          signal: AbortSignal.timeout(TIMEOUT_MS),
        });
      } catch (error) {
        if (attempt < 2) {
          console.log(`  no answer (${(error as Error).message}); trying once more`);
          continue;
        }
        throw new Error(
          `could not reach ${new URL(url).host} for ${url} (${(error as Error).message}). Are you offline, or is the site down? Nothing was written.`,
        );
      }
    }
  }
}

function stop(url: string, response: Response): Error {
  return new Error(
    `stopped at ${url}: HTTP ${response.status} ${response.statusText}. Nothing was written; the cache is as it was.`,
  );
}

async function fetchPage(client: Polite, url: string): Promise<Fetched> {
  const response = await client.get(url);
  if (!response.ok) throw stop(url, response);
  if (new URL(response.url).origin !== new URL(SITE).origin) {
    throw new Error(`stopped at ${url}: it redirected off the site, to ${response.url}.`);
  }
  const type = response.headers.get("content-type") ?? "";
  if (!type.includes("text/html")) {
    throw new Error(`stopped at ${url}: expected HTML, got "${type}".`);
  }
  return { url, html: await response.text(), fetchedAt: new Date().toISOString() };
}

async function robotsRules(client: Polite): Promise<RobotsRule[]> {
  const url = `${SITE}/robots.txt`;
  const response = await client.get(url);
  if (response.status === 404) return [];
  if (!response.ok) throw stop(url, response);
  return parseRobots(await response.text());
}

export function readManifest(file = MANIFEST): Manifest | null {
  if (!existsSync(file)) return null;
  try {
    return JSON.parse(readFileSync(file, "utf8")) as Manifest;
  } catch {
    return null;
  }
}

/** Refuses any path that would land outside the cache folder. */
function inCache(relativePath: string): string {
  const full = resolve(OUT_DIR, relativePath);
  if (!full.startsWith(OUT_DIR + sep))
    throw new Error(`refusing to write outside the cache: ${full}`);
  return full;
}

function save(pages: Fetched[], previous: Manifest | null): Manifest {
  const manifest: Manifest = {
    syncedAt: new Date().toISOString(),
    userAgent: USER_AGENT,
    pages: [],
  };
  mkdirSync(OUT_DIR, { recursive: true });
  for (const page of pages) {
    const file = pageFile(page.url);
    const text = htmlToText(page.html);
    const html = inCache(`${file}.html`);
    mkdirSync(dirname(html), { recursive: true });
    writeFileSync(html, page.html);
    writeFileSync(inCache(`${file}.txt`), text);
    manifest.pages.push({
      url: page.url,
      file: `${file}.txt`,
      fetchedAt: page.fetchedAt,
      sha256: sha256(text),
      htmlSha256: sha256(page.html),
    });
  }
  // Files of pages the site no longer links are taken away, so nobody reads a stale copy.
  const kept = new Set(manifest.pages.map((p) => p.file));
  for (const old of previous?.pages ?? []) {
    if (kept.has(old.file)) continue;
    rmSync(inCache(old.file), { force: true });
    rmSync(inCache(old.file.replace(/\.txt$/, ".html")), { force: true });
  }
  writeFileSync(MANIFEST, `${JSON.stringify(manifest, null, 2)}\n`);
  return manifest;
}

async function sync(): Promise<void> {
  const client = new Polite();
  const rules = await robotsRules(client);
  const allowed = (url: string) => isAllowed(rules, new URL(url).pathname);
  const queue: string[] = [];
  const skipped: string[] = [];
  const add = (url: string) => {
    if (queue.includes(url) || skipped.includes(url)) return;
    if (!allowed(url)) skipped.push(url);
    else if (queue.length < MAX_PAGES) queue.push(url);
  };
  for (const url of START_PAGES) add(url);
  const pages: Fetched[] = [];
  for (let i = 0; i < queue.length; i++) {
    const url = queue[i] as string;
    console.log(`fetching ${url}`);
    const page = await fetchPage(client, url);
    pages.push(page);
    // Only the start pages are searched for links: one level, no crawl.
    if (START_PAGES.includes(url)) for (const link of extractLinks(page.html, url)) add(link);
  }
  const previous = readManifest();
  const manifest = save(pages, previous);
  const changes = compareManifests(previous, manifest);
  const where = relative(ROOT, OUT_DIR);
  console.log(
    `\nSaved ${manifest.pages.length} pages to ${where}/ (HTML, .txt and manifest.json).`,
  );
  if (skipped.length > 0) console.log(`Left out by robots.txt: ${skipped.join(", ")}`);
  if (!previous) {
    console.log("First sync: nothing to compare with.");
    return;
  }
  console.log(`Since the last sync (${previous.syncedAt}):`);
  const list = (title: string, urls: string[]) => {
    if (urls.length > 0) console.log(`  ${title}:\n${urls.map((u) => `    ${u}`).join("\n")}`);
  };
  list("changed", changes.changed);
  list("new", changes.added);
  list("gone", changes.removed);
  if (changes.changed.length + changes.added.length + changes.removed.length === 0) {
    console.log("  no page changed.");
  } else {
    console.log("Check the rules and skills adapted from these pages (ADR-0009).");
  }
}

function dryRun(): void {
  const previous = readManifest();
  const linked = (previous?.pages ?? [])
    .map((p) => p.url)
    .filter((url) => !START_PAGES.includes(url));
  console.log(`Would fetch ${SITE}/robots.txt, then these start pages:`);
  for (const url of START_PAGES) console.log(`  ${url}`);
  console.log(`plus the same-site ${SECTION}/... pages they link to, ${MAX_PAGES} pages at most.`);
  if (linked.length > 0) {
    console.log(`The last sync (${previous?.syncedAt}) found these linked pages:`);
    for (const url of linked) console.log(`  ${url}`);
  }
  console.log(
    `One request a second, as "${USER_AGENT}", into ${relative(ROOT, OUT_DIR)}/. Nothing fetched or written now.`,
  );
}

if (import.meta.main) {
  try {
    if (process.argv.includes("--dry-run")) dryRun();
    else await sync();
  } catch (error) {
    console.error(`wfg:sync: ${(error as Error).message}`);
    process.exit(1);
  }
}
