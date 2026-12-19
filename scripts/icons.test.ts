/**
 * Tests for scripts/icons.ts (the AddOn-list icons) and for every AddOn's "## IconTexture": it
 * must point at our own file inside the AddOn, never at Blizzard art such as the question mark.
 */
import { describe, expect, test } from "bun:test";
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { ADDONS } from "./addons.ts";
import { build, check, crc32, encodePng, ICONS, iconPath, render, SIZE } from "./icons.ts";
import { parseToc } from "./toc.ts";

const ROOT = resolve(import.meta.dir, "..");

describe("icons", () => {
  test("crc32 matches the PNG reference value", () => {
    expect(crc32(new TextEncoder().encode("IEND"))).toBe(0xae426082);
  });

  test("each icon is a 32 by 32 RGBA PNG, transparent in the corners, opaque in the middle", () => {
    for (const icon of ICONS) {
      const png = encodePng(render(icon));
      expect(png.subarray(1, 4).toString("latin1")).toBe("PNG");
      expect(png.readUInt32BE(16)).toBe(SIZE);
      expect(png.readUInt32BE(20)).toBe(SIZE);
      expect(png[25]).toBe(6);
      const rgba = render(icon);
      expect(rgba[3]).toBe(0);
      expect(rgba[((SIZE / 2) * SIZE + SIZE / 2) * 4 + 3]).toBe(255);
    }
  });

  test("the disc leaves a transparent margin, so filtering never reaches the edge", () => {
    for (const icon of ICONS) {
      const rgba = render(icon);
      for (let i = 0; i < SIZE; i++) {
        for (const [x, y] of [
          [i, 0],
          [i, SIZE - 1],
          [0, i],
          [SIZE - 1, i],
        ] as const) {
          expect(rgba[(y * SIZE + x) * 4 + 3]).toBe(0);
        }
      }
    }
  });

  test("every AddOn has a drawn icon, Lightning Bug included", () => {
    expect(ICONS.map((icon) => icon.addon).sort()).toEqual(ADDONS.map((a) => a.name).sort());
  });

  test("rendering is deterministic and the glyphs differ", () => {
    const [a, b] = ICONS;
    if (!a || !b) throw new Error("expected two icons");
    expect(encodePng(render(a)).equals(encodePng(render(a)))).toBe(true);
    expect(encodePng(render(a)).equals(encodePng(render(b)))).toBe(false);
  });

  test("check reports missing and stale icons, and passes after build", () => {
    const root = mkdtempSync(join(tmpdir(), "icons-"));
    try {
      expect(check(root).length).toBe(ICONS.length);
      build(root);
      expect(check(root)).toEqual([]);
      writeFileSync(iconPath(ICONS[0] as (typeof ICONS)[number], root), "x");
      expect(check(root)).toHaveLength(1);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });

  test("the committed icons are fresh", () => {
    expect(check()).toEqual([]);
  });
});

describe("## IconTexture", () => {
  for (const addon of ADDONS) {
    test(`${addon.name} points at its own icon file`, () => {
      const toc = parseToc(readFileSync(join(ROOT, addon.dir, `${addon.name}.toc`), "utf8"));
      const icon = toc.metadata.get("IconTexture") ?? "";
      const prefix = `Interface\\AddOns\\${addon.name}\\`;
      expect(icon.startsWith(prefix)).toBe(true);
      const file = join(ROOT, addon.dir, ...icon.slice(prefix.length).split("\\"));
      expect(existsSync(file)).toBe(true);
    });
  }
});
