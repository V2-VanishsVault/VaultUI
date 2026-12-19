/**
 * Tests for the gradient sampler: scripts/gradient-picks.ts (the port of the owner's DisplayVault
 * picker) and its use in scripts/gradients.ts (picks.json, the Lua groups, the preview page).
 *
 * The main test: at DisplayVault's limit of 8 per group, the port picks exactly the 838 gradients
 * DisplayVault stored, pack by pack, group by group, in order. The fixture was extracted from
 * DisplayVault's Gradients.lua by scripts/fixtures/extract-displayvault-picks.ts (ids only).
 *
 * The picker reads the full packs, which only the owner's catalog has (ADR-0037). Tests that run
 * it over the real packs skip where no catalog is found, such as CI; scripts/gradients.test.ts runs
 * the picker over a synthetic catalog everywhere.
 */
import { afterEach, describe, expect, test } from "bun:test";
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  appeal,
  DISPLAYVAULT_MAX,
  distance,
  MAX_PER_GROUP,
  pick,
  readSections,
  roundHalfEven,
  samples,
  sectionLabel,
  stopsOf,
} from "./gradient-picks.ts";
import {
  build,
  check,
  findCatalog,
  generate,
  OUT_DIR,
  PACKS,
  PICKS_FILE,
  type Picks,
  pickAll,
  readCatalog,
  readPicks,
  renderPreview,
  SAMPLER_FILE,
  SOURCE_DIR,
  valuesOf,
} from "./gradients.ts";

const dirs: string[] = [];
const scratch = (): string => {
  const dir = mkdtempSync(join(tmpdir(), "gradient-picks-test-"));
  dirs.push(dir);
  return dir;
};
afterEach(() => {
  for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

/** DisplayVault's pack keys -> ours. */
const DV_KEYS: Record<string, string> = {
  color: "color",
  pop: "pop",
  pastel: "pastel",
  cyberpunk: "cyberpunk",
  synthwave: "synthwave",
  rareEarth: "rare-earth",
};

type Fixture = { max: number; packs: Record<string, { group: string; ids: string[] }[]> };
const fixture = JSON.parse(
  readFileSync(join(import.meta.dir, "fixtures", "displayvault-picks-8.json"), "utf8"),
) as Fixture;

/** The owner's catalog when this machine has it; tests over the real packs skip without it. */
const CATALOG = findCatalog();
const NEEDS = "needs the owner's V2 gradient catalog; skipped without it (ADR-0037)";

const count = (packs: Picks["packs"]): number =>
  Object.values(packs)
    .flat()
    .reduce((n, g) => n + g.ids.length, 0);

describe("the port of DisplayVault's picker", () => {
  test.skipIf(CATALOG === null)(
    `at 8 per group it picks exactly DisplayVault's 838 gradients, in order (${NEEDS})`,
    () => {
      expect(fixture.max).toBe(DISPLAYVAULT_MAX);
      const { picks, missing } = pickAll(DISPLAYVAULT_MAX, CATALOG as string);
      expect(missing).toEqual({});
      const differences: string[] = [];
      for (const [dvKey, groups] of Object.entries(fixture.packs)) {
        const short = DV_KEYS[dvKey] as string;
        const ours = picks.packs[short] ?? [];
        if (ours.length !== groups.length)
          differences.push(`${short}: ${ours.length} groups, DisplayVault ${groups.length}`);
        groups.forEach((g, i) => {
          const o = ours[i];
          const want = g.ids.map((n) => `${short}/${n}`);
          if (!o || o.group !== g.group || o.ids.join() !== want.join())
            differences.push(`${short}/${g.group}: ${o?.ids.join()} vs ${want.join()}`);
        });
      }
      expect(differences).toEqual([]);
      expect(count(picks.packs)).toBe(838);
    },
  );

  test.skipIf(CATALOG === null)(
    `the picks at 6 are the first 6 the picker takes, so a subset of the picks at 8 (${NEEDS})`,
    () => {
      const six = pickAll(6, CATALOG as string).picks;
      const eight = pickAll(8, CATALOG as string).picks;
      for (const pack of PACKS) {
        (six.packs[pack.short] ?? []).forEach((g, i) => {
          expect(g.ids.length).toBeLessThanOrEqual(6);
          const wider = eight.packs[pack.short]?.[i];
          expect(wider?.group).toBe(g.group);
          for (const id of g.ids) expect(wider?.ids).toContain(id);
        });
      }
      expect(count(six.packs)).toBe(668);
      expect(six.packs).toEqual(readPicks().packs);
    },
  );

  test("reads section labels as DisplayVault did", () => {
    expect(sectionLabel("🔥 FIRE GRADIENTS")).toBe("Fire");
    expect(sectionLabel("☁️ SKY GRADIENT")).toBe("Sky");
    expect(sectionLabel("CELESTIAL & SPACE")).toBe("Celestial & Space");
    expect(sectionLabel("Gentle Touch Collection")).toBe("Gentle Touch Collection");
    expect(sectionLabel("80'S NEON")).toBe("80'S Neon"); // Python's str.title()
  });

  test("reads stops as hex, leaving out clear ones and unknown names", () => {
    const missing = new Set<string>();
    const colors = new Map([["crimson-50", "e83240"]]);
    const value =
      "linear-gradient(90deg, var(--crimson-50), rgba(0, 0, 0, 0) 20%, rgb(10.9, 20, 30), #ABCDEF, transparent, var(--nope-10))";
    expect(stopsOf(value, colors, missing)).toEqual(["e83240", "0a141e", "abcdef"]);
    expect([...missing]).toEqual(["nope-10"]);
  });

  test("groups by section comments, and starts a Gradients group before the first", () => {
    const css = [
      "--gradient-early: linear-gradient(#000000, #ffffff);",
      "/* ===== 🔥 FIRE GRADIENTS ===== */",
      "--gradient-ember: linear-gradient(#ff0000, #ffff00);",
      "--gradient-lone: linear-gradient(#ff0000, transparent);",
    ].join("\n");
    const { sections } = readSections(css, new Map());
    expect(sections.map((s) => [s.label, s.list.map((i) => i.name)])).toEqual([
      ["Gradients", ["early"]],
      ["Fire", ["ember"]],
    ]);
  });

  test("rounds halves to even, as Python does", () => {
    expect([0.5, 1.5, 2.5, 2.4999, 2.5001].map(roundHalfEven)).toEqual([0, 2, 2, 2, 3]);
  });

  test("scores and spreads as described", () => {
    const gray = samples(["808080", "808080"]);
    const flip = samples(["ff0000", "0000ff"]);
    expect(distance(flip, samples(["0000ff", "ff0000"]))).toBe(0);
    expect(appeal(samples(["ffd5d5", "f32425"]), ["ffd5d5", "f32425"])).toBeGreaterThan(
      appeal(gray, ["808080", "808080"]),
    );
    const items = [
      { stops: ["808080", "808080"] },
      { stops: ["808080", "818181"] }, // a near-copy of the first
      { stops: ["ffd5d5", "f32425"] },
      { stops: ["2a6fdb", "0b1f4d"] },
    ];
    // Three of four: the pink, the blue and one of the two grays, never both; in the given order.
    const got = pick(items, 3);
    expect(got.length).toBe(3);
    expect(got.slice(1)).toEqual([items[2], items[3]]);
    expect(pick(items, 5)).toBe(items);
  });
});

describe("picks.json and the build", () => {
  const copy = (): { src: string; out: string } => {
    const root = scratch();
    const src = join(root, "src");
    const out = join(root, "out");
    cpSync(SOURCE_DIR, src, { recursive: true });
    cpSync(OUT_DIR, out, { recursive: true });
    return { src, out };
  };

  test("the shipped picks.json has the documented shape and at most 6 per group", () => {
    const picks = readPicks();
    expect(picks.max).toBe(MAX_PER_GROUP);
    expect(Object.keys(picks.packs)).toEqual(PACKS.map((p) => p.short));
    for (const groups of Object.values(picks.packs))
      for (const g of groups) expect(g.ids.length).toBeLessThanOrEqual(picks.max);
  });

  test("the Lua ships only the picks, with their groups", () => {
    const lua = generate().get("Pop.lua") as string;
    expect(lua).toContain('        { "Colorful", 6 },');
    expect(lua).toContain('    "carnival=');
    const picked = readPicks().packs.pop?.flatMap((g) => g.ids) ?? [];
    const strings = [...lua.matchAll(/^ {4}"([a-z0-9-]+)=/gm)].map((m) => `pop/${m[1]}`);
    expect(strings).toEqual(picked);
  });

  test("a hand edit to picks.json fails the offline check, naming the id, until gradients:build", () => {
    const { src, out } = copy();
    const path = join(src, PICKS_FILE);
    const picks = JSON.parse(readFileSync(path, "utf8")) as Picks;
    const dropped = picks.packs.pop?.[0]?.ids.pop() as string;
    writeFileSync(path, JSON.stringify(picks));
    expect(check(src, out)[0]).toContain(`has ${dropped}, which picks.json does not pick`);
    expect(() => build(src, out, null)).toThrow(/with the catalog/);
  });

  test.skipIf(CATALOG === null)(
    `with the catalog, gradients:build refreshes sampler.json and the Lua after a hand edit (${NEEDS})`,
    () => {
      const { src, out } = copy();
      const path = join(src, PICKS_FILE);
      const picks = JSON.parse(readFileSync(path, "utf8")) as Picks;
      picks.packs.pop?.[0]?.ids.pop();
      writeFileSync(path, JSON.stringify(picks));
      build(src, out, CATALOG);
      expect(check(src, out)).toEqual([]);
      expect(readFileSync(join(out, "Pop.lua"), "utf8")).toContain('        { "Colorful", 5 },');
    },
  );

  test("the build names every picked id that does not exist", () => {
    const { src, out } = copy();
    const path = join(src, PICKS_FILE);
    const picks = JSON.parse(readFileSync(path, "utf8")) as Picks;
    picks.packs.pop?.[0]?.ids.push("pop/nope", "color/crimson-light");
    writeFileSync(path, JSON.stringify(picks));
    expect(() => generate(src)).toThrow(/color\/crimson-light .*is not a gradient.*pop\/nope/);
    const problems = check(src, out);
    expect(problems[0]).toContain("pop/nope");
    if (CATALOG !== null)
      expect(() => build(src, out, CATALOG)).toThrow(
        /color\/crimson-light .*is not a gradient.*pop\/nope .*is not a gradient/,
      );
    rmSync(path);
    expect(check(src, out)[0]).toContain("gradients:pick");
  });

  test("the build refuses a group with more than MAX_PER_GROUP ids", () => {
    const { src } = copy();
    const path = join(src, PICKS_FILE);
    const picks = JSON.parse(readFileSync(path, "utf8")) as Picks;
    const colorful = picks.packs.pop?.[0];
    const spare = picks.packs.pop?.[1]?.ids.splice(0, 1) ?? [];
    colorful?.ids.push(...spare);
    writeFileSync(path, JSON.stringify(picks));
    expect(colorful?.ids.length).toBe(MAX_PER_GROUP + 1);
    expect(() => generate(src)).toThrow(
      new RegExp(
        `pop: group "${colorful?.group}" has ${MAX_PER_GROUP + 1} ids, more than the ${MAX_PER_GROUP}`,
      ),
    );
  });

  test("the build refuses a picks.json whose max is above MAX_PER_GROUP", () => {
    const { src } = copy();
    const path = join(src, PICKS_FILE);
    const picks = JSON.parse(readFileSync(path, "utf8")) as Picks;
    picks.max = MAX_PER_GROUP + 1;
    writeFileSync(path, JSON.stringify(picks));
    expect(() => generate(src)).toThrow(/max is 7; it must be 1 to 6/);
  });

  test("gradients:pick refuses --max above MAX_PER_GROUP and writes nothing", () => {
    const before = readFileSync(join(SOURCE_DIR, PICKS_FILE), "utf8");
    const run = Bun.spawnSync([
      "bun",
      join(import.meta.dir, "gradients.ts"),
      "pick",
      "--max",
      "50",
    ]);
    expect(run.exitCode).toBe(1);
    expect(run.stderr.toString()).toContain("--max 50 is more than the 6 per group");
    expect(readFileSync(join(SOURCE_DIR, PICKS_FILE), "utf8")).toBe(before);
  });

  test.skipIf(CATALOG === null)(
    `the preview is one self-contained page with every pick drawn by its CSS value (${NEEDS})`,
    () => {
      const catalog = CATALOG as string;
      const { picks, totals } = pickAll(6, catalog);
      const html = renderPreview(
        picks,
        totals,
        valuesOf(readCatalog(catalog)),
        pickAll(8, catalog).picks,
      );
      expect(html.startsWith("<!DOCTYPE html>")).toBe(true);
      expect(html).not.toMatch(/https?:|<script|<link|@import|url\(/);
      expect((html.match(/<h2>/g) ?? []).length).toBe(6);
      expect((html.match(/class="t"/g) ?? []).length).toBe(668);
      expect(html).toContain("Cut vs 8:");
      expect(html).toContain("background:linear-gradient(");
    },
  );

  test("the committed sampler.json lists exactly the picks, in order", () => {
    const sampler = JSON.parse(readFileSync(join(SOURCE_DIR, SAMPLER_FILE), "utf8")) as {
      packs: Record<string, { groups: { group: string; gradients: { name: string }[] }[] }>;
    };
    for (const [short, groups] of Object.entries(readPicks().packs))
      expect(
        sampler.packs[short]?.groups.map((g) => ({
          group: g.group,
          ids: g.gradients.map((x) => `${short}/${x.name}`),
        })),
      ).toEqual(groups);
  });
});
