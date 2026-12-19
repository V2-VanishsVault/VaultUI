/**
 * The gradient sampler: which gradients of the six V2 gradient packs VaultComponentsLib ships.
 *
 * A port of the owner's own picker from DisplayVault (tools/DisplayVault/import_palette.py: pack(),
 * section_label(), oklab(), samples(), distance(), appeal(), pick()). It is kept faithful on
 * purpose, so at 8 per group it picks exactly the 838 gradients DisplayVault stored
 * (scripts/gradient-picks.test.ts checks this against scripts/fixtures/displayvault-picks-8.json):
 *
 *   - Groups are the sections of each pack's stylesheet (owner's catalog, ADR-0037), marked by
 *     comments like  /* ===== 🔥 FIRE GRADIENTS ===== *\/ ; the label drops the emoji and "GRADIENTS".
 *   - The picker sees what DisplayVault fed it, not scripts/gradients.ts's richer model: each
 *     gradient's stops as 6-digit hex, read in order from the stylesheet. var(--crimson-50) is the
 *     V2 Color Palette's hex (tools/v2-palette/v2-color-palette-hex.css); Rare Earth's own colors
 *     come from its stylesheet's rgb() tokens. Transparent stops are left out. Positions, angles and
 *     kinds are ignored: the stops are taken as evenly spaced.
 *   - pick(): the most pleasing gradient first (appeal()), then each next one the most unlike those
 *     taken so far (distance(), mean OKLab distance at 9 points, either direction), weighted toward
 *     the more pleasing (0.55 + 0.45 * rank). Near-copies (distance under 0.02) never both go in. The
 *     picks keep the stylesheet's order.
 *
 * Python details matter for an exact match: round() rounds halves to even, x ** (1/3) is pow(), and
 * sorted() is stable. All functions here are pure; reading files is left to the caller.
 */

/** The DisplayVault limit this port is checked against; VaultComponentsLib ships MAX_PER_GROUP. */
export const DISPLAYVAULT_MAX = 8;
/** At most this many gradients per group ship in VaultComponentsLib (owner's decision). */
export const MAX_PER_GROUP = 6;
/** Points along a gradient that are compared. */
export const SAMPLES = 9;
/** Two gradients closer than this (mean OKLab distance) are near-copies: only one is picked. */
export const NEAR_COPY = 0.02;

export type Item = {
  name: string;
  /** "Crimson Light": the name in title case, as DisplayVault shows it. */
  label: string;
  /** First letter of the CSS function: "l" linear, "r" radial, "c" conic. */
  shape: string;
  /** Hex colors ("e83240"), in order. */
  stops: string[];
};
export type Section = { label: string; list: Item[] };
export type Lab = [number, number, number];

// ------------------------------------------------------------------------------------------
// Reading a pack's stylesheet (DisplayVault's pack(), section_label(), stops_of())
// ------------------------------------------------------------------------------------------

const SECTION = /\/\*\s*=+\s*(.+?)\s*=+\s*\*\//g;
const GRADIENT = /--gradient-([a-z0-9-]+):\s*([\s\S]*?);/g;
const STOP = /var\(--([a-z0-9-]+)\)|rgba?\(([^)]*)\)|#([0-9a-fA-F]{6})\b|(transparent)/g;
const RARE_TOKEN = /--([a-z-]+)-(\d\d):\s*rgb\(\s*(\d+),\s*(\d+),\s*(\d+)\s*\)/g;
const HEX_TOKEN = /--([a-z0-9-]+):\s*#([0-9a-fA-F]{3}|[0-9a-fA-F]{6})\s*;/g;

const hex2 = (n: number): string => n.toString(16).padStart(2, "0");

/** "crimson-light" -> "Crimson Light" (Python's str.capitalize per word). */
export function titleWords(key: string): string {
  return key
    .split("-")
    .map((w) => (w ? (w[0] as string).toUpperCase() + w.slice(1).toLowerCase() : w))
    .join(" ");
}

/** Python's str.title() for ASCII: a letter is upper case after a non-letter, else lower case. */
function pyTitle(text: string): string {
  let out = "";
  let prevCased = false;
  for (const c of text) {
    const letter = /[A-Za-z]/.test(c);
    out += letter ? (prevCased ? c.toLowerCase() : c.toUpperCase()) : c;
    prevCased = letter;
  }
  return out;
}

/** "🔥 FIRE GRADIENTS" -> "Fire"; "Gentle Touch Collection" stays as written. */
export function sectionLabel(text: string): string {
  let t = text.replace(/[^\x20-\x7e]/g, "").trim();
  t = t.replace(/\s*GRADIENTS?$/i, "").trim();
  const isUpper = /[A-Za-z]/.test(t) && !/[a-z]/.test(t);
  return isUpper ? pyTitle(t) : t;
}

/** The V2 Color Palette's colors by name ("crimson-50", "white") from V2's HEX stylesheet. */
export function v2HexColors(css: string): Map<string, string> {
  const out = new Map<string, string>();
  for (const m of css.matchAll(HEX_TOKEN)) {
    let h = (m[2] as string).toLowerCase();
    if (h.length === 3) h = [...h].map((c) => c + c).join("");
    out.set(m[1] as string, h);
  }
  return out;
}

/** Rare Earth's own colors by name ("gold-50") from its stylesheet's rgb() tokens. */
export function rareEarthColors(css: string): Map<string, string> {
  const out = new Map<string, string>();
  for (const m of css.matchAll(RARE_TOKEN)) {
    out.set(`${m[1]}-${m[2]}`, hex2(Number(m[3])) + hex2(Number(m[4])) + hex2(Number(m[5])));
  }
  return out;
}

/** The hex stops of one CSS value, as DisplayVault read them. Unknown var() names go to `missing`. */
export function stopsOf(
  value: string,
  colors: Map<string, string>,
  missing: Set<string>,
): string[] {
  const out: string[] = [];
  for (const m of value.matchAll(STOP)) {
    const [, v, rgba, hexa, clear] = m;
    if (clear) continue;
    if (v) {
      const hex = colors.get(v);
      if (hex === undefined) {
        missing.add(v);
        continue;
      }
      out.push(hex);
    } else if (rgba !== undefined) {
      const parts = rgba.split(",").map((p) => p.trim());
      const num = (p: string): number => {
        const n = Number(p);
        if (p === "" || Number.isNaN(n)) throw new Error(`cannot read "${p}" in rgb(${rgba})`);
        return n;
      };
      if (parts.length === 4 && num(parts[3] as string) === 0) continue;
      out.push(
        parts
          .slice(0, 3)
          .map((p) => hex2(Math.trunc(num(p))))
          .join(""),
      );
    } else out.push((hexa as string).toLowerCase());
  }
  return out;
}

/** A pack's groups, in stylesheet order, each with its gradients (those with two or more stops). */
export function readSections(
  css: string,
  colors: Map<string, string>,
): { sections: Section[]; missing: string[] } {
  type Ev = { at: number; section?: string; gradient?: [string, string] };
  const events: Ev[] = [];
  for (const m of css.matchAll(SECTION)) events.push({ at: m.index, section: m[1] as string });
  for (const m of css.matchAll(GRADIENT))
    events.push({ at: m.index, gradient: [m[1] as string, m[2] as string] });
  events.sort((a, b) => a.at - b.at);
  const sections: Section[] = [];
  const missing = new Set<string>();
  let current: Section | null = null;
  for (const ev of events) {
    if (ev.section !== undefined) {
      current = { label: sectionLabel(ev.section), list: [] };
      sections.push(current);
      continue;
    }
    const [name, value] = ev.gradient as [string, string];
    const stops = stopsOf(value, colors, missing);
    if (stops.length < 2) continue;
    const shape = /^\s*(?:repeating-)?([a-z]+)-gradient/.exec(value);
    if (current === null) {
      current = { label: "Gradients", list: [] };
      sections.push(current);
    }
    current.list.push({
      name,
      label: titleWords(name),
      shape: ((shape?.[1] as string | undefined) ?? "linear")[0] as string,
      stops,
    });
  }
  return { sections: sections.filter((s) => s.list.length > 0), missing: [...missing].sort() };
}

// ------------------------------------------------------------------------------------------
// The picker (DisplayVault's oklab(), samples(), distance(), appeal(), pick())
// ------------------------------------------------------------------------------------------

/** Python's round() for the non-negative values here: halves go to the even neighbour. */
export function roundHalfEven(x: number): number {
  const f = Math.floor(x);
  const d = x - f;
  if (d > 0.5) return f + 1;
  if (d < 0.5) return f;
  return f % 2 === 0 ? f : f + 1;
}

/** sRGB bytes -> OKLab (L 0..1, a, b), with DisplayVault's matrices. */
export function oklab(r8: number, g8: number, b8: number): Lab {
  const lin = (c: number): number => {
    const v = c / 255;
    return v <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4;
  };
  const r = lin(r8);
  const g = lin(g8);
  const b = lin(b8);
  const l = (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b) ** (1 / 3);
  const m = (0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b) ** (1 / 3);
  const s = (0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b) ** (1 / 3);
  return [
    0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
  ];
}

const bytesOf = (hex: string): [number, number, number] => [
  Number.parseInt(hex.slice(0, 2), 16),
  Number.parseInt(hex.slice(2, 4), 16),
  Number.parseInt(hex.slice(4, 6), 16),
];

/** The gradient as a two-color texture chain draws it (stops evenly spaced, sRGB blend, rounded
 * to bytes), read at SAMPLES points, each in OKLab. */
export function samples(stops: string[]): Lab[] {
  const rgb = stops.map(bytesOf);
  const out: Lab[] = [];
  for (let k = 0; k < SAMPLES; k++) {
    const t = (k / (SAMPLES - 1)) * (rgb.length - 1);
    const i = Math.min(Math.trunc(t), rgb.length - 2);
    const f = t - i;
    const a = rgb[i] as number[];
    const b = rgb[i + 1] as number[];
    const c = [0, 1, 2].map((j) =>
      roundHalfEven((a[j] as number) + ((b[j] as number) - (a[j] as number)) * f),
    );
    out.push(oklab(c[0] as number, c[1] as number, c[2] as number));
  }
  return out;
}

const dist = (p: Lab, q: Lab): number =>
  Math.sqrt((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 + (p[2] - q[2]) ** 2);

/** How different two gradients look: the mean OKLab distance between matching points, either way
 * round (a flipped gradient is the same look). */
export function distance(a: Lab[], b: Lab[]): number {
  const mean = (x: Lab[], y: Lab[]): number => {
    let sum = 0;
    for (let i = 0; i < x.length; i++) sum += dist(x[i] as Lab, y[i] as Lab);
    return sum / x.length;
  };
  return Math.min(mean(a, b), mean(a, [...b].reverse()));
}

/** A rough score for how pleasing a gradient is: a clear but not harsh change in lightness (best
 * near 0.3), some color, no muddy gray middle, not too dark or too pale, few enough stops. */
export function appeal(points: Lab[], stops: string[]): number {
  const L = points.map((p) => p[0]);
  const C = points.map((p) => Math.hypot(p[1], p[2]));
  const sum = (xs: number[]): number => xs.reduce((s, x) => s + x, 0);
  const spread = Math.max(...L) - Math.min(...L);
  let score = 1 - Math.min(Math.abs(spread - 0.3) / 0.3, 1);
  score += 0.8 * Math.min(sum(C) / C.length / 0.14, 1);
  const dip = Math.min(C[0] as number, C[C.length - 1] as number) - Math.min(...C.slice(1, -1));
  score -= 0.7 * Math.min(Math.max(dip, 0) / 0.06, 1);
  const meanL = sum(L) / L.length;
  score -= 2.5 * Math.max(0.25 - meanL, 0) + 3 * Math.max(meanL - 0.93, 0);
  score += stops.length <= 5 ? 0.15 : 0;
  return score;
}

/** At most `max` of a group's gradients, in their original order (see the file comment). */
export function pick<T extends { stops: string[] }>(items: T[], max: number): T[] {
  if (items.length <= max) return items;
  const pts = items.map((it) => samples(it.stops));
  const raw = items.map((it, i) => appeal(pts[i] as Lab[], it.stops));
  const order = items.map((_, i) => i).sort((a, b) => (raw[a] as number) - (raw[b] as number));
  const rank = new Map<number, number>();
  order.forEach((i, r) => {
    rank.set(i, r / (items.length - 1));
  });
  const chosen = [order[order.length - 1] as number];
  while (chosen.length < max) {
    let best: number | null = null;
    let bestScore = -1;
    for (let i = 0; i < items.length; i++) {
      if (chosen.includes(i)) continue;
      let gap = Infinity;
      for (const j of chosen) gap = Math.min(gap, distance(pts[i] as Lab[], pts[j] as Lab[]));
      if (gap < NEAR_COPY) continue;
      const score = gap * (0.55 + 0.45 * (rank.get(i) as number));
      if (score > bestScore) {
        best = i;
        bestScore = score;
      }
    }
    if (best === null) break;
    chosen.push(best);
  }
  return [...chosen].sort((a, b) => a - b).map((i) => items[i] as T);
}

/** Every group's picks: [ { group, total, names } ] in stylesheet order. */
export function pickSections(
  sections: Section[],
  max: number,
): { group: string; total: number; names: string[] }[] {
  return sections.map((s) => ({
    group: s.label,
    total: s.list.length,
    names: pick(s.list, max).map((it) => it.name),
  }));
}
