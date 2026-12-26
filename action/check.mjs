#!/usr/bin/env node
// moonmark GitHub Action: lint Markdown files, check relative
// links and heading jumps, annotate problems on the file.
//
// Usage: node action/check.mjs [files-or-dirs...]   (default ".")
// Env:   MOONMARK_FAIL_ON = any | lint | links | headings | never
import {
  readFileSync,
  existsSync,
  statSync,
  readdirSync,
  realpathSync,
} from "node:fs";
import { join, dirname, resolve } from "node:path";
import { lint } from "../npm/moonmark.mjs";

const failOn = process.env.MOONMARK_FAIL_ON || "any";
if (!["any", "lint", "links", "headings", "never"].includes(failOn)) {
  // A typo here must not turn the check into a silent pass.
  console.log(
    `::error::invalid MOONMARK_FAIL_ON "${failOn}" ` +
      "(expected any, lint, links, headings or never)",
  );
  process.exit(2);
}

// Directories never scanned when recursing: VCS, dependencies,
// build output and hidden directories. A path passed explicitly
// on the command line is always scanned, hidden or not.
const SKIP_DIRS = new Set(["node_modules", "_build", "target"]);
const MD_FILE = /\.(md|markdown|mdx)$/i;

const files = [];
const seenFiles = new Set();
const visitedDirs = new Set();
const rootErrors = [];

function collect(path, explicit = false) {
  if (!existsSync(path)) {
    // A mistyped path in the workflow must fail loudly, not
    // check zero files and pass.
    if (explicit) rootErrors.push(path);
    return;
  }
  const stat = statSync(path);
  if (stat.isDirectory()) {
    // Guard against symlink cycles.
    const real = realpathSync(path);
    if (visitedDirs.has(real)) return;
    visitedDirs.add(real);
    for (const entry of readdirSync(path)) {
      // Only subdirectories are filtered: a root passed
      // explicitly (".github", "_build", ...) is scanned.
      if (SKIP_DIRS.has(entry) || entry.startsWith(".")) continue;
      collect(join(path, entry));
    }
  } else if (MD_FILE.test(path)) {
    // Overlapping roots ("." and "docs") check a file once.
    const key = resolve(path);
    if (!seenFiles.has(key)) {
      seenFiles.add(key);
      files.push(path);
    }
  } else if (explicit) {
    rootErrors.push(path);
  }
}

const roots = process.argv.slice(2).length ? process.argv.slice(2) : ["."];
for (const root of roots) collect(root, true);
for (const path of rootErrors) {
  console.log(`::error::path not found or not Markdown: ${path}`);
}

// Links inside fenced code blocks, inline code and HTML comments
// are examples, not links: blank them out before scanning
// (keeping line count is unnecessary here, only targets matter).
function stripCode(md) {
  return md
    .replace(/^(`{3,}|~{3,})[^\n]*\n[\s\S]*?^\1[^\n]*$/gm, "")
    .replace(/<!--[\s\S]*?-->/g, "")
    .replace(/`[^`\n]*`/g, "");
}

// Every relative target a reader can click: inline links and
// images (one level of balanced parentheses in the destination),
// reference-style definitions, and raw HTML <a href> / <img src>.
function linkHrefs(md) {
  const text = stripCode(md);
  const hrefs = [];
  for (const m of text.matchAll(/\[[^\]]*\]\(((?:[^()]|\([^()]*\))+)\)/g)) {
    hrefs.push(m[1]);
  }
  for (const m of text.matchAll(
    /^[ \t]{0,3}\[([^\]]+)\]:[ \t]*(<[^>\n]+>|\S+)/gm,
  )) {
    if (m[1].startsWith("^")) continue; // footnote definition
    hrefs.push(m[2]);
  }
  for (const m of text.matchAll(
    /<(?:a|img)\b[^>]*?\b(?:href|src)\s*=\s*(?:"([^"]*)"|'([^']*)')/gi,
  )) {
    hrefs.push(m[1] ?? m[2]);
  }
  return hrefs;
}

function linkTarget(href) {
  // [text](<path with spaces>) and [text](path "title") forms.
  let dest = href.trim();
  if (dest.startsWith("<") && dest.includes(">")) {
    dest = dest.slice(1, dest.indexOf(">"));
  } else {
    dest = dest.split(/\s+/)[0];
  }
  return dest.split("#")[0].split("?")[0];
}

const problems = { lint: 0, links: 0, headings: 0 };

for (const file of files) {
  let md;
  try {
    md = readFileSync(file, "utf8");
  } catch (e) {
    console.log(`::warning file=${file}::could not read file: ${e.message}`);
    continue;
  }

  const report = lint(md);
  if (!report.includes("no issues")) {
    const detail = report.split("\n").slice(1).join(" ");
    console.log(`::warning file=${file}::${detail}`);
    problems.lint++;
    if (report.includes("heading-jump")) problems.headings++;
  }

  for (const href of linkHrefs(md)) {
    // Absolute URLs, any scheme (mailto:, tel:, data:, ...),
    // protocol-relative and pure-anchor links are not files.
    if (/^([a-z][a-z0-9+.-]*:|\/\/|#)/i.test(href.trim())) continue;
    const dest = linkTarget(href);
    if (!dest) continue;
    let decoded = dest;
    try {
      decoded = decodeURIComponent(dest);
    } catch {
      // Malformed %-encoding: check the raw path instead of
      // crashing the whole run.
    }
    if (!existsSync(resolve(dirname(file), decoded))) {
      console.log(`::error file=${file}::broken link ${href.trim()}`);
      problems.links++;
    }
  }
}

console.log(
  `moonmark: checked ${files.length} file(s), lint=${problems.lint} ` +
    `links=${problems.links} headings=${problems.headings}`,
);
if (problems.lint + problems.links > 0) {
  console.log(
    "moonmark: looks wrong? Report it with a minimal example: " +
      "https://github.com/yuxuan-fan/moonmark/issues/new?template=bug_report.yml",
  );
}

const fail =
  rootErrors.length > 0 ||
  (failOn === "any"
    ? problems.lint + problems.links > 0
    : failOn === "never"
      ? false
      : problems[failOn] > 0);
process.exit(fail ? 1 : 0);
