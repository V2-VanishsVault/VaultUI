#!/usr/bin/env bun
/**
 * The fonts VaultComponentsLib and VaultUI Media ship (ADR-0045, ADR-0046; spec docs/plan/vcl-media.md
 * sections 4.1 to 4.3).
 *
 *   bun run fonts:fetch     download every file in tools/fonts/fonts.json with its licence text, check
 *                           the hashes, and write Fonts/<Folder>/ (font, licence, NOTICE.md)
 *   bun run fonts:build     read the fetched fonts and write each target's Catalog.lua
 *   bun run check:fonts     hashes, versions, licences (from each file's own name table), licence and
 *                           NOTICE.md files, no unlisted or variable fonts, budgets, catalogs current
 *   bun scripts/fonts.ts pin    after changing a pin: download, and write sha256, licenceSha256,
 *                               zipSha256, version and fetched into fonts.json (nothing is written
 *                               to addons/)
 *
 * Every file is a static TTF the designer or foundry itself publishes in its own repository, pinned
 * to a commit, or a member of a release zip the family's own repository publishes (Fira Code ships
 * its TTFs only there). A zip pin records the zip's URL and SHA-256, the member's path and the
 * member's own SHA-256; fetch checks both hashes. The zip reader below is our own (stored and
 * deflated members, no zip64), using node:zlib for inflate. Nothing here changes a font: no renaming, subsetting or instancing (ADR-0045). The
 * TrueType reader below is our own and reads only the tables the catalog needs.
 */
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { basename, join, resolve } from "node:path";
import { inflateRawSync } from "node:zlib";

const ROOT = resolve(import.meta.dir, "..");
export const MANIFEST_PATH = join(ROOT, "tools", "fonts", "fonts.json");

export type Target = "core" | "media";
export type Licence = "OFL-1.1" | "Apache-2.0";
export type Group = "clean" | "condensed" | "mono" | "futuristic" | "fantasy";

export const TARGET_DIRS: Record<Target, string> = {
  core: join(ROOT, "addons", "VaultComponentsLib", "Media", "Fonts"),
  media: join(ROOT, "addons", "VaultUI_Media", "Fonts"),
};

/**
 * Font bytes each target may hold (font files only, binary units like the texture budgets). Raised
 * on 2026-12-19 by the owner's choice: core from 400 KiB to 496 KiB to hold Fredoka (473.1 KiB used),
 * media from 2 MiB to 3 MiB so Overpass, Public Sans and Fira Code keep Regular and Bold
 * (2,804.9 KiB used).
 */
export const BUDGETS: Record<Target, number> = {
  core: 496 * 1024,
  media: 3 * 1024 * 1024,
};

/**
 * The family whose x-height every other family's `scale` matches: Atkinson Hyperlegible Next,
 * measured from its regular file's OS/2 sxHeight (0.496 em in version 2.001). The spec's 0.743 is
 * that font's x-height over its cap height, not an em value, so it is not used.
 */
export const REFERENCE_FAMILY = "atkinson-next";
export const SCALE_MIN = 0.9;
export const SCALE_MAX = 1.1;

export const CATALOG_FILE = "Catalog.lua";
export const NOTICE_FILE = "NOTICE.md";
export const FONT_EXTENSIONS = [".ttf", ".otf", ".ttc", ".woff", ".woff2"];
const GROUPS: readonly Group[] = ["clean", "condensed", "mono", "futuristic", "fantasy"];
const LICENCES: readonly Licence[] = ["OFL-1.1", "Apache-2.0"];

export type FontEntry = {
  key: string;
  family: string;
  familyName: string;
  folder: string;
  /** The LibSharedMedia name, e.g. "Vault Atkinson Next Bold". */
  name: string;
  weight: number;
  group: Group;
  target: Target;
  repository: string;
  commit: string;
  url: string;
  /** The file's own nameID 5 string, e.g. "Version 2.001". */
  version: string;
  /** The date the pin was taken, YYYY-MM-DD. */
  fetched: string;
  sha256: string;
  licence: Licence;
  licenceUrl: string;
  /** The licence file's name in the family folder: OFL.txt, LICENSE.txt or LICENSE.md. */
  licenceFile: string;
  licenceSha256: string;
  /** Apache only, when upstream has a NOTICE file (Apache-2.0 section 4(d)). */
  noticeUrl?: string;
  noticeSha256?: string;
  /** A line for NOTICE.md about which licence file was taken. */
  licenceNote?: string;
  /** The family is meant for headings only (the Fonts page tags it). */
  headingsOnly?: boolean;
  /**
   * A release-zip pin: `url` is the zip (a release asset of `repository`), `zipSha256` the zip's
   * hash, `zipMember` the font's path inside it; `sha256` stays the font file's own hash.
   */
  zipSha256?: string;
  zipMember?: string;
};

export type Manifest = { $comment?: string; files: FontEntry[] };

// ---------------------------------------------------------------------------------------------
// Manifest

/** Every way the manifest's shape is wrong; empty when it is usable. */
export function validateManifest(manifest: Manifest): string[] {
  const problems: string[] = [];
  const keys = new Set<string>();
  const names = new Set<string>();
  const familyInfo = new Map<string, string>();
  const folderFile = new Map<string, string>();
  for (const e of manifest.files) {
    const where = `fonts.json ${e.key || "(no key)"}`;
    if (!/^[a-z0-9]+(-[a-z0-9]+)*$/.test(e.key)) problems.push(`${where}: bad key`);
    if (keys.has(e.key)) problems.push(`${where}: duplicate key`);
    keys.add(e.key);
    if (names.has(e.name)) problems.push(`${where}: duplicate LSM name "${e.name}"`);
    names.add(e.name);
    if (!e.name.startsWith("Vault ")) problems.push(`${where}: LSM name must start with "Vault "`);
    if (e.target !== "core" && e.target !== "media") problems.push(`${where}: bad target`);
    if (!GROUPS.includes(e.group)) problems.push(`${where}: bad group "${e.group}"`);
    if (!LICENCES.includes(e.licence))
      problems.push(`${where}: licence must be OFL-1.1 or Apache-2.0`);
    if (e.weight !== 400 && e.weight !== 700) problems.push(`${where}: weight must be 400 or 700`);
    if (!/^[A-Za-z0-9]+$/.test(e.folder)) problems.push(`${where}: bad folder`);
    if (!/^[0-9a-f]{40}$/.test(e.commit)) problems.push(`${where}: commit must be a full SHA`);
    const zipped = e.zipMember !== undefined;
    if (zipped) {
      const release = `${e.repository}/releases/download/`;
      if (!e.repository.startsWith("https://github.com/") || !e.url.startsWith(release)) {
        problems.push(
          `${where}: url must be a release asset of the entry's repository (${release})`,
        );
      } else if (!e.url.endsWith(".zip")) {
        problems.push(`${where}: a release-zip url must end in .zip`);
      }
      const member = e.zipMember ?? "";
      if (
        !member.toLowerCase().endsWith(".ttf") ||
        member.startsWith("/") ||
        member.split("/").some((part) => part === ".." || part === "")
      ) {
        problems.push(`${where}: zipMember must be a relative .ttf path inside the zip`);
      }
      if (e.zipSha256 === undefined) problems.push(`${where}: a release-zip pin needs zipSha256`);
    } else if (e.zipSha256 !== undefined) {
      problems.push(`${where}: zipSha256 needs zipMember`);
    }
    for (const [field, url] of [
      ["url", zipped ? undefined : e.url],
      ["licenceUrl", e.licenceUrl],
      ["noticeUrl", e.noticeUrl],
    ] as const) {
      if (url === undefined) continue;
      if (!url.startsWith("https://raw.githubusercontent.com/")) {
        problems.push(`${where}: ${field} must be a raw.githubusercontent.com URL`);
      } else if (url.includes("/google/fonts/")) {
        problems.push(
          `${where}: ${field} points at google/fonts, which is not a source (ADR-0045)`,
        );
      } else if (!url.includes(`/${e.commit}/`)) {
        problems.push(`${where}: ${field} is not pinned to the entry's commit`);
      }
    }
    if (!zipped && !e.url.toLowerCase().endsWith(".ttf"))
      problems.push(`${where}: url must be a .ttf file`);
    if (!/^(OFL\.txt|LICENSE|LICENSE\.txt|LICENSE\.md)$/.test(e.licenceFile)) {
      problems.push(`${where}: licenceFile must be OFL.txt, LICENSE, LICENSE.txt or LICENSE.md`);
    }
    if (e.licence === "Apache-2.0" && e.licenceFile !== "LICENSE.txt") {
      problems.push(`${where}: Apache-2.0 fonts ship LICENSE.txt`);
    }
    const info = `${e.familyName}|${e.group}|${e.folder}|${e.headingsOnly === true}`;
    const known = familyInfo.get(e.family);
    if (known !== undefined && known !== info) {
      problems.push(`${where}: family ${e.family} disagrees with an earlier entry`);
    }
    familyInfo.set(e.family, info);
    const folderKey = `${e.target}/${e.folder}`;
    const licInfo = `${e.family}|${e.licenceUrl}|${e.licenceFile}|${e.licenceSha256}|${e.noticeUrl ?? ""}`;
    const knownLic = folderFile.get(folderKey);
    if (knownLic !== undefined && knownLic !== licInfo) {
      problems.push(`${where}: folder ${folderKey} has two families or two licence texts`);
    }
    folderFile.set(folderKey, licInfo);
  }
  return problems;
}

export function readManifest(path: string = MANIFEST_PATH): Manifest {
  return JSON.parse(readFileSync(path, "utf8")) as Manifest;
}

/** The font's file name: the zip member's for a release-zip pin, else the URL's. */
export function fileName(entry: FontEntry): string {
  if (entry.zipMember !== undefined) return basename(entry.zipMember);
  return basename(new URL(entry.url).pathname);
}

export function fontPath(entry: FontEntry, dirs: Record<Target, string> = TARGET_DIRS): string {
  return join(dirs[entry.target], entry.folder, fileName(entry));
}

export function sha256(bytes: Uint8Array): string {
  return createHash("sha256").update(bytes).digest("hex");
}

// ---------------------------------------------------------------------------------------------
// Zip reader (our own; one member out of a release archive)

const le16 = (b: DataView, o: number) => b.getUint16(o, true);
const le32 = (b: DataView, o: number) => b.getUint32(o, true);

/**
 * The bytes of one member of a zip, found through the central directory. Stored (0) and deflated
 * (8) members only; refuses zip64, encrypted members and a size that disagrees with the directory.
 */
export function unzipMember(zip: Uint8Array, member: string): Uint8Array {
  const view = new DataView(zip.buffer, zip.byteOffset, zip.byteLength);
  let end = -1;
  for (let i = zip.length - 22; i >= Math.max(0, zip.length - 22 - 0xffff); i--) {
    if (le32(view, i) === 0x06054b50) {
      end = i;
      break;
    }
  }
  if (end < 0) throw new Error("not a zip: no end of central directory");
  const count = le16(view, end + 10);
  const cdOffset = le32(view, end + 16);
  if (count === 0xffff || cdOffset === 0xffffffff) throw new Error("zip64 archives are not read");
  const decoder = new TextDecoder();
  let at = cdOffset;
  for (let i = 0; i < count; i++) {
    if (at + 46 > zip.length || le32(view, at) !== 0x02014b50)
      throw new Error("not a zip: bad central directory");
    const flags = le16(view, at + 8);
    const method = le16(view, at + 10);
    const compressed = le32(view, at + 20);
    const size = le32(view, at + 24);
    const nameLength = le16(view, at + 28);
    const extraLength = le16(view, at + 30);
    const commentLength = le16(view, at + 32);
    const local = le32(view, at + 42);
    const name = decoder.decode(zip.subarray(at + 46, at + 46 + nameLength));
    at += 46 + nameLength + extraLength + commentLength;
    if (name !== member) continue;
    if (flags & 1) throw new Error(`zip member ${member} is encrypted`);
    if (local + 30 > zip.length || le32(view, local) !== 0x04034b50)
      throw new Error(`zip member ${member}: bad local header`);
    const start = local + 30 + le16(view, local + 26) + le16(view, local + 28);
    const data = zip.subarray(start, start + compressed);
    let out: Uint8Array;
    if (method === 0) out = new Uint8Array(data);
    else if (method === 8) out = new Uint8Array(inflateRawSync(data));
    else throw new Error(`zip member ${member}: compression method ${method} is not read`);
    if (out.length !== size)
      throw new Error(`zip member ${member}: ${out.length} bytes, the directory says ${size}`);
    return out;
  }
  throw new Error(`zip has no member ${member}`);
}

// ---------------------------------------------------------------------------------------------
// TrueType reader (our own; reads only what the catalog and the checks need)

export type FontInfo = {
  tables: Set<string>;
  names: Map<number, string>;
  unitsPerEm: number;
  weightClass: number;
  /** OS/2 sxHeight in em, or null when the OS/2 table is older than version 2 or has 0. */
  xHeight: number | null;
  variable: boolean;
  /** The glyph id for a code point (0 when missing). */
  glyph: (codePoint: number) => number;
  /** The advance width of a glyph id, in font units. */
  advance: (glyph: number) => number;
};

const u16 = (b: DataView, o: number) => b.getUint16(o);
const i16 = (b: DataView, o: number) => b.getInt16(o);
const u32 = (b: DataView, o: number) => b.getUint32(o);

function decodeUtf16BE(bytes: Uint8Array): string {
  let out = "";
  for (let i = 0; i + 1 < bytes.length; i += 2) {
    out += String.fromCharCode(((bytes[i] ?? 0) << 8) | (bytes[i + 1] ?? 0));
  }
  return out;
}

/** Parses an sfnt (TrueType or CFF-flavoured OpenType) file. Throws on anything else. */
export function readFont(bytes: Uint8Array): FontInfo {
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (bytes.length < 12) throw new Error("not a font: too short");
  const tag = u32(view, 0);
  if (tag !== 0x00010000 && tag !== 0x4f54544f && tag !== 0x74727565) {
    throw new Error("not a TrueType or OpenType font");
  }
  const count = u16(view, 4);
  const dir = new Map<string, { offset: number; length: number }>();
  for (let i = 0; i < count; i++) {
    const rec = 12 + i * 16;
    if (rec + 16 > bytes.length) throw new Error("not a font: table directory cut short");
    const name = String.fromCharCode(...bytes.subarray(rec, rec + 4));
    const offset = u32(view, rec + 8);
    const length = u32(view, rec + 12);
    if (offset + length > bytes.length) throw new Error(`not a font: table ${name} out of range`);
    dir.set(name, { offset, length });
  }
  const need = (t: string) => {
    const d = dir.get(t);
    if (!d) throw new Error(`font has no ${t} table`);
    return d;
  };

  // name: prefer Windows Unicode English (US), then any Windows Unicode, then Mac Roman English.
  const names = new Map<number, string>();
  const nameT = need("name");
  {
    const base = nameT.offset;
    const n = u16(view, base + 2);
    const strings = base + u16(view, base + 4);
    const rank = new Map<number, number>();
    for (let i = 0; i < n; i++) {
      const r = base + 6 + i * 12;
      const platform = u16(view, r);
      const encoding = u16(view, r + 2);
      const language = u16(view, r + 4);
      const nameId = u16(view, r + 6);
      const length = u16(view, r + 8);
      const offset = strings + u16(view, r + 10);
      let score = 0;
      if (platform === 3 && (encoding === 1 || encoding === 10)) score = language === 0x409 ? 3 : 2;
      else if (platform === 1 && encoding === 0 && language === 0) score = 1;
      if (score === 0 || (rank.get(nameId) ?? 0) >= score) continue;
      const raw = bytes.subarray(offset, offset + length);
      names.set(nameId, score >= 2 ? decodeUtf16BE(raw) : String.fromCharCode(...raw));
      rank.set(nameId, score);
    }
  }

  const head = need("head");
  const unitsPerEm = u16(view, head.offset + 18);

  let weightClass = 400;
  let xHeight: number | null = null;
  const os2 = dir.get("OS/2");
  if (os2) {
    weightClass = u16(view, os2.offset + 4);
    if (u16(view, os2.offset) >= 2 && os2.length >= 88) {
      const sx = i16(view, os2.offset + 86);
      if (sx > 0) xHeight = sx / unitsPerEm;
    }
  }

  // cmap: a Windows Unicode subtable, format 12 (full range) preferred over format 4 (BMP).
  const cmap = need("cmap");
  let lookup: (cp: number) => number = () => 0;
  {
    const n = u16(view, cmap.offset + 2);
    let best = -1;
    for (let i = 0; i < n; i++) {
      const r = cmap.offset + 4 + i * 8;
      const platform = u16(view, r);
      const encoding = u16(view, r + 2);
      const sub = cmap.offset + u32(view, r + 4);
      const format = u16(view, sub);
      const unicode = platform === 0 || (platform === 3 && (encoding === 1 || encoding === 10));
      if (!unicode) continue;
      const score = format === 12 ? 2 : format === 4 ? 1 : 0;
      if (score <= best) continue;
      if (format === 12) {
        const groups = u32(view, sub + 12);
        lookup = (cp) => {
          let lo = 0;
          let hi = groups - 1;
          while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            const g = sub + 16 + mid * 12;
            const start = u32(view, g);
            const end = u32(view, g + 4);
            if (cp < start) hi = mid - 1;
            else if (cp > end) lo = mid + 1;
            else return u32(view, g + 8) + (cp - start);
          }
          return 0;
        };
        best = score;
      } else if (format === 4) {
        const segX2 = u16(view, sub + 6);
        const ends = sub + 14;
        const starts = ends + segX2 + 2;
        const deltas = starts + segX2;
        const ranges = deltas + segX2;
        lookup = (cp) => {
          if (cp > 0xffff) return 0;
          for (let s = 0; s < segX2; s += 2) {
            if (cp > u16(view, ends + s)) continue;
            const start = u16(view, starts + s);
            if (cp < start) return 0;
            const delta = u16(view, deltas + s);
            const rangeOffset = u16(view, ranges + s);
            if (rangeOffset === 0) return (cp + delta) & 0xffff;
            const at = ranges + s + rangeOffset + (cp - start) * 2;
            const g = u16(view, at);
            return g === 0 ? 0 : (g + delta) & 0xffff;
          }
          return 0;
        };
        best = score;
      }
    }
  }

  const hhea = need("hhea");
  const hmtx = need("hmtx");
  const metrics = u16(view, hhea.offset + 34);
  const advance = (g: number) => {
    if (metrics === 0) return 0;
    const i = g < metrics ? g : metrics - 1;
    return u16(view, hmtx.offset + i * 4);
  };

  return {
    tables: new Set(dir.keys()),
    names,
    unitsPerEm,
    weightClass,
    xHeight,
    variable: dir.has("fvar"),
    glyph: lookup,
    advance,
  };
}

/** Russian letters: А..я, Ё and ё. The ruRU language mask needs all of them. */
export const CYRILLIC = [0x0401, 0x0451, ...Array.from({ length: 64 }, (_, i) => 0x0410 + i)];
export const COMMAND = 0x2318;

export function hasCyrillic(info: FontInfo): boolean {
  return CYRILLIC.every((cp) => info.glyph(cp) !== 0);
}

/** Digits 0 to 9 all present with one advance width. */
export function hasTabularDigits(info: FontInfo): boolean {
  const widths = new Set<number>();
  for (let cp = 0x30; cp <= 0x39; cp++) {
    const g = info.glyph(cp);
    if (g === 0) return false;
    widths.add(info.advance(g));
  }
  return widths.size === 1;
}

/** The licence a font's own name table (nameID 13 description, 14 URL) names, or null. */
export function licenceFromNames(names: Map<number, string>): Licence | null {
  const text = `${names.get(13) ?? ""}\n${names.get(14) ?? ""}`.toLowerCase();
  const ofl =
    text.includes("open font license") ||
    text.includes("openfontlicense.org") ||
    text.includes("scripts.sil.org/ofl");
  const apache = text.includes("apache license") || text.includes("apache.org/licenses");
  if (ofl === apache) return null;
  return ofl ? "OFL-1.1" : "Apache-2.0";
}

export function familyScale(xHeight: number, reference: number): number {
  const s = reference / xHeight;
  return Math.round(Math.min(SCALE_MAX, Math.max(SCALE_MIN, s)) * 1000) / 1000;
}

// ---------------------------------------------------------------------------------------------
// Catalog

export type Measured = {
  entry: FontEntry;
  bytes: number;
  cyrillic: boolean;
  command: boolean;
  tabular: boolean;
  xHeight: number | null;
};

export function measure(entry: FontEntry, bytes: Uint8Array): Measured {
  const info = readFont(bytes);
  return {
    entry,
    bytes: bytes.length,
    cyrillic: hasCyrillic(info),
    command: info.glyph(COMMAND) !== 0,
    tabular: hasTabularDigits(info),
    xHeight: info.xHeight,
  };
}

const luaString = (s: string) => `"${s.replace(/\\/g, "\\\\").replace(/"/g, '\\"')}"`;

/**
 * Each family's scale, from its regular weight in any target (else its first file), so a family
 * split across both AddOns gets one scale.
 */
export function familyScales(all: readonly Measured[]): Map<string, number> {
  const pick = new Map<string, Measured>();
  for (const m of all) {
    const known = pick.get(m.entry.family);
    if (!known || (m.entry.weight === 400 && known.entry.weight !== 400)) {
      pick.set(m.entry.family, m);
    }
  }
  const reference = pick.get(REFERENCE_FAMILY)?.xHeight;
  if (!reference)
    throw new Error(`fonts: no x-height for the reference family ${REFERENCE_FAMILY}`);
  const out = new Map<string, number>();
  for (const [family, m] of pick) {
    if (m.xHeight === null) throw new Error(`${m.entry.key}: no OS/2 x-height`);
    out.set(family, familyScale(m.xHeight, reference));
  }
  return out;
}

/** One target's Catalog.lua, formatted the way StyLua formats it. */
export function catalog(target: Target, all: readonly Measured[]): string {
  const scales = familyScales(all);
  const mine = all.filter((m) => m.entry.target === target);
  const lines = [
    target === "core"
      ? "-- VaultComponentsLib's core fonts (Media/Fonts), as data."
      : "-- VaultUI Media's curated fonts (Fonts), as data. Media.lua hands this table to VCL.Fonts.AddCatalog.",
    "-- Generated by `bun run fonts:build` from tools/fonts/fonts.json and the files themselves. Do not edit.",
    "-- file is relative to the Fonts folder; cyrillic, command (U+2318) and tabular are measured from each",
    "-- file's cmap and hmtx tables; scale = Atkinson Hyperlegible Next's x-height over the family's.",
    "local _, ns = ...",
    "",
    "local catalog = {",
    "    files = {",
  ];
  for (const m of mine) {
    const e = m.entry;
    const fields = [
      `key = ${luaString(e.key)}`,
      `name = ${luaString(e.name)}`,
      `family = ${luaString(e.family)}`,
      `weight = ${e.weight}`,
      `file = ${luaString(`${e.folder}\\${fileName(e)}`)}`,
      `cyrillic = ${m.cyrillic}`,
      `command = ${m.command}`,
      `tabular = ${m.tabular}`,
      `bytes = ${m.bytes}`,
      `licence = ${luaString(e.licence)}`,
    ];
    lines.push("        {");
    for (const f of fields) lines.push(`            ${f},`);
    lines.push("        },");
  }
  lines.push("    },", "    families = {");
  const families = [...new Set(mine.map((m) => m.entry.family))].sort();
  for (const family of families) {
    const members = mine.filter((m) => m.entry.family === family);
    const first = members[0]?.entry;
    if (!first) continue;
    const regular = members.find((m) => m.entry.weight === 400)?.entry.key;
    const bold = members.find((m) => m.entry.weight === 700)?.entry.key;
    const fields = [`label = ${luaString(first.familyName)}`, `group = ${luaString(first.group)}`];
    if (regular) fields.push(`regular = ${luaString(regular)}`);
    if (bold) fields.push(`bold = ${luaString(bold)}`);
    fields.push(`scale = ${scales.get(family)}`);
    if (first.headingsOnly) fields.push("headingsOnly = true");
    lines.push(`        [${luaString(family)}] = {`);
    for (const f of fields) lines.push(`            ${f},`);
    lines.push("        },");
  }
  lines.push(
    "    },",
    "}",
    "",
    "if ns then",
    "    ns.FontCatalog = catalog",
    "end",
    "",
    "return catalog",
    "",
  );
  return lines.join("\n");
}

// ---------------------------------------------------------------------------------------------
// NOTICE.md

export function notice(entries: readonly FontEntry[]): string {
  const first = entries[0];
  if (!first) throw new Error("notice: no entries");
  const lines = [
    `# ${first.familyName}`,
    "",
    "Unmodified copies of the files below, shipped under the font's own licence as an exception to",
    "our own-work rule (ADR-0045). Fetched by `bun run fonts:fetch` from tools/fonts/fonts.json.",
    "",
    `- Upstream: <${first.repository}>`,
    `- Licence: ${first.licence}, the text in \`${first.licenceFile}\` (from <${first.licenceUrl}>)`,
  ];
  if (first.noticeUrl) lines.push(`- Notice: \`NOTICE\` (from <${first.noticeUrl}>)`);
  const zips = new Map<string, FontEntry[]>();
  for (const e of entries) {
    if (e.zipMember === undefined) continue;
    const list = zips.get(e.url) ?? [];
    list.push(e);
    zips.set(e.url, list);
  }
  for (const [url, members] of zips) {
    const paths = members.map((e) => `\`${e.zipMember}\``).join(", ");
    lines.push(
      `- Release archive: <${url}> (SHA-256 \`${members[0]?.zipSha256 ?? ""}\`); the files are its ${paths}, unmodified`,
    );
  }
  if (first.licenceNote) lines.push(`- Note: ${first.licenceNote}`);
  lines.push(
    "",
    "| File | Version | Commit | Fetched | SHA-256 |",
    "| --- | --- | --- | --- | --- |",
  );
  for (const e of entries) {
    lines.push(
      `| \`${fileName(e)}\` | ${e.version} | \`${e.commit.slice(0, 12)}\` | ${e.fetched} | \`${e.sha256}\` |`,
    );
  }
  lines.push("");
  return lines.join("\n");
}

/** Entries grouped by target and folder, in manifest order. */
export function folders(manifest: Manifest): Map<string, FontEntry[]> {
  const out = new Map<string, FontEntry[]>();
  for (const e of manifest.files) {
    const k = `${e.target}/${e.folder}`;
    const list = out.get(k) ?? [];
    list.push(e);
    out.set(k, list);
  }
  return out;
}

// ---------------------------------------------------------------------------------------------
// Fetch, pin, build, check

export type Fetcher = (url: string) => Promise<Uint8Array>;

export const httpFetch: Fetcher = async (url) => {
  const res = await fetch(url, { redirect: "follow" });
  if (!res.ok) throw new Error(`${url}: HTTP ${res.status}`);
  return new Uint8Array(await res.arrayBuffer());
};

/**
 * Downloads everything into memory, checks every hash and the variable-font rule, then writes.
 * Throws, having written nothing, on any mismatch, empty pin or download failure.
 */
export async function fetchAll(
  manifest: Manifest,
  get: Fetcher = httpFetch,
  dirs: Record<Target, string> = TARGET_DIRS,
): Promise<string[]> {
  const shape = validateManifest(manifest);
  if (shape.length > 0) throw new Error(shape.join("\n"));
  const writes = new Map<string, Uint8Array>();
  const cache = new Map<string, Uint8Array>();
  const download = async (url: string) => {
    const known = cache.get(url);
    if (known) return known;
    const bytes = await get(url);
    cache.set(url, bytes);
    return bytes;
  };
  const problems: string[] = [];
  for (const e of manifest.files) {
    if (
      !e.sha256 ||
      !e.licenceSha256 ||
      (e.noticeUrl && !e.noticeSha256) ||
      (e.zipMember !== undefined && !e.zipSha256)
    ) {
      problems.push(`${e.key}: not pinned (empty sha256); run bun scripts/fonts.ts pin`);
      continue;
    }
    let font: Uint8Array;
    let source = e.url;
    if (e.zipMember !== undefined) {
      const zip = await download(e.url);
      if (sha256(zip) !== e.zipSha256) {
        problems.push(`${e.key}: ${e.url} does not match its zipSha256`);
        continue;
      }
      source = `${e.url} member ${e.zipMember}`;
      try {
        font = unzipMember(zip, e.zipMember);
      } catch (err) {
        problems.push(`${e.key}: ${(err as Error).message}`);
        continue;
      }
    } else {
      font = await download(e.url);
    }
    if (sha256(font) !== e.sha256) problems.push(`${e.key}: ${source} does not match its sha256`);
    else if (readFont(font).variable) problems.push(`${e.key}: is a variable font (fvar)`);
    writes.set(fontPath(e, dirs), font);
    const lic = await download(e.licenceUrl);
    if (sha256(lic) !== e.licenceSha256)
      problems.push(`${e.key}: ${e.licenceUrl} does not match its licenceSha256`);
    writes.set(join(dirs[e.target], e.folder, e.licenceFile), lic);
    if (e.noticeUrl) {
      const n = await download(e.noticeUrl);
      if (sha256(n) !== e.noticeSha256)
        problems.push(`${e.key}: ${e.noticeUrl} does not match its noticeSha256`);
      writes.set(join(dirs[e.target], e.folder, "NOTICE"), n);
    }
  }
  if (problems.length > 0) throw new Error(`fonts: nothing written\n${problems.join("\n")}`);
  for (const [k, entries] of folders(manifest)) {
    const [target, folder] = k.split("/") as [Target, string];
    writes.set(join(dirs[target], folder, NOTICE_FILE), new TextEncoder().encode(notice(entries)));
  }
  for (const [path, bytes] of writes) {
    mkdirSync(join(path, ".."), { recursive: true });
    writeFileSync(path, bytes);
  }
  return [...writes.keys()];
}

/** Downloads every file and returns the manifest with hashes, versions and dates filled in. */
export async function pin(
  manifest: Manifest,
  get: Fetcher = httpFetch,
  today = isoDate(),
): Promise<Manifest> {
  const files: FontEntry[] = [];
  const cache = new Map<string, Uint8Array>();
  const download = async (url: string) => {
    const known = cache.get(url);
    if (known) return known;
    const bytes = await get(url);
    cache.set(url, bytes);
    return bytes;
  };
  for (const e of manifest.files) {
    const archive = e.zipMember !== undefined ? await download(e.url) : undefined;
    const font =
      archive !== undefined && e.zipMember !== undefined
        ? unzipMember(archive, e.zipMember)
        : await download(e.url);
    const info = readFont(font);
    if (info.variable)
      throw new Error(`${e.key}: is a variable font (fvar); drop the family (ADR-0045)`);
    const fontSha = sha256(font);
    const next: FontEntry = { ...e, version: info.names.get(5) ?? "", sha256: fontSha };
    if (archive !== undefined) next.zipSha256 = sha256(archive);
    if (fontSha !== e.sha256 || !e.fetched) next.fetched = today;
    next.licenceSha256 = sha256(await download(e.licenceUrl));
    if (e.noticeUrl) next.noticeSha256 = sha256(await download(e.noticeUrl));
    files.push(next);
  }
  return { ...manifest, files };
}

/** The local date, YYYY-MM-DD. */
export function isoDate(d: Date = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

/** Reads every fetched font of the manifest. Throws when a file is missing. */
export function measureAll(
  manifest: Manifest,
  dirs: Record<Target, string> = TARGET_DIRS,
): Measured[] {
  return manifest.files.map((e) => measure(e, new Uint8Array(readFileSync(fontPath(e, dirs)))));
}

export function catalogs(
  manifest: Manifest,
  dirs: Record<Target, string> = TARGET_DIRS,
): Map<string, string> {
  const all = measureAll(manifest, dirs);
  const out = new Map<string, string>();
  for (const target of ["core", "media"] as const) {
    if (!manifest.files.some((e) => e.target === target)) continue;
    out.set(join(dirs[target], CATALOG_FILE), catalog(target, all));
  }
  return out;
}

export function build(
  manifest: Manifest = readManifest(),
  dirs: Record<Target, string> = TARGET_DIRS,
): string[] {
  const out = catalogs(manifest, dirs);
  for (const [path, text] of out) {
    mkdirSync(join(path, ".."), { recursive: true });
    writeFileSync(path, text);
  }
  return [...out.keys()];
}

function walk(dir: string): string[] {
  if (!existsSync(dir)) return [];
  const out: string[] = [];
  for (const name of readdirSync(dir)) {
    const p = join(dir, name);
    if (statSync(p).isDirectory()) out.push(...walk(p));
    else out.push(p);
  }
  return out;
}

/** Every way the fetched fonts, licences, notices and catalogs differ from the manifest. */
export function check(
  manifest: Manifest = readManifest(),
  dirs: Record<Target, string> = TARGET_DIRS,
  budgets: Record<Target, number> = BUDGETS,
): string[] {
  const problems = validateManifest(manifest).map((p) => `fonts: ${p}`);
  if (problems.length > 0) return problems;
  const listed = new Set(manifest.files.map((e) => fontPath(e, dirs)));
  const used: Record<Target, number> = { core: 0, media: 0 };
  let complete = true;
  for (const e of manifest.files) {
    const path = fontPath(e, dirs);
    if (!e.sha256) {
      problems.push(
        `fonts: ${e.key} is not pinned; run bun scripts/fonts.ts pin, then bun run fonts:fetch`,
      );
    }
    if (!existsSync(path)) {
      problems.push(`fonts: ${path} is missing; run bun run fonts:fetch`);
      complete = false;
      continue;
    }
    const bytes = new Uint8Array(readFileSync(path));
    used[e.target] += bytes.length;
    if (e.sha256 && sha256(bytes) !== e.sha256)
      problems.push(`fonts: ${path} does not match its sha256`);
    let info: FontInfo;
    try {
      info = readFont(bytes);
    } catch (err) {
      problems.push(`fonts: ${path}: ${(err as Error).message}`);
      complete = false;
      continue;
    }
    if (info.variable)
      problems.push(`fonts: ${path} is a variable font (fvar); only static files ship`);
    const named = licenceFromNames(info.names);
    if (named !== e.licence) {
      problems.push(
        `fonts: ${path} names licence ${named ?? "none"} in nameID 13/14, fonts.json says ${e.licence}`,
      );
    }
    if ((info.names.get(5) ?? "") !== e.version) {
      problems.push(
        `fonts: ${path} is "${info.names.get(5) ?? ""}", fonts.json says "${e.version}"`,
      );
    }
  }
  for (const [k, entries] of folders(manifest)) {
    const [target, folder] = k.split("/") as [Target, string];
    const dir = join(dirs[target], folder);
    const first = entries[0];
    if (!first) continue;
    const lic = join(dir, first.licenceFile);
    if (!existsSync(lic)) problems.push(`fonts: ${lic} is missing`);
    else if (
      first.licenceSha256 &&
      sha256(new Uint8Array(readFileSync(lic))) !== first.licenceSha256
    ) {
      problems.push(`fonts: ${lic} does not match its licenceSha256`);
    }
    if (first.licence === "Apache-2.0" && !existsSync(join(dir, "LICENSE.txt"))) {
      problems.push(`fonts: ${dir} holds Apache-2.0 fonts but no LICENSE.txt`);
    }
    if (first.noticeUrl && !existsSync(join(dir, "NOTICE")))
      problems.push(`fonts: ${dir}/NOTICE is missing`);
    const noticePath = join(dir, NOTICE_FILE);
    if (!existsSync(noticePath)) problems.push(`fonts: ${noticePath} is missing`);
    else if (readFileSync(noticePath, "utf8") !== notice(entries)) {
      problems.push(`fonts: ${noticePath} is stale; run bun run fonts:fetch`);
    }
  }
  for (const target of ["core", "media"] as const) {
    for (const path of walk(dirs[target])) {
      const lower = path.toLowerCase();
      if (FONT_EXTENSIONS.some((x) => lower.endsWith(x)) && !listed.has(path)) {
        problems.push(`fonts: ${path} is not listed in tools/fonts/fonts.json`);
      }
    }
    if (used[target] > budgets[target]) {
      problems.push(
        `fonts: ${target} fonts are ${used[target]} bytes, over the ${budgets[target]}-byte budget`,
      );
    }
  }
  if (complete) {
    for (const [path, text] of catalogs(manifest, dirs)) {
      if (!existsSync(path)) problems.push(`fonts: ${path} is missing; run bun run fonts:build`);
      else if (readFileSync(path, "utf8") !== text)
        problems.push(`fonts: ${path} is stale; run bun run fonts:build`);
    }
  }
  return problems;
}

if (import.meta.main) {
  const [command] = process.argv.slice(2);
  try {
    switch (command) {
      case "pin": {
        const next = await pin(readManifest());
        writeFileSync(MANIFEST_PATH, `${JSON.stringify(next, null, 2)}\n`);
        console.log(`fonts: pinned ${next.files.length} files in ${MANIFEST_PATH}`);
        break;
      }
      case "fetch": {
        const written = await fetchAll(readManifest());
        for (const path of written) console.log(`fonts: wrote ${path}`);
        console.log("fonts: now run bun run fonts:build");
        break;
      }
      case "build": {
        for (const path of build()) console.log(`fonts: wrote ${path}`);
        break;
      }
      case "check": {
        const problems = check();
        for (const problem of problems) console.error(problem);
        if (problems.length > 0) process.exit(1);
        console.log("fonts check: OK");
        break;
      }
      default:
        console.error("usage: bun scripts/fonts.ts fetch | build | check | pin");
        process.exit(1);
    }
  } catch (err) {
    console.error((err as Error).message);
    process.exit(1);
  }
}
