import { getStagedFiles, runOrExit } from "./staged.ts";

const MARKDOWN_PATH = /\.mdx?$/i;

/** Staged Markdown the hook lints and repairs. */
export function markdownToLint(stagedFiles: readonly string[]): string[] {
  return stagedFiles.filter((file) => MARKDOWN_PATH.test(file));
}

/** rumdl on the staged Markdown only: fix what it can, re-stage it, fail on the rest. */
export async function lintStagedMarkdown(): Promise<void> {
  const files = markdownToLint(await getStagedFiles());
  if (files.length === 0) return;
  console.log(`pre-commit: rumdl check --fix (${files.length} Markdown file(s))`);
  await runOrExit(["bunx", "rumdl", "check", "--fix", ...files]);
  await runOrExit(["git", "add", "--", ...files]);
}

if (import.meta.main) await lintStagedMarkdown();
