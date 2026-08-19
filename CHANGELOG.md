# Changelog

All notable changes to keel are recorded here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and keel uses
[semantic versioning](https://semver.org/spec/v2.0.0.html) — the single source of truth for the
current version is the `VERSION` file, which `scripts/release.sh` reads when it cuts a tag.

What counts as a change here is what a **project consuming keel** sees: an artifact that lands in
`.specify/`, `.claude/`, `docs/` or `CLAUDE.md`, a gate that starts failing, a flag on
`bootstrap.sh`. keel's own tests and internal notes do not get an entry.

## [Unreleased]

Nothing yet.

## [0.2.0] - 2026-08-19

First tagged release. keel had been usable and installed by hand since July; this is the point at
which it has a version, a manifest, and a way to be released.

### Added

- **The SDD chain**, installed per project as Claude Code skills: `brainstorming` → `prd-writer` →
  `spec-writer` → `clarify` → `plan-writer` → `tasks-writer` → `analyze` → `implement-and-evaluate`
  → `review-and-simplify` → `finishing-a-development-branch`, plus `implement-autonomously` as an
  opt-in unattended envelope.
- **Two once-per-project layers** referenced by the chain and never repeated in it: the product
  brief (`product-writer`) and the constitution (`constitution-writer`), both injected at
  SessionStart.
- **A verification contract per feature** (`specs/<feature>/contract.md`): `tasks-writer` authors
  it, `evaluator` consumes it and stamps a status per `AC-N`, so verification survives the session
  that performed it.
- **Mechanical enforcement as hooks**: `phase-gate` (default-deny on code edits until `spec.md` and
  `plan.md` are approved, with a declared trivial-change path), `precommit-gate`,
  `destructive-guard`, `secrets-guard`, `slop-guard` (advisory prose tells), `load-constitution`,
  `okf-index`, `phase-sensor`.
- **Doc-layer gates** that run everywhere, stack-independently: `audit-structure`,
  `eval-spec-fidelity`, `validate-mermaid`, `okf-index` freshness, plus a build/test detector that
  finds npm, make, go, cargo, Maven, Gradle or .NET on its own.
- **Parallel execution**: `[scope: …]` per task, `validate-parallel-scope.mjs` proving pairwise
  disjointness before anything runs concurrently, and worktree-isolated implementers.
- **`docs/` as an Open Knowledge Format bundle** — recursive `index.md` generation, a freshness
  gate, a self-contained graph visualizer, and SessionStart injection of the concept map.
- **A living `CLAUDE.md`**: `<!-- BEGIN:keel:<id> -->` marker blocks carry project-learned facts
  and pack-contributed sections across `bootstrap.sh --force`; `learn-session` writes them.
- **Opt-in packs**: `stack-conventions`, `saas-security`, `perf-budgets`, `ship`,
  `architecture-gates` (dependency-rule checking with no third-party dependency).
- **Architecture guidance** as a first-class layer: `architecture` skill, ADR flow (`adr-writer`,
  append-only, numbered), and style guides (clean/hexagonal, vertical slice, error handling, DDD
  strategic, SOLID).
- **Multi-client views** for Codex, Cursor, Copilot, Gemini and Windsurf, generated read-only from
  the canonical Claude source.
- **`bootstrap.sh --status`** and the install manifest `.specify/keel.json` (version, commit,
  install/update timestamps, agents, packs).
- **`bootstrap.sh --configure`**, an interactive pack/agent menu kept as its own command so the
  install path stays non-interactive for CI and agents.
- **`scripts/keel-watch.sh`**, a read-only status view of features, tasks in flight, the ledger and
  live worktrees.
- **Server-side CI** for keel itself, including `ci/rationale-check.mjs`: a change to what keel
  ships must arrive with a rationale document, or be declared trivial.
- **`CHANGELOG.md` and `scripts/release.sh`** — preflight, notes extracted from this file, an
  annotated tag from `VERSION`.
- **`bootstrap.sh --doctor [--fix]`**, which checks the live installation rather than the manifest:
  hook executability, `settings.json` validity, missing gates, packs that disagree with the
  manifest, a stale trivial marker, malformed marker blocks.

### Changed

- Corpus language is English throughout; the canonical section names are load-bearing and matched
  by the gates.
- `implement-feature` became a child of `implement-and-evaluate` rather than a step before it.
- Cross-links use plain relative markdown links, not wikilinks.

## [0.1.0] - 2026-07-06

- Initial scaffolder: `bootstrap.sh`, the templates under `.specify/`, the first gates, and the
  first skills. Never tagged; recorded here for continuity.
