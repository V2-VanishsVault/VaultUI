/**
 * Conventional Commit types and scopes for this repository. One scope per AddOn (from
 * scripts/addons.ts), then the shared parts of the repository.
 */
import { ADDONS } from "./addons.ts";

export const COMMIT_TYPES = [
  "feat",
  "fix",
  "docs",
  "style",
  "refactor",
  "perf",
  "test",
  "build",
  "ci",
  "chore",
  "revert",
] as const;

export const SHARED_SCOPES = [
  "repo",
  "ci",
  "tools",
  "docs",
  "deps",
  "release",
  "agents",
  "store",
  "lab",
] as const;

export const SCOPES: readonly string[] = [...ADDONS.map((addon) => addon.scope), ...SHARED_SCOPES];
