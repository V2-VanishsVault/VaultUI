/**
 * Reading an AddOn's .toc file: its "## Key: Value" metadata and the files it loads, in order.
 * In a .toc, "## " lines are metadata, other "#" lines are comments, and every other non-empty
 * line is a file path (with backslashes) relative to the AddOn folder.
 */
export type Toc = {
  metadata: Map<string, string>;
  files: string[];
  /** True when the Version line sits inside release-please's block markers. */
  versionMarked: boolean;
};

export function parseToc(text: string): Toc {
  const metadata = new Map<string, string>();
  const files: string[] = [];
  let inVersionBlock = false;
  let versionMarked = false;

  for (const raw of text.split(/\r?\n/)) {
    const line = raw.trim();
    if (!line) continue;
    if (line.startsWith("## ")) {
      const match = /^## ([^:]+):\s*(.*)$/.exec(line);
      if (match) {
        const key = (match[1] as string).trim();
        metadata.set(key, (match[2] as string).trim());
        if (key === "Version" && inVersionBlock) versionMarked = true;
      }
      continue;
    }
    if (line.startsWith("#")) {
      if (/x-release-please-start-version/.test(line)) inVersionBlock = true;
      if (/x-release-please-end/.test(line)) inVersionBlock = false;
      continue;
    }
    files.push(line.replaceAll("\\", "/"));
  }
  return { metadata, files, versionMarked };
}

export const SEMVER = /^\d+\.\d+\.\d+$/;
