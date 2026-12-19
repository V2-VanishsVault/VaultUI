/** Files staged for the commit being made (added, copied, modified or renamed). */
export async function getStagedFiles(): Promise<string[]> {
  const git = Bun.spawn(["git", "diff", "--cached", "--name-only", "--diff-filter=ACMR", "-z"], {
    stdout: "pipe",
    stderr: "inherit",
  });
  const out = await new Response(git.stdout).text();
  if ((await git.exited) !== 0) process.exit(1);
  return out.split("\0").filter(Boolean);
}

/** Runs a command with the hook's output, exiting the hook when it fails. */
export async function runOrExit(command: string[]): Promise<void> {
  const step = Bun.spawn(command, { stdout: "inherit", stderr: "inherit" });
  const code = await step.exited;
  if (code !== 0) process.exit(code);
}
