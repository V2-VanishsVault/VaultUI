#!/usr/bin/env bun
/**
 * The provenance check (ADR-0051): no font or texture we ship may be a byte-identical copy of a
 * file in the owner's reference folders.
 *
 *   bun run check:provenance
 *
 * Hashes every font and texture under addons/ and every file under ~/Downloads/ForeverForge_Fonts,
 * ~/Downloads/SmoothAnimatedBars and ~/Downloads/TrueTextures, and fails on any match. Reference
 * folders that do not exist are skipped, so the check is a no-op in CI. Only reference files whose
 * size equals a shipped file's size are hashed. The check reads bytes only; it never copies, renders
 * or prints a reference file's content.
 *
 * One kind of match is not a copy: an uncompressed TGA whose pixels are all the same color (our
 * generated `white.tga`, for example). Any program writes those bytes for that size and color, so
 * the match says nothing about where the file came from. Such matches are listed as notes.
 */
import { createHash } from "node:crypto";
import { existsSync, readdirSync, readFileSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { extname, join, resolve } from "node:path";

const ROOT = resolve(import.meta.dir, "..");
export const ADDONS_DIR = join(ROOT, "addons");

/** The reference folders ADR-0051 names. */
export const REFERENCE_DIRS = ["ForeverForge_Fonts", "SmoothAnimatedBars", "TrueTextures"].map(
  (name) => join(homedir(), "Downloads", name),
);

/** The files that count as fonts or textures. */
export const MEDIA_EXTENSIONS = new Set([
  ".ttf",
  ".otf",
  ".ttc",
  ".woff",
  ".woff2",
  ".tga",
  ".png",
  ".blp",
  ".jpg",
  ".jpeg",
]);

function walk(dir: string, out: string[] = []): string[] {
  for (const name of readdirSync(dir)) {
    const path = join(dir, name);
    const st = statSync(path, { throwIfNoEntry: false });
    if (!st) continue;
    if (st.isDirectory()) walk(path, out);
    else if (st.isFile()) out.push(path);
  }
  return out;
}

/** True for an uncompressed true-color TGA whose pixels are all identical. */
export function isUniformTga(bytes: Uint8Array): boolean {
  if (bytes.length < 18 || bytes[1] !== 0 || bytes[2] !== 2) return false;
  const width = (bytes[12] ?? 0) | ((bytes[13] ?? 0) << 8);
  const height = (bytes[14] ?? 0) | ((bytes[15] ?? 0) << 8);
  const bpp = bytes[16] ?? 0;
  if (bpp !== 24 && bpp !== 32) return false;
  const size = bpp / 8;
  const start = 18 + (bytes[0] ?? 0);
  const end = start + width * height * size;
  if (width === 0 || height === 0 || end > bytes.length) return false;
  for (let i = start + size; i < end; i++) {
    if (bytes[i] !== bytes[start + ((i - start) % size)]) return false;
  }
  return true;
}

const hash = (path: string) => createHash("sha256").update(readFileSync(path)).digest("hex");

export type ProvenanceResult = {
  problems: string[];
  notes: string[];
  skipped: string[];
  shipped: number;
};

export function checkProvenance(
  addonsDir: string = ADDONS_DIR,
  references: readonly string[] = REFERENCE_DIRS,
): ProvenanceResult {
  const shipped = existsSync(addonsDir)
    ? walk(addonsDir).filter((p) => MEDIA_EXTENSIONS.has(extname(p).toLowerCase()))
    : [];
  const bySize = new Map<number, string[]>();
  for (const path of shipped) {
    const size = statSync(path).size;
    const list = bySize.get(size) ?? [];
    list.push(path);
    bySize.set(size, list);
  }
  const shippedHash = new Map<string, string>();
  const hashOf = (path: string) => {
    let h = shippedHash.get(path);
    if (h === undefined) {
      h = hash(path);
      shippedHash.set(path, h);
    }
    return h;
  };
  const problems: string[] = [];
  const notes: string[] = [];
  const skipped: string[] = [];
  for (const ref of references) {
    if (!existsSync(ref) || !statSync(ref).isDirectory()) {
      skipped.push(ref);
      continue;
    }
    for (const path of walk(ref)) {
      const candidates = bySize.get(statSync(path).size);
      if (!candidates) continue;
      const h = hash(path);
      for (const ours of candidates) {
        if (hashOf(ours) !== h) continue;
        if (extname(ours).toLowerCase() === ".tga" && isUniformTga(readFileSync(ours))) {
          notes.push(
            `provenance: ${ours} matches ${path}, but both are one flat color; not a copy`,
          );
        } else {
          problems.push(`provenance: ${ours} is a copy of ${path} (ADR-0051)`);
        }
      }
    }
  }
  return { problems, notes, skipped, shipped: shipped.length };
}

if (import.meta.main) {
  const { problems, notes, skipped, shipped } = checkProvenance();
  for (const dir of skipped) console.log(`provenance: ${dir} not found; skipped`);
  for (const note of notes) console.log(note);
  for (const problem of problems) console.error(problem);
  if (problems.length > 0) process.exit(1);
  console.log(`provenance check: OK (${shipped} fonts and textures)`);
}
