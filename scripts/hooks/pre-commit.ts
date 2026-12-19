#!/usr/bin/env bun
/**
 * Husky pre-commit:
 * 1. Block staged secrets (.env files, keys)
 * 2. rumdl check --fix on staged Markdown, re-staged
 * 3. lint-staged: Biome on staged JS/TS/JSON/CSS (fixed and re-staged); StyLua then luacheck on
 *    staged Lua
 */
import { blockStagedSecrets } from "./block-secrets.ts";
import { lintStagedMarkdown } from "./lint-staged-markdown.ts";
import { runOrExit } from "./staged.ts";

await blockStagedSecrets();
await lintStagedMarkdown();
await runOrExit(["bunx", "lint-staged"]);
