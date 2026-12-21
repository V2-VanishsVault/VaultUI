#!/usr/bin/env bun
/**
 * Candidate corner masks for VaultLab's shape probes (frames-and-windows.md F1, research 25). They
 * live in tools/VaultLab only, which is never released, so they sit outside the shipped texture
 * budget.
 *
 *   bun run lab:masks          write tools/VaultLab/Media/Masks/*.tga
 *   bun scripts/lab-masks.ts check   exit 1 when a file on disk differs from what would be written
 *
 * Every mask is an alpha mask: white RGB, the shape in the alpha channel, antialiased by 8 x 8
 * supersampling. The plain names have their shaped corner at the top-left. The inner row (the
 * bottom) and the inner column (the right) are fully opaque, so a mask clamped (CLAMP) beyond its
 * edges keeps everything outside the corner solid.
 *
 *   corner-round-N     a quarter disc of radius N, centered on the bottom-right corner
 *   corner-round-32x64 a quarter ellipse 32 wide by 64 tall, for the 12 x 24 case
 *   corner-cut-N       a 45 degree chamfer: opaque where x + y >= N
 *   <name>-tr, -bl, -br  the same mask mirrored to the top-right, bottom-left and bottom-right
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { encodeTga } from "./textures.ts";

const ROOT = resolve(import.meta.dir, "..");
export const MASKS_DIR = join(ROOT, "tools", "VaultLab", "Media", "Masks");

const SAMPLES = 8;

export type Corner = "tl" | "tr" | "bl" | "br";

export type Mask = {
  name: string;
  width: number;
  height: number;
  /** True when the point (x, y), in texels from the top-left, is inside the shape (tl corner). */
  inside: (x: number, y: number) => boolean;
  corner: Corner;
};

function round(width: number, height: number): Mask["inside"] {
  return (x, y) => {
    const dx = (width - x) / width;
    const dy = (height - y) / height;
    return dx * dx + dy * dy <= 1;
  };
}

function cut(size: number): Mask["inside"] {
  return (x, y) => x + y >= size;
}

function mask(
  name: string,
  width: number,
  height: number,
  inside: Mask["inside"],
  corner: Corner = "tl",
): Mask {
  return { name: corner === "tl" ? name : `${name}-${corner}`, width, height, inside, corner };
}

const MIRRORS: Corner[] = ["tr", "bl", "br"];

/** Every mask the lab uses, in file order. */
export const MASKS: readonly Mask[] = [
  mask("corner-round-16", 16, 16, round(16, 16)),
  mask("corner-round-32", 32, 32, round(32, 32)),
  mask("corner-round-32x64", 32, 64, round(32, 64)),
  mask("corner-cut-16", 16, 16, cut(16)),
  mask("corner-cut-32", 32, 32, cut(32)),
  ...MIRRORS.map((corner) => mask("corner-round-32", 32, 32, round(32, 32), corner)),
  ...MIRRORS.map((corner) => mask("corner-cut-32", 32, 32, cut(32), corner)),
];

/** The mask's RGBA pixels, top row first. */
export function render(m: Mask): Uint8Array {
  const { width, height } = m;
  const rgba = new Uint8Array(width * height * 4);
  const flipX = m.corner === "tr" || m.corner === "br";
  const flipY = m.corner === "bl" || m.corner === "br";
  for (let py = 0; py < height; py++) {
    for (let px = 0; px < width; px++) {
      // The pixel of the top-left shape this pixel mirrors.
      const sx = flipX ? width - 1 - px : px;
      const sy = flipY ? height - 1 - py : py;
      let alpha: number;
      if (sx === width - 1 || sy === height - 1) {
        alpha = 255; // the inner column and row stay solid for CLAMP
      } else {
        let hits = 0;
        for (let j = 0; j < SAMPLES; j++) {
          for (let i = 0; i < SAMPLES; i++) {
            if (m.inside(sx + (i + 0.5) / SAMPLES, sy + (j + 0.5) / SAMPLES)) hits++;
          }
        }
        alpha = Math.round((hits * 255) / (SAMPLES * SAMPLES));
      }
      const o = (py * width + px) * 4;
      rgba[o] = 255;
      rgba[o + 1] = 255;
      rgba[o + 2] = 255;
      rgba[o + 3] = alpha;
    }
  }
  return rgba;
}

/** File name -> bytes, for every mask. */
export function outputs(): Map<string, Uint8Array> {
  const out = new Map<string, Uint8Array>();
  for (const m of MASKS) out.set(`${m.name}.tga`, encodeTga(m.width, m.height, render(m)));
  return out;
}

/** Writes every mask into `dir`. Returns the file names. */
export function build(dir: string = MASKS_DIR): string[] {
  mkdirSync(dir, { recursive: true });
  const names: string[] = [];
  for (const [name, bytes] of outputs()) {
    writeFileSync(join(dir, name), bytes);
    names.push(name);
  }
  return names;
}

/** Every file in `dir` that is missing or differs from what build would write. */
export function check(dir: string = MASKS_DIR): string[] {
  const problems: string[] = [];
  for (const [name, bytes] of outputs()) {
    const path = join(dir, name);
    if (!existsSync(path)) {
      problems.push(`${name}: missing (run bun run lab:masks)`);
      continue;
    }
    if (!Buffer.from(readFileSync(path)).equals(Buffer.from(bytes))) {
      problems.push(`${name}: differs from scripts/lab-masks.ts (run bun run lab:masks)`);
    }
  }
  return problems;
}

if (import.meta.main) {
  if (process.argv[2] === "check") {
    const problems = check();
    for (const problem of problems) console.error(`lab-masks: ${problem}`);
    if (problems.length > 0) process.exit(1);
    console.log(`lab-masks: ${MASKS.length} masks OK`);
  } else {
    const names = build();
    console.log(`lab-masks: wrote ${names.length} masks to tools/VaultLab/Media/Masks`);
  }
}
