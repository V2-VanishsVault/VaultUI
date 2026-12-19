/**
 * Tests for scripts/check-provenance.ts (ADR-0051), with fixture folders standing in for the
 * reference folders. No reference file is read.
 */
import { afterEach, describe, expect, test } from "bun:test";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { checkProvenance, isUniformTga } from "./check-provenance.ts";

const roots: string[] = [];
afterEach(() => {
  for (const dir of roots.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function fixture() {
  const root = mkdtempSync(join(tmpdir(), "provenance-test-"));
  roots.push(root);
  const addons = join(root, "addons");
  const ref = join(root, "reference");
  mkdirSync(join(addons, "Lib", "Media"), { recursive: true });
  mkdirSync(join(ref, "deep", "er"), { recursive: true });
  writeFileSync(join(addons, "Lib", "Media", "ours.tga"), "our own texture bytes");
  writeFileSync(join(addons, "Lib", "Media", "font.ttf"), "our own font bytes!!");
  writeFileSync(join(addons, "Lib", "Code.lua"), "same bytes as a reference file");
  writeFileSync(join(ref, "deep", "er", "theirs.tga"), "their texture bytes!!");
  writeFileSync(join(ref, "script.lua"), "same bytes as a reference file");
  return { addons, ref };
}

describe("check-provenance", () => {
  test("passes when nothing we ship matches a reference file", () => {
    const { addons, ref } = fixture();
    const result = checkProvenance(addons, [ref]);
    expect(result.problems).toEqual([]);
    expect(result.shipped).toBe(2);
  });

  test("fails on a byte-identical copy, under any name and depth", () => {
    const { addons, ref } = fixture();
    writeFileSync(join(addons, "Lib", "Media", "renamed.tga"), "their texture bytes!!");
    const result = checkProvenance(addons, [ref]);
    expect(result.problems.length).toBe(1);
    expect(result.problems[0]).toContain("renamed.tga");
    expect(result.problems[0]).toContain("theirs.tga");
  });

  test("a same-size file with other bytes passes", () => {
    const { addons, ref } = fixture();
    writeFileSync(join(addons, "Lib", "Media", "near.tga"), "their texture bytes??");
    expect(checkProvenance(addons, [ref]).problems).toEqual([]);
  });

  test("only fonts and textures count, not code", () => {
    const { addons, ref } = fixture();
    expect(checkProvenance(addons, [ref]).problems).toEqual([]);
  });

  test("missing reference folders are skipped", () => {
    const { addons, ref } = fixture();
    const missing = join(ref, "..", "not-here");
    const result = checkProvenance(addons, [missing]);
    expect(result.problems).toEqual([]);
    expect(result.skipped).toEqual([missing]);
  });

  test("a one-color TGA that matches is a note, not a problem", () => {
    const { addons, ref } = fixture();
    const flat = (rgba: number[]) => {
      const header = [0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 0, 2, 0, 32, 8];
      return new Uint8Array([...header, ...rgba, ...rgba, ...rgba, ...rgba]);
    };
    writeFileSync(join(addons, "Lib", "Media", "white.tga"), flat([255, 255, 255, 255]));
    writeFileSync(join(ref, "Square.tga"), flat([255, 255, 255, 255]));
    const result = checkProvenance(addons, [ref]);
    expect(result.problems).toEqual([]);
    expect(result.notes.length).toBe(1);
    const mixed = flat([255, 255, 255, 255]);
    mixed[18] = 0;
    expect(isUniformTga(mixed)).toBe(false);
    writeFileSync(join(addons, "Lib", "Media", "white.tga"), mixed);
    writeFileSync(join(ref, "Square.tga"), mixed);
    expect(checkProvenance(addons, [ref]).problems.length).toBe(1);
  });
});
