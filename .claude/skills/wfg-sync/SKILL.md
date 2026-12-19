---
name: wfg-sync
description: "Refresh the local, gitignored copy of wowforeverguides.com's AddOn development pages with bun run wfg:sync, summarise in your own words what changed upstream since the last sync, and check our Forever rules and skills for drift. Use when the owner asks to sync or check wowforeverguides, or when a rule in .claude/rules/forever-lua.md may be out of date after a game patch."
allowed-tools: Bash(bun run wfg:sync *)
---

# Sync the wowforeverguides.com cache

wowforeverguides.com has a good guide to AddOn development for WoW: Forever (<https://wowforeverguides.com/addons>) and an AI prompt library (<https://wowforeverguides.com/addons/ai-prompts>). The site has no license, so its text never enters this repository (ADR-0009). We keep a local copy for reference in `.cache/wowforeverguides/`, which Git ignores, and write our own rules in our own words.

## 1. Sync

```sh
bun run wfg:sync
```

The script fetches the listed pages politely and stops on the first error. If the sandbox blocks the network, ask the owner to run `bun run wfg:sync` in their terminal, then continue.

## 2. Summarise what changed

Read the script's report of which pages changed. For each changed page, read the new cached copy and summarise the change in your own words: new facts, corrected facts, removed advice. Do not paste the site's text into chat, docs, rules, skills or commits; link the page instead.

## 3. Check our rules for drift

For each changed fact:

1. Check it against the pinned API docs with `bun run api <name>` (the `wow-api-lookup` skill). The site itself says its prompts are not all tested in game, and its build may differ from our pin.
2. If the fact holds and our rule says otherwise, propose an edit to `.claude/rules/forever-lua.md` or the skill concerned, in our own words, with the page as a link.
3. If it cannot be checked from the docs, add it to the in-game probe list instead of the rules.
4. If following it would change a decision, write a superseding ADR (the `record-decision` skill).

Remember where the site's policy and ours differ on purpose: it advises against replacing Blizzard's unit frames, while VaultUI replaces the HUD by the owner's decision (ADR-0005).

## 4. Never commit the cache

- `.cache/` is gitignored. Never `git add -f` anything under it, and never edit it by hand.
- Add a work log line: date, pages that changed, rule edits proposed.
