import { describe, expect, test } from "bun:test";
import { MAX_SUBJECT_LENGTH, problemWith, subjectOf } from "./validate-commit-msg.ts";

describe("problemWith", () => {
  test("accepts a subject with an AddOn scope", () => {
    expect(problemWith("feat(components): add the Switch component")).toBeNull();
    expect(problemWith("fix(lbug): keep the bug button in place after a reload")).toBeNull();
    expect(problemWith("feat(vaultui)!: rename the plugin handle")).toBeNull();
  });

  test("accepts shared scopes and no scope", () => {
    expect(problemWith("ci(repo): check pull request titles")).toBeNull();
    expect(problemWith("docs: explain the combat queue")).toBeNull();
    expect(problemWith("chore(agents): add the taint auditor")).toBeNull();
  });

  test("refuses unknown scopes, capitals, periods and long subjects", () => {
    expect(problemWith("feat(bug): old scope")).not.toBeNull();
    expect(problemWith("feat(components): Add a button")).not.toBeNull();
    expect(problemWith("fix(vaultui): stop the flicker.")).not.toBeNull();
    expect(problemWith(`docs: ${"a".repeat(MAX_SUBJECT_LENGTH)}`)).not.toBeNull();
    expect(problemWith("added a thing")).not.toBeNull();
  });

  test("lets Git's own subjects through", () => {
    expect(problemWith("Merge branch 'main' into feature")).toBeNull();
    expect(problemWith('Revert "feat(components): add the Switch component"')).toBeNull();
    expect(problemWith("fixup! feat(components): add the Switch component")).toBeNull();
  });
});

describe("subjectOf", () => {
  test("skips comments and blank lines", () => {
    expect(subjectOf("# comment\n\nfeat(lbug): glow\n\nbody")).toBe("feat(lbug): glow");
  });
});
