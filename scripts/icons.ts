#!/usr/bin/env bun
/**
 * The AddOn-list icons (".toc ## IconTexture") of all four AddOns, drawn by code (our own work,
 * ADR-0021; Lightning Bug's bug shape is the owner's Media/bug.png from the !BugVault prototype).
 * Each is a 32 by 32 RGBA PNG: a dark disc with a colored ring and one glyph in the ring's color,
 * transparent outside the disc.
 *
 *   bun scripts/icons.ts build    write addons/<AddOn>/Media/icon.png
 *   bun scripts/icons.ts check    fail when an icon is missing or stale
 *
 * Why 32 pixels and these proportions (ADR-0053): the AddOn list draws the icon at about 16
 * pixels. The game shrinks a texture with bilinear filtering, which reads only 2 by 2 texels per
 * screen pixel, so a 64-pixel icon shown at 16 skips three texels in four and the ring breaks into
 * jagged steps. At 32 pixels each screen pixel averages its whole 2 by 2 block. Shapes are drawn
 * in a 64-unit design space (one unit is half an output pixel, a quarter of a screen pixel at 16),
 * and every stroke is at least 4 units wide, so it stays one screen pixel. The disc leaves a margin
 * of 2.5 units, so filtering never reaches the texture's edge, where the clamp cut the old ring.
 *
 * Colors come from the V2 palette (OKLCH, the same values as Palettes/V2/Palette.lua): the disc is
 * neutral-10, VaultUI's ring and glyph azure-65 (the primary slot), VaultComponentsLib's purple-65
 * (the highlight slot), VaultUI_Media's teal-65. Lightning Bug keeps its prototype's green and dark
 * disc. Edges are anti-aliased by supersampling each pixel on an 8 by 8 grid. The output is
 * deterministic: the same script writes the same bytes on every machine.
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { deflateSync, inflateSync } from "node:zlib";
import { oklchToSrgb, type Rgb, toByte } from "./color.ts";

const ROOT = resolve(import.meta.dir, "..");
/** The PNG's width and height in pixels. */
export const SIZE = 32;
/** The design space: shapes are drawn in units of a 64 by 64 square. */
const UNITS = 64;
const SCALE = UNITS / SIZE;
const SS = 8;
const C = UNITS / 2;
/** The disc's outer radius and the ring's width, in design units. */
export const DISC = 29.5;
const RING = 4.5;

export const DISC_COLOR: Rgb = oklchToSrgb(0.192, 0.002, 286); // neutral-10
export const AZURE: Rgb = oklchToSrgb(0.666, 0.164, 259.2); // azure-65
export const PURPLE: Rgb = oklchToSrgb(0.623, 0.197, 298.1); // purple-65
export const TEAL: Rgb = oklchToSrgb(0.834, 0.107, 203.6); // teal-65
/** Lightning Bug's prototype colors: the green ring and bug, and the green-black disc. */
const rgb = (r: number, g: number, b: number): Rgb => [r / 255, g / 255, b / 255];
export const BUG_GREEN: Rgb = rgb(156, 204, 101);
const BUG_DISC: Rgb = rgb(24, 27, 22);
const BUG_LIGHT: Rgb = rgb(255, 236, 120);

type Point = [number, number];

/** Distance from p to the segment a-b. */
function segment(p: Point, a: Point, b: Point): number {
  const dx = b[0] - a[0];
  const dy = b[1] - a[1];
  const t = Math.max(
    0,
    Math.min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)),
  );
  return Math.hypot(p[0] - a[0] - t * dx, p[1] - a[1] - t * dy);
}

/** Distance from p to an open polyline. */
function polyline(p: Point, points: readonly Point[]): number {
  let d = Number.POSITIVE_INFINITY;
  for (let i = 1; i < points.length; i++)
    d = Math.min(d, segment(p, points[i - 1] as Point, points[i] as Point));
  return d;
}

const mix = (a: Rgb, b: Rgb, t: number): Rgb => [
  a[0] + (b[0] - a[0]) * t,
  a[1] + (b[1] - a[1]) * t,
  a[2] + (b[2] - a[2]) * t,
];
const smooth = (t: number): number => {
  const x = Math.max(0, Math.min(1, t));
  return x * x * (3 - 2 * x);
};

/** A glyph paints a point inside the ring: the accent, the disc, or anything between. */
type Glyph = (p: Point) => Rgb;
const solid =
  (accent: Rgb, disc: Rgb, hit: (p: Point) => boolean): Glyph =>
  (p) =>
    hit(p) ? accent : disc;

/**
 * VaultComponentsLib: a stack of components, as two layers seen from above: a filled diamond on
 * top and one chevron stroke under it, 5 units wide. Two layers, not three, so the gap between
 * them stays a full screen pixel at 16 pixels.
 */
const STACK = (p: Point): boolean => {
  const [x, y] = p;
  const w = 16;
  const h = 8.5;
  const top = 23;
  if (Math.abs(x - C) / w + Math.abs(y - top) / h <= 1) return true;
  const chevron: Point[] = [
    [C - w, top + 12],
    [C, top + 12 + h],
    [C + w, top + 12],
  ];
  return polyline(p, chevron) <= 2.6;
};

/**
 * VaultUI: a vault door's spoke handle seen from the front. A solid hub, and three spokes at 120
 * degrees (one pointing up), each ending in a round knob, with a clear gap to the ring.
 */
const HANDLE = (p: Point): boolean => {
  if (Math.hypot(p[0] - C, p[1] - C) <= 6.5) return true; // the hub
  for (const deg of [-90, 30, 150]) {
    const a = (deg * Math.PI) / 180;
    const knob: Point = [C + Math.cos(a) * 15.5, C + Math.sin(a) * 15.5];
    if (segment(p, [C, C], knob) <= 2.3) return true;
    if (Math.hypot(p[0] - knob[0], p[1] - knob[1]) <= 5) return true;
  }
  return false;
};

/**
 * VaultUI_Media: three bar strips of different lengths (the fonts, textures and bars it ships),
 * each a rounded bar, left-aligned like a status bar at different fill levels.
 */
const STRIPS = (p: Point): boolean => {
  const left = C - 13.5;
  const half = 3.4;
  for (const [y, length] of [
    [21, 27],
    [32, 18],
    [43, 23],
  ] as const) {
    if (segment(p, [left, y], [left + length, y]) <= half) return true;
  }
  return false;
};

/** RGBA bytes of an 8-bit RGBA, non-interlaced PNG (enough for our own Media files). */
export function decodePng(bytes: Uint8Array): { width: number; height: number; rgba: Uint8Array } {
  const buf = Buffer.from(bytes);
  let offset = 8;
  let width = 0;
  let height = 0;
  const idat: Buffer[] = [];
  while (offset < buf.length) {
    const length = buf.readUInt32BE(offset);
    const type = buf.toString("latin1", offset + 4, offset + 8);
    const data = buf.subarray(offset + 8, offset + 8 + length);
    if (type === "IHDR") {
      width = data.readUInt32BE(0);
      height = data.readUInt32BE(4);
      if (data[8] !== 8 || data[9] !== 6 || data[12] !== 0)
        throw new Error("decodePng: only 8-bit RGBA, non-interlaced PNGs");
    } else if (type === "IDAT") idat.push(data);
    offset += 12 + length;
  }
  const raw = inflateSync(Buffer.concat(idat));
  const stride = width * 4;
  const out = new Uint8Array(height * stride);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    for (let x = 0; x < stride; x++) {
      const r = raw[y * (stride + 1) + 1 + x] as number;
      const a = x >= 4 ? (out[y * stride + x - 4] as number) : 0;
      const b = y > 0 ? (out[(y - 1) * stride + x] as number) : 0;
      const c = y > 0 && x >= 4 ? (out[(y - 1) * stride + x - 4] as number) : 0;
      let v = r;
      if (filter === 1) v = r + a;
      else if (filter === 2) v = r + b;
      else if (filter === 3) v = r + ((a + b) >> 1);
      else if (filter === 4) {
        const q = a + b - c;
        const pa = Math.abs(q - a);
        const pb = Math.abs(q - b);
        const pc = Math.abs(q - c);
        v = r + (pa <= pb && pa <= pc ? a : pb <= pc ? b : c);
      }
      out[y * stride + x] = v & 255;
    }
  }
  return { width, height, rgba: out };
}

/** Bilinear alpha of an RGBA image at (u, v) in its pixel space; 0 outside it. */
function alphaAt(img: { width: number; height: number; rgba: Uint8Array }, u: number, v: number) {
  const x = u - 0.5;
  const y = v - 0.5;
  const x0 = Math.floor(x);
  const y0 = Math.floor(y);
  const fx = x - x0;
  const fy = y - y0;
  const at = (i: number, j: number): number =>
    i < 0 || j < 0 || i >= img.width || j >= img.height
      ? 0
      : (img.rgba[(j * img.width + i) * 4 + 3] as number) / 255;
  return (
    (at(x0, y0) * (1 - fx) + at(x0 + 1, y0) * fx) * (1 - fy) +
    (at(x0, y0 + 1) * (1 - fx) + at(x0 + 1, y0 + 1) * fx) * fy
  );
}

/**
 * Lightning Bug: the owner's bug shape (Media/bug.png, head up) on a soft green halo, with a warm
 * light in its tail, so the icon glows like the button does. The halo fades from the center to
 * the ring; the tail light sits on the bug's lower body.
 */
function bugGlyph(root: string): Glyph {
  const bug = decodePng(readFileSync(join(root, "addons", "!LightningBug", "Media", "bug.png")));
  const k = 0.66; // bug.png pixels to design units
  const ox = C - (bug.width * k) / 2;
  const oy = C - (bug.height * k) / 2;
  const tail: Point = [C, C + 9];
  return (p) => {
    const halo = 0.55 * (1 - smooth(Math.hypot(p[0] - C, p[1] - C) / 23));
    let color = mix(BUG_DISC, BUG_GREEN, halo);
    const a = alphaAt(bug, (p[0] - ox) / k, (p[1] - oy) / k);
    if (a <= 0) return color;
    const light = 1 - smooth(Math.hypot(p[0] - tail[0], p[1] - tail[1]) / 10);
    const body = mix(mix(BUG_GREEN, [1, 1, 1], 0.18), BUG_LIGHT, light);
    color = mix(color, body, a);
    return color;
  };
}

export type Icon = { addon: string; accent: Rgb; glyph: (root: string) => Glyph };

export const ICONS: readonly Icon[] = [
  { addon: "!LightningBug", accent: BUG_GREEN, glyph: bugGlyph },
  { addon: "VaultComponentsLib", accent: PURPLE, glyph: () => solid(PURPLE, DISC_COLOR, STACK) },
  { addon: "VaultUI", accent: AZURE, glyph: () => solid(AZURE, DISC_COLOR, HANDLE) },
  { addon: "VaultUI_Media", accent: TEAL, glyph: () => solid(TEAL, DISC_COLOR, STRIPS) },
];

export function iconPath(icon: Icon, root = ROOT): string {
  return join(root, "addons", icon.addon, "Media", "icon.png");
}

/** The icon as RGBA bytes, top row first, straight (not premultiplied) alpha. */
export function render(icon: Icon, source = ROOT): Uint8Array {
  const glyph = icon.glyph(source);
  const out = new Uint8Array(SIZE * SIZE * 4);
  for (let y = 0; y < SIZE; y++) {
    for (let x = 0; x < SIZE; x++) {
      let r = 0;
      let g = 0;
      let b = 0;
      let a = 0;
      for (let sy = 0; sy < SS; sy++) {
        for (let sx = 0; sx < SS; sx++) {
          const p: Point = [(x + (sx + 0.5) / SS) * SCALE, (y + (sy + 0.5) / SS) * SCALE];
          const d = Math.hypot(p[0] - C, p[1] - C);
          if (d > DISC) continue;
          const color = d > DISC - RING ? icon.accent : glyph(p);
          r += color[0];
          g += color[1];
          b += color[2];
          a += 1;
        }
      }
      const i = (y * SIZE + x) * 4;
      if (a > 0) {
        out[i] = toByte(r / a);
        out[i + 1] = toByte(g / a);
        out[i + 2] = toByte(b / a);
        out[i + 3] = toByte(a / (SS * SS));
      }
    }
  }
  return out;
}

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
  for (const byte of bytes) c = (CRC_TABLE[(c ^ byte) & 0xff] as number) ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function chunk(type: string, data: Uint8Array): Buffer {
  const head = Buffer.alloc(8);
  head.writeUInt32BE(data.length, 0);
  head.write(type, 4, "latin1");
  const crc = Buffer.alloc(4);
  crc.writeUInt32BE(crc32(Buffer.concat([head.subarray(4), data])), 0);
  return Buffer.concat([head, data, crc]);
}

/** RGBA bytes as a PNG: 8-bit RGBA, no interlace, filter 0 on every row. */
export function encodePng(rgba: Uint8Array, width = SIZE, height = SIZE): Buffer {
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(width, 0);
  ihdr.writeUInt32BE(height, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  const raw = Buffer.alloc(height * (width * 4 + 1));
  for (let y = 0; y < height; y++) {
    raw[y * (width * 4 + 1)] = 0;
    raw.set(rgba.subarray(y * width * 4, (y + 1) * width * 4), y * (width * 4 + 1) + 1);
  }
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk("IHDR", ihdr),
    chunk("IDAT", deflateSync(raw, { level: 9 })),
    chunk("IEND", new Uint8Array(0)),
  ]);
}

/** Every icon that is missing or differs from what the script draws; empty when all are fresh. */
export function check(root = ROOT): string[] {
  const problems: string[] = [];
  for (const icon of ICONS) {
    const path = iconPath(icon, root);
    if (!existsSync(path)) problems.push(`missing ${path}`);
    else if (!readFileSync(path).equals(encodePng(render(icon))))
      problems.push(`stale ${path} (run bun scripts/icons.ts build)`);
  }
  return problems;
}

export function build(root = ROOT): string[] {
  return ICONS.map((icon) => {
    const path = iconPath(icon, root);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, encodePng(render(icon)));
    return path;
  });
}

if (import.meta.main) {
  const command = process.argv[2];
  if (command === "build") for (const path of build()) console.log(path);
  else if (command === "check") {
    const problems = check();
    for (const problem of problems) console.error(problem);
    if (problems.length > 0) process.exit(1);
    console.log("icons check: OK");
  } else {
    console.error("usage: bun scripts/icons.ts build | check");
    process.exit(1);
  }
}
