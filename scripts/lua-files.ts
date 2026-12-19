import { readdirSync, statSync } from "node:fs";
import { join } from "node:path";

/** Folders never scanned: third-party embeds, installs, caches and packages. */
const SKIP_DIRS = new Set(["node_modules", ".cache", "dist", ".git", "Libs"]);

/** Every .lua file under the given files or folders, sorted. */
export function luaFiles(paths: readonly string[]): string[] {
  const found: string[] = [];
  const walk = (path: string): void => {
    const stat = statSync(path);
    if (stat.isFile()) {
      if (path.endsWith(".lua")) found.push(path);
      return;
    }
    for (const entry of readdirSync(path)) {
      if (SKIP_DIRS.has(entry)) continue;
      walk(join(path, entry));
    }
  };
  for (const path of paths) walk(path);
  return found.sort();
}
