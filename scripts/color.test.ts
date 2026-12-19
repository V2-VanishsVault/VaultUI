/**
 * Tests for scripts/color.ts: the OKLCH and sRGB conversions match V2's own HEX conversion of all
 * 572 palette colors, and round-trip.
 */
import { describe, expect, test } from "bun:test";
import {
  oklabToSrgb,
  oklchToSrgb,
  srgbToOklab,
  toByte,
  toGamma,
  toHex,
  toLinear,
} from "./color.ts";
import { readHexStylesheet, readPalette, SOURCE_DIR } from "./palette.ts";

describe("color conversion", () => {
  test("matches V2's HEX stylesheet for every palette color within 1/255", () => {
    const { families, white, black } = readPalette(SOURCE_DIR);
    const hex = readHexStylesheet(SOURCE_DIR);
    let count = 0;
    const compare = (name: string, oklch: [number, number, number]) => {
      const expected = hex.get(name);
      expect(expected, name).toBeDefined();
      const rgb = oklchToSrgb(...oklch);
      const want = [1, 3, 5].map((i) => Number.parseInt((expected as string).slice(i, i + 2), 16));
      for (let i = 0; i < 3; i++)
        expect(Math.abs(toByte(rgb[i] as number) - (want[i] as number))).toBeLessThanOrEqual(1);
      count++;
    };
    for (const [family, steps] of families)
      for (const [step, oklch] of steps) compare(`${family}-${step}`, oklch);
    compare("white", white);
    compare("black", black);
    expect(count).toBe(572);
  });

  test("sRGB to OKLab and back is lossless", () => {
    for (const rgb of [
      [0, 0, 0],
      [1, 1, 1],
      [1, 0, 0],
      [0.2, 0.5, 0.9],
    ] as const) {
      const back = oklabToSrgb(...srgbToOklab(...rgb));
      for (let i = 0; i < 3; i++) expect(back[i]).toBeCloseTo(rgb[i] as number, 6);
    }
  });

  test("gamma helpers invert each other, and hex formats bytes", () => {
    for (const x of [0, 0.001, 0.04, 0.5, 1]) expect(toGamma(toLinear(x))).toBeCloseTo(x, 9);
    expect(toHex([1, 0, 0.5])).toBe("#ff0080");
  });
});
