#!/usr/bin/env bun
/**
 * The window icon sets VaultUI Media ships (ADR-0090, docs/plan/settings-minimap-icons.md section
 * 3), drawn by code: our own glyphs, built from signed distance functions, nothing traced or
 * sampled from another AddOn's art (ADR-0021, ADR-0051).
 *
 *   bun run iconsets:build    write addons/VaultUI_Media/Icons/mono/ and Icons/color/: every
 *                             layer file at every size, plus each set's Manifest.lua
 *   bun run check:iconsets    fail when a file or a manifest is missing or stale, a file is left
 *                             over, or the plan exceeds the icons budget
 *   bun scripts/icon-sets.ts preview <dir>
 *                             write icon-preview-mono.png and icon-preview-color.png into <dir>:
 *                             every icon at 64 pixels (and its 32-pixel file at 32 and 16) over a
 *                             dark and a light background, the color set composited with its recipe.
 *                             Never shipped
 *
 * Two sets (spec 3.2):
 *   vault-mono   one white layer per icon, the glyph's coverage in alpha; tinted at run time
 *   vault-color  the mono base plus two white layers: `highlight` (a lit rim and a top gloss, light
 *                from the top left) and `shade` (the rim lit from the bottom right). Each icon has a
 *                recipe of VCL.Layer entries, emitted into the manifest: a soft drop shadow from the
 *                base (no extra file), the base with a vertical gradient between two V2 palette
 *                colors, the shade tinted black and the highlight drawn ADD. Every file stays white
 *                (ADR-0029): color lives only in the recipe, so a recipe can follow the theme.
 *
 * Design rules (spec 3.1): a 64-unit design square; every stroke at least 4 units wide, so it stays
 * a screen pixel at 16; a margin of 2.5 units, so filtering never reaches the file's edge. Sizes 32
 * and 64, uncompressed 32-bit TGA through textures.ts's writer, one file per layer per size. The
 * budget is 1.25 MiB for both sets together (VaultUI Media's icons budget, apart from its texture
 * and font budgets); the plan is summed before anything is drawn. Output is deterministic.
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
import { oklchToSrgb, type Rgb } from "./color.ts";
import { encodePng, encodeTga, sdRoundBox, sdSegment, sdStar } from "./textures.ts";

const ROOT = resolve(import.meta.dir, "..");
export const MEDIA_DIR = join(ROOT, "addons", "VaultUI_Media");
export const ICONS_DIR = join(MEDIA_DIR, "Icons");
export const MANIFEST_FILE = "Manifest.lua";
const PALETTE_FILE = join(ROOT, "addons", "VaultComponentsLib", "Palettes", "V2", "Palette.lua");

/** The design square, in units. */
export const UNITS = 64;
/** The empty margin around every glyph, in units. */
export const MARGIN = 2.5;
/** The narrowest stroke, in units. */
export const MIN_STROKE = 4;
/** The pixel sizes of every file, smallest first. */
export const SIZES = [32, 64] as const;
/** VaultUI Media's icons budget: 1.25 MiB for both sets. */
export const BUDGET = 1_310_720;
/** The contract the sets are built for (VCL.IconSets is since contract 0.9). */
export const CONTRACT = "0.9";
/** Supersampling grid per side for the base coverage, and for the lighting layers. */
const SS_BASE = 8;
const SS_LIGHT = 4;

// -------------------------------------------------------------------------------------------------
// Shape helpers, in design units (x right, y down). Distances are negative inside.
// -------------------------------------------------------------------------------------------------
export type Sdf = (x: number, y: number) => number;

const clamp01 = (v: number): number => Math.max(0, Math.min(1, v));
const smoothstep = (e0: number, e1: number, x: number): number => {
  const t = clamp01((x - e0) / (e1 - e0));
  return t * t * (3 - 2 * t);
};
const TAU = Math.PI * 2;
const mod = (a: number, n: number): number => ((a % n) + n) % n;
const rad = (deg: number): number => (deg * Math.PI) / 180;

const circle = (x: number, y: number, cx: number, cy: number, r: number): number =>
  Math.hypot(x - cx, y - cy) - r;
/** A segment with round caps, `w` units wide. */
const capsule = (x: number, y: number, ax: number, ay: number, bx: number, by: number, w: number) =>
  sdSegment(x, y, ax, ay, bx, by) - w / 2;
/** A rounded box: centre, half sizes and corner radius. */
const box = (x: number, y: number, cx: number, cy: number, hw: number, hh: number, r: number) =>
  sdRoundBox(x - cx, y - cy, hw, hh, r);
const union = (...ds: number[]): number => Math.min(...ds);
const cut = (a: number, b: number): number => Math.max(a, -b);
const both = (a: number, b: number): number => Math.max(a, b);

type Point = readonly [number, number];

/** The exact distance to a closed polygon (negative inside). */
export function sdPolygon(x: number, y: number, pts: readonly Point[]): number {
  const first = pts[0] as Point;
  let d = (x - first[0]) ** 2 + (y - first[1]) ** 2;
  let s = 1;
  for (let i = 0, j = pts.length - 1; i < pts.length; j = i, i++) {
    const [px, py] = pts[i] as Point;
    const [qx, qy] = pts[j] as Point;
    const ex = qx - px;
    const ey = qy - py;
    const wx = x - px;
    const wy = y - py;
    const h = clamp01((wx * ex + wy * ey) / (ex * ex + ey * ey));
    const bx = wx - ex * h;
    const by = wy - ey * h;
    d = Math.min(d, bx * bx + by * by);
    const c1 = y >= py;
    const c2 = y < qy;
    const c3 = ex * wy > ey * wx;
    if ((c1 && c2 && c3) || (!c1 && !c2 && !c3)) s = -s;
  }
  return s * Math.sqrt(d);
}

/** A polygon grown by `r` units: its corners become arcs of radius r. */
const poly = (x: number, y: number, pts: readonly Point[], r = 0): number =>
  sdPolygon(x, y, pts) - r;

/** An open polyline with round joins, `w` units wide. */
function polyline(x: number, y: number, pts: readonly Point[], w: number): number {
  let d = Number.POSITIVE_INFINITY;
  for (let i = 1; i < pts.length; i++) {
    const [ax, ay] = pts[i - 1] as Point;
    const [bx, by] = pts[i] as Point;
    d = Math.min(d, sdSegment(x, y, ax, ay, bx, by));
  }
  return d - w / 2;
}

/**
 * An arc of a circle, `w` units wide with round caps, from angle a0 sweeping to a1 (radians, y
 * down, so the sweep runs clockwise on screen).
 */
function arc(
  x: number,
  y: number,
  cx: number,
  cy: number,
  r: number,
  w: number,
  a0: number,
  a1: number,
) {
  const span = mod(a1 - a0, TAU);
  const rel = mod(Math.atan2(y - cy, x - cx) - a0, TAU);
  if (rel <= span) return Math.abs(Math.hypot(x - cx, y - cy) - r) - w / 2;
  const d0 = Math.hypot(x - cx - r * Math.cos(a0), y - cy - r * Math.sin(a0));
  const d1 = Math.hypot(x - cx - r * Math.cos(a1), y - cy - r * Math.sin(a1));
  return Math.min(d0, d1) - w / 2;
}

/** An ellipse (Inigo Quilez's close approximation, exact on the axes). */
function ellipse(x: number, y: number, cx: number, cy: number, rx: number, ry: number): number {
  const px = (x - cx) / rx;
  const py = (y - cy) / ry;
  const k0 = Math.hypot(px, py);
  const k1 = Math.hypot(px / rx, py / ry);
  if (k1 === 0) return -Math.min(rx, ry);
  return (k0 * (k0 - 1)) / k1;
}

/** Rotates the point (x, y) about (cx, cy) by `a` radians and returns it relative to the centre. */
function rotate(x: number, y: number, cx: number, cy: number, a: number): [number, number] {
  const dx = x - cx;
  const dy = y - cy;
  const c = Math.cos(a);
  const s = Math.sin(a);
  return [dx * c - dy * s, dx * s + dy * c];
}

// -------------------------------------------------------------------------------------------------
// The twenty glyphs (spec 3.1). Each is our own shape; the comments say what it draws.
// -------------------------------------------------------------------------------------------------

/** A bust: a round head over a shoulder dome with a flat, rounded base. */
function bust(
  x: number,
  y: number,
  cx: number,
  head: number,
  headR: number,
  top: number,
  base: number,
  half: number,
) {
  const headD = circle(x, y, cx, head, headR);
  const domeR = half + 2;
  const dome = circle(x, y, cx, top + domeR, domeR);
  const body = both(dome, box(x, y, cx, (top + base) / 2, half, (base - top) / 2, 4));
  return union(headD, body);
}

/** One sword from its pommel end to its tip: blade, cross guard, grip and pommel. */
function sword(x: number, y: number, hx: number, hy: number, tx: number, ty: number): number {
  const len = Math.hypot(tx - hx, ty - hy);
  const ux = (tx - hx) / len;
  const uy = (ty - hy) / len;
  const blade = capsule(x, y, hx, hy, tx, ty, 6);
  const guard = capsule(x, y, hx - uy * 9, hy + ux * 9, hx + uy * 9, hy - ux * 9, 5);
  const grip = capsule(x, y, hx, hy, hx - ux * 9, hy - uy * 9, 4.5);
  const pommel = circle(x, y, hx - ux * 12, hy - uy * 12, 4);
  return union(blade, guard, grip, pommel);
}

/** One laurel branch on the left of a wreath (mirror x for the right one). */
function laurel(x: number, y: number): number {
  const cx = 32;
  const cy = 33;
  const r = 20;
  let d = arc(x, y, cx, cy, r, 4.5, rad(102), rad(214));
  for (const deg of [120, 146, 172, 198, 222]) {
    const a = rad(deg);
    const nx = Math.cos(a);
    const ny = Math.sin(a);
    // The tangent toward the top of the wreath (the way the branch grows).
    const tx = -ny;
    const ty = nx;
    let lx = 0.72 * nx + 0.7 * tx;
    let ly = 0.72 * ny + 0.7 * ty;
    const l = Math.hypot(lx, ly);
    lx /= l;
    ly /= l;
    const px = cx + r * nx;
    const py = cy + r * ny;
    d = Math.min(d, capsule(x, y, px, py, px + 7 * lx, py + 7 * ly, 6));
  }
  return d;
}

/** One coin seen from the side: its top face (an ellipse) over its edge band. */
function coin(x: number, y: number, cy: number): number {
  const rx = 22;
  const ry = 8;
  const band = 8.5;
  return union(
    ellipse(x, y, 32, cy, rx, ry),
    ellipse(x, y, 32, cy + band, rx, ry),
    box(x, y, 32, cy + band / 2, rx, band / 2, 0),
  );
}

/** The groove between a coin's top face and its edge band: the front half of the face's rim. */
function coinGroove(x: number, y: number, cy: number): number {
  return both(
    both(Math.abs(ellipse(x, y, 32, cy, 22, 8)) - 1.25, cy + 1 - y),
    Math.abs(x - 32) - 17,
  );
}

const GEAR_TEETH = 6;

export type Glyph = {
  /** The icon's name in both sets: lower-case with hyphens. */
  name: string;
  /** The game window it stands for. */
  window: string;
  sdf: Sdf;
  /** The color set's base gradient, V2 palette names: bottom, then top. */
  colors: readonly [string, string];
};

export const GLYPHS: readonly Glyph[] = [
  {
    name: "character",
    window: "Character",
    // Head and shoulders.
    sdf: (x, y) => bust(x, y, 32, 19.5, 11.5, 35, 56, 22),
    colors: ["azure-45", "azure-70"],
  },
  {
    name: "bags",
    window: "Bags",
    // A drawstring pouch: a round body, a gathered neck, the cord's knot ears and a flared frill.
    sdf: (x, y) => {
      const body = union(
        circle(x, y, 32, 40, 18.5),
        poly(
          x,
          y,
          [
            [24, 30],
            [40, 30],
            [36, 23],
            [28, 23],
          ],
          1,
        ),
      );
      const below = cut(body, capsule(x, y, 10, 21.5, 54, 21.5, 2.5));
      const cord = capsule(x, y, 21, 17.5, 43, 17.5, 5);
      const frill = poly(
        x,
        y,
        [
          [28, 16],
          [36, 16],
          [40.5, 8.5],
          [23.5, 8.5],
        ],
        2,
      );
      return union(below, cord, frill);
    },
    colors: ["chestnut-45", "amber-65"],
  },
  {
    name: "spellbook",
    window: "Spellbook",
    // An open book, its two pages apart at the spine, under a small four-point spark.
    sdf: (x, y) => {
      const spark = sdStar(x - 32, y - 13.5, 8, 4, 0.36) - 2;
      const left = poly(
        x,
        y,
        [
          [8, 30],
          [27, 34],
          [27, 55],
          [8, 51],
        ],
        2.5,
      );
      const right = poly(
        x,
        y,
        [
          [56, 30],
          [37, 34],
          [37, 55],
          [56, 51],
        ],
        2.5,
      );
      return union(spark, left, right);
    },
    colors: ["violet-40", "purple-70"],
  },
  {
    name: "talents",
    window: "Talents",
    // Three nodes joined as a small tree: one at the top, two below, linked through a fork.
    sdf: (x, y) =>
      union(
        circle(x, y, 32, 15, 8),
        circle(x, y, 16, 49, 8),
        circle(x, y, 48, 49, 8),
        capsule(x, y, 32, 15, 32, 33, 5),
        capsule(x, y, 32, 33, 16, 49, 5),
        capsule(x, y, 32, 33, 48, 49, 5),
      ),
    colors: ["forest-45", "lime-70"],
  },
  {
    name: "professions",
    window: "Professions",
    // A hammer on a diagonal: the handle from the bottom left, the head across its top end.
    sdf: (x, y) => {
      const [u, v] = rotate(x, y, 40, 23, -Math.PI / 4);
      const head = sdRoundBox(u, v, 15, 7, 2.5);
      const handle = capsule(x, y, 12, 54, 37, 29, 7);
      return union(head, handle);
    },
    colors: ["pumpkin-45", "pumpkin-70"],
  },
  {
    name: "legacy",
    window: "Legacy (challenges, track)",
    // Two laurel branches with a five-point star between them.
    sdf: (x, y) => {
      const star = sdStar(-(y - 31), x - 32, 10, 5, 0.48) - 2;
      return union(laurel(x, y), laurel(64 - x, y), star);
    },
    colors: ["gold-50", "gold-75"],
  },
  {
    name: "quest-log",
    window: "Quest log",
    // A scroll: a rolled top over a sheet, three written lines and a check cut into it.
    sdf: (x, y) => {
      const roll = capsule(x, y, 10, 10, 54, 10, 8);
      let sheet = box(x, y, 32, 34, 18, 22.5, 3);
      sheet = cut(sheet, capsule(x, y, 21, 22, 43, 22, 3.5));
      sheet = cut(sheet, capsule(x, y, 21, 29.5, 43, 29.5, 3.5));
      sheet = cut(sheet, capsule(x, y, 21, 37, 29, 37, 3.5));
      sheet = cut(
        sheet,
        polyline(
          x,
          y,
          [
            [22.5, 46],
            [27, 50.5],
            [36, 41.5],
          ],
          4,
        ),
      );
      return union(cut(sheet, capsule(x, y, 8, 15, 56, 15, 2)), roll);
    },
    colors: ["amber-55", "wheat-85"],
  },
  {
    name: "world-map",
    window: "World map",
    // A map folded in three panels, the folds cut through.
    sdf: (x, y) => {
      const map = poly(
        x,
        y,
        [
          [9, 16],
          [24.5, 11],
          [39.5, 16],
          [55, 11],
          [55, 48],
          [39.5, 53],
          [24.5, 48],
          [9, 53],
        ],
        2,
      );
      return cut(
        cut(map, capsule(x, y, 24.5, 0, 24.5, 64, 3)),
        capsule(x, y, 39.5, 0, 39.5, 64, 3),
      );
    },
    colors: ["teal-45", "teal-70"],
  },
  {
    name: "guild",
    window: "Guild and communities",
    // A swallowtail banner on a pole, with a round emblem cut out.
    sdf: (x, y) => {
      const pole = union(capsule(x, y, 16, 13, 16, 58, 5), circle(x, y, 16, 8.5, 4.5));
      const banner = poly(
        x,
        y,
        [
          [18, 14],
          [48, 14],
          [48, 45],
          [34.5, 36.5],
          [21, 45],
          [18, 45],
        ],
        2,
      );
      return union(pole, cut(banner, circle(x, y, 34.5, 25, 4.5)));
    },
    colors: ["crimson-45", "scarlet-70"],
  },
  {
    name: "friends",
    window: "Social",
    // Two busts, the one behind cut clear of the one in front.
    sdf: (x, y) => {
      const front = bust(x, y, 40, 23, 9.5, 37, 56, 18);
      const back = bust(x, y, 22, 18, 8.5, 32, 48, 15);
      // The cutter fills the notch between the front head and its shoulders, so no sliver is left.
      const cutter = union(front, capsule(x, y, 40, 23, 40, 40, 16));
      return union(front, cut(back, cutter - 3));
    },
    colors: ["sky-45", "sky-70"],
  },
  {
    name: "group-finder",
    window: "Group finder",
    // A magnifying glass with a small bust inside the lens.
    sdf: (x, y) => {
      const lens = Math.abs(circle(x, y, 27, 27, 16.5)) - 2.5;
      const handle = capsule(x, y, 40.5, 40.5, 53, 53, 8);
      const head = circle(x, y, 27, 22, 5);
      const shoulders = both(circle(x, y, 27, 40.5, 10.5), circle(x, y, 27, 27, 11.5));
      return union(lens, handle, head, shoulders);
    },
    colors: ["cobalt-45", "cobalt-70"],
  },
  {
    name: "collections",
    window: "Collections",
    // Four rounded squares, 2 by 2: three outlined, the bottom right one filled.
    sdf: (x, y) => {
      const outline = (cx: number, cy: number) =>
        Math.abs(box(x, y, cx, cy, 8.25, 8.25, 3.5)) - 2.25;
      return union(
        outline(18.5, 18.5),
        outline(45.5, 18.5),
        outline(18.5, 45.5),
        box(x, y, 45.5, 45.5, 10.5, 10.5, 4.5),
      );
    },
    colors: ["fuchsia-45", "pink-70"],
  },
  {
    name: "reputation",
    window: "Reputation",
    // A shield with an upward chevron cut out.
    sdf: (x, y) => {
      const shield = poly(
        x,
        y,
        [
          [14, 11],
          [50, 11],
          [50, 29],
          [46.5, 39.5],
          [40, 48],
          [32, 54.5],
          [24, 48],
          [17.5, 39.5],
          [14, 29],
        ],
        2.5,
      );
      return cut(
        shield,
        polyline(
          x,
          y,
          [
            [22.5, 38.5],
            [32, 29],
            [41.5, 38.5],
          ],
          5,
        ),
      );
    },
    colors: ["turquoise-45", "turquoise-70"],
  },
  {
    name: "currency",
    window: "Currency",
    // Two coins stacked, seen from the side; a groove parts each face from its edge.
    sdf: (x, y) => {
      const top = 20;
      const bottom = 34;
      const upper = cut(coin(x, y, top), coinGroove(x, y, top));
      const lower = cut(coin(x, y, bottom), union(coin(x, y, top), y - (top + 13)) - 2.5);
      return union(upper, lower);
    },
    colors: ["amber-50", "gold-75"],
  },
  {
    name: "pvp",
    window: "PvP",
    // Two crossed swords, the second cut clear where it passes behind the first.
    sdf: (x, y) => {
      const a = sword(x, y, 20, 44, 52, 12);
      const b = sword(64 - x, y, 20, 44, 52, 12);
      const bladeA = capsule(x, y, 20, 44, 52, 12, 6);
      return union(a, cut(b, bladeA - 2.5));
    },
    colors: ["scarlet-45", "coral-70"],
  },
  {
    name: "calendar",
    window: "Calendar",
    // A page with a solid header, two binder rings and a 3 by 2 dot grid.
    sdf: (x, y) => {
      const rings = union(
        capsule(x, y, 21.5, 8.5, 21.5, 16, 5),
        capsule(x, y, 42.5, 8.5, 42.5, 16, 5),
      );
      let page = box(x, y, 32, 36, 23, 20.5, 5);
      page = cut(page, box(x, y, 32, 38.5, 18.5, 13.5, 2));
      page = cut(page, rings - 2.5);
      let dots = Number.POSITIVE_INFINITY;
      for (const cy of [32, 44])
        for (const cx of [21.5, 32, 42.5]) dots = Math.min(dots, circle(x, y, cx, cy, 3));
      return union(page, rings, dots);
    },
    colors: ["coral-45", "strawberry-70"],
  },
  {
    name: "settings",
    window: "Options",
    // A six-tooth gear with a round hole.
    sdf: (x, y) => {
      const dx = x - 32;
      const dy = y - 32;
      const sector = TAU / GEAR_TEETH;
      const a = mod(Math.atan2(dy, dx) + sector / 2, sector) - sector / 2;
      const r = Math.hypot(dx, dy);
      const tooth = sdRoundBox(r * Math.cos(a) - 21, r * Math.sin(a), 5, 4.75, 2);
      return cut(union(circle(x, y, 32, 32, 18), tooth), circle(x, y, 32, 32, 7.5));
    },
    colors: ["slate-45", "slate-75"],
  },
  {
    name: "game-menu",
    window: "Game menu",
    // Three lines.
    sdf: (x, y) =>
      union(
        capsule(x, y, 14, 17, 50, 17, 7.5),
        capsule(x, y, 14, 32, 50, 32, 7.5),
        capsule(x, y, 14, 47, 50, 47, 7.5),
      ),
    colors: ["gray-45", "gray-75"],
  },
  {
    name: "shop",
    window: "Shop",
    // A price tag on a diagonal, its point to the top left, with a round hole.
    sdf: (x, y) => {
      const [u, v] = rotate(x, y, 33.5, 33.5, -Math.PI / 4);
      const tag = poly(
        u,
        v,
        [
          [-21, 0],
          [-10, -11.5],
          [21, -11.5],
          [21, 11.5],
          [-10, 11.5],
        ],
        3,
      );
      return cut(tag, circle(u, v, -9.5, 0, 4));
    },
    colors: ["rose-45", "pink-70"],
  },
  {
    name: "help",
    window: "Customer support",
    // A question mark cut out of a disc.
    sdf: (x, y) => {
      const hook = arc(x, y, 32, 24, 8, 5, rad(160), rad(405));
      const stem = polyline(
        x,
        y,
        [
          [32 + 8 * Math.cos(rad(45)), 24 + 8 * Math.sin(rad(45))],
          [32, 35],
          [32, 37.5],
        ],
        5,
      );
      const dot = circle(x, y, 32, 47, 3);
      return cut(circle(x, y, 32, 32, 28.5), union(hook, stem, dot));
    },
    colors: ["sapphire-45", "sky-70"],
  },
];

// -------------------------------------------------------------------------------------------------
// The sets, their files and recipes.
// -------------------------------------------------------------------------------------------------
export type Layer = "base" | "highlight" | "shade";
export type SetStyle = "mono" | "color";

export type IconSet = {
  id: string;
  name: string;
  style: SetStyle;
  /** The folder under Icons/ that holds its manifest and the files it writes. */
  dir: "mono" | "color";
  /** The layers each icon of the set draws with. */
  layers: readonly Layer[];
  /** The layers whose files this set writes (the color set's base is the mono file). */
  writes: readonly Layer[];
};

export const SETS: readonly IconSet[] = [
  {
    id: "vault-mono",
    name: "Vault Mono",
    style: "mono",
    dir: "mono",
    layers: ["base"],
    writes: ["base"],
  },
  {
    id: "vault-color",
    name: "Vault Color",
    style: "color",
    dir: "color",
    layers: ["base", "highlight", "shade"],
    writes: ["highlight", "shade"],
  },
];

/** A layer's file stem relative to the Icons folder, with "/" separators ("mono/bags"). */
export function stem(glyph: Pick<Glyph, "name">, layer: Layer): string {
  return layer === "base" ? `mono/${glyph.name}` : `color/${glyph.name}-${layer}`;
}

/** A file name relative to the Icons folder ("color/bags-highlight-32.tga"). */
export function filePath(glyph: Pick<Glyph, "name">, layer: Layer, size: number): string {
  return `${stem(glyph, layer)}-${size}.tga`;
}

/** The TGA size of one file: 18 + 4 x w x h. */
export const fileBytes = (size: number): number => 18 + 4 * size * size;

/** One file to write: its path under Icons/, glyph, layer and size. */
export type PlannedFile = { path: string; glyph: Glyph; layer: Layer; size: number };

export function plannedFiles(glyphs: readonly Glyph[] = GLYPHS): PlannedFile[] {
  const out: PlannedFile[] = [];
  for (const set of SETS)
    for (const glyph of glyphs)
      for (const layer of set.writes)
        for (const size of SIZES)
          out.push({ path: filePath(glyph, layer, size), glyph, layer, size });
  return out;
}

/** The planning check: sums every file's size before drawing; a problem when over the budget. */
export function plan(
  glyphs: readonly Glyph[] = GLYPHS,
  budget = BUDGET,
): { count: number; bytes: number; budget: number; problems: string[] } {
  const files = plannedFiles(glyphs);
  const bytes = files.reduce((sum, f) => sum + fileBytes(f.size), 0);
  const problems =
    bytes > budget
      ? [
          `iconsets: the plan is ${bytes} bytes, over the icons budget of ${budget}; nothing was drawn`,
        ]
      : [];
  return { count: files.length, bytes, budget, problems };
}

/** The recipe's fixed parts: the same light for every icon, so the set reads as one family. */
export const RECIPE = {
  shadow: { color: "black", alpha: 0.32, inset: [0.5, 2, -1.5, -3.5] as const },
  shade: { color: "black", alpha: 0.4 },
  highlight: { blend: "ADD", alpha: 0.5 },
} as const;

/** One recipe entry: a VCL.Layer whose `texture` names one of the icon's layers. */
export type RecipeLayer = {
  key: string;
  texture: Layer;
  blend?: "BLEND" | "ADD";
  color?: string;
  gradient?: { orientation: "VERTICAL"; from: string; to: string };
  alpha?: number;
  inset?: readonly number[];
};

/** The color set's recipe for one icon, bottom layer first. */
export function recipe(glyph: Glyph): RecipeLayer[] {
  const [from, to] = glyph.colors;
  return [
    {
      key: "shadow",
      texture: "base",
      color: RECIPE.shadow.color,
      alpha: RECIPE.shadow.alpha,
      inset: RECIPE.shadow.inset,
    },
    { key: "base", texture: "base", gradient: { orientation: "VERTICAL", from, to } },
    { key: "shade", texture: "shade", color: RECIPE.shade.color, alpha: RECIPE.shade.alpha },
    {
      key: "highlight",
      texture: "highlight",
      blend: RECIPE.highlight.blend,
      alpha: RECIPE.highlight.alpha,
    },
  ];
}

// -------------------------------------------------------------------------------------------------
// Rendering. Every layer is white RGB with its strength in alpha.
// -------------------------------------------------------------------------------------------------

/** The light comes from the top left: the direction toward it, in design space (y down). */
const LIGHT: Point = (() => {
  const l = Math.hypot(-0.62, -0.78);
  return [-0.62 / l, -0.78 / l] as const;
})();
/** How far in from the edge the lit and shaded rims reach, in units. */
const RIM = 3.25;

/** The glyph's bounding box in units, from a 0.5-unit scan: top, bottom, left, right. */
export function bounds(sdf: Sdf): { top: number; bottom: number; left: number; right: number } {
  let top = UNITS;
  let bottom = 0;
  let left = UNITS;
  let right = 0;
  for (let y = 0.25; y < UNITS; y += 0.5) {
    for (let x = 0.25; x < UNITS; x += 0.5) {
      if (sdf(x, y) < 0) {
        top = Math.min(top, y);
        bottom = Math.max(bottom, y);
        left = Math.min(left, x);
        right = Math.max(right, x);
      }
    }
  }
  return { top, bottom, left, right };
}

/** The outward unit normal of the shape at a point (from the distance field's gradient). */
function normal(sdf: Sdf, x: number, y: number): Point {
  const e = 0.35;
  const gx = sdf(x + e, y) - sdf(x - e, y);
  const gy = sdf(x, y + e) - sdf(x, y - e);
  const l = Math.hypot(gx, gy);
  return l === 0 ? [0, 0] : [gx / l, gy / l];
}

type Light = (x: number, y: number, d: number) => number;

/** The highlight's strength at an inside point: the rim facing the light, and a soft top gloss. */
function highlightAt(sdf: Sdf, top: number, height: number): Light {
  return (x, y, d) => {
    const [nx, ny] = normal(sdf, x, y);
    const facing = Math.max(0, nx * (LIGHT[0] as number) + ny * (LIGHT[1] as number));
    const rim = (1 - smoothstep(0, RIM, -d)) * facing ** 0.8;
    const gloss = 0.3 * (1 - smoothstep(top, top + 0.5 * height, y));
    return clamp01(Math.max(rim, gloss));
  };
}

/** The shade's strength at an inside point: the rim facing away from the light, and the bottom. */
function shadeAt(sdf: Sdf, top: number, height: number): Light {
  return (x, y, d) => {
    const [nx, ny] = normal(sdf, x, y);
    const away = Math.max(0, -(nx * (LIGHT[0] as number) + ny * (LIGHT[1] as number)));
    const rim = (1 - smoothstep(0, RIM, -d)) * away ** 0.8;
    const low = 0.5 * smoothstep(top + 0.45 * height, top + height, y);
    return clamp01(Math.max(rim, low));
  };
}

/**
 * A layer's pixels at `size`: straight RGBA, white RGB, top row first. The base is the glyph's
 * coverage; the lighting layers are their strength times coverage, so they never reach past the
 * base.
 */
export function render(glyph: Glyph, layer: Layer, size: number): Uint8Array {
  const sdf = glyph.sdf;
  const scale = UNITS / size;
  const out = new Uint8Array(size * size * 4);
  let light: Light | undefined;
  if (layer !== "base") {
    const b = bounds(sdf);
    const height = b.bottom - b.top;
    light = layer === "highlight" ? highlightAt(sdf, b.top, height) : shadeAt(sdf, b.top, height);
  }
  const ss = layer === "base" ? SS_BASE : SS_LIGHT;
  const base = layer === "base" ? undefined : render(glyph, "base", size);
  for (let py = 0; py < size; py++) {
    for (let px = 0; px < size; px++) {
      let sum = 0;
      for (let j = 0; j < ss; j++) {
        for (let i = 0; i < ss; i++) {
          const x = (px + (i + 0.5) / ss) * scale;
          const y = (py + (j + 0.5) / ss) * scale;
          const d = sdf(x, y);
          if (d < 0) sum += light ? light(x, y, d) : 1;
        }
      }
      const o = (py * size + px) * 4;
      out[o] = 255;
      out[o + 1] = 255;
      out[o + 2] = 255;
      // A lighting layer never reaches past the base (the grids differ at the edges).
      const alpha = Math.round((sum * 255) / (ss * ss));
      out[o + 3] = base ? Math.min(alpha, base[o + 3] ?? 0) : alpha;
    }
  }
  return out;
}

/**
 * The stroke check: every inside point (on a 1-unit grid) lies in a disc of radius MIN_STROKE / 2
 * that is wholly inside the glyph, give or take `slack` units. Returns the points that fail.
 */
export function thinPoints(glyph: Glyph, slack = 0.3): Point[] {
  const sdf = glyph.sdf;
  const r = MIN_STROKE / 2;
  const fails: Point[] = [];
  const offsets: Point[] = [];
  for (let dy = -r; dy <= r; dy += 0.25)
    for (let dx = -r; dx <= r; dx += 0.25)
      if (Math.hypot(dx, dy) <= r + 1e-9) offsets.push([dx, dy]);
  for (let y = 0.5; y < UNITS; y += 1) {
    for (let x = 0.5; x < UNITS; x += 1) {
      if (sdf(x, y) >= -0.25) continue; // edge points are judged by their inner neighbours
      let ok = false;
      for (const [dx, dy] of offsets) {
        if (sdf(x + dx, y + dy) <= -(r - slack)) {
          ok = true;
          break;
        }
      }
      if (!ok) fails.push([x, y]);
    }
  }
  return fails;
}

// -------------------------------------------------------------------------------------------------
// Manifests, written the way StyLua formats them.
// -------------------------------------------------------------------------------------------------
const luaPath = (s: string): string => s.replaceAll("/", "\\\\");
const num = (n: number): string => String(n);

function recipeLua(entry: RecipeLayer, indent: string): string[] {
  const fields: string[] = [`key = "${entry.key}"`, `texture = "${entry.texture}"`];
  if (entry.blend) fields.push(`blend = "${entry.blend}"`);
  if (entry.color) fields.push(`color = "${entry.color}"`);
  if (entry.gradient)
    fields.push(
      `gradient = { orientation = "${entry.gradient.orientation}", from = "${entry.gradient.from}", to = "${entry.gradient.to}" }`,
    );
  if (entry.alpha !== undefined) fields.push(`alpha = ${num(entry.alpha)}`);
  if (entry.inset) fields.push(`inset = { ${entry.inset.map(num).join(", ")} }`);
  const line = `${indent}{ ${fields.join(", ")} },`;
  if (line.length <= 120) return [line];
  return [`${indent}{`, ...fields.map((f) => `${indent}    ${f},`), `${indent}},`];
}

const HEAD = [
  "-- Generated by `bun run iconsets:build` from scripts/icon-sets.ts. Do not edit: change the script and rebuild.",
  "-- sizes = the pixel size of every file; ext = the file extension. icons[name].layers maps a layer to its",
  '-- file stem under the Icons folder: the file is "<stem>-<size>.<ext>". recipe (color sets) is the VCL.Layer',
  "-- list the icon is drawn with, bottom first; each texture names one of its layers, and insets are in the",
  "-- icon's 64-unit design square. Media.lua hands the table to VCL.IconSets.Add.",
  "local _, ns = ...",
  "",
  "ns.IconSets = ns.IconSets or {}",
];

/** A set's Manifest.lua. */
export function manifest(set: IconSet, glyphs: readonly Glyph[] = GLYPHS): string {
  const title =
    set.style === "mono"
      ? "-- VaultUI Media's mono icon set (Icons/mono/*.tga), as data: one white layer per icon, tinted at run time."
      : "-- VaultUI Media's color icon set (Icons/color/*.tga plus the mono base), as data: white layers and a recipe.";
  const lines = [
    title,
    ...HEAD,
    `ns.IconSets.${set.dir} = {`,
    `    id = "${set.id}",`,
    `    name = "${set.name}",`,
    `    style = "${set.style}",`,
    `    sizes = { ${SIZES.join(", ")} },`,
    '    ext = "tga",',
    "    icons = {",
  ];
  const sorted = [...glyphs].sort((a, b) => (a.name < b.name ? -1 : a.name > b.name ? 1 : 0));
  for (const glyph of sorted) {
    const layers = set.layers.map((layer) => `${layer} = "${luaPath(stem(glyph, layer))}"`);
    const one = `        ["${glyph.name}"] = { layers = { ${layers.join(", ")} } },`;
    if (set.style === "mono" && one.length <= 120) {
      lines.push(one);
      continue;
    }
    lines.push(`        ["${glyph.name}"] = {`);
    const layerLine = `            layers = { ${layers.join(", ")} },`;
    if (layerLine.length <= 120) lines.push(layerLine);
    else
      lines.push(
        "            layers = {",
        ...layers.map((l) => `                ${l},`),
        "            },",
      );
    if (set.style === "color") {
      lines.push("            recipe = {");
      for (const entry of recipe(glyph)) lines.push(...recipeLua(entry, "                "));
      lines.push("            },");
    }
    lines.push("        },");
  }
  lines.push("    },", "}", "");
  return lines.join("\n");
}

// -------------------------------------------------------------------------------------------------
// Build and check.
// -------------------------------------------------------------------------------------------------

/** Every output under Icons/ (path with "/" separators) and its bytes. Throws when over budget. */
let cached: Map<string, Uint8Array> | undefined;

export function outputs(glyphs: readonly Glyph[] = GLYPHS): Map<string, Uint8Array> {
  const { problems } = plan(glyphs);
  if (problems.length > 0) throw new Error(problems.join("\n"));
  // The script's own glyphs never change while it runs: draw them once per process.
  if (glyphs === GLYPHS && cached) return cached;
  const out = new Map<string, Uint8Array>();
  for (const f of plannedFiles(glyphs))
    out.set(f.path, encodeTga(f.size, f.size, render(f.glyph, f.layer, f.size)));
  for (const set of SETS)
    out.set(`${set.dir}/${MANIFEST_FILE}`, new TextEncoder().encode(manifest(set, glyphs)));
  if (glyphs === GLYPHS) cached = out;
  return out;
}

/** Image files (.tga, .png) in the set folders that the script no longer writes. */
function leftovers(dir: string, data: Map<string, Uint8Array>): string[] {
  const out: string[] = [];
  for (const set of SETS) {
    const folder = join(dir, set.dir);
    if (!existsSync(folder)) continue;
    for (const name of readdirSync(folder).sort())
      if (/\.(tga|png)$/i.test(name) && !data.has(`${set.dir}/${name}`))
        out.push(join(folder, name));
  }
  return out;
}

/** Writes every file and manifest; removes image files no longer written. */
export function build(dir: string = ICONS_DIR): {
  files: string[];
  bytes: number;
  removed: string[];
} {
  const data = outputs();
  const files: string[] = [];
  let bytes = 0;
  for (const [path, content] of data) {
    const full = join(dir, path);
    mkdirSync(join(full, ".."), { recursive: true });
    writeFileSync(full, content);
    files.push(full);
    if (path.endsWith(".tga")) bytes += content.length;
  }
  const removed = leftovers(dir, data);
  for (const path of removed) unlinkSync(path);
  return { files, bytes, removed };
}

function sameBytes(a: Uint8Array, b: Uint8Array): boolean {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false;
  return true;
}

/** Every way the Icons folder differs from what build would write; empty when current. */
export function check(dir: string = ICONS_DIR): string[] {
  const { problems } = plan();
  if (problems.length > 0) return problems;
  const out: string[] = [];
  const expected = outputs();
  for (const [path, data] of expected) {
    const full = join(dir, path);
    if (!existsSync(full)) out.push(`iconsets: ${full} is missing; run bun run iconsets:build`);
    else if (!sameBytes(new Uint8Array(readFileSync(full)), data))
      out.push(`iconsets: ${full} is stale; run bun run iconsets:build`);
  }
  for (const path of leftovers(dir, expected))
    out.push(`iconsets: ${path} is no longer generated; run bun run iconsets:build`);
  return out;
}

// -------------------------------------------------------------------------------------------------
// Previews for the owner (never shipped): the files composited the way the game blends them.
// -------------------------------------------------------------------------------------------------

/** The V2 palette's colors in sRGB, read from the generated Palette.lua. */
export function paletteColors(file = PALETTE_FILE): Map<string, Rgb> {
  const text = readFileSync(file, "utf8");
  const out = new Map<string, Rgb>();
  const re = /^\s+\[?"?([a-z]+(?:-\d\d)?)"?\]? = \{ ([\d.]+), ([\d.]+), ([\d.]+) \},$/gm;
  for (const m of text.matchAll(re)) {
    const [, name, l, c, h] = m;
    if (name && !out.has(name)) out.set(name, oklchToSrgb(Number(l), Number(c), Number(h)));
  }
  return out;
}

type Image = { w: number; h: number; px: Float64Array }; // RGB 0..1

function newImage(w: number, h: number, bg: Rgb): Image {
  const px = new Float64Array(w * h * 3);
  for (let i = 0; i < w * h; i++) px.set(bg, i * 3);
  return { w, h, px };
}

/** Bilinear sample of a layer's alpha at texel coordinates (u, v), CLAMP outside. */
function sampleAlpha(rgba: Uint8Array, size: number, u: number, v: number): number {
  const x = u - 0.5;
  const y = v - 0.5;
  const x0 = Math.floor(x);
  const y0 = Math.floor(y);
  const fx = x - x0;
  const fy = y - y0;
  const at = (xx: number, yy: number): number => {
    const cx = Math.max(0, Math.min(size - 1, xx));
    const cy = Math.max(0, Math.min(size - 1, yy));
    return (rgba[(cy * size + cx) * 4 + 3] ?? 0) / 255;
  };
  return (
    at(x0, y0) * (1 - fx) * (1 - fy) +
    at(x0 + 1, y0) * fx * (1 - fy) +
    at(x0, y0 + 1) * (1 - fx) * fy +
    at(x0 + 1, y0 + 1) * fx * fy
  );
}

/**
 * Draws one layer file into `img` at (ox, oy), `size` pixels square, the layer's insets applied
 * (design units scaled to the drawn size), blended as the game blends it.
 */
function drawLayer(
  img: Image,
  ox: number,
  oy: number,
  drawn: number,
  file: Uint8Array,
  fileSize: number,
  tint: (v: number) => Rgb,
  alpha: number,
  blend: "BLEND" | "ADD",
  inset: readonly number[] = [0, 0, 0, 0],
): void {
  const k = drawn / UNITS;
  const l = ox + (inset[0] ?? 0) * k;
  const t = oy + (inset[1] ?? 0) * k;
  const r = ox + drawn - (inset[2] ?? 0) * k;
  const b = oy + drawn - (inset[3] ?? 0) * k;
  for (let y = Math.max(0, Math.floor(t)); y < Math.min(img.h, Math.ceil(b)); y++) {
    for (let x = Math.max(0, Math.floor(l)); x < Math.min(img.w, Math.ceil(r)); x++) {
      const u = ((x + 0.5 - l) / (r - l)) * fileSize;
      const v = ((y + 0.5 - t) / (b - t)) * fileSize;
      if (u < 0 || v < 0 || u > fileSize || v > fileSize) continue;
      const a = sampleAlpha(file, fileSize, u, v) * alpha;
      if (a <= 0) continue;
      const c = tint(v / fileSize);
      const o = (y * img.w + x) * 3;
      for (let ch = 0; ch < 3; ch++) {
        const dst = img.px[o + ch] ?? 0;
        const src = c[ch] ?? 0;
        img.px[o + ch] = blend === "ADD" ? Math.min(1, dst + src * a) : dst * (1 - a) + src * a;
      }
    }
  }
}

function toPng(img: Image): Uint8Array {
  const rgba = new Uint8Array(img.w * img.h * 4);
  for (let i = 0; i < img.w * img.h; i++) {
    for (let ch = 0; ch < 3; ch++)
      rgba[i * 4 + ch] = Math.round(clamp01(img.px[i * 3 + ch] ?? 0) * 255);
    rgba[i * 4 + 3] = 255;
  }
  return encodePng(img.w, img.h, rgba);
}

/** Writes icon-preview-mono.png and icon-preview-color.png into `dir`. Returns their paths. */
export function preview(dir: string): string[] {
  const palette = paletteColors();
  const color = (name: string): Rgb => {
    const c = palette.get(name);
    if (!c) throw new Error(`iconsets: no V2 color ${name}`);
    return c;
  };
  const files = new Map<string, Uint8Array>();
  for (const glyph of GLYPHS)
    for (const layer of ["base", "highlight", "shade"] as const)
      for (const size of SIZES)
        files.set(`${glyph.name}/${layer}/${size}`, render(glyph, layer, size));
  const file = (g: Glyph, layer: Layer, size: number): Uint8Array =>
    files.get(`${g.name}/${layer}/${size}`) as Uint8Array;
  const backgrounds: { bg: Rgb; tint: Rgb }[] = [
    { bg: color("neutral-10"), tint: color("neutral-95") },
    { bg: color("neutral-95"), tint: color("neutral-15") },
  ];
  const cols = 5;
  const cell = 112;
  const panelW = cols * cell;
  const rows = Math.ceil(GLYPHS.length / cols);
  const out: string[] = [];
  for (const style of ["mono", "color"] as const) {
    const img = newImage(panelW * 2, rows * cell, [0, 0, 0]);
    backgrounds.forEach(({ bg, tint }, p) => {
      for (let y = 0; y < img.h; y++)
        for (let x = p * panelW; x < (p + 1) * panelW; x++) img.px.set(bg, (y * img.w + x) * 3);
      GLYPHS.forEach((glyph, i) => {
        const cx = p * panelW + (i % cols) * cell;
        const cy = Math.floor(i / cols) * cell;
        // 64 at the top; below it the 32-pixel file at 32 and at 16.
        const spots: [number, number, number, number][] = [
          [cx + 24, cy + 8, 64, 64],
          [cx + 20, cy + 76, 32, 32],
          [cx + 68, cy + 84, 16, 32],
        ];
        for (const [x, y, drawn, size] of spots) {
          if (style === "mono") {
            drawLayer(img, x, y, drawn, file(glyph, "base", size), size, () => tint, 1, "BLEND");
            continue;
          }
          const [from, to] = glyph.colors;
          const bottom = color(from);
          const top = color(to);
          for (const entry of recipe(glyph)) {
            const tintFn =
              entry.gradient !== undefined
                ? (v: number): Rgb =>
                    [0, 1, 2].map((c) => (top[c] ?? 0) * (1 - v) + (bottom[c] ?? 0) * v) as Rgb
                : (): Rgb => (entry.color === "black" ? [0, 0, 0] : [1, 1, 1]);
            drawLayer(
              img,
              x,
              y,
              drawn,
              file(glyph, entry.texture, size),
              size,
              tintFn,
              entry.alpha ?? 1,
              entry.blend ?? "BLEND",
              entry.inset,
            );
          }
        }
      });
    });
    const path = join(dir, `icon-preview-${style}.png`);
    writeFileSync(path, toPng(img));
    out.push(path);
  }
  return out;
}

if (import.meta.main) {
  const [command, arg] = process.argv.slice(2);
  switch (command) {
    case "build": {
      const { files, bytes, removed } = build();
      for (const file of removed) console.log(`iconsets: removed ${file}`);
      console.log(
        `iconsets: wrote ${files.length} files, ${bytes} bytes of icons (budget ${BUDGET})`,
      );
      break;
    }
    case "check": {
      const problems = check();
      for (const problem of problems) console.error(problem);
      if (problems.length > 0) process.exit(1);
      console.log("iconsets check: OK");
      break;
    }
    case "preview": {
      if (!arg) {
        console.error("usage: bun scripts/icon-sets.ts preview <dir>");
        process.exit(1);
      }
      for (const path of preview(arg)) console.log(`iconsets: wrote ${path}`);
      break;
    }
    default:
      console.error("usage: bun scripts/icon-sets.ts build | check | preview <dir>");
      process.exit(1);
  }
}
