#!/usr/bin/env bun
/**
 * The textures VaultComponentsLib and VaultUI Media ship, drawn by code (our own work, ADR-0021,
 * ADR-0048, ADR-0051).
 *
 *   bun run textures:build    write every texture of each target into its folder, plus that
 *                             folder's Manifest.lua (the list Lua reads) and, for the media
 *                             AddOn, probe-png.png (probe T1)
 *   bun run check:textures    fail when a texture or a manifest is missing or stale, or a plan
 *                             exceeds its budget
 *
 * Targets (ADR-0048, ADR-0057): "core" goes to addons/VaultComponentsLib/Media/Textures/ (320 KiB budget),
 * "media" to addons/VaultUI_Media/Textures/ (2.5 MB while the files are TGA). The planning check
 * sums 18 + 4 x w x h over a target's list and stops before anything is drawn when the plan is
 * over budget.
 *
 * The idea: most textures are white (or neutral) shapes whose strength lives in the alpha channel.
 * The game tints them at run time with Texture:SetVertexColor, and stacks shading on top with a
 * blend mode, so one small set serves every color, theme and gradient (ADR-0029).
 *
 * WoW has no overlay blend: BLEND mixes by alpha, ADD can only lighten, MOD can only darken. So
 * lighting comes in pairs, a highlight texture (white, for ADD or BLEND) and a shade texture
 * (for BLEND tinted black, or MOD). Shade textures store RGB = 1 - SHADE_DEPTH * alpha, so:
 *   - BLEND with a black tint darkens by alpha (the layer's alpha scales it at run time);
 *   - MOD multiplies by the gray (MOD ignores alpha in practice, so its depth is baked here).
 *
 * The one exception is kind "bar" (ADR-0048): an opaque gray strip (RGB = gray, alpha 255) for
 * other AddOns that hand one LibSharedMedia statusbar texture to SetStatusBarTexture and tint it.
 *
 * Files are uncompressed 32-bit TGA (BGRA, 8 alpha bits, bottom-left origin), every side a power
 * of two. Output is deterministic: the same script writes the same bytes on every machine. Edges
 * are anti-aliased by supersampling each pixel on a 4 by 4 grid unless a texture says otherwise.
 *
 * Every catalogue texture is drawn from the descriptions in research 20 and spec section 7.2 with
 * the building blocks below; nothing is traced or sampled from another AddOn's art.
 */
import {
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import { join, resolve } from "node:path";
import { deflateSync, inflateSync } from "node:zlib";

const ROOT = resolve(import.meta.dir, "..");
export const MANIFEST_FILE = "Manifest.lua";
export const PROBE_PNG = "probe-png.png";

export type Target = "core" | "media";

/** Where each target's files go, and its budget in bytes (ADR-0048; core raised by ADR-0057). */
export const TARGETS: Record<Target, { dir: string; budget: number; title: string }> = {
  core: {
    dir: join(ROOT, "addons", "VaultComponentsLib", "Media", "Textures"),
    budget: 320 * 1024,
    title: "Vault Components Lib",
  },
  media: {
    dir: join(ROOT, "addons", "VaultUI_Media", "Textures"),
    budget: 2.5 * 1024 * 1024,
    title: "VaultUI Media",
  },
};
export const OUT_DIR = TARGETS.core.dir;

/** How dark the shade textures' gray gets at full strength, for the MOD blend mode (0..1). */
export const SHADE_DEPTH = 0.5;

/** The diameter, in texels, of the disc the pill caps are cut from (each cap is half of it). */
export const PILL_CAP = 64;

/** Corner radii, in texels, that get a rounded-rectangle texture ("round-<r>"), plus "round-full". */
export const ROUND_RADII = [2, 4, 6, 8, 10, 12, 16] as const;

/** The flipbook sheets' cell size in texels, until PNG lands (spec section 7.2). */
export const SHEET_CELL = 32;

/**
 * kind says how a texture is meant to be used, and so its default blend mode in the library:
 *   fill (BLEND, tinted), highlight (ADD, white), shade (BLEND tinted black, or MOD), mask (a mask
 *   or a rounded fill; never registered with LibSharedMedia), bar (an opaque gray strip, BLEND,
 *   registered as statusbar).
 * lsm lists the LibSharedMedia types it is registered under, as "Vault <Title>".
 */
export type Kind = "fill" | "highlight" | "shade" | "mask" | "bar";
export type LsmType = "background" | "statusbar";
/** A function of a point; x, y in texels from the top-left, at pixel centres. Returns 0..1. */
export type Shape = (x: number, y: number) => number;

type TextureBase = {
  name: string;
  width: number;
  height: number;
  /** Which AddOn ships it; default "core". */
  target?: Target;
  /** Nine-slice margin in texels, the same on every side, when the texture is meant to be sliced. */
  slice?: number;
  /**
   * An outline's stroke width in texels (since contract 0.8): the painter anchors a ring texture
   * this far plus its offset outside the part it rings (spec web-look section 4.5).
   */
  stroke?: number;
  /**
   * The texture repeats seamlessly: true along both axes, "x" or "y" along one. The manifest says
   * tile = true for all three; the seam test checks the axes named here.
   */
  tile?: boolean | "x" | "y";
  lsm: readonly LsmType[];
  /** When true, the shape is sampled once at the pixel centre instead of supersampled (noise). */
  point?: boolean;
  /** Supersampling grid per side (default 4); ignored when point is set. */
  samples?: number;
  /** A flipbook sheet: its cell size in texels and its frame count, written to the manifest. */
  sheet?: { cell: number; frames: number };
};
/** Every kind but bar: white (shade: gray) RGB, the shape in alpha. */
type AlphaTexture = TextureBase & { kind: Exclude<Kind, "bar">; alpha: Shape };
/** Kind bar: the shape is the gray level; alpha is always 255. */
type BarTexture = TextureBase & { kind: "bar"; gray: Shape };
export type Texture = AlphaTexture | BarTexture;

const clamp01 = (v: number): number => Math.max(0, Math.min(1, v));
const smoothstep = (e0: number, e1: number, x: number): number => {
  const t = clamp01((x - e0) / (e1 - e0));
  return t * t * (3 - 2 * t);
};
const mix = (a: number, b: number, t: number): number => a + (b - a) * t;
const fract = (v: number): number => v - Math.floor(v);
const mod = (a: number, n: number): number => ((a % n) + n) % n;
const TAU = Math.PI * 2;

/** Abramowitz and Stegun 7.1.26: erf to about 1.5e-7, plenty for 8-bit output. */
export function erf(x: number): number {
  const sign = x < 0 ? -1 : 1;
  const ax = Math.abs(x);
  const t = 1 / (1 + 0.3275911 * ax);
  const y =
    1 -
    ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) *
      t *
      Math.exp(-ax * ax);
  return sign * y;
}

/** mulberry32: a tiny seeded PRNG, so the noise is the same every run. */
export function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/**
 * Bevel bands: each pixel belongs to its nearest edge (mitred corners). `sides` picks which edges
 * light up; the band is `band` texels deep and fades with (1 - d / band)^2.
 */
function bevel(size: number, band: number, sides: readonly ("t" | "l" | "b" | "r")[]) {
  return (x: number, y: number): number => {
    const d = { t: y, l: x, b: size - y, r: size - x };
    let side: keyof typeof d = "t";
    for (const s of ["l", "b", "r"] as const) if (d[s] < d[side]) side = s;
    if (!sides.includes(side)) return 0;
    const t = 1 - d[side] / band;
    return t > 0 ? t * t : 0;
  };
}

/** A rounded rectangle filling a `size` square, corner radius `r` texels: 1 inside, 0 outside. */
function roundedRect(size: number, r: number) {
  return (x: number, y: number): number => {
    const cx = Math.max(r, Math.min(x, size - r));
    const cy = Math.max(r, Math.min(y, size - r));
    const dx = x - cx;
    const dy = y - cy;
    return dx * dx + dy * dy <= r * r ? 1 : 0;
  };
}

/**
 * One end of a pill: half a disc of diameter `d` texels, flat side on the edge that faces the
 * pill's middle, which is fully opaque so a CLAMP wrap carries it on across the middle. `side` is
 * the end it rounds: a "left" cap is d / 2 wide and d tall, its disc centred on its right edge.
 */
function pillCap(d: number, side: "left" | "right" | "top" | "bottom") {
  const r = d / 2;
  return (x: number, y: number): number => {
    const across = side === "left" || side === "right" ? y : x;
    const along = side === "left" || side === "right" ? x : y;
    // Distance along the long axis from the flat edge (where the disc's centre is).
    const fromFlat = side === "left" || side === "top" ? r - along : along;
    const dy = across - r;
    return fromFlat * fromFlat + dy * dy <= r * r ? 1 : 0;
  };
}

/** The smallest power of two that is at least n. */
export function pow2(n: number): number {
  let p = 1;
  while (p < n) p *= 2;
  return p;
}

const noise = (() => {
  const size = 64;
  const random = mulberry32(0x5eed1e55);
  const values = new Float64Array(size * size);
  for (let i = 0; i < values.length; i++) values[i] = random();
  return (x: number, y: number): number => values[Math.floor(y) * size + Math.floor(x)] ?? 0;
})();

// =================================================================================================
// Building blocks (ADR-0048), all our own and deterministic. A Field takes u, v in texture space
// (0..1 across the texture) and returns 0..1. The noise fields are periodic in u and v with period
// 1, because their lattices wrap, so anything built only from them tiles.
// =================================================================================================

export type Field = (u: number, v: number) => number;

/** An integer hash of a lattice point and a seed, as 0..1. */
export function hash2(x: number, y: number, seed: number): number {
  let h =
    Math.imul(x | 0, 0x27d4eb2d) ^ Math.imul(y | 0, 0x165667b1) ^ Math.imul(seed | 0, 0x9e3779b1);
  h = Math.imul(h ^ (h >>> 15), 0x85ebca6b);
  h = Math.imul(h ^ (h >>> 13), 0xc2b2ae35);
  h ^= h >>> 16;
  return (h >>> 0) / 4294967296;
}

const quintic = (t: number): number => t * t * t * (t * (t * 6 - 15) + 10);

/**
 * Value noise on a lattice of px by py cells that wraps, so it tiles: smooth (quintic)
 * interpolation of one hashed value per lattice point.
 */
export function valueNoise(px: number, py: number, seed: number): Field {
  return (u, v) => {
    const x = u * px;
    const y = v * py;
    const x0 = Math.floor(x);
    const y0 = Math.floor(y);
    const fx = quintic(x - x0);
    const fy = quintic(y - y0);
    const ix0 = mod(x0, px);
    const ix1 = mod(x0 + 1, px);
    const iy0 = mod(y0, py);
    const iy1 = mod(y0 + 1, py);
    const a = hash2(ix0, iy0, seed);
    const b = hash2(ix1, iy0, seed);
    const c = hash2(ix0, iy1, seed);
    const d = hash2(ix1, iy1, seed);
    return a + (b - a) * fx + (c - a) * fy + (a - b - c + d) * fx * fy;
  };
}

/** Fractal noise: `octaves` value-noise layers, each with twice the cells and `gain` the weight. */
export function fbm(octaves: number, px: number, py: number, seed: number, gain = 0.5): Field {
  const layers: Field[] = [];
  let norm = 0;
  let amp = 1;
  for (let i = 0; i < octaves; i++) {
    layers.push(valueNoise(px * 2 ** i, py * 2 ** i, seed + i * 101));
    norm += amp;
    amp *= gain;
  }
  return (u, v) => {
    let sum = 0;
    let a = 1;
    for (const layer of layers) {
      sum += a * layer(u, v);
      a *= gain;
    }
    return sum / norm;
  };
}

/** Ridged fractal noise: each octave folded to 1 - |2n - 1| and squared, so ridges are sharp. */
export function ridged(octaves: number, px: number, py: number, seed: number, gain = 0.5): Field {
  const layers: Field[] = [];
  let norm = 0;
  let amp = 1;
  for (let i = 0; i < octaves; i++) {
    layers.push(valueNoise(px * 2 ** i, py * 2 ** i, seed + i * 131));
    norm += amp;
    amp *= gain;
  }
  return (u, v) => {
    let sum = 0;
    let a = 1;
    for (const layer of layers) {
      const r = 1 - Math.abs(2 * layer(u, v) - 1);
      sum += a * r * r;
      a *= gain;
    }
    return sum / norm;
  };
}

/**
 * Periodic Voronoi on cx by cy cells: one jittered point per cell, the neighbouring cells' points
 * copied across the edges, so the pattern tiles. Returns the distances to the nearest point (f1)
 * and the second nearest (f2), in cell units; f2 - f1 is near 0 on cell edges.
 */
export function voronoi(
  cx: number,
  cy: number,
  seed: number,
  jitter = 0.85,
): (u: number, v: number) => { f1: number; f2: number } {
  return (u, v) => {
    const x = u * cx;
    const y = v * cy;
    const ix = Math.floor(x);
    const iy = Math.floor(y);
    let f1 = 9;
    let f2 = 9;
    for (let dy = -1; dy <= 1; dy++) {
      for (let dx = -1; dx <= 1; dx++) {
        const nx = ix + dx;
        const ny = iy + dy;
        const wx = mod(nx, cx);
        const wy = mod(ny, cy);
        const px = nx + 0.5 + jitter * (hash2(wx, wy, seed) - 0.5);
        const py = ny + 0.5 + jitter * (hash2(wx, wy, seed + 7) - 0.5);
        const d = Math.hypot(px - x, py - y);
        if (d < f1) {
          f2 = f1;
          f1 = d;
        } else if (d < f2) f2 = d;
      }
    }
    return { f1, f2 };
  };
}

/** Domain warp: samples `fn` at a point moved by the fields wx and wy (each 0..1, centred). */
export function warp(fn: Field, amount: number, wx: Field, wy: Field): Field {
  return (u, v) => fn(u + amount * (wx(u, v) - 0.5), v + amount * (wy(u, v) - 0.5));
}

/** Polar warp about the centre: the angle turns by k times the radius, so the field swirls. */
export function polarWarp(fn: Field, k: number, cx = 0.5, cy = 0.5): Field {
  return (u, v) => {
    const dx = u - cx;
    const dy = v - cy;
    const r = Math.hypot(dx, dy);
    const a = Math.atan2(dy, dx) + k * r;
    return fn(cx + r * Math.cos(a), cy + r * Math.sin(a));
  };
}

// Signed distance functions (negative inside), in whatever units the caller measures in.
export const sdCircle = (x: number, y: number, r: number): number => Math.hypot(x, y) - r;
export const sdRing = (x: number, y: number, r: number, halfWidth: number): number =>
  Math.abs(Math.hypot(x, y) - r) - halfWidth;
export function sdRoundBox(x: number, y: number, bx: number, by: number, r: number): number {
  const qx = Math.abs(x) - bx + r;
  const qy = Math.abs(y) - by + r;
  return Math.hypot(Math.max(qx, 0), Math.max(qy, 0)) + Math.min(Math.max(qx, qy), 0) - r;
}
/** A regular hexagon with flat left and right sides and points at the top and bottom; r is the
 * distance from the centre to a flat side. */
export function sdHexagon(x: number, y: number, r: number): number {
  const kx = -0.866025404;
  const ky = 0.5;
  const kz = 0.577350269;
  let px = Math.abs(y);
  let py = Math.abs(x);
  const d = 2 * Math.min(kx * px + ky * py, 0);
  px -= d * kx;
  py -= d * ky;
  px -= Math.max(-kz * r, Math.min(kz * r, px));
  py -= r;
  return Math.hypot(px, py) * Math.sign(py);
}
/** The distance from a point to the segment a-b (unsigned). */
export function sdSegment(x: number, y: number, ax: number, ay: number, bx: number, by: number) {
  const pax = x - ax;
  const pay = y - ay;
  const bax = bx - ax;
  const bay = by - ay;
  const len = bax * bax + bay * bay;
  const h = len === 0 ? 0 : clamp01((pax * bax + pay * bay) / len);
  return Math.hypot(pax - bax * h, pay - bay * h);
}
/** An n-pointed star: outer radius r, inner radius r * inner. Approximate but smooth enough. */
export function sdStar(x: number, y: number, r: number, n: number, inner: number): number {
  const a = Math.atan2(y, x);
  const sector = TAU / n;
  const t = Math.abs(mod(a + sector / 2, sector) - sector / 2) / (sector / 2);
  const edge = mix(r, r * inner, t);
  return Math.hypot(x, y) - edge;
}

/** Coverage of a shape from its distance: 1 inside, 0 outside, a 1-texel soft edge. */
const cover = (d: number, soft = 1): number => clamp01(0.5 - d / soft);
const gauss = (d: number, sigma: number): number => Math.exp(-(d * d) / (2 * sigma * sigma));

/** A Shape on a w by h texture from a Field: x, y in texels become u, v. */
function uv(w: number, h: number, f: Field): Shape {
  return (x, y) => f(x / w, y / h);
}

/** Calls fn with the point and its copies one period over, so shapes wrap; returns the maximum. */
function wrapMax(w: number, h: number, axes: "x" | "xy", fn: (x: number, y: number) => number) {
  return (x: number, y: number): number => {
    let best = 0;
    const ys = axes === "xy" ? [0, -h, h] : [0];
    for (const oy of ys) {
      for (const ox of [0, -w, w]) {
        const v = fn(x + ox, y + oy);
        if (v > best) best = v;
      }
    }
    return best;
  };
}

type Segment = readonly [number, number, number, number];

/** The distance from a point to the nearest of a list of segments. */
function nearest(segments: readonly Segment[], x: number, y: number): number {
  let best = Number.POSITIVE_INFINITY;
  for (const [ax, ay, bx, by] of segments) {
    const d = sdSegment(x, y, ax, ay, bx, by);
    if (d < best) best = d;
  }
  return best;
}

/**
 * A glyph of 3 to 5 strokes between neighbouring nodes of a 3 by 4 grid (diagonals allowed), a
 * random walk with one optional extra stroke. Seeded, so the glyphs are original by construction.
 * Returns segments in node units: x 0..2, y 0..3.
 */
export function glyph(seed: number): Segment[] {
  const random = mulberry32(seed);
  const pick = (n: number) => Math.floor(random() * n);
  const segments: Segment[] = [];
  let x = pick(3);
  let y = pick(4);
  const steps = 3 + pick(3);
  for (let i = 0; i < steps; i++) {
    const moves: [number, number][] = [];
    for (const [dx, dy] of [
      [1, 0],
      [-1, 0],
      [0, 1],
      [0, -1],
      [1, 1],
      [-1, -1],
      [1, -1],
      [-1, 1],
    ] as const) {
      if (x + dx >= 0 && x + dx <= 2 && y + dy >= 0 && y + dy <= 3) moves.push([dx, dy]);
    }
    const [dx, dy] = moves[pick(moves.length)] ?? [0, 1];
    segments.push([x, y, x + dx, y + dy]);
    x += dx;
    y += dy;
  }
  if (random() < 0.5) {
    const sx = pick(3);
    const sy = pick(3);
    segments.push([sx, sy, sx, sy + 1]);
  }
  return segments;
}

/** Midpoint displacement from a to b: `levels` halvings, each moving the midpoints sideways. */
function lightning(
  random: () => number,
  ax: number,
  ay: number,
  bx: number,
  by: number,
  amplitude: number,
  levels: number,
): Segment[] {
  let points: [number, number][] = [
    [ax, ay],
    [bx, by],
  ];
  let amp = amplitude;
  for (let l = 0; l < levels; l++) {
    const next: [number, number][] = [];
    for (let i = 0; i < points.length - 1; i++) {
      const [px, py] = points[i] as [number, number];
      const [qx, qy] = points[i + 1] as [number, number];
      const len = Math.hypot(qx - px, qy - py) || 1;
      const off = (random() - 0.5) * 2 * amp;
      next.push(
        [px, py],
        [(px + qx) / 2 + (-(qy - py) / len) * off, (py + qy) / 2 + ((qx - px) / len) * off],
      );
    }
    next.push(points[points.length - 1] as [number, number]);
    points = next;
    amp *= 0.55;
  }
  const segments: Segment[] = [];
  for (let i = 0; i < points.length - 1; i++) {
    const [px, py] = points[i] as [number, number];
    const [qx, qy] = points[i + 1] as [number, number];
    segments.push([px, py, qx, qy]);
  }
  return segments;
}

/** A hexagonal lattice as Voronoi: nx by ny tiling rectangles (3 by sqrt 3 hex units each). */
function hexEdges(nx: number, ny: number): Field {
  const W = 3 * nx;
  const H = Math.sqrt(3) * ny;
  const centres: [number, number][] = [];
  for (let j = 0; j < ny; j++) {
    for (let i = 0; i < nx; i++) {
      centres.push([3 * i, Math.sqrt(3) * j], [3 * i + 1.5, Math.sqrt(3) * (j + 0.5)]);
    }
  }
  // Returns the distance to the nearest cell edge, in hex units (an edge is at 0).
  return (u, v) => {
    const x = u * W;
    const y = v * H;
    let f1 = 99;
    let f2 = 99;
    for (const [cx, cy] of centres) {
      for (const oy of [-H, 0, H]) {
        for (const ox of [-W, 0, W]) {
          const d = Math.hypot(cx + ox - x, cy + oy - y);
          if (d < f1) {
            f2 = f1;
            f1 = d;
          } else if (d < f2) f2 = d;
        }
      }
    }
    return (f2 - f1) / 2;
  };
}

/** A flipbook: frame i is drawn by fn(local x, local y, t = i / frames) in its cell, row by row. */
function flipbook(
  width: number,
  cell: number,
  frames: number,
  fn: (x: number, y: number, t: number) => number,
): Shape {
  const cols = width / cell;
  return (x, y) => {
    const i = Math.floor(y / cell) * cols + Math.floor(x / cell);
    if (i >= frames) return 0;
    return fn(x - Math.floor(x / cell) * cell, y - Math.floor(y / cell) * cell, i / frames);
  };
}

// =================================================================================================
// The textures
// =================================================================================================

/** The library's structural set from before contract 0.8 (unchanged). */
const CORE_BASE: readonly Texture[] = [
  // Solid white: the base of every tinted fill and gradient (SetGradient needs a texture).
  {
    name: "white",
    width: 8,
    height: 8,
    kind: "fill",
    lsm: ["background", "statusbar"],
    alpha: () => 1,
  },
  // A gloss sheen: strong at the top, gone by just past the middle. ADD or BLEND, white.
  {
    name: "gloss",
    width: 8,
    height: 128,
    kind: "highlight",
    lsm: ["background", "statusbar"],
    alpha: (_x, y) => 0.9 * (1 - smoothstep(0, 70, y)),
  },
  // Light on the top and left edges, for ADD. Pair with bevel-shade.
  {
    name: "bevel-highlight",
    width: 32,
    height: 32,
    kind: "highlight",
    slice: 8,
    lsm: ["background"],
    alpha: bevel(32, 8, ["t", "l"]),
  },
  // Shadow on the bottom and right edges, for BLEND tinted black, or MOD.
  {
    name: "bevel-shade",
    width: 32,
    height: 32,
    kind: "shade",
    slice: 8,
    lsm: ["background"],
    alpha: bevel(32, 8, ["b", "r"]),
  },
  // Darkening on every edge (an inset shadow).
  {
    name: "inner-shadow",
    width: 64,
    height: 64,
    kind: "shade",
    slice: 16,
    lsm: ["background"],
    alpha: bevel(64, 16, ["t", "l", "b", "r"]),
  },
  // White centre to clear edge, smooth: radial gradients, glows, the blobs of a mesh gradient.
  {
    name: "soft-radial",
    width: 128,
    height: 128,
    kind: "fill",
    lsm: ["background"],
    alpha: (x, y) => {
      const dx = (x - 64) / 64;
      const dy = (y - 64) / 64;
      const d2 = dx * dx + dy * dy;
      return d2 >= 1 ? 0 : (1 - d2) * (1 - d2);
    },
  },
  // White centre to clear edge, falling in a straight line with distance (alpha = 1 - d). A CSS
  // radial fade from a color to transparent is exactly this, tinted: the blobs of a mesh gradient.
  {
    name: "radial-cone",
    width: 64,
    height: 64,
    kind: "fill",
    lsm: ["background"],
    alpha: (x, y) => {
      const dx = (x - 32) / 32;
      const dy = (y - 32) / 32;
      return Math.max(0, 1 - Math.sqrt(dx * dx + dy * dy));
    },
  },
  // A blurred rectangle for drop shadows: the box edge sits 16 texels in from each side, with a
  // Gaussian falloff (sigma 16/3) that spans 0..32 texels. The library cuts it into corners and
  // edges with SetTexCoord; it also works as a nine-slice with 32-texel margins.
  {
    name: "soft-shadow",
    width: 64,
    height: 64,
    kind: "fill",
    slice: 32,
    lsm: ["background"],
    alpha: (x, y) => {
      const sigma = 16 / 3;
      const f = (t: number) => {
        const d = Math.min(t, 64 - t) - 16;
        return 0.5 * (1 + erf(d / (sigma * Math.SQRT2)));
      };
      return f(x) * f(y);
    },
  },
  // Film grain: one random alpha per texel; tiles seamlessly. Use at a low alpha (0.03 to 0.08).
  {
    name: "noise",
    width: 64,
    height: 64,
    kind: "fill",
    tile: true,
    point: true,
    lsm: ["background", "statusbar"],
    alpha: noise,
  },
  // 45-degree stripes, 8 texels on and 8 off; tiles seamlessly.
  {
    name: "stripes",
    width: 32,
    height: 32,
    kind: "fill",
    tile: true,
    lsm: ["background", "statusbar"],
    alpha: (x, y) => ((x + y) % 16 < 8 ? 1 : 0),
  },
  // Rounded rectangles: masks for rounded corners, or a rounded fill with nine-slice margins r.
  ...ROUND_RADII.map(
    (r): Texture => ({
      name: `round-${r}`,
      width: pow2(2 * r + 2),
      height: pow2(2 * r + 2),
      kind: "mask",
      slice: r,
      lsm: [],
      alpha: roundedRect(pow2(2 * r + 2), r),
    }),
  ),
  // A circle: a disc mask for a square. Radius "full" no longer slices it (ADR-0041): a pill is
  // the overlap of two pill caps.
  {
    name: "round-full",
    width: 64,
    height: 64,
    kind: "mask",
    lsm: [],
    alpha: roundedRect(64, 32),
  },
  // Pill caps (ADR-0041): the painter puts one on each end of a "full" radius part, sized to half
  // its shorter side and clamped across the rest, so their overlap is an exact pill at any size.
  ...(["left", "right"] as const).map(
    (side): Texture => ({
      name: `pill-${side}`,
      width: PILL_CAP / 2,
      height: PILL_CAP,
      kind: "mask",
      lsm: [],
      alpha: pillCap(PILL_CAP, side),
    }),
  ),
  ...(["top", "bottom"] as const).map(
    (side): Texture => ({
      name: `pill-${side}`,
      width: PILL_CAP,
      height: PILL_CAP / 2,
      kind: "mask",
      lsm: [],
      alpha: pillCap(PILL_CAP, side),
    }),
  ),
];

// -------------------------------------------------------------------------------------------------
// Core: the structural sprites bar effects and glows need (spec section 7.2), 28,952 bytes.
// -------------------------------------------------------------------------------------------------
const CORE_SPRITES: readonly Texture[] = [
  // A tiny soft dot for particles.
  {
    name: "dot-glow",
    width: 16,
    height: 16,
    kind: "highlight",
    lsm: [],
    alpha: (x, y) =>
      gauss(Math.hypot(x - 8, y - 8), 2.6) * smoothstep(8, 6.5, Math.hypot(x - 8, y - 8)),
  },
  // A hot core over a wide skirt: soft-radial has no hot centre.
  {
    name: "glow-core",
    width: 32,
    height: 32,
    kind: "highlight",
    lsm: [],
    alpha: (x, y) => {
      const r = Math.hypot(x - 16, y - 16);
      return clamp01(0.75 * Math.exp(-r / 1.6) + 0.45 * gauss(r, 6)) * smoothstep(16, 13, r);
    },
  },
  // A soft vertical band, bright in the middle, for sweeps moved by a Translation animation.
  {
    name: "sheen-band",
    width: 64,
    height: 8,
    kind: "highlight",
    lsm: [],
    alpha: (x) => gauss(x - 32, 9) * smoothstep(32, 26, Math.abs(x - 32)),
  },
  // A thin vertical glowing line that fades at both ends: the spark at the front of a bar.
  {
    name: "edge-glow",
    width: 8,
    height: 64,
    kind: "highlight",
    lsm: [],
    alpha: (x, y) => gauss(x - 4, 1.2) * smoothstep(0, 10, y) * smoothstep(64, 54, y),
  },
  // A linear ramp from clear on the left to solid on the right.
  {
    name: "fade-h",
    width: 64,
    height: 8,
    kind: "mask",
    lsm: [],
    alpha: (x) => x / 64,
  },
  // A soft wavy front line (two sine periods tall) that tiles vertically, for a moving edge.
  {
    name: "wave-edge",
    width: 8,
    height: 64,
    kind: "highlight",
    tile: "y",
    lsm: [],
    alpha: (x, y) => {
      const front = 4 + 1.6 * Math.sin((TAU * 2 * y) / 64) + 0.6 * Math.sin((TAU * 4 * y) / 64 + 1);
      return gauss(x - front, 1.1);
    },
  },
  // Streaky noise, long along x, for scrolling flows; tiles both ways.
  {
    name: "flow-noise",
    width: 128,
    height: 16,
    kind: "fill",
    tile: true,
    point: true,
    lsm: [],
    alpha: uv(
      128,
      16,
      (() => {
        const n = fbm(4, 4, 2, 0xf10e);
        return (u, v) => smoothstep(0.25, 0.8, n(u, v));
      })(),
    ),
  },
  // A dash: 4 texels on, 4 off; tiles both ways (marching ants).
  {
    name: "dash",
    width: 8,
    height: 2,
    kind: "fill",
    tile: true,
    lsm: [],
    alpha: (x) => (x < 4 ? 1 : 0),
  },
  // A soft ring at about two thirds of the radius.
  {
    name: "ring-soft",
    width: 32,
    height: 32,
    kind: "highlight",
    lsm: [],
    alpha: (x, y) =>
      gauss(Math.hypot(x - 16, y - 16) - 10.5, 1.8) *
      smoothstep(16, 14, Math.hypot(x - 16, y - 16)),
  },
  // A four-point sparkle: a small core and two thin rays.
  {
    name: "twinkle",
    width: 16,
    height: 16,
    kind: "highlight",
    lsm: [],
    alpha: (x, y) => {
      const dx = Math.abs(x - 8);
      const dy = Math.abs(y - 8);
      const ray = (along: number, across: number) =>
        gauss(across, 0.55) * clamp01(1 - along / 7.5) ** 1.5;
      return clamp01(gauss(Math.hypot(dx, dy), 1.3) + ray(dx, dy) + ray(dy, dx));
    },
  },
  // The top-left corner of a bracket: two strokes along the top and left edges, rounded ends.
  {
    name: "bracket-corner",
    width: 16,
    height: 16,
    kind: "highlight",
    lsm: [],
    alpha: (x, y) =>
      cover(Math.min(sdSegment(x, y, 2, 2, 13, 2), sdSegment(x, y, 2, 2, 2, 13)) - 1.2, 0.5),
  },
  // A rising mote: round at the bottom, drawn out to a point at the top.
  {
    name: "teardrop",
    width: 16,
    height: 16,
    kind: "highlight",
    lsm: [],
    alpha: (x, y) => {
      const dx = x - 8;
      const dy = y - 10;
      // Width shrinks above the round base, towards a tip near the top.
      const r = dy >= 0 ? 3.6 : 3.6 * clamp01(1 + dy / 8) ** 1.3;
      const d = dy >= 0 ? Math.hypot(dx, dy) - 3.6 : Math.abs(dx) - r;
      return clamp01(
        cover(d, 1.2) * (dy < -8 ? 0 : 1) +
          0.35 * gauss(Math.hypot(dx, dy), 3) * smoothstep(8, 6, Math.hypot(dx, dy)),
      );
    },
  },
];

// -------------------------------------------------------------------------------------------------
// Core: the web look (ADR-0057, spec docs/plan/web-look.md section 7), 67,836 bytes. Our own
// drawings of the shapes the vanishs-vault web components describe in CSS; no web code is used.
// u, v run 0..1 across the texture, v down.
// -------------------------------------------------------------------------------------------------

/**
 * The normalised distance of an ellipse centred at (cu, cv) with radii ru, rv (in texture
 * fractions): 1 on the ellipse. A CSS radial gradient's stops sit at fractions of this distance,
 * and its size is given in percent of the box, so a texture stretched over the box is exact.
 */
export function ellipseDistance(cu: number, cv: number, ru: number, rv: number) {
  return (u: number, v: number): number => Math.hypot((u - cu) / ru, (v - cv) / rv);
}

/** The button's resting face: an ellipse 90% by 72% centred at 50% 108%. */
export const faceR = ellipseDistance(0.5, 1.08, 0.9, 0.72);
/** The button's hover face: an ellipse 94% by 78% centred at 50% 108%. */
export const faceHoverR = ellipseDistance(0.5, 1.08, 0.94, 0.78);
/**
 * The switch thumb's spun-aluminium face (since contract 0.8): (u, v) as a radius, 1 on the circle
 * inscribed in the texture, and an angle off the top-left to bottom-right diagonal (the light comes
 * from the top left).
 */
export function thumbPolar(u: number, v: number): { r: number; off: number } {
  const dx = u - 0.5;
  const dy = v - 0.5;
  return { r: Math.hypot(dx, dy) / 0.5, off: Math.atan2(dy, dx) + (3 * Math.PI) / 4 };
}

/**
 * The machined rings: two layers of 1D value noise along the radius, 0..1, the same at every
 * angle. The face is 11 to 14 px across in game (64 texels, so 4.5 to 6 texels a pixel), so the
 * rings are coarse: about 2.9 texels a cell for the grooves and 8 for the bands under them, which
 * still read as two or three bands at 14 px and blur evenly, without shimmer, below that.
 */
const fineRings = valueNoise(11, 1, 0x7a11);
const broadRings = valueNoise(4, 1, 0x51ab);
export function thumbRings(r: number): number {
  return clamp01(0.5 * fineRings(r, 0) + 0.5 * broadRings(r, 0));
}

/**
 * The bevel's rim on a `size` texture: `band` texels deep inside the edge of the inscribed circle
 * (and solid past it, where the thumb's mask clips), facing the light or away from it, at most
 * `peak`.
 */
function thumbRim(size: number, band: number, lit: boolean, peak: number): Shape {
  const c = size / 2;
  return (x, y) => {
    const dx = x - c;
    const dy = y - c;
    const r = Math.hypot(dx, dy);
    if (r === 0) return 0;
    const t = clamp01((r - (c - band)) / band);
    if (t <= 0) return 0;
    // Facing the light (top left: -x, -y) or away from it (bottom right).
    const facing = ((lit ? -1 : 1) * (dx + dy)) / (r * Math.SQRT2);
    return peak * t ** 1.3 * smoothstep(0, 0.85, facing);
  };
}

/**
 * An outline: coverage of a rounded rectangle filling a `size` square with radius `r`, minus the
 * one inset by `stroke` with radius `r - stroke` (so both edges stay parallel). Point-in tests;
 * the renderer's supersampling anti-aliases them.
 */
export function outline(size: number, r: number, stroke: number): Shape {
  const h = size / 2;
  return (x, y) => {
    const outer = sdRoundBox(x - h, y - h, h, h, r) <= 0 ? 1 : 0;
    const inner = sdRoundBox(x - h, y - h, h - stroke, h - stroke, r - stroke) <= 0 ? 1 : 0;
    return outer - inner;
  };
}

/**
 * The switch well's padding box in CSS pixels (the web track is 32 x 18.4 px with a 2 px border),
 * and a sampler of that pill's coverage after a Gaussian blur, for CSS `box-shadow: inset`. An
 * inset shadow is the area outside the box, moved by the offset and blurred by sigma = blur / 2;
 * so its strength at a point is 1 minus the blurred pill moved by the offset.
 */
export const WELL_BOX = { width: 28, height: 14.4 } as const;

/** The blurred coverage of the well's pill, sampled at a point in CSS pixels. */
export function blurredPill(sigma: number): (x: number, y: number) => number {
  const step = 0.125;
  const pad = Math.ceil((4 * sigma) / step) * step;
  const x0 = -pad;
  const y0 = -pad;
  const nx = Math.ceil((WELL_BOX.width + 2 * pad) / step) + 1;
  const ny = Math.ceil((WELL_BOX.height + 2 * pad) / step) + 1;
  const hw = WELL_BOX.width / 2;
  const hh = WELL_BOX.height / 2;
  // Coverage on a fine grid (cell-centred, 2 x 2 samples per cell).
  let grid = new Float64Array(nx * ny);
  for (let j = 0; j < ny; j++) {
    for (let i = 0; i < nx; i++) {
      let c = 0;
      for (const sy of [0.25, 0.75])
        for (const sx of [0.25, 0.75]) {
          const x = x0 + (i - 0.5 + sx) * step;
          const y = y0 + (j - 0.5 + sy) * step;
          if (sdRoundBox(x - hw, y - hh, hw, hh, hh) <= 0) c += 0.25;
        }
      grid[j * nx + i] = c;
    }
  }
  // A 2D Gaussian is separable whatever the shape: blur the rows, then the columns.
  const radius = Math.ceil((4 * sigma) / step);
  const kernel: number[] = [];
  let sum = 0;
  for (let k = -radius; k <= radius; k++) {
    const w = gauss(k * step, sigma);
    kernel.push(w);
    sum += w;
  }
  for (let k = 0; k < kernel.length; k++) kernel[k] = (kernel[k] ?? 0) / sum;
  const pass = (src: Float64Array, horizontal: boolean): Float64Array => {
    const out = new Float64Array(nx * ny);
    for (let j = 0; j < ny; j++) {
      for (let i = 0; i < nx; i++) {
        let acc = 0;
        for (let k = -radius; k <= radius; k++) {
          const ii = horizontal ? i + k : i;
          const jj = horizontal ? j : j + k;
          if (ii < 0 || jj < 0 || ii >= nx || jj >= ny) continue;
          acc += (kernel[k + radius] ?? 0) * (src[jj * nx + ii] ?? 0);
        }
        out[j * nx + i] = acc;
      }
    }
    return out;
  };
  grid = pass(pass(grid, true), false);
  // Bilinear lookup.
  return (x, y) => {
    const fx = (x - x0) / step;
    const fy = (y - y0) / step;
    const i = Math.floor(fx);
    const j = Math.floor(fy);
    if (i < 0 || j < 0 || i + 1 >= nx || j + 1 >= ny) return 0;
    const tx = fx - i;
    const ty = fy - j;
    const at = (a: number, b: number) => grid[b * nx + a] ?? 0;
    return mix(mix(at(i, j), at(i + 1, j), tx), mix(at(i, j + 1), at(i + 1, j + 1), tx), ty);
  };
}

/** The well's inset shading over its padding box: two dark inset shadows, 0 outside the pill. */
function wellShade(w: number, h: number): Shape {
  let deep: ((x: number, y: number) => number) | undefined;
  let tight: ((x: number, y: number) => number) | undefined;
  const hw = WELL_BOX.width / 2;
  const hh = WELL_BOX.height / 2;
  return (x, y) => {
    // Texels to CSS pixels of the padding box.
    const px = (x / w) * WELL_BOX.width;
    const py = (y / h) * WELL_BOX.height;
    if (sdRoundBox(px - hw, py - hh, hw, hh, hh) > 0) return 0;
    deep ??= blurredPill(2.5);
    tight ??= blurredPill(1);
    // inset 0 2px 5px black 42%, and inset 0 1px 2px black 28%.
    const s1 = 1 - deep(px, py - 2);
    const s2 = 1 - tight(px, py - 1);
    return 1 - (1 - 0.42 * s1) * (1 - 0.28 * s2);
  };
}

const CORE_WEB_LOOK: readonly Texture[] = [
  // Button faces (section 3.2): three tinted layers each over the tone's -25 (rest) or -35
  // (hover) fill. The -a glows are drawn larger because they live in the face's bottom 8%.
  {
    name: "face-a",
    width: 64,
    height: 32,
    kind: "fill",
    lsm: [],
    alpha: uv(64, 32, (u, v) => clamp01(1 - faceR(u, v) / 0.22)),
  },
  {
    name: "face-b",
    width: 32,
    height: 16,
    kind: "fill",
    lsm: [],
    alpha: uv(32, 16, (u, v) => clamp01((0.58 - faceR(u, v)) / 0.36)),
  },
  {
    name: "face-c",
    width: 32,
    height: 16,
    kind: "fill",
    lsm: [],
    alpha: uv(32, 16, (u, v) => clamp01((1 - faceR(u, v)) / 0.42)),
  },
  {
    name: "face-hover-a",
    width: 64,
    height: 32,
    kind: "fill",
    lsm: [],
    alpha: uv(64, 32, (u, v) => clamp01(1 - faceHoverR(u, v) / 0.2)),
  },
  {
    name: "face-hover-b",
    width: 32,
    height: 16,
    kind: "fill",
    lsm: [],
    alpha: uv(32, 16, (u, v) => clamp01((0.48 - faceHoverR(u, v)) / 0.28)),
  },
  {
    name: "face-hover-c",
    width: 32,
    height: 16,
    kind: "fill",
    lsm: [],
    alpha: uv(32, 16, (u, v) => clamp01((1 - faceHoverR(u, v)) / 0.52)),
  },
  // The switch thumb (section 5.4, since the aluminium thumb): spun aluminium over its darkest
  // silver. Brushed rings (lighter metal, its strength in alpha so the base shows between them,
  // and dimmer across the light's diagonal),
  // the sheen's two opposite wedges along the light's diagonal, and a narrow bevel: a lit rim at
  // the top left (highlight) and a shaded rim at the bottom right (shade), 2.75 of 32 texels deep.
  {
    name: "thumb-brushed",
    width: 64,
    height: 64,
    kind: "fill",
    lsm: [],
    alpha: uv(64, 64, (u, v) => {
      // Brighter along the light's diagonal and dimmer across it, so the darker base shows as
      // the spun metal's two dark wedges between the sheen's bright ones.
      const { r, off } = thumbPolar(u, v);
      return (0.25 + 0.6 * thumbRings(r)) * (0.6 + 0.4 * Math.cos(off) ** 2);
    }),
  },
  {
    name: "thumb-sheen",
    width: 32,
    height: 32,
    kind: "fill",
    lsm: [],
    alpha: uv(32, 32, (u, v) => {
      const { r, off } = thumbPolar(u, v);
      const wedge = Math.abs(Math.cos(off)) ** 8;
      const reach = 0.4 + 0.6 * smoothstep(0.05, 0.7, r);
      return 0.85 * wedge * reach * (0.8 + 0.2 * thumbRings(r));
    }),
  },
  {
    name: "thumb-bevel-light",
    width: 32,
    height: 32,
    kind: "highlight",
    lsm: [],
    alpha: thumbRim(32, 2.75, true, 0.85),
  },
  {
    name: "thumb-bevel-shade",
    width: 32,
    height: 32,
    kind: "shade",
    lsm: [],
    alpha: thumbRim(32, 2.75, false, 0.9),
  },
  // The switch well's inset shadows (the web's 6% white bottom line is dropped).
  {
    name: "well-shade",
    width: 32,
    height: 16,
    kind: "shade",
    lsm: [],
    alpha: wellShade(32, 16),
  },
  // Outlines, nine-sliced around a part: the focus ring (2 px, radius 16 px on the web: 1.5 and
  // 12 units) and the field ring (3 px around a radius 10 px field: 2.25 and 10 units here).
  {
    name: "focus-ring",
    width: 32,
    height: 32,
    kind: "fill",
    slice: 12,
    stroke: 1.5,
    lsm: [],
    alpha: outline(32, 12, 1.5),
  },
  {
    name: "field-ring",
    width: 32,
    height: 32,
    kind: "fill",
    slice: 10,
    stroke: 2.25,
    lsm: [],
    alpha: outline(32, 10, 2.25),
  },
];

// -------------------------------------------------------------------------------------------------
// Media: bar strips, kind "bar" (18): opaque gray, tinted by multiply, registered as statusbar.
// -------------------------------------------------------------------------------------------------
const STRIP_W = 256;
const STRIP_H = 32;

/** A smooth strip: gray from a function of the height alone (v is 0 at the top). */
function smoothBar(name: string, g: (v: number) => number): BarTexture {
  return {
    name,
    width: 8,
    height: 64,
    kind: "bar",
    target: "media",
    tile: "x",
    lsm: ["statusbar"],
    gray: (_x, y) => g(y / 64),
  };
}

/** A 256 by 32 strip that tiles along x, drawn from a Field. */
function stripBar(name: string, field: Field, point = true): BarTexture {
  return {
    name,
    width: STRIP_W,
    height: STRIP_H,
    kind: "bar",
    target: "media",
    tile: "x",
    point,
    lsm: ["statusbar"],
    gray: uv(STRIP_W, STRIP_H, field),
  };
}

const BARS: readonly Texture[] = [
  smoothBar("bar-flat", () => 1),
  smoothBar("bar-soft", (v) => mix(1, 0.8, smoothstep(0, 1, v))),
  smoothBar("bar-gloss", (v) => {
    const top = v < 0.5 ? mix(1, 0.9, smoothstep(0, 0.48, v)) : 0.76;
    return clamp01(top + 0.08 * smoothstep(0.6, 1, v) - 0.02 * gauss(v - 0.5, 0.02));
  }),
  smoothBar(
    "bar-matte",
    (v) => 0.86 + 0.06 * Math.cos(Math.PI * (v - 0.35)) - 0.06 * smoothstep(0.7, 1, v),
  ),
  // Carbon weave: a 4-texel checker of half-sine ramps, alternating direction.
  {
    name: "bar-carbon",
    width: 16,
    height: 16,
    kind: "bar",
    target: "media",
    tile: true,
    lsm: ["statusbar"],
    gray: (x, y) => {
      const i = Math.floor(x / 4);
      const j = Math.floor(y / 4);
      const t = (i + j) % 2 === 0 ? (x % 4) / 4 : (y % 4) / 4;
      return 0.55 + 0.4 * Math.sin(Math.PI * t);
    },
  },
  // Soft 45-degree stripes, period 16.
  {
    name: "bar-stripes",
    width: 32,
    height: 32,
    kind: "bar",
    target: "media",
    tile: true,
    lsm: ["statusbar"],
    gray: (x, y) =>
      0.78 + 0.22 * smoothstep(0.35, 0.65, 0.5 + 0.5 * Math.sin((TAU * (x + y)) / 16)),
  },
  // Hexagon cells with dark edges.
  {
    name: "bar-hex",
    width: 64,
    height: 32,
    kind: "bar",
    target: "media",
    tile: true,
    lsm: ["statusbar"],
    gray: uv(
      64,
      32,
      (() => {
        const edges = hexEdges(4, 2);
        return (u, v) => {
          const e = edges(u, v);
          return 0.62 + 0.3 * smoothstep(0.04, 0.12, e) + 0.06 * smoothstep(0.12, 0.6, e);
        };
      })(),
    ),
  },
  // Brushed metal: fbm with few cells along x and many along y, and one slow sheen.
  stripBar(
    "bar-brushed",
    (() => {
      const streaks = fbm(4, 2, 16, 0xb215);
      return (u, v) =>
        clamp01(0.7 + 0.2 * streaks(u, v) + 0.1 * (0.5 + 0.5 * Math.cos(TAU * u)) - 0.04 * v);
    })(),
  ),
  // Liquid: domain-warped fbm in horizontal bands.
  stripBar(
    "bar-liquid",
    (() => {
      const wx = fbm(3, 4, 1, 0x11a1);
      const wy = fbm(3, 4, 1, 0x11a2);
      const base = warp(fbm(4, 4, 1, 0x11a3), 0.35, wx, wy);
      return (u, v) => {
        const band = 0.5 + 0.5 * Math.sin(TAU * (v * 2.2 + 0.9 * base(u, v)));
        return clamp01(0.66 + 0.3 * band * band + 0.06 * (1 - v));
      };
    })(),
  ),
  // Marble: veins from a sine through warped fbm.
  stripBar(
    "bar-marble",
    (() => {
      const n = fbm(5, 4, 1, 0x3a7b);
      return (u, v) => {
        const s = Math.sin(TAU * (u * 2 + v * 0.6) + 7 * n(u, v));
        const vein = (1 - Math.abs(s)) ** 6;
        return clamp01(0.96 - 0.38 * vein + 0.04 * n(u * 2, v));
      };
    })(),
  ),
  // Wood: rings bent by fbm, with fine grain along x.
  stripBar(
    "bar-wood",
    (() => {
      const bend = fbm(3, 2, 1, 0x00d1);
      const grain = fbm(3, 2, 8, 0x00d2);
      return (u, v) => {
        const ring = fract(v * 3 + 1.4 * bend(u, v));
        return clamp01(
          0.62 +
            0.22 * smoothstep(0, 0.85, ring) -
            0.12 * smoothstep(0.85, 1, ring) +
            0.12 * (grain(u, v) - 0.5),
        );
      };
    })(),
  ),
  // Riveted plate: brushed panels 64 texels wide with seams and domed rivets.
  stripBar(
    "bar-plate",
    (() => {
      const brush = fbm(3, 4, 16, 0x9a7e);
      return (u, v) => {
        const x = u * STRIP_W;
        const y = v * STRIP_H;
        let g = 0.78 + 0.08 * brush(u, v);
        const px = mod(x, 64);
        if (px < 1) g = 0.5;
        else if (px < 2) g = 0.94;
        for (const [rx, ry] of [
          [7, 6],
          [57, 6],
          [7, 26],
          [57, 26],
        ] as const) {
          const dx = px - rx;
          const dy = y - ry;
          const r = Math.hypot(dx, dy);
          if (r < 2.6) g = 0.72 + 0.28 * clamp01(0.6 - (dx + dy) / 4);
          else if (r < 3.6) g = Math.min(g, 0.6 + 0.2 * (r - 2.6));
        }
        return clamp01(g);
      };
    })(),
    false,
  ),
  // Fire: warped fbm tongues rising from a bright base.
  stripBar(
    "bar-fire",
    (() => {
      const wx = fbm(3, 8, 1, 0xf1a1);
      const n = warp(fbm(4, 8, 1, 0xf1a2), 0.25, wx, wx);
      return (u, v) => {
        const flame = smoothstep(0.25, 0.85, n(u, v) * 0.9 + v * 0.75 - 0.15);
        return clamp01(0.34 + 0.66 * flame);
      };
    })(),
  ),
  // Frost: cracks along Voronoi cell edges over faint noise.
  stripBar(
    "bar-frost",
    (() => {
      const cells = voronoi(16, 2, 0xf205);
      const n = fbm(3, 8, 1, 0xf206);
      return (u, v) => {
        const { f1, f2 } = cells(u, v);
        const crack = 1 - smoothstep(0.02, 0.09, f2 - f1);
        return clamp01(0.74 + 0.1 * n(u, v) + 0.24 * crack - 0.06 * f1);
      };
    })(),
  ),
  // Arcane: nebula clouds with star points.
  stripBar(
    "bar-arcane",
    (() => {
      const wx = fbm(3, 4, 1, 0xa2c1);
      const cloud = warp(fbm(5, 4, 1, 0xa2c2), 0.5, wx, wx);
      return (u, v) => {
        const x = u * STRIP_W;
        const y = v * STRIP_H;
        const cx = Math.floor(x / 8);
        const cy = Math.floor(y / 8);
        let star = 0;
        if (hash2(mod(cx, 32), cy, 0xa2c3) > 0.8) {
          const sx = cx * 8 + 1 + 6 * hash2(mod(cx, 32), cy, 0xa2c4);
          const sy = cy * 8 + 1 + 6 * hash2(mod(cx, 32), cy, 0xa2c5);
          star = gauss(Math.hypot(x - sx, y - sy), 0.7);
        }
        return clamp01(0.5 + 0.42 * smoothstep(0.3, 0.75, cloud(u, v)) + 0.5 * star);
      };
    })(),
  ),
  // Nature: two vines winding along the strip, with leaves.
  stripBar(
    "bar-nature",
    (() => {
      const n = fbm(3, 8, 1, 0x7a1e);
      const vine = (x: number, phase: number) => 16 + 8 * Math.sin((TAU * 2 * x) / STRIP_W + phase);
      return (u, v) => {
        const x = u * STRIP_W;
        const y = v * STRIP_H;
        let g = 0.62 + 0.14 * n(u, v);
        for (const phase of [0.3, 0.3 + Math.PI]) {
          const slope = ((8 * TAU * 2) / STRIP_W) * Math.cos((TAU * 2 * x) / STRIP_W + phase);
          const d = Math.abs(y - vine(x, phase)) / Math.sqrt(1 + slope * slope);
          g = Math.max(g, 0.62 + 0.36 * cover(d - 1.1, 0.8));
          // A leaf every 32 texels, on alternating sides of the vine.
          for (let k = -1; k <= 8; k++) {
            const lx = k * 32 + (phase > 1 ? 16 : 0);
            const side = k % 2 === 0 ? -1 : 1;
            const ly = vine(lx, phase) + side * 4;
            const ex = (x - lx - 2) / 4.5;
            const ey = (y - ly) / 2.2;
            const leaf = ex * ex + ey * ey;
            if (leaf < 1.3)
              g = Math.max(
                g,
                0.62 +
                  0.3 * cover((Math.sqrt(leaf) - 1) * 2.5, 1) -
                  0.12 * gauss(y - ly, 0.4) * (leaf < 1 ? 1 : 0),
              );
          }
        }
        return clamp01(g);
      };
    })(),
    false,
  ),
  // Shadow: void smoke, twice domain-warped fbm, dark.
  stripBar(
    "bar-shadow",
    (() => {
      const a = fbm(4, 4, 1, 0x5ad1);
      const b = fbm(4, 4, 1, 0x5ad2);
      const inner = warp(fbm(5, 4, 1, 0x5ad3), 0.6, a, b);
      const outer = warp(inner, 0.4, b, a);
      return (u, v) => clamp01(0.3 + 0.55 * smoothstep(0.3, 0.75, outer(u, v)));
    })(),
  ),
  // Holy: light rays falling from the top edge.
  stripBar(
    "bar-holy",
    (() => {
      const random = mulberry32(0x401f);
      const waves = [3, 5, 7, 11, 13, 17].map((k) => ({
        k,
        phase: random() * TAU,
        amp: 0.5 + random() * 0.5,
      }));
      const total = waves.reduce((s, w) => s + w.amp, 0);
      return (u, v) => {
        let rays = 0;
        for (const w of waves)
          rays += w.amp * (0.5 + 0.5 * Math.cos(TAU * w.k * (u + 0.12 * v) + w.phase));
        const r = (rays / total) ** 3;
        return clamp01(0.72 + 0.28 * r * (1 - v) ** 1.2 + 0.06 * (1 - v) ** 3);
      };
    })(),
  ),
];

// -------------------------------------------------------------------------------------------------
// Media: overlays (20).
// -------------------------------------------------------------------------------------------------

/** A white-alpha media texture from a Field. */
function media(
  name: string,
  width: number,
  height: number,
  kind: Exclude<Kind, "bar">,
  field: Field,
  extra: Partial<TextureBase> = {},
): Texture {
  return {
    name,
    width,
    height,
    kind,
    target: "media",
    lsm: [],
    point: true,
    alpha: uv(width, height, field),
    ...extra,
  };
}

/** Wraps a field defined in texels on a w by h texture so the copies across each edge count. */
function wrapped(
  w: number,
  h: number,
  axes: "x" | "xy",
  fn: (x: number, y: number) => number,
): Field {
  const shape = wrapMax(w, h, axes, fn);
  return (u, v) => shape(u * w, v * h);
}

const BG: readonly LsmType[] = ["background"];

const OVERLAYS: readonly Texture[] = [
  media(
    "frosted-glass",
    128,
    128,
    "fill",
    (() => {
      const fine = fbm(4, 16, 16, 0xf905);
      return (u, v) => {
        const x = Math.floor(u * 128);
        const y = Math.floor(v * 128);
        const speck = hash2(x, y, 0xf906) > 0.985 ? 0.35 : 0;
        return clamp01(0.22 + 0.2 * fine(u, v) + speck);
      };
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "light-net",
    128,
    128,
    "highlight",
    (() => {
      const wx = fbm(2, 4, 4, 0x1e71);
      const wy = fbm(2, 4, 4, 0x1e72);
      const cells = voronoi(6, 6, 0x1e73);
      const net: Field = (u, v) => {
        const { f1, f2 } = cells(u, v);
        return Math.exp(-(f2 - f1) * 14);
      };
      return warp(net, 0.08, wx, wy);
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "circuit",
    128,
    128,
    "highlight",
    (() => {
      const random = mulberry32(0xc1c0);
      const step = 16;
      const dirs = [
        [1, 0],
        [1, 1],
        [0, 1],
        [-1, 1],
        [-1, 0],
        [-1, -1],
        [0, -1],
        [1, -1],
      ] as const;
      const segments: Segment[] = [];
      const pads: [number, number][] = [];
      for (let t = 0; t < 14; t++) {
        let x = Math.floor(random() * 8) * step + step / 2;
        let y = Math.floor(random() * 8) * step + step / 2;
        let dir = Math.floor(random() * 8);
        pads.push([x, y]);
        const length = 2 + Math.floor(random() * 4);
        for (let i = 0; i < length; i++) {
          const turn = random();
          if (turn < 0.25) dir = (dir + 1) % 8;
          else if (turn < 0.5) dir = (dir + 7) % 8;
          const [dx, dy] = dirs[dir] ?? [1, 0];
          segments.push([x, y, x + dx * step, y + dy * step]);
          x += dx * step;
          y += dy * step;
        }
        pads.push([x, y]);
      }
      return wrapped(128, 128, "xy", (x, y) => {
        const trace = cover(nearest(segments, x, y) - 0.9, 0.8) * 0.85;
        let pad = 0;
        for (const [px, py] of pads)
          pad = Math.max(pad, cover(sdRing(x - px, y - py, 2.6, 0.9), 0.8));
        return Math.max(trace, pad);
      });
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "spiral-noise",
    128,
    128,
    "fill",
    (() => {
      const n = fbm(5, 4, 4, 0x5b12);
      const swirl = polarWarp(n, 9);
      return (u, v) => {
        const r = Math.hypot(u - 0.5, v - 0.5) * 2;
        return clamp01(smoothstep(0.3, 0.8, swirl(u, v)) * smoothstep(1, 0.55, r));
      };
    })(),
    { lsm: BG },
  ),
  media(
    "flow-noise-wide",
    256,
    32,
    "fill",
    (() => {
      const n = fbm(5, 4, 2, 0xf10f);
      return (u, v) => smoothstep(0.25, 0.8, n(u, v));
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "runes",
    256,
    32,
    "highlight",
    (() => {
      const glyphs = Array.from({ length: 8 }, (_, i) =>
        glyph(0x7e00 + i).map(
          ([ax, ay, bx, by]): Segment => [
            i * 32 + 8 + ax * 8,
            5 + ay * 7,
            i * 32 + 8 + bx * 8,
            5 + by * 7,
          ],
        ),
      );
      return (u, v) => {
        const x = u * 256;
        const y = v * 32;
        const cell = glyphs[Math.floor(x / 32)] ?? [];
        return cover(nearest(cell, x, y) - 1, 0.8);
      };
    })(),
    { tile: "x", lsm: BG },
  ),
  media(
    "rime",
    256,
    32,
    "highlight",
    (() => {
      const random = mulberry32(0x41e3);
      const segments: Segment[] = [];
      for (let k = 0; k < 26; k++) {
        const x0 = (k + random() * 0.8) * (256 / 26);
        const angle = Math.PI / 2 + (random() - 0.5) * 0.7;
        const length = 8 + random() * 16;
        const x1 = x0 + Math.cos(angle) * length;
        const y1 = Math.sin(angle) * length;
        segments.push([x0, 0, x1, y1]);
        const branches = 2 + Math.floor(random() * 3);
        for (let b = 0; b < branches; b++) {
          const t = 0.25 + random() * 0.6;
          const bx = x0 + (x1 - x0) * t;
          const by = y1 * t;
          const side = random() < 0.5 ? -1 : 1;
          const ba = angle + side * (0.9 + random() * 0.3);
          const bl = (1 - t) * length * (0.4 + random() * 0.3);
          segments.push([bx, by, bx + Math.cos(ba) * bl, by + Math.sin(ba) * bl]);
        }
      }
      const haze = fbm(3, 8, 1, 0x41e4);
      return (u, v) => {
        const x = u * 256;
        const y = v * 32;
        let d = Number.POSITIVE_INFINITY;
        for (const ox of [0, -256, 256]) d = Math.min(d, nearest(segments, x + ox, y));
        return clamp01(cover(d - 0.6, 0.8) * (1 - 0.6 * v) + 0.35 * haze(u, v) * (1 - v) ** 2);
      };
    })(),
    { tile: "x", lsm: BG },
  ),
  media(
    "spark-field",
    256,
    64,
    "highlight",
    (() => {
      const random = mulberry32(0x5a2c);
      const sparks = Array.from({ length: 70 }, () => ({
        x: random() * 256,
        y: random() * 64,
        s: 0.6 + random() * 1.1,
        a: 0.5 + random() * 0.5,
      }));
      const haze = fbm(4, 8, 2, 0x5a2d);
      return (u, v) => {
        const x = u * 256;
        const y = v * 64;
        let spark = 0;
        for (const s of sparks) {
          for (const oy of [0, -64, 64]) {
            for (const ox of [0, -256, 256]) {
              const dx = x - s.x - ox;
              const dy = y - s.y - oy;
              if (Math.abs(dx) < 6 && Math.abs(dy) < 6)
                spark = Math.max(spark, s.a * gauss(Math.hypot(dx, dy), s.s));
            }
          }
        }
        return clamp01(spark + 0.3 * smoothstep(0.35, 0.8, haze(u, v)) * v);
      };
    })(),
    { tile: "x", lsm: BG },
  ),
  media(
    "ice-veins",
    256,
    64,
    "highlight",
    (() => {
      const cells = voronoi(16, 4, 0x1ce5);
      const n = fbm(3, 8, 2, 0x1ce6);
      return (u, v) => {
        const { f1, f2 } = cells(u, v);
        return clamp01(Math.exp(-(f2 - f1) * 22) + 0.15 * n(u, v));
      };
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "smoke",
    256,
    64,
    "fill",
    (() => {
      const a = fbm(4, 8, 2, 0x5301);
      const b = fbm(4, 8, 2, 0x5302);
      const inner = warp(fbm(5, 8, 2, 0x5303), 0.5, a, b);
      const outer = warp(inner, 0.35, b, a);
      return (u, v) => smoothstep(0.3, 0.78, outer(u, v));
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "forked-arc",
    256,
    64,
    "highlight",
    (() => {
      const random = mulberry32(0xa2c0);
      const main = lightning(random, 4, 32, 252, 32, 16, 6);
      const branches: Segment[] = [];
      for (let b = 0; b < 3; b++) {
        const from = main[Math.floor((0.2 + random() * 0.6) * main.length)] ?? main[0];
        if (!from) continue;
        const [sx, sy] = from;
        const ex = sx + 40 + random() * 40;
        const ey = sy + (random() < 0.5 ? -1 : 1) * (10 + random() * 14);
        branches.push(...lightning(random, sx, sy, ex, ey, 6, 4));
      }
      return (u, v) => {
        const x = u * 256;
        const y = v * 64;
        const dm = nearest(main, x, y);
        const db = nearest(branches, x, y);
        return clamp01(
          cover(dm - 0.7, 0.8) +
            0.45 * Math.exp(-dm / 3) +
            0.7 * cover(db - 0.4, 0.8) +
            0.25 * Math.exp(-db / 2.5),
        );
      };
    })(),
    { lsm: BG },
  ),
  media(
    "hex-grid",
    64,
    128,
    "highlight",
    (() => {
      const edges = hexEdges(2, 4);
      return (u, v) => 1 - smoothstep(0.02, 0.07, edges(u, v));
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "scales",
    64,
    64,
    "fill",
    (u, v) => {
      // Rows of overlapping discs, each row offset by half a disc; the lower row covers the upper.
      const x = u * 64;
      const y = v * 64;
      let a = 0;
      for (let row = -1; row <= 4; row++) {
        const cy = row * 16;
        const offset = mod(row, 2) === 0 ? 0 : 8;
        for (let col = -1; col <= 4; col++) {
          const cx = col * 16 + offset + 8;
          const r = Math.hypot(mod(x - cx + 32, 64) - 32, mod(y - cy + 32, 64) - 32);
          if (r < 11) a = 0.35 + 0.65 * smoothstep(11, 4, r) * smoothstep(10.5, 9.5, r);
        }
      }
      return a;
    },
    { tile: true, point: false, samples: 2, lsm: BG },
  ),
  media(
    "stripes-wide",
    64,
    64,
    "fill",
    (u, v) => smoothstep(0.4, 0.6, 0.5 + 0.5 * Math.sin((TAU * (u * 64 + v * 64)) / 32)),
    {
      tile: true,
      lsm: BG,
    },
  ),
  media(
    "pillow-highlight",
    64,
    64,
    "highlight",
    (u, v) => {
      const d = Math.min(u, v, 1 - u, 1 - v) * 64;
      const lit = 0.6 + 0.4 * clamp01(1 - (u + v) / 1.4);
      return 0.55 * smoothstep(0, 16, d) * lit;
    },
    { slice: 16, lsm: BG },
  ),
  media(
    "pillow-shade",
    64,
    64,
    "shade",
    (u, v) => {
      const d = Math.min(u, v, 1 - u, 1 - v) * 64;
      const dark = 0.6 + 0.4 * clamp01((u + v - 0.6) / 1.4);
      return 0.7 * (1 - smoothstep(0, 16, d)) * dark;
    },
    { slice: 16, lsm: BG },
  ),
  {
    name: "stripes-thin",
    width: 32,
    height: 32,
    kind: "fill",
    target: "media",
    tile: true,
    lsm: BG,
    alpha: (x, y) => ((x + y) % 8 < 4 ? 1 : 0),
  },
  {
    name: "chevrons",
    width: 32,
    height: 32,
    kind: "fill",
    target: "media",
    tile: true,
    lsm: BG,
    alpha: (x, y) => (mod(y + Math.abs(mod(x, 16) - 8), 16) < 8 ? 1 : 0),
  },
  media(
    "gloss-glass",
    8,
    128,
    "highlight",
    (_u, v) =>
      0.95 * (1 - smoothstep(0.02, 0.3, v)) * smoothstep(0, 0.02, v) + 0.25 * gauss(v - 0.78, 0.06),
    {
      point: false,
      lsm: BG,
    },
  ),
  media(
    "gloss-round",
    8,
    64,
    "highlight",
    (_u, v) => 0.85 * gauss(v - 0.3, 0.17) * Math.sin(Math.PI * v),
    {
      point: false,
      lsm: BG,
    },
  ),
];

// -------------------------------------------------------------------------------------------------
// Media: backgrounds (10).
// -------------------------------------------------------------------------------------------------
const BACKGROUNDS: readonly Texture[] = [
  media("cloud-noise", 128, 128, "fill", fbm(5, 4, 4, 0xc10d), { tile: true, lsm: BG }),
  media(
    "ridged-noise",
    128,
    128,
    "fill",
    (() => {
      const r = ridged(5, 4, 4, 0x41d6);
      return (u, v) => smoothstep(0.2, 0.9, r(u, v));
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "cell-noise",
    128,
    128,
    "fill",
    (() => {
      const cells = voronoi(8, 8, 0xce11);
      return (u, v) => clamp01(cells(u, v).f1 * 1.25);
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "fibers",
    128,
    128,
    "fill",
    (() => {
      const random = mulberry32(0xf1be);
      const strokes: Segment[] = [];
      for (let i = 0; i < 160; i++) {
        const x = random() * 128;
        const y = random() * 128;
        const a = random() * Math.PI;
        const l = 6 + random() * 9;
        strokes.push([x, y, x + Math.cos(a) * l, y + Math.sin(a) * l]);
      }
      const base = fbm(4, 8, 8, 0xf1bf);
      const stroke = wrapped(
        128,
        128,
        "xy",
        (x, y) => 0.3 * cover(nearest(strokes, x, y) - 0.35, 0.8),
      );
      return (u, v) => clamp01(0.3 + 0.35 * base(u, v) + stroke(u, v));
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "pebble",
    128,
    128,
    "fill",
    (() => {
      const cells = voronoi(8, 8, 0x9eb1);
      const height = (u: number, v: number) => Math.sqrt(clamp01(1 - cells(u, v).f1 * 1.35));
      const e = 1 / 256;
      return (u, v) => {
        const dx = height(u + e, v) - height(u - e, v);
        const dy = height(u, v + e) - height(u, v - e);
        const shade = -(dx + dy) * 2.2;
        return clamp01(0.45 + shade + 0.2 * height(u, v));
      };
    })(),
    { tile: true, lsm: BG },
  ),
  media(
    "vignette",
    128,
    128,
    "shade",
    (u, v) => {
      const x = Math.abs(u * 2 - 1);
      const y = Math.abs(v * 2 - 1);
      const r = (x ** 4 + y ** 4) ** 0.25;
      return 0.9 * smoothstep(0.45, 1.05, r);
    },
    { point: false, lsm: BG },
  ),
  media("noise-soft", 64, 64, "fill", valueNoise(8, 8, 0x501f), { tile: true, lsm: BG }),
  media(
    "linen",
    64,
    64,
    "fill",
    (() => {
      const n = fbm(3, 8, 8, 0x1137);
      return (u, v) => {
        const warpThread = Math.sin((TAU * u * 64) / 4 + 2 * n(u, v));
        const weftThread = Math.sin((TAU * v * 64) / 4);
        return clamp01(
          0.45 + 0.18 * warpThread * weftThread + 0.2 * (n(u, v) - 0.5) + 0.08 * weftThread,
        );
      };
    })(),
    { tile: true, lsm: BG },
  ),
  {
    name: "dots",
    width: 32,
    height: 32,
    kind: "fill",
    target: "media",
    tile: true,
    lsm: BG,
    alpha: (x, y) => (sdCircle(mod(x, 8) - 4, mod(y, 8) - 4, 2.4) <= 0 ? 1 : 0),
  },
  {
    name: "grid-lines",
    width: 32,
    height: 32,
    kind: "fill",
    target: "media",
    tile: true,
    lsm: BG,
    point: true,
    alpha: (x, y) => (x % 8 === 0 || y % 8 === 0 ? 1 : 0),
  },
];

// -------------------------------------------------------------------------------------------------
// Media: effect sprites (9).
// -------------------------------------------------------------------------------------------------

/** A centred radial sprite: fn(distance from centre in texels, angle). */
function radial(
  name: string,
  size: number,
  fn: (r: number, a: number, x: number, y: number) => number,
  samples = 4,
): Texture {
  const c = size / 2;
  return {
    name,
    width: size,
    height: size,
    kind: "highlight",
    target: "media",
    lsm: [],
    samples,
    alpha: (x, y) => fn(Math.hypot(x - c, y - c), Math.atan2(y - c, x - c), x - c, y - c),
  };
}

/** A ring of rune glyphs between radii r0 and r1, `count` glyphs, with thin rails either side. */
function runeRing(
  name: string,
  r0: number,
  r1: number,
  count: number,
  seed: number,
  ticks: boolean,
): Texture {
  const glyphs = Array.from({ length: count }, (_, i) => glyph(seed + i));
  const mid = (r0 + r1) / 2;
  const arc = (TAU * mid) / count;
  return radial(
    name,
    128,
    (r, a) => {
      const rails = Math.max(
        cover(Math.abs(r - (r0 - 3)) - 0.6, 0.8),
        cover(Math.abs(r - (r1 + 3)) - 0.6, 0.8),
      );
      let rune = 0;
      if (r > r0 - 2 && r < r1 + 2) {
        const along = mod(a, TAU) * mid;
        const i = Math.floor(along / arc) % count;
        const lx = ((along - i * arc) / arc) * 3 - 0.5; // node units, 0..2 in the middle of the cell
        const ly = ((r1 - r) / (r1 - r0)) * 3; // node units, 0..3 from the outer edge inwards
        const d = nearest(glyphs[i] ?? [], lx, ly) * ((r1 - r0) / 3);
        rune = cover(d - 0.8, 0.8);
      }
      let tick = 0;
      if (ticks && r < r0 - 5 && r > r0 - 10) {
        const step = TAU / (count * 2);
        tick = cover(Math.abs(mod(a, step) - step / 2) * r - 0.6, 0.8);
      }
      return clamp01(Math.max(rails, rune, tick) * smoothstep(64, 62, r));
    },
    1,
  );
}

const EFFECTS: readonly Texture[] = [
  radial("ring-glow", 128, (r) => gauss(r - 0.7 * 64, 5) * smoothstep(64, 60, r), 1),
  radial(
    "shockwave",
    128,
    (r) => {
      const edge = 52;
      const ring = cover(Math.abs(r - edge) - 1.2, 1);
      const tail = r < edge ? 0.45 * Math.exp(-(edge - r) / 7) : 0;
      return clamp01(ring + tail) * smoothstep(64, 60, r);
    },
    1,
  ),
  radial(
    "starburst",
    128,
    (() => {
      const random = mulberry32(0x57a2);
      const rays = Array.from({ length: 11 }, (_, i) => ({
        angle: (i / 11) * TAU + (random() - 0.5) * 0.35,
        length: 26 + random() * 34,
        width: 1 + random() * 1.4,
      }));
      return (r: number, a: number) => {
        let best = gauss(r, 6);
        for (const ray of rays) {
          const da = Math.abs(mod(a - ray.angle + Math.PI, TAU) - Math.PI);
          if (da < Math.PI / 2) {
            const across = r * Math.sin(da);
            best = Math.max(best, gauss(across, ray.width) * clamp01(1 - r / ray.length) ** 1.2);
          }
        }
        return clamp01(best) * smoothstep(64, 61, r);
      };
    })(),
    1,
  ),
  runeRing("rune-ring-a", 44, 56, 12, 0x2a00, false),
  runeRing("rune-ring-b", 36, 46, 16, 0x2b00, true),
  radial(
    "halo",
    64,
    (r) => clamp01(gauss(r - 20, 6) * 0.9 + 0.15 * smoothstep(24, 10, r)) * smoothstep(32, 29, r),
    1,
  ),
  radial(
    "flare-4",
    64,
    (_r, _a, x, y) => {
      const ax = Math.abs(x);
      const ay = Math.abs(y);
      const ray = (along: number, across: number) =>
        Math.exp(-across / 0.9) * clamp01(1 - along / 31) ** 2;
      return clamp01(gauss(Math.hypot(x, y), 3.5) + ray(ax, ay) + ray(ay, ax));
    },
    4,
  ),
  radial("ring-thin", 64, (r) => cover(Math.abs(r - 28) - 1, 1), 4),
  {
    name: "streak",
    width: 64,
    height: 16,
    kind: "highlight",
    target: "media",
    lsm: [],
    alpha: (x, y) => {
      // A bright head on the right, a tail fading to the left.
      const along = clamp01((x - 2) / 56);
      const head = gauss(Math.hypot(x - 54, y - 8), 2.2);
      const tail = gauss(y - 8, 0.6 + 1.4 * along) * along ** 1.6 * smoothstep(64, 58, x);
      return clamp01(head + tail);
    },
  },
];

// -------------------------------------------------------------------------------------------------
// Media: masks (5).
// -------------------------------------------------------------------------------------------------

/** A 64 by 64 mask: 1 where sd(x, y) <= 0 about the centre (supersampled for the edge). */
function maskOf(name: string, sd: (x: number, y: number) => number): Texture {
  return {
    name,
    width: 64,
    height: 64,
    kind: "mask",
    target: "media",
    lsm: [],
    alpha: (x, y) => (sd(x - 32, y - 32) <= 0 ? 1 : 0),
  };
}

const MASKS: readonly Texture[] = [
  maskOf("mask-hex", (x, y) => sdHexagon(x, y, 27.5)),
  maskOf("mask-diamond", (x, y) => Math.abs(x) + Math.abs(y) - 31.5),
  maskOf(
    "mask-octagon",
    (x, y) =>
      Math.max(Math.abs(x), Math.abs(y), ((Math.abs(x) + Math.abs(y)) / Math.SQRT2) * 1.0824) - 31,
  ),
  maskOf("mask-squircle", (x, y) => (Math.abs(x) ** 4 + Math.abs(y) ** 4) ** 0.25 - 31.5),
  maskOf("mask-ring", (x, y) => Math.abs(Math.hypot(x, y) - 25.5) - 6),
];

// -------------------------------------------------------------------------------------------------
// Media: flipbook sheets (3), 32-texel cells, frames row by row from the top left.
// -------------------------------------------------------------------------------------------------
const C = SHEET_CELL / 2;

const SHEETS: readonly Texture[] = [
  // A bloom being born: a core flares and fades while a ring and six petals open out.
  {
    name: "fx-bloom-sheet",
    width: 256,
    height: 128,
    kind: "highlight",
    target: "media",
    lsm: [],
    samples: 2,
    sheet: { cell: SHEET_CELL, frames: 24 },
    alpha: flipbook(256, SHEET_CELL, 24, (x, y, t) => {
      const dx = x - C;
      const dy = y - C;
      const r = Math.hypot(dx, dy);
      const a = Math.atan2(dy, dx);
      const grow = 1 - (1 - t) ** 3;
      const core = gauss(r, 1.5 + 4 * grow) * (t < 0.25 ? t / 0.25 : 1 - 0.7 * ((t - 0.25) / 0.75));
      const ring = gauss(r - (2 + 12 * grow), 0.9) * (1 - t) ** 1.5;
      const petalR = (3 + 9 * grow) * (0.55 + 0.45 * Math.cos(6 * a + t));
      const petals = 0.6 * cover(r - petalR, 1.2) * (1 - t) ** 0.8 * smoothstep(0, 0.15, t);
      return clamp01(core + ring + petals) * smoothstep(C, C - 2, r);
    }),
  },
  // A loop: a pulsing core with three arcs turning a third of a turn per cycle, so it repeats.
  {
    name: "fx-loop-sheet",
    width: 128,
    height: 128,
    kind: "highlight",
    target: "media",
    lsm: [],
    samples: 2,
    sheet: { cell: SHEET_CELL, frames: 16 },
    alpha: flipbook(128, SHEET_CELL, 16, (x, y, t) => {
      const dx = x - C;
      const dy = y - C;
      const r = Math.hypot(dx, dy);
      const a = Math.atan2(dy, dx);
      const core = gauss(r, 3.5 + 0.8 * Math.sin(TAU * t)) * 0.8;
      const arcs = gauss(r - 10, 1.1) * (0.5 + 0.5 * Math.cos(3 * (a - (TAU * t) / 3))) ** 3;
      return clamp01(core + arcs) * smoothstep(C, C - 2, r);
    }),
  },
  // A candle flame that sways and flickers, looping.
  {
    name: "fx-candle-sheet",
    width: 128,
    height: 128,
    kind: "highlight",
    target: "media",
    lsm: [],
    samples: 2,
    sheet: { cell: SHEET_CELL, frames: 16 },
    alpha: flipbook(128, SHEET_CELL, 16, (x, y, t) => {
      const base = 27;
      const height = 17 * (1 + 0.07 * Math.sin(TAU * 2 * t + 0.5) + 0.04 * Math.sin(TAU * 3 * t));
      const s = (base - y) / height; // 0 at the base, 1 at the tip
      const sway = (1.6 * Math.sin(TAU * t) + 0.6 * Math.sin(TAU * 2 * t + 1)) * clamp01(s) ** 1.5;
      const dx = x - C - sway;
      // Round below s = 0.3, drawn to a point above.
      const halfWidth =
        s < 0
          ? 0
          : s < 0.3
            ? 4.2 * Math.sqrt(1 - ((0.3 - s) / 0.3) ** 2)
            : 4.2 * ((1 - s) / 0.7) ** 1.4;
      const body = s > -0.02 && s < 1 ? cover(Math.abs(dx) - halfWidth, 1) : 0;
      const inner = s > 0 && s < 0.6 ? gauss(dx, 1.4) * gauss(s - 0.25, 0.15) : 0;
      const glow = 0.3 * gauss(Math.hypot(dx, (y - (base - height * 0.35)) * 0.7), 6);
      return (
        clamp01(0.75 * body + 0.25 * inner + glow) * smoothstep(C, C - 2, Math.hypot(x - C, y - C))
      );
    }),
  },
];

/** Every texture, both targets, in file-name order within each target. */
export const TEXTURES: readonly Texture[] = [
  ...CORE_BASE,
  ...CORE_SPRITES,
  ...CORE_WEB_LOOK,
  ...BARS,
  ...OVERLAYS,
  ...BACKGROUNDS,
  ...EFFECTS,
  ...MASKS,
  ...SHEETS,
].sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));

export function targetOf(texture: Texture): Target {
  return texture.target ?? "core";
}

/** The textures one target ships, in file-name order. */
export function texturesFor(target: Target, textures: readonly Texture[] = TEXTURES): Texture[] {
  return textures.filter((t) => targetOf(t) === target);
}

/** The TGA size of a texture before drawing: 18 + 4 x w x h. */
export function plannedBytes(texture: Pick<Texture, "width" | "height">): number {
  return 18 + 4 * texture.width * texture.height;
}

/**
 * The planning check: sums the TGA sizes of a target's list without drawing anything. Returns a
 * problem when the plan exceeds the target's budget, else nothing.
 */
export function plan(
  target: Target,
  textures: readonly Texture[] = TEXTURES,
): { count: number; bytes: number; budget: number; problems: string[] } {
  const list = texturesFor(target, textures);
  const bytes = list.reduce((sum, t) => sum + plannedBytes(t), 0);
  const budget = TARGETS[target].budget;
  const problems =
    bytes > budget
      ? [
          `textures: the ${target} plan is ${bytes} bytes, over its budget of ${budget}; nothing was drawn`,
        ]
      : [];
  return { count: list.length, bytes, budget, problems };
}

const SAMPLES = 4;

/** The texture's pixels as straight (not premultiplied) RGBA bytes, top row first. */
export function render(texture: Texture): Uint8Array {
  const { width, height } = texture;
  const shape = texture.kind === "bar" ? texture.gray : texture.alpha;
  const samples = texture.samples ?? SAMPLES;
  const out = new Uint8Array(width * height * 4);
  for (let py = 0; py < height; py++) {
    for (let px = 0; px < width; px++) {
      let a = 0;
      if (texture.point || samples === 1)
        a = texture.point ? shape(px, py) : shape(px + 0.5, py + 0.5);
      else {
        for (let sy = 0; sy < samples; sy++) {
          for (let sx = 0; sx < samples; sx++) {
            a += shape(px + (sx + 0.5) / samples, py + (sy + 0.5) / samples);
          }
        }
        a /= samples * samples;
      }
      a = clamp01(a);
      const i = (py * width + px) * 4;
      if (texture.kind === "bar") {
        const g = Math.round(a * 255);
        out[i] = g;
        out[i + 1] = g;
        out[i + 2] = g;
        out[i + 3] = 255;
        continue;
      }
      const gray = texture.kind === "shade" ? 1 - SHADE_DEPTH * a : 1;
      const g = Math.round(gray * 255);
      out[i] = g;
      out[i + 1] = g;
      out[i + 2] = g;
      out[i + 3] = Math.round(a * 255);
    }
  }
  return out;
}

/** An uncompressed 32-bit TGA (image type 2), bottom-left origin, 8 alpha bits. */
export function encodeTga(width: number, height: number, rgba: Uint8Array): Uint8Array {
  if (pow2(width) !== width || pow2(height) !== height) {
    throw new Error(`${width}x${height} is not a power of two on both sides`);
  }
  const out = new Uint8Array(18 + width * height * 4);
  out[2] = 2; // uncompressed true-colour
  out[12] = width & 0xff;
  out[13] = width >> 8;
  out[14] = height & 0xff;
  out[15] = height >> 8;
  out[16] = 32; // bits per pixel
  out[17] = 8; // 8 alpha bits; origin bottom-left (bit 5 clear)
  let o = 18;
  for (let y = height - 1; y >= 0; y--) {
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * 4;
      out[o++] = rgba[i + 2] ?? 0; // B
      out[o++] = rgba[i + 1] ?? 0; // G
      out[o++] = rgba[i] ?? 0; // R
      out[o++] = rgba[i + 3] ?? 0; // A
    }
  }
  return out;
}

/** Reads back a TGA this script wrote: width, height and RGBA bytes top row first. */
export function decodeTga(bytes: Uint8Array): { width: number; height: number; rgba: Uint8Array } {
  if (bytes[2] !== 2 || bytes[16] !== 32) throw new Error("not an uncompressed 32-bit TGA");
  const width = (bytes[12] ?? 0) | ((bytes[13] ?? 0) << 8);
  const height = (bytes[14] ?? 0) | ((bytes[15] ?? 0) << 8);
  const topLeft = ((bytes[17] ?? 0) & 0x20) !== 0;
  const rgba = new Uint8Array(width * height * 4);
  let o = 18 + (bytes[0] ?? 0);
  for (let row = 0; row < height; row++) {
    const y = topLeft ? row : height - 1 - row;
    for (let x = 0; x < width; x++) {
      const i = (y * width + x) * 4;
      rgba[i + 2] = bytes[o++] ?? 0;
      rgba[i + 1] = bytes[o++] ?? 0;
      rgba[i] = bytes[o++] ?? 0;
      rgba[i + 3] = bytes[o++] ?? 0;
    }
  }
  return { width, height, rgba };
}

// -------------------------------------------------------------------------------------------------
// Our own PNG writer (probe T1): RGBA, 8 bits, filter 0 on every row, zlib from Bun's node:zlib.
// -------------------------------------------------------------------------------------------------
const CRC_TABLE = (() => {
  const table = new Uint32Array(256);
  for (let n = 0; n < 256; n++) {
    let c = n;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    table[n] = c >>> 0;
  }
  return table;
})();

export function crc32(bytes: Uint8Array): number {
  let c = 0xffffffff;
  for (const b of bytes) c = (CRC_TABLE[(c ^ b) & 0xff] ?? 0) ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type: string, data: Uint8Array): Uint8Array {
  const out = new Uint8Array(12 + data.length);
  const view = new DataView(out.buffer);
  view.setUint32(0, data.length);
  for (let i = 0; i < 4; i++) out[4 + i] = type.charCodeAt(i);
  out.set(data, 8);
  view.setUint32(8 + data.length, crc32(out.subarray(4, 8 + data.length)));
  return out;
}

const PNG_SIGNATURE = new Uint8Array([137, 80, 78, 71, 13, 10, 26, 10]);

/** An RGBA PNG (color type 6, 8 bits), top row first; `level` is the zlib level (tests vary it). */
export function encodePng(width: number, height: number, rgba: Uint8Array, level = 9): Uint8Array {
  const ihdr = new Uint8Array(13);
  const view = new DataView(ihdr.buffer);
  view.setUint32(0, width);
  view.setUint32(4, height);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  const raw = new Uint8Array(height * (1 + width * 4));
  for (let y = 0; y < height; y++) {
    raw[y * (1 + width * 4)] = 0; // filter: none
    raw.set(rgba.subarray(y * width * 4, (y + 1) * width * 4), y * (1 + width * 4) + 1);
  }
  const parts = [
    PNG_SIGNATURE,
    chunk("IHDR", ihdr),
    chunk("IDAT", new Uint8Array(deflateSync(raw, { level }))),
    chunk("IEND", new Uint8Array(0)),
  ];
  const out = new Uint8Array(parts.reduce((s, p) => s + p.length, 0));
  let o = 0;
  for (const p of parts) {
    out.set(p, o);
    o += p.length;
  }
  return out;
}

/** Reads back a PNG this script wrote (RGBA, filter 0 only): width, height and RGBA bytes. */
export function decodePng(bytes: Uint8Array): { width: number; height: number; rgba: Uint8Array } {
  for (let i = 0; i < 8; i++) if (bytes[i] !== PNG_SIGNATURE[i]) throw new Error("not a PNG");
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  let o = 8;
  let width = 0;
  let height = 0;
  const idat: Uint8Array[] = [];
  while (o < bytes.length) {
    const length = view.getUint32(o);
    const type = String.fromCharCode(...bytes.subarray(o + 4, o + 8));
    const data = bytes.subarray(o + 8, o + 8 + length);
    if (crc32(bytes.subarray(o + 4, o + 8 + length)) !== view.getUint32(o + 8 + length)) {
      throw new Error(`PNG chunk ${type} has a bad CRC`);
    }
    if (type === "IHDR") {
      width = view.getUint32(o + 8);
      height = view.getUint32(o + 12);
      if (data[8] !== 8 || data[9] !== 6) throw new Error("not an 8-bit RGBA PNG");
    } else if (type === "IDAT") idat.push(data);
    o += 12 + length;
  }
  const joined = new Uint8Array(idat.reduce((s, d) => s + d.length, 0));
  let j = 0;
  for (const d of idat) {
    joined.set(d, j);
    j += d.length;
  }
  const raw = new Uint8Array(inflateSync(joined));
  const rgba = new Uint8Array(width * height * 4);
  for (let y = 0; y < height; y++) {
    if (raw[y * (1 + width * 4)] !== 0) throw new Error("only PNG filter 0 is read");
    rgba.set(raw.subarray(y * (1 + width * 4) + 1, (y + 1) * (1 + width * 4)), y * width * 4);
  }
  return { width, height, rgba };
}

/** The probe image: 16 by 16, a white disc fading out, on a clear ground. Never registered. */
export function probePixels(): Uint8Array {
  return render({
    name: "probe-png",
    width: 16,
    height: 16,
    kind: "fill",
    target: "media",
    lsm: [],
    alpha: (x, y) => {
      const d = Math.hypot(x - 8, y - 8) / 8;
      return d >= 1 ? 0 : 1 - d * d;
    },
  });
}

// -------------------------------------------------------------------------------------------------
// Seams: a tiling texture's edge columns (and rows) must differ no more than neighbouring columns.
// -------------------------------------------------------------------------------------------------

/** The value the seam check compares: gray for kind bar, alpha for the others. */
export const SEAM_SLACK = 1.5;

function channel(texture: Texture): number {
  return texture.kind === "bar" ? 0 : 3;
}

function columnDiff(rgba: Uint8Array, w: number, h: number, c: number, a: number, b: number) {
  let sum = 0;
  for (let y = 0; y < h; y++)
    sum += Math.abs((rgba[(y * w + a) * 4 + c] ?? 0) - (rgba[(y * w + b) * 4 + c] ?? 0));
  return sum / h;
}

function rowDiff(rgba: Uint8Array, w: number, c: number, a: number, b: number) {
  let sum = 0;
  for (let x = 0; x < w; x++)
    sum += Math.abs((rgba[(a * w + x) * 4 + c] ?? 0) - (rgba[(b * w + x) * 4 + c] ?? 0));
  return sum / w;
}

/**
 * Every seam a tiling texture shows: for each axis it tiles along, the mean difference between
 * its last and first column (or row) must be no larger than the differences between neighbouring
 * columns (rows) inside it: at most SEAM_SLACK times the largest of them, plus one level. The
 * slack lets the wrap pair be the largest by chance (a cell edge can fall there); a real seam in
 * smooth noise is 5 to 25 times larger than the inner differences (research 20).
 */
export function seamProblems(texture: Texture, rgba: Uint8Array = render(texture)): string[] {
  if (!texture.tile) return [];
  const { width: w, height: h } = texture;
  const c = channel(texture);
  const problems: string[] = [];
  const axes = texture.tile === true ? ["x", "y"] : [texture.tile];
  if (axes.includes("x") && w > 1) {
    let inner = 0;
    for (let x = 0; x < w - 1; x++) inner = Math.max(inner, columnDiff(rgba, w, h, c, x, x + 1));
    const edge = columnDiff(rgba, w, h, c, w - 1, 0);
    if (edge > SEAM_SLACK * inner + 1)
      problems.push(`${texture.name}: seam along x (${edge.toFixed(2)} > ${inner.toFixed(2)})`);
  }
  if (axes.includes("y") && h > 1) {
    let inner = 0;
    for (let y = 0; y < h - 1; y++) inner = Math.max(inner, rowDiff(rgba, w, c, y, y + 1));
    const edge = rowDiff(rgba, w, c, h - 1, 0);
    if (edge > SEAM_SLACK * inner + 1)
      problems.push(`${texture.name}: seam along y (${edge.toFixed(2)} > ${inner.toFixed(2)})`);
  }
  return problems;
}

export function fileName(texture: Texture): string {
  return `${texture.name}.tga`;
}

const MANIFEST_HEAD: Record<Target, string[]> = {
  core: [
    "-- The library's own textures (Media/Textures/*.tga), as data.",
    "-- Generated by `bun run textures:build` from scripts/textures.ts. Do not edit: change the script and rebuild.",
    "-- width and height in texels; kind = fill, highlight, shade, mask or bar; slice = nine-slice margin in texels;",
    "-- stroke = an outline's stroke width in texels (rings; since contract 0.8);",
    "-- tile = repeats seamlessly; lsm = the LibSharedMedia types Core/Textures.lua registers it under;",
    "-- ext = the file extension; cell and frames = a flipbook sheet's cell size in texels and frame count.",
    "local _, ns = ...",
    "local VCL = ns.VCL",
    "if not VCL then",
    "    return",
    "end",
    "",
    "ns.TextureManifest = {",
  ],
  media: [
    "-- VaultUI Media's textures (Textures/*.tga), as data. Media.lua hands this table to VCL.Textures.AddPack.",
    "-- Generated by `bun run textures:build` from scripts/textures.ts. Do not edit: change the script and rebuild.",
    "-- width and height in texels; kind = fill, highlight, shade, mask or bar; slice = nine-slice margin in texels;",
    "-- tile = repeats seamlessly; lsm = the LibSharedMedia types Vault Components Lib registers it under;",
    "-- ext = the file extension; cell and frames = a flipbook sheet's cell size in texels and frame count.",
    "local _, ns = ...",
    "",
    "ns.TextureManifest = {",
  ],
};

/** One manifest line (or block, when the line would pass StyLua's 120 columns). */
function manifestEntry(t: Texture): string[] {
  const fields = [`width = ${t.width}`, `height = ${t.height}`, `kind = "${t.kind}"`];
  if (t.slice !== undefined) fields.push(`slice = ${t.slice}`);
  if (t.stroke !== undefined) fields.push(`stroke = ${t.stroke}`);
  if (t.tile) fields.push("tile = true");
  if (t.lsm.length > 0) fields.push(`lsm = { ${t.lsm.map((x) => `"${x}"`).join(", ")} }`);
  if (t.sheet) fields.push(`cell = ${t.sheet.cell}`, `frames = ${t.sheet.frames}`);
  fields.push('ext = "tga"');
  const line = `    ["${t.name}"] = { ${fields.join(", ")} },`;
  if (line.length <= 120) return [line];
  return [`    ["${t.name}"] = {`, ...fields.map((f) => `        ${f},`), "    },"];
}

/** A target's Manifest.lua: one entry per texture, formatted the way StyLua formats it. */
export function manifest(target: Target = "core", textures: readonly Texture[] = TEXTURES): string {
  const lines = [...MANIFEST_HEAD[target]];
  for (const t of texturesFor(target, textures)) lines.push(...manifestEntry(t));
  lines.push("}", "");
  return lines.join("\n");
}

/** Every output file of a target and its bytes. Throws, before drawing, when the plan is over budget. */
export function outputs(
  target: Target = "core",
  textures: readonly Texture[] = TEXTURES,
): Map<string, Uint8Array> {
  const { problems } = plan(target, textures);
  if (problems.length > 0) throw new Error(problems.join("\n"));
  const out = new Map<string, Uint8Array>();
  for (const t of texturesFor(target, textures))
    out.set(fileName(t), encodeTga(t.width, t.height, render(t)));
  out.set(MANIFEST_FILE, new TextEncoder().encode(manifest(target, textures)));
  if (target === "media") out.set(PROBE_PNG, encodePng(16, 16, probePixels()));
  return out;
}

/**
 * The texture files (.tga, .png) in a folder that a target no longer generates: a texture dropped
 * from the list leaves its old file behind otherwise. Other files are not ours to judge.
 */
function leftovers(outDir: string, data: Map<string, Uint8Array>): string[] {
  if (!existsSync(outDir)) return [];
  return readdirSync(outDir)
    .filter((name) => /\.(tga|png)$/i.test(name) && !data.has(name))
    .sort()
    .map((name) => join(outDir, name));
}

/**
 * Writes every texture and the manifest of a target, and removes texture files it no longer
 * generates. Returns the paths written, the total bytes and the paths removed.
 */
export function build(
  target: Target = "core",
  outDir: string = TARGETS[target].dir,
): { files: string[]; bytes: number; removed: string[] } {
  const data = outputs(target);
  mkdirSync(outDir, { recursive: true });
  const files: string[] = [];
  let bytes = 0;
  for (const [name, content] of data) {
    const path = join(outDir, name);
    writeFileSync(path, content);
    files.push(path);
    bytes += content.length;
  }
  const removed = leftovers(outDir, data);
  for (const path of removed) unlinkSync(path);
  return { files, bytes, removed };
}

function sameBytes(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
  return true;
}

/** True when the PNG on disk decodes to the same pixels (deflate output may differ between zlibs). */
function samePng(onDisk: Uint8Array, expected: Uint8Array): boolean {
  try {
    const a = decodePng(onDisk);
    const b = decodePng(expected);
    return a.width === b.width && a.height === b.height && sameBytes(a.rgba, b.rgba);
  } catch {
    return false;
  }
}

/** Every way the files in a target's folder differ from what build would write; empty when current. */
export function check(target: Target = "core", outDir: string = TARGETS[target].dir): string[] {
  const { problems } = plan(target);
  if (problems.length > 0) return problems;
  const problemsOut: string[] = [];
  const expected = outputs(target);
  for (const [name, data] of expected) {
    const path = join(outDir, name);
    if (!existsSync(path))
      problemsOut.push(`textures: ${path} is missing; run bun run textures:build`);
    else {
      const onDisk = new Uint8Array(readFileSync(path));
      const same = name.endsWith(".png") ? samePng(onDisk, data) : sameBytes(onDisk, data);
      if (!same) problemsOut.push(`textures: ${path} is stale; run bun run textures:build`);
    }
  }
  for (const path of leftovers(outDir, expected))
    problemsOut.push(`textures: ${path} is no longer generated; run bun run textures:build`);
  return problemsOut;
}

if (import.meta.main) {
  const [command] = process.argv.slice(2);
  const targets = Object.keys(TARGETS) as Target[];
  switch (command) {
    case "build": {
      for (const target of targets) {
        const { files, bytes, removed } = build(target);
        for (const file of files) console.log(`textures: wrote ${file}`);
        for (const file of removed) console.log(`textures: removed ${file}`);
        console.log(`textures: ${target}: ${files.length} files, ${bytes} bytes`);
      }
      break;
    }
    case "check": {
      const problems = targets.flatMap((target) => check(target));
      for (const problem of problems) console.error(problem);
      if (problems.length > 0) process.exit(1);
      console.log("textures check: OK");
      break;
    }
    default:
      console.error("usage: bun scripts/textures.ts build | check");
      process.exit(1);
  }
}
