import { getStagedFiles } from "./staged.ts";

const BLOCKED_BASENAMES = new Set(["credentials.json", "id_ed25519", "id_rsa"]);
const BLOCKED_EXTENSIONS = [".p12", ".pem", ".pfx", ".key"];

/**
 * Paths that must never be committed: local env files and keys. The store upload tokens
 * (CurseForge, Wago) live only in the repository's Actions secrets.
 */
export function findBlockedFiles(files: readonly string[]): string[] {
  return files.filter((file) => {
    const basename = file.replaceAll("\\", "/").split("/").at(-1)?.toLowerCase() ?? "";
    if (basename === ".env.example") return false;
    if (basename === ".env" || basename.startsWith(".env.")) return true;
    if (BLOCKED_BASENAMES.has(basename)) return true;
    return BLOCKED_EXTENSIONS.some((extension) => basename.endsWith(extension));
  });
}

export async function blockStagedSecrets(): Promise<void> {
  const blocked = findBlockedFiles(await getStagedFiles());
  if (blocked.length === 0) return;
  console.error("pre-commit: refusing to commit files that hold secrets:\n");
  for (const file of blocked) console.error(`  - ${file}`);
  console.error(
    "\nUnstage them (git restore --staged <file>) and keep them out of the repository.",
  );
  process.exit(1);
}

if (import.meta.main) await blockStagedSecrets();
