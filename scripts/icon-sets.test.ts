import { describe, expect, test } from "bun:test";
import { mkdtempSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  BUDGET,
  build,
  check,
  fileBytes,
  GLYPHS,
  type Glyph,
  type Layer,
  MARGIN,
  manifest,
  outputs,
  paletteColors,
  plan,
  plannedFiles,
  recipe,
  render,
  SETS,
  SIZES,
  thinPoints,
  UNITS,
} from "./icon-sets.ts";
import { decodeTga } from "./textures.ts";

/** The twenty keys of spec section 3.1, in its order. */
const SPEC_KEYS = [
  "character",
  "bags",
  "spellbook",
  "talents",
  "professions",
  "legacy",
  "quest-log",
  "world-map",
  "guild",
  "friends",
  "group-finder",
  "collections",
  "reputation",
  "currency",
  "pvp",
  "calendar",
  "settings",
  "game-menu",
  "shop",
  "help",
];

const LAYERS: readonly Layer[] = ["base", "highlight", "shade"];

/** Every layer at every size, rendered once for the whole file. */
const rendered = new Map<string, Uint8Array>();
const pixels = (g: Glyph, layer: Layer, size: number): Uint8Array => {
  const key = `${g.name}/${layer}/${size}`;
  let out = rendered.get(key);
  if (!out) {
    out = render(g, layer, size);
    rendered.set(key, out);
  }
  return out;
};

describe("the glyphs", () => {
  test("are the twenty of spec section 3.1, in its order", () => {
    expect(GLYPHS.map((g) => g.name)).toEqual(SPEC_KEYS);
  });

  test("every stroke is at least 4 units wide", () => {
    for (const glyph of GLYPHS)
      expect({ name: glyph.name, thin: thinPoints(glyph) }).toEqual({ name: glyph.name, thin: [] });
  });

  test("the thin-stroke check catches a 3-unit line", () => {
    const line: Glyph = {
      name: "line",
      window: "test",
      sdf: (x, y) => Math.max(Math.abs(y - 32) - 1.5, Math.abs(x - 32) - 20),
      colors: ["azure-45", "azure-70"],
    };
    expect(thinPoints(line).length).toBeGreaterThan(0);
  });

  test("keep a margin of 2.5 units: the outer texel ring is empty at every size", () => {
    expect(MARGIN).toBe(2.5);
    for (const glyph of GLYPHS) {
      for (let y = 0; y < UNITS; y += 0.25) {
        for (const x of [MARGIN - 0.01, UNITS - MARGIN + 0.01]) {
          expect(glyph.sdf(x, y)).toBeGreaterThan(0);
          expect(glyph.sdf(y, x)).toBeGreaterThan(0);
        }
      }
      for (const size of SIZES) {
        const base = pixels(glyph, "base", size);
        for (let i = 0; i < size; i++) {
          for (const [x, y] of [
            [i, 0],
            [i, size - 1],
            [0, i],
            [size - 1, i],
          ] as const)
            expect(base[(y * size + x) * 4 + 3]).toBe(0);
        }
      }
    }
  });

  test("fill a fair share of the square, so none looks lost beside the others", () => {
    for (const glyph of GLYPHS) {
      const base = pixels(glyph, "base", 64);
      let sum = 0;
      for (let i = 3; i < base.length; i += 4) sum += base[i] ?? 0;
      const share = sum / 255 / (64 * 64);
      expect({ name: glyph.name, share: share > 0.15 && share < 0.75 }).toEqual({
        name: glyph.name,
        share: true,
      });
    }
  });
});

describe("the layers", () => {
  // The first test here renders every glyph, layer and size (cached for the rest), which takes
  // several seconds, more on CI runners than Bun's 5-second default allows.
  test("are white RGB with the strength in alpha", { timeout: 120_000 }, () => {
    for (const glyph of GLYPHS)
      for (const layer of LAYERS)
        for (const size of SIZES) {
          // Count bad pixels and assert once: an expect() per pixel was over a million calls,
          // slow enough to time out on CI.
          const px = pixels(glyph, layer, size);
          let notWhite = 0;
          for (let i = 0; i < px.length; i += 4)
            if (px[i] !== 255 || px[i + 1] !== 255 || px[i + 2] !== 255) notWhite++;
          expect({ glyph: glyph.name, layer, size, notWhite }).toEqual({
            glyph: glyph.name,
            layer,
            size,
            notWhite: 0,
          });
        }
  });

  test("highlight and shade stay inside the base and are not empty", { timeout: 120_000 }, () => {
    for (const glyph of GLYPHS)
      for (const layer of ["highlight", "shade"] as const)
        for (const size of SIZES) {
          const base = pixels(glyph, "base", size);
          const px = pixels(glyph, layer, size);
          let total = 0;
          let outside = 0;
          for (let i = 3; i < px.length; i += 4) {
            if ((px[i] ?? 0) > (base[i] ?? 0) + 1) outside++;
            total += px[i] ?? 0;
          }
          expect({ glyph: glyph.name, layer, size, outside }).toEqual({
            glyph: glyph.name,
            layer,
            size,
            outside: 0,
          });
          expect(total).toBeGreaterThan(0);
        }
  });

  test("the highlight is lit from the top left and the shade from the bottom right", () => {
    // The game-menu bars: the top rim of the first bar lights, its bottom rim shades.
    const menu = GLYPHS.find((g) => g.name === "game-menu") as Glyph;
    const hl = pixels(menu, "highlight", 64);
    const sh = pixels(menu, "shade", 64);
    const at = (px: Uint8Array, x: number, y: number) => px[(y * 64 + x) * 4 + 3] ?? 0;
    expect(at(hl, 30, 14)).toBeGreaterThan(at(hl, 30, 19));
    expect(at(sh, 30, 19)).toBeGreaterThan(at(sh, 30, 14));
  });

  test("render the same bytes every time", () => {
    const glyph = GLYPHS[0] as Glyph;
    expect(render(glyph, "highlight", 32)).toEqual(pixels(glyph, "highlight", 32));
  });
});

describe("the sets and the budget", () => {
  test("mono writes the base, color the highlight and shade, at 32 and 64", () => {
    expect(SIZES).toEqual([32, 64]);
    expect(SETS.map((s) => [s.id, s.style, s.writes])).toEqual([
      ["vault-mono", "mono", ["base"]],
      ["vault-color", "color", ["highlight", "shade"]],
    ]);
  });

  test("the plan is 410,320 bytes of mono and 820,640 of color, inside 1.25 MiB", () => {
    expect(BUDGET).toBe(1_310_720);
    const files = plannedFiles();
    const bytesOf = (dir: string) =>
      files.filter((f) => f.path.startsWith(`${dir}/`)).reduce((s, f) => s + fileBytes(f.size), 0);
    expect(bytesOf("mono")).toBe(410_320);
    expect(bytesOf("color")).toBe(820_640);
    const p = plan();
    expect(p.count).toBe(120);
    expect(p.bytes).toBe(1_230_960);
    expect(p.problems).toEqual([]);
  });

  test("a plan over budget fails before anything is drawn", () => {
    const p = plan(GLYPHS, 1_000_000);
    expect(p.problems.length).toBe(1);
    const extra = [...GLYPHS, ...GLYPHS.map((g) => ({ ...g, name: `${g.name}-2` }))];
    // Twice the glyphs is over 1.25 MiB; outputs throws without calling a glyph's sdf.
    let called = false;
    const spied = extra.map((g) => ({
      ...g,
      sdf: (x: number, y: number) => {
        called = true;
        return g.sdf(x, y);
      },
    }));
    expect(() => outputs(spied)).toThrow(/over the icons budget/);
    expect(called).toBe(false);
  });

  test("every recipe color is a V2 palette color, and the recipe has its four layers", () => {
    const palette = paletteColors();
    for (const glyph of GLYPHS) {
      for (const c of glyph.colors) expect(palette.has(c)).toBe(true);
      const r = recipe(glyph);
      expect(r.map((l) => l.key)).toEqual(["shadow", "base", "shade", "highlight"]);
      expect(r[3]?.blend).toBe("ADD");
    }
  });
});

describe("manifests and files", () => {
  test("each manifest lists every icon, sorted, with its layers; color adds a recipe", () => {
    const mono = manifest(SETS[0] as (typeof SETS)[number]);
    const color = manifest(SETS[1] as (typeof SETS)[number]);
    expect(mono).toContain('ns.IconSets.mono = {\n    id = "vault-mono",');
    expect(color).toContain('ns.IconSets.color = {\n    id = "vault-color",');
    for (const g of GLYPHS) {
      expect(mono).toContain(`["${g.name}"] = { layers = { base = "mono\\\\${g.name}" } },`);
      expect(color).toContain(`highlight = "color\\\\${g.name}-highlight"`);
    }
    expect(mono).not.toContain("recipe = {");
    expect(color.match(/recipe = \{/g)?.length).toBe(20);
    for (const text of [mono, color])
      for (const line of text.split("\n")) expect(line.length).toBeLessThanOrEqual(120);
  });

  test("the files on disk are current", { timeout: 120_000 }, () => {
    expect(check()).toEqual([]);
  });

  test("build writes 120 TGAs and two manifests; check finds stale, missing and leftover files", {
    timeout: 120_000,
  }, () => {
    const dir = mkdtempSync(join(tmpdir(), "iconsets-"));
    try {
      const { files, bytes } = build(dir);
      expect(files.length).toBe(122);
      expect(bytes).toBe(1_230_960);
      expect(check(dir)).toEqual([]);
      const first = join(dir, "mono", "bags-32.tga");
      const decoded = decodeTga(new Uint8Array(readFileSync(first)));
      expect(decoded.width).toBe(32);
      writeFileSync(first, new Uint8Array([1, 2, 3]));
      writeFileSync(join(dir, "color", "old-32.tga"), new Uint8Array([1]));
      rmSync(join(dir, "color", "bags-shade-64.tga"));
      const problems = check(dir);
      expect(problems.some((p) => p.includes("bags-32.tga is stale"))).toBe(true);
      expect(problems.some((p) => p.includes("bags-shade-64.tga is missing"))).toBe(true);
      expect(problems.some((p) => p.includes("old-32.tga is no longer generated"))).toBe(true);
      build(dir);
      expect(readdirSync(join(dir, "color"))).not.toContain("old-32.tga");
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  });
});
