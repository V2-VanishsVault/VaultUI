#!/usr/bin/env bun
/**
 * The V2 Color Palette as Lua data (ADR-0023, ADR-0024).
 *
 *   bun run palette:build      write Palette.lua and Primitives.lua (and copy V2's LICENSE.md)
 *                              from tools/v2-palette
 *   bun run check:palette      fail when Palette.lua, Primitives.lua or the license copy is stale
 *   bun run palette:sync --tokens <path to @v2/tokens> --product <path to the built V2 product>
 *                              refresh the copies in tools/v2-palette, then build
 *
 * tools/v2-palette holds V2's own files, copied unchanged: the palette and theme tokens (DTCG
 * JSON), the primitives, layout, type scale and font tokens, the HEX stylesheet (a test fixture,
 * and the source of V2's family display order) and V2's LICENSE.md. The generated
 * addons/VaultComponentsLib/Palettes/V2/Palette.lua and Primitives.lua hold V2's data in Lua and
 * carry V2's license, not MIT.
 *
 * Nothing here knows where the V2 repository lives: sync takes both paths as arguments.
 * `--from` is accepted as another name for `--tokens`.
 */
import {
  copyFileSync,
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

const ROOT = resolve(import.meta.dir, "..");
export const SOURCE_DIR = join(ROOT, "tools", "v2-palette");
export const OUT_DIR = join(ROOT, "addons", "VaultComponentsLib", "Palettes", "V2");

export const PALETTE_FILE = "palette.tokens.json";
export const THEME_FILES = { dark: "theme-dark.tokens.json", light: "theme-light.tokens.json" };
export const HEX_FILE = "v2-color-palette-hex.css";
export const LICENSE_FILE = "LICENSE.md";
export const NOTICE_FILE = "NOTICE.md";
export const LUA_FILE = "Palette.lua";

/** The 19 steps of every family, darkest first. */
export const STEPS = [
  "05",
  "10",
  "15",
  "20",
  "25",
  "30",
  "35",
  "40",
  "45",
  "50",
  "55",
  "60",
  "65",
  "70",
  "75",
  "80",
  "85",
  "90",
  "95",
] as const;

/** Families left out of the averages custom families are built from: they have no hue. */
export const ACHROMATIC = ["slate", "gray", "neutral"] as const;

/**
 * Theme slots (ADR-0023): the roles whose family the theme builder may change. The first role of
 * each slot names the slot's V2 default family. `error` mirrors `destructive` through V2's own
 * `{semantic.destructive}` reference, so it is in no slot.
 */
export const SLOT_ROLES: Readonly<Record<string, readonly string[]>> = {
  surface: [
    "background",
    "foreground",
    "card",
    "card-foreground",
    "popover",
    "popover-foreground",
    "muted",
    "muted-foreground",
    "border",
  ],
  primary: ["primary", "primary-foreground", "input", "ring"],
  highlight: ["accent", "accent-foreground"],
  secondary: ["secondary", "secondary-foreground"],
  tertiary: ["tertiary", "tertiary-foreground"],
  destructive: ["destructive", "destructive-foreground"],
  success: ["success", "success-foreground"],
  warning: ["warning", "warning-foreground"],
  info: ["info", "info-foreground"],
};

/**
 * Roles outside every slot that keep V2's own family whatever the theme says (ADR-0023): tints,
 * syntax colors and chart colors. Any other role must be in a slot or mirror another role, so a
 * role V2 adds later cannot quietly keep a slot's default family when the slot changes.
 */
export const FIXED_ROLE_PREFIXES = ["tint-", "syntax-", "chart-"] as const;

export type Mode = "dark" | "light";
export const MODES: readonly Mode[] = ["dark", "light"];

export type Oklch = [number, number, number];

/** One role's value in one mode, as Palette.lua stores it. */
export type RoleEntry =
  | { slot: string; step: string }
  | { slot: string; color: "white" | "black" }
  | { family: string; step: string }
  | { color: "white" | "black" }
  | { role: string };

export type Model = {
  families: { name: string; label: string }[];
  oklch: Map<string, Oklch>;
  slots: Map<string, string>;
  roles: string[];
  themes: Record<Mode, Map<string, RoleEntry>>;
  lightness: Map<string, number>;
  chroma: Map<string, number>;
};

type Json = Record<string, unknown>;

function readJson(path: string): Json {
  return JSON.parse(readFileSync(path, "utf8")) as Json;
}

function isOklchToken(value: unknown): value is { $value: { components: Oklch } } {
  const token = value as { $value?: { colorSpace?: string; components?: unknown } } | undefined;
  return (
    token?.$value?.colorSpace === "oklch" &&
    Array.isArray(token.$value.components) &&
    token.$value.components.length === 3 &&
    token.$value.components.every((n) => typeof n === "number" && Number.isFinite(n))
  );
}

/** Every family of palette.tokens.json with its 19 steps, plus white and black. */
export function readPalette(dir: string): {
  families: Map<string, Map<string, Oklch>>;
  white: Oklch;
  black: Oklch;
} {
  const color = readJson(join(dir, PALETTE_FILE)).color as Json | undefined;
  if (!color) throw new Error(`${PALETTE_FILE}: no "color" group`);
  const families = new Map<string, Map<string, Oklch>>();
  let white: Oklch | undefined;
  let black: Oklch | undefined;
  for (const [name, group] of Object.entries(color)) {
    if (name.startsWith("$")) continue;
    if (name === "white" || name === "black") {
      if (!isOklchToken(group)) throw new Error(`${PALETTE_FILE}: ${name} is not an OKLCH token`);
      if (name === "white") white = group.$value.components;
      else black = group.$value.components;
      continue;
    }
    if (!/^[a-z]+$/.test(name))
      throw new Error(`${PALETTE_FILE}: unexpected family name "${name}"`);
    const steps = new Map<string, Oklch>();
    for (const [step, token] of Object.entries(group as Json)) {
      if (step.startsWith("$")) continue;
      if (!(STEPS as readonly string[]).includes(step)) {
        throw new Error(`${PALETTE_FILE}: ${name} has an unexpected step "${step}"`);
      }
      if (!isOklchToken(token)) throw new Error(`${PALETTE_FILE}: ${name}-${step} is not OKLCH`);
      steps.set(step, token.$value.components);
    }
    for (const step of STEPS) {
      if (!steps.has(step)) throw new Error(`${PALETTE_FILE}: ${name} lacks step ${step}`);
    }
    families.set(name, steps);
  }
  if (!white || !black) throw new Error(`${PALETTE_FILE}: white or black is missing`);
  return { families, white, black };
}

/** Name -> "#rrggbb" for every color in V2's HEX stylesheet, in the stylesheet's order. */
export function readHexStylesheet(dir: string): Map<string, string> {
  const css = readFileSync(join(dir, HEX_FILE), "utf8");
  const colors = new Map<string, string>();
  for (const match of css.matchAll(/--([a-z]+(?:-\d\d)?):\s*#([0-9a-fA-F]{3}|[0-9a-fA-F]{6});/g)) {
    let hex = (match[2] as string).toLowerCase();
    if (hex.length === 3) hex = [...hex].map((c) => c + c).join("");
    colors.set(match[1] as string, `#${hex}`);
  }
  return colors;
}

/**
 * V2's family display order. V2's HEX stylesheet lists the families in that order (V2 builds it
 * from its PALETTE_FAMILY_ORDER), so it is read from there rather than copied by hand.
 */
export function familyOrder(dir: string, families: Iterable<string>): string[] {
  const order: string[] = [];
  for (const name of readHexStylesheet(dir).keys()) {
    const family = /^([a-z]+)-\d\d$/.exec(name)?.[1];
    if (family && !order.includes(family)) order.push(family);
  }
  const known = new Set(families);
  const listed = new Set(order);
  for (const family of known) {
    if (!listed.has(family)) throw new Error(`${HEX_FILE} does not list the family "${family}"`);
  }
  for (const family of listed) {
    if (!known.has(family))
      throw new Error(`${HEX_FILE} lists "${family}", which ${PALETTE_FILE} lacks`);
  }
  return order;
}

/** "{color.azure.45}" and friends, as written in V2's theme files. */
type RawValue =
  | { kind: "step"; family: string; step: string }
  | { kind: "fixed"; color: "white" | "black" }
  | { kind: "role"; role: string };

export function parseThemeValue(value: string): RawValue {
  const step = /^\{color\.([a-z]+)\.(\d\d)\}$/.exec(value);
  if (step) return { kind: "step", family: step[1] as string, step: step[2] as string };
  const fixed = /^\{color\.(white|black)\}$/.exec(value);
  if (fixed) return { kind: "fixed", color: fixed[1] as "white" | "black" };
  const role = /^\{semantic\.([a-z0-9-]+)\}$/.exec(value);
  if (role) return { kind: "role", role: role[1] as string };
  throw new Error(`theme value "${value}" is not a palette color, white, black or another role`);
}

/** Role -> raw value, in the file's order. */
export function readTheme(dir: string, mode: Mode): Map<string, RawValue> {
  const semantic = readJson(join(dir, THEME_FILES[mode])).semantic as Json | undefined;
  if (!semantic) throw new Error(`${THEME_FILES[mode]}: no "semantic" group`);
  const roles = new Map<string, RawValue>();
  for (const [role, token] of Object.entries(semantic)) {
    if (role.startsWith("$")) continue;
    const value = (token as { $value?: unknown }).$value;
    if (typeof value !== "string") throw new Error(`${THEME_FILES[mode]}: ${role} has no $value`);
    roles.set(role, parseThemeValue(value));
  }
  return roles;
}

const round = (n: number, digits: number): number => Number(n.toFixed(digits));

/** Everything Palette.lua holds, checked for consistency. */
export function buildModel(dir: string = SOURCE_DIR): Model {
  const palette = readPalette(dir);
  const order = familyOrder(dir, palette.families.keys());
  const families = order.map((name) => ({
    name,
    label: name.charAt(0).toUpperCase() + name.slice(1),
  }));

  const oklch = new Map<string, Oklch>();
  for (const name of order) {
    const steps = palette.families.get(name) as Map<string, Oklch>;
    for (const step of STEPS) oklch.set(`${name}-${step}`, steps.get(step) as Oklch);
  }
  oklch.set("white", palette.white);
  oklch.set("black", palette.black);

  const raw = { dark: readTheme(dir, "dark"), light: readTheme(dir, "light") };
  const roles = [...raw.dark.keys()];
  const lightRoles = new Set(raw.light.keys());
  if (roles.length !== lightRoles.size || roles.some((role) => !lightRoles.has(role))) {
    throw new Error("the dark and light themes do not define the same roles");
  }

  const slotOf = new Map<string, string>();
  for (const [slot, members] of Object.entries(SLOT_ROLES)) {
    for (const role of members) {
      if (!raw.dark.has(role)) throw new Error(`the themes lack the role "${role}" (slot ${slot})`);
      slotOf.set(role, slot);
    }
  }

  for (const role of roles) {
    if (slotOf.has(role)) continue;
    if (FIXED_ROLE_PREFIXES.some((prefix) => role.startsWith(prefix))) continue;
    if (MODES.every((mode) => (raw[mode].get(role) as RawValue).kind === "role")) continue;
    throw new Error(
      `the role "${role}" is in no theme slot. Add it to SLOT_ROLES in scripts/palette.ts ` +
        `(and to ADR-0023's slot table and VaultComponentsLib's theme specs), or, if it should ` +
        `keep V2's family whatever the theme, give it one of the FIXED_ROLE_PREFIXES`,
    );
  }

  // A slot's default is the family of its first role. Every family-valued role of the slot must
  // use that same family in both modes, or the slot would not be one family.
  const slots = new Map<string, string>();
  for (const [slot, members] of Object.entries(SLOT_ROLES)) {
    const first = raw.dark.get(members[0] as string) as RawValue;
    if (first.kind !== "step") throw new Error(`slot ${slot}: ${members[0]} is not a family color`);
    slots.set(slot, first.family);
    for (const mode of MODES) {
      for (const role of members) {
        const value = raw[mode].get(role) as RawValue;
        if (value.kind === "role")
          throw new Error(`slot ${slot}: ${role} (${mode}) refers to a role`);
        if (value.kind === "step" && value.family !== first.family) {
          throw new Error(
            `slot ${slot}: ${role} (${mode}) uses ${value.family}, not the slot's ${first.family}`,
          );
        }
      }
    }
  }

  const themes = { dark: new Map(), light: new Map() } as Record<Mode, Map<string, RoleEntry>>;
  for (const mode of MODES) {
    for (const role of roles) {
      const value = raw[mode].get(role) as RawValue;
      const slot = slotOf.get(role);
      let entry: RoleEntry;
      if (value.kind === "role") {
        if (!raw[mode].has(value.role))
          throw new Error(`${role} (${mode}) refers to "${value.role}"`);
        entry = { role: value.role };
      } else if (value.kind === "step") {
        if (!palette.families.has(value.family)) {
          throw new Error(`${role} (${mode}) uses the unknown family "${value.family}"`);
        }
        entry = slot ? { slot, step: value.step } : { family: value.family, step: value.step };
      } else {
        entry = slot ? { slot, color: value.color } : { color: value.color };
      }
      themes[mode].set(role, entry);
    }
  }

  // Custom families take V2's shape: per step, the average lightness of the chromatic families,
  // and their average chroma relative to each family's own peak, scaled so the peak step is 1.
  const chromatic = order.filter((name) => !(ACHROMATIC as readonly string[]).includes(name));
  const lightness = new Map<string, number>();
  const profile = new Map<string, number>();
  for (const step of STEPS) {
    let sumL = 0;
    let sumC = 0;
    for (const name of chromatic) {
      const steps = palette.families.get(name) as Map<string, Oklch>;
      const peak = Math.max(...STEPS.map((s) => (steps.get(s) as Oklch)[1]));
      const [l, c] = steps.get(step) as Oklch;
      sumL += l;
      sumC += peak > 0 ? c / peak : 0;
    }
    lightness.set(step, sumL / chromatic.length);
    profile.set(step, sumC / chromatic.length);
  }
  const peakProfile = Math.max(...profile.values());
  const chroma = new Map<string, number>();
  for (const step of STEPS) {
    lightness.set(step, round(lightness.get(step) as number, 4));
    chroma.set(step, round((profile.get(step) as number) / peakProfile, 4));
  }

  return { families, oklch, slots, roles, themes, lightness, chroma };
}

// ---------------------------------------------------------------------------------------------
// Lua output. Written the way StyLua formats it (4 spaces, double quotes, trailing commas, one
// entry per line), so `stylua --check` passes on the generated file unchanged.
// ---------------------------------------------------------------------------------------------

// Lua 5.1's reserved words: valid identifiers by the pattern, but not as bare table keys.
const LUA_KEYWORDS = new Set([
  "and",
  "break",
  "do",
  "else",
  "elseif",
  "end",
  "false",
  "for",
  "function",
  "if",
  "in",
  "local",
  "nil",
  "not",
  "or",
  "repeat",
  "return",
  "then",
  "true",
  "until",
  "while",
]);

/** A table key: bare when Lua allows it, else `["..."]` with quotes and backslashes escaped. */
export function luaKey(key: string): string {
  return /^[A-Za-z_][A-Za-z0-9_]*$/.test(key) && !LUA_KEYWORDS.has(key)
    ? key
    : `[${luaString(key)}]`;
}

function luaNumber(n: number): string {
  return String(Object.is(n, -0) ? 0 : n);
}

function luaEntry(entry: RoleEntry): string {
  const fields = Object.entries(entry).map(([key, value]) => `${key} = "${value}"`);
  return `{ ${fields.join(", ")} }`;
}

export function renderLua(model: Model): string {
  const lines: string[] = [];
  const push = (...more: string[]) => lines.push(...more);
  push(
    "-- The V2 Color Palette as data: V2's color families, white and black, and V2's dark and light themes.",
    "-- Generated by `bun run palette:build` from tools/v2-palette. Do not edit: change those files and rebuild.",
    "--",
    "-- V2 Color Palette by Vanish's Vault. (c) 2026 Vanish's Vault. Licensed under LICENSE.md in this folder,",
    "-- not under the repository's MIT license (ADR-0024). See NOTICE.md.",
    "local _, ns = ...",
    "local VCL = ns.VCL",
    "if not VCL then",
    "    return",
    "end",
    "",
    "local V2 = {}",
    "",
    "-- Families in V2's display order, with their display names.",
    "V2.families = {",
  );
  for (const family of model.families) {
    push(`    { name = "${family.name}", label = "${family.label}" },`);
  }
  push("}", "", "-- The steps of every family, darkest first.", "V2.steps = {");
  for (const step of STEPS) push(`    "${step}",`);
  push(
    "}",
    "",
    "-- Every color as OKLCH: lightness (0 to 1), chroma, hue in degrees. These are V2's definitive values.",
    "V2.oklch = {",
  );
  for (const [name, [l, c, h]] of model.oklch) {
    push(`    ${luaKey(name)} = { ${luaNumber(l)}, ${luaNumber(c)}, ${luaNumber(h)} },`);
  }
  push(
    "}",
    "",
    "-- The family each theme slot uses unless the theme names another.",
    "V2.slots = {",
  );
  for (const [slot, family] of model.slots) push(`    ${luaKey(slot)} = "${family}",`);
  push("}", "", "-- Theme roles in V2's order.", "V2.roles = {");
  for (const role of model.roles) push(`    "${role}",`);
  push(
    "}",
    "",
    "-- Each role in each mode is one of:",
    "--   { slot, step }    the slot's family at that step",
    "--   { slot, color }   white or black, as part of a slot",
    "--   { family, step }  a fixed V2 family at that step",
    "--   { color }         white or black",
    "--   { role }          the same color as another role",
    "V2.themes = {",
  );
  for (const mode of MODES) {
    push(`    ${mode} = {`);
    for (const role of model.roles) {
      push(`        ${luaKey(role)} = ${luaEntry(model.themes[mode].get(role) as RoleEntry)},`);
    }
    push("    },");
  }
  push(
    "}",
    "",
    "-- The shape of custom families, from V2's chromatic families (all but slate, gray and neutral):",
    "-- the average lightness at each step, and the average chroma relative to each family's peak,",
    "-- scaled so the highest step is 1.",
    "V2.custom = {",
    "    lightness = {",
  );
  for (const step of STEPS)
    push(`        ["${step}"] = ${luaNumber(model.lightness.get(step) as number)},`);
  push("    },", "    chroma = {");
  for (const step of STEPS)
    push(`        ["${step}"] = ${luaNumber(model.chroma.get(step) as number)},`);
  push("    },", "}", "", "ns.V2Palette = V2", "");
  return lines.join("\n");
}

/** The Palette.lua text for the source files in `dir`. Same input, same output. */
export function generate(dir: string = SOURCE_DIR): string {
  return renderLua(buildModel(dir));
}

// ---------------------------------------------------------------------------------------------
// V2's non-color primitives: spacing, the layout radius, elevation (shadows), motion, opacity,
// the type scale and the font families. Primitives.lua holds V2's raw values (rem, px, ms) plus
// one constant of ours, remUnits; VaultComponentsLib's Core/Tokens.lua turns them into UI units.
// ---------------------------------------------------------------------------------------------

/** The four V2 token files Primitives.lua is built from, and their folder under @v2/tokens/src. */
export const PRIMITIVE_FILES = {
  primitives: { file: "primitives.tokens.json", folder: "semantic" },
  layout: { file: "layout.tokens.json", folder: "semantic" },
  scale: { file: "scale.tokens.json", folder: "typography" },
  fonts: { file: "fonts.tokens.json", folder: "typography" },
} as const;

export const PRIMITIVES_LUA_FILE = "Primitives.lua";

/**
 * WoW has no rem and no viewport. One rem is this many UI units: 12, the size of WoW's standard
 * body text, standing in for the browser's 16 px. Ours, not V2's. It is written into
 * Primitives.lua as V2.remUnits, the one place to change it.
 */
export const REM_UNITS = 12;

export type Length = { value: number; unit: "rem" | "px" };
export type Shadow = {
  color: Oklch;
  alpha: number;
  offsetX: Length;
  offsetY: Length;
  blur: Length;
  spread: Length;
};
export type TypeStep = { step: number; lineHeight: number; letterSpacingEm?: number };
export type Primitives = {
  spacing: [string, number][];
  radius: number;
  elevation: [string, Shadow][];
  motion: [string, number][];
  opacity: [string, number][];
  type: {
    viewportMin: number;
    viewportMax: number;
    baseMin: number;
    baseMax: number;
    scaleMin: number;
    scaleMax: number;
    stepMin: number;
    stepMax: number;
    remRoot: number;
    steps: TypeStep[];
    names: [string, number][];
    tracking: [string, number][];
  };
  fonts: { families: [string, string[]][]; weights: [string, number][] };
};

const SHADOW_LENGTHS = ["offsetX", "offsetY", "blur", "spread"] as const;

function entries(group: unknown, where: string): [string, unknown][] {
  if (!group || typeof group !== "object" || Array.isArray(group)) {
    throw new Error(`${where} is missing or not a group`);
  }
  return Object.entries(group as Json).filter(([key]) => !key.startsWith("$"));
}

function tokenValue(token: unknown, where: string): unknown {
  const value = (token as { $value?: unknown } | undefined)?.$value;
  if (value === undefined) throw new Error(`${where} has no $value`);
  return value;
}

function finite(value: unknown, where: string): number {
  if (typeof value !== "number" || !Number.isFinite(value))
    throw new Error(`${where} is not a number`);
  return value;
}

function numberToken(token: unknown, where: string): number {
  return finite(tokenValue(token, where), where);
}

/** A DTCG dimension or duration ({ value, unit }) in one of the allowed units. */
function measure<U extends string>(
  raw: unknown,
  units: readonly U[],
  where: string,
): { value: number; unit: U } {
  const v = raw as { value?: unknown; unit?: unknown } | undefined;
  const value = finite(v?.value, `${where}.value`);
  if (!units.includes(v?.unit as U)) {
    throw new Error(`${where} is in "${String(v?.unit)}", not ${units.join(" or ")}`);
  }
  return { value, unit: v?.unit as U };
}

function measureToken<U extends string>(
  token: unknown,
  units: readonly U[],
  where: string,
): number {
  return measure(tokenValue(token, where), units, where).value;
}

const byNumber = (a: [string, unknown], b: [string, unknown]) => Number(a[0]) - Number(b[0]);

/** Everything Primitives.lua holds, read from V2's four files and checked. */
export function readPrimitives(dir: string = SOURCE_DIR): Primitives {
  const read = (name: keyof typeof PRIMITIVE_FILES) => {
    const file = PRIMITIVE_FILES[name].file;
    const path = join(dir, file);
    if (!existsSync(path)) throw new Error(`there is no ${file}`);
    return { file, json: readJson(path) };
  };
  const p = read("primitives");
  const pf = p.file;

  const spacing = entries(p.json.spacing, `${pf}: spacing`).map(
    ([key, token]): [string, number] => {
      // Tailwind's step names: whole ("4"), fractional ("0.5") and "px". The value is still rem.
      if (!/^(\d+(\.\d+)?|px)$/.test(key)) {
        throw new Error(`${pf}: spacing has an unexpected step "${key}"`);
      }
      const value = measureToken(token, ["rem"], `${pf}: spacing.${key}`);
      if (value < 0) throw new Error(`${pf}: spacing.${key} is negative`);
      return [key, value];
    },
  );
  // Numeric steps by value, then any named ones ("px") by name, so the output is deterministic.
  spacing.sort(([a], [b]) => {
    const na = Number(a);
    const nb = Number(b);
    if (Number.isNaN(na) || Number.isNaN(nb)) {
      if (Number.isNaN(na) !== Number.isNaN(nb)) return Number.isNaN(na) ? 1 : -1;
      return a < b ? -1 : a > b ? 1 : 0;
    }
    return na - nb;
  });

  const elevation = entries(p.json.elevation, `${pf}: elevation`).map(
    ([name, token]): [string, Shadow] => {
      const where = `${pf}: elevation.${name}`;
      const value = tokenValue(token, where) as Json;
      const color = value.color as { colorSpace?: unknown; components?: unknown; alpha?: unknown };
      if (!isOklchToken({ $value: color })) throw new Error(`${where}.color is not OKLCH`);
      const alpha = color.alpha === undefined ? 1 : finite(color.alpha, `${where}.color.alpha`);
      if (alpha < 0 || alpha > 1) throw new Error(`${where}.color.alpha is outside 0..1`);
      const lengths = {} as Record<(typeof SHADOW_LENGTHS)[number], Length>;
      for (const key of SHADOW_LENGTHS) {
        lengths[key] = measure(value[key], ["rem", "px"] as const, `${where}.${key}`);
      }
      return [name, { color: color.components as Oklch, alpha, ...lengths }];
    },
  );

  const motion = entries(p.json.motion, `${pf}: motion`).map(([name, token]): [string, number] => {
    const ms = measureToken(token, ["ms"], `${pf}: motion.${name}`);
    if (ms < 0) throw new Error(`${pf}: motion.${name} is negative`);
    return [name, ms];
  });

  const opacity = entries(p.json.opacity, `${pf}: opacity`).map(
    ([name, token]): [string, number] => {
      const value = numberToken(token, `${pf}: opacity.${name}`);
      if (value < 0 || value > 1) throw new Error(`${pf}: opacity.${name} is outside 0..1`);
      return [name, value];
    },
  );

  const l = read("layout");
  const layout = l.json.layout as Json | undefined;
  const radius = measureToken(layout?.radius, ["rem"], `${l.file}: layout.radius`);

  const s = read("scale");
  const sf = s.file;
  const fluid = s.json.fluid as Json | undefined;
  if (!fluid) throw new Error(`${sf}: no "fluid" group`);
  const px = (key: string) => measureToken(fluid[key], ["px"], `${sf}: fluid.${key}`);
  const rem = (key: string) => measureToken(fluid[key], ["rem"], `${sf}: fluid.${key}`);
  const num = (key: string) => numberToken(fluid[key], `${sf}: fluid.${key}`);
  // Divisors and bases of the conversion: zero or below would give NaN or nonsense sizes.
  for (const [key, value] of [
    ["remRoot", px("remRoot")],
    ["baseMin", rem("baseMin")],
    ["baseMax", rem("baseMax")],
    ["scaleMin", num("scaleMin")],
    ["scaleMax", num("scaleMax")],
  ] as const) {
    if (!(value > 0)) throw new Error(`${sf}: fluid.${key} must be above 0`);
  }
  const stepMin = num("stepMin");
  const stepMax = num("stepMax");
  if (!Number.isInteger(stepMin) || !Number.isInteger(stepMax) || stepMin > stepMax) {
    throw new Error(`${sf}: stepMin and stepMax must be whole numbers, stepMin first`);
  }
  const steps = entries(s.json.step, `${sf}: step`)
    .sort(byNumber)
    .map(([key, group]): TypeStep => {
      const step = Number(key);
      if (!/^-?\d+$/.test(key) || step < stepMin || step > stepMax) {
        throw new Error(`${sf}: step "${key}" is outside ${stepMin}..${stepMax}`);
      }
      const g = group as Json;
      const out: TypeStep = {
        step,
        lineHeight: numberToken(g.lineHeight, `${sf}: step.${key}.lineHeight`),
      };
      if (out.lineHeight < 1) throw new Error(`${sf}: step.${key}.lineHeight is below 1`);
      if (g.letterSpacingEm !== undefined) {
        out.letterSpacingEm = numberToken(g.letterSpacingEm, `${sf}: step.${key}.letterSpacingEm`);
      }
      return out;
    });
  for (let step = stepMin; step <= stepMax; step++) {
    if (!steps.some((entry) => entry.step === step))
      throw new Error(`${sf}: step ${step} is missing`);
  }
  const names = entries(s.json.tailwind, `${sf}: tailwind`).map(
    ([name, token]): [string, number] => {
      const step = numberToken(token, `${sf}: tailwind.${name}`);
      if (!Number.isInteger(step) || step < stepMin || step > stepMax) {
        throw new Error(
          `${sf}: tailwind.${name} names step ${step}, outside ${stepMin}..${stepMax}`,
        );
      }
      return [name, step];
    },
  );
  const tracking =
    s.json.tracking === undefined
      ? []
      : entries(s.json.tracking, `${sf}: tracking`).map(([name, token]): [string, number] => [
          name,
          numberToken(token, `${sf}: tracking.${name}`),
        ]);

  const f = read("fonts");
  const families = entries(f.json.font, `${f.file}: font`).map(
    ([name, token]): [string, string[]] => {
      const value = tokenValue(token, `${f.file}: font.${name}`);
      if (
        !Array.isArray(value) ||
        value.length === 0 ||
        !value.every((v) => typeof v === "string")
      ) {
        throw new Error(`${f.file}: font.${name} is not a list of family names`);
      }
      return [name, value as string[]];
    },
  );
  const weights = entries(f.json.weight, `${f.file}: weight`).map(
    ([name, token]): [string, number] => [name, numberToken(token, `${f.file}: weight.${name}`)],
  );

  return {
    spacing,
    radius,
    elevation,
    motion,
    opacity,
    type: {
      viewportMin: px("viewportMin"),
      viewportMax: px("viewportMax"),
      baseMin: rem("baseMin"),
      baseMax: rem("baseMax"),
      scaleMin: num("scaleMin"),
      scaleMax: num("scaleMax"),
      stepMin,
      stepMax,
      remRoot: px("remRoot"),
      steps,
      names,
      tracking,
    },
    fonts: { families, weights },
  };
}

function luaString(value: string): string {
  return `"${value.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;
}

function luaLength(length: Length): string {
  return `{ value = ${luaNumber(length.value)}, unit = "${length.unit}" }`;
}

export function renderPrimitivesLua(model: Primitives, remUnits: number = REM_UNITS): string {
  const lines: string[] = [];
  const push = (...more: string[]) => lines.push(...more);
  const t = model.type;
  push(
    "-- V2's primitives as data: spacing, the layout radius, elevation, motion, opacity, the type scale and fonts.",
    "-- Generated by `bun run palette:build` from tools/v2-palette. Do not edit: change those files and rebuild.",
    "-- Values are V2's own, in V2's units (rem, px, ms); Core/Tokens.lua turns them into UI units.",
    "--",
    "-- V2 Color Palette by Vanish's Vault. (c) 2026 Vanish's Vault. Licensed under LICENSE.md in this folder,",
    "-- not under the repository's MIT license (ADR-0024). See NOTICE.md.",
    "local _, ns = ...",
    "local VCL = ns.VCL",
    "if not VCL then",
    "    return",
    "end",
    "",
    "local V2 = {}",
    "",
    "-- Ours, not V2's: WoW has no rem, so one rem is this many UI units (12, WoW's standard body text,",
    "-- in place of the browser's 16 px). Every rem value below is multiplied by it, so changing this",
    "-- one number rescales every derived size. scripts/palette.ts (REM_UNITS) writes it.",
    `V2.remUnits = ${luaNumber(remUnits)}`,
    "",
    "-- Spacing steps in rem, by V2's step names.",
    "V2.spacing = {",
  );
  for (const [key, value] of model.spacing) push(`    [${luaString(key)}] = ${luaNumber(value)},`);
  push(
    "}",
    "",
    "-- The base corner radius in rem (V2's layout.radius). Tokens.lua derives the radius steps from it.",
    `V2.radius = ${luaNumber(model.radius)}`,
    "",
    "-- Shadows: an OKLCH color with its alpha, and lengths in rem or px.",
    "V2.elevation = {",
  );
  for (const [name, shadow] of model.elevation) {
    const [l, c, h] = shadow.color;
    push(
      `    ${luaKey(name)} = {`,
      `        color = { ${luaNumber(l)}, ${luaNumber(c)}, ${luaNumber(h)} },`,
      `        alpha = ${luaNumber(shadow.alpha)},`,
    );
    for (const key of SHADOW_LENGTHS) push(`        ${key} = ${luaLength(shadow[key])},`);
    push("    },");
  }
  push("}", "", "-- Durations in milliseconds.", "V2.motion = {");
  for (const [name, ms] of model.motion) push(`    ${luaKey(name)} = ${luaNumber(ms)},`);
  push("}", "", "-- Opacities, 0 to 1.", "V2.opacity = {");
  for (const [name, value] of model.opacity) push(`    ${luaKey(name)} = ${luaNumber(value)},`);
  push(
    "}",
    "",
    "-- V2's fluid modular type scale (Utopia style): step 0 is baseMin rem at viewportMin px, growing to",
    "-- baseMax rem at viewportMax px, and each step is scaleMin (scaleMax) times the one below. remRoot",
    "-- is the browser's px per rem. Per step: lineHeight (a multiple of the font size) and letterSpacingEm.",
    "-- `names` are V2's Tailwind names for the steps.",
    "V2.type = {",
    `    viewportMin = ${luaNumber(t.viewportMin)},`,
    `    viewportMax = ${luaNumber(t.viewportMax)},`,
    `    baseMin = ${luaNumber(t.baseMin)},`,
    `    baseMax = ${luaNumber(t.baseMax)},`,
    `    scaleMin = ${luaNumber(t.scaleMin)},`,
    `    scaleMax = ${luaNumber(t.scaleMax)},`,
    `    stepMin = ${luaNumber(t.stepMin)},`,
    `    stepMax = ${luaNumber(t.stepMax)},`,
    `    remRoot = ${luaNumber(t.remRoot)},`,
    "    steps = {",
  );
  for (const step of t.steps) {
    const fields = [`lineHeight = ${luaNumber(step.lineHeight)}`];
    if (step.letterSpacingEm !== undefined) {
      fields.push(`letterSpacingEm = ${luaNumber(step.letterSpacingEm)}`);
    }
    push(`        ["${step.step}"] = { ${fields.join(", ")} },`);
  }
  push("    },", "    names = {");
  for (const [name, step] of t.names) push(`        ${luaKey(name)} = ${luaNumber(step)},`);
  push("    },", "    tracking = {");
  for (const [name, value] of t.tracking) push(`        ${luaKey(name)} = ${luaNumber(value)},`);
  push(
    "    },",
    "}",
    "",
    "-- Font families (first choice first) and weights. Recorded only: nothing uses them yet.",
    "V2.fonts = {",
    "    families = {",
  );
  for (const [name, list] of model.fonts.families) {
    push(`        ${luaKey(name)} = { ${list.map(luaString).join(", ")} },`);
  }
  push("    },", "    weights = {");
  for (const [name, weight] of model.fonts.weights) {
    push(`        ${luaKey(name)} = ${luaNumber(weight)},`);
  }
  push("    },", "}", "", "ns.V2Primitives = V2", "");
  return lines.join("\n");
}

/** The Primitives.lua text for the source files in `dir`. Same input, same output. */
export function generatePrimitives(dir: string = SOURCE_DIR): string {
  return renderPrimitivesLua(readPrimitives(dir));
}

/**
 * Writes Palette.lua and Primitives.lua and copies V2's LICENSE.md beside them. Returns the Lua
 * files' paths. Both are generated before either is written, so bad sources change nothing.
 */
export function build(sourceDir: string = SOURCE_DIR, outDir: string = OUT_DIR): string[] {
  const lua = generate(sourceDir);
  const primitives = generatePrimitives(sourceDir);
  mkdirSync(outDir, { recursive: true });
  const target = join(outDir, LUA_FILE);
  const primitivesTarget = join(outDir, PRIMITIVES_LUA_FILE);
  writeFileSync(target, lua);
  writeFileSync(primitivesTarget, primitives);
  copyFileSync(join(sourceDir, LICENSE_FILE), join(outDir, LICENSE_FILE));
  return [target, primitivesTarget];
}

/** Every way the generated files are out of date; empty when they are current. */
export function check(sourceDir: string = SOURCE_DIR, outDir: string = OUT_DIR): string[] {
  const problems: string[] = [];
  const outputs: [string, string, () => string][] = [
    ["palette", LUA_FILE, () => generate(sourceDir)],
    ["primitives", PRIMITIVES_LUA_FILE, () => generatePrimitives(sourceDir)],
  ];
  for (const [label, file, make] of outputs) {
    let expected: string | null = null;
    try {
      expected = make();
    } catch (error) {
      problems.push(
        `${label}: the source files in ${sourceDir} are invalid: ${(error as Error).message}`,
      );
    }
    const target = join(outDir, file);
    if (expected !== null) {
      if (!existsSync(target))
        problems.push(`${label}: ${target} is missing; run bun run palette:build`);
      else if (readFileSync(target, "utf8") !== expected) {
        problems.push(`${label}: ${target} is stale; run bun run palette:build`);
      }
    }
  }
  const license = join(outDir, LICENSE_FILE);
  const sourceLicense = join(sourceDir, LICENSE_FILE);
  if (!existsSync(sourceLicense)) {
    problems.push(
      `palette: ${sourceDir} has no ${LICENSE_FILE}; run bun run palette:sync --product <dir>`,
    );
  } else if (!existsSync(license))
    problems.push(`palette: ${license} is missing; run bun run palette:build`);
  else if (readFileSync(license, "utf8") !== readFileSync(sourceLicense, "utf8")) {
    problems.push(`palette: ${license} differs from V2's; run bun run palette:build`);
  }
  for (const dir of [sourceDir, outDir]) {
    if (!existsSync(join(dir, NOTICE_FILE))) problems.push(`palette: ${dir} has no ${NOTICE_FILE}`);
  }
  return problems;
}

/** The first existing path among the candidates, or an error naming what was looked for. */
function findFile(base: string, candidates: string[]): string {
  for (const candidate of candidates) {
    const path = join(base, candidate);
    if (existsSync(path)) return path;
  }
  throw new Error(`none of ${candidates.join(", ")} exists under ${base}`);
}

/**
 * Copies V2's files into `dest`: the token files from the @v2/tokens package (its folder, or its
 * src folder) and the license and HEX stylesheet from the built V2 Color Palette product folder.
 * The new files are first put together with the current ones in a scratch folder and checked
 * there: when they do not build, nothing in `dest` changes. Returns the files it copied.
 */
export function sync(
  options: { tokens?: string; product?: string },
  dest: string = SOURCE_DIR,
): string[] {
  const staging = mkdtempSync(join(tmpdir(), "v2-palette-sync-"));
  try {
    if (existsSync(dest)) cpSync(dest, staging, { recursive: true });
    const copied = stage(options, staging);
    try {
      generate(staging);
      generatePrimitives(staging);
      if (!existsSync(join(staging, LICENSE_FILE))) throw new Error(`there is no ${LICENSE_FILE}`);
    } catch (error) {
      const message = (error as Error).message;
      let hint = "";
      if (!options.product && (message.includes(HEX_FILE) || message.includes(LICENSE_FILE))) {
        hint = ". Pass --product too: the HEX stylesheet and LICENSE.md come from the V2 product";
      } else if (!options.tokens) {
        hint = ". Pass --tokens too: the token files come from @v2/tokens";
      }
      throw new Error(`the new files do not build, so nothing was copied: ${message}${hint}`);
    }
    mkdirSync(dest, { recursive: true });
    for (const name of copied) copyFileSync(join(staging, name), join(dest, name));
    return copied;
  } finally {
    rmSync(staging, { recursive: true, force: true });
  }
}

/** Copies the files `options` name into `dir`. Returns their names. */
function stage(options: { tokens?: string; product?: string }, dir: string): string[] {
  const copied: string[] = [];
  const copy = (from: string, name: string) => {
    copyFileSync(from, join(dir, name));
    copied.push(name);
  };
  if (options.tokens) {
    const base = resolve(options.tokens);
    copy(findFile(base, [`src/color/${PALETTE_FILE}`, `color/${PALETTE_FILE}`]), PALETTE_FILE);
    for (const file of Object.values(THEME_FILES)) {
      copy(findFile(base, [`src/semantic/${file}`, `semantic/${file}`]), file);
    }
    for (const { file, folder } of Object.values(PRIMITIVE_FILES)) {
      copy(findFile(base, [`src/${folder}/${file}`, `${folder}/${file}`]), file);
    }
  }
  if (options.product) {
    const base = resolve(options.product);
    copy(findFile(base, [LICENSE_FILE]), LICENSE_FILE);
    copy(findFile(base, [`stylesheets/${HEX_FILE}`, HEX_FILE]), HEX_FILE);
  }
  return copied;
}

/** Reads `--name value` pairs. */
export function parseArgs(args: readonly string[]): Map<string, string> {
  const out = new Map<string, string>();
  for (let i = 0; i < args.length; i++) {
    const arg = args[i] as string;
    if (!arg.startsWith("--")) throw new Error(`unexpected argument "${arg}"`);
    const value = args[i + 1];
    if (value === undefined || value.startsWith("--")) throw new Error(`${arg} needs a value`);
    out.set(arg.slice(2), value);
    i++;
  }
  return out;
}

if (import.meta.main) {
  const [command, ...rest] = process.argv.slice(2);
  try {
    switch (command) {
      case "build":
        for (const file of build()) console.log(`palette: wrote ${file}`);
        break;
      case "check": {
        const problems = check();
        for (const problem of problems) console.error(problem);
        if (problems.length > 0) process.exit(1);
        console.log("palette check: OK");
        break;
      }
      case "sync": {
        const args = parseArgs(rest);
        const tokens = args.get("tokens") ?? args.get("from");
        const product = args.get("product");
        for (const key of args.keys()) {
          if (!["tokens", "from", "product"].includes(key))
            throw new Error(`unknown option --${key}`);
        }
        if (!tokens && !product) {
          throw new Error(
            "pass --tokens <path to @v2/tokens> and/or --product <path to the V2 product>",
          );
        }
        for (const file of sync({ tokens, product })) console.log(`palette: copied ${file}`);
        for (const file of build()) console.log(`palette: wrote ${file}`);
        break;
      }
      default:
        console.error(
          "usage: bun scripts/palette.ts build | check | sync --tokens <dir> --product <dir>",
        );
        process.exit(1);
    }
  } catch (error) {
    console.error(`palette: ${(error as Error).message}`);
    process.exit(1);
  }
}
