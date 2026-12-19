import { describe, expect, test } from "bun:test";
import type { Manifest } from "./wfg-sync.ts";
import {
  canonical,
  compareManifests,
  decodeEntities,
  extractLinks,
  htmlToText,
  isAllowed,
  OUT_DIR,
  pageFile,
  parseRobots,
  sha256,
} from "./wfg-sync.ts";

describe("robots.txt", () => {
  const robots = [
    "# comment",
    "User-agent: *",
    "Allow: /",
    "Disallow: /api/",
    "Disallow: /mcp",
    "Disallow: /*.pdf$",
    "",
    "User-agent: OtherBot",
    "Disallow: /",
    "",
    "Sitemap: https://example.com/sitemap.xml",
  ].join("\n");

  test("uses the * group when no group names us", () => {
    const rules = parseRobots(robots, "VaultUI-dev-sync/1.0");
    expect(isAllowed(rules, "/addons/ai-prompts")).toBe(true);
    expect(isAllowed(rules, "/api/v1")).toBe(false);
    expect(isAllowed(rules, "/mcp")).toBe(false);
    expect(isAllowed(rules, "/guide.pdf")).toBe(false);
    expect(isAllowed(rules, "/guide.pdf?x=1")).toBe(true);
  });

  test("uses the group that names our product token", () => {
    const rules = parseRobots(robots, "OtherBot/2.0");
    expect(isAllowed(rules, "/addons")).toBe(false);
  });

  test("the longest rule wins, and Allow wins a tie", () => {
    const rules = parseRobots("User-agent: *\nDisallow: /addons\nAllow: /addons/ai\n");
    expect(isAllowed(rules, "/addons/patterns")).toBe(false);
    expect(isAllowed(rules, "/addons/ai-prompts")).toBe(true);
    const tie = parseRobots("User-agent: *\nDisallow: /x\nAllow: /x\n");
    expect(isAllowed(tie, "/x")).toBe(true);
  });

  test("an empty Disallow, or no robots.txt, allows everything", () => {
    expect(isAllowed(parseRobots("User-agent: *\nDisallow:\n"), "/anything")).toBe(true);
    expect(isAllowed([], "/anything")).toBe(true);
  });
});

describe("extractLinks", () => {
  const html = `
    <link href="/_v/1/styles.css" rel="stylesheet">
    <a href="#main">skip</a>
    <a class="x" href="/addons/patterns">Patterns</a>
    <a href='/addons/pitfalls#top'>Pitfalls</a>
    <a href="/addons/patterns/">again</a>
    <a href="https://wowforeverguides.com/addons/api-cheatsheet?ref=nav">Cheatsheet</a>
    <a href="/addons">this section's start</a>
    <a href="/classes/mage">another section</a>
    <a href="https://example.com/addons/elsewhere">another site</a>
    <a href="/addons/pic.webp">an image</a>
    <a href="mailto:someone@example.com">mail</a>`;

  test("keeps same-site /addons/ pages once each, without fragments or queries", () => {
    expect(extractLinks(html, "https://wowforeverguides.com/addons/developers")).toEqual([
      "https://wowforeverguides.com/addons/patterns",
      "https://wowforeverguides.com/addons/pitfalls",
      "https://wowforeverguides.com/addons/api-cheatsheet",
    ]);
  });

  test("leaves out the page itself", () => {
    expect(extractLinks(html, "https://wowforeverguides.com/addons/patterns")).not.toContain(
      "https://wowforeverguides.com/addons/patterns",
    );
  });

  test("canonical drops the query, fragment and trailing slash", () => {
    expect(canonical(new URL("https://a.example/addons/x/?q=1#f"))).toBe(
      "https://a.example/addons/x",
    );
  });
});

describe("htmlToText", () => {
  test("keeps headings, lists and code blocks, drops scripts and markup", () => {
    const html = `<html><head><title>Guide &amp; More</title><script>var x = 1;</script></head>
      <body><nav>site menu</nav><main id="main">
        <h2>Section <em>one</em></h2>
        <p>Use   <code>C_Timer.After</code>&nbsp;here &mdash; not OnUpdate.</p>
        <ul><li>first</li>
        <li>second</li></ul>
        <pre aria-label="code">line 1
  indented &lt;2&gt;</pre>
        <style>.a{}</style>
      </main></body></html>`;
    expect(htmlToText(html)).toBe(
      [
        "Guide & More",
        "",
        "## Section one",
        "",
        "Use C_Timer.After here — not OnUpdate.",
        "",
        "- first",
        "- second",
        "",
        "```",
        "line 1",
        "  indented <2>",
        "```",
        "",
      ].join("\n"),
    );
  });

  test("decodes numeric and named entities", () => {
    expect(decodeEntities("&#39;a&#x27; &lt;b&gt; &unknown;")).toBe("'a' <b> &unknown;");
  });
});

describe("pageFile", () => {
  test("mirrors the URL path inside the cache", () => {
    expect(pageFile("https://wowforeverguides.com/addons")).toBe("addons/index");
    expect(pageFile("https://wowforeverguides.com/addons/ai-prompts")).toBe("addons/ai-prompts");
  });

  test("can't climb out of the cache folder", () => {
    for (const url of [
      "https://wowforeverguides.com/addons/%2e%2e/%2e%2e/etc",
      "https://wowforeverguides.com/addons/%252e%252e/x",
      "https://wowforeverguides.com/addons/a%2Fb/..%5c..%5cx",
    ]) {
      const file = pageFile(url);
      expect(file.split("/")).not.toContain("..");
      expect(file.startsWith("/")).toBe(false);
    }
    expect(OUT_DIR.endsWith(".cache/wowforeverguides")).toBe(true);
  });
});

describe("compareManifests", () => {
  const page = (url: string, text: string) => ({
    url,
    file: pageFile(url),
    fetchedAt: "2026-01-01T00:00:00.000Z",
    sha256: sha256(text),
    htmlSha256: sha256(`<p>${text}</p>`),
  });
  const manifest = (pages: Manifest["pages"]): Manifest => ({
    syncedAt: "2026-01-01T00:00:00.000Z",
    userAgent: "VaultUI-dev-sync/1.0",
    pages,
  });

  test("reports changed, new and gone pages by text hash", () => {
    const before = manifest([page("https://s/addons/a", "one"), page("https://s/addons/b", "two")]);
    const after = manifest([
      page("https://s/addons/a", "one!"),
      page("https://s/addons/c", "three"),
    ]);
    expect(compareManifests(before, after)).toEqual({
      added: ["https://s/addons/c"],
      changed: ["https://s/addons/a"],
      removed: ["https://s/addons/b"],
      same: [],
    });
  });

  test("everything is new on the first sync", () => {
    const after = manifest([page("https://s/addons/a", "one")]);
    expect(compareManifests(null, after).added).toEqual(["https://s/addons/a"]);
  });
});
