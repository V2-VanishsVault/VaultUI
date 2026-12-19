#!/usr/bin/env bun
/**
 * Husky pre-push: refuse direct pushes to main (the branch rules would too), then run the
 * checks CI runs on every change. It runs `bun run check` itself, not a copy of its list, so
 * the two cannot drift apart.
 */
const PROTECTED = "refs/heads/main";

export function pushesToMain(stdin: string): boolean {
  return stdin
    .split("\n")
    .map((line) => line.trim().split(/\s+/)[2])
    .some((remoteRef) => remoteRef === PROTECTED);
}

export const PRE_PUSH_COMMANDS: string[][] = [
  ["bun", "install", "--frozen-lockfile"],
  ["bun", "run", "check"],
];

export async function run(stdin: string): Promise<number> {
  if (pushesToMain(stdin)) {
    console.error(
      "pre-push: main takes changes through pull requests only. Push a branch instead.",
    );
    return 1;
  }
  for (const command of PRE_PUSH_COMMANDS) {
    const code = await Bun.spawn(command, { stdout: "inherit", stderr: "inherit" }).exited;
    if (code !== 0) return code;
  }
  return 0;
}

if (import.meta.main) process.exit(await run(await new Response(Bun.stdin).text()));
