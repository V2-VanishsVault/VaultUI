#!/usr/bin/env bun
/**
 * Extracts the gradient sampler DisplayVault stored (the owner's earlier project) into a JSON
 * fixture, so scripts/gradient-picks.test.ts can check that our port of DisplayVault's picker
 * picks the same gradients at the same limit (8 per group).
 *
 *   bun scripts/fixtures/extract-displayvault-picks.ts <DisplayVault>/app/DisplayVault/Palette/Gradients.lua
 *
 * Writes scripts/fixtures/displayvault-picks-8.json: { source, max, packs: { <DisplayVault pack
 * key>: [ { group, ids } ] } }, in the stored order. Only names and group labels are kept, no colors.
 */
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

export type Fixture = {
  source: string;
  max: number;
  packs: Record<string, { group: string; ids: string[] }[]>;
};

/** Reads DisplayVault's generated Gradients.lua. Throws on a line it does not expect. */
export function extract(lua: string): Fixture {
  const max = /at most (\d+) gradients from each group/.exec(lua);
  if (!max) throw new Error("no 'at most N gradients from each group' line");
  const packs: Fixture["packs"] = {};
  let pack: string | null = null;
  let group: { group: string; ids: string[] } | null = null;
  for (const line of lua.split("\n")) {
    const p = /^ {4}\{ key = "([A-Za-z]+)", label = "[^"]*", count = (\d+), sections = \{$/.exec(
      line,
    );
    if (p) {
      pack = p[1] as string;
      packs[pack] = [];
      continue;
    }
    const g = /^ {8}\{ label = "([^"]*)", list = \{$/.exec(line);
    if (g) {
      if (!pack) throw new Error(`group before a pack: ${line}`);
      group = { group: g[1] as string, ids: [] };
      (packs[pack] as { group: string; ids: string[] }[]).push(group);
      continue;
    }
    const e = /^ {12}\{ "([a-z0-9-]+)", "[^"]*", "[lrc]", "[0-9a-f ]+" \},$/.exec(line);
    if (e) {
      if (!group) throw new Error(`gradient before a group: ${line}`);
      group.ids.push(e[1] as string);
    }
  }
  // Each pack line states its count; hold the extraction to it.
  for (const m of lua.matchAll(/\{ key = "([A-Za-z]+)", label = "[^"]*", count = (\d+)/g)) {
    const got = (packs[m[1] as string] ?? []).reduce((n, s) => n + s.ids.length, 0);
    if (got !== Number(m[2]))
      throw new Error(`${m[1]}: read ${got} gradients, the file says ${m[2]}`);
  }
  return {
    source: "DisplayVault app/DisplayVault/Palette/Gradients.lua",
    max: Number(max[1]),
    packs,
  };
}

if (import.meta.main) {
  const path = process.argv[2];
  if (!path) {
    console.error("usage: bun scripts/fixtures/extract-displayvault-picks.ts <Gradients.lua>");
    process.exit(1);
  }
  const fixture = extract(readFileSync(path, "utf8"));
  const out = join(import.meta.dir, `displayvault-picks-${fixture.max}.json`);
  writeFileSync(out, `${JSON.stringify(fixture, null, 2)}\n`);
  const total = Object.values(fixture.packs)
    .flat()
    .reduce((n, s) => n + s.ids.length, 0);
  console.log(`wrote ${out}: ${total} gradients`);
}
