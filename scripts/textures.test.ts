/**
 * Tests for scripts/textures.ts: TGA and PNG encoding, power-of-two sizes, the planning check and
 * budgets per target, determinism per target, seams, the white-fill rule and its bar exemption,
 * the shapes of key textures, the building blocks, the manifests and the staleness check.
 */
import { afterEach, describe, expect, test } from "bun:test";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  build,
  check,
  decodePng,
  decodeTga,
  encodePng,
  encodeTga,
  erf,
  faceHoverR,
  faceR,
  fbm,
  glyph,
  hash2,
  MANIFEST_FILE,
  manifest,
  outputs,
  PILL_CAP,
  PROBE_PNG,
  plan,
  plannedBytes,
  polarWarp,
  pow2,
  ROUND_RADII,
  render,
  ridged,
  SHADE_DEPTH,
  sdCircle,
  sdHexagon,
  sdRoundBox,
  sdSegment,
  sdStar,
  seamProblems,
  TARGETS,
  TEXTURES,
  type Texture,
  texturesFor,
  valueNoise,
  voronoi,
  warp,
} from "./textures.ts";

const byName = (name: string) => {
  const t = TEXTURES.find((x) => x.name === name);
  if (!t) throw new Error(`no texture ${name}`);
  return t;
};
const rendered = new Map<string, Uint8Array>();
const pixels = (name: string): Uint8Array => {
  let px = rendered.get(name);
  if (!px) {
    px = render(byName(name));
    rendered.set(name, px);
  }
  return px;
};
const alphaAt = (name: string, x: number, y: number): number => {
  const t = byName(name);
  return pixels(name)[(y * t.width + x) * 4 + 3] ?? -1;
};

// Tests that draw every texture of a target take seconds, and longer on a CI runner: the
// stale-file check took 5.9 s there, past bun's 5 s default. They get 30 s instead.
const DRAWS_EVERY_TEXTURE = 30_000;

const dirs: string[] = [];
afterEach(() => {
  for (const dir of dirs.splice(0)) rmSync(dir, { recursive: true, force: true });
});

// Spec section 7.2: exactly these textures in each target.
const CORE_NEW = [
  "dot-glow",
  "glow-core",
  "sheen-band",
  "edge-glow",
  "fade-h",
  "wave-edge",
  "flow-noise",
  "dash",
  "ring-soft",
  "twinkle",
  "bracket-corner",
  "teardrop",
];
// Web-look spec (docs/plan/web-look.md) section 7: the new names, size, kind, slice and stroke.
const WEB_LOOK: Record<
  string,
  { width: number; height: number; kind: string; slice?: number; stroke?: number }
> = {
  "face-a": { width: 64, height: 32, kind: "fill" },
  "face-b": { width: 32, height: 16, kind: "fill" },
  "face-c": { width: 32, height: 16, kind: "fill" },
  "face-hover-a": { width: 64, height: 32, kind: "fill" },
  "face-hover-b": { width: 32, height: 16, kind: "fill" },
  "face-hover-c": { width: 32, height: 16, kind: "fill" },
  "thumb-brushed": { width: 64, height: 64, kind: "fill" },
  "thumb-sheen": { width: 32, height: 32, kind: "fill" },
  "thumb-bevel-light": { width: 32, height: 32, kind: "highlight" },
  "thumb-bevel-shade": { width: 32, height: 32, kind: "shade" },
  "well-shade": { width: 32, height: 16, kind: "shade" },
  "focus-ring": { width: 32, height: 32, kind: "fill", slice: 12, stroke: 1.5 },
  "field-ring": { width: 32, height: 32, kind: "fill", slice: 10, stroke: 2.25 },
  "round-10": { width: 32, height: 32, kind: "mask", slice: 10 },
};
const MEDIA_GROUPS: Record<string, string[]> = {
  bars: [
    "bar-flat",
    "bar-soft",
    "bar-gloss",
    "bar-matte",
    "bar-carbon",
    "bar-stripes",
    "bar-hex",
    "bar-brushed",
    "bar-liquid",
    "bar-marble",
    "bar-wood",
    "bar-plate",
    "bar-fire",
    "bar-frost",
    "bar-arcane",
    "bar-nature",
    "bar-shadow",
    "bar-holy",
  ],
  overlays: [
    "frosted-glass",
    "light-net",
    "circuit",
    "spiral-noise",
    "flow-noise-wide",
    "runes",
    "rime",
    "spark-field",
    "ice-veins",
    "smoke",
    "forked-arc",
    "hex-grid",
    "scales",
    "stripes-wide",
    "pillow-highlight",
    "pillow-shade",
    "stripes-thin",
    "chevrons",
    "gloss-glass",
    "gloss-round",
  ],
  backgrounds: [
    "cloud-noise",
    "ridged-noise",
    "cell-noise",
    "fibers",
    "pebble",
    "vignette",
    "noise-soft",
    "linen",
    "dots",
    "grid-lines",
  ],
  effects: [
    "ring-glow",
    "shockwave",
    "starburst",
    "rune-ring-a",
    "rune-ring-b",
    "halo",
    "flare-4",
    "ring-thin",
    "streak",
  ],
  masks: ["mask-hex", "mask-diamond", "mask-octagon", "mask-squircle", "mask-ring"],
  sheets: ["fx-bloom-sheet", "fx-loop-sheet", "fx-candle-sheet"],
};
const GROUP_BYTES: Record<string, number> = {
  bars: 382_276,
  overlays: 735_592,
  backgrounds: 434_356,
  effects: 381_090,
  masks: 82_010,
  sheets: 262_198,
};
const sumBytes = (names: string[]) => names.reduce((s, n) => s + plannedBytes(byName(n)), 0);

describe("TGA", () => {
  test("writes an 18-byte header for uncompressed 32-bit BGRA, bottom-left origin", () => {
    const rgba = new Uint8Array([10, 20, 30, 40, 50, 60, 70, 80]);
    const bytes = encodeTga(2, 1, rgba);
    expect(bytes.length).toBe(18 + 8);
    expect(bytes[2]).toBe(2);
    expect([bytes[12], bytes[13], bytes[14], bytes[15]]).toEqual([2, 0, 1, 0]);
    expect(bytes[16]).toBe(32);
    expect(bytes[17]).toBe(8);
    expect(Array.from(bytes.slice(18, 22))).toEqual([30, 20, 10, 40]);
  });

  test("stores rows bottom-up and reads back what it wrote", () => {
    const t = byName("gloss");
    const rgba = render(t);
    const decoded = decodeTga(encodeTga(t.width, t.height, rgba));
    expect(decoded.width).toBe(t.width);
    expect(decoded.height).toBe(t.height);
    expect(Array.from(decoded.rgba)).toEqual(Array.from(rgba));
    const bytes = encodeTga(t.width, t.height, rgba);
    expect(bytes[21]).toBe(rgba[(t.height - 1) * t.width * 4 + 3]);
  });

  test("refuses sizes that are not powers of two", () => {
    expect(() => encodeTga(3, 4, new Uint8Array(48))).toThrow("power of two");
  });
});

describe("PNG (probe T1)", () => {
  test("our writer round-trips RGBA pixels with valid chunks", () => {
    const rgba = new Uint8Array(4 * 4 * 4).map((_, i) => (i * 37) & 0xff);
    const png = encodePng(4, 4, rgba);
    expect(Array.from(png.slice(0, 8))).toEqual([137, 80, 78, 71, 13, 10, 26, 10]);
    expect(String.fromCharCode(...png.slice(12, 16))).toBe("IHDR");
    const back = decodePng(png);
    expect([back.width, back.height]).toEqual([4, 4]);
    expect(Array.from(back.rgba)).toEqual(Array.from(rgba));
  });

  test("a corrupted chunk is refused", () => {
    const png = encodePng(2, 2, new Uint8Array(16).fill(255));
    png[20] = (png[20] ?? 0) ^ 0xff;
    expect(() => decodePng(png)).toThrow("CRC");
  });

  test(
    "the media AddOn gets probe-png.png, 16 by 16 RGBA, and the manifest never lists it",
    () => {
      const out = outputs("media");
      const png = out.get(PROBE_PNG);
      expect(png).toBeDefined();
      const decoded = decodePng(png ?? new Uint8Array());
      expect([decoded.width, decoded.height]).toEqual([16, 16]);
      expect(decoded.rgba[(8 * 16 + 8) * 4 + 3]).toBeGreaterThan(200);
      expect(decoded.rgba[3]).toBe(0);
      expect(manifest("media")).not.toContain("probe");
      expect(outputs("core").has(PROBE_PNG)).toBe(false);
    },
    DRAWS_EVERY_TEXTURE,
  );
});

describe("the planning check (ADR-0048)", () => {
  test("each target's plan fits its budget: VCL 320 KiB (ADR-0057), media 2.5 MB", () => {
    expect(TARGETS.core.budget).toBe(327_680);
    expect(TARGETS.media.budget).toBe(2_621_440);
    const core = plan("core");
    const media = plan("media");
    expect(core.problems).toEqual([]);
    expect(media.problems).toEqual([]);
    expect(core.bytes).toBeLessThanOrEqual(core.budget);
    expect(media.bytes).toBeLessThanOrEqual(media.budget);
  });

  test("an over-budget plan fails before anything is drawn", () => {
    let drawn = 0;
    const huge: Texture = {
      name: "huge",
      width: 1024,
      height: 1024,
      kind: "fill",
      target: "core",
      lsm: [],
      alpha: () => {
        drawn++;
        return 1;
      },
    };
    const list = [...TEXTURES, huge];
    expect(plan("core", list).problems[0]).toContain("over its budget");
    expect(() => outputs("core", list)).toThrow("nothing was drawn");
    expect(drawn).toBe(0);
    // The media target is unaffected by a core texture.
    expect(plan("media", list).problems).toEqual([]);
  });

  test("VCL: the 12 structural sprites of section 7.2, 28,952 bytes", () => {
    for (const name of CORE_NEW) expect(byName(name).target ?? "core").toBe("core");
    expect(sumBytes(CORE_NEW)).toBe(28_952);
  });

  // The one place the library's exact total and file count are pinned (320,910 bytes, 47 files):
  // textures_spec.lua checks only the hard 320 KiB budget against the manifest.
  test("VCL: the web look's 14 textures, 67,836 bytes; the library's total is the three groups", () => {
    const names = Object.keys(WEB_LOOK);
    for (const name of names) expect(byName(name).target ?? "core").toBe("core");
    expect(sumBytes(names)).toBe(67_836);
    expect(plan("core").bytes).toBe(224_122 + 28_952 + 67_836);
    expect(texturesFor("core").length).toBe(21 + 12 + 14);
    // The old dome thumb is gone: the aluminium thumb supersedes it.
    for (const gone of ["thumb-body-inner", "thumb-body-outer", "thumb-dome"])
      expect(TEXTURES.some((t) => t.name === gone)).toBe(false);
  });

  test("media: 65 textures in the six groups of section 7.2, 2,277,522 bytes", () => {
    const all = Object.values(MEDIA_GROUPS).flat();
    expect(new Set(all).size).toBe(65);
    expect(
      texturesFor("media")
        .map((t) => t.name)
        .sort(),
    ).toEqual([...all].sort());
    for (const [group, names] of Object.entries(MEDIA_GROUPS)) {
      expect(sumBytes(names)).toBe(GROUP_BYTES[group] ?? -1);
    }
    expect(plan("media").bytes).toBe(2_277_522);
  });

  test("no name repeats across the targets (they share VCL.TextureList)", () => {
    const names = TEXTURES.map((t) => t.name);
    expect(new Set(names).size).toBe(names.length);
  });
});

describe("the texture set", () => {
  test("every texture has power-of-two sides", () => {
    for (const t of TEXTURES) {
      expect(pow2(t.width)).toBe(t.width);
      expect(pow2(t.height)).toBe(t.height);
    }
  });

  test(
    "output is deterministic per target",
    () => {
      for (const target of ["core", "media"] as const) {
        for (const t of texturesFor(target)) {
          expect(Array.from(render(t))).toEqual(Array.from(pixels(t.name)));
        }
        expect(manifest(target)).toBe(manifest(target));
      }
    },
    DRAWS_EVERY_TEXTURE,
  );

  test("every kind but shade and bar is white; only alpha carries the shape", () => {
    for (const t of TEXTURES.filter((x) => x.kind !== "shade" && x.kind !== "bar")) {
      const rgba = pixels(t.name);
      for (let i = 0; i < rgba.length; i += 4) {
        if (rgba[i] !== 255 || rgba[i + 1] !== 255 || rgba[i + 2] !== 255) {
          throw new Error(`${t.name} is not white at texel ${i / 4}`);
        }
      }
    }
  });

  test("bar textures are opaque gray, in the media AddOn, registered as statusbar", () => {
    const bars = TEXTURES.filter((t) => t.kind === "bar");
    expect(bars.map((t) => t.name).sort()).toEqual([...(MEDIA_GROUPS.bars ?? [])].sort());
    for (const t of bars) {
      expect(t.target).toBe("media");
      expect(t.lsm).toEqual(["statusbar"]);
      expect(t.tile).toBeTruthy();
      const rgba = pixels(t.name);
      let min = 255;
      for (let i = 0; i < rgba.length; i += 4) {
        expect(rgba[i + 3]).toBe(255);
        expect(rgba[i]).toBe(rgba[i + 1] ?? -1);
        expect(rgba[i]).toBe(rgba[i + 2] ?? -1);
        min = Math.min(min, rgba[i] ?? 0);
      }
      // Tinted by multiply, so never near black.
      expect(min).toBeGreaterThan(60);
    }
    expect(pixels("bar-flat").every((v) => v === 255)).toBe(true);
  });

  test("shade textures darken their gray with alpha, for MOD", () => {
    for (const name of ["bevel-shade", "pillow-shade", "vignette"]) {
      const rgba = pixels(name);
      for (let i = 0; i < rgba.length; i += 4) {
        const a = (rgba[i + 3] ?? 0) / 255;
        expect(
          Math.abs((rgba[i] ?? 0) - Math.round((1 - SHADE_DEPTH * a) * 255)),
        ).toBeLessThanOrEqual(1);
      }
    }
  });

  test("every tiling texture has no seam along the axes it tiles", () => {
    const problems = TEXTURES.flatMap((t) => seamProblems(t, pixels(t.name)));
    expect(problems).toEqual([]);
    // Every catalogue texture marked tile in section 7.2 tiles (spark-field along x only).
    for (const name of [
      "flow-noise",
      "dash",
      "noise",
      "stripes",
      "cloud-noise",
      "smoke",
      "hex-grid",
      "bar-brushed",
    ]) {
      expect(byName(name).tile).toBeTruthy();
    }
  });

  test("the seam check catches a texture that does not wrap", () => {
    const n = fbm(4, 4, 4, 1);
    const broken: Texture = {
      name: "broken",
      width: 64,
      height: 64,
      kind: "fill",
      tile: true,
      point: true,
      lsm: [],
      // Sampled over 1.37 periods, so the right edge does not meet the left one.
      alpha: (x, y) => n((x / 64) * 1.37, (y / 64) * 1.37),
    };
    expect(seamProblems(broken).length).toBeGreaterThan(0);
    expect(seamProblems({ ...broken, tile: false })).toEqual([]);
  });

  test("gloss fades from the top; the bevels light opposite edges", () => {
    expect(alphaAt("gloss", 4, 0)).toBeGreaterThan(200);
    expect(alphaAt("gloss", 4, 127)).toBe(0);
    expect(alphaAt("bevel-highlight", 16, 0)).toBeGreaterThan(150);
    expect(alphaAt("bevel-highlight", 16, 31)).toBe(0);
    expect(alphaAt("bevel-shade", 16, 31)).toBeGreaterThan(150);
    expect(alphaAt("bevel-shade", 16, 0)).toBe(0);
  });

  test("soft-radial is opaque in the centre and clear in the corners", () => {
    expect(alphaAt("soft-radial", 64, 64)).toBe(255);
    expect(alphaAt("soft-radial", 0, 0)).toBe(0);
    expect(alphaAt("soft-radial", 64, 32)).toBeLessThan(alphaAt("soft-radial", 64, 60));
  });

  test("soft-shadow is half strength at the box edge and nearly full in the middle", () => {
    expect(alphaAt("soft-shadow", 0, 32)).toBeLessThan(5);
    expect(Math.abs(alphaAt("soft-shadow", 16, 32) - 128)).toBeLessThan(16);
    expect(alphaAt("soft-shadow", 31, 31)).toBeGreaterThan(250);
  });

  test("rounded textures have clear corners, a solid middle and slice = radius", () => {
    for (const r of ROUND_RADII) {
      const t = byName(`round-${r}`);
      expect(t.slice).toBe(r);
      expect(t.width).toBeGreaterThanOrEqual(2 * r + 2);
      expect(alphaAt(t.name, 0, 0)).toBeLessThan(128);
      expect(alphaAt(t.name, t.width / 2, t.height / 2)).toBe(255);
    }
  });

  test("pill caps are half discs whose flat edge is solid, so a CLAMP wrap carries it on", () => {
    const r = PILL_CAP / 2;
    for (let i = 0; i < PILL_CAP; i++) {
      expect(alphaAt("pill-left", r - 1, i)).toBe(255);
      expect(alphaAt("pill-right", 0, i)).toBe(255);
      expect(alphaAt("pill-top", i, r - 1)).toBe(255);
      expect(alphaAt("pill-bottom", i, 0)).toBe(255);
    }
    expect(alphaAt("pill-left", 0, 0)).toBe(0);
    expect(alphaAt("pill-left", 0, PILL_CAP - 1)).toBe(0);
    expect(alphaAt("pill-left", 0, r)).toBeGreaterThan(128);
    expect(alphaAt("pill-right", r - 1, 0)).toBe(0);
    expect(alphaAt("pill-top", 0, 0)).toBe(0);
    expect(alphaAt("pill-bottom", PILL_CAP - 1, r - 1)).toBe(0);
    for (let y = 0; y < PILL_CAP; y++) {
      for (let x = 0; x < r; x++) {
        expect(alphaAt("pill-right", x, y)).toBe(alphaAt("pill-left", r - 1 - x, y));
        expect(alphaAt("pill-top", y, x)).toBe(alphaAt("pill-left", x, y));
        expect(alphaAt("pill-bottom", y, x)).toBe(alphaAt("pill-right", x, y));
      }
    }
    for (const side of ["left", "right", "top", "bottom"]) {
      const t = byName(`pill-${side}`);
      expect(t.kind).toBe("mask");
      expect(t.slice).toBeUndefined();
      expect(t.lsm).toEqual([]);
    }
  });

  test("the web-look textures have the names, sizes, kinds, slices and strokes of section 7", () => {
    for (const [name, want] of Object.entries(WEB_LOOK)) {
      const t = byName(name);
      expect({
        width: t.width,
        height: t.height,
        kind: t.kind,
        slice: t.slice,
        stroke: t.stroke,
      }).toEqual({ slice: undefined, stroke: undefined, ...want });
      expect(t.lsm).toEqual([]);
      expect(t.tile).toBeFalsy();
    }
    expect(ROUND_RADII).toContain(10);
  });

  test("the button faces ramp as the web's radial gradients do", () => {
    // The face ellipse: r = .111 at the bottom centre, so face-a is about .49 there.
    expect(faceR(0.5, 1)).toBeCloseTo(0.08 / 0.72, 6);
    expect(1 - faceR(0.5, 1) / 0.22).toBeCloseTo(0.495, 2);
    expect(faceHoverR(0.5, 1)).toBeCloseTo(0.08 / 0.78, 6);
    // Pixel centres follow the formula (the ramps are linear, so supersampling keeps it).
    const near = (name: string, x: number, y: number, want: number) => {
      const t = byName(name);
      const got = alphaAt(name, x, y) / 255;
      expect(Math.abs(got - want), `${name} at ${x},${y}`).toBeLessThan(3 / 255);
      return t;
    };
    const centre = (t: Texture, x: number, y: number) => [
      (x + 0.5) / t.width,
      (y + 0.5) / t.height,
    ];
    for (const [name, f] of [
      ["face-a", (r: number) => Math.max(0, 1 - r / 0.22)],
      ["face-b", (r: number) => Math.min(1, Math.max(0, (0.58 - r) / 0.36))],
      ["face-c", (r: number) => Math.min(1, Math.max(0, (1 - r) / 0.42))],
    ] as const) {
      const t = byName(name);
      for (const [x, y] of [
        [t.width / 2, t.height - 1],
        [t.width / 2, t.height / 2],
        [t.width / 4, t.height - 1],
        [2, t.height - 3],
      ] as const) {
        const [u, v] = centre(t, x, y);
        near(name, x, y, f(faceR(u ?? 0, v ?? 0)));
      }
    }
    // The glows are clear at the top; face-c is solid wherever r <= .58.
    expect(alphaAt("face-a", 32, 0)).toBe(0);
    expect(alphaAt("face-hover-a", 32, 0)).toBe(0);
    expect(alphaAt("face-a", 32, 31)).toBeGreaterThan(alphaAt("face-a", 32, 29));
    expect(alphaAt("face-c", 16, 15)).toBe(255);
    expect(alphaAt("face-c", 16, 0)).toBe(0);
    // The hover glow reaches less far than the resting one (stop .20 against .22).
    expect(alphaAt("face-hover-a", 32, 31)).toBeLessThan(alphaAt("face-a", 32, 31) + 1);
    // The three layers of a face meet: c is solid where b starts to fade, b where a does.
    expect(alphaAt("face-c", 16, 15)).toBe(255);
    expect(alphaAt("face-b", 16, 15)).toBe(255);
    expect(alphaAt("face-hover-b", 16, 15)).toBe(255);
    expect(alphaAt("face-hover-c", 16, 15)).toBe(255);
  });

  test("thumb-brushed: concentric rings coarse enough to read at 14 px, dimmer across the light's diagonal", () => {
    // Along the radius to the right of the centre (row 32 of 64), the rings rise and fall
    // smoothly: the face is 11 to 14 px in game (4.5 to 6 texels a pixel), so rings a texel or
    // so apart blur to flat gray or shimmer. The mean second difference measures how much the
    // alpha changes direction from texel to texel (about 19 for rings 1.2 texels a cell, about 6
    // at 2.9 texels a cell).
    const row = Array.from({ length: 28 }, (_, i) => alphaAt("thumb-brushed", 33 + i, 32));
    let bend = 0;
    for (let i = 1; i < row.length - 1; i++)
      bend += Math.abs((row[i - 1] ?? 0) - 2 * (row[i] ?? 0) + (row[i + 1] ?? 0));
    expect(bend / (row.length - 2)).toBeLessThanOrEqual(9);
    expect(Math.max(...row) - Math.min(...row)).toBeGreaterThan(40);
    // Concentric: the same radius reads the same to the left, above and below.
    for (const d of [5, 11, 17, 23]) {
      const right = alphaAt("thumb-brushed", 32 + d, 32);
      expect(Math.abs(alphaAt("thumb-brushed", 31 - d, 32) - right)).toBeLessThan(40);
    }
    // Dimmer across the diagonal (top right) than along it (top left), at the same radius.
    // The same radius, so the same ring: only the angle differs (1 along it, 0.6 across).
    const along = alphaAt("thumb-brushed", 10, 10);
    const across = alphaAt("thumb-brushed", 53, 10);
    expect(across).toBeLessThan(along * 0.65);
    expect(across).toBeGreaterThan(along * 0.55);
    // Never clear and never solid, so the base shows between the rings.
    for (const a of row) {
      expect(a).toBeGreaterThan(40);
      expect(a).toBeLessThan(240);
    }
  });

  test("thumb-sheen: two opposite bright wedges on the top-left to bottom-right diagonal", () => {
    const tl = alphaAt("thumb-sheen", 8, 8);
    const br = alphaAt("thumb-sheen", 23, 23);
    expect(tl).toBeGreaterThan(150);
    expect(Math.abs(tl - br)).toBeLessThan(8);
    // Across the other diagonal it is dark.
    expect(alphaAt("thumb-sheen", 23, 8)).toBeLessThan(20);
    expect(alphaAt("thumb-sheen", 8, 23)).toBeLessThan(20);
    // A wedge: at the same radius it narrows off its axis.
    expect(alphaAt("thumb-sheen", 5, 12)).toBeLessThan(tl);
  });

  test("thumb-bevel: a narrow lit rim at the top left and a shaded rim at the bottom right", () => {
    // On the rim (radius about 16 of 16 texels), along the diagonal.
    expect(alphaAt("thumb-bevel-light", 4, 4)).toBeGreaterThan(150);
    expect(alphaAt("thumb-bevel-light", 27, 27)).toBe(0);
    expect(alphaAt("thumb-bevel-shade", 27, 27)).toBeGreaterThan(150);
    expect(alphaAt("thumb-bevel-shade", 4, 4)).toBe(0);
    // Narrow: clear four texels in from the edge, and at the centre.
    for (const name of ["thumb-bevel-light", "thumb-bevel-shade"]) {
      expect(alphaAt(name, 16, 16)).toBe(0);
      expect(alphaAt(name, 16, 4)).toBeLessThan(10);
      expect(alphaAt(name, 4, 16)).toBeLessThan(10);
      expect(alphaAt(name, 27, 16)).toBeLessThan(10);
    }
    // The top edge's middle is lit, less than the diagonal; the right edge's middle is shaded.
    expect(alphaAt("thumb-bevel-light", 16, 0)).toBeGreaterThan(60);
    expect(alphaAt("thumb-bevel-shade", 31, 16)).toBeGreaterThan(60);
  });

  test("well-shade: darkest along the top, clear outside the pill, a shade for MOD", () => {
    expect(alphaAt("well-shade", 0, 0)).toBe(0);
    expect(alphaAt("well-shade", 31, 15)).toBe(0);
    expect(alphaAt("well-shade", 16, 0)).toBeGreaterThan(alphaAt("well-shade", 16, 8));
    expect(alphaAt("well-shade", 16, 0)).toBeGreaterThan(90);
    expect(alphaAt("well-shade", 16, 8)).toBeLessThan(10);
    // The shadows are offset down, so the top is darker than the bottom.
    expect(alphaAt("well-shade", 16, 0)).toBeGreaterThan(alphaAt("well-shade", 16, 15));
    // Left and right mirror each other.
    for (let y = 0; y < 16; y++)
      for (let x = 0; x < 16; x++)
        expect(alphaAt("well-shade", x, y)).toBe(alphaAt("well-shade", 31 - x, y));
    // Its RGB follows the shade rule.
    const rgba = pixels("well-shade");
    for (let i = 0; i < rgba.length; i += 4) {
      const a = (rgba[i + 3] ?? 0) / 255;
      expect(
        Math.abs((rgba[i] ?? 0) - Math.round((1 - SHADE_DEPTH * a) * 255)),
      ).toBeLessThanOrEqual(1);
    }
  });

  test("the rings are outlines: clear inside, solid on the stroke, clear past the corner", () => {
    // focus-ring: stroke 1.5 texels, radius 12.
    expect(alphaAt("focus-ring", 16, 16)).toBe(0);
    expect(alphaAt("focus-ring", 0, 16)).toBe(255);
    expect(alphaAt("focus-ring", 16, 0)).toBe(255);
    expect(alphaAt("focus-ring", 31, 16)).toBe(255);
    expect(Math.abs(alphaAt("focus-ring", 1, 16) - 128)).toBeLessThanOrEqual(1);
    expect(alphaAt("focus-ring", 2, 16)).toBe(0);
    expect(alphaAt("focus-ring", 0, 0)).toBe(0);
    // field-ring: stroke 2.25 texels, radius 10.
    expect(alphaAt("field-ring", 16, 16)).toBe(0);
    expect(alphaAt("field-ring", 0, 16)).toBe(255);
    expect(alphaAt("field-ring", 1, 16)).toBe(255);
    expect(Math.abs(alphaAt("field-ring", 2, 16) - 64)).toBeLessThanOrEqual(1);
    expect(alphaAt("field-ring", 3, 16)).toBe(0);
    expect(alphaAt("field-ring", 0, 0)).toBe(0);
    // The stroke follows the corner arc: along the diagonal it shows up, then clears inside.
    const diagMax = (name: string) =>
      Math.max(...Array.from({ length: 12 }, (_, i) => alphaAt(name, i, i)));
    expect(diagMax("focus-ring")).toBeGreaterThan(100);
    expect(diagMax("field-ring")).toBeGreaterThan(100);
    expect(alphaAt("field-ring", 10, 10)).toBe(0);
    expect(alphaAt("focus-ring", 12, 12)).toBe(0);
  });

  test("the new structural sprites have the shapes their effects need", () => {
    // Glows: bright centre, clear corners.
    for (const name of ["dot-glow", "glow-core", "twinkle"]) {
      const t = byName(name);
      expect(alphaAt(name, t.width / 2, t.height / 2)).toBeGreaterThan(150);
      expect(alphaAt(name, 0, 0)).toBe(0);
    }
    // ring-soft: hollow.
    expect(alphaAt("ring-soft", 16, 16)).toBeLessThan(20);
    expect(alphaAt("ring-soft", 16 + 10, 16)).toBeGreaterThan(150);
    // fade-h ramps left to right.
    expect(alphaAt("fade-h", 0, 4)).toBeLessThan(10);
    expect(alphaAt("fade-h", 63, 4)).toBeGreaterThan(245);
    expect(byName("fade-h").kind).toBe("mask");
    // sheen-band and edge-glow: a band across the middle.
    expect(alphaAt("sheen-band", 32, 4)).toBeGreaterThan(200);
    expect(alphaAt("sheen-band", 0, 4)).toBe(0);
    expect(alphaAt("edge-glow", 4, 32)).toBeGreaterThan(150);
    expect(alphaAt("edge-glow", 0, 32)).toBeLessThan(10);
    // dash: four on, four off.
    expect([0, 3, 4, 7].map((x) => alphaAt("dash", x, 0))).toEqual([255, 255, 0, 0]);
    // bracket-corner: the top-left strokes, nothing in the far corner.
    expect(alphaAt("bracket-corner", 8, 2)).toBeGreaterThan(200);
    expect(alphaAt("bracket-corner", 2, 8)).toBeGreaterThan(200);
    expect(alphaAt("bracket-corner", 12, 12)).toBe(0);
    // teardrop: round base below the middle, clear top corners.
    expect(alphaAt("teardrop", 8, 10)).toBeGreaterThan(200);
    expect(alphaAt("teardrop", 0, 0)).toBe(0);
  });

  test("masks are hard shapes: solid centre, clear corners; the ring is hollow", () => {
    for (const name of MEDIA_GROUPS.masks ?? []) {
      expect(byName(name).kind).toBe("mask");
      expect(alphaAt(name, 0, 0)).toBe(0);
      if (name !== "mask-ring") expect(alphaAt(name, 32, 32)).toBe(255);
    }
    expect(alphaAt("mask-ring", 32, 32)).toBe(0);
    expect(alphaAt("mask-ring", 32 + 25, 32)).toBe(255);
  });

  test("flipbook sheets use 32-texel cells and leave unused cells clear", () => {
    for (const [name, frames] of [
      ["fx-bloom-sheet", 24],
      ["fx-loop-sheet", 16],
      ["fx-candle-sheet", 16],
    ] as const) {
      const t = byName(name);
      expect(t.sheet).toEqual({ cell: 32, frames });
      expect((t.width / 32) * (t.height / 32)).toBeGreaterThanOrEqual(frames);
      expect(manifest("media")).toContain(
        `["${name}"] = { width = ${t.width}, height = ${t.height}, kind = "highlight", cell = 32, frames = ${frames}`,
      );
    }
    // The bloom sheet's last row (cells 24 to 31) is empty.
    const rgba = pixels("fx-bloom-sheet");
    for (let y = 96; y < 128; y++)
      for (let x = 0; x < 256; x++) expect(rgba[(y * 256 + x) * 4 + 3]).toBe(0);
    // Each cell's border texels are clear, so cells never bleed into each other.
    expect(alphaAt("fx-loop-sheet", 0, 16)).toBe(0);
    expect(alphaAt("fx-loop-sheet", 16, 16)).toBeGreaterThan(50);
  });

  test("erf is close to known values", () => {
    expect(erf(0)).toBeCloseTo(0, 6);
    expect(erf(1)).toBeCloseTo(0.8427007, 6);
    expect(erf(-1)).toBeCloseTo(-0.8427007, 6);
  });
});

describe("building blocks", () => {
  const near = (a: number, b: number) => expect(Math.abs(a - b)).toBeLessThan(1e-9);

  test("hash2 is deterministic and in 0..1", () => {
    expect(hash2(3, 4, 5)).toBe(hash2(3, 4, 5));
    expect(hash2(3, 4, 5)).not.toBe(hash2(4, 3, 5));
    for (let i = 0; i < 100; i++) {
      const h = hash2(i, i * 7, 9);
      expect(h).toBeGreaterThanOrEqual(0);
      expect(h).toBeLessThan(1);
    }
  });

  test("value noise, fbm and ridged wrap with period 1 in u and v", () => {
    for (const f of [valueNoise(4, 2, 1), fbm(4, 4, 2, 2), ridged(4, 2, 4, 3)]) {
      for (const [u, v] of [
        [0.13, 0.71],
        [0.5, 0.02],
        [0.99, 0.33],
      ] as const) {
        near(f(u, v), f(u + 1, v));
        near(f(u, v), f(u, v + 1));
        expect(f(u, v)).toBeGreaterThanOrEqual(0);
        expect(f(u, v)).toBeLessThanOrEqual(1);
      }
    }
  });

  test("periodic Voronoi wraps, and f1 <= f2", () => {
    const cells = voronoi(6, 3, 4);
    for (const [u, v] of [
      [0.01, 0.5],
      [0.99, 0.01],
      [0.4, 0.6],
    ] as const) {
      const a = cells(u, v);
      const b = cells(u + 1, v - 1);
      near(a.f1, b.f1);
      near(a.f2, b.f2);
      expect(a.f1).toBeLessThanOrEqual(a.f2);
    }
  });

  test("warp keeps a periodic field periodic; polar warp leaves the centre alone", () => {
    const n = fbm(3, 4, 4, 5);
    const w = warp(n, 0.3, fbm(2, 2, 2, 6), fbm(2, 2, 2, 7));
    near(w(0.2, 0.3), w(1.2, 1.3));
    const p = polarWarp(n, 8);
    near(p(0.5, 0.5), n(0.5, 0.5));
    expect(Math.abs(p(0.8, 0.5) - n(0.8, 0.5))).toBeGreaterThan(0);
  });

  test("SDF shapes are negative inside and positive outside", () => {
    expect(sdCircle(0, 0, 2)).toBe(-2);
    expect(sdCircle(3, 0, 2)).toBe(1);
    expect(sdRoundBox(0, 0, 4, 2, 1)).toBeLessThan(0);
    expect(sdRoundBox(5, 0, 4, 2, 1)).toBeCloseTo(1, 9);
    expect(sdHexagon(0, 0, 10)).toBeLessThan(0);
    expect(sdHexagon(10, 0, 10)).toBeCloseTo(0, 9);
    expect(sdHexagon(12, 0, 10)).toBeGreaterThan(0);
    expect(sdHexagon(0, 11, 10)).toBeLessThan(0); // a point, not a flat side, at the top
    expect(sdSegment(1, 1, 0, 0, 2, 0)).toBe(1);
    expect(sdSegment(3, 0, 0, 0, 2, 0)).toBe(1);
    expect(sdStar(0, 0, 10, 5, 0.4)).toBeLessThan(0);
    expect(sdStar(10, 0, 10, 5, 0.4)).toBeCloseTo(0, 9);
  });

  test("glyphs are seeded strokes on the 3 by 4 node grid", () => {
    expect(glyph(42)).toEqual(glyph(42));
    expect(glyph(42)).not.toEqual(glyph(43));
    for (let s = 0; s < 50; s++) {
      const g = glyph(s);
      expect(g.length).toBeGreaterThanOrEqual(3);
      expect(g.length).toBeLessThanOrEqual(6);
      for (const [ax, ay, bx, by] of g) {
        for (const x of [ax, bx]) expect(x >= 0 && x <= 2).toBe(true);
        for (const y of [ay, by]) expect(y >= 0 && y <= 3).toBe(true);
      }
    }
  });
});

describe("manifests and check", () => {
  test("each manifest lists its target's textures once, with size, kind and ext", () => {
    for (const target of ["core", "media"] as const) {
      const lua = manifest(target);
      // Entries are one line, or a block when one line would pass 120 columns (as StyLua does).
      const entries = new Map<string, string>();
      const lines = lua.split("\n");
      for (let i = 0; i < lines.length; i++) {
        const one = /^ {4}\["([^"]+)"\] = \{ (.*) \},$/.exec(lines[i] ?? "");
        const open = /^ {4}\["([^"]+)"\] = \{$/.exec(lines[i] ?? "");
        if (one) entries.set(one[1] ?? "", one[2] ?? "");
        else if (open) {
          const fields: string[] = [];
          while (lines[++i] !== "    },") fields.push((lines[i] ?? "").trim().replace(/,$/, ""));
          entries.set(open[1] ?? "", fields.join(", "));
        }
      }
      expect(entries.size).toBe(texturesFor(target).length);
      for (const t of texturesFor(target)) {
        const fields = entries.get(t.name) ?? "";
        expect(
          fields.startsWith(`width = ${t.width}, height = ${t.height}, kind = "${t.kind}"`),
        ).toBe(true);
        expect(fields).toContain('ext = "tga"');
        if (t.stroke === undefined) expect(fields).not.toContain("stroke");
        else expect(fields).toContain(`stroke = ${t.stroke}`);
      }
      expect(lua).toContain("ns.TextureManifest = {");
      for (const line of lua.split("\n")) expect(line.length).toBeLessThanOrEqual(120);
    }
    // The core manifest keeps VCL's guard; the media one runs in its own AddOn's namespace.
    expect(manifest("core")).toContain("local VCL = ns.VCL");
    // The optional stroke field (since contract 0.8) is explained in the header and set on rings.
    expect(manifest("core")).toContain("-- stroke = ");
    expect(manifest("core")).toContain(
      '["focus-ring"] = { width = 32, height = 32, kind = "fill", slice = 12, stroke = 1.5, ext = "tga" },',
    );
    expect(manifest("core")).toContain("stroke = 2.25");
    expect(manifest("media")).not.toContain("ns.VCL");
    expect(manifest("core")).not.toContain("bar-flat");
    expect(manifest("media")).not.toContain('["gloss"]');
  });

  test(
    "the checked-in files of both targets are current",
    () => {
      expect(check("core")).toEqual([]);
      expect(check("media")).toEqual([]);
    },
    DRAWS_EVERY_TEXTURE,
  );

  test("check reports a texture file the list no longer has, and build removes it", () => {
    const dir = mkdtempSync(join(tmpdir(), "vcl-textures-old-"));
    dirs.push(dir);
    build("core", dir);
    // A texture dropped from the list (the old dome thumb, say) and an unrelated file.
    writeFileSync(join(dir, "thumb-dome.tga"), new Uint8Array(18));
    writeFileSync(join(dir, "NOTES.txt"), "kept\n");
    expect(check("core", dir)).toEqual([
      `textures: ${join(dir, "thumb-dome.tga")} is no longer generated; run bun run textures:build`,
    ]);
    const { removed } = build("core", dir);
    expect(removed).toEqual([join(dir, "thumb-dome.tga")]);
    expect(existsSync(join(dir, "thumb-dome.tga"))).toBe(false);
    expect(existsSync(join(dir, "NOTES.txt"))).toBe(true);
    expect(check("core", dir)).toEqual([]);
  });

  test(
    "check reports missing and stale files, and compares the PNG by its pixels",
    () => {
      const dir = mkdtempSync(join(tmpdir(), "vcl-textures-"));
      dirs.push(dir);
      expect(check("core", dir).length).toBe(texturesFor("core").length + 1);
      build("core", dir);
      expect(check("core", dir)).toEqual([]);
      writeFileSync(join(dir, MANIFEST_FILE), "-- changed\n");
      expect(check("core", dir)).toEqual([
        `textures: ${join(dir, MANIFEST_FILE)} is stale; run bun run textures:build`,
      ]);

      const mdir = mkdtempSync(join(tmpdir(), "vcl-media-textures-"));
      dirs.push(mdir);
      build("media", mdir);
      expect(check("media", mdir)).toEqual([]);
      // The same pixels compressed differently still pass; different pixels do not.
      const decoded = decodePng(new Uint8Array(readFileSync(join(mdir, PROBE_PNG))));
      const repacked = encodePng(16, 16, decoded.rgba, 0);
      expect(repacked.length).not.toBe(readFileSync(join(mdir, PROBE_PNG)).length);
      writeFileSync(join(mdir, PROBE_PNG), repacked);
      expect(check("media", mdir)).toEqual([]);
      const changed = new Uint8Array(decoded.rgba);
      changed[3] = 200;
      writeFileSync(join(mdir, PROBE_PNG), encodePng(16, 16, changed));
      expect(check("media", mdir)).toEqual([
        `textures: ${join(mdir, PROBE_PNG)} is stale; run bun run textures:build`,
      ]);
    },
    DRAWS_EVERY_TEXTURE,
  );
});
