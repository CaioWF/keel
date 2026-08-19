#!/usr/bin/env node
// Checks a keel INSTALLATION, not its manifest. `--status` answers "which keel is recorded here";
// this answers "does that installation still work". Everything it looks at is something that fails
// silently in practice: a hook without its executable bit never fires, a gate the target is missing
// never runs, a stale trivial marker quietly widens the phase gate's door.
//
// Each check reports ok | warn | fail | skip. Only some carry a fix; `--fix` runs those and
// re-checks. Exit 1 if anything is still failing afterwards, so CI can call it.
//
// Usage: node keel-doctor.mjs --dir <target> --self <keel-clone> [--fix]
import { readFileSync, writeFileSync, existsSync, statSync, chmodSync, readdirSync, mkdirSync, copyFileSync, unlinkSync } from "node:fs";
import { join, dirname, relative } from "node:path";

function parseArgs(argv) {
  const out = { dir: ".", self: ".", fix: false };
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === "--dir") out.dir = argv[++i];
    else if (argv[i] === "--self") out.self = argv[++i];
    else if (argv[i] === "--fix") out.fix = true;
  }
  return out;
}
const { dir, self, fix } = parseArgs(process.argv.slice(2));

const TTL_MIN = Math.max(1, Number(process.env.KEEL_TRIVIAL_TTL_MIN) || 30); // mirrors phase-gate.mjs

const walk = (root) => {
  if (!existsSync(root)) return [];
  const out = [];
  for (const e of readdirSync(root, { withFileTypes: true })) {
    const p = join(root, e.name);
    if (e.isDirectory()) out.push(...walk(p));
    else out.push(p);
  }
  return out;
};
const readJson = (p) => JSON.parse(readFileSync(p, "utf8"));

// --- checks ------------------------------------------------------------------
// A check returns { status, detail } and may attach fix() — a function that repairs what it found.
// No check ever writes on its own; --fix is what calls fix().

function checkManifest() {
  const p = join(dir, ".specify", "keel.json");
  if (!existsSync(p)) return { status: "fail", detail: `no ${relative(dir, p)} — keel is not installed here (run bootstrap.sh)` };
  try {
    const m = readJson(p);
    return { status: "ok", detail: `keel ${m.keel_version || "unknown"} (commit ${m.commit || "unknown"})` };
  } catch {
    return { status: "fail", detail: `${relative(dir, p)} is not valid JSON — re-run bootstrap.sh` };
  }
}

function checkHooksExecutable() {
  const hooks = walk(join(dir, ".claude", "hooks")).filter((f) => f.endsWith(".mjs"));
  if (!hooks.length) return { status: "skip", detail: "no hooks installed" };
  // _lib.mjs is imported, never spawned, so its bit does not matter.
  const spawned = hooks.filter((f) => !f.endsWith("_lib.mjs"));
  const dead = spawned.filter((f) => !(statSync(f).mode & 0o111));
  if (!dead.length) return { status: "ok", detail: `${spawned.length} hook(s) executable` };
  return {
    status: "fail",
    detail: `${dead.length} hook(s) not executable (they will never fire): ${dead.map((f) => relative(dir, f)).join(", ")}`,
    fix: () => { for (const f of dead) chmodSync(f, 0o755); return `chmod +x on ${dead.length} hook(s)`; },
  };
}

function checkSettings() {
  const p = join(dir, ".claude", "settings.json");
  if (!existsSync(p)) return { status: "fail", detail: "no .claude/settings.json — no hook is registered (run bootstrap.sh)" };
  let s;
  try { s = readJson(p); }
  catch { return { status: "fail", detail: ".claude/settings.json is not valid JSON — Claude Code ignores the whole file, so every hook is off" }; }
  const text = JSON.stringify(s);
  const missing = ["phase-gate.mjs", "precommit-gate.mjs"].filter((h) => !text.includes(h));
  if (missing.length) return { status: "warn", detail: `settings.json does not register: ${missing.join(", ")} — re-run bootstrap.sh --force to restore` };
  return { status: "ok", detail: "settings.json parses and registers the enforcing hooks" };
}

function checkGates() {
  const src = join(self, "core", "gates");
  if (!existsSync(src)) return { status: "skip", detail: "no source clone to compare against" };
  const want = walk(src).map((f) => relative(src, f));
  const missing = want.filter((rel) => !existsSync(join(dir, ".specify", "gates", rel)));
  if (!missing.length) return { status: "ok", detail: `${want.length} gate file(s) present` };
  return {
    status: "fail",
    detail: `${missing.length} gate file(s) missing from .specify/gates/: ${missing.join(", ")}`,
    fix: () => {
      for (const rel of missing) {
        const dest = join(dir, ".specify", "gates", rel);
        mkdirSync(dirname(dest), { recursive: true });
        copyFileSync(join(src, rel), dest);
      }
      return `copied ${missing.length} gate file(s) from the source clone`;
    },
  };
}

// A pack is "on disk" when the files its install.sh copies are present. Comparing that against the
// manifest catches both directions: a pack installed but unrecorded (the manifest lies about what
// this project runs) and a pack recorded but absent (an update that half-applied).
function checkPacks() {
  const manifestPath = join(dir, ".specify", "keel.json");
  const packsDir = join(self, "packs");
  if (!existsSync(manifestPath) || !existsSync(packsDir)) return { status: "skip", detail: "no manifest or no source packs to compare" };
  let recorded;
  try { recorded = new Set(readJson(manifestPath).packs || []); }
  catch { return { status: "skip", detail: "manifest unreadable (see the manifest check)" }; }

  const onDisk = [];
  for (const name of readdirSync(packsDir, { withFileTypes: true }).filter((e) => e.isDirectory()).map((e) => e.name)) {
    const skills = walk(join(packsDir, name, "skills"));
    if (!skills.length) continue;
    const present = skills.every((f) => existsSync(join(dir, ".claude", "skills", relative(join(packsDir, name, "skills"), f))));
    if (present) onDisk.push(name);
  }
  const unrecorded = onDisk.filter((p) => !recorded.has(p));
  const absent = [...recorded].filter((p) => !onDisk.includes(p));
  if (!unrecorded.length && !absent.length) return { status: "ok", detail: recorded.size ? `${recorded.size} pack(s) match the manifest` : "no packs installed" };
  const parts = [];
  if (absent.length) parts.push(`recorded but not installed: ${absent.join(", ")}`);
  if (unrecorded.length) parts.push(`installed but not recorded: ${unrecorded.join(", ")}`);
  return {
    status: absent.length ? "fail" : "warn",
    detail: `${parts.join("; ")} — re-run bootstrap.sh --force --pack=<name> to reconcile`,
  };
}

function checkTrivialMarker() {
  const p = join(dir, ".specify", "trivial");
  if (!existsSync(p)) return { status: "ok", detail: "no trivial-change marker (the phase gate is at full strength)" };
  const ageMin = (Date.now() - statSync(p).mtimeMs) / 60000;
  const reason = readFileSync(p, "utf8").trim().split("\n")[0].trim();
  if (ageMin > TTL_MIN) {
    return {
      status: "warn",
      detail: `.specify/trivial is stale (${Math.round(ageMin)} min old, TTL ${TTL_MIN}) — "${reason}"`,
      fix: () => { unlinkSync(p); return "removed the stale trivial marker"; },
    };
  }
  return { status: "warn", detail: `.specify/trivial is live (${Math.round(ageMin)} min old) — "${reason}" — edits up to the trivial limit bypass the phase gate` };
}

// Marker blocks carry project-learned and pack content across --force. A block whose END is missing
// swallows everything after it on the next carry-over, which is how a CLAUDE.md loses its tail.
function checkMarkerBlocks() {
  const p = join(dir, "CLAUDE.md");
  if (!existsSync(p)) return { status: "fail", detail: "no CLAUDE.md — run bootstrap.sh" };
  const text = readFileSync(p, "utf8");
  const begins = [...text.matchAll(/<!-- BEGIN:keel:([a-z0-9][a-z0-9-]*) -->/g)].map((m) => m[1]);
  const ends = [...text.matchAll(/<!-- END:keel:([a-z0-9][a-z0-9-]*) -->/g)].map((m) => m[1]);
  const problems = [];
  for (const id of new Set([...begins, ...ends])) {
    const b = begins.filter((x) => x === id).length;
    const e = ends.filter((x) => x === id).length;
    if (b !== e) problems.push(`${id} (${b} BEGIN, ${e} END)`);
    else if (b > 1) problems.push(`${id} (duplicated ${b}×)`);
    else if (b === 1 && text.indexOf(`<!-- BEGIN:keel:${id} -->`) > text.indexOf(`<!-- END:keel:${id} -->`)) problems.push(`${id} (END before BEGIN)`);
  }
  if (problems.length) return { status: "fail", detail: `malformed marker block(s) in CLAUDE.md: ${problems.join(", ")} — repair by hand; --force would carry the damage over` };
  return { status: "ok", detail: begins.length ? `${begins.length} marker block(s) well-formed` : "no marker blocks yet" };
}

const CHECKS = [
  ["manifest", checkManifest],
  ["hooks", checkHooksExecutable],
  ["settings", checkSettings],
  ["gates", checkGates],
  ["packs", checkPacks],
  ["trivial-marker", checkTrivialMarker],
  ["marker-blocks", checkMarkerBlocks],
];

const ICON = { ok: "✓", warn: "!", fail: "✗", skip: "-" };
const run = () => CHECKS.map(([name, fn]) => {
  try { return { name, ...fn() }; }
  catch (e) { return { name, status: "fail", detail: `check crashed: ${e.message}` }; }
});

console.log(`\nkeel doctor — ${dir}\n`);
let results = run();
for (const r of results) console.log(`  ${ICON[r.status]} ${r.name.padEnd(15)} ${r.detail}`);

if (fix) {
  const fixable = results.filter((r) => typeof r.fix === "function");
  if (!fixable.length) console.log("\n  nothing to fix automatically.");
  else {
    console.log("");
    for (const r of fixable) console.log(`  fixed ${r.name}: ${r.fix()}`);
    console.log("\nre-checking\n");
    results = run();
    for (const r of results) console.log(`  ${ICON[r.status]} ${r.name.padEnd(15)} ${r.detail}`);
  }
} else if (results.some((r) => typeof r.fix === "function")) {
  console.log("\n  some findings can be repaired: re-run with --fix");
}

const failed = results.filter((r) => r.status === "fail");
const warned = results.filter((r) => r.status === "warn");
console.log(`\n  ${results.length - failed.length - warned.length} ok, ${warned.length} warning(s), ${failed.length} failure(s)\n`);
process.exit(failed.length ? 1 : 0);
