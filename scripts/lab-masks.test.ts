import { describe, expect, test } from "bun:test";
import { check, MASKS, MASKS_DIR, outputs, render } from "./lab-masks.ts";
import { decodeTga } from "./textures.ts";

function alphaAt(name: string, x: number, y: number): number {
  const m = MASKS.find((mask) => mask.name === name);
  if (!m) throw new Error(`no mask ${name}`);
  return render(m)[(y * m.width + x) * 4 + 3] ?? -1;
}

describe("lab masks", () => {
  test("the files on disk match what the script writes", () => {
    expect(check(MASKS_DIR)).toEqual([]);
  });

  test("lists every name the probes use", () => {
    expect(MASKS.map((m) => m.name)).toEqual([
      "corner-round-16",
      "corner-round-32",
      "corner-round-32x64",
      "corner-cut-16",
      "corner-cut-32",
      "corner-round-32-tr",
      "corner-round-32-bl",
      "corner-round-32-br",
      "corner-cut-32-tr",
      "corner-cut-32-bl",
      "corner-cut-32-br",
    ]);
  });

  test("are white alpha masks of the right size", () => {
    for (const [name, bytes] of outputs()) {
      const m = MASKS.find((mask) => `${mask.name}.tga` === name);
      const { width, height, rgba } = decodeTga(bytes);
      expect([width, height]).toEqual([m?.width ?? 0, m?.height ?? 0]);
      for (let i = 0; i < rgba.length; i += 4) {
        expect([rgba[i], rgba[i + 1], rgba[i + 2]]).toEqual([255, 255, 255]);
      }
    }
  });

  test("cut away the outer corner and keep the inner row and column solid", () => {
    expect(alphaAt("corner-round-32", 0, 0)).toBe(0);
    expect(alphaAt("corner-cut-32", 0, 0)).toBe(0);
    expect(alphaAt("corner-round-32x64", 0, 0)).toBe(0);
    for (const name of ["corner-round-32", "corner-cut-32", "corner-round-16", "corner-cut-16"]) {
      const size = name.endsWith("16") ? 16 : 32;
      for (let i = 0; i < size; i++) {
        expect(alphaAt(name, i, size - 1)).toBe(255);
        expect(alphaAt(name, size - 1, i)).toBe(255);
      }
    }
    expect(alphaAt("corner-round-32x64", 0, 63)).toBe(255);
    expect(alphaAt("corner-round-32x64", 31, 0)).toBe(255);
  });

  test("mirrors put the cut corner where the name says", () => {
    expect(alphaAt("corner-round-32-tr", 31, 0)).toBe(0);
    expect(alphaAt("corner-round-32-tr", 0, 0)).toBe(255);
    expect(alphaAt("corner-round-32-bl", 0, 31)).toBe(0);
    expect(alphaAt("corner-round-32-br", 31, 31)).toBe(0);
    expect(alphaAt("corner-cut-32-br", 31, 31)).toBe(0);
    expect(alphaAt("corner-cut-32-br", 0, 0)).toBe(255);
  });
});
