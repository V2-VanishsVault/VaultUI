/**
 * Tests for scripts/palette.ts: the generated Palette.lua against V2's own JSON, the family order,
 * determinism, the slot rule for roles, the staleness check, sync and the argument parser.
 */
import { afterEach, describe, expect, test } from "bun:test";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import {
  build,
  buildModel,
  check,
  FIXED_ROLE_PREFIXES,
  generate,
  generatePrimitives,
  LICENSE_FILE,
  LUA_FILE,
  luaKey,
  MODES,
  NOTICE_FILE,
  OUT_DIR,
  PALETTE_FILE,
  PRIMITIVE_FILES,
  PRIMITIVES_LUA_FILE,
  parseArgs,
  parseThemeValue,
  REM_UNITS,
  readPrimitives,
  SLOT_ROLES,
  SOURCE_DIR,
  STEPS,
  sync,
  THEME_FILES,
} from "./palette.ts";

type Json = Record<string, unknown>;
const readJson = (path: string): Json => JSON.parse(readFileSync(path, "utf8")) as Json;

/** Role -> "{color.azure.45}" straight from V2's theme file. */
function jsonTheme(mode: "dark" | "light"): Map<string, string> {
  const semantic = readJson(join(SOURCE_DIR, THEME_FILES[mode])).semantic as Json;
  const roles = new Map<string, string>();
  for (const [role, token] of Object.entries(semantic)) {
    if (role.startsWith("$")) continue;
    roles.set(role, (token as { $value: string }).$value);
  }
  return roles;
}

/** The lines of one `name = {` block in the generated Lua, up to its closing brace. */
function luaBlock(lua: string, header: string, indent: string): string[] {
  const lines = lua.split("\n");
  const start = lines.indexOf(header);
  if (start < 0) throw new Error(`no "${header}" in ${LUA_FILE}`);
  const end = lines.findIndex((line, i) => i > start && line === `${indent}}${indent ? "," : ""}`);
  return lines.slice(start + 1, end);
}

/** key -> fields of each `key = { a = "x", b = "y" },` line. */
function luaEntries(lines: string[]): Map<string, Record<string, string>> {
  const entries = new Map<string, Record<string, string>>();
  for (const line of lines) {
    const match = /^\s+(?:\["([a-z0-9-]+)"\]|([a-z][a-z0-9_]*)) = \{ (.*) \},$/.exec(line);
    if (!match) continue;
    const fields: Record<string, string> = {};
    for (const field of (match[3] as string).matchAll(/(\w+) = "([^"]*)"/g)) {
      fields[field[1] as string] = field[2] as string;
    }
    entries.set((match[1] ?? match[2]) as string, fields);
  }
  return entries;
}

/** slot -> V2's default family, from the generated Lua. */
function luaSlots(lua: string): Map<string, string> {
  const slots = new Map<string, string>();
  for (const line of luaBlock(lua, "V2.slots = {", "")) {
    const match = /^\s+([a-z]+) = "([a-z]+)",$/.exec(line);
    if (match) slots.set(match[1] as string, match[2] as string);
  }
  return slots;
}

/** Turns one generated entry back into the JSON reference it came from. */
function toReference(fields: Record<string, string>, slots: Map<string, string>): string {
  if (fields.role) return `{semantic.${fields.role}}`;
  const family = fields.slot ? slots.get(fields.slot) : fields.family;
  if (fields.color) return `{color.${fields.color}}`;
  return `{color.${family}.${fields.step}}`;
}

describe("the generated Palette.lua", () => {
  const lua = readFileSync(join(OUT_DIR, LUA_FILE), "utf8");

  test("holds V2's role map for both modes, exactly as V2's theme JSON has it", () => {
    const slots = luaSlots(lua);
    expect(slots.size).toBe(9);
    for (const mode of MODES) {
      const expected = jsonTheme(mode);
      const generated = luaEntries(luaBlock(lua, `    ${mode} = {`, "    "));
      expect(generated.size).toBe(expected.size);
      // Every role is in a slot, mirrors another role, or keeps a fixed V2 family by its prefix.
      const slotted = new Set(Object.values(SLOT_ROLES).flat());
      for (const [role, reference] of expected) {
        const placed =
          slotted.has(role) ||
          reference.startsWith("{semantic.") ||
          FIXED_ROLE_PREFIXES.some((prefix) => role.startsWith(prefix));
        expect(placed, `${mode} ${role}`).toBe(true);
      }
      for (const [role, reference] of expected) {
        const fields = generated.get(role);
        expect(fields, `${mode} ${role}`).toBeDefined();
        expect(toReference(fields as Record<string, string>, slots), `${mode} ${role}`).toBe(
          reference,
        );
      }
    }
  });

  test("lists exactly the families of V2's palette JSON, in V2's display order", () => {
    const color = readJson(join(SOURCE_DIR, PALETTE_FILE)).color as Json;
    const jsonFamilies = Object.keys(color)
      .filter((key) => !key.startsWith("$") && key !== "white" && key !== "black")
      .sort();
    const listed = [
      ...luaBlock(lua, "V2.families = {", "")
        .join("\n")
        .matchAll(/name = "([a-z]+)"/g),
    ].map((match) => match[1] as string);
    expect([...listed].sort()).toEqual(jsonFamilies);
    expect(listed.length).toBe(30);
    expect(listed[0]).toBe("crimson");
    expect(listed.at(-1)).toBe("neutral");
    // Every step of every family, plus white and black.
    expect(buildModel().oklch.size).toBe(30 * STEPS.length + 2);
  });

  test("is what the generator writes today, and the generator is deterministic", () => {
    const first = generate();
    expect(generate()).toBe(first);
    expect(lua).toBe(first);
    expect(first.startsWith("-- The V2 Color Palette as data")).toBe(true);
    expect(first).toContain("not under the repository's MIT license");
  });
});

/** Every top-level `name = value` of a flat Lua table block, as numbers. */
function luaNumbers(lines: string[]): Map<string, number> {
  const out = new Map<string, number>();
  for (const line of lines) {
    const match = /^\s+(?:\["([^"]+)"\]|([A-Za-z_][A-Za-z0-9_]*)) = (-?[\d.]+),$/.exec(line);
    if (match) out.set((match[1] ?? match[2]) as string, Number(match[3]));
  }
  return out;
}

/** V2's own values of one group, by token name, read straight from the JSON. */
function jsonGroup(
  file: string,
  group: string,
  pick: (value: unknown) => number,
): Map<string, number> {
  const json = readJson(join(SOURCE_DIR, file))[group] as Json;
  const out = new Map<string, number>();
  for (const [key, token] of Object.entries(json)) {
    if (!key.startsWith("$")) out.set(key, pick((token as { $value: unknown }).$value));
  }
  return out;
}

describe("the generated Primitives.lua", () => {
  const lua = readFileSync(join(OUT_DIR, PRIMITIVES_LUA_FILE), "utf8");
  const file = PRIMITIVE_FILES.primitives.file;
  const dimension = (value: unknown) => (value as { value: number }).value;

  test("holds V2's spacing, motion and opacity exactly as the JSON has them", () => {
    const sorted = (map: Map<string, number>) => [...map].sort(([a], [b]) => a.localeCompare(b));
    expect(sorted(luaNumbers(luaBlock(lua, "V2.spacing = {", "")))).toEqual(
      sorted(jsonGroup(file, "spacing", dimension)),
    );
    expect(sorted(luaNumbers(luaBlock(lua, "V2.motion = {", "")))).toEqual(
      sorted(jsonGroup(file, "motion", dimension)),
    );
    expect(sorted(luaNumbers(luaBlock(lua, "V2.opacity = {", "")))).toEqual(
      sorted(jsonGroup(file, "opacity", (value) => value as number)),
    );
  });

  test("holds the rem constant, the base radius and the type scale", () => {
    expect(lua).toContain(`V2.remUnits = ${REM_UNITS}`);
    expect(REM_UNITS).toBe(12);
    const layout = readJson(join(SOURCE_DIR, PRIMITIVE_FILES.layout.file)).layout as Json;
    expect(lua).toContain(`V2.radius = ${dimension((layout.radius as Json).$value)}`);
    const scale = readJson(join(SOURCE_DIR, PRIMITIVE_FILES.scale.file));
    const fluid = scale.fluid as Record<string, { $value: unknown }>;
    const model = readPrimitives();
    expect(model.type.baseMin).toBe(dimension(fluid.baseMin?.$value));
    expect(model.type.scaleMin).toBe(fluid.scaleMin?.$value as number);
    expect(model.type.steps.map((s) => s.step)).toEqual([-2, -1, 0, 1, 2, 3, 4, 5]);
    expect(lua).toContain('["3"] = { lineHeight = 1.25, letterSpacingEm = -0.015 },');
    expect(lua).toContain('["2xl"] = 3,');
    // The independent calculation the Lua tokens use: 12 * 1.2 ^ step, rounded.
    const names = luaNumbers(luaBlock(lua, "    names = {", "    "));
    const sizes = Object.fromEntries(
      [...names].map(([name, step]) => [name, Math.round(12 * 1.2 ** step)]),
    );
    expect(sizes).toEqual({
      xs: 8,
      sm: 10,
      base: 12,
      lg: 14,
      xl: 17,
      "2xl": 21,
      "3xl": 25,
      "4xl": 30,
    });
    expect(lua).toContain('headings = { "Fredoka", "sans-serif" },');
  });

  test("is what the generator writes today, and the generator is deterministic", () => {
    const first = generatePrimitives();
    expect(generatePrimitives()).toBe(first);
    expect(lua).toBe(first);
    expect(first).toContain("not under the repository's MIT license");
  });

  test("refuses primitives in units it cannot convert", () => {
    const temp = mkdtempSync(join(tmpdir(), "primitives-test-"));
    try {
      cpSync(SOURCE_DIR, temp, { recursive: true });
      const path = join(temp, file);
      writeFileSync(path, readFileSync(path, "utf8").replace('"unit": "ms"', '"unit": "s"'));
      expect(() => readPrimitives(temp)).toThrow('motion.fast is in "s"');
      cpSync(join(SOURCE_DIR, file), path);
      rmSync(join(temp, PRIMITIVE_FILES.fonts.file));
      expect(() => readPrimitives(temp)).toThrow(`there is no ${PRIMITIVE_FILES.fonts.file}`);
    } finally {
      rmSync(temp, { recursive: true, force: true });
    }
  });
});

describe("primitive validation and Lua keys", () => {
  const file = PRIMITIVE_FILES.primitives.file;
  const scaleFile = PRIMITIVE_FILES.scale.file;
  let temp = "";
  afterEach(() => {
    if (temp) rmSync(temp, { recursive: true, force: true });
    temp = "";
  });

  /** A copy of tools/v2-palette with `edit` applied to one JSON file. */
  function edited(name: string, edit: (json: Json) => void): string {
    temp = mkdtempSync(join(tmpdir(), "primitives-edit-"));
    cpSync(SOURCE_DIR, temp, { recursive: true });
    const path = join(temp, name);
    const json = readJson(path);
    edit(json);
    writeFileSync(path, JSON.stringify(json));
    return temp;
  }

  const rem = (value: number) => ({ $value: { value, unit: "rem" } });

  test("luaKey quotes Lua keywords and escapes quotes and backslashes", () => {
    expect(luaKey("fast")).toBe("fast");
    expect(luaKey("repeat")).toBe('["repeat"]');
    expect(luaKey("end")).toBe('["end"]');
    expect(luaKey("2xl")).toBe('["2xl"]');
    expect(luaKey('a"b\\c')).toBe('["a\\"b\\\\c"]');
  });

  test("a token named after a Lua keyword generates Lua that loads", () => {
    const dir = edited(file, (json) => {
      (json.motion as Json).repeat = { $value: { value: 1, unit: "ms" } };
      (json.opacity as Json).end = { $value: 0.4 };
    });
    const lua = generatePrimitives(dir);
    expect(lua).toContain('    ["repeat"] = 1,');
    expect(lua).toContain('    ["end"] = 0.4,');
    const luajit = Bun.which("luajit");
    if (luajit) {
      const run = Bun.spawnSync([luajit, "-e", `assert(loadstring(io.read("*a")))`], {
        stdin: new TextEncoder().encode(lua),
      });
      expect(run.stderr.toString()).toBe("");
      expect(run.exitCode).toBe(0);
    }
  });

  test("Tailwind's fractional and px spacing steps are accepted and sorted", () => {
    const dir = edited(file, (json) => {
      const spacing = json.spacing as Json;
      spacing.px = rem(0.0625);
      spacing["0.5"] = rem(0.125);
      spacing["1.5"] = rem(0.375);
    });
    const keys = readPrimitives(dir).spacing.map(([key]) => key);
    expect(keys).toEqual(["0.5", "1", "1.5", "2", "3", "4", "6", "8", "12", "16", "px"]);
    const lua = generatePrimitives(dir);
    expect(lua).toContain('    ["0.5"] = 0.125,');
    expect(lua).toContain('    ["px"] = 0.0625,');
    expect(() =>
      readPrimitives(edited(file, (json) => ((json.spacing as Json)["1/2"] = rem(1)))),
    ).toThrow('unexpected step "1/2"');
  });

  test("negative spacing or durations and a zero remRoot, base or ratio are refused", () => {
    expect(() =>
      readPrimitives(edited(file, (json) => ((json.spacing as Json)["1"] = rem(-1)))),
    ).toThrow("spacing.1 is negative");
    expect(() =>
      readPrimitives(
        edited(file, (json) => {
          (json.motion as Json).fast = { $value: { value: -5, unit: "ms" } };
        }),
      ),
    ).toThrow("motion.fast is negative");
    const fluid = (key: string, value: unknown) =>
      edited(scaleFile, (json) => {
        ((json.fluid as Json)[key] as Json).$value = value;
      });
    expect(() => readPrimitives(fluid("remRoot", { value: 0, unit: "px" }))).toThrow(
      "fluid.remRoot must be above 0",
    );
    expect(() => readPrimitives(fluid("baseMin", { value: 0, unit: "rem" }))).toThrow(
      "fluid.baseMin must be above 0",
    );
    expect(() => readPrimitives(fluid("scaleMin", -1.2))).toThrow("fluid.scaleMin must be above 0");
  });
});

describe("check and build", () => {
  let temp = "";
  afterEach(() => {
    if (temp) rmSync(temp, { recursive: true, force: true });
    temp = "";
  });

  /** A copy of tools/v2-palette and Palettes/V2 to change freely. */
  function copies(): { source: string; out: string } {
    temp = mkdtempSync(join(tmpdir(), "palette-test-"));
    const source = join(temp, "source");
    const out = join(temp, "out");
    cpSync(SOURCE_DIR, source, { recursive: true });
    cpSync(OUT_DIR, out, { recursive: true });
    return { source, out };
  }

  test("pass on the repository's files", () => {
    expect(check()).toEqual([]);
  });

  test("detect a stale Palette.lua, then build fixes it", () => {
    const { source, out } = copies();
    expect(check(source, out)).toEqual([]);
    const palettePath = join(source, PALETTE_FILE);
    const palette = readJson(palettePath);
    const azure = (palette.color as Json).azure as Json;
    ((azure["50"] as Json).$value as { components: number[] }).components[0] = 0.5;
    writeFileSync(palettePath, JSON.stringify(palette));
    expect(check(source, out).join("\n")).toContain("is stale");
    build(source, out);
    expect(check(source, out)).toEqual([]);
  });

  test("detect a changed theme, a hand edit, a missing file and a changed license", () => {
    const { source, out } = copies();
    const themePath = join(source, THEME_FILES.light);
    writeFileSync(
      themePath,
      readFileSync(themePath, "utf8").replace("{color.azure.45}", "{color.azure.40}"),
    );
    expect(check(source, out).join("\n")).toContain("is stale");
    build(source, out);

    writeFileSync(join(out, LUA_FILE), `${readFileSync(join(out, LUA_FILE), "utf8")}-- edited\n`);
    expect(check(source, out).join("\n")).toContain("is stale");
    rmSync(join(out, LUA_FILE));
    expect(check(source, out).join("\n")).toContain("is missing");
    build(source, out);

    writeFileSync(join(out, LICENSE_FILE), "changed");
    expect(check(source, out).join("\n")).toContain("differs from V2's");
    rmSync(join(out, NOTICE_FILE));
    expect(check(source, out).join("\n")).toContain(`has no ${NOTICE_FILE}`);
  });

  test("refuse a new V2 role that is in no slot, naming it and where to add it", () => {
    const { source, out } = copies();
    for (const mode of MODES) {
      const themePath = join(source, THEME_FILES[mode]);
      const theme = readJson(themePath);
      (theme.semantic as Json).sidebar = { $value: "{color.neutral.15}" };
      writeFileSync(themePath, JSON.stringify(theme));
    }
    expect(() => buildModel(source)).toThrow('the role "sidebar" is in no theme slot');
    expect(() => buildModel(source)).toThrow("SLOT_ROLES");
    expect(check(source, out).join("\n")).toContain("are invalid");
  });

  test("detect a stale Primitives.lua, then build fixes it", () => {
    const { source, out } = copies();
    const path = join(source, PRIMITIVE_FILES.primitives.file);
    writeFileSync(path, readFileSync(path, "utf8").replace('"value": 120', '"value": 150'));
    const problems = check(source, out).join("\n");
    expect(problems).toContain(`${PRIMITIVES_LUA_FILE} is stale`);
    expect(problems).not.toContain(`${LUA_FILE} is stale`);
    build(source, out);
    expect(check(source, out)).toEqual([]);
    expect(readFileSync(join(out, PRIMITIVES_LUA_FILE), "utf8")).toContain("fast = 150,");
    rmSync(join(out, PRIMITIVES_LUA_FILE));
    expect(check(source, out).join("\n")).toContain(`${PRIMITIVES_LUA_FILE} is missing`);
  });

  test("report a missing source LICENSE.md instead of crashing", () => {
    const { source, out } = copies();
    rmSync(join(source, LICENSE_FILE));
    expect(check(source, out).join("\n")).toContain(`has no ${LICENSE_FILE}`);
  });

  test("report invalid source files instead of crashing", () => {
    const { source, out } = copies();
    const themePath = join(source, THEME_FILES.dark);
    writeFileSync(
      themePath,
      readFileSync(themePath, "utf8").replace("{color.azure.65}", "{color.azure}"),
    );
    expect(check(source, out).join("\n")).toContain("are invalid");
  });

  test("sync copies V2's files from a tokens package and a product folder", () => {
    temp = mkdtempSync(join(tmpdir(), "palette-sync-"));
    const tokens = join(temp, "tokens");
    const product = join(temp, "product");
    const dest = join(temp, "dest");
    mkdirSync(join(tokens, "src", "color"), { recursive: true });
    mkdirSync(join(tokens, "src", "semantic"), { recursive: true });
    mkdirSync(join(product, "stylesheets"), { recursive: true });
    cpSync(join(SOURCE_DIR, PALETTE_FILE), join(tokens, "src", "color", PALETTE_FILE));
    for (const file of Object.values(THEME_FILES)) {
      cpSync(join(SOURCE_DIR, file), join(tokens, "src", "semantic", file));
    }
    for (const { file, folder } of Object.values(PRIMITIVE_FILES)) {
      mkdirSync(join(tokens, "src", folder), { recursive: true });
      cpSync(join(SOURCE_DIR, file), join(tokens, "src", folder, file));
    }
    cpSync(join(SOURCE_DIR, LICENSE_FILE), join(product, LICENSE_FILE));
    cpSync(
      join(SOURCE_DIR, "v2-color-palette-hex.css"),
      join(product, "stylesheets", "v2-color-palette-hex.css"),
    );
    const copied = sync({ tokens, product }, dest);
    expect(copied.sort()).toEqual(
      [
        PALETTE_FILE,
        ...Object.values(THEME_FILES),
        ...Object.values(PRIMITIVE_FILES).map((entry) => entry.file),
        LICENSE_FILE,
        "v2-color-palette-hex.css",
      ].sort(),
    );
    expect(generate(dest)).toBe(generate());
    expect(generatePrimitives(dest)).toBe(generatePrimitives());
    expect(() => sync({ tokens: join(temp, "nowhere") }, dest)).toThrow("none of");

    // Bad primitives are refused the same way, before anything is copied.
    const before0 = readFileSync(join(dest, PRIMITIVE_FILES.primitives.file), "utf8");
    const primitivesPath = join(tokens, "src", "semantic", PRIMITIVE_FILES.primitives.file);
    const goodPrimitives = readFileSync(primitivesPath, "utf8");
    writeFileSync(primitivesPath, goodPrimitives.replace('"unit": "ms"', '"unit": "s"'));
    expect(() => sync({ tokens }, dest)).toThrow("nothing was copied");
    expect(readFileSync(join(dest, PRIMITIVE_FILES.primitives.file), "utf8")).toBe(before0);
    writeFileSync(primitivesPath, goodPrimitives);

    // New tokens that do not build with the current files change nothing in dest.
    const before = readFileSync(join(dest, PALETTE_FILE), "utf8");
    const palettePath = join(tokens, "src", "color", PALETTE_FILE);
    const palette = readJson(palettePath);
    (palette.color as Json).zinc = (palette.color as Json).azure;
    writeFileSync(palettePath, JSON.stringify(palette));
    expect(() => sync({ tokens }, dest)).toThrow("nothing was copied");
    expect(() => sync({ tokens }, dest)).toThrow("Pass --product too");
    expect(readFileSync(join(dest, PALETTE_FILE), "utf8")).toBe(before);
    expect(generate(dest)).toBe(generate());
  });
});

describe("parsing", () => {
  test("theme values", () => {
    expect(parseThemeValue("{color.azure.45}")).toEqual({
      kind: "step",
      family: "azure",
      step: "45",
    });
    expect(parseThemeValue("{color.white}")).toEqual({ kind: "fixed", color: "white" });
    expect(parseThemeValue("{semantic.destructive}")).toEqual({
      kind: "role",
      role: "destructive",
    });
    for (const bad of ["{color.azure.5}", "{color.azure}", "azure-45", "{semantic.}"]) {
      expect(() => parseThemeValue(bad)).toThrow();
    }
  });

  test("command-line options", () => {
    expect(parseArgs(["--tokens", "a", "--product", "b"])).toEqual(
      new Map([
        ["tokens", "a"],
        ["product", "b"],
      ]),
    );
    expect(() => parseArgs(["--tokens"])).toThrow("needs a value");
    expect(() => parseArgs(["--tokens", "--product"])).toThrow("needs a value");
    expect(() => parseArgs(["tokens"])).toThrow("unexpected argument");
  });
});
