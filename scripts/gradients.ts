#!/usr/bin/env bun
/**
 * The owner's six V2 gradient packs as compact Lua data for VaultComponentsLib.
 *
 * The full packs are sold, so they never enter this repository (ADR-0037). They are read only from
 * the owner's built catalog: --catalog <dir>, else $V2_GRADIENTS_CATALOG, else
 * ~/Developer/vanishs-vault/products/design-products/catalog. tools/v2-gradients holds only what
 * the AddOn build needs: picks.json (the ids that ship, editable by hand), sampler.json (generated:
 * the picked gradients' CSS values, and each pack's count) and each pack's license.
 *
 *   bun run gradients:pick --max 6 [--preview <file.html>] [--catalog <dir>]
 *                                run the owner's DisplayVault picker (scripts/gradient-picks.ts) over
 *                                the catalog's stylesheets, write picks.json and sampler.json, copy
 *                                the licenses and write the Lua. --max above MAX_PER_GROUP is refused
 *   bun run gradients:build [--catalog <dir>]
 *                                refresh sampler.json from picks.json and the catalog (naming every
 *                                picked id that does not exist), refresh the license copies, then
 *                                write addons/VaultComponentsLib/Palettes/V2/Gradients/<Pack>.lua
 *   bun run gradients:build --offline
 *                                write the Lua from the committed sampler.json alone, without the
 *                                catalog (for contributors who do not have it)
 *   bun run check:gradients      CI: needs no catalog. Fails when sampler.json and picks.json
 *                                disagree, a group holds more than MAX_PER_GROUP, a sampled value
 *                                does not parse, the Lua or a license copy is stale, a NOTICE is
 *                                missing, or tools/v2-gradients holds a file outside its allow-list.
 *                                With a catalog found it also checks sampler.json against it
 *
 * VaultComponentsLib ships a sampler, not the full packs: at most MAX_PER_GROUP gradients from
 * each group, where a group is a section of the pack's stylesheet (ADR-0033). The Lua keeps each
 * gradient's group.
 *
 * Every gradient is a CSS gradient string (linear-, radial- or conic-gradient, or a comma-separated
 * stack of radial gradients that V2 calls a "mesh"). A small CSS tokenizer and parser below turns
 * each one into a normalized model: kind, angle, shape and position, conic start angle, layers,
 * and stops as sRGB with explicit positions. Anything it does not understand fails the build: no
 * gradient is skipped quietly.
 *
 * Colors are converted with scripts/color.ts, the same conversion as Core/Color.lua. Browsers
 * interpolate between oklch() colors in OKLab, but the game's Texture:SetGradient interpolates
 * between two sRGB colors. So where the two differ by more than MAX_ERROR, the build adds stops
 * sampled in OKLab between them (at most 2^MAX_DEPTH pieces per pair). In gamut the game's
 * straight sRGB pieces then stay within about MAX_ERROR of what a browser shows; next to a color
 * that clips to the sRGB gamut the depth cap decides, and the worst case over every pack is held
 * under MAX_PACK_ERROR by scripts/gradients.test.ts (pieceError, run where the catalog is).
 *
 * Output format, one string per gradient, "<name>=<encoding>":
 *   L|<angle>|<stops>            linear; angle in CSS degrees (0 = to top, 90 = to right), or a
 *                                corner keyword tr, tl, br, bl ("to top right") resolved in game
 *   R|<c or e>,<x>,<y>|<stops>   radial, circle or ellipse, farthest-corner, centre at x%, y%
 *   C|<from>,<x>,<y>|<stops>     conic, start angle in degrees, centre at x%, y%
 *   M|<layer>;<layer>;...        mesh: radial layers, the first one on top (as in CSS)
 *   stops: rrggbb[aa]@<percent>, comma-separated, positions explicit and never decreasing.
 */
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  writeFileSync,
} from "node:fs";
import { homedir } from "node:os";
import { join, resolve } from "node:path";
import { oklabToSrgb, oklchToOklab, oklchToSrgb, type Rgb, srgbToOklab, toByte } from "./color.ts";
import {
  DISPLAYVAULT_MAX,
  MAX_PER_GROUP,
  pickSections,
  rareEarthColors,
  readSections,
  type Section,
  v2HexColors,
} from "./gradient-picks.ts";

const ROOT = resolve(import.meta.dir, "..");
export const SOURCE_DIR = join(ROOT, "tools", "v2-gradients");
export const OUT_DIR = join(ROOT, "addons", "VaultComponentsLib", "Palettes", "V2", "Gradients");
export const NOTICE_FILE = "NOTICE.md";
/** The shipped selection, in SOURCE_DIR: ids only, editable by hand. */
export const PICKS_FILE = "picks.json";
/** Generated, in SOURCE_DIR: the picked gradients' CSS values and each pack's count. */
export const SAMPLER_FILE = "sampler.json";
/** V2's own hex for every palette color: what DisplayVault resolved var(--crimson-50) to. */
export const V2_HEX_FILE = join(ROOT, "tools", "v2-palette", "v2-color-palette-hex.css");
/** The environment variable that names the catalog when --catalog is not given. */
export const CATALOG_ENV = "V2_GRADIENTS_CATALOG";

/** The packs, in display order. `short` is the gradient id prefix ("color/crimson-medium"). */
export const PACKS = [
  { pack: "v2-color-gradients", short: "color", file: "Color.lua", label: "V2 Color Gradients" },
  {
    pack: "v2-80s-synthwave-gradients",
    short: "synthwave",
    file: "Synthwave.lua",
    label: "V2 '80s Synthwave Gradients",
  },
  {
    pack: "v2-cyberpunk-gradients",
    short: "cyberpunk",
    file: "Cyberpunk.lua",
    label: "V2 Cyberpunk Gradients",
  },
  {
    pack: "v2-pastel-gradients",
    short: "pastel",
    file: "Pastel.lua",
    label: "V2 Pastel Gradients",
  },
  { pack: "v2-pop-gradients", short: "pop", file: "Pop.lua", label: "V2 Pop Gradients" },
  {
    pack: "v2-rare-earth-gradients",
    short: "rare-earth",
    file: "RareEarth.lua",
    label: "V2 Rare Earth Gradients",
  },
] as const;

export type Pack = (typeof PACKS)[number];

/** Where a pack's files live in the owner's catalog, relative to the catalog folder. */
export function catalogPaths(pack: string): { json: string; css: string; license: string } {
  return {
    json: join(pack, "dist", pack, "palettes", "json", "gradient-design-tokens.json"),
    css: join(pack, "dist", pack, "stylesheets", `${pack}.css`),
    license: join(pack, "dist", pack, "LICENSE.md"),
  };
}

/** NOTICE|LICENSE|COPYING followed by a dot, so scripts/build.ts lists it in the package LICENSE. */
export const licenseFile = (pack: string): string => `LICENSE.${pack}.md`;

/** Largest sRGB channel error (0..1) allowed between OKLab interpolation and the game's. */
export const MAX_ERROR = 3 / 255;
/** At most 2^MAX_DEPTH sRGB pieces between two authored stops. */
export const MAX_DEPTH = 6;
/**
 * The largest premultiplied difference (0..1) any pack gradient may show between a browser and
 * the game's pieces, checked by the tests over all packs. Pairs next to an out-of-gamut color are
 * the worst; at MAX_DEPTH 6 they stay near 7/255.
 */
export const MAX_PACK_ERROR = 8 / 255;

// ------------------------------------------------------------------------------------------
// Tokenizer: a small subset of CSS Syntax Level 3, enough for gradient values.
// ------------------------------------------------------------------------------------------

export type Token =
  | { t: "ident"; v: string }
  | { t: "func"; v: string }
  | { t: "number"; v: number; unit: string }
  | { t: "hash"; v: string }
  | { t: "comma" }
  | { t: "slash" }
  | { t: "close" };

export function tokenize(src: string): Token[] {
  const out: Token[] = [];
  let i = 0;
  const isIdentStart = (c: string) => /[a-zA-Z_-]/.test(c);
  while (i < src.length) {
    const c = src[i] as string;
    if (/\s/.test(c)) {
      i++;
      continue;
    }
    if (c === ",") {
      out.push({ t: "comma" });
      i++;
      continue;
    }
    if (c === "/") {
      out.push({ t: "slash" });
      i++;
      continue;
    }
    if (c === ")") {
      out.push({ t: "close" });
      i++;
      continue;
    }
    if (c === "#") {
      const m = /^#([0-9a-fA-F]+)/.exec(src.slice(i));
      if (!m) throw new Error(`bad hash at ${i}`);
      out.push({ t: "hash", v: (m[1] as string).toLowerCase() });
      i += m[0].length;
      continue;
    }
    const num = /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?/i.exec(src.slice(i));
    if (num && !(c === "-" && isIdentStart(src[i + 1] ?? ""))) {
      i += num[0].length;
      const unit = /^(%|[a-zA-Z]+)/.exec(src.slice(i));
      const u = unit ? (unit[0] as string).toLowerCase() : "";
      i += u.length;
      out.push({ t: "number", v: Number(num[0]), unit: u });
      continue;
    }
    if (isIdentStart(c)) {
      const m = /^[a-zA-Z_-][a-zA-Z0-9_-]*/.exec(src.slice(i)) as RegExpExecArray;
      i += m[0].length;
      const name = m[0].toLowerCase();
      if (src[i] === "(") {
        out.push({ t: "func", v: name });
        i++;
      } else out.push({ t: "ident", v: name });
      continue;
    }
    throw new Error(`unexpected "${c}" at ${i}`);
  }
  return out;
}

/** A parsed component value: a token or a function with its argument tokens (nested). */
export type Node =
  Exclude<Token, { t: "func" } | { t: "close" }> | { t: "fn"; name: string; args: Node[] };

/** Groups function tokens with their arguments. */
export function nest(tokens: Token[]): Node[] {
  let i = 0;
  const level = (inside: boolean): Node[] => {
    const nodes: Node[] = [];
    while (i < tokens.length) {
      const tok = tokens[i++] as Token;
      if (tok.t === "close") {
        if (!inside) throw new Error("unbalanced )");
        return nodes;
      }
      if (tok.t === "func") nodes.push({ t: "fn", name: tok.v, args: level(true) });
      else nodes.push(tok);
    }
    if (inside) throw new Error("missing )");
    return nodes;
  };
  return level(false);
}

/** Splits a node list at top-level commas. */
export function splitCommas(nodes: Node[]): Node[][] {
  const parts: Node[][] = [[]];
  for (const n of nodes) {
    if (n.t === "comma") parts.push([]);
    else (parts[parts.length - 1] as Node[]).push(n);
  }
  return parts;
}

// ------------------------------------------------------------------------------------------
// Colors
// ------------------------------------------------------------------------------------------

/** A parsed color: OKLab (for interpolation), sRGB (0..1), alpha, and whether it is legacy sRGB. */
export type Color = { lab: [number, number, number]; rgb: Rgb; a: number; legacy: boolean };

const fromRgb = (rgb: Rgb, a: number): Color => ({
  lab: srgbToOklab(...rgb),
  rgb,
  a,
  legacy: true,
});

function numberOf(node: Node | undefined, what: string): { v: number; unit: string } {
  if (node?.t !== "number") throw new Error(`${what}: expected a number`);
  return { v: node.v, unit: node.unit };
}

/** The numbers of a color function: comma-separated (legacy) or space-separated with "/ alpha". */
function colorArgs(
  args: Node[],
  name: string,
): { values: { v: number; unit: string }[]; alpha?: { v: number; unit: string } } {
  const flat = args.filter((n) => n.t !== "comma");
  const slash = flat.findIndex((n) => n.t === "slash");
  const main = slash >= 0 ? flat.slice(0, slash) : flat;
  const values = main.map((n) => numberOf(n, name));
  const alpha = slash >= 0 ? numberOf(flat[slash + 1], `${name} alpha`) : undefined;
  if (slash >= 0 && flat.length !== slash + 2) throw new Error(`${name}: bad alpha`);
  return { values, alpha };
}

const alphaValue = (n: { v: number; unit: string } | undefined): number =>
  n === undefined ? 1 : n.unit === "%" ? n.v / 100 : n.v;

export function parseColor(node: Node): Color {
  if (node.t === "ident") {
    if (node.v === "transparent") return fromRgb([0, 0, 0], 0);
    if (node.v === "white") return fromRgb([1, 1, 1], 1);
    if (node.v === "black") return fromRgb([0, 0, 0], 1);
    throw new Error(`unknown color "${node.v}"`);
  }
  if (node.t === "hash") {
    let h = node.v;
    if (h.length === 3 || h.length === 4) h = [...h].map((c) => c + c).join("");
    if (h.length !== 6 && h.length !== 8) throw new Error(`bad hex color #${node.v}`);
    const byte = (k: number) => Number.parseInt(h.slice(k, k + 2), 16) / 255;
    return fromRgb([byte(0), byte(2), byte(4)], h.length === 8 ? byte(6) : 1);
  }
  if (node.t !== "fn") throw new Error("expected a color");
  if (node.name === "oklch") {
    const { values, alpha } = colorArgs(node.args, "oklch");
    if (values.length !== 3) throw new Error("oklch needs 3 values");
    const [L, C, H] = values as [
      { v: number; unit: string },
      { v: number; unit: string },
      { v: number; unit: string },
    ];
    const l = L.unit === "%" ? L.v / 100 : L.v;
    const c = C.unit === "%" ? (C.v / 100) * 0.4 : C.v;
    if (H.unit !== "" && H.unit !== "deg") throw new Error(`oklch hue unit ${H.unit}`);
    return {
      lab: oklchToOklab(l, c, H.v),
      rgb: oklchToSrgb(l, c, H.v),
      a: alphaValue(alpha),
      legacy: false,
    };
  }
  if (node.name === "rgb" || node.name === "rgba") {
    const { values, alpha } = colorArgs(node.args, node.name);
    let a = alpha;
    if (values.length === 4 && !a) a = values.pop();
    if (values.length !== 3) throw new Error(`${node.name} needs 3 channels`);
    const rgb = values.map((n) => (n.unit === "%" ? n.v / 100 : n.v / 255)) as Rgb;
    return fromRgb(rgb, alphaValue(a));
  }
  throw new Error(`unsupported color function ${node.name}()`);
}

function isColor(node: Node): boolean {
  if (node.t === "hash") return true;
  if (node.t === "ident") return ["transparent", "white", "black"].includes(node.v);
  return node.t === "fn" && ["oklch", "rgb", "rgba"].includes(node.name);
}

// ------------------------------------------------------------------------------------------
// Gradients
// ------------------------------------------------------------------------------------------

/** One authored stop: a color and its position (0..1 of the gradient line), or undefined. */
export type RawStop = { color: Color; pos?: number };
/** A stop as the game gets it: sRGB 0..1, alpha, position 0..1. */
export type Stop = { r: number; g: number; b: number; a: number; pos: number };

export type Corner = "tr" | "tl" | "br" | "bl";
export type Layer =
  | { kind: "linear"; angle: number | Corner; stops: Stop[] }
  | { kind: "radial"; shape: "circle" | "ellipse"; x: number; y: number; stops: Stop[] }
  | { kind: "conic"; from: number; x: number; y: number; stops: Stop[] };
export type Gradient = { kind: "linear" | "radial" | "conic" | "mesh"; layers: Layer[] };

function angleDeg(n: { v: number; unit: string }): number {
  switch (n.unit) {
    case "deg":
      return n.v;
    case "turn":
      return n.v * 360;
    case "rad":
      return (n.v * 180) / Math.PI;
    case "grad":
      return n.v * 0.9;
    case "":
      if (n.v === 0) return 0;
      break;
  }
  throw new Error(`bad angle unit "${n.unit}"`);
}

const norm360 = (deg: number): number => ((deg % 360) + 360) % 360;

const SIDES: Record<string, number> = { top: 0, right: 90, bottom: 180, left: 270 };

/** "to bottom" -> 180; "to top right" -> "tr". */
function toKeywords(words: string[]): number | Corner {
  if (words.length === 1) {
    const deg = SIDES[words[0] as string];
    if (deg === undefined) throw new Error(`bad direction "to ${words.join(" ")}"`);
    return deg;
  }
  if (words.length === 2) {
    const v = words.find((w) => w === "top" || w === "bottom");
    const h = words.find((w) => w === "left" || w === "right");
    if (!v || !h) throw new Error(`bad direction "to ${words.join(" ")}"`);
    return `${v[0]}${h[0]}` as Corner;
  }
  throw new Error(`bad direction "to ${words.join(" ")}"`);
}

/** A position: "at <x> <y>" with keywords or percentages, as fractions (0..1, y down). */
function parsePosition(nodes: Node[]): { x: number; y: number } {
  const value = (n: Node, axis: "x" | "y"): number | undefined => {
    if (n.t === "number") {
      if (n.unit !== "%") throw new Error(`position unit "${n.unit}" (only % is supported)`);
      return n.v / 100;
    }
    if (n.t === "ident") {
      const k: Record<string, [string, number]> = {
        left: ["x", 0],
        right: ["x", 1],
        top: ["y", 0],
        bottom: ["y", 1],
        center: ["any", 0.5],
      };
      const hit = k[n.v];
      if (!hit) throw new Error(`bad position keyword "${n.v}"`);
      if (hit[0] !== "any" && hit[0] !== axis) return undefined;
      return hit[1];
    }
    throw new Error("bad position");
  };
  if (nodes.length === 1) {
    const n = nodes[0] as Node;
    if (n.t === "ident" && (n.v === "top" || n.v === "bottom"))
      return { x: 0.5, y: n.v === "top" ? 0 : 1 };
    const x = value(n, "x");
    if (x === undefined) throw new Error("bad position");
    return { x, y: 0.5 };
  }
  if (nodes.length === 2) {
    let x = value(nodes[0] as Node, "x");
    let y = value(nodes[1] as Node, "y");
    if (x === undefined || y === undefined) {
      // keywords given y first ("top left")
      x = value(nodes[1] as Node, "x");
      y = value(nodes[0] as Node, "y");
    }
    if (x === undefined || y === undefined) throw new Error("bad position");
    return { x, y };
  }
  throw new Error("bad position");
}

/** A stop's position in 0..1. Only % and zero lengths are meaningful without a box size. */
function stopPos(n: Node): number {
  if (n.t !== "number") throw new Error("bad stop position");
  if (n.unit === "%") return n.v / 100;
  if (n.v === 0) return 0;
  throw new Error(
    `stop position "${n.v}${n.unit}" needs the box size (only % and 0 are supported)`,
  );
}

/** Color stops from the comma-separated stop arguments (CSS: color [pos [pos]]). */
function parseStops(args: Node[][], angular: boolean): RawStop[] {
  const stops: RawStop[] = [];
  for (const arg of args) {
    if (arg.length === 0) throw new Error("empty stop");
    const first = arg[0] as Node;
    if (!isColor(first)) throw new Error("color hints and stops without a color are not supported");
    const color = parseColor(first);
    const positions = arg.slice(1).map((n) => {
      if (angular && n.t === "number" && n.unit !== "%") return angleDeg(n) / 360;
      return stopPos(n);
    });
    if (positions.length > 2) throw new Error("a stop has more than two positions");
    if (positions.length === 0) stops.push({ color });
    for (const pos of positions) stops.push({ color, pos });
  }
  if (stops.length < 2) throw new Error("a gradient needs at least two stops");
  return stops;
}

/** CSS's stop fix-up: first 0, last 1, never decreasing, missing positions spread evenly. */
export function fixPositions(stops: RawStop[]): { color: Color; pos: number }[] {
  const pos: (number | undefined)[] = stops.map((s) => s.pos);
  if (pos[0] === undefined) pos[0] = 0;
  if (pos[pos.length - 1] === undefined) pos[pos.length - 1] = 1;
  let max = -Infinity;
  for (let i = 0; i < pos.length; i++) {
    const p = pos[i];
    if (p !== undefined) {
      max = Math.max(max, p);
      pos[i] = max;
    }
  }
  for (let i = 1; i < pos.length; i++) {
    if (pos[i] !== undefined) continue;
    let j = i;
    while (pos[j] === undefined) j++;
    const a = pos[i - 1] as number;
    const b = pos[j] as number;
    for (let k = i; k < j; k++) pos[k] = a + ((b - a) * (k - i + 1)) / (j - i + 1);
    i = j;
  }
  return stops.map((s, i) => ({ color: s.color, pos: pos[i] as number }));
}

/** The color at t between two colors, interpolated premultiplied in OKLab or sRGB. */
function mix(a: Color, b: Color, t: number, oklab: boolean): { rgb: Rgb; a: number } {
  const alpha = a.a + (b.a - a.a) * t;
  if (alpha <= 0) return { rgb: [0, 0, 0], a: 0 };
  const ca = oklab ? a.lab : a.rgb;
  const cb = oklab ? b.lab : b.rgb;
  const v = [0, 1, 2].map(
    (k) =>
      ((ca[k] as number) * a.a + ((cb[k] as number) * b.a - (ca[k] as number) * a.a) * t) / alpha,
  ) as [number, number, number];
  return { rgb: oklab ? oklabToSrgb(...v) : v, a: alpha };
}

/**
 * Stops for the game. Between two authored stops whose OKLab blend strays from a straight sRGB
 * line by more than MAX_ERROR, stops sampled in OKLab are added (recursive halving). Stops with no
 * alpha take their neighbours' color, so a fade to transparent keeps its hue (premultiplied, as
 * CSS does): a transparent stop between two colors becomes two stops at the same position.
 */
export function gameStops(raw: RawStop[]): Stop[] {
  const fixed = fixPositions(raw);
  const oklab = fixed.some((s) => !s.color.legacy);
  type S = { rgb: Rgb; a: number; pos: number; clear?: boolean };
  const out: S[] = [];
  const err = (p: { rgb: Rgb; a: number }, q: { rgb: Rgb; a: number }) =>
    Math.max(
      Math.abs(p.a - q.a),
      ...[0, 1, 2].map((k) => Math.abs((p.rgb[k] as number) - (q.rgb[k] as number))),
    );
  const lerp = (p: { rgb: Rgb; a: number }, q: { rgb: Rgb; a: number }, t: number) => ({
    rgb: [0, 1, 2].map(
      (k) => (p.rgb[k] as number) + ((q.rgb[k] as number) - (p.rgb[k] as number)) * t,
    ) as Rgb,
    a: p.a + (q.a - p.a) * t,
  });
  const push = (s: S) => out.push(s);
  for (let i = 0; i < fixed.length; i++) {
    const s = fixed[i] as { color: Color; pos: number };
    if (i === 0) {
      push({ rgb: s.color.rgb, a: s.color.a, pos: s.pos, clear: s.color.a === 0 });
      continue;
    }
    const p = fixed[i - 1] as { color: Color; pos: number };
    if (oklab && s.pos > p.pos && p.color.a > 0 && s.color.a > 0) {
      // Sample [t0, t1] in OKLab; add the midpoint when a straight sRGB line misses it.
      const refine = (
        t0: number,
        c0: { rgb: Rgb; a: number },
        t1: number,
        c1: { rgb: Rgb; a: number },
        depth: number,
      ) => {
        const tm = (t0 + t1) / 2;
        const cm = mix(p.color, s.color, tm, true);
        let worst = err(cm, lerp(c0, c1, 0.5));
        for (const q of [0.25, 0.75])
          worst = Math.max(
            worst,
            err(mix(p.color, s.color, t0 + (t1 - t0) * q, true), lerp(c0, c1, q)),
          );
        if (depth >= MAX_DEPTH || worst <= MAX_ERROR) return;
        refine(t0, c0, tm, cm, depth + 1);
        push({ rgb: cm.rgb, a: cm.a, pos: p.pos + (s.pos - p.pos) * tm });
        refine(tm, cm, t1, c1, depth + 1);
      };
      refine(0, { rgb: p.color.rgb, a: p.color.a }, 1, { rgb: s.color.rgb, a: s.color.a }, 0);
    }
    push({ rgb: s.color.rgb, a: s.color.a, pos: s.pos, clear: s.color.a === 0 });
  }
  // Transparent stops take their neighbours' colors.
  const result: Stop[] = [];
  for (let i = 0; i < out.length; i++) {
    const s = out[i] as S;
    if (!s.clear) {
      result.push({ r: s.rgb[0], g: s.rgb[1], b: s.rgb[2], a: s.a, pos: s.pos });
      continue;
    }
    const prev = out
      .slice(0, i)
      .reverse()
      .find((x) => !x.clear);
    const next = out.slice(i + 1).find((x) => !x.clear);
    const left = prev ?? next;
    const right = next ?? prev;
    const base = left ?? s;
    result.push({ r: base.rgb[0], g: base.rgb[1], b: base.rgb[2], a: 0, pos: s.pos });
    if (right && left && right !== left && i > 0 && i < out.length - 1) {
      result.push({ r: right.rgb[0], g: right.rgb[1], b: right.rgb[2], a: 0, pos: s.pos });
    }
  }
  return result;
}

/**
 * The authored stops of each layer of a gradient value, before gameStops (tests and checks:
 * pieceError compares them with what the game draws).
 */
export function rawLayers(value: string): RawStop[][] {
  return splitCommas(nest(tokenize(value))).map((part) => {
    const node = part[0] as Node;
    if (part.length !== 1 || node.t !== "fn") throw new Error("expected one gradient function");
    const args = splitCommas(node.args);
    const head = args[0] as Node[];
    const headIsStop = head.length > 0 && isColor(head[0] as Node);
    return parseStops(headIsStop ? args : args.slice(1), node.name === "conic-gradient");
  });
}

/**
 * The worst premultiplied difference (0..1, any channel or alpha) between a browser's blend of
 * `raw` (OKLab when any color is oklch, as CSS does) and the game's straight sRGB pieces from
 * gameStops(raw), sampled at `samples` points per authored pair (never on a stop itself).
 */
export function pieceError(raw: RawStop[], samples = 64): number {
  const fixed = fixPositions(raw);
  const oklab = fixed.some((s) => !s.color.legacy);
  const game = gameStops(raw);
  const gameAt = (t: number): [number, number, number, number] => {
    for (let i = 1; i < game.length; i++) {
      const a = game[i - 1] as Stop;
      const b = game[i] as Stop;
      if (t <= b.pos && b.pos > a.pos && t >= a.pos) {
        const f = (t - a.pos) / (b.pos - a.pos);
        const alpha = a.a + (b.a - a.a) * f;
        return [
          (a.r + (b.r - a.r) * f) * alpha,
          (a.g + (b.g - a.g) * f) * alpha,
          (a.b + (b.b - a.b) * f) * alpha,
          alpha,
        ];
      }
    }
    const s = (t <= (game[0] as Stop).pos ? game[0] : game[game.length - 1]) as Stop;
    return [s.r * s.a, s.g * s.a, s.b * s.a, s.a];
  };
  let worst = 0;
  for (let i = 1; i < fixed.length; i++) {
    const p = fixed[i - 1] as { color: Color; pos: number };
    const q = fixed[i] as { color: Color; pos: number };
    if (q.pos <= p.pos) continue;
    for (let k = 0; k < samples; k++) {
      const f = (k + 0.5) / samples;
      const want = mix(p.color, q.color, f, oklab);
      const got = gameAt(p.pos + (q.pos - p.pos) * f);
      const ref = [want.rgb[0] * want.a, want.rgb[1] * want.a, want.rgb[2] * want.a, want.a];
      for (let c = 0; c < 4; c++)
        worst = Math.max(worst, Math.abs((ref[c] as number) - (got[c] as number)));
    }
  }
  return worst;
}

/** One gradient function (linear-, radial- or conic-gradient) to a layer. */
function parseLayer(node: Node): Layer {
  if (node.t !== "fn") throw new Error("expected a gradient function");
  const args = splitCommas(node.args);
  const head = args[0] as Node[];
  const headIsStop = head.length > 0 && isColor(head[0] as Node);
  const stopArgs = headIsStop ? args : args.slice(1);
  switch (node.name) {
    case "linear-gradient": {
      let angle: number | Corner = 180;
      if (!headIsStop) {
        const first = head[0] as Node;
        if (first.t === "ident" && first.v === "to") {
          angle = toKeywords(head.slice(1).map((n) => (n.t === "ident" ? n.v : "?")));
        } else if (first.t === "number" && head.length === 1) angle = norm360(angleDeg(first));
        else throw new Error("bad linear-gradient direction");
      }
      return { kind: "linear", angle, stops: gameStops(parseStops(stopArgs, false)) };
    }
    case "radial-gradient": {
      let shape: "circle" | "ellipse" = "ellipse";
      let pos = { x: 0.5, y: 0.5 };
      if (!headIsStop) {
        const at = head.findIndex((n) => n.t === "ident" && n.v === "at");
        const before = at >= 0 ? head.slice(0, at) : head;
        for (const n of before) {
          if (n.t === "ident" && (n.v === "circle" || n.v === "ellipse")) shape = n.v;
          else if (n.t === "ident" && n.v === "farthest-corner") continue;
          else throw new Error("only circle or ellipse at farthest-corner is supported");
        }
        if (at >= 0) pos = parsePosition(head.slice(at + 1));
      }
      return {
        kind: "radial",
        shape,
        x: pos.x,
        y: pos.y,
        stops: gameStops(parseStops(stopArgs, false)),
      };
    }
    case "conic-gradient": {
      let from = 0;
      let pos = { x: 0.5, y: 0.5 };
      if (!headIsStop) {
        let i = 0;
        if ((head[0] as Node).t === "ident" && (head[0] as { v: string }).v === "from") {
          from = norm360(angleDeg(numberOf(head[1], "conic from")));
          i = 2;
        }
        if (i < head.length) {
          const at = head[i] as Node;
          if (at.t !== "ident" || at.v !== "at") throw new Error("bad conic-gradient prelude");
          pos = parsePosition(head.slice(i + 1));
        }
      }
      return {
        kind: "conic",
        from,
        x: pos.x,
        y: pos.y,
        stops: gameStops(parseStops(stopArgs, true)),
      };
    }
    default:
      throw new Error(`unsupported function ${node.name}()`);
  }
}

/** Parses a gradient value. Several comma-separated radial gradients make a mesh. */
export function parseGradient(value: string): Gradient {
  const nodes = splitCommas(nest(tokenize(value)));
  const layers = nodes.map((part) => {
    if (part.length !== 1) throw new Error("expected exactly one gradient function per layer");
    return parseLayer(part[0] as Node);
  });
  if (layers.length === 1) return { kind: (layers[0] as Layer).kind, layers };
  if (layers.some((l) => l.kind !== "radial"))
    throw new Error("only radial gradients can be stacked");
  return { kind: "mesh", layers };
}

// ------------------------------------------------------------------------------------------
// Encoding
// ------------------------------------------------------------------------------------------

/** A number with at most `places` decimals and no trailing zeros. */
export function num(n: number, places = 2): string {
  const f = 10 ** places;
  const r = Math.round(n * f) / f;
  return Object.is(r, -0) ? "0" : String(r);
}

const hex2 = (x: number) => toByte(x).toString(16).padStart(2, "0");

export function encodeStop(s: Stop): string {
  const a = toByte(s.a);
  return `${hex2(s.r)}${hex2(s.g)}${hex2(s.b)}${a < 255 ? a.toString(16).padStart(2, "0") : ""}@${num(s.pos * 100)}`;
}

export function encodeLayer(layer: Layer): string {
  const stops = layer.stops.map(encodeStop).join(",");
  switch (layer.kind) {
    case "linear":
      return `L|${typeof layer.angle === "number" ? num(layer.angle) : layer.angle}|${stops}`;
    case "radial":
      return `R|${layer.shape === "circle" ? "c" : "e"},${num(layer.x * 100)},${num(layer.y * 100)}|${stops}`;
    case "conic":
      return `C|${num(layer.from)},${num(layer.x * 100)},${num(layer.y * 100)}|${stops}`;
  }
}

export function encode(gradient: Gradient): string {
  if (gradient.kind === "mesh") return `M|${gradient.layers.map(encodeLayer).join(";")}`;
  return encodeLayer(gradient.layers[0] as Layer);
}

// ------------------------------------------------------------------------------------------
// The owner's catalog: the only place the full packs are read from (ADR-0037)
// ------------------------------------------------------------------------------------------

/** The catalog's default place, under the home folder of whoever runs the script. */
export function defaultCatalog(home: string = homedir()): string {
  return join(home, "Developer", "vanishs-vault", "products", "design-products", "catalog");
}

export type CatalogSource = "--catalog" | typeof CATALOG_ENV | "default";

/** Where to look for the catalog: --catalog, else $V2_GRADIENTS_CATALOG, else the default. */
export function catalogLocation(
  flag?: string,
  env: Record<string, string | undefined> = process.env,
  home: string = homedir(),
): { dir: string; from: CatalogSource } {
  if (flag) return { dir: resolve(flag), from: "--catalog" };
  const fromEnv = env[CATALOG_ENV];
  if (fromEnv) return { dir: resolve(fromEnv), from: CATALOG_ENV };
  return { dir: defaultCatalog(home), from: "default" };
}

/** The pack files a catalog must hold, relative paths that are missing; empty when complete. */
export function catalogGaps(dir: string): string[] {
  const gaps: string[] = [];
  for (const pack of PACKS) {
    const paths = catalogPaths(pack.pack);
    for (const rel of [paths.json, paths.css, paths.license])
      if (!existsSync(join(dir, rel))) gaps.push(rel);
  }
  return gaps;
}

/** How to point the scripts at the catalog: the three ways, in the order they are tried. */
export const CATALOG_HELP = `pass --catalog <dir>, or set ${CATALOG_ENV} (fish: set -x ${CATALOG_ENV} <dir>), or put the owner's built catalog at the default ~/Developer/vanishs-vault/products/design-products/catalog`;

/** The catalog folder. Throws, naming the folder tried and the three ways to give one, when absent. */
export function requireCatalog(
  flag?: string,
  env: Record<string, string | undefined> = process.env,
  home: string = homedir(),
): string {
  const { dir, from } = catalogLocation(flag, env, home);
  const gaps = catalogGaps(dir);
  if (gaps.length === 0) return dir;
  const what = existsSync(dir)
    ? `${dir} (from ${from}) is not a built V2 gradient catalog: it lacks ${gaps.slice(0, 3).join(", ")}${gaps.length > 3 ? ` and ${gaps.length - 3} more` : ""}`
    : `no V2 gradient catalog at ${dir} (from ${from})`;
  return fail(`${what}. To use the catalog, ${CATALOG_HELP}`);
}

/**
 * The catalog folder when one is complete, else null. An explicit --catalog that is not a catalog
 * is an error; a missing $V2_GRADIENTS_CATALOG or default folder is not (CI has neither).
 */
export function findCatalog(
  flag?: string,
  env: Record<string, string | undefined> = process.env,
  home: string = homedir(),
): string | null {
  if (flag) return requireCatalog(flag, env, home);
  const { dir } = catalogLocation(undefined, env, home);
  return catalogGaps(dir).length === 0 ? dir : null;
}

function fail(message: string): never {
  throw new Error(message);
}

// ------------------------------------------------------------------------------------------
// Reading packs
// ------------------------------------------------------------------------------------------

export type Entry = { name: string; value: string; kind: string; gradient: Gradient };

/** One gradient, parsed and checked against its declared kind. Throws, naming it, on any failure. */
export function parseEntry(pack: Pack, name: string, value: unknown, kind: string): Entry {
  if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(name))
    throw new Error(`${pack.short}/${name}: unexpected name`);
  if (typeof value !== "string") throw new Error(`${pack.short}/${name}: $value is not a string`);
  let gradient: Gradient;
  try {
    gradient = parseGradient(value);
  } catch (error) {
    throw new Error(`${pack.short}/${name}: ${(error as Error).message} in "${value}"`);
  }
  if (gradient.kind !== kind) {
    throw new Error(
      `${pack.short}/${name}: parsed as ${gradient.kind} but $extensions.kind is "${kind}"`,
    );
  }
  return { name, value, kind, gradient };
}

/** Every gradient of a pack's design-token JSON file, parsed. Throws, naming the gradient, on any failure. */
export function readPackFile(path: string, pack: Pack): Entry[] {
  const json = JSON.parse(readFileSync(path, "utf8")) as { gradient?: Record<string, unknown> };
  if (!json.gradient || typeof json.gradient !== "object")
    throw new Error(`${path}: no "gradient" group`);
  const entries: Entry[] = [];
  for (const [name, token] of Object.entries(json.gradient)) {
    if (name.startsWith("$")) continue;
    const t = token as { $value?: unknown; $extensions?: { kind?: unknown } };
    entries.push(parseEntry(pack, name, t.$value, String(t.$extensions?.kind ?? "")));
  }
  if (entries.length === 0) throw new Error(`${path}: no gradients`);
  return entries;
}

/** Every gradient of one pack in the catalog, parsed. */
export function readPack(catalog: string, pack: Pack): Entry[] {
  return readPackFile(join(catalog, catalogPaths(pack.pack).json), pack);
}

/** Every pack of the catalog, by short name. */
export function readCatalog(catalog: string): Map<string, Entry[]> {
  const entries = new Map<string, Entry[]>();
  for (const pack of PACKS) entries.set(pack.short, readPack(catalog, pack));
  return entries;
}

// ------------------------------------------------------------------------------------------
// The selection: picks.json
// ------------------------------------------------------------------------------------------

/** tools/v2-gradients/picks.json. Ids are "<pack short>/<name>", grouped in display order. */
export type Picks = {
  max: number;
  generatedFrom: string;
  packs: Record<string, { group: string; ids: string[] }[]>;
};

/** A pack's stylesheet sections in the catalog, read as DisplayVault read them. */
export function packSections(
  catalog: string,
  pack: Pack,
  v2HexFile: string = V2_HEX_FILE,
): { sections: Section[]; missing: string[] } {
  const path = join(catalog, catalogPaths(pack.pack).css);
  if (!existsSync(path)) throw new Error(`${path} is missing; build the pack in the catalog first`);
  const css = readFileSync(path, "utf8");
  const colors =
    pack.short === "rare-earth"
      ? rareEarthColors(css)
      : v2HexColors(readFileSync(v2HexFile, "utf8"));
  return readSections(css, colors);
}

/** Runs the picker over every pack of the catalog. `total` per group is how many it holds. */
export function pickAll(
  max: number,
  catalog: string,
  v2HexFile: string = V2_HEX_FILE,
): {
  picks: Picks;
  totals: Record<string, { group: string; total: number }[]>;
  missing: Record<string, string[]>;
} {
  if (!Number.isInteger(max) || max < 1)
    throw new Error(`--max must be a whole number of 1 or more`);
  const picks: Picks = {
    max,
    generatedFrom: `bun run gradients:pick --max ${max}: DisplayVault's picker (scripts/gradient-picks.ts) over the stylesheets in the owner's V2 gradient catalog (ADR-0037)`,
    packs: {},
  };
  const totals: Record<string, { group: string; total: number }[]> = {};
  const missing: Record<string, string[]> = {};
  for (const pack of PACKS) {
    const read = packSections(catalog, pack, v2HexFile);
    if (read.missing.length > 0) missing[pack.short] = read.missing;
    const groups = pickSections(read.sections, max);
    picks.packs[pack.short] = groups.map((g) => ({
      group: g.group,
      ids: g.names.map((n) => `${pack.short}/${n}`),
    }));
    totals[pack.short] = groups.map((g) => ({ group: g.group, total: g.total }));
  }
  return { picks, totals, missing };
}

/** picks.json as text: one id per line, so hand edits and diffs stay readable. */
export function renderPicks(picks: Picks): string {
  return `${JSON.stringify(picks, null, 2)}\n`;
}

/** picks.json rebuilt from only its known fields; any key it leaves out is an extra (ADR-0037). */
export function canonicalPicks(picks: Picks): Picks {
  return {
    max: picks.max,
    generatedFrom: picks.generatedFrom,
    packs: Object.fromEntries(
      Object.entries(picks.packs).map(([short, groups]) => [
        short,
        groups.map((g) => ({ group: g.group, ids: [...g.ids] })),
      ]),
    ),
  };
}

/** Reads picks.json and checks its shape. Throws a message that names the problem. */
export function readPicks(dir: string = SOURCE_DIR): Picks {
  const path = join(dir, PICKS_FILE);
  if (!existsSync(path)) throw new Error(`${path} is missing; run bun run gradients:pick`);
  let json: unknown;
  try {
    json = JSON.parse(readFileSync(path, "utf8"));
  } catch (error) {
    throw new Error(`${path}: ${(error as Error).message}`);
  }
  const p = json as Partial<Picks>;
  if (typeof p.max !== "number" || typeof p.generatedFrom !== "string" || !p.packs)
    throw new Error(`${path}: expected { max, generatedFrom, packs }`);
  for (const [short, groups] of Object.entries(p.packs)) {
    if (!Array.isArray(groups)) throw new Error(`${path}: packs.${short} is not a list`);
    for (const g of groups) {
      if (
        typeof g?.group !== "string" ||
        !Array.isArray(g.ids) ||
        g.ids.some((id) => typeof id !== "string")
      )
        throw new Error(
          `${path}: packs.${short} has a group that is not { group, ids: [strings] }`,
        );
    }
  }
  return p as Picks;
}

/**
 * Everything wrong with picks.json that needs no pack data: max must be 1 to MAX_PER_GROUP, every
 * pack known and present, each group uniquely and non-emptily named with 1 to MAX_PER_GROUP ids,
 * each id prefixed by its own pack and picked once.
 */
export function picksProblems(picks: Picks): string[] {
  const problems: string[] = [];
  if (!Number.isInteger(picks.max) || picks.max < 1 || picks.max > MAX_PER_GROUP)
    problems.push(`max is ${picks.max}; it must be 1 to ${MAX_PER_GROUP}, as ADR-0033 allows`);
  for (const short of Object.keys(picks.packs)) {
    if (!PACKS.some((p) => p.short === short)) problems.push(`unknown pack "${short}"`);
  }
  for (const pack of PACKS) {
    const groups = picks.packs[pack.short];
    if (!groups || groups.length === 0) {
      problems.push(`${pack.short}: no groups`);
      continue;
    }
    const seen = new Set<string>();
    const seenGroups = new Set<string>();
    for (const g of groups) {
      if (g.group === "" || seenGroups.has(g.group))
        problems.push(`${pack.short}: group "${g.group}" is empty-named or listed twice`);
      seenGroups.add(g.group);
      if (g.ids.length === 0) problems.push(`${pack.short}: group "${g.group}" has no ids`);
      if (g.ids.length > MAX_PER_GROUP)
        problems.push(
          `${pack.short}: group "${g.group}" has ${g.ids.length} ids, more than the ${MAX_PER_GROUP} ADR-0033 allows`,
        );
      for (const id of g.ids) {
        if (!id.startsWith(`${pack.short}/`))
          problems.push(`${id} (group "${g.group}") is not a gradient of ${pack.label}`);
        else if (seen.has(id)) problems.push(`${id} is picked twice`);
        seen.add(id);
      }
    }
  }
  return problems;
}

/**
 * Each pack's picked gradients by group, checked against the parsed packs: picksProblems, and
 * every id must name a gradient its pack has. Throws, listing every problem, when not.
 */
export function resolvePicks(
  picks: Picks,
  entries: Map<string, Entry[]>,
): Map<string, { group: string; entries: Entry[] }[]> {
  const problems = picksProblems(picks);
  const out = new Map<string, { group: string; entries: Entry[] }[]>();
  for (const pack of PACKS) {
    const byName = new Map((entries.get(pack.short) ?? []).map((e) => [e.name, e]));
    const resolved: { group: string; entries: Entry[] }[] = [];
    for (const g of picks.packs[pack.short] ?? []) {
      const list: Entry[] = [];
      for (const id of g.ids) {
        const prefix = `${pack.short}/`;
        if (!id.startsWith(prefix)) continue; // picksProblems names it
        const entry = byName.get(id.slice(prefix.length));
        if (!entry) {
          problems.push(`${id} (group "${g.group}") is not a gradient of ${pack.label}`);
          continue;
        }
        list.push(entry);
      }
      resolved.push({ group: g.group, entries: list });
    }
    out.set(pack.short, resolved);
  }
  if (problems.length > 0)
    throw new Error(
      `${PICKS_FILE}: ${problems.join("; ")}. Fix it by hand or run bun run gradients:pick`,
    );
  return out;
}

// ------------------------------------------------------------------------------------------
// The sampler: sampler.json, what the Lua is built from
// ------------------------------------------------------------------------------------------

export type SampledGradient = { name: string; value: string; kind: string };
/**
 * tools/v2-gradients/sampler.json: per pack, how many gradients the full pack holds and, group by
 * group in picks.json order, each picked gradient's name, CSS value and kind. Nothing else about
 * the gradients that are not picked.
 */
export type Sampler = {
  generatedFrom: string;
  packs: Record<
    string,
    { total: number; groups: { group: string; gradients: SampledGradient[] }[] }
  >;
};

export const SAMPLER_FROM =
  "bun run gradients:build: the gradients picks.json names, with their CSS values from the owner's V2 gradient catalog (ADR-0037). Generated; edit picks.json instead";

/** The sampler for `picks` from parsed packs. Throws, naming every bad pick, like resolvePicks. */
export function makeSampler(picks: Picks, entries: Map<string, Entry[]>): Sampler {
  const groups = resolvePicks(picks, entries);
  const sampler: Sampler = { generatedFrom: SAMPLER_FROM, packs: {} };
  for (const pack of PACKS) {
    sampler.packs[pack.short] = {
      total: (entries.get(pack.short) ?? []).length,
      groups: (groups.get(pack.short) ?? []).map((g) => ({
        group: g.group,
        gradients: g.entries.map((e) => ({ name: e.name, value: e.value, kind: e.kind })),
      })),
    };
  }
  return sampler;
}

export function samplerFromCatalog(picks: Picks, catalog: string): Sampler {
  return makeSampler(picks, readCatalog(catalog));
}

export function renderSampler(sampler: Sampler): string {
  return `${JSON.stringify(sampler, null, 2)}\n`;
}

/**
 * sampler.json rebuilt from only its known fields. Anything else in the file (a list of unpicked
 * gradients, a stylesheet, a field per gradient) is what the rebuild leaves out (ADR-0037).
 */
export function canonicalSampler(sampler: Sampler): Sampler {
  return {
    generatedFrom: sampler.generatedFrom,
    packs: Object.fromEntries(
      Object.entries(sampler.packs).map(([short, pack]) => [
        short,
        {
          total: pack.total,
          groups: pack.groups.map((g) => ({
            group: g.group,
            gradients: g.gradients.map((x) => ({ name: x.name, value: x.value, kind: x.kind })),
          })),
        },
      ]),
    ),
  };
}

/** Every key path in `have` that `want` (its rebuild from known fields) lacks, like "packs.pop.unpicked". */
function extraKeys(have: unknown, want: unknown, path: string): string[] {
  if (Array.isArray(have))
    return have.flatMap((x, i) =>
      extraKeys(x, Array.isArray(want) ? want[i] : undefined, `${path}[${i}]`),
    );
  if (have === null || typeof have !== "object") return [];
  const known = (want ?? {}) as Record<string, unknown>;
  return Object.entries(have as Record<string, unknown>).flatMap(([key, value]) => {
    const at = path === "" ? key : `${path}.${key}`;
    return key in known ? extraKeys(value, known[key], at) : [at];
  });
}

/**
 * Problems when picks.json or sampler.json holds any field beyond its known ones, so pack data
 * cannot ride inside an allowed file (ADR-0037). Needs no catalog; layout and key order do not
 * matter. Each message names the file and the fields.
 */
export function extraFieldProblems(sourceDir: string = SOURCE_DIR): string[] {
  const problems: string[] = [];
  const compare = (file: string, rebuild: () => unknown) => {
    const path = join(sourceDir, file);
    if (!existsSync(path)) return;
    let have: unknown;
    let want: unknown;
    try {
      have = JSON.parse(readFileSync(path, "utf8"));
      want = rebuild();
    } catch {
      return; // the shape error is reported elsewhere
    }
    const extra = extraKeys(have, want, "");
    if (extra.length > 0)
      problems.push(
        `gradients: ${path} holds fields it should not: ${extra.join(", ")}. It may hold only its known fields (ADR-0037); remove them or run bun run gradients:build`,
      );
  };
  compare(PICKS_FILE, () => canonicalPicks(readPicks(sourceDir)));
  compare(SAMPLER_FILE, () => canonicalSampler(readSampler(sourceDir)));
  return problems;
}

/** Reads sampler.json and checks its shape. Throws a message that names the problem. */
export function readSampler(dir: string = SOURCE_DIR): Sampler {
  const path = join(dir, SAMPLER_FILE);
  if (!existsSync(path))
    throw new Error(`${path} is missing; run bun run gradients:build with the catalog`);
  let json: unknown;
  try {
    json = JSON.parse(readFileSync(path, "utf8"));
  } catch (error) {
    throw new Error(`${path}: ${(error as Error).message}`);
  }
  const s = json as Partial<Sampler>;
  if (typeof s.generatedFrom !== "string" || !s.packs || typeof s.packs !== "object")
    throw new Error(`${path}: expected { generatedFrom, packs }`);
  for (const [short, pack] of Object.entries(s.packs)) {
    if (typeof pack?.total !== "number" || !Array.isArray(pack.groups))
      throw new Error(`${path}: packs.${short} is not { total, groups }`);
    for (const g of pack.groups) {
      if (
        typeof g?.group !== "string" ||
        !Array.isArray(g.gradients) ||
        g.gradients.some(
          (x) =>
            typeof x?.name !== "string" ||
            typeof x.value !== "string" ||
            typeof x.kind !== "string",
        )
      )
        throw new Error(
          `${path}: packs.${short} has a group that is not { group, gradients: [{ name, value, kind }] }`,
        );
    }
  }
  return s as Sampler;
}

/**
 * Everything that makes sampler.json disagree with picks.json, or unusable: a pack, group or id
 * missing, extra, in another group or in another order; a total below the shipped count; a value
 * that does not parse or whose kind is wrong. Each message names the ids.
 */
export function samplerProblems(sampler: Sampler, picks: Picks): string[] {
  const problems: string[] = [];
  for (const short of Object.keys(sampler.packs)) {
    if (!PACKS.some((p) => p.short === short)) problems.push(`unknown pack "${short}"`);
  }
  for (const pack of PACKS) {
    const sampled = sampler.packs[pack.short];
    const picked = picks.packs[pack.short] ?? [];
    if (!sampled) {
      problems.push(`${pack.short}: missing`);
      continue;
    }
    const want = picked.flatMap((g) => g.ids.map((id) => ({ id, group: g.group })));
    const have = sampled.groups.flatMap((g) =>
      g.gradients.map((x) => ({ id: `${pack.short}/${x.name}`, group: g.group })),
    );
    const wantGroup = new Map(want.map((w) => [w.id, w.group]));
    const haveGroup = new Map(have.map((h) => [h.id, h.group]));
    const missing = want.filter((w) => !haveGroup.has(w.id)).map((w) => w.id);
    const extra = have.filter((h) => !wantGroup.has(h.id)).map((h) => h.id);
    if (missing.length > 0) problems.push(`lacks ${missing.join(", ")}, which picks.json picks`);
    if (extra.length > 0) problems.push(`has ${extra.join(", ")}, which picks.json does not pick`);
    for (const h of have) {
      const g = wantGroup.get(h.id);
      if (g !== undefined && g !== h.group)
        problems.push(`${h.id} is in group "${h.group}", but picks.json has it in "${g}"`);
    }
    const ids = (list: { id: string; group: string }[]) => list.map((x) => `${x.group}|${x.id}`);
    const groupNames = (names: string[]) => names.join("|");
    if (missing.length === 0 && extra.length === 0) {
      const a = ids(want);
      const b = ids(have);
      const at = a.findIndex((x, i) => x !== b[i]);
      if (at >= 0)
        problems.push(
          `${pack.short}: lists ${(have[at] as { id: string }).id} where picks.json has ${(want[at] as { id: string }).id}; the order differs`,
        );
      else if (
        groupNames(sampled.groups.map((g) => g.group)) !== groupNames(picked.map((g) => g.group))
      )
        problems.push(`${pack.short}: its groups differ from picks.json's`);
    }
    for (const g of sampled.groups) {
      if (g.gradients.length > MAX_PER_GROUP)
        problems.push(
          `${pack.short}: group "${g.group}" holds ${g.gradients.length} gradients, more than the ${MAX_PER_GROUP} ADR-0033 allows`,
        );
      for (const x of g.gradients) {
        try {
          parseEntry(pack, x.name, x.value, x.kind);
        } catch (error) {
          problems.push((error as Error).message);
        }
      }
    }
    if (!Number.isInteger(sampled.total) || sampled.total < have.length)
      problems.push(
        `${pack.short}: total ${sampled.total} is less than the ${have.length} shipped`,
      );
  }
  return problems;
}

// ------------------------------------------------------------------------------------------
// Writing Lua
// ------------------------------------------------------------------------------------------

/** One pack's Lua file: the picked gradients, group by group, and the group table. */
export function renderPack(
  pack: Pack,
  groups: { group: string; entries: Entry[] }[],
  total: number,
): string {
  const count = groups.reduce((n, g) => n + g.entries.length, 0);
  const lines = [
    `-- ${pack.label} by Vanish's Vault, the owner's commercial pack: a sampler of ${count} of its`,
    `-- ${total} gradients. Licensed under LICENSE.${pack.pack}.md in this folder, not MIT (see NOTICE.md).`,
    "-- Generated by `bun run gradients:build` from tools/v2-gradients (picks.json). Do not edit.",
    '-- One string per gradient, "<name>=<encoding>", group by group; Core/Gradient.lua parses each on',
    "-- first use. groups: { name, count } in order, covering the strings in order.",
    "local _, ns = ...",
    "local VCL = ns.VCL",
    "if not VCL then",
    "    return",
    "end",
    "",
    "ns.V2Gradients = ns.V2Gradients or {}",
    `ns.V2Gradients[${JSON.stringify(pack.short)}] = {`,
    `    label = ${JSON.stringify(pack.label)},`,
    "    groups = {",
  ];
  for (const g of groups)
    lines.push(`        { ${JSON.stringify(g.group)}, ${g.entries.length} },`);
  lines.push("    },");
  for (const g of groups)
    for (const e of g.entries) lines.push(`    "${e.name}=${encode(e.gradient)}",`);
  lines.push("}", "");
  return lines.join("\n");
}

/** Every Lua file's name and contents, from a sampler that has passed samplerProblems. */
export function luaFromSampler(sampler: Sampler): Map<string, string> {
  const out = new Map<string, string>();
  for (const pack of PACKS) {
    const sampled = sampler.packs[pack.short];
    if (!sampled) throw new Error(`${SAMPLER_FILE}: ${pack.short}: missing`);
    const groups = sampled.groups.map((g) => ({
      group: g.group,
      entries: g.gradients.map((x) => parseEntry(pack, x.name, x.value, x.kind)),
    }));
    out.set(pack.file, renderPack(pack, groups, sampled.total));
  }
  return out;
}

/**
 * Every generated Lua file's name and contents, from picks.json and sampler.json alone (no
 * catalog). Throws, listing every problem, when either is bad or they disagree.
 */
export function generate(dir: string = SOURCE_DIR): Map<string, string> {
  const picks = readPicks(dir);
  const sampler = readSampler(dir);
  const fromPicks = picksProblems(picks);
  const fromSampler = samplerProblems(sampler, picks);
  const messages: string[] = [];
  if (fromPicks.length > 0)
    messages.push(
      `${PICKS_FILE}: ${fromPicks.join("; ")}. Fix it by hand or run bun run gradients:pick`,
    );
  if (fromSampler.length > 0)
    messages.push(
      `${SAMPLER_FILE}: ${fromSampler.join("; ")}. Run bun run gradients:build with the catalog to refresh it from ${PICKS_FILE}`,
    );
  if (messages.length > 0) throw new Error(messages.join(" "));
  return luaFromSampler(sampler);
}

/**
 * Builds the Lua. With a catalog: first refreshes sampler.json from picks.json and the catalog
 * (throwing, naming every picked id that does not exist, before anything is written) and copies
 * each pack's license from the catalog. Without one (offline): uses the committed sampler.json.
 * Then writes the Lua and copies the licenses beside it.
 */
export function build(
  sourceDir: string = SOURCE_DIR,
  outDir: string = OUT_DIR,
  catalog: string | null = null,
): { files: string[]; bytes: number } {
  if (catalog !== null) {
    const sampler = samplerFromCatalog(readPicks(sourceDir), catalog);
    writeFileSync(join(sourceDir, SAMPLER_FILE), renderSampler(sampler));
    for (const pack of PACKS)
      copyFileSync(
        join(catalog, catalogPaths(pack.pack).license),
        join(sourceDir, licenseFile(pack.pack)),
      );
  }
  const files = generate(sourceDir);
  // Rewrite both JSON files in their generated layout with only their known fields, so a hand
  // edit is tidied and nothing extra can ride along (ADR-0037). The data itself is unchanged.
  writeFileSync(join(sourceDir, PICKS_FILE), renderPicks(canonicalPicks(readPicks(sourceDir))));
  writeFileSync(
    join(sourceDir, SAMPLER_FILE),
    renderSampler(canonicalSampler(readSampler(sourceDir))),
  );
  mkdirSync(outDir, { recursive: true });
  const written: string[] = [];
  let bytes = 0;
  for (const [name, text] of files) {
    const path = join(outDir, name);
    writeFileSync(path, text);
    written.push(path);
    bytes += Buffer.byteLength(text);
  }
  for (const pack of PACKS)
    copyFileSync(join(sourceDir, licenseFile(pack.pack)), join(outDir, licenseFile(pack.pack)));
  return { files: written, bytes };
}

// ------------------------------------------------------------------------------------------
// Checking
// ------------------------------------------------------------------------------------------

/**
 * The only files tools/v2-gradients may hold (ADR-0037). The guard that keeps the full packs out:
 * a pack's JSON or stylesheet copied back in fails check:gradients. .DS_Store is macOS's folder
 * file, which .gitignore keeps out of Git.
 */
export const ALLOWED_SOURCE_FILES: readonly string[] = [
  PICKS_FILE,
  SAMPLER_FILE,
  "README.md",
  NOTICE_FILE,
  ...PACKS.map((p) => licenseFile(p.pack)),
  ".DS_Store",
];

/** A message for each file or folder in `dir` outside ALLOWED_SOURCE_FILES. */
export function allowListProblems(dir: string): string[] {
  if (!existsSync(dir)) return [`gradients: ${dir} is missing`];
  return readdirSync(dir)
    .filter((name) => !ALLOWED_SOURCE_FILES.includes(name))
    .sort()
    .map(
      (name) =>
        `gradients: ${join(dir, name)} is not allowed there; the folder holds only ${ALLOWED_SOURCE_FILES.filter((f) => f !== ".DS_Store").join(", ")}. The full packs stay in the owner's catalog (ADR-0037): delete it`,
    );
}

/**
 * Every way the generated files are out of date or the source folder is wrong; empty when all is
 * well. Needs no catalog. With `catalog`, also checks sampler.json and the licenses against it.
 */
export function check(
  sourceDir: string = SOURCE_DIR,
  outDir: string = OUT_DIR,
  catalog: string | null = null,
): string[] {
  const problems: string[] = [...allowListProblems(sourceDir), ...extraFieldProblems(sourceDir)];
  let files: Map<string, string> | null = null;
  try {
    files = generate(sourceDir);
  } catch (error) {
    problems.push(`gradients: ${(error as Error).message}`);
  }
  if (files) {
    for (const [name, text] of files) {
      const path = join(outDir, name);
      if (!existsSync(path))
        problems.push(`gradients: ${path} is missing; run bun run gradients:build`);
      else if (readFileSync(path, "utf8") !== text)
        problems.push(`gradients: ${path} is stale; run bun run gradients:build`);
    }
  }
  for (const pack of PACKS) {
    const source = join(sourceDir, licenseFile(pack.pack));
    const copy = join(outDir, licenseFile(pack.pack));
    if (!existsSync(source))
      problems.push(
        `gradients: ${source} is missing; run bun run gradients:build with the catalog`,
      );
    else if (!existsSync(copy) || readFileSync(copy, "utf8") !== readFileSync(source, "utf8")) {
      problems.push(
        `gradients: ${copy} differs from the pack's license; run bun run gradients:build`,
      );
    }
  }
  for (const dir of [sourceDir, outDir]) {
    if (!existsSync(join(dir, NOTICE_FILE)))
      problems.push(`gradients: ${dir} has no ${NOTICE_FILE}`);
  }
  if (catalog !== null) {
    try {
      const want = renderSampler(samplerFromCatalog(readPicks(sourceDir), catalog));
      const path = join(sourceDir, SAMPLER_FILE);
      if (!existsSync(path) || readFileSync(path, "utf8") !== want)
        problems.push(`gradients: ${path} differs from the catalog; run bun run gradients:build`);
    } catch (error) {
      problems.push(`gradients: against the catalog: ${(error as Error).message}`);
    }
    for (const pack of PACKS) {
      const source = join(sourceDir, licenseFile(pack.pack));
      const fromCatalog = join(catalog, catalogPaths(pack.pack).license);
      if (existsSync(source) && readFileSync(source, "utf8") !== readFileSync(fromCatalog, "utf8"))
        problems.push(
          `gradients: ${source} differs from the catalog's license; run bun run gradients:build`,
        );
    }
  }
  return problems;
}

// ------------------------------------------------------------------------------------------
// The preview page
// ------------------------------------------------------------------------------------------

const esc = (s: string): string =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

/** Every gradient's CSS value by id ("pop/carnival"), from parsed packs. */
export function valuesOf(entries: Map<string, Entry[]>): Map<string, string> {
  const values = new Map<string, string>();
  for (const [short, list] of entries)
    for (const e of list) values.set(`${short}/${e.name}`, e.value);
  return values;
}

/**
 * A self-contained HTML page of the picks: one section per pack, a heading per group with its
 * count, each gradient drawn with its real CSS value (`values`, by id) and named under it.
 * `compare` (the picks at another limit, usually DisplayVault's 8) adds what that limit would add.
 */
export function renderPreview(
  picks: Picks,
  totals: Record<string, { group: string; total: number }[]>,
  values: Map<string, string>,
  compare?: Picks,
): string {
  const count = (p: Picks, short?: string): number =>
    Object.entries(p.packs)
      .filter(([k]) => short === undefined || k === short)
      .reduce((n, [, gs]) => n + gs.reduce((m, g) => m + g.ids.length, 0), 0);
  const allTotal = Object.values(totals)
    .flat()
    .reduce((n, g) => n + g.total, 0);
  const name = (id: string): string => id.slice(id.indexOf("/") + 1);
  const rows = [
    "<!DOCTYPE html>",
    '<html lang="en"><head><meta charset="utf-8"><title>V2 gradient sampler</title><style>',
    "body{font:13px/1.4 system-ui,sans-serif;background:#111216;color:#ddd;margin:24px 32px}",
    "h1{font-size:22px;margin:0 0 4px}h2{font-size:18px;margin:36px 0 2px;border-top:1px solid #2a2b31;padding-top:16px}",
    "h3{font-size:13px;font-weight:600;color:#aaa;margin:18px 0 6px}.sub{color:#888}",
    ".g{display:grid;grid-template-columns:repeat(6,minmax(0,1fr));gap:10px}",
    ".t div{height:64px;border-radius:6px;border:1px solid #33343a}",
    ".t span{display:block;margin-top:4px;color:#bbb;font-size:11px;overflow-wrap:anywhere}",
    ".cut{color:#777;font-size:11px;margin:4px 0 0}.note{background:#1a1b20;border:1px solid #2a2b31;border-radius:6px;padding:10px 14px;max-width:880px}",
    "</style></head><body>",
    "<h1>V2 gradient sampler</h1>",
    `<p class="sub">${count(picks)} of ${allTotal} gradients ship in VaultComponentsLib: at most ${picks.max} per group. ${esc(picks.generatedFrom)}.</p>`,
  ];
  if (compare) {
    rows.push(
      `<p class="note">Compared with ${compare.max} per group (DisplayVault's limit, ${count(compare)} gradients), the limit of ${picks.max} cuts ${count(compare) - count(picks)}. Each group lists the ones cut under its tiles. Groups of ${picks.max} or fewer lose nothing.</p>`,
    );
  }
  for (const pack of PACKS) {
    const groups = picks.packs[pack.short] ?? [];
    const packTotal = (totals[pack.short] ?? []).reduce((n, g) => n + g.total, 0);
    rows.push(
      `<h2>${esc(pack.label)}</h2><p class="sub">${count(picks, pack.short)} of ${packTotal} gradients, ${groups.length} groups${compare ? `; ${count(compare, pack.short)} at ${compare.max} per group` : ""}</p>`,
    );
    for (const g of groups) {
      const total = totals[pack.short]?.find((t) => t.group === g.group)?.total ?? g.ids.length;
      rows.push(
        `<h3>${esc(g.group)} <span class="sub">(${g.ids.length} of ${total})</span></h3><div class="g">`,
      );
      for (const id of g.ids) {
        rows.push(
          `<div class="t"><div style="background:${esc(values.get(id) ?? "none")}"></div><span>${esc(name(id))}</span></div>`,
        );
      }
      rows.push("</div>");
      const wider = compare?.packs[pack.short]?.find((c) => c.group === g.group);
      const cut = wider ? wider.ids.filter((id) => !g.ids.includes(id)) : [];
      if (cut.length > 0)
        rows.push(
          `<p class="cut">Cut vs ${compare?.max}: ${cut.map((id) => esc(name(id))).join(", ")}</p>`,
        );
    }
  }
  rows.push("</body></html>", "");
  return rows.join("\n");
}

// ------------------------------------------------------------------------------------------
// Command line
// ------------------------------------------------------------------------------------------

/** The value after `flag`, or undefined. Throws when the flag has no value. */
function arg(rest: string[], flag: string): string | undefined {
  const i = rest.indexOf(flag);
  if (i < 0) return undefined;
  const value = rest[i + 1];
  if (!value || value.startsWith("--")) throw new Error(`${flag} needs a value`);
  return value;
}

/** Throws on any --flag not in `known`. */
function onlyFlags(rest: string[], known: string[]): void {
  for (const flag of rest)
    if (flag.startsWith("--") && !known.includes(flag)) throw new Error(`unknown option ${flag}`);
}

function report({ files, bytes }: { files: string[]; bytes: number }): void {
  for (const file of files) console.log(`gradients: wrote ${file}`);
  console.log(`gradients: ${files.length} Lua files, ${bytes} bytes`);
}

const USAGE =
  "usage: bun scripts/gradients.ts pick [--max n] [--preview <file>] [--catalog <dir>] | build [--catalog <dir> | --offline] | check [--catalog <dir>]";

if (import.meta.main) {
  const [command, ...rest] = process.argv.slice(2);
  try {
    switch (command) {
      case "build": {
        onlyFlags(rest, ["--catalog", "--offline"]);
        const offline = rest.includes("--offline");
        const flag = arg(rest, "--catalog");
        if (offline && flag) throw new Error("--offline and --catalog cannot be used together");
        let catalog: string | null = null;
        if (!offline) {
          try {
            catalog = requireCatalog(flag);
          } catch (error) {
            throw new Error(
              `${(error as Error).message}. Without the catalog, run bun run gradients:build --offline to write the Lua from the committed ${SAMPLER_FILE}`,
            );
          }
        }
        const result = build(SOURCE_DIR, OUT_DIR, catalog);
        if (catalog)
          console.log(
            `gradients: refreshed ${join(SOURCE_DIR, SAMPLER_FILE)} and the licenses from the catalog`,
          );
        else console.log(`gradients: offline: built from ${join(SOURCE_DIR, SAMPLER_FILE)}`);
        report(result);
        break;
      }
      case "check": {
        onlyFlags(rest, ["--catalog"]);
        const catalog = findCatalog(arg(rest, "--catalog"));
        const problems = check(SOURCE_DIR, OUT_DIR, catalog);
        for (const problem of problems) console.error(problem);
        if (problems.length > 0) process.exit(1);
        console.log(
          catalog
            ? "gradients check: OK (also checked against the catalog)"
            : "gradients check: OK (no catalog found, so checked without it)",
        );
        break;
      }
      case "pick": {
        onlyFlags(rest, ["--max", "--preview", "--catalog"]);
        const maxArg = arg(rest, "--max");
        const max = maxArg === undefined ? MAX_PER_GROUP : Number(maxArg);
        // picks.json is what ships, so it never holds more than ADR-0033's ceiling. The preview
        // compares with DisplayVault's 8 on its own, without writing them.
        if (max > MAX_PER_GROUP)
          throw new Error(
            `--max ${max} is more than the ${MAX_PER_GROUP} per group ADR-0033 allows to ship`,
          );
        const catalog = requireCatalog(arg(rest, "--catalog"));
        const { picks, totals, missing } = pickAll(max, catalog);
        for (const [short, names] of Object.entries(missing))
          console.warn(`gradients: ${short}: unknown colors left out: ${names.join(", ")}`);
        const entries = readCatalog(catalog);
        makeSampler(picks, entries); // names every bad pick before anything is written
        writeFileSync(join(SOURCE_DIR, PICKS_FILE), renderPicks(picks));
        for (const pack of PACKS) {
          const n = (picks.packs[pack.short] ?? []).reduce((m, g) => m + g.ids.length, 0);
          const t = (totals[pack.short] ?? []).reduce((m, g) => m + g.total, 0);
          console.log(`gradients: ${pack.short}: ${n} of ${t}`);
        }
        console.log(`gradients: wrote ${join(SOURCE_DIR, PICKS_FILE)}`);
        report(build(SOURCE_DIR, OUT_DIR, catalog));
        console.log(`gradients: wrote ${join(SOURCE_DIR, SAMPLER_FILE)}`);
        const preview = arg(rest, "--preview");
        if (preview) {
          const compare =
            max === DISPLAYVAULT_MAX ? undefined : pickAll(DISPLAYVAULT_MAX, catalog).picks;
          writeFileSync(preview, renderPreview(picks, totals, valuesOf(entries), compare));
          console.log(`gradients: wrote ${preview}`);
        }
        break;
      }
      default:
        console.error(USAGE);
        process.exit(1);
    }
  } catch (error) {
    console.error(`gradients: ${(error as Error).message}`);
    process.exit(1);
  }
}
