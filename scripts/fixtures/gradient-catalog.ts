/**
 * A tiny synthetic V2 gradient catalog for tests that must run without the owner's real one (CI).
 * It has the real catalog's layout (catalogPaths) and all six packs, each with two groups:
 * "One" with seven linear gradients (one more than MAX_PER_GROUP) and "Two" with a radial and a
 * conic one. Colors are plain hex, so the picker needs no palette file. No real pack data.
 */
import { mkdirSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { catalogPaths, PACKS } from "../gradients.ts";

export type FakeGradient = { name: string; value: string; kind: string };
export type FakePack = { group: string; gradients: FakeGradient[] }[];

const HEX = [
  "e83240",
  "f5a524",
  "2fbf71",
  "2a6fdb",
  "8e44ad",
  "1abc9c",
  "ffd5d5",
  "0b1f4d",
  "ff7f50",
];

/** The groups and gradients every fake pack starts with. */
export function fakePack(): FakePack {
  const one = Array.from({ length: 7 }, (_, i) => ({
    name: `one-${i + 1}`,
    value: `linear-gradient(90deg, #${HEX[i]}, #${HEX[(i + 3) % HEX.length]})`,
    kind: "linear",
  }));
  return [
    { group: "ONE GRADIENTS", gradients: one },
    {
      group: "TWO GRADIENTS",
      gradients: [
        {
          name: "two-1",
          value: "radial-gradient(circle at 25% 75%, #e83240, #0b1f4d)",
          kind: "radial",
        },
        {
          name: "two-2",
          value: "conic-gradient(from 90deg at 50% 50%, #2fbf71, #8e44ad)",
          kind: "conic",
        },
      ],
    },
  ];
}

/**
 * Writes a catalog into `dir`. `edit(short, pack)` may change a pack's groups before writing;
 * `extraCss(short)` adds raw stylesheet text that the JSON does not have.
 */
export function writeCatalog(
  dir: string,
  edit?: (short: string, pack: FakePack) => void,
  extraCss?: (short: string) => string,
): string {
  for (const pack of PACKS) {
    const groups = fakePack();
    edit?.(pack.short, groups);
    const paths = catalogPaths(pack.pack);
    const gradient: Record<string, unknown> = { $type: "gradient" };
    const css = [":root {"];
    for (const g of groups) {
      css.push(`  /* ===== ${g.group} ===== */`);
      for (const x of g.gradients) {
        gradient[x.name] = { $value: x.value, $extensions: { kind: x.kind } };
        css.push(`  --gradient-${x.name}: ${x.value};`);
      }
    }
    css.push(extraCss?.(pack.short) ?? "", "}", "");
    for (const rel of [paths.json, paths.css, paths.license])
      mkdirSync(dirname(join(dir, rel)), { recursive: true });
    writeFileSync(join(dir, paths.json), JSON.stringify({ gradient }, null, 2));
    writeFileSync(join(dir, paths.css), css.join("\n"));
    writeFileSync(join(dir, paths.license), `# Test license for ${pack.pack}\n`);
  }
  return dir;
}
