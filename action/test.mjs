#!/usr/bin/env node
// Smoke test for check.mjs against the fixtures in action/test/:
// good.md passes, bad.md fails with one of each problem, and
// MOONMARK_FAIL_ON=never reports without failing.
import { spawnSync } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const here = dirname(fileURLToPath(import.meta.url));

function run(args, env = {}) {
  const r = spawnSync(process.execPath, [join(here, "check.mjs"), ...args], {
    encoding: "utf8",
    env: { ...process.env, ...env },
  });
  return { status: r.status, out: r.stdout + r.stderr };
}

function check(cond, what, detail) {
  if (!cond) {
    console.error("FAIL:", what);
    console.error(detail);
    process.exit(1);
  }
}

const good = run([join(here, "test", "good.md")]);
check(good.status === 0, "good.md passes", good.out);
check(good.out.includes("lint=0 links=0 headings=0"), "good.md clean", good.out);

const bad = run([join(here, "test", "bad.md")]);
check(bad.status === 1, "bad.md fails", bad.out);
check(bad.out.includes("lint=1 links=1 headings=1"), "bad.md counts", bad.out);
check(bad.out.includes("broken link missing.md"), "bad.md link", bad.out);

const never = run([join(here, "test", "bad.md")], {
  MOONMARK_FAIL_ON: "never",
});
check(never.status === 0, "fail-on=never passes", never.out);
check(bad.out.includes("issues/new?template=bug_report.yml"), "bad.md feedback link", bad.out);
check(!good.out.includes("issues/new"), "good.md no feedback link", good.out);

// Reference definitions and raw HTML links are checked too, a
// destination with balanced parentheses is not a false positive,
// and .MD files are scanned when recursing.
const dir = mkdtempSync(join(tmpdir(), "moonmark-action-"));
writeFileSync(join(dir, "foo(1).md"), "# Paren\n");
writeFileSync(
  join(dir, "a.md"),
  "# T\n\n[ref][r]\n\n[r]: missing-ref.md\n\n" +
    '<a href="missing-html.md">x</a>\n\n[paren](foo(1).md)\n',
);
writeFileSync(join(dir, "B.MD"), "# T\n\n[bad](missing2.md)\n");
const scanned = run([dir]);
check(scanned.status === 1, "ref/html/uppercase links fail", scanned.out);
check(scanned.out.includes("checked 3 file(s)"), ".MD scanned", scanned.out);
check(scanned.out.includes("broken link missing-ref.md"), "ref link", scanned.out);
check(
  scanned.out.includes("broken link missing-html.md"),
  "html link",
  scanned.out,
);
check(!scanned.out.includes("foo(1"), "paren dest not broken", scanned.out);

// Overlapping roots check each file once.
const overlap = run([dir, join(dir, "a.md")]);
check(overlap.out.includes("checked 3 file(s)"), "dedupe roots", overlap.out);

// A mistyped path or fail-on value fails loudly instead of
// checking nothing and passing.
const missing = run([join(dir, "no-such-dir")]);
check(missing.status === 1, "missing path fails", missing.out);
check(missing.out.includes("path not found"), "missing path named", missing.out);
const typo = run([join(here, "test", "bad.md")], { MOONMARK_FAIL_ON: "typo" });
check(typo.status === 2, "invalid fail-on exits 2", typo.out);

console.log("action smoke tests passed");
